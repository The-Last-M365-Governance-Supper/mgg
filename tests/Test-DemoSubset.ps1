<#
.SYNOPSIS  The demo builder with a subset of packs (the example in its help and in docs\demo-store.md, and one single-pack build) ends with exit 0 and no FAILED line; the compact step has a labelled failure when the store is write-locked.
READS:  tools\New-MggDemoStore.ps1, tools\lib\Demo*.ps1, docs\demo-store.md, the SQLite driver in lib\sqlite.
WRITES: temporary stores under $env:TEMP, removed at the end. Invented data only. Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. About 2 minutes.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-dsub-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmp
$builder = Join-Path $root 'tools\New-MggDemoStore.ps1'
try {
    # the example of the help and of docs\demo-store.md, as written (only the output path differs)
    $doc = [IO.File]::ReadAllText((Join-Path $root 'docs\demo-store.md')); $help = [IO.File]::ReadAllText($builder)
    Check 'D0 the example "-Data Sites -Report sites,retention" is in the builder help and in docs\demo-store.md' ($doc -match '-Data Sites -Report sites,retention' -and $help -match '-Data Sites -Report sites,retention')
    $o1 = & pwsh -NoProfile -File $builder -Data Sites -Report 'sites,retention' -Output (Join-Path $tmp 'sites.db') 2>&1 | Out-String; $c1 = $LASTEXITCODE
    Check 'D1 the documented example (no groups pack) ends with exit 0, no FAILED line, and says the observe-mode rule was skipped' ($c1 -eq 0 -and $o1 -notmatch 'FAILED' -and $o1 -match 'groups pack is not installed') "exit $c1`n$o1"
    $o2 = & pwsh -NoProfile -File $builder -Data Identity -Report identity -Output (Join-Path $tmp 'one.db') 2>&1 | Out-String; $c2 = $LASTEXITCODE
    Check 'D2 a single-pack build (identity) ends with exit 0 and no FAILED line' ($c2 -eq 0 -and $o2 -notmatch 'FAILED') "exit $c2`n$o2"
    Check 'D2 NC the builder reads Group_Action only when it exists (the old line is gone)' (([IO.File]::ReadAllText((Join-Path $root 'tools\lib\DemoFindingLoop.ps1')) -split "`n" | Where-Object { $_ -match 'FROM Group_Action' -and $_ -notmatch 'haveGroups' }).Count -eq 0)

    # the compact step with a held write lock
    foreach ($m in 'Mgg.Runtime', 'Mgg.Store') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
    . (Join-Path $root 'tools\lib\DemoCore.ps1')
    $db = Join-Path $tmp 'lock.db'
    $a = Open-MggStore -Path $db -DriverPath $DriverPath; Close-MggStore -Store $a
    $okOut = (Invoke-DemoCompact -Path $db -DriverPath $DriverPath 6>&1 | Out-String)
    Check 'D3 NC without a lock the compact step succeeds and prints no FAILED' ($okOut -match 'True' -and $okOut -notmatch 'FAILED') $okOut
    $holder = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        $null = Invoke-MggNonQuery -Store $holder -Sql 'BEGIN IMMEDIATE'
        $lines = @(Invoke-DemoCompact -Path $db -DriverPath $DriverPath 6>&1)
        $text = ($lines | Out-String)
        Check 'D3 a held write lock: the compact step returns false and prints one labelled "FAILED checkpoint and vacuum: ..." line, no raw error block' (($lines | Where-Object { $_ -is [bool] -and $_ -eq $false }).Count -eq 1 -and @($text -split "`n" | Where-Object { $_ -match '^FAILED checkpoint and vacuum: .+' }).Count -eq 1 -and $text -notmatch 'At line:|ErrorRecord|CategoryInfo|ScriptStackTrace') $text
        $null = Invoke-MggNonQuery -Store $holder -Sql 'ROLLBACK'
    } finally { Close-MggStore -Store $holder }
    Check 'D3 the builder counts that failure (exit 1) and still prints its summary: it calls Invoke-DemoCompact, counts $bad, and exits on $bad' ($help -match 'if \(-not \(Invoke-DemoCompact' -and $help -match '\$bad\+\+' -and $help -match 'exit \(\[int\]\(\$bad -gt 0\)\)' -and $help.IndexOf('Invoke-DemoCompact -Path') -lt $help.IndexOf('built in {2:N0} s'))
}
catch { Check 'test run aborted' $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" }
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "`nTest-DemoSubset: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
