<#mgg
name: graph-app-management-policies
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_AppMgmtPolicySetting, Entra_AppMgmtPolicyObject, Entra_AppMgmtPolicyAssignment
indexes: Entra_AppMgmtPolicySetting(PolicyId), Entra_AppMgmtPolicyAssignment(AppId), Entra_AppMgmtPolicyAssignment(ObjectId), Entra_AppMgmtPolicyAssignment(PolicyId)
permissions: Microsoft Graph Policy.Read.All and Application.Read.All (application)
purpose: Which custom application management policies (credential lifetime limits) exist and which applications and service principals they are assigned to; no shipped report reads it yet.
source: Microsoft Graph GET /policies/appManagementPolicies and, per policy, its appliesTo list
description: OPTIONAL. The custom application management policies (limits on secret and certificate lifetime, blocking of password credentials, enforcement dates) and the applications and service principals each one is assigned to, which are the objects the tenant default policy does not govern the same way. One row per setting, the raw policy as JSON text, one row per assignment. Separate from graph-app-governance-settings because listing the assignments needs Application.Read.All in addition to Policy.Read.All.
#>
param($Item, $Context)

# ----------------------------------------------------------------------------------------------------------------------------------
# Application management policies and their assignments (docs\collectors\graph-app-management-policies.md), v1.0, read on 2026-12-24:
#   GET /policies/appManagementPolicies                        Policy.Read.All (application); $select, $filter, $top
#   GET /policies/appManagementPolicies/{id}/appliesTo         Application.Read.All and Policy.Read.All (application): the applications and service principals the policy is assigned to
# One call for the list, one call (plus its pages) per policy: a tenant has a handful of custom policies.
# VERIFY ON TENANT: (1) the page size of appliesTo (no $top is sent); (2) that appliesTo answers with both object kinds as the example shows;
# (3) the restriction type names (passwordAddition, passwordLifetime, symmetricKeyAddition, symmetricKeyLifetime, customPasswordAddition, asymmetricKeyLifetime, trustedCertificateAuthority, ...).
$stamp = [datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture)

function Get-Scalar($v) {
    if ($null -eq $v) { return $null }
    if ($v -is [bool]) { return $(if ($v) { 'true' } else { 'false' }) }
    [string]$v
}
function Add-Setting($rows, [string]$Source, [string]$Name, $Value) {
    $rows.Add([ordered]@{ SourceObject = $Source; Setting = $Name; Value = (Get-Scalar $Value); CollectedUtc = $stamp })
}
function ConvertTo-SettingRows($rows, [string]$Source, [string]$Prefix, $Node) {
    if ($Node -is [System.Collections.IDictionary]) {
        foreach ($k in @($Node.Keys)) {
            $key = [string]$k
            if ($key.StartsWith('@')) { continue }
            $path = $(if ($Prefix) { "$Prefix.$key" } else { $key })
            ConvertTo-SettingRows $rows $Source $path $Node[$k]
        }
        return
    }
    if ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) {
        $items = @($Node); $i = 0
        $allScalar = (@($items | Where-Object { $_ -is [System.Collections.IDictionary] }).Count -eq 0)
        if ($allScalar) { Add-Setting $rows $Source $Prefix (($items | ForEach-Object { Get-Scalar $_ }) -join ';'); return }
        foreach ($e in $items) {
            if ($e -is [System.Collections.IDictionary] -and $e['restrictionType']) {
                # a restriction of an application management policy: one group of rows per restriction type
                foreach ($k in @($e.Keys)) { if ([string]$k -ne 'restrictionType') { Add-Setting $rows $Source "$Prefix.$($e['restrictionType']).$k" $e[$k] } }
                Add-Setting $rows $Source "$Prefix.$($e['restrictionType'])" 'present'
            }
            elseif ($e -is [System.Collections.IDictionary] -and $e.Contains('queryType')) {
                # a reviewer: kind and id only (the query text is not kept in the setting rows)
                $q = [string]$e['query']; $kind = 'other'; $id = ''
                if ($q -match '^/?(users|groups)/([0-9a-fA-F-]{36})') { $kind = $(if ($Matches[1] -eq 'users') { 'user' } else { 'group' }); $id = $Matches[2] }
                elseif ($q -match '^/?(directoryRoles|roleManagement)\b') { $kind = 'role' }
                Add-Setting $rows $Source "$Prefix[$i]" "${kind}:$id"
            }
            else { ConvertTo-SettingRows $rows $Source "$Prefix[$i]" $e }
            $i++
        }
        return
    }
    Add-Setting $rows $Source $Prefix $Node
}


function Stop-Denied($Ex, [string]$Uri) {
    for ($n = 0; $n -lt 8 -and $Ex -and $Ex.GetType().Name -ne 'MggHttpError' -and $Ex.InnerException; $n++) { $Ex = $Ex.InnerException }
    if ($Ex -and $Ex.GetType().Name -eq 'MggHttpError' -and [int]$Ex.Status -eq 403) {
        throw "graph-app-management-policies: access denied (HTTP 403) on ${Uri}: the application management policies need the Microsoft Graph application permissions Policy.Read.All and Application.Read.All (read-only, admin consent). Nothing was written; nothing is worked around."
    }
}
$policies = [System.Collections.Generic.List[object]]::new()
# no-select: a policy object is read whole (settings are nested objects and its restrictions are landed as the service returns them); the list is small (a handful of policies)
try { $null = Get-MggAll -Connector graph -Uri '/policies/appManagementPolicies' -OnPage { param($values) foreach ($p in $values) { if ($p -is [System.Collections.IDictionary] -and $p['id']) { $policies.Add($p) } } } }
catch { Stop-Denied $_.Exception '/policies/appManagementPolicies'; throw }

foreach ($p in $policies) {
    $id = [string]$p['id']
    if ($id -notmatch '^[0-9a-fA-F-]{36}$') { continue }                  # an id is a GUID: nothing else goes into an address
    $rows = [System.Collections.Generic.List[object]]::new()
    ConvertTo-SettingRows $rows 'appManagementPolicy' '' $p
    foreach ($row in $rows) { $row['PolicyId'] = $id; Write-MggRow -Table Entra_AppMgmtPolicySetting -Row $row }
    Write-MggRow -Table Entra_AppMgmtPolicyObject -Row ([ordered]@{ PolicyId = $id; Json = ($p | ConvertTo-Json -Depth 20 -Compress); CollectedUtc = $stamp })
    $enabled = Get-Scalar $p['isEnabled']
    $uri = "/policies/appManagementPolicies/$id/appliesTo?`$select=id,appId,displayName"
    try {
        $null = Get-MggAll -Connector graph -Uri $uri -OnPage {
            param($values)
            foreach ($o in $values) {
                if ($o -isnot [System.Collections.IDictionary] -or -not $o['id']) { continue }
                $type = ([string]$o['@odata.type']) -replace '^#microsoft\.graph\.', ''
                Write-MggRow -Table Entra_AppMgmtPolicyAssignment -Row ([ordered]@{ PolicyId = $id; PolicyDisplayName = [string]$p['displayName']; PolicyIsEnabled = $enabled
                    ObjectType = $type; ObjectId = [string]$o['id']; AppId = [string]$o['appId']; DisplayName = [string]$o['displayName']; CollectedUtc = $stamp })
            }
        }
    }
    catch { Stop-Denied $_.Exception $uri; throw }
}
