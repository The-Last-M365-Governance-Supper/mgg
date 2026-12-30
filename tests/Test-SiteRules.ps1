<#
.SYNOPSIS  Tests of three rules of the sites report (reports\sites\views.sql) on invented rows: limited access roles (Limited Access and Web-Only Limited Access are not access), everyone grants and the privacy of the site's group (expected by design, mismatch, finding), and activity (no usage data is No data, never Inactive).
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\SiteFixture.ps1, reports\sites\*, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Each scenario copies one fixture store, changes landing rows with SQL (a role kind, a group id, a login, the usage table), installs the report again and reads the views. Plain pwsh, no Pester. Exit code = number of failed checks.
Without the driver: one SKIPPED line, exit 0. Invented contoso data; nothing touches a tenant.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'SiteFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-siterules-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report sites 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function Names($rows, [string]$f) { @($rows | ForEach-Object { [string]$_.$f } | Sort-Object) -join ',' }
function SN([string]$url) { $url -replace '^.*/(sites|personal)/', '' }
function Short([string]$name) { 'https://contoso.sharepoint.com/sites/' + $name }
# a scenario: copy the base store into its own folder, change landing rows, install the report
function Scenario([string]$Name, [string[]]$Sql) {
    $db = Join-Path $tmp "$Name\mgg.db"; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $db); Copy-Item $script:base $db
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try { foreach ($x in $Sql) { $null = Invoke-MggNonQuery -Store $s -Sql $x } } finally { Close-MggStore -Store $s }
    $r = Install $db
    Check "$Name installs, every view readable" ($r.Code -eq 0 -and $r.Output -match 'notReadable=0') $r.Output
    $db
}
function Site([string]$name) { "SiteUrl LIKE '%/sites/$name'" }
$hrGroup = 'b00000000-0000-0000-0000-000000000001'      # the public group of the fixture (HR Team); finance has the private one
$eeeu = 'c:0-.f|rolemanager|spo-grid-all-users/contoso'
$everyone = 'c:0(.s|true'

try {
    $script:base = Join-Path $tmp 'base\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $script:base)
    New-SiteFixture -Path $script:base -Loads 1 -DriverPath $DriverPath -Exposure

    # ================================================================ 1  everyone grants and the privacy of the site's group
    # proj: public group, EEEU through the site group, open to search (by design)   finance: private group, EEEU through the site group (mismatch)
    # orphan: public group, EEEU directly   everyone: public group, Everyone directly (and EEEU through a group)   guestown: no group, Everyone directly   hr: public group, no grant
    $a = Scenario 'grants' @(
        "UPDATE Spo_SiteOwnerVisit SET GroupId = '$hrGroup' WHERE $(Site 'proj')",
        "UPDATE Spo_SiteAdmin SET RestrictContentOrgWideSearch = 0 WHERE $(Site 'proj')",
        "UPDATE Spo_SiteOwnerVisit SET GroupId = '$hrGroup' WHERE $(Site 'orphan')",
        "UPDATE Spo_SiteRoleAssignment SET LoginName = '$eeeu', Title = 'Everyone except external users' WHERE $(Site 'orphan') AND LoginName = '$everyone'",
        "UPDATE Spo_SiteOwnerVisit SET GroupId = '$hrGroup' WHERE $(Site 'everyone')",
        "UPDATE Spo_SiteRoleAssignment SET RoleName = 'Read', RoleTypeKind = 2, BasePermissionsLow = '138612833' WHERE $(Site 'guestown') AND LoginName = '$everyone'")
    $se = @{}; foreach ($x in (Q $a 'SELECT * FROM Site_SearchExposure')) { $se[(SN $x.SiteUrl)] = $x }
    $eg = @{}; foreach ($x in (Q $a 'SELECT * FROM Site_EveryoneGrant')) { $eg[(SN $x.SiteUrl) + '|' + $x.Who] = $x }
    $ac = Q $a "SELECT * FROM Site_Action WHERE Rule IN ('EVERYONE', 'EVERYONEPRIVATEGROUP', 'EVERYONEOPENSEARCH')"
    function Rules([string]$site) { (@($ac | Where-Object { (SN $_.ObjectKey) -eq $site } | ForEach-Object { $_.Rule } | Sort-Object) -join ',') }
    Check 'R1 group status per site: proj, orphan, everyone, hr Public; finance Private; guestown No group; nogroup Gone' ($se['proj'].GroupStatus -eq 'Public' -and $se['orphan'].GroupStatus -eq 'Public' -and $se['everyone'].GroupStatus -eq 'Public' -and $se['hr'].GroupStatus -eq 'Public' -and $se['finance'].GroupStatus -eq 'Private' -and $se['guestown'].GroupStatus -eq 'No group' -and $se['nogroup'].GroupStatus -eq 'Gone') (($se.Keys | Sort-Object | ForEach-Object { "$_=$($se[$_].GroupStatus)" }) -join ',')
    Check 'R1 public group, EEEU through the site group: expected by design (proj), in Site_EveryoneGrant and Site_SearchExposure, and no finding although the site is open to search' ($eg['proj|Everyone except external users'].ExpectedByDesign -eq 1 -and $se['proj'].ExpectedByDesign -eq 1 -and $se['proj'].HasEveryoneGrant -eq 1 -and $se['proj'].EveryoneOpenSearch -eq 1 -and $se['proj'].EveryoneFinding -eq 0 -and $se['proj'].EveryoneOpenSearchFinding -eq 0 -and $se['proj'].EveryonePrivateGroup -eq 0 -and (Rules 'proj') -eq '')
    Check 'R2 private group with EEEU: the high-priority mismatch EVERYONEPRIVATEGROUP (finance, priority 1), not the plain EVERYONE; it names the group and the privacy mismatch; the open-search rule still fires' ((Rules 'finance') -eq 'EVERYONEOPENSEARCH,EVERYONEPRIVATEGROUP' -and $eg['finance|Everyone except external users'].ExpectedByDesign -eq 0 -and $eg['finance|Everyone except external users'].PrivateGroupMismatch -eq 1 -and $se['finance'].EveryonePrivateGroup -eq 1 -and @($ac | Where-Object { $_.Rule -eq 'EVERYONEPRIVATEGROUP' })[0].Priority -eq 1 -and @($ac | Where-Object { $_.Rule -eq 'EVERYONEPRIVATEGROUP' })[0].Detail -match '^The connected group Finance Team is private .*do not match') (Rules 'finance')
    Check 'R3 public group, EEEU directly (orphan): a finding (EVERYONE, and open to search), not by design' ((Rules 'orphan') -eq 'EVERYONE,EVERYONEOPENSEARCH' -and $eg['orphan|Everyone except external users'].HowGranted -eq 'Direct' -and $eg['orphan|Everyone except external users'].ExpectedByDesign -eq 0 -and $se['orphan'].ExpectedByDesign -eq 0 -and $se['orphan'].EveryoneDirect -eq 1) (Rules 'orphan')
    Check 'R4 public group, Everyone (with external users): a finding even through the group (everyone: Everyone directly and EEEU through a site group), priority 1 because the role allows editing' ((Rules 'everyone') -eq 'EVERYONE,EVERYONEOPENSEARCH' -and $se['everyone'].ExpectedByDesign -eq 0 -and $eg['everyone|Everyone'].ExpectedByDesign -eq 0 -and $eg['everyone|Everyone except external users'].ExpectedByDesign -eq 1 -and @($ac | Where-Object { $_.Rule -eq 'EVERYONE' -and (SN $_.ObjectKey) -eq 'everyone' })[0].Priority -eq 1)
    Check 'R5 no group (guestown, Everyone with Read directly): a finding, priority 2' ((Rules 'guestown') -eq 'EVERYONE' -and $se['guestown'].GroupStatus -eq 'No group' -and @($ac | Where-Object { $_.Rule -eq 'EVERYONE' -and (SN $_.ObjectKey) -eq 'guestown' })[0].Priority -eq 2)
    Check 'R6 public group whose site has no everyone grant (hr): no action, but flagged PublicGroupNoGrant; the other public sites with a grant are not' ((Rules 'hr') -eq '' -and $se['hr'].PublicGroupNoGrant -eq 1 -and $se['hr'].ExpectedByDesign -eq 0 -and $se['proj'].PublicGroupNoGrant -eq 0 -and $se['finance'].PublicGroupNoGrant -eq 0 -and $null -eq $se['fresh'].PublicGroupNoGrant -and (Names @($se.Values | Where-Object { $_.PublicGroupNoGrant -eq 1 }) 'Title') -eq 'HR')
    $k = (Q $a 'SELECT * FROM Site_Counter')[0]
    Check 'R7 counters: one site by design, one public site without grant, the facts (everyone sites 5, open to search 4 of them) unchanged; the action counts equal the rows of Site_Action by priority' ($k.ExpectedByDesignSites -eq 1 -and $k.PublicNoGrantSites -eq 1 -and $k.EveryoneSites -eq 5 -and $k.EveryoneOpenSearchSites -eq 4 -and $k.ActionHigh -eq (N $a 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 1') -and $k.ActionMedium -eq (N $a 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 2') -and $k.ActionLow -eq (N $a 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 3')) ($k | ConvertTo-Json -Compress)
    Check 'R7 the findings read as sentences, each rule with a thing to do' (@($ac | Where-Object { -not $_.Detail -or $_.Detail -notmatch '\.$' -or -not $_.WhatToDo -or $_.WhatToDo -notmatch '\.$' }).Count -eq 0)

    # the group is not in the store: gone (the id is unknown to the directory), or the groups were never loaded
    $b = Scenario 'groupgone' @("UPDATE Spo_SiteOwnerVisit SET GroupId = 'b00000000-0000-0000-0000-0000000000ff' WHERE $(Site 'proj')")
    $sb = @{}; foreach ($x in (Q $b 'SELECT * FROM Site_SearchExposure')) { $sb[(SN $x.SiteUrl)] = $x }
    Check 'R8 group gone from the directory (proj, EEEU through the site group): a finding, not by design, not the private mismatch' ($sb['proj'].GroupStatus -eq 'Gone' -and $sb['proj'].ExpectedByDesign -eq 0 -and $sb['proj'].EveryoneFinding -eq 1 -and $sb['proj'].EveryonePrivateGroup -eq 0 -and (N $b "SELECT COUNT(*) AS N FROM Site_Action WHERE Rule = 'EVERYONE' AND ObjectKey = '$(Short 'proj')'") -eq 1)
    $c = Scenario 'nogroups' @("UPDATE Spo_SiteOwnerVisit SET GroupId = '$hrGroup' WHERE $(Site 'proj')", 'DELETE FROM Entra_Group', 'DELETE FROM Entra_GroupMember')
    $sc = @{}; foreach ($x in (Q $c 'SELECT * FROM Site_SearchExposure')) { $sc[(SN $x.SiteUrl)] = $x }
    Check 'R9 groups not loaded at all: privacy unknown, so proj (EEEU through a site group) and finance are plain findings (EVERYONE), nothing by design, no mismatch' ($sc['proj'].GroupStatus -eq 'Not loaded' -and $sc['proj'].ExpectedByDesign -eq 0 -and $sc['finance'].GroupStatus -eq 'Not loaded' -and $sc['finance'].EveryonePrivateGroup -eq 0 -and (Names (Q $c "SELECT ObjectKey FROM Site_Action WHERE Rule = 'EVERYONE'") 'ObjectKey') -like "*$(Short 'finance')*" -and (N $c "SELECT COUNT(*) AS N FROM Site_Action WHERE Rule = 'EVERYONE' AND ObjectKey = '$(Short 'proj')'") -eq 1 -and (N $c "SELECT COUNT(*) AS N FROM Site_Action WHERE Rule = 'EVERYONEPRIVATEGROUP'") -eq 0)
    # the rule table: the new rule is switchable and its priority settable like the others
    $ru = @{}; foreach ($x in (Q $a 'SELECT * FROM Site_Rule')) { $ru[$x.Rule] = $x }
    Check 'R10 Site_Rule knows EVERYONEPRIVATEGROUP (priority 1, enabled); EVERYONE and EVERYONEOPENSEARCH keep their names and defaults' ($ru['EVERYONEPRIVATEGROUP'].DefaultPriority -eq 1 -and $ru['EVERYONEPRIVATEGROUP'].Enabled -eq 1 -and $ru['EVERYONE'].DefaultPriority -eq 2 -and $ru['EVERYONEOPENSEARCH'].DefaultPriority -eq 1)

    # ================================================================ 2  Limited Access (kind 1) and Web-Only Limited Access (kind 9) are not access
    $d = Scenario 'limited' @(
        "UPDATE Spo_SiteRoleAssignment SET RoleName = 'Web-Only Limited Access', RoleTypeKind = 9 WHERE $(Site 'orphan') AND LoginName = '$everyone'",
        "UPDATE Spo_SiteRoleAssignment SET RoleName = 'Web-Only Limited Access', RoleTypeKind = 9 WHERE $(Site 'finance') AND Title = 'Finance Members' AND PrincipalType = 8")
    $sm = @{}; foreach ($x in (Q $d 'SELECT * FROM Site_AccessSummary')) { $sm[(SN $x.SiteUrl)] = $x }
    Check 'L1 kind 9 direct (orphan: Everyone holds only Web-Only Limited Access): no access row, no everyone grant, one principal with limited access only' ($sm['orphan'].HasEveryone -eq 0 -and $sm['orphan'].Principals -eq 0 -and $sm['orphan'].LimitedOnly -eq 1 -and (N $d "SELECT COUNT(*) AS N FROM Site_Access WHERE SiteKey = '$(Short 'orphan')'") -eq 0 -and (N $d "SELECT COUNT(*) AS N FROM Site_AccessBase WHERE SiteUrl LIKE '%/sites/orphan' AND LoginName = '$everyone'") -eq 0 -and (N $d "SELECT COUNT(*) AS N FROM Site_EveryoneGrant WHERE SiteKey = '$(Short 'orphan')'") -eq 0 -and (N $d "SELECT COUNT(*) AS N FROM Site_Action WHERE ObjectKey = '$(Short 'orphan')' AND Rule LIKE 'EVERYONE%'") -eq 0)
    Check 'L2 kind 9 through a site group (finance: Finance Members is Web-Only Limited Access): EEEU and the guest are limited only (2), the owner stays a person; no everyone grant, no guest' ($sm['finance'].LimitedOnly -eq 2 -and $sm['finance'].HasEEEU -eq 0 -and $sm['finance'].Guests -eq 0 -and $sm['finance'].People -eq 1 -and $sm['finance'].Principals -eq 1 -and (N $d "SELECT COUNT(*) AS N FROM Site_Action WHERE ObjectKey = '$(Short 'finance')' AND Rule LIKE 'EVERYONE%'") -eq 0)
    Check 'L3 kind 1 (Limited Access) still the same: guestown (Everyone holds only Limited Access) has no grant and one limited-only principal; a site without limited roles has none; every other summary has LimitedOnly 0' ($sm['guestown'].HasEveryone -eq 0 -and $sm['guestown'].LimitedOnly -eq 1 -and $sm['hr'].LimitedOnly -eq 0 -and $sm['proj'].LimitedOnly -eq 0 -and (Names @($sm.Values | Where-Object { $_.LimitedOnly -gt 0 }) 'LimitedOnly') -eq '1,1,2')
    Check 'L4 a principal with a limited role and a real role is not limited only (guestown: ada gets a second, limited, role next to Edit)' $(
        $e = Scenario 'limitedmixed' @("INSERT INTO Spo_SiteRoleAssignment (SiteId, SiteUrl, PrincipalId, PrincipalType, LoginName, Title, Email, RoleId, RoleName, RoleTypeKind, BasePermissionsLow, _LoadId, _CollectedUtc) SELECT SiteId, SiteUrl, PrincipalId, PrincipalType, LoginName, Title, Email, 1073741999, 'Web-Only Limited Access', 9, BasePermissionsLow, _LoadId, _CollectedUtc FROM Spo_SiteRoleAssignment WHERE $(Site 'guestown') AND Title = 'Ada Contoso'")
        $g = (Q $e "SELECT * FROM Site_AccessSummary WHERE SiteKey = '$(Short 'guestown')'")[0]
        $g.LimitedOnly -eq 1 -and $g.People -eq 1 -and $g.Principals -eq 2
    )

    # ================================================================ 3  no activity data is not inactivity
    $iv = @{}; foreach ($x in (Q $a 'SELECT * FROM Site_Inventory')) { $iv[(SN $x.SiteUrl)] = $x }
    $act = Q $a "SELECT * FROM Site_Action WHERE Rule IN ('Inactive', 'InactiveLarge')"
    Check 'A1 a site with old activity in the usage report is Inactive (orphan, 400 days, also large); a site missing from the usage report is No data (vanished, fresh), however old its site list time' ($iv['orphan'].ActivityStatus -eq 'Inactive' -and $iv['orphan'].InUsageReport -eq 1 -and $iv['vanished'].ActivityStatus -eq 'No data' -and $iv['vanished'].InUsageReport -eq 0 -and $iv['vanished'].ActivityData -eq 'Site data only' -and $iv['fresh'].ActivityStatus -eq 'No data' -and $iv['hr'].ActivityStatus -eq 'Active')
    Check 'A2 no Inactive finding for the site missing from the usage report; orphan keeps InactiveLarge' (@($act | Where-Object { (SN $_.ObjectKey) -eq 'vanished' }).Count -eq 0 -and @($act | Where-Object { (SN $_.ObjectKey) -eq 'orphan' -and $_.Rule -eq 'InactiveLarge' }).Count -eq 1 -and (Q $a 'SELECT * FROM Site_Flag WHERE SiteKey LIKE ''%/vanished''')[0].Inactive -eq 0)
    $f = Scenario 'nousage' @('DELETE FROM Report_SharePointSiteUsageDetail')
    $k0 = (Q $f 'SELECT * FROM Site_Counter')[0]
    Check 'A3 empty usage report table: every site is No data, no site is inactive, no Inactive or InactiveLarge finding, the counter says how many sites have no data' ((N $f "SELECT COUNT(*) AS N FROM Site_Inventory WHERE ActivityStatus <> 'No data'") -eq 0 -and $k0.Inactive -eq 0 -and $k0.InactiveLarge -eq 0 -and $k0.NoActivityDataSites -eq $k0.Sites -and (N $f "SELECT COUNT(*) AS N FROM Site_Action WHERE Rule IN ('Inactive', 'InactiveLarge')") -eq 0 -and (N $f 'SELECT COUNT(*) AS N FROM Site_Flag WHERE Inactive = 1 OR InactiveLarge = 1') -eq 0) ($k0 | ConvertTo-Json -Compress)
    Check 'A4 the dates read from the site itself are still shown (ObjectLastModified, ActivityData Site data only) when the usage report is empty: they are a different kind of date and never make a verdict' ((N $f "SELECT COUNT(*) AS N FROM Site_Inventory WHERE ObjectLastModified IS NOT NULL AND ReportLastActivity IS NULL AND ActivityData = 'Site data only'") -gt 5)
}
finally { try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { } }

Write-Host ''
Write-Host "Test-SiteRules: $script:pass passed, $script:fail failed"
exit $script:fail
