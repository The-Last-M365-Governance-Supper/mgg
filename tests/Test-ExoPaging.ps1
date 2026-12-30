<#
.SYNOPSIS  The Exchange part of the read path: lists that fail closed (a paging failure of the older session-style cmdlets), the independent count, the module version and its pin, and the kind of a date.
READS:  src\lib\Mgg.Exo.psm1, src\lib\Mgg.Collector.psm1, collectors\exo-distribution-groups.ps1, exo-mail-contacts.ps1, exo-dynamic-distribution-group-members.ps1. No Exchange, no network:
        the cmdlets are global fake functions. The fakes are ADVANCED functions that write the page-2 error through the normal error stream (Write-Error, not a throw), as the real module does.
WRITES: nothing outside memory and a temp folder (removed). Exit code = number of failed checks.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Exo.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red } }

# ------------------------------------------------------------ the fake tenant: $global:Tn.Total objects exist; the session-style cmdlet returns one page of 1000 and then fails like the broken release
$global:Tn = @{ Total = 0; Mode = 'error'; Independent = $null; MembersTotal = 0 }
# The fakes live in a dynamic module of their own, as the real cmdlets do: a function of a module does NOT inherit the $ErrorActionPreference of its caller, so a Write-Error in it stays non-terminating
# unless the caller says -ErrorAction Stop. (A fake defined as a plain global function would inherit the engine's 'Stop' and hide the fault.)
$null = New-Module -Name FakeExchange -ScriptBlock {
function New-Obj([int]$i) { [pscustomobject]@{ Identity = "g$i"; Guid = [guid]::NewGuid(); Name = "Group $i"; DisplayName = "Group $i"; PrimarySmtpAddress = "g$i@contoso.example"; RecipientTypeDetails = 'MailUniversalDistributionGroup'
                                                    EmailAddresses = @("SMTP:g$i@contoso.example"); ManagedBy = @(); WhenCreated = [datetime]::SpecifyKind([datetime]'2024-05-06T07:08:09', 'Utc'); WhenChanged = [datetime]::SpecifyKind([datetime]'2024-05-06T07:08:09', 'Utc') } }
function Get-DistributionGroup {
    [CmdletBinding()]
    param($ResultSize, [switch]$IncludeManagedByWithDisplayNames, [switch]$IncludeAcceptMessagesOnlyFromWithDisplayNames, [switch]$IncludeAcceptMessagesOnlyFromDLMembersWithDisplayNames,
          [switch]$IncludeAcceptMessagesOnlyFromSendersOrMembersWithDisplayNames, [switch]$IncludeBypassModerationFromSendersOrMembersWithDisplayNames, [switch]$IncludeGrantSendOnBehalfToWithDisplayNames, [switch]$IncludeModeratedByWithDisplayNames)
    $n = $global:Tn.Total
    $first = [math]::Min($n, 1000)
    for ($i = 1; $i -le $first; $i++) { New-Obj $i }
    if ($n -gt 1000 -and $global:Tn.Mode -eq 'error') { Write-Error 'Expired or Invalid pagination request. Default Expiry time is 00:30:00' }          # non-terminating, on the normal error stream
    if ($n -gt 1000 -and $global:Tn.Mode -eq 'stream') { Write-Error 'The stream has been closed, retry the request' }
    # Mode 'silent': exactly one page and no error at all
}
function Get-EXORecipient {
    [CmdletBinding()]
    param($RecipientTypeDetails, $ResultSize)
    $n = $(if ($null -ne $global:Tn.Independent) { $global:Tn.Independent } else { $global:Tn.Total })
    for ($i = 1; $i -le $n; $i++) { [pscustomobject]@{ Id = $i } }
}
function Get-DynamicDistributionGroupMember {
    [CmdletBinding()]
    param($Identity, $ResultSize)
    $n = $global:Tn.MembersTotal
    for ($i = 1; $i -le [math]::Min($n, 1000); $i++) { [pscustomobject]@{ Identity = "m$i"; ExternalDirectoryObjectId = "e$i"; PrimarySmtpAddress = "m$i@contoso.example"; DisplayName = "M $i"; RecipientType = 'UserMailbox'; RecipientTypeDetails = 'UserMailbox' } }
    if ($n -gt 1000) { Write-Error 'Expired or Invalid pagination request. Default Expiry time is 00:30:00' }
}

    function Get-Thing { [CmdletBinding()] param() 1; 2; Write-Error 'something else went wrong' }
    Export-ModuleMember -Function *
} | Import-Module -Global -DisableNameChecking

$dg = Read-MggCollectorFile -Path (Join-Path $root 'collectors\exo-distribution-groups.ps1') -Connectors 'exo'
$ddm = Read-MggCollectorFile -Path (Join-Path $root 'collectors\exo-dynamic-distribution-group-members.ps1') -Connectors 'exo'
# The runner is started with pwsh -File, which makes its top level the global scope: $ErrorActionPreference = 'Stop' there is the GLOBAL preference, and a Write-Error of the cmdlets is then
# turned into a terminating error by chance. That is not a thing to rely on (another host, a task, a module that sets its own preference): every call below runs with the global preference 'Continue',
# the case in which a written error is only written, and the collectors must still fail.
function With-Continue([scriptblock]$Sb) { $p = $global:ErrorActionPreference; $global:ErrorActionPreference = 'Continue'; try { & $Sb } finally { $global:ErrorActionPreference = $p } }
function Run-Dg([int]$Total, [string]$Mode = 'error', $Independent = $null, [hashtable]$Settings = @{}) {
    $global:Tn.Total = $Total; $global:Tn.Mode = $Mode; $global:Tn.Independent = $Independent
    $null = Get-MggExoCheck -Clear
    With-Continue { Invoke-MggCollectorItem -Collector $dg -Item $null -Context @{ settings = $Settings } }
}

# ------------------------------------------------------------ F: the fake reproduces the fault in the code as it was before
# The collector as it was (no -ErrorAction, results piped on): a first page of 1000 and an error that is only WRITTEN
$oldDir = Join-Path ([IO.Path]::GetTempPath()) ('mgg-exopaging-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Path $oldDir
try {
    [IO.File]::WriteAllText((Join-Path $oldDir 'exo-old-groups.ps1'), @'
<#mgg
name: exo-old-groups
shape: sweep
connector: exo
cadenceMinutes: 1440
tables: Exo_DistributionGroup
sourceTime: utc
#>
param($Item, $Context)
Get-DistributionGroup -ResultSize Unlimited -IncludeManagedByWithDisplayNames | ForEach-Object { $o = $_; Write-MggRow -Table Exo_DistributionGroup -Row ([ordered]@{ Identity = [string]$o.Identity; Name = [string]$o.Name }) }
'@)
    $old = Read-MggCollectorFile -Path (Join-Path $oldDir 'exo-old-groups.ps1') -Connectors 'exo'
    $global:Tn.Total = 2500; $global:Tn.Mode = 'error'
    $errs = $null
    $r = With-Continue { Invoke-MggCollectorItem -Collector $old -Item $null -Context @{ settings = @{} } 2>$null }
    Check 'F0 the collector as it was before, against the fake of 2500 groups: outcome Done with 1000 rows - the page-2 error is only written, the first page looks like the whole list (the fake reproduces the fault)' ($r.outcome -eq 'Done' -and $r.rows['Exo_DistributionGroup'].Count -eq 1000) "outcome=$($r.outcome) error=$($r.error) rows=$($r.rows['Exo_DistributionGroup'].Count)"

    # ------------------------------------------------------------ L: 999, 1000, 1001 and 2500 through the shipped collector
    $r = Run-Dg 999
    $c = @(Get-MggExoCheck)
    Check 'L1 999 groups: Done, 999 rows, the check says "not proven (fewer than one page)" (never ok)' ($r.outcome -eq 'Done' -and $r.rows['Exo_DistributionGroup'].Count -eq 999 -and $c.Count -eq 1 -and $c[0].Result -eq 'not proven (fewer than one page)' -and $c[0].Listed -eq 999 -and $c[0].Independent -eq 999) "$($r.outcome) $($r.error) $($c | ConvertTo-Json -Compress)"
    $r = Run-Dg 1000
    $c = @(Get-MggExoCheck)
    Check 'L2 1000 groups with an independent count of 1000: Done, 1000 rows, the check is ok (exactly one page, equals the independent count)' ($r.outcome -eq 'Done' -and $r.rows['Exo_DistributionGroup'].Count -eq 1000 -and $c[0].Result -like 'ok (exactly one page*') "$($r.outcome) $($r.error) $($c | ConvertTo-Json -Compress)"
    $r = Run-Dg 1001
    Check 'L3 1001 groups: the page-2 error (only written) fails the item with the named failure, and no row is kept' ($r.outcome -eq 'Error' -and $r.error -match 'Exchange paging failure; this module release may not page bulk lists' -and $r.rows['Exo_DistributionGroup'].Count -eq 0) "$($r.outcome) $($r.error) rows=$($r.rows['Exo_DistributionGroup'].Count)"
    $r = Run-Dg 2500
    Check 'L4 2500 groups: fails the same way, no row is kept' ($r.outcome -eq 'Error' -and $r.error -match 'Exchange paging failure' -and $r.rows['Exo_DistributionGroup'].Count -eq 0) "$($r.outcome) $($r.error)"
    $r = Run-Dg 2500 'stream'
    Check 'L5 the other known text ("the stream has been closed") is the same named failure' ($r.outcome -eq 'Error' -and $r.error -match 'Exchange paging failure; this module release may not page bulk lists') "$($r.outcome) $($r.error)"
    $r = Run-Dg 1001 'silent'
    Check 'L6 exactly one page, no error at all, and the tenant has 1001 (independent count): fails - the second page is missing' ($r.outcome -eq 'Error' -and $r.error -match 'exactly one page' -and $r.error -match '1001' -and $r.rows['Exo_DistributionGroup'].Count -eq 0) "$($r.outcome) $($r.error)"
    $r = Run-Dg 2500 'silent'
    Check 'L6 NC exactly one page and an independent count of 2500: fails (far fewer than the independent count)' ($r.outcome -eq 'Error' -and $r.error -match 'Exchange paging failure' -and $r.error -match 'independent count is 2500')
    $r = Run-Dg 1000 'silent' 1000
    Check 'L7 NC 1000 groups that really are 1000 (independent 1000): fine' ($r.outcome -eq 'Done' -and $r.rows['Exo_DistributionGroup'].Count -eq 1000)
    $r = Run-Dg 999 'error' 5000
    Check 'L8 999 groups while the independent count says 5000: fails (far fewer than the independent count)' ($r.outcome -eq 'Error' -and $r.error -match 'independent count is 5000') "$($r.outcome) $($r.error)"
    $r = Run-Dg 120 'error' 100
    Check 'L8 NC a list a little LARGER than the independent count is fine (objects were created between the two calls)' ($r.outcome -eq 'Done')
    $r = Run-Dg 999 'error' 1200
    Check 'L9 fewer than one page while the independent count is one page or more: fails' ($r.outcome -eq 'Error' -and $r.error -match 'under one page') "$($r.outcome) $($r.error)"
    $r = Run-Dg 2500 'error' $null @{ exoCountCheck = $false; exoAcceptExactPage = $true }
    Check 'L11 only the error stream tells (no independent count, and an exact first page is accepted by setting): the written page-2 error alone fails the item, with the error''s own text' ($r.outcome -eq 'Error' -and $r.error -match 'Exchange paging failure' -and $r.error -match 'Expired or Invalid pagination request' -and $r.rows['Exo_DistributionGroup'].Count -eq 0) "$($r.outcome) $($r.error)"
    $r = Run-Dg 999 'error' 5000 @{ exoCountCheck = $false }
    Check 'L10 the independent count can be switched off (exoCountCheck = false): the result is then "not proven"' ($r.outcome -eq 'Done' -and @(Get-MggExoCheck)[0].Result -eq 'not proven (fewer than one page)')

    # ------------------------------------------------------------ the pure decision, with the share of the shrink guard
    $t = Test-MggExoListResult -Listed 1000 -Independent $null
    Check 'P1 exactly one page and nothing to compare with: fails, and says how to accept it' (-not $t.Ok -and $t.Reason -match 'exoAcceptExactPage')
    Check 'P1 NC ... unless the setting accepts it, and then it is still "not proven"' ((Test-MggExoListResult -Listed 1000 -Independent $null -AcceptExactPage).Ok -and (Test-MggExoListResult -Listed 1000 -Independent $null -AcceptExactPage).Result -like 'not proven*')
    Check 'P2 the share is the shrink share: 49 of 100 fails, 50 of 100 passes (existence counts only)' (-not (Test-MggExoListResult -Listed 49 -Independent 100).Ok -and (Test-MggExoListResult -Listed 50 -Independent 100).Ok)

    # ------------------------------------------------------------ M: members of a dynamic group (no member count of its own)
    $global:Tn.MembersTotal = 999
    $r = With-Continue { Invoke-MggCollectorItem -Collector $ddm -Item @{ key = 'group-1'; attempt = 1 } -Context @{ settings = @{} } }
    Check 'M1 a dynamic group of 999 members: Done, 999 rows, MemberCount 999, "not proven (fewer than one page)"' ($r.outcome -eq 'Done' -and $r.rows['Exo_DynamicDistributionGroupMember'].Count -eq 999 -and @(Get-MggExoCheck)[-1].Result -eq 'not proven (fewer than one page)') "$($r.outcome) $($r.error)"
    $global:Tn.MembersTotal = 1000
    $r = With-Continue { Invoke-MggCollectorItem -Collector $ddm -Item @{ key = 'group-1'; attempt = 1 } -Context @{ settings = @{} } }
    Check 'M2 exactly 1000 members: cannot be proven (no member count to compare with): the item fails, no row kept' ($r.outcome -eq 'Error' -and $r.error -match 'exactly one page' -and $r.rows['Exo_DynamicDistributionGroupMember'].Count -eq 0) "$($r.outcome) $($r.error)"
    $r = Invoke-MggCollectorItem -Collector $ddm -Item @{ key = 'group-1'; attempt = 1 } -Context @{ settings = @{ exoAcceptExactPage = $true } }
    Check 'M2 NC the feed''s setting exoAcceptExactPage accepts a group of exactly 1000 members' ($r.outcome -eq 'Done' -and $r.rows['Exo_DynamicDistributionGroupMember'].Count -eq 1000)
    $global:Tn.MembersTotal = 2500
    $r = With-Continue { Invoke-MggCollectorItem -Collector $ddm -Item @{ key = 'group-1'; attempt = 1 } -Context @{ settings = @{ exoAcceptExactPage = $true } } }
    Check 'M4 only the error stream tells (an exact first page accepted by setting): the written page-2 error alone fails the item' ($r.outcome -eq 'Error' -and $r.error -match 'Expired or Invalid pagination request' -and $r.rows['Exo_DynamicDistributionGroupMember'].Count -eq 0) "$($r.outcome) $($r.error)"
    $r = With-Continue { Invoke-MggCollectorItem -Collector $ddm -Item @{ key = 'group-1'; attempt = 1 } -Context @{ settings = @{} } }
    Check 'M3 2500 members: the page-2 error fails the item (named failure), nothing kept' ($r.outcome -eq 'Error' -and $r.error -match 'Exchange paging failure' -and $r.rows['Exo_DynamicDistributionGroupMember'].Count -eq 0) "$($r.outcome) $($r.error)"

    # ------------------------------------------------------------ N: a read function refuses anything but Get-*
    $e = ''; try { $null = Get-MggExoList -Command 'Set-Mailbox' -OnItem { } } catch { $e = $_.Exception.Message }
    Check 'N1 Get-MggExoList reads Get-* commands only' ($e -match 'only Get-\*') $e

    $e = ''; try { $null = Get-MggExoList -Command 'Get-Thing' -OnItem { } } catch { $e = $_.Exception.Message }
    Check 'N2 any error of a read, also one that is only written, fails it (nothing swallowed); an error that is not a paging error keeps its own text' ($e -match 'something else went wrong' -and $e -notmatch 'paging failure') $e

    # ------------------------------------------------------------ D: the kind of a date
    function New-DateCollector([string]$Name, [bool]$Utc, [string]$Code) {
        [IO.File]::WriteAllText((Join-Path $oldDir "$Name.ps1"), "<#mgg`nname: $Name`nshape: sweep`nconnector: exo`ncadenceMinutes: 1440`ntables: Exo_D`n$(if ($Utc) { 'sourceTime: utc' })`n#>`nparam(`$Item, `$Context)`n$Code`n")
        Read-MggCollectorFile -Path (Join-Path $oldDir "$Name.ps1") -Connectors 'exo'
    }
    $dUtc = [datetime]::SpecifyKind([datetime]'2025-03-04T10:00:00', 'Utc')
    $dLoc = [datetime]::SpecifyKind([datetime]'2025-03-04T10:00:00', 'Local')
    $dUns = [datetime]::SpecifyKind([datetime]'2025-03-04T10:00:00', 'Unspecified')
    $code = 'Write-MggRow -Table Exo_D -Row @{ Kind = "utc"; At = [datetime]::SpecifyKind([datetime]"2025-03-04T10:00:00", "Utc") }
Write-MggRow -Table Exo_D -Row @{ Kind = "local"; At = [datetime]::SpecifyKind([datetime]"2025-03-04T10:00:00", "Local") }
Write-MggRow -Table Exo_D -Row @{ Kind = "unspec"; At = [datetime]::SpecifyKind([datetime]"2025-03-04T10:00:00", "Unspecified") }'
    $cd = New-DateCollector 'exo-dates-utc' $true $code
    $r = Invoke-MggCollectorItem -Collector $cd -Item $null -Context @{ settings = @{} }
    $rows = @{}; foreach ($x in $r.rows['Exo_D']) { $rows[$x['Kind']] = $x['At'] }
    Check 'D1 a date of kind Utc stays as it is' ($r.outcome -eq 'Done' -and $rows['utc'] -eq $dUtc -and $rows['utc'].Kind -eq 'Utc') "$($r.outcome) $($r.error)"
    Check 'D2 a date of kind Local is converted to UTC (the instant is kept)' ($rows['local'].Kind -eq 'Utc' -and $rows['local'] -eq $dLoc.ToUniversalTime())
    Check 'D3 a date of unspecified kind is UTC where the header says sourceTime: utc' ($rows['unspec'].Kind -eq 'Utc' -and $rows['unspec'].Hour -eq 10)
    $cn = New-DateCollector 'exo-dates-none' $false 'Write-MggRow -Table Exo_D -Row @{ Kind = "unspec"; At = [datetime]::SpecifyKind([datetime]"2025-03-04T10:00:00", "Unspecified") }'
    $r = Invoke-MggCollectorItem -Collector $cn -Item $null -Context @{ settings = @{} }
    Check 'D4 NC a date of unspecified kind WITHOUT the declaration is refused, and the message says what to declare' ($r.outcome -eq 'Error' -and $r.error -match 'sourceTime: utc' -and $r.error -match "column 'At'") "$($r.outcome) $($r.error)"
    $e = ''; try { $null = Read-MggCollectorFile -Path (Join-Path $oldDir 'exo-dates-utc.ps1') -Connectors 'exo'; [IO.File]::WriteAllText((Join-Path $oldDir 'graph-bad.ps1'), "<#mgg`nname: graph-bad`nshape: sweep`nconnector: graph`ncadenceMinutes: 5`ntables: T_A`nsourceTime: utc`nuri: /x?`$select=id`n#>`n"); $null = Read-MggCollectorFile -Path (Join-Path $oldDir 'graph-bad.ps1') } catch { $e = $_.Exception.Message }
    Check 'D5 sourceTime is for exo collectors only' ($e -match 'sourceTime is for exo collectors only') $e
    $shipped = @(Get-ChildItem (Join-Path $root 'collectors') -Filter 'exo-*.ps1')
    $withDates = @($shipped | Where-Object { ([IO.File]::ReadAllText($_.FullName)) -match 'WhenCreated|WhenChanged|LastLogonTime' })
    $declared = @($withDates | Where-Object { (Read-MggCollectorFile -Path $_.FullName).SourceTime -eq 'utc' })
    $marked = @($withDates | Where-Object { ([IO.File]::ReadAllText($_.FullName)) -match 'VERIFY ON TENANT: that the module returns these dates' })
    Check 'D6 every shipped exo collector that lands dates declares sourceTime: utc and marks it VERIFY ON TENANT' ($withDates.Count -ge 4 -and $declared.Count -eq $withDates.Count -and $marked.Count -eq $withDates.Count) "dates=$($withDates.Count) declared=$($declared.Count) marked=$($marked.Count)"
}
finally { Remove-Item -LiteralPath $oldDir -Recurse -Force -ErrorAction SilentlyContinue }

# ------------------------------------------------------------ V: the module version and its pin
$global:ExoV = @{ Connects = 0; ImportsAtConnect = @() }
function global:Connect-ExchangeOnline { param($AppId, $Organization, $CertificateThumbprint, $CertificateFilePath, [securestring]$CertificatePassword, [switch]$ShowBanner) $global:ExoV.Connects++; $global:ExoV.ImportsAtConnect = @($global:MggExoImportLog) }
function global:Disconnect-ExchangeOnline { param([bool]$Confirm = $true) }
$global:MggExoModule = 'present'
function Connect-With([hashtable]$Exo, $Loaded) {
    Disconnect-MggExo
    $global:MggExoImportLog = [System.Collections.Generic.List[string]]::new()
    $global:MggExoLoadedVersion = $Loaded
    $cfg = @{ auth = @{ clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = ('AB' * 20) }; tenantName = 'contoso'; exo = $Exo }
    $e = ''; try { Connect-MggExo -Config $cfg } catch { $e = $_.Exception.Message }
    $e
}
$e = Connect-With @{} '3.9.0'
$i = Get-MggExoInfo
Check 'V1 the loaded version is read back and recorded; the one the collectors were checked against (3.9.0) gives no warning' ($e -eq '' -and $i.Version -eq '3.9.0' -and $i.Warning -eq '' -and $i.Tested -contains '3.9.0') "$e $($i | ConvertTo-Json -Compress)"
$e = Connect-With @{} '3.10.0'
$i = Get-MggExoInfo
Check 'V2 another version is a WARNING that names both versions; the connect goes on' ($e -eq '' -and $i.Version -eq '3.10.0' -and $i.Warning -match '3\.10\.0' -and $i.Warning -match '3\.9\.0') "$e $($i | ConvertTo-Json -Compress)"
$e = Connect-With @{ testedVersions = @('3.9.0', '3.10.0') } '3.10.0'
Check 'V3 the tested versions are a setup value: with 3.10.0 in the list there is no warning' ($e -eq '' -and (Get-MggExoInfo).Warning -eq '')
$e = Connect-With @{ strictVersion = $true } '3.10.0'
Check 'V4 strictVersion = true turns the warning into a refusal' ($e -match 'strictVersion' -and $e -match '3\.10\.0') $e
$e = Connect-With @{ moduleVersion = '3.9.0' } '3.9.0'
Check 'V5 a pinned version is imported BEFORE the connect call (the connect call alone loads the highest installed one), then read back and equal: ok' ($e -eq '' -and $global:ExoV.ImportsAtConnect -contains '3.9.0' -and (Get-MggExoInfo).Pinned -eq '3.9.0') "$e imports=$($global:ExoV.ImportsAtConnect -join ',')"
$e = Connect-With @{ moduleVersion = '3.9.0' } '3.10.0'
Check 'V6 a pin that is not what is loaded after the connect is an ERROR naming both versions, not a warning' ($e -match 'pins ExchangeOnlineManagement 3\.9\.0' -and $e -match '3\.10\.0') $e
$e = Connect-With @{ moduleVersion = 'latest' } '3.9.0'
Check 'V7 a pin that is not a version number is refused before anything is imported' ($e -match 'not a version number' -and $global:MggExoImportLog.Count -eq 0) $e
Disconnect-MggExo
Remove-Variable -Name MggExoLoadedVersion, MggExoImportLog, MggExoModule -Scope Global -ErrorAction SilentlyContinue

Write-Host "Test-ExoPaging: $script:pass passed, $script:fail failed"
exit $script:fail
