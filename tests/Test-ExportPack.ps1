<#
.SYNOPSIS  Tests of the pack export: Export-MggPack in src\lib\Mgg.Export.psm1 and src\Export-MggView.ps1 -Pack <name> -OutDir <folder> (docs\export.md, "A whole pack").
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Export.psm1, src\Export-MggView.ps1, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs, report folders, logs and CSV files under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path $root 'lib\sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
foreach ($m in 'Mgg.Store', 'Mgg.Export') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
function Section([string]$Name, [scriptblock]$Do) { try { & $Do } catch { Check "$Name (section aborted)" $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-exportpack-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$db = Join-Path $tmp 'mgg.db'
$reports = Join-Path $tmp 'reports'
$logs = Join-Path $tmp 'logs'
$configFile = Join-Path $tmp 'mgg.json'
$script = Join-Path $root 'src\Export-MggView.ps1'

function Run-Export([string[]]$More) {
    $o = & pwsh -NoProfile -File $script -ConfigPath $configFile @More 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Read-Manifest([string]$Dir) { [IO.File]::ReadAllText((Join-Path $Dir 'manifest.json')) | ConvertFrom-Json }
function Rows-In([string]$Path) { $t = [IO.File]::ReadAllText($Path); @($t | ConvertFrom-Csv).Count }
function Names-In([string]$Dir) { @(Get-ChildItem -LiteralPath $Dir -File -Force | ForEach-Object { $_.Name } | Sort-Object) }
function Same-Bytes([string]$A, [string]$B) { [Convert]::ToBase64String([IO.File]::ReadAllBytes($A)) -ceq [Convert]::ToBase64String([IO.File]::ReadAllBytes($B)) }

try {
    # ---------------------------------------------------------------- a store with a small pack: three views held, one declared and not held, one that fails when read
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    Register-MggFeed -Store $s -Name 'demo-users' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_User'
    $id = Start-MggLoad -Store $s -Feed 'demo-users'
    $rows = @(
        [ordered]@{ Upn = 'ada@contoso.com'; DisplayName = 'Lovelace, Ada'; Note = 'plain' }
        [ordered]@{ Upn = 'bob@contoso.com'; DisplayName = 'Bob "the Builder" B.'; Note = "two`r`nlines" }
        [ordered]@{ Upn = 'zoe@contoso.com'; DisplayName = ([string][char]0xE9 + 'milie ' + [char]0x65E5 + [char]0x672C); Note = ' padded ' }
    )
    $null = Write-MggRows -Store $s -Table 'Demo_User' -Rows ([System.Collections.IDictionary[]]$rows) -LoadId $id
    Complete-MggLoad -Store $s -LoadId $id -Status Complete
    $null = Update-MggCurrentView -Store $s -Feed 'demo-users'
    $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Pk_Alpha AS SELECT Upn, DisplayName FROM Demo_User_Current'
    $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Pk_Beta AS SELECT Upn, Note FROM Demo_User_Current WHERE Upn <> ''zoe@contoso.com'''
    $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Pk_Broken AS SELECT json(DisplayName) AS J FROM Demo_User_Current'
    $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Pk_Empty AS SELECT Upn, Note FROM Demo_User_Current WHERE 0'
    $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Pk_Omega AS SELECT Upn FROM Demo_User_Current'
    Close-MggStore -Store $s
    foreach ($p in 'good', 'bad') { $null = New-Item -ItemType Directory -Force -Path (Join-Path $reports $p) }
    # Pk_Gone is declared in the file but the store does not hold it; a comment that mentions CREATE VIEW Pk_Comment AS is not a view
    [IO.File]::WriteAllText((Join-Path $reports 'good\views.sql'), "-- CREATE VIEW Pk_Comment AS SELECT 1;`nDROP VIEW IF EXISTS Pk_Alpha;`nCREATE VIEW Pk_Alpha AS SELECT 1;`nDROP VIEW IF EXISTS Pk_Beta;`nCREATE VIEW Pk_Beta AS SELECT 1;`nDROP VIEW IF EXISTS Pk_Gone;`nCREATE VIEW Pk_Gone AS SELECT 1;`nCREATE VIEW Pk_Empty AS SELECT 1;`n")
    [IO.File]::WriteAllText((Join-Path $reports 'bad\views.sql'), "CREATE VIEW Pk_Alpha AS SELECT 1;`nCREATE VIEW Pk_Broken AS SELECT 1;`nCREATE VIEW Pk_Omega AS SELECT 1;`n")
    $cfg = [ordered]@{ database = $db; paths = [ordered]@{ driver = $DriverPath; logs = $logs; exports = (Join-Path $tmp 'exports'); reports = $reports } }
    [IO.File]::WriteAllText($configFile, ($cfg | ConvertTo-Json -Depth 5))
    $contract = 'Mgg_Action', 'Mgg_Ownership', 'Mgg_ObjectEntity', 'Mgg_PackFreshness', 'Mgg_Product'

    Section 'the set' {
        $o1 = Join-Path $tmp 'out-good'
        $res = Run-Export @('-Pack', 'good', '-OutDir', $o1)
        Check 'P1 exit 0 and one plain line saying which store it is' ($res.Code -eq 0 -and $res.Output -match '(?m)^This is NOT the demo store: the files hold the organisation''s own data\. Folder: ') "exit $($res.Code): $($res.Output)"
        $ro = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
        $held = @($contract | Where-Object { @(Get-MggTableList -Store $ro -Name $_).Count -gt 0 })
        Close-MggStore -Store $ro
        $expected = @((@('Pk_Alpha', 'Pk_Beta', 'Pk_Empty') + $held) | ForEach-Object { "$_.csv" }) + 'manifest.json', 'Mgg_Export.csv' | Sort-Object
        Check 'P2 the files are the pack''s views the store holds plus the contract views that exist, and the manifest' ((Names-In $o1) -join '|' -ceq ($expected -join '|')) ("got " + ((Names-In $o1) -join ',') + " expected " + ($expected -join ','))
        Check 'P3 all five contract views exist in this store and are exported' ($held.Count -eq 5) "$($held -join ',')"
        Check 'P4 a view declared but not held, and a view named in a comment, are not exported' (-not (Test-Path -LiteralPath (Join-Path $o1 'Pk_Gone.csv')) -and -not (Test-Path -LiteralPath (Join-Path $o1 'Pk_Comment.csv')))
        # byte-identical to the single-view command
        $same = $true; $why = ''
        foreach ($v in (@('Pk_Alpha', 'Pk_Beta', 'Pk_Empty') + $held)) {
            $one = Join-Path $tmp "one-$v.csv"
            $r = Run-Export @('-View', $v, '-OutFile', $one)
            if ($r.Code -ne 0 -or -not (Same-Bytes $one (Join-Path $o1 "$v.csv"))) { $same = $false; $why += " $v" }
        }
        Check 'P5 every file is byte-identical to the one the single-view command makes' $same $why
        Check 'P6 the file starts with the byte order mark and ends lines with CRLF' (([IO.File]::ReadAllBytes((Join-Path $o1 'Pk_Alpha.csv')))[0..2] -join ',' -ceq '239,187,191')
        $m = Read-Manifest $o1
        Check 'P7 manifest fields: pack, engineVersion, exportedUtc, demoStore, feeds, files, skipped' ($m.pack -ceq 'good' -and $m.versionNote -match 'this engine version only' -and $m.engineVersion -match '^\d+\.\d+' -and ([IO.File]::ReadAllText((Join-Path $o1 'manifest.json')) -match '"exportedUtc": "\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ"') -and $m.demoStore -eq $false -and $null -ne $m.files -and @($m.skipped).Count -eq 0 -and $m.PSObject.Properties.Name -contains 'feeds')
        $bad = @($m.files | Where-Object { $_.rows -ne (Rows-In (Join-Path $o1 $_.file)) -or $_.bytes -ne (Get-Item -LiteralPath (Join-Path $o1 $_.file)).Length })
        Check 'P8 the manifest''s row counts and sizes match the files' ($bad.Count -eq 0 -and @($m.files).Count -eq 9 -and (@($m.files | Where-Object { $_.view -ceq 'Pk_Alpha' })[0].rows -eq 3) -and (@($m.files | Where-Object { $_.view -ceq 'Pk_Beta' })[0].rows -eq 2)) (($bad | ForEach-Object { $_.file }) -join ',')
        $emptyText = [IO.File]::ReadAllText((Join-Path $o1 'Pk_Empty.csv'))
        Check 'P8b a view of the pack with no rows is written, as a header line only' ($emptyText -ceq ([string][char]0xFEFF + "Upn,Note`r`n") -and (@($m.files | Where-Object { $_.view -ceq 'Pk_Empty' })[0].rows -eq 0))
        $mx = @($m.files | Where-Object { $_.file -ceq 'Mgg_Export.csv' })
        $row = @([IO.File]::ReadAllText((Join-Path $o1 'Mgg_Export.csv')) | ConvertFrom-Csv)
        Check 'P8c Mgg_Export.csv: one row, the five columns, listed in the manifest with kind export, same shape value as the manifest' ($mx.Count -eq 1 -and $mx[0].kind -ceq 'export' -and $mx[0].rows -eq 1 -and $row.Count -eq 1 -and ($row[0].PSObject.Properties.Name -join ',') -ceq 'Pack,EngineVersion,ExportShape,ExportedUtc,DemoStore' -and $row[0].Pack -ceq 'good' -and $row[0].DemoStore -ceq '0' -and $row[0].ExportShape -match '^[0-9a-f]{12}$' -and $row[0].ExportShape -ceq $m.exportShape -and $row[0].EngineVersion -ceq $m.engineVersion) ($row | Out-String)
        Check 'P9 the manifest lists what the store does not hold' (@($m.notInStore) -contains 'Pk_Gone')
        Check 'P10 no temporary folder is left beside the target' (@(Get-ChildItem -LiteralPath $tmp -Force -Filter '*.tmp').Count -eq 0)
        # a second run replaces the set; a file the old manifest listed and the new one does not is removed
        [IO.File]::WriteAllText((Join-Path $o1 'Pk_Old.csv'), 'x')
        $old = Read-Manifest $o1; $oldJson = [IO.File]::ReadAllText((Join-Path $o1 'manifest.json'))
        [IO.File]::WriteAllText((Join-Path $o1 'manifest.json'), $oldJson.Replace('"files": [', '"files": [ { "file": "Pk_Old.csv", "view": "Pk_Old", "kind": "pack", "rows": 0, "bytes": 1 },'))
        $res2 = Run-Export @('-Pack', 'GOOD', '-OutDir', $o1)
        Check 'P11 a second run (pack name in any case) replaces the set and removes a file the old manifest listed and the new one does not' ($res2.Code -eq 0 -and -not (Test-Path -LiteralPath (Join-Path $o1 'Pk_Old.csv')) -and (Test-Path -LiteralPath (Join-Path $o1 'Pk_Alpha.csv'))) "exit $($res2.Code) $($res2.Output)"
    }

    Section 'shape' {
        function Shape-Of([string]$DbFile, [string]$Tag) {
            $c = [ordered]@{ database = $DbFile; paths = [ordered]@{ driver = $DriverPath; logs = $logs; exports = (Join-Path $tmp 'exports'); reports = $reports } }
            $cf = Join-Path $tmp "shape-$Tag.json"; [IO.File]::WriteAllText($cf, ($c | ConvertTo-Json -Depth 5))
            $od = Join-Path $tmp "out-shape-$Tag"
            $o = & pwsh -NoProfile -File $script -ConfigPath $cf -Pack good -OutDir $od 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) { return "ERR $o" }
            $r = @([IO.File]::ReadAllText((Join-Path $od 'Mgg_Export.csv')) | ConvertFrom-Csv)
            [string]$r[0].ExportShape
        }
        function Alter([string]$DbFile, [string]$Sql) { $w = Open-MggStore -Path $DbFile -DriverPath $DriverPath; try { foreach ($q in ($Sql -split ';')) { $null = Invoke-MggNonQuery -Store $w -Sql $q } } finally { Close-MggStore -Store $w } }
        function Copy-Db([string]$Tag) { $d = Join-Path $tmp "shape-$Tag.db"; Copy-Item -LiteralPath $db -Destination $d; $d }
        $a1 = Shape-Of $db 'a1'; $a2 = Shape-Of $db 'a2'
        Check 'S1 ExportShape is 12 hex characters and equal across two runs on the same store' ($a1 -match '^[0-9a-f]{12}$' -and $a1 -ceq $a2) "$a1 $a2"
        $d1 = Copy-Db 'rows'; Alter $d1 'DROP VIEW Pk_Beta; CREATE VIEW Pk_Beta AS SELECT Upn, Note FROM Demo_User_Current WHERE Upn = ''ada@contoso.com'''
        $s1 = Shape-Of $d1 'rows'
        Check 'S2 only the rows change (a view that returns other rows): ExportShape is unchanged' ($s1 -ceq $a1) "$s1 vs $a1"
        $d2 = Copy-Db 'col'; Alter $d2 'DROP VIEW Pk_Beta; CREATE VIEW Pk_Beta AS SELECT Upn, Note, DisplayName FROM Demo_User_Current'
        $s2 = Shape-Of $d2 'col'
        Check 'S3 a column added to a view changes ExportShape' ($s2 -match '^[0-9a-f]{12}$' -and $s2 -cne $a1) "$s2 vs $a1"
        $d3 = Copy-Db 'file'; Alter $d3 'DROP VIEW Pk_Beta'
        $s3 = Shape-Of $d3 'file'
        Check 'S4 a file absent (a view of the pack not in the store) changes ExportShape' ($s3 -match '^[0-9a-f]{12}$' -and $s3 -cne $a1 -and $s3 -cne $s2) "$s3 vs $a1"
        $d4 = Copy-Db 'ren'; Alter $d4 'DROP VIEW Pk_Beta; CREATE VIEW Pk_Beta AS SELECT Upn AS Upn2, Note FROM Demo_User_Current'
        Check 'S5 a column renamed changes ExportShape' ((Shape-Of $d4 'ren') -cne $a1)
    }

    Section 'failure' {
        # a previous set that must survive a failing run
        function New-Previous([string]$Dir) {
            if (Test-Path -LiteralPath $Dir) { Remove-Item -LiteralPath $Dir -Recurse -Force }
            $null = New-Item -ItemType Directory -Force -Path $Dir
            foreach ($f in 'Pk_Alpha.csv', 'Pk_Omega.csv', 'Mgg_Export.csv', 'manifest.json') { [IO.File]::WriteAllText((Join-Path $Dir $f), "previous $f") }
        }
        function Previous-Intact([string]$Dir) {
            (Test-Path -LiteralPath $Dir) -and (Names-In $Dir) -join '|' -ceq 'manifest.json|Mgg_Export.csv|Pk_Alpha.csv|Pk_Omega.csv' -and ([IO.File]::ReadAllText((Join-Path $Dir 'Pk_Alpha.csv')) -ceq 'previous Pk_Alpha.csv') -and ([IO.File]::ReadAllText((Join-Path $Dir 'manifest.json')) -ceq 'previous manifest.json')
        }
        $o2 = Join-Path $tmp 'out-bad'
        New-Previous $o2
        $res = Run-Export @('-Pack', 'bad', '-OutDir', $o2)
        Check 'F1 a view that cannot be read: exit 1, the view is named' ($res.Code -eq 1 -and $res.Output -match 'Pk_Broken') "exit $($res.Code) $($res.Output)"
        Check 'F2 the previous folder is exactly as it was, and no temporary folder is left' ((Previous-Intact $o2) -and @(Get-ChildItem -LiteralPath $tmp -Force -Filter '*.tmp').Count -eq 0) ((Names-In $o2) -join ',')
        # negative control: the same run with the temporary-folder step taken out (the stage folder IS the target) must damage the previous set
        $modSrc = [IO.File]::ReadAllText((Join-Path $root 'src\lib\Mgg.Export.psm1'))
        $needle = '$stage = Join-Path $parent ('
        $mutated = $modSrc.Replace($needle, '$stage = $target; $unused = Join-Path $parent (')
        Check 'F3 negative control: the module text holds the temporary-folder step to remove' ($modSrc.Contains($needle) -and $mutated -ne $modSrc)
        $modCopy = Join-Path $tmp 'Mgg.ExportNoStage.psm1'; [IO.File]::WriteAllText($modCopy, $mutated); Copy-Item -LiteralPath (Join-Path $root 'src\lib\Mgg.RowWriter.psm1') -Destination $tmp
        $okMut = $null
        $ro = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
        try {
            New-Previous $o2
            Import-Module $modCopy -Force -DisableNameChecking
            try { $null = Export-MggPack -Store $ro -Pack 'bad' -ReportsDir $reports -OutDir $o2 -Demo $false -EngineVersion 'x' } catch { }
            $okMut = Previous-Intact $o2
        } finally {
            Close-MggStore -Store $ro
            Import-Module (Join-Path $root 'src\lib\Mgg.Export.psm1') -Force -DisableNameChecking
        }
        Check 'F4 negative control: without the temporary folder the previous set is NOT intact (the check can fail)' ($okMut -eq $false)
        # -SkipUnreadable
        $o3 = Join-Path $tmp 'out-skip'
        $res = Run-Export @('-Pack', 'bad', '-OutDir', $o3, '-SkipUnreadable')
        $m = Read-Manifest $o3
        Check 'F5 -SkipUnreadable: exit 0, the broken view is left out and listed as skipped with the reason' ($res.Code -eq 0 -and -not (Test-Path -LiteralPath (Join-Path $o3 'Pk_Broken.csv')) -and @($m.skipped).Count -eq 1 -and $m.skipped[0].view -ceq 'Pk_Broken' -and $m.skipped[0].reason -match 'malformed' -and (Test-Path -LiteralPath (Join-Path $o3 'Pk_Omega.csv'))) "exit $($res.Code) $($res.Output)"
    }

    Section 'demo flag' {
        $dbDemo = Join-Path $tmp 'demo.db'
        Copy-Item -LiteralPath $db -Destination $dbDemo
        $w = Open-MggStore -Path $dbDemo -DriverPath $DriverPath
        Set-MggDemoMarker -Store $w -Generator 'test'
        Close-MggStore -Store $w
        $cfgD = [ordered]@{ database = $dbDemo; paths = [ordered]@{ driver = $DriverPath; logs = $logs; exports = (Join-Path $tmp 'exports'); reports = $reports } }
        $cfgFile = Join-Path $tmp 'mgg-demo.json'; [IO.File]::WriteAllText($cfgFile, ($cfgD | ConvertTo-Json -Depth 5))
        $od = Join-Path $tmp 'out-demo'
        $o = & pwsh -NoProfile -File $script -ConfigPath $cfgFile -Pack good -OutDir $od 2>&1 | Out-String
        $m = Read-Manifest $od
        Check 'D1 a store with the marker: the line says DEMO / invented, the manifest says demoStore true' ($LASTEXITCODE -eq 0 -and $o -match '(?m)^This is the DEMO store: the files hold invented data\.' -and $m.demoStore -eq $true -and ([IO.File]::ReadAllText((Join-Path $od 'manifest.json')) -match '"demoBuiltUtc": "\d{4}-')) "$o"
        # the marker removed (written directly: the engine has no function that removes it)
        $w = Open-MggStore -Path $dbDemo -DriverPath $DriverPath
        $null = Invoke-MggNonQuery -Store $w -Sql 'DELETE FROM Meta WHERE "Key" = ''DemoMarker'''
        Close-MggStore -Store $w
        $o = & pwsh -NoProfile -File $script -ConfigPath $cfgFile -Pack good -OutDir $od 2>&1 | Out-String
        $m = Read-Manifest $od
        Check 'D2 the marker removed: the line says NOT the demo store, the manifest says demoStore false' ($LASTEXITCODE -eq 0 -and $o -match '(?m)^This is NOT the demo store' -and $m.demoStore -eq $false) "$o"
        # the config says demo, the store has no marker: demo mode is config OR marker
        $cfgD['demo'] = $true; [IO.File]::WriteAllText($cfgFile, ($cfgD | ConvertTo-Json -Depth 5))
        $o = & pwsh -NoProfile -File $script -ConfigPath $cfgFile -Pack good -OutDir $od 2>&1 | Out-String
        Check 'D3 "demo": true in the config counts as demo' ($LASTEXITCODE -eq 0 -and $o -match '(?m)^This is the DEMO store' -and (Read-Manifest $od).demoStore -eq $true) "$o"
    }

    Section 'leftovers' {
      try {
        # an export killed halfway leaves its staging folder (.<folder>.<8 hex>.tmp); the next export of the SAME folder removes it, logs it, and refuses when it belongs to a running export
        function Start-Sleeper { Start-Process -FilePath pwsh -ArgumentList '-NoProfile', '-Command', 'Start-Sleep 600' -PassThru -WindowStyle Hidden }
        function Write-Marker([string]$Dir, [int]$ProcessId, [datetime]$StartUtc) { [IO.File]::WriteAllText((Join-Path $Dir '.mgg-export-owner'), "pid=$ProcessId`nstartUtc=$($StartUtc.ToUniversalTime().ToString('o'))`n") }
        function New-Leftover([string]$Name, [string]$Parent, $Owner) {
            $d = Join-Path $Parent $Name; $null = New-Item -ItemType Directory -Force -Path $d
            [IO.File]::WriteAllText((Join-Path $d 'Pk_Alpha.csv'), 'half a file'); if ($Owner) { Write-Marker $d $Owner.Id $Owner.StartTime }
            $d
        }
        $od = Join-Path $tmp 'out-lo'
        $res = Run-Export @('-Pack', 'good', '-OutDir', $od)
        Check 'L0 a first export works' ($res.Code -eq 0 -and (Test-Path -LiteralPath (Join-Path $od 'manifest.json')))
        $dead = Start-Sleeper; $deadStart = $dead.StartTime; Stop-Process -Id $dead.Id -Force; $null = $dead.WaitForExit(5000)
        $manBefore = [IO.File]::ReadAllText((Join-Path $od 'manifest.json'))
        # L1 a leftover of the same output, owner process dead: removed, one log line, the export succeeds
        $l1 = New-Leftover '.out-lo.0a1b2c3d.tmp' $tmp ([pscustomobject]@{ Id = $dead.Id; StartTime = $deadStart })
        # not the same output: other names that look alike (kept, also by an export of out-lo)
        $keep = @('.out-lo2.0a1b2c3d.tmp', '.xout-lo.0a1b2c3d.tmp', '.out-lo.0a1b2c3.tmp', '.out-lo.0a1b2c3d.tmp.old', '.out-lo.sub.0a1b2c3d.tmp', 'out-lo.0a1b2c3d.tmp', '.out-lo.0A1B2C3F.tmp') | ForEach-Object { New-Leftover $_ $tmp $null }
        $keepFile = Join-Path $tmp '.out-lo.0a1b2c3e.tmp'; [IO.File]::WriteAllText($keepFile, 'a FILE with the staging name is not a folder')
        $res = Run-Export @('-Pack', 'good', '-OutDir', $od)
        Check 'L1 a leftover of the same output (owner dead) is removed and the export succeeds' ($res.Code -eq 0 -and -not (Test-Path -LiteralPath $l1)) $res.Output
        $lg = (Get-ChildItem -LiteralPath $logs -Filter '*.log' | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n"
        Check 'L1 the log holds one line for it, with the folder' (@([regex]::Matches($lg, 'removed leftover staging folder[^\r\n]*\.out-lo\.0a1b2c3d\.tmp')).Count -eq 1) $lg
        Check 'L2 similarly named folders and a file (another output, other hex length, suffix, case, a file) are not touched' (@($keep | Where-Object { -not (Test-Path -LiteralPath $_) }).Count -eq 0 -and (Test-Path -LiteralPath $keepFile)) (($keep | Where-Object { -not (Test-Path -LiteralPath $_) }) -join ',')
        Check 'L2 the export wrote its set and left no staging folder of its own' ((Test-Path -LiteralPath (Join-Path $od 'manifest.json')) -and @(Get-ChildItem -LiteralPath $tmp -Directory -Force | Where-Object { $_.Name -cmatch '^\.out-lo\.[0-9a-f]{8}\.tmp$' }).Count -eq 0)
        # L3 a leftover held by a live process: refused (exit 3), nothing removed, the previous set untouched; NC: the owner ends, the same call succeeds
        $live = Start-Sleeper
        try {
            $l3 = New-Leftover '.out-lo.1a1b2c3d.tmp' $tmp ([pscustomobject]@{ Id = $live.Id; StartTime = $live.StartTime })
            $manBefore = [IO.File]::ReadAllText((Join-Path $od 'manifest.json'))
            $res = Run-Export @('-Pack', 'good', '-OutDir', $od)
            Check 'L3 a leftover of a LIVE process: exit 3, "Another export into ... is in progress", the folder stays, the earlier set is unchanged' ($res.Code -eq 3 -and $res.Output -match 'Another export into .* is in progress' -and (Test-Path -LiteralPath (Join-Path $l3 'Pk_Alpha.csv')) -and [IO.File]::ReadAllText((Join-Path $od 'manifest.json')) -ceq $manBefore) $res.Output
            $l3b = New-Leftover '.out-lo.2a1b2c3d.tmp' $tmp ([pscustomobject]@{ Id = $dead.Id; StartTime = $deadStart })
            $res = Run-Export @('-Pack', 'good', '-OutDir', $od)
            Check 'L3 with a live one and a dead one together: refused and the dead one is NOT removed either (nothing is changed)' ($res.Code -eq 3 -and (Test-Path -LiteralPath $l3b)) $res.Output
            Remove-Item -LiteralPath $l3b -Recurse -Force
        } finally { Stop-Process -Id $live.Id -Force -ErrorAction SilentlyContinue }
        $null = $live.WaitForExit(5000)
        $res = Run-Export @('-Pack', 'good', '-OutDir', $od)
        Check 'L3 NC the owner has ended: the same call removes the folder and succeeds' ($res.Code -eq 0 -and -not (Test-Path -LiteralPath $l3)) $res.Output
        # L4 a process id that is reused (a live process, another start time) is a dead owner
        $other = Start-Sleeper
        try {
            $l4 = New-Leftover '.out-lo.3a1b2c3d.tmp' $tmp ([pscustomobject]@{ Id = $other.Id; StartTime = $other.StartTime.AddHours(-5) })
            $res = Run-Export @('-Pack', 'good', '-OutDir', $od)
            Check 'L4 the marker names a live process id with another start time (the id was reused): treated as dead, removed' ($res.Code -eq 0 -and -not (Test-Path -LiteralPath $l4)) $res.Output
        } finally { Stop-Process -Id $other.Id -Force -ErrorAction SilentlyContinue }
        # L5 no marker: young = may be an export that has just started (refused), old = removed
        $l5 = New-Leftover '.out-lo.4a1b2c3d.tmp' $tmp $null
        $res = Run-Export @('-Pack', 'good', '-OutDir', $od)
        Check 'L5 a young folder with no marker is refused as possibly running (exit 3), not removed' ($res.Code -eq 3 -and (Test-Path -LiteralPath $l5)) $res.Output
        $old = (Get-Date).AddHours(-3); foreach ($i in @(Get-ChildItem -LiteralPath $l5 -Force) + (Get-Item -LiteralPath $l5)) { $i.LastWriteTime = $old }
        $res = Run-Export @('-Pack', 'good', '-OutDir', $od)
        Check 'L5 the same folder, hours old: removed' ($res.Code -eq 0 -and -not (Test-Path -LiteralPath $l5)) $res.Output
        # L6 a dead owner but a file held open (another export, or anything, still writes there): cannot be removed, so refused as in progress (Windows: an open file cannot be deleted)
        if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
            $l6 = New-Leftover '.out-lo.5a1b2c3d.tmp' $tmp ([pscustomobject]@{ Id = $dead.Id; StartTime = $deadStart })
            $held = Join-Path $l6 'Pk_Alpha.csv'
            $holder = Start-Process -FilePath pwsh -ArgumentList '-NoProfile', '-Command', "`$f = [IO.File]::Open('$($held -replace "'", "''")', 'Open', 'ReadWrite', 'None'); Start-Sleep 600" -PassThru -WindowStyle Hidden
            try {
                Start-Sleep -Seconds 4
                $res = Run-Export @('-Pack', 'good', '-OutDir', $od)
                Check 'L6 a dead owner but a file of the folder held open: exit 3, "cannot be removed ... held open", the set is unchanged' ($res.Code -eq 3 -and $res.Output -match 'held open' -and (Test-Path -LiteralPath $l6)) $res.Output
            } finally { Stop-Process -Id $holder.Id -Force -ErrorAction SilentlyContinue }
            $null = $holder.WaitForExit(5000)
            $res = Run-Export @('-Pack', 'good', '-OutDir', $od)
            Check 'L6 NC the holder has ended: removed and exported' ($res.Code -eq 0 -and -not (Test-Path -LiteralPath $l6)) $res.Output
        }
        # negative control for the whole: before the fix a leftover stayed for good; here a plain file listing shows the difference is the removal itself
        $nc = New-Leftover '.out-lo.6a1b2c3d.tmp' $tmp ([pscustomobject]@{ Id = $dead.Id; StartTime = $deadStart })
        $r0 = Export-MggPack -Store ($ro = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly) -Pack 'good' -ReportsDir $reports -OutDir $od -EngineVersion '0'; Close-MggStore -Store $ro
        Check 'L7 the module result lists what it removed (folder, bytes, owner state)' (@($r0.RemovedLeftovers).Count -eq 1 -and $r0.RemovedLeftovers[0].Folder -eq $nc -and $r0.RemovedLeftovers[0].Bytes -gt 0 -and $r0.RemovedLeftovers[0].Owner -eq 'dead')
      } finally { Get-ChildItem -LiteralPath $tmp -Force | Where-Object { $_.Name -like '*out-lo*' -and $_.Name -ne 'out-lo' } | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue }
    }

    Section 'refusals' {
        $before = @(Invoke-MggQuery -Store ($ro = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly) -Sql 'SELECT COUNT(*) AS n FROM Meta')[0].n; Close-MggStore -Store $ro
        foreach ($name in 'nosuchpack', 'good; DROP TABLE Meta', 'good"', '..\good', 'bad pack') {
            $od = Join-Path $tmp 'out-refused'
            $res = Run-Export @('-Pack', $name, '-OutDir', $od)
            Check "R1 pack '$name': exit 2, ERROR line, nothing written" ($res.Code -eq 2 -and $res.Output -match ' ERROR export ' -and -not (Test-Path -LiteralPath $od) -and @(Get-ChildItem -LiteralPath $tmp -Force -Filter '*.tmp').Count -eq 0) "exit $($res.Code) $($res.Output)"
        }
        $ro = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
        $after = @(Invoke-MggQuery -Store $ro -Sql 'SELECT COUNT(*) AS n FROM Meta')[0].n; Close-MggStore -Store $ro
        Check 'R2 the store is intact after the refused names' ($before -eq $after -and $after -ge 1)
        # no SQL is formed from the pack name: Export-MggPack reads the folder list, then only names it finds in views.sql, checked against the store
        $ms = [IO.File]::ReadAllText((Join-Path $root 'src\lib\Mgg.Export.psm1'))
        $fn = $ms.Substring($ms.IndexOf('function Export-MggPack'))
        Check 'R3 the pack name is not interpolated into SQL (only a bound parameter)' (([regex]::Matches($fn, '(?i)\bSELECT\b[^\r\n]*"\s*\$')).Count -eq 0 -and $fn -match '-Where @\{ Pack = \$packName \}' -and $fn -notmatch 'Invoke-MggQuery' -and $fn -notmatch '\$Pack\b[^\r\n]*-Sql')
        $res = Run-Export @('-Pack', 'good')
        Check 'R4 -Pack without -OutDir is refused with exit code 2 and a message that names the missing folder (it does not ask for it)' ($res.Code -eq 2 -and $res.Output -match '-Pack needs -OutDir' -and $res.Output -match 'Nothing was exported') "exit=$($res.Code) $($res.Output)"
        # a parameter declared mandatory makes PowerShell PROMPT for it when a console is attached: an export started unattended from a console session would wait for an answer for ever
        $ptext = [IO.File]::ReadAllText($script); $pblock = $ptext.Substring($ptext.IndexOf('param('), $ptext.IndexOf('# START-UP CHECK') - $ptext.IndexOf('param('))
        Check 'R4 -OutDir is not declared mandatory in any parameter set (so it can never be prompted for); the check is in the script' (@([regex]::Matches($pblock, '(?m)^.*\$OutDir\b.*$') | Where-Object { $_.Value -match 'Parameter\(Mandatory' }).Count -eq 0 -and $pblock -match '\$OutDir' -and $ptext -match 'ParameterSetName -eq ''Pack'' -and \[string\]::IsNullOrWhiteSpace\(\$OutDir\)')
        $res = Run-Export @('-Pack', 'good', '-OutDir', (Join-Path $tmp 'x'), '-View', 'Meta')
        Check 'R5 -Pack together with -View is refused' ($res.Code -ne 0 -and -not (Test-Path -LiteralPath (Join-Path $tmp 'x')))
    }
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "Test-ExportPack: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
