# PagingFake.ps1 - dot-sourced by the collector tests (in their stand-in mode, -StandIns) that replace Invoke-MggApi and Get-MggAll with global stand-ins.
# The collectors read their lists through Invoke-MggPaged (src\lib\Mgg.Http.psm1). This file gives such a test a global Invoke-MggPaged and Get-MggAll that run the REAL paging code
# of the module (repeated next link, empty pages, deadline, first-page status, offset paging) and make every page call through the test's own global Invoke-MggApi.
# Only the transport is faked. The module is imported with a name prefix (Invoke-PagingMggPaged), so that its exports do not shadow the test's own stand-ins.
#   . (Join-Path $PSScriptRoot 'PagingFake.ps1')      after the test's own function global:Invoke-MggApi
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\lib\Mgg.Http.psm1') -Prefix Paging -Global -DisableNameChecking -Force
function global:Invoke-MggPaged {
    param([string]$Connector, [string]$Uri, [string]$SiteUrl, [scriptblock]$OnPage, $Result, [int[]]$AllowStatus, $Headers, [int]$MaxValues, [scriptblock]$Fetch, [int]$OffsetPaging)
    $fetchApi = {
        param($u, $h, $allow)
        $p = @{ Connector = $Connector; Uri = $u; SiteUrl = $SiteUrl }
        if ($h) { $p['Headers'] = $h }
        if ($allow) { $p['AllowStatus'] = $allow }
        Invoke-MggApi @p
    }.GetNewClosure()
    $a = @{ Connector = $Connector; Uri = $Uri; SiteUrl = $SiteUrl; Fetch = $fetchApi }
    if ($OnPage) { $a['OnPage'] = $OnPage }
    if ($null -ne $Result) { $a['Result'] = $Result }
    if ($AllowStatus) { $a['AllowStatus'] = $AllowStatus }
    if ($Headers) { $a['Headers'] = $Headers }
    if ($MaxValues -gt 0) { $a['MaxValues'] = $MaxValues }
    if ($OffsetPaging -gt 0) { $a['OffsetPaging'] = $OffsetPaging }
    Invoke-PagingMggPaged @a
}
function global:Get-MggAll {
    param([string]$Connector, [string]$Uri, [string]$SiteUrl, [scriptblock]$OnPage, $Result, [int[]]$AllowStatus, $Headers, [int]$MaxValues, [scriptblock]$Fetch, [int]$OffsetPaging)
    $a = @{} + $PSBoundParameters
    $a.Remove('Fetch')
    Invoke-MggPaged @a
}
