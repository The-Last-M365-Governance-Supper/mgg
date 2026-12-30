<#
.SYNOPSIS  Tests of the feed catalogue (docs\feeds.md, tools\New-MggFeedCatalogue.ps1): every shipped collector has a purpose and a source, the page equals what the tool writes now,
           every permission of a header is in the summary table. Two negative controls: a collector copy without purpose is caught, a changed header makes the comparison fail.
READS:  collectors\*.ps1, docs\feeds.md, docs\status.md, reports\*\landing-tables.txt, tools\New-MggFeedCatalogue.ps1, src\lib\Mgg.Collector.psm1.
WRITES: a temporary folder under $env:TEMP (copies of the inputs, one generated page), removed at the end. Nothing in the repository.
No store, no driver, no network. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red } }

$tool = Join-Path $root 'tools\New-MggFeedCatalogue.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-feedcat-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Path $tmp

function Read-Text([string]$Path) { ([IO.File]::ReadAllText($Path)) -replace "`r`n", "`n" }

# Names of the collectors in a folder that have no purpose or have neither source nor uri.
function Get-Missing([string]$Dir) {
    $r = @()
    foreach ($f in Get-ChildItem -LiteralPath $Dir -Filter '*.ps1') {
        $c = Read-MggCollectorFile -Path $f.FullName
        if (-not $c.Purpose -or -not $c.Purpose.Trim()) { $r += "$($c.Name): no purpose" }
        elseif (-not $c.Source -and -not $c.Uri) { $r += "$($c.Name): no source or uri" }
    }
    $r
}

# A copy of everything the tool reads: the collectors, the landing-tables files, status.md and the names of the detail pages.
function New-InputCopy([string]$Name) {
    $d = Join-Path $tmp $Name
    $null = New-Item -ItemType Directory -Path (Join-Path $d 'docs\collectors') -Force
    Copy-Item -LiteralPath (Join-Path $root 'collectors') -Destination (Join-Path $d 'collectors') -Recurse
    Copy-Item -LiteralPath (Join-Path $root 'docs\status.md') -Destination (Join-Path $d 'docs\status.md')
    foreach ($p in Get-ChildItem -LiteralPath (Join-Path $root 'docs\collectors') -Filter '*.md') { Set-Content -LiteralPath (Join-Path $d "docs\collectors\$($p.Name)") -Value 'x' }
    foreach ($p in Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Directory) {
        $l = Join-Path $p.FullName 'landing-tables.txt'
        if (Test-Path -LiteralPath $l) { $null = New-Item -ItemType Directory -Path (Join-Path $d "reports\$($p.Name)") -Force; Copy-Item -LiteralPath $l -Destination (Join-Path $d "reports\$($p.Name)\landing-tables.txt") }
    }
    $d
}

try {
    $collectors = @(Get-ChildItem -LiteralPath (Join-Path $root 'collectors') -Filter '*.ps1' | ForEach-Object { Read-MggCollectorFile -Path $_.FullName })

    # ---- F1 every shipped collector has a purpose (and a source or a uri)
    $miss = @(Get-Missing (Join-Path $root 'collectors'))
    Check 'F1 every shipped collector has a purpose and a source or uri' ($miss.Count -eq 0 -and $collectors.Count -gt 0) ($miss -join '; ')
    Check 'F1b a purpose is one plain sentence (ends with a full stop, no line break, at most 200 characters)' (@($collectors | Where-Object { $_.Purpose -notmatch '\.$' -or $_.Purpose.Length -gt 200 }).Count -eq 0) (($collectors | Where-Object { $_.Purpose -notmatch '\.$' -or $_.Purpose.Length -gt 200 } | ForEach-Object Name) -join ', ')

    # ---- F2 docs\feeds.md equals what the tool writes now (line ends ignored)
    $fresh = Join-Path $tmp 'fresh.md'
    & $tool -Root $root -OutFile $fresh | Out-Null
    $page = Join-Path $root 'docs\feeds.md'
    Check 'F2 docs\feeds.md exists' (Test-Path -LiteralPath $page)
    $pageText = if (Test-Path -LiteralPath $page) { Read-Text $page } else { '' }
    Check 'F2b docs\feeds.md equals the output of tools\New-MggFeedCatalogue.ps1 (run the tool to update it)' ($pageText -ceq (Read-Text $fresh))
    $headings = @([regex]::Matches($pageText, '(?m)^### \[?`([a-z0-9-]+)`'))
    Check 'F2c the page has one section per collector' ($headings.Count -eq $collectors.Count -and @($collectors | Where-Object { $pageText -notmatch ('(?m)^### \[?`' + [regex]::Escape($_.Name) + '`') }).Count -eq 0) "sections=$($headings.Count) collectors=$($collectors.Count)"

    # ---- F3 every permission of a header is in the summary table, with the feed named beside it
    $sum = [regex]::Match($pageText, '(?s)## What to grant.*?\n(\| Permission.*?)\n\n')
    $rows = @{}
    foreach ($line in ($sum.Groups[1].Value -split "`n")) { $m = [regex]::Match($line, '^\| (.+) \| (.+) \|$'); if ($m.Success -and $m.Groups[1].Value -notmatch '^(Permission \(|-+\$)') { $rows[$m.Groups[1].Value] = $m.Groups[2].Value } }
    $bad = @()
    foreach ($c in $collectors) {
        $p = ([string]$c.Permissions).Replace('|', '\|')
        if (-not $c.Permissions -or -not $rows.ContainsKey($p) -or $rows[$p] -notmatch ('`' + [regex]::Escape($c.Name) + '`')) { $bad += $c.Name }
    }
    Check 'F3 every permission text of a header is in the summary with its feed' ($bad.Count -eq 0 -and $rows.Count -gt 0) ($bad -join ', ')
    Check 'F3b the summary has no permission that no header declares' (@($rows.Keys | Where-Object { $k = $_; -not (@($collectors | Where-Object { ([string]$_.Permissions).Replace('|', '\|') -ceq $k }).Count) }).Count -eq 0)

    # ---- F4 status: the page says "ran on a tenant" only for the feeds status.md says so
    $ran = @([regex]::Matches((Read-Text (Join-Path $root 'docs\status.md')), '(?m)^\| `([a-z0-9-]+)` \|.*\| Ran on a tenant \|$') | ForEach-Object { $_.Groups[1].Value })
    $pageRan = @($pageText -split '(?m)^(?=### )' | Where-Object { $_ -match '(?m)^- \*\*Status:\*\* ran on a tenant\s*$' } | ForEach-Object { [regex]::Match($_, '^### \[?`([a-z0-9-]+)`').Groups[1].Value })
    Check 'F4 "ran on a tenant" on the page is the set of status.md' ((($ran | Sort-Object) -join ',') -ceq (($pageRan | Sort-Object) -join ',') -and $ran.Count -gt 0) "status.md=$($ran.Count) page=$($pageRan.Count)"

    # ---- F5 every section says the completeness kind and the shrink limit of the feed, as the header declares them; the parser result has purpose, source and completeness
    $sections = @($pageText -split '(?m)^(?=### )' | Where-Object { $_ -match '^### ' })
    $bad5 = @()
    foreach ($c in $collectors) {
        $sec = @($sections | Where-Object { $_ -match ('^### \[?`' + [regex]::Escape($c.Name) + '`') })
        if ($sec.Count -ne 1) { $bad5 += $c.Name; continue }
        $kindOk = $sec[0] -match ('(?m)^- \*\*Completeness:\*\* ' + [regex]::Escape($c.Completeness) + ' ')
        $limOk = if ($c.Completeness -cne 'list' -or $c.Shape -cne 'sweep') { $sec[0] -match '(?m)^- \*\*Shrink limit:\*\* not looked at$' }
                 elseif ($null -ne $c.ShrinkMinPercent -and $c.ShrinkMinPercent -eq 0) { $sec[0] -match '(?m)^- \*\*Shrink limit:\*\* off' }
                 else { $sec[0] -match '(?m)^- \*\*Shrink limit:\*\* held when under ' }
        if (-not ($kindOk -and $limOk)) { $bad5 += $c.Name }
    }
    Check 'F5 every feed section states the completeness kind and the shrink limit' ($bad5.Count -eq 0 -and $collectors.Count -gt 0) ($bad5 -join ', ')
    Check 'F5b the parser result carries purpose, source and completeness for every collector' (@($collectors | Where-Object { -not $_.Purpose -or -not $_.Completeness -or (-not $_.Source -and -not $_.Uri) }).Count -eq 0)
    Check 'F5c every shipped header declares completeness' (@($collectors | Where-Object { -not $_.CompletenessDeclared }).Count -eq 0) ((@($collectors | Where-Object { -not $_.CompletenessDeclared } | ForEach-Object Name)) -join ', ')

    # ---- F6 a feed whose description says OPTIONAL, OFF BY DEFAULT is shown as off, and no other feed is
    $optional = @($collectors | Where-Object { [string]$_.Description -cmatch '^OPTIONAL, OFF BY DEFAULT' } | ForEach-Object Name)
    $shownOff = @($sections | Where-Object { $_ -match '(?m)^- \*\*Default:\*\* off: ' } | ForEach-Object { [regex]::Match($_, '^### \[?`([a-z0-9-]+)`').Groups[1].Value })
    Check 'F6 the feeds shown as off by default are exactly the optional ones' ((($optional | Sort-Object) -join ',') -ceq (($shownOff | Sort-Object) -join ',')) "optional=$($optional -join ',') shown=$($shownOff -join ',')"

    # ---- F7 a purpose that says "no shipped report reads it yet" agrees with the page (a pack reads a table only if one of its queries names it)
    $bad7 = @()
    foreach ($c in $collectors) {
        $sec = @($sections | Where-Object { $_ -match ('^### \[?`' + [regex]::Escape($c.Name) + '`') })
        if ($sec.Count -ne 1) { continue }
        $says = $c.Purpose -match 'no shipped report reads it yet'
        $page7 = $sec[0] -match '(?m)^- \*\*Read by:\*\* no shipped report reads it yet\s*$'
        if ($says -and -not $page7) { $bad7 += $c.Name }
    }
    Check 'F7 no purpose claims "no shipped report reads it yet" for a feed the page shows as read' ($bad7.Count -eq 0) ($bad7 -join ', ')

    # ---- NC1 a collector copy without purpose is caught
    $a = New-InputCopy 'nc1'
    $f = Join-Path $a 'collectors\graph-users.ps1'
    [IO.File]::WriteAllText($f, ([regex]::Replace([IO.File]::ReadAllText($f), '(?m)^purpose:.*\r?\n', '')))
    Check 'NC1 a collector without purpose is caught by the check' (@(Get-Missing (Join-Path $a 'collectors')) -contains 'graph-users: no purpose')
    $threw = $false; try { & $tool -Root $a -OutFile (Join-Path $a 'out.md') | Out-Null } catch { $threw = $_.Exception.Message -match 'graph-users: no purpose' }
    Check 'NC1b the tool refuses to write a page for it' $threw

    # ---- NC2 a changed header makes the comparison fail
    $b = New-InputCopy 'nc2'
    $f = Join-Path $b 'collectors\graph-users.ps1'
    [IO.File]::WriteAllText($f, ([IO.File]::ReadAllText($f).Replace('permissions: Microsoft Graph User.Read.All (application)', 'permissions: Microsoft Graph User.Read.All and Group.Read.All (application)')))
    & $tool -Root $b -OutFile (Join-Path $b 'out.md') | Out-Null
    Check 'NC2 a changed permission header makes docs\feeds.md differ from the tool output' ((Read-Text (Join-Path $b 'out.md')) -cne $pageText)
    $f2 = Join-Path $b 'collectors\graph-users.ps1'
    $c2 = Read-MggCollectorFile -Path $f2
    Check 'NC2b the changed permission is not in the summary of the page (F3 would fail)' (-not $rows.ContainsKey(([string]$c2.Permissions).Replace('|', '\|')))
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host "passed $($script:pass), failed $($script:fail)"
exit $script:fail
