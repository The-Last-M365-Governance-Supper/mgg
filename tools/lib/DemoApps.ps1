# DemoApps.ps1 - the demo area of the apps report (reports\apps): app registrations, service principals, credentials, permissions, grants, owners,
# sign-in activity, directory roles. Invented (contoso, invented vendors); dot-sourced by tools\New-MggDemoStore.ps1; see DemoCore.ps1 for the helpers.
# Feeds landed: graph-applications, graph-service-principals, graph-oauth2-grants, graph-app-signin-activity, graph-application-owners,
# graph-service-principal-owners, graph-app-role-assignments, graph-directory-role-assignments. Setup tables: AppSetting, MicrosoftTenant, PermissionClass (with tiers), AppExpected.
# Planted on purpose, so that each rule of the apps pack shows a finding and the combined rules show on a handful of objects only (see 'planted' below).
$script:DemoAppsDir = $PSScriptRoot

function Add-MggDemoApps($ctx) {
    $root = Split-Path -Parent (Split-Path -Parent $script:DemoAppsDir)
    $own = $ctx.TenantId; $msTenant = 'f8cdef31-a31e-4b4a-93e4-5f571e91255a'; $graphAppId = '00000003-0000-0000-c000-000000000000'
    $total = 0
    # ---- setup tables the report reads (the example files of the pack; the tenant id set)
    Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demo-setup-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmp
    try {
        foreach ($n in 'MicrosoftTenant', 'PermissionClass') { Copy-Item (Join-Path $root "reports\apps\setup-tables\$n.example.csv") (Join-Path $tmp "$n.csv") }
        "Setting,Value`r`nLongLivedDays,365`r`nUnusedDays,90`r`nTenantId,$own`r`nNoBusinessOwnerMode,observe`r`n" | Set-Content -LiteralPath (Join-Path $tmp 'AppSetting.csv') -Encoding utf8
        # how the notes of the objects are read (item 13): an invented setup, one label that names an address, one that names a person by display name, a reference with a link, and a staff number that is looked up (never shown)
        "Seq,Enabled,Extract,Label,Pattern,ValueKind,MatchAgainst,Sensitive,LinkTemplate`r`n1,yes,AfterLabel,Business contact:,,UserPrincipalName,,,`r`n2,yes,AfterLabel,Owner:,,DisplayName,,,`r`n3,yes,AfterLabel,Ticket:,,Reference,,,https://tickets.contoso.example/browse/{value}`r`n4,yes,AfterLabel,Staff no:,,EmployeeId,Lookup,,`r`n" | Set-Content -LiteralPath (Join-Path $tmp 'NotesRule.csv') -Encoding utf8
        "Value,Account`r`n100234,$($ctx.Members[5].Upn)`r`n" | Set-Content -LiteralPath (Join-Path $tmp 'NotesLookup.csv') -Encoding utf8
        "Rule,Enabled,Priority`r`nNOSPLOCK,observe,`r`n" | Set-Content -LiteralPath (Join-Path $tmp 'AppRule.csv') -Encoding utf8
        foreach ($n in 'MicrosoftTenant', 'PermissionClass', 'AppSetting', 'NotesRule', 'NotesLookup', 'AppRule') { $null = Import-MggSetupTable -Store $ctx.Store -Path (Join-Path $tmp "$n.csv") }
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }

    # ---- the permission catalogue of Microsoft Graph (names real, ids invented)
    $roleNames = 'User.Read.All User.ReadWrite.All Directory.Read.All Directory.ReadWrite.All Mail.Read Mail.ReadWrite Mail.Send Calendars.Read Calendars.ReadWrite Group.Read.All Group.ReadWrite.All Sites.Read.All Sites.ReadWrite.All Sites.FullControl.All Files.Read.All Files.ReadWrite.All Application.Read.All Application.ReadWrite.All AuditLog.Read.All Reports.Read.All RoleManagement.Read.Directory RoleManagement.ReadWrite.Directory Policy.Read.All Policy.ReadWrite.ConditionalAccess Team.ReadBasic.All TeamSettings.ReadWrite.All Chat.Read.All ChannelMessage.Read.All Place.Read.All Device.Read.All MailboxSettings.ReadWrite Organization.Read.All ServiceHealth.Read.All SecurityEvents.Read.All AppRoleAssignment.ReadWrite.All Domain.Read.All People.Read.All'.Split(' ')
    $scopeNames = 'User.Read User.ReadBasic.All Mail.Read Mail.ReadWrite Mail.Send Calendars.ReadWrite Files.ReadWrite Files.Read.All Sites.Read.All offline_access openid profile email Group.Read.All Directory.AccessAsUser.All Contacts.Read Tasks.ReadWrite Notes.ReadWrite Chat.ReadWrite Team.ReadBasic.All People.Read User.Read.All Directory.Read.All Files.ReadWrite.All'.Split(' ')
    $roles = @(for ($i = 0; $i -lt $roleNames.Count; $i++) { @{ Id = (Demo-Guid 'graphrole' $i); Value = $roleNames[$i]; High = ($roleNames[$i] -match 'ReadWrite\.All$|FullControl\.All$|ReadWrite\.Directory$|Mail\.ReadWrite$|Directory\.ReadWrite') } })
    $scopes = @(for ($i = 0; $i -lt $scopeNames.Count; $i++) { @{ Id = (Demo-Guid 'graphscope' $i); Value = $scopeNames[$i] } })
    $tier2 = 'Team.ReadBasic.All Reports.Read.All Organization.Read.All Place.Read.All Domain.Read.All ServiceHealth.Read.All Policy.Read.All People.Read.All Device.Read.All SecurityEvents.Read.All'.Split(' ')
    $lowRoles = @($roles | Where-Object { $tier2 -contains $_.Value }); $highRoles = @($roles | Where-Object { $tier2 -notcontains $_.Value })
    $roleBy = @{}; foreach ($r in $roles) { $roleBy[$r.Value] = $r }

    # ---- the service principals of Microsoft and of the vendors
    $msApps = @(, @('Microsoft Graph', $graphAppId)); $msApps += , @('Office 365 Exchange Online', '00000002-0000-0ff1-ce00-000000000000'); $msApps += , @('Office 365 SharePoint Online', '00000003-0000-0ff1-ce00-000000000000')
    foreach ($n in 'Microsoft Teams', 'Microsoft Office 365 Portal', 'Microsoft Forms', 'Microsoft Planner', 'Power BI Service', 'Microsoft Approvals', 'Microsoft Flow Service', 'Azure Portal', 'Microsoft Stream', 'Microsoft To-Do', 'Viva Engage', 'Office Online Search', 'Office 365 Management APIs', 'Microsoft Rights Management Services', 'Microsoft Authentication Broker', 'Windows Store for Business', 'Dynamics CRM Online', 'Microsoft Teams Chat Aggregator', 'OneDrive Sync Engine', 'Microsoft Intune Enrollment', 'Skype for Business Online', 'Azure Key Vault') { $msApps += , @($n, (Demo-Guid 'msapp' $msApps.Count)) }
    $a_msSp = @(for ($i = 0; $i -lt $msApps.Count; $i++) { @{ Id = (Demo-Guid 'mssp' $i); AppId = $msApps[$i][1]; Name = $msApps[$i][0]; Tenant = $(if ($i % 9 -eq 4) { '72f988bf-86f1-41af-91ab-2d7cd011db47' } else { $msTenant }); Created = $ctx.Now.AddDays(-1500) } })
    $graphSp = $a_msSp[0]; $exoSp = $a_msSp[1]; $spoSp = $a_msSp[2]
    $vendors = 'Fabrikam', 'Adatum', 'Northwind', 'Tailspin', 'Wingtip', 'Litware', 'Proseware', 'Woodgrove', 'Lucerne', 'Coho', 'Alpine', 'Trey'
    $products = 'CRM', 'Expense', 'eSign', 'Helpdesk', 'Survey', 'Backup', 'Analytics', 'Chat Bridge', 'Calendar Sync', 'PDF Tools', 'Recruiting', 'Time Tracker'
    $a_tp = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt [int](110 * $ctx.Scale); $i++) {
        $v = $i % $vendors.Count; $p = [int][math]::Floor($i / $vendors.Count)
        $a_tp.Add(@{ Id = (Demo-Guid 'tpsp' $i); AppId = (Demo-Guid 'tpapp' $i); Name = ('{0} {1}' -f $vendors[$v], $products[($p + $v) % $products.Count]); Tenant = (Demo-Guid 'vendor' $v); Created = $ctx.Now.AddDays(-(Demo-Int $ctx 8 1000)); Idx = $i })
    }
    # ---- the own applications
    $nouns = 'Expense', 'HR Onboarding', 'Payroll', 'Intranet Search', 'Sales Dashboard', 'Inventory', 'Customer', 'Mobile', 'Reporting', 'Document Archive', 'Ticket', 'Badge', 'Finance Close', 'Procurement', 'Learning Hub', 'Room Display', 'Asset Tracker', 'Contract', 'Vendor', 'Fleet', 'Survey', 'Newsletter', 'Directory', 'Audit', 'Forecast', 'Warehouse', 'Booking', 'Knowledge'
    $sufs = 'Portal', 'API', 'Sync', 'Connector', 'Automation'
    $a_apps = [System.Collections.Generic.List[object]]::new()
    $nApps = [int](140 * $ctx.Scale)
    for ($i = 0; $i -lt $nApps; $i++) {
        $nm = 'Contoso {0} {1}' -f $nouns[$i % $nouns.Count], $sufs[[int][math]::Floor($i / $nouns.Count) % $sufs.Count]; if ($i -ge 140) { $nm += " $([int][math]::Floor($i / 140) + 1)" }
        $created = if ($i -ge $nApps - 7) { $ctx.Now.AddDays(-(Demo-Int $ctx 2 20)) } else { $ctx.Now.AddDays(-(Demo-Int $ctx 30 1100)) }
        $gone = $null; if ($i % 37 -eq 5) { $gone = $ctx.Now.AddDays(-(Demo-Int $ctx 2 12)) }
        $a_apps.Add(@{ Idx = $i; Id = (Demo-Guid 'app' $i); AppId = (Demo-Guid 'appid' $i); SpId = (Demo-Guid 'appsp' $i); HasSp = ($i % 6 -ne 3); Name = $nm; Created = $created; Gone = $gone
            Aud = $(if ($i % 9 -eq 1) { 'AzureADMultipleOrgs' } else { 'AzureADMyOrg' }); Owners = $null; Perms = @(); Creds = @() })
    }
    # a credential, as day offsets from now: End (negative = ended), Start = End - lifetime
    $a_cred = {
        $r = $ctx.Rng.NextDouble()
        $end = if ($r -lt 0.14) { -(Demo-Int $ctx 2 300) } elseif ($r -lt 0.22) { (Demo-Int $ctx 1 30) } elseif ($r -lt 0.38) { (Demo-Int $ctx 31 90) } else { (Demo-Int $ctx 91 700) }
        $life = Demo-Weighted $ctx @(@(90, 18), @(180, 30), @(365, 30), @(730, 16), @(1095, 6)); @{ End = $end; Start = ($end - $life); Life = $life }
    }
    $secrets = @('prod', 'ci', 'legacy', 'rotation-2', 'backup', 'dev')
    foreach ($a in $a_apps) {
        $nc = Demo-Weighted $ctx @(@(0, 20), @(1, 40), @(2, 28), @(3, 12))
        for ($k = 0; $k -lt $nc; $k++) {
            $c = & $a_cred; $c.Kind = $(if (Demo-Chance $ctx 0.28) { 'cert' } else { 'secret' }); $c.Name = $secrets[$k % $secrets.Count]; $c.Key = (Demo-Guid 'appkey' ($a.Idx * 10 + $k)); $a.Creds += , $c
        }
        $np = Demo-Weighted $ctx @(@(0, 22), @(1, 25), @(2, 25), @(3, 15), @(5, 13))
        for ($k = 0; $k -lt $np; $k++) {
            if (Demo-Chance $ctx 0.4) { $pool = $(if (Demo-Chance $ctx 0.012) { $highRoles } else { $lowRoles }); $r = $pool[$ctx.Rng.Next(0, $pool.Count)]; $a.Perms += , @{ Type = 'Role'; Id = $r.Id; Value = $r.Value } }
            else { $r = $scopes[$ctx.Rng.Next(0, $scopes.Count)]; $a.Perms += , @{ Type = 'Scope'; Id = $r.Id; Value = $r.Value } }
        }
        $a.Perms = @($a.Perms | Group-Object { $_.Id } | ForEach-Object { $_.Group[0] })
        $a.Owners = Demo-Weighted $ctx @(@('one', 50), @('two', 22), @('none', 15), @('disabled', 7), @('unvisited', 6))
    }
    foreach ($a in @($a_apps | Select-Object -Last 4)) { $a.Owners = 'unvisited' }       # the newest apps: the owners feed has not been there yet
    # ---- planted: a few apps that carry the rules that matter (tier, owner, use, credentials); everything else holds at most Tier 2
    $planted = [System.Collections.Generic.List[object]]::new()
    $plant = {
        param($name, $requested, $held, $owners, $creds, $lastIn)
        $i = $nApps + $planted.Count
        $mk = { param($v) @{ Type = 'Role'; Id = $roleBy[$v].Id; Value = $v } }
        $cs = @(); $k = 0
        foreach ($c in $creds) { $cs += , @{ Kind = $c[0]; End = $c[1]; Start = $(if ($null -eq $c[1]) { -100 } else { $c[1] - 180 }); NoEnd = ($null -eq $c[1]); Name = 'planted-' + $k; Key = (Demo-Guid 'appkey' ($i * 10 + $k)) }; $k++ }
        $a = @{ Idx = $i; Id = (Demo-Guid 'app' $i); AppId = (Demo-Guid 'appid' $i); SpId = (Demo-Guid 'appsp' $i); HasSp = $true; Name = $name; Created = $ctx.Now.AddDays(-600); Gone = $null; Aud = 'AzureADMyOrg'
            Owners = $owners; Perms = @($requested | ForEach-Object { & $mk $_ }); Held = @($held | ForEach-Object { & $mk $_ }); Creds = $cs; LastIn = $lastIn }
        $a_apps.Add($a); $planted.Add($a)
    }
    #                name                          requested (the registration)              held (the service principal)                            owners  credentials (kind, ends in days; $null = no end)            last sign-in (days ago)
    & $plant 'Contoso Treasury Bridge'   @('Directory.ReadWrite.All')                @('Directory.ReadWrite.All')                            'none'  @(,@('cert', 300))                                       4          # Tier 0, used, nobody owns it
    & $plant 'Contoso Legacy Sync'       @('Application.ReadWrite.All')              @('Application.ReadWrite.All')                          'two'   @(,@('secret', 200))                                     $null      # Tier 0, unused, a secret
    & $plant 'Contoso Hr Export'         @('Mail.Read')                              @('Mail.Read')                                          'one'   @(,@('cert', 250))                                       6          # Tier 1 with a single owner
    & $plant 'Contoso Kiosk Tool'        @()                                         @()                                                     'one'   @(,@('secret', 120))                                     $null      # unused with a valid credential
    & $plant 'Contoso Survey Connector'  @()                                         @()                                                     'two'   @(@('secret', 200), @('secret', -40), @('secret', $null)) 9          # no end date, an expired credential next to valid ones
    & $plant 'Contoso Planner Sync'      @('Team.ReadBasic.All')                     @('Team.ReadBasic.All', 'Reports.Read.All')             'two'   @(,@('cert', 250))                                       3          # a grant the registration no longer requests
    & $plant 'Contoso Payroll Gateway'   @('Mail.ReadWrite')                         @('Mail.ReadWrite')                                     'none'  @(,@('cert', 280))                                       2          # Tier 0, nobody owns it: on the expected list
    & $plant 'Contoso Search Indexer'    @('Sites.Read.All')                         @('Sites.Read.All')                                     'two'   @(,@('cert', 280))                                       1          # Tier 1, owned, used, a certificate: HIGHPRIV only
    # two applications whose owners carry the same display name (the second member is renamed in DemoCore): OwnerNameAmbiguous, and each owner is one real person
    & $plant 'Contoso Twin Owner Alpha'  @('Mail.Read')                              @('Mail.Read')                                          'one'   @(,@('cert', 260))                                 3
    $planted[$planted.Count - 1].OwnerUser = $ctx.Members[17]
    & $plant 'Contoso Twin Owner Beta'   @('Calendars.Read')                         @('Calendars.Read')                                     'one'   @(,@('cert', 260))                                 3
    $planted[$planted.Count - 1].OwnerUser = $ctx.Members[31]
    # who can change an application as people (item 12): a scoped role held by a large group, by a group inside a group, by a group whose members are not collected; an owner that is a service principal with owners of its own
    & $plant 'Contoso Shared Reporting'  @()                                         @()                                                     'one'   @(,@('cert', 250))                                 3
    & $plant 'Contoso Nested Access'     @()                                         @()                                                     'one'   @(,@('cert', 250))                                 3
    & $plant 'Contoso Unread Members'    @()                                         @()                                                     'one'   @(,@('cert', 250))                                 3
    & $plant 'Contoso Owned By Automation' @()                                       @()                                                     'viasp' @(,@('cert', 250))                                 3
    # two combined conditions (reports\apps, App_Condition 8 and 9), one invented case each, both owned and used; the first holds a secret that has not expired (ends in 120 days):
    #   a wildcard redirect address next to a valid credential; the implicit grant of access tokens on a registration open to other organisations
    & $plant 'Contoso Wildcard Gateway'  @()                                         @()                                                     'one'   @(,@('secret', 120))                               3
    $planted[$planted.Count - 1].Wild = $true
    & $plant 'Contoso Implicit Portal'   @()                                         @()                                                     'one'   @(,@('cert', 250))                                 3
    $planted[$planted.Count - 1].Implicit = $true; $planted[$planted.Count - 1].Aud = 'AzureADMultipleOrgs'
    # the notes of the objects (item 13): what the customer's notes rules read (see the setup rows below). Most objects have none.
    $notesFor = {
        param($a)
        $m = $ctx.Members; $i = $a.Idx
        if ($a.Name -eq 'Contoso Twin Owner Alpha') { return 'Owner: ' + $ctx.Members[17].Display }
        switch ($i % 10) {
            0 { 'Business contact: ' + $m[($i * 7) % 300].Upn }
            1 { 'Business contact: nobody.known@contoso.com' }
            2 { 'Business contact: ' + @($ctx.Members | Where-Object { -not $_.Enabled })[$i % 5].Upn }
            3 { 'Business contact: ' + $m[($i * 3) % 300].Upn + '; ' + $m[($i * 5 + 1) % 300].Upn }
            4 { 'Migrated from the old system, nothing else recorded here' }
            5 { 'Ticket: CHG' + (4000 + $i) }
            6 { 'Owner: ' + $m[($i * 11) % 300].Display }
            7 { 'Staff no: 100234' }
            default { '' }
        }
    }
    $a_mi = @(for ($i = 0; $i -lt [int](30 * $ctx.Scale); $i++) { @{ Id = (Demo-Guid 'misp' $i); AppId = (Demo-Guid 'miapp' $i); Name = ('func-contoso-{0}-{1}' -f (Demo-Pick $ctx @('billing', 'export', 'sync', 'alerts', 'etl', 'backup')), $i); Created = $ctx.Now.AddDays(-(Demo-Int $ctx 10 700)) } })
    $a_sps = [System.Collections.Generic.List[object]]::new()
    foreach ($m in $a_msSp) { $a_sps.Add(@{ Id = $m.Id; AppId = $m.AppId; Name = $m.Name; Type = 'Application'; Tenant = $m.Tenant; Created = $m.Created; Kind = 'ms'; Gone = $null }) }
    foreach ($a in $a_apps) { if ($a.HasSp) { $a_sps.Add(@{ Id = $a.SpId; AppId = $a.AppId; Name = $a.Name; Type = 'Application'; Tenant = $own; Created = $a.Created.AddMinutes(5); Kind = 'own'; App = $a; Gone = $a.Gone }) } }
    foreach ($t in $a_tp) { $a_sps.Add(@{ Id = $t.Id; AppId = $t.AppId; Name = $t.Name; Type = 'Application'; Tenant = $t.Tenant; Created = $t.Created; Kind = 'tp'; Idx = $t.Idx; Gone = $null }) }
    foreach ($m in $a_mi) { $a_sps.Add(@{ Id = $m.Id; AppId = $m.AppId; Name = $m.Name; Type = 'ManagedIdentity'; Tenant = $null; Created = $m.Created; Kind = 'mi'; Gone = $null }) }
    # agent identities (Microsoft documents servicePrincipalType ServiceIdentity for all of them and @odata.type agentIdentity) and one blueprint principal; one agent is only ever called as a resource
    for ($i = 0; $i -lt 3; $i++) {
        $a_sps.Add(@{ Id = (Demo-Guid 'agentsp' $i); AppId = (Demo-Guid 'agentapp' $i); Name = @('Contoso Copilot Agent Expenses', 'Contoso Copilot Agent HR Helper', 'Contoso Agent Blueprint Principal')[$i]; Type = 'ServiceIdentity'
            OData = $(if ($i -lt 2) { '#microsoft.graph.agentIdentity' } else { '#microsoft.graph.agentIdentityBlueprintPrincipal' }); Tenant = $own; Created = $ctx.Now.AddDays(-(20 + 9 * $i)); Kind = 'agent'; Gone = $null; ResOnly = ($i -eq 1) })
    }
    $samlN = 0
    foreach ($sp in $a_sps) {
        $sp.Creds = @(); $sp.Held = @()
        if ($sp.Kind -eq 'tp' -and ((Demo-Chance $ctx 0.45) -and $sp.Idx % 11 -eq 3)) { $c = & $a_cred; $c.Kind = 'secret'; $c.Name = 'vendor'; $c.Key = (Demo-Guid 'spkey' $sp.Idx); $sp.Creds += , $c }
        if ($sp.Kind -eq 'own' -and (Demo-Chance $ctx 0.22)) { $c = & $a_cred; $c.Kind = 'cert'; $c.Name = 'saml-signing'; $c.Key = (Demo-Guid 'spkey' (1000 + $sp.App.Idx)); $c.SamlMode = ($samlN % 3); if ($samlN -eq 0) { $c.End = 20; $c.Start = 20 - $c.Life } elseif ($samlN -eq 1) { $c.End = 25; $c.Start = 25 - $c.Life }; $samlN++; $sp.Creds += , $c
            if ($c.SamlMode -eq 2) { $c2 = [ordered]@{}; foreach ($kk in @($c.Keys)) { $c2[$kk] = $c[$kk] }; $c2.Kind = 'secret'; $c2.Name = 'saml-signing-secret'; $c2.Key = (Demo-Guid 'spkey' (2000 + $sp.App.Idx)); $sp.Creds += , $c2 } }
        if ($sp.Kind -eq 'own') { foreach ($p in $sp.App.Perms) { if ($p.Type -eq 'Role' -and (Demo-Chance $ctx 0.85)) { $sp.Held += , $p } } }
        if ($sp.Kind -eq 'tp' -and (Demo-Chance $ctx 0.35)) { $np = Demo-Int $ctx 1 4; for ($k = 0; $k -lt $np; $k++) { $pool = $(if (Demo-Chance $ctx 0.01) { $highRoles } else { $lowRoles }); $r = Demo-Pick $ctx $pool; $sp.Held += , @{ Type = 'Role'; Id = $r.Id; Value = $r.Value } } }
        if ($sp.Kind -eq 'mi' -and (Demo-Chance $ctx 0.5)) { $r = Demo-Pick $ctx $lowRoles; $sp.Held += , @{ Type = 'Role'; Id = $r.Id; Value = $r.Value } }
        $sp.Held = @($sp.Held | Group-Object { $_.Id } | ForEach-Object { $_.Group[0] })
        $r = $ctx.Rng.NextDouble()
        $sp.LastIn = if ($sp.Kind -eq 'ms') { Demo-Int $ctx 0 2 } elseif ($sp.Kind -eq 'mi') { $(if ($r -lt 0.8) { Demo-Int $ctx 0 20 } else { Demo-Int $ctx 150 400 }) } else { $(if ($r -lt 0.55) { Demo-Int $ctx 0 60 } elseif ($r -lt 0.80) { Demo-Int $ctx 100 450 } else { $null }) }
    }
    # the third parties that hold Tier 0 or Tier 1 application permissions (one verified publisher, one not)
    foreach ($v in @(@(900, 'Fabrikam Mail Archiver', @('Mail.ReadWrite', 'Files.Read.All'), $null), @(901, 'Northwind Backup Pro', @('Sites.Read.All'), 'Northwind Traders'))) {
        $a_sps.Add(@{ Id = (Demo-Guid 'tpsp' $v[0]); AppId = (Demo-Guid 'tpapp' $v[0]); Name = $v[1]; Type = 'Application'; Tenant = (Demo-Guid 'vendor' ($v[0] % 3)); Created = $ctx.Now.AddDays(-400); Kind = 'tp'; Idx = $v[0]; Gone = $null; Verified = $v[3]; Planted = $v[2] })
    }
    $a_spById = @{}; foreach ($sp in $a_sps) { $a_spById[$sp.Id] = $sp }
    foreach ($sp in $a_sps) { if ($sp.ResOnly) { $sp.LastIn = 12 } }
    $a_spById[$exoSp.Id].Creds = @(@{ Kind = 'secret'; Name = 'added-later'; Key = (Demo-Guid 'spkey' 9002); End = 100; Start = -80; Life = 180 })          # a secret on the service principal of a Microsoft application (priority 1)
    $hrx = @($planted | Where-Object { $_.Name -eq 'Contoso Hr Export' })[0]; $a_spById[$hrx.SpId].Creds = @(@{ Kind = 'secret'; Name = 'sp-secret'; Key = (Demo-Guid 'spkey' 9001); End = 100; Start = -80; Life = 180 })          # and on one of this tenant's own (priority 2)          # the agent that is only ever called as a resource has a date as a resource only
    foreach ($a in $planted) { if ($a.Name -eq 'Contoso Legacy Sync') { $a.Created = $ctx.Now.AddDays(-1300); $a_spById[$a.SpId].Created = $a.Created.AddMinutes(5) } }          # the oldest class: over 3 years
    foreach ($a in $planted) { $sp = $a_spById[$a.SpId]; $sp.Held = @($a.Held); $sp.LastIn = $a.LastIn; $sp.Creds = @() }
    foreach ($sp in $a_sps) { if ($sp.Planted) { $sp.Held = @($sp.Planted | ForEach-Object { @{ Type = 'Role'; Id = $roleBy[$_].Id; Value = $_ } }); $sp.LastIn = 3; $sp.Creds = @() } }
    # the expected list: the payroll gateway is run by the finance team (no single owner, by decision); the legacy sync keeps its secret until the cut-over in March
    $tmpE = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demo-expected-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmpE
    try {
        $gw = @($planted | Where-Object { $_.Name -eq 'Contoso Payroll Gateway' })[0]; $ls = @($planted | Where-Object { $_.Name -eq 'Contoso Legacy Sync' })[0]
        "AppId,ObjectId,Rule,Reason,DecidedBy,DecidedOn`r`n,$($gw.SpId),HIGHNOOWNER,Run by the finance team as a shared service; the team answers for it,ada.contoso@contoso.com,$($ctx.Now.AddDays(-40).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))`r`n$($ls.AppId),,SECRETONHIGH,Secret stays until the cut-over to the new sync in March,bob.contoso@contoso.com,$($ctx.Now.AddDays(-12).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))`r`n" | Set-Content -LiteralPath (Join-Path $tmpE 'AppExpected.csv') -Encoding utf8
        $null = Import-MggSetupTable -Store $ctx.Store -Path (Join-Path $tmpE 'AppExpected.csv')
        # one control set up (invented): the Controls page has a row, and the pack status says ControlCount 1. It is decided by the rule NOOWNER, so it follows the findings.
        "ControlKey,Title,Requirement,Reference,DecidedByRule,DecidedByMeasure,Pack`r`nDEMO-OWN-1,Every application has a named owner,Every application registration of this tenant has at least one active owner,Contoso demo policy 1,NOOWNER,,apps`r`n" | Set-Content -LiteralPath (Join-Path $tmpE 'Control.csv') -Encoding utf8 -NoNewline
        $null = Import-MggSetupTable -Store $ctx.Store -Path (Join-Path $tmpE 'Control.csv')
    } finally { Remove-Item -LiteralPath $tmpE -Recurse -Force -ErrorAction SilentlyContinue }
    $iso = { param($d) Demo-Ago $ctx $d }
    $dates = @(-42, -28, -14, -7, 0) | ForEach-Object { $ctx.Now.AddDays($_).AddMinutes(-30) }
    $vdates = @(-14, 0) | ForEach-Object { $ctx.Now.AddDays($_).AddMinutes(-20) }
    $dayOf = { param($w) ($ctx.Now - $w).TotalDays }

    # ================= graph-applications
    $total += Demo-LandSweep $ctx -Feed 'graph-applications' -Dates $dates -Build {
        param($when, $isNewest)
        $ap = [System.Collections.Generic.List[object]]::new(); $pw = [System.Collections.Generic.List[object]]::new(); $ky = [System.Collections.Generic.List[object]]::new(); $pm = [System.Collections.Generic.List[object]]::new(); $ru = [System.Collections.Generic.List[object]]::new()
        $ago = & $dayOf $when
        foreach ($a in $a_apps) {
            if ($a.Created -gt $when) { continue }; if ($a.Gone -and $a.Gone -le $when) { continue }
            $cs = @($a.Creds | Where-Object { $_.Start -le -$ago })
            $sec = @($cs | Where-Object { $_.Kind -eq 'secret' }); $crt = @($cs | Where-Object { $_.Kind -eq 'cert' })
            $ap.Add([ordered]@{ Id = $a.Id; AppId = $a.AppId; DisplayName = $a.Name; CreatedDateTime = (Demo-Iso $a.Created); SignInAudience = $(if ($a.Idx -eq 12 -and -not $isNewest) { $(if ($a.Aud -eq 'AzureADMyOrg') { 'AzureADMultipleOrgs' } else { 'AzureADMyOrg' }) } else { $a.Aud }); PublisherDomain = 'contoso.com'; VerifiedPublisherName = $null; VerifiedPublisherId = $null
                IdentifierUris = $null; Tags = $null; Description = $null; DisabledByMicrosoftStatus = $null; IsFallbackPublicClient = [int]($a.Idx % 17 -eq 2); ImplicitGrantAccessToken = $(if ($a.Idx -eq 11) { $null } else { [int]($a.Idx % 29 -eq 5 -or $a.Implicit -eq $true) }); ImplicitGrantIdToken = [int]($a.Idx % 13 -eq 6)
                PasswordCount = $sec.Count; KeyCount = $crt.Count; PermissionCount = @($a.Perms).Count; ODataType = '#microsoft.graph.application'; SpLockEnabled = $(if ($a.Idx % 50 -eq 49) { $null } else { [int]($a.Idx % 4 -ne 0) }); SpLockAllProperties = [int]($a.Idx % 4 -eq 1); SpLockCredentialsVerify = [int]($a.Idx % 4 -ne 0); SpLockCredentialsSign = 0; SpLockTokenEncryptionKey = 0; Notes = (& $notesFor $a) })
            foreach ($c in $sec) { $pw.Add([ordered]@{ ApplicationId = $a.Id; AppId = $a.AppId; KeyId = $c.Key; DisplayName = $c.Name; Hint = 'a1~'; StartDateTime = (& $iso (-$c.Start)); EndDateTime = $(if ($c.NoEnd) { $null } else { & $iso (-$c.End) }) }) }
            foreach ($c in $crt) { $ky.Add([ordered]@{ ApplicationId = $a.Id; AppId = $a.AppId; KeyId = $c.Key; DisplayName = $c.Name; Type = 'AsymmetricX509Cert'; Usage = 'Verify'; StartDateTime = (& $iso (-$c.Start)); EndDateTime = (& $iso (-$c.End)); CustomKeyIdentifier = 'AB12CD34' }) }
            foreach ($p in $a.Perms) { $pm.Add([ordered]@{ ApplicationId = $a.Id; AppId = $a.AppId; ResourceAppId = $graphAppId; PermissionId = $p.Id; PermissionType = $p.Type }) }
            $pl = if ($a.Idx % 3 -eq 0) { 'spa' } elseif ($a.Idx % 5 -eq 0) { 'publicClient' } else { 'web' }
            $slug = ($a.Name -replace '^Contoso ', '' -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
            $ru.Add([ordered]@{ ApplicationId = $a.Id; AppId = $a.AppId; Platform = $pl; RedirectUri = $(if ($pl -eq 'publicClient') { 'myapp://auth' } elseif ($a.Idx % 23 -eq 4) { "http://localhost:5000/$slug" } else { "https://$slug.contoso.com/signin" }) })
            if ($a.Idx % 31 -eq 7) { $ru.Add([ordered]@{ ApplicationId = $a.Id; AppId = $a.AppId; Platform = 'web'; RedirectUri = "http://$slug.contoso.com/old-callback" }) }          # http, not https (planted)
            if ($a.Idx % 41 -eq 9 -or $a.Wild -eq $true) { $ru.Add([ordered]@{ ApplicationId = $a.Id; AppId = $a.AppId; Platform = 'web'; RedirectUri = "https://*.$slug.contoso.com/signin" }) }          # a wildcard (planted)
        }
        @{ Entra_Application = $ap; Entra_ApplicationPassword = $pw; Entra_ApplicationKey = $ky; Entra_ApplicationPermission = $pm; Entra_ApplicationRedirectUri = $ru }
    }

    # ================= graph-service-principals (+ the roles and scopes Microsoft Graph exposes)
    $total += Demo-LandSweep $ctx -Feed 'graph-service-principals' -Dates $dates -Build {
        param($when, $isNewest)
        $sr = [System.Collections.Generic.List[object]]::new(); $pw = [System.Collections.Generic.List[object]]::new(); $ky = [System.Collections.Generic.List[object]]::new(); $ar = [System.Collections.Generic.List[object]]::new(); $sc = [System.Collections.Generic.List[object]]::new()
        $ago = & $dayOf $when
        foreach ($sp in $a_sps) {
            if ($sp.Created -gt $when) { continue }; if ($sp.Gone -and $sp.Gone -le $when) { continue }
            $cs = @($sp.Creds | Where-Object { $_.Start -le -$ago })
            $sec = @($cs | Where-Object { $_.Kind -eq 'secret' }); $crt = @($cs | Where-Object { $_.Kind -eq 'cert' })
            $isGraph = ($sp.Id -eq $graphSp.Id)
            $sr.Add([ordered]@{ Id = $sp.Id; AppId = $sp.AppId; DisplayName = $sp.Name; AppDisplayName = $sp.Name; ServicePrincipalType = $sp.Type; AccountEnabled = [int](-not (($sp.Kind -eq 'tp' -and $sp.Idx % 29 -eq 3) -or ($sp.Kind -eq 'own' -and $sp.Idx % 13 -eq 5))); AppOwnerOrganizationId = $sp.Tenant
                Tags = $null; AppRoleAssignmentRequired = 0; SignInAudience = 'AzureADMyOrg'; VerifiedPublisherName = $sp.Verified; VerifiedPublisherId = $null; PreferredSingleSignOnMode = $(if (($sp.Kind -eq 'tp' -and $sp.Idx % 4 -eq 0) -or @($crt | Where-Object { $_.Name -eq 'saml-signing' }).Count -gt 0) { 'saml' } else { $null })
                LoginUrl = $null; Homepage = $null; ServicePrincipalNames = $null; NotificationEmailAddresses = $($sg = @($crt | Where-Object { $_.Name -eq 'saml-signing' }); if ($sg.Count -eq 0) { $null } elseif ($sg[0].SamlMode -eq 1) { $ctx.Members[0].Mail } elseif ($sg[0].SamlMode -eq 2) { 'former.colleague@contoso.com;' + $ctx.Members[1].Mail.ToUpperInvariant() } else { 'former.colleague@contoso.com;shared.inbox@elsewhere.example' }); Description = $null; DisabledByMicrosoftStatus = $null; DeletedDateTime = $null
                PasswordCount = $sec.Count; KeyCount = $crt.Count; AppRoleCount = $(if ($isGraph) { $roles.Count } else { 0 }); ScopeCount = $(if ($isGraph) { $scopes.Count } else { 0 }); ODataType = $(if ($sp.OData) { $sp.OData } else { '#microsoft.graph.servicePrincipal' }); Notes = $(if ($sp.Kind -eq 'agent') { 'Business contact: ' + $ctx.Members[40].Upn } else { '' }) })
            foreach ($c in $sec) { $pw.Add([ordered]@{ ServicePrincipalId = $sp.Id; AppId = $sp.AppId; KeyId = $c.Key; DisplayName = $c.Name; Hint = 'x9~'; StartDateTime = (& $iso (-$c.Start)); EndDateTime = (& $iso (-$c.End)) }) }
            foreach ($c in $crt) { $ky.Add([ordered]@{ ServicePrincipalId = $sp.Id; AppId = $sp.AppId; KeyId = $c.Key; DisplayName = $c.Name; Type = 'AsymmetricX509Cert'; Usage = $(if ($c.Name -eq 'saml-signing') { 'Sign' } else { 'Verify' }); StartDateTime = (& $iso (-$c.Start)); EndDateTime = (& $iso (-$c.End)); CustomKeyIdentifier = 'CD34EF56' }) }
        }
        foreach ($r in $roles) { $ar.Add([ordered]@{ ServicePrincipalId = $graphSp.Id; AppId = $graphAppId; RoleId = $r.Id; Value = $r.Value; DisplayName = ($r.Value -replace '\.', ' '); AllowedMemberTypes = 'Application'; IsEnabled = 1; Origin = 'Application' }) }
        foreach ($r in $scopes) { $sc.Add([ordered]@{ ServicePrincipalId = $graphSp.Id; AppId = $graphAppId; ScopeId = $r.Id; Value = $r.Value; Type = 'User'; IsEnabled = 1; AdminConsentDisplayName = "Consent $($r.Value)"; UserConsentDisplayName = $null }) }
        foreach ($x in @(@($exoSp, 'Exchange.ManageAsApp', 1), @($exoSp, 'full_access_as_app', 2), @($spoSp, 'Sites.FullControl.All', 3), @($spoSp, 'Sites.Read.All', 4))) {
            $ar.Add([ordered]@{ ServicePrincipalId = $x[0].Id; AppId = $x[0].AppId; RoleId = (Demo-Guid 'otherrole' $x[2]); Value = $x[1]; DisplayName = $x[1]; AllowedMemberTypes = 'Application'; IsEnabled = 1; Origin = 'Application' }) }
        @{ Entra_ServicePrincipal = $sr; Entra_ServicePrincipalPassword = $pw; Entra_ServicePrincipalKey = $ky; Entra_ServicePrincipalAppRole = $ar; Entra_ServicePrincipalScope = $sc }
    }

    # ================= graph-oauth2-grants
    $a_grants = [System.Collections.Generic.List[object]]::new(); $gi = 0
    foreach ($sp in $a_sps) {
        if ($sp.Kind -eq 'ms' -or $sp.Kind -eq 'mi') { continue }
        if (Demo-Chance $ctx 0.5) {
            $k = Demo-Int $ctx 1 4; $names = @(1..$k | ForEach-Object { Demo-Pick $ctx @('User.Read', 'Mail.Read', 'Calendars.ReadWrite', 'Contacts.Read', 'Sites.Read.All', 'offline_access', 'openid', 'profile', 'Mail.ReadWrite', 'Tasks.ReadWrite', 'Group.Read.All') } | Select-Object -Unique)
            $a_grants.Add(@{ Id = (Demo-Guid 'grant' $gi); Client = $sp.Id; Type = 'AllPrincipals'; User = $null; Scope = (' ' + ($names -join ' ')); Created = $sp.Created.AddDays((Demo-Int $ctx 0 20)) }); $gi++
        }
        if (Demo-Chance $ctx 0.3) {
            $nu = Demo-Int $ctx 1 6
            for ($k = 0; $k -lt $nu; $k++) { $a_grants.Add(@{ Id = (Demo-Guid 'grant' $gi); Client = $sp.Id; Type = 'Principal'; User = $ctx.Members[$ctx.Rng.Next(0, $ctx.Members.Count)].Id; Scope = (' ' + (Demo-Pick $ctx @('User.Read', 'Mail.Read', 'Files.Read.All', 'Calendars.ReadWrite', 'openid profile'))); Created = $sp.Created.AddDays((Demo-Int $ctx 0 60)) }); $gi++ }
        }
    }
    $total += Demo-LandSweep $ctx -Feed 'graph-oauth2-grants' -Dates $dates -Build {
        param($when, $isNewest)
        $ghost = @(for ($k = 0; $k -lt 4; $k++) { [ordered]@{ id = (Demo-Guid 'ghostgrant' $k); clientId = (Demo-Guid 'ghostsp' ($k % 3)); consentType = 'AllPrincipals'; principalId = $null; resourceId = $graphSp.Id; scope = ' User.Read Mail.Read' } })
        @{ Entra_OAuth2Grant = @($ghost) + @($a_grants | Where-Object { $_.Created -le $when -and $a_spById[$_.Client].Created -le $when } | ForEach-Object { [ordered]@{ id = $_.Id; clientId = $_.Client; consentType = $_.Type; principalId = $_.User; resourceId = $graphSp.Id; scope = $_.Scope } }) }
    }

    # ================= graph-app-signin-activity (the optional beta report)
    $total += Demo-LandSweep $ctx -Feed 'graph-app-signin-activity' -Dates @($dates[-1]) -Build {
        param($when, $isNewest)
        $rows = foreach ($sp in $a_sps) {
            if ($null -eq $sp.LastIn) { continue }
            $dt = & $iso $sp.LastIn; $deleg = ($sp.Kind -eq 'ms' -or ($sp.Kind -eq 'own' -and $sp.App.Idx % 2 -eq 0) -or ($sp.Kind -eq 'tp' -and $sp.Idx % 2 -eq 0))
            [ordered]@{ AppId = $sp.AppId; LastSignInDateTime = $dt; DelegatedClientLastSignIn = $(if ($deleg -and -not $sp.ResOnly) { $dt } else { $null }); DelegatedResourceLastSignIn = $(if ($sp.Kind -eq 'ms' -or $sp.ResOnly) { $dt } else { $null })
                AppAuthClientLastSignIn = $(if (-not $deleg -and -not $sp.ResOnly) { $dt } else { $null }); AppAuthResourceLastSignIn = $null }
        }
        @{ Entra_AppSignInActivity = @($rows) }
    }

    # ================= the entity of the applications: exceptions and name rows added to the tables the identity area loaded (an explicit decision, a prefix, a pattern)
    $addSetup = {
        param($table, $cols, $new)      # the rows of the table as the identity area loaded them (when it did), plus these; the file is the whole truth, so the table is loaded again
        $have = @(try { Invoke-MggQuery -Store $ctx.Store -Sql ('SELECT ' + ($cols -join ', ') + ' FROM Setup_' + $table) } catch { })
        $dir2 = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demo-ent-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $dir2
        try {
            $f = Join-Path $dir2 "$table.csv"
            @($have | ForEach-Object { $o = [ordered]@{}; foreach ($c in $cols) { $o[$c] = $_.$c }; [pscustomobject]$o }) + @($new | ForEach-Object { $o = [ordered]@{}; $r = $_; foreach ($c in $cols) { $o[$c] = $r[$c] }; [pscustomobject]$o }) |
                ConvertTo-Csv | Set-Content -LiteralPath $f -Encoding utf8
            $null = Import-MggSetupTable -Store $ctx.Store -Path $f
        } finally { Remove-Item -LiteralPath $dir2 -Recurse -Force -ErrorAction SilentlyContinue }
    }
    $decided = $ctx.Now.ToString('yyyy-MM-dd')
    & $addSetup 'EntityMap' @('Kind', 'Value', 'Entity') @(@{ Kind = 'AppNamePrefix'; Value = 'Contoso Payroll'; Entity = 'Finance' }, @{ Kind = 'AppNameContains'; Value = 'HR '; Entity = 'Human Resources' }, @{ Kind = 'AppNameContains'; Value = 'Inventory'; Entity = 'Operations' })
    & $addSetup 'EntityException' @('ObjectType', 'ObjectKey', 'Entity', 'DecidedBy', 'DecidedOn', 'Note') @(
        @{ ObjectType = 'Application'; ObjectKey = $a_apps[7].AppId; Entity = 'Legal'; DecidedBy = 'B. Example'; DecidedOn = $decided; Note = 'owned by Legal although its owners are elsewhere' },
        @{ ObjectType = 'ServicePrincipal'; ObjectKey = $a_apps[10].SpId; Entity = 'IT'; DecidedBy = 'B. Example'; DecidedOn = $decided; Note = 'service account of the IT team' })
    # ================= visits: owners of the applications and of the service principals
    $ownerRow = { param($key, $col, $u) [ordered]@{ $col = $key; OwnerId = $u.Id; OwnerType = 'user'; DisplayName = $u.Display; UserPrincipalName = $u.Upn; AccountEnabled = $u.Enabled } }
    $disabledMembers = @($ctx.Members | Where-Object { -not $_.Enabled })
    $enabledMembers = @($ctx.Members | Where-Object { $_.Enabled })
    # entity of the applications (docs\entity-dimension.md, Applications): the two-owner apps take their owners from one department (a majority of 2 of 2) or from two (a tie, 6 Unmapped)
    $deptPeople = @{}; foreach ($d in 'Finance', 'Sales', 'Engineering') { $deptPeople[$d] = @($enabledMembers | Where-Object { $_.Dept -eq $d }) }
    $items = [ordered]@{}
    foreach ($a in $a_apps) {
        if ($a.Gone -or $a.Owners -eq 'unvisited') { continue }
        $rows = switch ($a.Owners) {
            'one' { if ($a.OwnerUser) { @(& $ownerRow $a.Id 'ApplicationId' $a.OwnerUser) } else { @(& $ownerRow $a.Id 'ApplicationId' $enabledMembers[$ctx.Rng.Next(0, $enabledMembers.Count)]) } }
            'two' { if ($a.Idx % 4 -eq 0) { $f = $deptPeople['Finance']; @((& $ownerRow $a.Id 'ApplicationId' $f[$a.Idx % $f.Count]), (& $ownerRow $a.Id 'ApplicationId' $f[($a.Idx + 7) % $f.Count])) }
                    elseif ($a.Idx % 4 -eq 1) { $f = $deptPeople['Finance']; $s = $deptPeople['Sales']; @((& $ownerRow $a.Id 'ApplicationId' $f[$a.Idx % $f.Count]), (& $ownerRow $a.Id 'ApplicationId' $s[$a.Idx % $s.Count])) }
                    else { @((& $ownerRow $a.Id 'ApplicationId' $enabledMembers[$ctx.Rng.Next(0, $enabledMembers.Count)]), (& $ownerRow $a.Id 'ApplicationId' $enabledMembers[$ctx.Rng.Next(0, $enabledMembers.Count)])) } }
            'disabled' { @(& $ownerRow $a.Id 'ApplicationId' $disabledMembers[$ctx.Rng.Next(0, $disabledMembers.Count)]) }
            'viasp' { $ps = @($planted | Where-Object { $_.Name -eq 'Contoso Planner Sync' })[0]; @([ordered]@{ ApplicationId = $a.Id; OwnerId = $ps.SpId; OwnerType = 'servicePrincipal'; DisplayName = $ps.Name; UserPrincipalName = $null; AccountEnabled = 1 }) }
            default { @() }
        }
        $rows = @($rows | Group-Object { $_.OwnerId } | ForEach-Object { $_.Group[0] })
        $items[$a.Id] = @{ Table = 'Entra_ApplicationOwner'; VisitTable = 'Entra_ApplicationOwnerVisit'; Rows = $rows; Visit = [ordered]@{ ApplicationId = $a.Id; State = 'Active'; OwnerCount = $rows.Count } }
    }
    $total += Demo-LandVisit $ctx -Feed 'graph-application-owners' -When $ctx.Now.AddMinutes(-25) -Items $items

    $items = [ordered]@{}
    foreach ($sp in $a_sps) {
        if ($sp.Kind -eq 'ms' -or $sp.Gone -or $sp.Kind -eq 'mi' -or ($sp.Kind -eq 'tp' -and $sp.Idx % 3 -ne 0)) { continue }
        $rows = @(); if ($sp.Name -eq 'Contoso Planner Sync') { $rows = @((& $ownerRow $sp.Id 'ServicePrincipalId' $enabledMembers[3]), (& $ownerRow $sp.Id 'ServicePrincipalId' $enabledMembers[9])) } elseif ($sp.Kind -eq 'own' -and -not (Demo-Chance $ctx 0.25)) { $rows = @(& $ownerRow $sp.Id 'ServicePrincipalId' $enabledMembers[$ctx.Rng.Next(0, $enabledMembers.Count)]) }
        if ($sp.Name -eq 'Contoso Owned By Automation') { $rows = @() }      # the one application that only an application owns: its enterprise application has no owner either
        $items[$sp.Id] = @{ Table = 'Entra_ServicePrincipalOwner'; VisitTable = 'Entra_ServicePrincipalOwnerVisit'; Rows = $rows; Visit = [ordered]@{ ServicePrincipalId = $sp.Id; State = 'Active'; OwnerCount = $rows.Count } }
    }
    $total += Demo-LandVisit $ctx -Feed 'graph-service-principal-owners' -When $ctx.Now.AddMinutes(-24) -Items $items

    # ================= visits: application permissions held (two loads, so the permission changes have a previous one)
    foreach ($vw in $vdates) {
        $ago = & $dayOf $vw; $items = [ordered]@{}
        foreach ($sp in $a_sps) {
            if ($sp.Kind -eq 'ms' -or $sp.Created -gt $vw -or ($sp.Gone -and $sp.Gone -le $vw)) { continue }
            $held = @($sp.Held)
            if ($ago -gt 1 -and $held.Count -gt 1 -and $sp.Id.Substring(0, 1) -lt '3') { $held = @($held | Select-Object -SkipLast 1) }
            $rows = @($held | ForEach-Object { [ordered]@{ ServicePrincipalId = $sp.Id; AssignmentId = (Demo-Guid ('ra' + $sp.Id + $_.Id) 1); AppRoleId = $_.Id; PrincipalId = $sp.Id; PrincipalType = 'ServicePrincipal'; PrincipalDisplayName = $sp.Name
                ResourceId = $graphSp.Id; ResourceDisplayName = 'Microsoft Graph'; CreatedDateTime = (Demo-Ago $ctx 30) } })
            $items[$sp.Id] = @{ Table = 'Entra_AppRoleAssignment'; VisitTable = 'Entra_AppRoleAssignmentVisit'; Rows = $rows; Visit = [ordered]@{ ServicePrincipalId = $sp.Id; State = 'Active'; AssignmentCount = $rows.Count } }
        }
        $total += Demo-LandVisit $ctx -Feed 'graph-app-role-assignments' -When $vw -Items $items
    }

    # ================= graph-directory-role-assignments: role definitions, admins (users) and a few service principals
    $roleDefs = @(@('Global Administrator', 1), @('Privileged Role Administrator', 1), @('Application Administrator', 1), @('Cloud Application Administrator', 1), @('Exchange Administrator', 1), @('SharePoint Administrator', 1),
        @('User Administrator', 1), @('Helpdesk Administrator', 0), @('Reports Reader', 0), @('Security Reader', 0), @('Global Reader', 0), @('Directory Readers', 0), @('Billing Administrator', 0), @('Teams Administrator', 0))
    $defRows = @(for ($i = 0; $i -lt $roleDefs.Count; $i++) { $id = Demo-Guid 'roledef' $i; [ordered]@{ Id = $id; DisplayName = $roleDefs[$i][0]; Description = "Can manage $($roleDefs[$i][0].ToLowerInvariant()) settings."; IsBuiltIn = 1; IsEnabled = 1; IsPrivileged = $roleDefs[$i][1]; TemplateId = $id } })
    $assign = [System.Collections.Generic.List[object]]::new()
    $mkAssign = { param($pid2, $role, $type, $name, $appId) [ordered]@{ Id = (Demo-Guid 'roleas' $assign.Count); PrincipalId = $pid2; RoleDefinitionId = (Demo-Guid 'roledef' $role); DirectoryScopeId = '/'; AppScopeId = $null; PrincipalType = $type; PrincipalDisplayName = $name; PrincipalAppId = $appId } }
    for ($k = 0; $k -lt $ctx.Admins.Count; $k++) {
        $u = $ctx.Admins[$k]; $rs = @($(if ($k -lt 4) { 0 } else { Demo-Pick $ctx @(2, 4, 5, 6, 7, 7, 8, 9, 10, 12, 13) }))
        if ($k -ge 4 -and $k -lt 6) { $rs += 1 }; if (Demo-Chance $ctx 0.25) { $rs += 11 }
        foreach ($r in ($rs | Select-Object -Unique)) { $assign.Add((& $mkAssign $u.Id $r 'user' $u.Display $null)) }
    }
    $ownSps = @($a_sps | Where-Object { $_.Kind -eq 'own' } | Select-Object -First ([int](14 * $ctx.Scale)))
    for ($k = 0; $k -lt $ownSps.Count; $k++) { $assign.Add((& $mkAssign $ownSps[$k].Id (@(2, 10, 5, 11, 9, 8, 12, 13)[$k % 8]) 'servicePrincipal' $ownSps[$k].Name $ownSps[$k].AppId)) }
    foreach ($sp in @($a_sps | Where-Object { $_.Kind -eq 'tp' } | Select-Object -First 3)) { $assign.Add((& $mkAssign $sp.Id 11 'servicePrincipal' $sp.Name $sp.AppId)) }
    foreach ($sp in @($a_sps | Where-Object { $_.Kind -eq 'mi' } | Select-Object -First 3)) { $assign.Add((& $mkAssign $sp.Id 11 'servicePrincipal' $sp.Name $sp.AppId)) }
    for ($k = 0; $k -lt 2; $k++) { $assign.Add((& $mkAssign (Demo-Guid 'ghostsp' (10 + $k)) 11 'servicePrincipal' $null $null)) }      # a role held by a principal that is not in the inventory (deleted since)
    # who can change an application as people (item 12): a role scoped to ONE application (the platform allows no group as an owner, so the group path is the scoped role): a large group, a small group that contains a medium group, a group the groups feed does not have
    if ($ctx.Groups -and $ctx.Groups.Count -gt 30) {
        $bigG = @($ctx.Groups | Sort-Object { $_.Members.Count } -Descending)[0]
        $midG = @($ctx.Groups | Where-Object { $_.Members.Count -ge 22 -and $_.Members.Count -le 45 -and $_.Id -ne $bigG.Id } | Select-Object -First 1)[0]
        $topG = @($ctx.Groups | Where-Object { $_.Members.Count -ge 2 -and $_.Members.Count -le 6 -and $_.Id -ne $bigG.Id } | Select-Object -First 1)[0]
        $scoped = { param($appName, $role, $gid, $glabel, $useSp) $x = @($planted | Where-Object { $_.Name -eq $appName })[0]; $row = & $mkAssign $gid $role 'group' $glabel $null; $row.DirectoryScopeId = '/' + $(if ($useSp) { $x.SpId } else { $x.Id }); $assign.Add($row) }
        & $scoped 'Contoso Shared Reporting' 2 $bigG.Id $bigG.Name $false
        & $scoped 'Contoso Nested Access' 3 $topG.Id $topG.Name $true
        & $scoped 'Contoso Unread Members' 2 (Demo-Guid 'ghostgroup' 1) 'Contoso Ghost Admins' $false
        $hasGroupsFeed = @(Invoke-MggQuery -Store $ctx.Store -Sql "SELECT 1 AS N FROM Feed WHERE Name = 'graph-groups'").Count -gt 0
        if ($hasGroupsFeed) {
            $gw = $ctx.Now.AddMinutes(-15); $gid2 = Start-MggLoad -Store $ctx.Store -Feed 'graph-groups' -NowUtc $gw
            $gn = Demo-WriteTable $ctx 'Entra_GroupMember' @([ordered]@{ groupId = $topG.Id; memberId = $midG.Id; ODataType = '#microsoft.graph.group' }) $gid2 $gw
            Complete-MggLoad -Store $ctx.Store -LoadId $gid2 -Status Complete -Rows $gn -NowUtc $gw.AddMinutes(1)
            $null = Update-MggCurrentView -Store $ctx.Store -Feed 'graph-groups'
        }
    }
    $total += Demo-LandSweep $ctx -Feed 'graph-directory-role-assignments' -Dates @($dates[-2], $dates[-1]) -Build {
        param($when, $isNewest)
        @{ Entra_DirectoryRoleDefinition = $defRows; Entra_DirectoryRoleAssignment = @($assign | Select-Object -First $(if ($isNewest) { $assign.Count } else { $assign.Count - 2 })) }
    }
    $total
}

