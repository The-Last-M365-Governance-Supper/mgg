# Test-Footer.ps1 - the product line (src\lib\Mgg.Version.psd1 -> src\lib\Mgg.Product.psm1) and where it ships: the footer panel of every Grafana dashboard
# (tools\Update-MggFooter.ps1), the view Mgg_Product, the first line of Invoke-Mgg.ps1 -List. A version bump that forgets the dashboards fails here.
# No tenant call, no network. Needs the SQLite driver in lib\sqlite for the view check. Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')      # the rule: the dashboards of a pack = grafana-generated when switched, else grafana
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
Import-Module (Join-Path $root 'src\lib\Mgg.Product.psm1') -Force -DisableNameChecking
$ver = Import-PowerShellDataFile -LiteralPath (Join-Path $root 'src\lib\Mgg.Version.psd1')
$footer = Get-MggFooterText
Check 'F1 the psd1 names the product and the vendor' ($ver.Product -eq 'Moises Governance Grid' -and $ver.Vendor -eq 'X Domino Consulting' -and $ver.Version -match '^\d+\.\d+\.\d+$')
Check 'F1 the footer line is "<Product> <Version> - <Vendor>", plain ASCII separator, no URL' ($footer -ceq "$($ver.Product) $($ver.Version) - $($ver.Vendor)" -and $footer -match '^[\x20-\x7e]+$' -and $footer -notmatch 'https?:|www\.')

function Flat($panels) { foreach ($p in @($panels)) { $p; if ($p.panels) { Flat $p.panels } } }
$files = @(Get-MggPackDashboardFiles -ReportsPath (Join-Path $root 'reports') -Quiet)      # one set per pack (the rule): a switched pack is read from grafana-generated
Check 'F2 dashboards found' ($files.Count -ge 70) "$($files.Count)"
# visibility by Grafana's rule: top-level panels are ordered by position (y, then x); a panel that follows a row belongs to the LAST row before it, and a collapsed
# row hides what it owns. The footer must have no owner row, or an expanded one; on a dashboard with rows the owner is the expanded \"About\" row (mgg-footer-row).
function Get-FooterVisibilityProblem($top, $p) {
    $why = @()
    $sorted = @($top | Sort-Object { [int]$_.gridPos.y }, { [int]$_.gridPos.x }); $owner = $null
    foreach ($o in $sorted) { if ($o -eq $p) { break }; if ($o.type -eq 'row') { $owner = $o } }
    $hasRows = @($top | Where-Object { $_.type -eq 'row' }).Count -gt 0
    if ($owner -and $owner.collapsed -eq $true) { $why += "owned by the collapsed row '$($owner.title)', so hidden" }
    if ($hasRows -and (-not $owner -or $owner.description -ne 'mgg-footer-row' -or $owner.collapsed -ne $false -or @($owner.panels).Count -ne 0)) { $why += 'a dashboard with rows must put the footer under its own expanded empty About row' }
    , $why
}
$bad = [System.Collections.Generic.List[string]]::new(); $visible = 0
foreach ($f in $files) {
    $d = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100
    $feet = @(Flat $d.panels | Where-Object { $_.description -eq 'mgg-footer' })
    if ($feet.Count -ne 1) { $bad.Add("$($f.Name): $($feet.Count) footer panels"); continue }
    $p = $feet[0]; $top = @($d.panels)
    $bottom = 0; foreach ($o in $top) { if ($o -ne $p) { $bottom = [math]::Max($bottom, [int]$o.gridPos.y + [int]$o.gridPos.h) } }
    $why = @()
    if ($top[-1] -ne $p) { $why += 'not the last panel' }
    if ([int]$p.gridPos.y -lt $bottom) { $why += 'not below every other panel' }
    if ($p.type -ne 'text' -or $p.options.mode -ne 'markdown') { $why += 'not a markdown text panel' }
    if ([int]$p.gridPos.w -ne 24 -or [int]$p.gridPos.h -ne 2 -or [int]$p.gridPos.x -ne 0) { $why += 'not full width and 2 high' }
    if ($p.transparent -ne $true) { $why += 'not transparent' }
    if ($p.datasource -or $p.targets) { $why += 'has a data source or query' }
    if ($p.options.content -cne $footer) { $why += "text is '$($p.options.content)', not '$footer' (run tools\Update-MggFooter.ps1)" }
    foreach ($w in @((Get-FooterVisibilityProblem $top $p)[0])) { if ($w) { $why += $w } }
    $visible++
    if ($why.Count) { $bad.Add("$($f.Name): $($why -join '; ')") }
}
Check 'F3 every dashboard: the footer is visible by Grafana''s row rule (checked on all of them)' ($visible -eq $files.Count) "$visible"
Check "F3 every dashboard ($($files.Count)) has exactly one footer panel, last, full width, 2 high, transparent, no query, text = the psd1's line" ($bad.Count -eq 0) (($bad | Select-Object -First 5) -join ' | ')

# the rule really catches the old layout: the footer straight after a collapsed row is nested in that row by Grafana and hidden
$lkPath = Join-Path $root 'reports\licences\grafana\licences-lookup.json'      # a hand-made sample with a collapsed row; used while the licences pack is hand-made
$lkSample = Test-Path -LiteralPath $lkPath
if (-not $lkSample) { Write-Host 'INFO  F7 uses the hand-made licences-lookup.json, which is not in the tree (pack switched): the visibility rule is still applied to every dashboard in F3' }
if ($lkSample) {
$lk = [IO.File]::ReadAllText($lkPath) | ConvertFrom-Json -Depth 100
$lkTop = @($lk.panels | Where-Object { $_.description -ne 'mgg-footer-row' }); $lkFoot = @($lkTop | Where-Object { $_.description -eq 'mgg-footer' })[0]; $lkFoot.gridPos.y = [int]@($lk.panels | Where-Object { $_.collapsed -eq $true })[0].gridPos.y + 1
Check 'F7 the visibility rule flags a footer placed straight after a collapsed row (the layout that hid it in Grafana)' (@((Get-FooterVisibilityProblem $lkTop $lkFoot)[0] | Where-Object { $_ -like '*collapsed row*' }).Count -eq 1) ((Get-FooterVisibilityProblem $lkTop $lkFoot)[0] -join ';')
Check 'F7 the real licences-lookup.json has a collapsed row and its footer is still visible' (@($lk.panels | Where-Object { $_.collapsed -eq $true }).Count -eq 1 -and @((Get-FooterVisibilityProblem @($lk.panels) @($lk.panels | Where-Object { $_.description -eq 'mgg-footer' })[0])[0] | Where-Object { $_ }).Count -eq 0)
}

# the tool is idempotent and repairs a stale text
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-footer-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    $one = Join-Path $tmp 'apps\grafana'; $null = New-Item -ItemType Directory -Force -Path $one
    $appsSample = @((Get-MggPackDashboardSet -PackPath (Join-Path $root 'reports\apps')).Files | Sort-Object { $_.Name -ne 'apps-overview.json' })[0]      # apps-overview.json while the pack is hand-made, else the first dashboard of its set
    Copy-Item -LiteralPath $appsSample.FullName -Destination $one
    $lic = Join-Path $tmp 'licences\grafana'; $null = New-Item -ItemType Directory -Force -Path $lic
    Copy-Item -LiteralPath $(if ($lkSample) { $lkPath } else { @(Get-MggPackDashboardSet -PackPath (Join-Path $root 'reports\licences')).Files[0].FullName }) -Destination $lic
    $before = @(Get-ChildItem -Path $tmp -Recurse -Filter *.json | ForEach-Object { [IO.File]::ReadAllText($_.FullName) })
    $r = & pwsh -NoProfile -File (Join-Path $root 'tools\Update-MggFooter.ps1') -ReportsPath $tmp 2>&1 | Out-String
    $after = @(Get-ChildItem -Path $tmp -Recurse -Filter *.json | ForEach-Object { [IO.File]::ReadAllText($_.FullName) })
    Check 'F4 Update-MggFooter.ps1 changes nothing when the text is right (idempotent)' ($LASTEXITCODE -eq 0 -and $r -match 'changed: 0' -and (($before -join '') -ceq ($after -join ''))) $r
    foreach ($f in Get-ChildItem -Path $tmp -Recurse -Filter *.json) { [IO.File]::WriteAllText($f.FullName, [IO.File]::ReadAllText($f.FullName).Replace($footer, 'Moises Governance Grid 0.9.0 - X Domino Consulting')) }
    $r = & pwsh -NoProfile -File (Join-Path $root 'tools\Update-MggFooter.ps1') -ReportsPath $tmp 2>&1 | Out-String
    $fixed = @(Get-ChildItem -Path $tmp -Recurse -Filter *.json | ForEach-Object { [IO.File]::ReadAllText($_.FullName) })
    Check 'F4 a stale text (an old version) is rewritten from the psd1, and the file is back to what it was' ($LASTEXITCODE -eq 0 -and $r -match 'changed: 2' -and (($fixed -join '') -ceq ($after -join ''))) $r
    # a dashboard with no footer gets one
    $f0 = Join-Path $one $appsSample.Name
    $d0 = [IO.File]::ReadAllText($f0) | ConvertFrom-Json -Depth 100
    $d0.panels = @($d0.panels | Where-Object { $_.description -ne 'mgg-footer' })
    [IO.File]::WriteAllText($f0, ($d0 | ConvertTo-Json -Depth 100))
    $r = & pwsh -NoProfile -File (Join-Path $root 'tools\Update-MggFooter.ps1') -ReportsPath $tmp 2>&1 | Out-String
    $d1 = [IO.File]::ReadAllText($f0) | ConvertFrom-Json -Depth 100
    Check 'F4 a dashboard without a footer panel gets exactly one, as its last panel' ($LASTEXITCODE -eq 0 -and @($d1.panels | Where-Object { $_.description -eq 'mgg-footer' }).Count -eq 1 -and @($d1.panels)[-1].description -eq 'mgg-footer') $r
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }

# the engine view
$driver = Join-Path $root 'lib\sqlite'
if (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf) {
    Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
    $db = Join-Path ([IO.Path]::GetTempPath()) ('mgg-footer-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.db')
    try {
        $s = Open-MggStore -Path $db -DriverPath $driver
        try {
            $row = @(Invoke-MggQuery -Store $s -Sql 'SELECT Product, Version, Vendor, FooterText FROM Mgg_Product')
            Check 'F5 the view Mgg_Product has one row: Product, Version, Vendor, FooterText from the psd1' ($row.Count -eq 1 -and $row[0].Product -eq $ver.Product -and $row[0].Version -eq $ver.Version -and $row[0].Vendor -eq $ver.Vendor -and $row[0].FooterText -ceq $footer) ($row | ConvertTo-Json -Compress)
            $null = Invoke-MggNonQuery -Store $s -Sql 'DROP VIEW Mgg_Product'; $null = Invoke-MggNonQuery -Store $s -Sql "CREATE VIEW Mgg_Product AS SELECT 'old' AS Product, '0.0.1' AS Version, 'old' AS Vendor, 'old' AS FooterText"
        } finally { Close-MggStore -Store $s }
        $s = Open-MggStore -Path $db -DriverPath $driver
        try { $row = @(Invoke-MggQuery -Store $s -Sql 'SELECT FooterText FROM Mgg_Product'); Check 'F5 a writable open of a store with an out-of-date view brings it up to the psd1' ($row.Count -eq 1 -and $row[0].FooterText -ceq $footer) } finally { Close-MggStore -Store $s }
        $cfg = Join-Path ([IO.Path]::GetTempPath()) ('mgg-footer-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.json')
        [IO.File]::WriteAllText($cfg, (@{ tenantName = 'contoso'; database = $db; auth = @{ tenantId = '0'; clientId = '1'; thumbprint = '0' * 40 }; paths = @{ driver = $driver; logs = (Join-Path ([IO.Path]::GetTempPath()) 'mgg-footer-logs') } } | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
        try {
            $first = @(& pwsh -NoProfile -File (Join-Path $root 'src\Invoke-Mgg.ps1') -ConfigPath $cfg -List 2>&1 | ForEach-Object { "$_" } | Where-Object { $_.Trim() })[0]
            Check 'F6 the first line of Invoke-Mgg.ps1 -List is the full product line' ($first -ceq $footer) $first
        } finally { Remove-Item -LiteralPath $cfg -Force -ErrorAction SilentlyContinue }
    } finally { foreach ($x in '', '-wal', '-shm') { Remove-Item -LiteralPath "$db$x" -Force -ErrorAction SilentlyContinue } }
} else { Write-Host 'SKIPPED F5, F6: SQLite driver not found' }

Write-Host ''
Write-Host "Test-Footer: $script:pass passed, $script:fail failed"
exit $script:fail
