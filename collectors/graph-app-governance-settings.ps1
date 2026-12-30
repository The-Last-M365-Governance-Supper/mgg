<#mgg
name: graph-app-governance-settings
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_AppGovSetting, Entra_AppGovObject
indexes: Entra_AppGovSetting(SourceObject, Setting)
permissions: Microsoft Graph Policy.Read.All (application)
purpose: What the tenant allows around applications: who may register or consent, the consent workflow and the default credential lifetime limits; no shipped report reads it yet.
source: Microsoft Graph GET /policies/authorizationPolicy, /policies/adminConsentRequestPolicy and /policies/defaultAppManagementPolicy
description: OPTIONAL. The tenant settings that govern applications, from three single calls: the authorization policy (may users register applications, may users consent and under which permission grant policies), the admin consent request policy (is the workflow on, who reviews: kinds and ids only) and the default (tenant) application management policy (limits on secret and certificate lifetime, blocking of password credentials, enforcement dates). One row per setting in Entra_AppGovSetting and the raw object as JSON text in Entra_AppGovObject, so nothing Microsoft adds is lost.
#>
param($Item, $Context)

# ----------------------------------------------------------------------------------------------------------------------------------
# Tenant settings that govern applications (docs\collectors\graph-app-governance-settings.md). Three single calls, v1.0, all read with Policy.Read.All
# (Microsoft Learn, read on 2026-12-24):
#   GET /policies/authorizationPolicy            (defaultUserRolePermissions.allowedToCreateApps, permissionGrantPoliciesAssigned, allowUserConsentForRiskyApps, ...)
#   GET /policies/adminConsentRequestPolicy      (isEnabled, notifyReviewers, remindersEnabled, requestDurationInDays, version, reviewers[])
#   GET /policies/defaultAppManagementPolicy     (isEnabled, applicationRestrictions, servicePrincipalRestrictions: passwordCredentials[], keyCredentials[])
# The per-application policies and their assignments are another feed (graph-app-management-policies): they need Application.Read.All in addition.
# Every property of each object is landed as a setting row (dotted path, as Graph names it), whatever Microsoft adds later; the whole object is kept as JSON text too.
# VERIFY ON TENANT: (1) that the three calls answer for an application with only Policy.Read.All; (2) the answer of adminConsentRequestPolicy on a tenant where
# the workflow was never configured; (3) the names of the permission grant policies a tenant can have (Derived.UserConsentMode knows the two built-in ones).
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

$calls = @(
    @{ Source = 'authorizationPolicy';        Uri = '/policies/authorizationPolicy' }
    @{ Source = 'adminConsentRequestPolicy';  Uri = '/policies/adminConsentRequestPolicy' }
    @{ Source = 'defaultAppManagementPolicy'; Uri = '/policies/defaultAppManagementPolicy' })
foreach ($c in $calls) {
    try { $r = Invoke-MggApi -Connector graph -Uri $c.Uri -AllowStatus 404 }
    catch {
        $ex = $_.Exception
        for ($n = 0; $n -lt 8 -and $ex -and $ex.GetType().Name -ne 'MggHttpError' -and $ex.InnerException; $n++) { $ex = $ex.InnerException }
        if ($ex -and $ex.GetType().Name -eq 'MggHttpError' -and [int]$ex.Status -eq 403) {
            throw "graph-app-governance-settings: access denied (HTTP 403) on $($c.Uri): the tenant policies need the Microsoft Graph application permission Policy.Read.All (read-only, admin consent). Nothing was written; nothing is worked around."
        }
        throw
    }
    $rows = [System.Collections.Generic.List[object]]::new()
    if ($r.Status -eq 404 -or $r.Body -isnot [System.Collections.IDictionary]) {
        Add-Setting $rows $c.Source 'Present' 'false'
        $json = $null
    }
    else {
        ConvertTo-SettingRows $rows $c.Source '' $r.Body
        if ($c.Source -eq 'authorizationPolicy') {
            $granted = @($r.Body['defaultUserRolePermissions']['permissionGrantPoliciesAssigned'] | Where-Object { $_ })
            $mode = if ($granted.Count -eq 0) { 'None' } elseif (@($granted | Where-Object { $_ -like '*microsoft-user-default-legacy*' }).Count -gt 0) { 'AllAppsLegacy' } elseif (@($granted | Where-Object { $_ -like '*microsoft-user-default-low*' }).Count -gt 0 -and $granted.Count -eq 1) { 'LowImpact' } else { 'Custom' }
            Add-Setting $rows $c.Source 'Derived.UserConsentMode' $mode
        }
        $json = ($r.Body | ConvertTo-Json -Depth 20 -Compress)
        Add-Setting $rows $c.Source 'Present' 'true'
    }
    foreach ($row in $rows) { Write-MggRow -Table Entra_AppGovSetting -Row $row }
    Write-MggRow -Table Entra_AppGovObject -Row ([ordered]@{ SourceObject = $c.Source; ObjectId = $(if ($r.Body -is [System.Collections.IDictionary]) { [string]$r.Body['id'] } else { $null }); Json = $json; CollectedUtc = $stamp })
}
