<#
.SYNOPSIS  Tests of the join-key indexes (DESIGN.md section 4, "Join-key indexes"; docs\writing-a-collector.md): the `indexes` header key,
           Register-MggFeed -Indexes, Sync-MggIndexes, the upgrade of an existing store, and that a join of two _Current views uses them
           (sweep, visit and delta shape) without changing a single answer. Also the runner: build at start, build after a load, config, drop.
READS:  src\*, collectors\graph-users.ps1, tests\fixtures\v1 (the store module before this feature), the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never store\, logs\ or config\mgg.json. No tenant call is possible (HTTP is faked).
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
foreach ($m in 'Mgg.Http', 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
function Throws([scriptblock]$Do, [string]$Like) { try { $null = & $Do; $script:lastError = ''; $false } catch { $script:lastError = $_.Exception.Message; $_.Exception.Message -like $Like } }
function Section([string]$Name, [scriptblock]$Do) { try { & $Do } catch { Check "$Name (section aborted)" $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-indexes-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$script:S = $null
$cert = $null
function Q([string]$Sql, $P = @{}) { , @(Invoke-MggQuery -Store $script:S -Sql $Sql -Parameters $P) }
function Names([string]$Table) { Q 'SELECT name FROM sqlite_master WHERE type = ''index'' AND tbl_name = @t ORDER BY name' @{ t = $Table } | ForEach-Object { $_ } | ForEach-Object { $_.name } }      # wrap the call in @( )
function KeyIndexes([string]$Table) { Names $Table | Where-Object { $_ -like 'IX_*_Key_*' } }
function Open-Db([string]$Name) { $script:S = Open-MggStore -Path (Join-Path $tmp $Name) -DriverPath $DriverPath }
function Hd([string]$Dir, [string]$Name, [string[]]$Lines) {
    $path = Join-Path $Dir "$Name.ps1"
    [IO.File]::WriteAllText($path, "<#mgg`nname: $Name`n" + ($Lines -join "`n") + "`n#>`nparam(`$Item, `$Context)`n`$null = 1`n")
    $path
}

try {
    # ============================================================ 1. the header key
    Section 'header' {
        $dir = Join-Path $tmp 'headers'; $null = New-Item -ItemType Directory -Force -Path $dir
        $n = 0
        function Hx([string[]]$More, [string[]]$Base = @('shape: sweep', 'connector: graph', 'cadenceMinutes: 60', 'tables: Demo_A, Demo_B')) { $script:n++; Read-MggCollectorFile -Path (Hd $dir "ix-t$($script:n)" ($Base + $More)) }
        $c = Hx @()
        Check 'H1 no indexes line: an empty list' (@($c.Indexes).Count -eq 0)
        $c = Hx @('indexes: Demo_A(UserPrincipalName), Demo_B(Id)')
        Check 'H2 two indexes on two tables' (@($c.Indexes).Count -eq 2 -and $c.Indexes[0].Table -ceq 'Demo_A' -and ($c.Indexes[0].Columns -join ',') -ceq 'UserPrincipalName' -and $c.Indexes[1].Table -ceq 'Demo_B') ($c.Indexes | ConvertTo-Json -Compress)
        $c = Hx @('indexes: Demo_A(Upn), Demo_A(Id), Demo_A(GroupId, MemberId)')
        Check 'H3 a table may appear more than once; several columns in the parentheses are one index' (@($c.Indexes).Count -eq 3 -and ($c.Indexes[2].Columns -join ',') -ceq 'GroupId,MemberId')
        $c = Hx @('indexes: Demo_G(id), Demo_M(groupId, memberId)') -Base @('shape: delta', 'connector: graph', 'cadenceMinutes: 60', 'tables: Demo_G, Demo_M', 'identity: Demo_G(id), Demo_M(groupId, memberId)')
        Check 'H4 a delta collector may declare indexes too' (@($c.Indexes).Count -eq 2)
        $c = Hx @('indexes: Demo_A(Mailbox)') -Base @('shape: visit', 'connector: exo', 'cadenceMinutes: 60', 'tables: Demo_A', 'keys: SELECT 1 AS ItemKey')
        Check 'H5 a visit collector may declare indexes too' (@($c.Indexes).Count -eq 1)
        Check 'H6 a table that is not in tables is refused' (Throws { Hx @('indexes: Other_T(id)') } '*which is not in tables*')
        Check 'H7 text that is not Table(col) is refused' (Throws { Hx @('indexes: Demo_A') } '*indexes must look like*')
        Check 'H8 a column that is not an identifier is refused' (Throws { Hx @('indexes: Demo_A(a b)') } '*column name that does not match*')
        Check 'H9 a column twice in one index is refused' (Throws { Hx @('indexes: Demo_A(a, A)') } '*lists a column twice*')
        Check 'H10 more than 3 columns in one index is refused' (Throws { Hx @('indexes: Demo_A(a, b, c, d)') } '*more than 3 columns*')
        Check 'H11 the same index twice is refused' (Throws { Hx @('indexes: Demo_A(Upn), Demo_A(upn)') } '*twice*')
        Check 'H12 more than 4 indexes on one table is refused' (Throws { Hx @('indexes: Demo_A(a), Demo_A(b), Demo_A(c), Demo_A(d), Demo_A(e)') } '*more than 4 indexes*')
        Check 'H13 the key may be written once only' (Throws { Hx @('indexes: Demo_A(a)', 'indexes: Demo_A(b)') } '*appears twice*')
        # the collectors that ship: every declared index names a column that the collector writes (checked in Test-Collectors by name; here: they parse)
        $shipped = @(Get-ChildItem -LiteralPath (Join-Path $root 'collectors') -Filter *.ps1 | ForEach-Object { Read-MggCollectorFile -Path $_.FullName } | Where-Object { @($_.Indexes).Count -gt 0 })
        Check 'H14 the shipped collectors declare indexes, and they parse' ($shipped.Count -ge 10) "$($shipped.Count)"
        $sources = @{}
        foreach ($sc in $shipped) {
            $code = [IO.File]::ReadAllText($sc.Path)
            foreach ($ix in $sc.Indexes) {
                foreach ($col in $ix.Columns) {
                    # the column is written by the collector's code (as a key of a row, or via the property list it asks the service for)
                    $found = ($code -match "(?i)\b$([regex]::Escape($col))\b")
                    if (-not $found) { $sources["$($sc.Name) $($ix.Table).$col"] = 'not found in the collector' }
                }
            }
        }
        Check 'H15 every column a shipped collector indexes appears in that collector''s code' ($sources.Count -eq 0) (($sources.GetEnumerator() | ForEach-Object { "$($_.Key): $($_.Value)" }) -join '; ')
        $perTable = @($shipped | ForEach-Object { $_.Indexes } | Group-Object { $_.Table } | Where-Object { $_.Count -gt 3 })
        Check 'H16 no shipped table has more than 3 indexes (only the obvious join keys)' ($perTable.Count -eq 0) (($perTable | ForEach-Object { $_.Name }) -join ',')
    }

    # ============================================================ 2. text, SQL, registration
    Section 'store' {
        $l = @(ConvertFrom-MggIndexText 'Demo_A(Upn), Demo_A(GroupId, MemberId),Demo_B( Id )')
        Check 'T1 text -> list' ($l.Count -eq 3 -and ($l[1].Columns -join ',') -ceq 'GroupId,MemberId' -and ($l[2].Columns -join ',') -ceq 'Id' -and $l[2].Table -ceq 'Demo_B')
        Check 'T2 empty text -> an empty list' (@(ConvertFrom-MggIndexText '').Count -eq 0 -and @(ConvertFrom-MggIndexText $null).Count -eq 0)
        Check 'T3 text that is not a list of Table(cols) is refused' (Throws { ConvertFrom-MggIndexText 'Demo_A; DROP TABLE x' } '*Indexes must look like*')
        Check 'T4 list -> text, the same index once' ((ConvertTo-MggIndexText -Tables 'Demo_A', 'Demo_B' -Indexes @(@{ Table = 'demo_a'; Columns = @('Upn') }, @{ Table = 'Demo_A'; Columns = @('upn') }, @{ Table = 'Demo_B'; Columns = @('a', 'b') })) -ceq 'Demo_A(Upn), Demo_B(a, b)')
        Check 'T5 an index of a table the feed does not declare is refused' (Throws { ConvertTo-MggIndexText -Tables 'Demo_A' -Indexes @(@{ Table = 'Other'; Columns = @('a') }) } '*does not declare*')
        Check 'T6 an index with no column, or a column that is not an identifier, is refused' ((Throws { ConvertTo-MggIndexText -Tables 'Demo_A' -Indexes @(@{ Table = 'Demo_A'; Columns = @() }) } '*no column*') -and (Throws { ConvertTo-MggIndexText -Tables 'Demo_A' -Indexes @(@{ Table = 'Demo_A'; Columns = @('a"b') }) } '*Invalid*'))
        $x = Get-MggIndexSql -Table 'Demo_A' -Columns 'UserPrincipalName'
        Check 'T7 the index: key column first without regard to case, then _LoadId' ($x.Name -ceq 'IX_Demo_A_Key_UserPrincipalName' -and $x.Sql -ceq 'CREATE INDEX IF NOT EXISTS "IX_Demo_A_Key_UserPrincipalName" ON "Demo_A" ("UserPrincipalName" COLLATE NOCASE, "_LoadId")') $x.Sql
        $x = Get-MggIndexSql -Table 'Demo_A' -Columns 'GroupId', 'MemberId'
        Check 'T8 two key columns: both without regard to case, then _LoadId' ($x.Name -ceq 'IX_Demo_A_Key_GroupId_MemberId' -and $x.Sql -like '*("GroupId" COLLATE NOCASE, "MemberId" COLLATE NOCASE, "_LoadId")')
        $x = Get-MggIndexSql -Table 'Demo_A' -Columns 'Mailbox' -Shape visit
        Check 'T8b a visit table: the item key follows _LoadId (the view tests both)' ($x.Sql -like '*("Mailbox" COLLATE NOCASE, "_LoadId", "_ItemKey")') $x.Sql
        Check 'T9 a name that is not an identifier never reaches the SQL' (Throws { Get-MggIndexSql -Table 'Demo_A' -Columns 'a"; DROP TABLE x; --' } '*Invalid*')

        Open-Db 'reg.db'
        Register-MggFeed -Store $script:S -Name 'demo-a' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_A', 'Demo_B' -Indexes @(@{ Table = 'Demo_A'; Columns = @('Upn') }, @{ Table = 'Demo_B'; Columns = @('Id') })
        Check 'T10 Register-MggFeed -Indexes stores them in Feed.Indexes and Get-MggFeed returns them' ((@(Get-MggFeed -Store $script:S -Name 'demo-a')[0]).Indexes -ceq 'Demo_A(Upn), Demo_B(Id)')
        Register-MggFeed -Store $script:S -Name 'demo-a' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_A', 'Demo_B'
        Check 'T11 registering without indexes clears them (the header is the truth)' ($null -eq (@(Get-MggFeed -Store $script:S -Name 'demo-a')[0]).Indexes)
        Check 'T12 an index on a table the feed does not declare is refused' (Throws { Register-MggFeed -Store $script:S -Name 'demo-a' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_A' -Indexes @(@{ Table = 'Demo_Z'; Columns = @('x') }) } '*does not declare*')
        Close-MggStore -Store $script:S
    }

    # ============================================================ 3. Sync-MggIndexes
    Section 'sync' {
        Open-Db 'sync.db'
        Register-MggFeed -Store $script:S -Name 'demo-s' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_S', 'Demo_T' -Indexes @(@{ Table = 'Demo_S'; Columns = @('UserPrincipalName') }, @{ Table = 'Demo_S'; Columns = @('Later') }, @{ Table = 'Demo_T'; Columns = @('Id') })
        Check 'S1 no table yet: nothing to build, no error' (@(Sync-MggIndexes -Store $script:S).Count -eq 0)
        $id = Start-MggLoad -Store $script:S -Feed 'demo-s'
        $rows = @(1..50 | ForEach-Object { [ordered]@{ UserPrincipalName = "User$_@Contoso.com"; Id = "id-$_"; Dept = "D$($_ % 5)" } })
        $null = Write-MggRows -Store $script:S -Table 'Demo_S' -Rows ([System.Collections.IDictionary[]]$rows) -LoadId $id
        Complete-MggLoad -Store $script:S -LoadId $id -Status Complete
        $made = @(Sync-MggIndexes -Store $script:S -Feed 'demo-s')
        Check 'S2 the index of the key column is built, the one whose column does not exist yet and the one whose table does not exist yet are not' ($made.Count -eq 1 -and $made[0].Index -ceq 'IX_Demo_S_Key_UserPrincipalName' -and $made[0].Result -eq 'created' -and $made[0].Table -ceq 'Demo_S' -and $made[0].Feed -ceq 'demo-s') (($made | ConvertTo-Json -Compress))
        Check 'S3 it is in the catalogue, over the key (no case) and _LoadId' ((Q 'SELECT sql FROM sqlite_master WHERE name = ''IX_Demo_S_Key_UserPrincipalName''')[0].sql -like '*("UserPrincipalName" COLLATE NOCASE, "_LoadId")*')
        Check 'S4 the table was analysed after the build (statistics exist for its indexes)' ((Q 'SELECT COUNT(*) AS n FROM sqlite_stat1 WHERE tbl = ''Demo_S''')[0][0].n -ge 2)
        Check 'S5 a second call finds everything in place: nothing built' (@(Sync-MggIndexes -Store $script:S).Count -eq 0)
        # a column that appears later (the sink adds columns as they are met)
        $id2 = Start-MggLoad -Store $script:S -Feed 'demo-s'
        $null = Write-MggRows -Store $script:S -Table 'Demo_S' -Rows @([ordered]@{ UserPrincipalName = 'late@contoso.com'; later = 'x' }) -LoadId $id2
        Complete-MggLoad -Store $script:S -LoadId $id2 -Status Complete
        $made = @(Sync-MggIndexes -Store $script:S -Feed 'demo-s')
        Check 'S6 a column that appears later gets its index, matched without regard to case; the name uses the table''s spelling' ($made.Count -eq 1 -and $made[0].Index -ceq 'IX_Demo_S_Key_later') (($made | ConvertTo-Json -Compress))
        $null = Write-MggRows -Store $script:S -Table 'Demo_T' -Rows @([ordered]@{ Id = 't1' }) -LoadId $id2
        Check 'S7 a table that appears later gets its index' (@(Sync-MggIndexes -Store $script:S | Where-Object { $_.Table -ceq 'Demo_T' }).Count -eq 1 -and @(KeyIndexes 'Demo_T').Count -eq 1)
        # the user's own index is left alone; what the engine built and the feed no longer declares is dropped
        $null = Invoke-MggNonQuery -Store $script:S -Sql 'CREATE INDEX IX_Own_Demo_S ON Demo_S (Dept)'
        $null = Invoke-MggNonQuery -Store $script:S -Sql 'CREATE INDEX "IX_Demo_S_Load_extra" ON Demo_S (Dept, _LoadId)'
        Register-MggFeed -Store $script:S -Name 'demo-s' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_S', 'Demo_T' -Indexes @(@{ Table = 'Demo_S'; Columns = @('UserPrincipalName') })
        $made = @(Sync-MggIndexes -Store $script:S)
        Check 'S8 indexes no longer declared are dropped (later, Id of Demo_T)' (@($made | Where-Object { $_.Result -eq 'dropped' }).Count -eq 2 -and @(KeyIndexes 'Demo_S').Count -eq 1 -and @(KeyIndexes 'Demo_T').Count -eq 0) (($made | ConvertTo-Json -Compress))
        Check 'S9 an index that is not the engine''s (any other name) is never dropped' ((Names 'Demo_S') -contains 'IX_Own_Demo_S' -and (Names 'Demo_S') -contains 'IX_Demo_S_Load_extra' -and (Names 'Demo_S') -contains 'IX_Demo_S_Load')
        Register-MggFeed -Store $script:S -Name 'demo-s' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_S', 'Demo_T'
        Check 'S10 declaring nothing drops the last engine index' (@(Sync-MggIndexes -Store $script:S | Where-Object { $_.Result -eq 'dropped' }).Count -eq 1 -and @(KeyIndexes 'Demo_S').Count -eq 0)
        # -Analyze refreshes statistics without building
        Register-MggFeed -Store $script:S -Name 'demo-s' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_S', 'Demo_T' -Indexes @(@{ Table = 'Demo_S'; Columns = @('UserPrincipalName') })
        $null = Sync-MggIndexes -Store $script:S
        $null = Invoke-MggNonQuery -Store $script:S -Sql 'DELETE FROM sqlite_stat1'
        $r = @(Sync-MggIndexes -Store $script:S)
        Check 'S11 without -Analyze nothing is analysed when nothing was built' ($r.Count -eq 0 -and @(Q 'SELECT name FROM sqlite_master WHERE name = ''sqlite_stat1''')[0].Count -eq 0 -or (Q 'SELECT COUNT(*) AS n FROM sqlite_stat1')[0][0].n -eq 0)
        $r = @(Sync-MggIndexes -Store $script:S -Analyze)
        Check 'S12 -Analyze refreshes the statistics of the indexed tables, builds nothing' ($r.Count -eq 0 -and (Q 'SELECT COUNT(*) AS n FROM sqlite_stat1 WHERE tbl = ''Demo_S''')[0][0].n -ge 2)
        Check 'S13 an unknown feed is an error' (Throws { Sync-MggIndexes -Store $script:S -Feed 'nope' } '*Unknown feed*')
        # a table of another feed is not touched even when this feed declares an index on it
        Register-MggFeed -Store $script:S -Name 'demo-u' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_U' -Indexes @(@{ Table = 'Demo_U'; Columns = @('Id') })
        $r = @(Sync-MggIndexes -Store $script:S -Feed 'demo-u')
        Check 'S14 a feed that has written nothing builds nothing' ($r.Count -eq 0)
        Close-MggStore -Store $script:S
    }

    # ============================================================ 4. an existing store is upgraded on open, data untouched
    Section 'upgrade' {
        $old = Join-Path $root 'tests\fixtures\v1'
        $oldScript = Join-Path $tmp 'old-process.ps1'
        [IO.File]::WriteAllText($oldScript, @'
param([string]$Module, [string]$Db, [string]$Driver)
$ErrorActionPreference = 'Stop'
Import-Module $Module -Force -DisableNameChecking
$s = Open-MggStore -Path $Db -DriverPath $Driver
try {
    Register-MggFeed -Store $s -Name 'old-users' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Entra_User'
    foreach ($load in 1..3) {
        $id = Start-MggLoad -Store $s -Feed 'old-users'
        $rows = @(1..400 | ForEach-Object { [ordered]@{ Id = "u$_"; UserPrincipalName = "User$_@Contoso.com" } })
        $null = Write-MggRows -Store $s -Table 'Entra_User' -Rows $rows -LoadId $id
        Complete-MggLoad -Store $s -LoadId $id -Status Complete
    }
    $null = Update-MggCurrentView -Store $s -Feed 'old-users'
    Write-Output 'OLD-OK'
} finally { Close-MggStore -Store $s }
'@)
        $dbOld = Join-Path $tmp 'old.db'
        $out = & pwsh -NoProfile -File $oldScript -Module (Join-Path $old 'src\lib\Mgg.Store.psm1') -Db $dbOld -Driver $DriverPath 2>&1 | Out-String
        Check 'U1 the old code makes a database with 1,200 rows in three loads' ($out -match 'OLD-OK') $out
        $before = $null
        $o = Open-MggStore -Path $dbOld -DriverPath $DriverPath -ReadOnly
        $before = @{ Rows = @(Invoke-MggQuery -Store $o -Sql 'SELECT COUNT(*) AS n, SUM(_RowId) AS s, SUM(_LoadId) AS l FROM Entra_User')[0]; Cur = @(Invoke-MggQuery -Store $o -Sql 'SELECT COUNT(*) AS n FROM Entra_User_Current')[0].n
                     Cols = @(Invoke-MggQuery -Store $o -Sql 'SELECT name FROM pragma_table_info(''Feed'')' | ForEach-Object { $_.name }) }
        Close-MggStore -Store $o
        Check 'U2 the old Feed table has no Indexes column' ($before.Cols -notcontains 'Indexes') ($before.Cols -join ',')
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $script:S = Open-MggStore -Path $dbOld -DriverPath $DriverPath
        $cols = @(Q 'SELECT name FROM pragma_table_info(''Feed'')' | ForEach-Object { $_ } | ForEach-Object { $_.name })
        Check 'U3 opening an old store adds Feed.Indexes; nothing else about Feed changes' ($cols -contains 'Indexes' -and $cols -contains 'Identity') ($cols -join ',')
        Check 'U4 opening builds no index and rewrites no row (the build is the runner''s, with a log line)' (@(KeyIndexes 'Entra_User').Count -eq 0)
        Register-MggFeed -Store $script:S -Name 'old-users' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Entra_User' -Indexes @(@{ Table = 'Entra_User'; Columns = @('UserPrincipalName') }, @{ Table = 'Entra_User'; Columns = @('Id') })
        $made = @(Sync-MggIndexes -Store $script:S)
        Check 'U5 the sync builds both indexes from the rows that are there' ($made.Count -eq 2 -and @($made | Where-Object { $_.Result -eq 'created' }).Count -eq 2) (($made | ConvertTo-Json -Compress))
        $after = @(Q 'SELECT COUNT(*) AS n, SUM(_RowId) AS s, SUM(_LoadId) AS l FROM Entra_User')[0][0]
        Check 'U6 the data is as it was: same row count, same row ids, same loads, same current rows' ($after.n -eq $before.Rows.n -and $after.s -eq $before.Rows.s -and $after.l -eq $before.Rows.l -and (Q 'SELECT COUNT(*) AS n FROM Entra_User_Current')[0][0].n -eq $before.Cur) "$($after.n) $($after.s)"
        Close-MggStore -Store $script:S
        # the code before this feature may still write to the file: it never names the new column, the index is kept up to date by SQLite
        $oldWrite = Join-Path $tmp 'old-write.ps1'
        [IO.File]::WriteAllText($oldWrite, @'
param([string]$Module, [string]$Db, [string]$Driver)
$ErrorActionPreference = 'Stop'
Import-Module $Module -Force -DisableNameChecking
$s = Open-MggStore -Path $Db -DriverPath $Driver
try {
    $id = Start-MggLoad -Store $s -Feed 'old-users'
    $null = Write-MggRows -Store $s -Table 'Entra_User' -Rows @(@{ Id = 'new1'; UserPrincipalName = 'New1@Contoso.com' }) -LoadId $id
    Complete-MggLoad -Store $s -LoadId $id -Status Complete
    Write-Output 'OLD-OK'
} finally { Close-MggStore -Store $s }
'@)
        $out = & pwsh -NoProfile -File $oldWrite -Module (Join-Path $old 'src\lib\Mgg.Store.psm1') -Db $dbOld -Driver $DriverPath 2>&1 | Out-String
        $o = Open-MggStore -Path $dbOld -DriverPath $DriverPath -ReadOnly
        $hit = @(Invoke-MggQuery -Store $o -Sql 'SELECT Id FROM Entra_User WHERE UserPrincipalName = ''new1@contoso.com'' COLLATE NOCASE AND _LoadId = 4')
        Close-MggStore -Store $o
        Check 'U7 a process of the older version still writes to the upgraded, indexed file, and the index finds its row' ($out -match 'OLD-OK' -and $hit.Count -eq 1) $out
    }

    # ============================================================ 5. a join of two _Current views, all three shapes
    Section 'joins' {
        Open-Db 'joins.db'
        $now = '2026-01-01T00:00:00Z'
        $N = 3000; $loads = 4
        $keyFormat = @{ A = 'User%05d@Contoso.com'; B = 'user%05d@contoso.com'; C = 'USER%05d@CONTOSO.COM' }
        $skipRule = @{ A = '0'; B = '(k % 10) = 0'; C = '(k % 7) = 0' }
        $prefix = @{ sweep = 'Sw'; visit = 'Vi'; delta = 'De' }
        $cols = 'Id', 'Upn', 'Department'
        foreach ($shape in 'sweep', 'visit', 'delta') {
            foreach ($l in 'A', 'B', 'C') {
                $feed = "ix-$shape-$($l.ToLowerInvariant())"; $table = $prefix[$shape] + "_$l"
                $ix = @(@{ Table = $table; Columns = @('Upn') })
                if ($shape -eq 'delta') { Register-MggFeed -Store $script:S -Name $feed -Shape delta -Connector graph -CadenceMinutes 60 -Tables $table -Identity @{ $table = @('Id') } -Indexes $ix }
                elseif ($shape -eq 'visit') { Register-MggFeed -Store $script:S -Name $feed -Shape visit -Connector graph -CadenceMinutes 60 -Tables $table -KeysSql 'SELECT 1 AS ItemKey' -Indexes $ix }
                else { Register-MggFeed -Store $script:S -Name $feed -Shape sweep -Connector graph -CadenceMinutes 60 -Tables $table -Indexes $ix }
                $sql = "INSERT INTO `"$table`" (_LoadId, _ItemKey, _CollectedUtc, Id, Upn, Department) WITH RECURSIVE n(j) AS (SELECT 1 UNION ALL SELECT j + 1 FROM n WHERE j < @n) " +
                       "SELECT @load, $(if ($shape -eq 'visit') { "printf('$($keyFormat[$l])', k)" } else { 'NULL' }), @utc, printf('id-%06d', k), printf('$($keyFormat[$l])', k), printf('Dept %d', k % 7) " +
                       "FROM (SELECT ((j * 7919) % @n) + 1 AS k FROM n) WHERE NOT ($($skipRule[$l])) AND ((k + @load) % 20) <> 0 " +
                       $(if ($shape -eq 'delta') { 'AND (@load = 1 OR ((k + @load) % 10) <> 0)' } elseif ($shape -eq 'visit') { 'AND (@load <= 3 OR (k % 5) <> 0)' } else { '' })
                for ($load = 1; $load -le $loads; $load++) {
                    $lid = Start-MggLoad -Store $script:S -Feed $feed -Baseline:($shape -eq 'delta' -and $load -eq 1)
                    if ($load -eq 1) {
                        $seed = [ordered]@{ Id = 'seed'; Upn = 'seed@contoso.com'; Department = 'x' }
                        if ($shape -eq 'visit') { $null = Write-MggRows -Store $script:S -Table $table -Rows @($seed) -LoadId $lid -ItemKey 'seed' } else { $null = Write-MggRows -Store $script:S -Table $table -Rows @($seed) -LoadId $lid }
                        $null = Invoke-MggNonQuery -Store $script:S -Sql "DELETE FROM `"$table`""
                    }
                    $null = Invoke-MggNonQuery -Store $script:S -Sql $sql -Parameters @{ load = $lid; utc = $now; n = $N }
                    Complete-MggLoad -Store $script:S -LoadId $lid -Status Complete
                }
                if ($shape -eq 'visit') {
                    $null = Invoke-MggNonQuery -Store $script:S -Sql "INSERT INTO VisitItem (Feed, ItemKey, Status, Attempts, DueUtc, Present, FirstSeenUtc, LastSuccessUtc, LastLoadId) SELECT @feed, _ItemKey, 'Done', 0, '2099-01-01T00:00:00Z', 1, @now, @now, MAX(_LoadId) FROM `"$table`" GROUP BY _ItemKey" -Parameters @{ feed = $feed; now = $now }
                }
                $null = Update-MggCurrentView -Store $script:S -Feed $feed
            }
        }
        # what every view shows, before any index exists
        $snap = @{}
        foreach ($t in 'Sw_A', 'Sw_B', 'Sw_C', 'Vi_A', 'Vi_B', 'Vi_C', 'De_A', 'De_B', 'De_C') { $snap[$t] = (@(Q "SELECT * FROM ${t}_Current ORDER BY Upn")[0] | ConvertTo-Json -Compress) }
        # the answers from a materialised copy of each side: what a hand-written report would do
        function Ref([string]$Shape, [string]$Kind) {
            $p = $prefix[$Shape]
            $cte = "WITH a AS MATERIALIZED (SELECT * FROM ${p}_A_Current), b AS MATERIALIZED (SELECT * FROM ${p}_B_Current), c AS MATERIALIZED (SELECT * FROM ${p}_C_Current) "
            switch ($Kind) {
                'join'  { "$cte SELECT a.Upn, b.Department AS Db FROM a JOIN b ON b.Upn = a.Upn COLLATE NOCASE" }
                'left'  { "$cte SELECT a.Upn, b.Department AS Db FROM a LEFT JOIN b ON b.Upn = a.Upn COLLATE NOCASE" }
                'three' { "$cte SELECT a.Upn, b.Department AS Db, c.Department AS Dc FROM a JOIN b ON b.Upn = a.Upn COLLATE NOCASE JOIN c ON c.Upn = a.Upn COLLATE NOCASE" }
                'group' { "$cte SELECT a.Department, COUNT(*) AS N, COUNT(b.Upn) AS M FROM a LEFT JOIN b ON b.Upn = a.Upn COLLATE NOCASE GROUP BY a.Department ORDER BY a.Department" }
            }
        }
        function Plain([string]$Shape, [string]$Kind) {
            $p = $prefix[$Shape]
            switch ($Kind) {
                'join'  { "SELECT a.Upn, b.Department AS Db FROM ${p}_A_Current a JOIN ${p}_B_Current b ON b.Upn = a.Upn COLLATE NOCASE" }
                'left'  { "SELECT a.Upn, b.Department AS Db FROM ${p}_A_Current a LEFT JOIN ${p}_B_Current b ON b.Upn = a.Upn COLLATE NOCASE" }
                'three' { "SELECT a.Upn, b.Department AS Db, c.Department AS Dc FROM ${p}_A_Current a JOIN ${p}_B_Current b ON b.Upn = a.Upn COLLATE NOCASE JOIN ${p}_C_Current c ON c.Upn = a.Upn COLLATE NOCASE" }
                'group' { "SELECT a.Department, COUNT(*) AS N, COUNT(b.Upn) AS M FROM ${p}_A_Current a LEFT JOIN ${p}_B_Current b ON b.Upn = a.Upn COLLATE NOCASE GROUP BY a.Department ORDER BY a.Department" }
            }
        }
        function Digest([string]$Sql) { $r = @(Q $Sql)[0]; $lines = @($r | ForEach-Object { ($_.psobject.Properties | ForEach-Object { "$($_.Value)" }) -join '|' } | Sort-Object); "$($lines.Count):" + [BitConverter]::ToString([Security.Cryptography.SHA1]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes(($lines -join "`n")))) }
        $ref = @{}
        foreach ($shape in 'sweep', 'visit', 'delta') { foreach ($k in 'join', 'left', 'three', 'group') { $ref["$shape $k"] = Digest (Ref $shape $k) } }
        Check 'J1 the current views have rows (the reference answers are not empty)' (($ref.Values | Where-Object { $_ -notmatch '^0:' }).Count -eq 12) (($ref.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value.Split(':')[0])" }) -join ' ')

        # indexes: built by the engine's own call, then the same answers
        $made = @(Sync-MggIndexes -Store $script:S)
        Check 'J2 nine indexes are built, one per table' ($made.Count -eq 9 -and @($made | Where-Object { $_.Result -eq 'created' }).Count -eq 9)
        Check 'J2b the tables the views read besides the landing table are analysed too (Load, and VisitItem for a visit feed)' ((Q 'SELECT COUNT(*) AS n FROM sqlite_stat1 WHERE tbl = ''Load''')[0][0].n -ge 1 -and (Q 'SELECT COUNT(*) AS n FROM sqlite_stat1 WHERE tbl = ''VisitItem''')[0][0].n -ge 1)
        $same = $true; $diff = ''
        foreach ($t in $snap.Keys) { $now2 = (@(Q "SELECT * FROM ${t}_Current ORDER BY Upn")[0] | ConvertTo-Json -Compress); if ($now2 -cne $snap[$t]) { $same = $false; $diff += " $t" } }
        Check 'J3 what a _Current view shows is unchanged by the indexes (all nine views, every column)' $same $diff
        foreach ($shape in 'sweep', 'visit', 'delta') {
            foreach ($k in 'join', 'left', 'three', 'group') {
                Check "J4 $shape $k`: the plain query gives the materialised answer" ((Digest (Plain $shape $k)) -ceq $ref["$shape $k"]) 'different rows'
            }
        }
        foreach ($shape in 'sweep', 'visit', 'delta') {
            $p = $prefix[$shape]
            $plan = @(Q ('EXPLAIN QUERY PLAN ' + (Plain $shape 'join')))[0] | ForEach-Object { $_.detail }
            Check "J5 $shape`: the join looks the inner side up by its key index" (@($plan | Where-Object { $_ -match "IX_${p}_[AB]_Key_Upn" }).Count -ge 1 -and @($plan | Where-Object { $_ -match 'AUTOMATIC' }).Count -eq 0) ($plan -join ' / ')
            $plan3 = @(Q ('EXPLAIN QUERY PLAN ' + (Plain $shape 'three')))[0] | ForEach-Object { $_.detail }
            Check "J6 $shape`: the three-view join uses the key indexes of both inner sides" (@($plan3 | Where-Object { $_ -match "IX_${p}_[ABC]_Key_Upn" }).Count -ge 2) ($plan3 -join ' / ')
        }
        # the join is fast: seconds for 3,000 rows would be the old behaviour on the delta shape and minutes at large size
        foreach ($shape in 'sweep', 'visit', 'delta') {
            $sw = [Diagnostics.Stopwatch]::StartNew(); $null = @(Q (Plain $shape 'three')); $sec = $sw.Elapsed.TotalSeconds
            Check "J7 $shape`: the three-view join of 3,000 rows runs in under 5 s" ($sec -lt 5) ('{0:N1}s' -f $sec)
        }
        Close-MggStore -Store $script:S
    }

    # ============================================================ 6. the runner: build after a load, at start, from the config, drop
    Section 'runner' {
        # script scope: this block is a scriptblock, and the finally at the end must see the certificate to remove it
        $script:cert = New-SelfSignedCertificate -Subject 'CN=mgg-indexes-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy No
        $runner = Join-Path $root 'src\Invoke-Mgg.ps1'
        $global:MggIx = @{ Users = @(@{ id = 'u1'; userPrincipalName = 'Jane.Doe@contoso.com'; displayName = 'Jane' }, @{ id = 'u2'; userPrincipalName = 'john.doe@contoso.com'; displayName = 'John' }) }
        function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) @{ access_token = 'tok-secret'; expires_in = 3600 } }
        function global:Start-Sleep { param($Seconds, $Milliseconds) }
        function global:Invoke-WebRequest {
            param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
            if ([string]$Uri -match 'graph\.microsoft\.com/v1\.0/users\?') { return [pscustomobject]@{ StatusCode = 200; Content = (@{ value = $global:MggIx.Users } | ConvertTo-Json -Depth 10 -Compress); Headers = @{} } }
            [pscustomobject]@{ StatusCode = 599; Content = "no rule for $Uri"; Headers = @{} }
        }
        $dep = Join-Path $tmp 'dep'; $cfgDir = Join-Path $dep 'config'; $colDir = Join-Path $dep 'collectors'; $logDir = Join-Path $dep 'logs'
        foreach ($d in $cfgDir, $colDir, $logDir) { $null = New-Item -ItemType Directory -Force -Path $d }
        Copy-Item (Join-Path $root 'collectors\graph-users.ps1') $colDir
        $cfgPath = Join-Path $cfgDir 'mgg.json'
        $dbPath = Join-Path $dep 'mgg.db'
        $one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
        function Write-Cfg($Collectors = @{}) {
            $cfg = [ordered]@{ tenantName = 'contoso'; auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
                               database = $dbPath; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30; paths = @{ collectors = $colDir; logs = $logDir; driver = $DriverPath }
                               connectors = @{ graph = $one }; collectors = $Collectors }
            [IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
        }
        function Run([hashtable]$P = @{}) { $out = & $runner -ConfigPath $cfgPath @P *>&1 | Out-String; @{ code = $LASTEXITCODE; out = $out } }
        function Db([string]$Sql) { $s = Open-MggStore -Path $dbPath -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Sql) } finally { Close-MggStore -Store $s } }
        function IxNames { , @(@(Db 'SELECT name FROM sqlite_master WHERE type = ''index'' AND tbl_name = ''Entra_User'' AND name LIKE ''IX\_%\_Key\_%'' ESCAPE ''\'' ORDER BY name')[0] | ForEach-Object { $_.name }) }

        Write-Cfg
        $r = Run @{ Once = $true }
        Check 'R1 first run: exit 0' ($r.code -eq 0) "code=$($r.code) $($r.out)"
        Check 'R1 the indexes of the header are built after the first load, one INFO index line each with the seconds' ($r.out -match 'INFO index feed=graph-users table=Entra_User index=IX_Entra_User_Key_UserPrincipalName result=created seconds=[\d.]+' -and $r.out -match 'INFO index feed=graph-users table=Entra_User index=IX_Entra_User_Key_Id result=created') $r.out
        Check 'R1 they exist in the store, and so do statistics for the table' ((IxNames) -join ',' -ceq 'IX_Entra_User_Key_Id,IX_Entra_User_Key_UserPrincipalName' -and (Db 'SELECT COUNT(*) AS n FROM sqlite_stat1 WHERE tbl = ''Entra_User''')[0][0].n -ge 2) ((IxNames) -join ',')
        Check 'R1 Feed.Indexes holds the header''s indexes' ((Db 'SELECT Indexes FROM Feed WHERE Name = ''graph-users''')[0][0].Indexes -ceq 'Entra_User(UserPrincipalName), Entra_User(Id)')
        $r = Run @{ Feed = 'graph-users' }
        Check 'R2 second load: no index is built again, the statistics are refreshed without a line' ($r.code -eq 0 -and $r.out -notmatch 'INFO index ' -and $r.out -match 'INFO load feed=graph-users') $r.out
        Check 'R2 the current view is the newest load, joined on the key without regard to case' ((Db 'SELECT COUNT(*) AS n FROM Entra_User_Current a JOIN Entra_User_Current b ON b.UserPrincipalName = a.UserPrincipalName COLLATE NOCASE')[0][0].n -eq 2)

        Write-Cfg @{ 'graph-users' = @{ indexes = 'Entra_User(DisplayName)' } }
        $r = Run @{ Feed = 'graph-users' }
        Check 'R3 config collectors.<name>.indexes adds an index, built at the start of the run (before the feed runs)' ($r.code -eq 0 -and $r.out -match 'INFO index feed=graph-users table=Entra_User index=IX_Entra_User_Key_DisplayName result=created' -and $r.out.IndexOf('index=IX_Entra_User_Key_DisplayName') -lt $r.out.IndexOf('action=run')) $r.out
        Check 'R3 Feed.Indexes is the header''s and the config''s' ((Db 'SELECT Indexes FROM Feed WHERE Name = ''graph-users''')[0][0].Indexes -ceq 'Entra_User(UserPrincipalName), Entra_User(Id), Entra_User(DisplayName)')

        Write-Cfg @{ 'graph-users' = @{ indexes = @('Entra_User(DisplayName)', 'Other_Table(x)') } }
        $r = Run @{ Feed = 'graph-users' }
        Check 'R4 an invalid config entry is logged and ignored as a whole: exit 0, the header''s indexes stay, the config index is dropped' ($r.code -eq 0 -and $r.out -match 'WARN index feed=graph-users action=config-ignored' -and (IxNames).Count -eq 2) "$($r.out)"

        $null = Open-MggStore -Path $dbPath -DriverPath $DriverPath | ForEach-Object { $null = Invoke-MggNonQuery -Store $_ -Sql 'CREATE INDEX IX_Mine ON Entra_User (DisplayName)'; Close-MggStore -Store $_ }
        Write-Cfg
        $r = Run @{ Feed = 'graph-users' }
        Check 'R5 an index of the operator''s own is not touched' ($r.code -eq 0 -and @(Db 'SELECT name FROM sqlite_master WHERE name = ''IX_Mine''').Count -eq 1)

        # an existing store from before the feature: indexes are built at the start of the first run, before any feed runs, data untouched
        $db2 = Join-Path $dep 'mgg2.db'
        $old = Join-Path $root 'tests\fixtures\v1'
        $oldScript = Join-Path $tmp 'old-runner-store.ps1'
        [IO.File]::WriteAllText($oldScript, @'
param([string]$Module, [string]$Db, [string]$Driver)
$ErrorActionPreference = 'Stop'
Import-Module $Module -Force -DisableNameChecking
$s = Open-MggStore -Path $Db -DriverPath $Driver
try {
    Register-MggFeed -Store $s -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_User'
    foreach ($load in 1..3) {
        $id = Start-MggLoad -Store $s -Feed 'graph-users'
        $rows = @(1..2000 | ForEach-Object { [ordered]@{ Id = "u$_"; UserPrincipalName = "User$_@Contoso.com"; DisplayName = "User $_" } })
        $null = Write-MggRows -Store $s -Table 'Entra_User' -Rows $rows -LoadId $id
        Complete-MggLoad -Store $s -LoadId $id -Status Complete
    }
    $null = Update-MggCurrentView -Store $s -Feed 'graph-users'
} finally { Close-MggStore -Store $s }
'@)
        $null = & pwsh -NoProfile -File $oldScript -Module (Join-Path $old 'src\lib\Mgg.Store.psm1') -Db $db2 -Driver $DriverPath 2>&1
        $dbPath = $db2
        Write-Cfg @{ 'graph-users' = @{ shrinkMinPercent = 0 } }     # this old store holds a previous load of 2000 rows and the new load has 2: the shrink guard (tests\Test-Shrink.ps1) is not what this test is about, so it is off for the feed
        $r = Run @{ List = $true }
        Check 'R6 -List on the old store opens it (upgrades the columns) and builds no index' ($r.code -eq 0 -and (IxNames).Count -eq 0) $r.out
        $r = Run @{ Feed = 'graph-users' }
        $built = ([regex]::Matches($r.out, 'INFO index feed=graph-users table=Entra_User index=\S+ result=created')).Count
        Check 'R7 first run on an old store: both indexes built at the start, before the feed runs, with their seconds' ($r.code -eq 0 -and $built -eq 2 -and $r.out.IndexOf('result=created') -lt $r.out.IndexOf('action=run')) $r.out
        Check 'R7 the 6,000 old rows are still there, and the 2 rows of the new load' ((Db 'SELECT COUNT(*) AS n FROM Entra_User')[0][0].n -eq 6002) ((Db 'SELECT COUNT(*) AS n FROM Entra_User')[0][0].n)
    }
}
finally {
    foreach ($f in 'Invoke-RestMethod', 'Start-Sleep', 'Invoke-WebRequest') { Remove-Item "function:\global:$f" -ErrorAction SilentlyContinue }
    if ($cert) { Remove-Item -LiteralPath "Cert:\CurrentUser\My\$($cert.Thumbprint)" -ErrorAction SilentlyContinue }
    if ($script:S -and $script:S.Connection) { Close-MggStore -Store $script:S }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "Test-Indexes: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
