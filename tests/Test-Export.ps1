<#
.SYNOPSIS  Tests of the flat export: src\lib\Mgg.Export.psm1, Open-MggStore -ReadOnly and src\Export-MggView.ps1 (DESIGN.md section 11, docs\export.md).
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Export.psm1, src\Export-MggView.ps1, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs, logs and CSV files under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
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
foreach ($m in 'Mgg.Store', 'Mgg.Export') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
function Throws([scriptblock]$Do, [string]$Like) { try { $null = & $Do; $script:lastError = ''; $false } catch { $script:lastError = $_.Exception.Message; $_.Exception.Message -like $Like } }
function Section([string]$Name, [scriptblock]$Do) { try { & $Do } catch { Check "$Name (section aborted)" $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-export-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$db = Join-Path $tmp 'mgg.db'
$out = Join-Path $tmp 'out'
$logs = Join-Path $tmp 'logs'
$configFile = Join-Path $tmp 'mgg.json'
$script = Join-Path $root 'src\Export-MggView.ps1'
$bom = [byte[]](0xEF, 0xBB, 0xBF)
$writer = $null; $lock = $null

function Read-Bytes([string]$Path) { , [IO.File]::ReadAllBytes($Path) }
function Read-Text([string]$Path) { [Text.UTF8Encoding]::new($false).GetString([IO.File]::ReadAllBytes($Path), 3, [IO.File]::ReadAllBytes($Path).Length - 3) }
function Run-Export([string[]]$More) {
    # the real script in its own process, so that exit codes and output are what an operator gets
    $o = & pwsh -NoProfile -File $script -ConfigPath $configFile @More 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}

try {
    # ---------------------------------------------------------------- a store with awkward values
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    Register-MggFeed -Store $s -Name 'demo-users' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_User'
    $id = Start-MggLoad -Store $s -Feed 'demo-users'
    $rows = @(
        [ordered]@{ Upn = 'ada@contoso.com'; DisplayName = 'Lovelace, Ada'; Note = 'plain'; Created = '2025-01-31T08:00:00Z'; Size = 1234; Ratio = 0.5 }
        [ordered]@{ Upn = 'bob@contoso.com'; DisplayName = 'Bob "the Builder" B.'; Note = "two`r`nlines"; Created = '2025-02-01T00:00:00Z'; Size = 0; Ratio = 1.25 }
        [ordered]@{ Upn = 'zoe@contoso.com'; DisplayName = ([string][char]0xE9 + 'milie ' + [char]0x65E5 + [char]0x672C); Note = ' padded '; Created = $null; Size = $null; Ratio = $null }
        [ordered]@{ Upn = 'eve@contoso.com'; DisplayName = '=HYPERLINK("http://x")'; Note = '-5'; Created = '2025-03-01T00:00:00Z'; Size = -7; Ratio = 1e-7 }
    )
    $null = Write-MggRows -Store $s -Table 'Demo_User' -Rows ([System.Collections.IDictionary[]]$rows) -LoadId $id
    Complete-MggLoad -Store $s -LoadId $id -Status Complete
    $null = Update-MggCurrentView -Store $s -Feed 'demo-users'
    # a view that fails while it is being read (malformed JSON), for the failure path
    $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Demo_Broken AS SELECT json(DisplayName) AS J FROM Demo_User'
    # 1,048,577 rows of one column: two over the Excel limit
    $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Demo_Big AS WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 1048577) SELECT i AS N FROM n'
    Close-MggStore -Store $s
    $cfg = [ordered]@{ database = $db; paths = [ordered]@{ driver = $DriverPath; logs = $logs; exports = $out } }
    [IO.File]::WriteAllText($configFile, ($cfg | ConvertTo-Json -Depth 5))

    # ---------------------------------------------------------------- field formatting
    Section 'fields' {
        function F($v, [switch]$N) { ConvertTo-MggCsvField $v -NeutraliseFormulas:$N }
        Check 'F1 plain text as it is' ((F 'abc') -ceq 'abc')
        Check 'F2 NULL is an empty field' ((F $null) -ceq '' -and (F ([DBNull]::Value)) -ceq '')
        Check 'F3 comma quoted' ((F 'a,b') -ceq '"a,b"')
        Check 'F4 quote doubled and quoted' ((F 'say "hi"') -ceq '"say ""hi"""')
        Check 'F5 line break quoted (CR, LF, CRLF)' ((F "a`nb") -ceq "`"a`nb`"" -and (F "a`rb") -ceq "`"a`rb`"" -and (F "a`r`nb") -ceq "`"a`r`nb`"")
        Check 'F6 leading or trailing space quoted' ((F ' a') -ceq '" a"' -and (F 'a ') -ceq '"a "')
        Check 'F7 empty string is an empty field' ((F '') -ceq '')
        Check 'F8 ISO date text is left as it is' ((F '2025-01-31T08:00:00Z') -ceq '2025-01-31T08:00:00Z')
        Check 'F9 numbers use a dot and no grouping' ((F ([long]1234567)) -ceq '1234567' -and (F ([double]1234.5)) -ceq '1234.5' -and (F ([double]1e-7)) -ceq '1E-07')
        Check 'F10 a number is not touched by -NeutraliseFormulas' ((F ([long]-7) -N) -ceq '-7')
        Check 'F11 formula text untouched by default' ((F '=1+1') -ceq '=1+1')
        Check 'F12 formula text gets an apostrophe with -NeutraliseFormulas' ((F '=1+1' -N) -ceq "'=1+1" -and (F '+49 1' -N) -ceq "'+49 1" -and (F '@x' -N) -ceq "'@x" -and (F 'a=b' -N) -ceq 'a=b')
        Check 'F13 bytes as hex' ((F ([byte[]](1, 255))) -ceq '01FF')
    }

    # ---------------------------------------------------------------- the module against a read-only store
    Section 'module' {
        $ro = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
        try {
            Check 'M1 a read-only store is marked' ($ro.ReadOnly -eq $true)
            Check 'M2 a read-only store refuses a write' (Throws { Invoke-MggNonQuery -Store $ro -Sql 'CREATE TABLE Nope (a)' } '*readonly*')
            $f = Join-Path $tmp 'a.csv'
            $r = Export-MggView -Store $ro -View 'demo_user_current' -Path $f
            Check 'M3 the name is resolved to the store''s spelling' ($r.View -ceq 'Demo_User_Current') $r.View
            Check 'M4 every row is written' ($r.Rows -eq 4 -and -not $r.Truncated -and -not $r.OverExcelLimit) "$($r.Rows)"
            $bytes = Read-Bytes $f
            Check 'M5 the file starts with the UTF-8 byte order mark' ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF -and $bytes[3] -ne 0xEF)
            $text = Read-Text $f
            $header = ($text -split "`r`n")[0]
            Check 'M6 header line: every column of the view, in order' ($header -ceq '_RowId,_LoadId,_ItemKey,_CollectedUtc,Upn,DisplayName,Note,Created,Size,Ratio') $header
            Check 'M7 lines end with CRLF' ($text.EndsWith("`r`n") -and ([regex]::Matches($text, "(?<!`r)`n")).Count -eq 0)
            # read it back with a CSV parser: what was stored must come back
            $back = @($text | ConvertFrom-Csv)
            Check 'M8 round trip: four rows' ($back.Count -eq 4) "$($back.Count)"
            $byUpn = @{}; foreach ($b in $back) { $byUpn[$b.Upn] = $b }
            Check 'M9 round trip: comma and quotes' ($byUpn['ada@contoso.com'].DisplayName -ceq 'Lovelace, Ada' -and $byUpn['bob@contoso.com'].DisplayName -ceq 'Bob "the Builder" B.')
            Check 'M10 round trip: a line break inside a field' ($byUpn['bob@contoso.com'].Note -ceq "two`r`nlines")
            Check 'M11 round trip: accents and CJK' ($byUpn['zoe@contoso.com'].DisplayName -ceq ([string][char]0xE9 + 'milie ' + [char]0x65E5 + [char]0x672C))
            Check 'M12 round trip: leading and trailing spaces, NULLs as empty' ($byUpn['zoe@contoso.com'].Note -ceq ' padded ' -and $byUpn['zoe@contoso.com'].Created -ceq '' -and $byUpn['zoe@contoso.com'].Size -ceq '')
            Check 'M13 ISO dates stay text, numbers are plain' ($byUpn['ada@contoso.com'].Created -ceq '2025-01-31T08:00:00Z' -and $byUpn['ada@contoso.com'].Size -ceq '1234' -and $byUpn['ada@contoso.com'].Ratio -ceq '0.5')
            Check 'M14 no formula protection unless asked' ($byUpn['eve@contoso.com'].DisplayName -ceq '=HYPERLINK("http://x")' -and $byUpn['eve@contoso.com'].Note -ceq '-5')
            Check 'M15 no temporary file is left' (@(Get-ChildItem -LiteralPath $tmp -Filter '*.tmp' -Force).Count -eq 0)

            $r2 = Export-MggView -Store $ro -View 'Demo_User_Current' -Path $f -NeutraliseFormulas
            $t2 = Read-Text $f | ConvertFrom-Csv
            $e = @($t2 | Where-Object { $_.Upn -eq 'eve@contoso.com' })[0]
            Check 'M16 -NeutraliseFormulas: text that starts with = or - gets an apostrophe, a number does not' ($e.DisplayName -ceq "'=HYPERLINK(""http://x"")" -and $e.Note -ceq "'-5" -and $e.Size -ceq '-7') "$($e.DisplayName) | $($e.Note) | $($e.Size)"

            # columns
            $r3 = Export-MggView -Store $ro -View 'Demo_User_Current' -Path $f -Columns 'size', 'UPN'
            Check 'M17 -Columns: this subset, this order, the store''s spelling' (((Read-Text $f) -split "`r`n")[0] -ceq 'Size,Upn' -and ($r3.Columns -join ',') -ceq 'Size,Upn')
            Check 'M18 -Columns: one comma separated string works (pwsh -File hands it over so)' ((Export-MggView -Store $ro -View 'Demo_User_Current' -Path $f -Columns 'Upn,Size').Columns -join ',' -ceq 'Upn,Size')
            Check 'M19 -Columns: a system column can be asked for' (((Export-MggView -Store $ro -View 'Demo_User' -Path $f -Columns '_LoadId', 'Upn').Columns -join ',') -ceq '_LoadId,Upn')
            Check 'M20 -Columns: an unknown column is refused, the columns are named' (Throws { Export-MggView -Store $ro -View 'Demo_User_Current' -Path $f -Columns 'Nope' } '*has no column ''Nope''*columns: _RowId,*')
            foreach ($bad in 'Upn;DROP TABLE x', 'Upn" --', 'a b', '1abc', 'Upn)', "Upn'", '*') {
                Check "M21 -Columns '$bad' is refused as not a plain identifier" (Throws { Export-MggView -Store $ro -View 'Demo_User_Current' -Path $f -Columns 'Size', $bad } '*Invalid column name*')
            }
            Check 'M22 -Columns: a column twice is refused' (Throws { Export-MggView -Store $ro -View 'Demo_User_Current' -Path $f -Columns 'Upn', 'upn' } '*twice*')

            # the view
            Check 'M23 an unknown view is refused' (Throws { Export-MggView -Store $ro -View 'No_Such_View' -Path $f } '*No table or view named*')
            foreach ($bad in 'Demo_User_Current; DROP TABLE Meta', 'Demo_User_Current"', 'Demo User', '..\x', '1x', 'a.b') {
                Check "M24 -View '$bad' is refused as not a plain identifier" (Throws { Export-MggView -Store $ro -View $bad -Path $f } '*Invalid view name*')
            }
            Check 'M25 a table can be exported as well as a view' ((Export-MggView -Store $ro -View 'Meta' -Path $f).Rows -ge 1)

            # MaxRows
            $r4 = Export-MggView -Store $ro -View 'Demo_User_Current' -Path $f -MaxRows 2
            Check 'M26 -MaxRows 2: two rows, truncated' ($r4.Rows -eq 2 -and $r4.Truncated -and @((Read-Text $f) | ConvertFrom-Csv).Count -eq 2)
            $r5 = Export-MggView -Store $ro -View 'Demo_User_Current' -Path $f -MaxRows 4
            Check 'M27 -MaxRows equal to the row count: all rows, not truncated' ($r5.Rows -eq 4 -and -not $r5.Truncated)
            Check 'M28 -MaxRows 0: no limit' ((Export-MggView -Store $ro -View 'Demo_User_Current' -Path $f -MaxRows 0).Rows -eq 4)
            Check 'M29 a negative -MaxRows is refused' (Throws { Export-MggView -Store $ro -View 'Demo_User_Current' -Path $f -MaxRows -1 } '*MaxRows*')

            # the file name: temporary name, then rename; a failure leaves the old file as it was
            [IO.File]::WriteAllText($f, 'previous content')
            Check 'M30 a failing export throws' (Throws { Export-MggView -Store $ro -View 'Demo_Broken' -Path $f } '*malformed*')
            Check 'M31 a failing export leaves the earlier file as it was and no temporary file' ([IO.File]::ReadAllText($f) -ceq 'previous content' -and @(Get-ChildItem -LiteralPath $tmp -Filter '*.tmp' -Force).Count -eq 0)
            $fresh = Join-Path $tmp 'never-written.csv'
            $null = Throws { Export-MggView -Store $ro -View 'Demo_Broken' -Path $fresh } '*'
            Check 'M32 a failing export creates no file at all' (-not (Test-Path -LiteralPath $fresh) -and @(Get-ChildItem -LiteralPath $tmp -Filter '*.tmp' -Force).Count -eq 0)
            $sub = Join-Path $tmp 'new\folder\x.csv'
            $null = Export-MggView -Store $ro -View 'Demo_User_Current' -Path $sub
            Check 'M33 a missing folder is created' (Test-Path -LiteralPath $sub)
        } finally { Close-MggStore -Store $ro }
        Check 'M34 a store that does not exist is refused, nothing is created' ((Throws { Open-MggStore -Path (Join-Path $tmp 'nothing.db') -DriverPath $DriverPath -ReadOnly } '*Store not found*') -and -not (Test-Path -LiteralPath (Join-Path $tmp 'nothing.db')))
        $notStore = Join-Path $tmp 'other.db'
        $o = Open-MggStore -Path $notStore -DriverPath $DriverPath; $null = Invoke-MggNonQuery -Store $o -Sql 'DROP TABLE Meta'; Close-MggStore -Store $o
        Check 'M35 a database that is not an Mgg store is refused' (Throws { Open-MggStore -Path $notStore -DriverPath $DriverPath -ReadOnly } '*Not an Mgg store*')
    }

    # ---------------------------------------------------------------- read-only while a writer works; no upgrade
    Section 'concurrent' {
        # a writer with an open transaction (an uncommitted row), and the runner's lock file held: the export must still read, and must see only committed data
        $w = Open-MggStore -Path $db -DriverPath $DriverPath
        $lock = [IO.File]::Open("$db.lock", [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        $null = Invoke-MggNonQuery -Store $w -Sql 'BEGIN IMMEDIATE'
        $null = Invoke-MggNonQuery -Store $w -Sql 'INSERT INTO Meta ("Key", "Value") VALUES (''Concurrent'', ''uncommitted'')'
        $f = Join-Path $tmp 'c.csv'
        $res = Run-Export @('-View', 'Meta', '-OutFile', $f)
        Check 'C1 the export runs while a runner holds the lock and a writer is mid-transaction' ($res.Code -eq 0 -and (Test-Path -LiteralPath $f)) "exit $($res.Code): $($res.Output)"
        Check 'C2 it shows committed data only' ((Read-Text $f) -notmatch 'Concurrent' -and (Read-Text $f) -match 'SchemaVersion')
        $null = Invoke-MggNonQuery -Store $w -Sql 'ROLLBACK'
        Close-MggStore -Store $w
        $lock.Dispose(); $lock = $null
    }
    Section 'no upgrade' {
        # a store of an older version (no Load.IsBaseline): the export must not add the column, as opening it for the runner does
        $old = Join-Path $tmp 'old.db'
        $o = Open-MggStore -Path $old -DriverPath $DriverPath
        # SQLite checks every view on ALTER, and the engine's views read each other (and, since the findings loop, a long chain of them): drop all of them, the export reads only the table
        foreach ($vn in @(Invoke-MggQuery -Store $o -Sql "SELECT name FROM sqlite_master WHERE type = 'view'") | ForEach-Object { $_.name }) { $null = Invoke-MggNonQuery -Store $o -Sql "DROP VIEW IF EXISTS `"$vn`"" }
        $null = Invoke-MggNonQuery -Store $o -Sql 'ALTER TABLE "Load" DROP COLUMN IsBaseline'
        Close-MggStore -Store $o
        $sizeBefore = (Get-Item -LiteralPath $old).Length
        $ro = Open-MggStore -Path $old -DriverPath $DriverPath -ReadOnly
        $cols = @(Invoke-MggQuery -Store $ro -Sql 'SELECT name FROM pragma_table_info(''Load'')' | ForEach-Object { $_.name })
        $null = Export-MggView -Store $ro -View 'Load' -Path (Join-Path $tmp 'old.csv')
        Close-MggStore -Store $ro
        $o = Open-MggStore -Path $old -DriverPath $DriverPath -ReadOnly
        $colsAfter = @(Invoke-MggQuery -Store $o -Sql 'SELECT name FROM pragma_table_info(''Load'')' | ForEach-Object { $_.name })
        Close-MggStore -Store $o
        Check 'N1 opening and exporting read-only does not upgrade the store' ($cols -notcontains 'IsBaseline' -and $colsAfter -notcontains 'IsBaseline' -and (Get-Item -LiteralPath $old).Length -eq $sizeBefore) ($colsAfter -join ',')
    }

    # ---------------------------------------------------------------- the script
    Section 'script' {
        $f = Join-Path $tmp 's.csv'
        $res = Run-Export @('-View', 'Demo_User_Current', '-Columns', 'Upn,Size', '-MaxRows', '3', '-OutFile', $f)
        Check 'S1 exit 0, one INFO line in the log style' ($res.Code -eq 0 -and $res.Output -match '(?m)^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ INFO export view=Demo_User_Current rows=3 columns=2 file=\S+ seconds=[\d.]+ maxRows=3 truncated=true\s*$') "exit $($res.Code): $($res.Output)"
        Check 'S2 -Columns a,b arrives as one string and is split' (((Read-Text $f) -split "`r`n")[0] -ceq 'Upn,Size')
        $logFile = Join-Path $logs ('mgg-' + [datetime]::UtcNow.ToString('yyyyMMdd') + '.log')
        Check 'S3 the line is also in the log file' ((Test-Path -LiteralPath $logFile) -and ([IO.File]::ReadAllText($logFile) -match ' INFO export view=Demo_User_Current rows=3 '))
        $res = Run-Export @('-View', 'Demo_User_Current')
        $made = @(Get-ChildItem -LiteralPath $out -Filter 'Demo_User_Current-*.csv' -ErrorAction SilentlyContinue)
        Check 'S4 without -OutFile the file goes to paths.exports, named <View>-<time>.csv' ($res.Code -eq 0 -and $made.Count -eq 1 -and $made[0].Name -match '^Demo_User_Current-\d{8}-\d{6}\.csv$') "exit $($res.Code) $($res.Output)"
        $res = Run-Export @('-View', 'No_Such_View', '-OutFile', (Join-Path $tmp 'x1.csv'))
        Check 'S5 an unknown view: exit 2, ERROR line, nothing written' ($res.Code -eq 2 -and $res.Output -match ' ERROR export ' -and -not (Test-Path -LiteralPath (Join-Path $tmp 'x1.csv'))) "exit $($res.Code) $($res.Output)"
        $res = Run-Export @('-View', 'Demo_User_Current; DROP TABLE Meta', '-OutFile', (Join-Path $tmp 'x2.csv'))
        Check 'S6 an SQL-looking view name: exit 2, nothing written, the store is intact' ($res.Code -eq 2 -and -not (Test-Path -LiteralPath (Join-Path $tmp 'x2.csv'))) "exit $($res.Code) $($res.Output)"
        $res = Run-Export @('-View', 'Demo_User_Current', '-Columns', 'Upn,Nope', '-OutFile', (Join-Path $tmp 'x3.csv'))
        Check 'S7 an unknown column: exit 2, nothing written' ($res.Code -eq 2 -and -not (Test-Path -LiteralPath (Join-Path $tmp 'x3.csv'))) "exit $($res.Code) $($res.Output)"
        $res = Run-Export @('-View', 'Demo_User_Current', '-MaxRows', '-5', '-OutFile', (Join-Path $tmp 'x4.csv'))
        Check 'S8 a negative -MaxRows: exit 2' ($res.Code -eq 2) "exit $($res.Code) $($res.Output)"
        $res = & pwsh -NoProfile -File $script -ConfigPath (Join-Path $tmp 'missing.json') -View X 2>&1 | Out-String
        Check 'S9 a missing config file: exit 2' ($LASTEXITCODE -eq 2 -and $res -match 'config file not found') "exit $LASTEXITCODE $res"
        $res = Run-Export @('-View', 'Demo_Broken', '-OutFile', (Join-Path $tmp 'x5.csv'))
        Check 'S10 a failing export: exit 1, ERROR line, no file' ($res.Code -eq 1 -and $res.Output -match ' ERROR export ' -and -not (Test-Path -LiteralPath (Join-Path $tmp 'x5.csv'))) "exit $($res.Code) $($res.Output)"
        $after = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
        $metaCount = @(Invoke-MggQuery -Store $after -Sql 'SELECT COUNT(*) AS n FROM Meta')[0].n
        Close-MggStore -Store $after
        Check 'S11 the store still has its Meta table after the refused names' ($metaCount -ge 1)
    }

    # ---------------------------------------------------------------- a million rows: the Excel warning, and memory
    Section 'big' {
        $f = Join-Path $tmp 'big.csv'
        $wrapper = "& '$script' -ConfigPath '$configFile' -View Demo_Big -OutFile '$f'; 'PEAKMB=' + [int]((Get-Process -Id `$PID).PeakWorkingSet64 / 1MB); exit `$LASTEXITCODE"
        $o = & pwsh -NoProfile -Command $wrapper 2>&1 | Out-String
        $code = $LASTEXITCODE
        Check 'B1 1,048,577 rows: exit code 0' ($code -eq 0) "exit $code $o"
        Check 'B2 the INFO line counts all rows' ($o -match ' INFO export view=Demo_Big rows=1048577 ') $o
        Check 'B3 a WARN line says the Excel limit is exceeded' ($o -match ' WARN export view=Demo_Big rows=1048577 reason="more than 1048575 rows') $o
        $lines = 0; $reader = [IO.StreamReader]::new($f); try { while ($null -ne $reader.ReadLine()) { $lines++ } } finally { $reader.Dispose() }
        Check 'B4 the file holds the header and every row' ($lines -eq 1048578) "$lines lines"
        $peak = 0; if ($o -match 'PEAKMB=(\d+)') { $peak = [int]$Matches[1] }
        Check 'B5 streamed: the peak memory of the whole process stays far below what a million buffered rows would take' ($peak -gt 0 -and $peak -lt 400) "peak $peak MB"
        $res = Run-Export @('-View', 'Demo_Big', '-MaxRows', '1048575', '-OutFile', (Join-Path $tmp 'big2.csv'))
        Check 'B6 exactly 1,048,575 rows: no warning' ($res.Code -eq 0 -and $res.Output -match 'rows=1048575 ' -and $res.Output -notmatch ' WARN ') $res.Output
    }
}
finally {
    if ($lock) { $lock.Dispose() }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "Test-Export: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
