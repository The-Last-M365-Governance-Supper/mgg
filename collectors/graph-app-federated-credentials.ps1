<#mgg
name: graph-app-federated-credentials
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_AppFederatedCredential
indexes: Entra_AppFederatedCredential(ApplicationId), Entra_AppFederatedCredential(AppId), Entra_AppFederatedCredential(Issuer)
permissions: Microsoft Graph Application.Read.All (application)
purpose: Whom the tenant trusts to sign in as an application without a secret (issuer and subject of each federated credential); no shipped report reads it yet.
source: Microsoft Graph GET /applications filtered to those with federated identity credentials, credentials expanded
description: OPTIONAL. The federated identity credentials of the applications: whom the tenant trusts to sign in as the application without a secret (issuer, subject, audiences, name, description). One row per credential, issuer and subject as given. Read with one paged list of the applications that have any, with the credentials expanded: about one request per 999 applications that have a credential, not one per application.
#>
param($Item, $Context)

# ----------------------------------------------------------------------------------------------------------------------------------
# Federated identity credentials of applications (docs\collectors\graph-app-federated-credentials.md). v1.0, read on 2026-12-24.
# Per application the documented call is GET /applications/{id}/federatedIdentityCredentials (Application.Read.All; $filter eq and $select only): one request per
# application, 5,000 for 5,000 applications. The property federatedIdentityCredentials of application supports $expand and $filter with /$count (Microsoft Graph PowerShell
# reference of New-MgApplication), so ONE list does it: GET /applications?$filter=federatedIdentityCredentials/$count ne 0&$count=true&$select=id,appId,displayName&$expand=federatedIdentityCredentials
# (advanced query: header ConsistencyLevel: eventual, documented for $count and this kind of $filter). Applications list: default page 100, maximum 999.
# Entra allows at most 20 federated credentials per application, so an expanded list cannot be longer than that.
# Setting useFilter = false drops the $filter (and the header need) and expands every application; setting perApplication = true falls back to the documented per-application call
# (one request per application: only for a tenant where the expand is refused).
# VERIFY ON TENANT: (1) that $expand=federatedIdentityCredentials works on the application list with this filter and does not cut the page size below pageSize (if it does, the number
# of requests grows to applications-with-credentials / the page size it allows); (2) that the expanded items carry id, name, issuer, subject, audiences, description (claimsMatchingExpression when set).
function Get-FeedSetting([string]$Name, $Default) {
    $v = $null; if ($Context -and $Context.settings) { $v = $Context.settings[$Name] }
    if ($null -eq $v -or "$v" -eq '') { return $Default }
    $v
}
$pageSize = [math]::Min(999, [math]::Max(1, [int](Get-FeedSetting 'pageSize' 999)))
$useFilter = ([string](Get-FeedSetting 'useFilter' 'true')) -notin 'false', '0', 'no'
$perApp = ([string](Get-FeedSetting 'perApplication' 'false')) -in 'true', '1', 'yes'
$headers = @{ ConsistencyLevel = 'eventual' }

function Stop-Denied($Ex, [string]$Uri) {
    for ($n = 0; $n -lt 8 -and $Ex -and $Ex.GetType().Name -ne 'MggHttpError' -and $Ex.InnerException; $n++) { $Ex = $Ex.InnerException }
    if ($Ex -and $Ex.GetType().Name -eq 'MggHttpError' -and [int]$Ex.Status -eq 403) {
        throw 'graph-app-federated-credentials: access denied (HTTP 403): the federated identity credentials need the Microsoft Graph application permission Application.Read.All (read-only, admin consent). Nothing was written; nothing is worked around.'
    }
}
function Write-Credential($App, $F) {
    if ($F -isnot [System.Collections.IDictionary]) { return }
    $aud = $F['audiences']; $cme = $F['claimsMatchingExpression']
    Write-MggRow -Table Entra_AppFederatedCredential -Row ([ordered]@{
        ApplicationId = [string]$App['id']; AppId = [string]$App['appId']; AppDisplayName = [string]$App['displayName']
        CredentialId = [string]$F['id']; Name = [string]$F['name']; Issuer = [string]$F['issuer']; Subject = [string]$F['subject']
        Audiences = $(if ($null -ne $aud) { ConvertTo-Json -InputObject @($aud) -Compress } else { $null }); Description = $F['description']
        ClaimsMatchingExpression = $(if ($null -ne $cme) { ConvertTo-Json -InputObject $cme -Depth 5 -Compress } else { $null }) })
}

$cnt = @{ apps = 0; creds = 0 }
try {
    if (-not $perApp) {
        $uri = '/applications?'
        if ($useFilter) { $uri += '$filter=federatedIdentityCredentials/$count ne 0&$count=true&' }
        $uri += '$select=id,appId,displayName&$expand=federatedIdentityCredentials&$top=' + $pageSize
        $null = Get-MggAll -Connector graph -Uri $uri -Headers $headers -OnPage {
            param($values)
            foreach ($a in $values) {
                if ($a -isnot [System.Collections.IDictionary] -or -not $a['id']) { continue }
                $list = @($a['federatedIdentityCredentials'] | Where-Object { $_ -is [System.Collections.IDictionary] })
                if ($list.Count -eq 0) { continue }
                $cnt.apps++; foreach ($f in $list) { Write-Credential $a $f; $cnt.creds++ }
            }
        }
    }
    else {
        # the documented call, one per application: the applications come from the list
        $null = Get-MggAll -Connector graph -Uri ('/applications?$select=id,appId,displayName&$top=' + $pageSize) -OnPage {
            param($values)
            foreach ($a in $values) {
                if ($a -isnot [System.Collections.IDictionary] -or [string]$a['id'] -notmatch '^[0-9a-fA-F-]{36}$') { continue }
                $one = Invoke-MggApi -Connector graph -Uri "/applications/$($a['id'])/federatedIdentityCredentials"
                $list = @($one.Body['value'] | Where-Object { $_ -is [System.Collections.IDictionary] })
                if ($list.Count -gt 0) { foreach ($f in $list) { Write-Credential $a $f } }
            }
        }
    }
}
catch { Stop-Denied $_.Exception 'applications'; throw }
