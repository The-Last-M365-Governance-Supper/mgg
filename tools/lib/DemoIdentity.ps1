# DemoIdentity.ps1 - the identity and licences area of the demo store (tools\New-MggDemoStore.ps1): users, sign-in activity, authentication methods,
# licences, user licences, licensing groups, and the setup tables of the identity and licences packs. All invented (contoso).
# Feeds: graph-users, graph-user-signin-activity, graph-user-auth-methods, graph-licenses, graph-user-licenses, graph-licensing-groups.
# (graph-directory-role-assignments belongs to the Apps area; it lists $ctx.Admins as the holders of privileged roles.)
Set-StrictMode -Off

function Add-MggDemoIdentity($ctx) {
    $total = 0
    $now = $ctx.Now
    $weeks = -35, -28, -21, -14, -7, 0
    $dates = @($weeks | ForEach-Object { $now.AddDays($_).AddMinutes(-45) })
    $lastDate = $dates[-1]
    $users = $ctx.Users
    $adminIds = @{}; foreach ($a in $ctx.Admins) { $adminIds[$a.Id] = 1 }

    # ---------------------------------------------------------------- per-user facts (one draw per user, in order: the same on every run)
    $Fact = @{}
    foreach ($u in $users) {
        $f = @{}
        $isAdmin = $adminIds.ContainsKey($u.Id)
        # last sign-in, in days ago ($null = none on record)
        if ($u.Type -eq 'Guest') {
            $f.State = 'Accepted'; $f.StateChanged = $u.Created.AddDays(2)
            $r = $ctx.Rng.NextDouble()
            if ($r -lt 0.09) { $f.State = 'PendingAcceptance'; $f.StateChanged = $now.AddDays(-(Demo-Int $ctx 35 200)); $f.SignIn = $null }
            elseif ($r -lt 0.24) { $f.SignIn = $null }
            elseif ($r -lt 0.50) { $f.SignIn = (Demo-Int $ctx 95 420) }
            else { $f.SignIn = (Demo-Int $ctx 0 60) }
        }
        elseif (-not $u.Enabled) { $f.SignIn = (Demo-Int $ctx 60 500) }
        elseif ($isAdmin) { $f.SignIn = (Demo-Int $ctx 0 5) }
        else {
            $r = $ctx.Rng.NextDouble()
            if ($r -lt 0.80) { $f.SignIn = (Demo-Int $ctx 0 14) } elseif ($r -lt 0.92) { $f.SignIn = (Demo-Int $ctx 15 89) } elseif ($r -lt 0.97) { $f.SignIn = (Demo-Int $ctx 91 400) } else { $f.SignIn = $null }
        }
        if ($f.SignIn -ne $null -and ($now - $u.Created).TotalDays -lt $f.SignIn) { $f.SignIn = [int][math]::Max(0, ($now - $u.Created).TotalDays - 1) }
        if ($u.Created -gt $now.AddDays(-20) -and $u.Type -eq 'Member') { $f.SignIn = (Demo-Int $ctx 0 3) }
        # strongest sign-in method tier, now and at the earlier load: 1 phishing-resistant, 2 strong app, 3 phone, 4 none
        if ($u.Type -eq 'Member' -and $u.Enabled) {
            $w = if ($isAdmin) { @(@(1, 38), @(2, 48), @(3, 11), @(4, 3)) } else { @(@(1, 13), @(2, 56), @(3, 28), @(4, 3)) }
            $f.Tier = Demo-Weighted $ctx $w; $f.TierBefore = $f.Tier
            $r = $ctx.Rng.NextDouble()
            if ($r -lt 0.07 -and $f.Tier -lt 4) { $f.TierBefore = $f.Tier + 1 } elseif ($r -gt 0.985 -and $f.Tier -ge 3) { $f.TierBefore = 2 }
        }
        $Fact[$u.Id] = $f
    }

    # recorded use versus sign-in (tools\lib\DemoCore.ps1, $ctx.DemoUse; the use itself is in DemoCollab.ps1): [0] signed in yesterday, [1] has no sign-in on record
    if ($ctx.DemoUse -and $ctx.DemoUse.Count -ge 1) { $Fact[$ctx.DemoUse[0].Id].SignIn = 1 }
    if ($ctx.DemoUse -and $ctx.DemoUse.Count -ge 2) { $Fact[$ctx.DemoUse[1].Id].SignIn = $null }

    # ---------------------------------------------------------------- licences: the pool, the groups, the assignments
    $sk = $ctx.Skus
    $E5 = $sk[0]; $E3 = $sk[1]; $F3 = $sk[2]; $PBI = $sk[3]; $VIS = $sk[4]; $PH = $sk[5]
    $FREE = @{ Id = (Demo-Guid 'sku' 11); Part = 'FLOW_FREE'; Name = 'Power Automate Free'; Price = 0 }
    $PBS = @{ Id = (Demo-Guid 'sku' 12); Part = 'POWER_BI_STANDARD'; Name = 'Power BI (free)'; Price = 0 }
    $P2 = @{ Id = (Demo-Guid 'sku' 13); Part = 'AAD_PREMIUM_P2'; Name = 'Microsoft Entra ID P2'; Price = 9 }
    $TRIAL = @{ Id = (Demo-Guid 'sku' 14); Part = 'TEAMS_EXPLORATORY'; Name = 'Teams Exploratory'; Price = 0 }
    $MTR = @{ Id = (Demo-Guid 'sku' 15); Part = 'Microsoft_Teams_Rooms_Pro'; Name = 'Microsoft Teams Rooms Pro'; Price = 25 }          # the meeting-room device licence
    $allSkus = @($E5, $E3, $F3, $PBI, $VIS, $PH, $FREE, $PBS, $P2, $TRIAL, $MTR)
    $plans = @{}
    foreach ($s in $allSkus) {
        $plans[$s.Id] = @('TEAMS1', 'EXCHANGE_S_ENTERPRISE', 'SHAREPOINTENTERPRISE', 'YAMMER_ENTERPRISE', 'SWAY') |
            ForEach-Object { [ordered]@{ servicePlanId = (Demo-Guid "plan-$($s.Part)" $_.Length); servicePlanName = $_; provisioningStatus = 'Success'; appliesTo = 'User' } }
    }
    $grp = @{}
    $gdef = @(@('E5', 'LIC-M365-E5', $E5, 'Dynamic'), @('E3', 'LIC-M365-E3', $E3, 'Dynamic'), @('F3', 'LIC-M365-F3', $F3, 'Dynamic'), @('PBI', 'LIC-PowerBI-Pro', $PBI, ''), @('VIS', 'LIC-Visio', $VIS, ''),
              @('PH', 'LIC-TeamsPhone', $PH, ''), @('P2', 'LIC-Entra-P2', $P2, ''), @('OLD', 'LIC-Legacy-Trial', $null, ''))
    $gi = 0; foreach ($g in $gdef) { $grp[$g[0]] = @{ Id = (Demo-Guid 'licgroup' $gi); Name = $g[1]; Sku = $g[2]; Kind = $g[3]; Members = [System.Collections.Generic.List[string]]::new() }; $gi++ }
    $disabledByGroup = @{ E5 = @($plans[$E5.Id][3].servicePlanId); F3 = @($plans[$F3.Id][4].servicePlanId, $plans[$F3.Id][3].servicePlanId) }

    $assign = [System.Collections.Generic.List[object]]::new()      # one per user, licence and way
    function AddA($u, $sku, $gkey, $state, $err, $updDays, $lost) {
        $g = $null; if ($gkey) { $g = $grp[$gkey] }
        $dis = ''; if ($gkey -and $disabledByGroup.ContainsKey($gkey)) { $dis = ($disabledByGroup[$gkey] -join ';') }
        $assign.Add(@{ U = $u; Sku = $sku; Group = $g; State = $state; Error = $err; Upd = $updDays; Dis = $dis; Lost = $lost })
        if ($g) { $null = $g.Members.Add($u.Id) }
    }
    $deptSku = @{ Engineering = 'E5'; IT = 'E5'; Legal = 'E5'; Research = 'E5'; Facilities = 'F3'; 'Customer Support' = 'F3' }
    $keyOf = @{ E5 = $E5; E3 = $E3; F3 = $F3 }
    $e5err = 0; $mix = 0
    foreach ($u in $users) {
        if ($u.Type -eq 'Guest') { if ($u.Index % 29 -eq 0 -and $u.Enabled) { AddA $u $E3 $null 'Active' $null (Demo-Int $ctx 40 300) $false }; continue }
        $key = $(if ($u.Dept) { $deptSku[$u.Dept] }); if (-not $key) { $key = 'E3' }
        if (Demo-Chance $ctx 0.03) { $key = Demo-Pick $ctx @('E5', 'E3', 'F3') }
        if (-not $u.Enabled -and (Demo-Chance $ctx 0.25)) { continue }          # some leavers were cleaned up; the rest still hold their licences
        $viaGroup = Demo-Chance $ctx 0.72
        $upd = if (Demo-Chance $ctx 0.012) { Demo-Int $ctx 0 6 } else { Demo-Int $ctx 8 400 }
        $state = 'Active'; $err = $null
        if ($key -eq 'E5' -and $viaGroup -and $u.Enabled -and $e5err -lt 8 -and (Demo-Chance $ctx 0.02)) { $state = 'Error'; $err = 'CountViolation'; $e5err++ }
        elseif ($viaGroup -and $u.Enabled -and $mix -lt 4 -and (Demo-Chance $ctx 0.01)) { $state = 'ActiveWithError'; $err = 'ProhibitedInUsageLocationViolation'; $mix++ }
        AddA $u $keyOf[$key] $(if ($viaGroup) { $key } else { $null }) $state $err $upd $false
        if ($viaGroup -and $state -eq 'Active' -and (Demo-Chance $ctx 0.045)) { AddA $u $keyOf[$key] $null 'Active' $null (Demo-Int $ctx 8 400) $false }   # direct as well: 'Direct and group'
        if ($key -eq 'E3' -and $u.Enabled -and (Demo-Chance $ctx 0.012)) { AddA $u $E5 $null 'Active' $null (Demo-Int $ctx 8 400) $false }                # two of one family
        if (Demo-Chance $ctx 0.09) { $g2 = Demo-Chance $ctx 0.7; AddA $u $PBI $(if ($g2) { 'PBI' } else { $null }) 'Active' $null (Demo-Int $ctx 8 400) $false }
        if (Demo-Chance $ctx 0.03) { AddA $u $VIS $(if (Demo-Chance $ctx 0.5) { 'VIS' } else { $null }) 'Active' $null (Demo-Int $ctx 8 400) $false }
        if (Demo-Chance $ctx 0.10) { AddA $u $PH $(if (Demo-Chance $ctx 0.8) { 'PH' } else { $null }) 'Active' $null (Demo-Int $ctx 8 400) $false }
        if ($adminIds.ContainsKey($u.Id) -or (Demo-Chance $ctx 0.04)) { AddA $u $P2 $(if (Demo-Chance $ctx 0.6) { 'P2' } else { $null }) 'Active' $null (Demo-Int $ctx 8 400) $false }
        if (Demo-Chance $ctx 0.6) { AddA $u $FREE $null 'Active' $null (Demo-Int $ctx 8 400) $false }
        if (Demo-Chance $ctx 0.7) { AddA $u $PBS $null 'Active' $null (Demo-Int $ctx 8 400) $false }
        if ($u.Index % 53 -eq 0 -and $u.Enabled) { AddA $u $PBI $null 'Active' $null 300 $true }                                                         # held earlier, taken back since
    }
    # holders through a group they are not (or no longer) a member of: a few, normal
    $stray = @{}; $notMember = @{}
    foreach ($u in $ctx.Members) { if ($stray.Count -ge 6) { break }; if ($u.Index % 211 -eq 3 -and $u.Enabled) { AddA $u $PH 'PH' 'Active' $null 20 $false; $stray[$u.Id] = 1 } }
    foreach ($u in $ctx.Members) { if ($stray.ContainsKey($u.Id)) { $notMember[$u.Id] = 1 } }
    # the new trial licence: held by a few, only in the newest load
    foreach ($u in ($ctx.Members | Select-Object -First 25)) { AddA $u $TRIAL $null 'Active' $null 3 $false }
    # disabled shared-mailbox accounts that still hold a licence (no random draws here: the rest of the demo is unchanged). tools\lib\DemoMailboxes.ps1 gives each its Exchange side by Plan:
    #   small = under the limit, no archive, no hold (reclaim 3)    big = over 50 GB (kept 4)    arch = has an archive (kept 4)    hold = on litigation hold (kept 4)
    #   nosize = Exchange has a mailbox row but no size from either feed (not checked 6)    policy = Phone System kept on shared mailboxes by the keep list (kept by policy 5)
    #   archive = under the limit, but a records archive by its name (reclaim 3 with a NameHint: the reader should look twice)
    $plans2 = @('small', 'small', 'small', 'small', 'big', 'big', 'big', 'arch', 'arch', 'hold', 'hold', 'nosize', 'nosize', 'policy', 'policy', 'archive')
    $sharedAcc = [System.Collections.Generic.List[object]]::new(); $ctx.LicShared = [System.Collections.Generic.List[object]]::new()
    $sh = @($ctx.Mailboxes | Where-Object { $_.Type -eq 'SharedMailbox' }); $si = 0
    foreach ($plan in $plans2) {
        if ($si -ge $sh.Count) { break }
        $m = $sh[$si]
        $pu = [ordered]@{ Index = 100000 + $si; Id = $m.UserId; First = $m.Display; Last = ''; Display = $m.Display; Alias = $m.Alias; Type = 'Member'; Dept = $ctx.Departments[$si % $ctx.Departments.Count]
                          Title = $null; City = $null; Country = 'GB'; Office = $null; Created = $now.AddDays(-400); Enabled = 0; Manager = $null; Upn = $m.Upn; Mail = $m.Smtp }
        if ($plan -eq 'archive') { $pu.Display = 'Finance Records Archive' }
        $sharedAcc.Add($pu); $ctx.LicShared.Add(@{ Smtp = $m.Smtp; Plan = $plan })
        if ($plan -eq 'policy') { AddA $pu $PH $null 'Active' $null 150 $false } else { AddA $pu $E3 $null 'Active' $null 150 $false }
        $si++
    }
    # room and equipment accounts that hold a licence (deterministic): the user licence rows of rooms with Index % 5 = 0 are added in the licence loads below (a full suite on a plain room);
    # here the accounts exist in the directory (disabled, as room accounts normally are; Index % 10 = 0 enabled) and three rooms hold the meeting-room device licence. Licence_Reclaim: Attention.
    $roomAcc = [System.Collections.Generic.List[object]]::new(); $mtrRooms = 0
    foreach ($rm in @($ctx.Rooms)) {
        $suite = ($rm.Index % 5 -eq 0); $dev = (-not $suite -and -not $rm.Equipment -and $rm.Index % 7 -eq 3 -and $mtrRooms -lt 3)
        if (-not ($suite -or $dev)) { continue }
        $pu = [ordered]@{ Index = 200000 + $rm.Index; Id = (Demo-Guid 'roomuser' $rm.Index); First = $rm.Display; Last = ''; Display = $rm.Display; Alias = ($rm.Email -split '@')[0]; Type = 'Member'; Dept = $null
                          Title = $null; City = $null; Country = 'GB'; Office = $null; Created = $rm.Created; Enabled = $(if ($suite -and $rm.Index % 10 -eq 0) { 1 } else { 0 }); Manager = $null; Upn = $rm.Email; Mail = $rm.Email }
        $roomAcc.Add($pu); if ($dev) { AddA $pu $MTR $null 'Active' $null 120 $false; $mtrRooms++ }
    }
    # group-based licensing monitoring (Licence_Reconcile, Licence_Projection, docs\grafana-licences.md): planted, deterministic, no random draws
    #   COMPLIANCE_ADDON  given by the group LIC-Compliance only; 2 direct assignments, 3 members in error (CountViolation) because the pool is empty (50 units, 50 consumed), 1 holder who is no longer a member
    #   PROJECT_ADDON     direct only, no licensing group.   GROWING_ADDON  200 consumed of 225 and growing 2.5 a week (out in about ten weeks); 8 disabled accounts with no mailbox hold it (Certain reclaim: about 3 weeks gained)
    #   TEAMS_EXPLORATORY (above) is the licence that appeared in the newest load and has one load of history.
    $CA = @{ Id = (Demo-Guid 'sku' 16); Part = 'COMPLIANCE_ADDON'; Name = 'Compliance add-on'; Price = 10 }
    $PA = @{ Id = (Demo-Guid 'sku' 17); Part = 'PROJECT_ADDON'; Name = 'Project add-on'; Price = 8 }
    $GA = @{ Id = (Demo-Guid 'sku' 18); Part = 'GROWING_ADDON'; Name = 'Growing add-on'; Price = 12 }
    foreach ($sx in @($CA, $PA, $GA)) {
        $plans[$sx.Id] = @("TEAMS1", "EXCHANGE_S_ENTERPRISE") | ForEach-Object { [ordered]@{ servicePlanId = (Demo-Guid "plan-$($sx.Part)" $_.Length); servicePlanName = $_; provisioningStatus = 'Success'; appliesTo = 'User' } }
    }
    $allSkus = @($allSkus) + @($CA, $PA, $GA)
    $grp['CA'] = @{ Id = (Demo-Guid 'licgroup' 20); Name = 'LIC-Compliance'; Sku = $CA; Kind = ''; Members = [System.Collections.Generic.List[string]]::new() }
    $monAcc = [System.Collections.Generic.List[object]]::new()
    for ($mi = 1; $mi -le 11; $mi++) {
        $monAcc.Add([ordered]@{ Index = 300000 + $mi; Id = (Demo-Guid 'monuser' $mi); First = "Monitoring account $mi"; Last = ''; Display = "Monitoring account $mi"; Alias = "monacc$mi"; Type = 'Member'; Dept = 'Operations'
                                Title = $null; City = $null; Country = 'GB'; Office = $null; Created = $now.AddDays(-300); Enabled = $(if ($mi -le 8) { 0 } else { 1 }); Manager = $null; Upn = "monacc$mi@contoso.com"; Mail = "monacc$mi@contoso.com" })
    }
    foreach ($u in @($monAcc | Select-Object -First 8)) { AddA $u $GA $null 'Active' $null 300 $false }                                  # disabled, no mailbox: Certain reclaim seats of GROWING_ADDON
    foreach ($u in @($ctx.Members | Where-Object { $_.Enabled -and $_.Type -eq 'Member' } | Select-Object -Skip 40 -First 192)) { AddA $u $GA $null 'Active' $null 300 $false }
    foreach ($u in @($monAcc | Select-Object -Skip 8 -First 2)) { AddA $u $CA $null 'Active' $null 300 $false }                          # the two direct assignments on the group-only licence
    $caMembers = @($ctx.Members | Where-Object { $_.Enabled -and $_.Type -eq 'Member' } | Select-Object -Skip 300 -First 50)
    $ci = 0; foreach ($u in $caMembers) { $ci++; if ($ci -le 47) { AddA $u $CA 'CA' 'Active' $null 300 $false } else { AddA $u $CA 'CA' 'Error' 'CountViolation' 5 $false } }   # 3 members whose assignment failed: the pool is empty
    $strayCa = $monAcc[10]; AddA $strayCa $CA "CA" "Active" $null 300 $false; $notMember[$strayCa.Id] = 1                                       # holds it through the group but is not a member of it any more
    foreach ($u in @($ctx.Members | Where-Object { $_.Enabled -and $_.Type -eq 'Member' } | Select-Object -Skip 600 -First 12)) { AddA $u $PA $null 'Active' $null 300 $false }
    # the do-not-delete list (engine setup table Setup_DoNotDelete): one account kept out of licence reclaim, one entry whose review date has passed, one whose account is gone
    $smallAcc = @($ctx.LicShared | Where-Object { $_.Plan -eq 'small' } | Select-Object -First 2)
    $assign = @($assign)

    # ---------------------------------------------------------------- graph-users: weekly loads
    $total += Demo-LandSweep $ctx -Feed 'graph-users' -Dates $dates -Build {
        param($when, $isNewest)
        $rows = [System.Collections.Generic.List[object]]::new()
        foreach ($u in (@($users) + @($sharedAcc) + @($roomAcc) + @($monAcc))) {
            if ($u.Created -gt $when) { continue }
            if ($isNewest -and $u.Type -eq 'Guest' -and $u.Index % 37 -eq 0) { continue }            # removed since the earlier load
            $f = $Fact[$u.Id]; $guest = $u.Type -eq 'Guest'; $mgr = if ($u.Manager) { $ctx.UserById[$u.Manager] } else { $null }
            $r = [ordered]@{
                Id = $u.Id; UserPrincipalName = $u.Upn; DisplayName = $u.Display; GivenName = $u.First; Surname = $u.Last; Mail = $u.Mail; MailNickname = $u.Alias; UserType = $u.Type
                AccountEnabled = $u.Enabled; CreatedDateTime = (Demo-Iso $u.Created); CreationType = $(if ($guest) { 'Invitation' } else { $null })
                ExternalUserState = $(if ($guest) { $f.State } else { $null }); ExternalUserStateChangeDateTime = $(if ($guest) { Demo-Iso $f.StateChanged } else { $null })
                Department = $u.Dept; JobTitle = $u.Title; CompanyName = $(if ($guest) { $null } else { 'Contoso Ltd' }); OfficeLocation = $(if ($guest) { $null } else { $u.Office }); City = $u.City; Country = $u.Country
                UsageLocation = $(if ($guest) { $null } else { $u.Country }); PreferredLanguage = $(if ($guest) { $null } else { 'en-GB' }); EmployeeId = $(if ($guest) { $null } else { 'E{0:D6}' -f (100000 + $u.Index) })
                EmployeeType = $(if ($guest) { $null } else { 'Employee' }); OnPremisesSyncEnabled = $(if ($guest) { $null } else { 1 }); OnPremisesLastSyncDateTime = $(if ($guest) { $null } else { Demo-Iso $when.AddHours(-2) })
                OnPremisesSamAccountName = $(if ($guest) { $null } else { $u.Alias.Replace('.', '') }); OnPremisesImmutableId = $(if ($guest) { $null } else { [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($u.Id.Substring(0, 12))) })
            }
            for ($i = 1; $i -le 15; $i++) { $r["ExtensionAttribute$i"] = $(if ($i -eq 1 -and -not $guest) { 'CC{0}' -f (100 + ($u.Index % 40)) } else { $null }) }
            # three more attributes with different shapes for the Setup page (docs\console.md): a unit, a type and an identifier; from the index only, no draw of the random stream
            if (-not $guest) {
                $r['ExtensionAttribute2'] = @('BU North', 'BU South', 'BU East', 'BU West', 'BU Central', 'BU Islands')[$u.Index % 6]
                $r['ExtensionAttribute3'] = @('Employee', 'Employee', 'Employee', 'Contractor', 'Intern', 'Service')[$u.Index % 6]
                $r['ExtensionAttribute4'] = 'PX{0:D7}' -f (4000000 + $u.Index)
            }
            $r.ManagerId = $(if ($mgr) { $mgr.Id } else { $null }); $r.ManagerUserPrincipalName = $(if ($mgr) { $mgr.Upn } else { $null })
            $r.ManagerDisplayName = $(if ($mgr) { $mgr.Display } else { $null }); $r.ManagerMail = $(if ($mgr) { $mgr.Mail } else { $null })
            $rows.Add($r)
        }
        @{ Entra_User = $rows }
    }

    # ---------------------------------------------------------------- graph-user-signin-activity
    $total += Demo-LandSweep $ctx -Feed 'graph-user-signin-activity' -Dates $dates[3..5] -Build {
        param($when, $isNewest)
        $rows = [System.Collections.Generic.List[object]]::new()
        foreach ($u in $users) {
            if ($u.Created -gt $when) { continue }
            $d = $Fact[$u.Id].SignIn
            $last = $null; $ni = $null; $ok = $null
            if ($d -ne $null) { $last = Demo-Iso $now.AddDays(-$d).AddHours(-3); $ok = $last; if ($u.Index % 3 -ne 0) { $ni = Demo-Iso $now.AddDays(-[math]::Max(0, $d - 1)).AddHours(-1) } }
            $rows.Add([ordered]@{ UserId = $u.Id; UserPrincipalName = $u.Upn; LastSignInDateTime = $last; LastNonInteractiveSignInDateTime = $ni; LastSuccessfulSignInDateTime = $ok })
        }
        @{ Entra_UserSignInActivity = $rows }
    }

    # ---------------------------------------------------------------- graph-user-auth-methods: a visit feed, read twice (a week ago, and now)
    $typesOf = @{ 1 = @('fido2AuthenticationMethod', 'microsoftAuthenticatorAuthenticationMethod'); 2 = @('microsoftAuthenticatorAuthenticationMethod'); 3 = @('phoneAuthenticationMethod'); 4 = @() }
    foreach ($pass in 'before', 'now') {
        $items = [ordered]@{}
        $when = if ($pass -eq 'before') { $now.AddDays(-8) } else { $now.AddMinutes(-20) }
        foreach ($u in $users) {
            if ($u.Type -ne 'Member' -or -not $u.Enabled -or $u.Created -gt $when) { continue }
            $f = $Fact[$u.Id]; $tier = if ($pass -eq 'before') { $f.TierBefore } else { $f.Tier }
            $types = @('passwordAuthenticationMethod') + @($typesOf[$tier])
            if ($tier -eq 4 -and $u.Index % 9 -eq 0) { $types += 'emailAuthenticationMethod' }
            if ($tier -le 2 -and $u.Index % 7 -eq 0) { $types += 'phoneAuthenticationMethod' }        # a phone beside the strong method
            if ($tier -eq 1 -and $u.Index % 5 -eq 0) { $types += 'windowsHelloForBusinessAuthenticationMethod' }
            $rows = @(foreach ($t in $types) {
                [ordered]@{ UserId = $u.Id; MethodType = $t; CreatedDateTime = (Demo-Iso $u.Created.AddDays(1 + ($u.Index % 60))) }
            })
            $items[$u.Id] = @{ Table = 'Entra_UserAuthMethod'; Rows = $rows; VisitTable = 'Entra_UserAuthMethodVisit'; Visit = [ordered]@{ UserId = $u.Id; State = 'Active'; MethodCount = $rows.Count } }
        }
        $total += Demo-LandVisit $ctx -Feed 'graph-user-auth-methods' -When $when -Items $items
    }

    # ---------------------------------------------------------------- graph-licenses: the pool, weekly
    $active = @{}; foreach ($a in $assign) { if (-not $a.Lost -and $a.State -ne 'Error') { $active[$a.Sku.Id] = 1 + $active[$a.Sku.Id] } }
    $enabledOf = @{}
    foreach ($s in $allSkus) {
        $c = [int]$active[$s.Id]
        $enabledOf[$s.Id] = switch ($s.Part) {
            'ENTERPRISEPREMIUM' { $c + 2 }          # nearly full, and the groups ask for more than it has
            'SPE_E3' { [int]($c * 1.10) } 'SPE_F1' { [int]($c * 1.30) } 'POWER_BI_PRO' { [int]($c * 1.12) } 'VISIOCLIENT' { [int]($c * 1.6) }
            'MCOEV' { $c + 9 }                       # grows fast: a short runway
            'COMPLIANCE_ADDON' { $c } 'GROWING_ADDON' { 225 } 'PROJECT_ADDON' { 40 }       # an empty pool; ten weeks of runway; room to spare
            'FLOW_FREE' { 10000 } 'POWER_BI_STANDARD' { 1000000 } 'AAD_PREMIUM_P2' { [int]($c * 1.2) } default { 100 }
        }
    }
    $total += Demo-LandSweep $ctx -Feed 'graph-licenses' -Dates $dates -Build {
        param($when, $isNewest)
        $wk = [math]::Round(($lastDate - $when).TotalDays / 7)
        $rows = foreach ($s in $allSkus) {
            if ($s.Part -eq 'TEAMS_EXPLORATORY' -and -not $isNewest) { continue }
            $c = [int]$active[$s.Id]
            $growth = switch ($s.Part) { 'GROWING_ADDON' { 0.0125 } 'MCOEV' { 0.040 } 'POWER_BI_PRO' { 0.006 } 'SPE_E3' { 0.004 } default { 0.002 } }
            $consumed = [int][math]::Round($c * [math]::Max(0.3, 1 - $growth * $wk))
            $enabled = $enabledOf[$s.Id]
            if (($s.Part -eq 'SPE_E3' -or $s.Part -eq 'SPE_F1') -and $wk -ge 3) { $enabled = [int]($enabled * 0.97) }     # seats were added over the weeks
            [ordered]@{ skuId = $s.Id; skuPartNumber = $s.Part; capabilityStatus = 'Enabled'; appliesTo = 'User'
                        prepaidUnits = (@{ enabled = $enabled; suspended = $(if ($s.Part -eq 'SPE_F1') { 5 } else { 0 }); warning = 0; lockedOut = 0 } | ConvertTo-Json -Compress)
                        consumedUnits = $consumed; servicePlans = (@($plans[$s.Id]) | ConvertTo-Json -Compress -Depth 4) }
        }
        @{ Entra_License = @($rows) }
    }

    # ---------------------------------------------------------------- graph-user-licenses: weekly
    $total += Demo-LandSweep $ctx -Feed 'graph-user-licenses' -Dates $dates -Build {
        param($when, $isNewest)
        $ageDays = ($lastDate - $when).TotalDays
        $rows = [System.Collections.Generic.List[object]]::new()
        foreach ($a in $assign) {
            $u = $a.U
            if ($a.Lost -and $isNewest) { continue }
            if ($u.Created -gt $when) { continue }
            if ($u.Type -eq 'Member' -and $u.Index % 13 -eq 4 -and $a.Sku.Part -notin 'FLOW_FREE', 'POWER_BI_STANDARD', 'COMPLIANCE_ADDON', 'GROWING_ADDON', 'PROJECT_ADDON') { continue }     # a few members hold nothing paid (inactive and unlicensed exist)
            if ($a.Upd -lt $ageDays -and -not $a.Lost) { continue }                                  # assigned after this load
            if ($isNewest -and $u.Type -eq 'Guest' -and $u.Index % 37 -eq 0) { continue }
            $rows.Add([ordered]@{ UserId = $u.Id; UserPrincipalName = $u.Upn; SkuId = $a.Sku.Id; AssignedByGroup = $(if ($a.Group) { $a.Group.Id } else { $null }); State = $a.State; Error = $a.Error
                                   LastUpdatedDateTime = (Demo-Iso $now.AddDays(-$a.Upd)); DisabledPlans = $a.Dis })
        }
        # a few room accounts still hold a user licence (the rooms pack's "how reclaim candidates are licensed" panel)
        if ($isNewest) {
            foreach ($rm in @($ctx.Rooms | Where-Object { $_.Index % 5 -eq 0 })) {
                $sk = if ($rm.Index % 10 -eq 0) { $ctx.Skus[1] } else { $ctx.Skus[0] }
                $rows.Add([ordered]@{ UserId = (Demo-Guid 'roomuser' $rm.Index); UserPrincipalName = $rm.Email; SkuId = $sk.Id; AssignedByGroup = $null; State = 'Active'; Error = $null
                                       LastUpdatedDateTime = (Demo-Iso $now.AddDays(-200)); DisabledPlans = $null })
            }
        }
        @{ Entra_UserLicense = $rows }
    }

    # ---------------------------------------------------------------- graph-licensing-groups
    # five earlier complete loads of the licensing groups (Licence_GroupHistory: one point per load, six with the newest below; the user licences have a load at each of the six dates already):
    # E5, PBI and VIS grew by three members a load, F3 shrank (two more members per load further back), E3 and PH take their 18 new members only in the newest load, the rest stand still.
    $shrinkPool = @($ctx.Members | Where-Object { $_.Enabled -and $_.Index % 101 -eq 7 } | Select-Object -First 10 | ForEach-Object { $_.Id })
    $total += Demo-LandSweep $ctx -Feed 'graph-licensing-groups' -Dates @($dates[0..4]) -Build {
        param($when, $isNewest)
        $back = [int][math]::Round(($lastDate - $when).TotalDays / 7)
        $gr = @(); $gl = @(); $gm = @()
        foreach ($k in $grp.Keys) {
            $g = $grp[$k]; $members = @($g.Members | Select-Object -Unique | Where-Object { -not $notMember.ContainsKey($_) -and $ctx.UserById[$_].Created -le $when })
            if ($k -in 'E5', 'PBI', 'VIS') { $members = @($members | Select-Object -First ([math]::Max(0, $members.Count - [math]::Min(3 * $back, [int]($members.Count / 2))))) }
            if ($k -eq 'F3') { $members = @($members) + @($shrinkPool | Where-Object { $_ -notin $members } | Select-Object -First ([math]::Min(2 * $back, $shrinkPool.Count))) }
            $gr += [ordered]@{ GroupId = $g.Id; DisplayName = $g.Name; Description = "Group-based licensing: $($g.Name)"; Criteria = "filter: startswith(displayName,'LIC-')"
                               GroupTypes = $(if ($g.Kind -eq 'Dynamic') { 'DynamicMembership' } else { '' }); MembershipRule = $(if ($g.Kind -eq 'Dynamic') { 'user.userType -eq "Member" -and user.department -ne null' } else { $null })
                               MembershipRuleProcessingState = $(if ($g.Kind -eq 'Dynamic') { 'On' } else { $null }); LicenseProcessingState = 'ProcessingComplete'
                               LicenceCount = $(if ($g.Sku) { 1 } else { 0 }); MemberCount = $members.Count; SecurityEnabled = 1; MailEnabled = 0; OnPremisesSyncEnabled = $null; CreatedDateTime = (Demo-Iso $now.AddDays(-600)) }
            if ($g.Sku) { $gl += [ordered]@{ GroupId = $g.Id; SkuId = $g.Sku.Id; DisabledPlans = $(if ($disabledByGroup.ContainsKey($k)) { $disabledByGroup[$k] -join ';' } else { '' }) } }
            foreach ($m in $members) { $mu = $ctx.UserById[$m]; $gm += [ordered]@{ GroupId = $g.Id; MemberId = $m; ODataType = '#microsoft.graph.user'; UserPrincipalName = $mu.Upn; DisplayName = $mu.Display; AccountEnabled = $mu.Enabled } }
        }
        @{ Entra_LicensingGroup = $gr; Entra_LicensingGroupLicense = $gl; Entra_LicensingGroupMember = $gm }
    }
    $extra = @($ctx.Members | Where-Object { $_.Index % 97 -eq 5 } | Select-Object -First 18)       # members that hold nothing yet
    foreach ($k in 'E3', 'PH') { foreach ($u in $extra) { $null = $grp[$k].Members.Add($u.Id) } }
    $total += Demo-LandSweep $ctx -Feed 'graph-licensing-groups' -Dates @($lastDate) -Build {
        param($when, $isNewest)
        $gr = @(); $gl = @(); $gm = @()
        foreach ($k in $grp.Keys) {
            $g = $grp[$k]; $members = @($g.Members | Select-Object -Unique | Where-Object { -not $notMember.ContainsKey($_) })
            $gr += [ordered]@{ GroupId = $g.Id; DisplayName = $g.Name; Description = "Group-based licensing: $($g.Name)"; Criteria = "filter: startswith(displayName,'LIC-')"
                               GroupTypes = $(if ($g.Kind -eq 'Dynamic') { 'DynamicMembership' } else { '' }); MembershipRule = $(if ($g.Kind -eq 'Dynamic') { 'user.userType -eq "Member" -and user.department -ne null' } else { $null })
                               MembershipRuleProcessingState = $(if ($g.Kind -eq 'Dynamic') { 'On' } else { $null }); LicenseProcessingState = 'ProcessingComplete'
                               LicenceCount = $(if ($g.Sku) { 1 } else { 0 }); MemberCount = $members.Count; SecurityEnabled = 1; MailEnabled = 0; OnPremisesSyncEnabled = $null; CreatedDateTime = (Demo-Iso $now.AddDays(-600)) }
            if ($g.Sku) { $gl += [ordered]@{ GroupId = $g.Id; SkuId = $g.Sku.Id; DisabledPlans = $(if ($disabledByGroup.ContainsKey($k)) { $disabledByGroup[$k] -join ';' } else { '' }) } }
            foreach ($m in $members) { $mu = $ctx.UserById[$m]; $gm += [ordered]@{ GroupId = $g.Id; MemberId = $m; ODataType = '#microsoft.graph.user'; UserPrincipalName = $mu.Upn; DisplayName = $mu.Display; AccountEnabled = $mu.Enabled } }
        }
        @{ Entra_LicensingGroup = $gr; Entra_LicensingGroupLicense = $gl; Entra_LicensingGroupMember = $gm }
    }

    # ---------------------------------------------------------------- setup tables (the customer's files, here invented): identity and licences
    $dir = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demo-setup-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $null = New-Item -ItemType Directory -Force -Path $dir
    try {
        $none = @($ctx.Members | Where-Object { $Fact[$_.Id].Tier -eq 4 } | Select-Object -First 6)
        $ex = @('UserPrincipalName,Reason,ValidUntil'); $i = 0
        foreach ($u in $none) { $ex += $(if ($i -lt 3) { "$($u.Upn),Shared bench account kept off the sign-in policy,$($now.AddDays(200).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))" } elseif ($i -lt 5) { "$($u.Upn),Contractor exemption that has ended,$($now.AddDays(-40).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))" } else { "$($u.Upn),Break-glass account," }); $i++ }
        $ex += "svc-*@contoso.com,Service accounts that sign in without a person,$($now.AddDays(300).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))"
        Set-Content -LiteralPath (Join-Path $dir 'IdentityExemption.csv') $ex -Encoding utf8
        $axr = @('Kind,Value,Note', 'NamePattern,kiosk*,Shared kiosk accounts'); foreach ($u in @($none | Select-Object -First 2)) { $axr += "UserPrincipalName,$($u.Upn),Shared bench account (use of the services is not expected)" }
        Set-Content -LiteralPath (Join-Path $dir 'ActivityExempt.csv') $axr -Encoding utf8        # a few invented exempt rows: state Not applicable beside the shared, room and equipment mailboxes
        Set-Content -LiteralPath (Join-Path $dir 'IdentityApprovedDomain.csv') @('Domain,Note', 'fabrikam.com,Main reseller', 'adatum.com,Audit partner') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'IdentitySetting.csv') @('Setting,Value', 'PendingInviteDays,30') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'IdentityRule.csv') @('Rule,Enabled,Priority', 'GUEST-NO-USE-RECORDED,1,3') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'IdentityMethodTier.csv') @('MethodType,Tier', 'qrCodePin,Strong app') -Encoding utf8
        $prices = @('SkuPartNumber,YearlyPrice,Currency,ValidFrom'); foreach ($s in $allSkus) { if ($s.Price -gt 0) { $prices += "$($s.Part),$([int]($s.Price * 12 * 0.92)),EUR," } }
        $prices += 'SPE_E3,396,EUR,' + $now.AddDays(-30).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        Set-Content -LiteralPath (Join-Path $dir 'LicencePrice.csv') $prices -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'LicenceClass.csv') @('SkuPartNumber,Class', 'FLOW_FREE,Free', 'POWER_BI_STANDARD,Free', 'TEAMS_EXPLORATORY,Trial', 'ENTERPRISEPREMIUM,Paid', 'SPE_E3,Paid', 'SPE_F1,Paid', 'POWER_BI_PRO,Add-on', 'VISIOCLIENT,Add-on', 'MCOEV,Add-on', 'AAD_PREMIUM_P2,Add-on') -Encoding utf8
        # the rooms pack: E5 is a licence that only works for a person who signs in (Dead on a room account that cannot sign in), the time zones of the rooms, a customer week for GB, and an invented allowance of the free room licence (BasicAllowance is a customer setting, no value is asserted by the report)
        Set-Content -LiteralPath (Join-Path $dir 'RoomLicenceClass.csv') @('SkuPartNumber,Class', 'ENTERPRISEPREMIUM,Person') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'RoomTimeZone.csv') @('TimeZone,UtcOffsetMinutes', 'W. Europe Standard Time,60', 'GMT Standard Time,0', 'Eastern Standard Time,-300') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'RoomCountryWeek.csv') @('Country,WorkDays,WorkStart,WorkEnd,TimeZone,DecidedBy,DecidedOn', 'GB,"Mon,Tue,Wed,Thu,Fri",08:30,17:30,GMT Standard Time,A. Example,2026-12-01') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'RoomSetting.csv') @('Setting,Value', 'BasicAllowance,5') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'LicenceFamily.csv') @('SkuPartNumber,Family', 'ENTERPRISEPREMIUM,Suite', 'SPE_E3,Suite', 'SPE_F1,Suite', 'VISIOCLIENT,Diagramming') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'LicenceBaseline.csv') @('Attribute,Value,SkuPartNumber', 'Department,Engineering,ENTERPRISEPREMIUM', 'Department,IT,ENTERPRISEPREMIUM', 'Department,Legal,ENTERPRISEPREMIUM', 'Department,Research,ENTERPRISEPREMIUM',
            'Department,Finance,SPE_E3', 'Department,Sales,SPE_E3', 'Department,Marketing,SPE_E3', 'Department,Human Resources,SPE_E3', 'Department,Procurement,SPE_E3', 'Department,Operations,SPE_E3', 'Department,Facilities,SPE_F1', 'Department,Customer Support,SPE_F1') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'LicenceProduct.csv') @('SkuPartNumber,ProductName', 'SPE_E3,Microsoft 365 E3', 'ENTERPRISEPREMIUM,Office 365 E5', 'SPE_F1,Microsoft 365 F3', 'POWER_BI_PRO,Power BI Pro', 'VISIOCLIENT,Visio Plan 2', 'MCOEV,Microsoft Teams Phone Standard',
            'FLOW_FREE,Microsoft Power Automate Free', 'POWER_BI_STANDARD,Power BI (free)', 'AAD_PREMIUM_P2,Microsoft Entra ID P2', 'TEAMS_EXPLORATORY,Microsoft Teams Exploratory', 'Microsoft_Teams_Rooms_Pro,Microsoft Teams Rooms Pro',
            'COMPLIANCE_ADDON,Contoso Compliance add-on', 'PROJECT_ADDON,Contoso Project add-on', 'GROWING_ADDON,Contoso Growing add-on') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'LicenceRule.csv') @('Rule,Enabled,Priority', 'nearly-full,1,3') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'LicenceSetting.csv') @('Setting,Value', 'RunwayMinDays,14', 'RunwayWarnWeeks,12', 'NewDays,30', 'ReclaimAlertCount,10', 'SharedMailboxGB,50') -Encoding utf8
        $dnd = @('Kind,Value,Scope,RequestedByEntity,Reason,Reference,DecidedBy,DecidedOn,ReviewOn')
        if ($smallAcc.Count -ge 1) { $dnd += "UserPrincipalName,$($smallAcc[0].Smtp),Licence,Legal,Shared mailbox that backs a records process,REQ-2041,A. Example,$($now.AddDays(-60).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)),$($now.AddDays(120).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))" }
        if ($smallAcc.Count -ge 2) { $dnd += "UserPrincipalName,$($smallAcc[1].Smtp),*,Finance,Keep after a restructure,REQ-1877,B. Example,$($now.AddDays(-300).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)),$($now.AddDays(-20).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))" }
        $dnd += "UserPrincipalName,former-contractor@contoso.com,Inactive,Sales,Keep 90 days after separation,REQ-1620,C. Example,$($now.AddDays(-200).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)),$($now.AddDays(-110).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))"
        Set-Content -LiteralPath (Join-Path $dir 'DoNotDelete.csv') $dnd -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'LicenceKeep.csv') @('SkuPartNumber,AppliesTo,Reason', 'MCOEV,SharedMailbox,Phone System kept on shared mailboxes that back call queues') -Encoding utf8
        # the entity dimension (docs\entity-dimension.md): invented entities, a map from department to entity, one guest domain mapped. Left unmapped on purpose: Procurement and Facilities
        # (6 Unmapped), the other guest domains (6 Unmapped); people with no department are 7 Unknown.
        Set-Content -LiteralPath (Join-Path $dir 'Entity.csv') @('Entity,EntityGroup', 'Finance,Corporate', 'Human Resources,Corporate', 'Legal,Corporate', 'Sales,Commercial', 'Marketing,Commercial', 'Customer Support,Commercial',
            'Engineering,Technical', 'IT,Technical', 'Research,Technical', 'Operations,Operations', 'Fabrikam Partners,External') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'EntityMap.csv') @('Kind,Value,Entity', 'UserAttribute,Finance,Finance', 'UserAttribute,Human Resources,Human Resources', 'UserAttribute,Legal,Legal', 'UserAttribute,Sales,Sales',
            'UserAttribute,Marketing,Marketing', 'UserAttribute,Customer Support,Customer Support', 'UserAttribute,Engineering,Engineering', 'UserAttribute,IT,IT', 'UserAttribute,Research,Research', 'UserAttribute,Operations,Operations',
            'Domain,fabrikam.com,Fabrikam Partners', 'NamePrefix,Finance,Finance', 'NamePrefix,Sales,Sales', 'NamePrefix,Engineering,Engineering', 'NamePrefix,Legal,Legal') -Encoding utf8
        Set-Content -LiteralPath (Join-Path $dir 'EntitySetting.csv') @('Name,Value', 'UserEntityAttribute,Department', 'UserEntityByDomain,0', 'MajorityMinMembers,3') -Encoding utf8
        Import-Module (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'src\lib\Mgg.Materialize.psm1') -DisableNameChecking
        foreach ($f in Get-ChildItem -LiteralPath $dir -Filter *.csv) { $null = Mgg.Materialize\Import-MggSetupTable -Store $ctx.Store -Path $f.FullName }
    }
    finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
    $total
}


