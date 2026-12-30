<#
.SYNOPSIS  The static guard for the owner's rule of 24 December 2026: a person's last sign-in date is collected and shown as a plain fact, and nothing reads it. It fails when a sign-in column of a person
           (LastSignIn, LastSignInDateTime, LastNonInteractiveSignInDateTime, LastSuccessfulSignInDateTime, DaysSinceSignIn, or any column or label derived from them) appears in a WHERE, a CASE, an ORDER BY,
           a GROUP BY, a join condition, an aggregate, a rule or any expression, in any view of any pack or in any dashboard query.
.DESCRIPTION
THE MARKER of a look-up or export view: its name ends in _Person, _Lookup or _Export (Identity_Person, Licence_Person). Only such a view, and a dashboard query that reads one, may carry a sign-in
column, and only as a PLAIN SELECTED COLUMN (optionally wrapped in substr, replace, coalesce, nullif or ifnull, and then ending in AS <a sign-in name>). The sign-in activity of an APPLICATION (a service
principal: Entra_AppSignInActivity, the Apps pack) is allowed: an application is an object, not a person; the Apps pack must still never read the person's table.
The checker is tools\lib\SignInGuard.ps1. Groups: A the files of every pack (views, notification views, dashboards), B the checker proved on planted text (the old INACTIVE-LICENSED definition must FAIL, an
application's sign-in in a rule must PASS, a plain column in a look-up view must pass, every other use must fail), C the documentation names the marker.
READS:  reports\*\views.sql, reports\*\grafana\*.json, dashboards\*.json, notify\views.sql, src\sql\*.sql, tests\fixtures\signin-guard\*, tools\lib\SignInGuard.ps1, docs\field-guide\report-identity.md. WRITES: nothing.
Exit code = number of failed checks. No SQLite needed.
#>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')      # the rule: the dashboards of a pack = grafana-generated when switched, else grafana
. (Join-Path $root 'tools\lib\SignInGuard.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
function Sample([string]$Sql, [bool]$Marked) { @(Find-MggSignInBreaches $Sql $Marked 'sample') }

# ================================================================ A  every file
$packs = @(Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Directory | Sort-Object Name)
$nViews = 0; $nQueries = 0; $nMarked = 0; $allBreaches = [System.Collections.Generic.List[string]]::new()
foreach ($p in $packs) {
    $vf = Join-Path $p.FullName 'views.sql'
    if (-not (Test-Path -LiteralPath $vf)) { continue }
    $text = [IO.File]::ReadAllText($vf)
    $views = Get-MggViewBodies $text
    $nViews += $views.Count
    $isApps = ($p.Name -eq 'apps')
    $pb = [System.Collections.Generic.List[string]]::new()
    foreach ($v in $views) {
        $marked = Test-MggMarkedViewName $v.Name; if ($marked) { $nMarked++ }
        if ($isApps) {
            # applications' sign-ins are the Apps pack's business; the person's table is not
            if ($v.Sql -match '(?i)\bEntra_UserSignInActivity\b') { $pb.Add("$($p.Name)/$($v.Name) reads the person's sign-in table") }
            continue
        }
        foreach ($x in (Find-MggSignInBreaches $v.Sql $marked "$($p.Name)/$($v.Name)")) { $pb.Add($x) }
    }
    foreach ($x in $pb) { $allBreaches.Add($x) }
    Check "A1 $($p.Name): no view reads a person's sign-in except as a plain column of a look-up or export view ($($views.Count) views)" ($pb.Count -eq 0 -and $views.Count -gt 0) ($pb -join ' | ')
}
$extra = [System.Collections.Generic.List[object]]::new()
$nv = Join-Path $root 'notify\views.sql'; if (Test-Path -LiteralPath $nv) { $extra.Add(@{ Label = 'notify'; Text = [IO.File]::ReadAllText($nv) }) }
foreach ($f in @(Get-ChildItem -Path (Join-Path $root 'src\sql\*.sql') -ErrorAction SilentlyContinue)) { $extra.Add(@{ Label = "src/sql/$($f.Name)"; Text = [IO.File]::ReadAllText($f.FullName) }) }
foreach ($e in $extra) {
    $pb = [System.Collections.Generic.List[string]]::new()
    foreach ($v in (Get-MggViewBodies $e.Text)) { $nViews++; foreach ($x in (Find-MggSignInBreaches $v.Sql (Test-MggMarkedViewName $v.Name) "$($e.Label)/$($v.Name)")) { $pb.Add($x) } }
    foreach ($x in $pb) { $allBreaches.Add($x) }
    Check "A2 $($e.Label): no view reads a person's sign-in" ($pb.Count -eq 0) ($pb -join ' | ')
}
Check "A3 views checked: $nViews, of them look-up or export views (name ends in Person, Lookup or Export): $nMarked" ($nViews -gt 150 -and $nMarked -ge 2)

$dashFiles = @(Get-MggPackDashboardFiles -ReportsPath (Join-Path $root 'reports') -Quiet) + @(Get-ChildItem -Path (Join-Path $root 'dashboards\*.json') -ErrorAction SilentlyContinue)
$dashBreaches = [System.Collections.Generic.List[string]]::new()
foreach ($f in $dashFiles) {
    $pack = if ($f.FullName -match '[\\/]reports[\\/]([^\\/]+)[\\/]grafana(-generated)?[\\/]') { $Matches[1] } else { '' }
    $j = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json -Depth 60
    foreach ($q in @(Get-MggDashboardQueries $j)) {
        $nQueries++
        if ($pack -eq 'apps') { if ($q -match '(?i)\bEntra_UserSignInActivity') { $dashBreaches.Add("$($f.Name) reads the person's sign-in table") }; continue }
        $tk = Get-MggSqlTokens $q
        $readsMarked = $false; foreach ($x in $tk) { if ($x.T -in 'w', 'q' -and (Test-MggMarkedViewName $x.V)) { $readsMarked = $true } }      # a generated page quotes every view name
        foreach ($x in (Find-MggSignInBreaches $q $readsMarked $f.Name)) { $dashBreaches.Add($x) }
    }
}
foreach ($x in $dashBreaches) { $allBreaches.Add($x) }
Check "A4 no dashboard query ($nQueries queries in $($dashFiles.Count) files) reads, shows by calculation, sorts, counts or colours by a person's sign-in; only a plain column of a look-up view may be shown" ($dashBreaches.Count -eq 0 -and $nQueries -gt 500) ($dashBreaches -join ' | ')
foreach ($f in $dashFiles) {
    $raw = Get-Content -LiteralPath $f.FullName -Raw
    $pack = if ($f.FullName -match '[\\/]reports[\\/]([^\\/]+)[\\/]grafana(-generated)?[\\/]') { $Matches[1] } else { '' }
    if ($pack -eq 'apps') { continue }
    $j = $raw | ConvertFrom-Json -Depth 60
    $bad = @()
    $flat = $null; $flat = { param($ps) foreach ($p in @($ps)) { $p; if ($p.panels) { & $flat $p.panels } } }
    foreach ($p in @(& $flat $j.panels)) {
        # a mapping, an override or a threshold that colours a column by a sign-in label would be a colour by sign-in
        foreach ($o in @($p.fieldConfig.overrides)) { if ($o.matcher.options -is [string] -and $o.matcher.options -match '(?i)^(Days since (the )?(last )?sign-?in|Last sign-?in( \(.*)?$)' -and (@($o.properties | Where-Object { $_.id -in 'color', 'mappings', 'thresholds', 'custom.cellOptions' }).Count -gt 0)) { $bad += "$($p.title) / $($o.matcher.options)" } }
    }
    if ($bad.Count) { Check "A5 $($f.Name): no override colours a column by sign-in" $false ($bad -join '; ') }
}
Check 'A5 no dashboard override colours a column by a sign-in label' $true

# ================================================================ B  the checker, proved on planted text
$old = [IO.File]::ReadAllText((Join-Path $root 'tests\fixtures\signin-guard\old-identity-inactive-licensed.sql'))
$oldViews = Get-MggViewBodies $old
$oldBreaches = @(); foreach ($v in $oldViews) { $oldBreaches += @(Find-MggSignInBreaches $v.Sql (Test-MggMarkedViewName $v.Name) "old/$($v.Name)") }
Check 'B1 NEGATIVE CONTROL: the old Identity_User and Identity_Inactive (the rule INACTIVE-LICENSED, ActivityBand, IsInactive, SignedInRecently, DaysSinceSignIn, FlagGuestNever, FlagGuestInactive) make the guard FAIL' ($oldViews.Count -eq 2 -and $oldBreaches.Count -ge 5 -and (($oldBreaches -join ' ') -match 'LastSignIn' ) -and (($oldBreaches -join ' ') -match 'old/Identity_Inactive')) ($oldBreaches -join ' | ')
Check 'B1 the old text names the very constructs of the defect (a CASE on the sign-in, a comparison with the clock-built cut, a flag built on it)' ($old -match 'INACTIVE-LICENSED' -and $old -match 'ActivityBand' -and $old -match 'IsInactive' -and $old -match "'now'" -and $old -match 'DaysSinceSignIn' -and $old -match 'FlagGuestNever' -and $old -match 'FlagGuestInactive')

$appRule = @'
CREATE VIEW Apps_UnusedByRule AS
WITH s AS (SELECT AppId, LastSignInDateTime, CAST(julianday(date('now')) - julianday(substr(LastSignInDateTime, 1, 10)) AS INTEGER) AS DaysSinceSignIn FROM Entra_AppSignInActivity_Current)
SELECT AppId, CASE WHEN DaysSinceSignIn > 90 THEN 'Unused' ELSE 'Used' END AS UseStatus FROM s WHERE LastSignInDateTime IS NOT NULL ORDER BY DaysSinceSignIn DESC;
'@
Check 'B2 an APPLICATION''s sign-in in a CASE, a WHERE and an ORDER BY passes (an application is an object, not a person)' ((Sample (Get-MggViewBodies $appRule)[0].Sql $false).Count -eq 0)
Check 'B2 the same text over the person''s table fails' ((Sample ((Get-MggViewBodies $appRule)[0].Sql -replace 'Entra_AppSignInActivity', 'Entra_UserSignInActivity') $false).Count -ge 3)

$plain = 'SELECT u.UserId, sg.LastSignInInteractive, sg.LastSignInNonInteractive, sf.Collected AS SignInDataCollected FROM Identity_User u CROSS JOIN sf LEFT JOIN sg ON sg.UserId = u.UserId'
Check 'B3 a plain selected column of a look-up or export view passes' ((Sample $plain $true).Count -eq 0)
Check 'B3 the same select in a view that is not marked fails' ((Sample $plain $false).Count -ge 2)
Check 'B3 wrapped in display functions with an alias that is a sign-in name passes' ((Sample "SELECT COALESCE(replace(substr(LastSignInDateTime, 1, 16), 'T', ' '), 'none') AS LastSignInShown FROM Entra_UserSignInActivity_Current" $true).Count -eq 0)
$cases = [ordered]@{
    'a CASE'                    = "SELECT CASE WHEN LastSignIn IS NULL THEN 'never' ELSE 'seen' END AS Band FROM Identity_Person"
    'a WHERE'                   = 'SELECT UserId FROM Identity_Person WHERE LastSignIn < ''2026-01-01'''
    'an ORDER BY'               = 'SELECT UserId FROM Identity_Person ORDER BY LastSignInInteractive DESC'
    'a GROUP BY'                = 'SELECT COUNT(*) FROM Identity_Person GROUP BY LastSignInInteractive'
    'a join condition'          = 'SELECT a.UserId FROM Identity_Person a JOIN Identity_Person b ON a.LastSignInInteractive = b.LastSignInInteractive'
    'an aggregate'              = 'SELECT MAX(LastSignInInteractive) FROM Identity_Person'
    'an aggregate (a count)'    = 'SELECT COUNT(LastSignInInteractive) AS N FROM Identity_Person'
    'a scalar max of the three' = 'SELECT max(LastSignInDateTime, LastNonInteractiveSignInDateTime) AS LastSignIn FROM Entra_UserSignInActivity_Current'
    'a day count'               = 'SELECT julianday(LastSignInInteractive) - julianday(x) AS D FROM Identity_Person'
    'a concatenation'           = "SELECT 'last ' || LastSignInInteractive AS Detail FROM Identity_Person"
    'a derived name'            = 'SELECT DaysSinceSignIn FROM Identity_Person WHERE DaysSinceSignIn > 5'
    'a rename to a name that hides it' = 'SELECT LastSignInInteractive AS Seen FROM Identity_Person'
    'a HAVING'                  = 'SELECT 1 FROM Identity_Person GROUP BY 1 HAVING LastSignInInteractive IS NULL'
    'a subquery in the select'  = 'SELECT (SELECT LastSignInInteractive FROM Identity_Person LIMIT 1) + 1 AS LastSignInX'
    'a window function'         = 'SELECT ROW_NUMBER() OVER (ORDER BY LastSignInInteractive) AS Rn FROM Identity_Person'
    'an IN list'                = 'SELECT 1 FROM Identity_Person WHERE UserId IN (SELECT UserId FROM x WHERE LastSignInInteractive < 5)'
    'the quoted label in a sort' = 'SELECT UserId, LastSignInInteractive AS "Last sign-in" FROM Identity_Person ORDER BY "Last sign-in"'
    'a lower-case spelling'     = 'SELECT 1 FROM Identity_Person WHERE lastsignindatetime < 5'
}
foreach ($k in $cases.Keys) { Check "B4 in a look-up view, $k fails" ((Sample $cases[$k] $true).Count -ge 1) $cases[$k] }
Check 'B5 words that merely contain the letters do not match (Assigning, GroupsAssigning, signing)' ((Sample 'SELECT GroupsAssigning, Assigning AS x, "Sign-in protection" FROM t WHERE GroupsAssigning > 1 ORDER BY Assigning' $false).Count -eq 0)
Check 'B5 comments and strings are not code (a sign-in name in a comment or a string passes)' ((Sample "-- LastSignIn in a comment`nSELECT 'LastSignIn in a string' AS Note FROM t /* DaysSinceSignIn */" $false).Count -eq 0)

# ================================================================ C  the marker is documented
$doc = [IO.File]::ReadAllText((Join-Path $root 'docs\field-guide\report-identity.md'))
Check 'C1 the field guide names the marker (a view whose name ends in Person, Lookup or Export) and this test' ($doc -match 'Person`, `Lookup` or `Export' -and $doc -match 'Test-SignInGuard')
Check 'C2 the guard''s marker function agrees with the two views that carry the sign-in' ((Test-MggMarkedViewName 'Identity_Person') -and (Test-MggMarkedViewName 'Licence_Person') -and -not (Test-MggMarkedViewName 'Identity_User') -and -not (Test-MggMarkedViewName 'Identity_Personnel'))

Write-Host ("Test-SignInGuard: {0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail
