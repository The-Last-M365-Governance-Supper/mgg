# DemoSites.ps1 - area "Sites" of tools\New-MggDemoStore.ps1: lands the SharePoint feeds (spo-*, the site usage report) and everything the retention pack reads,
# from the shared invented world ($ctx.Sites, $ctx.Members, $ctx.Groups of DemoCore.ps1) plus the OneDrive of most members and some project sites.
# Also fills the setup tables of the sites and retention packs (invented thresholds, rules, classification property, retention policies and what-if scenarios).
# Faults are planted on purpose (ownerless, owners disabled, guest owners, Everyone grants, deleted groups, near quota, inactive, locked, open sharing...).
Set-StrictMode -Off
$script:DemoSitesRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

function Add-MggDemoSites($ctx) {
    $s = $ctx.Store; $now = $ctx.Now; $total = 0
    $GB = 1073741824.0
    # ---------------------------------------------------------------- the feed the collectors folder does not declare
    Register-MggFeed -Store $s -Name 'graph-report-sharepoint-site-usage' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables @('Report_SharePointSiteUsageDetail') -NowUtc $now.AddDays(-400)
    # ---------------------------------------------------------------- setup tables (the customer's own files, invented): imported before the packs are installed
    Import-Module (Join-Path $script:DemoSitesRoot 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demo-setup-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmp
    $labelId = @{ Pub = (Demo-Guid 'label' 1); Int = (Demo-Guid 'label' 2); Conf = (Demo-Guid 'label' 3); High = (Demo-Guid 'label' 4) }
    $csv = [ordered]@{
        SiteSetting = "Setting,Value`nInactiveDays,180`nLargeSiteGB,10`nQuotaWarnPercent,90`nStorageJumpPercent,50`nStorageJumpMinGB,1`nTenantSharing,ExternalUserSharingOnly`nClassificationLabel,Classification`n"
        SiteRule = "Rule,Enabled,Priority`nSingleOwner,1,3`nPublicGroup,1,2`nInactive,1,3`nSEARCHOPEN,1,2`n"
        SitePropertyMap = "PropertyKey,Label`nClassification,Classification`ncontoso_retention,Retention class`nvti_associategroups,Associated groups`n"
        SiteStorageEntitlement = "Kind,Label,Gigabytes`nEntitled,Base allowance and per-user storage,51200`nPurchased,Extra storage purchased,10240`n"
        SiteExpectRestricted = "Kind,Name,Value`nSensitivityLabel,,$($labelId.High)`nProperty,Classification,Highly Confidential`nProperty,contoso_retention,Legal*`n"
        RetentionSetting = "Setting,Value`nAsOfDate,`nImplausibleBeforeYear,1990`nStoragePricePerGbYear,0.20`nStoragePriceCurrency,EUR`nMinDaysInLibrary,30`nClassificationPropertyKey,Classification`nActionMinHeldGb,0.5`nWhatIfFreeNowGb,1`nVersionSharePercent,40`n"
        RetentionPolicy = "Scope,Key,RetainDays,StartFrom`nAll,,1095,Created`nClassification,Confidential,2555,Modified`nClassification,Highly Confidential,3650,Created`nSiteUrl,https://contoso.sharepoint.com/sites/hr*,730,Held`nLabel,Contract,3650,Created`nLabel,Legal hold,forever,Created`n"
        RetentionScenario = "Scenario,Scope,Key,RetainDays,StartFrom`nThree years everywhere,All,,1095,Created`nThree years everywhere,Classification,Confidential,1095,Modified`nTwo years from last edit,All,,730,Modified`nShort for project sites,SiteUrl,https://contoso.sharepoint.com/sites/project*,365,Held`n"
        RetentionRule = "Rule,Enabled,Priority`nheld-exceeds-live,1,2`nnever-released,1,2`nscenario-frees,1,3`nversion-heavy,1,3`n"
    }
    foreach ($k in $csv.Keys) { $f = Join-Path $tmp "$k.csv"; [IO.File]::WriteAllText($f, $csv[$k], [Text.UTF8Encoding]::new($false)); $null = Import-MggSetupTable -Store $s -Path $f }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue

    # ---------------------------------------------------------------- the sites: the world's, the OneDrive of most members, some project sites
    $byId = $ctx.UserById
    $disabled = @($ctx.Members | Where-Object { -not $_.Enabled })
    $sites = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($w in $ctx.Sites) { $sites.Add(@{ Url = $w.Url; Id = $w.Id; Title = $w.Title; Kind = $w.Kind; Template = $w.Template; GroupId = $w.GroupId; Created = $w.Created; OwnerId = $w.OwnerId; Personal = $false }) }
    $nProject = [int](90 * $ctx.Scale)
    $pn = @('Atlas', 'Birch', 'Comet', 'Delta', 'Ember', 'Falcon', 'Garnet', 'Harbor', 'Indigo', 'Juno', 'Kestrel', 'Lumen')
    for ($i = 0; $i -lt $nProject; $i++) {
        $nm = 'Project {0} {1}' -f $pn[$i % $pn.Count], (2020 + ($i % 6)); if ($i -ge $pn.Count) { $nm += ' ' + ([int][math]::Floor($i / $pn.Count) + 1) }
        $sites.Add(@{ Url = ('https://contoso.sharepoint.com/sites/project{0}{1}' -f ($pn[$i % $pn.Count]).ToLowerInvariant(), $i); Id = (Demo-Guid 'site' (5000 + $i)); Title = "$nm"; Kind = 'classic'; Template = 'STS#3'; GroupId = $null
            Created = $now.AddDays(-(Demo-Int $ctx 20 1200)); OwnerId = (Demo-Pick $ctx $ctx.Members).Id; Personal = $false })
    }
    foreach ($u in $ctx.Members) {
        if (-not (Demo-Chance $ctx 0.9)) { continue }
        $sites.Add(@{ Url = ('https://contoso-my.sharepoint.com/personal/{0}_contoso_com' -f ($u.Alias -replace '\.', '_')); Id = (Demo-Guid 'odb' $u.Index); Title = $u.Display; Kind = 'personal'; Template = 'SPSPERS#10'; GroupId = $null
            Created = $u.Created.AddDays((Demo-Int $ctx 1 40)); OwnerId = $u.Id; Personal = $true })
    }
    $nonPersonal = @($sites | Where-Object { -not $_.Personal })
    foreach ($x in $sites) {
        $x.Quota = if ($x.Personal) { 1099511627776.0 } else { 26843545600.0 }
        $med = if ($x.Personal) { 4.0 } elseif ($x.Kind -eq 'team') { 2.5 } else { 1.2 }
        $x.Bytes = [long]([math]::Min($x.Quota * 0.88, $GB * $med * [math]::Exp(($ctx.Rng.NextDouble() - 0.5) * 3.2)))
        $act = if (Demo-Chance $ctx $(if ($x.Personal) { 0.13 } else { 0.08 })) { Demo-Int $ctx 190 700 } else { [int]([math]::Floor([math]::Pow($ctx.Rng.NextDouble(), 2.2) * 150)) }
        $x.ActDays = [int][math]::Min($act, [int]($now - $x.Created).TotalDays)
        $x.State = 'Active'; $x.Visited = $true; $x.Jump = $false; $x.Fault = ''
    }
    # planted faults on non-personal sites (a handful to a few dozen each)
    $script:DemoPool = @($nonPersonal | Sort-Object { $ctx.Rng.Next() })
    $take = { param([int]$n) $r = @($script:DemoPool | Select-Object -First $n); $script:DemoPool = @($script:DemoPool | Select-Object -Skip $n); $r }
    $sc = $ctx.Scale
    foreach ($x in (& $take ([int](8 * $sc)))) { $x.State = 'Deleted' }
    foreach ($x in (& $take ([int](6 * $sc)))) { $x.State = 'Locked' }
    foreach ($x in (& $take ([int](14 * $sc)))) { $x.Visited = $false }
    foreach ($x in (& $take 10)) { $x.Fault = 'NoOwner' }
    $gi = 0; foreach ($x in (& $take 9)) { $x.Fault = 'OwnerGone'; $x.GoneUser = $disabled[$gi % $disabled.Count]; $gi++ }
    foreach ($x in (& $take 9)) { $x.Fault = 'GuestOwner' }
    foreach ($x in (& $take 4)) { $x.Fault = 'EveryoneOwner' }
    $dg = 0; foreach ($x in (& $take 12)) { $x.Fault = 'GroupGone'; $x.GroupId = (Demo-Guid 'deletedgroup' $dg); $dg++ }
    foreach ($x in (& $take 12)) { $x.Bytes = [long]($x.Quota * (0.91 + 0.07 * $ctx.Rng.NextDouble())) }
    foreach ($x in (& $take 9)) { $x.ActDays = (Demo-Int $ctx 220 600); $x.Bytes = [long]($GB * (10.5 + 8 * $ctx.Rng.NextDouble())) }
    foreach ($x in (& $take 10)) { $x.Jump = $true; $x.Bytes = [long]($GB * (4 + 9 * $ctx.Rng.NextDouble())) }
    $lockedAdmin = @{}; foreach ($x in (& $take 7)) { $lockedAdmin[$x.Url] = (Demo-Pick $ctx @('ReadOnly', 'NoAccess', 'ReadOnly')) }
    $archived = @{}; foreach ($x in (& $take 5)) { $archived[$x.Url] = 1 }
    $everyone = @{}; foreach ($x in (& $take 16)) { $everyone[$x.Url] = (Demo-Pick $ctx @('Read', 'Read', 'Edit', 'EEEURead')) }
    $deniedAdmin = @{}; foreach ($x in (& $take 4)) { $deniedAdmin[$x.Url] = 1 }
    $notFoundAdmin = @{}; foreach ($x in (& $take 2)) { $notFoundAdmin[$x.Url] = 1 }
    $noAdminRead = @{}; foreach ($x in (& $take 25)) { $noAdminRead[$x.Url] = 1 }
    $changedOwner = @{}; foreach ($x in (& $take 14)) { $changedOwner[$x.Url] = 1 }
    $noClass = @{}; foreach ($x in (& $take 30)) { $noClass[$x.Url] = 1 }
    # sites that vanish from the site list in the newest load (the change pages show them as removed)
    $vanish = @{}; foreach ($x in (@($sites | Where-Object { $_.Personal -and $_.ActDays -gt 300 } | Select-Object -First 12) + @(& $take 5))) { $vanish[$x.Url] = 1 }
    foreach ($x in $nonPersonal) {
        $x.Sharing = Demo-Weighted $ctx @(@(0, 6), @(3, 14), @(1, 72), @(2, 8))      # 0 Disabled, 3 existing guests only, 1 new and existing guests (the tenant default), 2 Anyone
        $x.Label = if (Demo-Chance $ctx 0.35) { Demo-Pick $ctx @($labelId.Pub, $labelId.Int, $labelId.Int, $labelId.Conf, $labelId.High) } else { $null }
        $x.Rcd = if (Demo-Chance $ctx 0.82) { 0 } else { 1 }
        $x.Teams = if ($x.Kind -eq 'team' -and (Demo-Chance $ctx 0.55)) { 1 } else { 0 }
        $x.Class = if ($noClass.ContainsKey($x.Url)) { $null } else { Demo-Weighted $ctx @(@('Public', 12), @('Internal', 50), @('Confidential', 28), @('Highly Confidential', 10)) }
        $x.RetClass = if (Demo-Chance $ctx 0.2) { Demo-Pick $ctx @('Legal 7 years', 'Finance 10 years', 'Standard') } else { $null }
        # owners, decided once: a list of @{ U = <user>; Role = ... } or an Everyone / group claim
        $o = [System.Collections.Generic.List[hashtable]]::new(); $oOld = [System.Collections.Generic.List[hashtable]]::new()
        $gid = $x.GroupId
        if ($x.Fault -eq 'OwnerGone') { $o.Add(@{ U = $x.GoneUser; Role = 'SiteAdmin' }) }
        elseif ($x.Fault -ne 'NoOwner') {
            if ($gid) { $o.Add(@{ Claim = 'm365owners'; Role = 'OwnersGroup' }) }
            $main = if ($x.OwnerId -and $byId.ContainsKey($x.OwnerId)) { $byId[$x.OwnerId] } else { Demo-Pick $ctx $ctx.Members }
            $o.Add(@{ U = $main; Role = 'SiteAdmin' })
            if (-not $gid -and (Demo-Chance $ctx 0.55)) { $o.Add(@{ U = (Demo-Pick $ctx $ctx.Members); Role = 'OwnersGroup' }) }
            if ($x.Fault -eq 'GuestOwner') { $o.Add(@{ U = (Demo-Pick $ctx $ctx.Guests); Role = 'OwnersGroup' }) }
            if ($x.Fault -eq 'EveryoneOwner') { $o.Add(@{ Claim = 'everyone'; Role = 'OwnersGroup' }) }
        }
        foreach ($e in $o) { $oOld.Add($e) }
        if ($changedOwner.ContainsKey($x.Url) -and $oOld.Count -gt 0) { $i = $oOld.Count - 1; $oOld[$i] = @{ U = (Demo-Pick $ctx $ctx.Members); Role = $oOld[$i].Role } }
        $x.Owners = $o; $x.OwnersOld = $oOld
    }
    $dates = @(5, 4, 3, 2, 1, 0 | ForEach-Object { $now.AddDays(-7 * $_).AddMinutes(-30) })
    $dayStr = { param($d) $d.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    $ownerRow = {
        param($x, $e)
        if ($e.Claim -eq 'm365owners') { return [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; Role = $e.Role; Login = "c:0o.c|federateddirectoryclaimprovider|$($x.GroupId)_o"; PrincipalType = 'm365group-owners'; ObjectId = $x.GroupId; GroupId = $x.GroupId; SpUserId = 2000; DisplayName = "$($x.Title) Owners"; Email = $null; Upn = $null } }
        if ($e.Claim -eq 'everyone') { return [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; Role = $e.Role; Login = 'c:0(.s|true'; PrincipalType = 'everyone'; ObjectId = $null; GroupId = $null; SpUserId = 3; DisplayName = 'Everyone'; Email = $null; Upn = $null } }
        $u = $e.U
        [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; Role = $e.Role; Login = 'i:0#.f|membership|' + $u.Upn.ToLowerInvariant(); PrincipalType = $(if ($u.Type -eq 'Guest') { 'guest' } else { 'user' }); ObjectId = $u.Id; GroupId = $null; SpUserId = (1000 + $u.Index); DisplayName = $u.Display; Email = $u.Mail; Upn = $u.Upn }
    }

    # ---------------------------------------------------------------- spo-sites (sweep, six weekly loads)
    $total += Demo-LandSweep $ctx -Feed 'spo-sites' -Dates $dates -Build {
        param($when, $newest)
        $rows = foreach ($x in $sites) {
            if ($x.Created -gt $when) { continue }
            if ($newest -and $vanish.ContainsKey($x.Url)) { continue }
            $last = $now.AddDays(-$x.ActDays); if ($last -gt $when) { $last = $when.AddDays(-2) }
            [ordered]@{ SiteId = $x.Id; WebUrl = $x.Url; DisplayName = $x.Title; CreatedDateTime = (Demo-Iso $x.Created); LastModifiedDateTime = (Demo-Iso $last); IsPersonalSite = [int]$x.Personal }
        }
        @{ Spo_Site = @($rows) }
    }
    # ---------------------------------------------------------------- graph-report-sharepoint-site-usage (six weekly loads: the storage history)
    $total += Demo-LandSweep $ctx -Feed 'graph-report-sharepoint-site-usage' -Dates $dates -Build {
        param($when, $newest)
        $back = [math]::Round(($now - $when).TotalDays / 7)
        $rows = foreach ($x in $sites) {
            if ($x.Created -gt $when) { continue }
            if ($newest -and $vanish.ContainsKey($x.Url)) { continue }
            $f = if ($x.Jump -and -not $newest) { 0.25 } else { 1 - 0.018 * $back }
            $bytes = [long]($x.Bytes * $f)
            $last = $now.AddDays(-$x.ActDays); if ($last -gt $when) { $last = $when.AddDays(-2) }
            $files = [int]([math]::Max(1, $bytes / 2.3e6))
            $tpl = if ($x.Personal) { 'OneDrive' } elseif ($x.Kind -eq 'team') { 'Group' } elseif ($x.Kind -eq 'communication') { 'Communication Site' } else { 'Team Site' }
            $ou = if ($x.OwnerId -and $byId.ContainsKey($x.OwnerId)) { $byId[$x.OwnerId] } else { $null }
            [ordered]@{ Report_Refresh_Date = (& $dayStr $when.AddDays(-2)); Site_Id = $x.Id; Site_URL = $x.Url; Owner_Display_Name = $(if ($ou) { $ou.Display } else { $null }); Owner_Principal_Name = $(if ($ou) { $ou.Upn } else { $null })
                Is_Deleted = 'False'; Last_Activity_Date = (& $dayStr $last); File_Count = $files; Active_File_Count = [int]($files * 0.12); Page_View_Count = [int]($files * 0.5); Visited_Page_Count = [int]($files * 0.1)
                Storage_Used__Byte_ = "$bytes"; Storage_Allocated__Byte_ = "$([long]$x.Quota)"; Root_Web_Template = $tpl }
        }
        @{ Report_SharePointSiteUsageDetail = @($rows) }
    }

    # ---------------------------------------------------------------- the visit feeds: one item per visited non-personal site
    $visited = @($nonPersonal | Where-Object { $_.Visited })
    $lang = @(1033, 1033, 1033, 1033, 2057, 1036, 1031, 3082)
    # --- owners: two loads (a week apart), so the owner-change views have something
    foreach ($variant in 'old', 'new') {
        $items = [ordered]@{}
        foreach ($x in $visited) {
            if ($variant -eq 'old' -and $x.Created -gt $now.AddDays(-8)) { continue }
            if ($x.State -ne 'Active') { $items[$x.Url] = @{ Table = 'Spo_SiteOwner'; Rows = @(); VisitTable = 'Spo_SiteOwnerVisit'; Visit = [ordered]@{ SiteId = $null; SiteUrl = $x.Url; State = $x.State; GroupId = $null; HasOwnersGroup = $null } }; continue }
            $list = if ($variant -eq 'old') { $x.OwnersOld } else { $x.Owners }
            $rows = @(foreach ($e in $list) { & $ownerRow $x $e })
            $items[$x.Url] = @{ Table = 'Spo_SiteOwner'; Rows = $rows; VisitTable = 'Spo_SiteOwnerVisit'; Visit = [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; State = 'Active'; GroupId = $x.GroupId; HasOwnersGroup = [int](@($list | Where-Object { $_.Role -eq 'OwnersGroup' }).Count -gt 0) } }
        }
        $total += Demo-LandVisit $ctx -Feed 'spo-site-owners' -When $(if ($variant -eq 'old') { $now.AddDays(-7).AddHours(-3) } else { $now.AddHours(-3) }) -Items $items
    }
    # --- web
    $items = [ordered]@{}
    foreach ($x in $visited) {
        $row = [ordered]@{ SiteId = $null; SiteUrl = $x.Url; State = $x.State; GroupId = $null; Title = $null; Language = $null; TimeZoneId = $null; TimeZoneDescription = $null; Created = $null; LastItemModifiedDate = $null }
        if ($x.State -eq 'Active') { $row.SiteId = $x.Id; $row.GroupId = $x.GroupId; $row.Title = $x.Title; $row.Language = (Demo-Pick $ctx $lang); $row.TimeZoneId = 2; $row.TimeZoneDescription = '(UTC) Dublin, Edinburgh, Lisbon, London'
            $row.Created = (Demo-Iso $x.Created); $row.LastItemModifiedDate = (Demo-Iso $now.AddDays(-$x.ActDays)) }
        $items[$x.Url] = @{ Table = 'Spo_SiteWeb'; Rows = @($row) }
    }
    $total += Demo-LandVisit $ctx -Feed 'spo-site-web' -When $now.AddHours(-3) -Items $items
    # --- property bag
    $items = [ordered]@{}
    foreach ($x in $visited) {
        if ($x.State -ne 'Active') { $items[$x.Url] = @{ Table = 'Spo_SitePropertyBag'; Rows = @(); VisitTable = 'Spo_SitePropertyBagVisit'; Visit = [ordered]@{ SiteId = $null; SiteUrl = $x.Url; State = $x.State; GroupId = $null; KeyCount = $null } }; continue }
        $bag = [ordered]@{ vti_title = $x.Title; vti_extenderversion = '4.0.0.0'; vti_associateownergroup = '3'; vti_associatememberqroup = '5'; vti_associatevisitorgroup = '4' }
        if ($x.Class) { $bag['Classification'] = $x.Class }
        if ($x.RetClass) { $bag['contoso_retention'] = $x.RetClass }
        if ($x.GroupId) { $bag['vti_associategroups'] = '3;4;5' }
        # keys that exercise every class of the Setup page (docs\console.md): a deterministic hash of the URL decides, so no draw of the demo's random stream is used and no other pack's numbers move
        $hh = 0; foreach ($ch in $x.Url.ToCharArray()) { $hh = ($hh * 31 + [int]$ch) % 1000003 }
        $bag['__InheritsMasterUrl'] = 'True'; $bag['__NavigationShowSiblings'] = $(if ($hh % 3 -eq 0) { 'True' } else { 'False' })           # written by the platform
        $bag['contoso_policy_version'] = '2024.1'                                                                                            # the same value everywhere
        $bag['contoso_siteref'] = 'REF-' + $x.Id.Substring(0, 8).ToUpperInvariant()                                                          # one value per site: an identifier
        $bag['contoso_charter'] = ('Charter text of the site. ' * 16) + $x.Id                                                                # a long value
        if ($hh % 50 -eq 7) { $bag['contoso_pilot'] = 'yes' }; if ($hh % 40 -eq 11) { $bag['contoso_legacy_owner'] = 'owner-' + ($hh % 3) }  # on very few sites
        if ($hh % 20 -ne 3) { $bag['contoso_sensitivity'] = @('Open', 'Internal', 'Confidential', 'Restricted')[([int][math]::Floor($hh / 7)) % 4] }    # candidates
        if ($hh % 5 -lt 3) { $bag['contoso_region'] = @('North', 'South', 'East', 'West', 'Central')[([int][math]::Floor($hh / 11)) % 5] }
        if ($hh % 5 -eq 4) { $bag['contoso_lifecycle'] = @('Active', 'Review', 'Closing')[([int][math]::Floor($hh / 13)) % 3] }
        $rows = @(foreach ($k in $bag.Keys) { [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; PropertyKey = $k; PropertyKeyRaw = $k; PropertyValue = [string]$bag[$k] } })
        $items[$x.Url] = @{ Table = 'Spo_SitePropertyBag'; Rows = $rows; VisitTable = 'Spo_SitePropertyBagVisit'; Visit = [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; State = 'Active'; GroupId = $x.GroupId; KeyCount = $rows.Count } }
    }
    $total += Demo-LandVisit $ctx -Feed 'spo-site-propertybag' -When $now.AddHours(-3) -Items $items
    # --- tenant admin properties
    $items = [ordered]@{}
    foreach ($x in $visited) {
        if ($noAdminRead.ContainsKey($x.Url)) { continue }
        $st = $x.State
        if ($deniedAdmin.ContainsKey($x.Url)) { $st = 'Denied' } elseif ($notFoundAdmin.ContainsKey($x.Url)) { $st = 'NotFound' }
        if ($st -ne 'Active') {
            $http = switch ($st) { 'Deleted' { 404 } 'Locked' { 423 } 'Denied' { 403 } default { 404 } }
            $items[$x.Url] = @{ Table = 'Spo_SiteAdmin'; Rows = @(); VisitTable = 'Spo_SiteAdminVisit'; Visit = [ordered]@{ SiteId = $(if ($st -in 'Denied', 'NotFound') { $x.Id } else { $null }); SiteUrl = $x.Url; State = $st; HttpStatus = $http; GroupId = $null; PropertyCount = $null; Detail = $null } }; continue
        }
        $row = [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; GroupId = $x.GroupId; Url = $x.Url; Title = $x.Title; Template = $x.Template; Status = 'Active'; RestrictContentOrgWideSearch = $x.Rcd; SharingCapability = $x.Sharing
            LockState = $(if ($lockedAdmin.ContainsKey($x.Url)) { $lockedAdmin[$x.Url] } else { 'Unlock' }); SensitivityLabel = $x.Label; RestrictedAccessControl = 0; RestrictedAccessControlGroups = '[]'; DenyAddAndCustomizePages = 2
            ConditionalAccessPolicy = 0; BlockDownloadPolicy = 0; ArchiveStatus = $(if ($archived.ContainsKey($x.Url)) { 'FullyArchived' } else { 'NotArchived' }); IsTeamsConnected = $x.Teams; LastContentModifiedDate = (Demo-Iso $now.AddDays(-$x.ActDays)) }
        $items[$x.Url] = @{ Table = 'Spo_SiteAdmin'; Rows = @($row); VisitTable = 'Spo_SiteAdminVisit'; Visit = [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; State = 'Active'; HttpStatus = 200; GroupId = $x.GroupId; PropertyCount = 18; Detail = $null } }
    }
    $total += Demo-LandVisit $ctx -Feed 'spo-site-admin' -When $now.AddHours(-3) -Items $items
    # --- access: role assignments on the root web (+ the members of the site groups, written into the same load below)
    $roles = @{ Full = @(1073741829, 'Full Control', 5, 2147483647); Edit = @(1073741830, 'Edit', 6, 1011028719); Read = @(1073741826, 'Read', 2, 138612833) }
    $items = [ordered]@{}; $members = @{}
    $tid = $ctx.TenantId
    $btN = 0     # planted cases of the below-top signal, by position (no random draw, so no other figure of the demo moves): the 2nd site read has two sharing-link groups, the 3rd one a person with Limited Access
    $mkRa = { param($x, $prin, $ptype, $login, $title, $role) [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; PrincipalId = $prin; PrincipalType = $ptype; LoginName = $login; Title = $title; Email = $null; RoleId = $role[0]; RoleName = $role[1]; RoleTypeKind = $role[2]; BasePermissionsLow = $role[3] } }
    foreach ($x in $visited) {
        if ($x.State -ne 'Active') { $items[$x.Url] = @{ Table = 'Spo_SiteRoleAssignment'; Rows = @(); VisitTable = 'Spo_SiteAccessVisit'; Visit = [ordered]@{ SiteId = $null; SiteUrl = $x.Url; State = $x.State; GroupId = $null; Assignments = $null; RoleRows = $null; SiteGroups = $null; GroupsNotRead = $null; MemberRows = $null; Truncated = $null; TruncatedReason = $null } }; continue }
        if ($noAdminRead.ContainsKey($x.Url) -and (Demo-Chance $ctx 0.5)) { continue }
        $ra = [System.Collections.Generic.List[object]]::new(); $gm = [System.Collections.Generic.List[object]]::new()
        $ra.Add((& $mkRa $x 3 8 "SharePoint:$($x.Id):owners" "$($x.Title) Owners" $roles.Full)); $ra.Add((& $mkRa $x 4 8 "SharePoint:$($x.Id):members" "$($x.Title) Members" $roles.Edit)); $ra.Add((& $mkRa $x 5 8 "SharePoint:$($x.Id):visitors" "$($x.Title) Visitors" $roles.Read))
        foreach ($e in @($x.Owners | Where-Object { $_.U })) { $u = $e.U; $gm.Add([ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; GroupId = 3; GroupTitle = "$($x.Title) Owners"; MemberId = (1000 + $u.Index); LoginName = 'i:0#.f|membership|' + $u.Upn.ToLowerInvariant(); PrincipalType = 1; Title = $u.Display; Email = $u.Mail }) }
        $nm = Demo-Int $ctx 2 6
        for ($m = 0; $m -lt $nm; $m++) { $mu = Demo-Pick $ctx $ctx.Members; $gm.Add([ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; GroupId = 4; GroupTitle = "$($x.Title) Members"; MemberId = (1000 + $mu.Index); LoginName = 'i:0#.f|membership|' + $mu.Upn.ToLowerInvariant(); PrincipalType = 1; Title = $mu.Display; Email = $mu.Mail }) }
        if ($x.GroupId -and $x.Fault -ne 'GroupGone') {
            $ra.Add((& $mkRa $x 6 4 "c:0o.c|federateddirectoryclaimprovider|$($x.GroupId)_o" "$($x.Title) Owners" $roles.Full)); $ra.Add((& $mkRa $x 7 4 "c:0o.c|federateddirectoryclaimprovider|$($x.GroupId)" "$($x.Title)" $roles.Edit))
        }
        if ($everyone.ContainsKey($x.Url)) {
            switch ($everyone[$x.Url]) {
                'EEEURead' { $ra.Add((& $mkRa $x 9 4 "c:0-.f|rolemanager|spo-grid-all-users/$tid" 'Everyone except external users' $roles.Read)) }
                'Edit' { $ra.Add((& $mkRa $x 8 4 'c:0(.s|true' 'Everyone' $roles.Edit)) }
                default { $ra.Add((& $mkRa $x 8 4 'c:0(.s|true' 'Everyone' $roles.Read)) }
            }
        }
        $btN++
        $lim = @(1073741825, 'Limited Access', 1, 134287360)
        if ($btN -eq 2) {
            $ra.Add((& $mkRa $x 21 8 'SharingLinks.0c1d2e3f-0000-4000-8000-00000000a001.AnonymousView.0c1d2e3f-0000-4000-8000-00000000b001' 'SharingLinks.0c1d2e3f-0000-4000-8000-00000000a001.AnonymousView.0c1d2e3f-0000-4000-8000-00000000b001' $lim))
            $ra.Add((& $mkRa $x 22 8 'SharingLinks.0c1d2e3f-0000-4000-8000-00000000a002.OrganizationEdit.0c1d2e3f-0000-4000-8000-00000000b002' 'SharingLinks.0c1d2e3f-0000-4000-8000-00000000a002.OrganizationEdit.0c1d2e3f-0000-4000-8000-00000000b002' $lim))
        }
        elseif ($btN -eq 3) { $ra.Add((& $mkRa $x 23 1 ('i:0#.f|membership|' + $ctx.Members[0].Upn.ToLowerInvariant()) $ctx.Members[0].Display $lim)) }
        $items[$x.Url] = @{ Table = 'Spo_SiteRoleAssignment'; Rows = $ra.ToArray(); VisitTable = 'Spo_SiteAccessVisit'; Visit = [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; State = 'Active'; GroupId = $x.GroupId; Assignments = $ra.Count; RoleRows = $ra.Count; SiteGroups = 3; GroupsNotRead = 0; MemberRows = $gm.Count; Truncated = 0; TruncatedReason = $null } }
        $members[$x.Url] = $gm.ToArray()
    }
    $total += Demo-LandVisit $ctx -Feed 'spo-site-access' -When $now.AddHours(-3) -Items $items
    $loadId = [long]@(Invoke-MggQuery -Store $s -Sql "SELECT MAX(LoadId) AS L FROM ""Load"" WHERE Feed = 'spo-site-access' AND Status = 'Complete'")[0].L
    $null = Use-MggTransaction -Store $s -Script { foreach ($k in $members.Keys) { $total += Demo-WriteTable $ctx 'Spo_SiteGroupMember' $members[$k] $loadId $now.AddHours(-3) $k } }
    $null = Update-MggCurrentView -Store $s -Feed 'spo-site-access'
    $null = Sync-MggIndexes -Store $s -Feed 'spo-site-access' -Analyze       # Spo_SiteGroupMember is written after the visit load: its join-key indexes are built now
    $total += @($members.Values | ForEach-Object { $_.Count } | Measure-Object -Sum).Sum

    # ---------------------------------------------------------------- the preservation hold library (retention pack)
    $libN = [int](150 * $sc); $heavyN = [int]([math]::Max(4, 9 * $sc)); $noLibN = 8
    $libSites = @($visited | Where-Object { $_.State -eq 'Active' } | Sort-Object { $ctx.Rng.Next() } | Select-Object -First $libN)
    $lib = @{}; foreach ($x in $libSites) { $lib[$x.Url] = 1 }
    $heavy = @{}; foreach ($x in ($libSites | Select-Object -First $heavyN)) { $heavy[$x.Url] = 1 }
    $noLib = @{}; foreach ($x in ($libSites | Select-Object -Skip $heavyN -First $noLibN)) { $noLib[$x.Url] = 1 }
    $exts = @(@('docx', 38), @('xlsx', 18), @('pdf', 20), @('pptx', 9), @('msg', 6), @('txt', 3), @('png', 3), @('zip', 2), @('one', 1))
    $labels = @('Contract', 'Legal hold', 'Finance record')
    $iso = { param($d) if ($d) { Demo-Iso $d } else { $null } }
    $items = [ordered]@{}; $itemSeq = 0; $oddLeft = 6
    foreach ($x in $visited) {
        if ($x.State -ne 'Active') { $items[$x.Url] = @{ Table = 'Spo_SitePreservationHold'; Rows = @(); VisitTable = 'Spo_SitePreservationHoldVisit'; Visit = [ordered]@{ SiteId = $null; SiteUrl = $x.Url; State = $x.State; GroupId = $null; ItemsRead = $null; Pages = $null; FoldersSkipped = $null; Truncated = $null; TruncatedReason = $null; LibraryItemCount = $null; FieldsUsed = $null; HeldBytes = $null; SizeBytes = $null } }; continue }
        if (-not $lib.ContainsKey($x.Url) -or $noLib.ContainsKey($x.Url)) {
            $items[$x.Url] = @{ Table = 'Spo_SitePreservationHold'; Rows = @(); VisitTable = 'Spo_SitePreservationHoldVisit'; Visit = [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; State = 'NoLibrary'; GroupId = $x.GroupId; ItemsRead = 0; Pages = 0; FoldersSkipped = 0; Truncated = 0; TruncatedReason = $null; LibraryItemCount = 0; FieldsUsed = $null; HeldBytes = 0; SizeBytes = 0 } }; continue
        }
        $isHeavy = $heavy.ContainsKey($x.Url)
        $n = if ($isHeavy) { Demo-Int $ctx 150 280 } else { [int]([math]::Min(70, 4 + [math]::Exp($ctx.Rng.NextDouble() * 3.6))) }
        $rows = [System.Collections.Generic.List[object]]::new(); $held = 0L; $sz = 0L
        for ($i = 0; $i -lt $n; $i++) {
            $itemSeq++
            $ext = Demo-Weighted $ctx $exts
            $size = [long]([math]::Exp(11.5 + (2.4 * $ctx.Rng.NextDouble() - 1.2)) * $(if ($isHeavy) { 30 } else { 1 }))
            $ver = if (Demo-Chance $ctx 0.12) { Demo-Int $ctx 8 40 } else { Demo-Int $ctx 1 4 }
            $tot = [long]($size * (1 + ($ver - 1) * 0.7 * $ctx.Rng.NextDouble()))
            $created = $now.AddDays(-(Demo-Int $ctx 60 2900))
            $modified = $created.AddDays((Demo-Int $ctx 0 ([int][math]::Max(1, ($now - $created).TotalDays - 20))))
            $entered = $modified.AddDays((Demo-Int $ctx 1 ([int][math]::Max(2, ($now - $modified).TotalDays))))
            if ($entered -gt $now) { $entered = $now.AddDays(-5) }
            $cs = & $iso $created; $ms = & $iso $modified; $es = & $iso $entered
            if ($oddLeft -gt 0 -and (Demo-Chance $ctx 0.004)) { $oddLeft--; $r = Demo-Int $ctx 0 2; if ($r -eq 0) { $cs = '1601-01-01T00:00:00Z' } elseif ($r -eq 1) { $cs = '2099-01-01T00:00:00Z' } else { $cs = $null; $ms = $null; $es = $null } }
            $lab = if (Demo-Chance $ctx 0.06) { Demo-Pick $ctx $labels } else { $null }
            $rows.Add([ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; ItemId = $itemSeq; Extension = $ext; SizeBytes = $size; TotalSizeBytes = [math]::Max($size, $tot); TotalFileStreamSizeBytes = $size; VersionString = "$ver.0"; VersionCount = $ver
                Created = $cs; Modified = $ms; EnteredUtc = $es; FileModifiedUtc = $ms; RetentionLabel = $lab; LabelAppliedUtc = $(if ($lab) { & $iso $modified.AddDays(2) } else { $null }) })
            $held += [math]::Max($size, $tot); $sz += $size
        }
        $items[$x.Url] = @{ Table = 'Spo_SitePreservationHold'; Rows = $rows.ToArray(); VisitTable = 'Spo_SitePreservationHoldVisit'; Visit = [ordered]@{ SiteId = $x.Id; SiteUrl = $x.Url; State = 'Active'; GroupId = $x.GroupId; ItemsRead = $rows.Count; Pages = [int][math]::Ceiling($rows.Count / 100.0); FoldersSkipped = 0
            Truncated = 0; TruncatedReason = $null; LibraryItemCount = $rows.Count; FieldsUsed = 'ext,label,total,ver'; HeldBytes = $held; SizeBytes = $sz } }
    }
    $total += Demo-LandVisit $ctx -Feed 'spo-site-preservation-hold' -When $now.AddHours(-3) -Items $items
    $total
}



