<#
.SYNOPSIS  Tests of the dimension rules (src\lib\Mgg.Materialize.psm1: Read-MggDimensionRules, Get-MggDimensionViewSql, Update-MggDimensionViews)
and their place in the runner. Plain pwsh, no Pester. A temporary database and a temporary config under $env:TEMP only.
Needs the SQLite driver in lib\sqlite (else one SKIPPED line). Exit code = number of failed checks.
#>
[CmdletBinding()]
param([string]$DriverPath, [int]$BigRows = 60000)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking

$script:pass = 0
$script:fail = 0
function Check {
    param([string]$Name, $Ok, [string]$Detail)
    if ($Ok) { $script:pass++; Write-Host "PASS $Name" } else { $script:fail++; Write-Host "FAIL $Name $Detail" }
}
function CheckEq {
    param([string]$Name, $Actual, $Expected)
    Check $Name ("$Actual" -ceq "$Expected") "expected [$Expected] got [$Actual]"
}
function CheckThrows {
    param([string]$Name, [scriptblock]$Script, [string]$Like = '*')
    try { $null = & $Script; Check $Name $false 'no error was raised' }
    catch { Check $Name ("$($_.Exception.Message)" -like $Like) "error was: $($_.Exception.Message)" }
}
function Section {
    param([string]$Name, [scriptblock]$Script)
    try { & $Script } catch { Check "$Name (section aborted)" $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" }
}

$work = Join-Path $env:TEMP ('mgg-test-dim-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work
$script:S = $null
function Q { param([string]$Sql, $P) Invoke-MggQuery -Store $script:S -Sql $Sql -Parameters $P }
function Q1 { param([string]$Sql, $P) $r = @(Q $Sql $P); if ($r.Count) { @($r[0].psobject.Properties)[0].Value } }
function Write-Rules {
    # the rules file from a hashtable (or a raw string, for the invalid ones); -Name may hold a sub folder of the work folder
    param($Content, [string]$Name = 'rules.json')
    $p = Join-Path $work $Name
    $text = if ($Content -is [string]) { $Content } else { $Content | ConvertTo-Json -Depth 10 }
    [IO.File]::WriteAllText($p, $text, [Text.UTF8Encoding]::new($false))
    $p
}
function Feed-Name { param([string]$Table) "f-" + $Table.ToLower().Replace("_", "-") }
function New-Landing {
    # a sweep feed with one complete load: makes <Table> and <Table>_Current
    param([string]$Table, [hashtable[]]$Rows)
    Register-MggFeed -Store $script:S -Name (Feed-Name $Table) -Shape sweep -Connector graph -CadenceMinutes 60 -Tables $Table
    $load = Start-MggLoad -Store $script:S -Feed (Feed-Name $Table)
    $null = Write-MggRows -Store $script:S -Table $Table -Rows $Rows -LoadId $load
    Complete-MggLoad -Store $script:S -LoadId $load -Status Complete
}
function Row { param([string]$View, [string]$Id) @(Q "SELECT * FROM `"$View`" WHERE Id = @id" @{ id = $Id })[0] }
function View-Exists { param([string]$Name) @(Q 'SELECT 1 FROM sqlite_master WHERE type = ''view'' AND name = @n' @{ n = $Name }).Count -gt 0 }
function Obj { param([string]$Name, [string]$Table, $Dims) @{ name = $Name; table = $Table; dimensions = @($Dims) } }
function Dim { param([string]$Name, $Rules, $Default = 'UNSET') $d = @{ name = $Name; rules = @($Rules) }; if ("$Default" -ne 'UNSET') { $d['default'] = $Default }; $d }
function Bad {
    param([string]$Name, $Content, [string]$Like)
    $path = Write-Rules $Content
    CheckThrows "invalid: $Name" { Read-MggDimensionRules -Path $path }.GetNewClosure() $Like
}

try {
    # ============================================================ validation (pure)
    Section 'validation' {
        $asIs = @{ column = 'C'; asIs = $true }
        $good = @{ objects = @(Obj 'mailbox' 'Exo_Mailbox' (Dim 'Entity' @{ column = 'Department'; like = 'FIN%'; value = 'Contoso Finance' })) }
        $r = Read-MggDimensionRules -Path (Write-Rules $good)
        Check 'valid: one object, one dimension, one rule, default text Unassigned' ($r.Objects.Count -eq 1 -and $r.Objects[0].ViewName -ceq 'Exo_Mailbox_Dim' -and $r.Objects[0].Dimensions[0].Default -ceq 'Unassigned' -and $r.Objects[0].Dimensions[0].Rules[0].Kind -ceq 'like' -and $r.Lookups.Count -eq 0) ($r | ConvertTo-Json -Depth 6 -Compress)
        $examplePath = Join-Path $root 'config\dimension-rules.example.json'
        $example = Read-MggDimensionRules -Path $examplePath
        Check 'the committed example is valid: 2 objects, 3 dimensions, 2 lookups' ($example.Objects.Count -eq 2 -and (@($example.Objects.Dimensions).Count) -eq 3 -and $example.Lookups.Count -eq 2) ''
        Check 'the committed example: an explicit "default": null means NULL' ($example.Objects[1].Dimensions[0].Default -eq $null -and -not $example.Objects[1].Dimensions[0].HasDefault) ''
        Check 'the committed example has no e-mail address outside contoso' ((Get-Content -LiteralPath $examplePath -Raw) -notmatch '(?i)@(?!contoso)') ''

        Bad 'not JSON' '{ objects: [' '*not valid JSON*'
        Bad 'top level is a list' '[]' '*must be a JSON object*'
        Bad 'unknown top-level key' @{ objects = @(); extra = 1 } "*unknown key 'extra'*"
        Bad 'objects missing' @{ lookups = @{} } '*"objects" must be a list*'
        Bad 'unknown object key' @{ objects = @(@{ name = 'm'; table = 'T'; dimensions = @(Dim 'A' $asIs); colour = 'x' }) } "*unknown key 'colour'*"
        Bad 'unknown dimension key' @{ objects = @(Obj 'm' 'T' @{ name = 'A'; rules = @($asIs); fallback = 'x' }) } "*unknown key 'fallback'*"
        Bad 'unknown rule key' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C'; asIs = $true; likes = 'x' })) } "*unknown key 'likes'*"
        Bad 'unknown lookup entry key' @{ objects = @(); lookups = @{ l = @(@{ key = 'a'; value = 'b'; group = 'c' }) } } "*unknown key 'group'*"
        Bad 'rule with none of like/equals/lookup/asIs' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C'; value = 'E' })) } '*exactly one of like, equals, lookup, asIs*none*'
        Bad 'rule with two kinds' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C'; like = 'a%'; equals = 'a'; value = 'E' })) } '*exactly one of*like, equals*'
        Bad 'like without value' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C'; like = 'a%' })) } "*'value' is required*"
        Bad 'asIs: false' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C'; asIs = $false })) } "*'asIs' must be true*"
        Bad 'asIs with a value' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C'; asIs = $true; value = 'E' })) } "*'value' does not go with asIs*"
        Bad 'lookup with a value' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C'; lookup = 'l'; value = 'E' })) ; lookups = @{ l = @() } } "*'value' does not go with lookup*"
        Bad 'lookup that is not defined' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C'; lookup = 'nope' })) } "*lookup 'nope' is not defined*"
        Bad 'lookup: true (it must name a list)' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C'; lookup = $true })) } "*'lookup' must be text*"
        Bad 'equals that is a number' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C'; equals = 42; value = 'E' })) } "*'equals' must be text*"
        Bad 'no dimensions' @{ objects = @(@{ name = 'm'; table = 'T'; dimensions = @() }) } '*at least one dimension*'
        Bad 'no rules in a dimension' @{ objects = @(Obj 'm' 'T' (Dim 'A' @())) } '*at least one rule*'
        Bad 'default that is a number' @{ objects = @(Obj 'm' 'T' (Dim 'A' @($asIs) 7)) } "*'default' must be text*"
        Bad 'column is not an identifier' @{ objects = @(Obj 'm' 'T' (Dim 'A' @{ column = 'C"; DROP TABLE Feed; --'; asIs = $true })) } '*column*is not a plain name*'
        Bad 'table is not an identifier' @{ objects = @(Obj 'm' 'T x' (Dim 'A' $asIs)) } '*table*is not a plain name*'
        Bad 'object name is not an identifier' @{ objects = @(Obj 'm-1' 'T' (Dim 'A' $asIs)) } '*name*is not a plain name*'
        Bad 'dimension name is not an identifier' @{ objects = @(Obj 'm' 'T' (Dim 'Cost centre' $asIs)) } '*name*is not a plain name*'
        Bad 'dimension name too long for its Rule column' @{ objects = @(Obj 'm' 'T' (Dim ('D' * 60) $asIs)) } '*is not a plain name*'
        Bad 'lookup name is not an identifier' @{ objects = @(); lookups = @{ 'a b' = @() } } '*lookup name*is not a plain name*'
        Bad 'table that is a _Current view' @{ objects = @(Obj 'm' 'T_Current' (Dim 'A' $asIs)) } '*landing table*'
        Bad 'table of 59 characters (view name too long)' @{ objects = @(Obj 'm' ('T' * 59) (Dim 'A' $asIs)) } '*view name*is not a plain name*'
        Bad 'object name twice' @{ objects = @((Obj 'm' 'T1' (Dim 'A' $asIs)), (Obj 'M' 'T2' (Dim 'A' $asIs))) } '*used twice*'
        Bad 'table twice' @{ objects = @((Obj 'm' 'T1' (Dim 'A' $asIs)), (Obj 'n' 't1' (Dim 'A' $asIs))) } '*used by another object*'
        Bad 'dimension name twice (other case)' @{ objects = @(Obj 'm' 'T' @((Dim 'Division' $asIs), (Dim 'division' $asIs))) } '*already made by another dimension*'
        Bad 'dimension "X" and a dimension "XRule"' @{ objects = @(Obj 'm' 'T' @((Dim 'X' $asIs), (Dim 'XRule' $asIs))) } '*already made by another dimension*'
        Bad 'lookup key twice (other case)' @{ objects = @(); lookups = @{ l = @(@{ key = 'cc-1'; value = 'A' }, @{ key = 'CC-1'; value = 'B' }) } } '*listed twice*'
        Bad 'lookup entry without value' @{ objects = @(); lookups = @{ l = @(@{ key = 'cc-1' }) } } "*'value' is required*"
        Bad 'lookups is a list' @{ objects = @(); lookups = @() } '*"lookups" must be an object*'
        CheckThrows 'invalid: a missing file' { Read-MggDimensionRules -Path (Join-Path $work 'nothing.json') } '*not found*'
        $msg = try { Read-MggDimensionRules -Path (Write-Rules @{ objects = @(Obj 'm' 'T' (Dim 'Entity' @($asIs, @{ column = 'C' }))) }) } catch { $_.Exception.Message }
        Check 'invalid: the message names the place (object, dimension, rule number)' ($msg.Contains('objects[1] (m), dimension Entity, rules[2]')) $msg
        Check 'two dimensions may read the same column through different lookups' ($null -ne (Read-MggDimensionRules -Path (Write-Rules @{
            objects = @(Obj 'm' 'T' @((Dim 'A' @{ column = 'C'; lookup = 'one' }), (Dim 'B' @{ column = 'C'; lookup = 'two' })))
            lookups = @{ one = @(@{ key = 'x'; value = '1' }); two = @(@{ key = 'x'; value = '2' }) } }))) ''
    }

    # ============================================================ the feature is off
    $script:S = Open-MggStore -Path (Join-Path $work 'e.db') -DriverPath $DriverPath
    Section 'feature off' {
        $r = Update-MggDimensionViews -Store $script:S -Path (Join-Path $work 'no-such-file.json')
        Check 'off: a missing file returns $null' ($null -eq $r) ''
        CheckEq 'off: no setup table was created' (Q1 'SELECT COUNT(*) FROM sqlite_master WHERE name LIKE ''Dim%''') '0'
    }

    # ============================================================ rule kinds, priority, case, independent dimensions
    Section 'rule kinds and priority' {
        New-Landing 'Exo_Mailbox' @(
            @{ Id = 'm1'; CustomAttribute5 = 'cc-1001'; Department = 'Sales'; Company = 'Contoso Retail'; CountryName = 'netherlands' }   # lookup, other case than the list
            @{ Id = 'm2'; CustomAttribute5 = 'CC-9999'; Department = 'fin-ops'; Company = $null; CountryName = 'Germany' }                  # lookup misses, like FIN% matches (case-insensitive)
            @{ Id = 'm3'; CustomAttribute5 = $null; Department = 'Sales'; Company = 'CONTOSO RETAIL'; CountryName = 'France' }             # equals, other case
            @{ Id = 'm4'; CustomAttribute5 = ''; Department = 'Marketing'; Company = 'Other'; CountryName = $null }                        # asIs
            @{ Id = 'm5'; CustomAttribute5 = $null; Department = '   '; Company = $null; CountryName = $null }                              # blank is not a value: default
            @{ Id = 'm6'; CustomAttribute5 = 'cc-1001'; Department = 'FIN'; Company = 'Contoso Retail'; CountryName = 'Germany' }           # all match: the first rule wins
            @{ Id = 'm7'; CustomAttribute5 = 'o''brien'; Department = $null; Company = $null; CountryName = $null }                        # a quote in a value is data
        )
        $file = Write-Rules @{
            objects = @(Obj 'mailbox' 'Exo_Mailbox' @(
                (Dim 'Entity' @(
                    @{ column = 'CustomAttribute5'; lookup = 'costcodes' },
                    @{ column = 'Department'; like = 'FIN%'; value = 'Contoso Finance' },
                    @{ column = 'Company'; equals = 'Contoso Retail'; value = 'Contoso Retail' },
                    @{ column = 'Department'; asIs = $true })),
                (Dim 'CostCode' @(@{ column = 'CustomAttribute5'; lookup = 'costcodegroups' }) 'None'),
                (Dim 'Country' @(@{ column = 'CountryName'; lookup = 'countries' }) 'Unknown')))
            lookups = @{
                costcodes      = @(@{ key = 'CC-1001'; value = 'Contoso Logistics' }, @{ key = "O'Brien"; value = "Contoso O'Brien" })
                costcodegroups = @(@{ key = 'CC-1001'; value = 'Operations' })
                countries      = @(@{ key = 'Netherlands'; value = 'NL' }, @{ key = 'Germany'; value = 'DE' })
            }
        }
        $res = Update-MggDimensionViews -Store $script:S -Path $file
        Check 'load: one view, 3 dimensions built, no warnings' ($res.Views.Count -eq 1 -and $res.Warnings.Count -eq 0 -and $res.Views[0].View -ceq 'Exo_Mailbox_Dim' -and $res.Views[0].Built -eq 3) ($res | ConvertTo-Json -Depth 4 -Compress)
        CheckEq 'setup tables: 3 dimensions, 6 rules, 5 lookup rows' ("$(Q1 'SELECT COUNT(*) FROM DimDimension')/$(Q1 'SELECT COUNT(*) FROM DimRule')/$(Q1 'SELECT COUNT(*) FROM DimLookup')") '3/6/5'
        CheckEq 'view: same number of rows as _Current' (Q1 'SELECT COUNT(*) FROM Exo_Mailbox_Dim') (Q1 'SELECT COUNT(*) FROM Exo_Mailbox_Current')
        $cols = @((Q 'SELECT * FROM Exo_Mailbox_Dim LIMIT 1')[0].psobject.Properties.Name)
        CheckEq 'view: the table columns first, then a value and a Rule column per dimension, in file order' ($cols[-6..-1] -join ',') 'Entity,EntityRule,CostCode,CostCodeRule,Country,CountryRule'
        Check 'view: the table columns are all there' ($cols -contains 'Department' -and $cols -contains 'CustomAttribute5') ($cols -join ',')

        $e = Row 'Exo_Mailbox_Dim' 'm1'
        Check 'lookup: found whatever the case' ($e.Entity -ceq 'Contoso Logistics' -and $e.EntityRule -ceq '1: CustomAttribute5 lookup costcodes') ($e | ConvertTo-Json -Compress)
        Check 'two dimensions read the same column through different lookups' ($e.CostCode -ceq 'Operations' -and $e.CostCodeRule -ceq '1: CustomAttribute5 lookup costcodegroups') ($e | ConvertTo-Json -Compress)
        CheckEq 'a dimension of its own column (Country lookup, other case)' "$($e.Country)/$($e.CountryRule)" 'NL/1: CountryName lookup countries'
        $e = Row 'Exo_Mailbox_Dim' 'm2'
        Check 'like: case-insensitive; a lookup miss falls through' ($e.Entity -ceq 'Contoso Finance' -and $e.EntityRule -ceq '2: Department like FIN%' -and $e.CostCode -ceq 'None' -and $null -eq $e.CostCodeRule) ($e | ConvertTo-Json -Compress)
        $e = Row 'Exo_Mailbox_Dim' 'm3'
        Check 'equals: case-insensitive' ($e.Entity -ceq 'Contoso Retail' -and $e.EntityRule -ceq '3: Company = Contoso Retail') ($e | ConvertTo-Json -Compress)
        CheckEq 'a dimension with its own default (Country not in the list)' "$($e.Country)/$($e.CountryRule)" 'Unknown/'
        $e = Row 'Exo_Mailbox_Dim' 'm4'
        Check 'asIs: the value is the result' ($e.Entity -ceq 'Marketing' -and $e.EntityRule -ceq '4: Department as-is') ($e | ConvertTo-Json -Compress)
        $e = Row 'Exo_Mailbox_Dim' 'm5'
        Check 'no match (a blank value is not a value): the default text, Rule NULL' ($e.Entity -ceq 'Unassigned' -and $null -eq $e.EntityRule) ($e | ConvertTo-Json -Compress)
        $e = Row 'Exo_Mailbox_Dim' 'm6'
        Check 'priority: the first matching rule wins' ($e.EntityRule -ceq '1: CustomAttribute5 lookup costcodes' -and $e.Entity -ceq 'Contoso Logistics') ($e | ConvertTo-Json -Compress)
        $e = Row 'Exo_Mailbox_Dim' 'm7'
        Check 'a quote in a lookup key and value is data, not SQL' ($e.Entity -ceq "Contoso O'Brien") ($e | ConvertTo-Json -Compress)

        $evil = @{ Table = 'T'; ViewName = 'T_Dim'; Dimensions = @(@{ Name = 'D'; Position = 1; HasDefault = $true; Default = "d'; DROP TABLE Feed; --"; Rules = @(@{ Position = 1; Column = 'C'; Kind = 'like'; Argument = "x' OR 1=1 --"; Value = "e'; DROP TABLE Feed; --" }) }) }
        $sql = (Get-MggDimensionViewSql -Object $evil -Columns 'C').Sql
        $stripped = [regex]::Replace($sql, "'(?:[^']|'')*'", "''")
        CheckEq 'sql: outside the literals there are exactly two statements' ([regex]::Matches($stripped, ';').Count) 2
        Check 'sql: nothing of the values is left outside the literals' ($stripped -notmatch 'DROP TABLE|OR 1=1') $stripped
        CheckEq 'sql: the table is read once' ([regex]::Matches($sql, 'FROM "T_Current"').Count) 1
        Check 'sql: no subquery' ($sql -notmatch '(?i)\(\s*SELECT') $sql
    }

    # ============================================================ reload, missing column, missing table, removed object, name clash
    Section 'reload and changes' {
        New-Landing 'Entra_User' @(@{ Id = 'u1'; companyName = 'Contoso Retail'; department = 'Sales' }, @{ Id = 'u2'; companyName = $null; department = 'Sales' })
        $two = @{
            objects = @(
                (Obj 'mailbox' 'Exo_Mailbox' (Dim 'Division' @{ column = 'Department'; equals = 'Sales'; value = 'Contoso Sales' })),
                (Obj 'user' 'Entra_User' (Dim 'Division' @(@{ column = 'companyName'; asIs = $true }, @{ column = 'department'; equals = 'sales'; value = 'Contoso Sales' }))))
        }
        $res = Update-MggDimensionViews -Store $script:S -Path (Write-Rules $two)
        Check 'reload: two views; the earlier lookups and rules were replaced' ($res.Views.Count -eq 2 -and (Q1 'SELECT COUNT(*) FROM DimLookup') -eq 0 -and (Q1 'SELECT COUNT(*) FROM DimRule') -eq 3) ($res | ConvertTo-Json -Depth 4 -Compress)
        CheckEq 'reload: a changed rule changes the answer (and the old Entity column is gone)' "$((Row 'Exo_Mailbox_Dim' 'm1').Division)/$($null -eq (Row 'Exo_Mailbox_Dim' 'm1').psobject.Properties['Entity'])" 'Contoso Sales/True'
        CheckEq 'reload: a second object works' (Row 'Entra_User_Dim' 'u1').Division 'Contoso Retail'
        CheckEq 'reload: its second rule is numbered 2' (Row 'Entra_User_Dim' 'u2').DivisionRule '2: department = sales'

        $res = Update-MggDimensionViews -Store $script:S -Path (Write-Rules $two)
        Check 'reload: the same file again changes nothing' ($res.Views.Count -eq 2 -and $res.Dropped.Count -eq 0 -and (Q1 'SELECT COUNT(*) FROM DimObject') -eq 2) ''

        # a column that has not landed
        $miss = @{ objects = @(Obj 'user' 'Entra_User' (Dim 'Division' @(@{ column = 'extensionAttribute3'; asIs = $true }, @{ column = 'companyName'; asIs = $true }))) }
        $res = Update-MggDimensionViews -Store $script:S -Path (Write-Rules $miss)
        Check 'missing column: one warning, the view is still made' ($res.Warnings.Count -eq 1 -and $res.Warnings[0].Rule -eq 1 -and $res.Warnings[0].Column -ceq 'extensionAttribute3' -and $res.Warnings[0].Dimension -ceq 'Division' -and $res.Views.Count -eq 1) ($res | ConvertTo-Json -Depth 4 -Compress)
        $e = Row 'Entra_User_Dim' 'u1'
        Check 'missing column: the other rules work and keep their file position (2)' ($e.Division -ceq 'Contoso Retail' -and $e.DivisionRule -ceq '2: companyName as-is') ($e | ConvertTo-Json -Compress)
        $allMissing = @{ objects = @(Obj 'user' 'Entra_User' (Dim 'Division' @{ column = 'extensionAttribute3'; asIs = $true })) }
        $res = Update-MggDimensionViews -Store $script:S -Path (Write-Rules $allMissing)
        $e = Row 'Entra_User_Dim' 'u1'
        Check 'missing column: when every rule is skipped, all rows get the default' ($res.Warnings.Count -eq 1 -and $e.Division -ceq 'Unassigned' -and $null -eq $e.DivisionRule) ($e | ConvertTo-Json -Compress)
        # the column lands with a later load: the next load of the rules picks it up
        $load = Start-MggLoad -Store $script:S -Feed (Feed-Name 'Entra_User')
        $null = Write-MggRows -Store $script:S -Table 'Entra_User' -LoadId $load -Rows @(@{ Id = 'u1'; companyName = 'Contoso Retail'; extensionAttribute3 = 'Contoso Late' })
        Complete-MggLoad -Store $script:S -LoadId $load -Status Complete
        $res = Update-MggDimensionViews -Store $script:S -Path (Write-Rules $allMissing)
        CheckEq 'missing column: once it has landed the rule works and the warning is gone' "$($res.Warnings.Count)/$((Row 'Entra_User_Dim' 'u1').Division)" '0/Contoso Late'

        # a table that is not there
        $gone = @{ objects = @(
            (Obj 'user' 'Entra_User' (Dim 'Division' @{ column = 'companyName'; asIs = $true })),
            (Obj 'site' 'Spo_Site' (Dim 'Division' @{ column = 'WebUrl'; like = '%/finance%'; value = 'Contoso Finance' }))) }
        $res = Update-MggDimensionViews -Store $script:S -Path (Write-Rules $gone)
        Check 'missing table: one warning, no view, the other object is fine' ($res.Warnings.Count -eq 1 -and $res.Warnings[0].Object -ceq 'site' -and $res.Views.Count -eq 1 -and -not (View-Exists 'Spo_Site_Dim')) ($res | ConvertTo-Json -Depth 4 -Compress)
        CheckEq 'missing table: its rules are still stored' (Q1 'SELECT COUNT(*) FROM DimRule WHERE ObjectName = ''site''') '1'
        New-Landing 'Spo_Site' @(@{ Id = 's1'; WebUrl = 'https://contoso.sharepoint.com/sites/Finance-EU' })
        $res = Update-MggDimensionViews -Store $script:S -Path (Write-Rules $gone)
        CheckEq 'missing table: once it exists the view is made' "$($res.Warnings.Count)/$((Row 'Spo_Site_Dim' 's1').Division)" '0/Contoso Finance'

        # an object taken out of the file
        Check 'removed object: its view exists before' (View-Exists 'Spo_Site_Dim') ''
        $res = Update-MggDimensionViews -Store $script:S -Path (Write-Rules @{ objects = @($gone.objects[0]) })
        Check 'removed object: the view is dropped, the other stays, its setup rows are gone' ((-not (View-Exists 'Spo_Site_Dim')) -and (View-Exists 'Entra_User_Dim') -and $res.Dropped -contains 'Spo_Site_Dim' -and (Q1 'SELECT COUNT(*) FROM DimObject') -eq 1 -and (Q1 'SELECT COUNT(*) FROM DimRule') -eq 1) ($res | ConvertTo-Json -Depth 4 -Compress)
        CheckEq 'removed object: the view of an earlier file is gone too' (View-Exists 'Exo_Mailbox_Dim') 'False'
        $res = Update-MggDimensionViews -Store $script:S -Path (Write-Rules @{ objects = @() })
        Check 'an empty object list drops every dimension view' ($res.Views.Count -eq 0 -and -not (View-Exists 'Entra_User_Dim')) ''

        # a dimension named like a column the table has (found when the view is built): that dimension is skipped, the others are made
        New-Landing 'Has_Col' @(@{ Id = 'h'; Country = 'NL'; Department = 'd' })
        $clash = Write-Rules @{ objects = @(Obj 'h' 'Has_Col' @((Dim 'Country' @{ column = 'Department'; asIs = $true }), (Dim 'Unit' @{ column = 'Department'; asIs = $true }))) }
        $res = Update-MggDimensionViews -Store $script:S -Path $clash
        $e = Row 'Has_Col_Dim' 'h'
        Check 'name clash with a table column: WARN, that dimension is skipped, the other is made' ($res.Warnings.Count -eq 1 -and $res.Warnings[0].Dimension -ceq 'Country' -and $res.Warnings[0].Reason -like '*already exists*' -and $e.Country -ceq 'NL' -and $e.Unit -ceq 'd') (($res | ConvertTo-Json -Depth 4 -Compress) + ($e | ConvertTo-Json -Compress))
    }

    # ============================================================ an invalid file changes nothing
    Section 'invalid file keeps the last good state' {
        $okFile = Write-Rules @{ objects = @(Obj 'user' 'Entra_User' (Dim 'Division' @{ column = 'companyName'; asIs = $true })) }
        $null = Update-MggDimensionViews -Store $script:S -Path $okFile
        $before = Q1 'SELECT COUNT(*) FROM DimRule'
        $badFile = Write-Rules @{ objects = @(Obj 'user' 'Entra_User' (Dim 'Division' @{ column = 'a'; like = 'x%' })) } 'bad.json'
        CheckThrows 'invalid file: refused with the reason' { Update-MggDimensionViews -Store $script:S -Path $badFile } "*'value' is required*"
        Check 'invalid file: rules and view are as they were' ((Q1 'SELECT COUNT(*) FROM DimRule') -eq $before -and (View-Exists 'Entra_User_Dim')) ''
    }

    # ============================================================ performance
    Section 'performance' {
        $big = 'Big_Mailbox'
        Register-MggFeed -Store $script:S -Name 'f-big' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables $big
        $load = Start-MggLoad -Store $script:S -Feed 'f-big'
        $depts = 'FIN-Ops', 'Sales', 'HR', 'IT-Core', $null, 'Legal'
        $batch = [System.Collections.Generic.List[hashtable]]::new()
        for ($i = 0; $i -lt $BigRows; $i++) {
            $batch.Add(@{ Id = "id$i"; CustomAttribute5 = $(if ($i % 3 -eq 0) { 'cc-' + (1000 + $i % 40) } else { $null }); Department = $depts[$i % 6]; Company = $(if ($i % 5 -eq 0) { 'Contoso Retail' } else { 'Other' }) })
            if ($batch.Count -eq 5000 -or $i -eq $BigRows - 1) { $null = Write-MggRows -Store $script:S -Table $big -LoadId $load -Rows $batch.ToArray(); $batch.Clear() }
        }
        Complete-MggLoad -Store $script:S -LoadId $load -Status Complete
        $codes = @(for ($i = 0; $i -lt 40; $i++) { @{ key = "CC-$(1000 + $i)"; value = "Contoso Unit $i" } })
        $groups = @(for ($i = 0; $i -lt 40; $i++) { @{ key = "CC-$(1000 + $i)"; value = "Group $($i % 4)" } })
        $file = Write-Rules @{
            objects = @(Obj 'big' $big @(
                (Dim 'Entity' @(
                    @{ column = 'CustomAttribute5'; lookup = 'codes' },
                    @{ column = 'Department'; like = 'FIN%'; value = 'Contoso Finance' },
                    @{ column = 'Company'; equals = 'Contoso Retail'; value = 'Contoso Retail' },
                    @{ column = 'Department'; asIs = $true })),
                (Dim 'EntityGroup' @(@{ column = 'CustomAttribute5'; lookup = 'groups' }, @{ column = 'Department'; like = 'FIN%'; value = 'Corporate' })),
                (Dim 'Division' @(@{ column = 'Department'; asIs = $true }))))
            lookups = @{ codes = $codes; groups = $groups }
        }
        $null = Update-MggDimensionViews -Store $script:S -Path $file
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $n = [int](Q1 'SELECT COUNT(*) FROM Big_Mailbox_Dim')
        $tCount = $sw.Elapsed.TotalSeconds
        $sw.Restart()
        $agg = @(Q 'SELECT Entity, EntityGroup, COUNT(*) AS N FROM Big_Mailbox_Dim GROUP BY Entity, EntityGroup')
        $tGroup = $sw.Elapsed.TotalSeconds
        $sw.Restart()
        $all = @(Q 'SELECT Id, Entity, EntityRule, EntityGroup, EntityGroupRule, Division FROM Big_Mailbox_Dim')
        $tAll = $sw.Elapsed.TotalSeconds
        $sw.Restart()
        $null = Update-MggDimensionViews -Store $script:S -Path $file
        $tLoad = $sw.Elapsed.TotalSeconds
        Write-Host ("INFO {0} rows, 3 dimensions, 2 lookup joins: COUNT(*) {1:N2} s, GROUP BY Entity, EntityGroup {2:N2} s ({3} groups), read all rows {4:N2} s, reload of the rules {5:N2} s" -f $n, $tCount, $tGroup, $agg.Count, $tAll, $tLoad)
        CheckEq "performance: $BigRows rows in the view" $n $BigRows
        CheckEq 'performance: every row read back' $all.Count $BigRows
        Check 'performance: the grouped read of the whole view takes under 5 s' ($tGroup -lt 5) "took $tGroup s"
    }

    # ============================================================ the runner
    Section 'runner' {
        $cfgDir = Join-Path $work 'cfg'
        $null = New-Item -ItemType Directory -Path (Join-Path $cfgDir 'collectors'), (Join-Path $cfgDir 'logs')
        $cfg = @{ tenantName = 'contoso'; database = (Join-Path $work 'runner\mgg.db'); auth = @{ tenantId = '00000000-0000-0000-0000-000000000000'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = ('0' * 40) }
                  paths = @{ collectors = (Join-Path $cfgDir 'collectors'); logs = (Join-Path $cfgDir 'logs'); driver = $DriverPath; setups = (Join-Path $cfgDir 'nosetups') } }
        $cfgPath = Join-Path $cfgDir 'mgg.json'
        [IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
        $runner = Join-Path $root 'src\Invoke-Mgg.ps1'
        $out = & pwsh -NoProfile -File $runner -ConfigPath $cfgPath 2>&1 | Out-String
        $code = $LASTEXITCODE
        Check 'runner: no rules file: exit 0, no dimension line' ($code -eq 0 -and $out -notmatch ' dimension ') "exit $code $out"
        $rdb = Open-MggStore -Path (Join-Path $work 'runner\mgg.db') -DriverPath $DriverPath
        CheckEq 'runner: no rules file: no Dim table in the database' (@(Invoke-MggQuery -Store $rdb -Sql 'SELECT name FROM sqlite_master WHERE name LIKE ''Dim%''').Count) '0'
        # a landing table made by hand, as a collector would
        Register-MggFeed -Store $rdb -Name 'f-rt' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Rt_Thing'
        $l = Start-MggLoad -Store $rdb -Feed 'f-rt'
        $null = Write-MggRows -Store $rdb -Table 'Rt_Thing' -LoadId $l -Rows @(@{ Id = '1'; Department = 'Sales' })
        Complete-MggLoad -Store $rdb -LoadId $l -Status Complete
        Close-MggStore -Store $rdb
        $rules = @{ objects = @(
            (Obj 'thing' 'Rt_Thing' (Dim 'Unit' @(@{ column = 'Department'; asIs = $true }, @{ column = 'NoSuchColumn'; asIs = $true }))),
            (Obj 'nothing' 'Rt_Nothing' (Dim 'Unit' @{ column = 'X'; asIs = $true }))) }
        $null = Write-Rules $rules 'cfg\dimension-rules.json'
        $out = & pwsh -NoProfile -File $runner -ConfigPath $cfgPath 2>&1 | Out-String
        $code = $LASTEXITCODE
        Check 'runner: the rules file next to the config is used: exit 0 and a view line' ($code -eq 0 -and $out -match 'INFO dimension object=thing view=Rt_Thing_Dim') "exit $code $out"
        Check 'runner: one WARN line for the missing column and one for the missing table' (([regex]::Matches($out, ' WARN dimension ')).Count -eq 2 -and $out -match 'NoSuchColumn' -and $out -match 'Rt_Nothing') $out
        $null = Write-Rules '{ "objects": [ { "name": "thing" } ] }' 'cfg\dimension-rules.json'
        $out = & pwsh -NoProfile -File $runner -ConfigPath $cfgPath 2>&1 | Out-String
        $code = $LASTEXITCODE
        Check 'runner: an invalid file is an ERROR line with the reason and exit code 1' ($code -eq 1 -and $out -match 'ERROR dimension .*table.*required') "exit $code $out"
        $rdb = Open-MggStore -Path (Join-Path $work 'runner\mgg.db') -DriverPath $DriverPath
        CheckEq 'runner: the invalid file left the last good view' (@(Invoke-MggQuery -Store $rdb -Sql 'SELECT 1 FROM sqlite_master WHERE name = ''Rt_Thing_Dim''').Count) '1'
        Close-MggStore -Store $rdb
    }
}
finally {
    if ($script:S) { try { Close-MggStore -Store $script:S } catch { } }
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "PASS $($script:pass) / FAIL $($script:fail)"
exit $script:fail
