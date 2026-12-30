<#
.SYNOPSIS  Times the group-based licensing views (Licence_Reconcile, Licence_GroupHistory, Licence_Projection, Licence_Seat with entity, Licence_Person, Licence_Action) on an invented store:
           200,000 users, 500,000 assignments, 300 licensing groups, 30 loads of history (the user licences and the group members are written for every load).
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, reports\licences, the SQLite driver in lib\sqlite.
WRITES: a temporary database under $env:TEMP (about 3 GB), removed at the end. Takes several minutes. Prints seconds.
#>
[CmdletBinding()]
param([string]$DriverPath, [int]$Users = 200000, [int]$Assignments = 500000, [int]$Groups = 300, [int]$Loads = 30)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-licbench-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmp
$db = Join-Path $tmp 'mgg.db'
function T([string]$What, [scriptblock]$Do) { $sw = [Diagnostics.Stopwatch]::StartNew(); $r = & $Do; Write-Host ('{0,-58} {1,8:N1} s' -f $What, $sw.Elapsed.TotalSeconds); $r }
function Row($rows) { , ([System.Collections.IDictionary[]]@($rows)) }
try {
    $now = [datetime]::UtcNow.AddHours(-2)
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        Register-MggFeed -Store $s -Name 'graph-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_License'
        Register-MggFeed -Store $s -Name 'graph-user-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_UserLicense'
        Register-MggFeed -Store $s -Name 'graph-licensing-groups' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_LicensingGroup', 'Entra_LicensingGroupLicense', 'Entra_LicensingGroupMember'
        Register-MggFeed -Store $s -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_User'
        # one seed row per table creates it with its columns and indexes; the bulk rows are written with SQL below
        function Land1($Feed, $Tables, $When) {
            $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $When
            foreach ($t in $Tables.Keys) { $null = Write-MggRows -Store $s -Table $t -Rows (Row $Tables[$t]) -LoadId $id -NowUtc $When }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $When.AddMinutes(5)
            $null = Update-MggCurrentView -Store $s -Feed $Feed
            $id
        }
        $sku = 'aaaaaaaa-0000-0000-0000-000000000001'
        $ids = @{}
        for ($i = 0; $i -lt $Loads; $i++) {
            $w = $now.AddDays(-($Loads - 1 - $i))
            $ids["l$i"] = Land1 'graph-licenses' @{ Entra_License = @([ordered]@{ skuId = $sku; skuPartNumber = 'BENCH'; capabilityStatus = 'Enabled'; appliesTo = 'User'; prepaidUnits = '{"enabled":1000000,"warning":0,"suspended":0,"lockedOut":0}'; consumedUnits = 1; servicePlans = '[]' }) } $w
            $ids["u$i"] = Land1 'graph-user-licenses' @{ Entra_UserLicense = @([ordered]@{ UserId = 'x'; UserPrincipalName = 'x'; SkuId = $sku; AssignedByGroup = $null; State = 'Active'; Error = $null; LastUpdatedDateTime = $null; DisabledPlans = '' }) } $w.AddMinutes(10)
            $ids["g$i"] = Land1 'graph-licensing-groups' @{ Entra_LicensingGroup = @([ordered]@{ GroupId = 'x'; DisplayName = 'x'; Criteria = ''; GroupTypes = ''; MembershipRule = $null; LicenseProcessingState = 'ProcessingComplete'; OnPremisesSyncEnabled = $null })
                                                                Entra_LicensingGroupLicense = @([ordered]@{ GroupId = 'x'; SkuId = $sku; DisabledPlans = '' }); Entra_LicensingGroupMember = @([ordered]@{ GroupId = 'x'; MemberId = 'x'; ODataType = '#microsoft.graph.user' }) } $w.AddMinutes(20)
        }
        $null = Land1 'graph-users' @{ Entra_User = @([ordered]@{ Id = 'x'; UserPrincipalName = 'x'; DisplayName = 'x'; Department = 'x'; UserType = 'Member'; AccountEnabled = 1 }) } $now
    } finally { Close-MggStore -Store $s }
    # bulk rows by SQL: users u0..u(N-1); 20 SKUs (300 of the groups give one SKU each, round robin); a user holds 2.5 assignments on average, 85 percent through a group of the SKU
    $sql = [System.Collections.Generic.List[string]]::new()
    $sql.Add("DELETE FROM Entra_License; DELETE FROM Entra_UserLicense; DELETE FROM Entra_LicensingGroup; DELETE FROM Entra_LicensingGroupLicense; DELETE FROM Entra_LicensingGroupMember; DELETE FROM Entra_User;")
    $sql.Add("CREATE TEMP TABLE n AS WITH RECURSIVE c(i) AS (SELECT 0 UNION ALL SELECT i + 1 FROM c WHERE i < $($Users - 1)) SELECT i FROM c;")
    $sql.Add("INSERT INTO Entra_User (_LoadId, _ItemKey, _CollectedUtc, Id, UserPrincipalName, DisplayName, Department, UserType, AccountEnabled) SELECT (SELECT MAX(LoadId) FROM Load WHERE Feed = 'graph-users'), 'u' || i, '2026-01-01', 'u' || i, 'u' || i || '@contoso.com', 'User ' || i, 'D' || (i % 20), 'Member', CASE WHEN i % 25 = 0 THEN 0 ELSE 1 END FROM n;")
    $sql.Add("CREATE TEMP TABLE a AS SELECT i AS u, 'aaaaaaaa-0000-0000-0000-' || printf('%012d', 1 + (i + k) % 20) AS sku, CASE WHEN (i * 7 + k) % 100 < 85 THEN 'bbbbbbbb-0000-0000-0000-' || printf('%012d', 1 + ((i + k) % 20) * 15 + (i % 15)) END AS g, CASE WHEN i % 997 = 0 THEN 'Error' ELSE 'Active' END AS st FROM n JOIN (SELECT 0 AS k UNION ALL SELECT 1 UNION ALL SELECT 2) WHERE (i + k) % 6 <> 5;")
    foreach ($i in 0..($Loads - 1)) {
        $lu = $ids["u$i"]; $lg = $ids["g$i"]; $ll = $ids["l$i"]
        $sql.Add("INSERT INTO Entra_License (_LoadId, _ItemKey, _CollectedUtc, skuId, skuPartNumber, capabilityStatus, appliesTo, prepaidUnits, consumedUnits, servicePlans) WITH RECURSIVE c(k) AS (SELECT 1 UNION ALL SELECT k + 1 FROM c WHERE k < 20) SELECT $ll, 's' || k, '2026-01-01', 'aaaaaaaa-0000-0000-0000-' || printf('%012d', k), 'BENCH_' || k, 'Enabled', 'User', '{""enabled"":' || ($Assignments / 20 + 1000) || ',""warning"":0,""suspended"":0,""lockedOut"":0}', ($Assignments / 20) * (100 + $i) / (100 + $Loads) , '[]' FROM c;")
        $sql.Add("INSERT INTO Entra_UserLicense (_LoadId, _ItemKey, _CollectedUtc, UserId, UserPrincipalName, SkuId, AssignedByGroup, State, Error, LastUpdatedDateTime, DisabledPlans) SELECT $lu, u || sku, '2026-01-01', 'u' || u, 'u' || u || '@contoso.com', sku, g, st, CASE WHEN st = 'Error' THEN 'CountViolation' END, '2026-01-01', '' FROM a;")
        $sql.Add("INSERT INTO Entra_LicensingGroup (_LoadId, _ItemKey, _CollectedUtc, GroupId, DisplayName, Criteria, GroupTypes, MembershipRule, LicenseProcessingState, OnPremisesSyncEnabled) WITH RECURSIVE c(k) AS (SELECT 1 UNION ALL SELECT k + 1 FROM c WHERE k < $Groups) SELECT $lg, 'g' || k, '2026-01-01', 'bbbbbbbb-0000-0000-0000-' || printf('%012d', k), 'LIC-' || k, '', '', NULL, 'ProcessingComplete', NULL FROM c;")
        $sql.Add("INSERT INTO Entra_LicensingGroupLicense (_LoadId, _ItemKey, _CollectedUtc, GroupId, SkuId, DisabledPlans) WITH RECURSIVE c(k) AS (SELECT 1 UNION ALL SELECT k + 1 FROM c WHERE k < $Groups) SELECT $lg, 'g' || k, '2026-01-01', 'bbbbbbbb-0000-0000-0000-' || printf('%012d', k), 'aaaaaaaa-0000-0000-0000-' || printf('%012d', 1 + (k - 1) / 15), '' FROM c;")
        $sql.Add("INSERT INTO Entra_LicensingGroupMember (_LoadId, _ItemKey, _CollectedUtc, GroupId, MemberId, ODataType) SELECT $lg, g || u, '2026-01-01', g, 'u' || u, '#microsoft.graph.user' FROM a WHERE g IS NOT NULL AND u % 11 <> 0;")
    }
    # the indexes the collectors declare (collectors\graph-*.ps1, 'indexes:'): a real store has them
    foreach ($ix in @(@('Entra_User', 'Id'), @('Entra_UserLicense', 'UserId'), @('Entra_LicensingGroupLicense', 'GroupId'), @('Entra_LicensingGroupLicense', 'SkuId'), @('Entra_LicensingGroupMember', 'GroupId'), @('Entra_LicensingGroupMember', 'MemberId'))) {
        $sql.Add(('CREATE INDEX IF NOT EXISTS IX_{0}_Key_{1} ON {0} ("{1}" COLLATE NOCASE, "_LoadId");' -f $ix[0], $ix[1]))      # as the engine builds them (Get-MggIndexSql)
    }
    foreach ($tb in 'Entra_User', 'Entra_UserLicense', 'Entra_LicensingGroupLicense', 'Entra_LicensingGroupMember', 'Entra_License', 'Load') { $sql.Add("ANALYZE `"$tb`";") }      # as the engine does after it builds an index
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        $null = T "write the invented store ($Users users, $Loads loads)" { foreach ($q in $sql) { $null = Invoke-MggNonQuery -Store $s -Sql $q } }
        $r = Invoke-MggQuery -Store $s -Sql 'SELECT (SELECT COUNT(*) FROM Entra_UserLicense) AS UL, (SELECT COUNT(*) FROM Entra_LicensingGroupMember) AS GM, (SELECT COUNT(*) FROM a) AS A'
        Write-Host ("rows: user licences (all loads) {0}, group members (all loads) {1}, assignments per load {2}" -f $r[0].UL, $r[0].GM, $r[0].A)
    } finally { Close-MggStore -Store $s }
    $cfg = Join-Path $tmp 'mgg.json'
    @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $null = T 'install the licences report (views, no kept build yet)' { & pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $cfg -Report licences 2>&1 | Out-String }
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        foreach ($n in 'Licence_Assignment', 'Licence_Group', 'Licence_Demand', 'Licence_Reconcile', 'Licence_GroupHistory', 'Licence_Reclaim', 'Licence_ReclaimCost', 'Licence_Seat', 'Licence_Person', 'Licence_Action') {
            $res = T "build kept $n" { @(Update-MggKeptResults -Store $s -Report licences -Name $n -Force) }
            Write-Host ('    ' + (($res | ForEach-Object { "$($_.Name) $($_.Result) rows=$($_.Rows)" }) -join '; '))
        }
        foreach ($v in 'Licence_Reconcile', 'Licence_GroupHistory', 'Licence_Projection', 'Licence_Product', 'Licence_Person', 'Licence_ActionEntity', 'Licence_Seat') {
            $null = T "read $v (count)" { Invoke-MggQuery -Store $s -Sql "SELECT COUNT(*) AS N FROM $v" }
        }
    } finally { Close-MggStore -Store $s }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
