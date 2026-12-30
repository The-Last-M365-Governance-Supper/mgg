# EntityFixture.ps1 - dot-sourced by Test-Entity.ps1 and Bench-Entity.ps1: lands invented contoso rows in the landing tables the entity dimension reads
# (Entra_User, Entra_Group, Entra_GroupMember, Entra_GroupOwner), through the same engine calls the collectors use. No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'EntityFixture.ps1')
#   New-EntityStore -Path <db> -DriverPath <dir> -Users <rows> -Groups <rows> -Members <rows> -Owners <rows>
#
# Rows are the short forms made by Ent-User, Ent-Group, Ent-Member and Ent-Owner below (ordered dictionaries with the landed column names).
function Ent-Id([string]$Prefix, [int]$N) { '{0}0000000-0000-0000-0000-{1:D12}' -f $Prefix, $N }
function Ent-User([string]$Id, [string]$Upn, [string]$Name, [string]$Dept, [string]$Type = 'Member', [string]$Mail = $null, [int]$Enabled = 1, [hashtable]$More = @{}) {
    $r = [ordered]@{ Id = $Id; UserPrincipalName = $Upn; DisplayName = $Name; Mail = $Mail; UserType = $Type; AccountEnabled = $Enabled; Department = $Dept; CompanyName = 'Contoso'
                     CreatedDateTime = '2024-01-01T00:00:00Z'; ExternalUserState = $null; ExternalUserStateChangeDateTime = $null }
    foreach ($c in @('JobTitle', 'OfficeLocation', 'City', 'Country', 'UsageLocation', 'EmployeeType', 'ManagerId', 'ManagerUserPrincipalName', 'ManagerDisplayName', 'ManagerMail', 'EmployeeId', 'MailNickname', 'OnPremisesSamAccountName') + @(1..15 | ForEach-Object { "ExtensionAttribute$_" })) { $r[$c] = $null }
    foreach ($k in $More.Keys) { $r[$k] = $More[$k] }
    $r
}
function Ent-Group([string]$Id, [string]$Name, [string]$Alias = $null, [string]$Description = $null) {
    [ordered]@{ id = $Id; displayName = $Name; mail = $null; mailNickname = $(if ($Alias) { $Alias } else { $Name -replace '\s', '' }); mailEnabled = $false; securityEnabled = $true; groupTypes = '[]'
                visibility = $null; createdDateTime = '2024-01-01T00:00:00Z'; onPremisesSyncEnabled = $null; membershipRule = $null; description = $Description; ODataType = '#microsoft.graph.group' }
}
function Ent-Member([string]$GroupId, [string]$MemberId, [string]$Type = 'user') { [ordered]@{ groupId = $GroupId; memberId = $MemberId; ODataType = "#microsoft.graph.$Type" } }
function Ent-Owner([string]$GroupId, [string]$OwnerId) { [ordered]@{ GroupId = $GroupId; OwnerId = $OwnerId; OwnerType = 'user'; DisplayName = $null; UserPrincipalName = $null; AccountEnabled = $true } }

function New-EntityStore {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$DriverPath, [object[]]$Users = @(), [object[]]$Groups = @(), [object[]]$Members = @(), [object[]]$Owners = @())
    $root = Split-Path -Parent $PSScriptRoot
    $now = [datetime]::UtcNow
    Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $feeds = [ordered]@{}
        foreach ($n in 'graph-groups', 'graph-group-owners', 'graph-users') {
            $c = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph'
            $reg = @{ Store = $s; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables; Description = $c.Description; Indexes = @($c.Indexes) }
            if ($c.Keys) { $reg.KeysSql = $c.Keys }
            if ($c.Identity) { $reg.Identity = $c.Identity }
            Register-MggFeed @reg
            $feeds[$n] = $c
        }
        function Land([string]$Feed, [hashtable]$Tables, $When, [switch]$Baseline) {
            $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $When -Baseline:$Baseline
            foreach ($t in $Tables.Keys) { if (@($Tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows ([System.Collections.IDictionary[]]@($Tables[$t])) -LoadId $id -NowUtc $When } }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $When.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed $Feed
        }
        $t0 = $now.AddMinutes(-30)
        Land 'graph-groups' @{ Entra_Group = $Groups; Entra_GroupMember = $Members } $t0 -Baseline
        Land 'graph-users' @{ Entra_User = $Users } $t0
        # owners: a visit feed; every group is read, so a group with no owner row is a group with no owner
        $byGroup = @{}; foreach ($o in $Owners) { if (-not $byGroup.ContainsKey($o.GroupId)) { $byGroup[$o.GroupId] = [System.Collections.Generic.List[object]]::new() }; $byGroup[$o.GroupId].Add($o) }
        $id = Start-MggLoad -Store $s -Feed 'graph-group-owners' -NowUtc $t0
        $keys = [string[]]@($Groups | ForEach-Object { $_.id })
        $null = Sync-MggVisitItems -Store $s -Feed 'graph-group-owners' -Keys $keys -NowUtc $t0
        $null = Use-MggTransaction -Store $s -Script {
            foreach ($k in $keys) {
                if ($byGroup.ContainsKey($k)) { $null = Write-MggRows -Store $s -Table 'Entra_GroupOwner' -Rows ([System.Collections.IDictionary[]]@($byGroup[$k])) -LoadId $id -ItemKey $k -NowUtc $t0 }
                $cnt = if ($byGroup.ContainsKey($k)) { $byGroup[$k].Count } else { 0 }
                $null = Write-MggRows -Store $s -Table 'Entra_GroupOwnerVisit' -Rows ([System.Collections.IDictionary[]]@([ordered]@{ GroupId = $k; State = 'Active'; OwnerCount = $cnt })) -LoadId $id -ItemKey $k -NowUtc $t0
                $null = Set-MggVisitItem -Store $s -Feed 'graph-group-owners' -ItemKey $k -Outcome Done -LoadId $id -NowUtc $t0
            }
        }
        Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $t0.AddMinutes(1)
        $null = Update-MggCurrentView -Store $s -Feed 'graph-group-owners'
        foreach ($f in $feeds.Keys) { $null = Sync-MggIndexes -Store $s -Feed $f -Analyze }
    }
    finally { Close-MggStore -Store $s }
}
