# Salesforce Reports and Dashboards Sample

> Leia em português: [README.pt-BR.md](README.pt-BR.md)

A Salesforce DX project with report folders, reports, dashboards and the custom fields they depend on, plus PowerShell scripts that generate the report and dashboard XML in bulk.

## Problem

The sales manager and the finance team had no shared view of the customer onboarding process:

- Sales managers could not see how many new accounts were stuck in each onboarding stage, which records were missing data, or which accounts had failed to sync with the ERP.
- The finance team had no consolidated list of pending finance review requests, who requested them, who resolved them, and how many were approved or rejected.
- Building dozens of reports by hand in the report builder, with the same columns and filters, was slow and led to inconsistent results.

## Solution

- **2 report folders**: `SalesManager` and `Finance`.
- **21 reports** on the standard `AccountList` and `CaseList` report types.
- **2 dashboards** (`SalesManagerDashboards/SalesManager` and `FinanceDashboards/Finance`) with metric tiles, bar, donut and line charts, a table, and a shared **Period** filter (today, this week, this month, last month).
- **PowerShell generators** that declare each report or dashboard component in one line and write the XML metadata in bulk, so the whole set stays consistent and can be rebuilt at any time.
- **19 custom fields** on Account and Case, two public groups for folder sharing, and a permission set that grants access to the fields.

## Structure

```
force-app/main/default/
├── dashboards/        2 dashboard folders, 2 dashboards
├── groups/            FinanceTeam, SalesManagement (folder sharing)
├── objects/
│   ├── Account/fields/  17 custom fields
│   └── Case/fields/     2 custom fields
├── permissionsets/    ReportsDashboardsSampleAccess
└── reports/           2 report folders, 21 reports
manifest/package.xml   every component above
scripts/               PowerShell generators
```

### Reports: `SalesManager` folder

| Report | Type | Purpose |
| --- | --- | --- |
| `AllSalesAccounts` | Account | Every account with onboarding, purchase and integration columns, grouped by account. |
| `AllActiveAccounts` | Account | Accounts where Tax Incentive Active is true. |
| `AllInactiveAccounts` | Account | Accounts where Tax Incentive Active is false. |
| `AccountsByOwnerAndPurchaseStatus` | Account | Accounts grouped by owner and purchase status. |
| `AccountsWithIncompleteData` | Account | Accounts with missing onboarding fields and missing integration fields. |
| `AccountsWithIntegrationErrors` | Account | Accounts with an ERP integration error message. |
| `AccountsByOnboardingStage` | Account | Accounts grouped by onboarding stage. |
| `AccountsPendingFinanceReview` | Account | Accounts whose finance review is in progress. |
| `AccountsCreatedByDay` | Account | Accounts grouped by created date. |
| `FinanceCasesByAccount` | Case | Cases flagged as finance requests, grouped by account. |
| `PendingFinanceRequests` | Case | Cases flagged as finance requests with account details, grouped by account. |

### Reports: `Finance` folder

| Report | Type | Purpose |
| --- | --- | --- |
| `AllAccounts` | Account | Every account with onboarding, purchase and integration columns, grouped by account. |
| `AccountsInFinanceReview` | Account | Accounts whose finance review is in progress or partially approved. |
| `AllFinanceCases` | Case | All onboarding finance review cases, grouped by account. |
| `OpenFinanceCases` | Case | Finance review cases that are still open. |
| `ApprovedFinanceCases` | Case | Finance review cases with status Approved. |
| `RejectedFinanceCases` | Case | Finance review cases with status Rejected. |
| `RequestsByUser` | Case | Number of finance review cases per requester. |
| `ResolvedCasesByUser` | Case | Number of closed finance review cases per case owner. |
| `FinanceCasesByType` | Case | Finance review cases grouped by case type. |
| `OpenFinanceCasesList` | Case | Flat list of open finance review cases. |

### Dashboards

| Dashboard | Components |
| --- | --- |
| `SalesManagerDashboards/SalesManager` | 6 metrics (total, active, inactive, incomplete records, integration errors, finance reviews), accounts and purchases by user (bar), accounts by onboarding stage (donut), accounts created by day (line). |
| `FinanceDashboards/Finance` | 6 metrics (total accounts, accounts in review, cases created, open, approved, rejected), requests by user (bar), resolved cases by user (bar), cases by type (donut), open cases list (table). |

### Scripts

| Script | What it does |
| --- | --- |
| `scripts/generate-reports.ps1` | Writes both report folders and all 21 reports from one-line declarations (columns, filters, groupings, labels). |
| `scripts/generate-dashboards.ps1` | Writes both dashboard folders and both dashboards on a 12-column grid from metric, chart and table helpers. |
| `scripts/configure-dashboard-report-groupings.ps1` | Turns the reports used by metric tiles into Summary reports grouped by account name. Safe to run more than once. |

Each script accepts an optional `-TargetOrg <alias>` parameter that deploys the generated files with the Salesforce CLI.

## How to deploy

Prerequisites: [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) and an authenticated org (`sf org login web --alias <alias>`).

```bash
sf project deploy start --manifest manifest/package.xml --target-org <alias>
sf org assign permset --name ReportsDashboardsSampleAccess --target-org <alias>
```

To rebuild the XML before deploying (Windows PowerShell 5.1 or PowerShell 7):

```powershell
.\scripts\generate-reports.ps1
.\scripts\generate-dashboards.ps1
# or generate and deploy in one step
.\scripts\generate-reports.ps1 -TargetOrg <alias>
.\scripts\generate-dashboards.ps1 -TargetOrg <alias>
```

## Notes

- **Case picklist values.** The finance case reports filter on the standard Case `Type` values `Onboarding Finance Review` and `Onboarding Finance Re-Review`, and on the Case `Status` values `Approved` and `Rejected`. The project does not overwrite the org's standard value sets, so add these values in Setup if you want the reports to return data.
- **Dynamic dashboards.** Both dashboards run as the logged-in user (`LoggedInUser`), so no owner or running user is stored in the metadata. Each edition has a limit on dynamic dashboards; if you hit it, change `dashboardType` to `SpecifiedUser` and set a running user in Setup after the deployment.
- **Field access.** Custom fields deployed through the Metadata API get no field-level security. Assign the `ReportsDashboardsSampleAccess` permission set so users can see the report columns. If the report deployment fails with an invalid column error, deploy the fields and the permission set first, assign it to yourself, and then deploy the reports and dashboards.
- **Folder sharing.** Report and dashboard folders are shared with the `FinanceTeam` and `SalesManagement` public groups. Add users or roles to these groups after the deployment.
- **Active and inactive accounts.** `AllActiveAccounts` and `AllInactiveAccounts` split accounts by the `TaxIncentiveActive__c` checkbox. If you prefer a purchase-based definition, change the filter in `generate-reports.ps1` to `ACCOUNT.DaysSinceLastPurchase__c` and regenerate.
- **Column prefixes.** Most committed reports reference custom fields as `Account.Field__c` and `Case.Field__c`; the generators write `ACCOUNT.Field__c` and `CASE.Field__c`. Salesforce accepts both.

## License

[MIT](LICENSE)
