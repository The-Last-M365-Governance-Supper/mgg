<#
.SYNOPSIS  Tests of the entity dimension (docs\entity-dimension.md): Setup_Entity*, Identity_ObjectEntity, Group_ObjectEntity, the contract view Mgg_ObjectEntity, and every setting.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\EntityFixture.ps1, reports\engine\*, reports\identity\*, reports\groups\*, the SQLite driver in lib\sqlite.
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
. (Join-Path $PSScriptRoot 'EntityFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-ent-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'

function Install([string]$Db, [string]$Report) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $Report 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f } finally { Close-MggStore -Store $s }
}
# Setting pairs 'Name=Value;Name=Value' -> Setup_EntitySetting (the whole table is replaced)
function Settings([string]$Db, [string]$Pairs = '') { Csv $Db 'EntitySetting' ("Name,Value`r`n" + (($Pairs -split ';' | Where-Object { $_ } | ForEach-Object { $_ -replace '=', ',' }) -join "`r`n") + "`r`n") }
# one row of Mgg_ObjectEntity (or a pack view) by object key
# The pack views are kept tables; the rule tests read the SELECT behind them (<Name>__src), which a change of a setup table shows at once. Refresh-Kept is tested at the end.
function Ent([string]$Db, [string]$Key) { $k = $Key.ToLowerInvariant(); (Q $Db "SELECT * FROM Identity_ObjectEntity__src WHERE ObjectKey = '$k' UNION ALL SELECT * FROM Group_ObjectEntity__src WHERE ObjectKey = '$k'")[0] }
function Refresh([string]$Db) { foreach ($pk in 'identity', 'groups') { $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'; $null = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $pk -RefreshKept 2>&1 } }
function Show($r) { if ($r) { "$($r.Entity) | $($r.Confidence) | $($r.Source) | $($r.Detail)" } else { '(no row)' } }

try {
    # ================================================================ A  the files
    $eng = Join-Path $root 'reports\engine'
    $decl = [IO.File]::ReadAllText((Join-Path $eng 'setup-tables.txt'))
    $want = [ordered]@{ Entity = 'Entity, EntityGroup'; EntityMap = 'Kind, Value, Entity'; EntityException = 'ObjectType, ObjectKey, Entity, DecidedBy, DecidedOn, Note'; EntitySetting = 'Name, Value' }
    foreach ($n in $want.Keys) {
        Check "A1 engine setup-tables.txt declares $n ($($want[$n]))" ($decl -match "(?m)^${n}:\s*$([regex]::Escape($want[$n]))\s*$")
        $ex = Join-Path $eng "setup-tables\$n.example.csv"
        Check "A2 example file $n.example.csv exists and its header is the declared columns" ((Test-Path $ex) -and ((Get-Content $ex -TotalCount 1) -replace '\s', '') -eq ($want[$n] -replace '\s', ''))
        foreach ($pack in 'identity', 'groups') {
            $pd = [IO.File]::ReadAllText((Join-Path $root "reports\$pack\setup-tables.txt"))
            Check "A3 $pack setup-tables.txt lists $n with the same columns (so its kept tables go stale with it)" ($pd -match "(?m)^${n}:\s*$([regex]::Escape($want[$n]))\s*$")
        }
    }
    $files = @(Get-ChildItem (Join-Path $eng 'setup-tables') -File) + @(Get-Item (Join-Path $eng 'setup-tables.txt'))
    $txt = ($files | ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n"
    Check 'A4 no real-looking GUID or e-mail outside contoso in the engine setup files' ($txt -notmatch '(?i)[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-(?!000000000)[0-9a-f]{12}' -and $txt -notmatch '(?i)@(?!contoso)[a-z]')
    $c = Get-MggContract
    Check 'A5 the contract ObjectEntity: Mgg_ObjectEntity from <Prefix>_ObjectEntity, nine columns in the agreed order' ($c.ObjectEntity.View -eq 'Mgg_ObjectEntity' -and $c.ObjectEntity.Suffix -eq '_ObjectEntity' -and ($c.ObjectEntity.Columns -join ',') -eq 'Pack,ObjectType,ObjectKey,ObjectName,Entity,EntityGroup,Confidence,Source,Detail')

    # ================================================================ B  empty stores
    $bare = Join-Path $tmp 'bare\e.db'; $none = Join-Path $tmp 'none\e.db'
    foreach ($p in $bare, $none) { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) }
    $s0 = Open-MggStore -Path $bare -DriverPath $DriverPath; Close-MggStore -Store $s0
    $bareCols = @((Q $bare 'SELECT name FROM pragma_table_info(''Mgg_ObjectEntity'')') | ForEach-Object { $_.name }) -join ','
    Check 'B1 a store with no pack has Mgg_ObjectEntity, empty, with the nine columns' ((Q $bare 'SELECT * FROM Mgg_ObjectEntity').Count -eq 0 -and $bareCols -eq 'Pack,ObjectType,ObjectKey,ObjectName,Entity,EntityGroup,Confidence,Source,Detail') $bareCols
    $s0 = Open-MggStore -Path $none -DriverPath $DriverPath; Close-MggStore -Store $s0
    foreach ($pk in 'identity', 'groups') {
        $r = Install $none $pk
        Check "B2 $pk installs on an empty store (no feed has run), every view readable" ($r.Code -eq 0 -and $r.Output -match 'notReadable=0') $r.Output
    }
    $bad = @(); $vs = Q $none "SELECT name FROM sqlite_master WHERE type = 'view' AND (name LIKE 'Identity\_%' ESCAPE '\' OR name LIKE 'Group\_%' ESCAPE '\' OR name LIKE 'Mgg\_%' ESCAPE '\')"; foreach ($v in $vs) { try { $null = Q $none "SELECT * FROM [$($v.name)]" } catch { $bad += ($v.name + ': ' + $_.Exception.Message) } }
    Check 'B3 on the empty store every Identity_, Group_ and Mgg_ view reads' ($bad.Count -eq 0) ($bad -join ',')
    Check 'B4 the four Setup_Entity* tables exist, empty, and Mgg_ObjectEntity has no row' ((N $none 'SELECT (SELECT COUNT(*) FROM Setup_Entity) + (SELECT COUNT(*) FROM Setup_EntityMap) + (SELECT COUNT(*) FROM Setup_EntityException) + (SELECT COUNT(*) FROM Setup_EntitySetting) + (SELECT COUNT(*) FROM Mgg_ObjectEntity) AS N') -eq 0)
    Check 'B5 Mgg_Contract lists both object-entity views as included' ((N $none "SELECT COUNT(*) AS N FROM Mgg_Contract WHERE Contract = 'ObjectEntity' AND Included = 1") -eq 2)
    $r = Install $none 'identity'
    Check 'B6 installing again is the same (no table created again)' ($r.Code -eq 0 -and $r.Output -notmatch 'created empty')

    # ================================================================ C  the invented organisation
    $script:U = [ordered]@{}; $users = [System.Collections.Generic.List[object]]::new(); $script:n = 0
    function AddUser([string]$Key, [string]$Dept, [string]$Type = 'Member', [string]$Mail = $null, [int]$Enabled = 1, [hashtable]$More = @{}) {
        $script:n++; $id = Ent-Id 'e' $script:n; $script:U[$Key] = $id
        $upn = if ($Type -eq 'Guest') { "$Key`_ext#EXT#@contoso.onmicrosoft.com" } else { "$Key@contoso.com" }
        $users.Add((Ent-User $id $upn ("User $Key") $Dept $Type $Mail $Enabled $More))
    }
    foreach ($i in 1..7) { AddUser "f$i" 'Finance' }
    foreach ($i in 1..4) { AddUser "s$i" 'Sales' }
    AddUser 'h1' 'HR'; AddUser 'r1' 'R&D'; AddUser 'x1' 'Basket Weaving'
    foreach ($i in 1..3) { AddUser "n$i" $null }
    AddUser 'd1' 'Finance' 'Member' $null 0
    AddUser 'g1' 'Sales' 'Guest' 'g1@fabrikam.com'; AddUser 'g2' $null 'Guest' 'g2@FABRIKAM.com'; AddUser 'g3' $null 'Guest' 'g3@fabrikam.com'
    AddUser 'g4' $null 'Guest' 'g4@litware.com'; AddUser 'g5' $null 'Guest' $null
    AddUser 'm1' $null 'Member' 'm1@contoso-research.com'; AddUser 'm2' $null 'Member' 'm2@unknown.test'
    AddUser 'z1' 'Finance'; AddUser 'z2' 'Finance'; AddUser 'z3' 'Finance'
    AddUser 'e1' 'Finance' 'Member' $null 1 @{ ExtensionAttribute3 = 'HR'; CompanyName = 'Sales' }
    $U = $script:U
    $G = [ordered]@{}; $groups = [System.Collections.Generic.List[object]]::new(); $members = [System.Collections.Generic.List[object]]::new(); $owners = [System.Collections.Generic.List[object]]::new(); $script:gn = 0
    function AddGroup([string]$Key, [string]$Name, [string[]]$Who = @(), [string]$Alias = $null, [string]$Desc = $null, [string[]]$Owner = @()) {
        $script:gn++; $id = Ent-Id 'a' $script:gn; $G[$Key] = $id
        $groups.Add((Ent-Group $id $Name $Alias $Desc))
        foreach ($w in $Who) { if ($w.StartsWith('@')) { $members.Add((Ent-Member $id $G[$w.Substring(1)] 'group')) } else { $members.Add((Ent-Member $id $U[$w])) } }
        foreach ($o in $Owner) { $owners.Add((Ent-Owner $id $U[$o])) }
    }
    AddGroup 'exc'   'Alpha Exception'  @('s1', 's2', 's3')
    AddGroup 'attr'  'Attr Group'       @() $null 'Research and Development'
    AddGroup 'maj'   'Plain Majority'   @('f1', 'f2', 'f3', 'f4', 'f5', 'f6', 'f7', 's1', 's2', 's3', 'n1', 'n2')
    AddGroup 'plu'   'Plurality Test'   @('f1', 'f2', 'f3', 'f4', 's1', 's2', 's3', 'h1', 'r1')
    AddGroup 'tie'   'Tied'             @('f1', 'f2', 'f3', 's1', 's2', 's3')
    AddGroup 'half'  'Half'             @('f1', 'f2', 'f3', 'f4', 's1', 's2', 'h1', 'r1')
    AddGroup 'own'   'Owner Weight'     @('s1', 's2', 's3', 'f1', 'f2', 'f3') $null $null @('f4')
    AddGroup 'gst'   'Guests'           @('f1', 'f2', 'f3', 'g1', 'g2', 'g3')
    AddGroup 'few'   'Too Few'          @('f1', 'f2')
    AddGroup 'nmf'   'FIN-Budget'       @('s1', 's2')
    AddGroup 'nmw'   'SALES-Team'       @('f1', 'f2', 'f3', 'f4')
    AddGroup 'nml'   'FIN-OPS-Desk'     @()
    AddGroup 'unm'   'Plain Unmapped'   @() $null 'Tiger Team'
    AddGroup 'nob'   'Nobody'           @()
    AddGroup 'chd'   'Nested Child'     @('s1', 's2', 's3', 's4')
    AddGroup 'par'   'Nested Parent'    @('f1', 'f2', '@chd')
    AddGroup 'dis'   'Disabled Mix'     @('f1', 'f2', 'd1')
    AddGroup 'ali'   'Zeta'             @() 'sales-alias'
    AddGroup 'bad'   'Unmapped Members' @('x1', 'n1', 'm2')
    AddGroup 'nmo'   'Mixed Seven'      @('f1', 'f2', 'f3', 's1', 's2', 's3', 's4')
    $db = Join-Path $tmp 'org\e.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $db)
    New-EntityStore -Path $db -DriverPath $DriverPath -Users $users.ToArray() -Groups $groups.ToArray() -Members $members.ToArray() -Owners $owners.ToArray()
    $r1 = Install $db 'identity'; $r2 = Install $db 'groups'
    Check 'C1 both packs install on the organisation store, every view readable' ($r1.Code -eq 0 -and $r2.Code -eq 0 -and $r1.Output -match 'notReadable=0' -and $r2.Output -match 'notReadable=0') ($r1.Output + $r2.Output)

    # ---- empty setup tables: nothing resolves, nothing errors
    $x = Q $db 'SELECT Confidence, COUNT(*) AS N, SUM(Entity IS NOT NULL) AS Resolved FROM Mgg_ObjectEntity GROUP BY Confidence ORDER BY Confidence'
    Check 'C3 empty setup tables: no object has an entity; every object is Unmapped (a value exists) or Unknown (none)' (@($x | Where-Object { $_.Resolved -ne 0 -or $_.Confidence -notin '6 Unmapped', '7 Unknown' }).Count -eq 0 -and $x.Count -eq 2) (($x | ForEach-Object { "$($_.Confidence)=$($_.N)/$($_.Resolved)" }) -join ' ')
    $e = Ent $db $U.f1; Check 'C3 empty tables: a person with a department the map does not know is Unmapped, Detail is the value' ($e.Confidence -eq '6 Unmapped' -and $e.Detail -eq 'Finance' -and $e.Source -eq 'User attribute Department') (Show $e)
    $e = Ent $db $U.n1; Check 'C3 empty tables: a person with no department is Unknown' ($e.Confidence -eq '7 Unknown' -and $e.Entity -eq $null) (Show $e)
    $e = Ent $db $G.maj; Check 'C3 empty tables: a group of unmapped people is Unknown' ($e.Confidence -eq '7 Unknown' -and $e.Entity -eq $null) (Show $e)

    # ---- the setup tables
    Csv $db 'Entity' "Entity,EntityGroup`r`nFinance,Corporate`r`nSales,Commercial`r`nHuman Resources,Corporate`r`nResearch,Technical`r`nFabrikam Partners,External`r`n"
    Csv $db 'EntityMap' ("Kind,Value,Entity`r`nUserAttribute,Finance,Finance`r`nUserAttribute,sales ,Sales`r`nUserAttribute,HR,human resources`r`nUserAttribute,R&D,Research`r`n" +
        "Domain,fabrikam.com,Fabrikam Partners`r`nDomain,contoso-research.com,Research`r`nGroupAttribute,Research and Development,Research`r`n" +
        "NamePrefix,FIN-,Finance`r`nNamePrefix,SALES-,Sales`r`nNamePrefix,FIN-OPS-,Sales`r`n")
    Csv $db 'EntityException' ("ObjectType,ObjectKey,Entity,DecidedBy,DecidedOn,Note`r`nGroup,$($G.exc.ToUpperInvariant()),Finance,ada@contoso.com,2026-01-15,Shared mailbox group`r`n" +
        "User,$($U.z1),Research,ada@contoso.com,2026-02-01,Seconded`r`nUser,z2@contoso.com,Research,bob@contoso.com,2026-03-01,By user principal name`r`n" +
        "User,$($U.z3),Sales,old@contoso.com,2025-01-01,Older decision`r`nUser,$($U.z3),Human Resources,new@contoso.com,2026-01-01,Newer decision`r`n")
    Settings $db ''

    # ---- people, default settings
    $e = Ent $db $U.f1;  Check 'D1 own attribute: Department = Finance -> Finance, 2 Own attribute, group from Setup_Entity' ($e.Entity -eq 'Finance' -and $e.EntityGroup -eq 'Corporate' -and $e.Confidence -eq '2 Own attribute' -and $e.Source -eq 'User attribute Department' -and $e.Detail -eq 'Department = Finance') (Show $e)
    $e = Ent $db $U.s1;  Check 'D2 map value and attribute are matched without case and spaces; the entity takes the spelling of Setup_Entity' ($e.Entity -eq 'Sales' -and $e.EntityGroup -eq 'Commercial') (Show $e)
    $e = Ent $db $U.h1;  Check 'D2 an entity written in lower case in the map takes the spelling of Setup_Entity' ($e.Entity -eq 'Human Resources') (Show $e)
    $e = Ent $db $U.r1;  Check 'D3 a value with a symbol (R&D) maps' ($e.Entity -eq 'Research' -and $e.Confidence -eq '2 Own attribute') (Show $e)
    $e = Ent $db $U.x1;  Check 'D4 unmapped: a value exists the map does not know -> 6 Unmapped, Detail is the value, no entity' ($e.Entity -eq $null -and $e.Confidence -eq '6 Unmapped' -and $e.Detail -eq 'Basket Weaving') (Show $e)
    $e = Ent $db $U.n1;  Check 'D5 unknown: no value at all -> 7 Unknown, no entity' ($e.Entity -eq $null -and $e.Confidence -eq '7 Unknown' -and $e.EntityGroup -eq $null) (Show $e)
    $e = Ent $db $U.z1;  Check 'D6 exception by object id wins over the attribute' ($e.Entity -eq 'Research' -and $e.Confidence -eq '1 Set explicitly' -and $e.Detail -match 'decided by ada@contoso.com on 2026-02-01: Seconded') (Show $e)
    $e = Ent $db $U.z2;  Check 'D7 exception by user principal name' ($e.Entity -eq 'Research' -and $e.Confidence -eq '1 Set explicitly') (Show $e)
    $e = Ent $db $U.z3;  Check 'D8 two exceptions for one object: the later DecidedOn counts' ($e.Entity -eq 'Human Resources' -and $e.Detail -match 'new@contoso.com') (Show $e)
    $e = Ent $db $U.g1;  Check 'D9 guest: resolved by mail domain only, the attribute (Sales) is ignored' ($e.Entity -eq 'Fabrikam Partners' -and $e.Source -eq 'Mail domain' -and $e.Confidence -eq '2 Own attribute' -and $e.Detail -eq 'mail domain fabrikam.com') (Show $e)
    $e = Ent $db $U.g2;  Check 'D9 guest: the domain is matched without case' ($e.Entity -eq 'Fabrikam Partners') (Show $e)
    $e = Ent $db $U.g4;  Check 'D10 guest with a domain the map does not know -> Unmapped, Detail the domain' ($e.Confidence -eq '6 Unmapped' -and $e.Detail -eq 'litware.com' -and $e.Source -eq 'Mail domain') (Show $e)
    $e = Ent $db $U.g5;  Check 'D11 guest with no mail address -> Unknown' ($e.Confidence -eq '7 Unknown') (Show $e)
    $e = Ent $db $U.m1;  Check 'D12 member with no department and UserEntityByDomain 0: Unknown (the domain is not looked at)' ($e.Confidence -eq '7 Unknown') (Show $e)
    $e = Ent $db $U.e1;  Check 'D13 the default attribute is Department (not CompanyName or an extension attribute)' ($e.Entity -eq 'Finance') (Show $e)

    # ---- people, settings
    Settings $db 'UserEntityByDomain=1'
    $e = Ent $db $U.m1;  Check 'E1 UserEntityByDomain=1: a member with no department is looked up by mail domain' ($e.Entity -eq 'Research' -and $e.Source -eq 'Mail domain') (Show $e)
    $e = Ent $db $U.m2;  Check 'E1 UserEntityByDomain=1: a domain the map does not know -> Unmapped, Detail the domain' ($e.Confidence -eq '6 Unmapped' -and $e.Detail -eq 'unknown.test') (Show $e)
    $e = Ent $db $U.x1;  Check 'E1 UserEntityByDomain=1: an unmapped attribute value, unmapped domain: Unmapped, the attribute value is shown' ($e.Confidence -eq '6 Unmapped' -and $e.Detail -eq 'Basket Weaving') (Show $e)
    $e = Ent $db $U.n1;  Check 'E1 UserEntityByDomain=1: no department and an unmapped domain (contoso.com) -> Unmapped' ($e.Confidence -eq '6 Unmapped' -and $e.Detail -eq 'contoso.com') (Show $e)
    $e = Ent $db $U.f1;  Check 'E1 UserEntityByDomain=1: a mapped attribute still comes first' ($e.Entity -eq 'Finance' -and $e.Source -eq 'User attribute Department') (Show $e)
    Settings $db 'UserEntityAttribute=ExtensionAttribute3'
    $e = Ent $db $U.e1;  Check 'E2 UserEntityAttribute=ExtensionAttribute3: that column is the source' ($e.Entity -eq 'Human Resources' -and $e.Source -eq 'User attribute ExtensionAttribute3') (Show $e)
    $e = Ent $db $U.f1;  Check 'E2 UserEntityAttribute=ExtensionAttribute3: a person with nothing there is Unknown' ($e.Confidence -eq '7 Unknown') (Show $e)
    Settings $db 'userentityattribute=companyname'
    $e = Ent $db $U.e1;  Check 'E3 userentityattribute=companyname (any case): reads CompanyName (Sales)' ($e.Entity -eq 'Sales') (Show $e)
    Settings $db 'UserEntityAttribute=Shoe size'
    $e = Ent $db $U.f1;  Check 'E4 an attribute name that is not a landed column is ignored: Department is used' ($e.Entity -eq 'Finance' -and (N $db 'SELECT UserEntityAttributeValid AS N FROM Identity_EntitySetting') -eq 0) (Show $e)

    # ---- groups, default settings
    Settings $db ''
    $e = Ent $db $G.exc;  Check 'F1 exception (key written in capitals) wins over the members (3 Sales)' ($e.Entity -eq 'Finance' -and $e.Confidence -eq '1 Set explicitly' -and $e.Detail -match 'decided by ada@contoso.com on 2026-01-15: Shared mailbox group') (Show $e)
    $e = Ent $db $G.attr; Check 'F2 own attribute is skipped while GroupEntityAttribute is empty (no members: Unknown)' ($e.Confidence -eq '7 Unknown') (Show $e)
    $e = Ent $db $G.maj;  Check 'F3 majority: 7 Finance of 10 counted, the 2 people without an entity are named in Detail' ($e.Entity -eq 'Finance' -and $e.Confidence -eq '4 By majority' -and $e.Source -eq 'Members' -and $e.Detail -eq 'Finance 7 of 10 counted (70%), 2 not counted' -and $e.EntityGroup -eq 'Corporate') (Show $e)
    $e = Ent $db $G.plu;  Check 'F4 Majority mode: 4 of 9 is no majority -> Unknown, Detail says so' ($e.Confidence -eq '7 Unknown' -and $e.Detail -match '^no majority: Finance 4 of 9 counted \(44%\)') (Show $e)
    $e = Ent $db $G.tie;  Check 'F5 exact tie -> not decided by members, Detail says tie between Finance and Sales' ($e.Confidence -eq '7 Unknown' -and $e.Detail -eq 'tie between Finance and Sales') (Show $e)
    $e = Ent $db $G.half; Check 'F6 exactly 50% is not more than 50%: no majority' ($e.Confidence -eq '7 Unknown') (Show $e)
    $e = Ent $db $G.own;  Check 'F7 owner weight 1 (default): the owner who is not a member counts: Finance 4 of 7' ($e.Entity -eq 'Finance' -and $e.Detail -eq 'Finance 4 of 7 counted (57%)') (Show $e)
    $e = Ent $db $G.gst;  Check 'F8 guests do not count by default: 3 Finance of 3' ($e.Entity -eq 'Finance' -and $e.Detail -eq 'Finance 3 of 3 counted (100%)') (Show $e)
    $e = Ent $db $G.few;  Check 'F9 below MajorityMinMembers (3): the rule does not apply, Detail says why' ($e.Confidence -eq '7 Unknown' -and $e.Detail -eq 'only 2 counted, minimum 3') (Show $e)
    $e = Ent $db $G.nmf;  Check 'F10 name as fallback: FIN- prefix, with the reason the members did not decide' ($e.Entity -eq 'Finance' -and $e.Confidence -eq '5 By name' -and $e.Source -eq 'Name prefix' -and $e.Detail -eq 'name starts with fin-; members: only 2 counted, minimum 3') (Show $e)
    $e = Ent $db $G.nmw;  Check 'F11 name does not beat a majority by default' ($e.Entity -eq 'Finance' -and $e.Confidence -eq '4 By majority') (Show $e)
    $e = Ent $db $G.nml;  Check 'F12 the longest prefix wins (FIN-OPS- over FIN-)' ($e.Entity -eq 'Sales' -and $e.Confidence -eq '5 By name') (Show $e)
    $e = Ent $db $G.ali;  Check 'F13 the alias is matched too (prefix SALES- on the mail alias)' ($e.Entity -eq 'Sales' -and $e.Confidence -eq '5 By name') (Show $e)
    $e = Ent $db $G.unm;  Check 'F14 nothing at all: Unknown' ($e.Confidence -eq '7 Unknown' -and $e.Entity -eq $null) (Show $e)
    $e = Ent $db $G.nob;  Check 'F14 a group with no members and no name match: Unknown with a reason' ($e.Confidence -eq '7 Unknown' -and $e.Detail -eq 'no members to count and no name match') (Show $e)
    $e = Ent $db $G.par;  Check 'F15 nested members are not counted by default: the parent has 2 direct people -> below minimum' ($e.Confidence -eq '7 Unknown' -and $e.Detail -eq 'only 2 counted, minimum 3') (Show $e)
    $e = Ent $db $G.chd;  Check 'F15 the child itself: Sales 4 of 4' ($e.Entity -eq 'Sales' -and $e.Detail -eq 'Sales 4 of 4 counted (100%)') (Show $e)
    $e = Ent $db $G.dis;  Check 'F16 a disabled account counts by default (CountDisabled=1): Finance 3 of 3' ($e.Entity -eq 'Finance' -and $e.Detail -eq 'Finance 3 of 3 counted (100%)') (Show $e)
    $e = Ent $db $G.bad;  Check 'F17 members whose own entity is unmapped or unknown do not vote: Unknown, 3 not counted' ($e.Confidence -eq '7 Unknown' -and $e.Detail -eq 'no member with an entity, 3 not counted') (Show $e)
    $e = Ent $db $G.nmo;  Check 'F18 majority over 7 mixed people (3 Finance, 4 Sales): Sales 4 of 7' ($e.Entity -eq 'Sales' -and $e.Detail -eq 'Sales 4 of 7 counted (57%)') (Show $e)

    # ---- groups, settings
    Settings $db 'GroupEntityAttribute=Description'
    $e = Ent $db $G.attr; Check 'G1 GroupEntityAttribute=Description: the own attribute through Kind GroupAttribute -> 2 Own attribute' ($e.Entity -eq 'Research' -and $e.Confidence -eq '2 Own attribute' -and $e.Source -eq 'Group attribute Description' -and $e.Detail -eq 'Description = Research and Development') (Show $e)
    $e = Ent $db $G.unm;  Check 'G2 own attribute value the map does not know, nothing else answers: 6 Unmapped, Detail the value' ($e.Confidence -eq '6 Unmapped' -and $e.Detail -eq 'Tiger Team') (Show $e)
    $e = Ent $db $G.maj;  Check 'G3 a group with no value for the attribute still goes on to the members' ($e.Confidence -eq '4 By majority') (Show $e)
    Settings $db 'GroupEntityAttribute=Colour'
    $e = Ent $db $G.attr; Check 'G4 a GroupEntityAttribute that is not a landed column is ignored (and the setting view says so)' ($e.Confidence -eq '7 Unknown' -and (N $db 'SELECT GroupEntityAttributeValid AS N FROM Group_EntitySetting') -eq 0) (Show $e)
    Settings $db 'MajorityMode=Plurality'
    $e = Ent $db $G.plu;  Check 'H1 Plurality (default minimum share 0): the highest count wins, 4 of 9' ($e.Entity -eq 'Finance' -and $e.Confidence -eq '4 By majority' -and $e.Detail -eq 'Finance 4 of 9 counted (44%)') (Show $e)
    $e = Ent $db $G.tie;  Check 'H2 Plurality: an exact tie is still not decided' ($e.Confidence -eq '7 Unknown' -and $e.Detail -eq 'tie between Finance and Sales') (Show $e)
    Settings $db 'MajorityMode=Plurality;MajorityMinShare=50'
    $e = Ent $db $G.plu;  Check 'H3 Plurality with MajorityMinShare=50: 44% does not reach it' ($e.Confidence -eq '7 Unknown' -and $e.Detail -match '^no plurality: Finance 4 of 9') (Show $e)
    $e = Ent $db $G.half; Check 'H3 Plurality with MajorityMinShare=50: exactly 50% reaches it' ($e.Entity -eq 'Finance' -and $e.Detail -eq 'Finance 4 of 8 counted (50%)') (Show $e)
    Settings $db 'MajorityMinShare=49'
    $e = Ent $db $G.half; Check 'H4 Majority with MajorityMinShare=49: 50% is more than 49' ($e.Entity -eq 'Finance') (Show $e)
    Settings $db 'MajorityMinShare=75'
    $e = Ent $db $G.maj;  Check 'H5 Majority with MajorityMinShare=75: 70% is not enough' ($e.Confidence -eq '7 Unknown' -and $e.Detail -match '^no majority: Finance 7 of 10 counted \(70%\), 2 not counted') (Show $e)
    Settings $db 'MajorityMinShare=banana;MajorityMode=nonsense'
    $e = Ent $db $G.maj;  Check 'H6 values that are not understood mean the defaults (Majority, 50)' ($e.Entity -eq 'Finance' -and (N $db "SELECT (MajorityMode = 'Majority' AND MajorityMinShare = 50.0) AS N FROM Group_EntitySetting") -eq 1) (Show $e)
    Settings $db 'OwnerWeight=0'
    $e = Ent $db $G.own;  Check 'I1 OwnerWeight=0: the owner is ignored -> 3 Finance, 3 Sales, a tie' ($e.Confidence -eq '7 Unknown' -and $e.Detail -eq 'tie between Finance and Sales') (Show $e)
    Settings $db 'OwnerWeight=2'
    $e = Ent $db $G.own;  Check 'I2 OwnerWeight=2: the owner counts twice -> Finance 5 of 8 (weighted)' ($e.Entity -eq 'Finance' -and $e.Detail -eq 'Finance 5 of 8 counted (63%)') (Show $e)
    Settings $db 'OwnerWeight=1'
    $e = Ent $db $G.own;  Check 'I3 OwnerWeight=1: Finance 4 of 7' ($e.Detail -eq 'Finance 4 of 7 counted (57%)') (Show $e)
    Settings $db 'CountGuests=1'
    $e = Ent $db $G.gst;  Check 'J1 CountGuests=1: three guests of Fabrikam Partners against three Finance -> tie' ($e.Confidence -eq '7 Unknown' -and $e.Detail -eq 'tie between Fabrikam Partners and Finance') (Show $e)
    Settings $db 'CountGuests=yes;MajorityMinMembers=7'
    $e = Ent $db $G.gst;  Check 'J2 MajorityMinMembers=7: 6 counted people are too few' ($e.Detail -eq 'only 6 counted, minimum 7') (Show $e)
    Settings $db 'MajorityMinMembers=2'
    $e = Ent $db $G.few;  Check 'K1 MajorityMinMembers=2: two people are enough -> Finance 2 of 2' ($e.Entity -eq 'Finance' -and $e.Detail -eq 'Finance 2 of 2 counted (100%)') (Show $e)
    Settings $db 'CountNestedGroupMembers=1'
    $e = Ent $db $G.par;  Check 'L1 CountNestedGroupMembers=1: the users of the child group and 2 direct Finance -> Sales 4 of 6' ($e.Entity -eq 'Sales' -and $e.Detail -eq 'Sales 4 of 6 counted (67%)') (Show $e)
    Settings $db 'CountDisabled=0'
    $e = Ent $db $G.dis;  Check 'M1 CountDisabled=0: the disabled account does not vote -> only 2 counted' ($e.Confidence -eq '7 Unknown' -and $e.Detail -eq 'only 2 counted, minimum 3') (Show $e)
    Settings $db 'NameWins=1'
    $e = Ent $db $G.nmw;  Check 'N1 NameWins=1: the SALES- prefix beats the 4 Finance members' ($e.Entity -eq 'Sales' -and $e.Confidence -eq '5 By name') (Show $e)
    $e = Ent $db $G.maj;  Check 'N2 NameWins=1: a group with no name match still goes by members' ($e.Confidence -eq '4 By majority') (Show $e)
    $e = Ent $db $G.exc;  Check 'N3 NameWins=1 does not beat an exception' ($e.Confidence -eq '1 Set explicitly') (Show $e)

    # ---- the two packs agree about people
    $bad = 0
    foreach ($set in '', 'UserEntityByDomain=1', 'UserEntityAttribute=ExtensionAttribute3;UserEntityByDomain=1', 'UserEntityAttribute=CompanyName') {
        Settings $db $set
        $d = N $db 'SELECT COUNT(*) AS N FROM Identity_ObjectEntity__src i JOIN Group_UserEntity u ON u.UserKey = i.ObjectKey WHERE COALESCE(i.Entity, '''') <> COALESCE(u.Entity, '''')'
        $c = N $db 'SELECT (SELECT COUNT(*) FROM Identity_ObjectEntity__src) - (SELECT COUNT(*) FROM Group_UserEntity) AS N'
        if ($d -ne 0 -or $c -ne 0) { $bad++ }
    }
    Check 'O1 Group_UserEntity (the groups pack''s copy) gives every person the entity Identity_ObjectEntity gives, under four settings' ($bad -eq 0)

    # ---- the contract view and the kept tables
    Settings $db ''
    Check 'Q1 Identity_ObjectEntity and Group_ObjectEntity are kept tables (kept.txt), listed in Mgg_KeptResult' ((N $db "SELECT COUNT(*) AS N FROM Mgg_KeptResult WHERE Name IN ('Identity_ObjectEntity', 'Group_ObjectEntity')") -eq 2 -and (N $db "SELECT COUNT(*) AS N FROM sqlite_master WHERE type = 'table' AND name IN ('Identity_ObjectEntity', 'Group_ObjectEntity')") -eq 2)
    Refresh $db
    Check 'Q2 after -RefreshKept the kept tables say what the SELECT behind them says' ((N $db 'SELECT COUNT(*) AS N FROM (SELECT * FROM Group_ObjectEntity EXCEPT SELECT * FROM Group_ObjectEntity__src)') -eq 0 -and (N $db 'SELECT COUNT(*) AS N FROM (SELECT * FROM Identity_ObjectEntity__src EXCEPT SELECT * FROM Identity_ObjectEntity)') -eq 0 -and (N $db 'SELECT COUNT(*) AS N FROM Group_ObjectEntity') -eq $groups.Count)
    Check 'C2 Mgg_ObjectEntity has one row per user and per group, from both packs' ((N $db 'SELECT COUNT(*) AS N FROM Mgg_ObjectEntity') -eq ($users.Count + $groups.Count) -and (N $db "SELECT COUNT(*) AS N FROM Mgg_ObjectEntity WHERE Pack = 'identity' AND ObjectType = 'User'") -eq $users.Count -and (N $db "SELECT COUNT(*) AS N FROM Mgg_ObjectEntity WHERE Pack = 'groups' AND ObjectType = 'Group'") -eq $groups.Count)
    $cols = @((Q $db 'SELECT name FROM pragma_table_info(''Mgg_ObjectEntity'')') | ForEach-Object { $_.name }) -join ','
    Check 'P1 Mgg_ObjectEntity has the nine contract columns' ($cols -eq 'Pack,ObjectType,ObjectKey,ObjectName,Entity,EntityGroup,Confidence,Source,Detail') $cols
    $bad = Q $db "SELECT DISTINCT Confidence FROM Mgg_ObjectEntity WHERE Confidence NOT IN ('1 Set explicitly','2 Own attribute','3 Inherited','4 By majority','5 By name','6 Unmapped','7 Unknown')"
    Check 'P2 Confidence is always one of the seven numbered labels' ($bad.Count -eq 0)
    Check 'P3 an object with an entity has Confidence 1 to 5, one without has 6 or 7' ((N $db "SELECT COUNT(*) AS N FROM Mgg_ObjectEntity WHERE (Entity IS NULL) <> (substr(Confidence, 1, 1) IN ('6', '7'))") -eq 0)
    Check 'P4 one row per object' ((N $db 'SELECT COUNT(*) AS N FROM (SELECT Pack, ObjectType, ObjectKey FROM Mgg_ObjectEntity GROUP BY 1, 2, 3 HAVING COUNT(*) > 1)') -eq 0)
    $a = (Q $db 'SELECT ObjectKey, Entity, Confidence, Detail FROM Mgg_ObjectEntity ORDER BY Pack, ObjectKey' | ForEach-Object { "$($_.ObjectKey)|$($_.Entity)|$($_.Confidence)|$($_.Detail)" }) -join "`n"
    $b = (Q $db 'SELECT ObjectKey, Entity, Confidence, Detail FROM Mgg_ObjectEntity ORDER BY Pack, ObjectKey' | ForEach-Object { "$($_.ObjectKey)|$($_.Entity)|$($_.Confidence)|$($_.Detail)" }) -join "`n"
    Check 'P5 the answer is the same when asked twice (deterministic)' ($a -eq $b)

    # ---- EntityGroupLabel: the group version of the entity words, never NULL, unmapped apart from unknown (docs\entity-dimension.md, "Words for no entity")
    foreach ($v in 'Identity_ObjectEntity', 'Group_ObjectEntity') {
        $cols = @((Q $db "SELECT name FROM pragma_table_info('$v')") | ForEach-Object { $_.name }) -join ','
        Check "S1 $v : the nine contract columns first, EntityGroupLabel and EntityLabel last" ($cols -eq 'Pack,ObjectType,ObjectKey,ObjectName,Entity,EntityGroup,Confidence,Source,Detail,EntityGroupLabel,EntityLabel') $cols
        Check "S2 $v : EntityGroupLabel is never NULL or empty" ((N $db "SELECT COUNT(*) AS N FROM $v WHERE EntityGroupLabel IS NULL OR EntityGroupLabel = ''") -eq 0)
        Check "S2 $v : EntityLabel is never NULL, the entity else the Confidence words" ((N $db "SELECT COUNT(*) AS N FROM $v WHERE EntityLabel IS NULL OR EntityLabel = '' OR EntityLabel <> COALESCE(Entity, Confidence)") -eq 0)
        Check "S3 $v : the label is the group where there is one, '(no group)' for an entity without, else the Confidence words" ((N $db "SELECT COUNT(*) AS N FROM $v WHERE EntityGroupLabel <> CASE WHEN Entity IS NULL THEN Confidence WHEN EntityGroup IS NULL THEN '(no group)' ELSE EntityGroup END") -eq 0)
        Check "S4 $v : an unmapped row's group label differs from an unknown row's" ((N $db "SELECT COUNT(DISTINCT EntityGroupLabel) AS N FROM $v WHERE EntityGroupLabel IN ('6 Unmapped', '7 Unknown')") -eq (N $db "SELECT COUNT(DISTINCT Confidence) AS N FROM $v WHERE Confidence IN ('6 Unmapped', '7 Unknown')"))
    }
    Check 'S5 both kinds of unresolved rows exist in the fixture, so S4 proves something' ((N $db "SELECT COUNT(DISTINCT Confidence) AS N FROM Mgg_ObjectEntity WHERE Confidence IN ('6 Unmapped', '7 Unknown')") -eq 2)
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host ''
Write-Host "Test-Entity: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
