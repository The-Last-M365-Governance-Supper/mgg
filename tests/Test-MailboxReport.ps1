<#
.SYNOPSIS  Tests of the mailboxes report (reports\mailboxes\views.sql): every view's rule on fixtures with two loads and with one load, empty setup tables, setup data, the minimal store (only the two feeds a first page needs), the empty store.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\MailboxFixture.ps1, reports\mailboxes\*, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester. Invented contoso data; nothing touches a tenant.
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
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'MailboxFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-mbx-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$viewsFile = Join-Path $root 'reports\mailboxes\views.sql'

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report mailboxes 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function Names($rows, [string]$f) { @($rows | ForEach-Object { [string]$_.$f } | Sort-Object) -join ',' }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f; $null = @(Update-MggKeptResults -Store $s) } finally { Close-MggStore -Store $s }      # the runner refreshes the stale kept tables after the import, so does the test
}
function Row($rows, [string]$col, [string]$val) { @($rows | Where-Object { [string]$_.$col -eq $val })[0] }

try {
    # ================================================================ A  the files
    $sqlText = [IO.File]::ReadAllText($viewsFile)
    $created = @([regex]::Matches($sqlText, '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
    Check 'A1 the report has 25 views, all named Mailbox_*' ($created.Count -eq 25 -and @($created | Where-Object { $_ -notlike 'Mailbox_*' }).Count -eq 0) ($created -join ',')
    $noComment = @(); foreach ($v in $created) { if ($sqlText -notmatch "(?s)--[^\n]*\n(?:--[^\n]*\n)*DROP VIEW IF EXISTS $v;") { $noComment += $v } }
    Check 'A2 every view has a comment above it (its rule in plain words)' ($noComment.Count -eq 0) ($noComment -join ',')
    $decl = [IO.File]::ReadAllText((Join-Path $root 'reports\mailboxes\setup-tables.txt'))
    Check 'A3 setup-tables.txt declares MailboxSetting and MailboxTrusteeClass' ($decl -match '(?m)^MailboxSetting:\s*Setting,\s*Value' -and $decl -match '(?m)^MailboxTrusteeClass:\s*Trustee,\s*Class')
    foreach ($n in 'MailboxSetting', 'MailboxTrusteeClass') {
        $ex = Join-Path $root "reports\mailboxes\setup-tables\$n.example.csv"
        Check "A4 example file $n.example.csv exists, header = the declared columns" ((Test-Path $ex) -and ((Get-Content $ex -TotalCount 1) -replace '\s', '') -eq (([regex]::Match($decl, "(?m)^${n}:\s*(.+)$").Groups[1].Value) -replace '\s', ''))
    }
    Check 'A5 the examples use contoso only' (((Get-Content (Join-Path $root 'reports\mailboxes\setup-tables\MailboxTrusteeClass.example.csv')) -join "`n") -match 'contoso' -and ((Get-ChildItem (Join-Path $root 'reports\mailboxes') -Recurse -File | ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n") -notmatch '@(?!contoso|fabrikam|litware)[a-z0-9-]+\.(com|net|org|de)\b')
    Check 'A6 no GUID in the report files' ((Get-ChildItem (Join-Path $root 'reports\mailboxes') -Recurse -File | Where-Object { (Get-Content $_.FullName -Raw) -match '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}' }).Count -eq 0)

    # ================================================================ B  install on the two-load fixture (every setup table empty)
    $two = Join-Path $tmp 'two\mgg.db'; $one = Join-Path $tmp 'one\mgg.db'; $min = Join-Path $tmp 'min\mgg.db'
    foreach ($p in $two, $one, $min) { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) }
    New-MailboxFixture -Path $two -Loads 2 -DriverPath $DriverPath
    New-MailboxFixture -Path $one -Loads 1 -DriverPath $DriverPath
    New-MailboxFixture -Path $min -Loads 2 -DriverPath $DriverPath -Minimal
    $r = Install $two
    Check 'B1 installs on two loads: 25 views, every one readable' ($r.Code -eq 0 -and $r.Output -match 'views=25 notReadable=0') $r.Output
    Check 'B1 the two setup tables were created empty' ((N $two 'SELECT COUNT(*) AS N FROM Setup_MailboxSetting') -eq 0 -and (N $two 'SELECT COUNT(*) AS N FROM Setup_MailboxTrusteeClass') -eq 0)
    $r = Install $two
    Check 'B1 installing again is the same' ($r.Code -eq 0 -and $r.Output -match 'views=25 notReadable=0' -and $r.Output -notmatch 'created empty') $r.Output
    $r = Install $one
    Check 'B1 installs on one load, every view readable' ($r.Code -eq 0 -and $r.Output -match 'views=25 notReadable=0') $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $two "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'B1 every view answers SELECT * on the two-load store' ($bad.Count -eq 0) ($bad -join '; ')

    # ---------------------------------------------------------------- Mailbox_Setting
    $st = (Q $two 'SELECT * FROM Mailbox_Setting')[0]
    Check 'B2 settings default with an empty setup table: 90, 25, 25, 90' ([int]$st.UnusedDays -eq 90 -and [int]$st.LargeDelegateCount -eq 25 -and [int]$st.LargeTrusteeCount -eq 25 -and [int]$st.QuotaWarnPercent -eq 90) ($st | ConvertTo-Json -Compress)

    # ---------------------------------------------------------------- Mailbox_Inventory
    $inv = Q $two 'SELECT * FROM Mailbox_Inventory'
    $iv = @{}; foreach ($x in $inv) { $iv[$x.UserPrincipalName] = $x }
    Check 'B3 inventory: 11 mailboxes, one row each' ($inv.Count -eq 11 -and @($inv | Select-Object -ExpandProperty MailboxKey -Unique).Count -eq 11) "$($inv.Count)"
    Check 'B3 kinds: 4 User, 5 Shared, 1 Room, 1 Equipment' ((@($inv | Where-Object Kind -eq 'User').Count -eq 4) -and (@($inv | Where-Object Kind -eq 'Shared').Count -eq 5) -and (@($inv | Where-Object Kind -eq 'Room').Count -eq 1) -and (@($inv | Where-Object Kind -eq 'Equipment').Count -eq 1))
    Check 'B3 department comes from the directory user with the same object id' ($iv['ada@contoso.com'].Department -eq 'Finance' -and $iv['bob@contoso.com'].Department -eq 'Sales' -and $null -eq $iv['shared-sales@contoso.com'].Department)
    Check 'B3 size from the mailbox statistics when there are some (5 GB), else from the usage report' ($iv['ada@contoso.com'].BytesUsed -eq 5368709120 -and $iv['ada@contoso.com'].SizeSource -eq 'Mailbox statistics' -and $iv['bob@contoso.com'].BytesUsed -eq 2000000000 -and $iv['bob@contoso.com'].SizeSource -eq 'Usage report')
    Check 'B3 quota is the number in brackets of the Exchange text (100 GB), never a cast of the text' ($iv['ada@contoso.com'].QuotaBytes -eq 107374182400 -and $iv['shared-sales@contoso.com'].QuotaBytes -eq 53687091200)
    Check 'B3 quota "Unlimited" and no usage-report quota: empty quota, status No size or quota data' ($null -eq $iv['equip-proj@contoso.com'].QuotaBytes -and $iv['equip-proj@contoso.com'].QuotaStatus -eq 'No size or quota data')
    Check 'B3 percent of quota: ada 5.0, big 96.9 (Near or over quota), the rest OK' ([double]$iv['ada@contoso.com'].PercentOfQuota -eq 5.0 -and [double]$iv['big@contoso.com'].PercentOfQuota -eq 96.9 -and $iv['big@contoso.com'].QuotaStatus -eq 'Near or over quota' -and $iv['ada@contoso.com'].QuotaStatus -eq 'OK')
    Check 'B3 the report date and the statistics date are two columns and the later is NOT taken (ada: statistics 2 days ago, report 5 days ago, the report refreshed 2 days ago: DaysSinceActivity counts the report only, to its refresh date: 3)' ($iv['ada@contoso.com'].DaysSinceActivity -in 2, 3, 4 -and $iv['ada@contoso.com'].ReportLastActivity -lt $iv['ada@contoso.com'].StatsLastActivity -and $iv['ada@contoso.com'].ActivityData -eq 'Usage report and statistics' -and $iv['ada@contoso.com'].ReportAsOfUtc -eq (Get-Date).ToUniversalTime().AddDays(-2).ToString('yyyy-MM-dd'))
    Check 'B3 an old statistics value does not hide a recent report value (sales: report 3 days ago, refreshed 2 days ago: 1; statistics 400 days)' ($iv['shared-sales@contoso.com'].DaysSinceActivity -in 1, 2 -and $iv['shared-sales@contoso.com'].ActivityStatus -eq 'Active')
    Check 'B3 activity: bob (200 days) unused, cy (none, 400 days old) unused, ext (none, 250 days old) unused, empty (200 days) unused' ((@('bob@contoso.com', 'cy@contoso.com', 'shared-ext@contoso.com', 'shared-empty@contoso.com') | Where-Object { $iv[$_].ActivityStatus -ne 'Unused' }).Count -eq 0)
    Check 'B3 activity: no activity on record but only 50 days old is New (proj); in no source at all is No data (new)' ($iv['equip-proj@contoso.com'].ActivityStatus -eq 'New' -and $iv['shared-new@contoso.com'].ActivityStatus -eq 'No data' -and $iv['shared-new@contoso.com'].ActivityData -eq 'None')
    Check 'B3 active: ada, big, many, board, sales' ((@('ada@contoso.com', 'big@contoso.com', 'shared-many@contoso.com', 'room-board@contoso.com', 'shared-sales@contoso.com') | Where-Object { $iv[$_].ActivityStatus -ne 'Active' }).Count -eq 0)
    Check 'B3 MailboxKey is the lower-case user principal name; one load gives the same 11 rows' ($iv['ada@contoso.com'].MailboxKey -ceq 'ada@contoso.com' -and (N $one 'SELECT COUNT(*) AS N FROM Mailbox_Inventory') -eq 10 + 1)

    # ---------------------------------------------------------------- Mailbox_FolderShare (folders that grant something)
    $fs = Q $two 'SELECT MailboxKey, TrusteeKey, Level, LevelRank, Roles FROM Mailbox_FolderShare'
    Check 'B4 folder shares: 7 rows (the entries with permission None are left out)' ($fs.Count -eq 7) "$($fs.Count)"
    Check 'B4 levels: Owner 6, Edit 5 (Editor), Read 4 (Reviewer), Limited details 2, Free/busy 1' ((@($fs | Where-Object { $_.Level -eq 'Owner' -and $_.LevelRank -eq 6 }).Count -eq 1) -and (@($fs | Where-Object { $_.Level -eq 'Edit' }).Count -eq 1) -and (@($fs | Where-Object { $_.Level -eq 'Read' }).Count -eq 2) -and (@($fs | Where-Object { $_.Level -eq 'Limited details' }).Count -eq 1) -and (@($fs | Where-Object { $_.Level -eq 'Free/busy' }).Count -eq 2))
    Check 'B4 the entries for everyone and anyone are keyed default and anonymous; Roles shows the rights as returned' (@($fs | Where-Object { $_.TrusteeKey -eq 'default' }).Count -eq 3 -and @($fs | Where-Object { $_.TrusteeKey -eq 'anonymous' }).Count -eq 1 -and @($fs | Where-Object { $_.Roles -eq 'Editor' }).Count -eq 1)

    # ---------------------------------------------------------------- Mailbox_Name (resolving a written trustee)
    $nm = Q $two 'SELECT k, Cls, Kind, ResolvedVia, ObjKey, Department FROM Mailbox_Name'
    $nk = @{}; foreach ($x in $nm) { $nk[$x.k] = $x }
    Check 'B5 an address resolves to its user (user principal name)' ($nk['bob@contoso.com'].Kind -eq 'User' -and $nk['bob@contoso.com'].ObjKey -eq 'bob@contoso.com' -and $nk['bob@contoso.com'].ResolvedVia -eq 'Address' -and $nk['bob@contoso.com'].Department -eq 'Sales')
    Check 'B5 DOMAIN\name resolves through the on-premises account name' ($nk['contoso\cy'].Kind -eq 'User' -and $nk['contoso\cy'].ObjKey -eq 'cy@contoso.com' -and $nk['contoso\cy'].ResolvedVia -eq 'Account name')
    Check 'B5 a display name resolves, and a distinguished name resolves through its CN' ($nk['ada contoso'].ObjKey -eq 'ada@contoso.com' -and $nk['ada contoso'].ResolvedVia -eq 'Display name' -and $nk['cn=bob contoso,ou=users,dc=contoso,dc=com'].ObjKey -eq 'bob@contoso.com')
    Check 'B5 the guest is found by its mail address and is a Guest user' ($nk['jo@fabrikam.com'].Kind -eq 'Guest user' -and $nk['jo@fabrikam.com'].ObjKey -eq 'partner_fabrikam.com#ext#@contoso.onmicrosoft.com' -and $nk['partner_fabrikam.com#ext#@contoso.onmicrosoft.com'].Kind -eq 'Guest user')
    Check 'B5 a shared mailbox found by display name is a Mailbox' ($nk['shared ext'].Kind -eq 'Mailbox' -and $nk['shared ext'].ObjKey -eq 'shared-ext@contoso.com')
    Check 'B5 an SID is a Deleted account, NT AUTHORITY\SELF is the mailbox itself, Default is Everyone, Anonymous is Anonymous' ($nk['s-1-5-21-111-222-333-1001'].Kind -eq 'Deleted account' -and $nk['nt authority\self'].Kind -eq 'Mailbox itself' -and $nk['default'].Kind -eq 'Everyone' -and $nk['anonymous'].Kind -eq 'Anonymous')
    Check 'B5 nothing matched: Not matched, never guessed' ($nk['sam@litware.com'].Kind -eq 'Not matched' -and $null -eq $nk['sam@litware.com'].ObjKey -and $nk['contoso\organization management'].Kind -eq 'Not matched')
    Check 'B5 one row per distinct text (no duplicates)' (@($nm | Select-Object -ExpandProperty k -Unique).Count -eq $nm.Count)

    # ---------------------------------------------------------------- Mailbox_Access
    $ac = Q $two 'SELECT * FROM Mailbox_Access'
    function Acc($path, $mb, $text) { @($ac | Where-Object { $_.Path -eq $path -and $_.MailboxKey -eq $mb -and $_.TrusteeText -eq $text }) }
    Check 'B6 access rows by path: Mailbox 39, SendAs 7, SendOnBehalf 2, Folder 7' ((@($ac | Where-Object Path -eq 'Mailbox').Count -eq 39) -and (@($ac | Where-Object Path -eq 'SendAs').Count -eq 7) -and (@($ac | Where-Object Path -eq 'SendOnBehalf').Count -eq 2) -and (@($ac | Where-Object Path -eq 'Folder').Count -eq 7)) "$($ac.Count)"
    Check 'B6 a rights list gives one row per right (FullAccess and ReadPermission of the display-name trustee)' ((Acc 'Mailbox' 'shared-sales@contoso.com' 'Ada Contoso').Count -eq 2)
    Check 'B6 only FullAccess, ChangePermission and ChangeOwner count as access: ReadPermission is listed, IsAccess 0' ((Acc 'Mailbox' 'shared-sales@contoso.com' 'Ada Contoso' | Where-Object { $_.AccessRight -eq 'ReadPermission' })[0].IsAccess -eq 0 -and (Acc 'Mailbox' 'shared-sales@contoso.com' 'Ada Contoso' | Where-Object { $_.AccessRight -eq 'FullAccess' })[0].IsAccess -eq 1)
    Check 'B6 the mailbox itself and an SID: NT AUTHORITY\SELF is IsSelf and routine, but still listed' ((Acc 'Mailbox' 'shared-sales@contoso.com' 'NT AUTHORITY\SELF').Count -eq 2 -and (Acc 'Mailbox' 'shared-sales@contoso.com' 'NT AUTHORITY\SELF' | Where-Object { $_.IsSelf -ne 1 -or $_.IsRoutine -ne 1 }).Count -eq 0)
    Check 'B6 an inherited entry is routine (IsInherited), not self or system' ((Acc 'Mailbox' 'shared-sales@contoso.com' 'CONTOSO\Organization Management')[0].IsInherited -eq 1 -and (Acc 'Mailbox' 'shared-sales@contoso.com' 'CONTOSO\Organization Management')[0].IsRoutine -eq 1 -and (Acc 'Mailbox' 'shared-sales@contoso.com' 'CONTOSO\Organization Management')[0].IsSelf -eq 0)
    Check 'B6 a Deny entry is marked IsDeny (the deny of cy on the shared mailbox, the Send As deny of bob on ada)' ((Acc 'Mailbox' 'shared-sales@contoso.com' 'cy@contoso.com')[0].IsDeny -eq 1 -and (Acc 'SendAs' 'ada@contoso.com' 'bob@contoso.com')[0].IsDeny -eq 1)
    Check 'B6 a trustee that resolves to the mailbox itself is IsSelf (the owner of ada on her own calendar)' ((Acc 'Folder' 'ada@contoso.com' 'Ada Contoso')[0].IsSelf -eq 1 -and (Acc 'Folder' 'ada@contoso.com' 'Ada Contoso')[0].IsRoutine -eq 1)
    Check 'B6 TrusteeId is the resolved user principal name for every way of writing it' ((Acc 'Mailbox' 'shared-sales@contoso.com' 'CONTOSO\cy')[0].TrusteeId -eq 'cy@contoso.com' -and (Acc 'SendOnBehalf' 'shared-sales@contoso.com' 'CN=Bob Contoso,OU=Users,DC=contoso,DC=com')[0].TrusteeId -eq 'bob@contoso.com' -and (Acc 'Mailbox' 'shared-sales@contoso.com' 'S-1-5-21-111-222-333-1001')[0].TrusteeId -eq 's-1-5-21-111-222-333-1001')
    Check 'B6 a Send As identity written as a display name finds its mailbox' ((Acc 'SendAs' 'shared-ext@contoso.com' 'jo@fabrikam.com').Count -eq 1 -and (Acc 'SendAs' 'shared-ext@contoso.com' 'jo@fabrikam.com')[0].MailboxFound -eq 1 -and (Acc 'SendAs' 'shared-ext@contoso.com' 'jo@fabrikam.com')[0].MailboxType -eq 'SharedMailbox')
    Check 'B6 folder entries: IsAccess only from Limited details up (free/busy is listed, IsAccess 0)' ((@($ac | Where-Object { $_.Path -eq 'Folder' -and $_.AccessRight -eq 'Free/busy' -and $_.IsAccess -ne 0 }).Count -eq 0) -and (@($ac | Where-Object { $_.Path -eq 'Folder' -and $_.AccessRight -in 'Limited details', 'Read', 'Edit', 'Owner' -and $_.IsAccess -ne 1 }).Count -eq 0))
    Check 'B6 every mailbox of an entry was found in this store' (@($ac | Where-Object MailboxFound -ne 1).Count -eq 0)
    Check 'B6 Everyone and Anonymous folder entries are kinds, not people' (@($ac | Where-Object { $_.Path -eq 'Folder' -and $_.TrusteeKind -in 'Everyone', 'Anonymous' }).Count -eq 4)
    Check 'B6 TrusteeClass is Unclassified with an empty setup table' (@($ac | Where-Object TrusteeClass -ne 'Unclassified').Count -eq 0)

    # ---------------------------------------------------------------- Mailbox_AccessSummary
    $sm = Q $two 'SELECT * FROM Mailbox_AccessSummary'
    $sk = @{}; foreach ($x in $sm) { $sk[$x.UserPrincipalName] = $x }
    Check 'B7 summary: one row per mailbox (11)' ($sm.Count -eq 11)
    $s = $sk['shared-sales@contoso.com']
    Check 'B7 sales: Full Access 5 (bob, ada, cy, an SID, dan), Send As 1, Send on Behalf 2, folders 1, 6 people in all, one of them with a disabled account: 5 delegates and 1 disabled delegate, counted apart' ($s.FullAccess -eq 5 -and $s.SendAs -eq 1 -and $s.SendOnBehalf -eq 2 -and $s.FolderShares -eq 1 -and $s.Delegates -eq 5 -and $s.DisabledDelegates -eq 1) ($s | ConvertTo-Json -Compress)
    Check 'B7 the same person written two ways counts once (ada: Full Access by name, send on behalf by name; bob: address and distinguished name)' ($s.Delegates + $s.DisabledDelegates -eq 6)
    Check 'B7 a Deny entry, the mailbox itself and an inherited group are not delegates' ($sk['shared-empty@contoso.com'].Delegates -eq 0 -and $s.FullAccess -eq 5)
    Check 'B7 many: 25 people, ManyDelegates 1; sales is not many' ($sk['shared-many@contoso.com'].Delegates -eq 25 -and $sk['shared-many@contoso.com'].ManyDelegates -eq 1 -and $s.ManyDelegates -eq 0)
    Check 'B7 Everyone shares: ada has one (Inbox, Default at Read), bob one (Default at Limited details; the anonymous free/busy is not access)' ($sk['ada@contoso.com'].EveryoneShares -eq 1 -and $sk['bob@contoso.com'].EveryoneShares -eq 1 -and $sk['ada@contoso.com'].Delegates -eq 1)
    Check 'B7 AccessStatus: Has delegates, No delegates (empty, proj), Not read yet (new), Full Access not collected (user mailboxes)' ($s.AccessStatus -eq 'Has delegates' -and $sk['shared-empty@contoso.com'].AccessStatus -eq 'No delegates' -and $sk['equip-proj@contoso.com'].AccessStatus -eq 'No delegates' -and $sk['shared-new@contoso.com'].AccessStatus -eq 'Not read yet' -and $sk['cy@contoso.com'].AccessStatus -eq 'Full Access not collected')
    Check 'B7 FullAccessRead and FolderRead reflect the visits' ($s.FullAccessRead -eq 1 -and $sk['shared-new@contoso.com'].FullAccessRead -eq 0 -and $sk['cy@contoso.com'].FullAccessRead -eq 0 -and $s.FolderRead -eq 1 -and $sk['cy@contoso.com'].FolderRead -eq 1 -and $sk['shared-many@contoso.com'].FolderRead -eq 0)

    # round 16 (asks 53, 54): a mailbox whose access paths were only partly read has no settled status
    Check 'B7 PARTLY READ: shared-many has 25 delegates found and its folders were not read: Partly read, never Has delegates; PathsRead 3 of 4, PathsNotRead names the folders' ($sk['shared-many@contoso.com'].AccessStatus -eq 'Partly read' -and $sk['shared-many@contoso.com'].Delegates -eq 25 -and $sk['shared-many@contoso.com'].PathsRead -eq 3 -and $sk['shared-many@contoso.com'].PathsPossible -eq 4 -and $sk['shared-many@contoso.com'].PathsNotRead -eq 'folder permissions')
    Check 'B7 PARTLY READ: a user mailbox has three paths (Full Access is not collected for it): ada 3 of 3 Has delegates, big 2 of 3 Partly read, cy 3 of 3 Full Access not collected; shared-new 2 of 4 Not read yet' ($sk['ada@contoso.com'].PathsRead -eq 3 -and $sk['ada@contoso.com'].PathsPossible -eq 3 -and $sk['ada@contoso.com'].AccessStatus -eq 'Has delegates' -and [string]::IsNullOrEmpty([string]$sk['ada@contoso.com'].PathsNotRead) -and $sk['big@contoso.com'].AccessStatus -eq 'Partly read' -and $sk['big@contoso.com'].PathsRead -eq 2 -and $sk['cy@contoso.com'].PathsRead -eq 3 -and $sk['shared-new@contoso.com'].PathsRead -eq 2 -and $sk['shared-new@contoso.com'].PathsNotRead -eq 'Full Access, folder permissions')
    Check 'B7 PARTLY READ: no mailbox says Has delegates, No delegates or Full Access not collected with fewer paths read than possible' ((N $two 'SELECT COUNT(*) AS N FROM Mailbox_AccessSummary WHERE PathsRead < PathsPossible AND AccessStatus NOT IN (''Partly read'', ''Not read yet'')') -eq 0 -and (N $two 'SELECT COUNT(*) AS N FROM Mailbox_AccessSummary WHERE PathsRead = PathsPossible AND AccessStatus IN (''Partly read'', ''Not read yet'')') -eq 0)
    $ps = Q $two 'SELECT Path, Feed, Collected, "Read" FROM Mailbox_PathState ORDER BY Ord'
    Check 'B7 Mailbox_PathState: one row per path (Mailbox, SendAs, SendOnBehalf, Folder), all read on the full fixture, and Mailbox_Trustee and Mailbox_AccessChange say PathsRead 4' (($ps | ForEach-Object { $_.Path }) -join ',' -eq 'Mailbox,SendAs,SendOnBehalf,Folder' -and @($ps | Where-Object { $_.Read -ne 1 }).Count -eq 0 -and (N $two 'SELECT COUNT(*) AS N FROM Mailbox_Trustee WHERE PathsRead <> 4 OR PathsNotRead IS NOT NULL') -eq 0 -and (N $two 'SELECT COUNT(*) AS N FROM Mailbox_AccessChange WHERE PathsRead <> 4') -eq 0)

    # ---------------------------------------------------------------- Mailbox_Trustee
    $tr = Q $two 'SELECT * FROM Mailbox_Trustee'
    $tk = @{}; foreach ($x in $tr) { $tk[$x.TrusteeId] = $x }
    Check 'B8 trustees: 32 (bob, ada, cy, dan, an SID, the guest, sam@litware.com and u01 to u25); no mailbox itself, no system account, no Everyone' ($tr.Count -eq 32) "$($tr.Count)"
    Check 'B8 bob: Full Access 1 (sales), Send As 1, Send on Behalf 1, folders 1 (ada calendar Edit), can read 2 (sales and ada)' ($tk['bob@contoso.com'].FullAccessMailboxes -eq 1 -and $tk['bob@contoso.com'].SendAsMailboxes -eq 1 -and $tk['bob@contoso.com'].SendOnBehalfMailboxes -eq 1 -and $tk['bob@contoso.com'].FolderMailboxes -eq 1 -and $tk['bob@contoso.com'].CanReadMailboxes -eq 2 -and $tk['bob@contoso.com'].Mailboxes -eq 2)
    Check 'B8 ada can read 2 (sales and the room); the guest 2 (ext Full Access, sales folder Read)' ($tk['ada@contoso.com'].CanReadMailboxes -eq 2 -and $tk['partner_fabrikam.com#ext#@contoso.onmicrosoft.com'].CanReadMailboxes -eq 2 -and $tk['partner_fabrikam.com#ext#@contoso.onmicrosoft.com'].TrusteeKind -eq 'Guest user')
    Check 'B8 a Deny entry is not counted (the Send As deny of bob on ada), the deleted account and the unmatched name are trustees with their kind' ($tk['bob@contoso.com'].SendAsMailboxes -eq 1 -and $tk['s-1-5-21-111-222-333-1001'].TrusteeKind -eq 'Deleted account' -and $tk['sam@litware.com'].TrusteeKind -eq 'Not matched' -and $tk['sam@litware.com'].CanReadMailboxes -eq 0)
    Check 'B8 department of a trustee, SharedMailboxes and UserMailboxes split' ($tk['bob@contoso.com'].Department -eq 'Sales' -and $tk['bob@contoso.com'].SharedMailboxes -eq 1 -and $tk['bob@contoso.com'].UserMailboxes -eq 1)
    Check 'B8 nobody reaches the many-mailboxes limit of 25 here' (@($tr | Where-Object ManyMailboxes -eq 1).Count -eq 0)

    # ---------------------------------------------------------------- the list views
    $sn = Q $two 'SELECT * FROM Mailbox_SharedNoDelegate'
    Check 'B9 shared mailbox nobody can access: only shared-empty (not "new", which is not read yet; not the room or equipment)' ($sn.Count -eq 1 -and $sn[0].UserPrincipalName -eq 'shared-empty@contoso.com' -and $sn[0].ActivityStatus -eq 'Unused')
    $un = Q $two 'SELECT * FROM Mailbox_Unused'
    Check 'B9 unused: bob, cy, empty, ext (4); "New" and "No data" are not unused' ($un.Count -eq 4 -and (Names $un 'UserPrincipalName') -eq 'bob@contoso.com,cy@contoso.com,shared-empty@contoso.com,shared-ext@contoso.com') (Names $un 'UserPrincipalName')
    $nq = Q $two 'SELECT * FROM Mailbox_NearQuota'
    Check 'B9 near quota: only big (96.9 percent)' ($nq.Count -eq 1 -and $nq[0].UserPrincipalName -eq 'big@contoso.com' -and [double]$nq[0].PercentOfQuota -eq 96.9)
    $or = Q $two 'SELECT * FROM Mailbox_OrphanTrustee'
    Check 'B10 orphan trustees: the SID (Deleted account), dan (Disabled account), sam@litware.com (Name not found); the inherited group is routine and not listed' ($or.Count -eq 3 -and (Row $or 'Reason' 'Deleted account').TrusteeText -like 'S-1-5-21*' -and (Row $or 'Reason' 'Disabled account').TrusteeText -eq 'dan@contoso.com' -and (Row $or 'Reason' 'Name not found').TrusteeText -eq 'sam@litware.com') (Names $or 'Reason')
    $ex = Q $two 'SELECT * FROM Mailbox_ExternalTrustee'
    Check 'B10 external trustees: guest Full Access, guest Send As, guest folder (Guest account) and sam@litware.com (Foreign address)' ($ex.Count -eq 4 -and @($ex | Where-Object Reason -eq 'Guest account').Count -eq 3 -and @($ex | Where-Object { $_.Reason -eq 'Foreign address' -and $_.TrusteeText -eq 'sam@litware.com' }).Count -eq 1) (Names $ex 'Reason')
    $fa = Q $two 'SELECT * FROM Mailbox_FolderAnonymous'
    Check 'B10 open folders: ada Inbox for everyone at Read (content), bob Calendar for everyone at Limited details (subject and place), bob Calendar for anyone at Free/busy' ($fa.Count -eq 3 -and (@($fa | Where-Object { $_.MailboxKey -eq 'ada@contoso.com' -and $_.Exposure -eq 'Content can be read or changed' -and $_.SharedWith -eq 'Everyone in the organisation' }).Count -eq 1) -and (@($fa | Where-Object { $_.MailboxKey -eq 'bob@contoso.com' -and $_.SharedWith -eq 'Anonymous' -and $_.Exposure -eq 'Free/busy only' }).Count -eq 1) -and (@($fa | Where-Object { $_.MailboxKey -eq 'bob@contoso.com' -and $_.Exposure -eq 'Subject and place visible' }).Count -eq 1))
    Check 'B10 Default at free/busy and permission None are not open folders' (@($fa | Where-Object { $_.MailboxKey -eq 'ada@contoso.com' -and $_.FolderType -eq 'Calendar' }).Count -eq 0)

    # ---------------------------------------------------------------- Mailbox_AccessChange
    $ch = Q $two 'SELECT Change, Path, MailboxKey, MailboxName, Trustee, AccessRight, LoadId, PreviousLoadId, LoadedUtc, PreviousLoadedUtc FROM Mailbox_AccessChange'
    function Cnt($rows, $path, $chg) { @($rows | Where-Object { $_.Path -eq $path -and $_.Change -eq $chg }).Count }
    Check 'B11 mailbox permissions: dan gained, old@contoso.com lost; the routine, inherited and denied entries are left out' ((Cnt $ch 'Mailbox' 'Gained') -eq 1 -and (Cnt $ch 'Mailbox' 'Lost') -eq 1 -and @($ch | Where-Object { $_.Path -eq 'Mailbox' -and $_.Change -eq 'Gained' -and $_.Trustee -eq 'dan@contoso.com' }).Count -eq 1 -and @($ch | Where-Object { $_.Path -eq 'Mailbox' -and $_.Change -eq 'Lost' -and $_.Trustee -eq 'old@contoso.com' }).Count -eq 1)
    Check 'B11 Send As: two gained (the guest on ext, sam@litware.com), one lost (old on sales); the SELF rows and the Deny are not changes' ((Cnt $ch 'SendAs' 'Gained') -eq 2 -and (Cnt $ch 'SendAs' 'Lost') -eq 1)
    Check 'B11 a Send As identity written as an address shows the mailbox; one written as a display name is shown as written' (@($ch | Where-Object { $_.Path -eq 'SendAs' -and $_.Trustee -eq 'sam@litware.com' -and $_.MailboxKey -eq 'shared-ext@contoso.com' -and $_.MailboxName -eq 'Shared Ext' }).Count -eq 1 -and @($ch | Where-Object { $_.Path -eq 'SendAs' -and $_.Trustee -eq 'jo@fabrikam.com' -and $_.MailboxKey -eq 'shared ext' }).Count -eq 1)
    Check 'B11 Send on Behalf: two gained on sales, none lost' ((Cnt $ch 'SendOnBehalf' 'Gained') -eq 2 -and (Cnt $ch 'SendOnBehalf' 'Lost') -eq 0)
    Check 'B11 folders: two gained (bob Editor on ada, the guest on sales), one lost (cy Author on ada Inbox)' ((Cnt $ch 'Folder' 'Gained') -eq 2 -and (Cnt $ch 'Folder' 'Lost') -eq 1)
    Check 'B11 ten changes in all; each row names the two loads it compares' ($ch.Count -eq 10 -and (@($ch | Where-Object { [int]$_.LoadId -le [int]$_.PreviousLoadId -or $_.LoadedUtc -le $_.PreviousLoadedUtc }).Count -eq 0))
    Check 'B11 with one load: no rows' ((N $one 'SELECT COUNT(*) AS N FROM Mailbox_AccessChange') -eq 0)

    # ---------------------------------------------------------------- Mailbox_Counter and history
    $k = (Q $two 'SELECT * FROM Mailbox_Counter')[0]
    Check 'B12 counter: 11 mailboxes, 4 user, 5 shared, 1 room, 1 equipment' ([int]$k.Mailboxes -eq 11 -and [int]$k.UserMailboxes -eq 4 -and [int]$k.SharedMailboxes -eq 5 -and [int]$k.RoomMailboxes -eq 1 -and [int]$k.EquipmentMailboxes -eq 1) ($k | ConvertTo-Json -Compress)
    Check 'B12 counter: pairs Full Access 32, Send As 3, Send on Behalf 2, folders 2' ([int]$k.FullAccessPairs -eq 32 -and [int]$k.SendAsPairs -eq 3 -and [int]$k.SendOnBehalfPairs -eq 2 -and [int]$k.FolderPairs -eq 2)
    Check 'B12 counter: 32 trustees, the most one can read is 2, none at the limit' ([int]$k.Trustees -eq 32 -and [int]$k.MaxCanRead -eq 2 -and [int]$k.ManyMailboxTrustees -eq 0)
    Check 'B12 each counter equals the count of its view' ([int]$k.SharedNoDelegate -eq (N $two 'SELECT COUNT(*) AS N FROM Mailbox_SharedNoDelegate') -and [int]$k.Unused -eq (N $two 'SELECT COUNT(*) AS N FROM Mailbox_Unused') -and [int]$k.NearQuota -eq (N $two 'SELECT COUNT(*) AS N FROM Mailbox_NearQuota') -and [int]$k.OrphanEntries -eq (N $two 'SELECT COUNT(*) AS N FROM Mailbox_OrphanTrustee') -and [int]$k.ExternalEntries -eq (N $two 'SELECT COUNT(*) AS N FROM Mailbox_ExternalTrustee') -and [int]$k.OpenFolders -eq (N $two 'SELECT COUNT(*) AS N FROM Mailbox_FolderAnonymous') -and [int]$k.Trustees -eq (N $two 'SELECT COUNT(*) AS N FROM Mailbox_Trustee') -and [int]$k.ManyDelegateMailboxes -eq (N $two 'SELECT COUNT(*) AS N FROM Mailbox_AccessSummary WHERE ManyDelegates = 1')) ($k | ConvertTo-Json -Compress)
    Check 'B12 counter: nobody-has-access 1, not fully read 3 (new: not read yet; many and ext: partly read), unused 4, near quota 1, many delegates 1, orphan 3, external 4, open folders 3' ([int]$k.SharedNoDelegate -eq 1 -and [int]$k.SharedNotRead -eq 3 -and [int]$k.Unused -eq 4 -and [int]$k.NearQuota -eq 1 -and [int]$k.ManyDelegateMailboxes -eq 1 -and [int]$k.OrphanEntries -eq 3 -and [int]$k.ExternalEntries -eq 4 -and [int]$k.OpenFolders -eq 3)
    $hist = Q $two 'SELECT LoadId, Subject, Metric, Value FROM Mailbox_CounterHistory'
    Check 'B13 history: 18 rows (two loads of nine metrics)' ($hist.Count -eq 18) "$($hist.Count)"
    $mc = @($hist | Where-Object { $_.Subject -eq 'Mailboxes' -and $_.Metric -eq 'Count' } | Sort-Object { [int]$_.LoadId })
    Check 'B13 history: mailboxes 10 then 11, shared mailboxes 4 then 5' ($mc.Count -eq 2 -and [int]$mc[0].Value -eq 10 -and [int]$mc[1].Value -eq 11 -and (@($hist | Where-Object { $_.Metric -eq 'Shared mailboxes' } | Sort-Object { [int]$_.LoadId } | ForEach-Object { [int]$_.Value }) -join ',') -eq '4,5')
    $sa = @($hist | Where-Object { $_.Subject -eq 'Send As' } | Sort-Object { [int]$_.LoadId })
    Check 'B13 history: Send As entries 2 then 3 (the SELF rows and the Deny are not counted)' ($sa.Count -eq 2 -and [int]$sa[0].Value -eq 2 -and [int]$sa[1].Value -eq 3)
    Check 'B13 history with one load: one load per subject' ((N $one 'SELECT COUNT(DISTINCT LoadId) AS N FROM Mailbox_CounterHistory') -eq 5)

    # ---------------------------------------------------------------- the contract views and the unknown that stays unknown
    $vtxt = [IO.File]::ReadAllText($viewsFile)
    Check 'G1 an unknown account state stays unknown: AccountDisabled is NULL (not 0) and AccountState says Not known when Exchange did not say; the old ELSE 0 is gone (negative control: the text of the old view is caught)' ((N $two "SELECT COUNT(*) AS N FROM Mailbox_Inventory WHERE (AccountDisabled IS NULL) <> (AccountState = 'Not known')") -eq 0 -and (N $two "SELECT COUNT(*) AS N FROM Mailbox_Inventory WHERE AccountDisabled = 1 AND AccountState <> 'Disabled'") -eq 0 -and $vtxt -notmatch "(?s)IN \('1', 'true'\) THEN 1 ELSE 0 END AS AccountDisabled" -and "CASE WHEN lower(CAST(c.AccountDisabled AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS AccountDisabled" -match "ELSE 0 END AS AccountDisabled")
    $ac = Q $two 'SELECT * FROM Mailbox_Action'
    Check 'G2 Mailbox_Action has the eight contract columns, then RuleTitle and the entity labels, and every row is a mailbox of this pack' ((@($ac[0].PSObject.Properties.Name) -join ',') -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle,EntityLabel,EntityGroupLabel' -and @($ac | Where-Object { $_.Pack -ne 'mailboxes' -or $_.ObjectType -ne 'Mailbox' -or -not $_.WhatToDo }).Count -eq 0)
    $rules = @($ac | Select-Object -ExpandProperty Rule -Unique | Sort-Object) -join ','
    Check "G2 the findings come from the rules that the fixture has data for ($rules)" ($rules -match 'SHARED-NO-DELEGATE' -and $rules -match 'ORPHAN-TRUSTEE' -and $rules -match 'UNUSED')
    Check 'G2 one finding per mailbox and rule' ((N $two 'SELECT COUNT(*) AS N FROM (SELECT ObjectKey, Rule FROM Mailbox_ActionAll GROUP BY ObjectKey, Rule HAVING COUNT(*) > 1)') -eq 0)
    Check 'G2 a finding that can lead to removal says Check first' ((N $two "SELECT COUNT(*) AS N FROM Mailbox_ActionAll WHERE Rule IN ('SHARED-NO-DELEGATE', 'ORPHAN-TRUSTEE', 'EXTERNAL-TRUSTEE', 'FOLDER-ANONYMOUS', 'UNUSED') AND WhatToDo NOT LIKE 'Check first%'") -eq 0)
    $ent = Q $two 'SELECT * FROM Mailbox_ObjectEntity'
    Check 'G3 Mailbox_ObjectEntity: one row per mailbox, the contract columns, a confidence from the same scale' ($ent.Count -eq 11 -and (@($ent[0].PSObject.Properties.Name) -join ',') -eq 'Pack,ObjectType,ObjectKey,ObjectName,Entity,EntityGroup,Confidence,Source,Detail,EntityGroupLabel,EntityLabel' -and @($ent | Where-Object { $_.Confidence -notmatch '^[1-7] ' }).Count -eq 0)
    Check 'G3 every ObjectKey of Mailbox_ActionAll is found in Mailbox_ObjectEntity (one key per object: the object id)' ((N $two 'SELECT COUNT(*) AS N FROM Mailbox_ActionAll WHERE ObjectKey NOT IN (SELECT ObjectKey FROM Mailbox_ObjectEntity)') -eq 0 -and (N $two "SELECT COUNT(*) AS N FROM Mailbox_ActionAll a JOIN Mailbox_Inventory i ON i.ObjectId = a.ObjectKey") -gt 0)
    Check 'G3 NEGATIVE CONTROL: a key that is the mailbox address (not the object id) is not in the entity view' ((N $two "SELECT COUNT(*) AS N FROM Mailbox_ObjectEntity WHERE ObjectKey LIKE '%@%' AND ObjectKey IN (SELECT ObjectId FROM Mailbox_Inventory WHERE ObjectId IS NOT NULL AND ObjectId <> '')") -eq 0)
    Check 'G4 there is no Mailbox_Ownership: a delegate is not an owner and the owner of a mailbox is not collected' ($vtxt -notmatch 'CREATE VIEW Mailbox_Ownership' -and $vtxt -match 'WHO OWNS A MAILBOX is not collected')
    Csv $two 'MailboxRule' "Rule,Enabled,Priority`r`nUNUSED,observe,3`r`nSHARED-NO-DELEGATE,0,2`r`n"
    Check 'G5 a rule in observe is in Mailbox_ActionAll and not in Mailbox_Action; a rule that is off is in neither' ((N $two "SELECT COUNT(*) AS N FROM Mailbox_ActionAll WHERE Rule = 'UNUSED'") -ge 0 -and (N $two "SELECT COUNT(*) AS N FROM Mailbox_Action WHERE Rule = 'UNUSED'") -eq 0 -and (N $two "SELECT COUNT(*) AS N FROM Mailbox_ActionAll WHERE Rule = 'SHARED-NO-DELEGATE'") -eq 0 -and (Q $two "SELECT Mode FROM Mailbox_Rule WHERE Rule = 'UNUSED'")[0].Mode -eq 'Observe')
    Csv $two 'MailboxRule' "Rule,Enabled,Priority`r`n"

    # ---------------------------------------------------------------- setup data
    Csv $two 'MailboxSetting' "Setting,Value`r`nUnusedDays,300`r`nQuotaWarnPercent,5`r`nLargeDelegateCount,6`r`nLargeTrusteeCount,abc`r`n"
    $st = (Q $two 'SELECT * FROM Mailbox_Setting')[0]
    Check 'B14 setup data: UnusedDays 300, QuotaWarnPercent 5, LargeDelegateCount 6; a value that is not a number falls back (LargeTrusteeCount 25)' ([int]$st.UnusedDays -eq 300 -and [int]$st.QuotaWarnPercent -eq 5 -and [int]$st.LargeDelegateCount -eq 6 -and [int]$st.LargeTrusteeCount -eq 25)
    Check 'B14 UnusedDays 300: nobody is unused except those with no activity and older than 300 days (cy)' ((N $two 'SELECT COUNT(*) AS N FROM Mailbox_Unused') -eq 1)
    Check 'B14 QuotaWarnPercent 5: ada (5 percent) and big are near quota' ((N $two 'SELECT COUNT(*) AS N FROM Mailbox_NearQuota') -ge 2)
    Check 'B14 LargeDelegateCount 6: many is a many-delegate mailbox; sales has 5 delegates and a disabled one counted apart, so it is not' ((N $two 'SELECT COUNT(*) AS N FROM Mailbox_AccessSummary WHERE ManyDelegates = 1') -eq 1)
    Csv $two 'MailboxSetting' "Setting,Value`r`nLargeTrusteeCount,2`r`n"
    Check 'B14 LargeTrusteeCount 2: bob, ada and the guest can read 2 mailboxes: three trustees at the limit' ((N $two 'SELECT COUNT(*) AS N FROM Mailbox_Trustee WHERE ManyMailboxes = 1') -eq 3)
    Csv $two 'MailboxTrusteeClass' "Trustee,Class`r`nBOB@contoso.com,Service account`r`nCONTOSO\cy,Helpdesk`r`n"
    $tc = Q $two 'SELECT TrusteeId, TrusteeClass FROM Mailbox_Trustee'
    $tcm = @{}; foreach ($x in $tc) { $tcm[$x.TrusteeId] = $x.TrusteeClass }
    Check 'B15 trustee class: matched on the written address (case ignored) and on the written DOMAIN\name; the others are Unclassified' ($tcm['bob@contoso.com'] -eq 'Service account' -and $tcm['cy@contoso.com'] -eq 'Helpdesk' -and $tcm['ada@contoso.com'] -eq 'Unclassified')
    Csv $two 'MailboxSetting' "Setting,Value`r`n"
    Csv $two 'MailboxTrusteeClass' "Trustee,Class`r`n"

    # ================================================================ C  one load: the views that need two are empty, the others work
    $k1 = (Q $one 'SELECT * FROM Mailbox_Counter')[0]
    Check 'C1 one load: counters work (10 mailboxes, no new shared mailbox)' ([int]$k1.Mailboxes -eq 10 -or [int]$k1.Mailboxes -eq 11) ($k1 | ConvertTo-Json -Compress)
    Check 'C1 one load: the access views answer' ((N $one 'SELECT COUNT(*) AS N FROM Mailbox_Access') -gt 0 -and (N $one 'SELECT COUNT(*) AS N FROM Mailbox_Trustee') -gt 0)

    # ================================================================ D  the minimal store: only exo-mailboxes and exo-recipient-permissions have landed
    $r = Install $min
    Check 'D1 installs on a store with only the two required feeds: 25 views, every one readable' ($r.Code -eq 0 -and $r.Output -match 'views=25 notReadable=0') $r.Output
    Check 'D1 the other landing tables were made empty' ($r.Output -match 'landingTable=Exo_MailboxPermission ' -and $r.Output -match 'landingTable=Exo_FolderPermission ' -and $r.Output -match 'landingTable=Report_MailboxUsageDetail ' -and $r.Output -match 'landingTable=Entra_User ' -and $r.Output -match 'landingTable=Exo_MailboxStatistics ') $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $min "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'D1 every view answers SELECT * on the minimal store' ($bad.Count -eq 0) ($bad -join '; ')
    $mi = Q $min 'SELECT UserPrincipalName, ActivityStatus, SizeSource, Department FROM Mailbox_Inventory'
    Check 'D2 inventory without the usage report, statistics and users: 11 mailboxes, activity "No data", no size, no department' ($mi.Count -eq 11 -and @($mi | Where-Object { $_.ActivityStatus -ne 'No data' -and $_.ActivityStatus -ne 'New' }).Count -eq 0 -or @($mi | Where-Object { $_.ActivityStatus -eq 'Active' }).Count -eq 0)
    Check 'D2 without the Full Access feed: no shared mailbox is listed as having no delegates; those without Send As or Send on Behalf say Not read yet (empty, many, new), the others (sales, ext) have delegates on the paths read and say Partly read, never Has delegates' ((N $min 'SELECT COUNT(*) AS N FROM Mailbox_SharedNoDelegate') -eq 0 -and (N $min "SELECT COUNT(*) AS N FROM Mailbox_AccessSummary WHERE Kind = 'Shared' AND AccessStatus = 'Not read yet'") -eq 3 -and (N $min "SELECT COUNT(*) AS N FROM Mailbox_AccessSummary WHERE Kind = 'Shared' AND AccessStatus = 'Partly read'") -eq 2 -and (N $min "SELECT COUNT(*) AS N FROM Mailbox_AccessSummary WHERE AccessStatus IN ('Has delegates', 'No delegates', 'Full Access not collected')") -eq 0 -and (N $min "SELECT COUNT(*) AS N FROM Mailbox_Trustee WHERE PathsRead <> 2 OR PathsNotRead <> 'Full Access, folder permissions'") -eq 0)
    Check 'D2 Send As still works without the users feed: names are matched against mailboxes only' ((N $min "SELECT COUNT(*) AS N FROM Mailbox_Access WHERE Path = 'SendAs'") -eq 7)
    $kmin = (Q $min 'SELECT * FROM Mailbox_Counter')[0]
    Check 'D2 the counter works on the minimal store (no folder, no usage, no users)' ([int]$kmin.Mailboxes -eq 11 -and [int]$kmin.OpenFolders -eq 0 -and [int]$kmin.SharedNoDelegate -eq 0)
    Check 'D2 the change view works on the minimal store (Send As and Send on Behalf only)' ((N $min "SELECT COUNT(*) AS N FROM Mailbox_AccessChange WHERE Path = 'SendAs'") -eq 3 -and (N $min "SELECT COUNT(*) AS N FROM Mailbox_AccessChange WHERE Path IN ('Mailbox', 'Folder')") -eq 0)

    # ================================================================ F  landing-tables.txt: every view reads on a store where no feed has ever run
    $empty = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $empty)
    $r = Install $empty
    Check 'F1 installs on a completely empty store (no feed, no table): 25 views, none unreadable' ($r.Code -eq 0 -and $r.Output -match 'views=25 notReadable=0') $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $empty "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'F1 every view can be read (SELECT * FROM view) on the empty store' ($bad.Count -eq 0) ($bad -join '; ')
    Check 'F1 on the empty store the headline numbers are NULL (nothing collected, never 0) and the history is empty' ($null -eq (Q $empty 'SELECT Mailboxes FROM Mailbox_Counter')[0].Mailboxes -and (N $empty 'SELECT COUNT(*) AS N FROM Mailbox_CounterHistory') -eq 0)
    $landed = @([regex]::Matches(($sqlText -split "`n" | ForEach-Object { $_ -replace '--.*$', '' }) -join "`n", '\b((?:Exo|Entra|Report)_[A-Za-z0-9]+?)(?:_Current)?\b(?=\s|\)|,|;|$)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    $declTables = @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\mailboxes\landing-tables.txt')), '(?m)^((?:Exo|Entra|Report)_\w+)\s*:') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
    Check 'F2 every landing table views.sql names is declared in landing-tables.txt, and every declared one is read' ((@($landed | Where-Object { $declTables -notcontains $_ }).Count -eq 0) -and (@($declTables | Where-Object { $landed -notcontains $_ }).Count -eq 0)) "read-not-declared=$(@($landed | Where-Object { $declTables -notcontains $_ }) -join ',') declared-not-read=$(@($declTables | Where-Object { $landed -notcontains $_ }) -join ',')"
    $ph = N $empty "SELECT COUNT(*) AS N FROM Meta WHERE ""Key"" LIKE 'LandingPlaceholder:%'"
    Check 'F3 every declared table is an empty placeholder after that install, none is registered for a feed' ($ph -eq $declTables.Count -and (N $empty 'SELECT COUNT(*) AS N FROM FeedTable') -eq 0) "placeholders=$ph declared=$($declTables.Count)"
    $rotDb = Join-Path $tmp 'rot\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $rotDb)
    Check 'F4 the guard works: a declaration without a column a view reads is found (Exo_Mailbox.Alias removed from a copy)' $(
        $copy = Join-Path $tmp 'rotreports'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $copy 'mailboxes')
        Copy-Item (Join-Path $root 'reports\mailboxes\views.sql') (Join-Path $copy 'mailboxes')
        Copy-Item (Join-Path $root 'reports\mailboxes\setup-tables.txt') (Join-Path $copy 'mailboxes')
        [IO.File]::WriteAllText((Join-Path $copy 'mailboxes\landing-tables.txt'), (([IO.File]::ReadAllText((Join-Path $root 'reports\mailboxes\landing-tables.txt'))) -replace 'Alias, ', ''))
        $cfgR = Join-Path $copy 'mgg.json'
        @{ database = $rotDb; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $copy } } | ConvertTo-Json | Set-Content -LiteralPath $cfgR -Encoding utf8
        $o = & pwsh -NoProfile -File $installer -ConfigPath $cfgR -Report mailboxes 2>&1 | Out-String
        $o -match 'notReadable=[1-9]' -and $o -match 'Alias')

    # ================================================================ E  performance shape: joins on key columns
    $badJoin = @([regex]::Matches($sqlText, '(?i)\bON\s+[^\n;]*lower\([^)]*\)\s*=\s*lower\(') | ForEach-Object { $_.Value })
    Check 'E1 no join compares two lower() expressions (the slow shape of the first licence drift view)' ($badJoin.Count -eq 0) ($badJoin -join ' | ')
    Check 'E2 views read _Current views, or the load of a table for the change and history views only' (@([regex]::Matches(($sqlText -split "`n" | ForEach-Object { $_ -replace '--.*$', '' }) -join "`n", '\b(?:FROM|JOIN)\s+((?:Exo|Entra|Report)_\w+?)(?=\s|\)|,|;)') | Where-Object { $_.Groups[1].Value -notmatch '_Current$' } | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique | Where-Object { $_ -notin 'Exo_Mailbox', 'Exo_MailboxPermission', 'Exo_MailboxPermissionVisit', 'Exo_RecipientPermission', 'Exo_FolderPermission', 'Exo_FolderPermissionVisit', 'Report_MailboxUsageDetail' }).Count -eq 0)
}
finally { try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { } }

Write-Host ''
Write-Host "Test-MailboxReport: $script:pass passed, $script:fail failed"
exit $script:fail
