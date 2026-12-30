# Test-AppExoFeeds.ps1 - the three Exchange feeds of the apps pack: exo-application-access-policies, exo-service-principals, exo-app-role-assignments.
# No Exchange, no tenant, no network: Get-ApplicationAccessPolicy, Get-ServicePrincipal, Get-ManagementRoleAssignment and Get-ManagementScope are global fake functions
# (as in Test-Exo.ps1); every list goes through Get-MggExoList of src\lib\Mgg.Exo.psm1. Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Exo.psm1') -Force -DisableNameChecking
$httpModule = Join-Path $root 'src\lib\Mgg.Http.psm1'
if (Test-Path $httpModule) { Import-Module $httpModule -Force -DisableNameChecking }

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
$global:ExoA = @{ Policies = @(); SPs = @(); Assignments = @(); Scopes = @(); Fail = @{}; Calls = [System.Collections.Generic.List[string]]::new() }
function global:Get-ApplicationAccessPolicy { param($Identity) $global:ExoA.Calls.Add('Get-ApplicationAccessPolicy'); if ($global:ExoA.Fail['pol']) { throw $global:ExoA.Fail['pol'] }; $global:ExoA.Policies }
function global:Get-ServicePrincipal { param($Identity) $global:ExoA.Calls.Add('Get-ServicePrincipal'); if ($global:ExoA.Fail['sp']) { throw $global:ExoA.Fail['sp'] }; $global:ExoA.SPs }
function global:Get-ManagementRoleAssignment { param($Identity) $global:ExoA.Calls.Add('Get-ManagementRoleAssignment'); if ($global:ExoA.Fail['ra']) { throw $global:ExoA.Fail['ra'] }; $global:ExoA.Assignments }
function global:Get-ManagementScope { param($Identity) $global:ExoA.Calls.Add('Get-ManagementScope'); if ($global:ExoA.Fail['sc']) { throw $global:ExoA.Fail['sc'] }; $global:ExoA.Scopes }
function Reset-Fake { $global:ExoA.Policies = @(); $global:ExoA.SPs = @(); $global:ExoA.Assignments = @(); $global:ExoA.Scopes = @(); $global:ExoA.Fail = @{}; $global:ExoA.Calls.Clear() }
function Load([string]$Name) { Read-MggCollectorFile -Path (Join-Path $root "collectors\$Name.ps1") }
function Run($c) { Invoke-MggCollectorItem -Collector $c -Item $null -Context @{ settings = @{} } }
function Guard($c) { try { Assert-MggExoReadOnly -Collector $c; '' } catch { $_.Exception.Message } }
$names = 'exo-application-access-policies', 'exo-service-principals', 'exo-app-role-assignments'
try {
foreach ($n in $names) {
    $c = Load $n
    Check "H1 $n header: sweep, exo, daily, view-only role named in permissions" ($c.Shape -eq 'sweep' -and $c.Connector -eq 'exo' -and $c.CadenceMinutes -eq 1440 -and $c.Permissions -match 'view-only Exchange role')
    $code = ($c.Code -split "`n" | Where-Object { $_ -notmatch '^\s*#' }) -join "`n"
    Check "H2 $n passes the read-only guard and has no write verb" ((Guard $c) -eq '' -and @([regex]::Matches($code, '(?<![\w-])(Set|New|Remove|Add|Enable|Disable|Clear|Update|Start|Stop|Restore|Move)-(?!Mgg)[A-Za-z]+')).Count -eq 0) (Guard $c)
    Check "H3 $n marks what is unverified" ($c.Code -match 'VERIFY ON TENANT')
}

# ---- access policies
$cp = Load 'exo-application-access-policies'
Reset-Fake
$r = Run $cp
Check 'AP1 no policies: Done, no rows' ($r.outcome -eq 'Done' -and $r.rows['Exo_ApplicationAccessPolicy'].Count -eq 0) "$($r.outcome) $($r.error)"
$global:ExoA.Policies = @([pscustomobject]@{ Identity = 'e5e5e5e5\e6e6e6e6:S-1-5-21-1;e3e3e3e3'; AppId = 'e3e3e3e3-0000-0000-0000-000000000001'; ScopeName = 'Sales Mailboxes'; ScopeIdentity = 'sales@contoso.com'; AccessRight = 'RestrictAccess'; Description = 'limit the app'; IsValid = $true; WhenCreated = [datetime]'2024-01-02T03:04:05Z' })
$r = Run $cp; $x = $r.rows['Exo_ApplicationAccessPolicy']
Check 'AP2 one policy as delivered: app id, scope group, access right, description' ($r.outcome -eq 'Done' -and $x.Count -eq 1 -and $x[0]['AppId'] -like 'e3e3e3e3*' -and $x[0]['ScopeName'] -eq 'Sales Mailboxes' -and $x[0]['AccessRight'] -eq 'RestrictAccess' -and $x[0]['Description'] -eq 'limit the app') "$($r.outcome) $($r.error)"
$global:ExoA.Policies += @([pscustomobject]@{ Identity = 'p2'; AppID = 'app-2'; ScopeName = 'Everyone but HR'; AccessRight = 'DenyAccess' }, [pscustomobject]@{ Identity = 'p3'; AppId = 'app-3'; AccessRight = 'RestrictAccess' })
$r = Run $cp; $x = $r.rows['Exo_ApplicationAccessPolicy']
Check 'AP3 several policies: DenyAccess lands as DenyAccess (nothing computed), the older AppID spelling is read, a missing property is empty' ($x.Count -eq 3 -and $x[1]['AccessRight'] -eq 'DenyAccess' -and $x[1]['AppId'] -eq 'app-2' -and (@($x | ForEach-Object { @($_.Keys).Count } | Select-Object -Unique).Count -eq 1))
$global:ExoA.Fail['pol'] = "The operation couldn't be performed. Access is denied."
$r = Run $cp
Check 'AP4 refused by Exchange: the feed errors, nothing is landed (not collected is not zero rows)' ($r.outcome -eq 'Error' -and $r.error -match 'Access is denied' -and $r.rows['Exo_ApplicationAccessPolicy'].Count -eq 0) "$($r.outcome) $($r.error)"

# ---- service principals
$cs = Load 'exo-service-principals'
Reset-Fake
$r = Run $cs
Check 'SP1 none: Done, no rows' ($r.outcome -eq 'Done' -and $r.rows['Exo_ServicePrincipal'].Count -eq 0)
$global:ExoA.SPs = @([pscustomobject]@{ Identity = 'example'; Name = 'example'; DisplayName = 'example'; AppId = 'e1e1e1e1-0000-0000-0000-0000000000a1'; ObjectId = 'e7e7e7e7-0000-0000-0000-0000000000b1'; Guid = 'g1' },
                    [pscustomobject]@{ Identity = 'two'; DisplayName = 'two'; AppId = 'e2e2e2e2-0000-0000-0000-0000000000a2'; ObjectId = 'e8e8e8e8-0000-0000-0000-0000000000b2' })
$r = Run $cs; $x = $r.rows['Exo_ServicePrincipal']
Check 'SP2 two references: BOTH ids landed (app id and the object id of the enterprise application), no computing' ($r.outcome -eq 'Done' -and $x.Count -eq 2 -and $x[0]['AppId'] -like 'e1e1e1e1*' -and $x[0]['ObjectId'] -like 'e7e7e7e7*' -and $x[1]['ObjectId'] -like 'e8e8e8e8*')
$global:ExoA.SPs = @([pscustomobject]@{ Identity = 'noid'; DisplayName = 'x'; AppId = 'a' })
$r = Run $cs
Check 'SP3 a reference without ObjectId: the feed fails, the row is not landed' ($r.outcome -eq 'Error' -and $r.error -match 'ObjectId' -and $r.rows['Exo_ServicePrincipal'].Count -eq 0) "$($r.outcome) $($r.error)"
Reset-Fake; $global:ExoA.Fail['sp'] = 'Access is denied.'
$r = Run $cs
Check 'SP4 refused: error, nothing landed' ($r.outcome -eq 'Error' -and $r.rows['Exo_ServicePrincipal'].Count -eq 0)

# ---- role assignments of service principals
$cr = Load 'exo-app-role-assignments'
Reset-Fake
$r = Run $cr
Check 'RA1 none: Done, no rows in either table' ($r.outcome -eq 'Done' -and $r.rows['Exo_AppRoleAssignment'].Count -eq 0 -and $r.rows['Exo_ManagementScope'].Count -eq 0) "$($r.outcome) $($r.error)"
$global:ExoA.Assignments = @(
    [pscustomobject]@{ Identity = 'Application Calendars.Read-1'; Name = 'Application Calendars.Read-1'; Role = 'Application Calendars.Read'; RoleAssignee = 'e7e7e7e7-0000-0000-0000-0000000000b1'; RoleAssigneeName = 'e7e7e7e7-0000-0000-0000-0000000000b1'; RoleAssigneeType = 'ServicePrincipal'; AssignmentMethod = 'Direct'; CustomResourceScope = 'Canadian users'; CustomRecipientWriteScope = 'Canadian users'; RecipientWriteScope = 'CustomRecipientScope'; Enabled = $true },
    [pscustomobject]@{ Identity = 'Application Mail.Read-2'; Name = 'Application Mail.Read-2'; Role = 'Application Mail.Read'; RoleAssignee = 'e8e8e8e8'; RoleAssigneeType = 'ServicePrincipal'; AssignmentMethod = 'Direct'; RecipientAdministrativeUnitScope = '4d819ce9-9257-44d7-af20-68a49e6697f4'; RecipientWriteScope = 'AdministrativeUnit' },
    [pscustomobject]@{ Identity = 'Application Exchange Full Access-3'; Role = 'Application Exchange Full Access'; RoleAssignee = 'tenant-wide-app'; RoleAssigneeType = 'ServicePrincipal'; AssignmentMethod = 'Direct' },
    [pscustomobject]@{ Identity = 'Mail Recipients-Org Mgmt'; Role = 'Mail Recipients'; RoleAssignee = 'Organization Management'; RoleAssigneeType = 'RoleGroup'; AssignmentMethod = 'RoleGroup' },
    [pscustomobject]@{ Identity = 'user-assign'; Role = 'x'; RoleAssignee = 'someone'; RoleAssigneeType = 'User' })
$global:ExoA.Scopes = @([pscustomobject]@{ Name = 'Canadian users'; Identity = 'Canadian users'; ScopeRestrictionType = 'RecipientScope'; Exclusive = $false; RecipientRoot = ''; RecipientFilter = "CustomAttribute1 -eq '012332'" })
$global:ExoA.Calls.Clear(); $r = Run $cr; $a = $r.rows['Exo_AppRoleAssignment']; $s = $r.rows['Exo_ManagementScope']
Check 'RA2 only the assignments whose assignee is a service principal are landed (3 of 5)' ($r.outcome -eq 'Done' -and $a.Count -eq 3 -and @($a | Where-Object { $_['RoleAssigneeType'] -ne 'ServicePrincipal' }).Count -eq 0) "$($r.outcome) $($r.error) $($a.Count)"
Check 'RA3 the scope is landed as delivered: a custom resource scope name, an administrative unit, and an assignment WITH NO SCOPE keeps every scope column empty (tenant-wide: the view decides)' ($a[0]['CustomResourceScope'] -eq 'Canadian users' -and $a[1]['RecipientAdministrativeUnitScope'] -like '4d819ce9*' -and $a[2]['CustomResourceScope'] -eq '' -and $a[2]['RecipientAdministrativeUnitScope'] -eq '' -and $a[2]['Role'] -eq 'Application Exchange Full Access')
Check 'RA4 the management scope with its filter' ($s.Count -eq 1 -and $s[0]['Name'] -eq 'Canadian users' -and $s[0]['RecipientFilter'] -eq "CustomAttribute1 -eq '012332'" -and $s[0]['ScopeRestrictionType'] -eq 'RecipientScope' -and $s[0]['Exclusive'] -eq $false)
Check 'RA5 both lists are read through the module (one call each, no ResultSize assumed)' (($global:ExoA.Calls -join ',') -eq 'Get-ManagementRoleAssignment,Get-ManagementScope')
Reset-Fake; $global:ExoA.Fail['sc'] = 'Access is denied.'
$global:ExoA.Assignments = @([pscustomobject]@{ Identity = 'a'; RoleAssigneeType = 'ServicePrincipal'; Role = 'r' })
$r = Run $cr
Check 'RA6 the scope list refused: the whole feed errors, nothing is landed' ($r.outcome -eq 'Error' -and $r.rows['Exo_AppRoleAssignment'].Count -eq 0 -and $r.rows['Exo_ManagementScope'].Count -eq 0) "$($r.outcome) $($r.error)"
Reset-Fake; $global:ExoA.Fail['ra'] = 'Access is denied.'
$r = Run $cr
Check 'RA7 the assignment list refused: error, nothing landed' ($r.outcome -eq 'Error' -and $r.rows['Exo_AppRoleAssignment'].Count -eq 0)

# ---- rules written down for the later view
$tp = [IO.File]::ReadAllText((Join-Path $root 'collectors\exo-application-access-policies.ps1'))
Check 'N1 the policies feed carries the rule: policies constrain ONLY Entra-granted permissions; RestrictAccess = limited to, DenyAccess = everyone except; RBAC adds (union); no scope = tenant-wide; page cited' ($tp -match 'ONLY the permissions assigned in Microsoft Entra ID' -and $tp -match 'DenyAccess = EVERYONE EXCEPT' -and $tp -match 'New-ApplicationAccessPolicy' -and $tp -match 'UNION' -and $tp -match 'tenant-wide' -and $tp -match 'permissions-exo/application-rbac')
$tr = [IO.File]::ReadAllText((Join-Path $root 'collectors\exo-app-role-assignments.ps1'))
Check 'N2 the assignments feed carries the rule: no scope = tenant-wide; RBAC adds to a directory grant (union); only policies constrain Entra grants; restrict/deny meaning; page cited' ($tr -match 'TENANT-WIDE' -and $tr -match 'ADDS to it' -and $tr -match 'union' -and $tr -match 'Only Application Access Policies constrain' -and $tr -match 'RestrictAccess' -and $tr -match 'everyone except' -and $tr -match 'Role Based Access Control for Applications in Exchange Online')
} finally {
    Remove-Item function:global:Get-ApplicationAccessPolicy, function:global:Get-ServicePrincipal, function:global:Get-ManagementRoleAssignment, function:global:Get-ManagementScope -ErrorAction SilentlyContinue
    Remove-Variable ExoA -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
