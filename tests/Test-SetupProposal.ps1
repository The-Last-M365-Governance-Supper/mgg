<#
.SYNOPSIS  Tests of the proposals of the Setup page: src\lib\Mgg.SetupProposal.psm1 (the classes, the boundaries of every threshold, the cap, the words, the platform list) and the store
           reads and writes behind it (Get-MggKeyProfile, Get-MggColumnProfile, Get-MggSetupTableRow, Set-MggSetupTableRow, Remove-MggSetupRow). The routes are in tests\Test-Console.ps1.
READS:  src\lib\Mgg.SetupProposal.psm1, src\lib\Mgg.Store.psm1, reports\engine\setup-proposals\*.json, the SQLite driver in lib\sqlite.
WRITES: one temporary database and one temporary folder under $env:TEMP, removed at the end. No network.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.SetupProposal.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

# ------------------------------------------------------------ the classifier on a fixture: 1000 objects, the default settings
$set = Get-MggProposalSetting
Check 'S1 the defaults: 10 proposals, floor 5%, unique 90% over at least 10 rows, long from 200 characters, 5 examples' ($set.MaxProposals -eq 10 -and $set.FloorPercent -eq 5 -and $set.UniquePercent -eq 90 -and $set.UniqueMinRows -eq 10 -and $set.LongLength -eq 200 -and $set.ExampleCount -eq 5)
$plat = Get-MggPlatformKeyPattern -ShippedPath (Join-Path $root 'reports\engine\setup-proposals\platform-keys.json')
function KeyP([long]$Filled, [long]$Distinct, [double]$Avg = 8, [long]$Empty = 0, [long]$Objects = -1) {
    # a key profile: Filled rows with a value (one row per object), Empty rows with none
    @{ PropertyKey = 'k'; Rows = $Filled + $Empty; Objects = $(if ($Objects -ge 0) { $Objects } else { $Filled + $Empty }); FilledObjects = $Filled; EmptyRows = $Empty; Distinct = $Distinct; AvgLength = $Avg; MaxLength = [long]$Avg; Examples = @(@{ Value = 'A'; Count = 120 }, @{ Value = 'B'; Count = 80 }, @{ Value = 'C'; Count = 30 }) }
}
function ClassOf($P, [string]$Name = 'contoso_x', [long]$Total = 1000, $Setting = $set, $Platform = $plat.Patterns) { (Get-MggKeyClass -Profile $P -TotalObjects $Total -Setting $Setting -Name $Name -Platform $Platform).Class }

Check 'C1 one key of each class: platform, empty, few, long, same, unique, candidate' ((ClassOf (KeyP 770 4) 'vti_title') -eq 'platform' -and (ClassOf (KeyP 0 0 0 600) 'a') -eq 'empty' -and (ClassOf (KeyP 30 3) 'a') -eq 'few' -and (ClassOf (KeyP 800 700 450) 'a') -eq 'long' -and (ClassOf (KeyP 800 1) 'a') -eq 'same' -and (ClassOf (KeyP 800 790) 'a') -eq 'unique' -and (ClassOf (KeyP 770 4) 'a') -eq 'candidate')
# the platform list: names, case, and a negative control
Check 'C2 platform: matches by name whatever the evidence says (a constant, a rare key, a blob)' ((ClassOf (KeyP 800 1) 'vti_extenderversion') -eq 'platform' -and (ClassOf (KeyP 3 1) '__InheritsMasterUrl') -eq 'platform' -and (ClassOf (KeyP 800 700 450) 'SRCH_SB_SET_SITE') -eq 'platform')
Check 'C2 platform: case is ignored; the pattern is anchored (a name that only contains the prefix is not matched)' ((ClassOf (KeyP 770 4) 'VTI_Title') -eq 'platform' -and (ClassOf (KeyP 770 4) 'my_vti_title') -eq 'candidate' -and (ClassOf (KeyP 770 4) 'avti_x') -eq 'candidate')
Check 'C2 platform NC: with no pattern list nothing is platform' ((ClassOf (KeyP 770 4) 'vti_title' 1000 $set @()) -eq 'candidate')
# few: below the floor, the floor itself is not few
Check 'C3 few: 49 of 1000 (4.9%) is few, 50 (5.0%) is not; the share counts the objects with a value, not the empty ones' ((ClassOf (KeyP 49 3)) -eq 'few' -and (ClassOf (KeyP 50 3)) -eq 'candidate' -and (ClassOf (KeyP 49 3 8 900)) -eq 'few' -and (ClassOf (KeyP 50 3 8 900)) -eq 'candidate')
# long: average length from the setting upward
Check 'C4 long: an average of 199 is not long, 200 is' ((ClassOf (KeyP 800 50 199)) -eq 'candidate' -and (ClassOf (KeyP 800 50 200)) -eq 'long')
# same: one value; two values is not
Check 'C5 same: one value on 800 objects is same, two values is a candidate' ((ClassOf (KeyP 800 1)) -eq 'same' -and (ClassOf (KeyP 800 2)) -eq 'candidate')
# unique: 90% of the filled rows distinct, over at least 10 rows
Check 'C6 unique: 90 distinct over 100 rows is unique, 89 is a candidate' ((ClassOf (KeyP 100 90) 'a' 100) -eq 'unique' -and (ClassOf (KeyP 100 89) 'a' 100) -eq 'candidate')
Check 'C6 unique: 10 rows all different is unique, 9 rows all different is not (too few rows to say)' ((ClassOf (KeyP 10 10) 'a' 100) -eq 'unique' -and (ClassOf (KeyP 9 9) 'a' 100) -eq 'candidate')
# the order of the checks: a blob that is also unique is "long"; a rare constant is "few"; empty before few
Check 'C7 the order: long before unique, few before same, empty before few' ((ClassOf (KeyP 800 800 450)) -eq 'long' -and (ClassOf (KeyP 20 1)) -eq 'few' -and (ClassOf (KeyP 0 0 0 5)) -eq 'empty')
# free text of a column: never interpreted, whatever the evidence
$fc = Get-MggKeyClass -Profile @{ Filled = 920; Distinct = 11; AvgLength = 6; Examples = @() } -TotalObjects 1000 -Setting $set -Name 'Notes' -Platform $plat.Patterns -FreeText
$nc = Get-MggKeyClass -Profile @{ Filled = 920; Distinct = 11; AvgLength = 6; Examples = @() } -TotalObjects 1000 -Setting $set -Name 'Notes' -Platform $plat.Patterns
Check 'C8 a column declared as free text is class freetext; the same evidence without the declaration is a candidate' ($fc.Class -eq 'freetext' -and $nc.Class -eq 'candidate')
# the settings move the boundaries, both ways
$s2 = Get-MggProposalSetting -Override @{ floorPercent = 10; longLength = 100; uniquePercent = 50; uniqueMinRows = 4 }
Check 'C9 settings: floor 10% makes 50 of 1000 few; long from 100; unique from 50%; the defaults do not' ((ClassOf (KeyP 50 3) 'a' 1000 $s2) -eq 'few' -and (ClassOf (KeyP 800 50 100) 'a' 1000 $s2) -eq 'long' -and (ClassOf (KeyP 100 50) 'a' 100 $s2) -eq 'unique' -and (ClassOf (KeyP 100 50) 'a' 100) -eq 'candidate' -and (ClassOf (KeyP 50 3)) -eq 'candidate')
$bad = 0; foreach ($o in @(@{ maxProposals = 0 }, @{ maxProposals = 'ten' }, @{ floorPercent = 101 }, @{ nonsense = 1 }, @{ longLength = -5 })) { try { $null = Get-MggProposalSetting -Override $o } catch { $bad++ } }
Check 'C9 settings: a value out of range, not a number or an unknown name is an error that names it, never a silent default' ($bad -eq 5)

# the proposal in words, from the evidence only
$t = Get-MggProposalText -Profile (KeyP 770 4 8 0 770) -TotalObjects 1000 -Noun 'sites'
Check 'T1 the proposal reads: Filled on 77% of sites with 4 different values (examples: ...). It looks like a classification. Use it as a column?' ($t -ceq 'Filled on 77% of sites with 4 different values (examples: A (120), B (80), C (30)). It looks like a classification: a few values shared by many. Use it as a column?') $t
$t2 = Get-MggProposalText -Profile (KeyP 920 11) -TotalObjects 1000 -Subject 'Extension attribute 3' -Noun 'people' -Kind column
Check 'T2 a column: "Extension attribute 3 is filled for 92% of people and has 11 different values (examples ...)"; it asks what it means and does not say' ($t2 -like 'Extension attribute 3 is filled for 92% of people and has 11 different values (examples: A (120), B (80), C (30)).*What does it mean in your organisation?' -and $t2 -notmatch 'is a type|is the unit|is a cost') $t2
Check 'T3 percent: below 1% is "<1%", empty is 0%, 100% stays 100%' ((Format-MggPercent 0.004) -eq '<1%' -and (Format-MggPercent 0) -eq '0%' -and (Format-MggPercent 1) -eq '100%' -and (Format-MggPercent 0.774) -eq '77%')

# the cap of ten, the ranking, and what waits
function Items([int]$N) { @(for ($i = 1; $i -le $N; $i++) { $f = 1000 - $i * 10; @{ Name = ('cand_{0:D2}' -f $i); Profile = (KeyP $f 5) } }) }
$r = Get-MggProposalSet -Item (Items 25) -TotalObjects 1000 -Setting $set -Platform $plat.Patterns -Noun sites
Check 'P1 25 candidates: ten proposals, the other fifteen wait with their own reason; nothing is lost' (@($r.Proposals).Count -eq 10 -and $r.Counts['waiting'] -eq 15 -and @($r.Aside).Count -eq 15 -and $r.Counts['candidate'] -eq 10 -and $r.Candidates -eq 25)
Check 'P1 the proposals are the best ten by score (the widest first), in order' ((@($r.Proposals | ForEach-Object { $_.Name }) -join ',') -ceq (@(1..10 | ForEach-Object { 'cand_{0:D2}' -f $_ }) -join ',') -and $r.Proposals[0].Score -gt $r.Proposals[9].Score)
$r9 = Get-MggProposalSet -Item (Items 9) -TotalObjects 1000 -Setting $set -Platform $plat.Patterns -Noun sites
Check 'P1 NC nine candidates: all nine proposed, none waits' (@($r9.Proposals).Count -eq 9 -and @($r9.Aside).Count -eq 0)
$r3 = Get-MggProposalSet -Item (Items 25) -TotalObjects 1000 -Setting (Get-MggProposalSetting -Override @{ maxProposals = 3 }) -Platform $plat.Patterns -Noun sites
Check 'P2 the cap is a setting: 3 gives 3' (@($r3.Proposals).Count -eq 3 -and $r3.Counts['waiting'] -eq 22)
# separation counts: a key with few values on many objects ranks above one with many values on as many
$rk = Get-MggProposalSet -Item @(@{ Name = 'many_values'; Profile = (KeyP 900 400) }, @{ Name = 'few_values'; Profile = (KeyP 900 4) }) -TotalObjects 1000 -Setting $set -Platform $plat.Patterns
Check 'P3 ranking: 4 values over 900 objects before 400 values over 900 objects; the same score is ordered by name' ($rk.Proposals[0].Name -eq 'few_values' -and $rk.Proposals[1].Name -eq 'many_values')
$tie = Get-MggProposalSet -Item @(@{ Name = 'b_key'; Profile = (KeyP 500 5) }, @{ Name = 'a_key'; Profile = (KeyP 500 5) }) -TotalObjects 1000 -Setting $set -Platform $plat.Patterns
Check 'P3 a tie is broken by name' ($tie.Proposals[0].Name -eq 'a_key')
# remembered answers are never proposed again
$rm = Get-MggProposalSet -Item @(@{ Name = 'Keep_Later'; Profile = (KeyP 770 4) }, @{ Name = 'Keep_Never'; Profile = (KeyP 770 4) }, @{ Name = 'Open_One'; Profile = (KeyP 770 4) }) -TotalObjects 1000 -Setting $set -Platform $plat.Patterns -Remembered @{ keep_later = 'later'; keep_never = 'never' }
Check 'P4 not now and never are remembered: those keys are not proposed, they sit in the set-aside under their own class; the third key is still proposed' (@($rm.Proposals).Count -eq 1 -and $rm.Proposals[0].Name -eq 'Open_One' -and $rm.Counts['later'] -eq 1 -and $rm.Counts['never'] -eq 1 -and @($rm.Aside | Where-Object { $_.Class -eq 'never' -and $_.Name -eq 'Keep_Never' }).Count -eq 1)
# every key is in exactly one place
$all = @(1..30 | ForEach-Object { @{ Name = "k$_"; Profile = (KeyP (10 + $_ * 30) ($_ % 7 + 1)) } })
$ra = Get-MggProposalSet -Item $all -TotalObjects 1000 -Setting $set -Platform $plat.Patterns
Check 'P5 every key is either proposed or set aside, never both, never neither' (@($ra.Proposals).Count + @($ra.Aside).Count -eq 30 -and (@($ra.Proposals | ForEach-Object { $_.Name }) | Where-Object { $n = $_; @($ra.Aside | Where-Object { $_.Name -eq $n }).Count }).Count -eq 0)

# ------------------------------------------------------------ the platform list as data
$shipped = Join-Path $root 'reports\engine\setup-proposals\platform-keys.json'
$j = [IO.File]::ReadAllText($shipped) | ConvertFrom-Json -AsHashtable
Check 'D1 the shipped list is dated and every pattern says where it comes from and how sure it is' ($j.asOf -match '^\d{4}-\d\d-\d\d$' -and @($j.patterns).Count -ge 4 -and @($j.patterns | Where-Object { -not $_.origin -or $_.certainty -notin 'documented', 'likely', 'uncertain' }).Count -eq 0)
Check 'D1 the uncertain ones are marked as such' (@($j.patterns | Where-Object { $_.certainty -eq 'uncertain' }).Count -ge 1)
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-proposal-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$db = Join-Path $tmp 't.db'
try {
    $local = Join-Path $tmp 'platform-keys.json'
    [IO.File]::WriteAllText($local, '{ "patterns": [ { "pattern": "contoso_internal_*", "origin": "our own tooling", "certainty": "documented" } ] }')
    $both = Get-MggPlatformKeyPattern -ShippedPath $shipped -LocalPath $local
    Check 'D2 the customer''s file adds to the shipped list and never replaces it' (@($both.Patterns).Count -eq @($j.patterns).Count + 1 -and (Find-MggPlatformKey -Key 'contoso_internal_x' -Pattern $both.Patterns).From -eq 'customer' -and (Find-MggPlatformKey -Key 'vti_title' -Pattern $both.Patterns).From -eq 'shipped' -and -not (Find-MggPlatformKey -Key 'contoso_internal_x' -Pattern $plat.Patterns))
    [IO.File]::WriteAllText($local, '{ "patterns": [ { "origin": "no pattern" } ] }')
    $e1 = $null; try { $null = Get-MggPlatformKeyPattern -ShippedPath $shipped -LocalPath $local } catch { $e1 = $_.Exception.Message }
    [IO.File]::WriteAllText($local, '{ not json')
    $e2 = $null; try { $null = Get-MggPlatformKeyPattern -ShippedPath $shipped -LocalPath $local } catch { $e2 = $_.Exception.Message }
    Check 'D3 a customer file with a pattern missing, or that is not JSON, is an error that says so' ($e1 -like '*no ''pattern'' text*' -and $e2 -like '*not valid JSON*') "$e1 | $e2"
    Check 'D3 no customer file is fine' (@((Get-MggPlatformKeyPattern -ShippedPath $shipped -LocalPath (Join-Path $tmp 'absent.json')).Patterns).Count -eq @($j.patterns).Count)

    # ------------------------------------------------------------ the store reads
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE TABLE Bag_Current (SiteId TEXT, PropertyKey TEXT, PropertyValue TEXT)'
        $ins = { param($site, $key, $val) $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO Bag_Current VALUES (@a, @b, @c)' -Parameters @{ a = $site; b = $key; c = $val } }
        Use-MggTransaction -Store $s -Script {
            foreach ($i in 1..40) {
                & $ins "s$i" 'Class' @('Open', 'Open', 'Open', 'Internal', 'Secret')[$i % 5]                 # 5 values: Open 24, Internal 8, Secret 8 (i%5: 0 Open? see below)
                & $ins "s$i" 'Ref' "REF-$i"                                                                  # one value per site
                & $ins "s$i" 'Const' 'x'
                if ($i -le 1) { & $ins "s$i" 'RARE' 'r' }
                if ($i % 2 -eq 0) { & $ins "s$i" 'Half' '' } else { & $ins "s$i" 'half' "v$($i % 3)" }       # the same key in two cases; half of the values empty
            }
            & $ins 's1' 'Done' 'd'
        }
        $null = Invoke-MggNonQuery -Store $s -Sql "INSERT INTO PropertySetup (SetupName, Source, PropertyKey, OutputName, Enabled) VALUES ('standard', 'src', 'Done', 'Done', 1), ('console-never', 'src', 'ref', '(never)', 0)"
        $pr = Get-MggKeyProfile -Store $s -Table 'Bag_Current' -NameColumn 'PropertyKey' -ValueColumn 'PropertyValue' -CountColumn 'SiteId' -Source 'src'
        $by = @{}; foreach ($k in $pr.Keys) { $by[$k.PropertyKey.ToLowerInvariant()] = $k }
        Check 'R1 the profile: all sites counted once; the key of a setup row is left out; keys group without regard to case' ($pr.TotalObjects -eq 40 -and -not $by.ContainsKey('done') -and $by.ContainsKey('half') -and -not $by.ContainsKey('ref') -and $by.Count -eq 4) "keys: $($by.Keys -join ',')"
        Check 'R1 the numbers of a key: rows, objects, values, empty rows, average length' ($by['class'].Rows -eq 40 -and $by['class'].Objects -eq 40 -and $by['class'].Distinct -eq 3 -and $by['const'].Distinct -eq 1 -and $by['rare'].Objects -eq 1 -and $by['half'].Rows -eq 40 -and $by['half'].EmptyRows -eq 20 -and $by['half'].FilledObjects -eq 20 -and $by['half'].Distinct -eq 3 -and $by['const'].AvgLength -eq 1)
        $ex = @($by['class'].Examples)
        Check 'R1 the examples: the most frequent first with their counts, at most five' ($ex.Count -eq 3 -and $ex[0].Count -ge $ex[1].Count -and $ex[1].Count -ge $ex[2].Count -and (($ex | ForEach-Object { $_.Count } | Measure-Object -Sum).Sum) -eq 40)
        $kept = Get-MggKeyProfile -Store $s -Table 'Bag_Current' -NameColumn 'PropertyKey' -ValueColumn 'PropertyValue' -CountColumn 'SiteId' -Source 'src' -KeepSetName 'console-never'
        Check 'R2 a key remembered as "never" is still profiled when its set is named, so the page can show it; a key of another set is not' (@($kept.Keys | Where-Object { $_.PropertyKey -eq 'Ref' }).Count -eq 1 -and @($kept.Keys | Where-Object { $_.PropertyKey -eq 'Done' }).Count -eq 0)
        $two = Get-MggKeyProfile -Store $s -Table 'Bag_Current' -NameColumn 'PropertyKey' -ValueColumn 'PropertyValue' -CountColumn 'SiteId' -Source 'src' -ExampleCount 2
        Check 'R3 ExampleCount cuts the examples' (@(@($two.Keys | Where-Object { $_.PropertyKey -eq 'half' })[0].Examples).Count -eq 2)
        $none = Get-MggKeyProfile -Store $s -Table 'Bag_Current' -NameColumn 'PropertyKey' -ValueColumn 'PropertyValue' -CountColumn 'SiteId' -Source 'other-src'
        Check 'R4 NC another source has no setup rows: every key is listed (6 with the two that src has)' (@($none.Keys).Count -eq 6)
        $e3 = $null; try { $null = Get-MggKeyProfile -Store $s -Table 'Bag_Current; DROP TABLE Meta' -NameColumn 'PropertyKey' -ValueColumn 'PropertyValue' -Source 'src' } catch { $e3 = $_.Exception.Message }
        Check 'R5 a table or column name that is not a plain name is refused before any SQL' ($e3 -and (Invoke-MggQuery -Store $s -Sql 'SELECT COUNT(*) AS N FROM Meta')[0].N -ge 1) $e3
        # the classifier on the store's numbers: one key of each class, end to end
        $items = @(foreach ($k in $pr.Keys) { @{ Name = $k.PropertyKey; Profile = $k } })
        $one = Get-MggProposalSet -Item $items -TotalObjects $pr.TotalObjects -Setting $set -Platform $plat.Patterns -Noun sites
        $cl = @{}; foreach ($a in $one.Aside) { $cl[$a.Name] = $a.Class }; foreach ($p in $one.Proposals) { $cl[$p.Name] = 'proposed' }
        Check 'R6 end to end on the store: Class is proposed, Const is same, RARE is few, half (20 filled, 3 values) is proposed' ($cl['Class'] -eq 'proposed' -and $cl['Const'] -eq 'same' -and $cl['RARE'] -eq 'few' -and $cl['half'] -eq 'proposed') (($cl.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ',')

        # columns of one table
        $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE TABLE Person_Current (Id TEXT, Dept TEXT, Code TEXT, Notes TEXT)'
        Use-MggTransaction -Store $s -Script { foreach ($i in 1..50) { $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO Person_Current VALUES (@a, @b, @c, @d)' -Parameters @{ a = "p$i"; b = $(if ($i -le 40) { @('X', 'Y')[$i % 2] } else { $null }); c = "C$i"; d = $(if ($i % 2) { '' } else { $null }) } } }
        $cp = Get-MggColumnProfile -Store $s -Table 'Person_Current' -Column 'Dept', 'Code', 'Notes', 'NoSuchColumn' -IdColumn 'Id'
        $cb = @{}; foreach ($c in $cp.Columns) { $cb[$c.Column] = $c }
        Check 'R7 the column profile: total, filled, distinct, examples; an empty column has filled 0; a column the table lacks is left out' ($cp.TotalObjects -eq 50 -and $cb['Dept'].Filled -eq 40 -and $cb['Dept'].Distinct -eq 2 -and @($cb['Dept'].Examples).Count -eq 2 -and $cb['Code'].Distinct -eq 50 -and $cb['Notes'].Filled -eq 0 -and -not $cb.ContainsKey('NoSuchColumn'))

        # the setup rows and tables
        Check 'W1 a setup table that is not there reads as no rows' (@(Get-MggSetupTableRow -Store $s -Table 'Setup_Nothing').Count -eq 0)
        $w1 = Set-MggSetupTableRow -Store $s -Table 'Setup_Demo' -Columns 'Name', 'Value' -KeyColumn 'Name' -Values @{ Name = 'A'; Value = '1' }
        $w2 = Set-MggSetupTableRow -Store $s -Table 'Setup_Demo' -Columns 'Name', 'Value' -KeyColumn 'Name' -Values @{ Name = 'B'; Value = '2' }
        $w3 = Set-MggSetupTableRow -Store $s -Table 'Setup_Demo' -Columns 'Name', 'Value' -KeyColumn 'Name' -Values @{ Name = ' a '; Value = '9' }
        $rows = @(Get-MggSetupTableRow -Store $s -Table 'Setup_Demo')
        Check 'W1 a row is added, then replaced (the key matches without regard to case and spaces); other rows stay' ($w1 -eq 'added' -and $w2 -eq 'added' -and $w3 -eq 'replaced' -and $rows.Count -eq 2 -and @($rows | Where-Object { $_.Value -eq '9' }).Count -eq 1 -and @($rows | Where-Object { $_.Name -eq 'B' -and $_.Value -eq '2' }).Count -eq 1)
        Check 'W1 the write stamps the table (the kept results that read it go stale)' ($null -ne (Get-MggMeta -Store $s -Key 'SetupTableUtc:Demo'))
        $e4 = $null; try { $null = Set-MggSetupTableRow -Store $s -Table 'Meta' -Columns 'Key', 'Value' -KeyColumn 'Key' -Values @{ Key = 'x'; Value = 'y' } } catch { $e4 = $_.Exception.Message }
        $e5 = $null; try { $null = Get-MggSetupTableRow -Store $s -Table 'Feed' } catch { $e5 = $_.Exception.Message }
        Check 'W2 NC only tables named Setup_... can be read or written this way' ($e4 -like '*Setup_*' -and $e5 -like '*Setup_*' -and (Invoke-MggQuery -Store $s -Sql 'SELECT COUNT(*) AS N FROM Meta WHERE "Key" = ''x''')[0].N -eq 0) "$e4 | $e5"
        $n1 = Remove-MggSetupRow -Store $s -Source 'src' -PropertyKey 'REF'; $n2 = Remove-MggSetupRow -Store $s -Source 'src' -PropertyKey 'REF'
        Check 'W3 a remembered answer is removed (key case ignored); removing it again changes nothing' ($n1 -eq 1 -and $n2 -eq 0 -and @(Get-MggSetupRow -Store $s -Source 'src' | Where-Object { $_.PropertyKey -eq 'ref' }).Count -eq 0)
    } finally { Close-MggStore -Store $s }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host ''
Write-Host "Test-SetupProposal: $script:pass passed, $script:fail failed"
exit $script:fail
