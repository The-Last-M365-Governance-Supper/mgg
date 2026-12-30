# Install-MggReport.ps1 - puts the views of a report into the store (docs\reports.md).
#
#   pwsh -NoProfile -File src\Install-MggReport.ps1 -List
#   pwsh -NoProfile -File src\Install-MggReport.ps1 -Report licences
#   pwsh -NoProfile -File src\Install-MggReport.ps1 -File C:\Reports\my-views.sql
#   pwsh -NoProfile -File src\Install-MggReport.ps1 -Report groups -RefreshKept     rebuild the kept results of the report now, nothing is reinstalled
#
# A report is a folder under reports\ with a views.sql file: DROP VIEW IF EXISTS / CREATE VIEW statements over the landing tables and
# their _Current views. The file is applied in one transaction: all of its views, or none. It can be applied as often as needed.
#
# Only views: every statement must be DROP VIEW IF EXISTS <name> or CREATE VIEW <name> AS ..., a dropped name must be created again in
# the same file, and a name the engine owns (<Table>_Current, <Table>_Dim, <Table>_Wide, or any table) is refused. Nothing in a
# report file can change or remove landed data.
#
# kept.txt (next to views.sql, same style as landing-tables.txt): the views the report keeps as tables, one per line, in build order,
# '<ViewName>: (ColA, ColB); (ColC)' (each parenthesis is an index). For such a view the report's SELECT is installed as <ViewName>__src and
# <ViewName> is a table filled from it (docs\reports.md, "Kept results"). The tables are built at the end of the install, outside the one transaction;
# until a table is built the name is a view over <ViewName>__src, so a reader never finds it missing. The runner refreshes stale ones after its passes.
#
# After the install, every <Prefix>_Action, <Prefix>_Ownership and <Prefix>_ObjectEntity view of the store that has the contract columns is joined into Mgg_Action, Mgg_Ownership and Mgg_ObjectEntity
# (Mgg_Contract says which were taken and which skipped, and why; docs\reports.md, "Joining the home page"). A view that lacks a column or cannot be read is left
# out and logged as WARN contract. Names that start with Mgg_ belong to the engine and are refused in a report file.
#
# It does not take the store lock: the write is one short transaction, and a runner that is busy makes it wait, not fail.
# landing-tables.txt (next to views.sql, same style as setup-tables.txt): the landing tables and columns the views read. A table no feed has
# landed yet is made empty (with a _Current view), so every view is readable on a store where no feed has run; the first real load of the feed
# replaces it (DESIGN.md, empty landing tables). A table that exists keeps its rows and columns: the declared columns it lacks are added (NULL, never dropped or retyped; an older version may have made it), and the _Current view of a landing table whose columns changed is made again by the engine. A view over a table that is neither declared nor landed is
# created all the same and reported as "not readable yet".
# A landing line may end with the comment "# evidence-only": the table is evidence the pack uses where it can ("not checked" where it cannot), not something its main figures stand on. The
# feed behind it never makes the pack stale (Mgg_FindingPackAsOf) and never blanks a "Data as of"; the installer records the list in Meta 'EvidenceTables:<report>' (docs\reports.md).
#
# Config (the runner's file, default ..\config\mgg.json): database, paths.driver, paths.logs, paths.reports (default <repo>\reports).
# Exit: 0 applied (also when a view is not readable yet); 1 the store refused the file, nothing changed, or a kept table could not be built; 2 configuration, driver, a
# report that is not found, or a statement that is not allowed.
[CmdletBinding()]
param(
    [string]$ConfigPath,
    [string]$Report,
    [string]$File,
    [switch]$List,
    [switch]$RefreshKept
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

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
            $logFile = Join-Path $script:LogDir ('mgg-' + [datetime]::UtcNow.ToString('yyyyMMdd', $inv) + '.log')
            [IO.File]::AppendAllText($logFile, $line + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
        } catch { }
    }
}

function Resolve-MggPath([string]$Value, [string]$Base, [string]$Default) {
    if (-not $Value) { return $Default }
    if ([IO.Path]::IsPathRooted($Value)) { return [IO.Path]::GetFullPath($Value) }
    [IO.Path]::GetFullPath((Join-Path $Base $Value))
}

function Open-ReportStore {
    # The store the config names: SQLite unless store.provider says otherwise (DESIGN.md section 4a). Needs Mgg.Store imported.
    try { $sc = Resolve-MggStoreConfig -Config $config -ConfigDir $configDir -RepoDir $repo; Use-MggStoreProvider -StoreConfig $sc; $a = Get-MggStoreOpenArgs $sc } catch { Stop-Config $_.Exception.Message }
    try { Open-MggStore @a } catch { Stop-Config $_.Exception.Message }
}
function Get-PreInstallTable {
    # The names of the tables and views the store holds BEFORE this install opens it for writing (opening it applies the engine schema, which makes the engine setup tables that an older
    # store lacks, silently). $null when that cannot be told (the store cannot be opened read-only): then nothing extra is logged. A store that does not exist yet holds none.
    try { $sc = Resolve-MggStoreConfig -Config $config -ConfigDir $configDir -RepoDir $repo; Use-MggStoreProvider -StoreConfig $sc; $a = Get-MggStoreOpenArgs $sc } catch { return $null }
    if ($a.ContainsKey('Path') -and $a['Path'] -and -not (Test-Path -LiteralPath $a['Path'])) { return @() }
    $s = $null
    try { $s = Open-MggStore @a -ReadOnly; return @(Get-MggTableList -Store $s | ForEach-Object { [string]$_.Name }) }
    catch { return $null }
    finally { if ($s) { try { Close-MggStore -Store $s } catch { } } }
}
function Test-Exists($Store, [string]$Name, [string]$Type) { Test-MggObject -Store $Store -Name $Name -Type $Type }

function Stop-Config([string]$Message) { $e = [Exception]::new($Message); $e.Data['MggExit'] = 2; throw $e }

function Split-MggSql([string]$Text) {
    # Statements of a SQL text: comments (-- to end of line, /* */) removed, split at ';' outside quotes.
    $out = [System.Collections.Generic.List[string]]::new()
    $sb = [Text.StringBuilder]::new()
    $n = $Text.Length; $i = 0; $quote = [char]0
    while ($i -lt $n) {
        $c = $Text[$i]
        if ($quote -ne [char]0) {
            $null = $sb.Append($c)
            if ($c -eq $quote) { if ($i + 1 -lt $n -and $Text[$i + 1] -eq $quote) { $null = $sb.Append($quote); $i++ } else { $quote = [char]0 } }
        }
        elseif ($c -eq "'" -or $c -eq '"') { $quote = $c; $null = $sb.Append($c) }
        elseif ($c -eq '-' -and $i + 1 -lt $n -and $Text[$i + 1] -eq '-') { while ($i -lt $n -and $Text[$i] -ne "`n") { $i++ }; $null = $sb.Append("`n") }
        elseif ($c -eq '/' -and $i + 1 -lt $n -and $Text[$i + 1] -eq '*') {
            $end = $Text.IndexOf('*/', $i + 2); if ($end -lt 0) { Stop-Config 'a /* comment is not closed' }
            $i = $end + 1; $null = $sb.Append(' ')
        }
        elseif ($c -eq ';') { $s = $sb.ToString().Trim(); if ($s) { $out.Add($s) }; $null = $sb.Clear() }
        else { $null = $sb.Append($c) }
        $i++
    }
    if ($quote -ne [char]0) { Stop-Config 'a quoted text is not closed' }
    $s = $sb.ToString().Trim(); if ($s) { $out.Add($s) }
    , $out.ToArray()
}

$exitCode = 0
$exitReason = ''      # EVERY non-zero exit says why on a log line (a caller that only reads the output must not be left guessing)
function Get-KeptFailureText($Res, [string[]]$Bad) {
    (@($Res | Where-Object { $_.Result -in $Bad } | ForEach-Object { $t = "$($_.Name)=$($_.Result)"; if ($_.Error) { $t += ' (' + (([string]$_.Error) -replace '\s+', ' ') + ')' }; $t }) -join '; ')
}
$store = $null
$autoHome = $false
$what = if ($Report) { $Report } elseif ($File) { $File } else { '' }
try {
    if (-not $ConfigPath) { $ConfigPath = Join-Path $repo 'config\mgg.json' }
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) { Stop-Config "config file not found: $ConfigPath" }
    $ConfigPath = (Resolve-Path -LiteralPath $ConfigPath).ProviderPath
    $configDir = Split-Path -Parent $ConfigPath
    try { $config = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json -AsHashtable -Depth 50 } catch { Stop-Config "config file is not valid JSON: $($_.Exception.Message)" }
    # database (the SQLite file) is checked by Resolve-MggStoreConfig when the store is opened; a store provider named in the config's store may need none
    if ($config -isnot [System.Collections.IDictionary]) { Stop-Config "config: 'database' is missing" }
    $paths = if ($config['paths'] -is [System.Collections.IDictionary]) { $config['paths'] } else { @{} }
    $dbPath     = Resolve-MggPath ([string]$config['database']) $configDir $null
    $driverDir  = Resolve-MggPath ([string]$paths['driver']) $configDir (Join-Path $repo 'lib\sqlite')
    $reportsDir = Resolve-MggPath ([string]$paths['reports']) $configDir (Join-Path $repo 'reports')
    $script:LogDir = Resolve-MggPath ([string]$paths['logs']) $configDir (Join-Path $repo 'logs')
    try { $null = New-Item -ItemType Directory -Force -Path $script:LogDir } catch { $script:LogDir = $null }

    if ($List) {
        $found = @(if (Test-Path -LiteralPath $reportsDir) { Get-ChildItem -LiteralPath $reportsDir -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'views.sql') -PathType Leaf } | Sort-Object Name })
        foreach ($d in $found) { Write-Host $d.Name }
        if ($found.Count -eq 0) { Write-Host "no reports under $reportsDir" }
        exit 0
    }
    if ([bool]$Report -eq [bool]$File) { Stop-Config 'give -Report <name> or -File <path> (one of them), or -List' }
    if ($Report) {
        if ($Report -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$') { Stop-Config "report name '$Report' is not a plain folder name" }
        $File = Join-Path (Join-Path $reportsDir $Report) 'views.sql'
    }
    if (-not (Test-Path -LiteralPath $File -PathType Leaf)) { Stop-Config "report file not found: $File" }
    $File = (Resolve-Path -LiteralPath $File).ProviderPath
    if ($RefreshKept -and -not $Report) { Stop-Config '-RefreshKept needs -Report <name>' }
    $reportName = if ($Report) { $Report } else { Split-Path -Leaf (Split-Path -Parent $File) }

    if ($RefreshKept) {
        Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Store.psm1') -DisableNameChecking -Global
        Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Materialize.psm1') -DisableNameChecking -Global
        $store = Open-ReportStore
        if (@(Get-MggKeptResult -Store $store -Report $reportName).Count -eq 0) { Stop-Config "no kept results are recorded for report '$reportName' (install it first; it needs a kept.txt)" }
        $logKept = { param($Level, $Data) Write-MggLog $Level 'kept' $Data }
        $res = @(Update-MggKeptResults -Store $store -Report $reportName -Force -Log $logKept)
        if (@($res | Where-Object { $_.Result -in 'failed', 'skipped' }).Count -gt 0) { $exitCode = 1; $exitReason = 'kept tables not built: ' + (Get-KeptFailureText $res @('failed', 'skipped')) }
        try { if (@(Get-MggFindingPack -Store $store -Pack $reportName).Count -gt 0) { $null = @(Update-MggFindings -Store $store -Pack $reportName -Log { param($Level, $Data) Write-MggLog $Level 'findings' $Data }) } }
        catch { Write-MggLog WARN findings ([ordered]@{ pack = $reportName; error = $_.Exception.Message }) }
        if ($exitCode -ne 0) { Write-MggLog ERROR report ([ordered]@{ report = $reportName; exit = $exitCode; error = $exitReason }) }
        exit $exitCode
    }

    # ---- read and check the file before the store is opened for writing
    $statements = Split-MggSql ([IO.File]::ReadAllText($File))
    if ($statements.Count -eq 0) { Stop-Config "no statements in $File" }
    Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Store.psm1') -DisableNameChecking -Global
    Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Materialize.psm1') -DisableNameChecking -Global
    Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Basis.psm1') -DisableNameChecking -Global
    Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Collector.psm1') -DisableNameChecking -Global
    $drops = [System.Collections.Generic.List[string]]::new(); $creates = [System.Collections.Generic.List[string]]::new()
    foreach ($s in $statements) {
        $head = ($s.Substring(0, [Math]::Min(80, $s.Length)) -replace '\s+', ' ')
        if ($s -match '^(?i)DROP\s+VIEW\s+IF\s+EXISTS\s+([A-Za-z_][A-Za-z0-9_]*)$') { $drops.Add($Matches[1]) }
        elseif ($s -match '^(?i)CREATE\s+VIEW\s+([A-Za-z_][A-Za-z0-9_]*)\s+AS\s') {
            if ($creates -contains $Matches[1]) { Stop-Config "view $($Matches[1]) is created twice" }
            $creates.Add($Matches[1])
        }
        else { Stop-Config "statement not allowed in a report file (only DROP VIEW IF EXISTS <name> and CREATE VIEW <name> AS ...): $head" }
    }
    # the home report (the engine's own pack) keeps two engine-named tables, Mgg_ViewBasis and Mgg_PackFreshnessKept (reports\home\kept.txt); no other report may take an Mgg_ name
    $engineOwn = if ($reportName -ceq 'home') { @('Mgg_ViewBasis', 'Mgg_ViewFeedState', 'Mgg_PackFreshnessKept', 'Mgg_RuleStateKept') } else { @() }
    foreach ($n in $creates) { if ($engineOwn -ccontains $n) { continue }; if ($n -match '(?i)_(Current|Dim|Wide)$' -or $n -match '(?i)^(sqlite|Mgg)_') { Stop-Config "view name $n is reserved for the engine" } }
    foreach ($n in $drops) { if ($creates -notcontains $n) { Stop-Config "view $n is dropped but not created again in the same file" } }

    # kept.txt: the views kept as tables. Every name must be a view this file creates.
    $kept = @()
    $keptFile = Join-Path (Split-Path -Parent $File) 'kept.txt'
    if (Test-Path -LiteralPath $keptFile -PathType Leaf) {
        try { $kept = @(Read-MggKeptFile -Path $keptFile) } catch { Stop-Config $_.Exception.Message }
        foreach ($k in $kept) {
            if ($creates -notcontains $k.Name) { Stop-Config "${keptFile}: view $($k.Name) is not created in $(Split-Path -Leaf $File)" }
            if (@($creates | Where-Object { $_ -ceq $k.Name }).Count -ne 1) { Stop-Config "${keptFile}: '$($k.Name)' does not match the case of the view name in $(Split-Path -Leaf $File)" }
        }
    }
    $keptNames = @($kept | ForEach-Object { $_.Name })
    if ($keptNames.Count -gt 0) {
        # the report's SELECT of a kept view is installed under <Name>__src; the name itself is the table
        $statements = @(foreach ($s in $statements) {
            $m = [regex]::Match($s, '^(?i)(DROP\s+VIEW\s+IF\s+EXISTS\s+|CREATE\s+VIEW\s+)([A-Za-z_][A-Za-z0-9_]*)(?=\s|$)')
            if ($m.Success -and $keptNames -ccontains $m.Groups[2].Value) { $m.Groups[1].Value + $m.Groups[2].Value + '__src' + $s.Substring($m.Length) } else { $s }
        })
    }
    $preTables = Get-PreInstallTable
    $store = Open-ReportStore
    $keptRows = @(Get-MggKeptResult -Store $store)
    foreach ($n in $creates) {
        if (Test-Exists $store $n 'table') {
            $own = @($keptRows | Where-Object { $_.Name -ieq $n })
            if ($own.Count -gt 0 -and $own[0].Report -cne $reportName) { Stop-Config "$n is kept by report '$($own[0].Report)' already; a view of report '$reportName' cannot take its name" }
            if ($own.Count -eq 0) { Stop-Config "$n is a table in the store; a report view cannot take its name" }
        }
    }
    foreach ($k in $kept) {
        $other = @($keptRows | Where-Object { $_.Name -ieq $k.Name -and $_.Report -cne $reportName })
        if ($other.Count -gt 0) { Stop-Config "$($k.Name) is kept by report '$($other[0].Report)' already" }
    }

    # setup tables the report reads (setup-tables.txt next to views.sql): "<Name>: <Column>, <Column>" per line, # starts a comment.
    # Each is made empty as Setup_<Name> when nothing of that name exists, so its views work before the customer file is there.
    $declared = [System.Collections.Generic.List[object]]::new()
    $declFile = Join-Path (Split-Path -Parent $File) 'setup-tables.txt'
    if (Test-Path -LiteralPath $declFile -PathType Leaf) {
        $ln = 0
        foreach ($line in ([IO.File]::ReadAllText($declFile) -split "\r?\n")) {
            $ln++; $t = ($line -replace '#.*$', '').Trim(); if (-not $t) { continue }
            if ($t -cnotmatch '^([A-Za-z][A-Za-z0-9_]{0,50})\s*:\s*(.+)$') { Stop-Config "${declFile}: line $ln is not '<Name>: <Column>, <Column>'" }
            $tn = $Matches[1]; $cols = @($Matches[2] -split ',' | ForEach-Object { $_.Trim() })
            if (@($cols | Where-Object { $_ -cnotmatch '^[A-Za-z_][A-Za-z0-9_ ]{0,60}$' }).Count -gt 0 -or ($cols | Select-Object -Unique).Count -ne $cols.Count) { Stop-Config "${declFile}: line $ln has a column name that is not usable or is repeated" }
            $declared.Add([pscustomobject]@{ Table = 'Setup_' + $tn; Columns = [string[]]$cols })
        }
    }

    # engine setup tables (reports\engine\setup-tables.txt, same format): the entity dimension's tables, made empty at EVERY install so Mgg_ObjectEntity and the
    # packs that feed it work on any store. A pack that reads them also lists them in its own setup-tables.txt, so that its kept tables go stale when they change.
    $engineDecl = [System.Collections.Generic.List[object]]::new()
    $engFile = Join-Path (Join-Path $reportsDir 'engine') 'setup-tables.txt'
    if (Test-Path -LiteralPath $engFile -PathType Leaf) {
        $ln = 0
        foreach ($line in ([IO.File]::ReadAllText($engFile) -split "\r?\n")) {
            $ln++; $t = ($line -replace '#.*$', '').Trim(); if (-not $t) { continue }
            if ($t -cnotmatch '^([A-Za-z][A-Za-z0-9_]{0,50})\s*:\s*(.+)$') { Stop-Config "${engFile}: line $ln is not '<Name>: <Column>, <Column>'" }
            $engineDecl.Add([pscustomobject]@{ Table = 'Setup_' + $Matches[1]; Columns = [string[]]@($Matches[2] -split ',' | ForEach-Object { $_.Trim() }) })
        }
    }

    # landing tables the report reads (landing-tables.txt): "<Table>: <Column>, <Column>" per line, # starts a comment. Each is made empty
    # when no feed has landed it yet (Initialize-MggLandingTable), so the views are readable before the feed has run; the first load replaces it.
    $landing = [System.Collections.Generic.List[object]]::new()
    $landFile = Join-Path (Split-Path -Parent $File) 'landing-tables.txt'
    if (Test-Path -LiteralPath $landFile -PathType Leaf) {
        $ln = 0
        foreach ($line in ([IO.File]::ReadAllText($landFile) -split "\r?\n")) {
            $ln++; $isEvidence = $line -match '#\s*evidence-only\b'; $t = ($line -replace '#.*$', '').Trim(); if (-not $t) { continue }
            if ($t -cnotmatch '^([A-Za-z][A-Za-z0-9_]{0,60})\s*:\s*(.+)$') { Stop-Config "${landFile}: line $ln is not '<Table>: <Column>, <Column>'" }
            $tn = $Matches[1]; $cols = @($Matches[2] -split ',' | ForEach-Object { $_.Trim() })
            if (@($cols | Where-Object { $_ -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,60}$' }).Count -gt 0 -or ($cols | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique).Count -ne $cols.Count) { Stop-Config "${landFile}: line $ln has a column name that is not usable or is repeated" }
            if (@($landing | Where-Object { $_.Table -ieq $tn }).Count -gt 0) { Stop-Config "${landFile}: line $ln - table $tn is declared twice" }
            $landing.Add([pscustomobject]@{ Table = $tn; Columns = [string[]]$cols; Evidence = [bool]$isEvidence })
        }
    }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    Use-MggTransaction -Store $store -Script {
        foreach ($d in $landing) {
            $before = @(Get-MggTableColumns -Store $store -Name $d.Table)
            $res = Initialize-MggLandingTable -Store $store -Table $d.Table -Columns $d.Columns
            if ($res -eq 'extended') { $after = @(Get-MggTableColumns -Store $store -Name $d.Table); Write-MggLog INFO report ([ordered]@{ report = $what; landingTable = $d.Table; result = 'columns added'; added = (@($after | Where-Object { $c = $_; $before -notcontains $c }) -join ',') }) }
            elseif ($res -ne 'exists') { Write-MggLog INFO report ([ordered]@{ report = $what; landingTable = $d.Table; result = "$res empty" }) }
        }
        foreach ($d in @($engineDecl) + @($declared)) {
            $beforeS = @(Get-MggTableColumns -Store $store -Name $d.Table)
            $resS = Initialize-MggSetupTable -Store $store -Table $d.Table -Columns $d.Columns
            # a table the store's own schema made when this install opened it (an older store lacked it) is logged like one made here: every table the install creates has its line
            if ($resS -eq 'exists' -and $null -ne $preTables -and ($preTables -inotcontains $d.Table)) { $resS = 'created' }
            if ($resS -eq 'created') { Write-MggLog INFO report ([ordered]@{ report = $what; setupTable = $d.Table; result = 'created empty' }) }
            elseif ($resS -eq 'extended') { $afterS = @(Get-MggTableColumns -Store $store -Name $d.Table); Write-MggLog INFO report ([ordered]@{ report = $what; setupTable = $d.Table; result = 'columns added'; added = (@($afterS | Where-Object { $c = $_; $beforeS -notcontains $c }) -join ',') }) }
        }
        foreach ($n in $creates) {
            $own = if ($keptNames -ccontains $n) { "${n}__src" } else { $n }
            if ($drops -notcontains $n -and (Test-Exists $store $own 'view')) { throw "view $n exists already; add DROP VIEW IF EXISTS $n; before it" }
        }
        # a name that was kept by this report and no longer is: its table goes before the view of that name is made
        foreach ($old in @($keptRows | Where-Object { $_.Report -ceq $reportName -and $keptNames -cnotcontains $_.Name })) {
            Remove-MggKept -Store $store -Name ([string]$old.Name)
            Write-MggLog INFO report ([ordered]@{ report = $what; keptTable = $old.Name; result = 'no longer kept, table dropped' })
        }
        # views that an OLDER install of this report made and this one no longer defines are dropped: only names the store recorded for this report (Meta 'Report:<name>'), never a name from anywhere else
        $recKey = "Report:$reportName"; $oldRec = $null
        try { $rj = Get-MggMeta -Store $store -Key $recKey; if ($rj) { $oldRec = ConvertFrom-MggJsonText ([string]$rj) -AsHashtable } } catch { $oldRec = $null }
        if ($oldRec) {
            foreach ($g in @($oldRec['views'])) {
                $g = [string]$g
                if ($g -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*$' -or $g -match '(?i)^(sqlite|Mgg)_' -or $creates -ccontains $g) { continue }
                foreach ($cand in $g, "${g}__src") {
                    if (Test-Exists $store $cand 'view') { Remove-MggView -Store $store -Name $cand; Write-MggLog INFO report ([ordered]@{ report = $what; view = $cand; result = 'no longer defined by this report, dropped' }) }
                }
            }
        }        Install-MggViewText -Store $store -Statements $statements      # the report's own SQL, run as written (a kept view as <Name>__src)
        # kept views: what each depends on is recorded (it starts as never built); a name with nothing under it becomes a view over <Name>__src
        Set-MggMeta -Store $store -Key "EvidenceTables:$reportName" -Value ((@($landing | Where-Object { $_.Evidence } | ForEach-Object { $_.Table.ToLowerInvariant() }) -join ','))
        $pos = 0
        foreach ($k in $kept) {
            $pos++
            if (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $File) 'depends-on-all.txt') -PathType Leaf) { Set-MggKeptDefinition -Store $store -Report $reportName -Name $k.Name -Position $pos -IndexText $k.IndexText -DependsOnAll }      # copies of the engine's contract views: they read every pack
            else { Set-MggKeptDefinition -Store $store -Report $reportName -Name $k.Name -Position $pos -Landing @($landing | ForEach-Object { $_.Table }) -SetupTable @($declared | ForEach-Object { $_.Table -replace '^Setup_', '' }) -IndexText $k.IndexText }
            $null = Initialize-MggKeptView -Store $store -Name $k.Name
        }
    }

    # Join-key indexes of the feeds that own the landing tables of this pack. The runner builds them at its start (Invoke-MggIndexSync), so a store an older version made has none until a runner
    # has started once, and the kept tables below (mailboxes, sites: minutes without them, seconds with them) would be built over unindexed tables. So they are made here, from the collector headers,
    # for a feed that is registered in the store (a feed that never ran has no data and gets nothing: it must stay "never attempted"). The same upsert and the same function the runner uses; idempotent.
    if ($landing.Count -gt 0) {
        try {
            $collectorsDirIx = Resolve-MggPath ([string]$paths['collectors']) $configDir (Join-Path $repo 'collectors')
            $feedOf = Get-MggCollectorTableFeed -Dir $collectorsDirIx
            $feedNames = @($landing | ForEach-Object { $feedOf[$_.Table.ToLowerInvariant()] } | Where-Object { $_ } | Sort-Object -Unique)
            foreach ($fn in $feedNames) {
                try {
                    if (@(Get-MggFeed -Store $store -Name $fn).Count -eq 0) { continue }
                    $cf = Join-Path $collectorsDirIx "$fn.ps1"
                    if (-not (Test-Path -LiteralPath $cf -PathType Leaf)) { continue }
                    $c = Read-MggCollectorFile -Path $cf
                    $ixList = @($c.Indexes)
                    if ($config['collectors'] -is [System.Collections.IDictionary] -and $config['collectors'][$c.Name] -is [System.Collections.IDictionary] -and $null -ne $config['collectors'][$c.Name]['indexes']) {
                        try { $extra = @(@($config['collectors'][$c.Name]['indexes']) | ForEach-Object { ConvertFrom-MggIndexText ([string]$_) } | ForEach-Object { $_ }); $null = ConvertTo-MggIndexText -Tables $c.Tables -Indexes ($ixList + $extra); $ixList = $ixList + $extra } catch { }
                    }
                    if ($ixList.Count -eq 0) { continue }
                    $reg = @{ Store = $store; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables; MaxAttempts = $c.MaxAttempts; Completeness = $c.Completeness; Indexes = $ixList }
                    if ($c.Keys) { $reg['KeysSql'] = $c.Keys }
                    if ($c.Identity) { $reg['Identity'] = $c.Identity }
                    if ($c.Description) { $reg['Description'] = $c.Description }
                    Register-MggFeed @reg
                    foreach ($r in @(Sync-MggIndexes -Store $store -Feed $fn)) { Write-MggLog INFO index ([ordered]@{ feed = $r.Feed; table = $r.Table; index = $r.Index; result = $r.Result; seconds = $r.Seconds }) }
                } catch { Write-MggLog WARN index ([ordered]@{ feed = $fn; action = 'sync'; error = $_.Exception.Message }) }
            }
        } catch { Write-MggLog WARN index ([ordered]@{ report = $what; action = 'sync'; error = $_.Exception.Message }) }
    }

    # Views of this pack's prefix that this version does not define. An older version that left no record (Meta 'Report:<name>') leaves its removed views behind, and a view that nothing
    # defines errors when read. They are NOT removed: nothing in the docs reserves the prefix of a pack, so a view with that prefix can be the operator's own (a report installed with -File,
    # a view made by hand); only a view the store recorded for this report is dropped (above). This line names them, once; DROP VIEW is the operator's call (docs\upgrade-and-uninstall.md).
    try {
        $prefixes = @($creates | ForEach-Object { if ($_ -match '^([A-Za-z][A-Za-z0-9]*)_') { $Matches[1] } } | Where-Object { $_ -cne 'Mgg' } | Sort-Object -Unique)
        if ($prefixes.Count -gt 0) {
            $owned = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            foreach ($n in $creates) { $null = $owned.Add($n) }
            foreach ($rm in @(Get-MggMetaList -Store $store -Prefix 'Report:')) {
                try { $rec = ConvertFrom-MggJsonText ([string]$rm.Value) -AsHashtable; foreach ($vn in @($rec['views'])) { if ($vn) { $null = $owned.Add([string]$vn) } } } catch { }
            }
            $left = [System.Collections.Generic.List[string]]::new()
            foreach ($o in @(Get-MggTableList -Store $store)) {
                $nm = [string]$o.Name
                if ($o.Type -ne 'view' -or $nm -match '__' -or $nm -match '(?i)_(Current|Dim|Wide)$' -or $owned.Contains($nm)) { continue }
                foreach ($px in $prefixes) { if ($nm.StartsWith($px + '_', [StringComparison]::Ordinal)) { $left.Add($nm); break } }
            }
            $left = @($left | Sort-Object)
            if ($left.Count -gt 0) { Write-MggLog WARN report ([ordered]@{ report = $what; result = 'views with the prefix of this pack that this version does not define (not removed; they may be left by an older version, or yours; a view nothing defines errors when read: drop it with DROP VIEW if it is not yours)'; views = ($left -join ',') }) }
        }
    } catch { Write-MggLog WARN report ([ordered]@{ report = $what; action = 'leftover-views'; error = $_.Exception.Message }) }
    # what this install made, recorded: the version it came from, the identity of views.sql and the view list (the next install drops what is no longer in it; Get-MggReportState tells when the code is newer)
    if ($Report) {
        $vers = [string](Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'lib\Mgg.Version.psd1')).Version
        Set-MggMeta -Store $store -Key "Report:$reportName" -Value ([ordered]@{ version = $vers; hash = (Get-MggReportHash -Path $File); views = @($creates); installedUtc = [datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) } | ConvertTo-Json -Compress)
    }
    # what a figure rests on (docs\reports.md): the feeds this pack reads (known without any load), the feeds each of its views rests on, and the feed words. Before the kept tables are built: the pack status reads them.
    if ($Report) {
        try {
            $collectorsDir = Resolve-MggPath ([string]$paths['collectors']) $configDir (Join-Path $repo 'collectors')
            $tableFeed = Get-MggCollectorTableFeed -Dir $collectorsDir
            $basisDecl = Read-MggBasisFile -Path (Join-Path (Split-Path -Parent $File) 'basis.txt')
            $nPf = Update-MggPackFeed -Store $store -Pack $reportName -Landing $landing -TableFeed $tableFeed -MainFeed $basisDecl.Main
            $vbRes = Update-MggViewBasis -Store $store -Pack $reportName -Views @($creates) -KeptNames $keptNames -EvidenceTables @($landing | Where-Object { $_.Evidence } | ForEach-Object { $_.Table }) -TableFeed $tableFeed -Basis $basisDecl
            $nRf = Update-MggRuleFeed -Store $store -Pack $reportName -Rows (Read-MggRuleFeedFile -Path (Join-Path (Split-Path -Parent $File) 'rule-feeds.txt'))
            $words = Read-MggFeedWordFile -Path (Join-Path (Join-Path $reportsDir 'engine') 'feed-words.txt')
            Update-MggFeedWord -Store $store -Words $words
            $homeRec = $null; try { $hj = Get-MggMeta -Store $store -Key 'Report:home'; if ($hj) { $homeRec = ConvertFrom-MggJsonText ([string]$hj) -AsHashtable } } catch { $homeRec = $null }
            $homeViews = if ($reportName -ceq 'home') { @($creates) } elseif ($homeRec) { @($homeRec['views']) } else { @() }
            if ($homeViews.Count -gt 0) { Update-MggHomeBasis -Store $store -Views @($homeViews | ForEach-Object { [string]$_ }) }
            Write-MggLog INFO report ([ordered]@{ report = $what; packFeeds = $nPf; ruleFeeds = $nRf; basisViews = $vbRes.Views; basisDerived = $vbRes.Derived; basisDeclared = $vbRes.Declared; basisAmbiguous = (@($vbRes.Ambiguous) -join ',') })
            if (@($vbRes.Ambiguous).Count -gt 0) { Write-MggLog WARN report ([ordered]@{ report = $what; result = 'views that rest on several feeds and have no main feed (declare them in basis.txt)'; views = (@($vbRes.Ambiguous) -join ',') }) }
        } catch { $exitCode = 1; $exitReason = 'the basis of the views was not recorded: ' + (([string]$_.Exception.Message) -replace '\s+', ' '); Write-MggLog ERROR report ([ordered]@{ report = $what; error = $exitReason }) }
    }    # the kept tables are built FIRST, outside the transaction (the long SELECT never holds the store's write lock; see Mgg.Store.psm1, kept results), before the contract views and the readability check:
    # while a kept name is still a placeholder view over <Name>__src, every view that reads it makes SQLite plan the whole nested definition again (measured: 256 s against 5 s with the tables in place).
    # A kept table whose definition cannot be read or whose build fails is NOT a failure of the install: Update-MggKeptResults never throws, it records the error on that table's row (the old rows stay,
    # the swap is all-or-nothing, later tables of the pack are 'skipped'), logs ERROR kept ... result=failed, and this script ends with exit 1 and the reason AFTER the contract views and the
    # readability check have run as before (that check still says WARN "not readable yet" for a view that cannot be read). Nothing is left half built, and nothing stale without a message.
    if ($keptNames.Count -gt 0) {
      try {
        $logKept = { param($Level, $Data) Write-MggLog $Level 'kept' $Data }
        $phase = [Diagnostics.Stopwatch]::StartNew()
        $res = @(Update-MggKeptResults -Store $store -Report $reportName -Force -Log $logKept)
        Write-MggLog INFO report ([ordered]@{ report = $what; keptSeconds = [Math]::Round($phase.Elapsed.TotalSeconds, 1) })
        if (@($res | Where-Object { $_.Result -ne 'built' }).Count -gt 0) { $exitCode = 1; $exitReason = 'kept tables not built: ' + (Get-KeptFailureText $res @('failed', 'skipped', 'waiting', 'current')) }
      } catch { $exitCode = 1; $exitReason = 'kept tables not built: ' + (([string]$_.Exception.Message) -replace '\s+', ' '); Write-MggLog ERROR kept ([ordered]@{ report = $reportName; result = 'failed'; error = $_.Exception.Message }) }
    }
    # the views of every pack that offers <Prefix>_Action or <Prefix>_Ownership are joined into Mgg_Action and Mgg_Ownership (docs\reports.md, "Joining the home page")
    $phase = [Diagnostics.Stopwatch]::StartNew()
    $contract = Update-MggContractViews -Store $store
    $contractSeconds = [Math]::Round($phase.Elapsed.TotalSeconds, 1); $phase.Restart()
    # the home page reads copies of the contract views (reports\home, depends-on-all.txt): they are rebuilt after every install, once the contract views name this pack
    if (@(Get-MggKeptResult -Store $store | Where-Object { $_.Landing -ceq '*' }).Count -gt 0) {
        try { $null = @(Update-MggKeptResults -Store $store -Report 'home' -Force -Log { param($Level, $Data) Write-MggLog $Level 'kept' $Data }) } catch { Write-MggLog WARN kept ([ordered]@{ report = 'home'; error = $_.Exception.Message }) }
    }
    foreach ($k in $contract.Keys) {
        Write-MggLog INFO contract ([ordered]@{ view = "Mgg_$k"; joined = (@($contract[$k].Included) -join ',') })
        foreach ($sk in @($contract[$k].Skipped)) { Write-MggLog WARN contract ([ordered]@{ view = "Mgg_$k"; skipped = $sk.View; reason = $sk.Reason }) }
    }
    # a view is checked by asking for no rows: a missing table or column shows here, not in the report tool
    $notReady = 0
    foreach ($n in $creates) {
        try { Assert-MggReadable -Store $store -Name $n }
        catch { $notReady++; Write-MggLog WARN report ([ordered]@{ report = $what; view = $n; result = 'not readable yet'; reason = $_.Exception.Message }) }
    }
    Write-MggLog INFO report ([ordered]@{ report = $what; file = $File; views = $creates.Count; notReadable = $notReady; seconds = [Math]::Round($sw.Elapsed.TotalSeconds, 1); contractSeconds = $contractSeconds; readableSeconds = [Math]::Round($phase.Elapsed.TotalSeconds, 1) })

    # the history of findings (docs\reports.md, The findings loop): the pack's findings are recorded once now, from the data and the kept tables as they are. A pack the loop does not follow is left alone.
    try { if (@(Get-MggFindingPack -Store $store -Pack $reportName).Count -gt 0) { $null = @(Update-MggFindings -Store $store -Pack $reportName -Log { param($Level, $Data) Write-MggLog $Level 'findings' $Data }) } }
    catch { Write-MggLog WARN findings ([ordered]@{ pack = $reportName; error = $_.Exception.Message }) }
    # The basis tables every tile asks (Mgg_ViewBasis, Mgg_ViewFeedState, Mgg_PackFreshnessKept, Mgg_RuleStateKept) are built by the home report (reports\home\kept.txt) and are part of the engine's contract with every pack:
    # a store that holds a pack holds them. A pack installed on a store that has no home report gets it installed after it (below, once this run has closed the store); with the home report in place the kept tables
    # were refreshed above (the contract-copy rebuild), so nothing more is needed.
    if ($Report -and $reportName -cne 'home') {
        $hm = $null; try { $hm = Get-MggMeta -Store $store -Key 'Report:home' } catch { }
        if (-not $hm) { $autoHome = $true }
    }
}
catch {
    $code = $_.Exception.Data['MggExit']
    $exitCode = if ($code) { [int]$code } else { 1 }
    Write-MggLog ERROR report ([ordered]@{ report = $what; exit = $exitCode; error = $_.Exception.Message })
}
finally {
    if ($store) { try { try { $null = Set-MggStoreAtRest -Store $store } catch { }; Close-MggStore -Store $store } catch { Write-MggLog WARN report ([ordered]@{ report = $what; closing = 'the store could not be closed cleanly'; error = $_.Exception.Message }) } }
}
if ($exitCode -ne 0 -and $exitReason) { Write-MggLog ERROR report ([ordered]@{ report = $what; exit = $exitCode; error = $exitReason }) }
if ($autoHome) {
    # one line says it; the home report is installed by this same script in a run of its own (the store is closed here), its own lines go to the log file and are printed only when it fails
    if (Test-Path -LiteralPath (Join-Path (Join-Path $reportsDir 'home') 'views.sql') -PathType Leaf) {
        Write-MggLog INFO report ([ordered]@{ report = $what; result = 'the home report is installed too: it holds the basis tables (Mgg_ViewBasis, Mgg_ViewFeedState, Mgg_PackFreshnessKept, Mgg_RuleStateKept) that every tile and every pack status ask' })
        $homeOut = & ([Environment]::ProcessPath) -NoProfile -File $PSCommandPath -ConfigPath $ConfigPath -Report home 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { Write-Host $homeOut.TrimEnd(); Write-MggLog ERROR report ([ordered]@{ report = $what; exit = 1; error = 'the home report, installed after this pack for its basis tables, did not install cleanly' }); if ($exitCode -eq 0) { $exitCode = 1 } }
    }
    else { Write-MggLog WARN report ([ordered]@{ report = $what; result = 'there is no home report under the reports folder, so the basis tables (Mgg_ViewBasis, ...) that tiles ask are not made'; reports = $reportsDir }) }
}
exit $exitCode
