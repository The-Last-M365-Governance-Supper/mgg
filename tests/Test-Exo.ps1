# Test-Exo.ps1 - the exo connector (src\lib\Mgg.Exo.psm1), pipeline input of Write-MggRow, and the Exchange collectors.
# No Exchange, no tenant, no network: Connect-ExchangeOnline, Get-EXOMailbox, Get-EXOMailboxFolderStatistics,
# Get-EXOMailboxFolderPermission, Get-EXOMailboxStatistics, Get-EXOMailboxPermission, Get-EXORecipientPermission, Get-CalendarProcessing, Get-MailContact, Get-MailUser,
# Get-DistributionGroup, Get-DynamicDistributionGroup and Get-DynamicDistributionGroupMember
# are global fake functions defined before anything runs (a function wins over a module cmdlet),
# and ExchangeOnlineManagement is never imported. Test-MggExoAvailable is steered through $global:MggExoModule in both directions.
# Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Exo.psm1') -Force -DisableNameChecking
$httpModule = Join-Path $root 'src\lib\Mgg.Http.psm1'
if (Test-Path $httpModule) { Import-Module $httpModule -Force -DisableNameChecking }

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}

# ------------------------------------------------------------ fake Exchange
$global:ExoT = @{ Connects = [System.Collections.Generic.List[object]]::new(); Disconnects = 0; MailboxArgs = $null
                  Mailboxes = @(); Folders = @{}; Perms = @{}; StatError = @{}; PermCalls = [System.Collections.Generic.List[string]]::new()
                  Stats = @{}; StatsCalls = [System.Collections.Generic.List[object]]::new(); MbxPerms = @{}; RecipientPerms = @(); RecipientArgs = $null; Cal = @{}
                  Contacts = @(); MailUsers = @(); ContactArgs = $null; UserArgs = $null; DGs = @(); DGArgs = $null; DDGs = @(); DDGArgs = $null; DDGMembers = @{}; DDGMemberArgs = $null }
function global:Connect-ExchangeOnline {
    param($AppId, $Organization, $CertificateThumbprint, $CertificateFilePath, [securestring]$CertificatePassword, [switch]$ShowBanner)
    $global:ExoT.Connects.Add(@{ AppId = $AppId; Organization = $Organization; Thumbprint = $CertificateThumbprint; Pfx = $CertificateFilePath
                                 Password = $CertificatePassword; ShowBanner = [bool]$ShowBanner; ShowBannerBound = $PSBoundParameters.ContainsKey('ShowBanner') })
    'Connected to fake Exchange'
}
function global:Disconnect-ExchangeOnline { param([bool]$Confirm = $true) $global:ExoT.Disconnects++; if ($global:ExoT.DisconnectThrows) { throw 'already gone' } }
function global:Get-EXOMailbox { param($ResultSize, [string[]]$Properties) $global:ExoT.MailboxArgs = @{ ResultSize = $ResultSize; Properties = $Properties }; $global:ExoT.Mailboxes }
function global:Get-EXOMailboxFolderStatistics {
    param($Identity)
    if ($global:ExoT.StatError.ContainsKey($Identity)) { throw $global:ExoT.StatError[$Identity] }
    $global:ExoT.Folders[$Identity]
}
function global:Get-EXOMailboxFolderPermission {
    param($Identity)
    $global:ExoT.PermCalls.Add($Identity)
    $r = $global:ExoT.Perms[$Identity]
    if ($r -is [string]) { throw $r }
    $r
}

function global:Get-EXOMailboxStatistics {
    param($Identity, [switch]$Archive, [string[]]$Properties)
    $key = if ($Archive) { "$Identity|archive" } else { "$Identity|primary" }
    $global:ExoT.StatsCalls.Add(@{ Identity = $Identity; Archive = [bool]$Archive; Properties = $Properties })
    $r = $global:ExoT.Stats[$key]
    if ($r -is [string]) { throw $r }
    $r
}
function global:Get-EXOMailboxPermission {
    param($Identity, $ResultSize)
    $r = $global:ExoT.MbxPerms[$Identity]
    if ($r -is [string]) { throw $r }
    $r
}
function global:Get-EXORecipientPermission { param($Identity, $ResultSize) $global:ExoT.RecipientArgs = @{ Identity = $Identity; ResultSize = $ResultSize }; $global:ExoT.RecipientPerms }
function global:Get-CalendarProcessing {
    param($Identity)
    $r = $global:ExoT.Cal[$Identity]
    if ($r -is [string]) { throw $r }
    $r
}

# The independent count of the list checks (Get-MggExoList): the REST recipient cmdlet. By default it counts the same objects the session-style fake lists hold; a test sets
# $global:ExoT.Independent to an number to say what the tenant really has.
function global:Get-EXORecipient {
    param($RecipientTypeDetails, $ResultSize)
    $n = $global:ExoT.Independent
    if ($null -eq $n) {
        $types = @($RecipientTypeDetails)
        $n = 0
        if ($types -contains 'MailContact') { $n += @($global:ExoT.Contacts).Count }
        if ($types -contains 'MailUser') { $n += @($global:ExoT.MailUsers).Count }
        if ($types -contains 'MailUniversalDistributionGroup') { $n += @($global:ExoT.DGs).Count }
        if ($types -contains 'DynamicDistributionGroup') { $n += @($global:ExoT.DDGs).Count }
    }
    if ($n -gt 0) { 1..$n | ForEach-Object { [pscustomobject]@{ Id = $_ } } }
}
function global:Get-MailContact { param($ResultSize) $global:ExoT.ContactArgs = @{ ResultSize = $ResultSize }; $global:ExoT.Contacts }
function global:Get-MailUser { param($ResultSize) $global:ExoT.UserArgs = @{ ResultSize = $ResultSize }; $global:ExoT.MailUsers }
function global:Get-DistributionGroup {
    param($ResultSize, [switch]$IncludeManagedByWithDisplayNames, [switch]$IncludeAcceptMessagesOnlyFromWithDisplayNames, [switch]$IncludeAcceptMessagesOnlyFromDLMembersWithDisplayNames,
          [switch]$IncludeAcceptMessagesOnlyFromSendersOrMembersWithDisplayNames, [switch]$IncludeBypassModerationFromSendersOrMembersWithDisplayNames, [switch]$IncludeGrantSendOnBehalfToWithDisplayNames, [switch]$IncludeModeratedByWithDisplayNames)
    $global:ExoT.DGArgs = @{ ResultSize = $ResultSize; ManagedByNames = [bool]$IncludeManagedByWithDisplayNames; AcceptNames = [bool]$IncludeAcceptMessagesOnlyFromSendersOrMembersWithDisplayNames }; $global:ExoT.DGs
}
function global:Get-DynamicDistributionGroup {
    param($ResultSize, [switch]$IncludeManagedByWithDisplayNames, [switch]$IncludeAcceptMessagesOnlyFromWithDisplayNames, [switch]$IncludeAcceptMessagesOnlyFromDLMembersWithDisplayNames,
          [switch]$IncludeAcceptMessagesOnlyFromSendersOrMembersWithDisplayNames, [switch]$IncludeBypassModerationFromSendersOrMembersWithDisplayNames, [switch]$IncludeGrantSendOnBehalfToWithDisplayNames, [switch]$IncludeModeratedByWithDisplayNames)
    $global:ExoT.DDGArgs = @{ ResultSize = $ResultSize; ManagedByNames = [bool]$IncludeManagedByWithDisplayNames }; $global:ExoT.DDGs
}
function global:Get-DynamicDistributionGroupMember {
    param($Identity, $ResultSize, [switch]$IncludeSoftDeletedObjects)
    $global:ExoT.DDGMemberArgs = @{ Identity = $Identity; ResultSize = $ResultSize }
    $r = $global:ExoT.DDGMembers[$Identity]
    if ($r -is [string]) { throw $r }
    $r
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-exo-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Path $tmp
$secret = 'Pw-' + [guid]::NewGuid().ToString('N')
$env:MGG_TEST_PFX_PASSWORD = $secret

function New-Collector([string]$Name, [string]$Body, [string]$Tables = 'Demo_A', [string]$Connector = 'exo') {
    $path = Join-Path $tmp "$Name.ps1"
    $text = "<#mgg`r`nname: $Name`r`nshape: sweep`r`nconnector: $Connector`r`ncadenceMinutes: 1440`r`ntables: $Tables`r`n#>`r`nparam(`$Item, `$Context)`r`n$Body`r`n"
    [IO.File]::WriteAllText($path, $text, [Text.UTF8Encoding]::new($false))
    Read-MggCollectorFile -Path $path
}
function Get-GuardError($Collector) { try { Assert-MggExoReadOnly -Collector $Collector; '' } catch { $_.Exception.Message } }
function Guard([string]$Body, [string]$Name = 'guard-case') { Get-GuardError (New-Collector $Name $Body) }
function Reset-Fake { $t = $global:ExoT; $t.Connects.Clear(); $t.Disconnects = 0; $t.DisconnectThrows = $false; $t.PermCalls.Clear(); $t.MailboxArgs = $null
                      $t.Mailboxes = @(); $t.Folders = @{}; $t.Perms = @{}; $t.StatError = @{}
                      $t.Stats = @{}; $t.StatsCalls.Clear(); $t.MbxPerms = @{}; $t.RecipientPerms = @(); $t.RecipientArgs = $null; $t.Cal = @{}
                      $t.Contacts = @(); $t.MailUsers = @(); $t.ContactArgs = $null; $t.UserArgs = $null; $t.DGs = @(); $t.DGArgs = $null; $t.DDGs = @(); $t.DDGArgs = $null; $t.DDGMembers = @{}; $t.DDGMemberArgs = $null }

try {

# ------------------------------------------------------------ A: availability, both directions
$global:MggExoModule = 'missing'
Check 'A1 module missing: Test-MggExoAvailable is false' ((Test-MggExoAvailable) -eq $false)
$global:MggExoModule = 'present'
Check 'A1 module present: Test-MggExoAvailable is true' ((Test-MggExoAvailable) -eq $true)
Remove-Variable MggExoModule -Scope Global
Check 'A2 no override and a Connect-ExchangeOnline command: true' ((Test-MggExoAvailable) -eq $true)
Check 'A3 the module is not imported by loading Mgg.Exo or by these checks' ($null -eq (Get-Module ExchangeOnlineManagement))
$global:MggExoModule = 'missing'
$e = try { Connect-MggExo -Config @{ tenantName = 'contoso'; auth = @{ clientId = 'c'; thumbprint = 'AA' } }; '' } catch { $_.Exception.Message }
Check 'A4 connect with the module missing throws a clear error and calls nothing' ($e -match 'not installed' -and $global:ExoT.Connects.Count -eq 0) $e
Remove-Variable MggExoModule -Scope Global

# ------------------------------------------------------------ C: connect
$cfg = @{ tenantName = 'contoso'; auth = @{ tenantId = '00000000-0000-0000-0000-000000000000'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = 'AB CD EF' } }
Reset-Fake; Disconnect-MggExo
Connect-MggExo -Config $cfg
$k = $global:ExoT.Connects
Check 'C1 thumbprint form: AppId, default organization, thumbprint, banner off' ($k.Count -eq 1 -and $k[0].AppId -eq $cfg.auth.clientId -and $k[0].Organization -eq 'contoso.onmicrosoft.com' -and
    $k[0].Thumbprint -eq 'ABCDEF' -and $k[0].ShowBannerBound -and $k[0].ShowBanner -eq $false -and $null -eq $k[0].Pfx -and $null -eq $k[0].Password) "n=$($k.Count)"
Connect-MggExo -Config $cfg
Check 'C2 connecting again does nothing (once per process)' ($global:ExoT.Connects.Count -eq 1)
Disconnect-MggExo
Check 'C3 Disconnect-MggExo calls Disconnect-ExchangeOnline once' ($global:ExoT.Disconnects -eq 1)
Disconnect-MggExo
Check 'C3 disconnecting when not connected calls nothing' ($global:ExoT.Disconnects -eq 1)
Connect-MggExo -Config $cfg
Check 'C3 after a disconnect a connect connects again' ($global:ExoT.Connects.Count -eq 2)
$global:ExoT.DisconnectThrows = $true
$e = try { Disconnect-MggExo; '' } catch { $_.Exception.Message }
Check 'C4 an error of Disconnect-ExchangeOnline is swallowed' ($e -eq '') $e

Reset-Fake
$cfg2 = @{ tenantName = 'contoso'; exo = @{ organization = 'fabrikam.onmicrosoft.com' }; auth = @{ clientId = 'cid'; thumbprint = 'AA' } }
Connect-MggExo -Config $cfg2
Check 'C5 exo.organization overrides the default' ($global:ExoT.Connects.Count -eq 1 -and $global:ExoT.Connects[0].Organization -eq 'fabrikam.onmicrosoft.com')
Disconnect-MggExo

Reset-Fake
$pfxCfg = @{ tenantName = 'contoso'; auth = @{ clientId = 'cid'; pfxPath = 'C:\certs\app.pfx'; pfxPasswordEnv = 'MGG_TEST_PFX_PASSWORD' } }
$out = (Connect-MggExo -Config $pfxCfg *>&1 | Out-String)
$k = $global:ExoT.Connects
$plain = if ($k[0].Password) { [Net.NetworkCredential]::new('', $k[0].Password).Password } else { $null }
Check 'C6 pfx form: file path, password as SecureString from the env var, no thumbprint' ($k.Count -eq 1 -and $k[0].Pfx -eq 'C:\certs\app.pfx' -and $k[0].Password -is [securestring] -and $plain -eq $secret -and $null -eq $k[0].Thumbprint)
Check 'C6 the password is not in any output of the connect' (-not $out.Contains($secret))
Disconnect-MggExo
# R3: a relative pfxPath is resolved against the config file's folder (-ConfigDir); R4: the thumbprint is cleaned by the one shared function
$env:MGG_TEST_PFX_PASSWORD = $secret
$relCfg = @{ tenantName = 'contoso'; auth = @{ clientId = 'cid'; pfxPath = 'certs\app.pfx'; pfxPasswordEnv = 'MGG_TEST_PFX_PASSWORD' } }
$null = (Connect-MggExo -Config $relCfg -ConfigDir 'D:\mgg\config' *>&1 | Out-String)
Check 'C6 R3 a relative pfxPath becomes <config folder>\certs\app.pfx' ($global:ExoT.Connects[-1].Pfx -eq 'D:\mgg\config\certs\app.pfx') ($global:ExoT.Connects[-1].Pfx)
Disconnect-MggExo
$dirtyCfg = @{ tenantName = 'contoso'; auth = @{ clientId = 'cid'; thumbprint = (([string][char]0x200E) + 'ab cd' + ([string][char]0x202A) + 'ef' + [char]0x200B) } }
$null = (Connect-MggExo -Config $dirtyCfg *>&1 | Out-String)
Check 'C1 R4 invisible marks and spaces in the thumbprint are stripped, as in the console and Seal' ($global:ExoT.Connects[-1].Thumbprint -ceq 'ABCDEF') ($global:ExoT.Connects[-1].Thumbprint)
Disconnect-MggExo
$env:MGG_TEST_PFX_PASSWORD = ''
$e = try { Connect-MggExo -Config $pfxCfg; '' } catch { $_.Exception.Message }
Check 'C7 pfx with the env var empty: error names the variable, not a value' ($e -match 'MGG_TEST_PFX_PASSWORD' -and -not $e.Contains($secret)) $e
$env:MGG_TEST_PFX_PASSWORD = $secret
$e = try { Connect-MggExo -Config @{ tenantName = 'contoso'; auth = @{ clientId = 'cid' } }; '' } catch { $_.Exception.Message }
Check 'C8 no thumbprint and no pfxPath: error' ($e -match 'thumbprint or pfxPath') $e

# ------------------------------------------------------------ G: read-only guard
$all = @(Get-ChildItem (Join-Path $root 'collectors') -Filter 'exo-*.ps1')
$bad = @(); foreach ($f in $all) { $x = Read-MggCollectorFile -Path $f.FullName; $m = Get-GuardError $x; if ($m) { $bad += $m } }
Check 'G1 the shipped exo collectors (thirteen) pass the guard' ($all.Count -eq 13 -and $bad.Count -eq 0) ($bad -join ' | ')

$m = Guard "`$x = 1`r`nSet-Mailbox -Identity a -HiddenFromAddressListsEnabled `$true" 'guard-set'
Check 'G2 Set-Mailbox is refused; the message names file, line and command' ($m -match 'guard-set\.ps1:\d+:' -and $m -match "'Set-Mailbox'") $m
$line = [regex]::Match($m, 'guard-set\.ps1:(\d+):').Groups[1].Value
Check 'G2 the line is the line of the command in the file' ($line -eq '10') "line=$line"
Check 'G3 Remove-/New-/Add-/Enable- are refused' ((Guard 'Remove-MailboxPermission -Identity a') -match 'Remove-MailboxPermission' -and (Guard 'New-Mailbox -Name a') -match 'New-Mailbox' -and
    (Guard 'Add-MailboxFolderPermission -Identity a') -match 'Add-MailboxFolderPermission' -and (Guard 'Enable-Mailbox a') -match 'Enable-Mailbox')
$m = Guard '$c = "Get-Mailbox"; & $c -Identity a'
Check 'G4 & with a variable is refused' ($m -match 'literal name' -and $m -match '\$c') $m
Check 'G4 . with a variable is refused' ((Guard '$c = "Get-Mailbox"; . $c') -match 'literal name')
Check 'G4 & with a script block is refused' ((Guard '& { Get-Mailbox }') -match 'literal name')
Check 'G4 NC & with a literal Get-* name is allowed' ((Guard "& 'Get-Mailbox' -Identity a") -eq '')
Check 'G4 & with a literal Set-* name is refused' ((Guard "& 'Set-Mailbox' -Identity a") -match "'Set-Mailbox'")
Check 'G4 running a script file is refused' ((Guard '& "C:\x\y.ps1"') -match 'script file')
Check 'G5 Invoke-Expression is refused' ((Guard 'Invoke-Expression "Get-Mailbox"') -match 'Invoke-Expression')
Check 'G5 its alias iex is refused' ((Guard 'iex "1"') -match "'iex'")
Check 'G5 Invoke-Command is refused' ((Guard 'Invoke-Command { 1 }') -match 'Invoke-Command')
$m = Guard 'Get-Mailbox | select a | where { $_.a } | % { $_ } | ? { $_ } | sort a | foreach { $_ } | group a | measure | Select-Object a | Where-Object { $_ } | ForEach-Object { $_ } | Sort-Object a | Group-Object a | Measure-Object | ConvertTo-Json | ConvertFrom-Json | Out-Null; Write-Verbose "x"'
Check 'G6 allowed utility cmdlets and their aliases pass' ($m -eq '') $m
Check 'G6 an alias of a refused command is refused (sv, rm, ni)' ((Guard 'sv x 1') -match "'sv'" -and (Guard 'rm a') -match "'rm'" -and (Guard 'ni a') -match "'ni'")
Check 'G6 an alias that is not on the list is refused even if it is a harmless one (gci is allowed through its Get- name only)' ((Guard 'gci') -match "'gci'")
Check 'G7 *-Mgg* commands are allowed' ((Guard 'Write-MggRow -Table Demo_A -Row @{ a = 1 }; Stop-MggItem -Fail "x"') -eq '')
Check 'G8 a function of the file may be called, its body is checked too' ((Guard 'function Format-Thing($x) { $x }; Format-Thing 1') -eq '' -and
    (Guard 'function Format-Thing($x) { Set-Mailbox $x }; Format-Thing 1') -match "'Set-Mailbox'")
Check 'G9 several refused commands are all named' ((Guard "Set-Mailbox a`r`nRemove-Mailbox b") -match 'Set-Mailbox' -and (Guard "Set-Mailbox a`r`nRemove-Mailbox b") -match 'Remove-Mailbox')

# ------------------------------------------------------------ P: Write-MggRow with pipeline input
$gid = [guid]'11111111-2222-3333-4444-555555555555'
$obj = [pscustomobject]@{
    Id = $gid; Kind = [System.DayOfWeek]::Friday; Age = [timespan]::FromMinutes(90); When = [datetime]::new(2025, 1, 2, 3, 4, 5, [DateTimeKind]::Utc)
    N = 42; Flag = $true; Nothing = $null; Name = 'a'; Tags = @('x', 'y'); Ids = @($gid); Link = [uri]'https://contoso.example/a'
    Inner = [pscustomobject]@{ A = 1; G = $gid; Deep = [pscustomobject]@{ Z = 1 } }
    'my-prop' = 'dash'; '1st' = 'digit'; 'a b' = 'space'; 'a_b' = 'collide'; '!!!' = 'nothing left'
}
$c = New-Collector 'pipe-case' '$Item | Write-MggRow -Table Demo_A' 'Demo_A'
$r = Invoke-MggCollectorItem -Collector $c -Item $obj -Context @{}
$row = $r.rows['Demo_A'][0]
Check 'P1 a PSCustomObject from the pipeline becomes one row' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'].Count -eq 1 -and $row -is [System.Collections.IDictionary]) "$($r.outcome) $($r.error)"
Check 'P2 Guid, enum, TimeSpan and Uri become strings' ($row['Id'] -ceq '11111111-2222-3333-4444-555555555555' -and $row['Kind'] -ceq 'Friday' -and $row['Age'] -ceq '01:30:00' -and $row['Link'] -ceq 'https://contoso.example/a') "$($row['Id']) $($row['Kind']) $($row['Age'])"
Check 'P3 string, number, bool, datetime and null stay as they are' ($row['Name'] -ceq 'a' -and $row['N'] -eq 42 -and $row['N'] -is [int] -and $row['Flag'] -eq $true -and $row['When'] -is [datetime] -and $null -eq $row['Nothing'] -and $row.Contains('Nothing'))
Check 'P4 collections become arrays of normalised values' ($row['Tags'] -is [array] -and $row['Tags'].Count -eq 2 -and $row['Tags'][1] -ceq 'y' -and $row['Ids'][0] -ceq '11111111-2222-3333-4444-555555555555')
Check 'P5 a nested object becomes a hashtable, scalar-like values in it normalised' ($row['Inner'] -is [System.Collections.IDictionary] -and $row['Inner']['A'] -eq 1 -and $row['Inner']['G'] -ceq '11111111-2222-3333-4444-555555555555')
Check 'P5 an object nested deeper than one level becomes a string' ($row['Inner']['Deep'] -is [string] -and $row['Inner']['Deep'] -match 'Z')
$names = @($row.Keys)
Check 'P6 names that are not valid columns are sanitised: my-prop -> my_prop, 1st -> P_1st, a b -> a_b' ($names -contains 'my_prop' -and $names -contains 'P_1st' -and $names -contains 'a_b') ($names -join ',')
Check 'P6 a name that collides after sanitising gets a number (a_b, a_b_2); a name with nothing left is skipped' ($names -contains 'a_b_2' -and @($names | Where-Object { $_ -match '^_+$|^P__+$' }).Count -eq 0 -and @('collide', 'space') -ccontains $row['a_b']) ($names -join ',')
$bad = @($names | Where-Object { $_ -notmatch '^[A-Za-z][A-Za-z0-9_]{0,60}$' })
Check 'P6 every column name of the row is a valid column name' ($bad.Count -eq 0) ($bad -join ',')

$c = New-Collector 'pipe-many' '1..3 | ForEach-Object { [pscustomobject]@{ N = $_ } } | Write-MggRow -Table Demo_A; @{ H = 1 } | Write-MggRow -Table Demo_A' 'Demo_A'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'P7 several objects: one row each, in order; a hashtable through the pipeline is a row too' ($r.rows['Demo_A'].Count -eq 4 -and $r.rows['Demo_A'][2]['N'] -eq 3 -and $r.rows['Demo_A'][3]['H'] -eq 1) "$($r.outcome) $($r.error)"
$c = New-Collector 'pipe-arg' 'Write-MggRow -Table Demo_A -Row ([pscustomobject]@{ N = 7 })' 'Demo_A'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'P8 -Row with an object works as well' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'][0]['N'] -eq 7) "$($r.outcome) $($r.error)"
$c = New-Collector 'pipe-hash' 'Write-MggRow -Table Demo_A -Row @{ G = [guid]"11111111-2222-3333-4444-555555555555"; L = @(1, 2) }' 'Demo_A'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'P9 a hashtable row is NOT normalised (as before)' ($r.rows['Demo_A'][0]['G'] -is [guid] -and $r.rows['Demo_A'][0]['L'] -is [array])
foreach ($case in @(@('a string', '"text"'), @('a number', '5'), @('a list', '@(1, 2)'), @('a Guid', '([guid]::NewGuid())'))) {
    $c = New-Collector 'pipe-bad' "Write-MggRow -Table Demo_A -Row $($case[1])" 'Demo_A'
    $r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
    Check "P10 -Row $($case[0]) is an error" ($r.outcome -eq 'Error' -and $r.error -match 'must be a hashtable or one object') "$($r.outcome) $($r.error)"
}
$c = New-Collector 'pipe-undeclared' '[pscustomobject]@{ N = 1 } | Write-MggRow -Table Other_T' 'Demo_A'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'P11 an undeclared table is still an error' ($r.outcome -eq 'Error' -and $r.error -match "table 'Other_T' is not declared")

# ------------------------------------------------------------ X: exo-mailboxes
$mbx = $all | Where-Object { $_.BaseName -eq 'exo-mailboxes' }
$perm = $all | Where-Object { $_.BaseName -eq 'exo-mailbox-folder-permissions' }
$cm = Read-MggCollectorFile -Path $mbx.FullName
Check 'X1 header: sweep, connector exo, daily, table Exo_Mailbox' ($cm.Shape -eq 'sweep' -and $cm.Connector -eq 'exo' -and $cm.CadenceMinutes -eq 1440 -and $cm.Tables -contains 'Exo_Mailbox')
Reset-Fake
$global:ExoT.Mailboxes = @(
    [pscustomobject]@{ ExternalDirectoryObjectId = [guid]'aaaaaaaa-0000-0000-0000-000000000001'; UserPrincipalName = 'ann@contoso.example'; PrimarySmtpAddress = 'ann@contoso.example'; DisplayName = 'Ann'
                       RecipientTypeDetails = 'UserMailbox'; WhenCreated = [datetime]'2024-01-01'; LitigationHoldEnabled = $false; ForwardingSmtpAddress = $null; NotRequested = 'x' }
    [pscustomobject]@{ ExternalDirectoryObjectId = [guid]'aaaaaaaa-0000-0000-0000-000000000002'; UserPrincipalName = 'room1@contoso.example'; DisplayName = 'Room 1'; RecipientTypeDetails = 'RoomMailbox' })
$r = Invoke-MggCollectorItem -Collector $cm -Item $null -Context @{ settings = @{} }
$rows = $r.rows['Exo_Mailbox']
Check 'X2 one row per mailbox' ($r.outcome -eq 'Done' -and $rows.Count -eq 2) "$($r.outcome) $($r.error)"
Check 'X2 Get-EXOMailbox is asked for every mailbox and an explicit property list' ($global:ExoT.MailboxArgs.ResultSize -eq 'Unlimited' -and $global:ExoT.MailboxArgs.Properties -contains 'ExternalDirectoryObjectId' -and $global:ExoT.MailboxArgs.Properties -contains 'RecipientTypeDetails')
Check 'X2 values: Guid as text, UPN, type' ($rows[0]['ExternalDirectoryObjectId'] -ceq 'aaaaaaaa-0000-0000-0000-000000000001' -and $rows[0]['UserPrincipalName'] -eq 'ann@contoso.example' -and $rows[1]['RecipientTypeDetails'] -eq 'RoomMailbox')
Check 'X2 only the listed properties become columns' (-not $rows[0].Contains('NotRequested') -and $rows[0].Contains('WhenCreated') -and $rows[0]['WhenCreated'] -is [datetime])

# ------------------------------------------------------------ V: exo-mailbox-folder-permissions
$cp = Read-MggCollectorFile -Path $perm.FullName
Check 'V1 header: visit, connector exo, weekly, keys from Exo_Mailbox_Current' ($cp.Shape -eq 'visit' -and $cp.Connector -eq 'exo' -and $cp.CadenceMinutes -eq 10080 -and $cp.Keys -match 'from Exo_Mailbox_Current select UserPrincipalName' -and
    $cp.Tables -contains 'Exo_FolderPermission' -and $cp.Tables -contains 'Exo_FolderPermissionVisit')
function New-FakeUser([string]$Name, [string]$Type = 'Internal', [string]$Smtp = '') {
    [pscustomobject]@{ DisplayName = $Name; UserType = $Type; ADRecipient = [pscustomobject]@{ PrimarySmtpAddress = $Smtp } }
}
function New-FakePerm($User, [string[]]$Rights, $Flags = $null) { [pscustomobject]@{ User = $User; AccessRights = $Rights; SharingPermissionFlags = $Flags } }
$upn = 'ann@contoso.example'
Reset-Fake
$global:ExoT.Folders[$upn] = @(
    [pscustomobject]@{ FolderId = 'F-INBOX'; FolderPath = '/Inbox'; FolderType = 'Inbox' }
    [pscustomobject]@{ FolderId = 'F-CAL'; FolderPath = '/Calendar'; FolderType = 'Calendar' }
    [pscustomobject]@{ FolderId = 'F-USER'; FolderPath = '/Projects'; FolderType = 'User Created' })
$global:ExoT.Perms["${upn}:F-INBOX"] = @(New-FakePerm (New-FakeUser 'Default' 'Default') @('None'))
$global:ExoT.Perms["${upn}:F-CAL"]   = @((New-FakePerm (New-FakeUser 'Default' 'Default') @('AvailabilityOnly')), (New-FakePerm (New-FakeUser 'Bob' 'Internal' 'bob@contoso.example') @('Editor', 'Reviewer') 'SharingPermissionFlags'))
$global:ExoT.Perms["${upn}:F-USER"]  = @()
$r = Invoke-MggCollectorItem -Collector $cp -Item @{ key = $upn; attempt = 0 } -Context @{ settings = @{} }
$pr = $r.rows['Exo_FolderPermission']; $vr = $r.rows['Exo_FolderPermissionVisit']
Check 'V2 all folders: one row per folder and user' ($r.outcome -eq 'Done' -and $pr.Count -eq 3) "$($r.outcome) $($r.error) rows=$($pr.Count)"
Check 'V2 the permission call uses "<upn>:<folder id>" for every folder' (($global:ExoT.PermCalls -join '|') -eq "${upn}:F-INBOX|${upn}:F-CAL|${upn}:F-USER") ($global:ExoT.PermCalls -join '|')
$bob = @($pr | Where-Object { $_['User'] -eq 'Bob' })[0]
Check 'V2 row columns: mailbox, folder id, path, type, user, rights list, sharing flags' ($bob['Mailbox'] -eq $upn -and $bob['FolderId'] -eq 'F-CAL' -and $bob['FolderPath'] -eq '/Calendar' -and $bob['FolderType'] -eq 'Calendar' -and
    $bob['UserType'] -eq 'Internal' -and $bob['UserSmtpAddress'] -eq 'bob@contoso.example' -and (@($bob['AccessRights']) -join ',') -eq 'Editor,Reviewer' -and $bob['SharingPermissionFlags'] -eq 'SharingPermissionFlags')
Check 'V3 one visit row: Active, folder count 3, permission count 3' ($vr.Count -eq 1 -and $vr[0]['State'] -eq 'Active' -and $vr[0]['Mailbox'] -eq $upn -and $vr[0]['FolderCount'] -eq 3 -and $vr[0]['PermissionCount'] -eq 3 -and $vr[0]['FoldersSkipped'] -eq 0)

Reset-Fake
$global:ExoT.Folders[$upn] = @(
    [pscustomobject]@{ FolderId = 'F-INBOX'; FolderPath = '/Inbox'; FolderType = 'Inbox' }
    [pscustomobject]@{ FolderId = 'F-CAL'; FolderPath = '/Calendar'; FolderType = 'Calendar' }
    [pscustomobject]@{ FolderId = 'F-USER'; FolderPath = '/Projects'; FolderType = 'User Created' })
$global:ExoT.Perms["${upn}:F-INBOX"] = @(New-FakePerm (New-FakeUser 'Default' 'Default') @('None'))
$global:ExoT.Perms["${upn}:F-CAL"]   = @(New-FakePerm (New-FakeUser 'Default' 'Default') @('AvailabilityOnly'))
$r = Invoke-MggCollectorItem -Collector $cp -Item @{ key = $upn; attempt = 0 } -Context @{ settings = @{ folderTypes = @('calendar') } }
Check 'V4 folderTypes = Calendar (any case): only that folder is read' ($r.outcome -eq 'Done' -and $r.rows['Exo_FolderPermission'].Count -eq 1 -and $r.rows['Exo_FolderPermission'][0]['FolderType'] -eq 'Calendar' -and
    $global:ExoT.PermCalls.Count -eq 1 -and $r.rows['Exo_FolderPermissionVisit'][0]['FolderCount'] -eq 1) "$($r.outcome) $($r.error)"
$global:ExoT.PermCalls.Clear()
$r = Invoke-MggCollectorItem -Collector $cp -Item @{ key = $upn; attempt = 0 } -Context @{ settings = @{ folderTypes = @('Calendar', 'Inbox') } }
Check 'V4 folderTypes = Calendar, Inbox: two folders' ($r.rows['Exo_FolderPermissionVisit'][0]['FolderCount'] -eq 2 -and $global:ExoT.PermCalls.Count -eq 2)
$r = Invoke-MggCollectorItem -Collector $cp -Item @{ key = $upn; attempt = 0 } -Context @{ settings = @{ folderTypes = 'Calendar' } }
Check 'V4 folderTypes as one string works' ($r.rows['Exo_FolderPermissionVisit'][0]['FolderCount'] -eq 1)
$r = Invoke-MggCollectorItem -Collector $cp -Item @{ key = $upn; attempt = 0 } -Context @{ settings = @{ folderTypes = @() } }
Check 'V4 an empty folderTypes means all folders' ($r.rows['Exo_FolderPermissionVisit'][0]['FolderCount'] -eq 3)

Reset-Fake
$gone = 'gone@contoso.example'
$global:ExoT.StatError[$gone] = "The operation couldn't be performed because object '$gone' couldn't be found on 'DB1'."
$r = Invoke-MggCollectorItem -Collector $cp -Item @{ key = $gone; attempt = 0 } -Context @{ settings = @{} }
Check 'V5 a mailbox that no longer exists: Done with one NotFound visit row, no permission rows' ($r.outcome -eq 'Done' -and $r.rows['Exo_FolderPermission'].Count -eq 0 -and $r.rows['Exo_FolderPermissionVisit'].Count -eq 1 -and
    $r.rows['Exo_FolderPermissionVisit'][0]['State'] -eq 'NotFound' -and $r.rows['Exo_FolderPermissionVisit'][0]['FolderCount'] -eq 0) "$($r.outcome) $($r.error)"
$global:ExoT.StatError[$gone] = 'The remote server returned an error: (503) Server Unavailable.'
$r = Invoke-MggCollectorItem -Collector $cp -Item @{ key = $gone; attempt = 0 } -Context @{ settings = @{} }
Check 'V6 any other error is a failure of the item (outcome Error, no rows)' ($r.outcome -eq 'Error' -and $r.error -match 'Server Unavailable' -and $r.rows['Exo_FolderPermissionVisit'].Count -eq 0) "$($r.outcome)"

Reset-Fake
$global:ExoT.Folders[$upn] = @([pscustomobject]@{ FolderId = 'F-1'; FolderPath = '/A'; FolderType = 'Inbox' }, [pscustomobject]@{ FolderId = 'F-2'; FolderPath = '/B'; FolderType = 'User Created' })
$global:ExoT.Perms["${upn}:F-1"] = "The folder couldn't be found."
$global:ExoT.Perms["${upn}:F-2"] = @(New-FakePerm (New-FakeUser 'Default' 'Default') @('Reviewer'))
$r = Invoke-MggCollectorItem -Collector $cp -Item @{ key = $upn; attempt = 0 } -Context @{ settings = @{} }
Check 'V7 a folder that vanished is skipped and counted, the rest is read' ($r.outcome -eq 'Done' -and $r.rows['Exo_FolderPermission'].Count -eq 1 -and $r.rows['Exo_FolderPermissionVisit'][0]['FoldersSkipped'] -eq 1) "$($r.outcome) $($r.error)"
$global:ExoT.Perms["${upn}:F-1"] = 'Access is denied.'
$r = Invoke-MggCollectorItem -Collector $cp -Item @{ key = $upn; attempt = 0 } -Context @{ settings = @{} }
Check 'V7 another error on a folder fails the item' ($r.outcome -eq 'Error' -and $r.error -match 'Access is denied')

# ---- X3: the extended property list and the optional setting
Reset-Fake
$null = Invoke-MggCollectorItem -Collector $cm -Item $null -Context @{ settings = @{} }
$defaults = @($global:ExoT.MailboxArgs.Properties)
$wantNew = 'ExchangeGuid', 'Name', 'Alias', 'EmailAddresses', 'Office', 'GrantSendOnBehalfTo', 'ArchiveGuid', 'ArchiveName', 'ArchiveQuota', 'ArchiveWarningQuota', 'AutoExpandingArchiveEnabled',
            'IssueWarningQuota', 'ProhibitSendQuota', 'ProhibitSendReceiveQuota', 'RetentionPolicy', 'ResourceCapacity', 'ResourceCustom', 'IsShared', 'IsResource'
$missingNew = @($wantNew | Where-Object { $defaults -notcontains $_ })
Check 'X3 the default list has the 16 old properties first, in order, then the 19 new ones and the 15 custom attributes' ($defaults.Count -eq 50 -and $defaults[49] -eq 'CustomAttribute15' -and $defaults[0] -eq 'ExternalDirectoryObjectId' -and $defaults[15] -eq 'DeliverToMailboxAndForward' -and
    $defaults[16] -eq 'ExchangeGuid' -and $defaults[34] -eq 'IsResource' -and $missingNew.Count -eq 0) "n=$($defaults.Count) missing=$($missingNew -join ',')"
Reset-Fake
$global:ExoT.Mailboxes = @([pscustomobject]@{ DisplayName = 'Ann'; Alias = 'ann'; UserPrincipalName = 'ann@contoso.example' })
$r = Invoke-MggCollectorItem -Collector $cm -Item $null -Context @{ settings = @{ properties = @('DisplayName', 'CustomAttribute1') } }
$got = @($global:ExoT.MailboxArgs.Properties)
Check 'X4 setting properties replaces the list; the three forced names are added when missing' ($r.outcome -eq 'Done' -and $got.Count -eq 5 -and $got[0] -eq 'DisplayName' -and $got[1] -eq 'CustomAttribute1' -and
    $got -contains 'UserPrincipalName' -and $got -contains 'ExternalDirectoryObjectId' -and $got -contains 'RecipientTypeDetails' -and $got -notcontains 'Alias') ($got -join ',')
Check 'X4 only the listed (and forced) properties are columns' ($r.rows['Exo_Mailbox'][0].Contains('DisplayName') -and -not $r.rows['Exo_Mailbox'][0].Contains('Alias'))
$null = Invoke-MggCollectorItem -Collector $cm -Item $null -Context @{ settings = @{ properties = @('userprincipalname', 'ExternalDirectoryObjectId', 'recipienttypedetails', 'Name') } }
$got = @($global:ExoT.MailboxArgs.Properties)
Check 'X4 a forced name already in the list (any case) is not added twice' ($got.Count -eq 4) ($got -join ',')
$null = Invoke-MggCollectorItem -Collector $cm -Item $null -Context @{ settings = @{ properties = 'Name' } }
Check 'X4 a single string works' (@($global:ExoT.MailboxArgs.Properties).Count -eq 4 -and $global:ExoT.MailboxArgs.Properties -contains 'Name')
$null = Invoke-MggCollectorItem -Collector $cm -Item $null -Context @{ settings = @{ properties = @() } }
Check 'X4 an empty list means the default list' (@($global:ExoT.MailboxArgs.Properties).Count -eq 50)
$null = Invoke-MggCollectorItem -Collector $cm -Item $null -Context @{ settings = @{} }
Check 'X4 no setting means the default list' (@($global:ExoT.MailboxArgs.Properties).Count -eq 50)
Reset-Fake
$global:ExoT.Mailboxes = @([pscustomobject]@{ UserPrincipalName = 'shared@contoso.example'; EmailAddresses = @('SMTP:shared@contoso.example', 'smtp:s@contoso.example'); GrantSendOnBehalfTo = @('ann', 'bob'); IsShared = $true; IsResource = $false
                            ExchangeGuid = [guid]'bbbbbbbb-0000-0000-0000-000000000001'; ProhibitSendQuota = '49.5 GB (53,150,220,288 bytes)' })
$r = Invoke-MggCollectorItem -Collector $cm -Item $null -Context @{ settings = @{} }
$m = $r.rows['Exo_Mailbox'][0]
Check 'X5 lists stay lists (EmailAddresses, GrantSendOnBehalfTo), bool and guid and quota text are kept' ($m['EmailAddresses'] -is [array] -and $m['EmailAddresses'].Count -eq 2 -and $m['GrantSendOnBehalfTo'] -is [array] -and $m['GrantSendOnBehalfTo'][1] -eq 'bob' -and
    $m['IsShared'] -eq $true -and $m['ExchangeGuid'] -ceq 'bbbbbbbb-0000-0000-0000-000000000001' -and $m['ProhibitSendQuota'] -like '49.5 GB*') "$($m['EmailAddresses'])"

# ------------------------------------------------------------ M: exo-mailbox-statistics
$cs = Read-MggCollectorFile -Path (Join-Path $root 'collectors\exo-mailbox-statistics.ps1')
Check 'M1 header: visit, exo, weekly, maxAttempts 3, both tables, keys = every mailbox' ($cs.Shape -eq 'visit' -and $cs.Connector -eq 'exo' -and $cs.CadenceMinutes -eq 10080 -and $cs.MaxAttempts -eq 3 -and
    $cs.Tables -contains 'Exo_MailboxStatistics' -and $cs.Tables -contains 'Exo_MailboxStatisticsVisit' -and $cs.Keys -eq 'from Exo_Mailbox_Current select UserPrincipalName') $cs.Keys
function New-FakeStat([string]$Name, [string]$Size, [string]$Deleted, [int]$Items = 10, [bool]$IsArchive = $false) {
    [pscustomobject]@{ DisplayName = $Name; MailboxGuid = [guid]'cccccccc-0000-0000-0000-000000000001'; ItemCount = $Items; TotalItemSize = $Size; DeletedItemCount = 2; TotalDeletedItemSize = $Deleted
                       LastLogonTime = [datetime]::new(2025, 3, 4, 5, 6, 7, [DateTimeKind]::Utc); LastUserActionTime = $null; LastInteractionTime = [datetime]::new(2025, 3, 5, 0, 0, 0, [DateTimeKind]::Utc); IsArchiveMailbox = $IsArchive }
}
Reset-Fake
$global:ExoT.Stats["$upn|primary"] = New-FakeStat 'Ann' '1.5 GB (1,610,612,736 bytes)' '10 MB (10,485,760 bytes)'
$global:ExoT.Stats["$upn|archive"] = New-FakeStat 'Ann archive' '2 KB (2,048 bytes)' '0 B (0 bytes)' 3 $true
$r = Invoke-MggCollectorItem -Collector $cs -Item @{ key = $upn; attempt = 1 } -Context @{ settings = @{} }
$sr = $r.rows['Exo_MailboxStatistics']; $sv = $r.rows['Exo_MailboxStatisticsVisit']
Check 'M2 primary and archive: two rows, Mailbox and Archive (0, 1) are the first two columns' ($r.outcome -eq 'Done' -and $sr.Count -eq 2 -and $sr[0]['Mailbox'] -eq $upn -and $sr[0]['Archive'] -eq 0 -and $sr[1]['Archive'] -eq 1 -and
    @($sr[0].Keys)[0] -eq 'Mailbox' -and @($sr[0].Keys)[1] -eq 'Archive') "$($r.outcome) $($r.error)"
Check 'M2 both calls ask for the explicit property list; the second one has -Archive' ($global:ExoT.StatsCalls.Count -eq 2 -and -not $global:ExoT.StatsCalls[0].Archive -and $global:ExoT.StatsCalls[1].Archive -and
    $global:ExoT.StatsCalls[0].Properties -contains 'TotalItemSize' -and $global:ExoT.StatsCalls[0].Properties -contains 'LastInteractionTime')
Check 'M3 size text kept as returned, bytes parsed from "(1,234 bytes)"' ($sr[0]['TotalItemSize'] -ceq '1.5 GB (1,610,612,736 bytes)' -and $sr[0]['TotalItemSizeBytes'] -eq 1610612736 -and $sr[0]['TotalItemSizeBytes'] -is [long] -and
    $sr[0]['TotalDeletedItemSizeBytes'] -eq 10485760 -and $sr[1]['TotalItemSizeBytes'] -eq 2048 -and $sr[1]['TotalDeletedItemSizeBytes'] -eq 0) "$($sr[0]['TotalItemSizeBytes'])"
Check 'M3 other values: counts, guid as text, dates, archive flag' ($sr[0]['ItemCount'] -eq 10 -and $sr[0]['DeletedItemCount'] -eq 2 -and $sr[0]['MailboxGuid'] -ceq 'cccccccc-0000-0000-0000-000000000001' -and $sr[0]['LastLogonTime'] -is [datetime] -and
    $null -eq $sr[0]['LastUserActionTime'] -and $sr[1]['IsArchiveMailbox'] -eq $true)
Check 'M4 visit row: Active, HasArchive 1' ($sv.Count -eq 1 -and $sv[0]['Mailbox'] -eq $upn -and $sv[0]['State'] -eq 'Active' -and $sv[0]['HasArchive'] -eq 1)

# bytes cannot be parsed
$global:ExoT.Stats["$upn|primary"] = New-FakeStat 'Ann' 'Unlimited' $null
$r = Invoke-MggCollectorItem -Collector $cs -Item @{ key = $upn; attempt = 1 } -Context @{ settings = @{ archive = $false } }
$sr = $r.rows['Exo_MailboxStatistics']
Check 'M5 a size without a bytes part: text kept, bytes is null, no failure' ($r.outcome -eq 'Done' -and $sr[0]['TotalItemSize'] -eq 'Unlimited' -and $null -eq $sr[0]['TotalItemSizeBytes'] -and $null -eq $sr[0]['TotalDeletedItemSizeBytes'])

# archive setting
Reset-Fake
$global:ExoT.Stats["$upn|primary"] = New-FakeStat 'Ann' '1 KB (1,024 bytes)' '0 B (0 bytes)'
$global:ExoT.Stats["$upn|archive"] = New-FakeStat 'Ann archive' '1 KB (1,024 bytes)' '0 B (0 bytes)' 1 $true
$r = Invoke-MggCollectorItem -Collector $cs -Item @{ key = $upn; attempt = 1 } -Context @{ settings = @{ archive = $false } }
Check 'M6 archive = false: one call, one row, HasArchive 0' ($r.rows['Exo_MailboxStatistics'].Count -eq 1 -and $global:ExoT.StatsCalls.Count -eq 1 -and $r.rows['Exo_MailboxStatisticsVisit'][0]['HasArchive'] -eq 0)
$global:ExoT.StatsCalls.Clear()
$r = Invoke-MggCollectorItem -Collector $cs -Item @{ key = $upn; attempt = 1 } -Context @{ settings = @{ archive = $true } }
Check 'M6 archive = true behaves like no setting' ($r.rows['Exo_MailboxStatistics'].Count -eq 2 -and $global:ExoT.StatsCalls.Count -eq 2)

# no archive: the cmdlet returns nothing, or throws a not-found / no-archive text
Reset-Fake
$global:ExoT.Stats["$upn|primary"] = New-FakeStat 'Ann' '1 KB (1,024 bytes)' '0 B (0 bytes)'
$r = Invoke-MggCollectorItem -Collector $cs -Item @{ key = $upn; attempt = 1 } -Context @{ settings = @{} }
Check 'M7 no archive, cmdlet returns nothing: Done, one row, HasArchive 0' ($r.outcome -eq 'Done' -and $r.rows['Exo_MailboxStatistics'].Count -eq 1 -and $r.rows['Exo_MailboxStatisticsVisit'][0]['State'] -eq 'Active' -and $r.rows['Exo_MailboxStatisticsVisit'][0]['HasArchive'] -eq 0) "$($r.outcome) $($r.error)"
foreach ($text in @("The operation couldn't be performed because object '$upn' couldn't be found on 'DB1'.", "The user $upn doesn't have an archive mailbox.", "Archive is not enabled for this mailbox.")) {
    $global:ExoT.Stats["$upn|archive"] = $text
    $r = Invoke-MggCollectorItem -Collector $cs -Item @{ key = $upn; attempt = 1 } -Context @{ settings = @{} }
    Check "M7 no archive, cmdlet throws ($($text.Substring(0, [Math]::Min(30, $text.Length)))...): not a failure" ($r.outcome -eq 'Done' -and $r.rows['Exo_MailboxStatistics'].Count -eq 1 -and $r.rows['Exo_MailboxStatisticsVisit'][0]['HasArchive'] -eq 0) "$($r.outcome) $($r.error)"
}
$global:ExoT.Stats["$upn|archive"] = 'The remote server returned an error: (503) Server Unavailable.'
$r = Invoke-MggCollectorItem -Collector $cs -Item @{ key = $upn; attempt = 1 } -Context @{ settings = @{} }
Check 'M7 any other error on the archive call fails the item and keeps no rows' ($r.outcome -eq 'Error' -and $r.error -match 'Server Unavailable' -and $r.rows['Exo_MailboxStatistics'].Count -eq 0)

# mailbox gone
Reset-Fake
$global:ExoT.Stats["$gone|primary"] = "The operation couldn't be performed because object '$gone' couldn't be found on 'DB1'."
$r = Invoke-MggCollectorItem -Collector $cs -Item @{ key = $gone; attempt = 1 } -Context @{ settings = @{} }
Check 'M8 mailbox gone: one NotFound visit row, no statistics row, no archive call' ($r.outcome -eq 'Done' -and $r.rows['Exo_MailboxStatistics'].Count -eq 0 -and $r.rows['Exo_MailboxStatisticsVisit'].Count -eq 1 -and
    $r.rows['Exo_MailboxStatisticsVisit'][0]['State'] -eq 'NotFound' -and $r.rows['Exo_MailboxStatisticsVisit'][0]['Mailbox'] -eq $gone -and $global:ExoT.StatsCalls.Count -eq 1) "$($r.outcome) $($r.error)"
$global:ExoT.Stats["$gone|primary"] = 'The remote server returned an error: (503) Server Unavailable.'
$r = Invoke-MggCollectorItem -Collector $cs -Item @{ key = $gone; attempt = 1 } -Context @{ settings = @{} }
Check 'M8 any other error on the primary call fails the item' ($r.outcome -eq 'Error' -and $r.error -match 'Server Unavailable')

# ------------------------------------------------------------ R: exo-mailbox-permissions
$cr = Read-MggCollectorFile -Path (Join-Path $root 'collectors\exo-mailbox-permissions.ps1')
Check 'R1 header: visit, exo, weekly, both tables, keys = shared, room, equipment and scheduling mailboxes' ($cr.Shape -eq 'visit' -and $cr.Connector -eq 'exo' -and $cr.CadenceMinutes -eq 10080 -and $cr.MaxAttempts -eq 3 -and
    $cr.Tables -contains 'Exo_MailboxPermission' -and $cr.Tables -contains 'Exo_MailboxPermissionVisit' -and
    $cr.Keys -eq "from Exo_Mailbox_Current select UserPrincipalName where RecipientTypeDetails in ('SharedMailbox','RoomMailbox','EquipmentMailbox','SchedulingMailbox')") $cr.Keys
function New-FakeAce([string]$User, [string[]]$Rights, [bool]$Inherited = $false, [bool]$Deny = $false, [string]$Inh = 'All') {
    [pscustomobject]@{ Identity = 'ignored'; User = $User; AccessRights = $Rights; IsInherited = $Inherited; Deny = $Deny; InheritanceType = $Inh }
}
$sh = 'shared@contoso.example'
Reset-Fake
$global:ExoT.MbxPerms[$sh] = @((New-FakeAce 'NT AUTHORITY\SELF' @('FullAccess') $false), (New-FakeAce 'contoso\bob' @('FullAccess', 'ReadPermission') $false), (New-FakeAce 'contoso\Domain Admins' @('FullAccess') $true $true 'None'))
$r = Invoke-MggCollectorItem -Collector $cr -Item @{ key = $sh; attempt = 1 } -Context @{ settings = @{} }
$pr = $r.rows['Exo_MailboxPermission']; $pv = $r.rows['Exo_MailboxPermissionVisit']
Check 'R2 one row per entry, inherited and SELF included' ($r.outcome -eq 'Done' -and $pr.Count -eq 3 -and $pr[0]['User'] -eq 'NT AUTHORITY\SELF' -and $pr[2]['IsInherited'] -eq $true) "$($r.outcome) $($r.error)"
Check 'R2 columns: Mailbox, User, AccessRights (list), IsInherited, Deny, InheritanceType' ((@($pr[1].Keys) -join ',') -eq 'Mailbox,User,AccessRights,IsInherited,Deny,InheritanceType' -and $pr[1]['Mailbox'] -eq $sh -and $pr[1]['AccessRights'] -is [array] -and
    (@($pr[1]['AccessRights']) -join ',') -eq 'FullAccess,ReadPermission' -and $pr[1]['Deny'] -eq $false -and $pr[2]['Deny'] -eq $true -and $pr[2]['InheritanceType'] -eq 'None') (@($pr[1].Keys) -join ',')
Check 'R3 visit row: Active, PermissionCount 3' ($pv.Count -eq 1 -and $pv[0]['State'] -eq 'Active' -and $pv[0]['Mailbox'] -eq $sh -and $pv[0]['PermissionCount'] -eq 3)
Reset-Fake
$global:ExoT.MbxPerms[$sh] = @()
$r = Invoke-MggCollectorItem -Collector $cr -Item @{ key = $sh; attempt = 1 } -Context @{ settings = @{} }
Check 'R3 a mailbox with no entries: Active, count 0, no permission rows' ($r.outcome -eq 'Done' -and $r.rows['Exo_MailboxPermission'].Count -eq 0 -and $r.rows['Exo_MailboxPermissionVisit'][0]['PermissionCount'] -eq 0)
$global:ExoT.MbxPerms[$gone] = "The operation couldn't be performed because object '$gone' couldn't be found on 'DB1'."
$r = Invoke-MggCollectorItem -Collector $cr -Item @{ key = $gone; attempt = 1 } -Context @{ settings = @{} }
Check 'R4 mailbox gone: NotFound visit row, count 0' ($r.outcome -eq 'Done' -and $r.rows['Exo_MailboxPermission'].Count -eq 0 -and $r.rows['Exo_MailboxPermissionVisit'][0]['State'] -eq 'NotFound' -and $r.rows['Exo_MailboxPermissionVisit'][0]['PermissionCount'] -eq 0)
$global:ExoT.MbxPerms[$gone] = 'Access is denied.'
$r = Invoke-MggCollectorItem -Collector $cr -Item @{ key = $gone; attempt = 1 } -Context @{ settings = @{} }
Check 'R4 any other error fails the item' ($r.outcome -eq 'Error' -and $r.error -match 'Access is denied' -and $r.rows['Exo_MailboxPermissionVisit'].Count -eq 0)

# ------------------------------------------------------------ Q: exo-recipient-permissions
$cq = Read-MggCollectorFile -Path (Join-Path $root 'collectors\exo-recipient-permissions.ps1')
Check 'Q1 header: sweep, exo, daily, table Exo_RecipientPermission' ($cq.Shape -eq 'sweep' -and $cq.Connector -eq 'exo' -and $cq.CadenceMinutes -eq 1440 -and $cq.Tables.Count -eq 1 -and $cq.Tables -contains 'Exo_RecipientPermission')
Reset-Fake
$global:ExoT.RecipientPerms = @(
    [pscustomobject]@{ Identity = 'shared'; Trustee = 'contoso\bob'; AccessControlType = 'Allow'; AccessRights = @('SendAs'); IsInherited = $false; InheritanceType = 'None'; Extra = 'x' }
    [pscustomobject]@{ Identity = 'room1'; Trustee = 'NT AUTHORITY\SELF'; AccessControlType = 'Allow'; AccessRights = @('SendAs'); IsInherited = $true; InheritanceType = 'All' })
$r = Invoke-MggCollectorItem -Collector $cq -Item $null -Context @{ settings = @{} }
$qr = $r.rows['Exo_RecipientPermission']
Check 'Q2 one call for the tenant: no -Identity, -ResultSize Unlimited' ($null -eq $global:ExoT.RecipientArgs.Identity -and $global:ExoT.RecipientArgs.ResultSize -eq 'Unlimited')
Check 'Q2 one row per entry with exactly the six columns, rights as a list, no filtering' ($r.outcome -eq 'Done' -and $qr.Count -eq 2 -and (@($qr[0].Keys) -join ',') -eq 'Identity,Trustee,AccessControlType,AccessRights,IsInherited,InheritanceType' -and
    $qr[0]['AccessRights'] -is [array] -and $qr[0]['AccessRights'][0] -eq 'SendAs' -and $qr[1]['IsInherited'] -eq $true -and $qr[1]['Trustee'] -eq 'NT AUTHORITY\SELF') "$($r.outcome) $($r.error) $(@($qr[0].Keys) -join ',')"

# ------------------------------------------------------------ K: exo-calendar-processing
$ck = Read-MggCollectorFile -Path (Join-Path $root 'collectors\exo-calendar-processing.ps1')
Check 'K1 header: visit, exo, weekly, both tables, keys = room and equipment mailboxes' ($ck.Shape -eq 'visit' -and $ck.Connector -eq 'exo' -and $ck.CadenceMinutes -eq 10080 -and $ck.MaxAttempts -eq 3 -and
    $ck.Tables -contains 'Exo_CalendarProcessing' -and $ck.Tables -contains 'Exo_CalendarProcessingVisit' -and
    $ck.Keys -eq "from Exo_Mailbox_Current select UserPrincipalName where RecipientTypeDetails in ('RoomMailbox','EquipmentMailbox')") $ck.Keys
$room = 'room1@contoso.example'
Reset-Fake
$global:ExoT.Cal[$room] = [pscustomobject]@{
    AutomateProcessing = 'AutoAccept'; AllowConflicts = $false; BookingWindowInDays = 180; MaximumDurationInMinutes = 1440; EnforceSchedulingHorizon = $true; ScheduleOnlyDuringWorkHours = $false
    AllBookInPolicy = $false; AllRequestInPolicy = $true; AllRequestOutOfPolicy = $false
    BookInPolicy = @('contoso-a', 'contoso-b'); RequestInPolicy = @(); RequestOutOfPolicy = @('contoso-c'); ResourceDelegates = @('delegate1', 'delegate2')
    ForwardRequestsToDelegates = $true; DeleteSubject = $true; AddOrganizerToSubject = $true; RemovePrivateProperty = $true; DeleteComments = $true; DeleteNonCalendarItems = $true
    AllowRecurringMeetings = $true; ConflictPercentageAllowed = 0; MaximumConflictInstances = 0; ProcessExternalMeetingMessages = $false; AddAdditionalResponse = $true; AdditionalResponse = 'Welcome' }
$r = Invoke-MggCollectorItem -Collector $ck -Item @{ key = $room; attempt = 1 } -Context @{ settings = @{} }
$kr = $r.rows['Exo_CalendarProcessing']; $kv = $r.rows['Exo_CalendarProcessingVisit']
$cols = 'Mailbox', 'AutomateProcessing', 'AllowConflicts', 'BookingWindowInDays', 'MaximumDurationInMinutes', 'EnforceSchedulingHorizon', 'ScheduleOnlyDuringWorkHours', 'AllBookInPolicy', 'AllRequestInPolicy', 'AllRequestOutOfPolicy',
         'BookInPolicy', 'RequestInPolicy', 'RequestOutOfPolicy', 'ResourceDelegates', 'ForwardRequestsToDelegates', 'DeleteSubject', 'AddOrganizerToSubject', 'RemovePrivateProperty', 'DeleteComments', 'DeleteNonCalendarItems',
         'AllowRecurringMeetings', 'ConflictPercentageAllowed', 'MaximumConflictInstances', 'ProcessExternalMeetingMessages', 'AddAdditionalResponse', 'AdditionalResponse'
Check 'K2 one row with the 26 columns in the stated order' ($r.outcome -eq 'Done' -and $kr.Count -eq 1 -and (@($kr[0].Keys) -join ',') -eq ($cols -join ',')) "$($r.outcome) $($r.error) $(@($kr[0].Keys).Count)"
Check 'K2 values: text, number, bool' ($kr[0]['Mailbox'] -eq $room -and $kr[0]['AutomateProcessing'] -eq 'AutoAccept' -and $kr[0]['BookingWindowInDays'] -eq 180 -and $kr[0]['AllowConflicts'] -eq $false -and $kr[0]['AdditionalResponse'] -eq 'Welcome')
Check 'K3 the four lists are stored as lists, an empty one stays an empty list' ($kr[0]['BookInPolicy'] -is [array] -and $kr[0]['BookInPolicy'].Count -eq 2 -and $kr[0]['RequestInPolicy'] -is [array] -and $kr[0]['RequestInPolicy'].Count -eq 0 -and
    $kr[0]['RequestOutOfPolicy'][0] -eq 'contoso-c' -and $kr[0]['ResourceDelegates'] -is [array] -and $kr[0]['ResourceDelegates'][1] -eq 'delegate2')
Check 'K4 visit row: Mailbox and State Active' ($kv.Count -eq 1 -and $kv[0]['Mailbox'] -eq $room -and $kv[0]['State'] -eq 'Active')
$global:ExoT.Cal[$gone] = "The operation couldn't be performed because object '$gone' couldn't be found on 'DB1'."
$r = Invoke-MggCollectorItem -Collector $ck -Item @{ key = $gone; attempt = 1 } -Context @{ settings = @{} }
Check 'K5 mailbox gone: NotFound visit row, no calendar row' ($r.outcome -eq 'Done' -and $r.rows['Exo_CalendarProcessing'].Count -eq 0 -and $r.rows['Exo_CalendarProcessingVisit'][0]['State'] -eq 'NotFound')
$global:ExoT.Cal[$gone] = 'Access is denied.'
$r = Invoke-MggCollectorItem -Collector $ck -Item @{ key = $gone; attempt = 1 } -Context @{ settings = @{} }
Check 'K5 any other error fails the item' ($r.outcome -eq 'Error' -and $r.error -match 'Access is denied')

# ------------------------------------------------------------ MC: exo-mail-contacts
$cm = Read-MggCollectorFile -Path (Join-Path $root 'collectors\exo-mail-contacts.ps1')
Check 'MC1 header: sweep, exo, daily, table Exo_MailContact' ($cm.Shape -eq 'sweep' -and $cm.Connector -eq 'exo' -and $cm.CadenceMinutes -eq 1440 -and $cm.Tables.Count -eq 1 -and $cm.Tables -contains 'Exo_MailContact')
Reset-Fake
$global:ExoT.Contacts = @([pscustomobject]@{ Identity = 'ext-one'; ExchangeObjectId = 'eid-1'; ExternalDirectoryObjectId = 'dir-1'; Name = 'ext-one'; DisplayName = 'External One'; Alias = 'extone'; ExternalEmailAddress = 'SMTP:one@partner.example'
    PrimarySmtpAddress = 'one@contoso.example'; EmailAddresses = @('SMTP:one@contoso.example'); RecipientType = 'MailContact'; RecipientTypeDetails = 'MailContact'; HiddenFromAddressListsEnabled = $true
    WhenCreated = [datetime]'2024-01-02T03:04:05Z'; WhenChanged = [datetime]'2024-02-03T04:05:06Z' })
$global:ExoT.MailUsers = @([pscustomobject]@{ Identity = 'mu-two'; Name = 'mu-two'; DisplayName = 'Mail User Two'; Alias = 'mutwo'; ExternalEmailAddress = 'SMTP:two@partner.example'; PrimarySmtpAddress = 'two@contoso.example'
    EmailAddresses = @(); RecipientType = 'MailUser'; RecipientTypeDetails = 'MailUser'; HiddenFromAddressListsEnabled = $false; ExternalDirectoryObjectId = 'dir-2' })
$r = Invoke-MggCollectorItem -Collector $cm -Item $null -Context @{ settings = @{} }
$mr = $r.rows['Exo_MailContact']
Check 'MC2 both cmdlets are called with -ResultSize Unlimited' ($global:ExoT.ContactArgs.ResultSize -eq 'Unlimited' -and $global:ExoT.UserArgs.ResultSize -eq 'Unlimited')
Check 'MC3 one row per object, contacts then mail users, same columns' ($r.outcome -eq 'Done' -and $mr.Count -eq 2 -and (@($mr[0].Keys) -join ',') -eq (@($mr[1].Keys) -join ',') -and $mr[0]['RecipientTypeDetails'] -eq 'MailContact' -and $mr[1]['RecipientTypeDetails'] -eq 'MailUser') "$($r.outcome) $($r.error)"
Check 'MC4 values: external address as returned, hidden flag, ids, dates' ($mr[0]['ExternalEmailAddress'] -eq 'SMTP:one@partner.example' -and $mr[0]['PrimarySmtpAddress'] -eq 'one@contoso.example' -and $mr[0]['HiddenFromAddressListsEnabled'] -eq $true -and $mr[0]['ExternalDirectoryObjectId'] -eq 'dir-1' -and $mr[0]['Alias'] -eq 'extone' -and $mr[0]['WhenCreated'] -is [datetime] -and $mr[1]['HiddenFromAddressListsEnabled'] -eq $false)
Check 'MC5 EmailAddresses is a list, an empty one stays an empty list; a missing property is empty, not an error' ($mr[0]['EmailAddresses'] -is [array] -and $mr[0]['EmailAddresses'].Count -eq 1 -and $mr[1]['EmailAddresses'] -is [array] -and $mr[1]['EmailAddresses'].Count -eq 0 -and "$($mr[1]['WhenCreated'])" -eq '')
Reset-Fake
$r = Invoke-MggCollectorItem -Collector $cm -Item $null -Context @{ settings = @{} }
Check 'MC6 a tenant with none: Done, no rows' ($r.outcome -eq 'Done' -and $r.rows['Exo_MailContact'].Count -eq 0)

# ------------------------------------------------------------ DG: exo-distribution-groups
$cg = Read-MggCollectorFile -Path (Join-Path $root 'collectors\exo-distribution-groups.ps1')
Check 'DG1 header: sweep, exo, daily, table Exo_DistributionGroup' ($cg.Shape -eq 'sweep' -and $cg.Connector -eq 'exo' -and $cg.CadenceMinutes -eq 1440 -and $cg.Tables.Count -eq 1 -and $cg.Tables -contains 'Exo_DistributionGroup')
Reset-Fake
$global:ExoT.DGs = @(
    [pscustomobject]@{ Identity = 'sales-all'; Guid = 'g-1'; ExternalDirectoryObjectId = 'dir-g1'; Name = 'sales-all'; DisplayName = 'Sales All'; Alias = 'salesall'; PrimarySmtpAddress = 'sales@contoso.example'; EmailAddresses = @('SMTP:sales@contoso.example', 'smtp:s@contoso.example')
        RecipientTypeDetails = 'MailUniversalDistributionGroup'; GroupType = 'Universal'; ManagedBy = @('Owner One', 'Owner Gone'); ManagedByWithDisplayNames = @('Owner One <one@contoso.example>')
        HiddenFromAddressListsEnabled = $false; RequireSenderAuthenticationEnabled = $false; AcceptMessagesOnlyFrom = @(); AcceptMessagesOnlyFromSendersOrMembers = @('sender-guid-1'); AcceptMessagesOnlyFromSendersOrMembersWithDisplayNames = @('Sender One <s1@contoso.example>')
        RejectMessagesFrom = @('blocked-1'); RejectMessagesFromSendersOrMembers = @(); ModerationEnabled = $true; ModeratedBy = @('Mod One'); SendModerationNotifications = 'Internal'; MemberJoinRestriction = 'ApprovalRequired'; MemberDepartRestriction = 'Closed'
        WhenCreated = [datetime]'2023-05-06T07:08:09Z'; IsDirSynced = $true }
    [pscustomobject]@{ Identity = 'secgrp'; Guid = 'g-2'; Name = 'secgrp'; RecipientTypeDetails = 'MailUniversalSecurityGroup'; GroupType = 'Universal, SecurityEnabled'; ManagedBy = $null; RequireSenderAuthenticationEnabled = $true; IsDirSynced = $false })
$r = Invoke-MggCollectorItem -Collector $cg -Item $null -Context @{ settings = @{} }
$gr = $r.rows['Exo_DistributionGroup']
Check 'DG2 one call for the tenant: -ResultSize Unlimited and the display-name switches' ($global:ExoT.DGArgs.ResultSize -eq 'Unlimited' -and $global:ExoT.DGArgs.ManagedByNames -and $global:ExoT.DGArgs.AcceptNames)
Check 'DG3 one row per group, both groups, the same columns' ($r.outcome -eq 'Done' -and $gr.Count -eq 2 -and (@($gr[0].Keys) -join ',') -eq (@($gr[1].Keys) -join ',')) "$($r.outcome) $($r.error)"
$need = 'Identity', 'PrimarySmtpAddress', 'Alias', 'DisplayName', 'RecipientTypeDetails', 'GroupType', 'ManagedBy', 'HiddenFromAddressListsEnabled', 'RequireSenderAuthenticationEnabled', 'AcceptMessagesOnlyFrom', 'AcceptMessagesOnlyFromDLMembers', 'AcceptMessagesOnlyFromSendersOrMembers',
         'RejectMessagesFrom', 'RejectMessagesFromDLMembers', 'RejectMessagesFromSendersOrMembers', 'ModerationEnabled', 'ModeratedBy', 'BypassModerationFromSendersOrMembers', 'MemberJoinRestriction', 'MemberDepartRestriction', 'WhenCreated', 'IsDirSynced', 'ExternalDirectoryObjectId'
Check 'DG4 every requested column is there' (@($need | Where-Object { $gr[0].Contains($_) -eq $false }).Count -eq 0) (@($need | Where-Object { $gr[0].Contains($_) -eq $false }) -join ',')
Check 'DG5 scalar values: text, bools, flags text, date' ($gr[0]['PrimarySmtpAddress'] -eq 'sales@contoso.example' -and $gr[0]['RequireSenderAuthenticationEnabled'] -eq $false -and $gr[1]['RequireSenderAuthenticationEnabled'] -eq $true -and $gr[0]['IsDirSynced'] -eq $true -and $gr[1]['GroupType'] -eq 'Universal, SecurityEnabled' -and $gr[0]['MemberJoinRestriction'] -eq 'ApprovalRequired' -and $gr[0]['ModerationEnabled'] -eq $true -and $gr[0]['WhenCreated'] -is [datetime])
Check 'DG6 ManagedBy and the sender lists are raw lists; $null or empty become an empty list; the resolved forms are kept beside them' ($gr[0]['ManagedBy'] -is [array] -and $gr[0]['ManagedBy'].Count -eq 2 -and $gr[0]['ManagedBy'][1] -eq 'Owner Gone' -and $gr[1]['ManagedBy'] -is [array] -and $gr[1]['ManagedBy'].Count -eq 0 -and
    $gr[0]['AcceptMessagesOnlyFromSendersOrMembers'][0] -eq 'sender-guid-1' -and $gr[0]['AcceptMessagesOnlyFromSendersOrMembersWithDisplayNames'][0] -match 's1@' -and $gr[0]['RejectMessagesFrom'][0] -eq 'blocked-1' -and $gr[0]['RejectMessagesFromSendersOrMembers'].Count -eq 0 -and $gr[0]['ManagedByWithDisplayNames'].Count -eq 1 -and $gr[0]['EmailAddresses'].Count -eq 2)

# ------------------------------------------------------------ DD: exo-dynamic-distribution-groups
$cd = Read-MggCollectorFile -Path (Join-Path $root 'collectors\exo-dynamic-distribution-groups.ps1')
Check 'DD1 header: sweep, exo, daily, table Exo_DynamicDistributionGroup' ($cd.Shape -eq 'sweep' -and $cd.Connector -eq 'exo' -and $cd.CadenceMinutes -eq 1440 -and $cd.Tables.Count -eq 1 -and $cd.Tables -contains 'Exo_DynamicDistributionGroup')
Reset-Fake
$global:ExoT.DDGs = @([pscustomobject]@{ Identity = 'all-staff'; Guid = 'dg-1'; Name = 'all-staff'; DisplayName = 'All Staff'; Alias = 'allstaff'; PrimarySmtpAddress = 'staff@contoso.example'; RecipientTypeDetails = 'DynamicDistributionGroup'
    RecipientFilter = "((RecipientType -eq 'UserMailbox') -and (Department -eq 'Sales'))"; RecipientContainer = 'contoso.example'; ManagedBy = @('Owner One'); RequireSenderAuthenticationEnabled = $true; AcceptMessagesOnlyFromSendersOrMembers = @('x1'); WhenCreated = [datetime]'2022-01-02T00:00:00Z' })
$r = Invoke-MggCollectorItem -Collector $cd -Item $null -Context @{ settings = @{} }
$dr = $r.rows['Exo_DynamicDistributionGroup']
Check 'DD2 one call, -ResultSize Unlimited' ($global:ExoT.DDGArgs.ResultSize -eq 'Unlimited' -and $global:ExoT.DDGArgs.ManagedByNames)
Check 'DD3 one row; filter, container, owners, sender columns, created' ($r.outcome -eq 'Done' -and $dr.Count -eq 1 -and $dr[0]['RecipientFilter'] -match "Department -eq 'Sales'" -and $dr[0]['RecipientContainer'] -eq 'contoso.example' -and $dr[0]['ManagedBy'][0] -eq 'Owner One' -and
    $dr[0]['RequireSenderAuthenticationEnabled'] -eq $true -and $dr[0]['AcceptMessagesOnlyFromSendersOrMembers'][0] -eq 'x1' -and $dr[0]['RejectMessagesFrom'].Count -eq 0 -and $dr[0]['WhenCreated'] -is [datetime] -and $dr[0]['PrimarySmtpAddress'] -eq 'staff@contoso.example') "$($r.outcome) $($r.error)"

# ------------------------------------------------------------ DM: exo-dynamic-distribution-group-members
$cx = Read-MggCollectorFile -Path (Join-Path $root 'collectors\exo-dynamic-distribution-group-members.ps1')
Check 'DM1 header: visit, exo, weekly, both tables, keys = the group Guid of the sweep' ($cx.Shape -eq 'visit' -and $cx.Connector -eq 'exo' -and $cx.CadenceMinutes -eq 10080 -and $cx.MaxAttempts -eq 3 -and $cx.Tables -contains 'Exo_DynamicDistributionGroupMember' -and $cx.Tables -contains 'Exo_DynamicDistributionGroupMemberVisit' -and
    $cx.KeysSpec.Table -eq 'Exo_DynamicDistributionGroup_Current' -and $cx.KeysSpec.Column -eq 'Guid') $cx.Keys
Reset-Fake
$grp = 'dg-1'
$global:ExoT.DDGMembers[$grp] = @(
    [pscustomobject]@{ Identity = 'm-one'; ExternalDirectoryObjectId = 'd1'; PrimarySmtpAddress = 'm1@contoso.example'; DisplayName = 'M One'; RecipientType = 'UserMailbox'; RecipientTypeDetails = 'UserMailbox' }
    [pscustomobject]@{ Identity = 'm-two'; PrimarySmtpAddress = 'm2@contoso.example'; RecipientTypeDetails = 'MailContact' })
$r = Invoke-MggCollectorItem -Collector $cx -Item @{ key = $grp; attempt = 1 } -Context @{ settings = @{} }
$xr = $r.rows['Exo_DynamicDistributionGroupMember']; $xv = $r.rows['Exo_DynamicDistributionGroupMemberVisit']
Check 'DM2 -Identity is the key and -ResultSize is Unlimited (the default 1000 would cut a big group silently)' ($global:ExoT.DDGMemberArgs.Identity -eq $grp -and $global:ExoT.DDGMemberArgs.ResultSize -eq 'Unlimited')
Check 'DM3 one row per member with group, member identity, address, type' ($r.outcome -eq 'Done' -and $xr.Count -eq 2 -and $xr[0]['DynamicGroup'] -eq $grp -and $xr[0]['MemberIdentity'] -eq 'm-one' -and $xr[0]['PrimarySmtpAddress'] -eq 'm1@contoso.example' -and $xr[1]['RecipientTypeDetails'] -eq 'MailContact') "$($r.outcome) $($r.error)"
Check 'DM4 visit row: Active and the count' ($xv.Count -eq 1 -and $xv[0]['DynamicGroup'] -eq $grp -and $xv[0]['State'] -eq 'Active' -and $xv[0]['MemberCount'] -eq 2)
$global:ExoT.DDGMembers['dg-empty'] = @()
$r = Invoke-MggCollectorItem -Collector $cx -Item @{ key = 'dg-empty'; attempt = 1 } -Context @{ settings = @{} }
Check 'DM5 a group that matches nobody: Active, count 0, no member rows' ($r.outcome -eq 'Done' -and $r.rows['Exo_DynamicDistributionGroupMember'].Count -eq 0 -and $r.rows['Exo_DynamicDistributionGroupMemberVisit'][0]['MemberCount'] -eq 0 -and $r.rows['Exo_DynamicDistributionGroupMemberVisit'][0]['State'] -eq 'Active')
$global:ExoT.DDGMembers['dg-gone'] = "The operation couldn't be performed because object 'dg-gone' couldn't be found on 'DB1'."
$r = Invoke-MggCollectorItem -Collector $cx -Item @{ key = 'dg-gone'; attempt = 1 } -Context @{ settings = @{} }
Check 'DM6 group gone: NotFound visit row, count 0, no member rows' ($r.outcome -eq 'Done' -and $r.rows['Exo_DynamicDistributionGroupMember'].Count -eq 0 -and $r.rows['Exo_DynamicDistributionGroupMemberVisit'][0]['State'] -eq 'NotFound' -and $r.rows['Exo_DynamicDistributionGroupMemberVisit'][0]['MemberCount'] -eq 0)
$global:ExoT.DDGMembers['dg-gone'] = 'Access is denied.'
$r = Invoke-MggCollectorItem -Collector $cx -Item @{ key = 'dg-gone'; attempt = 1 } -Context @{ settings = @{} }
Check 'DM7 any other error fails the item' ($r.outcome -eq 'Error' -and $r.error -match 'Access is denied')

# ------------------------------------------------------------ N: the guard on each new file, and nothing but reads
$newNames = 'exo-mailboxes', 'exo-mailbox-statistics', 'exo-mailbox-permissions', 'exo-recipient-permissions', 'exo-calendar-processing', 'exo-mail-contacts', 'exo-distribution-groups', 'exo-dynamic-distribution-groups', 'exo-dynamic-distribution-group-members'
foreach ($n in $newNames) {
    $x = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1")
    Check "N1 the read-only guard accepts $n" ((Get-GuardError $x) -eq '') (Get-GuardError $x)
    $writes = @([regex]::Matches($x.Code, '(?m)(?<![\w-])(Set|New|Remove|Add|Enable|Disable|Clear|Update|Invoke|Start|Stop|Restore|Move|Remove)-(?!Mgg)[A-Za-z]+') | ForEach-Object { $_.Value })
    Check "N2 $n contains no write verbs" ($writes.Count -eq 0) ($writes -join ',')
}
Check 'N3 Get-CalendarProcessing is a Get-* command and passes the guard (it is not a Get-EXO* cmdlet)' ((Guard 'Get-CalendarProcessing -Identity a') -eq '')

# ------------------------------------------------------------ S: hygiene
$texts = @($all + (Get-Item (Join-Path $root 'src\lib\Mgg.Exo.psm1'))) | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }
Check 'S1 every exo collector marks what it could not verify' (@($all | Where-Object { [IO.File]::ReadAllText($_.FullName) -notmatch 'VERIFY ON TENANT' }).Count -eq 0) (@($all | Where-Object { [IO.File]::ReadAllText($_.FullName) -notmatch 'VERIFY ON TENANT' } | ForEach-Object Name) -join ',')
Check 'S2 no secret in the module text' (-not ($texts -join "`n").Contains($secret))

} finally {
    Remove-Item function:global:Connect-ExchangeOnline, function:global:Disconnect-ExchangeOnline, function:global:Get-EXOMailbox, function:global:Get-EXOMailboxFolderStatistics, function:global:Get-EXOMailboxFolderPermission, function:global:Get-EXOMailboxStatistics, function:global:Get-EXOMailboxPermission, function:global:Get-EXORecipientPermission, function:global:Get-CalendarProcessing, function:global:Get-MailContact, function:global:Get-MailUser, function:global:Get-DistributionGroup, function:global:Get-DynamicDistributionGroup, function:global:Get-DynamicDistributionGroupMember -ErrorAction SilentlyContinue
    Remove-Variable ExoT, MggExoModule -Scope Global -ErrorAction SilentlyContinue
    Remove-Item Env:\MGG_TEST_PFX_PASSWORD -ErrorAction SilentlyContinue
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
