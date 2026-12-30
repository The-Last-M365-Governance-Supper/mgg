<#
.SYNOPSIS  Tests that a store from before the Soft column of Mgg_RuleFeed (schema 13) is upgraded from every earlier shape: a store that never had the table (before schema 11),
           a store that has the table without the column, and a store that already has it (the upgrade runs twice and changes nothing). After each, the column exists and Mgg_RuleState computes.
READS:  src\*, the SQLite driver in lib\sqlite.
WRITES: temporary databases under $env:TEMP, removed at the end. Never store\, logs\ or config\mgg.json. No tenant call.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
foreach ($m in 'Mgg.Http', 'Mgg.Store') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-upgsoft-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
try {
    # shape name -> the SQL that turns a current store into that old shape, and the schema version it carries
    $shapes = [ordered]@{
        'never had the table (schema 10)' = @{ Version = 10; Sql = @('DROP VIEW IF EXISTS Mgg_RuleState', 'DROP TABLE Mgg_RuleFeed'); Rows = $false }
        'table without Soft (schema 12)'  = @{ Version = 12; Sql = @('DROP VIEW IF EXISTS Mgg_RuleState', 'DROP TABLE Mgg_RuleFeed', 'CREATE TABLE Mgg_RuleFeed (Pack TEXT NOT NULL, Rule TEXT NOT NULL, Clause INTEGER NOT NULL DEFAULT 0, Feed TEXT NOT NULL, PRIMARY KEY (Pack, Rule, Clause, Feed))', "INSERT INTO Mgg_RuleFeed (Pack, Rule, Clause, Feed) VALUES ('p', 'r1', 0, 'f1')"); Rows = $true }
    }
    $n = 0
    $codeVersion = [int](([IO.File]::ReadAllLines((Join-Path $root 'src\sql\schema.version')) | Where-Object { $_ -match '^Version=' }) -replace '\D', '')
    foreach ($name in $shapes.Keys) {
        $n++; $sh = $shapes[$name]; $db = Join-Path $tmp "s$n.db"
        $s = Open-MggStore -Path $db -DriverPath $DriverPath
        try {
            foreach ($q in $sh.Sql) { $null = Invoke-MggNonQuery -Store $s -Sql $q }
            $null = Invoke-MggNonQuery -Store $s -Sql "UPDATE Meta SET Value = '$($sh.Version)' WHERE Key = 'SchemaVersion'"
        } finally { Close-MggStore -Store $s }
        $ok = $true; $msg = ''
        try { $s = Open-MggStore -Path $db -DriverPath $DriverPath } catch { $ok = $false; $msg = $_.Exception.Message }
        Check "$name`: opening it upgrades in place" $ok $msg
        if (-not $ok) { continue }
        try {
            $cols = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM pragma_table_info('Mgg_RuleFeed')" | ForEach-Object { [string]$_.name })
            Check "$name`: Mgg_RuleFeed has the Soft column" ($cols -contains 'Soft') ($cols -join ',')
            Check "$name`: the store is at the code's schema version" ([int]@(Invoke-MggQuery -Store $s -Sql 'SELECT Value FROM Meta WHERE Key = ''SchemaVersion''')[0].Value -eq $codeVersion)
            if ($sh.Rows) {
                $r = @(Invoke-MggQuery -Store $s -Sql 'SELECT State FROM Mgg_RuleState WHERE Pack = ''p'' AND Rule = ''r1''')
                Check "$name`: the kept row is hard (Soft 0) and its rule state computes (Not collected, no load)" ($r.Count -eq 1 -and $r[0].State -eq 'Not collected') (($r | ConvertTo-Json -Compress))
            }
            $null = Invoke-MggNonQuery -Store $s -Sql "INSERT OR REPLACE INTO Mgg_RuleFeed (Pack, Rule, Clause, Feed, Soft) VALUES ('p', 'r2', 0, 'f2', 1)"
            $r2 = @(Invoke-MggQuery -Store $s -Sql 'SELECT State FROM Mgg_RuleState WHERE Pack = ''p'' AND Rule = ''r2''')
            Check "$name`: a soft feed with no load makes its rule Partial" ($r2.Count -eq 1 -and $r2[0].State -eq 'Partial') (($r2 | ConvertTo-Json -Compress))
        } finally { Close-MggStore -Store $s }
        # again: the upgrade is safe to run twice (the version is put back and the store is opened again)
        $ok2 = $true; $msg2 = ''
        try {
            $s = Open-MggStore -Path $db -DriverPath $DriverPath
            try {
                $null = Invoke-MggNonQuery -Store $s -Sql "UPDATE Meta SET Value = '$($sh.Version)' WHERE Key = 'SchemaVersion'"
            } finally { Close-MggStore -Store $s }
            $s = Open-MggStore -Path $db -DriverPath $DriverPath
            try {
                $cols = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM pragma_table_info('Mgg_RuleFeed')" | ForEach-Object { [string]$_.name })
                $ok2 = (@($cols | Where-Object { $_ -eq 'Soft' }).Count -eq 1) -and @(Invoke-MggQuery -Store $s -Sql 'SELECT 1 FROM Mgg_RuleFeed WHERE Rule = ''r2''').Count -eq 1
            } finally { Close-MggStore -Store $s }
        } catch { $ok2 = $false; $msg2 = $_.Exception.Message }
        Check "$name`: running the upgrade again changes nothing and loses nothing" $ok2 $msg2
    }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "Test-UpgradeRuleFeedSoft: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
