<#
.SYNOPSIS
    Converts the reports used by dashboard metrics into Summary reports grouped by account.

.DESCRIPTION
    Dashboard components need a grouped (Summary) source report. For each report in
    the list below this script removes the ACCOUNT.NAME detail column, removes any
    existing groupings and legacy sort settings, sets the format to Summary and adds
    a single grouping by ACCOUNT.NAME. The change is idempotent. When -TargetOrg is
    given, the updated reports are deployed to that org with the Salesforce CLI.

.PARAMETER TargetOrg
    Optional alias or username of an org already authenticated with the Salesforce CLI.

.EXAMPLE
    .\scripts\configure-dashboard-report-groupings.ps1 -TargetOrg my-sandbox
#>
param(
    [string]$TargetOrg
)

$ErrorActionPreference = 'Stop'

$projectRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
$reportRoot = Join-Path $projectRoot 'force-app\main\default\reports'
$reports = 'SalesManager/AllSalesAccounts',
    'SalesManager/AllInactiveAccounts',
    'SalesManager/AllActiveAccounts',
    'SalesManager/AccountsWithIncompleteData',
    'SalesManager/AccountsWithIntegrationErrors',
    'SalesManager/PendingFinanceRequests',
    'Finance/AllAccounts',
    'Finance/AccountsInFinanceReview',
    'Finance/AllFinanceCases',
    'Finance/OpenFinanceCases',
    'Finance/ApprovedFinanceCases',
    'Finance/RejectedFinanceCases'

$namespace = 'http://soap.sforce.com/2006/04/metadata'

foreach ($report in $reports) {
    $path = Join-Path $reportRoot "$report.report-meta.xml"
    $xml = New-Object System.Xml.XmlDocument
    $xml.Load($path)
    $manager = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
    $manager.AddNamespace('m', $namespace)

    # Remove the ACCOUNT.NAME detail column (it becomes the grouping)
    $accountColumns = $xml.SelectNodes('/m:Report/m:columns', $manager) | Where-Object {
        $_.SelectSingleNode('m:field', $manager).InnerText -ieq 'ACCOUNT.NAME'
    }
    foreach ($column in $accountColumns) {
        $column.ParentNode.RemoveChild($column) | Out-Null
    }

    $format = $xml.SelectSingleNode('/m:Report/m:format', $manager)
    $format.InnerText = 'Summary'

    # Remove existing groupings and legacy sort settings
    $existingGroupings = $xml.SelectNodes('/m:Report/m:groupingsDown', $manager)
    foreach ($grouping in $existingGroupings) {
        $grouping.ParentNode.RemoveChild($grouping) | Out-Null
    }
    $legacySortNodes = $xml.SelectNodes('/m:Report/m:sortColumn | /m:Report/m:sortOrder', $manager)
    foreach ($sortNode in $legacySortNodes) {
        $sortNode.ParentNode.RemoveChild($sortNode) | Out-Null
    }

    # Add the grouping by account name right after <format>
    $groupingsDown = $xml.CreateElement('groupingsDown', $namespace)
    $dateGranularity = $xml.CreateElement('dateGranularity', $namespace)
    $dateGranularity.InnerText = 'Day'
    $field = $xml.CreateElement('field', $namespace)
    $field.InnerText = 'ACCOUNT.NAME'
    $sortOrder = $xml.CreateElement('sortOrder', $namespace)
    $sortOrder.InnerText = 'Asc'
    $groupingsDown.AppendChild($dateGranularity) | Out-Null
    $groupingsDown.AppendChild($field) | Out-Null
    $groupingsDown.AppendChild($sortOrder) | Out-Null
    $format.ParentNode.InsertAfter($groupingsDown, $format) | Out-Null

    $settings = New-Object System.Xml.XmlWriterSettings
    $settings.Encoding = New-Object System.Text.UTF8Encoding($false)
    $settings.Indent = $true
    $settings.IndentChars = '    '
    $settings.NewLineChars = "`n"
    $settings.NewLineHandling = 'Replace'
    $writer = [System.Xml.XmlWriter]::Create($path, $settings)
    try {
        $xml.Save($writer)
    }
    finally {
        $writer.Close()
    }

    # Keep the same XML declaration and trailing newline as the generated files
    $content = [System.IO.File]::ReadAllText($path)
    $content = $content.Replace('<?xml version="1.0" encoding="utf-8"?>', '<?xml version="1.0" encoding="UTF-8"?>').TrimEnd() + "`n"
    [System.IO.File]::WriteAllText($path, $content, $settings.Encoding)
    Write-Host "Updated $report"
}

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
