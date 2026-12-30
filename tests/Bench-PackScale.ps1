<#
.SYNOPSIS  Benchmark and regression guard: does the install time of every report pack grow about linearly with the number of rows?
           Builds two invented demo stores (tools\New-MggDemoStore.ps1, data only) at two small scales, installs every pack on a copy of each with
           src\Install-MggReport.ps1 (the views, then the kept tables: that is the time that grew 40x for 5x rows), and prints per pack:
           seconds at each scale and the growth exponent  log(t2/t1) / log(rows2/rows1).  Exit code = number of packs above -MaxExponent (default 1.5).
           1.0 is linear; a view that joins without a usable index shows up as 2 or more.  Times below -MinSeconds are raised to it, so a pack that takes
           a second at both scales is never a finding (start-up noise).
           NOT part of the default suite (tools\Invoke-MggTests.ps1 runs Test-*.ps1 only): it takes about 10 minutes with the default scales.
READS:  tools\New-MggDemoStore.ps1, src\Install-MggReport.ps1, reports\*, the SQLite driver in lib\sqlite.
WRITES: two stores and copies under -Dir (default a new folder of $env:TEMP, removed at the end unless -Keep). Invented data only; no tenant, no network.
.EXAMPLE
pwsh -NoProfile -File tests\Bench-PackScale.ps1                          scales 0.5 and 2.0
pwsh -NoProfile -File tests\Bench-PackScale.ps1 -Scales 1,3 -Dir C:\data\packscale -Keep -Report licences,sites
#>
[CmdletBinding()]
param(
    [string[]]$Scales = @("0.5", "2.0"),   # two numbers (pwsh -File passes 0.5,2 as one text: split here)
    [double]$MaxExponent = 1.5,
    [double]$MinSeconds = 3.0,
    [string[]]$Report,
    [string]$Dir,
    [string]$DriverPath,
    [switch]$Keep
)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path $root 'lib\sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll'))) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
$Scales = @($Scales | ForEach-Object { $_ -split "," } | Where-Object { $_ } | ForEach-Object { [double]::Parse($_, [Globalization.CultureInfo]::InvariantCulture) })
if ($Scales.Count -ne 2 -or $Scales[1] -le $Scales[0]) { Write-Error '-Scales needs two values, the second larger'; exit 2 }
$Report = @($Report | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$own = -not $Dir
if (-not $Dir) { $Dir = Join-Path ([IO.Path]::GetTempPath()) ('mgg-packscale-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) }
$null = New-Item -ItemType Directory -Force -Path $Dir
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
$packs = @(Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'views.sql') } | ForEach-Object Name)
if ($Report.Count) { $packs = @($packs | Where-Object { $_ -in $Report }) }
$packs = @($packs | Where-Object { $_ -ne 'home' }) + @($packs | Where-Object { $_ -eq 'home' })
$res = @{}; $rows = @{}
try {
    foreach ($sc in $Scales) {
        $d = Join-Path $Dir ('s' + $sc); $null = New-Item -ItemType Directory -Force -Path $d
        $data = Join-Path $d 'data.db'
        if (-not (Test-Path -LiteralPath $data)) {
            Write-Host "building the demo store at scale $sc ..."
            $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Scale $sc -Report none -Output $data -DriverPath $DriverPath 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) { Write-Host $o; exit 1 }
        }
        $work = Join-Path $d 'work.db'; Copy-Item -LiteralPath $data -Destination $work -Force
        $s = Open-MggStore -Path $work -DriverPath $DriverPath -ReadOnly
        try { $n = 0; foreach ($t in @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND (name LIKE 'Entra\_%' ESCAPE '\' OR name LIKE 'Exo\_%' ESCAPE '\' OR name LIKE 'Spo\_%' ESCAPE '\' OR name LIKE 'Report\_%' ESCAPE '\' OR name LIKE 'Teams\_%' ESCAPE '\')")) { $n += [long]@(Invoke-MggQuery -Store $s -Sql ('SELECT COUNT(*) AS c FROM "' + $t.name + '"'))[0].c }; $rows[$sc] = $n } finally { Close-MggStore -Store $s }
        $cfg = Join-Path $d 'mgg.json'
        @{ tenantName = 'contoso'; database = $work; paths = @{ driver = $DriverPath; logs = (Join-Path $d 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
        foreach ($p in $packs) {
            $o = & pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $cfg -Report $p 2>&1 | Out-String
            $code = $LASTEXITCODE
            # the product's own timings: the views line (seconds=) and one line per kept table (seconds=)
            $t = 0.0
            foreach ($m in [regex]::Matches($o, '(?m)^\S+ INFO (?:report .* views=\d+ .*|kept .*) seconds=([0-9.]+)')) { $t += [double]$m.Groups[1].Value }
            $res["$sc|$p"] = @{ Seconds = $t; Exit = $code }
            Write-Host ('scale {0} {1,-10} {2,7:N1} s  exit {3}' -f $sc, $p, $t, $code)
        }
    }
    $bad = 0; $ratio = [math]::Log($rows[$Scales[1]] / $rows[$Scales[0]])
    Write-Host ("`nlanding rows: {0:N0} -> {1:N0} (x{2:N2})`n" -f $rows[$Scales[0]], $rows[$Scales[1]], ($rows[$Scales[1]] / $rows[$Scales[0]]))
    Write-Host ('{0,-10} {1,10} {2,10} {3,9}' -f 'pack', ('s ' + $Scales[0]), ('s ' + $Scales[1]), 'exponent')
    foreach ($p in $packs) {
        $a = $res["$($Scales[0])|$p"]; $b = $res["$($Scales[1])|$p"]
        $e = [math]::Log([math]::Max($b.Seconds, $MinSeconds) / [math]::Max($a.Seconds, $MinSeconds)) / $ratio
        $flag = if ($e -gt $MaxExponent -or $a.Exit -ne 0 -or $b.Exit -ne 0) { $bad++; 'FAIL' } else { '' }
        Write-Host ('{0,-10} {1,10:N1} {2,10:N1} {3,9:N2}  {4}' -f $p, $a.Seconds, $b.Seconds, $e, $flag)
    }
    Write-Host "Bench-PackScale: $bad pack(s) above exponent $MaxExponent"
    exit $bad
}
finally { if ($own -and -not $Keep) { Remove-Item -LiteralPath $Dir -Recurse -Force -ErrorAction SilentlyContinue } else { Write-Host "stores kept in $Dir" } }
