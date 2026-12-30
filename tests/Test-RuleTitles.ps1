<#
.SYNOPSIS  Mgg_RuleTitle names every rule of every pack that has a rule view, with the packs installed the real way (kept tables built), on a fixture and on a demo store.
READS:  tests\HomeFixture.ps1 (and the fixtures it uses), src\Install-MggReport.ps1, tools\New-MggDemoStore.ps1 (skipped with -NoDemo), reports\*, the SQLite driver in lib\sqlite. WRITES: temp folder only.
The pack of a rule view is the report that installed it (Meta 'Report:<name>' records the view list), not text read from another view. Exit code = number of failed checks.
#>
param([switch]$NoDemo)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$DriverPath = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Runtime.psm1') -Force -DisableNameChecking
. (Join-Path $PSScriptRoot 'HomeFixture.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-rt-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'

function Test-RuleTitleStore([string]$Db, [string]$Label) {
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly
    try {
        $titles = @(Invoke-MggQuery -Store $s -Sql 'SELECT Pack, Rule, Title FROM Mgg_RuleTitle')
        $reports = @(Get-MggMetaList -Store $s -Prefix 'Report:')
        $withRules = 0; $bad = [System.Collections.Generic.List[string]]::new(); $ruleTotal = 0
        foreach ($r in $reports) {
            $pack = ([string]$r.Key).Substring(7)
            $rec = ConvertFrom-MggJsonText ([string]$r.Value) -AsHashtable
            $rv = @(@($rec['views']) | Where-Object { $_ -match '^[A-Za-z][A-Za-z0-9]*_(Rule|ActionRule)$' })
            if ($rv.Count -eq 0) { continue }
            $withRules++
            $keys = [System.Collections.Generic.HashSet[string]]::new()
            foreach ($v in $rv) { foreach ($x in @(Invoke-MggQuery -Store $s -Sql "SELECT DISTINCT CAST(Rule AS TEXT) AS Rule FROM `"$v`"")) { $null = $keys.Add([string]$x.Rule) } }
            $mine = @($titles | Where-Object { $_.Pack -ceq $pack })
            $ruleTotal += $keys.Count
            if ($keys.Count -eq 0) { $bad.Add("$pack has no rules in its rule view") }
            if (@($mine | Select-Object -ExpandProperty Rule -Unique).Count -ne $keys.Count) { $bad.Add("$pack rules=$($keys.Count) titled=$(@($mine | Select-Object -ExpandProperty Rule -Unique).Count)") }
            if (@($mine | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.Title) }).Count -gt 0) { $bad.Add("$pack has an empty title") }
        }
        Check "$Label at least 8 packs with a rule view are installed" ($withRules -ge 8) "packs with rules: $withRules"
        Check "$Label every rule of every pack has a non-empty title in Mgg_RuleTitle, the count equals the number of rules ($ruleTotal rules)" ($bad.Count -eq 0 -and $ruleTotal -gt 0 -and @($titles | Select-Object Pack, Rule -Unique).Count -ge $ruleTotal) ($bad -join '; ')
    } finally { Close-MggStore -Store $s }
}
try {
    $db = Join-Path $tmp 'fx.db'
    New-HomeFixture -Path $db -DriverPath $DriverPath
    $cfg = Join-Path $tmp 'mgg.json'
    @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    foreach ($p in 'licences', 'apps', 'mailboxes', 'identity', 'sites', 'rooms', 'retention', 'groups', 'service') {
        $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $p 2>&1 | Out-String
        Check "install $p the real way (exit 0)" ($LASTEXITCODE -eq 0) $o
    }
    Test-RuleTitleStore $db 'fixture:'
    if (-not $NoDemo) {
        $demo = Join-Path $tmp 'demo.db'
        $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $demo -Scale 0.5 2>&1 | Out-String
        Check 'the demo store is built' ($LASTEXITCODE -eq 0 -and (Test-Path $demo)) $o
        if (Test-Path $demo) { Test-RuleTitleStore $demo 'demo store:' }
    }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-RuleTitles: $script:pass passed, $script:fail failed"
exit $script:fail
