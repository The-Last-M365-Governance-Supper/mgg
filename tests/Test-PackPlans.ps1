<#
.SYNOPSIS  Structural guard against a join that cannot use a join-key index (the scale finding: installs grew about 50x for 5x rows when a view joined
           Entra_User_Current on `u.Id = x` without COLLATE NOCASE, so the planner read every current user for every row).
           For every pack that has a fixture (sites, groups, identity, mailboxes, retention, rooms, service, apps): builds the fixture, gives every feed the join-key
           indexes its collector header declares (what the runner does), installs the pack, and checks the EXPLAIN QUERY PLAN of EVERY view of the pack (the views
           in its views.sql and the <Name>__src of its kept views).
           THE RULE: no step that is not the first of its loop may search a landing table T by IX_T_Load (_LoadId=?) alone while T has a join-key index
           (IX_T_Key_*), or scan an IX_T_Key_* index: that reads the whole current load of T for every outer row, and the key index was there to avoid exactly that. Nothing is listed by hand:
           a new view, or a new join in an old one, is checked the day it exists. (A table with no key index, such as a short lookup list, is not covered.)
           The fixture of a pack lands little data, so the planner has little to choose from, but it still takes a usable key index in preference to the load index.
READS:  reports\*, collectors\*.ps1 headers, tests\*Fixture.ps1, the SQLite driver in lib\sqlite.   WRITES: a temporary folder under $env:TEMP, removed at the end.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh.
#>
[CmdletBinding()]
param([string]$DriverPath, [string[]]$Pack)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$Pack = @($Pack | ForEach-Object { $_ -split "," } | Where-Object { $_ })
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
foreach ($f in 'SiteFixture', 'GroupFixture', 'IdentityFixture', 'MailboxFixture', 'RetentionFixture', 'RoomFixture', 'ServiceFixture', 'AppsFixture', 'PowerBiFixture') { . (Join-Path $PSScriptRoot "$f.ps1") }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-plans-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$sw = [Diagnostics.Stopwatch]::StartNew()

$packs = [ordered]@{
    sites     = { param($db) New-SiteFixture -Path $db -Loads 2 -DriverPath $DriverPath -Exposure }
    groups    = { param($db) New-GroupFixture -Path $db -Loads 2 -DriverPath $DriverPath }
    identity  = { param($db) New-IdentityFixture -Path $db -Loads 2 -DriverPath $DriverPath }
    mailboxes = { param($db) New-MailboxFixture -Path $db -Loads 2 -DriverPath $DriverPath }
    retention = { param($db) New-RetentionFixture -Path $db -Loads 2 -DriverPath $DriverPath }
    rooms     = { param($db) New-RoomFixture -Path $db -Loads 2 -DriverPath $DriverPath }
    service   = { param($db) New-ServiceFixture -Path $db -Loads 2 -DriverPath $DriverPath }
    apps      = { param($db) New-AppsFixture -Path $db -Loads 2 -DriverPath $DriverPath }
    powerbi   = { param($db) New-PowerBiFixture -Path $db -DriverPath $DriverPath }
}
function Add-HeaderIndexes([string]$Db) {
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath
    try {
        foreach ($f in @(Get-MggFeed -Store $s)) {
            $cf = Join-Path $root "collectors\$($f.Name).ps1"
            if (-not (Test-Path -LiteralPath $cf)) { continue }
            $c = Read-MggCollectorFile -Path $cf
            $own = @($c.Indexes | Where-Object { $_ -and $_.Table -in @($c.Tables) })
            if ($own.Count -eq 0) { continue }
            $null = Invoke-MggNonQuery -Store $s -Sql 'UPDATE Feed SET Indexes = @i WHERE Name = @n' -Parameters @{ i = (ConvertTo-MggIndexText -Tables $c.Tables -Indexes $own); n = $f.Name }
            $null = Sync-MggIndexes -Store $s -Feed $f.Name -Analyze
        }
    } finally { Close-MggStore -Store $s }
}
function Get-RuleHits($Store, [string]$View, $KeyedTables) {
    $hits = [System.Collections.Generic.List[string]]::new(); $seen = @{}
    foreach ($r in @(Invoke-MggQuery -Store $Store -Sql "EXPLAIN QUERY PLAN SELECT * FROM `"$View`"")) {
        $d = [string]$r.detail; $par = [int]$r.parent
        if ($d -match '^(SCALAR|CORRELATED|LIST|MATERIALIZE|CO-ROUTINE|MULTI-INDEX|COMPOUND|UNION|USE TEMP)') { continue }
        $first = -not $seen.ContainsKey($par); $seen[$par] = 1
        if ($first) { continue }
        if ($d -match 'USING (?:COVERING )?INDEX IX_(\w+)_Load \(_LoadId=\?\)' -and $KeyedTables.ContainsKey($Matches[1])) { $hits.Add($d) }
        elseif ($d -match '^SCAN .*USING (?:COVERING )?INDEX IX_(\w+?)_Key_') { $hits.Add($d) }       # the whole key index read for every outer row (a comparison the index cannot answer)
    }
    $hits
}
try {
    foreach ($name in $packs.Keys) {
        if ($Pack -and $name -notin $Pack) { continue }
        $db = Join-Path $tmp "$name.db"
        & $packs[$name] $db
        Add-HeaderIndexes $db
        $cfg = Join-Path $tmp "$name.json"
        @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
        $o = & pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $cfg -Report $name 2>&1 | Out-String
        Check "P0 $name : the pack installs on its fixture with the collectors' indexes" ($LASTEXITCODE -eq 0) $o
        $sql = [IO.File]::ReadAllText((Join-Path $root "reports\$name\views.sql"))
        $views = @([regex]::Matches($sql, '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
        $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
        try {
            $keyed = @{}
            foreach ($r in @(Invoke-MggQuery -Store $s -Sql "SELECT tbl_name FROM sqlite_master WHERE type = 'index' AND name LIKE 'IX\_%\_Key\_%' ESCAPE '\'")) { $keyed[[string]$r.tbl_name] = 1 }
            $bad = [System.Collections.Generic.List[string]]::new(); $n = 0
            foreach ($v in $views) {
                foreach ($t in @($v, "${v}__src")) {
                    if (@(Invoke-MggQuery -Store $s -Sql "SELECT 1 FROM sqlite_master WHERE type = 'view' AND name = @n" -Parameters @{ n = $t }).Count -eq 0) { continue }
                    $n++
                    foreach ($h in (Get-RuleHits $s $t $keyed)) { $bad.Add("$t :: $h") }
                }
            }
            Check "P1 $name : $n views checked, none reads a keyed landing table by its load index inside a loop" ($bad.Count -eq 0 -and $n -gt 0) ($bad -join ' | ')
        } finally { Close-MggStore -Store $s }
    }
    if (-not $Pack -or 'sites' -in $Pack) {
        # P2 the rule is able to fail: the three sites views as they were (u.Id = x without COLLATE NOCASE) are caught
        $s = Open-MggStore -Path (Join-Path $tmp 'sites.db') -DriverPath $DriverPath
        try {
            $null = Invoke-MggNonQuery -Store $s -Sql 'DROP VIEW IF EXISTS Probe_Bad'
            $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Probe_Bad AS SELECT o.ObjectId, u.Id FROM Spo_SiteOwner_Current o LEFT JOIN Entra_User_Current u ON u.Id = o.ObjectId'
            $keyed = @{ Entra_User = 1 }
            Check 'P2 the rule catches a join of Entra_User_Current without COLLATE NOCASE' ((Get-RuleHits $s 'Probe_Bad' $keyed).Count -gt 0)
            $null = Invoke-MggNonQuery -Store $s -Sql 'DROP VIEW Probe_Bad'
            $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Probe_Good AS SELECT o.ObjectId, u.Id FROM Spo_SiteOwner_Current o LEFT JOIN Entra_User_Current u ON u.Id = o.ObjectId COLLATE NOCASE'
            Check 'P3 and passes the same join with COLLATE NOCASE' ((Get-RuleHits $s 'Probe_Good' $keyed).Count -eq 0)
            $null = Invoke-MggNonQuery -Store $s -Sql 'DROP VIEW Probe_Good'
        } finally { Close-MggStore -Store $s }
    }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("Test-PackPlans: {0} passed, {1} failed ({2:N0} s)" -f $script:pass, $script:fail, $sw.Elapsed.TotalSeconds)
exit $script:fail
