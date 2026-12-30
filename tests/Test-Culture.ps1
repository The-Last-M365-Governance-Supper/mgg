<#
.SYNOPSIS  The engine gives the same dates and numbers on every machine: th-TH (Buddhist calendar, year 2569), ar-SA (Hijri calendar), de-DE (decimal comma), it-IT (":" is not the time separator there).
READS: src\lib\Mgg.Store.psm1 (Set-MggDemoMarker), collectors\graph-room-schedule.ps1 through tests\Test-RoomCollectors.ps1 -Culture, tools\lib\GrafanaInterpolation.ps1 is not involved.
WRITES: a temporary store under $env:TEMP, removed at the end. No network. Exit code = number of failed checks. Without the SQLite driver: one SKIPPED line, exit 0.
Each culture is applied to a fresh pwsh process (so nothing is cached), and the output of the functions is compared with the invariant one.
#>
[CmdletBinding()]
param([string]$Probe, [string]$Culture)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
if ($Probe) {
    # child mode: under -Culture, print what the engine's functions make of a fixed instant
    [Globalization.CultureInfo]::CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo($Culture); [Globalization.CultureInfo]::CurrentUICulture = [Globalization.CultureInfo]::CurrentCulture
    Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
    Import-Module (Join-Path $root 'src\lib\Mgg.StoreCommon.psm1') -Force -DisableNameChecking
    $db = Join-Path ([IO.Path]::GetTempPath()) ('mgg-culture-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.db')
    $s = Open-MggStore -Path $db -DriverPath $driver
    try {
        Set-MggDemoMarker -Store $s -Generator 'culture-test'
        $m = Get-MggDemoMarker -Store $s
        "marker.builtUtc=$($m.BuiltUtc)"
    } finally { Close-MggStore -Store $s; foreach ($x in '', '-wal', '-shm') { Remove-Item -LiteralPath "$db$x" -Force -ErrorAction SilentlyContinue } }
    $t = [datetime]::new(2026, 3, 4, 5, 6, 7, [DateTimeKind]::Utc)
    "utc=$(ConvertTo-MggUtcText $t)"
    "utc-fraction=$(ConvertTo-MggUtcText $t.AddMilliseconds(123) -KeepFraction)"
    "day=$($t.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))"
    "calendar=$((Get-Culture).Calendar.GetType().Name) year=$((Get-Culture).Calendar.GetYear($t)) sep=[$((Get-Culture).DateTimeFormat.TimeSeparator)] dec=[$((Get-Culture).NumberFormat.NumberDecimalSeparator)]"
    return
}
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$pwsh = (Get-Process -Id $PID).Path
$self = $MyInvocation.MyCommand.Path
$cultures = 'th-TH', 'ar-SA', 'de-DE', 'it-IT', 'fa-IR'
$ref = & $pwsh -NoProfile -File $self -Probe 1 -Culture 'en-US' 2>&1 | Where-Object { $_ -notmatch '^(marker\.builtUtc|calendar)=' }
Check 'C0 the reference run (en-US) gives the engine''s ISO texts' (($ref -join '|') -match 'utc=2026-03-04T05:06:07Z\|utc-fraction=2026-03-04T05:06:07\.123Z\|day=2026-03-04') ($ref -join '|')
foreach ($c in $cultures) {
    $o = @(& $pwsh -NoProfile -File $self -Probe 1 -Culture $c 2>&1 | ForEach-Object { "$_" })
    $cal = ($o | Where-Object { $_ -like 'calendar=*' }) -join ''
    $mk = ($o | Where-Object { $_ -like 'marker.builtUtc=*' }) -join ''
    $rest = @($o | Where-Object { $_ -notmatch '^(marker\.builtUtc|calendar)=' })
    Check "C1 [$c] ISO texts of the engine are identical to the invariant ones ($cal)" (($rest -join '|') -ceq ($ref -join '|')) (($rest -join '|'))
    Check "C1 [$c] the time stamp of the demo marker is yyyy-MM-ddTHH:mm:ssZ in the Gregorian calendar of this year" ($mk -match "^marker\.builtUtc=$([datetime]::UtcNow.Year)-\d\d-\d\dT\d\d:\d\d:\d\dZ$") $mk
}
# the room schedule collector: the whole of its test, with the culture set, must pass (it asserts the request body and the stored FirstDay as ISO text)
foreach ($c in 'th-TH', 'ar-SA', 'de-DE', 'it-IT') {
    $o = (& $pwsh -NoProfile -File (Join-Path $root 'tests\Test-RoomCollectors.ps1') -Culture $c 2>&1 | Out-String)
    Check "C2 [$c] graph-room-schedule under this culture: every check of Test-RoomCollectors passes (request days and stored FirstDay are ISO, Gregorian)" ($LASTEXITCODE -eq 0 -and $o -match 'INFO  culture') (($o -split "`r?`n" | Where-Object { $_ -match '^FAIL' } | Select-Object -First 3) -join ' | ')
}
Write-Host ''
Write-Host "Test-Culture: $script:pass passed, $script:fail failed"
exit $script:fail
