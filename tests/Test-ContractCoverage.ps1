<#
.SYNOPSIS  Which pack feeds which contract (docs\reports.md, "Which pack feeds which contract"): the table in the document equals the views that every reports\<pack>\views.sql defines
           (<Prefix>_Action, <Prefix>_Ownership, <Prefix>_ObjectEntity), pack by pack, and every contract that a pack does not offer has a reason in the document.
           Controls: a planted pack view makes the comparison fail, a row taken out of the table is found, a "no" without a reason is found.
READS:  reports\*\views.sql, docs\reports.md. WRITES: nothing. Exit code = number of failed checks. Plain pwsh, no Pester, no store needed.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

function Get-Actual([string]$Text) {
    $f = [ordered]@{ Action = 0; Ownership = 0; ObjectEntity = 0 }
    foreach ($k in 'Action', 'Ownership', 'ObjectEntity') { if ([regex]::IsMatch($Text, "(?m)^CREATE VIEW [A-Za-z]+_$k AS")) { $f[$k] = 1 } }
    $f
}
function Get-Table([string]$Doc) {
    $t = [ordered]@{}
    $i = $Doc.IndexOf('### Which pack feeds which contract'); if ($i -lt 0) { return $t }
    $sec = $Doc.Substring($i); $j = $sec.IndexOf("`n### ", 10); if ($j -gt 0) { $sec = $sec.Substring(0, $j) }
    foreach ($m in [regex]::Matches($sec, '(?m)^\|\s*([a-z]+)\s*\|\s*(yes|no)\s*\|\s*(yes|no)\s*\|\s*(yes|no)\s*\|(.*)\|\s*$')) {
        $t[$m.Groups[1].Value] = [ordered]@{ Action = [int]($m.Groups[2].Value -eq 'yes'); Ownership = [int]($m.Groups[3].Value -eq 'yes'); ObjectEntity = [int]($m.Groups[4].Value -eq 'yes'); Why = $m.Groups[5].Value.Trim() }
    }
    $t
}
function Compare-Coverage($Actual, $Table) {
    $b = [System.Collections.Generic.List[string]]::new()
    foreach ($p in $Actual.Keys) {
        if (-not $Table.Contains($p)) { $b.Add("$p has no row in the table"); continue }
        foreach ($k in 'Action', 'Ownership', 'ObjectEntity') {
            if ($Actual[$p][$k] -ne $Table[$p][$k]) { $b.Add("$p $k`: the views say $($Actual[$p][$k]), the table says $($Table[$p][$k])") }
            if ($Table[$p][$k] -eq 0 -and -not $Table[$p].Why) { $b.Add("$p does not offer $k and gives no reason") }
        }
    }
    foreach ($p in $Table.Keys) { if (-not $Actual.Contains($p)) { $b.Add("the table names $p, which has no reports folder") } }
    , $b
}
$actual = [ordered]@{}
foreach ($d in Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Directory | Sort-Object Name) {
    $v = Join-Path $d.FullName 'views.sql'
    $actual[$d.Name] = if (Test-Path -LiteralPath $v) { Get-Actual ([IO.File]::ReadAllText($v)) } else { [ordered]@{ Action = 0; Ownership = 0; ObjectEntity = 0 } }
}
$table = Get-Table ([IO.File]::ReadAllText((Join-Path $root 'docs\reports.md')))
# the engine folder has dashboards only; it is not a pack that feeds a contract and has no row
$actual.Remove('engine')
$b = Compare-Coverage $actual $table
Check "A1 the table of docs\reports.md equals the views of the $($actual.Count) packs (Action, Ownership, ObjectEntity)" ($b.Count -eq 0 -and $table.Count -ge 10) ($b -join '; ')
foreach ($p in 'apps', 'groups', 'licences', 'retention', 'service', 'home') { Check "A2 $p is in the table" $table.Contains($p) }
Check 'A3 every contract a pack of the scope does not offer has a reason, and the reasons of licences, retention and service say why' (@('licences', 'retention', 'service') | Where-Object { $table[$_].Why.Length -gt 80 }).Count -eq 3
$thin = @($table.Keys | Where-Object { ($table[$_].Action + $table[$_].Ownership + $table[$_].ObjectEntity) -lt 3 -and ($table[$_].Why.Length -lt 40 -or $table[$_].Why -match '(?i)not edited|another branch|to be written') })
Check 'A4 no row of the table puts its reason off: every pack that does not offer a contract says why in its own row' ($thin.Count -eq 0) ($thin -join ', ')
$planted = [ordered]@{}; foreach ($k in $actual.Keys) { $planted[$k] = [ordered]@{} + $actual[$k] }; $planted['service']['Ownership'] = 1
Check 'C1 control: a pack that starts to offer an ownership view without the table being changed is found' ((Compare-Coverage $planted $table).Count -eq 1)
$cut = [ordered]@{}; foreach ($k in $table.Keys) { if ($k -ne 'retention') { $cut[$k] = $table[$k] } }
Check 'C2 control: a pack with no row is found' ((Compare-Coverage $actual $cut).Count -eq 1)
$noWhy = [ordered]@{}; foreach ($k in $table.Keys) { $noWhy[$k] = [ordered]@{} + $table[$k] }; $noWhy['service']['Why'] = ''
Check 'C3 control: a "no" without a reason is found' ((Compare-Coverage $actual $noWhy).Count -ge 2)
Write-Host ''
Write-Host "Test-ContractCoverage: $script:pass passed, $script:fail failed"
exit $script:fail
