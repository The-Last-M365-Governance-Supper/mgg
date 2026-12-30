# DemoCore.ps1 - the shared layer of tools\New-MggDemoStore.ps1: ONE invented world (tenant contoso) that every pack's demo data is built from, and the
# helpers that land rows into the store through the engine (feeds, loads, visit items), so the store looks like one a real runner filled.
# Dot-sourced by tools\New-MggDemoStore.ps1. All names, ids and numbers are invented; nothing reads a real store or calls a tenant.
#
#   $ctx = New-MggDemoContext -Store $s -Seed 20260101 -Scale 1.0
#   $ctx.Users $ctx.Groups $ctx.Sites $ctx.Mailboxes $ctx.Rooms $ctx.Skus     the world (see New-MggDemoContext)
#   Demo-Ago $ctx 3.5              -> ISO text of "3.5 days ago"
#   Demo-Guid 'thing' 17           -> a stable GUID for ('thing', 17)
#   Demo-Chance $ctx 0.1 / Demo-Int $ctx 5 10 / Demo-Pick $ctx @(...)      seeded random choices (use these, never Get-Random)
#   Demo-LandSweep  $ctx -Feed <name> -Dates @(<oldest>...<newest>) -Build { param($when, $isNewest) @{ Table = @(rows) } }
#   Demo-LandVisit  $ctx -Feed <name> -When <date> -Items ([ordered]@{ <key> = @{ Table; Rows; VisitTable; Visit } })   (VisitTable/Visit optional)
#   Demo-LandDelta  $ctx -Feed <name> -BaselineWhen <date> -Baseline @{ Table = @(rows) } -Deltas @(@{ When = <date>; Tables = @{ Table = @(rows) } })
# Rows are [ordered]@{ Column = value } with the collector's column names (collectors\<feed>.ps1, reports\<pack>\landing-tables.txt).
Set-StrictMode -Off

function Demo-Iso([datetime]$d) { $d.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
function Demo-Ago($ctx, [double]$days) { Demo-Iso ($ctx.Now.AddDays(-$days)) }
function Demo-Guid([string]$Ns, [long]$N) {
    $md5 = [Security.Cryptography.MD5]::Create()
    try { [guid]::new($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes("mgg-demo|$Ns|$N"))).ToString() } finally { $md5.Dispose() }
}
function Demo-Int($ctx, [int]$Min, [int]$Max) { $ctx.Rng.Next($Min, $Max + 1) }
function Demo-Chance($ctx, [double]$P) { $ctx.Rng.NextDouble() -lt $P }
function Demo-Pick($ctx, $List) { $a = @($List); $a[$ctx.Rng.Next(0, $a.Count)] }
function Demo-Weighted($ctx, $Pairs) {      # @(@('a', 70), @('b', 30))
    $tot = 0; foreach ($p in $Pairs) { $tot += $p[1] }
    $x = $ctx.Rng.NextDouble() * $tot; foreach ($p in $Pairs) { $x -= $p[1]; if ($x -lt 0) { return $p[0] } }
    $Pairs[-1][0]
}

function New-MggDemoContext {
    param([Parameter(Mandatory)]$Store, [int]$Seed = 20260101, [double]$Scale = 1.0)
    $now = [datetime]::UtcNow; $now = [datetime]::new($now.Year, $now.Month, $now.Day, $now.Hour, $now.Minute, 0, [DateTimeKind]::Utc)
    $ctx = @{ Store = $Store; Now = $now; Rng = [Random]::new($Seed); Scale = $Scale; Seed = $Seed; TenantId = 'd0d0d0d0-0000-0000-0000-000000000001'; Domain = 'contoso.com'; Tenant = 'contoso' }
    $first = 'Amelia Oliver Isla Noah Ava Liam Mia Ethan Freya Lucas Chloe Mateo Sofia Arjun Priya Kenji Yuki Omar Layla Tomas Elena Nikolai Ingrid Sven Zara Hugo Clara Felix Nora Leo Anika Rahul Mei Chen Fatima Yusuf Aisha Diego Lucia Marco Giulia Pavel Katya Declan Siobhan Callum Fiona Rory Maeve Jonas Greta Emil Astrid Kofi Amara Tariq Nadia Ravi Sana Theo'.Split(' ')
    $last = 'Okafor Lindqvist Moreau Tanaka Haddad Brennan Kowalski Fischer Alvarez Nakamura Patel Rossi Dubois Novak Larsen Silva Murphy Hughes Ferrari Schmidt Yilmaz Costa Ivanov Kaur Sato Mbeki Adeyemi Andersson Bianchi Carvalho Delaney Eriksen Fontaine Garcia Hartmann Ibrahim Jansen Kelly Laurent Meyer Nowak Oconnor Petrov Quinn Romero Santos Thorsen Ueda Varga Walsh Xu Yamamoto Zielinski Baptiste Castellano Dragomir Engel Farouk Gallagher Holm'.Split(' ')
    $ctx.Departments = @('Finance', 'Sales', 'Engineering', 'Marketing', 'Human Resources', 'Legal', 'Operations', 'Customer Support', 'IT', 'Procurement', 'Research', 'Facilities')
    $ctx.Offices = @(@('London', 'GB', 'HQ'), @('Leeds', 'GB', 'North Hub'), @('Dublin', 'IE', 'Docklands'), @('Paris', 'FR', 'Opera'), @('Berlin', 'DE', 'Mitte'), @('Madrid', 'ES', 'Castellana'), @('Chicago', 'US', 'Loop'), @('Toronto', 'CA', 'Bay Street'))
    $ctx.Titles = @('Analyst', 'Senior Analyst', 'Manager', 'Director', 'Engineer', 'Senior Engineer', 'Coordinator', 'Specialist', 'Consultant', 'Administrator', 'Associate', 'Lead')
    # ---------------------------------------------------------------- users: members (with a few disabled), guests
    $nMembers = [int](2400 * $Scale); $nGuests = [int](160 * $Scale)
    $order = 0..3599 | Sort-Object { $ctx.Rng.Next() }
    $users = [System.Collections.Generic.List[object]]::new(); $upns = @{}
    $guestDomains = @('fabrikam.com', 'adatum.com', 'northwind.example', 'tailspin.example', 'wingtip.example')
    for ($i = 0; $i -lt ($nMembers + $nGuests); $i++) {
        $k = $order[$i % 3600]; $f = $first[$k % 60]; $l = $last[(([math]::Floor($k / 60)) + 11 * ($k % 60)) % 60]
        $guest = $i -ge $nMembers
        $alias = ("$f.$l").ToLowerInvariant(); if ($upns.ContainsKey($alias)) { $alias += $i }; $upns[$alias] = 1
        $office = $ctx.Offices[$ctx.Rng.Next(0, $ctx.Offices.Count)]
        $created = $now.AddDays(-($ctx.Rng.Next(5, 1100)))
        $u = [ordered]@{
            Index = $i; Id = (Demo-Guid 'user' $i); First = $f; Last = $l; Display = "$f $l"; Alias = $alias
            Type = $(if ($guest) { 'Guest' } else { 'Member' }); Dept = $(if ($guest) { $null } else { $ctx.Departments[$ctx.Rng.Next(0, $ctx.Departments.Count)] })
            Title = $(if ($guest) { $null } else { $ctx.Titles[$ctx.Rng.Next(0, $ctx.Titles.Count)] }); City = $office[0]; Country = $office[1]; Office = $office[2]
            Created = $created; Enabled = [int](-not (Demo-Chance $ctx 0.045)); Manager = $null
        }
        if ($guest) { $gd = $guestDomains[$ctx.Rng.Next(0, $guestDomains.Count)]; $u.Upn = "$alias`_$gd#EXT#@contoso.onmicrosoft.com"; $u.Mail = "$alias@$gd"; $u.Enabled = [int](-not (Demo-Chance $ctx 0.08)) }
        else { $u.Upn = "$alias@contoso.com"; $u.Mail = "$alias@contoso.com" }
        $users.Add($u)
    }
    # managers: the first 6 percent of members of each department manage the rest
    $byDept = $users | Where-Object { $_.Type -eq 'Member' } | Group-Object Dept
    foreach ($g in $byDept) { $m = @($g.Group | Select-Object -First ([math]::Max(1, [int]($g.Count * 0.06)))); foreach ($u in $g.Group) { if ($m.Id -notcontains $u.Id) { $u.Manager = $m[$ctx.Rng.Next(0, $m.Count)].Id } } }
    $ctx.Users = $users
    $ctx.Members = @($users | Where-Object { $_.Type -eq 'Member' })
    $ctx.Guests = @($users | Where-Object { $_.Type -eq 'Guest' })
    $ctx.UserById = @{}; foreach ($u in $users) { $ctx.UserById[$u.Id] = $u }
    $ctx.Admins = @($ctx.Members | Where-Object { $_.Dept -in 'IT', 'Engineering', 'Operations' -and $_.Enabled } | Select-Object -First ([int](28 * $Scale)))   # privileged accounts (directory roles, MFA findings)
    foreach ($u in $ctx.Members) { if ($u.Index % 173 -eq 11) { $u.Dept = $null } }          # a few people with no department on purpose: 7 Unknown in Mgg_ObjectEntity (docs\entity-dimension.md)
    if ($ctx.Members.Count -gt 40) { $ctx.Members[31].Display = $ctx.Members[17].Display }          # two people with the same display name on purpose (the apps report: OwnerNameAmbiguous)
    # ---------------------------------------------------------------- groups: Microsoft 365 groups (teams), security groups, distribution lists
    $gw = @('Sales', 'Marketing', 'Finance', 'Engineering', 'Operations', 'Legal', 'Support', 'Procurement', 'Research', 'Facilities', 'Product', 'Design', 'Data', 'Security', 'Training', 'Events')
    $gs = @('Team', 'Project', 'Working Group', 'Community', 'Committee', 'Programme', 'Squad', 'Hub')
    $nGroups = [int](320 * $Scale); $groups = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $nGroups; $i++) {
        $kind = Demo-Weighted $ctx @(, @('m365', 66)) ; $kind = Demo-Weighted $ctx @(@('m365', 62), @('security', 30), @('dl', 8))
        $name = '{0} {1} {2}' -f $gw[$ctx.Rng.Next(0, $gw.Count)], $gs[$ctx.Rng.Next(0, $gs.Count)], (1 + [math]::Floor($i / 16))
        $nick = ($name -replace '[^A-Za-z0-9]', ''); $created = $now.AddDays(-($ctx.Rng.Next(3, 1000)))
        $memberCount = [int]([math]::Max(1, [math]::Round([math]::Exp($ctx.Rng.NextDouble() * 4.3 + 0.7))))
        $owners = @(); $nOwn = Demo-Weighted $ctx @(@(0, 7), @(1, 28), @(2, 55), @(3, 10))
        for ($o = 0; $o -lt $nOwn; $o++) { $owners += $ctx.Members[$ctx.Rng.Next(0, $ctx.Members.Count)].Id }
        $members = [System.Collections.Generic.HashSet[string]]::new()
        for ($m = 0; $m -lt $memberCount; $m++) { $pool = if (Demo-Chance $ctx 0.03) { $ctx.Guests } else { $ctx.Members }; $null = $members.Add($pool[$ctx.Rng.Next(0, $pool.Count)].Id) }
        $groups.Add([ordered]@{ Index = $i; Id = (Demo-Guid 'group' $i); Kind = $kind; Name = "$name"; Nick = "$nick$i"; Mail = $(if ($kind -ne 'security') { "$($nick.ToLowerInvariant())$i@contoso.com" } else { $null })
            Created = $created; Owners = @($owners | Select-Object -Unique); Members = @($members); Visibility = $(if ($kind -eq 'm365') { Demo-Pick $ctx @('Private', 'Private', 'Public') } else { $null }) })
    }
    # The Groups area plants faults on about 70 distinct security groups (tools\lib\DemoGroups.ps1). The kind is drawn per group, so a small scale with an unlucky seed gave too few and the build
    # stopped with a null reference. Top up from the end of the list (groups that are not security groups yet) so that every seed has enough; a seed that already has enough is not touched.
    $minSecurity = 70
    $short = $minSecurity - @($groups | Where-Object { $_.Kind -eq 'security' }).Count
    for ($gi = $groups.Count - 1; $short -gt 0 -and $gi -ge 0; $gi--) { if ($groups[$gi].Kind -ne 'security') { $groups[$gi].Kind = 'security'; $groups[$gi].Mail = $null; $groups[$gi].Visibility = $null; $short-- } }
    $ctx.Groups = $groups
    # ---------------------------------------------------------------- sites: group-connected team sites, communication sites, classic team sites (personal sites are the OneDrive of each member)
    $sites = [System.Collections.Generic.List[object]]::new(); $m365 = @($groups | Where-Object { $_.Kind -eq 'm365' })
    foreach ($g in $m365) {
        $slug = $g.Nick.ToLowerInvariant()
        $sites.Add([ordered]@{ Index = $sites.Count; Id = (Demo-Guid 'site' $sites.Count); Url = "https://contoso.sharepoint.com/sites/$slug"; Title = $g.Name; Template = 'GROUP#0'; Kind = 'team'; GroupId = $g.Id
            Created = $g.Created.AddMinutes(3); OwnerId = $(if ($g.Owners.Count) { $g.Owners[0] } else { $null }); Personal = $false })
    }
    $nComm = [int](140 * $Scale)
    for ($i = 0; $i -lt $nComm; $i++) {
        $t = '{0} {1}' -f $gw[$ctx.Rng.Next(0, $gw.Count)], (Demo-Pick $ctx @('Intranet', 'News', 'Policies', 'Portal', 'Library', 'Handbook', 'Wiki'))
        $sites.Add([ordered]@{ Index = $sites.Count; Id = (Demo-Guid 'site' $sites.Count); Url = ("https://contoso.sharepoint.com/sites/{0}{1}" -f ($t -replace '[^A-Za-z0-9]', '').ToLowerInvariant(), $i); Title = "$t $i"; Template = 'SITEPAGEPUBLISHING#0'; Kind = 'communication'; GroupId = $null
            Created = $now.AddDays(-($ctx.Rng.Next(10, 1000))); OwnerId = $ctx.Members[$ctx.Rng.Next(0, $ctx.Members.Count)].Id; Personal = $false })
    }
    $nClassic = [int](40 * $Scale)
    for ($i = 0; $i -lt $nClassic; $i++) {
        $t = '{0} Archive {1}' -f $gw[$ctx.Rng.Next(0, $gw.Count)], $i
        $sites.Add([ordered]@{ Index = $sites.Count; Id = (Demo-Guid 'site' $sites.Count); Url = ("https://contoso.sharepoint.com/sites/{0}" -f ($t -replace '[^A-Za-z0-9]', '').ToLowerInvariant()); Title = $t; Template = 'STS#3'; Kind = 'classic'; GroupId = $null
            Created = $now.AddDays(-($ctx.Rng.Next(500, 1500))); OwnerId = $(if (Demo-Chance $ctx 0.2) { $null } else { $ctx.Members[$ctx.Rng.Next(0, $ctx.Members.Count)].Id }); Personal = $false })
    }
    $ctx.Sites = $sites
    # ---------------------------------------------------------------- mailboxes: user, shared, room, equipment
    $mbx = [System.Collections.Generic.List[object]]::new()
    foreach ($u in $ctx.Members) { if (Demo-Chance $ctx 0.93) { $mbx.Add([ordered]@{ Index = $mbx.Count; Type = 'UserMailbox'; Smtp = $u.Mail; Alias = $u.Alias; Display = $u.Display; UserId = $u.Id; Upn = $u.Upn; Created = $u.Created.AddHours(2); Disabled = [int](-not $u.Enabled) }) } }
    $nShared = [int](70 * $Scale)
    for ($i = 0; $i -lt $nShared; $i++) {
        $nm = '{0} {1}' -f $gw[$ctx.Rng.Next(0, $gw.Count)], (Demo-Pick $ctx @('Inbox', 'Requests', 'Enquiries', 'Helpdesk', 'Shared', 'Orders', 'Notifications')); $al = (($nm -replace '[^A-Za-z0-9]', '').ToLowerInvariant() + $i)
        $mbx.Add([ordered]@{ Index = $mbx.Count; Type = 'SharedMailbox'; Smtp = "$al@contoso.com"; Alias = $al; Display = "$nm $i"; UserId = (Demo-Guid 'shared' $i); Upn = "$al@contoso.com"; Created = $now.AddDays(-($ctx.Rng.Next(30, 1000))); Disabled = 1 })
    }
    $ctx.Mailboxes = $mbx
    # ---------------------------------------------------------------- rooms (places): 56 rooms and 8 equipment resources in 8 buildings, 6 room lists
    $rooms = [System.Collections.Generic.List[object]]::new(); $rn = 'Alder Aspen Beech Birch Cedar Cypress Elm Fir Hazel Holly Juniper Larch Linden Maple Oak Pine Poplar Rowan Spruce Willow Yew Ash Hawthorn Laurel'.Split(' ')
    $bld = @(@('HQ', 'London', 'GB', 4), @('North Hub', 'Leeds', 'GB', 3), @('Docklands', 'Dublin', 'IE', 3), @('Opera', 'Paris', 'FR', 3), @('Mitte', 'Berlin', 'DE', 3), @('Castellana', 'Madrid', 'ES', 2), @('Loop', 'Chicago', 'US', 3), @('Bay Street', 'Toronto', 'CA', 2))
    $ri = 0
    foreach ($b in $bld) {
        $count = [int]([math]::Max(3, [math]::Round(7 * $Scale)))
        for ($k = 0; $k -lt $count; $k++) {
            $name = '{0} {1}' -f $rn[$ri % $rn.Count], ([math]::Floor($ri / $rn.Count) + 1); $em = ('room-{0}-{1}' -f ($b[0] -replace '[^A-Za-z]', '').ToLowerInvariant(), ($rn[$ri % $rn.Count]).ToLowerInvariant()) + [string]([math]::Floor($ri / $rn.Count) + 1) + '@contoso.com'
            $rooms.Add([ordered]@{ Index = $ri; Id = (Demo-Guid 'room' $ri); Email = $em; Display = $name; Building = $b[0]; City = $b[1]; Country = $b[2]; Floor = (1 + ($k % $b[3])); Capacity = (Demo-Pick $ctx @(4, 6, 8, 10, 12, 16, 20, 30))
                Equipment = ($k -ge ($count - 1)); Created = $now.AddDays(-($ctx.Rng.Next(60, 1000))) }); $ri++
        }
    }
    $ctx.Rooms = $rooms
    foreach ($r in $rooms) { $mbx.Add([ordered]@{ Index = $mbx.Count; Type = $(if ($r.Equipment) { 'EquipmentMailbox' } else { 'RoomMailbox' }); Smtp = $r.Email; Alias = ($r.Email -split '@')[0]; Display = $r.Display; UserId = (Demo-Guid 'roomuser' $r.Index); Upn = $r.Email; Created = $r.Created; Disabled = 1 }) }
    # ---------------------------------------------------------------- recorded use versus sign-in: two members that make the difference visible (no random draws; used by DemoIdentity and DemoCollab)
    #   [0] has no mailbox of its own, signs in yesterday, but no usage report records any use for 150 days: 'No recent use'    [1] has no sign-in on record, but its mail was used 5 days before the report: 'Used'
    $mbxOwners = @{}; foreach ($m in $mbx) { $mbxOwners[$m.UserId] = 1 }
    $ctx.DemoUse = @($ctx.Members | Where-Object { $_.Enabled -and -not $mbxOwners.ContainsKey($_.Id) -and $_.Created -lt $now.AddDays(-300) } | Select-Object -First 1) + @($ctx.Members | Where-Object { $_.Enabled -and $mbxOwners.ContainsKey($_.Id) -and $_.Created -lt $now.AddDays(-300) } | Select-Object -First 1)

    # ---------------------------------------------------------------- licences
    $ctx.Skus = @(
        @{ Id = (Demo-Guid 'sku' 1); Part = 'ENTERPRISEPREMIUM'; Name = 'Microsoft 365 E5'; Prepaid = [int](900 * $Scale); Share = 0.34; Price = 57 }
        @{ Id = (Demo-Guid 'sku' 2); Part = 'SPE_E3'; Name = 'Microsoft 365 E3'; Prepaid = [int](1200 * $Scale); Share = 0.46; Price = 36 }
        @{ Id = (Demo-Guid 'sku' 3); Part = 'SPE_F1'; Name = 'Microsoft 365 F3'; Prepaid = [int](400 * $Scale); Share = 0.12; Price = 8 }
        @{ Id = (Demo-Guid 'sku' 4); Part = 'POWER_BI_PRO'; Name = 'Power BI Pro'; Prepaid = [int](250 * $Scale); Share = 0.09; Price = 10 }
        @{ Id = (Demo-Guid 'sku' 5); Part = 'VISIOCLIENT'; Name = 'Visio Plan 2'; Prepaid = [int](80 * $Scale); Share = 0.03; Price = 15 }
        @{ Id = (Demo-Guid 'sku' 6); Part = 'MCOEV'; Name = 'Teams Phone Standard'; Prepaid = [int](300 * $Scale); Share = 0.10; Price = 8 })
    $ctx
}

# ---------------------------------------------------------------- landing helpers
function Demo-RegisterFeeds($ctx, [string]$CollectorsPath) {
    # one feed per collector header (name, shape, tables, keys, identity, cadence), registered "a year ago"
    foreach ($f in Get-ChildItem -LiteralPath $CollectorsPath -Filter *.ps1 | Sort-Object Name) {
        $c = Read-MggCollectorFile -Path $f.FullName
        $reg = @{ Store = $ctx.Store; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables; MaxAttempts = $c.MaxAttempts; NowUtc = $ctx.Now.AddDays(-400) }
        if ($c.Keys) { $reg.KeysSql = $c.Keys }
        if ($c.Identity) { $reg.Identity = $c.Identity }
        $reg.Completeness = $c.Completeness
        if ($c.Description) { $reg.Description = $c.Description }
        if (@($c.Indexes).Count -gt 0) { $reg.Indexes = $c.Indexes }       # the header's join-key indexes, as the runner registers them (Sync-MggIndexes builds them after each load)
        Register-MggFeed @reg
    }
}
function Demo-Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
function Demo-WriteTable($ctx, [string]$Table, $Rows, [long]$LoadId, [datetime]$When, [string]$ItemKey) {
    $r = @($Rows); if ($r.Count -eq 0) { return 0 }
    $chunk = 1000
    for ($i = 0; $i -lt $r.Count; $i += $chunk) {
        $part = $r[$i..([math]::Min($i + $chunk, $r.Count) - 1)]
        if ($ItemKey) { $null = Write-MggRows -Store $ctx.Store -Table $Table -Rows (Demo-Rows $part) -LoadId $LoadId -ItemKey $ItemKey -NowUtc $When }
        else { $null = Write-MggRows -Store $ctx.Store -Table $Table -Rows (Demo-Rows $part) -LoadId $LoadId -NowUtc $When }
    }
    $r.Count
}
function Demo-LandSweep {
    param($ctx, [string]$Feed, [datetime[]]$Dates, [scriptblock]$Build)
    $n = 0
    for ($d = 0; $d -lt $Dates.Count; $d++) {
        $when = $Dates[$d]; $newest = ($d -eq $Dates.Count - 1)
        $tables = & $Build $when $newest
        $id = Start-MggLoad -Store $ctx.Store -Feed $Feed -NowUtc $when
        $rows = 0
        foreach ($t in $tables.Keys) { $rows += Demo-WriteTable $ctx $t $tables[$t] $id $when }
        Complete-MggLoad -Store $ctx.Store -LoadId $id -Status Complete -Rows $rows -NowUtc $when.AddMinutes(2)
        $n += $rows
    }
    $null = Update-MggCurrentView -Store $ctx.Store -Feed $Feed
    $null = Sync-MggIndexes -Store $ctx.Store -Feed $Feed -Analyze
    $n
}
function Demo-LandVisit {
    param($ctx, [string]$Feed, [datetime]$When, $Items)
    $s = $ctx.Store
    $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $When
    $null = Sync-MggVisitItems -Store $s -Feed $Feed -Keys ([string[]]@($Items.Keys)) -NowUtc $When
    $cnt = @{ n = 0 }
    $null = Use-MggTransaction -Store $s -Script {
        foreach ($k in $Items.Keys) {
            $it = $Items[$k]
            if (@($it.Rows).Count -gt 0) { $cnt.n += Demo-WriteTable $ctx $it.Table $it.Rows $id $When $k }
            if ($it.VisitTable) { $null = Write-MggRows -Store $s -Table $it.VisitTable -Rows (Demo-Rows @($it.Visit)) -LoadId $id -ItemKey $k -NowUtc $When; $cnt.n++ }
            $null = Set-MggVisitItem -Store $s -Feed $Feed -ItemKey $k -Outcome Done -LoadId $id -NowUtc $When
        }
    }
    $rows = $cnt.n
    Complete-MggLoad -Store $s -LoadId $id -Status Complete -Rows $rows -NowUtc $When.AddMinutes(5)
    $null = Update-MggCurrentView -Store $s -Feed $Feed
    $null = Sync-MggIndexes -Store $s -Feed $Feed -Analyze
    $rows
}
function Demo-LandDelta {
    param($ctx, [string]$Feed, [datetime]$BaselineWhen, [hashtable]$Baseline, $Deltas = @())
    $s = $ctx.Store; $rows = 0
    $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $BaselineWhen -Baseline
    foreach ($t in $Baseline.Keys) { $rows += Demo-WriteTable $ctx $t $Baseline[$t] $id $BaselineWhen }
    Complete-MggLoad -Store $s -LoadId $id -Status Complete -Rows $rows -NowUtc $BaselineWhen.AddMinutes(3)
    foreach ($d in @($Deltas)) {
        $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $d.When; $n = 0
        foreach ($t in $d.Tables.Keys) { $n += Demo-WriteTable $ctx $t $d.Tables[$t] $id $d.When }
        Complete-MggLoad -Store $s -LoadId $id -Status Complete -Rows $n -NowUtc $d.When.AddMinutes(1); $rows += $n
    }
    $null = Update-MggCurrentView -Store $s -Feed $Feed
    $null = Sync-MggIndexes -Store $s -Feed $Feed -Analyze
    $rows
}




function Invoke-DemoCompact {
    # The last step of the demo build: fold the WAL into the file, rebuild it (VACUUM), fold again, leave the store at rest (one self-contained file). Returns $true when it worked.
    # A failure (the store write-locked by another program, a full disk) is a labelled line like the other steps, "FAILED checkpoint and vacuum: <why>", and $false: never a raw error block.
    param([Parameter(Mandatory)][string]$Path, [string]$DriverPath)
    $s = $null
    try {
        $s = Open-MggStore -Path $Path -DriverPath $DriverPath
        $null = Invoke-MggNonQuery -Store $s -Sql 'PRAGMA wal_checkpoint(TRUNCATE)'
        $null = Invoke-MggNonQuery -Store $s -Sql 'VACUUM'
        $null = Invoke-MggNonQuery -Store $s -Sql 'PRAGMA wal_checkpoint(TRUNCATE)'
        return $true
    }
    catch {
        Write-Host ('FAILED checkpoint and vacuum: ' + (([string]$_.Exception.Message) -replace '\s+', ' ') + ' (the store is complete but not compacted; is another program writing to it?)')
        return $false
    }
    finally { if ($s) { try { $null = Set-MggStoreAtRest -Store $s } catch { }; try { Close-MggStore -Store $s } catch { } } }
}

function Set-MggDemoFeedState {
    # Makes one named feed "never attempted" or "attempted and failed" on a store that already holds its data (the existing empty-source method, removing Load and VisitItem rows, left a Feed row
    # and made neither case). NeverAttempted: no Feed row, no Load row, no VisitItem row, no FeedTable row and no landing row, as on a store where the runner never ran the feed. Failed: a Feed row
    # and Failed loads only (two, a few days apart), no landing row. Partial: its Complete loads become Partial loads with rows, the landing rows stay (read in part). Landing tables the feed fills stay as empty tables (the installer makes them). Returns the number of landing rows removed.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [Parameter(Mandatory)][ValidateSet('NeverAttempted', 'Failed', 'Partial')][string]$State, [datetime]$Now = [datetime]::UtcNow)
    $tables = @()
    $row = @(Invoke-MggQuery -Store $Store -Sql 'SELECT Tables FROM Feed WHERE Name = @n' -Parameters @{ n = $Feed })
    if ($row.Count -gt 0) { $tables = @([string]$row[0].Tables -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
    $tables += @(Invoke-MggQuery -Store $Store -Sql 'SELECT TableName FROM FeedTable WHERE Feed = @n' -Parameters @{ n = $Feed } | ForEach-Object { [string]$_.TableName })
    $tables = @($tables | Select-Object -Unique)
    if ($row.Count -eq 0 -and $tables.Count -eq 0) { throw "Set-MggDemoFeedState: the feed '$Feed' is not on this store" }
    $removed = 0
    if ($State -eq 'Partial') {
        # attempted and read in part: every load of the feed is a Partial load with rows (no Complete load), the landing rows stay (what was read). Returns 0.
        $null = Invoke-MggNonQuery -Store $Store -Sql "UPDATE ""Load"" SET Status = 'Partial', ""Rows"" = MAX(COALESCE(""Rows"", 0), 1) WHERE Feed = @n AND Status = 'Complete'" -Parameters @{ n = $Feed }
        return 0
    }
    Use-MggTransaction -Store $Store -Script {
        foreach ($t in $tables) {
            if ($t -notmatch '^[A-Za-z][A-Za-z0-9_]*$') { continue }
            if (@(Invoke-MggQuery -Store $Store -Sql "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = @n COLLATE NOCASE" -Parameters @{ n = $t }).Count -eq 0) { continue }
            $removed += [int]@(Invoke-MggQuery -Store $Store -Sql ('SELECT COUNT(*) AS N FROM "' + $t + '"'))[0].N
            $null = Invoke-MggNonQuery -Store $Store -Sql ('DELETE FROM "' + $t + '"')
        }
        foreach ($x in 'Load', 'VisitItem', 'FeedTable', 'Publish') { $null = Invoke-MggNonQuery -Store $Store -Sql ('DELETE FROM "' + $x + '" WHERE Feed = @n') -Parameters @{ n = $Feed } }
        if ($State -eq 'NeverAttempted') { $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM Feed WHERE Name = @n' -Parameters @{ n = $Feed } }
        else {
            foreach ($d in 3, 1) {
                $at = Demo-Iso $Now.AddDays(-$d)
                $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT INTO "Load" (Feed, Status, StartedUtc, EndedUtc, "Rows", Error, IsBaseline, Host) VALUES (@f, ''Failed'', @s, @e, 0, ''The read was refused (demo: planted failure).'', 0, ''CONTOSO-GRID-1'')' -Parameters @{ f = $Feed; s = $at; e = $at }
            }
        }
    }
    $removed
}
function Add-MggDemoEarlierLoad {
    # Gives a feed of a built demo store an EARLIER complete load, so that the change lists have two loads to compare (round 16, ask 65): a copy of the rows of its newest complete load under a new load id, the load
    # started -DaysBefore days earlier, not a baseline (IsBaseline 0), and the newest load is not a baseline either. A column named HeldBytes (the retention visit) or SizeBytes is scaled by -Scale in the earlier copy,
    # so that the newest load shows a change (Grew). Returns the number of rows copied.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [int]$DaysBefore = 7, [double]$Scale = 0.8)
    $new = @(Invoke-MggQuery -Store $Store -Sql "SELECT * FROM ""Load"" WHERE Feed = @n AND Status = 'Complete' ORDER BY LoadId DESC LIMIT 1" -Parameters @{ n = $Feed })
    if ($new.Count -eq 0) { throw "Add-MggDemoEarlierLoad: the feed '$Feed' has no complete load on this store" }
    $n = $new[0]
    $tables = @([string](@(Invoke-MggQuery -Store $Store -Sql 'SELECT Tables FROM Feed WHERE Name = @n' -Parameters @{ n = $Feed })[0].Tables) -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^[A-Za-z][A-Za-z0-9_]*$' })
    $copied = @{ N = 0 }
    Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql 'UPDATE "Load" SET IsBaseline = 0 WHERE LoadId = @i' -Parameters @{ i = $n.LoadId }
        $started = ([datetime]::Parse([string]$n.StartedUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal)).AddDays(-$DaysBefore)
        $ended = if ($n.EndedUtc -is [DBNull] -or -not $n.EndedUtc) { $null } else { Demo-Iso (([datetime]::Parse([string]$n.EndedUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal)).AddDays(-$DaysBefore)) }
        # the views order the loads of a feed by LoadId (a later load has a higher id): the earlier load gets an id below every id of the store
        $id = [int64]@(Invoke-MggQuery -Store $Store -Sql 'SELECT MIN(LoadId) AS I FROM "Load"')[0].I - 1
        $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT INTO "Load" (LoadId, Feed, Status, StartedUtc, EndedUtc, "Rows", IsBaseline, Host) VALUES (@i, @f, ''Complete'', @s, @e, @r, 0, @h)' -Parameters @{ i = $id; f = $Feed; s = (Demo-Iso $started); e = $ended; r = $n.Rows; h = $n.Host }
        foreach ($t in $tables) {
            if (@(Invoke-MggQuery -Store $Store -Sql "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = @n COLLATE NOCASE" -Parameters @{ n = $t }).Count -eq 0) { continue }
            $cols = @(Invoke-MggQuery -Store $Store -Sql ('SELECT name FROM pragma_table_info(''' + $t + ''') ORDER BY cid') | ForEach-Object { [string]$_.name } | Where-Object { $_ -ne '_RowId' })
            $sel = ($cols | ForEach-Object { if ($_ -eq '_LoadId') { "$id" } elseif ($_ -in 'HeldBytes', 'SizeBytes') { 'CAST("' + $_ + '" * ' + $Scale.ToString([Globalization.CultureInfo]::InvariantCulture) + ' AS INTEGER)' } else { '"' + $_ + '"' } }) -join ', '
            $list = ($cols | ForEach-Object { '"' + $_ + '"' }) -join ', '
            $null = Invoke-MggNonQuery -Store $Store -Sql ('INSERT INTO "' + $t + '" (' + $list + ') SELECT ' + $sel + ' FROM "' + $t + '" WHERE "_LoadId" = @l') -Parameters @{ l = $n.LoadId }
            $copied.N += [int]@(Invoke-MggQuery -Store $Store -Sql ('SELECT COUNT(*) AS N FROM "' + $t + '" WHERE "_LoadId" = ' + $id))[0].N
        }
    }
    $copied.N
}
