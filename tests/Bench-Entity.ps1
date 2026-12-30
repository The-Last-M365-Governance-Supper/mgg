<#
.SYNOPSIS  Measures Group_ObjectEntity (and Mgg_ObjectEntity) on an invented store: groups, memberships, users, owners. Not part of the suite (the name does not start with Test-).
.EXAMPLE   pwsh -NoProfile -File tests\Bench-Entity.ps1 -Groups 20000 -Memberships 300000 -Users 60000
READS:  tests\EntityFixture.ps1, reports\groups\*, reports\identity\*, the SQLite driver in lib\sqlite.
WRITES: one temporary database under $env:TEMP, removed at the end. Invented contoso data only.
#>
[CmdletBinding()]
param([int]$Groups = 20000, [int]$Memberships = 300000, [int]$Users = 60000, [string]$DriverPath, [switch]$Keep)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'EntityFixture.ps1')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-entb-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$db = Join-Path $tmp 'b.db'
function Q([string]$Text) { $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
try {
    $rnd = [Random]::new(42)
    $depts = 'Finance', 'Sales', 'HR', 'Research', 'Legal', 'Operations', 'Marketing', 'Support', 'Procurement', 'Facilities', 'Audit', 'Engineering'
    $userRows = [System.Collections.Generic.List[object]]::new(); $uid = [string[]]::new($Users)
    for ($i = 0; $i -lt $Users; $i++) {
        $uid[$i] = Ent-Id 'e' ($i + 1)
        $guest = ($i % 20) -eq 0
        $dept = if ($i % 15 -eq 0) { $null } elseif ($i % 40 -eq 1) { 'Unlisted ' + ($i % 7) } else { $depts[$i % $depts.Count] }
        $userRows.Add((Ent-User $uid[$i] "u$i@contoso.com" "User $i" $dept $(if ($guest) { 'Guest' } else { 'Member' }) $(if ($guest) { "u$i@fabrikam.com" } else { $null }) $(if ($i % 50 -eq 7) { 0 } else { 1 })))
    }
    $groupRows = [System.Collections.Generic.List[object]]::new(); $gid = [string[]]::new($Groups)
    for ($g = 0; $g -lt $Groups; $g++) { $gid[$g] = Ent-Id 'a' ($g + 1); $groupRows.Add((Ent-Group $gid[$g] $(if ($g % 10 -eq 0) { "FIN-Team $g" } else { "Team $g" }))) }
    $members = [System.Collections.Generic.List[object]]::new(); $owners = [System.Collections.Generic.List[object]]::new()
    # a group draws its people mostly from one department, as real groups do; some groups nest another
    for ($m = 0; $m -lt $Memberships; $m++) {
        $g = $m % $Groups
        if ($rnd.Next(100) -lt 3) { $members.Add((Ent-Member $gid[$g] $gid[$rnd.Next($Groups)] 'group')); continue }
        $u = if ($rnd.Next(100) -lt 70) { (($g % $depts.Count) + $depts.Count * $rnd.Next([int]($Users / $depts.Count))) % $Users } else { $rnd.Next($Users) }
        $members.Add((Ent-Member $gid[$g] $uid[$u]))
    }
    for ($g = 0; $g -lt $Groups; $g++) { $owners.Add((Ent-Owner $gid[$g] $uid[$rnd.Next($Users)])) }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    New-EntityStore -Path $db -DriverPath $DriverPath -Users $userRows.ToArray() -Groups $groupRows.ToArray() -Members $members.ToArray() -Owners $owners.ToArray()
    Write-Host ("landed {0} users, {1} groups, {2} memberships, {3} owners in {4:N1} s" -f $Users, $Groups, $members.Count, $owners.Count, $sw.Elapsed.TotalSeconds)
    $cfg = Join-Path $tmp 'mgg.json'
    @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    foreach ($pk in 'identity', 'groups') { $sw.Restart(); $null = & pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $cfg -Report $pk 2>&1; Write-Host ("installed {0} (incl. kept tables) in {1:N1} s" -f $pk, $sw.Elapsed.TotalSeconds) }
    $mapRows = @($depts | ForEach-Object { "UserAttribute,$_,$_" }) + @('Domain,fabrikam.com,Partners', 'NamePrefix,FIN-,Finance')
    $f = Join-Path $tmp 'EntityMap.csv'; [IO.File]::WriteAllText($f, ("Kind,Value,Entity`r`n" + ($mapRows -join "`r`n") + "`r`n"))
    $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f } finally { Close-MggStore -Store $s }
    foreach ($set in @(@('default settings', ''), @('CountNestedGroupMembers=1', 'CountNestedGroupMembers,1'))) {
        $f = Join-Path $tmp 'EntitySetting.csv'; [IO.File]::WriteAllText($f, ("Name,Value`r`n" + $set[1] + "`r`n"))
        $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f } finally { Close-MggStore -Store $s }
        foreach ($pk in 'identity', 'groups') { $sw.Restart(); $null = & pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $cfg -Report $pk -RefreshKept 2>&1; Write-Host ("{0,-28} rebuild of kept tables of {1}: {2:N1} s" -f $set[0], $pk, $sw.Elapsed.TotalSeconds) }
        foreach ($v in 'Group_ObjectEntity__src', 'Identity_ObjectEntity', 'Group_ObjectEntity', 'Mgg_ObjectEntity') {
            $sw.Restart(); $n = (Q "SELECT COUNT(*) AS N FROM $v")[0].N; $t1 = $sw.Elapsed.TotalSeconds
            $sw.Restart(); $r = Q "SELECT Confidence, COUNT(*) AS N FROM $v GROUP BY Confidence ORDER BY 1"; $t2 = $sw.Elapsed.TotalSeconds
            Write-Host ("{0,-28} {1,-22} rows={2,7}  count {3,6:N1} s  group-by {4,6:N1} s   {5}" -f $set[0], $v, $n, $t1, $t2, (($r | ForEach-Object { "$($_.Confidence.Substring(0,1)):$($_.N)" }) -join ' '))
        }
    }
    $sw.Restart(); $one = Q "SELECT * FROM Group_ObjectEntity WHERE ObjectKey = '$($gid[5].ToLowerInvariant())'"; Write-Host ("one group by key {0:N1} s" -f $sw.Elapsed.TotalSeconds)
}
finally { if (-not $Keep) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } else { Write-Host "kept: $db" } }
