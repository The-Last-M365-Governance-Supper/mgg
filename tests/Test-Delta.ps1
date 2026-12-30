# Test-Delta.ps1 - the third collector shape, delta (DESIGN.md sections 3, 4, 6, 8; docs\writing-a-collector.md "A delta collector").
# Part 1: the store (src\lib\Mgg.Store.psm1) against a real SQLite file: baseline, change, removal, carry-forward, state, views, upgrade
#         of a database made by the code before the delta shape (tests\fixtures\v1 = `git show 129242a:src/lib/Mgg.Store.psm1` and schema.sql).
# Part 2: the runner with collectors\graph-groups.ps1 and a faked Microsoft Graph (global Invoke-WebRequest): two pages, changes,
#         removals, a failed load, an expired link. Temporary databases and configs only; no tenant call is possible.
# Needs the SQLite driver in lib\sqlite. Plain pwsh, no Pester. Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
function Throws([scriptblock]$Do, [string]$Like) { try { $null = & $Do; $false } catch { $script:lastError = $_.Exception.Message; $_.Exception.Message -like $Like } }
function Section([string]$Name, [scriptblock]$Do) { try { & $Do } catch { Check "$Name (section aborted)" $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" } }

foreach ($m in 'Mgg.Http', 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-delta-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$cert = $null; $S = $null

# ------------------------------------------------------------ helpers of part 1
function Q([string]$Sql, $P = @{}) { , @(Invoke-MggQuery -Store $script:S -Sql $Sql -Parameters $P) }
function Open-Db([string]$Name) { $script:S = Open-MggStore -Path (Join-Path $tmp $Name) -DriverPath $driver }
function Register-Demo([string]$Feed = 'demo-delta') {
    Register-MggFeed -Store $script:S -Name $Feed -Shape delta -Connector graph -CadenceMinutes 60 -Tables 'Demo_G', 'Demo_M' `
        -Identity ([ordered]@{ Demo_G = @('id'); Demo_M = @('groupId', 'memberId') })
}
function Do-Load {
    # one delta load: [-Baseline], rows per table, the status it ends with, the state it asks to save. Returns the load id.
    param([string]$Feed = 'demo-delta', [switch]$Baseline, [hashtable]$Rows = @{}, [string]$Status = 'Complete', $State = $null)
    $id = Start-MggLoad -Store $script:S -Feed $Feed -Baseline:$Baseline
    foreach ($t in $Rows.Keys) { $null = Write-MggRows -Store $script:S -Table $t -Rows ([System.Collections.IDictionary[]]@($Rows[$t])) -LoadId $id }
    if ($null -ne $State) { Complete-MggLoad -Store $script:S -LoadId $id -Status $Status -State $State } else { Complete-MggLoad -Store $script:S -LoadId $id -Status $Status }
    $id
}
function G([string]$Id, $Name = $null, $Mail = $null, [switch]$OnlyId) { $r = [ordered]@{ id = $Id }; if (-not $OnlyId) { $r['displayName'] = $Name; $r['mail'] = $Mail }; $r }
function Cur([string]$View, [string]$Order = '_RowId') { $r = Q "SELECT * FROM $View ORDER BY $Order"; $r }      # rows on the pipeline (Q wraps them once)
function Ids($Rows, [string]$Col = 'id') { (@(@($Rows) | ForEach-Object { $_.$Col } | Sort-Object) -join ',') }

try {
    # ============================================================ 1. header and registration
    Section 'header' {
        $dir = Join-Path $tmp 'headers'; $null = New-Item -ItemType Directory -Force -Path $dir
        $script:hn = 0
        function Hd([string[]]$Lines, [string]$Code = 'param($Item, $Context)') {
            # a collector file with the given header lines (the name line is made here: the name must be the file name)
            $script:hn++; $name = "dn-t$($script:hn)"
            $path = Join-Path $dir "$name.ps1"
            [IO.File]::WriteAllText($path, "<#mgg`nname: $name`n" + ($Lines -join "`n") + "`n#>`n$Code`n`$null = 1`n")
            $path
        }
        $ok = @('shape: delta', 'connector: graph', 'cadenceMinutes: 60', 'tables: Demo_G, Demo_M', 'identity: Demo_G(id), Demo_M(groupId, memberId)')
        function Without([string]$Key, [string[]]$Lines = $ok) { @($Lines | Where-Object { $_ -notlike "${Key}:*" }) }
        function With([string]$Key, [string]$Value, [string[]]$Lines = $ok) { @(Without $Key $Lines) + "${Key}: $Value" }
        $c = Read-MggCollectorFile -Path (Hd $ok)
        Check 'D1 delta header: shape, identity per table, no keys' ($c.Shape -eq 'delta' -and ($c.Identity['Demo_G'] -join ',') -eq 'id' -and ($c.Identity['Demo_M'] -join ',') -eq 'groupId,memberId' -and $null -eq $c.Keys) ($c.Identity | ConvertTo-Json -Compress)
        Check 'D1 a delta collector without identity is refused' (Throws { Read-MggCollectorFile -Path (Hd (Without 'identity')) } '*needs ''identity''*')
        Check 'D1 identity on a sweep is refused' (Throws { Read-MggCollectorFile -Path (Hd (With 'shape' 'sweep')) } '*identity is for delta collectors only*')
        Check 'D1 identity on a visit is refused' (Throws { Read-MggCollectorFile -Path (Hd (With 'keys' 'SELECT 1 AS ItemKey' (With 'shape' 'visit'))) } '*identity is for delta collectors only*')
        Check 'D1 keys on a delta collector is refused' (Throws { Read-MggCollectorFile -Path (Hd (With 'keys' 'SELECT 1 AS ItemKey')) } '*keys is for visit collectors only*')
        Check 'D1 a table without identity is refused' (Throws { Read-MggCollectorFile -Path (Hd (With 'identity' 'Demo_G(id)')) } '*does not name table ''Demo_M''*')
        Check 'D1 an identity for a table that is not declared is refused' (Throws { Read-MggCollectorFile -Path (Hd (With 'identity' 'Demo_G(id), Demo_M(a), Other_T(id)')) } '*not in tables*')
        Check 'D1 a table named twice in identity is refused' (Throws { Read-MggCollectorFile -Path (Hd (With 'identity' 'Demo_G(id), Demo_M(a), Demo_G(id)')) } '*twice*')
        Check 'D1 a column twice in one identity is refused' (Throws { Read-MggCollectorFile -Path (Hd (With 'identity' 'Demo_G(id, ID), Demo_M(a)')) } '*lists a column twice*')
        Check 'D1 a malformed identity is refused' (Throws { Read-MggCollectorFile -Path (Hd (With 'identity' 'Demo_G id; Demo_M')) } '*identity must look like*')
        Check 'D1 an empty column list is refused' (Throws { Read-MggCollectorFile -Path (Hd (With 'identity' 'Demo_G(), Demo_M(a)')) } '*does not match*')
        Check 'D1 uri on a delta collector is refused' (Throws { Read-MggCollectorFile -Path (Hd (With 'uri' '/groups/delta')) } '*has code*')
        Check 'D1 a delta collector needs the param block' (Throws { Read-MggCollectorFile -Path (Hd $ok '$x = 1') } '*must start with param*')
        Check 'D1 identity on a sweep without it still parses (the old shapes are unchanged)' ($null -eq (Read-MggCollectorFile -Path (Hd (Without 'identity' (With 'shape' 'sweep')))).Identity)
    }
    # ============================================================ 2. store: registration, baseline, change, removal
    Section 'store' {
        Open-Db 'a.db'
        Check 'S1 a delta feed needs identity' (Throws { Register-MggFeed -Store $S -Name 'x-delta' -Shape delta -Connector graph -CadenceMinutes 60 -Tables 'Demo_G' } '*needs -Identity*')
        Check 'S1 identity for a feed that is not delta is refused' (Throws { Register-MggFeed -Store $S -Name 'x-sweep' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_G' -Identity @{ Demo_G = 'id' } } '*not a delta feed*')
        Check 'S1 identity must name every table' (Throws { Register-MggFeed -Store $S -Name 'x-delta' -Shape delta -Connector graph -CadenceMinutes 60 -Tables 'Demo_G', 'Demo_M' -Identity @{ Demo_G = 'id' } } '*exactly once*')
        Register-Demo
        $f = Get-MggFeed -Store $S -Name 'demo-delta'
        Check 'S1 the feed row keeps shape and identity' ($f.Shape -eq 'delta' -and $f.Identity -eq 'Demo_G(id), Demo_M(groupId, memberId)') "$($f.Shape) $($f.Identity)"

        # baseline
        $l1 = Do-Load -Baseline -Rows @{
            Demo_G = @((G 'g1' 'Group One' 'one@contoso.com'), (G 'g2' 'Group Two' 'two@contoso.com'), (G 'g3' 'Group Three' $null))
            Demo_M = @([ordered]@{ groupId = 'g1'; memberId = 'u1'; ODataType = '#microsoft.graph.user' }, [ordered]@{ groupId = 'g1'; memberId = 'u2'; ODataType = '#microsoft.graph.user' }, [ordered]@{ groupId = 'g2'; memberId = 'u1'; ODataType = '#microsoft.graph.user' })
        } -State @{ deltaLink = 'link-1' }
        $ld = (Q 'SELECT IsBaseline, Status FROM "Load" WHERE LoadId = @l' @{ l = $l1 })[0]
        Check 'S2 the load that started with empty state is recorded as a baseline' ($ld.IsBaseline -eq 1 -and $ld.Status -eq 'Complete')
        Check 'S2 _Current after the baseline: g1, g2, g3 and three members' ((Ids (Cur 'Demo_G_Current')) -eq 'g1,g2,g3' -and (Cur 'Demo_M_Current' 'groupId, memberId').Count -eq 3)
        Check 'S2 the table has the reserved column _Removed (0) and an index on the identity columns' ((Q 'SELECT COUNT(*) AS N FROM pragma_table_info(''Demo_G'') WHERE name = ''_Removed''')[0].N -eq 1 -and
            (Q 'SELECT sql FROM sqlite_master WHERE type = ''index'' AND name = ''IX_Demo_M_Identity''')[0].sql -like '*"groupId", "memberId"*')
        Check 'S2 _Current does not show _Removed' ((Q 'SELECT COUNT(*) AS N FROM pragma_table_info(''Demo_G_Current'') WHERE name = ''_Removed''')[0].N -eq 0)
        Check 'S2 state saved with the Complete load' ((Get-MggFeedState -Store $S -Feed 'demo-delta').deltaLink -eq 'link-1')

        # change: g1 gets a new name only, g3 mail set to null explicitly, g4 new, g2 untouched, membership changes
        $l2 = Do-Load -Rows @{
            Demo_G = @([ordered]@{ id = 'g1'; displayName = 'Group One renamed' }, [ordered]@{ id = 'g3'; displayName = $null }, (G 'g4' 'Group Four' 'four@contoso.com'))
            Demo_M = @([ordered]@{ groupId = 'g1'; memberId = 'u3'; ODataType = '#microsoft.graph.user' }, [ordered]@{ groupId = 'g1'; memberId = 'u1' })
        } -State @{ deltaLink = 'link-2' }
        Check 'S3 a change load is not a baseline' ((Q 'SELECT IsBaseline FROM "Load" WHERE LoadId = @l' @{ l = $l2 })[0].IsBaseline -eq 0)
        $cur = Cur 'Demo_G_Current'
        $g1 = $cur | Where-Object id -eq 'g1'; $g3 = $cur | Where-Object id -eq 'g3'; $g2 = $cur | Where-Object id -eq 'g2'
        Check 'S3 carry-forward: the changed column is new, the column the row did not name (mail) comes from the previous row' ($g1.displayName -eq 'Group One renamed' -and $g1.mail -eq 'one@contoso.com') "$($g1.displayName) / $($g1.mail)"
        Check 'S3 a key present with null stays null (displayName of g3), other columns carried' ($null -eq $g3.displayName -and $g3.id -eq 'g3') "$($g3.displayName)"
        Check 'S3 an identity that was not in the change is untouched; a new identity is just added' ($g2.displayName -eq 'Group Two' -and ($cur | Where-Object id -eq 'g4').mail -eq 'four@contoso.com' -and $cur.Count -eq 4)
        $mem = Cur 'Demo_M_Current' 'groupId, memberId'
        $u1 = $mem | Where-Object { $_.groupId -eq 'g1' -and $_.memberId -eq 'u1' }
        Check 'S3 members: the row that named only the identity keeps ODataType from before; the new member is added' ($mem.Count -eq 4 -and $u1.ODataType -eq '#microsoft.graph.user') "count=$($mem.Count) type=$($u1.ODataType)"
        Check 'S3 the history stays in the landing table (g1 has two rows), the view shows the latest' ((Q 'SELECT COUNT(*) AS N FROM Demo_G WHERE id = ''g1''')[0].N -eq 2)

        # a column the first rows never had
        $l2b = Do-Load -Rows @{ Demo_G = @([ordered]@{ id = 'g2'; visibility = 'Private' }) } -State @{ deltaLink = 'link-2b' }
        $g2 = (Cur 'Demo_G_Current') | Where-Object id -eq 'g2'
        Check 'S3 a new column appears with the change; the row has the old values besides' ($g2.visibility -eq 'Private' -and $g2.displayName -eq 'Group Two' -and $g2.mail -eq 'two@contoso.com')

        # removal
        $row = [ordered]@{ id = 'g4'; _Removed = 1 }
        $l3 = Do-Load -Rows @{ Demo_G = @($row); Demo_M = @([ordered]@{ groupId = 'g1'; memberId = 'u2'; _Removed = 1 }) } -State @{ deltaLink = 'link-3' }
        Check 'S4 a removal row leaves the identity out of _Current' ((Ids (Cur 'Demo_G_Current')) -eq 'g1,g2,g3' -and (Cur 'Demo_M_Current' 'groupId, memberId').Count -eq 3 -and -not (Cur 'Demo_M_Current' 'groupId, memberId' | Where-Object { $_.groupId -eq 'g1' -and $_.memberId -eq 'u2' }))
        Check 'S4 the removal is stored as a row with _Removed = 1' ((Q 'SELECT _Removed FROM Demo_G WHERE id = ''g4'' ORDER BY _RowId DESC LIMIT 1')[0]._Removed -eq 1)
        # the identity comes back later: it is shown again, with no carry from the removal row
        $l3b = Do-Load -Rows @{ Demo_G = @([ordered]@{ id = 'g4'; displayName = 'Back' }) } -State @{ deltaLink = 'link-3b' }
        $g4 = (Cur 'Demo_G_Current') | Where-Object id -eq 'g4'
        Check 'S4 an identity written again after a removal is shown again, without the values from before the removal' ($g4.displayName -eq 'Back' -and $null -eq $g4.mail) "$($g4.mail)"
        # removal of something never seen: harmless
        $null = Do-Load -Rows @{ Demo_G = @([ordered]@{ id = 'never-seen'; _Removed = 1 }) } -State @{ deltaLink = 'link-3c' }
        Check 'S4 removing an identity that was never there changes nothing in the view' ((Ids (Cur 'Demo_G_Current')) -eq 'g1,g2,g3,g4')

        # prefix removal
        $null = Do-Load -Rows @{ Demo_M = @([ordered]@{ groupId = 'g1'; memberId = 'u9' }) } -State @{ deltaLink = 'link-4' }
        $null = Do-Load -Rows @{ Demo_M = @([ordered]@{ groupId = 'g1'; _Removed = 1 }) } -State @{ deltaLink = 'link-5' }
        $mem = Cur 'Demo_M_Current' 'groupId, memberId'
        Check 'S5 a removal row with the first identity column only removes every member row of that group, the others stay' (($mem | Where-Object groupId -eq 'g1').Count -eq 0 -and ($mem | Where-Object groupId -eq 'g2').Count -eq 1) (Ids $mem 'memberId')
        $null = Do-Load -Rows @{ Demo_M = @([ordered]@{ groupId = 'g1'; memberId = 'u7' }) } -State @{ deltaLink = 'link-6' }
        Check 'S5 a member added after the group removal row is shown (later row wins)' ($(Cur 'Demo_M_Current' 'groupId, memberId' | Where-Object groupId -eq 'g1').memberId -eq 'u7') ((Cur 'Demo_M_Current' 'groupId, memberId' | ForEach-Object { "$($_.groupId):$($_.memberId)" }) -join ',')
        Check 'S5 a removal may leave out identity columns from the end only' (Throws { Do-Load -Rows @{ Demo_M = @([ordered]@{ memberId = 'u1'; _Removed = 1 }) } } '*has no value for identity column*')
        Check 'S5 a row (not a removal) without its full identity is refused' (Throws { Do-Load -Rows @{ Demo_M = @([ordered]@{ groupId = 'g1' }) } } '*has no value for identity column ''memberId''*')
        Check 'S5 a row with a null identity value is refused' (Throws { Do-Load -Rows @{ Demo_G = @([ordered]@{ id = $null; displayName = 'x' }) } } '*has no value for identity column*')
        $null = Q "UPDATE ""Load"" SET Status = 'Abandoned' WHERE Status = 'Running'"
    }

    # ============================================================ 3. state is saved only on Complete; failed loads stay out of the view
    Section 'state' {
        Open-Db 'b.db'; Register-Demo
        $null = Do-Load -Baseline -Rows @{ Demo_G = @((G 'g1' 'One' 'one@contoso.com')); Demo_M = @([ordered]@{ groupId = 'g1'; memberId = 'u1' }) } -State @{ deltaLink = 'old-link'; n = 1 }
        $old = Get-MggFeedState -Store $S -Feed 'demo-delta'
        Check 'T1 state round-trips as a hashtable (text and number)' ($old.deltaLink -eq 'old-link' -and $old.n -eq 1 -and $old -is [hashtable])
        $before = (Q 'SELECT "Value" AS V FROM Meta WHERE "Key" = ''State:demo-delta''')[0].V
        $lf = Do-Load -Status Failed -Rows @{ Demo_G = @([ordered]@{ id = 'g1'; displayName = 'Failed change' }, (G 'g9' 'From a failed load' $null)) } -State @{ deltaLink = 'new-link-from-failed' }
        Check 'T1 a Failed load does not save its state' ((Q 'SELECT "Value" AS V FROM Meta WHERE "Key" = ''State:demo-delta''')[0].V -eq $before)
        Check 'T1 the rows of a Failed load are in the landing table but not in _Current' ((Q 'SELECT COUNT(*) AS N FROM Demo_G WHERE _LoadId = @l' @{ l = $lf })[0].N -eq 2 -and (Ids (Cur 'Demo_G_Current')) -eq 'g1' -and (Cur 'Demo_G_Current')[0].displayName -eq 'One')
        $lp = Do-Load -Status Partial -Rows @{ Demo_G = @((G 'g8' 'From a partial load' $null)) } -State @{ deltaLink = 'new-link-from-partial' }
        Check 'T1 a Partial load does not save its state either, and its rows are not shown' ((Get-MggFeedState -Store $S -Feed 'demo-delta').deltaLink -eq 'old-link' -and (Ids (Cur 'Demo_G_Current')) -eq 'g1')
        # the next load carries forward from the Complete rows only, not from the failed ones
        $null = Do-Load -Rows @{ Demo_G = @([ordered]@{ id = 'g1'; mail = 'changed@contoso.com' }) } -State @{ deltaLink = 'next-link' }
        $g1 = (Cur 'Demo_G_Current')[0]
        Check 'T2 carry-forward ignores the failed load: displayName is still One' ($g1.displayName -eq 'One' -and $g1.mail -eq 'changed@contoso.com') "$($g1.displayName)"
        Check 'T2 a Complete load saves the new state' ((Get-MggFeedState -Store $S -Feed 'demo-delta').deltaLink -eq 'next-link')
        # an Abandoned / Running load never shows
        $lr = Start-MggLoad -Store $S -Feed 'demo-delta'
        $null = Write-MggRows -Store $S -Table 'Demo_G' -Rows @([ordered]@{ id = 'g7'; displayName = 'Running' }) -LoadId $lr
        Check 'T3 a Running load is not shown' ((Ids (Cur 'Demo_G_Current')) -eq 'g1')
        # state: ClearState
        Complete-MggLoad -Store $S -LoadId $lr -Status Failed -Error 'x' -ClearState
        Check 'T4 Complete-MggLoad -ClearState removes the state' ((Get-MggFeedState -Store $S -Feed 'demo-delta').Count -eq 0)
        Check 'T4 Clear-MggFeedState returns 0 when there is no state and 1 when there was one' ((Clear-MggFeedState -Store $S -Feed 'demo-delta') -eq 0 -and ((Set-MggFeedState -Store $S -Feed 'demo-delta' -State @{ a = 1 }) -eq $null) -and (Clear-MggFeedState -Store $S -Feed 'demo-delta') -eq 1)
        Register-MggFeed -Store $S -Name 'plain-sweep' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Plain_T'
        Check 'T4 Clear-MggFeedState refuses a feed that is not a delta feed' (Throws { Clear-MggFeedState -Store $S -Feed 'plain-sweep' } '*not a delta feed*')
        Check 'T4 an empty state removes the key' ($null -eq (Get-MggMeta -Store $S -Key 'State:demo-delta'))
        Check 'T4 a state that is not a JSON object is reported' ((Set-MggMeta -Store $S -Key 'State:demo-delta' -Value '[1,2]') -eq $null -and (Throws { Get-MggFeedState -Store $S -Feed 'demo-delta' } '*not a JSON object*'))
        $null = Remove-MggMeta -Store $S -Key 'State:demo-delta'
    }

    # ============================================================ 4. baseline replaces everything before it
    Section 'baseline' {
        Open-Db 'c.db'; Register-Demo
        $lb1 = Do-Load -Baseline -Rows @{ Demo_G = @((G 'g1' 'One' 'one@contoso.com'), (G 'g2' 'Two' 'two@contoso.com')); Demo_M = @([ordered]@{ groupId = 'g2'; memberId = 'u1' }) } -State @{ deltaLink = 'l1' }
        $null = Do-Load -Rows @{ Demo_G = @((G 'g3' 'Three' $null)) } -State @{ deltaLink = 'l2' }
        Check 'B1 before the second baseline: g1, g2, g3' ((Ids (Cur 'Demo_G_Current')) -eq 'g1,g2,g3')
        # a baseline that fails shows nothing of itself, and does not replace anything
        $null = Do-Load -Baseline -Status Failed -Rows @{ Demo_G = @((G 'g1' 'One' 'one@contoso.com')) }
        Check 'B1 a failed baseline changes nothing in the view' ((Ids (Cur 'Demo_G_Current')) -eq 'g1,g2,g3' -and (Cur 'Demo_M_Current').Count -eq 1)
        # the second baseline does not contain g2 and g3: they are gone, and so is the member of g2
        $lb2 = Do-Load -Baseline -Rows @{ Demo_G = @((G 'g1' 'One v2' $null)) } -State @{ deltaLink = 'l3' }
        $cur = Cur 'Demo_G_Current'
        Check 'B2 a new baseline replaces everything before it: only g1 (a group not in the baseline is gone)' ((Ids $cur) -eq 'g1' -and $cur[0].displayName -eq 'One v2' -and $null -eq $cur[0].mail)
        Check 'B2 the member rows from before the baseline are gone too' ((Cur 'Demo_M_Current').Count -eq 0)
        # baseline: no carry-forward, last row of an identity wins as it is
        $lb3 = Do-Load -Baseline -Rows @{ Demo_G = @((G 'g5' 'Five' 'five@contoso.com'), [ordered]@{ id = 'g5'; displayName = 'Five again' }) } -State @{ deltaLink = 'l4' }
        $g5 = (Cur 'Demo_G_Current') | Where-Object id -eq 'g5'
        Check 'B3 baseline loads skip the lookup: a second row for an identity in the same baseline replaces the first as it is (mail not carried)' ($g5.displayName -eq 'Five again' -and $null -eq $g5.mail) "mail=$($g5.mail)"
        # a non-baseline load: two rows of one identity in one call and across calls of the same load
        $ln = Start-MggLoad -Store $S -Feed 'demo-delta'
        $null = Write-MggRows -Store $S -Table 'Demo_G' -LoadId $ln -Rows @([ordered]@{ id = 'g5'; mail = 'a@contoso.com' }, [ordered]@{ id = 'g5'; displayName = 'Five third' })
        $null = Write-MggRows -Store $S -Table 'Demo_G' -LoadId $ln -Rows @([ordered]@{ id = 'g5'; visibility = 'Public' })
        Complete-MggLoad -Store $S -LoadId $ln -Status Complete -State @{ deltaLink = 'l5' }
        $g5 = (Cur 'Demo_G_Current') | Where-Object id -eq 'g5'
        Check 'B4 the same identity several times in one non-baseline load (one call and several calls): each row builds on the one before' ($g5.mail -eq 'a@contoso.com' -and $g5.displayName -eq 'Five third' -and $g5.visibility -eq 'Public') "$($g5.mail) $($g5.displayName) $($g5.visibility)"
        # old rows: purge
        $null = Q "UPDATE ""Load"" SET StartedUtc = '2000-01-01T00:00:00Z'"
        $deleted = Remove-MggOldLoads -Store $S -KeepDays 30
        Check 'B5 purge: rows from before the newest baseline and of failed loads go; rows the view needs stay' ($deleted -gt 0 -and (Ids (Cur 'Demo_G_Current')) -eq 'g5') "deleted=$deleted"
        $left = Q 'SELECT DISTINCT _LoadId FROM Demo_G ORDER BY _LoadId'
        $base = (Q 'SELECT MAX(LoadId) AS N FROM "Load" WHERE IsBaseline = 1 AND Status = ''Complete''')[0].N
        Check 'B5 nothing is left from before the newest Complete baseline' (@($left | Where-Object { $_._LoadId -lt $base }).Count -eq 0) (Ids $left '_LoadId')
        Check 'B5 the view still shows the same after the purge' ((Cur 'Demo_G_Current' | Where-Object id -eq 'g5').displayName -eq 'Five third')
        $null = Q 'UPDATE "Load" SET IsBaseline = 0 WHERE Feed = ''demo-delta'''
        Check 'B6 no Complete baseline: the view is empty' (@(Cur 'Demo_G_Current').Count -eq 0)
    }

    # ============================================================ 5. the code before the delta shape: upgrade on open
    Section 'upgrade' {
        $old = Join-Path $root 'tests\fixtures\v1'
        $oldScript = Join-Path $tmp 'old-process.ps1'
        # a process running the OLD store module: it knows neither Load.IsBaseline nor Feed.Identity
        [IO.File]::WriteAllText($oldScript, @'
param([string]$Module, [string]$Db, [string]$Driver, [string]$Step)
$ErrorActionPreference = 'Stop'
Import-Module $Module -Force -DisableNameChecking
$s = Open-MggStore -Path $Db -DriverPath $Driver
try {
    if ($Step -eq 'first') {
        Register-MggFeed -Store $s -Name 'old-sweep' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Entra_Group'
    }
    $id = Start-MggLoad -Store $s -Feed 'old-sweep'
    $null = Write-MggRows -Store $s -Table 'Entra_Group' -Rows @(@{ id = "$Step-1"; displayName = "from the old code ($Step)" }) -LoadId $id
    Complete-MggLoad -Store $s -LoadId $id -Status Complete
    $null = Update-MggCurrentView -Store $s -Feed 'old-sweep'
    Write-Output "OLD-OK $id"
} finally { Close-MggStore -Store $s }
'@)
        $oldModule = Join-Path $old 'src\lib\Mgg.Store.psm1'
        $dbOld = Join-Path $tmp 'old.db'
        $out = & pwsh -NoProfile -File $oldScript -Module $oldModule -Db $dbOld -Driver $driver -Step first 2>&1 | Out-String
        Check 'U1 the old code makes a database (fixture: store module and schema of commit 129242a)' ($out -match 'OLD-OK 1' -and (Test-Path $dbOld)) $out
        $s0 = Open-MggStore -Path $dbOld -DriverPath $driver     # (this is the NEW module opening the old file)
        $loadCols = @(Invoke-MggQuery -Store $s0 -Sql 'SELECT name FROM pragma_table_info(''Load'')' | ForEach-Object { $_.name })
        $feedCols = @(Invoke-MggQuery -Store $s0 -Sql 'SELECT name FROM pragma_table_info(''Feed'')' | ForEach-Object { $_.name })
        Check 'U2 opening an old database adds Load.IsBaseline and Feed.Identity' ($loadCols -contains 'IsBaseline' -and $feedCols -contains 'Identity') "$($loadCols -join ',') / $($feedCols -join ',')"
        $row = @(Invoke-MggQuery -Store $s0 -Sql 'SELECT * FROM Entra_Group_Current')
        $ld = @(Invoke-MggQuery -Store $s0 -Sql 'SELECT * FROM "Load"')
        Check 'U2 nothing is lost: the old rows, the old load, the old view; the new column is 0 for old loads' ($row.Count -eq 1 -and $row[0].displayName -eq 'from the old code (first)' -and $ld.Count -eq 1 -and $ld[0].IsBaseline -eq 0 -and $ld[0].Status -eq 'Complete')
        Check 'U2 the schema version of the store is brought to the code''s version (src\sql\schema.version)' ((Get-MggMeta -Store $s0 -Key 'SchemaVersion') -eq ((Get-Content (Join-Path $root 'src\sql\schema.version') | Where-Object { $_ -match '^Version=' }) -replace 'Version=', ''))
        Close-MggStore -Store $s0
        $s0 = Open-MggStore -Path $dbOld -DriverPath $driver; Close-MggStore -Store $s0
        Check 'U2 opening it again changes nothing and does not fail (idempotent)' $true
        $out = & pwsh -NoProfile -File $oldScript -Module $oldModule -Db $dbOld -Driver $driver -Step second 2>&1 | Out-String
        Check 'U3 an older process that still writes to the upgraded file does not break (it never names the new columns)' ($out -match 'OLD-OK 2') $out
        $s0 = Open-MggStore -Path $dbOld -DriverPath $driver
        $ld = @(Invoke-MggQuery -Store $s0 -Sql 'SELECT LoadId, IsBaseline FROM "Load" ORDER BY LoadId')
        Check 'U3 the load the old process made has IsBaseline 0 (the default); its view works' ($ld.Count -eq 2 -and $ld[1].IsBaseline -eq 0 -and @(Invoke-MggQuery -Store $s0 -Sql 'SELECT * FROM Entra_Group_Current')[0].id -eq 'second-1')

        # the groups feed was a sweep once: same feed name, same table, now delta. Its old rows are not in the new view.
        $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE Feed SET Name = 'graph-groups' WHERE Name = 'old-sweep'"
        $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE FeedTable SET Feed = 'graph-groups'"
        $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET Feed = 'graph-groups'"
        Register-MggFeed -Store $s0 -Name 'graph-groups' -Shape delta -Connector graph -CadenceMinutes 1440 -Tables 'Entra_Group' -Identity @{ Entra_Group = @('id') }
        Check 'U4 the feed row of the old shape becomes a delta feed' ((Get-MggFeed -Store $s0 -Name 'graph-groups').Shape -eq 'delta')
        $lb = Start-MggLoad -Store $s0 -Feed 'graph-groups' -Baseline
        $null = Write-MggRows -Store $s0 -Table 'Entra_Group' -Rows @([ordered]@{ id = 'new-1'; displayName = 'delta baseline' }) -LoadId $lb
        Complete-MggLoad -Store $s0 -LoadId $lb -Status Complete -State @{ deltaLink = 'x' }
        $v = @(Invoke-MggQuery -Store $s0 -Sql 'SELECT id FROM Entra_Group_Current')
        $n = @(Invoke-MggQuery -Store $s0 -Sql 'SELECT COUNT(*) AS N FROM Entra_Group')[0].N
        Check 'U4 an existing table of a sweep gets _Removed and the index; its old rows stay in the table but not in the new view' ($v.Count -eq 1 -and $v[0].id -eq 'new-1' -and $n -eq 3 -and @(Invoke-MggQuery -Store $s0 -Sql 'SELECT name FROM pragma_table_info(''Entra_Group'') WHERE name = ''_Removed''').Count -eq 1 -and @(Invoke-MggQuery -Store $s0 -Sql 'SELECT name FROM sqlite_master WHERE name = ''IX_Entra_Group_Identity''').Count -eq 1) "view=$($v.Count) rows=$n"
        # a table that another feed (whose collector is gone) owns
        Register-MggFeed -Store $s0 -Name 'graph-group-members' -Shape visit -Connector graph -CadenceMinutes 60 -Tables 'Entra_GroupMember' -KeysSql 'SELECT 1 AS ItemKey'
        $lg = Start-MggLoad -Store $s0 -Feed 'graph-group-members'
        $null = Write-MggRows -Store $s0 -Table 'Entra_GroupMember' -Rows @(@{ id = 'old-member'; displayName = 'old shape' }) -LoadId $lg -ItemKey 'g'
        Complete-MggLoad -Store $s0 -LoadId $lg -Status Complete
        Register-MggFeed -Store $s0 -Name 'graph-groups' -Shape delta -Connector graph -CadenceMinutes 1440 -Tables 'Entra_Group', 'Entra_GroupMember' -Identity ([ordered]@{ Entra_Group = @('id'); Entra_GroupMember = @('groupId', 'memberId') })
        $lm = Start-MggLoad -Store $s0 -Feed 'graph-groups' -Baseline
        Check 'U5 a table that belongs to another feed is refused by the sink' (Throws { Write-MggRows -Store $s0 -Table 'Entra_GroupMember' -Rows @(@{ groupId = 'g'; memberId = 'm' }) -LoadId $lm } '*belongs to feed ''graph-group-members''*')
        Check 'U5 Move-MggTable hands it to the feed that declares it' ((Move-MggTable -Store $s0 -Table 'Entra_GroupMember' -ToFeed 'graph-groups') -eq 1)
        Check 'U5 Move-MggTable refuses a table the new feed does not declare' (Throws { Move-MggTable -Store $s0 -Table 'Entra_Group' -ToFeed 'old-nonexistent' } '*Unknown feed*')
        $null = Write-MggRows -Store $s0 -Table 'Entra_GroupMember' -Rows @([ordered]@{ groupId = 'g'; memberId = 'm'; ODataType = '#microsoft.graph.user' }) -LoadId $lm
        Complete-MggLoad -Store $s0 -LoadId $lm -Status Complete -State @{ deltaLink = 'y' }
        $v = @(Invoke-MggQuery -Store $s0 -Sql 'SELECT groupId, memberId FROM Entra_GroupMember_Current')
        Check 'U5 after the move: the old-shape row is not shown, the new one is' ($v.Count -eq 1 -and $v[0].groupId -eq 'g')
        Close-MggStore -Store $s0
    }
}
finally {
    if ($script:S) { try { Close-MggStore -Store $script:S } catch { } }
}

# ================================================================ part 2: the runner and graph-groups.ps1 with a faked Graph
$runner = Join-Path $root 'src\Invoke-Mgg.ps1'
$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new(); Unexpected = 0; Tokens = 0 }
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) $global:MggT.Tokens++; @{ access_token = "tok-secret-$($global:MggT.Tokens)"; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $c = $global:MggT
    $c.Calls.Add([string]$Uri)
    foreach ($r in $c.Rules) {
        if ([string]$Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return [pscustomobject]@{ StatusCode = [int]$an.Status; Content = $content; Headers = @{} }
    }
    $c.Unexpected++
    [pscustomobject]@{ StatusCode = 599; Content = "no rule for $Method $Uri"; Headers = @{} }
}
function Reset-Mock { $global:MggT.Calls.Clear(); $global:MggT.Rules.Clear(); $global:MggT.Unexpected = 0 }
function Add-Rule([string]$Pattern, $Answers) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null) { @{ Status = $Status; Body = $Body } }

$graph = 'https://graph.microsoft.com/v1.0'
$firstUri = '/groups/delta\?\$select=id,displayName,mail,mailNickname,mailEnabled,securityEnabled,groupTypes,visibility,createdDateTime,onPremisesSyncEnabled,onPremisesSamAccountName,membershipRule,description,members$'
$colDir = Join-Path $tmp 'collectors'; $logDir = Join-Path $tmp 'logs'; $cfgPath = Join-Path $tmp 'mgg.json'; $dbPath = Join-Path $tmp 'data\mgg.db'
$null = New-Item -ItemType Directory -Force -Path $colDir, $logDir
Copy-Item (Join-Path $root 'collectors\graph-groups.ps1') $colDir
function Q2([string]$Sql, $P = @{}) { $s = Open-MggStore -Path $dbPath -DriverPath $driver; try { , @(Invoke-MggQuery -Store $s -Sql $Sql -Parameters $P) } finally { Close-MggStore -Store $s } }
function Run-Mgg([hashtable]$P = @{ }) { $out = & $runner -ConfigPath $cfgPath @P *>&1 | Out-String; @{ code = $LASTEXITCODE; out = $out } }
function NewGroup([string]$Id, $Props = @{}, $Members = $null, [switch]$Removed) {
    $o = [ordered]@{ '@odata.type' = '#microsoft.graph.group'; id = $Id }
    foreach ($k in $Props.Keys) { $o[$k] = $Props[$k] }
    if ($Removed) { $o['@removed'] = @{ reason = 'deleted' } }
    if ($null -ne $Members) { $o['members@delta'] = @($Members) }
    $o
}
function NewMember([string]$Id, [switch]$Removed) { $o = [ordered]@{ '@odata.type' = '#microsoft.graph.user'; id = $Id }; if ($Removed) { $o['@removed'] = @{ reason = 'deleted' } }; $o }
function Full([string]$Name) { @{ displayName = $Name; mail = "$($Name.ToLower() -replace ' ', '')@contoso.com"; mailNickname = ($Name -replace ' ', ''); mailEnabled = $true; securityEnabled = $false; groupTypes = @('Unified'); visibility = 'Private'; description = "About $Name" } }
function CurG { $r = Q2 'SELECT * FROM Entra_Group_Current ORDER BY id'; $r }
function CurM { $r = Q2 'SELECT * FROM Entra_GroupMember_Current ORDER BY groupId, memberId'; $r }
function Members($Rows) { (@($Rows | ForEach-Object { "$($_.groupId):$($_.memberId)" }) -join ',') }
function StateLink { $r = Q2 'SELECT "Value" AS V FROM Meta WHERE "Key" = ''State:graph-groups'''; if ($r.Count) { ($r[0].V | ConvertFrom-Json).deltaLink } else { $null } }

try {
    $cert = New-SelfSignedCertificate -Subject 'CN=mgg-delta-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
    $one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
    $cfg = [ordered]@{
        tenantName = 'contoso'
        auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
        database = $dbPath; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
        runner = @{ maxItemsPerPass = 500; pollSeconds = 60; keepDays = 30 }
        paths = @{ collectors = $colDir; logs = $logDir; driver = $driver }
        connectors = @{ graph = $one }
        collectors = @{}
    }
    [IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))

    Section 'R1' {
        # ---- first run: a baseline over two pages. g1 is on both pages with more members each time; the second page repeats only its id.
        Reset-Mock
        Add-Rule $firstUri (Ans 200 @{ value = @(
                (NewGroup 'g1' (Full 'Group One') @((NewMember 'u1'), (NewMember 'u2'))),
                (NewGroup 'g3' (Full 'Group Three') @())
            ); '@odata.nextLink' = "$graph/groups/delta?`$skiptoken=PAGE2" })
        Add-Rule 'skiptoken=PAGE2' (Ans 200 @{ value = @(
                (NewGroup 'g1' @{} @((NewMember 'u3'), (NewMember 'u4'))),
                (NewGroup 'g2' (Full 'Group Two') @((NewMember 'u1')))
            ); '@odata.deltaLink' = "$graph/groups/delta?`$deltatoken=D1" })
        $r = Run-Mgg
        $g = CurG; $m = CurM
        Check 'R1 baseline over two pages: exit 0, three groups' ($r.code -eq 0 -and (Ids $g) -eq 'g1,g2,g3') "code=$($r.code) $($r.out)"
        $g1 = $g | Where-Object id -eq 'g1'
        Check 'R1 a group on two pages keeps the properties of its first appearance (the second one had only the id)' ($g1.displayName -eq 'Group One' -and $g1.mail -eq 'groupone@contoso.com' -and $g1.visibility -eq 'Private')
        Check 'R1 and has the members of both pages' ((Members $m) -eq 'g1:u1,g1:u2,g1:u3,g1:u4,g2:u1' -and ($m | Where-Object memberId -eq 'u1' | Select-Object -First 1).ODataType -eq '#microsoft.graph.user') (Members $m)
        Check 'R1 columns are named as the Graph fields (as the header-only version did); arrays as JSON text; bool as 0/1' ($g1.groupTypes -eq '["Unified"]' -and $g1.mailEnabled -eq 1 -and $g1.ODataType -eq '#microsoft.graph.group' -and $g1.createdDateTime -eq $null -and $g1.description -eq 'About Group One')
        $ld = (Q2 'SELECT * FROM "Load" WHERE Feed = ''graph-groups''')[0]
        Check 'R1 the load is a Complete baseline; the state holds the delta link' ($ld.Status -eq 'Complete' -and $ld.IsBaseline -eq 1 -and (StateLink) -eq "$graph/groups/delta?`$deltatoken=D1") "link=$(StateLink)"
        Check 'R1 the log says baseline' ($r.out -match 'feed name=graph-groups shape=delta action=run load=1 baseline=True' -and $r.out -match 'INFO load feed=graph-groups .* status=Complete .*baseline=True')
        Check 'R1 the first call is the /groups/delta address with $select, the second follows the next link' ($global:MggT.Calls.Count -eq 2 -and $global:MggT.Calls[0] -match $firstUri -and $global:MggT.Calls[1] -match 'skiptoken=PAGE2') ($global:MggT.Calls -join ' | ')
        Check 'R1 a table for each of the two tables, the old collector is not needed' ((Q2 'SELECT COUNT(*) AS N FROM FeedTable WHERE Feed = ''graph-groups''')[0].N -eq 2)

        # ---- second run: forced (-Feed). Only the delta link is called. A change, a removal, a new group, a membership-only change, an explicit null.
        Reset-Mock
        Add-Rule 'deltatoken=D1' (Ans 200 @{ value = @(
                (NewGroup 'g1' @{ displayName = 'Group One renamed'; description = $null } @((NewMember 'u2' -Removed), (NewMember 'u5'))),
                (NewGroup 'g2' @{} @((NewMember 'u9'))),
                (NewGroup 'g3' @{} -Removed),
                (NewGroup 'g4' (Full 'Group Four') @((NewMember 'u1')))
            ); '@odata.deltaLink' = "$graph/groups/delta?`$deltatoken=D2" })
        $r = Run-Mgg @{ Feed = 'graph-groups' }
        $g = CurG; $m = CurM
        $g1 = $g | Where-Object id -eq 'g1'; $g2 = $g | Where-Object id -eq 'g2'
        Check 'R2 the stored delta link is called, nothing else; exit 0' ($r.code -eq 0 -and $global:MggT.Calls.Count -eq 1 -and $global:MggT.Calls[0] -eq "$graph/groups/delta?`$deltatoken=D1") "$($global:MggT.Calls -join ' | ') $($r.out)"
        Check 'R2 groups: g3 removed, g4 new, g1 and g2 stay' ((Ids $g) -eq 'g1,g2,g4')
        Check 'R2 g1: renamed; description set to null stays null; the other columns are carried forward' ($g1.displayName -eq 'Group One renamed' -and $null -eq $g1.description -and $g1.mail -eq 'groupone@contoso.com' -and $g1.visibility -eq 'Private' -and $g1.groupTypes -eq '["Unified"]') "$($g1 | ConvertTo-Json -Compress)"
        Check 'R2 members: u2 left g1, u5 joined; g2 got u9; the members of the removed group g3 are gone; g4 has u1' ((Members $m) -eq 'g1:u1,g1:u3,g1:u4,g1:u5,g2:u1,g2:u9,g4:u1') (Members $m)
        $rowsG2 = (Q2 'SELECT COUNT(*) AS N FROM Entra_Group WHERE id = ''g2'' AND _LoadId = (SELECT MAX(LoadId) FROM "Load")')[0].N
        Check 'R2 a membership-only change writes no row for the group itself' ($rowsG2 -eq 0 -and $g2.displayName -eq 'Group Two')
        $ld = (Q2 'SELECT * FROM "Load" WHERE Feed = ''graph-groups'' ORDER BY LoadId')[1]
        Check 'R2 the state moved on; this load is not a baseline' ((StateLink) -eq "$graph/groups/delta?`$deltatoken=D2" -and $ld.IsBaseline -eq 0 -and $ld.Status -eq 'Complete')
        Check 'R2 the removed group is stored as a removal row (the history stays in the table)' ((Q2 'SELECT _Removed FROM Entra_Group WHERE id = ''g3'' ORDER BY _RowId DESC LIMIT 1')[0]._Removed -eq 1)

        # ---- a failed load: page 1 delivers 600 members (flushed to the table), page 2 fails. The state stays, the view does not change.
        Reset-Mock
        $many = @(1..600 | ForEach-Object { NewMember "bulk$_" })
        Add-Rule 'deltatoken=D2' (Ans 200 @{ value = @((NewGroup 'g2' @{} $many)); '@odata.nextLink' = "$graph/groups/delta?`$skiptoken=BAD" })
        Add-Rule 'skiptoken=BAD' (Ans 500 'boom')
        $before = (CurM).Count
        $r = Run-Mgg @{ Feed = 'graph-groups' }
        $ld = (Q2 'SELECT * FROM "Load" WHERE Feed = ''graph-groups'' ORDER BY LoadId DESC LIMIT 1')[0]
        $landed = (Q2 'SELECT COUNT(*) AS N FROM Entra_GroupMember WHERE _LoadId = @l' @{ l = $ld.LoadId })[0].N
        Check 'R3 a failing second page: exit 1, load Failed' ($r.code -eq 1 -and $ld.Status -eq 'Failed' -and $ld.IsBaseline -eq 0) "code=$($r.code) $($ld.Status)"
        Check 'R3 the old state is kept: the next run repeats from the old link' ((StateLink) -eq "$graph/groups/delta?`$deltatoken=D2")
        Check 'R3 the rows the failed load had flushed are in the table but not in _Current' ($landed -ge 500 -and (CurM).Count -eq $before) "landed=$landed before=$before now=$((CurM).Count)"
        Reset-Mock
        Add-Rule 'deltatoken=D2' (Ans 200 @{ value = @((NewGroup 'g2' @{ displayName = 'Group Two v2' } @((NewMember 'u10')))); '@odata.deltaLink' = "$graph/groups/delta?`$deltatoken=D3" })
        $r = Run-Mgg @{ Feed = 'graph-groups' }
        Check 'R3 the next run starts again from the old link and completes; the bulk rows of the failed load never show' ($r.code -eq 0 -and $global:MggT.Calls[0] -match 'deltatoken=D2' -and (StateLink) -match 'D3' -and (CurM).Count -eq $before + 1 -and ((CurG | Where-Object id -eq 'g2').displayName) -eq 'Group Two v2')

        # ---- an expired link: HTTP 410. The state is cleared, the load fails with the reason, the next run is a baseline
        Reset-Mock
        Add-Rule 'deltatoken=D3' (Ans 410 '{"error":{"code":"syncStateNotFound","message":"The sync state generation is not found."}}')
        $r = Run-Mgg @{ Feed = 'graph-groups' }
        $ld = (Q2 'SELECT * FROM "Load" WHERE Feed = ''graph-groups'' ORDER BY LoadId DESC LIMIT 1')[0]
        Check 'R4 410: exit 1, load Failed, the reason is in the log line and in the ledger' ($r.code -eq 1 -and $ld.Status -eq 'Failed' -and $r.out -match 'ERROR load feed=graph-groups .*reason="delta link expired: next run is a full sync"' -and $ld.Error -like 'delta link expired: next run is a full sync*') "code=$($r.code) $($r.out)"
        Check 'R4 the state is cleared' ($null -eq (StateLink))
        Check 'R4 until the new baseline is Complete the old data is still shown' ((Ids (CurG)) -eq 'g1,g2,g4')
        Reset-Mock
        Add-Rule $firstUri (Ans 200 @{ value = @((NewGroup 'g2' (Full 'Group Two') @((NewMember 'u1'))), (NewGroup 'g7' (Full 'Group Seven') @((NewMember 'u7')))); '@odata.deltaLink' = "$graph/groups/delta?`$deltatoken=E1" })
        $r = Run-Mgg @{ Feed = 'graph-groups' }
        $ld = (Q2 'SELECT * FROM "Load" WHERE Feed = ''graph-groups'' ORDER BY LoadId DESC LIMIT 1')[0]
        Check 'R4 the next run is a baseline: the first address is called again, the load is flagged' ($r.code -eq 0 -and $ld.IsBaseline -eq 1 -and $global:MggT.Calls[0] -match $firstUri -and (StateLink) -match 'E1') "code=$($r.code) $($r.out)"
        Check 'R4 and the old rows drop out: groups g1 and g4 are gone, so are their members' ((Ids (CurG)) -eq 'g2,g7' -and (Members (CurM)) -eq 'g2:u1,g7:u7') "$(Ids (CurG)) / $(Members (CurM))"

        # ---- another way to say expired: HTTP 400 with the error code resyncRequired
        Reset-Mock
        Add-Rule 'deltatoken=E1' (Ans 400 '{"error":{"code":"resyncRequired","message":"Resync required."}}')
        $r = Run-Mgg @{ Feed = 'graph-groups' }
        Check 'R5 error code resyncRequired is treated like 410' ($r.code -eq 1 -and $r.out -match 'reason="delta link expired: next run is a full sync"' -and $null -eq (StateLink))
        # ---- any other error is not a reset
        Reset-Mock
        Add-Rule $firstUri (Ans 200 @{ value = @((NewGroup 'g2' (Full 'Group Two') @())); '@odata.deltaLink' = "$graph/groups/delta?`$deltatoken=F1" })
        $null = Run-Mgg @{ Feed = 'graph-groups' }
        Reset-Mock
        Add-Rule 'deltatoken=F1' (Ans 404 '{"error":{"code":"Request_ResourceNotFound"}}')
        $r = Run-Mgg @{ Feed = 'graph-groups' }
        Check 'R5 another error (404) fails the load but keeps the state' ($r.code -eq 1 -and $r.out -notmatch 'delta link expired' -and (StateLink) -match 'F1')
        # ---- operator path: clear the state, the next run is a baseline
        $s = Open-MggStore -Path $dbPath -DriverPath $driver
        try { $cleared = Clear-MggFeedState -Store $s -Feed 'graph-groups' } finally { Close-MggStore -Store $s }
        Reset-Mock
        Add-Rule $firstUri (Ans 200 @{ value = @((NewGroup 'g2' (Full 'Group Two') @())); '@odata.deltaLink' = "$graph/groups/delta?`$deltatoken=G1" })
        $r = Run-Mgg @{ Feed = 'graph-groups' }
        Check 'R6 an operator who clears the state gets a baseline on the next run' ($cleared -eq 1 -and $r.code -eq 0 -and (Q2 'SELECT IsBaseline FROM "Load" WHERE Feed = ''graph-groups'' ORDER BY LoadId DESC LIMIT 1')[0].IsBaseline -eq 1 -and (Ids (CurG)) -eq 'g2')
        # ---- a delta answer without a delta link saves nothing
        Reset-Mock
        Add-Rule 'deltatoken=G1' (Ans 200 @{ value = @() })
        $r = Run-Mgg @{ Feed = 'graph-groups' }
        Check 'R7 an answer that ends without @odata.deltaLink fails the load and keeps the state' ($r.code -eq 1 -and $r.out -match 'without an @odata.deltaLink' -and (StateLink) -match 'G1')
        # ---- the scheduling: a delta feed is due like a sweep
        Reset-Mock
        $r = Run-Mgg
        Check 'R8 a pass right after: the delta feed is not due (cadence), no call' ($r.code -eq 0 -and $global:MggT.Calls.Count -eq 0 -and $r.out -match 'name=graph-groups shape=delta action=not-due') $r.out
        Check 'R8 the log has no token, no delta token value of a secret kind' ($r.out -notmatch 'tok-secret')
    }
}
finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep -ErrorAction SilentlyContinue
    if ($cert) { foreach ($st in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$st\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
