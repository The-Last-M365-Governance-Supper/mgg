<#
.SYNOPSIS
Writes the product line (src\lib\Mgg.Version.psd1) into the footer panel of every Grafana dashboard of every pack (the set of each pack: reports\<pack>\grafana-generated when switched, otherwise reports\<pack>\grafana; src\lib\Mgg.PackDashboards.ps1). Idempotent.

.DESCRIPTION
Each dashboard ends with one small text panel: full width, height 2, transparent, no title, no data source, no query, its content the line
"<Product> <Version> - <Vendor>" (Get-MggFooterText in src\lib\Mgg.Product.psm1). A dashboard cannot read the psd1, so the text is written into the JSON;
tests\Test-Footer.ps1 fails when a dashboard has no such panel, has it twice, has it anywhere but last, or when its text differs from the psd1 (a version bump that forgot to run this tool).

The tool edits the file text and leaves everything else as it is (same indentation, same line ends): a dashboard that has no footer panel gets one inserted at the end of its
top-level panels; one that has it gets the text replaced (and a wrong position or height is reported, not guessed).
Run it after every change of Product, Vendor or Version, and after adding a dashboard:  pwsh -NoProfile -File tools\Update-MggFooter.ps1
-WhatIf lists what would change.  Exit: the number of dashboards it could not handle (0 = all fine).
#>
[CmdletBinding(SupportsShouldProcess)]
param([string]$ReportsPath)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $ReportsPath) { $ReportsPath = Join-Path $root 'reports' }
Import-Module (Join-Path $root 'src\lib\Mgg.Product.psm1') -Force -DisableNameChecking
$footer = Get-MggFooterText
$marker = 'mgg-footer'
$rowMarker = 'mgg-footer-row'
$utf8 = [Text.UTF8Encoding]::new($false)
function ConvertTo-Lit([string]$t) { ($t | ConvertTo-Json -Compress) }       # a JSON string literal
$changed = 0; $same = 0; $bad = 0
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')      # the rule: one set per pack (grafana-generated when switched, else grafana)
foreach ($f in @(Get-MggPackDashboardFiles -ReportsPath $ReportsPath)) {
    $raw = [IO.File]::ReadAllText($f.FullName)
    $eol = if ($raw.Contains("`r`n")) { "`r`n" } else { "`n" }
    $text = $raw.Replace("`r`n", "`n")
    try { $d = $raw | ConvertFrom-Json -Depth 100 } catch { Write-Host "NOT JSON  $($f.FullName)"; $bad++; continue }
    $all = [System.Collections.Generic.List[object]]::new()
    function Walk($ps) { foreach ($p in @($ps)) { $all.Add($p); if ($p.panels) { Walk $p.panels } } }
    Walk $d.panels
    $foot = @($all | Where-Object { $_.description -eq $marker })
    if ($foot.Count -gt 1) { Write-Host "TWICE     $($f.FullName)"; $bad++; continue }
    if ($foot.Count -eq 1) {
        $new = [regex]::Replace($text, '("description": ' + [regex]::Escape((ConvertTo-Lit $marker)) + '[\s\S]*?"content": )"(?:[^"\\]|\\.)*"', { param($m) $m.Groups[1].Value + (ConvertTo-Lit $footer) }, 'None')
        $top = @($d.panels | Where-Object { $_.description -ne $marker })
        $bottom = 0; foreach ($p in $top) { $bottom = [math]::Max($bottom, [int]$p.gridPos.y + [int]$p.gridPos.h) }
        $last = @($d.panels)[-1]
        if ($last.description -ne $marker -or [int]$foot[0].gridPos.y -lt $bottom -or [int]$foot[0].gridPos.h -ne 2 -or [int]$foot[0].gridPos.w -ne 24) { Write-Host "MISPLACED $($f.FullName) (the footer panel is not the last row, or not 24 wide and 2 high)"; $bad++; continue }
    }
    else {
        $m = [regex]::Matches($text, '(?m)^( +)"panels": \[\n') | Sort-Object { $_.Groups[1].Length } | Select-Object -First 1
        if (-not $m) { Write-Host "NO PANELS $($f.FullName)"; $bad++; continue }
        $u = $m.Groups[1].Value
        $close = [regex]::Match($text.Substring($m.Index + $m.Length), '(?m)^' + [regex]::Escape($u) + '\]')
        if (-not $close.Success) { Write-Host "NO END    $($f.FullName)"; $bad++; continue }
        $closeAt = $m.Index + $m.Length + $close.Index                       # start of the line "  ]"
        $bottom = 0; foreach ($p in @($d.panels)) { $bottom = [math]::Max($bottom, [int]$p.gridPos.y + [int]$p.gridPos.h) }
        $id = [int](1 + (($all | ForEach-Object { [int]$_.id } | Measure-Object -Maximum).Maximum))
        $panel = [ordered]@{ id = $id; type = 'text'; title = ''; description = $marker; transparent = $true; gridPos = [ordered]@{ h = 2; w = 24; x = 0; y = $bottom }
            options = [ordered]@{ mode = 'markdown'; content = $footer; code = [ordered]@{ language = 'plaintext'; showLineNumbers = $false; showMiniMap = $false } } }
        $lines = ($panel | ConvertTo-Json -Depth 10) -split "\r?\n"
        $unit = $u                                                                                        # one indent step of this file: the indent of its top-level keys
        $ind = $u + $unit
        $body = ($lines | ForEach-Object { $_ -replace '^((?:  )*)', { $ind + ($unit * ($_.Groups[1].Length / 2)) } }) -join "`n"
        $before = $text.Substring(0, $closeAt).TrimEnd("`n")
        $new = $before + ",`n" + $body + "`n" + $text.Substring($closeAt)
    }
    # Grafana attaches every top-level panel that FOLLOWS a row (in the order of the panels by position) to the last row before it, and a collapsed row hides what it owns.
    # A footer after a collapsed row is therefore nested in it and hidden. So a dashboard with rows ends with an EXPANDED row of its own ("About", description mgg-footer-row,
    # no panels in it) and the footer right after that row; collapsing any other row can no longer take the footer with it.
    try {
        $nd = $new | ConvertFrom-Json -Depth 100
        $topNew = @($nd.panels)
        if (@($topNew | Where-Object { $_.type -eq 'row' }).Count -gt 0 -and @($topNew | Where-Object { $_.description -eq $rowMarker }).Count -eq 0) {
            $ft = @($topNew | Where-Object { $_.description -eq $marker })[0]
            $b2 = 0; foreach ($o in $topNew) { if ($o.description -ne $marker) { $b2 = [math]::Max($b2, [int]$o.gridPos.y + [int]$o.gridPos.h) } }
            $mi = $new.IndexOf('"description": ' + (ConvertTo-Lit $marker))
            $depth = 0; $open = -1
            for ($i = $mi; $i -ge 0; $i--) { if ($new[$i] -eq '}') { $depth++ } elseif ($new[$i] -eq '{') { if ($depth -eq 0) { $open = $i; break } $depth-- } }
            $depth = 0; $end = -1
            for ($i = $open; $i -lt $new.Length; $i++) { if ($new[$i] -eq '{') { $depth++ } elseif ($new[$i] -eq '}') { $depth--; if ($depth -eq 0) { $end = $i; break } } }
            $ls = $new.LastIndexOf("`n", $open) + 1
            $ind = $new.Substring($ls, $open - $ls)
            $pm = [regex]::Matches($new, '(?m)^( +)"panels": \[\n') | Sort-Object { $_.Groups[1].Length } | Select-Object -First 1
            $unit = $pm.Groups[1].Value
            $row = [ordered]@{ id = [int](1 + (($all | ForEach-Object { [int]$_.id } | Measure-Object -Maximum).Maximum)); type = 'row'; title = 'About'; description = $rowMarker; collapsed = $false; gridPos = [ordered]@{ h = 1; w = 24; x = 0; y = $b2 }; panels = @() }
            $rl = ($row | ConvertTo-Json -Depth 10) -split "\r?\n"
            $rowText = ($rl | ForEach-Object { $_ -replace '^((?:  )*)', { $ind + ($unit * ($_.Groups[1].Length / 2)) } }) -join "`n"
            $fb = [regex]::Replace($new.Substring($open, $end - $open + 1), '("y": )\d+', { param($m) $m.Groups[1].Value + ($b2 + 1) })
            $new = $new.Substring(0, $ls) + $rowText + ",`n" + $ind + $fb + $new.Substring($end + 1)
        }
    } catch { Write-Host "ROW       $($f.FullName): $($_.Exception.Message)"; $bad++; continue }
    try { $null = ($new.Replace("`n", $eol)) | ConvertFrom-Json -Depth 100 } catch { Write-Host "BROKEN    $($f.FullName): $($_.Exception.Message)"; $bad++; continue }
    if ($new -ceq $text) { $same++; continue }
    if ($PSCmdlet.ShouldProcess($f.FullName, 'write the footer panel')) { [IO.File]::WriteAllText($f.FullName, $new.Replace("`n", $eol), $utf8) }
    $changed++
}
Write-Host "footer: $footer"
Write-Host "dashboards changed: $changed, already right: $same, not handled: $bad"
exit $bad
