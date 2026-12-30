# Export-MggView.ps1 - the flat export (DESIGN.md section 11, docs\export.md): any view or table of the store as a CSV file.
#
#   pwsh -NoProfile -File src\Export-MggView.ps1 -View Entra_User_Current
#   pwsh -NoProfile -File src\Export-MggView.ps1 -View Entra_User_Current,Entra_GroupMember_Current -OutDir C:\Reports     several views, one process, one file each
#   $env:MGG_ROW_WRITER = 'powershell'     never compile the C# row writer (docs\export.md, "Speed"); same bytes, slower
#   pwsh -NoProfile -File src\Export-MggView.ps1 -View Exo_Mailbox_Current -Columns UserPrincipalName,PrimarySmtpAddress -MaxRows 1000 -OutFile C:\Reports\mailboxes.csv
#   pwsh -NoProfile -File src\Export-MggView.ps1 -Pack licences -OutDir C:\Reports\licences [-SkipUnreadable]     every view of a report pack, one CSV each, one folder
#
# Opens the store read-only: it works while a runner holds the store lock and writes, it never creates or changes anything in the
# database and it does not take the lock. No SQL from the command line: -View and -Columns are plain identifiers that are checked
# against the store, and there is no -Where (filter in a view, or in the spreadsheet).
#
# Config (the runner's file, default ..\config\mgg.json): only these keys are read here.
#   database        the SQLite file                      paths.driver  paths.logs   as for the runner
#   paths.exports   where a file goes when -OutFile is not given (default <config dir>\exports)
# -Pack: reports\<pack>\views.sql names the views; those the store holds, plus the engine's contract views that exist (Mgg_Action, Mgg_Ownership, Mgg_ObjectEntity,
# Mgg_PackFreshness, Mgg_Product), go to <OutDir>\<view>.csv (same file as -View makes) and manifest.json. They are written to a temporary folder beside OutDir and moved in
# only when every view was exported. The command prints one line saying whether the folder holds invented demo data or the organisation's data. paths.reports moves reports\.
# Output: UTF-8 with a byte order mark, CRLF, written under a temporary name and renamed at the end. More than 1,048,575 rows: a warning
# (the Excel sheet limit), the file is written in full.
# Exit: 0 written (also with the Excel warning); 1 the export failed; 2 configuration, driver, or a wrong -View / -Columns / -MaxRows; 3 (-Pack) another export into the same -OutDir is running, nothing was changed.
[CmdletBinding(DefaultParameterSetName = 'View')]
param(
    [string]$ConfigPath,
    [Parameter(Mandatory, ParameterSetName = 'View')][string[]]$View,         # one view, or several (a list or a comma separated string): one file each, in one process
    [Parameter(ParameterSetName = 'View')][string[]]$Columns,
    [Parameter(ParameterSetName = 'View')][long]$MaxRows,
    [Parameter(ParameterSetName = 'View')][string]$OutFile,                   # one view only
    [Parameter(Mandatory, ParameterSetName = 'Pack')][string]$Pack,
    [Parameter(ParameterSetName = 'View')][Parameter(ParameterSetName = 'Pack')][string]$OutDir,     # the folder: for the files of one or more views (default: paths.exports), or of the pack (required with -Pack: checked below, not declared mandatory, because a mandatory parameter makes PowerShell prompt when a console is attached and an unattended export would wait for an answer)
    [Parameter(ParameterSetName = 'Pack')][switch]$SkipUnreadable,
    [switch]$NeutraliseFormulas
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
if ($PSCmdlet.ParameterSetName -eq 'Pack' -and [string]::IsNullOrWhiteSpace($OutDir)) { [Console]::Error.WriteLine('Export-MggView: -Pack needs -OutDir <folder>, the folder the files of the pack are written to. Nothing was exported. Exit code 2.'); exit 2 }

$repo = Split-Path -Parent $PSScriptRoot
$inv  = [Globalization.CultureInfo]::InvariantCulture
$script:LogDir = $null

function Write-MggLog([string]$Level, [string]$What, [System.Collections.IDictionary]$Data) {
    # The runner's log format: <utc> <LEVEL> <event> <key=value ...>, to stdout and logs\mgg-<yyyyMMdd>.log.
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add([datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv)); $parts.Add($Level); $parts.Add($What)
    if ($Data) {
        foreach ($e in $Data.GetEnumerator()) {
            if ($null -eq $e.Value) { continue }
            $v = ([string]::Format($inv, '{0}', $e.Value)) -replace '\s+', ' '
            if ($v.Length -gt 600) { $v = $v.Substring(0, 600) + '...' }
            if ($v -eq '' -or $v -match '[\s"=]') { $v = '"' + $v.Replace('"', "'") + '"' }
            $parts.Add("$($e.Key)=$v")
        }
    }
    $line = $parts -join ' '
    Write-Host $line
    if ($script:LogDir) {
        try {
            $file = Join-Path $script:LogDir ('mgg-' + [datetime]::UtcNow.ToString('yyyyMMdd', $inv) + '.log')
            [IO.File]::AppendAllText($file, $line + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
        } catch { }                                      # a log file that cannot be written does not stop the export
    }
}

function Resolve-MggPath([string]$Value, [string]$Base, [string]$Default) {
    if (-not $Value) { return $Default }
    if ([IO.Path]::IsPathRooted($Value)) { return [IO.Path]::GetFullPath($Value) }
    [IO.Path]::GetFullPath((Join-Path $Base $Value))
}

$exitCode = 0
$store = $null
try {
    if (-not $ConfigPath) { $ConfigPath = Join-Path $repo 'config\mgg.json' }
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) { $e = [Exception]::new("config file not found: $ConfigPath"); $e.Data['MggExit'] = 2; throw $e }
    $ConfigPath = (Resolve-Path -LiteralPath $ConfigPath).ProviderPath
    $configDir = Split-Path -Parent $ConfigPath
    try { $config = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json -AsHashtable -Depth 50 }
    catch { $e = [Exception]::new("config file is not valid JSON: $($_.Exception.Message)"); $e.Data['MggExit'] = 2; throw $e }
    # database (the SQLite file) is checked by Resolve-MggStoreConfig below; a store provider named in the config's store may need none
    if ($config -isnot [System.Collections.IDictionary]) { $e = [Exception]::new("config: 'database' is missing"); $e.Data['MggExit'] = 2; throw $e }
    $paths = if ($config['paths'] -is [System.Collections.IDictionary]) { $config['paths'] } else { @{} }
    $dbPath     = Resolve-MggPath ([string]$config['database']) $configDir $null
    $driverDir  = Resolve-MggPath ([string]$paths['driver']) $configDir (Join-Path $repo 'lib\sqlite')
    $reportsDir = Resolve-MggPath ([string]$paths['reports']) $configDir (Join-Path $repo 'reports')
    $exportsDir = Resolve-MggPath ([string]$paths['exports']) $configDir (Join-Path $configDir 'exports')
    $script:LogDir = Resolve-MggPath ([string]$paths['logs']) $configDir (Join-Path $repo 'logs')
    try { $null = New-Item -ItemType Directory -Force -Path $script:LogDir } catch { $script:LogDir = $null }

    foreach ($m in 'Mgg.Store', 'Mgg.Export') {
        $file = Join-Path $PSScriptRoot "lib\$m.psm1"
        try { Import-Module $file -DisableNameChecking -Global } catch { $e = [Exception]::new("module $m could not be loaded: $($_.Exception.Message)"); $e.Data['MggExit'] = 2; throw $e }
    }
    try { $sc = Resolve-MggStoreConfig -Config $config -ConfigDir $configDir -RepoDir $repo; Use-MggStoreProvider -StoreConfig $sc; $openArgs = Get-MggStoreOpenArgs $sc }
    catch { $e = [Exception]::new($_.Exception.Message); $e.Data['MggExit'] = 2; throw $e }
    try { $store = Open-MggStore @openArgs -ReadOnly }
    catch { $e = [Exception]::new($_.Exception.Message); $e.Data['MggExit'] = 2; throw $e }

    if ($PSCmdlet.ParameterSetName -eq 'Pack') {
        # the pack name is checked against the folders of reports\ (Export-MggPack); a wrong one is a mistake of the caller (exit 2), found before anything is written
        $demoFlag = $null; $builtUtc = $null
        try {
            $marker = Get-MggDemoMarker -Store $store
            $src = Get-MggDemoSource -ConfigDemo ($config['demo'] -eq $true) -Marker $marker
            $demoFlag = [bool]$src; if ($marker) { $builtUtc = [string]$marker.BuiltUtc }
        } catch { $demoFlag = $null }                  # could not tell: never "not a demo"
        $engineVersion = [string](Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'lib\Mgg.Version.psd1')).Version
        $pa = @{ Store = $store; Pack = $Pack; ReportsDir = $reportsDir; OutDir = $OutDir; SkipUnreadable = $SkipUnreadable; NeutraliseFormulas = $NeutraliseFormulas; Demo = $demoFlag; DemoBuiltUtc = $builtUtc; EngineVersion = $engineVersion; Log = { param($Level, $Data) Write-MggLog $Level 'export' $Data } }
        $r = $null
        try { $r = Export-MggPack @pa }
        catch { if ($_.Exception.Message -like 'Another export into*') { $e = [Exception]::new($_.Exception.Message); $e.Data['MggExit'] = 3; throw $e } elseif ($_.Exception.Message -like 'No report pack named*' -or $_.Exception.Message -like 'Invalid pack name*' -or $_.Exception.Message -like 'Pack *: the store holds none*') { $e = [Exception]::new($_.Exception.Message); $e.Data['MggExit'] = 2; throw $e } else { throw } }
        $what = if ($demoFlag -eq $true) { 'This is the DEMO store: the files hold invented data.' } elseif ($demoFlag -eq $false) { 'This is NOT the demo store: the files hold the organisation''s own data.' } else { 'Could not tell whether this is the demo store: treat the files as the organisation''s own data.' }
        Write-Host "$what Folder: $($r.Dir)"
        Write-MggLog INFO export ([ordered]@{ pack = $r.Pack; files = $r.Files.Count; skipped = $(if ($r.Skipped.Count) { ($r.Skipped | ForEach-Object { $_.view }) -join ',' }); bytes = $r.Bytes; folder = $r.Dir; demo = $(if ($null -ne $demoFlag) { "$demoFlag".ToLowerInvariant() } else { 'unknown' }); seconds = $r.Seconds })
        $exitCode = 0
        exit 0
    }

    # -View is a list; pwsh -File hands "a,b" over as one string, so split it here
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($v in @($View | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })) { if (-not $names.Contains($v)) { $names.Add($v) } }
    if ($names.Count -eq 0) { $e = [Exception]::new('-View is empty'); $e.Data['MggExit'] = 2; throw $e }
    if ($names.Count -gt 1 -and $OutFile) { $e = [Exception]::new('-OutFile names one file; give -OutDir for several views'); $e.Data['MggExit'] = 2; throw $e }
    if ($OutFile -and $OutDir) { $e = [Exception]::new('-OutFile and -OutDir cannot be given together'); $e.Data['MggExit'] = 2; throw $e }
    if ($PSBoundParameters.ContainsKey('MaxRows') -and $MaxRows -lt 0) { $e = [Exception]::new('-MaxRows must be 0 (no limit) or more'); $e.Data['MggExit'] = 2; throw $e }
    # a wrong -View or -Columns is a mistake of the caller (exit 2), found for every view before anything is written
    $objects = @(foreach ($name in $names) {
        try { $o = Get-MggExportObject -Store $store -Name $name; $null = Resolve-MggExportColumns -Object $o -Columns $Columns; $o }
        catch { $e = [Exception]::new($_.Exception.Message); $e.Data['MggExit'] = 2; throw $e }
    })
    $folder = if ($OutDir) { Resolve-MggPath $OutDir (Get-Location).ProviderPath $null } else { $exportsDir }

    foreach ($obj in $objects) {
        $target = if ($OutFile) { $OutFile } else { Join-Path $folder ($obj.Name + '-' + [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss', $inv) + '.csv') }
        $args2 = @{ Store = $store; View = $obj.Name; Path = $target; NeutraliseFormulas = $NeutraliseFormulas }
        if ($Columns) { $args2['Columns'] = $Columns }
        if ($PSBoundParameters.ContainsKey('MaxRows')) { $args2['MaxRows'] = $MaxRows }
        try { $r = Export-MggView @args2 }
        catch { $exitCode = 1; Write-MggLog ERROR export ([ordered]@{ view = $obj.Name; exit = 1; error = $_.Exception.Message }); continue }     # the other views are still written
        Write-MggLog INFO export ([ordered]@{ view = $r.View; rows = $r.Rows; columns = $r.Columns.Count; file = $r.Path; seconds = $r.Seconds; maxRows = $(if ($MaxRows -gt 0) { $MaxRows }); truncated = $(if ($r.Truncated) { 'true' }) })
        if ($r.OverExcelLimit) {
            Write-MggLog WARN export ([ordered]@{ view = $r.View; rows = $r.Rows; reason = 'more than 1048575 rows: Excel shows at most 1,048,575 data rows (and one header row) and cuts off the rest; use -MaxRows, fewer columns of a smaller view, or a tool that reads CSV in full' })
        }
    }
}
catch {
    $code = $_.Exception.Data['MggExit']
    $exitCode = if ($code) { [int]$code } else { 1 }
    Write-MggLog ERROR export ([ordered]@{ view = (@($View) -join ","); pack = $Pack; exit = $exitCode; error = $_.Exception.Message })
}
finally {
    if ($store) { Close-MggStore -Store $store }
}
exit $exitCode
