# mgg-test-timeout-minutes: 30
<#
.SYNOPSIS  The word columns the report views carry beside their raw columns (docs\reports.md, "Words for codes and flags"): for every added word column, on the demo store with every pack installed,
           1. the column exists in its view;
           2. it is never NULL where the raw column is not NULL;
           3. where the raw column is NULL it says one of the words for "not known" of that column (never 'No'; for a flag 'Not known'), and the text of the view has that fallback;
           4. the words it takes are the documented set (an unknown code would show as landed, which the demo does not have).
           Also: every Action view has RuleTitle and it is never empty on a finding; the Rule views of identity and groups have Meaning and Topic; the filled-or-empty columns are 0 or 1; the sizes in gigabytes are the
           bytes divided by 1,073,741,824 (two decimals); no word column was added by renaming or dropping a raw one (the raw columns are all still there).
           Invented rows only (contoso), a temporary demo store at scale 0.5 (or -Database). Exit code = number of failed checks. Without the SQLite driver: one SKIPPED line, exit 0.
READS:  src\lib\Mgg.Store.psm1, tools\New-MggDemoStore.ps1, reports\*, the SQLite driver in lib\sqlite.
WRITES: a temporary demo store under $env:TEMP, removed at the end.
#>
[CmdletBinding()]
param([string]$Database, [string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-words-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp

# the documented sets
$YN = @('Yes', 'No', 'Not known')
$EN = @('Enabled', 'Disabled', 'Not known')
$ENA = @('Enabled', 'Disabled', 'Not known', 'Not applicable')
$INV = @('Invitation pending', 'Invitation accepted', 'Not known')
$MT = @('Nested group', 'User', 'Other (device, service principal or contact)', 'Not known')
$VIS = @('Public', 'Private', 'Hidden membership', 'Not set', 'Not known')
$PATH = @('Assigned directly', 'Given by a group', 'Not known')
$ERR = @('Not enough licences (count violation)', 'Licences that exclude each other', 'A required licence is missing', 'Not allowed in the usage location', 'Duplicate assignment (uniqueness violation)', 'Other error', 'Not known')
$CRIT = @('Found because it holds a licence', 'Listed by its id in the setting', 'Found by a filter on the group list', 'Not known')
# View, WordColumn, RawColumn, Words, NullWords (what the word says when the raw column is NULL), an optional prefix rule for words that carry a value (Like)
$W = @(
    # sites
    ,@('Site_Inventory', 'TemplateName', 'Template', @('Microsoft 365 group site', 'Team site (no group)', 'Team site (classic)', 'Communication site', 'Teams channel site', 'Teams private channel site', 'OneDrive', 'Other template', 'Not known'), @('Not known'))
    ,@('Site_Inventory', 'GroupVisibilityName', 'GroupVisibility', @('Public', 'Private', 'Hidden membership', 'No group', 'Not known'), @('Not known', 'No group'))
    ,@('Site_Owner', 'RoleName', 'Role', @('Site administrator', 'Site owners group', 'Not known'), @('Not known'))
    ,@('Site_GroupAccess', 'GroupVisibilityName', 'GroupVisibility', @('Public', 'Private', 'Hidden membership', 'Not known'), @('Not known'))
    # apps
    ,@('App_Inventory', 'SignInAudienceName', 'SignInAudience', @('This organisation only', 'Any organisation', 'Any organisation and personal Microsoft accounts', 'Personal Microsoft accounts only', 'Not known'), @('Not known'))
    ,@('App_Redirect', 'IsWildcardLabel', 'IsWildcard', $YN, @())
    ,@('App_Redirect', 'IsHttpLabel', 'IsHttp', $YN, @())
    ,@('App_Redirect', 'IsLocalhostLabel', 'IsLocalhost', $YN, @())
    ,@('App_Redirect', 'IsCustomSchemeLabel', 'IsCustomScheme', $YN, @())
    ,@('App_Credential', 'StateShown', 'EndDateTime', @('Expired', 'Ends within 7 days', 'Ends within 14 days', 'Ends within 30 days', 'Valid', 'No end date'), @('No end date'))
    ,@('App_Permission', 'ConsentKind', 'ConsentType', @('Admin consent for the whole organisation', 'Consent by one user', 'Not applicable (application permission)', 'Not known'), @('Not applicable (application permission)', 'Not known'))
    ,@('App_ThirdParty', 'EnabledLabel', 'Enabled', $EN, @('Not known'))
    ,@('App_ThirdParty', 'VerifiedLabel', 'VerifiedPublisher', @('Verified', 'Not known'), @('Not known'))
    ,@('App_ThirdParty', 'HighPermissionLabel', 'HighPermissions', $YN, @('Not known'))
    ,@('App_Rule', 'StateName', 'Mode', @('Switched off', 'Not collected', 'Needs setup', 'Partly collected', 'Observing only (no action is made)', 'On'), @('On'))
    # licences
    ,@('Licence_Action', 'ObjectTypeName', 'ObjectType', @('Licence', 'User account', 'Licensing group', 'Licence family', 'Do-not-delete entry', 'Not known'), @('Not known'))
    ,@('Licence_AssignmentError', 'StateName', 'State', @('Active', 'Active, with an error', 'Disabled', 'Error', 'Processing complete', 'Not known'), @('Not known'))
    ,@('Licence_AssignmentError', 'ErrorName', 'Error', $ERR, @('Not known'))
    ,@('Licence_AssignmentError', 'AssignmentPathName', 'AssignmentPath', $PATH, @('Not known'))
    ,@('Licence_UserChange', 'AssignmentPathName', 'AssignmentPath', $PATH, @('Not known'))
    ,@('Licence_Reclaim', 'AssignmentPathName', 'AssignmentPath', $PATH, @('Not known'))
    ,@('Licence_Reclaim', 'MailboxTypeName', 'MailboxType', @('User mailbox', 'Shared mailbox', 'Room mailbox', 'Equipment mailbox', 'Scheduling mailbox', 'Not known'), @('Not known'))
    ,@('Licence_DoNotDelete', 'KindName', 'Kind', @('Sign-in name (user principal name)', 'Object id', 'Name pattern', 'Not known'), @('Not known'))
    ,@('Licence_Reconcile', 'MemberErrorTopName', 'MemberErrorTop', ($ERR + 'No member error'), @('No member error', 'Not known'))
    ,@('Licence_Group', 'CriteriaName', 'Criteria', $CRIT, @('Not known'), 'Found because its name starts with *')
    ,@('Licence_GroupHistory', 'CriteriaName', 'GroupId', $CRIT, @('Not known'), 'Found because its name starts with *')
    ,@('Licence_GroupPlan', 'CriteriaName', 'GroupId', $CRIT, @('Not known'), 'Found because its name starts with *')
    # mailboxes
    ,@('Mailbox_Access', 'TrusteeEnabledLabel', 'TrusteeEnabled', $EN, @('Not known'))
    ,@('Mailbox_Trustee', 'AccountEnabledLabel', 'AccountEnabled', $EN, @('Not known'))
    ,@('Mailbox_Inventory', 'HasArchiveLabel', 'HasArchive', $YN, @('Not known'))
    ,@('Mailbox_AccessSummary', 'FolderReadLabel', 'FolderRead', $YN, @('Not known'))
    ,@('Mailbox_SharedNoDelegate', 'FolderReadLabel', 'FolderRead', $YN, @('Not known'))
    ,@('Mailbox_Rule', 'EnabledLabel', 'Enabled', $YN, @('Not known'))
    # identity
    ,@('Identity_Guest', 'InvitationStateName', 'InvitationState', $INV, @('Not known'))
    ,@('Identity_Guest', 'DomainApprovedLabel', 'DomainApproved', $YN, @('Not known'))
    ,@('Identity_Role', 'ViaName', 'Via', @('Assigned to the person', 'Through a group', 'Not known'), @('Not known'))
    ,@('Identity_Role', 'IsPrivilegedLabel', 'IsPrivileged', $YN, @('Not known'))
    ,@('Identity_Action', 'ObjectTypeName', 'ObjectType', @('Member account', 'Guest account', 'User account', 'Not known'), @('Not known'))
    ,@('Identity_MethodTier', 'MethodName', 'MethodType', @('Security key (FIDO2)', 'Windows Hello for Business', 'Platform credential', 'Microsoft Authenticator', 'Authenticator app code (OATH)', 'Hardware token (OATH)', 'QR code and PIN', 'Phone (SMS or voice)', 'Password', 'Email', 'Temporary access pass'), @())
    ,@('Identity_Method', 'MethodName', 'MethodType', @('Security key (FIDO2)', 'Windows Hello for Business', 'Platform credential', 'Microsoft Authenticator', 'Authenticator app code (OATH)', 'Hardware token (OATH)', 'QR code and PIN', 'Phone (SMS or voice)', 'Password', 'Email', 'Temporary access pass'), @())
    ,@('Identity_Method', 'CountsAsMethodLabel', 'CountsAsMethod', $YN, @())
    ,@('Identity_User', 'EnabledLabel', 'Enabled', $EN, @('Not known'))
    ,@('Identity_User', 'HasPhoneLabel', 'HasPhone', $YN, @('Not known'))
    # groups
    ,@('Group_Inventory', 'VisibilityName', 'Visibility', $VIS, @('Not known'))
    ,@('Group_Inventory', 'IsDynamicLabel', 'IsDynamic', $YN, @('Not known'))
    ,@('Group_Flag', 'VisibilityName', 'Visibility', $VIS, @('Not known'))
    ,@('Group_Flag', 'IsDynamicLabel', 'IsDynamic', $YN, @('Not known'))
    ,@('Group_Guest', 'VisibilityName', 'Visibility', $VIS, @('Not known'))
    ,@('Group_Guest', 'ExternalUserStateName', 'ExternalUserState', $INV, @('Not known'))
    ,@('Group_Guest', 'GuestEnabledLabel', 'GuestEnabled', $EN, @('Not known'))
    ,@('Group_GuestSummary', 'ExternalUserStateName', 'ExternalUserState', $INV, @('Not known'))
    ,@('Group_GuestSummary', 'GuestEnabledLabel', 'GuestEnabled', $EN, @('Not known'))
    ,@('Group_Person', 'AccountEnabledLabel', 'AccountEnabled', $EN, @('Not known'))
    ,@('Group_Person', 'ExternalUserStateName', 'ExternalUserState', $INV, @('Not known'))
    ,@('Group_Owner', 'EnabledLabel', 'Enabled', $EN, @('Not known'))
    ,@('Group_Member', 'MemberTypeName', 'MemberType', $MT, @('Not known'))
    ,@('Group_Member', 'EnabledLabel', 'Enabled', $ENA, @('Not known', 'Not applicable'))
    ,@('Group_Change', 'SubjectName', 'Subject', @('Membership of a group', 'The group itself', 'Not known'), @('Not known'))
    ,@('Group_Change', 'MemberTypeName', 'MemberType', $MT, @('Not known'))
)
# the Action views that carry RuleTitle, the Rule views that carry Meaning and Topic
$Actions = @('Site_Action', 'App_Action', 'App_Accepted', 'Licence_Action', 'Mailbox_Action', 'Identity_Action', 'Group_Action', 'Room_Action', 'Retention_Action', 'Copilot_Action', 'Svc_Action', 'PowerBi_Action')
$MeaningViews = @('Identity_Rule', 'Group_Rule')
# the filled-or-empty columns (0 or 1) and the sizes (view, column, bytes column)
$Filled = @(@('Identity_Exemption', 'HasReason'), @('Identity_NoProtection', 'HasExemptReason'), @('Identity_User', 'HasExemptReason'), @('Group_Directory', 'HasDescription'), @('Group_Directory', 'HasMembershipRule'), @('Group_Inventory', 'HasMembershipRule'))
$Sizes = @(@('Site_Inventory', 'UsedGB', 'BytesUsed'), @('Site_Inventory', 'LimitGB', 'QuotaBytes'), @('Mailbox_Inventory', 'SizeGB', 'BytesUsed'), @('Mailbox_Inventory', 'QuotaGB', 'QuotaBytes'), @('Mailbox_Inventory', 'ArchiveGB', 'ArchiveBytes'), @('Mailbox_NearQuota', 'SizeGB', 'BytesUsed'), @('Mailbox_NearQuota', 'QuotaGB', 'QuotaBytes'), @('Mailbox_AccessSummary', 'SizeGB', 'BytesUsed'), @('Mailbox_SharedNoDelegate', 'SizeGB', 'BytesUsed'))

try {
    $db = $Database
    if (-not $db) {
        $db = Join-Path $tmp 'demo.db'
        $out = & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $db -Scale 0.5 2>&1 | Out-String
        Check 'W0 the demo store builds with every pack installed' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $db)) $out
    }
    $st = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
    function Q([string]$Sql) { , @(Invoke-MggQuery -Store $st -Sql $Sql) }
    function Scalar([string]$Sql) { $r = Q $Sql; if ($r.Count -gt 0) { $r[0].PSObject.Properties | Select-Object -First 1 -ExpandProperty Value } }
    function Cols([string]$View) { , @((Q "SELECT name FROM pragma_table_info('$View') ORDER BY cid") | ForEach-Object { [string]$_.name }) }
    function ViewText([string]$View) { $n = Scalar "SELECT COUNT(*) FROM sqlite_master WHERE name = '${View}__src'"; $nm = $(if ($n -gt 0) { "${View}__src" } else { $View }); [string](Scalar "SELECT sql FROM sqlite_master WHERE name = '$nm'") }

    foreach ($w in $W) {
        $view = $w[0]; $word = $w[1]; $raw = $w[2]; $words = @($w[3]); $nullWords = @($w[4]); $like = $(if ($w.Count -gt 5) { $w[5] })
        $label = "$view.$word"
        $cols = Cols $view
        Check "W1 $label exists, and the raw column $raw is still there" (($cols -contains $word) -and ($cols -contains $raw)) ($cols -join ',')
        if (-not ($cols -contains $word)) { continue }
        Check "W1 $label is after the raw column (word columns are appended, the order of the old columns is kept)" ([array]::IndexOf($cols, $word) -gt [array]::IndexOf($cols, $raw))
        $nNull = [long](Scalar "SELECT COUNT(*) FROM $view WHERE $raw IS NOT NULL AND $word IS NULL")
        Check "W2 $label is never NULL where $raw is not NULL" ($nNull -eq 0) "$nNull rows"
        if ($nullWords.Count -gt 0) {
            $nw = @((Q "SELECT DISTINCT $word AS W FROM $view WHERE $raw IS NULL AND $word IS NOT NULL") | ForEach-Object { [string]$_.W })
            Check "W3 $label says one of [$($nullWords -join ' | ')] where $raw is NULL (never 'No')" (@($nw | Where-Object { $_ -notin $nullWords }).Count -eq 0 -and $nw -notcontains 'No') ($nw -join ', ')
            $text = ViewText $view
            Check "W3 the text of $view carries the fallback '$($nullWords[0])'" ($text.Contains("'$($nullWords[0])'")) ''
        }
        $seen = @((Q "SELECT DISTINCT $word AS W FROM $view WHERE $word IS NOT NULL") | ForEach-Object { [string]$_.W })
        $bad = @($seen | Where-Object { $_ -notin $words -and -not ($like -and $_ -like $like) })
        Check "W4 $label takes only the documented words" ($bad.Count -eq 0) ("outside the set: " + ($bad -join ', '))
        Check "W4 $label has at least one row to judge (the demo does not leave the column empty)" ($seen.Count -gt 0 -or [long](Scalar "SELECT COUNT(*) FROM $view") -eq 0) ''
    }
    foreach ($v in $Actions) {
        $cols = Cols $v
        Check "A1 $v has RuleTitle after the contract columns" (($cols -contains 'RuleTitle') -and ($cols[0..5] -join ',') -ceq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName') ($cols -join ',')
        if ($cols -contains 'RuleTitle') { $n = [long](Scalar "SELECT COUNT(*) FROM $v WHERE NULLIF(RuleTitle, '') IS NULL"); Check "A2 $v : every finding has a RuleTitle" ($n -eq 0) "$n without" }
    }
    foreach ($v in $MeaningViews) {
        $cols = Cols $v
        Check "M1 $v has Meaning and Topic" (($cols -contains 'Meaning') -and ($cols -contains 'Topic')) ($cols -join ',')
        if ($cols -contains 'Meaning') { $n = [long](Scalar "SELECT COUNT(*) FROM $v WHERE NULLIF(Meaning, '') IS NULL OR NULLIF(Topic, '') IS NULL"); Check "M2 $v : every rule has a meaning and a topic" ($n -eq 0) "$n without" }
    }
    foreach ($f in $Filled) {
        $n = [long](Scalar "SELECT COUNT(*) FROM $($f[0]) WHERE $($f[1]) IS NULL OR $($f[1]) NOT IN (0, 1)")
        Check "F1 $($f[0]).$($f[1]) is 0 or 1 (filled or empty, never the text)" ($n -eq 0) "$n rows"
    }
    foreach ($z in $Sizes) {
        $n = [long](Scalar "SELECT COUNT(*) FROM $($z[0]) WHERE ($($z[2]) IS NULL AND $($z[1]) IS NOT NULL) OR ($($z[2]) IS NOT NULL AND ABS($($z[1]) - ROUND($($z[2]) / 1073741824.0, 2)) > 0.005)")
        Check "G1 $($z[0]).$($z[1]) is $($z[2]) in gigabytes (1,073,741,824 bytes, two decimals), empty when the bytes are" ($n -eq 0) "$n rows"
    }
    # the sentence of the ruling: a flag or code word is never a guess at meaning of customer free text: the words columns of the free-text fields are 0 or 1 only
    Check 'F2 Group_Directory shows the membership rule verbatim and says filled or empty beside it' ((Cols 'Group_Directory') -contains 'MembershipRule' -and (Cols 'Group_Directory') -contains 'HasMembershipRule')
    # round 14, step 2: a deleted account is named in words, rights are words, a type code in a change is a word
    foreach ($c in @(@('Room_Approver', 'ApproverNameShown'), @('Room_FullAccess', 'TrusteeNameShown'), @('Room_FullAccess', 'RightsWords'), @('Room_SendAs', 'TrusteeNameShown'), @('Room_SendAs', 'RightsWords'),
                     @('Mailbox_Access', 'TrusteeNameShown'), @('Mailbox_Access', 'RightsWords'), @('Mailbox_Trustee', 'TrusteeNameShown'), @('Mailbox_OrphanTrustee', 'TrusteeNameShown'))) {
        Check "R14.2 $($c[0]) has $($c[1]) (appended)" ((Cols $c[0]) -contains $c[1])
    }
    Check 'R14.2 Room_Approver: a deleted account reads Deleted account, the raw SID stays in Entry' ([long](Scalar "SELECT COUNT(*) FROM Room_Approver WHERE Kind = 'Deleted account' AND (ApproverNameShown <> 'Deleted account' OR Entry NOT LIKE 'S-1-%')") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Room_Approver WHERE Kind = 'Deleted account'") -gt 0)
    Check 'R14.2 Mailbox_OrphanTrustee: a deleted account reads Deleted account in TrusteeNameShown' ([long](Scalar "SELECT COUNT(*) FROM Mailbox_OrphanTrustee WHERE Reason = 'Deleted account' AND TrusteeNameShown <> 'Deleted account'") -eq 0)
    Check 'R14.2 no RightsWords holds a bracket or a quote' ([long](Scalar "SELECT COUNT(*) FROM Room_FullAccess WHERE RightsWords GLOB '*[[]*' OR RightsWords LIKE '%' || char(34) || '%'") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Room_FullAccess WHERE RightsWords = 'FullAccess'") -gt 0 -and [long](Scalar "SELECT COUNT(*) FROM Mailbox_Access WHERE RightsWords LIKE '%[%' OR RightsWords LIKE '%' || char(34) || '%'") -eq 0)
    Check 'R14.2 Room_Change: the Room area says Room or Equipment, never RoomMailbox' ([long](Scalar "SELECT COUNT(*) FROM Room_Change WHERE OldValue LIKE '%Mailbox' OR NewValue LIKE '%Mailbox'") -eq 0)    # round 14, step 3: new columns of retention and rooms (appended), gigabytes equal bytes / 1,073,741,824, month dates
    $NewCols = @(
        @('Retention_Counter', @('SitesRead', 'HeldGB', 'CurrentGB', 'VersionGB', 'TenantStorageGB', 'VersionSharePercent')),
        @('Retention_Site', @('HeldPercentOfSite', 'Kind', 'HeldGB', 'VersionGB', 'DueNowGB', 'Release30GB', 'Release90GB', 'Release365GB', 'Within12MonthsGB', 'PermanentGB', 'NoPolicyGB', 'ImplausibleGB', 'StorageGB', 'LiveGB')),
        @('Retention_OwnerState', @('HeldBytes', 'HeldGB')),
        @('Retention_Release', @('MonthStart', 'ReleasedGB', 'VersionGB', 'CumulativeGB')),
        @('Retention_WhatIf', @('MonthStart', 'ReleasedGB', 'CumulativeGB', 'InForceGB', 'InForceCumulativeGB', 'DifferenceGB', 'DifferenceCumulativeGB')),
        @('Retention_WhatIfTotal', @('HeldGB', 'FreedNowGB', 'Freed12GB', 'LaterGB', 'KeptGB', 'GainNowGB', 'Gain12GB')),
        @('Retention_WhatIfSite', @('HeldBytes', 'KeptBytes', 'Kind', 'HeldGB', 'KeptGB', 'FreedNowGB', 'Freed12GB', 'GainNowGB', 'Gain12GB')),
        @('Retention_Projection', @('MonthStart', 'ProjectedHeldGB', 'ReleasedSoFarGB')),
        @('Retention_Item', @('SiteUrl', 'MonthStart', 'MatchScopeName')),
        @('Retention_SitePolicy', @('MatchScopeName')), @('Retention_PolicyRule', @('ScopeName')), @('Retention_PackStatus', @('ClassificationRows')),
        @('Room_Booking', @('WindowBand')), @('Room_Duplicate', @('BusyShareA', 'BusyShareB', 'LicenceA', 'LicenceB')), @('Room_Cleanup', @('AgeDays')))
    foreach ($c in $NewCols) { $cs = Cols $c[0]; $miss = @($c[1] | Where-Object { $cs -notcontains $_ }); Check "R14.3 $($c[0]) has $($c[1] -join ', ')" ($miss.Count -eq 0) ("missing: " + ($miss -join ', ')) }
    foreach ($g in @(@('Retention_Site', 'HeldGB', 'HeldBytes'), @('Retention_Site', 'VersionGB', 'VersionBytes'), @('Retention_WhatIfTotal', 'KeptGB', 'KeptBytes'), @('Retention_WhatIfSite', 'KeptGB', 'KeptBytes'), @('Retention_WhatIfSite', 'HeldGB', 'HeldBytes'), @('Retention_Release', 'ReleasedGB', 'ReleasedBytes'), @('Retention_Counter', 'HeldGB', 'HeldBytes'))) {
        $n = [long](Scalar "SELECT COUNT(*) FROM $($g[0]) WHERE ($($g[2]) IS NULL AND $($g[1]) IS NOT NULL) OR ($($g[2]) IS NOT NULL AND ABS($($g[1]) - ROUND($($g[2]) / 1073741824.0, 2)) > 0.005)")
        Check "R14.3 $($g[0]).$($g[1]) is $($g[2]) in gigabytes" ($n -eq 0) "$n rows"
    }
    Check 'R14.3 MonthStart is the first day of the month beside every month text' ([long](Scalar "SELECT COUNT(*) FROM Retention_Release WHERE MonthStart <> ReleaseMonth || '-01' OR date(MonthStart) IS NULL") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Retention_WhatIf WHERE MonthStart <> ReleaseMonth || '-01'") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Retention_Projection WHERE MonthStart <> ReleaseMonth || '-01'") -eq 0)
    Check 'R14.3 Retention_Counter.VersionSharePercent equals the figure of the versions topic' ([long](Scalar "SELECT COUNT(*) FROM Retention_Status s CROSS JOIN Retention_Counter c WHERE s.Topic = 'versions' AND COALESCE(s.Figure, -1) <> COALESCE(c.VersionSharePercent, -1)") -eq 0)
    Check 'R14.3 Retention_Counter.SitesRead is the sum of the three site counts' ([long](Scalar "SELECT COUNT(*) FROM Retention_Counter WHERE SitesRead IS NOT NULL AND SitesRead <> SitesWithLibrary + SitesWithoutLibrary + SitesGone") -eq 0)
    Check 'R14.3 Retention_WhatIfSite.Kind is a word, never empty' ([long](Scalar "SELECT COUNT(*) FROM Retention_WhatIfSite WHERE Kind IS NULL OR Kind NOT IN ('Personal', 'Group-connected', 'Channel', 'Communication', 'Team site', 'Other')") -eq 0)
    Check 'R14.3 Retention_Site.Kind is one of the words of Site_Inventory.Kind' ([long](Scalar "SELECT COUNT(*) FROM Retention_Site WHERE Kind NOT IN ('Personal', 'Group-connected', 'Channel', 'Communication', 'Team site', 'Other')") -eq 0)
    Check 'R14.3 Room_Booking.WindowBand takes only its words' ([long](Scalar "SELECT COUNT(*) FROM Room_Booking WHERE WindowBand NOT IN ('Not read yet', 'Not known', 'Up to 30 days', '31 to 90 days', '91 to 180 days', '181 to 365 days', 'Over 365 days')") -eq 0)    # round 14, step 5: the below-top signal on the planted demo cases (2nd site read: two sharing-link groups, an Anyone and an organisation link; 3rd: one person with Limited Access)
    Check 'R14.5 Site_BelowTopSignal has its columns, one row per site of Site_AccessSummary, HasSignalLabel Yes/No/Not known and never No where the site was not read in full' ((Cols 'Site_BelowTopSignal') -contains 'LimitedAccessPrincipals' -and [long](Scalar 'SELECT COUNT(*) FROM Site_BelowTopSignal') -eq [long](Scalar 'SELECT COUNT(*) FROM Site_AccessSummary') -and [long](Scalar "SELECT COUNT(*) FROM Site_BelowTopSignal WHERE HasSignalLabel NOT IN ('Yes', 'No', 'Not known') OR (HasSignalLabel = 'No' AND AccessStatus <> 'Read') OR (HasSignal IS NULL) <> (HasSignalLabel = 'Not known')") -eq 0)
    Check 'R14.5 planted: one site with two sharing-link groups (one Anyone, one organisation), one with a person holding Limited Access, both Yes' ([long](Scalar "SELECT COUNT(*) FROM Site_BelowTopSignal WHERE SharingLinkGroups = 2 AND AnyoneLinkGroups = 1 AND OrganisationLinkGroups = 1 AND OtherLinkGroups = 0 AND HasSignalLabel = 'Yes'") -eq 1 -and [long](Scalar "SELECT COUNT(*) FROM Site_BelowTopSignal WHERE LimitedAccessPrincipals = 1 AND SharingLinkGroups = 0 AND HasSignalLabel = 'Yes'") -eq 1)
    Check 'R14.5 Site_Status topic below-top: figure = sites with a signal, partial, neutral, the sentence says a site with no signal is not proven clean' ([long](Scalar "SELECT COUNT(*) FROM Site_Status s WHERE s.Topic = 'below-top' AND s.Note = 'partial' AND s.State = 'neutral' AND s.Unit = 'sites' AND s.Figure = (SELECT SUM(HasSignal = 1) FROM Site_BelowTopSignal) AND s.Sentence LIKE '%not proven clean%'") -eq 1)    # round 14, addendum: Yes/No labels beside the filled-or-empty flags, ObjectTypeName and RuleTitle on the entity action views, sentences in plain words
    foreach ($f in @(@('Identity_Exemption', 'HasReason'), @('Identity_NoProtection', 'HasExemptReason'), @('Identity_User', 'HasExemptReason'), @('Group_Directory', 'HasDescription'), @('Group_Directory', 'HasMembershipRule'), @('Group_Directory', 'IsDynamic'), @('Group_Inventory', 'HasMembershipRule'))) {
        $lab = "$($f[1])Label"; $has = (Cols $f[0]) -contains $lab
        $bad = if ($has) { [long](Scalar "SELECT COUNT(*) FROM $($f[0]) WHERE $($lab) IS NOT CASE $($f[1]) WHEN 1 THEN 'Yes' WHEN 0 THEN 'No' END") } else { -1 }
        Check "R14.2b $($f[0]).$lab says Yes for 1 and No for 0" ($has -and $bad -eq 0) "bad=$bad"
    }
    Check 'R14.2b Identity_GuestDomain.ApprovedLabel exists, Yes/No/Not known' ((Cols 'Identity_GuestDomain') -contains 'ApprovedLabel' -and [long](Scalar "SELECT COUNT(*) FROM Identity_GuestDomain WHERE ApprovedLabel NOT IN ('Yes', 'No', 'Not known')") -eq 0)
    Check 'R14.2b Licence_ActionEntity.ObjectTypeName and Room_ActionEntity.RuleTitle exist and are filled on every row' (((Cols 'Licence_ActionEntity') -contains 'ObjectTypeName') -and ((Cols 'Room_ActionEntity') -contains 'RuleTitle') -and [long](Scalar "SELECT COUNT(*) FROM Licence_ActionEntity WHERE NULLIF(ObjectTypeName, '') IS NULL") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Room_ActionEntity WHERE NULLIF(RuleTitle, '') IS NULL") -eq 0)
    Check 'R14.2b rewritten sentences: no raw setting name in the meaning of a room or licence rule, the four titles read as sentences' ([long](Scalar "SELECT COUNT(*) FROM Room_Rule WHERE Meaning LIKE '%AllowConflicts%' OR Meaning LIKE '%LowBelowPercent%' OR Meaning LIKE '%BasicAllowance%' OR Meaning LIKE '%NamePattern%' OR Meaning LIKE '%WideWindowDays%' OR Meaning LIKE '%UnusedDays%'") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Licence_Rule WHERE Meaning LIKE '%Licence_Runway%' OR Meaning LIKE '%NewDays%' OR Meaning LIKE '%ListStaleDays%' OR Meaning LIKE '%graph-licenses%'") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Licence_Setting WHERE Meaning LIKE '%graph-licenses%' OR Meaning LIKE '%ActiveWithError%'") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM App_Rule WHERE Title LIKE 'Nobody who is told%'") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Licence_Rule WHERE Title LIKE '%(certain)%'") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Mailbox_Rule WHERE Title LIKE '%everyone or to anyone%'") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Site_Rule WHERE Title = 'Inactive'") -eq 0)    # round 14, round 22: service and powerbi words, partial actions, one load of history, verdict without the repeated title
    foreach ($c in @(@('Svc_Service', @('StatusLabel', 'StateRank')), @('Svc_Incident', @('StatusLabel', 'OriginLabel')), @('Svc_Post', @('PostTypeLabel')), @('Svc_MessageList', @('IsMajorChangeLabel')),
                     @('PowerBi_WorkspaceDetail', @('IsOnDedicatedCapacityLabel', 'CapacityLabel')), @('PowerBi_Exposure', @('OwnerStateLabel', 'WorkspaceLabel')), @('PowerBi_Counter', @('SharingListsCollected')))) {
        $cs = Cols $c[0]; $miss = @($c[1] | Where-Object { $cs -notcontains $_ }); Check "R14.22 $($c[0]) has $($c[1] -join ', ')" ($miss.Count -eq 0) ($miss -join ', ')
    }
    Check 'R14.22 the word columns are never empty where the raw column is filled, and an empty category has a name' ([long](Scalar "SELECT COUNT(*) FROM Svc_Service WHERE StatusLabel IS NULL OR StateRank IS NULL") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Svc_Incident WHERE (Status IS NOT NULL AND StatusLabel IS NULL) OR OriginLabel IS NULL") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM PowerBi_Exposure WHERE OwnerStateLabel IS NULL OR WorkspaceLabel IS NULL") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM PowerBi_WorkspaceDetail WHERE CapacityLabel IS NULL OR IsOnDedicatedCapacityLabel NOT IN ('Yes', 'No', 'Not known')") -eq 0)
    Check 'R14.22 Svc_Service.StateRank puts Interrupted before Degraded before Unknown before Operational' ([long](Scalar "SELECT COUNT(*) FROM Svc_Service WHERE StateRank <> CASE State WHEN 'Interrupted' THEN 1 WHEN 'Degraded' THEN 2 WHEN 'Unknown' THEN 3 ELSE 4 END") -eq 0)
    Check 'R14.26 MSG-ACTION counts current posts only: the findings equal the messages that are current and due soon (the topic messages-due counts the same thing)' ([long](Scalar "SELECT COUNT(*) FROM Svc_ActionAll WHERE Rule = 'MSG-ACTION'") -eq [long](Scalar "SELECT Figure FROM Svc_Status WHERE Topic = 'messages-due'"))
    Check 'R14.36 Svc_Status history says all stored loads, and no verdict repeats the title of its topic in brackets (service, powerbi)' ([long](Scalar "SELECT COUNT(*) FROM Svc_Status WHERE Topic = 'history' AND Sentence NOT LIKE '%stored loads%' AND Sentence NOT LIKE 'Only one load%' AND Sentence NOT LIKE '%not collected%'") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM Svc_Verdict WHERE Sentence LIKE '%(open findings)%'") -eq 0 -and [long](Scalar "SELECT COUNT(*) FROM PowerBi_Verdict WHERE Sentence LIKE '%(open findings)%'") -eq 0)
    Close-MggStore -Store $st
}
finally {
    . (Join-Path $PSScriptRoot 'TestTemp.ps1'); Remove-MggTestTemp $tmp
}
Write-Host ''
Write-Host "Test-WordColumns: $script:pass passed, $script:fail failed"
exit $script:fail
