<#
.SYNOPSIS  Tests of the fast row writer (src\lib\Mgg.RowWriter.psm1) as the flat export and the csv publisher use it, and of -View with a list.
           The old per-value PowerShell writer is kept here as the REFERENCE: every file the new code writes must equal the reference byte for byte.
READS:  src\lib\Mgg.Store.psm1, Mgg.Export.psm1, Mgg.RowWriter.psm1, Mgg.Publish.psm1, publishers\csv.psm1, src\Export-MggView.ps1, the SQLite driver in lib\sqlite.
WRITES: a temporary database (invented rows only), configs, logs and CSV files under $env:TEMP, removed at the end. Never config\, store\ or logs\.
        The csv publisher is exercised here through New-MggPublishContext on a scratch store that is not a demo store, so the runner's demo gate (which
        refuses a demo store) is not touched or weakened; the runner is not started.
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
foreach ($m in 'Mgg.Store', 'Mgg.Export', 'Mgg.Publish') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$publisherFile = Join-Path $root 'publishers\csv.psm1'

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
function Section([string]$Name, [scriptblock]$Do) { try { & $Do } catch { Check "$Name (section aborted)" $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" } }
function Test-SameBytes([string]$A, [string]$B) {
    $x = [IO.File]::ReadAllBytes($A); $y = [IO.File]::ReadAllBytes($B)
    [System.Linq.Enumerable]::SequenceEqual([byte[]]$x, [byte[]]$y)
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-exportspeed-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$db = Join-Path $tmp 'mgg.db'
$out = Join-Path $tmp 'out'
$null = New-Item -ItemType Directory -Force -Path $out
$configFile = Join-Path $tmp 'mgg.json'
$script = Join-Path $root 'src\Export-MggView.ps1'
$savedSwitch = $env:MGG_ROW_WRITER

# ---------------------------------------------------------------- the reference: the writer as it was before the row writer (per value, in PowerShell)
function Export-Reference {
    param($Store, [string]$View, [string]$Path, [string[]]$Columns, [long]$MaxRows, [switch]$NeutraliseFormulas)
    $obj = Get-MggExportObject -Store $Store -Name $View
    $cols = Resolve-MggExportColumns -Object $obj -Columns $Columns
    $limit = if ($MaxRows -gt 0) { $MaxRows + 1 } else { 0 }
    $written = [long]0
    $writer = [IO.StreamWriter]::new($Path, $false, [Text.UTF8Encoding]::new($true), 65536)
    $writer.NewLine = "`r`n"
    $rd = $null
    try {
        $writer.WriteLine((($cols | ForEach-Object { ConvertTo-MggCsvField $_ }) -join ','))
        $rd = Get-MggRowReader -Store $Store -Table $obj.Name -Columns $cols -Limit $limit
        $reader = $rd.Reader
        $n = $cols.Count
        $fields = [string[]]::new($n)
        while ($reader.Read()) {
            if ($MaxRows -gt 0 -and $written -ge $MaxRows) { break }
            for ($i = 0; $i -lt $n; $i++) { $fields[$i] = ConvertTo-MggCsvField $reader.GetValue($i) -NeutraliseFormulas:$NeutraliseFormulas }
            $writer.WriteLine([string]::Join(',', $fields))
            $written++
        }
    } finally { if ($rd) { $rd.Dispose() }; $writer.Dispose() }
    $written
}

try {
    # ---------------------------------------------------------------- a store of invented rows, some of them awkward
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    function X([string]$Sql) { $null = Invoke-MggNonQuery -Store $s -Sql $Sql }
    X 'CREATE TABLE Rt_Long (GroupId TEXT, MemberId TEXT, MemberType TEXT, Seq INTEGER)'
    X "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 60000) INSERT INTO Rt_Long SELECT printf('g%06d', i/40), printf('00000000-0000-4000-8000-%012d', i), CASE i%3 WHEN 0 THEN 'user' WHEN 1 THEN 'guest' ELSE 'group' END, i FROM n"
    $wideDef = (1..30 | ForEach-Object { if ($_ % 3 -eq 0) { "C$_ INTEGER" } elseif ($_ % 3 -eq 1) { "C$_ TEXT" } else { "C$_ REAL" } }) -join ', '
    $wideSel = (1..30 | ForEach-Object { if ($_ % 3 -eq 0) { "i*$_" } elseif ($_ % 3 -eq 1) { "printf('val %d, c$_', i)" } else { "i/$($_ + 7).0" } }) -join ', '
    X "CREATE TABLE Rt_Wide ($wideDef)"
    X "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 8000) INSERT INTO Rt_Wide SELECT $wideSel FROM n"
    X 'CREATE TABLE Rt_Text (Id INTEGER, Name TEXT, Note TEXT, Born TEXT, Data BLOB, Ratio REAL, Nul TEXT, Empty TEXT)'
    X @'
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 25000) INSERT INTO Rt_Text SELECT i, CASE i%6 WHEN 0 THEN 'Lovelace, Ada '||i WHEN 1 THEN 'Bob "the Builder" '||i WHEN 2 THEN char(233)||'milie '||char(26085,26412)||char(128512)||i WHEN 3 THEN '=HYPERLINK("x")'||i WHEN 4 THEN ' padded '||i ELSE '+49 170 '||i||' ' END, CASE i%5 WHEN 0 THEN 'line1'||char(13,10)||'line2, "q" '||i WHEN 1 THEN replace(hex(zeroblob(300)),'00','ab ')||char(10)||i WHEN 2 THEN '-'||i WHEN 3 THEN 'plain '||i ELSE char(9)||'tab '||i||char(13) END, '2025-01-31T08:00:00Z', CASE WHEN i%7=0 THEN x'DEADBEEF' ELSE NULL END, i/7.0 + 1e-7, NULL, '' FROM n
'@
    X 'CREATE TABLE Rt_Numbers (I INTEGER, R REAL, T TEXT)'
    X "INSERT INTO Rt_Numbers VALUES (0, 0.0, '0'), (-1, -0.5, '-1'), (9223372036854775807, 1e300, '007'), (-9223372036854775807, 1e-300, '1.50'), (42, 1234567.125, '1e5'), (7, 100.0, '0x10'), (NULL, NULL, NULL), (1, 0.1, '  ')"
    X "CREATE TABLE Rt_Long1 (Big TEXT)"
    X "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 60) INSERT INTO Rt_Long1 SELECT replace(hex(zeroblob(90000)), '00', 'x,') || char(13,10) || '`"' || i FROM n"
    X 'CREATE TABLE Rt_One (A TEXT, B INTEGER)'; X "INSERT INTO Rt_One VALUES ('only', 1)"
    X 'CREATE TABLE Rt_Empty (A TEXT, B INTEGER)'
    X 'CREATE TABLE Rt_Nulls (A TEXT, B INTEGER, C REAL)'; X 'INSERT INTO Rt_Nulls VALUES (NULL, NULL, NULL), (NULL, NULL, NULL)'
    # views of every flavour on top
    X 'CREATE VIEW Rt_V_LongSub AS SELECT GroupId, Seq FROM Rt_Long WHERE Seq % 3 = 0'
    X 'CREATE VIEW Rt_V_TextStrings AS SELECT Name, Note, Born, Empty, Nul FROM Rt_Text'
    X 'CREATE VIEW Rt_V_TextBlob AS SELECT Id, Data, Ratio FROM Rt_Text WHERE Data IS NOT NULL'
    X 'CREATE VIEW Rt_V_Mixed AS SELECT Id, Name, Ratio, Born, Nul FROM Rt_Text WHERE Id % 11 = 0'
    X 'CREATE VIEW Rt_V_MemSmall AS WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 100000) SELECT i AS N, printf(''member-%d@contoso.com'', i) AS Upn, i % 7 AS K FROM n'
    X 'CREATE VIEW Rt_V_MemBig AS WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i < 400000) SELECT i AS N, printf(''member-%d@contoso.com'', i) AS Upn, i % 7 AS K FROM n'
    Close-MggStore -Store $s
    $cfg = [ordered]@{ database = $db; paths = [ordered]@{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); exports = $out } }
    [IO.File]::WriteAllText($configFile, ($cfg | ConvertTo-Json -Depth 5))
    $ro = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly

    $views = @('Rt_Long', 'Rt_Wide', 'Rt_Text', 'Rt_Numbers', 'Rt_Long1', 'Rt_One', 'Rt_Empty', 'Rt_Nulls', 'Rt_V_LongSub', 'Rt_V_TextStrings', 'Rt_V_TextBlob', 'Rt_V_Mixed')

    # ---------------------------------------------------------------- byte identity: every route against the reference
    Section 'identity' {
        $env:MGG_ROW_WRITER = $null
        $mismatch = [System.Collections.Generic.List[string]]::new()
        $count = 0
        foreach ($v in $views) {
            foreach ($neutral in $false, $true) {
                $ref = Join-Path $tmp "ref-$v-$neutral.csv"
                $null = Export-Reference -Store $ro -View $v -Path $ref -NeutraliseFormulas:$neutral
                foreach ($mode in 'powershell', 'compiled', 'auto') {
                    $env:MGG_ROW_WRITER = $mode
                    $new = Join-Path $tmp "new-$v-$neutral-$mode.csv"
                    $r = Export-MggView -Store $ro -View $v -Path $new -NeutraliseFormulas:$neutral
                    $count++
                    if (-not (Test-SameBytes $ref $new)) { $mismatch.Add("$v/$neutral/$mode") }
                    Remove-Item -LiteralPath $new -Force
                }
                Remove-Item -LiteralPath $ref -Force
            }
        }
        Check "B1 byte identity: $($views.Count) views x formulas on/off x 3 routes = $count files equal the reference (BOM, header, CRLF, final newline included)" ($mismatch.Count -eq 0) ($mismatch -join ' ')
        $env:MGG_ROW_WRITER = $null
        # the awkward view really holds what it should (so that the test is not vacuous)
        $f = Join-Path $tmp 'awk.csv'; $null = Export-MggView -Store $ro -View 'Rt_Text' -Path $f
        $b = [IO.File]::ReadAllBytes($f); $t = [Text.UTF8Encoding]::new($false).GetString($b, 3, $b.Length - 3)
        Check 'B2 the awkward view: BOM, quotes doubled, line breaks inside a quoted field, non-BMP text, NULL and empty both empty, blob as hex, final CRLF' ($b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF -and $t.Contains('"Bob ""the Builder"" 1"') -and $t.Contains("line1`r`nline2") -and $t.Contains([char]::ConvertFromUtf32(128512)) -and $t.Contains('DEADBEEF') -and $t.Contains(',,') -and $t.EndsWith("`r`n") -and $t.Contains('2025-01-31T08:00:00Z'))
        $n = Join-Path $tmp 'num.csv'; $null = Export-MggView -Store $ro -View 'Rt_Numbers' -Path $n
        $nt = [IO.File]::ReadAllText($n)
        Check 'B3 numbers are not reformatted: 9223372036854775807, 1E+300, 1E-300, 100, 0.1, text 007 and 1.50 stay' ($nt.Contains('9223372036854775807,1E+300,007') -and $nt.Contains('-9223372036854775807,') -and $nt.Contains('7,100,0x10') -and $nt.Contains('1,0.1,"  "')) $nt
        # -MaxRows: the same file as the reference, and the truncation is reported the same way
        foreach ($mode in 'powershell', 'compiled', 'auto') {
            $env:MGG_ROW_WRITER = $mode
            $ref = Join-Path $tmp 'ref-max.csv'; $new = Join-Path $tmp 'new-max.csv'
            $null = Export-Reference -Store $ro -View 'Rt_Long' -Path $ref -MaxRows 25000
            $r = Export-MggView -Store $ro -View 'Rt_Long' -Path $new -MaxRows 25000
            Check "B4 -MaxRows 25000 ($mode): same bytes as the reference, 25000 rows, truncated" ((Test-SameBytes $ref $new) -and $r.Rows -eq 25000 -and $r.Truncated) "rows=$($r.Rows) truncated=$($r.Truncated)"
            $r = Export-MggView -Store $ro -View 'Rt_Long' -Path $new -MaxRows 60000
            Check "B4 -MaxRows equal to the row count ($mode): not truncated" ($r.Rows -eq 60000 -and -not $r.Truncated)
            $r = Export-MggView -Store $ro -View 'Rt_Long' -Path $new -MaxRows 10
            $r2 = Export-MggView -Store $ro -View 'Rt_Wide' -Path $new -MaxRows 1 -Columns C1, C3
            Check "B4 -MaxRows 10 and -Columns ($mode): 10 rows truncated; 1 row of two columns" ($r.Rows -eq 10 -and $r.Truncated -and $r2.Rows -eq 1 -and $r2.Columns.Count -eq 2)
        }
        $env:MGG_ROW_WRITER = $null
    }

    # ---------------------------------------------------------------- the switch
    Section 'switch' {
        $env:MGG_ROW_WRITER = 'powershell'; $r1 = Export-MggView -Store $ro -View 'Rt_Long' -Path (Join-Path $tmp 's1.csv')
        $env:MGG_ROW_WRITER = 'compiled';   $r2 = Export-MggView -Store $ro -View 'Rt_Long' -Path (Join-Path $tmp 's2.csv')
        $env:MGG_ROW_WRITER = $null;        $r3 = Export-MggView -Store $ro -View 'Rt_Long' -Path (Join-Path $tmp 's3.csv')
        $r4 = Export-MggView -Store $ro -View 'Rt_One' -Path (Join-Path $tmp 's4.csv')
        Check 'S1 MGG_ROW_WRITER=powershell uses the PowerShell route; =compiled the compiled one; unset: PowerShell for the first 20,000 rows, then compiled (auto); a small export stays in PowerShell' ($r1.Writer -eq 'powershell' -and $r2.Writer -eq 'compiled' -and $r3.Writer -eq 'auto' -and $r4.Writer -eq 'powershell') "$($r1.Writer) $($r2.Writer) $($r3.Writer) $($r4.Writer)"
        Check 'S2 the three routes wrote the same file' ((Test-SameBytes (Join-Path $tmp 's1.csv') (Join-Path $tmp 's2.csv')) -and (Test-SameBytes (Join-Path $tmp 's1.csv') (Join-Path $tmp 's3.csv')))
        $env:MGG_ROW_WRITER = 'nonsense'; $r5 = Export-MggView -Store $ro -View 'Rt_One' -Path (Join-Path $tmp 's5.csv')
        Check 'S3 an unknown value of the switch counts as auto' ($r5.Writer -eq 'powershell' -and $r5.Rows -eq 1)
        $env:MGG_ROW_WRITER = $null
    }

    # ---------------------------------------------------------------- speed: the new route against the reference, in the same run
    Section 'speed' {
        $env:MGG_ROW_WRITER = 'powershell'
        $ref = Join-Path $tmp 'sp-ref.csv'; $new = Join-Path $tmp 'sp-new.csv'
        # best of three runs each, alternating: load on the host hits both routes, the fastest run of each is the least disturbed one
        $sw = [Diagnostics.Stopwatch]::new(); $tRef = [double]::MaxValue; $tNew = [double]::MaxValue
        for ($k = 0; $k -lt 3; $k++) {
            $sw.Restart(); $null = Export-Reference -Store $ro -View 'Rt_Long' -Path $ref; $tRef = [math]::Min($tRef, $sw.Elapsed.TotalSeconds)
            $sw.Restart(); $null = Export-MggView -Store $ro -View 'Rt_Long' -Path $new; $tNew = [math]::Min($tNew, $sw.Elapsed.TotalSeconds)
        }
        $ratioP1 = $tRef / [math]::Max($tNew, 1e-6)
        Check "P1 the PowerShell route is faster than the reference on the same rows by at least 1.2 times (best of 3: reference $([math]::Round($tRef, 2)) s, new $([math]::Round($tNew, 2)) s for 60,000 rows; measured ratio $([math]::Round($ratioP1, 2)))" ($ratioP1 -ge 1.2) "ref=$tRef new=$tNew ratio=$ratioP1"
        $env:MGG_ROW_WRITER = 'compiled'
        $null = Export-MggView -Store $ro -View 'Rt_Long' -Path $new     # compiles
        $sw.Restart(); $r = Export-MggView -Store $ro -View 'Rt_Long' -Path $new; $tC = $sw.Elapsed.TotalSeconds
        Check "P2 the compiled route is at least 2 times as fast as the reference (compiled $([math]::Round($tC, 2)) s)" ($r.Writer -eq 'compiled' -and $tC * 2 -le $tRef) "ref=$tRef compiled=$tC route=$($r.Writer)"
        $env:MGG_ROW_WRITER = $null
    }

    # ---------------------------------------------------------------- memory stays flat: the working set of a child process at 100,000 and 400,000 rows
    Section 'memory' {
        function Measure-ExportProcess([string]$View, [string]$Mode) {
            $env:MGG_ROW_WRITER = $Mode
            $file = Join-Path $tmp "mem-$View-$Mode.csv"
            $p = Start-Process pwsh -ArgumentList @('-NoProfile', '-File', "`"$script`"", '-ConfigPath', "`"$configFile`"", '-View', $View, '-OutFile', "`"$file`"") -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $tmp 'mem.log')
            $peak = 0L
            while (-not $p.HasExited) { try { $p.Refresh(); if ($p.PeakWorkingSet64 -gt $peak) { $peak = $p.PeakWorkingSet64 } } catch { }; Start-Sleep -Milliseconds 100 }
            $p.WaitForExit(); $env:MGG_ROW_WRITER = $null
            [pscustomobject]@{ Code = $p.ExitCode; Peak = $peak; Size = (Get-Item -LiteralPath $file).Length }
        }
        foreach ($mode in 'powershell', 'auto') {
            $a = Measure-ExportProcess 'Rt_V_MemSmall' $mode
            $b = Measure-ExportProcess 'Rt_V_MemBig' $mode
            $ratio = $b.Peak / [double]$a.Peak
            Check ("M1 flat memory ($mode): peak working set at 100,000 rows $([math]::Round($a.Peak / 1MB)) MB, at 400,000 rows $([math]::Round($b.Peak / 1MB)) MB (ratio $([math]::Round($ratio, 2)), file $([math]::Round($b.Size / 1MB, 1)) MB vs $([math]::Round($a.Size / 1MB, 1)) MB)") ($a.Code -eq 0 -and $b.Code -eq 0 -and $ratio -lt 1.3 -and $b.Size -gt 3 * $a.Size) "ratio=$ratio"
        }
    }

    # ---------------------------------------------------------------- several views in one process
    Section 'several views' {
        $env:MGG_ROW_WRITER = $null
        $o1 = Join-Path $tmp 'multi'
        $o = & pwsh -NoProfile -File $script -ConfigPath $configFile -View 'Rt_One,Rt_Numbers,Rt_V_Mixed' -OutDir $o1 2>&1 | Out-String
        $code = $LASTEXITCODE
        $files = @(Get-ChildItem -LiteralPath $o1 -Filter '*.csv' -ErrorAction SilentlyContinue)
        $ok = $code -eq 0 -and $files.Count -eq 3
        foreach ($v in 'Rt_One', 'Rt_Numbers', 'Rt_V_Mixed') {
            $f = @($files | Where-Object { $_.Name -like "$v-*.csv" })
            $ref = Join-Path $tmp "m-$v.csv"; $null = Export-Reference -Store $ro -View $v -Path $ref
            if ($f.Count -ne 1 -or -not (Test-SameBytes $ref $f[0].FullName)) { $ok = $false }
        }
        Check 'V1 -View with a list and -OutDir: one file per view, each equal to the reference, one process, exit 0, one INFO line per view' ($ok -and ([regex]::Matches($o, 'INFO export view=')).Count -eq 3) "code=$code $o"
        # -View given as a PowerShell array (not through pwsh -File): the script is run in-process
        $o2 = Join-Path $tmp 'multi2'
        $null = & pwsh -NoProfile -Command "& '$script' -ConfigPath '$configFile' -View 'Rt_One','Rt_Empty' -OutDir '$o2'; exit `$LASTEXITCODE"
        Check 'V2 -View as an array: two files' ($LASTEXITCODE -eq 0 -and @(Get-ChildItem -LiteralPath $o2 -Filter '*.csv').Count -eq 2)
        $o3 = Join-Path $tmp 'multi3'
        $o = & pwsh -NoProfile -File $script -ConfigPath $configFile -View 'Rt_One,Rt_NoSuchView' -OutDir $o3 2>&1 | Out-String
        Check 'V3 one wrong name in the list: exit 2 and nothing is written for any view' ($LASTEXITCODE -eq 2 -and -not (Test-Path -LiteralPath $o3) -and $o -match 'Rt_NoSuchView') "code=$LASTEXITCODE $o"
        $o = & pwsh -NoProfile -File $script -ConfigPath $configFile -View 'Rt_One,Rt_Empty' -OutFile (Join-Path $tmp 'x.csv') 2>&1 | Out-String
        Check 'V4 several views with -OutFile: exit 2 (one file name cannot hold two views)' ($LASTEXITCODE -eq 2 -and -not (Test-Path -LiteralPath (Join-Path $tmp 'x.csv'))) $o
        $o = & pwsh -NoProfile -File $script -ConfigPath $configFile -View 'Rt_One' -OutFile (Join-Path $tmp 'single.csv') 2>&1 | Out-String
        Check 'V5 one view with -OutFile: as before (exit 0, the file named)' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath (Join-Path $tmp 'single.csv')))
    }

    # ---------------------------------------------------------------- the csv publisher: the file it writes now equals the file the old loop wrote
    Section 'publisher' {
        function Write-CsvTableReference($Table, [string]$File, $Inv) {
            # publishers\csv.psm1 as it was: one ordered dictionary per row from GetRows, one value at a time through ConvertTo-CsvField
            function ConvertTo-CsvFieldRef($Value) {
                if ($null -eq $Value) { return '' }
                $t = if ($Value -is [IFormattable]) { $Value.ToString($null, $Inv) } else { [string]$Value }
                if ($t.IndexOfAny([char[]]@(',', '"', "`r", "`n")) -ge 0 -or $t.StartsWith(' ') -or $t.EndsWith(' ')) { return '"' + $t.Replace('"', '""') + '"' }
                $t
            }
            $writer = [IO.StreamWriter]::new($File, $false, [Text.UTF8Encoding]::new($false))
            $n = 0
            try {
                $writer.Write((@($Table.columns | ForEach-Object { ConvertTo-CsvFieldRef $_ }) -join ',') + "`r`n")
                foreach ($row in (& $Table.GetRows)) { $writer.Write((@($row.Values | ForEach-Object { ConvertTo-CsvFieldRef $_ }) -join ',') + "`r`n"); $n++ }
            } finally { $writer.Dispose() }
            $n
        }
        $w = Open-MggStore -Path (Join-Path $tmp 'pub.db') -DriverPath $DriverPath
        try {
            Register-MggFeed -Store $w -Name 'rt-feed' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Rt_Pub'
            $id = Start-MggLoad -Store $w -Feed 'rt-feed'
            $rows = [System.Collections.Generic.List[System.Collections.IDictionary]]::new()
            for ($i = 1; $i -le 26000; $i++) {
                $name = switch ($i % 8) { 0 { "Lovelace, Ada $i" } 1 { "Bob `"the Builder`" $i" } 2 { [string][char]0xE9 + "milie $($i) " + [char]::ConvertFromUtf32(0x1F602) } 3 { "=HYPERLINK(`"x`")$i" } 4 { " padded $i" } 5 { $null } 6 { '' } default { "plain $i" } }
                $note = if ($i % 5 -eq 0) { "line1`r`nline2 $i" } elseif ($i % 5 -eq 1) { ('long ' * 200) + "`n$i" } else { "n$i" }
                $rows.Add([ordered]@{ Name = $name; Note = $note; Size = [long]($i * 1000003); Ratio = $(if ($i % 9 -eq 0) { $null } else { $i / 7.0 + 1e-7 }); Small = ($i % 100) - 50; Born = '2025-01-31T08:00:00Z' })
            }
            $null = Write-MggRows -Store $w -Table 'Rt_Pub' -Rows ([System.Collections.IDictionary[]]$rows.ToArray()) -LoadId $id
            Complete-MggLoad -Store $w -LoadId $id -Status Complete
            $pubModule = Get-Module Mgg.Publish; & $pubModule { Initialize-MggRowStream }
            $publisher = @{ Name = 'csv'; Settings = @{ path = $out }; TenantName = 'contoso'; ConfigDir = $tmp; Log = $null }
            $collector = @{ Name = 'rt-feed'; Shape = 'sweep'; Tables = @('Rt_Pub'); Identity = $null }
            $opened = [System.Collections.Generic.List[object]]::new()
            $ctx = & $pubModule { param($a, $b, $c, $d, $e, $f) New-MggPublishContext -Store $a -Publisher $b -Collector $c -Load $d -Opened $e } $w $publisher $collector @{ LoadId = $id; StartedUtc = ''; EndedUtc = '' } $opened
            $t = $ctx.tables[0]
            $ref = Join-Path $tmp 'pub-ref.csv'
            $nRef = Write-CsvTableReference $t $ref ([Globalization.CultureInfo]::InvariantCulture)
            Check 'U1 the context hands the csv publisher a WriteCsv beside GetRows' ($t.WriteCsv -is [scriptblock] -and $t.GetRows -is [scriptblock] -and $t.rowCount -eq 26000)
            $pm = Import-Module $publisherFile -PassThru -Force -Scope Local -DisableNameChecking
            $mismatch = @()
            foreach ($mode in 'powershell', 'compiled', 'auto') {
                $env:MGG_ROW_WRITER = $mode
                $dir = Join-Path $tmp "pubout-$mode"; $null = New-Item -ItemType Directory -Force -Path $dir
                $ctx2 = & $pubModule { param($a, $b, $c, $d, $e) New-MggPublishContext -Store $a -Publisher $b -Collector $c -Load $d -Opened $e } $w @{ Name = 'csv'; Settings = @{ path = $dir }; TenantName = 'contoso'; ConfigDir = $tmp; Log = $null } $collector @{ LoadId = $id; StartedUtc = ''; EndedUtc = '' } $opened
                $res = & $pm.ExportedFunctions['Publish-MggLoad'] -Context $ctx2
                $file = Join-Path $dir "Rt_Pub\Rt_Pub_$id.csv"
                if (-not (Test-SameBytes $ref $file) -or $res.rows -ne $nRef) { $mismatch += $mode }
                $latest = Join-Path $dir 'Rt_Pub\Rt_Pub_latest.csv'
                if (-not (Test-SameBytes $ref $latest)) { $mismatch += "$mode-latest" }
            }
            $env:MGG_ROW_WRITER = $null
            Check "U2 byte identity of the csv publisher's files (26,000 rows of awkward text, numbers, NULL; the file of the load and _latest.csv) in the three routes" ($mismatch.Count -eq 0 -and $nRef -eq 26000) ($mismatch -join ' ')
            $b = [IO.File]::ReadAllBytes($ref)
            Check 'U3 the publisher file has no byte order mark and ends with CRLF (as before)' ($b[0] -ne 0xEF -and $b[$b.Length - 2] -eq 13 -and $b[$b.Length - 1] -eq 10)
            # a context from an older engine, without WriteCsv: the publisher's own loop writes the same file
            $old = @{} + $t; $old.Remove('WriteCsv')
            $dirOld = Join-Path $tmp 'pubout-old'; $null = New-Item -ItemType Directory -Force -Path $dirOld
            $ctx3 = @{ settings = @{ path = $dirOld }; configDir = $tmp; loadId = $id; mode = 'changes'; tables = @($old) }
            $null = & $pm.ExportedFunctions['Publish-MggLoad'] -Context $ctx3
            Check 'U4 a context without WriteCsv (an older engine): the publisher falls back to its own loop and writes the same file' (Test-SameBytes $ref (Join-Path $dirOld "Rt_Pub\Rt_Pub_$id.csv"))
            # speed of the publisher's writing: the old loop against the new one
            $env:MGG_ROW_WRITER = 'powershell'
            # best of three runs each, alternating (see P1)
            $sw = [Diagnostics.Stopwatch]::new(); $tOld = [double]::MaxValue; $tNew = [double]::MaxValue
            for ($k = 0; $k -lt 3; $k++) {
                $sw.Restart(); $null = Write-CsvTableReference $t (Join-Path $tmp 'pub-ref2.csv') ([Globalization.CultureInfo]::InvariantCulture); $tOld = [math]::Min($tOld, $sw.Elapsed.TotalSeconds)
                $dir2 = Join-Path $tmp "pubout-speed$k"; $null = New-Item -ItemType Directory -Force -Path $dir2
                $ctx4 = & $pubModule { param($a, $b, $c, $d, $e) New-MggPublishContext -Store $a -Publisher $b -Collector $c -Load $d -Opened $e } $w @{ Name = 'csv'; Settings = @{ path = $dir2 }; TenantName = 'contoso'; ConfigDir = $tmp; Log = $null } $collector @{ LoadId = $id; StartedUtc = ''; EndedUtc = '' } $opened
                $sw.Restart(); $null = & $pm.ExportedFunctions['Publish-MggLoad'] -Context $ctx4; $tNew = [math]::Min($tNew, $sw.Elapsed.TotalSeconds)
            }
            $env:MGG_ROW_WRITER = $null
            $ratioU5 = $tOld / [math]::Max($tNew, 1e-6)
            Check "U5 the csv publisher's PowerShell route is faster than its old loop by at least 1.2 times (best of 3: old $([math]::Round($tOld, 2)) s, new $([math]::Round($tNew, 2)) s, 26,000 rows; measured ratio $([math]::Round($ratioU5, 2)))" ($ratioU5 -ge 1.2) "old=$tOld new=$tNew ratio=$ratioU5"
            foreach ($o in $opened) { try { Close-MggStore -Store $o } catch { } }
        } finally { Close-MggStore -Store $w }
    }
    Close-MggStore -Store $ro
}
finally {
    $env:MGG_ROW_WRITER = $savedSwitch
    try { Remove-Item -LiteralPath $tmp -Recurse -Force } catch { }
}

Write-Host "Test-ExportSpeed: $script:pass passed, $script:fail failed"
exit $script:fail
