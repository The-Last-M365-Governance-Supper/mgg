# Mgg.Export.psm1 - the flat export: any view or table of the store to a CSV file (DESIGN.md section 11, docs\export.md).
# Reads only. It never builds SQL from what the caller types: the view and the columns are checked against the store's own list of
# objects and columns, and only the names found there (quoted) go into the statement.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Mgg.RowWriter.psm1') -DisableNameChecking       # the row loop (compiled or PowerShell); module scope only

$script:ViewPattern    = '^[A-Za-z][A-Za-z0-9_]{0,127}$'       # a table is at most 61 characters, a view made from it 69 (<Table>_Current)
$script:ColumnPattern  = '^[A-Za-z_][A-Za-z0-9_]{0,127}$'      # system columns start with an underscore
$script:ExcelMaxRows   = 1048575                               # the sheet has 1,048,576 rows; one of them is the header
$script:ContractViews   = @('Mgg_Action', 'Mgg_Ownership', 'Mgg_ObjectEntity', 'Mgg_PackFreshness', 'Mgg_Product')   # the engine's views any front end may read (docs\reports.md)

function Get-MggExportObject {
    # The table or view of that name (any case) as the store spells it, with its columns in order. Throws when it does not exist.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name)
    if ($Name -cnotmatch $script:ViewPattern) { throw "Invalid view name '$Name': a plain identifier is expected ($($script:ViewPattern))." }
    $found = @(Get-MggTableList -Store $Store -Name $Name)
    if ($found.Count -eq 0) { throw "No table or view named '$Name' in the store." }
    $canonical = [string]$found[0].Name
    $cols = @(Get-MggTableColumns -Store $Store -Name $canonical)
    [pscustomobject]@{ Name = $canonical; Type = [string]$found[0].Type; Columns = $cols }
}

function Resolve-MggExportColumns {
    # -Columns checked against the object: plain identifiers, each one a column of it (any case), none twice. Returns the store's spelling,
    # in the order asked for. No -Columns: every column.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Object, [string[]]$Columns)
    $asked = @(@($Columns) | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($asked.Count -eq 0) { return [string[]]$Object.Columns }
    $result = [System.Collections.Generic.List[string]]::new()
    foreach ($c in $asked) {
        if ($c -cnotmatch $script:ColumnPattern) { throw "Invalid column name '$c': a plain identifier is expected ($($script:ColumnPattern))." }
        $hit = @($Object.Columns | Where-Object { $_ -ieq $c })
        if ($hit.Count -eq 0) { throw "'$($Object.Name)' has no column '$c' (columns: $($Object.Columns -join ', '))." }
        if ($result -contains $hit[0]) { throw "Column '$c' is listed twice." }
        $result.Add($hit[0])
    }
    [string[]]$result.ToArray()
}

function ConvertTo-MggCsvField {
    # One value as a CSV field. NULL is an empty field. Text is written exactly as stored: a date is already ISO text in the store
    # (2025-01-31T08:00:00Z) and stays that, it is not turned into a locale date. Quoted when it holds a comma, a quote or a line
    # break, or begins or ends with a space.
    # -NeutraliseFormulas: text that begins with = + - @ (or a tab / carriage return) gets a leading apostrophe, so a spreadsheet
    # does not run it as a formula (a display name is whatever a user typed).
    param($Value, [switch]$NeutraliseFormulas)
    if ($null -eq $Value -or $Value -is [DBNull]) { return '' }
    if ($Value -is [string]) { $s = $Value }
    elseif ($Value -is [long] -or $Value -is [int]) { return ([long]$Value).ToString([Globalization.CultureInfo]::InvariantCulture) }
    elseif ($Value -is [double]) { return ([double]$Value).ToString('R', [Globalization.CultureInfo]::InvariantCulture) }
    elseif ($Value -is [byte[]]) { $s = [BitConverter]::ToString($Value).Replace('-', '') }
    else { $s = [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0}', $Value) }
    if ($NeutraliseFormulas -and $s.Length -gt 0) {
        $c = $s[0]
        if ($c -eq '=' -or $c -eq '+' -or $c -eq '-' -or $c -eq '@' -or $c -eq "`t" -or $c -eq "`r") { $s = "'" + $s }
    }
    if ($s.Length -eq 0) { return '' }
    if ($s.IndexOfAny([char[]]@(',', '"', "`r", "`n")) -ge 0 -or $s[0] -eq ' ' -or $s[$s.Length - 1] -eq ' ') { return '"' + $s.Replace('"', '""') + '"' }
    $s
}

function Export-MggView {
    # Writes the rows of a view or table to -Path as CSV. UTF-8 with a byte order mark (Excel opens it correctly), CRLF line ends, a header
    # line, fields quoted as RFC 4180 says. Streams: one row is in memory at a time. The file is written under a temporary name in
    # the same folder and renamed when it is complete, so a reader never sees half a file and a failure leaves the old file as it was.
    # Returns @{ View; Path; Columns; Rows; Truncated; OverExcelLimit; Seconds }.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][string]$View,
        [Parameter(Mandatory)][string]$Path,
        [string[]]$Columns,
        [long]$MaxRows,                        # 0 or absent: no limit
        [switch]$NeutraliseFormulas
    )
    if ($PSBoundParameters.ContainsKey('MaxRows') -and $MaxRows -lt 0) { throw "Invalid -MaxRows $MaxRows`: 0 (no limit) or more." }
    $obj = Get-MggExportObject -Store $Store -Name $View
    $cols = Resolve-MggExportColumns -Object $obj -Columns $Columns
    $target = [IO.Path]::GetFullPath($Path)
    $dir = [IO.Path]::GetDirectoryName($target)
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { $null = New-Item -ItemType Directory -Force -Path $dir }
    $temp = Join-Path $dir ('.' + [IO.Path]::GetFileName($target) + '.' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp')

    # names come from the store's own catalogue; nothing the caller typed reaches the store except through that list
    $limit = if ($MaxRows -gt 0) { $MaxRows + 1 } else { 0 }           # one more than wanted, to know whether there was more

    $sw = [Diagnostics.Stopwatch]::StartNew()
    $written = [long]0; $truncated = $false
    $rd = $null
    $writer = $null; $reader = $null
    try {
        $writer = [IO.StreamWriter]::new($temp, $false, [Text.UTF8Encoding]::new($true), 65536)
        $writer.NewLine = "`r`n"
        $writer.WriteLine((($cols | ForEach-Object { ConvertTo-MggCsvField $_ }) -join ','))
        $rd = Get-MggRowReader -Store $Store -Table $obj.Name -Columns $cols -Limit $limit
        $reader = $rd.Reader
        # the rows: Mgg.RowWriter.psm1 (compiled or PowerShell, the same bytes; MGG_ROW_WRITER chooses). ConvertTo-MggCsvField above is the reference.
        $w = Write-MggCsvRows -Reader $reader -Writer $writer -Format Export -NeutraliseFormulas:$NeutraliseFormulas -MaxRows $MaxRows
        $written = [long]$w.Rows; $truncated = [bool]$w.Truncated; $route = [string]$w.Route; $note = $w.Note
        $reader.Dispose(); $reader = $null
        $writer.Dispose(); $writer = $null
        [IO.File]::Move($temp, $target, $true)
    } catch {
        if ($reader) { try { $reader.Dispose() } catch { } }
        if ($writer) { try { $writer.Dispose() } catch { } }
        try { if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force } } catch { }
        throw
    } finally { if ($rd) { $rd.Dispose() } }
    $sw.Stop()
    [pscustomobject]@{
        View = $obj.Name; Path = $target; Columns = $cols; Rows = $written; Truncated = $truncated
        OverExcelLimit = ($written -gt $script:ExcelMaxRows); Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1)
        Writer = $route; WriterNote = $note
    }
}


function Get-MggPackViewNames {
    # The views a pack's views.sql creates, in file order. Comments are dropped first; only plain identifiers are taken.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$SqlFile)
    $text = [IO.File]::ReadAllText($SqlFile)
    $text = [regex]::Replace($text, '/\*.*?\*/', ' ', 'Singleline')
    $text = [regex]::Replace($text, '--[^\r\n]*', ' ')
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($m in [regex]::Matches($text, '(?im)\bCREATE\s+VIEW\s+(?:IF\s+NOT\s+EXISTS\s+)?([A-Za-z_][A-Za-z0-9_]*)\s+AS\b')) {
        $n = $m.Groups[1].Value
        if ($n -cmatch $script:ViewPattern -and -not ($names -contains $n)) { $names.Add($n) }
    }
    $names.ToArray()
}

# The staging folder of a pack export is `.<folder>.<8 hex>.tmp` beside the output folder. Inside it a marker file names the process that made it (its id and start time), kept open
# until the export ends. An export that is killed leaves the folder behind; the next export of the SAME output folder finds it by its name and removes it, unless the process
# named in the marker is still running (then another export is in progress and this one stops). Nothing else is ever touched: the name must match exactly, for this output folder.
$script:StagingMarker = '.mgg-export-owner'
$script:StagingYoungSeconds = 120      # a folder with no readable marker that changed in the last two minutes may be an export that has just started

function Get-MggStagingState {
    # 'live' (the marker names a running process whose start time matches), 'dead' (it names none, or one that started at another time: the id was reused) or 'unknown' (no readable marker).
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Dir)
    $mf = Join-Path $Dir $script:StagingMarker
    $ownerPid = 0; $started = $null
    try {
        foreach ($l in @([IO.File]::ReadAllLines($mf))) {
            if ($l -match '^pid=(\d+)$') { $ownerPid = [int]$Matches[1] }
            elseif ($l -match '^startUtc=(.+)$') { $started = [datetime]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime() }
        }
    } catch { return [pscustomobject]@{ State = 'unknown'; ProcessId = 0; StartUtc = $null } }
    if ($ownerPid -le 0 -or $null -eq $started) { return [pscustomobject]@{ State = 'unknown'; ProcessId = 0; StartUtc = $null } }
    $p = Get-Process -Id $ownerPid -ErrorAction SilentlyContinue
    $live = $false
    if ($p) { try { $live = [math]::Abs(($p.StartTime.ToUniversalTime() - $started).TotalSeconds) -lt 2 } catch { $live = $true } }      # a start time that cannot be read: do not call it dead
    [pscustomobject]@{ State = $(if ($live) { 'live' } else { 'dead' }); ProcessId = $ownerPid; StartUtc = $started }
}

function Remove-MggStagingLeftover {
    # Removes the leftover staging folders of ONE output folder (-Target) from its parent; returns what it removed. Throws "Another export ... is in progress" and removes nothing when one of them
    # belongs to a running export, or cannot be removed because something holds it open. A folder that is a link (junction, symbolic link) is never touched.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Target, [scriptblock]$Log)
    $parent = [IO.Path]::GetDirectoryName($Target); $leaf = [IO.Path]::GetFileName($Target)
    if (-not $parent -or -not $leaf -or -not (Test-Path -LiteralPath $parent -PathType Container)) { return @() }
    $pattern = '^\.' + [regex]::Escape($leaf) + '\.(?-i:[0-9a-f]{8})\.tmp$'
    $isWin = [Environment]::OSVersion.Platform -eq 'Win32NT'
    $found = @(Get-ChildItem -LiteralPath $parent -Directory -Force | Where-Object { ($(if ($isWin) { $_.Name -imatch $pattern } else { $_.Name -cmatch $pattern })) -and -not $_.LinkType -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })
    $plan = foreach ($d in $found) {
        $st = Get-MggStagingState -Dir $d.FullName
        $newest = (@(Get-ChildItem -LiteralPath $d.FullName -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.LastWriteTimeUtc }) + $d.LastWriteTimeUtc | Measure-Object -Maximum).Maximum
        $young = ([datetime]::UtcNow - $newest).TotalSeconds -lt $script:StagingYoungSeconds
        if ($st.State -eq 'live') { throw "Another export into '$Target' is in progress (staging folder '$($d.FullName)', process $($st.ProcessId) started $($st.StartUtc.ToString('yyyy-MM-dd HH:mm:ss'))Z); nothing was changed. Wait until it ends." }
        if ($st.State -eq 'unknown' -and $young) { throw "Another export into '$Target' may be in progress (staging folder '$($d.FullName)' changed less than $($script:StagingYoungSeconds) seconds ago and has no owner marker); nothing was changed. Wait and try again." }
        [pscustomobject]@{ Dir = $d; State = $st.State }
    }
    $removed = [System.Collections.Generic.List[object]]::new()
    foreach ($x in @($plan)) {
        $bytes = [int64](Get-ChildItem -LiteralPath $x.Dir.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
        # everything but the owner marker first, the marker and the folder last: a folder that cannot be emptied keeps its marker (so that the next try sees the same dead owner)
        $mk = Join-Path $x.Dir.FullName $script:StagingMarker
        foreach ($ch in @(Get-ChildItem -LiteralPath $x.Dir.FullName -Force | Where-Object { $_.FullName -ne $mk })) { try { Remove-Item -LiteralPath $ch.FullName -Recurse -Force -ErrorAction Stop } catch { } }
        if (@(Get-ChildItem -LiteralPath $x.Dir.FullName -Force | Where-Object { $_.FullName -ne $mk }).Count -eq 0) { try { Remove-Item -LiteralPath $x.Dir.FullName -Recurse -Force -ErrorAction Stop } catch { } }
        if (Test-Path -LiteralPath $x.Dir.FullName) { throw "Another export into '$Target' is in progress: the staging folder '$($x.Dir.FullName)' cannot be removed because it is held open. Nothing else was changed." }
        $removed.Add([pscustomobject]@{ Folder = $x.Dir.FullName; Bytes = $bytes; Owner = $x.State })
        if ($Log) { & $Log 'INFO' ([ordered]@{ action = 'removed leftover staging folder'; folder = $x.Dir.FullName; bytes = $bytes; owner = $x.State }) }
    }
    $removed.ToArray()
}

function Export-MggPack {
    # Every view a report pack needs, one CSV per view, into one folder. File name = <view name as declared>.csv, same file format as Export-MggView (it is the
    # same function that writes each file). Views: those of reports\<Pack>\views.sql that the store holds, then the engine's contract views that exist.
    # Safe by construction: everything is written into a temporary folder beside -OutDir; the files are moved into -OutDir only when every view was exported
    # (a failed run leaves the previous set as it was), the manifest last. -SkipUnreadable: a view that cannot be read is left out and listed in the manifest.
    # The pack name is checked against the folders found under -ReportsDir; nothing the caller typed becomes SQL (the view names come from the pack file and are checked against the store).
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][string]$Pack,
        [Parameter(Mandatory)][string]$ReportsDir,
        [Parameter(Mandatory)][string]$OutDir,
        [switch]$SkipUnreadable,
        [switch]$NeutraliseFormulas,
        [object]$Demo,                         # $true / $false / $null (could not tell): recorded in the manifest
        [string]$DemoBuiltUtc,
        [string]$EngineVersion,
        [scriptblock]$Log                     # called as & $Log 'INFO' <ordered data>: one line per leftover staging folder removed
    )
    if ($Pack -cnotmatch $script:ViewPattern) { throw "Invalid pack name '$Pack': a plain identifier is expected ($($script:ViewPattern))." }
    $packs = @(if (Test-Path -LiteralPath $ReportsDir -PathType Container) { Get-ChildItem -LiteralPath $ReportsDir -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'views.sql') -PathType Leaf } | Sort-Object Name })
    $hit = @($packs | Where-Object { $_.Name -ieq $Pack })
    if ($hit.Count -eq 0) { throw "No report pack named '$Pack' (packs: $((@($packs | ForEach-Object { $_.Name })) -join ', '))." }
    $packName = [string]$hit[0].Name
    $declared = @(Get-MggPackViewNames -SqlFile (Join-Path $hit[0].FullName 'views.sql'))

    # what the store holds, from its own list
    $items = [System.Collections.Generic.List[object]]::new(); $notInStore = [System.Collections.Generic.List[string]]::new()
    foreach ($n in $declared) {
        $o = $null; try { $o = Get-MggExportObject -Store $Store -Name $n } catch { }
        if ($o) { $items.Add([pscustomobject]@{ View = $o.Name; Kind = 'pack' }) } else { $notInStore.Add($n) }
    }
    foreach ($n in $script:ContractViews) {
        $o = $null; try { $o = Get-MggExportObject -Store $Store -Name $n } catch { }
        if ($o) { $items.Add([pscustomobject]@{ View = $o.Name; Kind = 'engine' }) } else { $notInStore.Add($n) }
    }
    if ($items.Count -eq 0) { throw "Pack '$packName': the store holds none of its views (install it with Install-MggReport.ps1 -Report $packName)." }

    $target = [IO.Path]::GetFullPath($OutDir).TrimEnd('\', '/')
    $parent = [IO.Path]::GetDirectoryName($target)
    if (-not $parent) { throw "-OutDir '$OutDir' has no parent folder; give a folder name." }
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { $null = New-Item -ItemType Directory -Force -Path $parent }
    $removedLeftovers = @(Remove-MggStagingLeftover -Target $target -Log $Log)      # the staging folders of earlier runs of THIS output folder that were killed halfway; throws when another export is running into it
    $stage = Join-Path $parent ('.' + [IO.Path]::GetFileName($target) + '.' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp')
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $files = [System.Collections.Generic.List[object]]::new(); $skipped = [System.Collections.Generic.List[object]]::new()
    $owner = $null
    try {
        $null = New-Item -ItemType Directory -Force -Path $stage
        $me = Get-Process -Id $PID      # the owner marker: who made this folder, held open until the export ends, so that the next export can tell a running export from a dead one
        $owner = [IO.File]::Open((Join-Path $stage $script:StagingMarker), [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        $ob = [Text.UTF8Encoding]::new($false).GetBytes("pid=$PID`nstartUtc=$($me.StartTime.ToUniversalTime().ToString('o'))`n"); $owner.Write($ob, 0, $ob.Length); $owner.Flush()
        foreach ($it in $items) {
            $f = Join-Path $stage ($it.View + '.csv')
            try { $r = Export-MggView -Store $Store -View $it.View -Path $f -NeutraliseFormulas:$NeutraliseFormulas }
            catch {
                if ($SkipUnreadable) { $skipped.Add([ordered]@{ view = $it.View; reason = ($_.Exception.Message -replace '\s+', ' ') }); continue }
                throw "view $($it.View) cannot be read: $($_.Exception.Message)"
            }
            $files.Add([ordered]@{ file = $it.View + '.csv'; view = $it.View; kind = $it.Kind; rows = $r.Rows; bytes = (Get-Item -LiteralPath $f).Length })
        }
        # ExportShape: changes when the shape of the files changes (a file added, removed or renamed, a column added, removed or renamed), never with the rows.
        # SHA-256 over the sorted "<file>|<header line>" of every pack and engine view file (not Mgg_Export.csv, not the manifest), 12 hex characters.
        $exportedUtc = [datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture)
        $lines = [System.Collections.Generic.List[string]]::new()
        foreach ($f in $files) {
            $rd0 = [IO.StreamReader]::new((Join-Path $stage $f.file), [Text.UTF8Encoding]::new($true), $true)
            try { $head = $rd0.ReadLine() } finally { $rd0.Dispose() }
            $lines.Add($f.file + '|' + $head)
        }
        $sorted = [string[]]@($lines | Sort-Object { $_ } -CaseSensitive)
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($sorted -join "`n")))).Replace('-', '').Substring(0, 12).ToLowerInvariant() } finally { $sha.Dispose() }
        # Mgg_Export.csv: one row for a report that reads CSV files only (a missing or unreadable JSON must not break it), written like every other file
        $demoCell = if ($Demo -eq $true) { '1' } elseif ($Demo -eq $false) { '0' } else { '' }
        $ef = Join-Path $stage 'Mgg_Export.csv'
        $ew = [IO.StreamWriter]::new($ef, $false, [Text.UTF8Encoding]::new($true), 4096)
        try {
            $ew.NewLine = "`r`n"
            $ew.WriteLine('Pack,EngineVersion,ExportShape,ExportedUtc,DemoStore')
            $ew.WriteLine((@($packName, $EngineVersion, $hash, $exportedUtc, $demoCell) | ForEach-Object { ConvertTo-MggCsvField $_ }) -join ',')
        } finally { $ew.Dispose() }
        $files.Add([ordered]@{ file = 'Mgg_Export.csv'; view = 'Mgg_Export'; kind = 'export'; rows = 1; bytes = (Get-Item -LiteralPath $ef).Length })
        # the data date per feed the pack reads (Mgg_PackFreshness); a store without that view has none
        $feeds = @()
        try {
            $feeds = @(Get-MggViewRows -Store $Store -View 'Mgg_PackFreshness' -Where @{ Pack = $packName } -OrderBy 'Feed' |
                ForEach-Object { [ordered]@{ feed = $(if ($null -ne $_.Feed) { [string]$_.Feed }); state = [string]$_.State; lastCompleteUtc = $(if ($null -ne $_.LastCompleteUtc) { [string]$_.LastCompleteUtc }) } })
        } catch { }
        $manifest = [ordered]@{
            pack = $packName; engineVersion = $EngineVersion
            versionNote = 'These files match this engine version only; a report should refuse a folder made by another version.'
            exportedUtc = $exportedUtc
            exportShape = $hash
            demoStore = $Demo; demoBuiltUtc = $(if ($DemoBuiltUtc) { $DemoBuiltUtc })
            note = $(if ($Demo -eq $true) { 'invented data (demo store)' } elseif ($Demo -eq $false) { "the organisation's data" } else { 'could not tell whether the store is the demo store; treat as the organisation''s data' })
            feeds = $feeds; files = @($files); skipped = @($skipped); notInStore = @($notInStore)
        }
        [IO.File]::WriteAllText((Join-Path $stage 'manifest.json'), ($manifest | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))

        # all views exported: now move the files in, the manifest last. A file the previous manifest listed and this one does not is removed.
        $old = @()
        $oldManifest = Join-Path $target 'manifest.json'
        if (Test-Path -LiteralPath $oldManifest -PathType Leaf) { try { $old = @(([IO.File]::ReadAllText($oldManifest) | ConvertFrom-Json).files | ForEach-Object { [string]$_.file }) } catch { } }
        if (-not (Test-Path -LiteralPath $target -PathType Container)) { $null = New-Item -ItemType Directory -Force -Path $target }
        foreach ($f in $files) { [IO.File]::Move((Join-Path $stage $f.file), (Join-Path $target $f.file), $true) }
        [IO.File]::Move((Join-Path $stage 'manifest.json'), $oldManifest, $true)
        foreach ($n in $old) { if ($n -cmatch '^[A-Za-z0-9_]+\.csv$' -and -not ($files | Where-Object { $_.file -ceq $n })) { Remove-Item -LiteralPath (Join-Path $target $n) -Force -ErrorAction SilentlyContinue } }
    } finally {
        if ($owner) { try { $owner.Dispose() } catch { } }
        try { if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force } } catch { }
    }
    $sw.Stop()
    $totalBytes = 0; foreach ($f in $files) { $totalBytes += [long]$f.bytes }
    [pscustomobject]@{ Pack = $packName; ExportShape = $hash; Dir = $target; Files = @($files); Skipped = @($skipped); NotInStore = @($notInStore); Demo = $Demo
        RemovedLeftovers = @($removedLeftovers); Bytes = [long]$totalBytes; Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1) }
}

Export-ModuleMember -Function @('Export-MggView', 'Export-MggPack', 'Get-MggPackViewNames', 'Get-MggExportObject', 'Resolve-MggExportColumns', 'ConvertTo-MggCsvField')
