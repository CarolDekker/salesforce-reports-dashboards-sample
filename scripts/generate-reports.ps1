<#
.SYNOPSIS
    Generates the sample report folders and reports (XML metadata) in bulk.

.DESCRIPTION
    Each report is declared in a single New-Report call at the bottom of this file:
    folder, developer name, label, description, report type, columns, filters and
    groupings. Running the script rewrites the files under
    force-app/main/default/reports. When -TargetOrg is given, the generated reports
    are deployed to that org with the Salesforce CLI.

.PARAMETER TargetOrg
    Optional alias or username of an org already authenticated with the Salesforce CLI.

.EXAMPLE
    .\scripts\generate-reports.ps1

.EXAMPLE
    .\scripts\generate-reports.ps1 -TargetOrg my-sandbox
#>
param(
    [string]$TargetOrg
)

$ErrorActionPreference = 'Stop'

$projectRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
$root = Join-Path $projectRoot 'force-app\main\default\reports'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# Columns shared by the account reports (AccountList report type)
$accountColumns = 'ACCOUNT.NAME',
    'ACCOUNT.TaxId__c',
    'USERS.NAME',
    'ACCOUNT.BusinessSegment__c',
    'ACCOUNT.Email__c',
    'ACCOUNT.PhoneWithAreaCode__c',
    'ACCOUNT.AccountCategory__c',
    'ACCOUNT.CustomerType__c',
    'ACCOUNT.LastPurchaseDate__c',
    'ACCOUNT.PurchaseStatus__c',
    'ACCOUNT.IntegrationStatus__c',
    'ACCOUNT.DaysSinceLastPurchase__c',
    'CREATED_DATE'

# Columns shared by the case reports (CaseList report type)
$caseColumns = 'CASE_NUMBER', 'ACCOUNT.NAME', 'OWNER', 'SUBJECT', 'TYPE', 'CREATED_DATEONLY', 'STATUS', 'CASE.Requester__c'

# Case types handled by the finance team (values of the standard Case Type picklist)
$financeCaseTypes = 'Onboarding Finance Review,Onboarding Finance Re-Review'

function Write-Utf8File {
    param([string]$Path, [string]$Content)
    [System.IO.File]::WriteAllText($Path, ($Content -replace "`r`n", "`n"), $utf8NoBom)
}

function ConvertTo-XmlText {
    param([string]$Text)
    return [System.Security.SecurityElement]::Escape($Text)
}

# Builds a filter criterion. Filters are locked by default; use -Unlocked to let
# users change the value on the report run page.
function New-Filter {
    param([string]$Column, [string]$Operator, [string]$Value, [switch]$Unlocked)
    $filter = New-Object PSObject
    $filter | Add-Member -MemberType NoteProperty -Name Column -Value $Column
    $filter | Add-Member -MemberType NoteProperty -Name Operator -Value $Operator
    $filter | Add-Member -MemberType NoteProperty -Name Value -Value $Value
    $filter | Add-Member -MemberType NoteProperty -Name Unlocked -Value ([bool]$Unlocked)
    return $filter
}

function New-ReportFolder {
    param([string]$DeveloperName, [string]$Label, [string[]]$Groups)
    $sharesXml = ($Groups | ForEach-Object {
        "    <folderShares>`n        <accessLevel>Manage</accessLevel>`n        <sharedTo>$_</sharedTo>`n        <sharedToType>Group</sharedToType>`n    </folderShares>`n"
    }) -join ''
    $xml = @"
<?xml version="1.0" encoding="UTF-8"?>
<ReportFolder xmlns="http://soap.sforce.com/2006/04/metadata">
$sharesXml    <name>$(ConvertTo-XmlText $Label)</name>
</ReportFolder>

"@
    Write-Utf8File -Path (Join-Path $root "$DeveloperName.reportFolder-meta.xml") -Content $xml
    New-Item -ItemType Directory -Path (Join-Path $root $DeveloperName) -Force | Out-Null
}

# Columns may carry an aggregate after a colon, e.g. 'ACCOUNT.DaysSinceLastPurchase__c:Sum'.
# Grouping fields are removed from the detail columns automatically.
function New-Report {
    param(
        [string]$Folder,
        [string]$DeveloperName,
        [string]$Label,
        [string]$Description,
        [ValidateSet('AccountList', 'CaseList')][string]$ReportType,
        [string[]]$Columns,
        [object[]]$Filters,
        [string[]]$Grouping,
        [string]$Units = 'm',
        [switch]$HideDetails
    )

    $columnsXml = ($Columns | Where-Object { $Grouping -notcontains ($_ -split ':')[0] } | ForEach-Object {
        $parts = $_ -split ':'
        $aggregate = if ($parts.Count -gt 1) { "        <aggregateTypes>$($parts[1])</aggregateTypes>`n" } else { '' }
        "    <columns>`n$aggregate        <field>$($parts[0])</field>`n    </columns>`n"
    }) -join ''

    $filterXml = ''
    if ($Filters.Count -gt 0) {
        $criteriaXml = ($Filters | ForEach-Object {
            $unlocked = if ($_.Unlocked) { 'true' } else { 'false' }
            "        <criteriaItems>`n            <column>$($_.Column)</column>`n            <columnToColumn>false</columnToColumn>`n            <isUnlocked>$unlocked</isUnlocked>`n            <operator>$($_.Operator)</operator>`n            <value>$(ConvertTo-XmlText $_.Value)</value>`n        </criteriaItems>`n"
        }) -join ''
        $filterXml = "    <filter>`n$criteriaXml    </filter>`n"
    }

    $groupingXml = ''
    foreach ($groupField in $Grouping) {
        if (-not $groupField) { continue }
        $groupingXml += "    <groupingsDown>`n        <dateGranularity>Day</dateGranularity>`n        <field>$groupField</field>`n        <sortOrder>Asc</sortOrder>`n    </groupingsDown>`n"
    }
    $format = if ($Grouping) { 'Summary' } else { 'Tabular' }

    $paramsXml = ''
    if ($ReportType -eq 'CaseList') {
        $paramsXml += "    <params>`n        <name>units</name>`n        <value>$Units</value>`n    </params>`n"
    }
    $paramsXml += "    <params>`n        <name>co</name>`n        <value>1</value>`n    </params>`n"

    $dateColumn = if ($ReportType -eq 'CaseList') { 'CREATED_DATEONLY' } else { 'CREATED_DATE' }
    $details = if ($HideDetails) { 'false' } else { 'true' }

    $xml = @"
<?xml version="1.0" encoding="UTF-8"?>
<Report xmlns="http://soap.sforce.com/2006/04/metadata">
$columnsXml    <description>$(ConvertTo-XmlText $Description)</description>
$filterXml    <format>$format</format>
$groupingXml    <name>$(ConvertTo-XmlText $Label)</name>
$paramsXml    <reportType>$ReportType</reportType>
    <scope>organization</scope>
    <showDetails>$details</showDetails>
    <showGrandTotal>true</showGrandTotal>
    <showSubTotals>true</showSubTotals>
    <timeFrameFilter>
        <dateColumn>$dateColumn</dateColumn>
        <interval>INTERVAL_CUSTOM</interval>
    </timeFrameFilter>
</Report>

"@
    Write-Utf8File -Path (Join-Path $root "$Folder\$DeveloperName.report-meta.xml") -Content $xml
}

# ---------------------------------------------------------------------------
# Folders
# ---------------------------------------------------------------------------
New-ReportFolder -DeveloperName 'SalesManager' -Label 'Sales Manager' -Groups 'SalesManagement'
New-ReportFolder -DeveloperName 'Finance' -Label 'Finance' -Groups 'FinanceTeam'

# ---------------------------------------------------------------------------
# Sales Manager reports
# ---------------------------------------------------------------------------
New-Report -Folder 'SalesManager' -DeveloperName 'AllSalesAccounts' -Label 'All Accounts' `
    -Description 'Every account with onboarding, purchase and integration columns, grouped by account.' `
    -ReportType AccountList -Columns $accountColumns -Grouping 'ACCOUNT.NAME'

New-Report -Folder 'SalesManager' -DeveloperName 'AllInactiveAccounts' -Label 'All Inactive Accounts' `
    -Description 'Accounts where Tax Incentive Active is false.' `
    -ReportType AccountList -Columns $accountColumns -Grouping 'ACCOUNT.NAME' `
    -Filters (New-Filter 'ACCOUNT.TaxIncentiveActive__c' 'equals' '0')

New-Report -Folder 'SalesManager' -DeveloperName 'AllActiveAccounts' -Label 'All Active Accounts' `
    -Description 'Accounts where Tax Incentive Active is true.' `
    -ReportType AccountList -Columns $accountColumns -Grouping 'ACCOUNT.NAME' `
    -Filters (New-Filter 'ACCOUNT.TaxIncentiveActive__c' 'equals' '1')

New-Report -Folder 'SalesManager' -DeveloperName 'AccountsByOwnerAndPurchaseStatus' -Label 'Accounts and Purchase Status by User' `
    -Description 'Accounts grouped by owner and purchase status.' `
    -ReportType AccountList -Columns $accountColumns -Grouping 'USERS.NAME', 'ACCOUNT.PurchaseStatus__c'

New-Report -Folder 'SalesManager' -DeveloperName 'AccountsWithIncompleteData' -Label 'Accounts with Incomplete Data' `
    -Description 'Accounts with missing onboarding fields and missing integration fields.' `
    -ReportType AccountList -Columns ($accountColumns + 'ACCOUNT.MissingOnboardingFields__c', 'ACCOUNT.MissingIntegrationFields__c') `
    -Grouping 'ACCOUNT.NAME' `
    -Filters (New-Filter 'ACCOUNT.MissingOnboardingFields__c' 'notEqual' ''), (New-Filter 'ACCOUNT.MissingIntegrationFields__c' 'notEqual' '')

New-Report -Folder 'SalesManager' -DeveloperName 'AccountsWithIntegrationErrors' -Label 'Accounts with Integration Errors' `
    -Description 'Accounts with an ERP integration error message.' `
    -ReportType AccountList -Columns ($accountColumns + 'ACCOUNT.ErpIntegrationError__c') -Grouping 'ACCOUNT.NAME' `
    -Filters (New-Filter 'ACCOUNT.ErpIntegrationError__c' 'notEqual' '')

New-Report -Folder 'SalesManager' -DeveloperName 'AccountsByOnboardingStage' -Label 'Accounts by Onboarding Stage' `
    -Description 'Accounts grouped by onboarding stage.' `
    -ReportType AccountList -Columns $accountColumns -Grouping 'ACCOUNT.OnboardingStage__c'

New-Report -Folder 'SalesManager' -DeveloperName 'AccountsPendingFinanceReview' -Label 'Accounts Pending Finance Review' `
    -Description 'Accounts whose finance review is in progress.' `
    -ReportType AccountList -Columns ($accountColumns + 'ACCOUNT.FinanceReviewStatus__c') `
    -Filters (New-Filter 'ACCOUNT.FinanceReviewStatus__c' 'equals' 'In Progress' -Unlocked)

New-Report -Folder 'SalesManager' -DeveloperName 'AccountsCreatedByDay' -Label 'Accounts Created by Day' `
    -Description 'Accounts grouped by created date.' `
    -ReportType AccountList -Columns $accountColumns -Grouping 'CREATED_DATE'

New-Report -Folder 'SalesManager' -DeveloperName 'FinanceCasesByAccount' -Label 'Finance Cases by Account' `
    -Description 'Cases flagged as finance requests, grouped by account.' `
    -ReportType CaseList -Columns $caseColumns -Grouping 'ACCOUNT.NAME' `
    -Filters (New-Filter 'CASE.FinanceRequest__c' 'equals' '1' -Unlocked)

$pendingRequestColumns = 'ACCOUNT.CustomerTaxId__c',
    'OWNER',
    'ACCOUNT.BusinessSegment__c',
    'CONTACT.EMAIL',
    'ACCOUNT.PhoneWithAreaCode__c',
    'ACCOUNT.TYPE',
    'ACCOUNT.CustomerType__c',
    'ACCOUNT.LastPurchaseDate__c',
    'ACCOUNT.PurchaseStatus__c',
    'ACCOUNT.IntegrationStatus__c',
    'ACCOUNT.DaysSinceLastPurchase__c:Sum'
New-Report -Folder 'SalesManager' -DeveloperName 'PendingFinanceRequests' -Label 'Pending Finance Requests' `
    -Description 'Cases flagged as finance requests with account details, grouped by account.' `
    -ReportType CaseList -Columns $pendingRequestColumns -Grouping 'ACCOUNT.NAME' -Units 'h' `
    -Filters (New-Filter 'CASE.FinanceRequest__c' 'equals' '1')

# ---------------------------------------------------------------------------
# Finance reports
# ---------------------------------------------------------------------------
$financeTypeFilter = New-Filter 'TYPE' 'equals' $financeCaseTypes
$financeTypeFilterUnlocked = New-Filter 'TYPE' 'equals' $financeCaseTypes -Unlocked

New-Report -Folder 'Finance' -DeveloperName 'AllAccounts' -Label 'All Accounts' `
    -Description 'Every account with onboarding, purchase and integration columns, grouped by account.' `
    -ReportType AccountList -Columns $accountColumns -Grouping 'ACCOUNT.NAME'

New-Report -Folder 'Finance' -DeveloperName 'AccountsInFinanceReview' -Label 'Accounts in Finance Review' `
    -Description 'Accounts whose finance review is in progress or partially approved.' `
    -ReportType AccountList -Columns ($accountColumns + 'ACCOUNT.FinanceReviewStatus__c') -Grouping 'ACCOUNT.NAME' `
    -Filters (New-Filter 'ACCOUNT.FinanceReviewStatus__c' 'equals' 'In Progress,Partially Approved')

New-Report -Folder 'Finance' -DeveloperName 'AllFinanceCases' -Label 'All Finance Cases' `
    -Description 'All onboarding finance review cases, grouped by account.' `
    -ReportType CaseList -Columns $caseColumns -Grouping 'ACCOUNT.NAME' -Filters $financeTypeFilterUnlocked

New-Report -Folder 'Finance' -DeveloperName 'OpenFinanceCases' -Label 'Open Finance Cases' `
    -Description 'Onboarding finance review cases that are still open, grouped by account.' `
    -ReportType CaseList -Columns $caseColumns -Grouping 'ACCOUNT.NAME' `
    -Filters (New-Filter 'OPEN' 'equals' '1'), $financeTypeFilter

New-Report -Folder 'Finance' -DeveloperName 'ApprovedFinanceCases' -Label 'Approved Finance Cases' `
    -Description 'Onboarding finance review cases with status Approved, grouped by account.' `
    -ReportType CaseList -Columns $caseColumns -Grouping 'ACCOUNT.NAME' `
    -Filters (New-Filter 'STATUS' 'equals' 'Approved'), $financeTypeFilter

New-Report -Folder 'Finance' -DeveloperName 'RejectedFinanceCases' -Label 'Rejected Finance Cases' `
    -Description 'Onboarding finance review cases with status Rejected, grouped by account.' `
    -ReportType CaseList -Columns $caseColumns -Grouping 'ACCOUNT.NAME' `
    -Filters (New-Filter 'STATUS' 'equals' 'Rejected'), $financeTypeFilter

New-Report -Folder 'Finance' -DeveloperName 'RequestsByUser' -Label 'Finance Requests by User' `
    -Description 'Number of onboarding finance review cases per requester.' `
    -ReportType CaseList -Columns $caseColumns -Grouping 'CASE.Requester__c' -HideDetails `
    -Filters $financeTypeFilter

New-Report -Folder 'Finance' -DeveloperName 'ResolvedCasesByUser' -Label 'Resolved Cases by User' `
    -Description 'Number of closed onboarding finance review cases per case owner.' `
    -ReportType CaseList -Columns $caseColumns -Grouping 'OWNER' -HideDetails `
    -Filters (New-Filter 'OPEN' 'equals' '0'), $financeTypeFilterUnlocked

New-Report -Folder 'Finance' -DeveloperName 'FinanceCasesByType' -Label 'Finance Cases by Type' `
    -Description 'Onboarding finance review cases grouped by case type.' `
    -ReportType CaseList -Columns $caseColumns -Grouping 'TYPE' -Filters $financeTypeFilter

New-Report -Folder 'Finance' -DeveloperName 'OpenFinanceCasesList' -Label 'Open Finance Cases List' `
    -Description 'Flat list of open onboarding finance review cases.' `
    -ReportType CaseList -Columns 'CASE_NUMBER', 'ACCOUNT.NAME', 'CREATED_DATEONLY', 'TYPE', 'OWNER', 'CASE.Requester__c' `
    -Filters (New-Filter 'OPEN' 'equals' '1'), $financeTypeFilterUnlocked

Write-Host "Reports generated in $root"

if ($TargetOrg) {
    Write-Host "Deploying reports to $TargetOrg..."
    Push-Location $projectRoot
    try {
        sf project deploy start --source-dir 'force-app/main/default/reports' --target-org $TargetOrg
        if ($LASTEXITCODE -ne 0) { throw "Report deployment failed (exit code $LASTEXITCODE)." }
    }
    finally {
        Pop-Location
    }
}
