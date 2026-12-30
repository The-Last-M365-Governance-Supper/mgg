<#
.SYNOPSIS  The date helpers and one known-age case ("written 50 minutes ago reads as 50 minutes") under a time zone that is not UTC, in a child pwsh process.
READS:  src\lib\Mgg.StoreCommon.psm1 (ConvertTo-MggUtcText, Get-MggNow), the SQLite provider and schema (Feed_Freshness.AgeMinutes).
WRITES: a temp folder with one store under $env:TEMP (removed). No network. Exit code = number of failed checks. Without the SQLite driver the age case is skipped, the helper cases still run.
The child gets TZ = Asia/Kolkata (UTC+5:30, no daylight saving). .NET on Windows ignores TZ (the zone of the process cannot be changed without administrator rights, tzutil), so on Windows the child runs
in the zone of the machine and the test SAYS SO: the cases then use explicit Local-kind and Unspecified-kind inputs (a date made with SpecifyKind), whose expected values are computed from the zone the child really has.
If that zone is UTC (offset 0), the cases cannot tell a wrong conversion from a right one and the test says that too.
#>
[CmdletBinding()]
param([switch]$Child, [string]$Work)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'

if ($Child) {
    # ---- the child: print what the helpers do, one KEY=VALUE per line
    Import-Module (Join-Path $root 'src\lib\Mgg.StoreCommon.psm1') -Force -DisableNameChecking
    $tz = [TimeZoneInfo]::Local
    $off = $tz.GetUtcOffset([datetime]'2026-06-01T12:00:00').TotalMinutes
    "zone=$($tz.Id)"; "offsetMinutes=$off"
    $clock = [datetime]'2026-06-01T12:00:00'
    "local=$(ConvertTo-MggUtcText ([datetime]::SpecifyKind($clock, 'Local')))"
    "localExpected=$(([TimeZoneInfo]::ConvertTimeToUtc($clock, $tz)).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"))"
    "utc=$(ConvertTo-MggUtcText ([datetime]::SpecifyKind($clock, 'Utc')))"
    "unspecified=$(ConvertTo-MggUtcText ([datetime]::SpecifyKind($clock, 'Unspecified')))"
    "unspecifiedAsLocal=$(ConvertTo-MggUtcText ([datetime]::SpecifyKind($clock, 'Unspecified')) -UnspecifiedAs Local)"
    "offset=$(ConvertTo-MggUtcText ([DateTimeOffset]::new($clock, [TimeSpan]::FromHours(2))))"
    "now=$((Get-MggNow ([datetime]::SpecifyKind($clock, 'Local'))).ToString('o'))"
    if ((Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf) -and $Work) {
        foreach ($m in 'Mgg.Store') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
        $db = Join-Path $Work 'tz.db'
        $s = Open-MggStore -Path $db -DriverPath $driver
        try {
            Register-MggFeed -Store $s -Name 'tz-feed' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables @('Tz_T')
            # written "50 minutes ago", with a date of kind Local (what Get-Date gives) and one of kind Utc
            $l = Start-MggLoad -Store $s -Feed 'tz-feed' -NowUtc ((Get-Date).AddMinutes(-50)); Complete-MggLoad -Store $s -LoadId $l -Status Complete
            $age = @(Invoke-MggQuery -Store $s -Sql 'SELECT AgeMinutes FROM Feed_Freshness WHERE Feed = ''tz-feed''')[0].AgeMinutes
            "ageLocal=$age"
            $l2 = Start-MggLoad -Store $s -Feed 'tz-feed' -NowUtc ([datetime]::UtcNow.AddMinutes(-50)); Complete-MggLoad -Store $s -LoadId $l2 -Status Complete
            "ageUtc=$(@(Invoke-MggQuery -Store $s -Sql 'SELECT AgeMinutes FROM Feed_Freshness WHERE Feed = ''tz-feed''')[0].AgeMinutes)"
        } finally { Close-MggStore -Store $s }
    }
    exit 0
}

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red } }
$work = Join-Path ([IO.Path]::GetTempPath()) ('mgg-tz-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Path $work
try {
    $pwsh = (Get-Process -Id $PID).Path
    $env:TZ = 'Asia/Kolkata'
    try { $lines = @(& $pwsh -NoProfile -File $PSCommandPath -Child -Work $work 2>&1) } finally { Remove-Item Env:\TZ -ErrorAction SilentlyContinue }
    $k = @{}; foreach ($l in $lines) { if ("$l" -match '^([A-Za-z]+)=(.*)$') { $k[$Matches[1]] = $Matches[2] } }
    if (-not $k.ContainsKey('zone')) { Check 'Z0 the child ran' $false ($lines -join ' | '); Write-Host "Test-TimeZone: $script:pass passed, $script:fail failed"; exit $script:fail }
    $off = [double]$k['offsetMinutes']
    $changed = ($k['zone'] -match 'India|Kolkata|Calcutta')
    if ($changed) { Write-Host "NOTE  the child runs in the zone $($k['zone']) (TZ was honoured), offset $off minutes" }
    elseif ($off -ne 0) { Write-Host "NOTE  TZ is ignored on Windows; the zone of the process could not be changed without administrator rights. The child runs in the zone of this machine, $($k['zone']) (offset $off minutes): the cases use explicit Local-kind and Unspecified-kind inputs and expected values from that zone." }
    else { Write-Host "NOTE  the zone of the child is $($k['zone']) with offset 0: it could not be changed, and in UTC the cases cannot tell a wrong conversion from a right one (the checks below still run)" }
    Check 'Z1 Kind Local: the instant is kept, the text is UTC (the date was made with SpecifyKind Local at 12:00 local)' ($k['local'] -eq $k['localExpected']) "got $($k['local']) expected $($k['localExpected'])"
    Check 'Z2 Kind Utc stays as it is' ($k['utc'] -eq '2026-06-01T12:00:00Z') $k['utc']
    Check 'Z3 Kind Unspecified is read as UTC by default (the clock time is written as it is)' ($k['unspecified'] -eq '2026-06-01T12:00:00Z') $k['unspecified']
    Check 'Z4 Kind Unspecified with -UnspecifiedAs Local is read as local time and converted' ($k['unspecifiedAsLocal'] -eq $k['localExpected']) "got $($k['unspecifiedAsLocal']) expected $($k['localExpected'])"
    Check 'Z5 a DateTimeOffset is its instant (12:00 at +02:00 is 10:00Z), whatever the zone of the process' ($k['offset'] -eq '2026-06-01T10:00:00Z') $k['offset']
    Check 'Z6 Get-MggNow turns a Local date into the UTC instant, of kind Utc' ($k['now'] -match 'Z$' -and [datetime]::Parse($k['now'], [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") -eq $k['localExpected']) $k['now']
    if ($off -eq 0) { Write-Host 'NOTE  Z7 the zone is UTC: Z1, Z4 and Z8 cannot tell a right conversion from a wrong one here' }
    if ($k.ContainsKey('ageLocal')) {
        Check 'Z8 KNOWN AGE: a load written 50 minutes ago with a Local-kind date reads as 50 minutes (49 to 51) in the freshness view' ([int]$k['ageLocal'] -ge 49 -and [int]$k['ageLocal'] -le 51) "AgeMinutes=$($k['ageLocal']) in zone $($k['zone'])"
        Check 'Z8 KNOWN AGE: the same with a Utc-kind date' ([int]$k['ageUtc'] -ge 49 -and [int]$k['ageUtc'] -le 51) "AgeMinutes=$($k['ageUtc'])"
    } else { Write-Host 'SKIPPED  Z8 the SQLite driver is not in lib\sqlite: the known-age case did not run' }
}
finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "Test-TimeZone: $script:pass passed, $script:fail failed"
exit $script:fail
