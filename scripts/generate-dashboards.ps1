<#
.SYNOPSIS
    Generates the sample dashboard folders and dashboards (XML metadata) in bulk.

.DESCRIPTION
    Builds a 12-column grid layout from small component helpers (New-Metric,
    New-Chart, New-Table). Every component points to a report as Folder/ReportName,
    so run generate-reports.ps1 first (or keep the committed reports). The
    dashboards run as the logged-in user (dynamic dashboards), so no running user
    or owner is stored in the metadata. When -TargetOrg is given, the generated
    dashboards are deployed to that org with the Salesforce CLI.

.PARAMETER TargetOrg
    Optional alias or username of an org already authenticated with the Salesforce CLI.

.EXAMPLE
    .\scripts\generate-dashboards.ps1

.EXAMPLE
    .\scripts\generate-dashboards.ps1 -TargetOrg my-sandbox
#>
param(
    [string]$TargetOrg
)

$ErrorActionPreference = 'Stop'

$projectRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
$root = Join-Path $projectRoot 'force-app\main\default\dashboards'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# Indicator colors used by the metric components
$teal = '#00716B'
$amber = '#FFB75D'
$red = '#C23934'

function Write-Utf8File {
    param([string]$Path, [string]$Content)
    [System.IO.File]::WriteAllText($Path, ($Content -replace "`r`n", "`n"), $utf8NoBom)
}

function New-DashboardFolder {
    param([string]$DeveloperName, [string]$Label, [string[]]$Groups)
    $sharesXml = ($Groups | ForEach-Object {
        "    <folderShares>`n        <accessLevel>Manage</accessLevel>`n        <sharedTo>$_</sharedTo>`n        <sharedToType>Group</sharedToType>`n    </folderShares>`n"
    }) -join ''
    $xml = @"
<?xml version="1.0" encoding="UTF-8"?>
<DashboardFolder xmlns="http://soap.sforce.com/2006/04/metadata">
$sharesXml    <name>$Label</name>
</DashboardFolder>

"@
    New-Item -ItemType Directory -Path (Join-Path $root $DeveloperName) -Force | Out-Null
    Write-Utf8File -Path (Join-Path $root "$DeveloperName.dashboardFolder-meta.xml") -Content $xml
}

# Metric tile: 2 columns x 2 rows
function New-Metric {
    param([string]$Report, [string]$Title, [string]$DateColumn, [int]$Column, [int]$Row, [string]$Color = $teal)
    return @"
        <dashboardGridComponents>
            <colSpan>2</colSpan>
            <columnIndex>$Column</columnIndex>
            <dashboardComponent>
                <autoselectColumnsFromReport>true</autoselectColumnsFromReport>
                <componentType>Metric</componentType>
                <dashboardFilterColumns>
                    <column>$DateColumn</column>
                </dashboardFilterColumns>
                <displayUnits>Auto</displayUnits>
                <groupingSortProperties/>
                <header>$Title</header>
                <indicatorBreakpoint1>-1.0</indicatorBreakpoint1>
                <indicatorBreakpoint2>0.0</indicatorBreakpoint2>
                <indicatorHighColor>$Color</indicatorHighColor>
                <indicatorLowColor>$Color</indicatorLowColor>
                <indicatorMiddleColor>$Color</indicatorMiddleColor>
                <report>$Report</report>
                <showRange>false</showRange>
            </dashboardComponent>
            <rowIndex>$Row</rowIndex>
            <rowSpan>2</rowSpan>
        </dashboardGridComponents>
"@
}

# Chart component: Bar, Donut or Line
function New-Chart {
    param([string]$Report, [string]$Title, [ValidateSet('Bar', 'Donut', 'Line')][string]$Type, [string]$DateColumn, [int]$Column, [int]$Row, [int]$ColSpan = 4, [int]$RowSpan = 5)
    $showPercentage = if ($Type -eq 'Donut') { 'true' } else { 'false' }
    $extra = ''
    if ($Type -eq 'Bar') { $extra = "                <showPicturesOnCharts>true</showPicturesOnCharts>`n" }
    if ($Type -eq 'Donut') { $extra = "                <showTotal>true</showTotal>`n" }
    $sortBy = if ($Type -eq 'Line') { 'RowLabelAscending' } else { 'RowValueDescending' }
    return @"
        <dashboardGridComponents>
            <colSpan>$ColSpan</colSpan>
            <columnIndex>$Column</columnIndex>
            <dashboardComponent>
                <autoselectColumnsFromReport>true</autoselectColumnsFromReport>
                <chartAxisRange>Auto</chartAxisRange>
                <componentType>$Type</componentType>
                <dashboardFilterColumns>
                    <column>$DateColumn</column>
                </dashboardFilterColumns>
                <displayUnits>Auto</displayUnits>
                <drillEnabled>true</drillEnabled>
                <drillToDetailEnabled>false</drillToDetailEnabled>
                <enableHover>true</enableHover>
                <expandOthers>false</expandOthers>
                <groupingSortProperties/>
                <header>$Title</header>
                <legendPosition>Bottom</legendPosition>
                <maxValuesDisplayed>20</maxValuesDisplayed>
                <report>$Report</report>
                <showPercentage>$showPercentage</showPercentage>
$extra                <showValues>true</showValues>
                <sortBy>$sortBy</sortBy>
                <sortLegendValues>false</sortLegendValues>
                <title>$Title</title>
                <useReportChart>false</useReportChart>
            </dashboardComponent>
            <rowIndex>$Row</rowIndex>
            <rowSpan>$RowSpan</rowSpan>
        </dashboardGridComponents>
"@
}

# Table component
function New-Table {
    param([string]$Report, [string]$Title, [string]$DateColumn, [int]$Column, [int]$Row, [int]$ColSpan, [int]$RowSpan)
    return @"
        <dashboardGridComponents>
            <colSpan>$ColSpan</colSpan>
            <columnIndex>$Column</columnIndex>
            <dashboardComponent>
                <autoselectColumnsFromReport>true</autoselectColumnsFromReport>
                <componentType>Table</componentType>
                <dashboardFilterColumns>
                    <column>$DateColumn</column>
                </dashboardFilterColumns>
                <displayUnits>Auto</displayUnits>
                <drillEnabled>true</drillEnabled>
                <drillToDetailEnabled>false</drillToDetailEnabled>
                <groupingSortProperties/>
                <header>$Title</header>
                <indicatorBreakpoint1>0.0</indicatorBreakpoint1>
                <indicatorBreakpoint2>1.0</indicatorBreakpoint2>
                <indicatorHighColor>$teal</indicatorHighColor>
                <indicatorLowColor>$teal</indicatorLowColor>
                <indicatorMiddleColor>$teal</indicatorMiddleColor>
                <maxValuesDisplayed>20</maxValuesDisplayed>
                <report>$Report</report>
                <showPicturesOnTables>true</showPicturesOnTables>
                <sortBy>RowLabelAscending</sortBy>
                <title>$Title</title>
            </dashboardComponent>
            <rowIndex>$Row</rowIndex>
            <rowSpan>$RowSpan</rowSpan>
        </dashboardGridComponents>
"@
}

# Dashboard with a "Period" filter (today, this week, this month, last month)
function New-Dashboard {
    param([string]$Folder, [string]$DeveloperName, [string]$Title, [string[]]$Components)
    $componentsXml = $Components -join "`n"
    $xml = @"
<?xml version="1.0" encoding="UTF-8"?>
<Dashboard xmlns="http://soap.sforce.com/2006/04/metadata">
    <backgroundEndColor>#FFFFFF</backgroundEndColor>
    <backgroundFadeDirection>Diagonal</backgroundFadeDirection>
    <backgroundStartColor>#FFFFFF</backgroundStartColor>
    <dashboardFilters>
        <dashboardFilterOptions>
            <operator>equals</operator>
            <values>TODAY</values>
        </dashboardFilterOptions>
        <dashboardFilterOptions>
            <operator>equals</operator>
            <values>THIS_WEEK</values>
        </dashboardFilterOptions>
        <dashboardFilterOptions>
            <operator>equals</operator>
            <values>THIS_MONTH</values>
        </dashboardFilterOptions>
        <dashboardFilterOptions>
            <operator>equals</operator>
            <values>LAST_MONTH</values>
        </dashboardFilterOptions>
        <name>Period</name>
    </dashboardFilters>
    <dashboardGridLayout>
$componentsXml
        <numberOfColumns>12</numberOfColumns>
        <rowHeight>80</rowHeight>
    </dashboardGridLayout>
    <dashboardType>LoggedInUser</dashboardType>
    <description>Operational indicators filtered by created date.</description>
    <isGridLayout>true</isGridLayout>
    <textColor>#000000</textColor>
    <title>$Title</title>
    <titleColor>#000000</titleColor>
    <titleSize>12</titleSize>
</Dashboard>

"@
    Write-Utf8File -Path (Join-Path $root "$Folder\$DeveloperName.dashboard-meta.xml") -Content $xml
}

# ---------------------------------------------------------------------------
# Folders
# ---------------------------------------------------------------------------
New-DashboardFolder -DeveloperName 'SalesManagerDashboards' -Label 'Sales Manager Dashboards' -Groups 'SalesManagement'
New-DashboardFolder -DeveloperName 'FinanceDashboards' -Label 'Finance Dashboards' -Groups 'FinanceTeam'

# ---------------------------------------------------------------------------
# Sales Manager dashboard
# ---------------------------------------------------------------------------
$salesManagerComponents = (New-Metric 'SalesManager/AllSalesAccounts' 'Total Accounts' 'CREATED_DATE' 0 0),
    (New-Metric 'SalesManager/AllInactiveAccounts' 'Inactive Accounts' 'CREATED_DATE' 2 0 $red),
    (New-Metric 'SalesManager/AllActiveAccounts' 'Active Accounts' 'CREATED_DATE' 4 0),
    (New-Metric 'SalesManager/AccountsWithIncompleteData' 'Incomplete Records' 'CREATED_DATE' 6 0 $red),
    (New-Metric 'SalesManager/AccountsWithIntegrationErrors' 'Integration Errors' 'CREATED_DATE' 8 0 $red),
    (New-Metric 'SalesManager/PendingFinanceRequests' 'Finance Reviews' 'CREATED_DATEONLY' 10 0 $amber),
    (New-Chart 'SalesManager/AccountsByOwnerAndPurchaseStatus' 'Accounts and Purchases by User' 'Bar' 'CREATED_DATE' 0 2 6 5),
    (New-Chart 'SalesManager/AccountsByOnboardingStage' 'Accounts by Onboarding Stage' 'Donut' 'CREATED_DATE' 6 2 3 5),
    (New-Chart 'SalesManager/AccountsCreatedByDay' 'Accounts Created by Day' 'Line' 'CREATED_DATE' 9 2 3 5)
New-Dashboard -Folder 'SalesManagerDashboards' -DeveloperName 'SalesManager' -Title 'Sales Manager' -Components $salesManagerComponents

# ---------------------------------------------------------------------------
# Finance dashboard
# ---------------------------------------------------------------------------
$financeComponents = (New-Metric 'Finance/AllAccounts' 'Total Accounts' 'CREATED_DATE' 0 0),
    (New-Metric 'Finance/AccountsInFinanceReview' 'Accounts in Review' 'CREATED_DATE' 2 0 $amber),
    (New-Metric 'Finance/AllFinanceCases' 'Cases Created' 'CREATED_DATEONLY' 4 0),
    (New-Metric 'Finance/OpenFinanceCases' 'Open Cases' 'CREATED_DATEONLY' 6 0),
    (New-Metric 'Finance/ApprovedFinanceCases' 'Approved Cases' 'CREATED_DATEONLY' 8 0),
    (New-Metric 'Finance/RejectedFinanceCases' 'Rejected Cases' 'CREATED_DATEONLY' 10 0 $red),
    (New-Chart 'Finance/RequestsByUser' 'Requests by User' 'Bar' 'CREATED_DATEONLY' 0 2 4 5),
    (New-Chart 'Finance/ResolvedCasesByUser' 'Resolved Cases by User' 'Bar' 'CREATED_DATEONLY' 4 2 4 5),
    (New-Chart 'Finance/FinanceCasesByType' 'Cases by Type' 'Donut' 'CREATED_DATEONLY' 8 2 4 5),
    (New-Table 'Finance/OpenFinanceCasesList' 'Open Cases List' 'CREATED_DATEONLY' 0 7 12 5)
New-Dashboard -Folder 'FinanceDashboards' -DeveloperName 'Finance' -Title 'Finance' -Components $financeComponents

Write-Host "Dashboards generated in $root"

if ($TargetOrg) {
    Write-Host "Deploying dashboards to $TargetOrg..."
    Push-Location $projectRoot
    try {
        sf project deploy start --source-dir 'force-app/main/default/dashboards' --target-org $TargetOrg
        if ($LASTEXITCODE -ne 0) { throw "Dashboard deployment failed (exit code $LASTEXITCODE)." }
    }
    finally {
        Pop-Location
    }
}
