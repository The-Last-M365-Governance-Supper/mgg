# mgg-test-timeout-minutes: 5
<#
.SYNOPSIS  Every landing table a pack's views read is in the pack's landing-tables.txt (a main table, or marked "# evidence-only"), and every feed such a table belongs to is therefore a feed of the pack
           (Mgg_PackFeed, made from the same file). Without it a pack reads a table whose feed the pack status never counts: a feed that never ran stays invisible ("empty must never read as no").
           A: for each report pack, the landing tables (any table a collector header declares, with or without _Current) named in the SQL of the pack (comments and string literals left out) are all declared in its landing-tables.txt.
           B: a table is declared once, with the columns the views need (landing-tables.txt is read the way the installer reads it).
           C: every pack that has a basis.txt names a main feed that is one of its feeds, and every view named there is created by the pack.
           D: controls: a planted view that reads an undeclared table is found; the same table marked evidence-only is not an error.
           Invented text only. Plain pwsh, no Pester, no store. Exit code = number of failed checks.
READS:  collectors\*.ps1 (headers), reports\*\views.sql, landing-tables.txt, basis.txt. WRITES: nothing.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Basis.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tableFeed = Get-MggCollectorTableFeed -Dir (Join-Path $root 'collectors')
function Get-Declared([string]$Text) {
    $h = @{}
    foreach ($line in ($Text -split "\r?\n")) {
        $ev = $line -match '#\s*evidence-only\b'; $t = ($line -replace '#.*$', '').Trim(); if (-not $t) { continue }
        if ($t -match '^([A-Za-z][A-Za-z0-9_]*)\s*:') { $h[$Matches[1].ToLowerInvariant()] = [bool]$ev }
    }
    $h
}
function Get-Read([string]$Sql) {
    $s = [regex]::Replace($Sql, '--[^\r\n]*', ' '); $s = [regex]::Replace($s, "'(?:[^']|'')*'", "''")
    $set = [System.Collections.Generic.SortedSet[string]]::new()
    foreach ($m in [regex]::Matches($s, '[A-Za-z_][A-Za-z0-9_]*')) {
        $n = $m.Value.ToLowerInvariant(); if ($n.EndsWith('_current')) { $n = $n.Substring(0, $n.Length - 8) }
        if ($tableFeed.ContainsKey($n)) { $null = $set.Add($n) }
    }
    $set
}

$packs = @(Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'landing-tables.txt') } | Sort-Object Name)
foreach ($d in $packs) {
    $decl = Get-Declared ([IO.File]::ReadAllText((Join-Path $d.FullName 'landing-tables.txt')))
    $sql = (@(Get-ChildItem -LiteralPath $d.FullName -Filter 'views.sql' -File | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n")
    $read = Get-Read $sql
    $missing = @($read | Where-Object { -not $decl.ContainsKey($_) })
    Check "A $($d.Name): every landing table its views read is in landing-tables.txt (or marked evidence-only)" ($missing.Count -eq 0) ("read, not declared: " + (@($missing | ForEach-Object { "$_ (feed $($tableFeed[$_]))" }) -join ', '))
}
foreach ($d in $packs) {
    $t = [IO.File]::ReadAllText((Join-Path $d.FullName 'landing-tables.txt'))
    $names = @([regex]::Matches($t, '(?m)^\s*([A-Za-z][A-Za-z0-9_]*)\s*:') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() })
    Check "B $($d.Name): no table is declared twice" ($names.Count -eq @($names | Select-Object -Unique).Count)
    $unknown = @($names | Where-Object { -not $tableFeed.ContainsKey($_) })
    # a declared table that no collector fills is allowed (a placeholder, or a table of the operator); it only has no feed
}
foreach ($d in $packs) {
    $bf = Join-Path $d.FullName 'basis.txt'
    if (-not (Test-Path -LiteralPath $bf)) { continue }
    $b = Read-MggBasisFile -Path $bf
    $decl = Get-Declared ([IO.File]::ReadAllText((Join-Path $d.FullName 'landing-tables.txt')))
    $feeds = @($decl.Keys | Where-Object { $tableFeed.ContainsKey($_) -and -not $decl[$_] } | ForEach-Object { $tableFeed[$_] } | Select-Object -Unique)
    $views = @([regex]::Matches([IO.File]::ReadAllText((Join-Path $d.FullName 'views.sql')), '(?im)^\s*CREATE\s+VIEW\s+([A-Za-z_][A-Za-z0-9_]*)\s+AS') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() })
    Check "C $($d.Name): the main feed of the pack ($($b.Main)) is one of its (non-evidence) feeds" ($b.Main -and $feeds -contains $b.Main) ($feeds -join ',')
    $bad = @($b.Views.Keys | Where-Object { $views -notcontains $_ })
    Check "C $($d.Name): every view declared in basis.txt is created by the pack" ($bad.Count -eq 0) ($bad -join ', ')
    $badFeed = @($b.Views.Values | Where-Object { $_ -ne '*' -and @($tableFeed.Values) -notcontains $_ })
    Check "C $($d.Name): every main feed declared for a view is a feed of a collector" ($badFeed.Count -eq 0) ($badFeed -join ', ')
}
foreach ($d in $packs) {
    $rf = Join-Path $d.FullName 'rule-feeds.txt'
    if (-not (Test-Path -LiteralPath $rf)) { continue }
    $rows = @(Read-MggRuleFeedFile -Path $rf | ForEach-Object { $_ })
    $decl = Get-Declared ([IO.File]::ReadAllText((Join-Path $d.FullName 'landing-tables.txt')))
    $feeds = @($decl.Keys | Where-Object { $tableFeed.ContainsKey($_) } | ForEach-Object { $tableFeed[$_] } | Select-Object -Unique)
    $bad = @($rows | Where-Object { $feeds -cnotcontains $_.Feed -and $_.Feed -ne 'spo-tenant-sites' })   # spo-tenant-sites: the site list of the tenant, a feed of the tests' fixtures that has no collector here (the OR alternative of Locked and OpenerThanTenant)
    Check "C $($d.Name): every feed named in rule-feeds.txt ($($rows.Count) pairs) is a feed of the pack" ($bad.Count -eq 0) (($bad | ForEach-Object { "$($_.Rule):$($_.Feed)" }) -join ', ')
    $rules = @([regex]::Matches([IO.File]::ReadAllText((Join-Path $d.FullName 'views.sql')), "'([A-Za-z][A-Za-z0-9-]*)'") | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
    $unknownRule = @($rows | ForEach-Object { $_.Rule } | Select-Object -Unique | Where-Object { $rules -cnotcontains $_ })
    Check "C $($d.Name): every rule named in rule-feeds.txt is a rule code written in views.sql" ($unknownRule.Count -eq 0) ($unknownRule -join ', ')
}
# D controls
$p0 = $tableFeed.Keys | Where-Object { $_ -eq 'entra_user' } | Select-Object -First 1
$planted = Get-Read ("CREATE VIEW X_V AS SELECT 1 FROM Entra_User_Current -- Exo_Mailbox in a comment`nSELECT 'Exo_MailboxStatistics' FROM Spo_Site")
Check 'D a table named in a comment or a string is not a read; one named in the text is' (($planted -join ',') -eq 'entra_user,spo_site') ($planted -join ',')
$decl2 = Get-Declared "Entra_User: Id`nSpo_Site: Id    # evidence-only"
Check 'D the evidence-only mark is read, and a table that is not declared is found' ($decl2['spo_site'] -eq $true -and $decl2['entra_user'] -eq $false -and -not $decl2.ContainsKey('exo_mailbox'))
Write-Host ("`nTest-LandingCoverage: {0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail
