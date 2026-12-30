# DemoMailboxes.ps1 - the Exchange and rooms area of the demo store (tools\New-MggDemoStore.ps1): every exo-* feed, the mailbox usage report, Places, room free/busy.
# Packs it feeds: mailboxes, rooms. Built from the shared world ($ctx.Mailboxes, $ctx.Rooms, $ctx.Users); invented, seeded, contoso only.
# Entra_User / Entra_UserLicense / Entra_License are landed by DemoIdentity.ps1 (the mailbox and room pages read them for owners, departments, room licences).
Set-StrictMode -Off

function Add-MggDemoMailboxes($ctx) {
    $now = $ctx.Now; $GiB = 1073741824L
    $cnt = @{ total = 0; sid = 1000 }
    function J($a) { ConvertTo-Json -InputObject @($a) -Compress }
    function Norm { $u1 = [math]::Max(1e-9, $ctx.Rng.NextDouble()); $u2 = $ctx.Rng.NextDouble(); [math]::Sqrt(-2 * [math]::Log($u1)) * [math]::Cos(2 * [math]::PI * $u2) }
    function Day([datetime]$d) { $d.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    function Strip($list, $ago) { @($list | Where-Object { $_.Since -le $ago } | ForEach-Object { $r = [ordered]@{}; foreach ($c in $_.Keys) { if ($c -ne 'Since') { $r[$c] = $_[$c] } }; $r }) }
    function Sid { $cnt.sid++; 'S-1-5-21-3623811015-3361044348-30300820-' + $cnt.sid }
    $quotaUserTxt = '100 GB (107,374,182,400 bytes)'; $quotaSharedTxt = '50 GB (53,687,091,200 bytes)'; $quotaUser = 107374182400L; $quotaShared = 53687091200L
    $sweepDates = @(5, 4, 3, 2, 1, 0) | ForEach-Object { $now.AddDays(-7 * $_).AddMinutes(-30) }
    $visitNew = $now.AddMinutes(-25); $visitOld = $now.AddDays(-7).AddMinutes(-25)

    # ------------------------------------------------------------ per-mailbox state (decided once)
    $mbx = @($ctx.Mailboxes | ForEach-Object { $_ })
    $rooms = @($ctx.Rooms); $roomByEmail = @{}; foreach ($r in $rooms) { $roomByEmail[$r.Email] = $r }
    $newRooms = @($rooms | Where-Object { -not $_.Equipment } | Select-Object -Last 2 | ForEach-Object { $_.Email })      # appear in the newest load only
    # one possible duplicate (rule DUP-CANDIDATE): the second room of the first building and floor with two rooms named by a word of five letters or more gets the name of the first with an s added (Alder 1, Alders 1). No draw from the seeded stream.
    $dupMap = @{}
    foreach ($g in @($rooms | Where-Object { -not $_.Equipment } | Group-Object -Property { "$($_.Building)|$($_.Floor)" })) {
        $cand = @($g.Group | Where-Object { $_.Display -match '^[A-Za-z]{5,}\s*\d*$' })
        if ($cand.Count -ge 2) { $dupMap[$cand[1].Email] = ($cand[0].Display -replace '^([A-Za-z]+)(\s*\d*)$', '$1s$2'); break }
    }
    $goneUsers = @{}; foreach ($m in ($mbx | Where-Object { $_.Type -eq 'UserMailbox' } | Select-Object -First 6)) { $goneUsers[$m.Smtp] = 1 }   # leave in the newest load
    $oldRoom = [ordered]@{ Index = 9001; Type = 'RoomMailbox'; Smtp = 'room-oldannex1@contoso.com'; Alias = 'room-oldannex1'; Display = 'Old Annex 1'; UserId = (Demo-Guid 'roomuser' 9001); Upn = 'room-oldannex1@contoso.com'; Created = $now.AddDays(-700); Disabled = 1 }
    $st = @{}; $near = 0
    foreach ($m in $mbx) {
        $s = @{}
        switch ($m.Type) {
            'UserMailbox' {
                $gb = [math]::Min(88, [math]::Exp(0.7 + 0.9 * (Norm)))
                if ($near -lt 14 -and (Demo-Chance $ctx 0.012)) { $gb = 91 + 8 * $ctx.Rng.NextDouble(); $near++ }
                $s.Bytes = [long]($gb * $GiB); $s.Quota = $quotaUser; $s.QuotaTxt = $quotaUserTxt
                $r = $ctx.Rng.NextDouble(); $s.Act = if ($r -lt 0.70) { Demo-Int $ctx 0 14 } elseif ($r -lt 0.90) { Demo-Int $ctx 15 80 } elseif ($r -lt 0.985) { Demo-Int $ctx 95 420 } else { $null }
                $s.Archive = (Demo-Chance $ctx 0.35)
            }
            'SharedMailbox' {
                $gb = [math]::Min(44, [math]::Exp(-0.5 + 1.2 * (Norm)))
                if ($near -lt 22 -and (Demo-Chance $ctx 0.07)) { $gb = 46 + 3.5 * $ctx.Rng.NextDouble(); $near++ }
                $s.Bytes = [long]($gb * $GiB); $s.Quota = $quotaShared; $s.QuotaTxt = $quotaSharedTxt
                $r = $ctx.Rng.NextDouble(); $s.Act = if ($r -lt 0.5) { Demo-Int $ctx 0 20 } elseif ($r -lt 0.65) { Demo-Int $ctx 21 85 } elseif ($r -lt 0.95) { Demo-Int $ctx 100 600 } else { $null }
                $s.Archive = (Demo-Chance $ctx 0.05)
            }
            default {
                $eq = ($m.Type -eq 'EquipmentMailbox')
                $s.Bytes = [long](Demo-Int $ctx 2000000 90000000); $s.Quota = $(if ($eq) { 0 } else { $quotaShared }); $s.QuotaTxt = $(if ($eq) { 'Unlimited' } else { $quotaSharedTxt }); $s.Act = Demo-Int $ctx 0 30; $s.Archive = $false
            }
        }
        $s.Items = [long][math]::Max(10, $s.Bytes / 70000); $s.Lit = ($m.Type -eq 'UserMailbox' -and (Demo-Chance $ctx 0.04))
        $s.Fwd = if ($m.Type -eq 'UserMailbox' -and (Demo-Chance $ctx 0.012)) { 'smtp:' + $m.Alias + '@fabrikam.com' } else { $null }
        $st[$m.Smtp] = $s
    }
    $st[$oldRoom.Smtp] = @{ Bytes = 5000000L; Quota = $quotaShared; QuotaTxt = $quotaSharedTxt; Act = 40; Items = 100L; Archive = $false; Lit = $false; Fwd = $null }
    # the disabled shared-mailbox accounts that DemoIdentity.ps1 made hold a licence: what Exchange says about each (see the plans there). No random draws.
    foreach ($ls in @($ctx.LicShared)) {
        $s = $st[$ls.Smtp]; if (-not $s) { continue }
        switch ($ls.Plan) {
            'small' { $s.Bytes = [long](6.5 * $GiB); $s.Archive = $false; $s.Lit = $false }
            'archive' { $s.Bytes = [long](3.5 * $GiB); $s.Archive = $false; $s.Lit = $false }
            'policy' { $s.Bytes = [long](2 * $GiB); $s.Archive = $false; $s.Lit = $false }
            'big' { $s.Bytes = [long](53 * $GiB); $s.Archive = $false; $s.Lit = $false }
            'arch' { $s.Bytes = [long](4 * $GiB); $s.Archive = $true; $s.Lit = $false }
            'hold' { $s.Bytes = [long](3 * $GiB); $s.Archive = $false; $s.Lit = $true }
            'nosize' { $s.Bytes = [long](1 * $GiB); $s.Archive = $false; $s.Lit = $false; $s.NoSize = $true }
        }
        $s.Fwd = $null
    }
    $sobMap = @{}
    foreach ($m in ($mbx | Where-Object { $_.Type -eq 'SharedMailbox' })) {
        if (Demo-Chance $ctx 0.3) { $n = Demo-Int $ctx 1 3; $l = @(); for ($i = 0; $i -lt $n; $i++) { $u = $ctx.Members[$ctx.Rng.Next(0, $ctx.Members.Count)]; $l += $(if (Demo-Chance $ctx 0.5) { $u.Display } else { "CN=$($u.Display),OU=Users,DC=contoso,DC=com" }) }; $sobMap[$m.Smtp] = (J $l) }
    }
    function MailboxesAt([datetime]$when, [bool]$isNewest) {
        $l = @($mbx | Where-Object { $_.Created -le $when })
        if ($isNewest) { @($l | Where-Object { -not $goneUsers.ContainsKey($_.Smtp) }) } else { @($l | Where-Object { $_.Smtp -notin $newRooms }) + @($oldRoom) }
    }
    function ActAt($s, [datetime]$when) { if ($null -eq $s.Act) { return $null }; $s.Act + [int](($now - $when).TotalDays) }

    # ------------------------------------------------------------ exo-mailboxes (sweep, six weekly loads)
    $cnt.total += Demo-LandSweep $ctx -Feed 'exo-mailboxes' -Dates $sweepDates -Build {
        param($when, $isNewest)
        $rows = foreach ($m in (MailboxesAt $when $isNewest)) {
            $s = $st[$m.Smtp]; $rm = $roomByEmail[$m.Smtp]
            [ordered]@{ ExternalDirectoryObjectId = $m.UserId; UserPrincipalName = $m.Upn; PrimarySmtpAddress = $m.Smtp; DisplayName = $(if ($dupMap[$m.Smtp]) { $dupMap[$m.Smtp] } else { $m.Display }); RecipientTypeDetails = $m.Type
                WhenCreated = (Demo-Iso $m.Created); AccountDisabled = $m.Disabled; ArchiveStatus = $(if ($s.Archive) { 'Active' } else { 'None' }); LitigationHoldEnabled = [int]$s.Lit
                ForwardingSmtpAddress = $s.Fwd; Alias = $m.Alias; Name = $m.Display; ProhibitSendQuota = $s.QuotaTxt; GrantSendOnBehalfTo = $(if ($sobMap[$m.Smtp]) { $sobMap[$m.Smtp] } else { '[]' })
                CustomAttribute1 = $(if ($m.Type -eq 'UserMailbox') { @('Standard', 'Standard', 'Executive', 'Standard', 'Frontline')[$m.Display.Length % 5] } else { $null }); CustomAttribute2 = 'MB' + $m.UserId.Substring(0, 8); CustomAttribute3 = 'Contoso'
                HiddenFromAddressListsEnabled = $(if ($rm -and $rm.Index % 23 -eq 5) { 1 } else { 0 })      # rooms hidden from the address list (deterministic: no draw from the seeded stream)
                Office = $(if ($rm) { "$($rm.Building) $($rm.Floor)" } else { $null }); ResourceCapacity = $(if ($rm -and -not $rm.Equipment -and ($rm.Index % 17 -ne 0)) { $rm.Capacity } else { $null }) }
        }
        @{ Exo_Mailbox = @($rows) }
    }

    # ------------------------------------------------------------ graph-report-mailbox-usage (sweep)
    $cnt.total += Demo-LandSweep $ctx -Feed 'graph-report-mailbox-usage' -Dates $sweepDates -Build {
        param($when, $isNewest)
        $weeks = [math]::Round(($now - $when).TotalDays / 7)
        $rows = foreach ($m in (MailboxesAt $when $isNewest)) {
            $s = $st[$m.Smtp]; $act = ActAt $s $when
            if ($s.NoSize) { continue }                                      # no usage report row: part of the 'not checked' demo
            $bytes = [long]($s.Bytes * (1 - 0.015 * $weeks))
            [ordered]@{ Report_Refresh_Date = (Day $when.AddDays(-2)); User_Principal_Name = $m.Upn; Display_Name = $m.Display; Is_Deleted = 'False'; Created_Date = (Day $m.Created)
                Last_Activity_Date = $(if ($null -ne $act) { Day $when.AddDays(-$act - 2) } else { '' }); Item_Count = [string]$s.Items; Storage_Used__Byte_ = [string]$bytes
                Prohibit_Send_Quota__Byte_ = $(if ($s.Quota) { [string]$s.Quota } else { '' }); Has_Archive = $(if ($s.Archive) { 'True' } else { 'False' }) }
        }
        @{ Report_MailboxUsageDetail = @($rows) }
    }

    # ------------------------------------------------------------ people used as trustees
    $disabledMembers = @($ctx.Members | Where-Object { -not $_.Enabled })
    function PickTrustee {
        $u = $ctx.Members[$ctx.Rng.Next(0, $ctx.Members.Count)]
        $r = $ctx.Rng.NextDouble()
        if ($r -lt 0.85) { $u.Upn } elseif ($r -lt 0.94) { $u.Display } else { 'CONTOSO\' + $u.Alias }
    }
    function Perm($mb, $user, $rights, $since, $inh = 0, $deny = 0) { [ordered]@{ Mailbox = $mb; User = $user; AccessRights = $rights; IsInherited = $inh; Deny = $deny; InheritanceType = 'None'; Since = $since } }
    function Sa($id, $trustee, $since, $type = 'Allow') { [ordered]@{ Identity = $id; Trustee = $trustee; AccessControlType = $type; AccessRights = '["SendAs"]'; IsInherited = 0; InheritanceType = 'None'; Since = $since } }

    # ------------------------------------------------------------ exo-recipient-permissions (sweep): Send As
    $send = [System.Collections.Generic.List[object]]::new()
    foreach ($m in $mbx) {
        if ($m.Type -eq 'UserMailbox') {
            $send.Add((Sa $m.Smtp 'NT AUTHORITY\SELF' -999))
            if (Demo-Chance $ctx 0.012) { $send.Add((Sa $m.Smtp (PickTrustee) (-(Demo-Int $ctx 0 60)) 'Deny')) }
        }
        elseif ($m.Type -in 'RoomMailbox', 'EquipmentMailbox') {
            if ($m.Index % 6 -eq 1) { $send.Add((Sa $m.Smtp $ctx.Members[$m.Index % $ctx.Members.Count].Upn -30)) }      # a room somebody may send as (deterministic, no draw from the stream)
        }
        elseif ($m.Type -eq 'SharedMailbox') {
            $n = Demo-Int $ctx 0 5
            for ($i = 0; $i -lt $n; $i++) { $send.Add((Sa $(if (Demo-Chance $ctx 0.08) { $m.Display } else { $m.Smtp }) (PickTrustee) (-(Demo-Int $ctx 0 120)))) }
            if (Demo-Chance $ctx 0.07) { $g = $ctx.Guests[$ctx.Rng.Next(0, $ctx.Guests.Count)]; $send.Add((Sa $m.Smtp $g.Mail (-(Demo-Int $ctx 0 50)))) }
            if (Demo-Chance $ctx 0.05) { $send.Add((Sa $m.Smtp ('contractor' + $m.Index + '@litware.example') (-(Demo-Int $ctx 0 50)))) }
            if (Demo-Chance $ctx 0.06) { $send.Add((Sa $m.Smtp (Sid) -999)) }
        }
    }
    $cnt.total += Demo-LandSweep $ctx -Feed 'exo-recipient-permissions' -Dates $sweepDates -Build {
        param($when, $isNewest)
        @{ Exo_RecipientPermission = (Strip $send (-[int](($now - $when).TotalDays))) }
    }

    # ------------------------------------------------------------ visit helper: every key registered, a share of them read
    function Land-Visit([string]$Feed, [datetime]$When, [string[]]$Keys, [scriptblock]$Item) {
        $s = $ctx.Store; $c = @{ rows = 0; fail = 0 }
        $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $When
        $null = Sync-MggVisitItems -Store $s -Feed $Feed -Keys $Keys -NowUtc $When
        $null = Use-MggTransaction -Store $s -Script {
            foreach ($k in $Keys) {
                $it = & $Item $k
                if ($null -eq $it) { continue }
                if ($it.Fail) { if ($c.fail -lt 4) { $c.fail++; $null = Set-MggVisitItem -Store $s -Feed $Feed -ItemKey $k -Outcome Fail -LoadId $id -Error 'the mailbox was not found' -NowUtc $When }; continue }
                if (@($it.Rows).Count -gt 0) { $c.rows += (Demo-WriteTable $ctx $it.Table $it.Rows $id $When $k) }
                $null = Write-MggRows -Store $s -Table $it.VisitTable -Rows (Demo-Rows @($it.Visit)) -LoadId $id -ItemKey $k -NowUtc $When; $c.rows++
                $null = Set-MggVisitItem -Store $s -Feed $Feed -ItemKey $k -Outcome Done -LoadId $id -NowUtc $When
            }
        }
        Complete-MggLoad -Store $s -LoadId $id -Status Complete -Rows $c.rows -NowUtc $When.AddMinutes(5)
        $null = Update-MggCurrentView -Store $s -Feed $Feed
        $null = Sync-MggIndexes -Store $s -Feed $Feed -Analyze
        $c.rows
    }
    $newest = @(MailboxesAt $now $true)
    $allUpn = [string[]]@($newest | ForEach-Object { $_.Upn })
    $byUpn = @{}; foreach ($m in $newest) { $byUpn[$m.Upn] = $m }

    # ------------------------------------------------------------ exo-mailbox-statistics (visit)
    $cnt.total += Land-Visit 'exo-mailbox-statistics' $visitNew $allUpn {
        param($k)
        $m = $byUpn[$k]; $s = $st[$m.Smtp]
        if (Demo-Chance $ctx 0.03) { return $null }
        if ($s.NoSize) { return $null }                                        # no statistics row: part of the 'not checked' demo
        $last = if ($null -ne $s.Act) { Demo-Iso $now.AddDays(-$s.Act) } else { $null }
        $rows = @([ordered]@{ Mailbox = $k; Archive = 0; DisplayName = $m.Display; MailboxGuid = $m.UserId; ItemCount = $s.Items; TotalItemSize = "x ($($s.Bytes) bytes)"; TotalItemSizeBytes = $s.Bytes; DeletedItemCount = [long]($s.Items / 20)
            TotalDeletedItemSize = $null; TotalDeletedItemSizeBytes = [long]($s.Bytes / 25); LastLogonTime = $last; LastUserActionTime = $last; LastInteractionTime = $last; IsArchiveMailbox = 0 })
        if ($s.Archive) { $ab = [long]($s.Bytes * 0.4); $rows += [ordered]@{ Mailbox = $k; Archive = 1; DisplayName = $m.Display; MailboxGuid = $m.UserId; ItemCount = [long]($s.Items * 0.5); TotalItemSize = "x ($ab bytes)"; TotalItemSizeBytes = $ab; DeletedItemCount = 0; LastLogonTime = $last; IsArchiveMailbox = 1 } }
        @{ Table = 'Exo_MailboxStatistics'; VisitTable = 'Exo_MailboxStatisticsVisit'; Rows = $rows; Visit = [ordered]@{ Mailbox = $k; State = 'Active'; HasArchive = [int]$s.Archive } }
    }

    # ------------------------------------------------------------ exo-mailbox-permissions (visit, two loads): Full Access of shared, room and equipment mailboxes
    $permMap = @{}
    foreach ($m in ($newest | Where-Object { $_.Type -ne 'UserMailbox' })) {
        $l = [System.Collections.Generic.List[object]]::new(); $k = $m.Upn
        if ($m.Type -eq 'SharedMailbox') {
            $shape = $ctx.Rng.NextDouble()
            $n = if ($shape -lt 0.10) { 0 } elseif ($shape -lt 0.14) { Demo-Int $ctx 26 40 } else { Demo-Int $ctx 1 7 }       # none (no delegate), very many, ordinary
            for ($i = 0; $i -lt $n; $i++) { $l.Add((Perm $k (PickTrustee) '["FullAccess"]' (-(Demo-Int $ctx 0 100)))) }
            if ($n -gt 0 -and (Demo-Chance $ctx 0.06)) { $l.Add((Perm $k (PickTrustee) '["FullAccess"]' -20 0 1)) }
            if ($n -gt 0 -and (Demo-Chance $ctx 0.06)) { $g = $ctx.Guests[$ctx.Rng.Next(0, $ctx.Guests.Count)]; $l.Add((Perm $k $g.Upn '["FullAccess"]' (-(Demo-Int $ctx 0 60)))) }
            if ($n -gt 0 -and (Demo-Chance $ctx 0.07)) { $l.Add((Perm $k (Sid) '["FullAccess"]' -999)) }
            if ($n -gt 0 -and $disabledMembers.Count -gt 0 -and (Demo-Chance $ctx 0.08)) { $l.Add((Perm $k $disabledMembers[$ctx.Rng.Next(0, $disabledMembers.Count)].Upn '["FullAccess"]' (-(Demo-Int $ctx 0 90)))) }
            $l.Add((Perm $k 'CONTOSO\Organization Management' '["FullAccess"]' -999 1 0))
        }
        elseif (Demo-Chance $ctx 0.25) { $l.Add((Perm $k (PickTrustee) '["FullAccess"]' (-(Demo-Int $ctx 0 100)))) }
        if (Demo-Chance $ctx 0.8) { $l.Add((Perm $k 'NT AUTHORITY\SELF' '["FullAccess","ReadPermission"]' -999)) }
        $permMap[$k] = $l
    }
    $permKeys = [string[]]@($permMap.Keys)
    foreach ($w in @(@($visitOld, -7), @($visitNew, 0))) {
        $ago = $w[1]
        $cnt.total += Land-Visit 'exo-mailbox-permissions' $w[0] $permKeys {
            param($k)
            $rows = Strip $permMap[$k] $ago
            @{ Table = 'Exo_MailboxPermission'; VisitTable = 'Exo_MailboxPermissionVisit'; Rows = $rows; Visit = [ordered]@{ Mailbox = $k; State = 'Active'; PermissionCount = $rows.Count } }
        }
    }

    # ------------------------------------------------------------ exo-mailbox-folder-permissions (visit, two loads)
    $folderMap = @{}
    function Fr($mb, $folder, $path, $user, $rights, $type, $smtp, $since) { [ordered]@{ Mailbox = $mb; FolderId = "$mb|$folder"; FolderPath = $path; FolderType = $folder; User = $user; UserType = $type; UserSmtpAddress = $smtp; AccessRights = $rights; SharingPermissionFlags = $null; Since = $since } }
    foreach ($m in $newest) {
        $k = $m.Upn; $l = [System.Collections.Generic.List[object]]::new()
        $def = Demo-Weighted $ctx @(@('["AvailabilityOnly"]', 72), @('["LimitedDetails"]', 10), @('["None"]', 17), @('["Reviewer"]', 1))
        $l.Add((Fr $k 'Calendar' '/Calendar' 'Default' $def 'Default' $null -999))
        $anon = if (Demo-Chance $ctx 0.012) { Demo-Pick $ctx @('["AvailabilityOnly"]', '["Reviewer"]') } else { '["None"]' }
        $l.Add((Fr $k 'Calendar' '/Calendar' 'Anonymous' $anon 'Anonymous' $null (-(Demo-Int $ctx 0 60))))
        $l.Add((Fr $k 'Inbox' '/Inbox' 'Default' $(if (Demo-Chance $ctx 0.006) { '["Reviewer"]' } else { '["None"]' }) 'Default' $null -999))
        if ($m.Type -in 'RoomMailbox', 'EquipmentMailbox' -and $m.Index % 3 -eq 0) { $u = $ctx.Members[$m.Index % $ctx.Members.Count]; $l.Add((Fr $k 'Calendar' '/Calendar' $u.Display '["Editor"]' 'Internal' $u.Mail -30)) }      # a calendar delegate: the designed way (deterministic)
        if ($m.Type -eq 'UserMailbox') {
            $l.Add((Fr $k 'Calendar' '/Calendar' $m.Display '["Owner"]' 'Internal' $m.Smtp -999))
            if (Demo-Chance $ctx 0.16) { $u = $ctx.Members[$ctx.Rng.Next(0, $ctx.Members.Count)]; $l.Add((Fr $k 'Calendar' '/Calendar' $u.Display (Demo-Pick $ctx @('["Editor"]', '["Reviewer"]', '["Author"]')) 'Internal' $u.Mail (-(Demo-Int $ctx 0 100)))) }
            if (Demo-Chance $ctx 0.02) { $g = $ctx.Guests[$ctx.Rng.Next(0, $ctx.Guests.Count)]; $l.Add((Fr $k 'Calendar' '/Calendar' $g.Display '["Reviewer"]' 'External' $g.Mail (-(Demo-Int $ctx 0 60)))) }
        }
        $folderMap[$k] = $l
    }
    foreach ($w in @(@($visitOld, -7), @($visitNew, 0))) {
        $ago = $w[1]
        $cnt.total += Land-Visit 'exo-mailbox-folder-permissions' $w[0] $allUpn {
            param($k)
            if (Demo-Chance $ctx 0.04) { return $null }
            $rows = Strip $folderMap[$k] $ago
            @{ Table = 'Exo_FolderPermission'; VisitTable = 'Exo_FolderPermissionVisit'; Rows = $rows; Visit = [ordered]@{ Mailbox = $k; State = 'Active'; FolderCount = 2; PermissionCount = $rows.Count; FoldersSkipped = 0 } }
        }
    }

    # ------------------------------------------------------------ rooms: exo-calendar-processing (visit, two loads)
    $resMb = @($newest | Where-Object { $_.Type -in 'RoomMailbox', 'EquipmentMailbox' })
    $calMap = @{}
    foreach ($m in $resMb) {
        $kind = Demo-Weighted $ctx @(@('open', 50), @('approval', 22), @('nobody', 5), @('listed', 10), @('update', 4), @('noapprover', 4), @('badapprover', 5))
        $auto = 'AutoAccept'; $allBook = 0; $allReq = 0; $bookIn = @(); $deleg = @(); $conf = 0; $win = 180; $maxd = 1440
        $approver = $ctx.Members[$ctx.Rng.Next(0, $ctx.Members.Count)]
        switch ($kind) {
            'open' { $allBook = 1 }
            'approval' { $allReq = 1; $deleg = @($approver.Upn) }
            'listed' { $bookIn = @($ctx.Members[$ctx.Rng.Next(0, $ctx.Members.Count)].Upn, $ctx.Members[$ctx.Rng.Next(0, $ctx.Members.Count)].Display); $allReq = 1; $deleg = @($approver.Upn) }
            'update' { $auto = 'AutoUpdate'; $allBook = 1 }
            'noapprover' { $allReq = 1 }
            'badapprover' { $allReq = 1; $deleg = @('Dana Gone', ('S-1-5-21-3623811015-3361044348-30300820-' + (2000 + $m.Index))); if ($disabledMembers.Count) { $deleg += $disabledMembers[$m.Index % $disabledMembers.Count].Upn } }
        }
        if (Demo-Chance $ctx 0.08) { $conf = 1 }
        if (Demo-Chance $ctx 0.07) { $win = 730; $maxd = 2880 }
        $calMap[$m.Upn] = @{ Auto = $auto; AllBook = $allBook; AllReq = $allReq; BookIn = $bookIn; Deleg = $deleg; Conf = $conf; Win = $win; Max = $maxd; Ix = $m.Index }
    }
    foreach ($w in @(@($visitOld, $true), @($visitNew, $false))) {
        $isOld = $w[1]
        $cnt.total += Land-Visit 'exo-calendar-processing' $w[0] ([string[]]@($resMb | ForEach-Object { $_.Upn })) {
            param($k)
            $c = $calMap[$k]; $ix = $c.Ix
            $row = [ordered]@{ Mailbox = $k; AutomateProcessing = $c.Auto; AllowConflicts = $(if ($isOld) { 0 } else { $c.Conf }); BookingWindowInDays = $c.Win; MaximumDurationInMinutes = $c.Max; AllBookInPolicy = $c.AllBook; AllRequestInPolicy = $c.AllReq; AllRequestOutOfPolicy = 0
                BookInPolicy = (J $c.BookIn); RequestInPolicy = '[]'; RequestOutOfPolicy = '[]'; ResourceDelegates = (J $c.Deleg); AllowRecurringMeetings = 1; ScheduleOnlyDuringWorkHours = 0
                EnforceSchedulingHorizon = $(if ($ix % 11 -eq 0) { 0 } else { 1 }); ForwardRequestsToDelegates = 1; DeleteSubject = $(if ($ix % 4 -eq 1) { 0 } else { 1 }); AddOrganizerToSubject = 0; RemovePrivateProperty = 1; DeleteComments = 1
                DeleteNonCalendarItems = 1; ConflictPercentageAllowed = 0; MaximumConflictInstances = 0; ProcessExternalMeetingMessages = $(if ($ix % 9 -eq 0) { 1 } else { 0 }); AddAdditionalResponse = 0; AdditionalResponse = $null }      # the policy fields from the room's index: no draw from the seeded stream
            @{ Table = 'Exo_CalendarProcessing'; VisitTable = 'Exo_CalendarProcessingVisit'; Rows = @($row); Visit = [ordered]@{ Mailbox = $k; State = 'Active' } }
        }
    }

    # ------------------------------------------------------------ graph-places (sweep, four loads): rooms, room lists, who is in which list
    $roomsOnly = @($rooms | Where-Object { -not $_.Equipment })
    $noPlace = @{}; $noCap = @{}; $noBld = @{}; $noFloor = @{}
    foreach ($r in $roomsOnly) { if (Demo-Chance $ctx 0.05) { $noPlace[$r.Email] = 1 } elseif (Demo-Chance $ctx 0.07) { $noCap[$r.Email] = 1 } elseif (Demo-Chance $ctx 0.06) { $noBld[$r.Email] = 1 } elseif (Demo-Chance $ctx 0.08) { $noFloor[$r.Email] = 1 } }
    $notListed = @{}; foreach ($r in $roomsOnly) { if (Demo-Chance $ctx 0.08) { $notListed[$r.Email] = 1 } }
    $buildings = @($roomsOnly | Group-Object Building)
    $cnt.total += Demo-LandSweep $ctx -Feed 'graph-places' -Dates @($sweepDates[2], $sweepDates[3], $sweepDates[4], $sweepDates[5]) -Build {
        param($when, $isNewest)
        $rr = @($roomsOnly | Where-Object { $_.Created -le $when -and ($isNewest -or $_.Email -notin $newRooms) -and -not $noPlace.ContainsKey($_.Email) })
        $pr = foreach ($r in $rr) {
            $cap = if ($noCap.ContainsKey($r.Email)) { $null } elseif (-not $isNewest -and $r.Index % 9 -eq 0) { $r.Capacity - 2 } else { $r.Capacity }
            [ordered]@{ Id = 'p-' + $r.Email; PlaceId = 'pid-' + $r.Email; DisplayName = $r.Display; EmailAddress = $r.Email; Capacity = $cap; Building = $(if ($noBld.ContainsKey($r.Email)) { $null } else { $r.Building })
                FloorNumber = $(if ($noFloor.ContainsKey($r.Email)) { $null } else { $r.Floor }); FloorLabel = $(if ($noFloor.ContainsKey($r.Email)) { $null } else { [string]$r.Floor }); BookingType = 'standard'; Street = $null
                City = $r.City; State = $null; CountryOrRegion = $r.Country; PostalCode = $null; AudioDeviceName = $(if ($r.Capacity -ge 10) { 'Conference speaker' } else { $null })
                VideoDeviceName = $(if ($r.Capacity -ge 8) { 'Teams display' } else { $null }); DisplayDeviceName = $null; TeamsEnabledState = 'enabled'; Phone = $null }
        }
        $lists = [System.Collections.Generic.List[object]]::new(); $members = [System.Collections.Generic.List[object]]::new()
        foreach ($b in $buildings) {
            $le = ('rooms-' + ($b.Name -replace '[^A-Za-z]', '').ToLowerInvariant() + '@contoso.com'); $c0 = $b.Group[0]
            $lists.Add([ordered]@{ Id = 'l-' + $le; PlaceId = 'l-' + $le; DisplayName = "$($b.Name) Rooms"; EmailAddress = $le; Phone = $null; Street = $null; City = $c0.City; State = $null; CountryOrRegion = $c0.Country; PostalCode = $null })
            foreach ($r in $b.Group) {
                if ($notListed.ContainsKey($r.Email) -or ($r.Email -in $newRooms -and -not $isNewest)) { continue }
                $members.Add([ordered]@{ RoomListEmail = $le; RoomListName = "$($b.Name) Rooms"; RoomEmail = $r.Email; RoomDisplayName = $r.Display; RoomPlaceId = $null })
            }
        }
        $lists.Add([ordered]@{ Id = 'l-empty'; PlaceId = 'l-empty'; DisplayName = 'Unassigned Rooms'; EmailAddress = 'rooms-unassigned@contoso.com'; Phone = $null; Street = $null; City = $null; State = $null; CountryOrRegion = $null; PostalCode = $null })
        $members.Add([ordered]@{ RoomListEmail = $lists[0].EmailAddress; RoomListName = $lists[0].DisplayName; RoomEmail = 'room-ghost@contoso.com'; RoomDisplayName = 'Ghost Room'; RoomPlaceId = $null })
        @{ Place_Room = @($pr); Place_RoomList = @($lists); Place_RoomListMember = @($members) }
    }

    # ------------------------------------------------------------ graph-room-schedule (visit, two loads): 14 days of free/busy, one string per room, batches of 20 rooms
    $roomMb = @($newest | Where-Object { $_.Type -eq 'RoomMailbox' })
    $profile = @{}
    foreach ($m in $roomMb) { $profile[$m.Smtp] = Demo-Weighted $ctx @(@(0.0, 9), @(0.07, 26), @(0.25, 38), @(0.5, 20), @(0.97, 4), @(-1.0, 3)) }   # share of working slots busy; -1: not readable
    $tz = @('W. Europe Standard Time', 'GMT Standard Time', 'Eastern Standard Time', $null)
    function SchedView([double]$fill, [datetime]$first, [int]$days) {
        $sb = [Text.StringBuilder]::new()
        for ($d = 0; $d -lt $days; $d++) {
            $c = [char[]]('0' * 48); $dow = $first.AddDays($d).DayOfWeek
            if ($dow -ne 'Saturday' -and $dow -ne 'Sunday' -and $fill -gt 0) {
                $i = 16
                while ($i -lt 36) { if ($ctx.Rng.NextDouble() -lt $fill / 2.6) { $len = Demo-Int $ctx 1 4; $ch = if (Demo-Chance $ctx 0.07) { '1' } else { '2' }; for ($j = $i; $j -lt [math]::Min(36, $i + $len); $j++) { $c[$j] = $ch }; $i += $len + 1 } else { $i++ } }
                if ($fill -gt 0.9) { for ($j = 16; $j -lt 36; $j++) { $c[$j] = '2' } }
            }
            elseif ($fill -gt 0 -and (Demo-Chance $ctx 0.05)) { $c[(Demo-Int $ctx 20 24)] = '2' }
            [void]$sb.Append(-join $c)
        }
        $sb.ToString()
    }
    foreach ($w in @(@($visitOld, 1), @($visitNew, 0))) {
        $when = $w[0]; $shift = $w[1]
        $first = $when.Date.AddDays(-14 - $shift + 1)
        $roomsHere = if ($shift -eq 1) { @($roomMb | Where-Object { $_.Smtp -notin $newRooms }) } else { $roomMb }
        $s = $ctx.Store
        $id = Start-MggLoad -Store $s -Feed 'graph-room-schedule' -NowUtc $when
        $batches = @(); for ($i = 0; $i -lt $roomsHere.Count; $i += 20) { $batches += , @($roomsHere[$i..([math]::Min($i + 19, $roomsHere.Count - 1))]) }
        $keys = [string[]]@($batches | ForEach-Object { (($_ | ForEach-Object { $_.Smtp.ToLowerInvariant() }) -join ',') })
        $null = Sync-MggVisitItems -Store $s -Feed 'graph-room-schedule' -Keys $keys -NowUtc $when
        $rc = @{ rows = 0 }
        for ($b = 0; $b -lt $batches.Count; $b++) {
            $sched = @(); $vis = @()
            foreach ($m in $batches[$b]) {
                $p = $profile[$m.Smtp]
                if ($p -lt 0) { $vis += [ordered]@{ RoomEmail = $m.Smtp; State = 'Error'; Days = 0; ErrorCode = 'ErrorMailRecipientNotFound'; ErrorMessage = 'the room mailbox could not be read' }; continue }
                $sched += [ordered]@{ RoomEmail = $m.Smtp; FirstDay = (Day $first); DayCount = 14; IntervalMinutes = 30; AvailabilityView = (SchedView $p $first 14)
                    WorkDays = $(if ($m.Index % 5 -eq 4) { $null } elseif ($m.Index % 13 -eq 2) { 'monday,tuesday,wednesday,thursday,friday,saturday' } else { 'monday,tuesday,wednesday,thursday,friday' })      # a fifth of the rooms state no week, a few work on Saturday
                    WorkStart = $(if ($m.Index % 5 -eq 4) { $null } elseif ($m.Index % 13 -eq 2) { '09:00:00.0000000' } else { '08:00:00.0000000' }); WorkEnd = $(if ($m.Index % 5 -eq 4) { $null } elseif ($m.Index % 13 -eq 2) { '13:00:00.0000000' } else { '18:00:00.0000000' }); WorkTimeZone = $tz[$m.Index % 4] }
                $vis += [ordered]@{ RoomEmail = $m.Smtp; State = 'Active'; Days = 14; ErrorCode = $null; ErrorMessage = $null }
            }
            $k = $keys[$b]; $sch = $sched; $vs = $vis
            $null = Use-MggTransaction -Store $s -Script {
                $null = Write-MggRows -Store $s -Table 'Place_RoomSchedule' -Rows (Demo-Rows $sch) -LoadId $id -ItemKey $k -NowUtc $when
                $null = Write-MggRows -Store $s -Table 'Place_RoomScheduleVisit' -Rows (Demo-Rows $vs) -LoadId $id -ItemKey $k -NowUtc $when
                $null = Set-MggVisitItem -Store $s -Feed 'graph-room-schedule' -ItemKey $k -Outcome Done -LoadId $id -NowUtc $when
            }
            $rc.rows += $sched.Count + $vis.Count
        }
        Complete-MggLoad -Store $s -LoadId $id -Status Complete -Rows $rc.rows -NowUtc $when.AddMinutes(8)
        $null = Update-MggCurrentView -Store $s -Feed 'graph-room-schedule'
        $cnt.total += $rc.rows
    }
    $null = Sync-MggIndexes -Store $ctx.Store -Feed 'graph-room-schedule' -Analyze
    $cnt.total
}


