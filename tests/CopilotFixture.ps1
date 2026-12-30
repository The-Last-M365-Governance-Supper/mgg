# CopilotFixture.ps1 - the fixture of tests\Test-CopilotPack.ps1 and tests\Test-CopilotDashboards.ps1 (dot-sourced; needs $root, $DriverPath and Mgg.Store + Mgg.Materialize imported).
# Invented rows only (contoso.example). A temporary reports folder holds the Copilot pack as shipped, the licences pack as views only (only the tests that compare the copies in the Copilot pack with it install it),
# a stand-in entity pack (Fx_ObjectEntity: the entity is the department) and the engine's setup tables. The report is dated 2026-12-10 and was collected on 2026-12-14.
# Seats: Finance f1..f6 and f8 (7 seats: used 3 days before, used 30 days before, 31 days before, never, no row in the report, upper-case name in the report, never but protected), Legal l1 (used) and l2 (never),
# Sales b1 (Copilot Business, USD, 70 days before) and x1 (Copilot Extra, never); r1 holds no licence, r2 only Copilot Studio, e3 only Microsoft 365 E3 (these three are not seats).
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-copilot-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$reports = Join-Path $tmp 'reports'
$null = New-Item -ItemType Directory -Force -Path $reports
$installer = Join-Path $root 'src\Install-MggReport.ps1'
function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
function Land($s, [string]$Feed, [hashtable]$Tables, [datetime]$When) {
    $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $When
    foreach ($t in $Tables.Keys) { if (@($Tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $Tables[$t]) -LoadId $id -NowUtc $When } }
    $script:KeptDirty = $true
    Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $When.AddMinutes(5)
    $null = Update-MggCurrentView -Store $s -Feed $Feed
    $null = Sync-MggIndexes -Store $s -Feed $Feed -Analyze                      # the join-key index the collector's header declares
}
# Copilot_Seat is a kept table (reports\copilot\kept.txt): a snapshot rebuilt by the installer's -RefreshKept. A test that lands rows or loads a setup file sets the dirty flag; the next read rebuilds the snapshot first.
$script:KeptDirty = $false
function Update-KeptSeat([string]$Db) {
    $script:KeptDirty = $false
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    if (-not (Test-Path -LiteralPath $cfg)) { return }
    $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly
    try { $kept = @(Invoke-MggQuery -Store $st -Sql "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'Copilot_Seat'").Count -gt 0 } finally { Close-MggStore -Store $st }
    if ($kept) { $null = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report copilot -RefreshKept 2>&1 }
}
function QOn([string]$Db, [string]$Text) { if ($script:KeptDirty) { Update-KeptSeat $Db }; $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text) } finally { Close-MggStore -Store $st } }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $st = Open-MggStore -Path $Db -DriverPath $DriverPath
    try { $null = Mgg.Materialize\Import-MggSetupTable -Store $st -Path $f; $script:KeptDirty = $true } finally { Close-MggStore -Store $st }
}
function Install([string]$Db, [string[]]$Pack) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $reports } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $out = ''; $code = 0
    foreach ($p in $Pack) { $out += (& pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $p 2>&1 | Out-String); if ($LASTEXITCODE -ne 0) { $code = $LASTEXITCODE } }
    [pscustomobject]@{ Code = $code; Output = $out }
}
function Cells($rows, [string[]]$f) { (@($rows | ForEach-Object { $o = $_; ($f | ForEach-Object { [string]$o.$_ }) -join ':' }) -join ',') }
function One([string]$Db, [string]$Sql) { $r = QOn $Db $Sql; if ($r.Count -gt 0) { $r[0] } }
function Verdict([string]$Db) { [string](One $Db 'SELECT Sentence FROM Copilot_Verdict').Sentence }
function Setting([string]$Db, [string]$Text) { Csv $Db 'CopilotSetting' ("Setting,Value`r`n" + $Text) }

# ------------------------------------------------------------ the temporary reports folder: licences as views only, copilot as shipped, a stand-in entity pack, the engine's setup tables
foreach ($d in 'licences', 'copilot', 'fx', 'engine', 'home') { $null = New-Item -ItemType Directory -Force -Path (Join-Path $reports $d) }
foreach ($f in 'views.sql', 'landing-tables.txt', 'setup-tables.txt') { Copy-Item -LiteralPath (Join-Path $root "reports\licences\$f") -Destination (Join-Path $reports "licences\$f") }
Copy-Item -Path (Join-Path $root 'reports\copilot\*') -Destination (Join-Path $reports 'copilot') -Recurse
Copy-Item -Path (Join-Path $root 'reports\engine\*') -Destination (Join-Path $reports 'engine') -Recurse
# the home report is in this reports folder because the installer puts it in after any pack (it holds the basis tables every tile asks); the test does not install it
Copy-Item -Path (Join-Path $root 'reports\home\*') -Destination (Join-Path $reports 'home') -Recurse
[IO.File]::WriteAllText((Join-Path $reports 'fx\views.sql'), "DROP VIEW IF EXISTS Fx_ObjectEntity;`nCREATE VIEW Fx_ObjectEntity AS SELECT 'fx' AS Pack, 'User' AS ObjectType, lower(Id) AS ObjectKey, DisplayName AS ObjectName, Department AS Entity, '(no group)' AS EntityGroup, '1 Set explicitly' AS Confidence, 'test' AS Source, '' AS Detail FROM Entra_User_Current WHERE Department IS NOT NULL;`n")
[IO.File]::WriteAllText((Join-Path $reports 'fx\landing-tables.txt'), "Entra_User: Id, UserPrincipalName, DisplayName, Department, UserType, AccountEnabled`n")

# ------------------------------------------------------------ the fixture
$refresh = '2026-12-10'; $collected = [datetime]::new(2026, 12, 14, 8, 0, 0, [DateTimeKind]::Utc)
$skuM = 'aaaaaaaa-0000-0000-0000-000000000001'; $skuB = 'aaaaaaaa-0000-0000-0000-000000000002'; $skuX = 'aaaaaaaa-0000-0000-0000-000000000003'; $skuS = 'aaaaaaaa-0000-0000-0000-000000000004'; $skuE3 = 'aaaaaaaa-0000-0000-0000-000000000005'
function Sku($id, $part, $enabled, $consumed) { [ordered]@{ skuId = $id; skuPartNumber = $part; capabilityStatus = 'Enabled'; appliesTo = 'User'; prepaidUnits = "{`"enabled`":$enabled,`"warning`":0,`"suspended`":0,`"lockedOut`":0}"; consumedUnits = $consumed; servicePlans = '[]' } }
function UL($user, $upn, $sku) { [ordered]@{ UserId = $user; UserPrincipalName = $upn; SkuId = $sku; AssignedByGroup = $null; State = 'Active'; Error = $null; LastUpdatedDateTime = '2026-12-01T00:00:00Z'; DisabledPlans = '' } }
function User($id, $upn, $dept) { [ordered]@{ Id = $id; UserPrincipalName = $upn; DisplayName = "Name of $upn"; Department = $dept; UserType = 'Member'; AccountEnabled = 1 } }
$uid = @{}; $n = 0
foreach ($k in 'f1', 'f2', 'f3', 'f4', 'f5', 'f6', 'f8', 'l1', 'l2', 'b1', 'x1', 'r1', 'r2', 'e3') { $n++; $uid[$k] = 'cccccccc-0000-0000-0000-{0:D12}' -f $n }
function Upn($k) { "$k@contoso.example" }
$dept = @{ f1 = 'Finance'; f2 = 'Finance'; f3 = 'Finance'; f4 = 'Finance'; f5 = 'Finance'; f6 = 'Finance'; f8 = 'Finance'; l1 = 'Legal'; l2 = 'Legal'; b1 = 'Sales'; x1 = 'Sales'; r1 = 'Research'; r2 = 'Marketing'; e3 = 'Research' }
$detailCols = 'Report Refresh Date', 'User Principal Name', 'Display Name', 'Report Period', 'Prompts submitted for all apps', 'Prompts submitted for Copilot Chat (work)', 'Prompts submitted for Copilot Chat (web)', 'Active Usage Days for all apps', 'Last Activity Date',
    'Copilot Chat Last Activity Date', 'Microsoft Teams Copilot Last Activity Date', 'Word Copilot Last Activity Date', 'Excel Copilot Last Activity Date', 'PowerPoint Copilot Last Activity Date', 'Outlook Copilot Last Activity Date',
    'OneNote Copilot Last Activity Date', 'Loop Copilot Last Activity Date', 'Copilot Chat (work) Last Activity Date', 'Copilot Chat (web) Last Activity Date', 'Microsoft 365 Copilot Last Activity Date', 'Edge Last Activity Date'
function Col([string]$Raw) { $Raw -replace '[^A-Za-z0-9_]', '_' }
function Rep([string]$Upn, [string]$Name, [string]$Last, $Apps = @{}, [string]$Refresh = $refresh, [string]$Prompts = '0') {
    $r = [ordered]@{}; foreach ($c in $detailCols) { $r[(Col $c)] = '' }
    $r[(Col 'Report Refresh Date')] = $Refresh; $r[(Col 'User Principal Name')] = $Upn; $r[(Col 'Display Name')] = $Name; $r[(Col 'Report Period')] = '180'
    $r[(Col 'Prompts submitted for all apps')] = $Prompts; $r[(Col 'Active Usage Days for all apps')] = $(if ($Last) { '9' } else { '0' }); $r[(Col 'Last Activity Date')] = $Last
    foreach ($k in $Apps.Keys) { $r[(Col "$k Last Activity Date")] = $Apps[$k] }
    $r
}
$apps = 'Any App', 'Microsoft Teams', 'Word', 'Excel', 'PowerPoint', 'Outlook', 'OneNote', 'Loop', 'Copilot Chat', 'Edge', 'Microsoft 365 Copilot'
function SummaryRow([hashtable]$Active = @{}, [string]$Refresh = $refresh) {
    $r = [ordered]@{}; $r[(Col 'Report Refresh Date')] = $Refresh; $r[(Col 'Report Period')] = '180'
    foreach ($a in $apps) { $r[(Col "$a Enabled Users")] = '12'; $r[(Col "$a Active Users")] = $(if ($Active.ContainsKey($a)) { [string]$Active[$a] } else { '0' }) }
    $r[(Col 'Total Prompts Submitted')] = '777'; $r
}
function TrendRows([int]$Enabled, [string]$Refresh = $refresh) {
    foreach ($d in 8, 9, 10) { $r = [ordered]@{}; $r[(Col 'Report Refresh Date')] = $Refresh; $r[(Col 'Report Date')] = "2026-12-0$d".Replace('2026-12-010', '2026-12-10'); $r[(Col 'Report Period')] = '180'
        foreach ($a in $apps) { $r[(Col "$a Enabled Users")] = [string]$Enabled; $r[(Col "$a Active Users")] = [string]($Enabled - 2) }; $r }
}
function Detail-Rows { @(
    (Rep (Upn 'f1') 'F One' '2026-12-07' @{ 'Word Copilot' = '2026-12-07'; 'Microsoft Teams Copilot' = '2026-11-20' } $refresh '120'),
    (Rep (Upn 'f2') 'F Two' '2026-11-10' @{ 'Word Copilot' = '2026-11-10' }),
    (Rep (Upn 'f3') 'F Three' '2026-11-09' @{ 'Word Copilot' = '2026-11-09' }),
    (Rep (Upn 'f4') 'F Four' ''),
    (Rep ((Upn 'f6')).ToUpperInvariant() 'F Six' '2026-12-10' @{ 'Outlook Copilot' = '2026-12-10' }),
    (Rep (Upn 'f8') 'F Eight' ''),
    (Rep (Upn 'l1') 'L One' '2026-12-09' @{ 'Microsoft Teams Copilot' = '2026-12-09' }),
    (Rep (Upn 'l2') 'L Two' ''),
    (Rep (Upn 'b1') 'B One' '2026-10-01' @{ 'Excel Copilot' = '2026-10-01' }),
    (Rep (Upn 'x1') 'X One' ''),
    (Rep (Upn 'r1') 'R One' '2026-12-04' @{ 'Edge' = '2026-12-04' }),
    (Rep (Upn 'r2') 'R Two' '2026-12-06' @{ 'Loop Copilot' = '2026-12-06' })) }
function Land-All($s, [datetime]$When) {
    Land $s 'graph-report-copilot-usage-user-detail' @{ Report_CopilotUsageUserDetail = (Detail-Rows) } $When
    Land $s 'graph-report-copilot-user-count-summary' @{ Report_CopilotUserCountSummary = @(, (SummaryRow @{ 'Any App' = 11; 'Word' = 4; 'Microsoft Teams' = 2; 'Excel' = 1; 'Outlook' = 1 })) } $When
    Land $s 'graph-report-copilot-user-count-trend' @{ Report_CopilotUserCountTrend = @(TrendRows 12) } $When
}
function New-Store([string]$Path, [switch]$Seats, [switch]$Report) {
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $when = [datetime]::UtcNow.AddHours(-2)
        Register-MggFeed -Store $s -Name 'graph-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_License'
        Register-MggFeed -Store $s -Name 'graph-user-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_UserLicense'
        Register-MggFeed -Store $s -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_User'
        Register-MggFeed -Store $s -Name 'graph-report-copilot-usage-user-detail' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Report_CopilotUsageUserDetail' -Indexes (Read-MggCollectorFile -Path (Join-Path $root 'collectors\graph-report-copilot-usage-user-detail.ps1')).Indexes
        Register-MggFeed -Store $s -Name 'graph-report-copilot-user-count-summary' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Report_CopilotUserCountSummary'
        Register-MggFeed -Store $s -Name 'graph-report-copilot-user-count-trend' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Report_CopilotUserCountTrend'
        if ($Seats) {
            $m = 'f1', 'f2', 'f3', 'f4', 'f5', 'f6', 'f8', 'l1', 'l2'
            Land $s 'graph-licenses' @{ Entra_License = @((Sku $skuM 'M365_COPILOT' 20 $m.Count), (Sku $skuB 'COPILOT_BIZ' 5 1), (Sku $skuX 'COPILOT_EXTRA' 5 1), (Sku $skuS 'COPILOT_STUDIO' 5 1), (Sku $skuE3 'SPE_E3' 50 1)) } $when
            $ul = @(); foreach ($k in $m) { $ul += (UL $uid[$k] (Upn $k) $skuM) }
            $ul += (UL $uid['b1'] (Upn 'b1') $skuB); $ul += (UL $uid['x1'] (Upn 'x1') $skuX); $ul += (UL $uid['r2'] (Upn 'r2') $skuS); $ul += (UL $uid['e3'] (Upn 'e3') $skuE3)
            Land $s 'graph-user-licenses' @{ Entra_UserLicense = $ul } $when
            Land $s 'graph-users' @{ Entra_User = @(foreach ($k in $uid.Keys) { User $uid[$k] (Upn $k) $dept[$k] }) } $when
        }
        if ($Report) { Land-All $s $collected }
    } finally { Close-MggStore -Store $s }
}
$price = "SkuPartNumber,YearlyPrice,Currency,ValidFrom`r`nM365_COPILOT,360,EUR,`r`nCOPILOT_BIZ,100,USD,`r`nCOPILOT_EXTRA,50,EUR,`r`n"
$names = "SkuPartNumber,ProductName`r`nM365_COPILOT,Microsoft 365 Copilot`r`nCOPILOT_BIZ,Copilot Business`r`nCOPILOT_EXTRA,Copilot Extra`r`nCOPILOT_STUDIO,Microsoft Copilot Studio`r`n"
$dnd = "Kind,Value,Scope,RequestedByEntity,Reason,Reference,DecidedBy,DecidedOn,ReviewOn`r`nUserPrincipalName,F8@contoso.example,Licence,Finance,Shared seat for demos,REQ-8,A. Example,2026-11-01,2027-11-01`r`n"

