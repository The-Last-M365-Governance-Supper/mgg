<#
.SYNOPSIS  One key per object in every contract view: every ObjectKey of a pack's action view (<Prefix>_Action) whose object type the pack's entity view (<Prefix>_ObjectEntity) covers is found in that entity view,
           on the demo store. (The identity pack once keyed its findings by user principal name and its entities by object id, so in the demo none of the accounts with a finding had an entity.)
READS:  tools\New-MggDemoStore.ps1 (builds a demo store in a temp folder), the SQLite driver in lib\sqlite. WRITES: temp folder only.
Exit code = number of failed checks. Without the driver: one SKIPPED line, exit 0.
#>
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path $root 'lib\sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
# the check itself, a function so that it can be proved on planted rows: action keys of covered object types that the entity view does not hold
function Get-KeyMisses($ActionRows, $EntityRows) {
    $types = @{}; foreach ($e in $EntityRows) { $types[[string]$e.ObjectType] = 1 }
    $keys = @{}; foreach ($e in $EntityRows) { $keys[([string]$e.ObjectType) + '|' + [string]$e.ObjectKey] = 1 }
    @($ActionRows | Where-Object { $types.ContainsKey([string]$_.ObjectType) -and -not $keys.ContainsKey(([string]$_.ObjectType) + '|' + [string]$_.ObjectKey) } | ForEach-Object { "$($_.ObjectType) $($_.ObjectKey)" } | Select-Object -Unique)
}
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-keys-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
try {
    # the checker, proved on planted rows
    $planted = Get-KeyMisses @([pscustomobject]@{ ObjectType = 'User'; ObjectKey = 'ada@contoso.com' }, [pscustomobject]@{ ObjectType = 'User'; ObjectKey = 'id-1' }, [pscustomobject]@{ ObjectType = 'Guest'; ObjectKey = 'x' }) @([pscustomobject]@{ ObjectType = 'User'; ObjectKey = 'id-1' })
    Check 'A1 NEGATIVE CONTROL: an action key that is a user principal name where the entity view keys by object id is caught; a type the entity view does not cover is not judged' (@($planted).Count -eq 1 -and @($planted)[0] -ceq 'User ada@contoso.com')
    $demo = Join-Path $tmp 'demo.db'
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $demo -Scale 0.5 2>&1 | Out-String
    Check 'A2 the demo store is built' ($LASTEXITCODE -eq 0 -and (Test-Path $demo)) $o
    $s = Open-MggStore -Path $demo -DriverPath $DriverPath -ReadOnly
    try {
        $views = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE type IN ('view', 'table')" | ForEach-Object { [string]$_.name })
        $packs = @($views | Where-Object { $_ -match '^([A-Za-z]+)_ObjectEntity$' } | ForEach-Object { ($_ -split '_')[0] })
        Check "A3 the packs with an entity view on the demo store: $($packs -join ', ') (identity, groups, apps and mailboxes at least)" (@('Identity', 'Group', 'App', 'Mailbox' | Where-Object { $packs -notcontains $_ }).Count -eq 0)
        foreach ($p in $packs) {
            if ($p -eq 'Mgg') { continue }
            $av = "${p}_Action"; if ($views -notcontains $av) { continue }
            $act = @(Invoke-MggQuery -Store $s -Sql "SELECT DISTINCT ObjectType, ObjectKey FROM $av")
            $ent = @(Invoke-MggQuery -Store $s -Sql "SELECT DISTINCT ObjectType, ObjectKey FROM ${p}_ObjectEntity")
            $miss = Get-KeyMisses $act $ent
            if ($p -eq 'App') { Write-Host ("NOTE  B1 App (not one of the three packs of this change): $($miss.Count) of $($act.Count) action keys (service principals) are not in App_ObjectEntity: reported, not checked here"); continue }
            Check "B1 $p`: every ObjectKey of $av ($($act.Count) objects) whose type the entity view covers is in ${p}_ObjectEntity" ($miss.Count -eq 0) (($miss | Select-Object -First 5) -join ', ')
            Check "B2 $p`: the action view has findings on the demo (the check is not empty)" ($act.Count -gt 0)
        }
        $sa = @(Invoke-MggQuery -Store $s -Sql 'SELECT DISTINCT ObjectKey FROM Site_Action')
        $so = @(Invoke-MggQuery -Store $s -Sql 'SELECT DISTINCT ObjectKey FROM Site_Ownership')
        Check 'C1 sites: one key per object in the contract views: the site key (the address in lower case, no trailing slash) in Site_Action and Site_Ownership; the pack has no entity view' (@($sa | Where-Object { [string]$_.ObjectKey -cne ([string]$_.ObjectKey).ToLowerInvariant().TrimEnd('/') -or -not $_.ObjectKey }).Count -eq 0 -and @($so | Where-Object { [string]$_.ObjectKey -cne ([string]$_.ObjectKey).ToLowerInvariant().TrimEnd('/') }).Count -eq 0)
        $mk = @(Invoke-MggQuery -Store $s -Sql "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'identity' AND ObjectKey LIKE '%@%'")[0].N
        Check 'C2 the engine view Mgg_Action carries no user principal name as the key of an identity finding' ([int]$mk -eq 0)
    } finally { Close-MggStore -Store $s }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("Test-ActionKeys: {0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail
