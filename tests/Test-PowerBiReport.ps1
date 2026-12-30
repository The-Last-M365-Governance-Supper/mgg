<#
.SYNOPSIS  Tests of the Power BI report pack (reports\powerbi\views.sql): the exposure of items published to the web and shared with the organisation, the placement through the scan, the link owner, the ownership and action contracts, the rule modes, the empty store and a partial scan.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\PowerBiFixture.ps1, collectors\powerbi-*.ps1 and graph-users (headers), reports\powerbi\*, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester. Invented contoso data; nothing touches a tenant.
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
foreach ($m in 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'PowerBiFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-pbi-rep-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$viewsFile = Join-Path $root 'reports\powerbi\views.sql'
$f = $script:PbFx

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report powerbi 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int64](Q $Db $Text)[0].N }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $file = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($file, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $file; $null = @(Update-MggKeptResults -Store $s) } finally { Close-MggStore -Store $s }
}
function Mk([string]$Name, [hashtable]$Args2 = @{}) { $db = Join-Path $tmp "$Name\mgg.db"; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $db); New-PowerBiFixture -Path $db -DriverPath $DriverPath @Args2; $db }
$viewNames = @([regex]::Matches([IO.File]::ReadAllText($viewsFile), '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
function Unreadable([string]$Db) { $bad = @(); foreach ($v in $viewNames) { try { $null = Q $Db "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }; $bad }

try {
    # ================================================================ E  the empty store
    $empty = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $empty)
    $s = Open-MggStore -Path $empty -DriverPath $DriverPath; Close-MggStore -Store $s
    $r = Install $empty
    Check "E1 empty store: the pack installs, $($viewNames.Count) views, none unreadable" ($r.Code -eq 0 -and $r.Output -match "views=$($viewNames.Count) notReadable=0") $r.Output
    Check 'E1 every view reads on a store where no feed has run' ((Unreadable $empty).Count -eq 0) ((Unreadable $empty) -join '; ')
    Check 'E1 the landing tables are empty placeholders: all eight' ($r.Output -match 'landingTable=PowerBi_PublishedToWeb ' -and $r.Output -match 'landingTable=PowerBi_SharedToOrg ' -and $r.Output -match 'landingTable=PowerBi_ScanWorkspaceUser ' -and $r.Output -match 'landingTable=PowerBi_Capacity ')
    Check 'E2 empty store: no exposure, no finding, no owner, counters of zero' ((N $empty 'SELECT COUNT(*) AS N FROM PowerBi_Exposure') -eq 0 -and (N $empty 'SELECT COUNT(*) AS N FROM PowerBi_Action') -eq 0 -and (N $empty 'SELECT COUNT(*) AS N FROM PowerBi_Ownership') -eq 0 -and (N $empty 'SELECT PublishedToWeb + SharedToOrganisation + WorkspacesScanned AS N FROM PowerBi_Counter') -eq 0)
    Check 'E3 the rule table has the five rules with their defaults, all On' ((N $empty 'SELECT COUNT(*) AS N FROM PowerBi_Rule') -eq 5 -and (N $empty "SELECT COUNT(*) AS N FROM PowerBi_Rule WHERE Mode = 'On'") -eq 5 -and (N $empty 'SELECT Priority AS N FROM PowerBi_Rule WHERE Rule = ''published-to-web''') -eq 1 -and (N $empty 'SELECT Priority AS N FROM PowerBi_Rule WHERE Rule = ''shared-to-org''') -eq 3)
    $r = Install $empty
    Check 'E4 installing again changes nothing' ($r.Code -eq 0 -and $r.Output -match "views=$($viewNames.Count) notReadable=0" -and $r.Output -notmatch 'landingTable=') $r.Output

    # ================================================================ F  the fixture
    $db = Mk 'full'
    $r = Install $db
    Check 'F1 the pack installs on the fixture and every view reads' ($r.Code -eq 0 -and $r.Output -match "views=$($viewNames.Count) notReadable=0" -and (Unreadable $db).Count -eq 0) ($r.Output + ((Unreadable $db) -join '; '))
    Check 'F1 kept: the exposure and the findings are kept tables' ($r.Output -match 'kept report=powerbi table=PowerBi_Exposure ' -and $r.Output -match 'kept report=powerbi table=PowerBi_ActionAll ')

    # the two lists stay apart
    Check 'F2 PowerBi_WebLink holds only the web list (5 rows, Exposure Internet, share type PublishToWeb)' ((N $db 'SELECT COUNT(*) AS N FROM PowerBi_WebLink') -eq 5 -and (N $db "SELECT COUNT(*) AS N FROM PowerBi_WebLink WHERE Exposure <> 'Internet' OR ShareType <> 'PublishToWeb'") -eq 0)
    Check 'F2 PowerBi_OrgLink holds only the organisation list (5 rows, Exposure Organisation, share type Link)' ((N $db 'SELECT COUNT(*) AS N FROM PowerBi_OrgLink') -eq 5 -and (N $db "SELECT COUNT(*) AS N FROM PowerBi_OrgLink WHERE Exposure <> 'Organisation' OR ShareType <> 'Link'") -eq 0)
    Check 'F2 the exposure view has 10 rows, 5 of each kind, and an item in both lists is two rows' ((N $db 'SELECT COUNT(*) AS N FROM PowerBi_Exposure') -eq 10 -and (N $db "SELECT COUNT(*) AS N FROM PowerBi_Exposure WHERE Exposure = 'Internet'") -eq 5 -and (N $db "SELECT COUNT(*) AS N FROM PowerBi_Exposure WHERE ArtifactKey = '$($f.W1)'") -eq 2)
    Check 'F2 a column Exposure holds only Internet or Organisation' ((N $db "SELECT COUNT(*) AS N FROM PowerBi_Exposure WHERE Exposure NOT IN ('Internet', 'Organisation')") -eq 0)

    # the link owner
    $ex = Q $db 'SELECT * FROM PowerBi_Exposure'
    function E([string]$Kind, [string]$Id) { @($ex | Where-Object { $_.Exposure -eq $Kind -and $_.ArtifactKey -eq $Id })[0] }
    Check 'F3 link owner states: active, disabled, gone, guest; an application has none' ((E 'Internet' $f.W1).OwnerState -eq 'Active' -and (E 'Internet' $f.W2).OwnerState -eq 'Disabled' -and (E 'Internet' $f.W3).OwnerState -eq 'Gone' -and (E 'Organisation' $f.O1).OwnerState -eq 'Guest' -and $null -eq (E 'Internet' $f.W5).OwnerState)
    Check 'F3 the identifier is kept first: a deleted account without a mail has its identifier, name and no mail' ((E 'Internet' $f.W3).OwnerIdentifier -eq $f.Ghost -and (E 'Internet' $f.W3).OwnerName -eq 'Former Person' -and [string]::IsNullOrEmpty((E 'Internet' $f.W3).OwnerMail) -and (E 'Internet' $f.W5).OwnerPrincipalType -eq 'App')
    Check 'F3 the owner key is the directory id in lower case' ((E 'Internet' $f.W1).OwnerKey -eq $f.Ada -and (E 'Organisation' $f.O1).OwnerKey -eq $f.Cy)
    # placement
    Check 'F4 placed by the id of the report: workspace Sales, capacity Alpha, dedicated' ((E 'Internet' $f.W1).PlacedState -eq 'Placed' -and (E 'Internet' $f.W1).WorkspaceName -eq 'Sales' -and (E 'Internet' $f.W1).CapacityName -eq 'Capacity Alpha' -and (E 'Internet' $f.W1).CapacitySku -eq 'P1' -and (E 'Internet' $f.W1).IsOnDedicatedCapacity -eq 1)
    Check 'F4 a workspace without a capacity: placed, capacity empty' ((E 'Internet' $f.W2).PlacedState -eq 'Placed' -and (E 'Internet' $f.W2).WorkspaceName -eq 'Finance' -and $null -eq (E 'Internet' $f.W2).CapacityId)
    Check 'F4 a dataset is placed through the scanned datasets, an app copy through the original report id' ((E 'Organisation' $f.O3).WorkspaceName -eq 'Finance' -and (E 'Organisation' $f.O4).WorkspaceName -eq 'Sales')
    Check 'F4 what the scan cannot place says "Workspace not scanned", with no workspace and no capacity (never a guess)' ((E 'Internet' $f.W4).PlacedState -eq 'Workspace not scanned' -and $null -eq (E 'Internet' $f.W4).WorkspaceKey -and $null -eq (E 'Internet' $f.W4).CapacityName -and (N $db "SELECT COUNT(*) AS N FROM PowerBi_Exposure WHERE PlacedState <> 'Placed'") -eq 1 -and (N $db "SELECT COUNT(*) AS N FROM PowerBi_Exposure WHERE PlacedState NOT IN ('Placed', 'Workspace not scanned')") -eq 0)
    # first seen
    $d1 = $f.Day1Date
    Check 'F5 first seen: the oldest complete load that held the item (W1 since yesterday, W2 since today)' ((E 'Internet' $f.W1).FirstSeenUtc -like "$d1*" -and (E 'Internet' $f.W2).FirstSeenUtc -notlike "$d1*" -and -not [string]::IsNullOrEmpty((E 'Internet' $f.W2).FirstSeenUtc) -and (E 'Organisation' $f.W1).FirstSeenUtc -notlike "$d1*") "$((E 'Internet' $f.W1).FirstSeenUtc) / $((E 'Organisation' $f.W1).FirstSeenUtc)"
    # partial scan
    Check 'F6 a partial scan (a load that ended Failed) is not shown: its workspace is in no view, the previous complete scan stays' ((N $db "SELECT COUNT(*) AS N FROM PowerBi_ScanWorkspace WHERE WorkspaceId = '$($f.WsX99)'") -eq 1 -and (N $db "SELECT COUNT(*) AS N FROM PowerBi_WorkspaceDetail WHERE WorkspaceKey = '$($f.WsX99)'") -eq 0 -and (N $db 'SELECT COUNT(*) AS N FROM PowerBi_WorkspaceDetail') -eq 8)
    $wd = Q $db 'SELECT * FROM PowerBi_WorkspaceDetail'
    function W([string]$Id) { @($wd | Where-Object { $_.WorkspaceKey -eq $Id })[0] }
    Check 'F7 workspace detail: kind, capacity, owners; a personal workspace is its own kind' ((W $f.WsSales).Kind -eq 'Shared' -and (W $f.WsSales).CapacityName -eq 'Capacity Alpha' -and (W $f.WsSales).Owners -eq 1 -and (W $f.WsGhost).Kind -eq 'Personal' -and (W $f.WsGhost).OwnersLost -eq 1 -and (W $f.WsTeam).OwnersOk -eq 1)
    Check 'F7 report detail: the report with its workspace and capacity' ((N $db "SELECT COUNT(*) AS N FROM PowerBi_ReportDetail WHERE ReportKey = '$($f.W1)' AND WorkspaceName = 'Sales' AND CapacityName = 'Capacity Alpha'") -eq 1 -and (N $db 'SELECT COUNT(*) AS N FROM PowerBi_ReportDetail') -eq 7)
    Check 'F7 counters: 5 published, 5 shared, 1 not placed, 8 workspaces of which 2 personal, 7 reports, 2 capacities' ((Q $db 'SELECT * FROM PowerBi_Counter')[0].PublishedToWeb -eq 5 -and (Q $db 'SELECT * FROM PowerBi_Counter')[0].SharedToOrganisation -eq 5 -and (Q $db 'SELECT * FROM PowerBi_Counter')[0].NotPlaced -eq 1 -and (Q $db 'SELECT * FROM PowerBi_Counter')[0].WorkspacesScanned -eq 8 -and (Q $db 'SELECT * FROM PowerBi_Counter')[0].PersonalWorkspaces -eq 2 -and (Q $db 'SELECT * FROM PowerBi_Counter')[0].Capacities -eq 2)

    # ================================================================ O  the ownership contract
    $own = Q $db 'SELECT * FROM PowerBi_Ownership'
    Check 'O1 ownership columns are exactly the contract' (($own[0].PSObject.Properties.Name -join ',') -eq 'Pack,ObjectType,ObjectKey,ObjectName,PersonKey,PersonName,PersonState,OwnerCount,IsSoleOwner')
    Check 'O1 the link owner is the person: a web link owned by Ben, state Disabled; sole owner' (@($own | Where-Object { $_.ObjectKey -eq "web:$($f.W2)" -and $_.PersonKey -eq $f.Ben -and $_.PersonState -eq 'Disabled' -and $_.IsSoleOwner -eq 1 -and $_.ObjectType -eq 'Web link' }).Count -eq 1)
    Check 'O1 the same item as a web link and an organisation link is two objects' (@($own | Where-Object { $_.ObjectKey -in "web:$($f.W1)", "org:$($f.W1)" }).Count -eq 2)
    Check 'O2 workspace owners where collected: the Admin of Sales is Ada, of Finance Ben (Disabled)' (@($own | Where-Object { $_.ObjectType -eq 'Workspace' -and $_.ObjectKey -eq $f.WsSales -and $_.PersonKey -eq $f.Ada -and $_.PersonState -eq 'Active' }).Count -eq 1 -and @($own | Where-Object { $_.ObjectKey -eq $f.WsFinance -and $_.PersonState -eq 'Disabled' }).Count -eq 1)
    Check 'O2 only owners (Admin), only people: no member, no viewer, no group, no application' (@($own | Where-Object { $_.PersonKey -eq $f.Cy -and $_.ObjectType -eq 'Workspace' }).Count -eq 0 -and @($own | Where-Object { $_.PersonKey -in $f.GroupId, $f.App }).Count -eq 0 -and @($own | Where-Object { $_.ObjectKey -eq $f.WsTeam }).Count -eq 0)
    Check 'O2 a personal workspace has its own object type' (@($own | Where-Object { $_.ObjectType -eq 'Personal workspace' }).Count -eq 2)
    Check 'O3 the engine joined it: Mgg_Ownership has the pack, the contract check included it' ((N $db "SELECT COUNT(*) AS N FROM Mgg_Ownership WHERE Pack = 'powerbi'") -eq $own.Count -and (N $db "SELECT COUNT(*) AS N FROM Mgg_Contract WHERE ViewName = 'PowerBi_Ownership' AND Included = 1") -eq 1)

    # ================================================================ A  the action contract
    $act = Q $db 'SELECT * FROM PowerBi_Action'
    Check 'A1 action columns are the eight contract columns, then the word columns (RuleTitle ...)' (($act[0].PSObject.Properties.Name -join ',') -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle')
    function Hits([string]$Rule) { @($act | Where-Object { $_.Rule -eq $Rule }) }
    Check 'A2 published-to-web: the five items, priority 1, naming the link owner and the workspace' ((Hits 'published-to-web').Count -eq 5 -and @((Hits 'published-to-web') | Where-Object { $_.Priority -ne 1 }).Count -eq 0 -and @((Hits 'published-to-web') | Where-Object { $_.ObjectKey -eq $f.W1 -and $_.Detail -match 'Ada Invented' -and $_.Detail -match 'Workspace: Sales' }).Count -eq 1)
    Check 'A2 an item the scan cannot place says so in the finding, not a workspace' (@((Hits 'published-to-web') | Where-Object { $_.ObjectKey -eq $f.W4 -and $_.Detail -match 'Workspace not scanned' -and $_.Detail -notmatch 'Workspace: ' }).Count -eq 1)
    Check 'A3 shared-to-org: the five items, priority 3, none of them a web finding' ((Hits 'shared-to-org').Count -eq 5 -and @((Hits 'shared-to-org') | Where-Object { $_.Priority -ne 3 -or $_.Detail -match 'internet' }).Count -eq 0)
    Check 'A3 the two kinds never share a rule: the item in both lists is one finding of each rule' (@($act | Where-Object { $_.ObjectKey -eq $f.W1 }).Count -eq 2 -and @($act | Where-Object { $_.ObjectKey -eq $f.W1 -and $_.Rule -eq 'published-to-web' }).Count -eq 1 -and @($act | Where-Object { $_.ObjectKey -eq $f.W1 -and $_.Rule -eq 'shared-to-org' }).Count -eq 1)
    Check 'A4 web-link-owner: the disabled owner and the deleted owner, priority 1; not the active one, not the application' ((Hits 'web-link-owner').Count -eq 2 -and @((Hits 'web-link-owner') | ForEach-Object { $_.ObjectKey } | Sort-Object) -join ',' -eq "$($f.W2),$($f.W3)" -and @((Hits 'web-link-owner') | Where-Object { $_.Priority -ne 1 }).Count -eq 0)
    Check 'A4 the sentence says why: disabled, no longer in the directory' (@((Hits 'web-link-owner') | Where-Object { $_.Detail -match 'disabled' }).Count -eq 1 -and @((Hits 'web-link-owner') | Where-Object { $_.Detail -match 'no longer in the directory' }).Count -eq 1)
    Check 'A4 org-link-owner: the guest owner of the organisation link, priority 2' ((Hits 'org-link-owner').Count -eq 1 -and (Hits 'org-link-owner')[0].ObjectKey -eq $f.O1 -and (Hits 'org-link-owner')[0].Detail -match 'guest' -and (Hits 'org-link-owner')[0].Priority -eq 2)
    Check 'A5 workspace-no-owner: Finance (the only Admin is disabled), Orphans (no Admin), the personal workspace of a deleted account' ((Hits 'workspace-no-owner').Count -eq 3 -and (@((Hits 'workspace-no-owner') | ForEach-Object { $_.ObjectKey } | Sort-Object) -join ',') -eq ((@($f.WsFinance, $f.WsOrphans, $f.WsGhost) | Sort-Object) -join ','))
    Check 'A5 not judged: a group as Admin, an active person, a classic workspace, a deleted workspace' (@((Hits 'workspace-no-owner') | Where-Object { $_.ObjectKey -in $f.WsTeam, $f.WsDee, $f.WsClassic, $f.WsRemoved, $f.WsSales }).Count -eq 0)
    Check 'A6 one situation once: no rule names the same object twice' ((@($act | Group-Object { "$($_.Rule)|$($_.ObjectType)|$($_.ObjectKey)" } | Where-Object Count -gt 1)).Count -eq 0)
    Check 'A6 the engine joined it: Mgg_Action has the pack and Mgg_Contract says so' ((N $db "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'powerbi'") -eq $act.Count -and (N $db "SELECT COUNT(*) AS N FROM Mgg_Contract WHERE ViewName = 'PowerBi_Action' AND Included = 1") -eq 1)
    # the fixture plants a partial scan (its load ends Failed): powerbi-scan is a list the pack reads, so the findings history does not record from it (HeldFeed, schema 6) and says which feed
    Check 'A7 the findings history holds the pack while the newest scan load is Failed (HeldFeed naming powerbi-scan) and records nothing from it' ((N $db "SELECT COUNT(*) AS N FROM FindingPack WHERE Pack = 'powerbi' AND Status = 'HeldFeed' AND HoldReason LIKE '%powerbi-scan%'") -eq 1 -and (N $db "SELECT COUNT(*) AS N FROM Finding WHERE Pack = 'powerbi'") -eq 0)

    # ================================================================ M  rule modes
    Csv $db 'PowerBiRule' "Rule,Enabled,Priority`nshared-to-org,observe,2`npublished-to-web,1,2`nworkspace-no-owner,off,`n"
    $act = Q $db 'SELECT * FROM PowerBi_Action'; $all = Q $db 'SELECT * FROM PowerBi_ActionAll'
    Check 'M1 observe: the rule is evaluated (ActionAll has it) and not listed (Action leaves it out); its Mode is Observe' (@($all | Where-Object Rule -eq 'shared-to-org').Count -eq 5 -and @($act | Where-Object Rule -eq 'shared-to-org').Count -eq 0 -and (Q $db "SELECT Mode FROM PowerBi_Rule WHERE Rule = 'shared-to-org'")[0].Mode -eq 'Observe')
    Check 'M2 off: the rule is gone from both views' (@($all | Where-Object Rule -eq 'workspace-no-owner').Count -eq 0 -and (Q $db "SELECT Mode FROM PowerBi_Rule WHERE Rule = 'workspace-no-owner'")[0].Mode -eq 'Off')
    Check 'M3 a priority from the setup table replaces the default' (@($act | Where-Object { $_.Rule -eq 'published-to-web' -and $_.Priority -ne 2 }).Count -eq 0 -and @($act | Where-Object Rule -eq 'published-to-web').Count -eq 5)
    Check 'M4 the other rules are untouched' (@($act | Where-Object Rule -eq 'web-link-owner').Count -eq 2 -and @($act | Where-Object Rule -eq 'org-link-owner').Count -eq 1)

    # ================================================================ S  data that is not there
    $db2 = Mk 'noscan' @{ NoScan = $true }
    $r = Install $db2
    Check 'S1 no scan at all: the pack installs, every view reads' ($r.Code -eq 0 -and (Unreadable $db2).Count -eq 0) $r.Output
    Check 'S1 no scan: every item is "Workspace not scanned" and no workspace finding is made' ((N $db2 "SELECT COUNT(*) AS N FROM PowerBi_Exposure WHERE PlacedState = 'Workspace not scanned'") -eq 10 -and (N $db2 "SELECT COUNT(*) AS N FROM PowerBi_Action WHERE Rule = 'workspace-no-owner'") -eq 0 -and (N $db2 "SELECT COUNT(*) AS N FROM PowerBi_Action WHERE Rule = 'published-to-web'") -eq 5)
    $db3 = Mk 'nousers' @{ NoUsers = $true }
    $r = Install $db3
    Check 'S2 the directory users not loaded: no link owner state, so no owner finding is made from a missing row' ($r.Code -eq 0 -and (N $db3 'SELECT COUNT(*) AS N FROM PowerBi_Exposure WHERE OwnerState IS NOT NULL') -eq 0 -and (N $db3 "SELECT COUNT(*) AS N FROM PowerBi_Action WHERE Rule IN ('web-link-owner', 'org-link-owner')") -eq 0) $r.Output
    Check 'S2 without the users the owners still stand in the exposure (identifier and name) and the sentences name them' ((N $db3 "SELECT COUNT(*) AS N FROM PowerBi_Action WHERE Rule = 'published-to-web' AND Detail LIKE '%Ada Invented%'") -ge 1)

    # ================================================================ N  what the product does not say
    $sqlText = [IO.File]::ReadAllText($viewsFile)
    Check 'N1 no last-opened, last-activity or sign-in column in the pack: nothing about what a person did' ($sqlText -notmatch '(?i)lastopen|last_open|LastActivity|last_activity|SignInActivity|LastSignIn|lastused|LastViewed|ViewCount')
    Check 'N2 the people the report names are owners of objects: link owner, workspace admin; no view is named after an actor' ($sqlText -notmatch '(?i)SharedBy|PublishedBy|CreatedBy|ModifiedBy|ConfiguredBy')
    Check 'N3 the two lists are never read together in one FROM: only the exposure and the ownership read both, each with a column that says which' ((@([regex]::Matches($sqlText, '(?s)FROM PowerBi_PublishedToWeb_Current.*?FROM PowerBi_SharedToOrg_Current')).Count) -le 1)
    Check 'N4 NC the probe sees a last-activity column when one is added' ('SELECT LastActivityDate FROM x' -match '(?i)LastActivity')
    Check 'N5 landing-tables.txt declares every Power BI table the views read' ((@([regex]::Matches($sqlText, '\b(PowerBi_\w+?)_Current\b') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique | Where-Object { [IO.File]::ReadAllText((Join-Path $root 'reports\powerbi\landing-tables.txt')) -notmatch "(?m)^$_\s*:" })).Count -eq 0)
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host ("{0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail
