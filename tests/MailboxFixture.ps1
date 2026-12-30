# MailboxFixture.ps1 - dot-sourced by Test-MailboxReport.ps1 and Test-MailboxDashboards.ps1: builds a small store of invented contoso data in the
# landing tables of the Exchange collectors, so the views of reports\mailboxes can be checked by hand. No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'MailboxFixture.ps1')
#   New-MailboxFixture -Path <db> -Loads 2 -DriverPath <dir> [-Minimal]
#
# Loads: 1 = "yesterday", 2 = "today" (the newest). Dates are relative to the moment the fixture is built. -Minimal lands only exo-mailboxes
# and exo-recipient-permissions (the two feeds a first page needs); every other landing table is then an empty placeholder.
# Expected by hand (load 2 unless said otherwise):
#   mailboxes      ada, bob, cy, big (User); sales, empty, new (load 2 only), ext, many (Shared); board (Room); proj (Equipment): 11 (10 in load 1)
#   users          ada (Finance), bob (Sales), cy (Sales, account name CONTOSO\cy), dan (disabled), a guest (partner, mail jo@fabrikam.com), 25 users u01..u25
#   Full Access    sales: bob, ada (written as the display name Ada Contoso, with ReadPermission), CONTOSO\cy (and a Deny entry for cy), an SID of a deleted
#                  account, dan (new in load 2; old@contoso.com only in load 1), NT AUTHORITY\SELF and an inherited organisation group (routine);
#                  empty: SELF only; board: ada; ext: the guest; many: u01..u25 (and SELF); proj: nothing; new: not read by the feed
#   Send As        sales: bob (old@contoso.com only in load 1); SELF rows; ext, written as its display name "Shared Ext": jo@fabrikam.com (the guest's mail),
#                  and written as its address: sam@litware.com (nobody); ada: a Deny entry for bob
#   Send on Behalf sales (load 2): "Ada Contoso" and a distinguished name for Bob Contoso
#   Folders        ada: Calendar Default free/busy, Anonymous None, bob Editor (load 2), ada Owner (the mailbox itself); Inbox Default Reviewer, cy Author (load 1);
#                  bob: Calendar Anonymous free/busy, Default Limited details; sales: Calendar Default None, the guest Reviewer (UserType External, load 2)
#   Size and use   ada 5 GB (statistics), activity 5 days ago in the report and 2 days ago in the statistics; bob 200 days; cy none, created 400 days ago;
#                  big 104,000,000,000 of 107,374,182,400 bytes (96.9 percent); sales active; empty 200 days; ext none, 250 days old; many active; proj
#                  none, 50 days old (New); new is in no source (No data)
$script:MbxFx = @{ Quota = '100 GB (107,374,182,400 bytes)'; QuotaBytes = 107374182400; SharedQuota = '50 GB (53,687,091,200 bytes)'; SharedBytes = 53687091200 }
function Fx-Id([string]$Prefix, [int]$N) { '{0}0000000-0000-0000-0000-{1:D12}' -f $Prefix, $N }

function New-MailboxFixture {
    param([Parameter(Mandatory)][string]$Path, [int]$Loads = 2, [Parameter(Mandatory)][string]$DriverPath, [switch]$Minimal)
    $fx = $script:MbxFx
    $now = [datetime]::UtcNow
    function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
    function Rel([double]$days) { Iso ($now.AddMinutes(-30).AddDays($days)) }    # counted from the newest load (day2), so ages and dates are whole days before the data date at any time of the UTC day
    function Day([double]$days) { $now.AddMinutes(-30).AddDays($days).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
    $day2 = $now.AddMinutes(-30); $day1 = $day2.Date.AddDays(-1).AddHours(12)    # noon of the day before the newest load's day (now minus 24 hours is on the same day just after midnight)
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $feeds = [ordered]@{
            'exo-mailboxes'                  = @('exo', 'sweep', 'Exo_Mailbox')
            'exo-recipient-permissions'      = @('exo', 'sweep', 'Exo_RecipientPermission')
            'graph-users'                    = @('graph', 'sweep', 'Entra_User')
            'graph-report-mailbox-usage'     = @('graph', 'sweep', 'Report_MailboxUsageDetail')
            'exo-mailbox-statistics'         = @('exo', 'visit', 'Exo_MailboxStatistics', 'Exo_MailboxStatisticsVisit')
            'exo-mailbox-permissions'        = @('exo', 'visit', 'Exo_MailboxPermission', 'Exo_MailboxPermissionVisit')
            'exo-mailbox-folder-permissions' = @('exo', 'visit', 'Exo_FolderPermission', 'Exo_FolderPermissionVisit')
        }
        $keysSql = @{ 'exo-mailbox-statistics' = 'SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current'
                      'exo-mailbox-permissions' = "SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current WHERE RecipientTypeDetails IN ('SharedMailbox','RoomMailbox','EquipmentMailbox','SchedulingMailbox')"
                      'exo-mailbox-folder-permissions' = 'SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current' }
        foreach ($f in $feeds.Keys) {
            if ($Minimal -and $f -notin 'exo-mailboxes', 'exo-recipient-permissions') { continue }
            $reg = @{ Store = $s; Name = $f; Shape = $feeds[$f][1]; Connector = $feeds[$f][0]; CadenceMinutes = 1440; Tables = [string[]]@($feeds[$f][2..($feeds[$f].Count - 1)]) }
            if ($keysSql[$f]) { $reg.KeysSql = $keysSql[$f] }
            Register-MggFeed @reg
        }

        # ---- the people
        $uid = @{ ada = (Fx-Id 'e0' 1); bob = (Fx-Id 'e0' 2); cy = (Fx-Id 'e0' 3); dan = (Fx-Id 'e0' 4); guest = (Fx-Id 'e0' 5); big = (Fx-Id 'e0' 6) }
        $guestUpn = 'partner_fabrikam.com#EXT#@contoso.onmicrosoft.com'
        function User($id, $upn, $name, $dept, $enabled = 1, $type = 'Member', $mail = $null, $sam = $null) { [ordered]@{ Id = $id; UserPrincipalName = $upn; DisplayName = $name; Mail = $(if ($mail) { $mail } else { $upn }); MailNickname = ($upn -split '@')[0]
            OnPremisesSamAccountName = $sam; UserType = $type; AccountEnabled = $enabled; Department = $dept; CompanyName = 'Contoso'; GivenName = $null } }
        $users = @((User $uid.ada 'ada@contoso.com' 'Ada Contoso' 'Finance'), (User $uid.bob 'bob@contoso.com' 'Bob Contoso' 'Sales'), (User $uid.cy 'cy@contoso.com' 'Cy Contoso' 'Sales' 1 'Member' $null 'cy'),
                   (User $uid.dan 'dan@contoso.com' 'Dan Contoso' 'Sales' 0), (User $uid.guest $guestUpn 'Jo Fabrikam' $null 1 'Guest' 'jo@fabrikam.com'), (User $uid.big 'big@contoso.com' 'Big Mailbox' 'Finance'))
        $many = 1..25 | ForEach-Object { 'u{0:D2}@contoso.com' -f $_ }
        $n = 100; foreach ($m in $many) { $n++; $users += (User (Fx-Id 'e1' $n) $m ("User {0}" -f ($m -split '@')[0]) 'Sales') }

        # ---- the mailboxes
        $ctr = @{ n = 0 }
        function Mbx($key, $upn, $type, $name, $created, $quota = $fx.Quota, $sob = '[]', $id = $null) {
            $ctr.n++
            [ordered]@{ ExternalDirectoryObjectId = $(if ($id) { $id } else { Fx-Id 'e2' $ctr.n }); UserPrincipalName = $upn; PrimarySmtpAddress = $upn; DisplayName = $name; RecipientTypeDetails = $type
                WhenCreated = $created; AccountDisabled = 0; ArchiveStatus = 'None'; LitigationHoldEnabled = 0; ForwardingSmtpAddress = $null; Alias = ($upn -split '@')[0]; Name = $name
                ProhibitSendQuota = $quota; GrantSendOnBehalfTo = $sob }
        }
        $sobBob = '["CN=Bob Contoso,OU=Users,DC=contoso,DC=com"]'
        function MailboxList($two) {
            $l = @((Mbx 'ada' 'ada@contoso.com' 'UserMailbox' 'Ada Contoso' (Rel -400) $fx.Quota '[]' $uid.ada), (Mbx 'bob' 'bob@contoso.com' 'UserMailbox' 'Bob Contoso' (Rel -300) $fx.Quota '[]' $uid.bob),
                   (Mbx 'cy' 'cy@contoso.com' 'UserMailbox' 'Cy Contoso' (Rel -400) $fx.Quota '[]' $uid.cy), (Mbx 'big' 'big@contoso.com' 'UserMailbox' 'Big Mailbox' (Rel -100) $fx.Quota '[]' $uid.big),
                   (Mbx 'sales' 'shared-sales@contoso.com' 'SharedMailbox' 'Shared Sales' (Rel -500) $fx.SharedQuota $(if ($two) { '["Ada Contoso","CN=Bob Contoso,OU=Users,DC=contoso,DC=com"]' } else { '[]' })),
                   (Mbx 'empty' 'shared-empty@contoso.com' 'SharedMailbox' 'Shared Empty' (Rel -300) $fx.SharedQuota), (Mbx 'ext' 'shared-ext@contoso.com' 'SharedMailbox' 'Shared Ext' (Rel -250) $fx.SharedQuota),
                   (Mbx 'many' 'shared-many@contoso.com' 'SharedMailbox' 'Shared Many' (Rel -90) $fx.SharedQuota), (Mbx 'board' 'room-board@contoso.com' 'RoomMailbox' 'Boardroom' (Rel -200) $fx.SharedQuota),
                   (Mbx 'proj' 'equip-proj@contoso.com' 'EquipmentMailbox' 'Projector' (Rel -50) 'Unlimited'))
            if ($two) { $l += (Mbx 'new' 'shared-new@contoso.com' 'SharedMailbox' 'Shared New' (Rel -5) $fx.SharedQuota) }
            $l
        }

        function Land($feed, [hashtable]$tables, $when, $items) {
            $id = Start-MggLoad -Store $s -Feed $feed -NowUtc $when
            if ($items) {
                $null = Update-MggCurrentView -Store $s -Feed 'exo-mailboxes'
                $null = Sync-MggVisitItems -Store $s -Feed $feed -Keys ([string[]]@($items.Keys)) -NowUtc $when
                $null = Use-MggTransaction -Store $s -Script {
                    foreach ($k in $items.Keys) {
                        $it = $items[$k]
                        if (@($it.Rows).Count -gt 0) { $null = Write-MggRows -Store $s -Table $it.Table -Rows (Rows $it.Rows) -LoadId $id -ItemKey $k -NowUtc $when }
                        $null = Write-MggRows -Store $s -Table $it.VisitTable -Rows (Rows @($it.Visit)) -LoadId $id -ItemKey $k -NowUtc $when
                        $null = Set-MggVisitItem -Store $s -Feed $feed -ItemKey $k -Outcome Done -LoadId $id -NowUtc $when
                    }
                }
            }
            else { foreach ($t in $tables.Keys) { if (@($tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $tables[$t]) -LoadId $id -NowUtc $when } } }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $when.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed $feed
        }
        function PermRow($mailbox, $user, $rights, $inherited = 0, $deny = 0) { [ordered]@{ Mailbox = $mailbox; User = $user; AccessRights = $rights; IsInherited = $inherited; Deny = $deny; InheritanceType = 'None' } }
        function SendAsRow($identity, $trustee, $type = 'Allow', $inherited = 0) { [ordered]@{ Identity = $identity; Trustee = $trustee; AccessControlType = $type; AccessRights = '["SendAs"]'; IsInherited = $inherited; InheritanceType = 'None' } }
        function FolderRow($mailbox, $folder, $path, $user, $rights, $type = 'Internal', $smtp = $null) { [ordered]@{ Mailbox = $mailbox; FolderId = "$mailbox|$folder"; FolderPath = $path; FolderType = $folder; User = $user; UserType = $type
            UserSmtpAddress = $smtp; AccessRights = $rights; SharingPermissionFlags = $null } }

        for ($k = 1; $k -le $Loads; $k++) {
            $when = if ($k -eq 1 -and $Loads -ge 2) { $day1 } else { $day2 }
            $two = ($k -ge 2) -or ($Loads -eq 1)
            Land 'exo-mailboxes' @{ Exo_Mailbox = (MailboxList $two) } $when $null
            # Send As (sweep, the whole tenant)
            $sa = @((SendAsRow 'shared-sales@contoso.com' 'bob@contoso.com'), (SendAsRow 'shared-sales@contoso.com' 'NT AUTHORITY\SELF'), (SendAsRow 'ada@contoso.com' 'NT AUTHORITY\SELF'), (SendAsRow 'bob@contoso.com' 'NT AUTHORITY\SELF'))
            if ($two) { $sa += (SendAsRow 'Shared Ext' 'jo@fabrikam.com'); $sa += (SendAsRow 'shared-ext@contoso.com' 'sam@litware.com'); $sa += (SendAsRow 'ada@contoso.com' 'bob@contoso.com' 'Deny') }
            else { $sa += (SendAsRow 'shared-sales@contoso.com' 'old@contoso.com') }
            Land 'exo-recipient-permissions' @{ Exo_RecipientPermission = $sa } $when $null
            if ($Minimal) { continue }
            Land 'graph-users' @{ Entra_User = $users } $when $null
            # usage report
            function Ur($upn, $name, $last, $bytes, $quota) { [ordered]@{ Report_Refresh_Date = (Day -2); User_Principal_Name = $upn; Display_Name = $name; Is_Deleted = 'False'; Created_Date = $null; Last_Activity_Date = $last
                Item_Count = '1000'; Storage_Used__Byte_ = [string]$bytes; Prohibit_Send_Quota__Byte_ = [string]$quota; Has_Archive = 'False' } }
            $ur = @((Ur 'ada@contoso.com' 'Ada Contoso' (Day -5) 4000000000 $fx.QuotaBytes), (Ur 'bob@contoso.com' 'Bob Contoso' (Day -200) 2000000000 $fx.QuotaBytes), (Ur 'cy@contoso.com' 'Cy Contoso' '' 1000000000 $fx.QuotaBytes),
                    (Ur 'big@contoso.com' 'Big Mailbox' (Day -1) 104000000000 $fx.QuotaBytes), (Ur 'shared-sales@contoso.com' 'Shared Sales' (Day -3) 3000000000 $fx.SharedBytes),
                    (Ur 'shared-empty@contoso.com' 'Shared Empty' (Day -200) 100000 $fx.SharedBytes), (Ur 'shared-ext@contoso.com' 'Shared Ext' '' 100000 $fx.SharedBytes),
                    (Ur 'shared-many@contoso.com' 'Shared Many' (Day -1) 5000000 $fx.SharedBytes), (Ur 'room-board@contoso.com' 'Boardroom' (Day -10) 100000 $fx.SharedBytes), (Ur 'equip-proj@contoso.com' 'Projector' '' 100000 ''))
            Land 'graph-report-mailbox-usage' @{ Report_MailboxUsageDetail = $ur } $when $null
            # statistics (visit, every mailbox the keys query returns that the fixture visits)
            $items = [ordered]@{}
            function StatRow($upn, $archive, $bytes, $last) { [ordered]@{ Mailbox = $upn; Archive = $archive; DisplayName = $null; MailboxGuid = $null; ItemCount = 12000; TotalItemSize = "x ($bytes bytes)"; TotalItemSizeBytes = $bytes
                DeletedItemCount = 0; TotalDeletedItemSize = $null; TotalDeletedItemSizeBytes = $null; LastLogonTime = (Rel -1); LastUserActionTime = $last; LastInteractionTime = $null; IsArchiveMailbox = $archive } }
            $stat = @{ 'ada@contoso.com' = @((StatRow 'ada@contoso.com' 0 5368709120 (Rel -2)), (StatRow 'ada@contoso.com' 1 1073741824 $null)); 'big@contoso.com' = @((StatRow 'big@contoso.com' 0 104000000000 (Rel -1)))
                       'shared-sales@contoso.com' = @((StatRow 'shared-sales@contoso.com' 0 3221225472 (Rel -400))) }
            foreach ($mb in (MailboxList $two)) {
                $key = $mb.UserPrincipalName; if ($key -eq 'shared-new@contoso.com') { continue }
                $rows = @($stat[$key])
                $items[$key] = @{ Table = 'Exo_MailboxStatistics'; VisitTable = 'Exo_MailboxStatisticsVisit'; Rows = $rows; Visit = [ordered]@{ Mailbox = $key; State = 'Active'; HasArchive = $(if ($key -eq 'ada@contoso.com') { 1 } else { 0 }) } }
            }
            Land 'exo-mailbox-statistics' @{} $when $items
            # mailbox permissions (visit: the shared, room and equipment mailboxes; the new one is not visited yet)
            $pm = @{
                'shared-sales@contoso.com' = @((PermRow 'shared-sales@contoso.com' 'bob@contoso.com' '["FullAccess"]'), (PermRow 'shared-sales@contoso.com' 'Ada Contoso' '["FullAccess","ReadPermission"]'),
                    (PermRow 'shared-sales@contoso.com' 'CONTOSO\cy' '["FullAccess"]'), (PermRow 'shared-sales@contoso.com' 'cy@contoso.com' '["FullAccess"]' 0 1),
                    (PermRow 'shared-sales@contoso.com' 'S-1-5-21-111-222-333-1001' '["FullAccess"]'), (PermRow 'shared-sales@contoso.com' 'NT AUTHORITY\SELF' '["FullAccess","ReadPermission"]'),
                    (PermRow 'shared-sales@contoso.com' 'CONTOSO\Organization Management' '["FullAccess"]' 1))
                'shared-empty@contoso.com' = @((PermRow 'shared-empty@contoso.com' 'NT AUTHORITY\SELF' '["FullAccess"]'))
                'room-board@contoso.com' = @((PermRow 'room-board@contoso.com' 'ada@contoso.com' '["FullAccess"]'))
                'shared-ext@contoso.com' = @((PermRow 'shared-ext@contoso.com' $guestUpn '["FullAccess"]'))
                'shared-many@contoso.com' = @($many | ForEach-Object { PermRow 'shared-many@contoso.com' $_ '["FullAccess"]' }) + @((PermRow 'shared-many@contoso.com' 'NT AUTHORITY\SELF' '["FullAccess"]'))
                'equip-proj@contoso.com' = @() }
            if ($two) { $pm['shared-sales@contoso.com'] += (PermRow 'shared-sales@contoso.com' 'dan@contoso.com' '["FullAccess"]') } else { $pm['shared-sales@contoso.com'] += (PermRow 'shared-sales@contoso.com' 'old@contoso.com' '["FullAccess"]') }
            $items = [ordered]@{}
            foreach ($key in $pm.Keys) { $items[$key] = @{ Table = 'Exo_MailboxPermission'; VisitTable = 'Exo_MailboxPermissionVisit'; Rows = $pm[$key]; Visit = [ordered]@{ Mailbox = $key; State = 'Active'; PermissionCount = @($pm[$key]).Count } } }
            Land 'exo-mailbox-permissions' @{} $when $items
            # folder permissions (visit: ada, bob, sales, shared-empty, equip-proj and cy only; the others are queued)
            $fm = @{
                'ada@contoso.com' = @((FolderRow 'ada@contoso.com' 'Calendar' '/Calendar' 'Default' '["AvailabilityOnly"]' 'Default'), (FolderRow 'ada@contoso.com' 'Calendar' '/Calendar' 'Anonymous' '["None"]' 'Anonymous'),
                                      (FolderRow 'ada@contoso.com' 'Calendar' '/Calendar' 'Ada Contoso' '["Owner"]' 'Internal' 'ada@contoso.com'), (FolderRow 'ada@contoso.com' 'Inbox' '/Inbox' 'Default' '["Reviewer"]' 'Default'))
                'bob@contoso.com' = @((FolderRow 'bob@contoso.com' 'Calendar' '/Calendar' 'Anonymous' '["AvailabilityOnly"]' 'Anonymous'), (FolderRow 'bob@contoso.com' 'Calendar' '/Calendar' 'Default' '["LimitedDetails"]' 'Default'))
                'shared-sales@contoso.com' = @((FolderRow 'shared-sales@contoso.com' 'Calendar' '/Calendar' 'Default' '["None"]' 'Default'))
                # visited and nothing shared (round 16: a mailbox is 'No delegates' or 'Full Access not collected' only when its folders were read too; shared-many, ext and the others are queued: Partly read)
                'shared-empty@contoso.com' = @(); 'equip-proj@contoso.com' = @(); 'cy@contoso.com' = @() }
            if ($two) { $fm['ada@contoso.com'] += (FolderRow 'ada@contoso.com' 'Calendar' '/Calendar' 'Bob Contoso' '["Editor"]' 'Internal' 'bob@contoso.com')
                        $fm['shared-sales@contoso.com'] += (FolderRow 'shared-sales@contoso.com' 'Calendar' '/Calendar' 'Jo Fabrikam' '["Reviewer"]' 'External' 'jo@fabrikam.com') }
            else { $fm['ada@contoso.com'] += (FolderRow 'ada@contoso.com' 'Inbox' '/Inbox' 'Cy Contoso' '["Author"]' 'Internal' 'cy@contoso.com') }
            $items = [ordered]@{}
            foreach ($key in $fm.Keys) { $items[$key] = @{ Table = 'Exo_FolderPermission'; VisitTable = 'Exo_FolderPermissionVisit'; Rows = $fm[$key]; Visit = [ordered]@{ Mailbox = $key; State = 'Active'; FolderCount = 2; PermissionCount = @($fm[$key]).Count; FoldersSkipped = 0 } } }
            Land 'exo-mailbox-folder-permissions' @{} $when $items
        }
        foreach ($f in $feeds.Keys) { if (-not ($Minimal -and $f -notin 'exo-mailboxes', 'exo-recipient-permissions')) { $null = Sync-MggIndexes -Store $s -Feed $f -Analyze } }
    }
    finally { Close-MggStore -Store $s }
}
