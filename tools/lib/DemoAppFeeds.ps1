# DemoAppFeeds.ps1 - the demo area of the two optional application feeds: graph-app-token-issues (token issues per day) and graph-app-audit-entries (who did what to which
# application). Invented (contoso); dot-sourced by tools\New-MggDemoStore.ps1 after the Apps area, whose landed applications and service principals it READS (it edits nothing of Apps).
# 30 days. Planted on purpose, by application name (the names the apps demo plants):
#   Contoso Hr Export          a secret until 16 days ago, a certificate since (credential type change); the audit trail shows the certificate added and the secret removed
#   Contoso Planner Sync       invalid secret (7000215) for three days, then fixed: successes with a certificate (failed, then fixed); consent granted in the audit trail
#   Contoso Survey Connector   an expired secret (ended 40 days ago) next to valid ones, tokens issued with a client secret up to 9 days ago (expired but still used)
#   Contoso Treasury Bridge    an owner added 9 days ago (it had none)
# Feeds landed: graph-app-token-issues, graph-app-audit-entries (delta feeds: one baseline load each, with the cursor in the feed state),
# graph-app-governance-settings and graph-app-management-policies (tenant policies: users may not register applications, low-impact consent, admin consent workflow on, a 180 day secret limit;
#   a custom policy that exempts Contoso Legacy Sync and Contoso Payroll Gateway from it) and
# graph-app-federated-credentials (GitHub Actions and Azure DevOps trusts on own applications; Contoso Hr Export also trusts an issuer nobody expects: oidc.build-vendor.example).
$script:DemoAppFeedsDir = $PSScriptRoot

function Add-MggDemoAppFeeds($ctx) {
    $s = $ctx.Store
    $apps = @(Invoke-MggQuery -Store $s -Sql 'SELECT Id, AppId, DisplayName FROM Entra_Application_Current ORDER BY DisplayName')
    $sps = @(Invoke-MggQuery -Store $s -Sql 'SELECT Id, AppId, DisplayName, ServicePrincipalType FROM Entra_ServicePrincipal_Current ORDER BY DisplayName')
    if ($apps.Count -eq 0 -or $sps.Count -eq 0) { return 0 }          # the Apps area did not run: nothing to join to
    $spByApp = @{}; foreach ($x in $sps) { $spByApp[[string]$x.AppId] = $x }
    $appByName = @{}; foreach ($x in $apps) { $appByName[[string]$x.DisplayName] = $x }
    $graphRes = @('00000003-0000-0000-c000-000000000000', 'Microsoft Graph'); $exoRes = @('00000002-0000-0ff1-ce00-000000000000', 'Office 365 Exchange Online'); $spoRes = @('00000003-0000-0ff1-ce00-000000000000', 'Office 365 SharePoint Online')
    $vaultRes = @('cfa8b339-82a2-471a-a3c9-0fc0be7a4093', 'Azure Key Vault')
    $today = $ctx.Now.Date
    $days = @(30..1 | ForEach-Object { $today.AddDays(-$_) })        # the thirty complete days before today
    $dayText = { param($d) $d.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    $total = 0

    # ================= graph-app-token-issues
    $group = @{}        # day text -> key -> row
    $add = {
        param($d, $sp, $res, $cred, $code, $count, $ca)
        $dt = & $dayText $d; if (-not $group.ContainsKey($dt)) { $group[$dt] = [ordered]@{} }
        $key = "$($sp.AppId)|$($sp.Id)|$($res[0])|$cred|$ca|$code"
        $h1 = Demo-Int $ctx 0 11; $h2 = Demo-Int $ctx 12 23
        $first = $d.AddHours($h1).AddMinutes((Demo-Int $ctx 0 59)).AddSeconds((Demo-Int $ctx 0 59)); $last = $d.AddHours($h2).AddMinutes((Demo-Int $ctx 0 59)).AddSeconds((Demo-Int $ctx 0 59))
        $class = switch ([int]$code) { 0 { 'Success' } 7000215 { 'SecretInvalid' } 7000222 { 'SecretExpired' } 53003 { 'BlockedByConditionalAccess' } default { 'Other' } }
        $group[$dt][$key] = [ordered]@{ Day = $dt; AppId = [string]$sp.AppId; ServicePrincipalId = [string]$sp.Id; ResourceId = $res[0]; ResourceDisplayName = $res[1]; CredentialType = $cred; ConditionalAccessStatus = $ca
            Result = $(if ($code -eq 0) { 'Success' } else { 'Failure' }); ErrorCode = [long]$code; ErrorClass = $class; EventCount = [long]$count; FirstUtc = (Demo-Iso $first); LastUtc = (Demo-Iso $last) }
    }
    $planted = 'Contoso Hr Export', 'Contoso Planner Sync', 'Contoso Survey Connector'
    # background: the own applications and the managed identities that signed in
    $own = @($sps | Where-Object { $_.DisplayName -like 'Contoso *' -and $_.DisplayName -notin $planted } | Select-Object -First ([int](45 * $ctx.Scale + 5)))
    $mi = @($sps | Where-Object { $_.ServicePrincipalType -eq 'ManagedIdentity' } | Select-Object -First ([int](12 * $ctx.Scale + 2)))
    $k = 0
    foreach ($sp in $own) {
        $k++; $kind = $(if ($k % 10 -lt 6) { 'clientSecret' } elseif ($k % 10 -lt 9) { 'certificate' } else { 'federatedIdentityCredential' }); $rate = Demo-Weighted $ctx @(@(8, 40), @(60, 35), @(400, 20), @(2500, 5))
        $res = $(if ($k % 4 -eq 0) { $exoRes } elseif ($k % 5 -eq 0) { $spoRes } else { $graphRes })
        foreach ($d in $days) {
            if ($d.DayOfWeek -in 'Saturday', 'Sunday' -and (Demo-Chance $ctx 0.5)) { continue }
            & $add $d $sp $res $kind 0 ([int]($rate * (0.7 + $ctx.Rng.NextDouble() * 0.6))) $(if ($k % 7 -eq 0) { 'success' } else { 'notApplied' })
        }
        if ($k % 9 -eq 0) { $d = $days[(Demo-Int $ctx 3 25)]; & $add $d $sp $res $kind 53003 (Demo-Int $ctx 2 40) 'failure' }       # now and then a block by Conditional Access
    }
    foreach ($sp in $mi) { foreach ($d in $days) { & $add $d $sp $(if ($sp.DisplayName -like '*backup*') { $vaultRes } else { $graphRes }) 'managedIdentity' 0 (Demo-Int $ctx 20 900) 'notApplied' } }
    # planted: credential type change
    $hr = $appByName['Contoso Hr Export']; if ($hr) {
        $sp = $spByApp[[string]$hr.AppId]
        if ($sp) { foreach ($d in $days) { if ($d -ge $today.AddDays(-6)) { continue }; $cred = $(if ($d -lt $today.AddDays(-16)) { 'clientSecret' } else { 'certificate' }); & $add $d $sp $graphRes $cred 0 (Demo-Int $ctx 40 90) 'notApplied' } }
    }
    # planted: failed, then fixed
    $pl = $appByName['Contoso Planner Sync']; if ($pl) {
        $sp = $spByApp[[string]$pl.AppId]
        if ($sp) { foreach ($d in $days) {
            if ($d -ge $today.AddDays(-3)) { continue }
            if ($d -ge $today.AddDays(-13) -and $d -le $today.AddDays(-11)) { & $add $d $sp $graphRes 'clientSecret' 7000215 (Demo-Int $ctx 30 80) 'notApplied' }
            else { & $add $d $sp $graphRes $(if ($d -lt $today.AddDays(-13)) { 'clientSecret' } else { 'certificate' }) 0 (Demo-Int $ctx 20 60) 'notApplied' }
        } }
    }
    # planted: an expired secret next to valid ones, still used up to 9 days ago
    $sv = $appByName['Contoso Survey Connector']; if ($sv) {
        $sp = $spByApp[[string]$sv.AppId]
        if ($sp) { foreach ($d in $days) { if ($d -ge $today.AddDays(-9)) { continue }; & $add $d $sp $exoRes 'clientSecret' 0 (Demo-Int $ctx 5 25) 'notApplied' } }
    }
    $dayRows = [System.Collections.Generic.List[object]]::new(); $readRows = [System.Collections.Generic.List[object]]::new()
    foreach ($d in $days) {
        $dt = & $dayText $d; $n = 0; $ev = [long]0
        if ($group.ContainsKey($dt)) { foreach ($r in $group[$dt].Values) { $dayRows.Add($r); $n++; $ev += $r.EventCount } }
        $readRows.Add([ordered]@{ Day = $dt; EventTypes = 'servicePrincipal,managedIdentity'; EventsRead = $ev; RowsWritten = [long]$n })
    }
    $when = $ctx.Now.AddMinutes(-18)
    $id = Start-MggLoad -Store $s -Feed 'graph-app-token-issues' -NowUtc $when -Baseline
    $rows = (Demo-WriteTable $ctx 'Entra_AppTokenIssueDay' $dayRows $id $when) + (Demo-WriteTable $ctx 'Entra_AppTokenIssueRead' $readRows $id $when)
    Complete-MggLoad -Store $s -LoadId $id -Status Complete -Rows $rows -NowUtc $when.AddMinutes(4) -State @{ lastDay = (& $dayText $days[-1]); lastEventsRead = [long]$readRows[-1].EventsRead; lastRowsWritten = [long]$readRows[-1].RowsWritten }
    $null = Update-MggCurrentView -Store $s -Feed 'graph-app-token-issues'; $null = Sync-MggIndexes -Store $s -Feed 'graph-app-token-issues' -Analyze
    $total += $rows

    # ================= graph-app-audit-entries
    $admins = @($ctx.Admins | Select-Object -First 6); if ($admins.Count -eq 0) { $admins = @($ctx.Members | Select-Object -First 3) }
    $entries = [System.Collections.Generic.List[object]]::new(); $props = [System.Collections.Generic.List[object]]::new(); $n = 0
    $addEntry = {
        param($d, [string]$activity, [string]$category, $actor, $targets, [string]$result)
        $script:afN++; $eid = Demo-Guid 'auditentry' $script:afN; $dt = & $dayText $d.Date
        $time = $d.Date.AddHours((Demo-Int $ctx 7 18)).AddMinutes((Demo-Int $ctx 0 59)).AddSeconds((Demo-Int $ctx 0 59))
        for ($ti = 0; $ti -lt $targets.Count; $ti++) {
            $t = $targets[$ti]
            $entries.Add([ordered]@{ Day = $dt; EntryId = $eid; TargetIndex = $ti; ActivityUtc = (Demo-Iso $time); Activity = $activity; Category = $category; OperationType = 'Update'; LoggedByService = 'Core Directory'
                Result = $(if ($result) { $result } else { 'success' }); ResultReason = $null; CorrelationId = (Demo-Guid 'auditcorr' $script:afN); ActorKind = 'person'; ActorAppId = $null; ActorServicePrincipalId = $null; ActorAppName = $null
                TargetKind = $t.Kind; TargetId = $t.Id; TargetName = $t.Name })
            $pi = 0
            foreach ($p in @($t.Props)) {
                $props.Add([ordered]@{ Day = $dt; EntryId = $eid; TargetIndex = $ti; PropertyIndex = $pi; PropertyName = $p[0]; OldValue = $p[1]; NewValue = $p[2]; Truncated = 0; Redacted = 0 }); $pi++
            }
        }
    }
    $script:afN = 0
    $T = { param($kind, $obj, $props) @{ Kind = $kind; Id = [string]$obj.Id; Name = [string]$obj.DisplayName; Props = @($props) } }
    $owner = { param($u) @{ Kind = 'User'; Id = [string]$u.Id; Name = [string]$u.Display; Props = @(@('Owner.ObjectID', $null, ('"' + $u.Id + '"')), @('Owner.UserPrincipalName', $null, ('"' + $u.Upn + '"'))) } }
    $members = @($ctx.Members | Where-Object { $_.Enabled } | Select-Object -First 40)
    # planted
    if ($hr) {
        $hrSp = $spByApp[[string]$hr.AppId]
        $old = '[KeyIdentifier=3f2a9c01;KeyType=Password;KeyUsage=Verify;DisplayName=hr-export-secret]'
        $new = '[KeyIdentifier=3f2a9c01;KeyType=Password;KeyUsage=Verify;DisplayName=hr-export-secret][KeyIdentifier=9b7de412;KeyType=AsymmetricX509Cert;KeyUsage=Verify;DisplayName=hr-export-cert]'
        & $addEntry $today.AddDays(-17) 'Update application - Certificates and secrets management' 'ApplicationManagement' $admins[0] @(, (& $T 'Application' $hr @(, @('KeyDescription', $old, $new)))) 'success'
        & $addEntry $today.AddDays(-15) 'Update application - Certificates and secrets management' 'ApplicationManagement' $admins[0] @(, (& $T 'Application' $hr @(, @('KeyDescription', $new, '[KeyIdentifier=9b7de412;KeyType=AsymmetricX509Cert;KeyUsage=Verify;DisplayName=hr-export-cert]')))) 'success'
        if ($hrSp) { & $addEntry $today.AddDays(-17) 'Add service principal credentials' 'ApplicationManagement' $admins[0] @(, (& $T 'ServicePrincipal' $hrSp @(, @('KeyDescription', $null, '[KeyIdentifier=9b7de412;KeyType=AsymmetricX509Cert;KeyUsage=Verify;DisplayName=hr-export-cert]')))) 'success' }
    }
    $tb = $appByName['Contoso Treasury Bridge']
    if ($tb -and $members.Count -gt 0) { & $addEntry $today.AddDays(-9) 'Add owner to application' 'ApplicationManagement' $admins[[math]::Min(1, $admins.Count - 1)] @((& $owner $members[0]), (& $T 'Application' $tb @())) 'success' }
    if ($pl) {
        $plSp = $spByApp[[string]$pl.AppId]
        if ($plSp) { & $addEntry $today.AddDays(-4) 'Consent to application' 'ApplicationManagement' $admins[[math]::Min(2, $admins.Count - 1)] @(, (& $T 'ServicePrincipal' $plSp @(@('ConsentContext.IsAdminConsent', $null, 'True'), @('ConsentAction.Permissions', $null, 'ResourceId=graph, Scope=Team.ReadBasic.All Reports.Read.All')))) 'success' }
        & $addEntry $today.AddDays(-12) 'Update application - Certificates and secrets management' 'ApplicationManagement' $admins[[math]::Min(2, $admins.Count - 1)] @(, (& $T 'Application' $pl @(, @('KeyDescription', '[KeyIdentifier=51c0aa73;KeyType=Password;KeyUsage=Verify;DisplayName=planner-secret]', '[KeyIdentifier=51c0aa73;KeyType=Password;KeyUsage=Verify;DisplayName=planner-secret][KeyIdentifier=c1d4e8f5;KeyType=AsymmetricX509Cert;KeyUsage=Verify;DisplayName=planner-cert]')))) 'success'
    }
    # background: owners added and removed, credentials added, consent, role assignments on other own applications
    $oa = @($apps | Where-Object { $_.DisplayName -like 'Contoso *' -and $_.DisplayName -notin $planted } | Select-Object -First 30)
    for ($i = 0; $i -lt [int](22 * $ctx.Scale + 6) -and $oa.Count -gt 0 -and $members.Count -gt 0; $i++) {
        $a = $oa[$ctx.Rng.Next(0, $oa.Count)]; $u = $members[$ctx.Rng.Next(0, $members.Count)]; $adm = $admins[$ctx.Rng.Next(0, $admins.Count)]; $d = $today.AddDays(-(Demo-Int $ctx 1 30))
        switch ($i % 4) {
            0 { & $addEntry $d 'Add owner to application' 'ApplicationManagement' $adm @((& $owner $u), (& $T 'Application' $a @())) 'success' }
            1 { & $addEntry $d 'Remove owner from application' 'ApplicationManagement' $adm @((& $owner $u), (& $T 'Application' $a @())) 'success' }
            2 { & $addEntry $d 'Update application - Certificates and secrets management' 'ApplicationManagement' $adm @(, (& $T 'Application' $a @(, @('KeyDescription', '[]', ('[KeyIdentifier=' + (Demo-Guid 'keyid' $i).Substring(0, 8) + ';KeyType=Password;KeyUsage=Verify;DisplayName=rotation]'))))) 'success' }
            3 { $sp = $spByApp[[string]$a.AppId]; if ($sp) { & $addEntry $d 'Add app role assignment to service principal' 'ApplicationManagement' $adm @(, (& $T 'ServicePrincipal' $sp @(, @('AppRole.Value', $null, 'User.Read.All')))) 'success' } }
        }
    }
    $entryDays = @{}; foreach ($e in $entries) { $entryDays[$e.Day] = 1 + [int]$entryDays[$e.Day] }
    $auditRead = @($days | ForEach-Object { $dt = & $dayText $_; $ec = @($entries | Where-Object { $_.Day -eq $dt }); $pc = @($props | Where-Object { $_.Day -eq $dt }); [ordered]@{ Day = $dt; Categories = 'ApplicationManagement,RoleManagement'; EntriesRead = [long]@($ec | ForEach-Object { $_.EntryId } | Sort-Object -Unique).Count; EntryRows = [long]$ec.Count; PropertyRows = [long]$pc.Count } })
    $when = $ctx.Now.AddMinutes(-16)
    $id = Start-MggLoad -Store $s -Feed 'graph-app-audit-entries' -NowUtc $when -Baseline
    $rows = (Demo-WriteTable $ctx 'Entra_AppAuditEntry' $entries $id $when) + (Demo-WriteTable $ctx 'Entra_AppAuditProperty' $props $id $when) + (Demo-WriteTable $ctx 'Entra_AppAuditRead' $auditRead $id $when)
    Complete-MggLoad -Store $s -LoadId $id -Status Complete -Rows $rows -NowUtc $when.AddMinutes(2) -State @{ lastDay = (& $dayText $days[-1]); lastEntriesRead = [long]$entries.Count; lastRowsWritten = [long]($entries.Count + $props.Count) }
    $null = Update-MggCurrentView -Store $s -Feed 'graph-app-audit-entries'; $null = Sync-MggIndexes -Store $s -Feed 'graph-app-audit-entries' -Analyze
    $total += $rows

    # ================= graph-app-governance-settings and graph-app-management-policies
    $stamp = Demo-Iso $ctx.Now.AddMinutes(-14)
    $set = [System.Collections.Generic.List[object]]::new(); $obj = [System.Collections.Generic.List[object]]::new()
    $put = { param($src, $name, $val) $set.Add([ordered]@{ SourceObject = $src; Setting = $name; Value = $val; CollectedUtc = $stamp }) }
    $reviewA = Demo-Guid 'reviewer' 1; $reviewB = Demo-Guid 'reviewer' 2
    foreach ($x in @(@('id', 'authorizationPolicy'), @('displayName', 'Authorization Policy'), @('allowInvitesFrom', 'adminsAndGuestInviters'), @('allowUserConsentForRiskyApps', $null), @('defaultUserRolePermissions.allowedToCreateApps', 'false'),
        @('defaultUserRolePermissions.allowedToCreateSecurityGroups', 'true'), @('defaultUserRolePermissions.permissionGrantPoliciesAssigned', 'ManagePermissionGrantsForSelf.microsoft-user-default-low'), @('Derived.UserConsentMode', 'LowImpact'), @('Present', 'true'))) { & $put 'authorizationPolicy' $x[0] $x[1] }
    foreach ($x in @(@('isEnabled', 'true'), @('notifyReviewers', 'true'), @('remindersEnabled', 'true'), @('requestDurationInDays', '30'), @('version', '2'), @('reviewers[0]', "user:$reviewA"), @('reviewers[1]', "group:$reviewB"), @('Present', 'true'))) { & $put 'adminConsentRequestPolicy' $x[0] $x[1] }
    foreach ($x in @(@('isEnabled', 'true'), @('applicationRestrictions.passwordCredentials.passwordLifetime', 'present'), @('applicationRestrictions.passwordCredentials.passwordLifetime.maxLifetime', 'P180D'), @('applicationRestrictions.passwordCredentials.passwordLifetime.restrictForAppsCreatedAfterDateTime', (Demo-Iso $ctx.Now.AddDays(-200))), @('applicationRestrictions.passwordCredentials.passwordLifetime.state', 'enabled'),
        @('applicationRestrictions.passwordCredentials.passwordAddition', 'present'), @('applicationRestrictions.passwordCredentials.passwordAddition.state', 'disabled'), @('applicationRestrictions.keyCredentials.asymmetricKeyLifetime', 'present'), @('applicationRestrictions.keyCredentials.asymmetricKeyLifetime.maxLifetime', 'P365D'), @('applicationRestrictions.keyCredentials.asymmetricKeyLifetime.state', 'enabled'), @('Present', 'true'))) { & $put 'defaultAppManagementPolicy' $x[0] $x[1] }
    foreach ($src in 'authorizationPolicy', 'adminConsentRequestPolicy', 'defaultAppManagementPolicy') {
        $j = [ordered]@{}; foreach ($r in @($set | Where-Object { $_.SourceObject -eq $src })) { $j[$r.Setting] = $r.Value }
        $obj.Add([ordered]@{ SourceObject = $src; ObjectId = $(if ($src -eq 'defaultAppManagementPolicy') { '00000000-0000-0000-0000-000000000000' } else { $src }); Json = ($j | ConvertTo-Json -Compress); CollectedUtc = $stamp })
    }
    $total += Demo-LandSweep $ctx -Feed 'graph-app-governance-settings' -Dates @($ctx.Now.AddMinutes(-14)) -Build { param($when, $isNewest) @{ Entra_AppGovSetting = $set; Entra_AppGovObject = $obj } }

    $polSet = [System.Collections.Generic.List[object]]::new(); $polObj = [System.Collections.Generic.List[object]]::new(); $polAsg = [System.Collections.Generic.List[object]]::new()
    $polId = Demo-Guid 'appmgmtpolicy' 1
    foreach ($x in @(@('displayName', 'Legacy integrations: exempt from the secret limit'), @('isEnabled', 'true'), @('restrictions.passwordCredentials.passwordLifetime', 'present'), @('restrictions.passwordCredentials.passwordLifetime.maxLifetime', 'P730D'), @('restrictions.passwordCredentials.passwordLifetime.state', 'enabled'))) {
        $polSet.Add([ordered]@{ PolicyId = $polId; SourceObject = 'appManagementPolicy'; Setting = $x[0]; Value = $x[1]; CollectedUtc = $stamp }) }
    $polObj.Add([ordered]@{ PolicyId = $polId; Json = '{"displayName":"Legacy integrations: exempt from the secret limit","isEnabled":true,"restrictions":{"passwordCredentials":[{"restrictionType":"passwordLifetime","maxLifetime":"P730D","state":"enabled"}]}}'; CollectedUtc = $stamp })
    foreach ($nm in 'Contoso Legacy Sync', 'Contoso Payroll Gateway') {
        $a = $appByName[$nm]; if (-not $a) { continue }
        $polAsg.Add([ordered]@{ PolicyId = $polId; PolicyDisplayName = 'Legacy integrations: exempt from the secret limit'; PolicyIsEnabled = 'true'; ObjectType = 'application'; ObjectId = [string]$a.Id; AppId = [string]$a.AppId; DisplayName = [string]$a.DisplayName; CollectedUtc = $stamp })
        $sp = $spByApp[[string]$a.AppId]
        if ($sp) { $polAsg.Add([ordered]@{ PolicyId = $polId; PolicyDisplayName = 'Legacy integrations: exempt from the secret limit'; PolicyIsEnabled = 'true'; ObjectType = 'servicePrincipal'; ObjectId = [string]$sp.Id; AppId = [string]$sp.AppId; DisplayName = [string]$sp.DisplayName; CollectedUtc = $stamp }) }
    }
    $total += Demo-LandSweep $ctx -Feed 'graph-app-management-policies' -Dates @($ctx.Now.AddMinutes(-13)) -Build { param($when, $isNewest) @{ Entra_AppMgmtPolicySetting = $polSet; Entra_AppMgmtPolicyObject = $polObj; Entra_AppMgmtPolicyAssignment = $polAsg } }
    # ================= graph-app-federated-credentials
    $fed = [System.Collections.Generic.List[object]]::new(); $fi = 0
    $addFed = { param($a, $name, $issuer, $subject, $desc)
        $script:fi++; $aud = '["api://AzureADTokenExchange"]'
        $fed.Add([ordered]@{ ApplicationId = [string]$a.Id; AppId = [string]$a.AppId; AppDisplayName = [string]$a.DisplayName; CredentialId = (Demo-Guid 'fic' $script:fi); Name = $name; Issuer = $issuer; Subject = $subject; Audiences = $aud; Description = $desc; ClaimsMatchingExpression = $null }) }
    $script:fi = 0
    $gh = 'https://token.actions.githubusercontent.com'; $ado = 'https://vstoken.dev.azure.com/' + (Demo-Guid 'adoorg' 1)
    $ownFed = @($apps | Where-Object { $_.DisplayName -like 'Contoso *' -and $_.DisplayName -notin $planted } | Select-Object -First ([int](14 * $ctx.Scale + 3)))
    $j = 0
    foreach ($a in $ownFed) {
        $j++; $slug = ($a.DisplayName -replace '^Contoso ', '' -replace '[^A-Za-z0-9]', '-').ToLowerInvariant()
        if ($j % 3 -eq 0) { & $addFed $a 'ado-prod' $ado "sc://contoso/$slug/prod" 'Azure DevOps service connection' }
        else { & $addFed $a 'github-main' $gh "repo:contoso/${slug}:ref:refs/heads/main" 'Deploy from main'; if ($j % 4 -eq 1) { & $addFed $a 'github-env-prod' $gh "repo:contoso/${slug}:environment:production" 'Deploy to production' } }
    }
    if ($hr) { & $addFed $hr 'vendor-build' 'https://oidc.build-vendor.example' 'project:hr-export:branch:main' 'Added for the vendor build pipeline' }
    $total += Demo-LandSweep $ctx -Feed 'graph-app-federated-credentials' -Dates @($ctx.Now.AddMinutes(-12)) -Build { param($when, $isNewest) @{ Entra_AppFederatedCredential = $fed } }
    $total
}
