# RoomFixture.ps1 - dot-sourced by Test-RoomReport.ps1 and Test-RoomDashboards.ps1: builds a small store of invented contoso data in the landing tables
# of the room feeds, so the views of reports\rooms can be checked by hand. No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'RoomFixture.ps1')
#   New-RoomFixture -Path <db> -Loads 2 -DriverPath <dir> [-Minimal]
#
# Loads: 1 = "yesterday", 2 = "today" (the newest). Dates are relative to the moment the fixture is built. -Minimal lands only exo-mailboxes (the one
# feed a first page needs); every other landing table is then an empty placeholder.
# Expected by hand (load 2 unless said otherwise). Rooms: a1 Alpine, a2 Birch, b1 Cedar, b2 Dune, c1 Elm, c2 Fir, d1 Gum, d2 Holly, n1 Ivy (load 2 only), old (load 1 only);
#   equipment: proj. People (Entra and mailboxes): amy, cat enabled; ben disabled; dan has no account.
#   Rooms 9 (8 in load 1: old goes, n1 comes), Equipment 1.
#   Places (load 2): a1 complete (capacity 12; was 10 in load 1), a2 no capacity in Places (mailbox says 8), no floor; b1 empty entry, city only on the account (Paris);
#     c1, d1, d2 complete; c2 no building; b2 and n1 and proj have no entry (n1 has one from load 2 on: complete). So NoPlaceRecord = b2 only (n1 has an entry in load 2).
#   Room lists (load 2): HQ Rooms (a1, a2, c1, d1), Annex (d2, and ghost@contoso.com who is no mailbox), Empty list (nobody). In load 1 d2 was in HQ Rooms. Not in a list: b1, b2, c2, n1.
#   Booking (calendar processing, every mailbox read except n1):
#     a1 auto-accept everyone; a2 approval required, approvers amy and "Ben Contoso" (disabled), load 1 only amy; b1 nobody can book (AutoAccept, no list, no request path);
#     b2 AutoUpdate (no automatic processing), conflicts allowed in load 2 (not in load 1), window 730 days, longest 2880 minutes; c1 approval required, no approver at all;
#     c2 approval required, approvers "Dana Gone" (not found) and an SID (deleted); d1 listed people book, others ask (BookInPolicy cat, request in policy, approver CONTOSO\cat);
#     d2 auto-accept for listed people (BookInPolicy "Cat Contoso"); proj auto-accept everyone; old (load 1) auto-accept everyone.
#   Licences: a1 Teams Rooms Pro (direct); a2 Teams Rooms Pro (direct) and ENTERPRISEPACK (from a group, load 2 only); b1 EXCHANGEENTERPRISE direct (load 1 only); b2 EXCHANGEENTERPRISE direct.
#   Free/busy (load 2): 14 complete days ending yesterday, UTC half hours, default working hours 08:00-18:00 and offset 0 (slots 16 to 36 = 20 working slots a day),
#     10 working days of the 14. a1 busy 16 slots a day (80 percent), a2 one busy slot and one tentative (5 percent), b1 never booked, c1 six slots (30 percent),
#     d1 busy only at 01:00-03:00 UTC (0 percent in working hours, busy outside), the others not read (No data). The overall share is 230 of 1000 slots (23.0 percent).
#   Full Access: a1: amy and NT AUTHORITY\SELF (routine, left out).
$script:RmFx = @{ Days = 14 }
function Rm-Id([string]$Prefix, [int]$N) { '{0}0000000-0000-0000-0000-{1:D12}' -f $Prefix, $N }

function New-RoomFixture {
    param([Parameter(Mandatory)][string]$Path, [int]$Loads = 2, [Parameter(Mandatory)][string]$DriverPath, [switch]$Minimal, [switch]$Extra)
    $now = [datetime]::UtcNow
    function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
    function Rel([double]$days) { Iso ($now.AddMinutes(-30).AddDays($days)) }    # counted from the instant of the newest load (day2), so a creation date is a whole number of days before the data date at any time of the UTC day
    function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
    $day2 = $now.AddMinutes(-30); $day1 = $day2.Date.AddDays(-1).AddHours(12)    # noon of the calendar day before the newest load's day (now minus 24 hours is on the same day just after midnight)
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $feeds = [ordered]@{
            'exo-mailboxes'            = @('exo', 'sweep', 'Exo_Mailbox')
            'graph-users'              = @('graph', 'sweep', 'Entra_User')
            'graph-licenses'           = @('graph', 'sweep', 'Entra_License')
            'graph-user-licenses'      = @('graph', 'sweep', 'Entra_UserLicense')
            'graph-places'             = @('graph', 'sweep', 'Place_Room', 'Place_RoomList', 'Place_RoomListMember')
            'exo-calendar-processing'  = @('exo', 'visit', 'Exo_CalendarProcessing', 'Exo_CalendarProcessingVisit')
            'exo-mailbox-permissions'  = @('exo', 'visit', 'Exo_MailboxPermission', 'Exo_MailboxPermissionVisit')
            'graph-room-schedule'      = @('graph', 'visit', 'Place_RoomSchedule', 'Place_RoomScheduleVisit')
            'exo-mailbox-folder-permissions' = @('exo', 'visit', 'Exo_FolderPermission', 'Exo_FolderPermissionVisit')
            'exo-recipient-permissions' = @('exo', 'sweep', 'Exo_RecipientPermission')
        }
        $keysSql = @{ 'exo-calendar-processing' = "SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current WHERE RecipientTypeDetails IN ('RoomMailbox','EquipmentMailbox')"
                      'exo-mailbox-permissions' = "SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current WHERE RecipientTypeDetails IN ('SharedMailbox','RoomMailbox','EquipmentMailbox','SchedulingMailbox')"
                      'exo-mailbox-folder-permissions' = "SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current WHERE RecipientTypeDetails IN ('RoomMailbox','EquipmentMailbox')"
                      'graph-room-schedule'     = "SELECT PrimarySmtpAddress AS ItemKey FROM Exo_Mailbox_Current WHERE RecipientTypeDetails = 'RoomMailbox'" }
        foreach ($f in $feeds.Keys) {
            if ($Minimal -and $f -ne 'exo-mailboxes') { continue }
            $reg = @{ Store = $s; Name = $f; Shape = $feeds[$f][1]; Connector = $feeds[$f][0]; CadenceMinutes = 1440; Tables = [string[]]@($feeds[$f][2..($feeds[$f].Count - 1)]) }
            if ($keysSql[$f]) { $reg.KeysSql = $keysSql[$f] }
            Register-MggFeed @reg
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

        # ---- the people (accounts and mailboxes)
        $uid = @{ amy = (Rm-Id 'e0' 1); ben = (Rm-Id 'e0' 2); cat = (Rm-Id 'e0' 3) }
        function User($id, $upn, $name, $enabled = 1, $sam = $null, $city = $null, $country = $null, $dept = $null) { [ordered]@{ Id = $id; UserPrincipalName = $upn; DisplayName = $name; Mail = $upn; MailNickname = ($upn -split '@')[0]
            OnPremisesSamAccountName = $sam; UserType = 'Member'; AccountEnabled = $enabled; Department = $dept; City = $city; Country = $country; OfficeLocation = $null; UsageLocation = $null } }
        $ctr = @{ n = 0 }
        function Mbx($upn, $type, $name, $created, $cap = $null, $office = $null, $id = $null) {
            $ctr.n++
            [ordered]@{ ExternalDirectoryObjectId = $(if ($id) { $id } else { Rm-Id 'e2' $ctr.n }); UserPrincipalName = $upn; PrimarySmtpAddress = $upn; DisplayName = $name; RecipientTypeDetails = $type
                WhenCreated = $created; AccountDisabled = 1; Office = $office; ResourceCapacity = $cap; Alias = ($upn -split '@')[0]; Name = $name; HiddenFromAddressListsEnabled = $(if ($upn -eq 'room-a2@contoso.com') { 1 } else { 0 }) }
        }
        # a fixed object id per room, so that licences and the account can be matched
        $rid = @{}; $i = 0; foreach ($k in 'a1', 'a2', 'b1', 'b2', 'c1', 'c2', 'd1', 'd2', 'n1', 'old', 'proj') { $i++; $rid[$k] = Rm-Id 'e2' $i }
        function RoomUpn($k) { "room-$k@contoso.com" }
        function MailboxList($two) {
            $l = @((Mbx 'amy@contoso.com' 'UserMailbox' 'Amy Contoso' (Rel -400) $null $null $uid.amy), (Mbx 'ben@contoso.com' 'UserMailbox' 'Ben Contoso' (Rel -400) $null $null $uid.ben), (Mbx 'cat@contoso.com' 'UserMailbox' 'Cat Contoso' (Rel -400) $null $null $uid.cat),
                   (Mbx (RoomUpn 'a1') 'RoomMailbox' 'Alpine' (Rel -300) $null 'HQ 1' $rid.a1), (Mbx (RoomUpn 'a2') 'RoomMailbox' 'Birch' (Rel -300) 8 $null $rid.a2), (Mbx (RoomUpn 'b1') 'RoomMailbox' 'Cedar' (Rel -200) $null $null $rid.b1),
                   (Mbx (RoomUpn 'b2') 'RoomMailbox' 'Dune' (Rel -200) $null $null $rid.b2), (Mbx (RoomUpn 'c1') 'RoomMailbox' 'Elm' (Rel -100) $null $null $rid.c1), (Mbx (RoomUpn 'c2') 'RoomMailbox' 'Fir' (Rel -100) $null $null $rid.c2),
                   (Mbx (RoomUpn 'd1') 'RoomMailbox' 'Gum' (Rel -90) $null $null $rid.d1), (Mbx (RoomUpn 'd2') 'RoomMailbox' 'Holly' (Rel -90) $null $null $rid.d2), (Mbx 'equip-proj@contoso.com' 'EquipmentMailbox' 'Projector' (Rel -50) $null $null $rid.proj))
            if ($two) { $l += (Mbx (RoomUpn 'n1') 'RoomMailbox' 'Ivy' (Rel -5) $null $null $rid.n1) } else { $l += (Mbx (RoomUpn 'old') 'RoomMailbox' 'Old Room' (Rel -500) $null $null $rid.old) }
            if ($Extra) { $l += (Mbx (RoomUpn 'e1') 'RoomMailbox' 'Aspen Hall' (Rel -80) $null $null (Rm-Id 'e2' 21)); $l += (Mbx (RoomUpn 'e2') 'RoomMailbox' 'Aspen Hal' (Rel -80) $null $null (Rm-Id 'e2' 22)); $l += (Mbx (RoomUpn 'e3') 'RoomMailbox' 'Aspen Hall 2' (Rel -80) $null $null (Rm-Id 'e2' 23)) }
            $l
        }
        function CalRow($mailbox, $auto, $allBook, $allReq, $allReqOut, $bookIn, $reqIn, $reqOut, $deleg, $conflicts = 0, $window = 180, $maxDur = 1440, $over = @{}) {
            $r = [ordered]@{ Mailbox = $mailbox; AutomateProcessing = $auto; AllowConflicts = $conflicts; BookingWindowInDays = $window; MaximumDurationInMinutes = $maxDur; AllBookInPolicy = $allBook; AllRequestInPolicy = $allReq
                AllRequestOutOfPolicy = $allReqOut; BookInPolicy = (ConvertTo-Json -InputObject @($bookIn) -Compress); RequestInPolicy = (ConvertTo-Json -InputObject @($reqIn) -Compress)
                RequestOutOfPolicy = (ConvertTo-Json -InputObject @($reqOut) -Compress); ResourceDelegates = (ConvertTo-Json -InputObject @($deleg) -Compress); AllowRecurringMeetings = 1; ScheduleOnlyDuringWorkHours = 0
                EnforceSchedulingHorizon = 1; ForwardRequestsToDelegates = 1; DeleteSubject = 1; AddOrganizerToSubject = 0; RemovePrivateProperty = 1; DeleteComments = 1; DeleteNonCalendarItems = 1
                ConflictPercentageAllowed = 0; MaximumConflictInstances = 0; ProcessExternalMeetingMessages = 0; AddAdditionalResponse = 0; AdditionalResponse = $null }
            foreach ($k in $over.Keys) { $r[$k] = $over[$k] }
            $r
        }
        function CalList($two) {
            $l = @{}
            $l[(RoomUpn 'a1')] = CalRow (RoomUpn 'a1') 'AutoAccept' 1 0 0 @() @() @() @() 0 180 1440 @{ ProcessExternalMeetingMessages = 1; DeleteSubject = 0; EnforceSchedulingHorizon = 0; AddAdditionalResponse = 1; AdditionalResponse = 'Welcome' }
            $l[(RoomUpn 'a2')] = CalRow (RoomUpn 'a2') 'AutoAccept' 0 1 0 @() @() @() $(if ($two) { @('amy@contoso.com', 'Ben Contoso') } else { @('amy@contoso.com') })
            $l[(RoomUpn 'b1')] = CalRow (RoomUpn 'b1') 'AutoAccept' 0 0 0 @() @() @() @()
            $l[(RoomUpn 'b2')] = CalRow (RoomUpn 'b2') 'AutoUpdate' 1 0 0 @() @() @() @() $(if ($two) { 1 } else { 0 }) 730 2880
            $l[(RoomUpn 'c1')] = CalRow (RoomUpn 'c1') 'AutoAccept' 0 1 0 @() @() @() @()
            $l[(RoomUpn 'c2')] = CalRow (RoomUpn 'c2') 'AutoAccept' 0 1 0 @() @() @() @('Dana Gone', 'S-1-5-21-1-2-3-4')
            $l[(RoomUpn 'd1')] = CalRow (RoomUpn 'd1') 'AutoAccept' 0 1 0 @('cat@contoso.com') @() @() @('CONTOSO\cat')
            $l[(RoomUpn 'd2')] = CalRow (RoomUpn 'd2') 'AutoAccept' 0 0 0 @('Cat Contoso') @() @() @() 0 180 1440 @{ ProcessExternalMeetingMessages = 1; DeleteSubject = 0 }
            $l['equip-proj@contoso.com'] = CalRow 'equip-proj@contoso.com' 'AutoAccept' 1 0 0 @() @() @() @()
            if (-not $two) { $l[(RoomUpn 'old')] = CalRow (RoomUpn 'old') 'AutoAccept' 1 0 0 @() @() @() @() }
            $l
        }
        function Pr($upn, $name, $cap, $building, $floorNum, $floorLabel, $city, $country, $video = $null) {
            [ordered]@{ Id = 'p-' + $upn; PlaceId = 'pid-' + $upn; DisplayName = $name; EmailAddress = $upn; Capacity = $cap; Building = $building; FloorNumber = $floorNum; FloorLabel = $floorLabel; BookingType = 'standard'
                Street = $null; City = $city; State = $null; CountryOrRegion = $country; PostalCode = $null; AudioDeviceName = $null; VideoDeviceName = $video; DisplayDeviceName = $null; TeamsEnabledState = 'enabled'; Phone = $null }
        }
        function Lm($list, $listName, $room, $name) { [ordered]@{ RoomListEmail = $list; RoomListName = $listName; RoomEmail = $room; RoomDisplayName = $name; RoomPlaceId = $null } }

        for ($k = 1; $k -le $Loads; $k++) {
            $when = if ($k -eq 1 -and $Loads -ge 2) { $day1 } else { $day2 }
            $two = ($k -ge 2) -or ($Loads -eq 1)
            Land 'exo-mailboxes' @{ Exo_Mailbox = (MailboxList $two) } $when $null
            if ($Minimal) { continue }
            Land 'graph-users' @{ Entra_User = @((User $uid.amy 'amy@contoso.com' 'Amy Contoso' 1 $null $null $null 'Facilities'), (User $uid.ben 'ben@contoso.com' 'Ben Contoso' 0), (User $uid.cat 'cat@contoso.com' 'Cat Contoso' 1 'cat'),
                (User $rid.b1 (RoomUpn 'b1') 'Cedar' 0 $null 'Paris'), (User $rid.a1 (RoomUpn 'a1') 'Alpine' 0 $null 'London' 'GB' 'Facilities'),
                (User $rid.a2 (RoomUpn 'a2') 'Birch' 0), (User $rid.b2 (RoomUpn 'b2') 'Dune' 0)) } $when $null
            $sku = @{ pro = (Rm-Id 'a0' 1); e3 = (Rm-Id 'a0' 2); exo = (Rm-Id 'a0' 3) }
            Land 'graph-licenses' @{ Entra_License = @([ordered]@{ skuId = $sku.pro; skuPartNumber = 'Microsoft_Teams_Rooms_Pro' }, [ordered]@{ skuId = $sku.e3; skuPartNumber = 'ENTERPRISEPACK' }, [ordered]@{ skuId = $sku.exo; skuPartNumber = 'EXCHANGEENTERPRISE' }) } $when $null
            function Ul($room, $skuId, $group = $null) { [ordered]@{ UserId = $rid[$room]; UserPrincipalName = (RoomUpn $room); SkuId = $skuId; AssignedByGroup = $group; State = 'Active'; Error = $null } }
            $ul = @((Ul 'a1' $sku.pro), (Ul 'a2' $sku.pro), (Ul 'b2' $sku.exo))
            if ($two) { $ul += (Ul 'a2' $sku.e3 (Rm-Id 'f0' 1)) } else { $ul += (Ul 'b1' $sku.exo) }
            Land 'graph-user-licenses' @{ Entra_UserLicense = $ul } $when $null
            # Places: rooms and room lists
            $pr = @((Pr (RoomUpn 'a1') 'Alpine' $(if ($two) { 12 } else { 10 }) 'HQ' 1 '1' 'London' 'GB' 'Teams display'), (Pr (RoomUpn 'a2') 'Birch' $null 'HQ' $null $null 'London' 'GB'), (Pr (RoomUpn 'b1') 'Cedar' $null $null $null $null $null $null),
                    (Pr (RoomUpn 'c1') 'Elm' 6 'HQ' 2 '2' 'London' 'GB'), (Pr (RoomUpn 'c2') 'Fir' 4 $null 0 'G' 'London' 'GB'), (Pr (RoomUpn 'd1') 'Gum' 20 'Annex' 3 '3' 'Leeds' 'GB'), (Pr (RoomUpn 'd2') 'Holly' 10 'Annex' 1 '1' 'Leeds' 'GB'))
            if ($two) { $pr += (Pr (RoomUpn 'n1') 'Ivy' 5 'HQ' 1 '1' 'London' 'GB') } else { $pr += (Pr (RoomUpn 'old') 'Old Room' 5 'HQ' 1 '1' 'London' 'GB') }
            if ($Extra) { foreach ($e in 'e1', 'e2', 'e3') { $pr += (Pr (RoomUpn $e) $e 8 'HQ' 4 '4' 'London' 'GB') } }
            $rl = @([ordered]@{ Id = 'l1'; PlaceId = 'l1'; DisplayName = 'HQ Rooms'; EmailAddress = 'hq-rooms@contoso.com'; Phone = $null; Street = $null; City = 'London'; State = $null; CountryOrRegion = 'GB'; PostalCode = $null },
                   [ordered]@{ Id = 'l2'; PlaceId = 'l2'; DisplayName = 'Annex'; EmailAddress = 'annex@contoso.com'; Phone = $null; Street = $null; City = 'Leeds'; State = $null; CountryOrRegion = 'GB'; PostalCode = $null },
                   [ordered]@{ Id = 'l3'; PlaceId = 'l3'; DisplayName = 'Empty list'; EmailAddress = 'empty-list@contoso.com'; Phone = $null; Street = $null; City = $null; State = $null; CountryOrRegion = $null; PostalCode = $null })
            $lm = @((Lm 'hq-rooms@contoso.com' 'HQ Rooms' (RoomUpn 'a1') 'Alpine'), (Lm 'hq-rooms@contoso.com' 'HQ Rooms' (RoomUpn 'a2') 'Birch'), (Lm 'hq-rooms@contoso.com' 'HQ Rooms' (RoomUpn 'c1') 'Elm'), (Lm 'hq-rooms@contoso.com' 'HQ Rooms' (RoomUpn 'd1') 'Gum'),
                    (Lm 'annex@contoso.com' 'Annex' 'ghost@contoso.com' 'Ghost'))
            if ($two) { $lm += (Lm 'annex@contoso.com' 'Annex' (RoomUpn 'd2') 'Holly') } else { $lm += (Lm 'hq-rooms@contoso.com' 'HQ Rooms' (RoomUpn 'd2') 'Holly') }
            Land 'graph-places' @{ Place_Room = $pr; Place_RoomList = $rl; Place_RoomListMember = $lm } $when $null
            # calendar processing (visit: every room and the equipment mailbox; n1 is queued, not read)
            $cp = CalList $two; $items = [ordered]@{}
            foreach ($key in $cp.Keys) { $items[$key] = @{ Table = 'Exo_CalendarProcessing'; VisitTable = 'Exo_CalendarProcessingVisit'; Rows = @($cp[$key]); Visit = [ordered]@{ Mailbox = $key; State = 'Active' } } }
            Land 'exo-calendar-processing' @{} $when $items
            # Full Access of the room mailboxes
            $pm = @{ (RoomUpn 'a1') = @([ordered]@{ Mailbox = (RoomUpn 'a1'); User = 'amy@contoso.com'; AccessRights = '["FullAccess"]'; IsInherited = 0; Deny = 0; InheritanceType = 'None' },
                                         [ordered]@{ Mailbox = (RoomUpn 'a1'); User = 'NT AUTHORITY\SELF'; AccessRights = '["FullAccess"]'; IsInherited = 0; Deny = 0; InheritanceType = 'None' }) }
            $pm[(RoomUpn 'a2')] = @(); $pm[(RoomUpn 'c1')] = @()
            $items = [ordered]@{}
            foreach ($key in $pm.Keys) { $items[$key] = @{ Table = 'Exo_MailboxPermission'; VisitTable = 'Exo_MailboxPermissionVisit'; Rows = $pm[$key]; Visit = [ordered]@{ Mailbox = $key; State = 'Active'; PermissionCount = @($pm[$key]).Count } } }
            Land 'exo-mailbox-permissions' @{} $when $items
            # calendar folder permissions (visit; the Calendar folder only): a1 Default Reviewer and amy Editor (a delegate), a2 Default AvailabilityOnly, c1 Default LimitedDetails and cat Editor
            function Fp($room, $user, $type, $rights) { [ordered]@{ Mailbox = $room; FolderId = 'f-' + $room; FolderPath = '/Calendar'; FolderType = 'Calendar'; User = $user; UserType = $type; UserSmtpAddress = $null; AccessRights = (ConvertTo-Json -InputObject @($rights) -Compress); SharingPermissionFlags = $null } }
            $fp = @{ (RoomUpn 'a1') = @((Fp (RoomUpn 'a1') 'Default' 'Default' 'Reviewer'), (Fp (RoomUpn 'a1') 'Amy Contoso' 'Internal' 'Editor'))
                     (RoomUpn 'a2') = @((Fp (RoomUpn 'a2') 'Default' 'Default' 'AvailabilityOnly'))
                     (RoomUpn 'c1') = @((Fp (RoomUpn 'c1') 'Default' 'Default' 'LimitedDetails'), (Fp (RoomUpn 'c1') 'Cat Contoso' 'Internal' 'Editor')) }
            $items = [ordered]@{}
            foreach ($key in $fp.Keys) { $items[$key] = @{ Table = 'Exo_FolderPermission'; VisitTable = 'Exo_FolderPermissionVisit'; Rows = $fp[$key]; Visit = [ordered]@{ Mailbox = $key; State = 'Active'; FolderCount = 1; PermissionCount = @($fp[$key]).Count; FoldersSkipped = 0 } } }
            Land 'exo-mailbox-folder-permissions' @{} $when $items
            # Send As (a sweep over the tenant): amy sends as Alpine; the mailbox itself (SELF) is routine
            Land 'exo-recipient-permissions' @{ Exo_RecipientPermission = @([ordered]@{ Identity = 'Alpine'; Trustee = 'amy@contoso.com'; AccessControlType = 'Allow'; AccessRights = '["SendAs"]'; IsInherited = 0; InheritanceType = 'None' },
                [ordered]@{ Identity = 'Alpine'; Trustee = 'NT AUTHORITY\SELF'; AccessControlType = 'Allow'; AccessRights = '["SendAs"]'; IsInherited = 0; InheritanceType = 'None' }) } $when $null
            # free/busy: 14 complete days ending yesterday, one row per room holding the whole string (the collector's window), one batch (a visit item) with the rooms that were read
            $slots = 48
            function View([int[]]$busy, [int[]]$tent = @()) { $c = [char[]]('0' * $slots); foreach ($b in $busy) { $c[$b] = '2' }; foreach ($t in $tent) { $c[$t] = '1' }; -join $c }
            $views = @{ (RoomUpn 'a1') = (View (16..31)); (RoomUpn 'a2') = (View @(20) @(22)); (RoomUpn 'b1') = (View @()); (RoomUpn 'c1') = (View (20..25)); (RoomUpn 'd1') = (View (2..5)) }
            $zone = @{ (RoomUpn 'a1') = 'W. Europe Standard Time' }
            $lastDay = $when.Date.AddDays(-1); $first = $lastDay.AddDays(-($script:RmFx.Days - 1))
            $dayRows = [System.Collections.Generic.List[object]]::new(); $visit = [System.Collections.Generic.List[object]]::new()
            foreach ($room in $views.Keys) {
                $own = ($room -ne (RoomUpn 'c1'))          # c1 states no working week: the default week applies to it
                $dayRows.Add([ordered]@{ RoomEmail = $room; FirstDay = $first.ToString('yyyy-MM-dd'); DayCount = $script:RmFx.Days; IntervalMinutes = 30; AvailabilityView = ($views[$room] * $script:RmFx.Days)
                    WorkDays = $(if ($own) { 'monday,tuesday,wednesday,thursday,friday' } else { $null }); WorkStart = $(if ($own) { '08:00:00.0000000' } else { $null }); WorkEnd = $(if ($own) { '18:00:00.0000000' } else { $null }); WorkTimeZone = $zone[$room] })
                $visit.Add([ordered]@{ RoomEmail = $room; State = 'Active'; Days = $script:RmFx.Days; ErrorCode = $null; ErrorMessage = $null })
            }
            $visit.Add([ordered]@{ RoomEmail = (RoomUpn 'd2'); State = 'Error'; Days = 0; ErrorCode = 'ErrorMailRecipientNotFound'; ErrorMessage = 'invented' })
            $batch = ($views.Keys | Sort-Object) -join ','
            $items = [ordered]@{}; $items[$batch] = @{ Table = 'Place_RoomSchedule'; VisitTable = 'Place_RoomScheduleVisit'; Rows = @($dayRows); Visit = @($visit) }
            # one batch, several visit rows: written by hand (Land writes one visit row per item)
            $id = Start-MggLoad -Store $s -Feed 'graph-room-schedule' -NowUtc $when
            $null = Sync-MggVisitItems -Store $s -Feed 'graph-room-schedule' -Keys ([string[]]@($batch)) -NowUtc $when
            $null = Use-MggTransaction -Store $s -Script {
                $null = Write-MggRows -Store $s -Table 'Place_RoomSchedule' -Rows (Rows $dayRows) -LoadId $id -ItemKey $batch -NowUtc $when
                $null = Write-MggRows -Store $s -Table 'Place_RoomScheduleVisit' -Rows (Rows $visit) -LoadId $id -ItemKey $batch -NowUtc $when
                $null = Set-MggVisitItem -Store $s -Feed 'graph-room-schedule' -ItemKey $batch -Outcome Done -LoadId $id -NowUtc $when
            }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $when.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed 'graph-room-schedule'
        }
        foreach ($f in $feeds.Keys) { if (-not ($Minimal -and $f -ne 'exo-mailboxes')) { $null = Sync-MggIndexes -Store $s -Feed $f -Analyze } }
    }
    finally { Close-MggStore -Store $s }
}
