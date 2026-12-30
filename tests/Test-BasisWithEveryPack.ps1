<#
.SYNOPSIS  Installing ONE pack alone leaves the store with the basis tables every tile asks (Mgg_ViewBasis, Mgg_ViewFeedState, Mgg_PackFreshnessKept, Mgg_RuleStateKept): the engine's contract with every pack, not a feature of the home page.
READS:  reports\<pack>\views.sql and grafana\*.json of the packs below, src\Install-MggReport.ps1, tools\Test-MggDashboardsOnSqlite.ps1, the SQLite driver in lib\sqlite and (for the tile queries) the sqlite3 command line named by $env:MGG_SQLITE_CLI.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. The store starts EMPTY (schema only): no feed has run, so every tile is "not collected", and the queries must still run.
For each pack installed alone (service: small; groups: medium; apps: large; copilot: its views read the licence views, its fixture needed special handling) it checks that
  - the four tables exist and Mgg_ViewBasis has a row for every non-engine view of the pack (a kept view is a table and has its row too), each saying 'not collected' or 'complete' for what it is, never a missing row;
  - Mgg_ViewFeedState has rows for the feeds of the pack, Mgg_PackFreshnessKept has the pack, and no view of the pack is without a basis row;
  - every query of the hand-made dashboards of the pack runs on the command line (tools\Test-MggDashboardsOnSqlite.ps1 -Only '<pack>-*') with no "no such table" in its output;
  - installing a second pack gives rows for both packs, and installing the first pack again keeps the rows of both (nothing is removed).
Without the driver: one SKIPPED line, exit 0. Without $env:MGG_SQLITE_CLI the tile queries are not run (listed as SKIPPED). Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath, [string]$SqliteCli = $env:MGG_SQLITE_CLI)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking -Global
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-basispack-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$tool = Join-Path $root 'tools\Test-MggDashboardsOnSqlite.ps1'
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function New-Cfg([string]$Name) {
    $dir = Join-Path $tmp $Name; $null = New-Item -ItemType Directory -Force -Path $dir
    $db = Join-Path $dir 'mgg.db'; $cfg = Join-Path $dir 'mgg.json'
    $s0 = Open-MggStore -Path $db -DriverPath $DriverPath; Close-MggStore -Store $s0       # an empty store: the schema, no pack, no feed
    @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $dir 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    [pscustomobject]@{ Db = $db; Cfg = $cfg }
}
function Install($c, [string]$Pack) { $o = & pwsh -NoProfile -File $installer -ConfigPath $c.Cfg -Report $Pack 2>&1 | Out-String; [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o } }
function Get-PackViews([string]$Pack) { @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root "reports\$Pack\views.sql")), '(?im)^\s*CREATE\s+VIEW\s+([A-Za-z_][A-Za-z0-9_]*)') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -notmatch '^(?i)mgg_' }) }
function Get-BasisViews($c, [string]$Pack) { @((Q $c.Db "SELECT [View] FROM Mgg_ViewBasis WHERE Pack = '$Pack'") | ForEach-Object { [string]$_.View }) }
try {
    foreach ($pack in 'service', 'groups', 'apps', 'copilot') {
        $c = New-Cfg $pack
        $r = Install $c $pack
        Check "$pack installs alone on an empty store" ($r.Code -eq 0) $r.Output
        $tabs = @((Q $c.Db "SELECT name FROM sqlite_master WHERE name IN ('Mgg_ViewBasis','Mgg_ViewFeedState','Mgg_PackFreshnessKept','Mgg_RuleStateKept') AND type IN ('table','view')") | ForEach-Object { [string]$_.name })
        Check "$pack alone: the four basis tables exist" ($tabs.Count -eq 4) ($tabs -join ',')
        $want = @(Get-PackViews $pack)
        $have = @(try { Get-BasisViews $c $pack } catch { })
        $missing = @($want | Where-Object { $have -notcontains $_ })
        Check "$pack alone: Mgg_ViewBasis has a row for every view of the pack ($($want.Count) views)" ($want.Count -gt 0 -and $missing.Count -eq 0) ("missing: " + ($missing -join ','))
        $bad = @(try { (Q $c.Db "SELECT [View], Basis FROM Mgg_ViewBasis WHERE Pack = '$pack' AND Basis NOT IN ('complete','partial','not collected')") } catch { , 'x' })
        Check "$pack alone: every basis row says complete, partial or not collected" ($bad.Count -eq 0)
        # nothing was loaded, so a view that rests on a feed is not collected: no row of the pack may claim 'complete' for a feed that has no load
        $lie = @(try { (Q $c.Db "SELECT [View] FROM Mgg_ViewBasis WHERE Pack = '$pack' AND Basis = 'complete' AND MainFeed <> ''") } catch { , 'x' })
        Check "$pack alone: no view with a main feed claims 'complete' on a store where no feed ran" ($lie.Count -eq 0) (@($lie | ForEach-Object { $_.View }) -join ',')
        $pf = @(try { (Q $c.Db "SELECT Pack FROM Mgg_PackFreshnessKept WHERE Pack = '$pack'") } catch { })
        Check "$pack alone: Mgg_PackFreshnessKept holds the pack" ($pf.Count -gt 0)
        $fs = @(try { (Q $c.Db "SELECT 1 FROM Mgg_ViewFeedState WHERE Pack = '$pack'") } catch { })
        Check "$pack alone: Mgg_ViewFeedState holds the feeds of the pack" ($fs.Count -gt 0)
        if ($SqliteCli) {
            $o = & pwsh -NoProfile -File $tool -Database $c.Db -SqliteCli $SqliteCli -Only "$pack-*" 2>&1 | Out-String
            Check "$pack alone: every query of its hand-made dashboards runs, no 'no such table'" ($LASTEXITCODE -eq 0 -and $o -notmatch 'no such table' -and $o -match 'dashboards [1-9]') $o
        }
        else { Write-Host "SKIPPED  $pack tile queries (no `$env:MGG_SQLITE_CLI)" }
    }

    # two packs, either order, then the first again: the rows of both stay, the rows of the one installed again are refreshed
    $c = New-Cfg 'order'
    foreach ($p in 'groups', 'service', 'groups') { $null = Install $c $p }
    $a = @(Get-BasisViews $c 'groups'); $b = @(Get-BasisViews $c 'service')
    Check 'two packs and the first again: Mgg_ViewBasis has the rows of both' ($a.Count -ge @(Get-PackViews 'groups').Count -and $b.Count -ge @(Get-PackViews 'service').Count) "groups=$($a.Count) service=$($b.Count)"
    $dup = @((Q $c.Db "SELECT Pack, [View], COUNT(*) AS n FROM Mgg_ViewBasis GROUP BY Pack, [View] HAVING COUNT(*) > 1"))
    Check 'no view has two basis rows' ($dup.Count -eq 0)
    $c2 = New-Cfg 'order2'
    foreach ($p in 'service', 'groups') { $null = Install $c2 $p }
    $a2 = @(Get-BasisViews $c2 'groups'); $b2 = @(Get-BasisViews $c2 'service')
    Check 'the other order gives the same rows' (($a2 | Sort-Object) -join ',' -eq (($a | Sort-Object) -join ',') -and ($b2 | Sort-Object) -join ',' -eq (($b | Sort-Object) -join ','))
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("{0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail
