<#
.SYNOPSIS  Tests of customer files as tables (docs\setup-tables.md): Import-MggSetupTable and the runner's setup-tables folder.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Invoke-Mgg.ps1, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs, logs and CSV files under $env:TEMP, removed at the end. Never config\, store\ or logs\.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester. No network.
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

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
function Throws([scriptblock]$Do, [string]$Like) { try { $null = & $Do; $false } catch { $script:lastError = $_.Exception.Message; $_.Exception.Message -like $Like } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-setuptables-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$dir = Join-Path $tmp 'setup-tables'
$null = New-Item -ItemType Directory -Force -Path $dir
$db = Join-Path $tmp 'mgg.db'
function Put([string]$Name, [string]$Text, [switch]$Bom) { $p = Join-Path $dir $Name; [IO.File]::WriteAllText($p, $Text, [Text.UTF8Encoding]::new([bool]$Bom)); $p }
$s = $null

try {
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    function Q([string]$Sql) { , @(Invoke-MggQuery -Store $s -Sql $Sql) }

    # ---------------------------------------------------------------- T1 a file becomes a table
    $cat = Put 'ProductCatalogue.csv' "Product name,String ID,Category`r`nContoso One,CONTOSO_ONE,User Core`r`n`"Contoso, Extra`",CONTOSO_X,`r`n`r`nContoso Free,CONTOSO_FREE,Free`r`n" -Bom
    $r = Import-MggSetupTable -Store $s -Path $cat
    Check 'T1 table name is Setup_<file name>' ($r.Table -eq 'Setup_ProductCatalogue')
    Check 'T1 three rows, the empty line skipped' ($r.Rows -eq 3 -and $r.Result -eq 'loaded') "rows=$($r.Rows)"
    Check 'T1 header names with a space kept as they are' (($r.Columns -join '|') -eq 'Product name|String ID|Category')
    $d = Q 'SELECT [Product name] AS P, [String ID] AS S, Category AS C FROM Setup_ProductCatalogue ORDER BY rowid'
    Check 'T1 values, including a comma inside quotes' ($d[1].P -eq 'Contoso, Extra' -and $d[0].C -eq 'User Core')
    Check 'T1 an empty cell is NULL' ($d[1].C -is [DBNull] -or $null -eq $d[1].C)
    Check 'T1 byte order mark is not part of the first column name' ((Q "SELECT name FROM pragma_table_info('Setup_ProductCatalogue') ORDER BY cid")[0].name -eq 'Product name')

    # ---------------------------------------------------------------- T2 unchanged, changed, columns changed
    $r = Import-MggSetupTable -Store $s -Path $cat
    Check 'T2 same file again: unchanged, rows reported' ($r.Result -eq 'unchanged' -and $r.Rows -eq 3)
    $null = Put 'ProductCatalogue.csv' "Product name,String ID,Category,Price`r`nContoso One,CONTOSO_ONE,User Core,12.5`r`n"
    $r = Import-MggSetupTable -Store $s -Path $cat
    $d = Q 'SELECT * FROM Setup_ProductCatalogue'
    Check 'T2 changed file replaces the table, new column included' ($r.Result -eq 'loaded' -and $d.Count -eq 1 -and $d[0].Price -eq '12.5')
    Check 'T2 a number stays the text that was in the file' ($d[0].Price -is [string])
    $null = Invoke-MggNonQuery -Store $s -Sql 'DROP TABLE Setup_ProductCatalogue'
    $r = Import-MggSetupTable -Store $s -Path $cat
    Check 'T2 table removed by hand: loaded again although the file is the same' ($r.Result -eq 'loaded' -and (Q 'SELECT * FROM Setup_ProductCatalogue').Count -eq 1)

    # ---------------------------------------------------------------- T3 header only
    $h = Put 'Baseline.csv' "GroupName,Licence,Plan`r`n"
    $r = Import-MggSetupTable -Store $s -Path $h
    Check 'T3 header only: an empty table with the columns' ($r.Rows -eq 0 -and (Q "SELECT name FROM pragma_table_info('Setup_Baseline')").Count -eq 3)

    # ---------------------------------------------------------------- T4 refused, and the last good table stays
    Check 'T4 file name that is not a plain name' (Throws { Import-MggSetupTable -Store $s -Path (Put 'my file.csv' "A`r`n1`r`n") } '*file name*')
    Check 'T4 file name with a quote' (Throws { Import-MggSetupTable -Store $s -Path (Put "x'y.csv" "A`r`n1`r`n") } '*file name*')
    Check 'T4 empty file' (Throws { Import-MggSetupTable -Store $s -Path (Put 'Empty.csv' '') } '*empty*')
    Check 'T4 column twice (case ignored)' (Throws { Import-MggSetupTable -Store $s -Path (Put 'Twice.csv' "A,a`r`n1,2`r`n") } '*twice*')
    Check 'T4 column without a name' (Throws { Import-MggSetupTable -Store $s -Path (Put 'NoName.csv' "A,,C`r`n1,2,3`r`n") } '*no name*')
    Check 'T4 column name with a bracket' (Throws { Import-MggSetupTable -Store $s -Path (Put 'Bracket.csv' "A],B`r`n1,2`r`n") } '*not usable*')
    Check 'T4 missing file' (Throws { Import-MggSetupTable -Store $s -Path (Join-Path $dir 'Nope.csv') } '*not found*')
    $null = Put 'ProductCatalogue.csv' "A,A`r`n1,2`r`n"
    Check 'T4 a good table whose file turns bad: refused' (Throws { Import-MggSetupTable -Store $s -Path $cat } '*twice*')
    Check 'T4 ...and the last good table is still there' ((Q 'SELECT * FROM Setup_ProductCatalogue')[0].Price -eq '12.5')
    Check 'T4 none of the refused files made a table' ((Q "SELECT name FROM sqlite_master WHERE name LIKE 'Setup\_%' ESCAPE '\' ORDER BY name").Count -eq 4)      # Setup_Exception and Setup_FindingSetting are engine tables (schema.sql)

    # ---------------------------------------------------------------- T5 a view over a setup table and landed data
    $null = Put 'ProductCatalogue.csv' "String ID,Category`r`nCONTOSO_ONE,User Core`r`nCONTOSO_FREE,Free`r`n"
    $null = Import-MggSetupTable -Store $s -Path $cat
    Register-MggFeed -Store $s -Name 'demo-lic' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_Lic'
    $id = Start-MggLoad -Store $s -Feed 'demo-lic'
    $null = Write-MggRows -Store $s -Table 'Demo_Lic' -LoadId $id -Rows ([System.Collections.IDictionary[]]@([ordered]@{ Part = 'contoso_one'; Units = 5 }, [ordered]@{ Part = 'CONTOSO_OTHER'; Units = 2 }))
    Complete-MggLoad -Store $s -LoadId $id -Status Complete
    $null = Update-MggCurrentView -Store $s -Feed 'demo-lic'
    $d = Q "SELECT l.Part, COALESCE(c.Category, 'Unknown') AS Category FROM Demo_Lic_Current l LEFT JOIN Setup_ProductCatalogue c ON c.[String ID] = l.Part COLLATE NOCASE ORDER BY l.Units DESC"
    Check 'T5 joined: known product gets its category, unknown stays visible' ($d.Count -eq 2 -and $d[0].Category -eq 'User Core' -and $d[1].Category -eq 'Unknown')
    Close-MggStore -Store $s; $s = $null

    # ---------------------------------------------------------------- T6 the runner loads the folder
    Remove-Item (Join-Path $dir '*') -Force
    $null = Put 'Prices.csv' "Part,Price`r`nCONTOSO_ONE,10`r`n"
    $configFile = Join-Path $tmp 'mgg.json'
    $collectors = Join-Path $tmp 'collectors'; $null = New-Item -ItemType Directory -Force -Path $collectors
    @{ tenantName = 'contoso'; auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = ('0' * 40) }; database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); collectors = $collectors; setups = (Join-Path $tmp 'none'); setupTables = $dir } } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $configFile -Encoding utf8
    $runner = Join-Path $root 'src\Invoke-Mgg.ps1'
    $o = & pwsh -NoProfile -File $runner -ConfigPath $configFile -List 2>&1 | Out-String
    $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
    $loaded = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE name = 'Setup_Prices'").Count
    Close-MggStore -Store $s; $s = $null
    if ($loaded -eq 0) {
        # -List may stop before the store is touched; a plain run with no collectors is the other way in
        $o = & pwsh -NoProfile -File $runner -ConfigPath $configFile 2>&1 | Out-String
        $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
        $loaded = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE name = 'Setup_Prices'").Count
        Close-MggStore -Store $s; $s = $null
    }
    Check 'T6 runner: the file in the folder is a table' ($loaded -eq 1) $o
    Check 'T6 runner: log line for the load' ($o -match 'INFO setup .*table=Setup_Prices .*rows=1') $o
    $o = & pwsh -NoProfile -File $runner -ConfigPath $configFile 2>&1 | Out-String
    Check 'T6 runner: unchanged file is not logged again' ($o -notmatch 'INFO setup ') $o
    $null = Put 'Prices.csv' "Part,Part`r`n1,2`r`n"
    $o = & pwsh -NoProfile -File $runner -ConfigPath $configFile 2>&1 | Out-String
    Check 'T6 runner: a bad file stops the run with exit 2 and says which file' ($LASTEXITCODE -eq 2 -and $o -match 'setup table' -and $o -match 'Prices\.csv') "code=$LASTEXITCODE $o"
}
finally {
    if ($s) { Close-MggStore -Store $s }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host "`n$($script:pass) passed, $($script:fail) failed"
exit $script:fail
