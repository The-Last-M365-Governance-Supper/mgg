<#
.SYNOPSIS  Tests of src\Import-MggRows.ps1 (DESIGN.md section 4b): modes, ledger, values as received, rejects, a failed run keeping the previous data, on the SQLite
           provider and on an in-memory provider (the second proves the script goes through the store contract only).
READS:  src\Import-MggRows.ps1, src\lib\*.psm1, the SQLite driver in lib\sqlite (the SQLite part only).
WRITES: a temporary deployment under $env:TEMP, removed at the end. No network.
Exit code = number of failed checks.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-import-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$utf8 = [Text.UTF8Encoding]::new($false)
$script1 = Join-Path $root 'src\Import-MggRows.ps1'
function Run([string]$Cfg, [scriptblock]$Rows, [string[]]$Arg) {
    # the pipeline of a script, in a process of its own: what the script returns, its output and its exit code. Everything the wrapper needs is written into it.
    $w = Join-Path $tmp ('w' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.ps1')
    $q = { param($t) "'" + ([string]$t).Replace("'", "''") + "'" }
    $pairs = @(); for ($i = 0; $i -lt $Arg.Count; $i++) { if ($Arg[$i] -like '-*') { $nm = $Arg[$i].Substring(1); if ($i + 1 -lt $Arg.Count -and $Arg[$i + 1] -notlike '-*') { $pairs += "$nm = " + $(if ($nm -eq 'Key') { '@(' + (& $q $Arg[$i + 1]) + ')' } else { & $q $Arg[$i + 1] }); $i++ } else { $pairs += "$nm = `$true" } } }
    $args2 = '@{ ' + ($pairs -join '; ') + ' }'
    [IO.File]::WriteAllText($w, "`$ErrorActionPreference = 'Stop'`n`$A = $args2`ntry { `$r = & { $Rows } | & $(& $q $script1) -ConfigPath $(& $q $Cfg) @A } catch { Write-Host `"PIPELINE: `$(`$_.Exception.Message)`"; exit 7 }`nif (`$null -ne `$r) { `$r | ConvertTo-Json -Compress -Depth 4 }`n`"EXIT=`$LASTEXITCODE`"`n", $utf8)
    $out = & pwsh -NoProfile -File $w 2>&1 | Out-String
    $json = [regex]::Match($out, '(?m)^\{.*\}\s*$').Value
    [pscustomobject]@{ Out = $out; Result = $(if ($json) { $json | ConvertFrom-Json } else { $null }); Exit = [regex]::Match($out, 'EXIT=(\d+)').Groups[1].Value }
}try {
$drv = Join-Path (Join-Path $root 'lib') 'sqlite'
if (-not (Test-Path (Join-Path $drv 'Microsoft.Data.Sqlite.dll'))) { Write-Host 'SKIPPED: the SQLite part needs the driver' }
else {
    $db = Join-Path $tmp 'mgg.db'
    $cfgFile = Join-Path $tmp 'config.json'
    [IO.File]::WriteAllText($cfgFile, (@{ tenantName = 'contoso'; database = $db; paths = @{ driver = $drv; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json), $utf8)
    Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
    function Rows([string]$Sql) { $s = Open-MggStore -Path $db -DriverPath $drv; try { @(Invoke-MggQuery -Store $s -Sql $Sql) } finally { Close-MggStore -Store $s } }

    $r = Run $cfgFile { [pscustomobject]@{ Id = '007'; Name = 'Alice'; Score = 3 }; [pscustomobject]@{ Id = '008'; Name = 'Bob'; Score = 4.5 }; @{ Id = '009'; Name = $null; Score = 5 } } @('-Table', 'Local_Rooms', '-Mode', 'Replace')
    Check 'I1 Replace: Complete, 3 received, 3 written, 0 rejected, exit 0' ($r.Result.Status -eq 'Complete' -and $r.Result.Received -eq 3 -and $r.Result.Written -eq 3 -and $r.Result.Rejected -eq 0 -and $r.Exit -in '0', '') $r.Out
    $cur = Rows 'SELECT * FROM Local_Rooms_Current ORDER BY Id'
    Check 'I1 the rows are there through <Table>_Current; "007" stayed text (no guessing from the name or the look), 4.5 stayed a number' ($cur.Count -eq 3 -and $cur[0].Id -ceq '007' -and $cur[1].Score -eq 4.5 -and $null -eq $cur[2].Name)
    $types = Rows "SELECT name, type FROM pragma_table_info('Local_Rooms')"
    Check 'I1 column types come from the values: Id and Name TEXT' (($types | Where-Object name -eq 'Id').type -eq 'TEXT' -and ($types | Where-Object name -eq 'Name').type -eq 'TEXT')
    $fr = Rows "SELECT * FROM Feed_Freshness WHERE Feed = 'import-local-rooms'"
    Check 'I1 the ledger has the run: the feed is in Feed_Freshness with a Complete load, not stale, 3 rows' ($fr.Count -eq 1 -and $fr[0].LastLoadStatus -eq 'Complete' -and $fr[0].IsStale -eq 0 -and $fr[0].Rows -eq 3)
    $r = Run $cfgFile { [pscustomobject]@{ Id = '010'; Name = 'Carol'; Score = 1 } } @('-Table', 'Local_Rooms', '-Mode', 'Replace')
    Check 'I2 a second Replace is the whole content: 1 row now' ((Rows 'SELECT * FROM Local_Rooms_Current').Count -eq 1 -and $r.Result.Status -eq 'Complete')
    $r = Run $cfgFile { } @('-Table', 'Local_Rooms', '-Mode', 'Replace')
    Check 'I3 an empty input is a failed run (exit 1) and the previous content stays' ($r.Result.Status -eq 'Failed' -and $r.Exit -eq '1' -and $r.Result.Error -like '*no row came in*' -and (Rows 'SELECT * FROM Local_Rooms_Current').Count -eq 1) $r.Out
    $r = Run $cfgFile { [pscustomobject]@{ Id = '1' }; throw 'the source broke (test)' } @('-Table', 'Local_Rooms', '-Mode', 'Replace')
    $cur = Rows 'SELECT * FROM Local_Rooms_Current'
    Check 'I4 a pipeline that dies in the middle: the previous content is still what is shown' ($cur.Count -eq 1 -and $cur[0].Id -eq '010') (($cur | Out-String) + $r.Out)
    $ledger = Rows "SELECT Status FROM ""Load"" WHERE Feed = 'import-local-rooms' ORDER BY LoadId DESC LIMIT 1"
    Check 'I4 ... and the ledger does not call that run Complete' ($ledger[0].Status -ne 'Complete') ($ledger | Out-String)
    $r = Run $cfgFile { } @('-Table', 'Local_Rooms', '-Mode', 'Replace', '-AllowEmpty')
    Check 'I3 with -AllowEmpty an empty input is accepted as the new, empty content' ($r.Result.Status -eq 'Complete' -and (Rows 'SELECT * FROM Local_Rooms_Current').Count -eq 0)
    $r = Run $cfgFile { 1; 'text'; [pscustomobject]@{ Id = 'ok'; V = 'x' } } @('-Table', 'Local_Rooms', '-Mode', 'Replace')
    $rej = Rows 'SELECT * FROM Local_Rooms_Reject_Current ORDER BY RowNumber'
    Check 'I5 values that are not rows (a number, a text) are rejected with the row number and the reason; the good row is stored' ($r.Result.Written -eq 1 -and $r.Result.Rejected -eq 2 -and $rej.Count -eq 2 -and $rej[0].RowNumber -eq 1 -and $rej[0].Reason -like '*not an object*') $r.Out
    $r = Run $cfgFile { [pscustomobject]@{ Id = 'ok' } } @('-Table', 'Local_Rooms', '-Mode', 'Replace')
    Check 'I5 the reject table holds the rejects of the last run only' ((Rows 'SELECT * FROM Local_Rooms_Reject_Current').Count -eq 0)

    $r = Run $cfgFile { [pscustomobject]@{ A = 1 }; [pscustomobject]@{ A = 2 } } @('-Table', 'Local_Log', '-Mode', 'Append')
    $r = Run $cfgFile { [pscustomobject]@{ A = 3 }; [pscustomobject]@{ A = 2 } } @('-Table', 'Local_Log', '-Mode', 'Append')
    Check 'I6 Append: the rows of both runs are there (4), each with its own ImportKey' ((Rows 'SELECT * FROM Local_Log_Current').Count -eq 4 -and (Rows 'SELECT DISTINCT ImportKey FROM Local_Log_Current').Count -eq 4) $r.Out

    $r = Run $cfgFile { [pscustomobject]@{ Id = 'a'; V = 1; W = 'x' }; [pscustomobject]@{ Id = 'b'; V = 2; W = 'y' }; [pscustomobject]@{ Id = 'c'; V = 3; W = 'z' } } @('-Table', 'Local_Things', '-Mode', 'Upsert', '-Key', 'Id')
    $r = Run $cfgFile { [pscustomobject]@{ Id = 'b'; V = 20 }; [pscustomobject]@{ Id = 'd'; V = 4; W = 'w' }; [pscustomobject]@{ Name = 'no key' }; [pscustomobject]@{ Id = ''; V = 9 } } @('-Table', 'Local_Things', '-Mode', 'Upsert', '-Key', 'Id')
    $cur = Rows 'SELECT * FROM Local_Things_Current ORDER BY Id'
    Check 'I7 Upsert: b is replaced (V 20, W carried), d is added, a and c stay; the rows without a key are rejected' ($cur.Count -eq 4 -and ($cur | Where-Object Id -eq 'b').V -eq 20 -and ($cur | Where-Object Id -eq 'b').W -eq 'y' -and $r.Result.Written -eq 2 -and $r.Result.Rejected -eq 2) ($r.Out + ($cur | Out-String))
    Check 'I7 the reject table says which rows and why' ((Rows 'SELECT * FROM Local_Things_Reject_Current').Count -eq 2 -and (Rows 'SELECT Reason FROM Local_Things_Reject_Current ORDER BY RowNumber')[0].Reason -like "*key column 'Id'*")

    $r = Run $cfgFile { [pscustomobject]@{ A = 1 } } @('-Table', 'Local_Things', '-Mode', 'Replace')
    Check 'I8 the mode of an existing table cannot be changed: exit 2 and the reason' ($r.Exit -eq '2' -and $r.Out -like '*imported with a delta feed*') $r.Out
    $r = Run $cfgFile { [pscustomobject]@{ A = 1 } } @('-Table', 'Feed', '-Mode', 'Replace')
    Check 'I8 an engine table name is refused' ($r.Exit -eq '2' -and ($r.Out -like '*engine table*' -or $r.Out -like '*Invalid table*')) $r.Out
    $r = Run $cfgFile { [pscustomobject]@{ A = 1 } } @('-Table', 'X1', '-Mode', 'Upsert')
    Check 'I8 Upsert without -Key is refused' ($r.Exit -eq '2' -and $r.Out -like '*needs -Key*') $r.Out
    $r = Run $cfgFile { [pscustomobject]@{ A = 1 } } @('-Table', 'X1', '-Mode', 'Append', '-Key', 'A')
    Check 'I8 -Key with another mode is refused' ($r.Exit -eq '2' -and $r.Out -like '*-Key is for -Mode Upsert only*') $r.Out
    $r = Run $cfgFile { [pscustomobject]@{ A = 'x'; 'bad name' = 1 } } @('-Table', 'Local_Names', '-Mode', 'Replace')
    Check 'I9 a property whose name is not a plain name becomes a plain column name (the engine''s rule for objects), nothing is lost' ($r.Result.Written -eq 1 -and ((Rows "SELECT name FROM pragma_table_info('Local_Names')").name -contains 'bad_name')) $r.Out
}

# the in-memory provider: the script goes through the contract only
$fake = Join-Path $tmp 'Contoso.Store.Memory.psm1'
$fakeText = @'
param([hashtable]$Seam)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$script:Feeds = @{}; $script:Loads = @{}; $script:Next = 1
function Note([string]$n) { Add-Content -LiteralPath $env:MGG_FAKE_CALLS -Value $n }
function Open-MggStore { [CmdletBinding()] param([string]$Path, [string]$DriverPath, [switch]$ReadOnly, $Settings, [string]$ConfigDir) Note 'Open'; @{ Path = 'memory://x' } }
function Close-MggStore { [CmdletBinding()] param($Store) Note 'Close' }
function Register-MggFeed { [CmdletBinding()] param($Store, [string]$Name, [string]$Shape, [string]$Connector, [int]$CadenceMinutes, [string[]]$Tables, $Identity, [string]$Description) Note "Register:${Name}:$Shape"; $script:Feeds[$Name] = [pscustomobject]@{ Name = $Name; Shape = $Shape } }
function Get-MggFeed { [CmdletBinding()] param($Store, [string]$Name) if ($script:Feeds.ContainsKey($Name)) { $script:Feeds[$Name] } }
function Get-MggFeedState { [CmdletBinding()] param($Store, [string]$Feed) @{} }
function Start-MggLoad { [CmdletBinding()] param($Store, [string]$Feed, [switch]$Baseline) $id = [long]($script:Next++); $script:Loads[$id] = $Feed; Note "Start:$Feed$(if ($Baseline) { ':baseline' })"; [long]$id }
function Write-MggRows { [CmdletBinding()] param($Store, [string]$Table, $Rows, [long]$LoadId)
    foreach ($r in @($Rows)) { if ($r.Name -eq 'BAD') { throw 'the store refuses this row (fake)' } }
    Note "Write:${Table}:$(@($Rows).Count)"; @($Rows).Count }
function Complete-MggLoad { [CmdletBinding()] param($Store, [long]$LoadId, [string]$Status, [string]$Error, $State) Note "Complete:$($script:Loads[$LoadId]):$Status" }
function Update-MggCurrentView { [CmdletBinding()] param($Store, [string]$Feed) Note "View:$Feed"; @() }
$required = @((Import-PowerShellDataFile (Join-Path $Seam.LibDir 'Mgg.StoreContract.psd1')).Required.Values | ForEach-Object { $_ })
$defined = @([regex]::Matches([IO.File]::ReadAllText($PSCommandPath), '(?m)^function ([\w-]+)') | ForEach-Object { $_.Groups[1].Value })
. ([scriptblock]::Create((@($required | Where-Object { $defined -notcontains $_ } | ForEach-Object { "function $_ { param([Parameter(ValueFromRemainingArguments)]`$Rest) Note '$_' }" }) -join "`n")))
Export-ModuleMember -Function $required
'@
[IO.File]::WriteAllText($fake, $fakeText, $utf8)
$cfg = Join-Path $tmp 'fake.json'
[IO.File]::WriteAllText($cfg, (@{ tenantName = 'contoso'; store = @{ provider = 'memory'; providerPath = $fake } } | ConvertTo-Json -Depth 4), $utf8)
$calls = Join-Path $tmp 'calls.txt'; $env:MGG_FAKE_CALLS = $calls
$r = Run $cfg { [pscustomobject]@{ Id = 1; Name = 'ok' }; [pscustomobject]@{ Id = 2; Name = 'BAD' }; [pscustomobject]@{ Id = 3; Name = 'ok' } } @('-Table', 'Mem_T', '-Mode', 'Replace')
$c = if (Test-Path $calls) { @(Get-Content $calls) } else { @() }
Check 'M1 on the in-memory provider the run completes: 3 received, 2 written, 1 rejected (the row the store refused), through the contract' ($r.Result.Status -eq 'Complete' -and $r.Result.Received -eq 3 -and $r.Result.Written -eq 2 -and $r.Result.Rejected -eq 1) ($r.Out + ($c -join ' '))
Check 'M1 the contract calls: open, both feeds registered (sweep), loads started, the batch tried then the rows alone, the reject table written, both loads completed, views, close' (($c -contains 'Register:import-mem-t:sweep') -and ($c -contains 'Register:import-mem-t-reject:sweep') -and ($c -contains 'Write:Mem_T:1') -and ($c -contains 'Write:Mem_T_Reject:1') -and ($c -contains 'Complete:import-mem-t:Complete') -and ($c -contains 'Complete:import-mem-t-reject:Complete') -and ($c -contains 'View:import-mem-t') -and $c[-1] -eq 'Close' -and $c[0] -eq 'Open') ($c -join ' ')
[IO.File]::Delete($calls)
$r = Run $cfg { [pscustomobject]@{ Id = 1; Name = 'BAD' } } @('-Table', 'Mem_T', '-Mode', 'Replace')
$c = @(Get-Content $calls)
Check 'M2 when no row can be stored the load is Failed (nothing replaces the previous data), the reject table still says why, exit 1' ($r.Result.Status -eq 'Failed' -and $r.Exit -eq '1' -and ($c -contains 'Complete:import-mem-t:Failed') -and ($c -contains 'Write:Mem_T_Reject:1')) ($c -join ' ')
[IO.File]::Delete($calls)
$r = Run $cfg { [pscustomobject]@{ Id = 1 } } @('-Table', 'Mem_U', '-Mode', 'Upsert', '-Key', 'Id')
$c = @(Get-Content $calls)
Check 'M3 Upsert registers a delta feed and its first load is a baseline' (($c -contains 'Register:import-mem-u:delta') -and ($c -contains 'Start:import-mem-u:baseline')) ($c -join ' ')
Check 'M4 the script and its module name no SQL and no driver' (([IO.File]::ReadAllText($script1) + [IO.File]::ReadAllText((Join-Path $root 'src\lib\Mgg.Import.psm1'))) -cnotmatch 'SELECT |INSERT |Invoke-MggQuery|Invoke-MggNonQuery|(?i)sqlite')
}
finally { $env:MGG_FAKE_CALLS = $null; Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-Import: $script:pass passed, $script:fail failed"
exit $script:fail
