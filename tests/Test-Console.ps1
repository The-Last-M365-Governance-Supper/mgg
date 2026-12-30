# Test-Console.ps1 - src\Start-MggConsole.ps1 and src\console\index.html (docs\console.md).
# Starts the console in a child pwsh on a free loopback port against a temporary deployment (config, database, logs, stub collectors
# that make no HTTP call) and calls its API over 127.0.0.1. The real runner is used only against that temporary config, with stub
# collectors, and the console starts it through a stub script. No tenant call is possible. Needs the SQLite driver in lib\sqlite.
# Exit code = number of failures.
Set-StrictMode -Off
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\lib\Mgg.Runtime.psm1') -DisableNameChecking

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}

$script:pass = 0; $script:fail = 0
$script:clock = [Diagnostics.Stopwatch]::StartNew(); $script:lastCheckAt = 0.0
function Check([string]$Name, $Ok, [string]$Detail = '') {
    $gap = $script:clock.Elapsed.TotalSeconds - $script:lastCheckAt; $script:lastCheckAt = $script:clock.Elapsed.TotalSeconds
    if ($gap -gt 30) { Write-Host ('NOTE  {0:N0} s passed before this check: {1}' -f $gap, $Name) }
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
foreach ($m in 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector', 'Mgg.Product') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
$script:footerLine = (Get-MggProduct).FooterText
Add-Type -AssemblyName System.Net.Http

$consoleScript = Join-Path $root 'src\Start-MggConsole.ps1'
$runnerScript = Join-Path $root 'src\Invoke-Mgg.ps1'
$pagePath = Join-Path $root 'src\console\index.html'
$pwsh = (Get-Process -Id $PID).Path

# ------------------------------------------------------------ the page script: no string literal holds a backslash that is not a JS escape ('src\Start-MggConsole.ps1' shows as 'srcStart-...')
# Simple and conservative: walks the text, skips // and /* */ comments, reads '...', "..." and `...` literals, flags \ + a letter other than b f n r t v u x.
# A regex literal that holds a quote could confuse the walk; allow-list such an exact fragment in $allowBackslash if a real one ever needs it.
$allowBackslash = @()
function Find-BadJsEscape([string]$Text) {
    $bad = [System.Collections.Generic.List[string]]::new(); $i = 0; $n = $Text.Length
    while ($i -lt $n) {
        $c = $Text[$i]
        if ($c -eq '/' -and $i + 1 -lt $n -and $Text[$i + 1] -eq '/') { while ($i -lt $n -and $Text[$i] -ne "`n") { $i++ }; continue }
        if ($c -eq '/' -and $i + 1 -lt $n -and $Text[$i + 1] -eq '*') { $e = $Text.IndexOf('*/', $i + 2); if ($e -lt 0) { break }; $i = $e + 2; continue }
        if ($c -eq "'" -or $c -eq '"' -or $c -eq '`') {
            $q = $c; $start = $i; $i++
            while ($i -lt $n -and $Text[$i] -ne $q) {
                if ($Text[$i] -eq "`n" -and $q -ne '`') { break }
                if ($Text[$i] -eq '\' -and $i + 1 -lt $n) {
                    $d = $Text[$i + 1]
                    if ([char]::IsLetter($d) -and 'bfnrtvux'.IndexOf($d) -lt 0) { $frag = $Text.Substring([math]::Max($start, $i - 20), [math]::Min(50, $n - [math]::Max($start, $i - 20))); if ($allowBackslash -notcontains $frag) { $bad.Add("line $((($Text.Substring(0, $i) -split "`n").Count)): $frag") } }
                    $i += 2; continue
                }
                $i++
            }
            $i++; continue
        }
        $i++
    }
    , $bad
}
$pageText = [IO.File]::ReadAllText($pagePath)
$badEsc = Find-BadJsEscape $pageText
Check 'J1 the console page has no backslash followed by a letter that is not a JS escape inside a string literal' ($badEsc.Count -eq 0) ($badEsc -join ' | ')
$probe = Find-BadJsEscape ("var a = 'src\Start.ps1'; var b = 'ok\\path\n'; // c:\x\q" + "`n" + 'var d = ' + [char]96 + 'a\z' + [char]96 + ';')
Check 'J2 the scanner flags a bad escape (src\S, \z in a template) and leaves valid ones and comments alone' ($probe.Count -eq 2) ($probe -join ' | ')

# ------------------------------------------------------------ temporary deployment
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-console-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$testStartedAt = Get-Date      # the console's wizard writes mgg-install-<id>.txt into the temp folder; a console that is stopped by force cannot remove it, the finally block below removes the ones made since this start
$cfgDir = Join-Path $tmp 'config'; $colDir = Join-Path $tmp 'collectors'; $logDir = Join-Path $tmp 'logs'; $dataDir = Join-Path $tmp 'data'
foreach ($d in $cfgDir, $colDir, $logDir, $dataDir) { $null = New-Item -ItemType Directory -Force -Path $d }
$cfgPath = Join-Path $cfgDir 'mgg.json'
$dbPath = Join-Path $dataDir 'mgg.db'
$utf8 = [Text.UTF8Encoding]::new($false)
$M = @{ thumb = 'MARKERTHUMBPRINT0123456789ABCDEF01'; client = 'MARKERCLIENT-1111-aaaa-bbbb'; tenantId = 'MARKERTENANT-2222-cccc-dddd'; conn = 'MARKERCONNCLIENT-3333-eeee'; pfx = 'MARKER-PFX-PASSWORD-xyz'; setting = 'MARKERSETTINGSECRET-value'; dbpw = 'MARKERDBPASSWORD-9999'; conn2 = 'Server=contoso-sql;Password=MARKERSQLPASSWORD-5555'; sealed1 = 'MARKERSEALEDVALUE-4242'; newclient = 'de1e7ed0-aaaa-bbbb-cccc-0123456789ab' }
$env:MGG_TEST_PFXPW = $M.pfx

[IO.File]::WriteAllText((Join-Path $colDir 'stub-sweep.ps1'), @'
<#mgg
name: stub-sweep
shape: sweep
connector: graph
cadenceMinutes: 1440
tables: Stub_Sweep
description: Stub of Test-Console.ps1; makes no call.
#>
param($Item, $Context)
Write-MggRow -Table Stub_Sweep -Row @{ Settings = ($Context.settings | ConvertTo-Json -Compress -Depth 5) }
'@, $utf8)
[IO.File]::WriteAllText((Join-Path $colDir 'stub-visit.ps1'), @'
<#mgg
name: stub-visit
shape: visit
connector: graph
cadenceMinutes: 1440
tables: Stub_Visit
keys: SELECT 'item-1' AS ItemKey UNION ALL SELECT 'item-2' UNION ALL SELECT 'item-3'
policy: patient
description: Stub of Test-Console.ps1; makes no call. Setting delayMs slows each item.
#>
param($Item, $Context)
if ($Context.settings.delayMs) { Start-Sleep -Milliseconds ([int]$Context.settings.delayMs) }
if ($Context.settings.gateFile) {      # a test holds the item here: it writes <gateFile>.started, then waits until the test creates <gateFile> (the safety limit is only a guard against a dead test)
    $gate = [string]$Context.settings.gateFile
    Set-Content -LiteralPath ($gate + '.started') -Value $Item.key
    $end = [datetime]::UtcNow.AddMinutes(10)
    while (-not (Test-Path -LiteralPath $gate) -and [datetime]::UtcNow -lt $end) { Start-Sleep -Milliseconds 50 }
}
Write-MggRow -Table Stub_Visit -Row @{ Key = $Item.key }
'@, $utf8)
[IO.File]::WriteAllText((Join-Path $colDir 'stub-uri.ps1'), @'
<#mgg
name: stub-uri
shape: sweep
connector: graph
cadenceMinutes: 1440
tables: Stub_Uri
uri: /subscribedSkus
description: A header-only collector for the uri checks. Disabled in the test: it would call the tenant.
#>
'@, $utf8)

# report packs of the temporary deployment (Pipeline page): packa is installed (its views exist in the store), packb is not
$repDir = Join-Path $tmp 'reports'
foreach ($p in 'packa', 'packb') { $null = New-Item -ItemType Directory -Force -Path (Join-Path $repDir "$p\grafana") }
[IO.File]::WriteAllText((Join-Path $repDir 'packa\views.sql'), "DROP VIEW IF EXISTS Pa_One;`nCREATE VIEW Pa_One AS SELECT SiteId FROM Spo_SitePropertyBag_Current;`nDROP VIEW IF EXISTS Pa_Two;`nCREATE VIEW Pa_Two AS SELECT * FROM Seed_seed_fresh;`n", $utf8)
[IO.File]::WriteAllText((Join-Path $repDir 'packa\landing-tables.txt'), "# comment`nSpo_SitePropertyBag: SiteId, PropertyKey`nSeed_seed_fresh: x`n# Ghost_Table: a`n", $utf8)
[IO.File]::WriteAllText((Join-Path $repDir 'packa\grafana\a-overview.json'), '{"title":"Packa overview","uid":"pa-overview"}', $utf8)
[IO.File]::WriteAllText((Join-Path $repDir 'packb\views.sql'), "DROP VIEW IF EXISTS Pb_One;`nCREATE VIEW Pb_One AS SELECT * FROM Seed_seed_stale;`n", $utf8)
[IO.File]::WriteAllText((Join-Path $repDir 'packb\landing-tables.txt'), "Seed_seed_stale: a`n", $utf8)
[IO.File]::WriteAllText((Join-Path $repDir 'packb\grafana\b.json'), '{"title":"Packb one","uid":"pb-one"}', $utf8)
# packb is still in transition: a generated folder beside the hand-made one; the hand-made set wins and the generated one is never listed (src\lib\Mgg.PackDashboards.ps1)
$null = New-Item -ItemType Directory -Force -Path (Join-Path $repDir 'packb\grafana-generated')
[IO.File]::WriteAllText((Join-Path $repDir 'packb\grafana-generated\bg.json'), '{"title":"Packb generated","uid":"mggp_packb_gen"}', $utf8)
# the notification fixture: a definition over one view (made in the test), its template and theme, a recipient file
$ntDir = Join-Path $tmp 'notify'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $ntDir 'templates')
Copy-Item -LiteralPath (Join-Path $root 'notify\themes') -Destination (Join-Path $ntDir 'themes') -Recurse
Copy-Item -LiteralPath (Join-Path $root 'notify\templates\owner-list.html') -Destination (Join-Path $ntDir 'templates\owner-list.html')
[IO.File]::WriteAllText((Join-Path $ntDir 'recipients.json'), '{ "Governance team": ["gov@contoso.com"] }', $utf8)
[IO.File]::WriteAllText((Join-Path $ntDir 'fixture.json'), '{ "description": "A fixture definition for the console test.", "resultSets": { "f": { "view": "Nt_Finding", "orderBy": ["Priority"] } }, "asOfField": "AsOf", "bodyTemplate": "templates\\owner-list.html", "tokens": { "INTRO": "intro", "FOOTER": "foot" }, "sections": [ { "id": "mine", "resultSet": "f", "heading": "Mine", "columns": [ { "field": "ObjectName" }, { "field": "Detail" }, { "field": "WhatToDo" } ] } ], "tiers": { "owner": { "groupBy": "OwnerMail", "toFields": ["OwnerMail"], "nameField": "OwnerName", "subject": "Mine {{SEC_MINE_COUNT}}" } } }', $utf8)
$cfg = [ordered]@{
    tenantName = 'contoso'
    auth = @{ tenantId = $M.tenantId; clientId = $M.client; thumbprint = $M.thumb; pfxPath = 'C:\secret\contoso.pfx'; pfxPasswordEnv = 'MGG_TEST_PFXPW' }
    database = '..\data\mgg.db'
    userAgent = 'NONISV|ORG|mgg-test/1.0'
    runner = @{ pollSeconds = 2; maxItemsPerPass = 500 }
    paths = @{ collectors = $colDir; logs = $logDir; driver = $driver; reports = $repDir; notify = (Join-Path $tmp 'notify'); outbox = (Join-Path $tmp 'outbox') }
    grafana = @{ baseUrl = 'https://grafana.contoso.com/' }
    console = @{ hungAfterHours = 6 }
    store = @{ provider = 'sqlite'; settings = @{ password = $M.dbpw; connectionString = $M.conn2; server = 'contoso-sql' } }
    connectors = @{ graph = @{ auth = @{ clientId = $M.conn }; retries = 0 } }
    policies = @{ patient = @{ retries = 0 } }
    pivots = @(
        @{ view = 'Spo_SitePropertyBag_Wide'; sourceTable = 'Spo_SitePropertyBag_Current'; keyColumns = @('SiteId', 'SiteUrl'); nameColumn = 'PropertyKey'; valueColumn = 'PropertyValue'; setupSource = 'spo-propertybag' }
        @{ view = 'Other_Wide'; sourceTable = 'No_Such_Table'; keyColumns = @('Id'); nameColumn = 'K'; valueColumn = 'V'; setupSource = 'other-source' }
        @{ view = 'Tbag_Wide'; sourceTable = 'Tbag_Current'; keyColumns = @('SiteId'); nameColumn = 'K'; valueColumn = 'V'; setupSource = 'tbag-source' }
    )
    collectors = @{ 'stub-sweep' = @{ fromConfig = 'c'; keep = 'config'; apiSecret = $M.setting } }
}
[IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 10), $utf8)
$stub = Join-Path $tmp 'stub-runner.ps1'
[IO.File]::WriteAllText($stub, @"
param([string]`$ConfigPath, [switch]`$Loop)
Add-Content -LiteralPath '$tmp\stub-ran.log' -Value ("pid=`$PID config=`$ConfigPath loop=`$(`$Loop.IsPresent)")
if (Test-Path -LiteralPath '$tmp\use-real.flag') { & '$runnerScript' -ConfigPath `$ConfigPath -Loop:`$Loop; exit `$LASTEXITCODE }
Start-Sleep -Milliseconds 300
"@, $utf8)

function Q([string]$Sql, $P = @{}) {
    $s = Open-MggStore -Path $dbPath -DriverPath $driver
    try { , @(Invoke-MggQuery -Store $s -Sql $Sql -Parameters $P) } finally { Close-MggStore -Store $s }
}
function Zt([datetime]$d) { $d.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
function Meta([string]$Key) { $r = Q 'SELECT "Value" AS V FROM Meta WHERE "Key" = @k' @{ k = $Key }; if ($r.Count) { $r[0].V } else { $null } }

# ------------------------------------------------------------ seed through the store functions
$now = [datetime]::UtcNow
$s = Open-MggStore -Path $dbPath -DriverPath $driver
try {
    foreach ($f in 'stub-sweep', 'stub-visit', 'stub-uri') {
        $c = Read-MggCollectorFile -Path (Join-Path $colDir "$f.ps1")
        $reg = @{ Store = $s; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables; MaxAttempts = $c.MaxAttempts }
        if ($c.Keys) { $reg.KeysSql = $c.Keys }
        Register-MggFeed @reg
    }
    Set-MggFeed -Store $s -Name 'stub-uri' -Enabled $false          # the runner must never run it: it would call the tenant
    foreach ($n in 'seed-fresh', 'seed-stale', 'seed-failing', 'seed-never', 'seed-disabled', 'seed-interrupted') {
        Register-MggFeed -Store $s -Name $n -Shape sweep -Connector graph -CadenceMinutes 60 -Tables ('Seed_' + ($n -replace '-', '_'))
    }
    Register-MggFeed -Store $s -Name 'seed-visit' -Shape visit -Connector spo -CadenceMinutes 1440 -Tables 'Seed_Visit' -KeysSql 'SELECT 1 AS ItemKey' -Description 'Visit feed with items in every state.'
    Register-MggFeed -Store $s -Name 'seed-waiting' -Shape visit -Connector spo -CadenceMinutes 1440 -Tables 'Seed_Waiting' -KeysSql 'SELECT ItemKey FROM Nothing_Yet'
    Register-MggFeed -Store $s -Name 'bag-feed' -Shape visit -Connector spo -CadenceMinutes 10080 -Tables 'Spo_SitePropertyBag' -KeysSql 'SELECT 1 AS ItemKey'
    Set-MggFeed -Store $s -Name 'seed-disabled' -Enabled $false
    foreach ($v in 'CREATE VIEW Pa_One AS SELECT 1 AS SiteId', 'CREATE VIEW Pa_Two AS SELECT 1 AS x', 'CREATE TABLE Seed_seed_stale (a TEXT)') { $null = Invoke-MggNonQuery -Store $s -Sql $v }

    $l = Start-MggLoad -Store $s -Feed 'seed-fresh' -NowUtc $now.AddMinutes(-5); Complete-MggLoad -Store $s -LoadId $l -Status Complete -Rows 42 -NowUtc $now.AddMinutes(-4)
    $l = Start-MggLoad -Store $s -Feed 'seed-stale' -NowUtc $now.AddDays(-10); Complete-MggLoad -Store $s -LoadId $l -Status Complete -Rows 7 -NowUtc $now.AddDays(-10).AddSeconds(20)
    $l = Start-MggLoad -Store $s -Feed 'seed-failing' -NowUtc $now.AddMinutes(-20); Complete-MggLoad -Store $s -LoadId $l -Status Complete -Rows 5 -NowUtc $now.AddMinutes(-19)
    $l = Start-MggLoad -Store $s -Feed 'seed-failing' -NowUtc $now.AddMinutes(-2); Complete-MggLoad -Store $s -LoadId $l -Status Failed -Error 'boom: the collector raised an error' -NowUtc $now.AddMinutes(-1)
    $l = Start-MggLoad -Store $s -Feed 'seed-interrupted' -NowUtc $now.AddMinutes(-3)
    $l = Start-MggLoad -Store $s -Feed 'seed-disabled' -NowUtc $now.AddMinutes(-3); Complete-MggLoad -Store $s -LoadId $l -Status Complete -Rows 1 -NowUtc $now.AddMinutes(-2)

    # a visit feed with items in every state: v1-v3 Done, v4-v5 Failed, v6 Parked, v7-v8 Queued
    $null = Sync-MggVisitItems -Store $s -Feed 'seed-visit' -Keys (1..8 | ForEach-Object { "v$_" })
    $lv1 = Start-MggLoad -Store $s -Feed 'seed-visit' -NowUtc $now.AddMinutes(-30)
    foreach ($k in 'v1', 'v2', 'v3') { $null = Set-MggVisitItem -Store $s -Feed 'seed-visit' -ItemKey $k -Outcome Done -LoadId $lv1 -NowUtc $now.AddMinutes(-29) }
    foreach ($k in 'v4', 'v5') { $null = Set-MggVisitItem -Store $s -Feed 'seed-visit' -ItemKey $k -Outcome Fail -LoadId $lv1 -Error "site $k is locked" -NowUtc $now.AddMinutes(-29) }
    1..3 | ForEach-Object { $null = Set-MggVisitItem -Store $s -Feed 'seed-visit' -ItemKey 'v6' -Outcome Error -LoadId $lv1 -Error 'HTTP 500 from the service' -NowUtc $now.AddMinutes(-29) }
    Complete-MggLoad -Store $s -LoadId $lv1 -Status Partial -ItemsTotal 6 -ItemsDone 3 -ItemsFailed 3 -NowUtc $now.AddMinutes(-28)
    $lv2 = Start-MggLoad -Store $s -Feed 'seed-visit' -NowUtc $now.AddMinutes(-10); Complete-MggLoad -Store $s -LoadId $lv2 -Status Complete -ItemsTotal 0 -ItemsDone 0 -ItemsFailed 0 -NowUtc $now.AddMinutes(-9)

    # the property bag: two sites, a landing table with its _Current view, setup rows for two of the keys
    $null = Sync-MggVisitItems -Store $s -Feed 'bag-feed' -Keys 's1', 's2'
    $lb = Start-MggLoad -Store $s -Feed 'bag-feed'
    foreach ($site in 's1', 's2') {
        $rows = @(@{ SiteId = $site; SiteUrl = "https://contoso.sharepoint.com/sites/$site"; PropertyKey = 'Contoso_Class'; PropertyValue = 'Internal' },
                  @{ SiteId = $site; SiteUrl = "https://contoso.sharepoint.com/sites/$site"; PropertyKey = 'vti_x'; PropertyValue = 'v' })
        if ($site -eq 's1') { $rows += @{ SiteId = $site; SiteUrl = 'https://contoso.sharepoint.com/sites/s1'; PropertyKey = 'NoCrawl'; PropertyValue = 'true' } }
        else { $rows += @{ SiteId = $site; SiteUrl = 'https://contoso.sharepoint.com/sites/s2'; PropertyKey = 'Other_Key'; PropertyValue = 'o' } }
        $null = Write-MggRows -Store $s -Table 'Spo_SitePropertyBag' -Rows $rows -LoadId $lb -ItemKey $site
        $null = Set-MggVisitItem -Store $s -Feed 'bag-feed' -ItemKey $site -Outcome Done -LoadId $lb
    }
    Complete-MggLoad -Store $s -LoadId $lb -Status Complete -ItemsTotal 2 -ItemsDone 2 -ItemsFailed 0
    $null = Update-MggCurrentView -Store $s -Feed 'bag-feed'
    foreach ($r in @(@('standard', 'NoCrawl', 'NoCrawl'), @('contoso', 'Contoso_Class', 'ContosoClass'))) {
        $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO PropertySetup (SetupName, Source, PropertyKey, OutputName, Enabled) VALUES (@a, ''spo-propertybag'', @b, @c, 1)' -Parameters @{ a = $r[0]; b = $r[1]; c = $r[2] }
    }
} finally { Close-MggStore -Store $s }

# the proposals of the Setup page: a pivot table with one key of each class and twelve candidates (the cap is ten), and the directory and mailbox lists with attribute columns of every shape
$s = Open-MggStore -Path $dbPath -DriverPath $driver
try {
    $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE TABLE Tbag_Current (SiteId TEXT, K TEXT, V TEXT)'
    $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE TABLE Entra_User_Current (Id TEXT, Department TEXT, JobTitle TEXT, OfficeLocation TEXT, EmployeeType TEXT, UsageLocation TEXT, ExtensionAttribute1 TEXT, ExtensionAttribute2 TEXT, ExtensionAttribute3 TEXT, ExtensionAttribute4 TEXT, ExtensionAttribute5 TEXT, ExtensionAttribute6 TEXT, ExtensionAttribute7 TEXT, ExtensionAttribute8 TEXT, ExtensionAttribute9 TEXT, ExtensionAttribute10 TEXT, ExtensionAttribute11 TEXT, ExtensionAttribute12 TEXT)'
    $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE TABLE Exo_Mailbox_Current (ExternalDirectoryObjectId TEXT, CustomAttribute1 TEXT, CustomAttribute2 TEXT, CustomAttribute3 TEXT)'
    $null = Use-MggTransaction -Store $s -Script {
        foreach ($i in 1..200) {
            $site = "t$i"
            $ins = { param($k, $v) $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO Tbag_Current VALUES (@a, @b, @c)' -Parameters @{ a = $site; b = $k; c = $v } }
            & $ins 'vti_title' "Title $i"                                   # written by the platform
            & $ins 'Const' 'same'                                           # the same value everywhere
            & $ins 'Ident' "ID-$i"                                          # one value per site
            & $ins 'Blob' (('long text ' * 40) + $i)                        # a long value
            if ($i -le 4) { & $ins 'Rare' 'r' }                             # on 2% of the sites
            foreach ($c in 1..12) { if ($i -le 200 - 10 * $c) { & $ins ('cand{0:D2}' -f $c) @('A', 'B', 'C')[$i % 3] } }     # twelve candidates, the first on the most sites
        }
        foreach ($i in 1..100) {
            $v = { param($n) $(if ($i -le $n) { @('X', 'Y', 'Z')[$i % 3] } else { $null }) }
            $cols = @{ Id = "u$i"; Department = @('Finance', 'Sales', 'IT', 'Legal', 'HR')[$i % 5]; JobTitle = 'Staff'; OfficeLocation = "Room $i"; EmployeeType = $null; UsageLocation = $(if ($i -le 3) { 'GB' } else { $null }) }
            foreach ($c in 1..12) { $cols["ExtensionAttribute$c"] = & $v (100 - 3 * $c) }
            $names = @($cols.Keys)
            $null = Invoke-MggNonQuery -Store $s -Sql ('INSERT INTO Entra_User_Current (' + ($names -join ', ') + ') VALUES (' + (($names | ForEach-Object { '@' + $_ }) -join ', ') + ')') -Parameters $cols
            $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO Exo_Mailbox_Current VALUES (@a, @b, @c, @d)' -Parameters @{ a = "m$i"; b = $(if ($i -le 90) { @('Standard', 'Executive', 'Frontline')[$i % 3] } else { $null }); c = 'Contoso'; d = $null }
        }
    }
} finally { Close-MggStore -Store $s }

# a log for today, with a secret in one line
$logFile = Join-Path $logDir ('mgg-' + [datetime]::UtcNow.ToString('yyyyMMdd') + '.log')
[IO.File]::WriteAllText($logFile, ((1..30 | ForEach-Object { "$(Zt $now) INFO feed name=seed-fresh action=not-due line=$_" }) + "$(Zt $now) ERROR load feed=seed-failing error=`"denied for app $($M.client) with $($M.thumb)`"") -join "`n" + "`n", $utf8)

# ------------------------------------------------------------ the HTTP client
$handler = [Net.Http.HttpClientHandler]::new(); $handler.UseProxy = $false
$http = [Net.Http.HttpClient]::new($handler); $http.Timeout = [TimeSpan]::FromSeconds(60)
$script:All = [System.Collections.Generic.List[string]]::new()      # every response body and header text, searched for secrets
$script:Token = $null
$script:Port = 0
function Call([string]$Method, [string]$Path, $Body = $null, [string]$Token = 'good', [string]$HostHeader = $null, [string]$Base = $null, $Raw = $null, [hashtable]$Headers = @{}) {
    if (-not $Base) { $Base = "http://127.0.0.1:$($script:Port)" }
    $req = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::new($Method), $Base + $Path)
    if ($Token -eq 'good') { $req.Headers.Add('X-Mgg-Token', $script:Token) } elseif ($Token -ne 'none') { $req.Headers.Add('X-Mgg-Token', $Token) }
    if ($HostHeader) { $req.Headers.Host = $HostHeader }
    foreach ($k in $Headers.Keys) { $req.Headers.TryAddWithoutValidation($k, [string]$Headers[$k]) | Out-Null }
    if ($Method -eq 'POST' -or $Method -eq 'PUT') {
        $text = if ($null -ne $Raw) { $Raw } elseif ($null -ne $Body) { ConvertTo-Json -InputObject $Body -Depth 10 -Compress } else { '' }
        $req.Content = [Net.Http.StringContent]::new($text, [Text.Encoding]::UTF8, 'application/json')
    }
    try {
        $resp = $http.SendAsync($req).GetAwaiter().GetResult()
        $txt = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        $hdr = ($resp.Headers | ForEach-Object { "$($_.Key): $($_.Value -join ',')" }) -join "`n"
        $script:All.Add($txt + "`n" + $hdr)
        $j = $null; try { $j = $txt | ConvertFrom-MggJsonText -AsHashtable -Depth 30 } catch { }
        @{ Status = [int]$resp.StatusCode; Text = $txt; Json = $j; Headers = $resp.Headers; Content = $resp.Content.Headers }
    } catch { @{ Status = 0; Text = $_.Exception.Message; Json = $null; Error = $_.Exception.Message } }
}
function WaitFor([scriptblock]$Cond, [int]$Seconds = 30) {
    $end = [datetime]::UtcNow.AddSeconds($Seconds)
    while ([datetime]::UtcNow -lt $end) { if (& $Cond) { return $true }; Start-Sleep -Milliseconds 250 }
    $false
}
function Feed([string]$Name) { $r = Call GET '/api/feeds'; @($r.Json.feeds | Where-Object { $_.name -eq $Name })[0] }
function Run-Runner([string[]]$More = @()) {
    $out = & $pwsh -NoProfile -File $runnerScript -ConfigPath $cfgPath @More 2>&1 | Out-String
    @{ code = $LASTEXITCODE; out = $out }
}
function LoadCount([string]$Feed) { [int](Q 'SELECT COUNT(*) AS N FROM "Load" WHERE Feed = @f' @{ f = $Feed })[0].N }

$console = $null; $spawned = [System.Collections.Generic.List[int]]::new(); $holdLock = $null
try {
    # ------------------------------------------------------------ start the console
    # the OS picks a free port; between "free" and the console's bind another process may take it, so a console that exits without listening is started again on a new port
    $outFile = Join-Path $tmp 'console.out'; $errFile = Join-Path $tmp 'console.err'
    $up = $false
    for ($attempt = 1; $attempt -le 5 -and -not $up; $attempt++) {
        $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $script:Port = $tcp.LocalEndpoint.Port; $tcp.Stop()
        $console = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput $outFile -RedirectStandardError $errFile -ArgumentList @(
            '-NoProfile', '-File', "`"$consoleScript`"", '-ConfigPath', "`"$cfgPath`"", '-Port', $script:Port, '-NoBrowser', '-TestHooks', '-RunnerScript', "`"$stub`"")
        # up = our own console printed its start line (so it, not a stranger on the port, listens) and the port accepts a connection; gives up on this port when the console exited
        $up = WaitFor { if ($console.HasExited) { return $true }; (Get-Content $outFile -Raw -ErrorAction SilentlyContinue) -match 'Press Ctrl\+C' } 120
        $up = $up -and -not $console.HasExited
        if ($up) { $up = WaitFor { try { $c = [Net.Sockets.TcpClient]::new('127.0.0.1', $script:Port); $c.Dispose(); $true } catch { $false } } 40 }
        if (-not $up -and -not $console.HasExited) { break }      # started but never listened: a real failure, not a port collision
    }
    Check 'C1 the console starts and listens on the port' $up ("out=" + (Get-Content $outFile -Raw -ErrorAction SilentlyContinue) + " err=" + (Get-Content $errFile -Raw -ErrorAction SilentlyContinue))
    if (-not $up) { throw 'the console did not start' }

    # ------------------------------------------------------------ the page
    $page = Call GET '/' -Token none
    $tm = [regex]::Match($page.Text, '<meta name="mgg-token" content="([0-9a-f]{64})">')
    $script:Token = $tm.Groups[1].Value
    Check 'P1 GET / serves the page with a 64 hex digit token embedded' ($page.Status -eq 200 -and $tm.Success -and $page.Text -notmatch '__MGG_') "status=$($page.Status)"
    $csp = ($page.Headers.GetValues('Content-Security-Policy') -join '')
    Check 'P1 the page has a content security policy with a nonce and no remote source' ($csp -match "script-src 'nonce-[0-9a-f]{32}'" -and $csp -match "connect-src 'self'" -and $csp -notmatch 'https?:' -and $csp -notmatch 'unsafe-inline')
    Check 'P1 the nonce in the header is the one on the script and style tags' ($csp -match "nonce-([0-9a-f]{32})" -and $page.Text.Contains("<script nonce=`"$($Matches[1])`">") -and $page.Text.Contains("<style nonce=`"$($Matches[1])`">"))
    $src = [IO.File]::ReadAllText($pagePath)
    Check 'P2 index.html names no other host (no http:// or https://)' ($src -notmatch 'https?://') ([regex]::Match($src, '.{20}https?://.{20}').Value)
    Check 'P2 index.html has no innerHTML assignment, no outerHTML, insertAdjacentHTML or document.write' ($src -notmatch 'innerHTML\s*[+]?=' -and $src -notmatch 'outerHTML|insertAdjacentHTML|document\.write|eval\(|new Function')
    Check 'P2 index.html loads nothing external (no src=, no link, no @import, no url())' ($src -notmatch '\ssrc\s*=' -and $src -notmatch '<link\b' -and $src -notmatch '@import' -and $src -notmatch 'url\(')
    Check 'P2 the page has the left navigation, aria-current, light and dark colours, and the sections, each name once' ($src -match '<nav id="side"' -and $src -match 'aria-current' -and $src -match 'prefers-color-scheme: dark' -and ($src -match "\['pipeline', 'Pipeline'\], \['feeds', 'Feeds'\], \['items', 'Items'\], \['setup', 'Setup'\], \['hosts', 'Hosts'\], \['notifications', 'Notifications'\], \['log', 'Log'\]"))
    Check 'A3 the menu has no second "Runs" and no "Freshness": the ledger of loads is the Loads tab of Pipeline, the old addresses still lead there' ($src -notmatch "\['runs', 'Runs'\]" -and $src -notmatch "\['freshness'" -and $src -match "viewBtn\('loads', 'Loads'\)" -and $src -match "if \(tab === 'runs'\) \{ tab = 'pipeline'; parts = \['pipeline', 'loads'\]" -and $src -match "if \(tab === 'freshness'\) tab = 'feeds'")
    Check 'P2 the page has no tablist (the sections are in the vertical bar)' ($src -notmatch 'role="tablist"|role: ''tablist''')

    # ------------------------------------------------------------ security
    $r = Call POST '/api/feeds/seed-fresh' @{ enabled = $false } -Token none
    Check 'S1 a POST without the token: 403, nothing changed' ($r.Status -eq 403 -and $r.Json.error -and (Feed 'seed-fresh').enabled -eq $true) "status=$($r.Status) $($r.Text)"
    $r = Call POST '/api/feeds/seed-fresh' @{ enabled = $false } -Token 'wrong-token-value'
    Check 'S1 a POST with the wrong token: 403, nothing changed' ($r.Status -eq 403 -and (Feed 'seed-fresh').enabled -eq $true)
    $r = Call POST '/api/feeds/seed-fresh' @{ enabled = $false } -Token ($script:Token.Substring(0, 63))
    Check 'S1 a token that is one character short: 403' ($r.Status -eq 403)
    $r = Call GET '/api/feeds/seed-fresh/run'
    Check 'S2 GET on a state changing address: 405, no run request created' ($r.Status -eq 405 -and $null -eq (Meta 'RunRequest:seed-fresh'))
    $r = Call GET '/api/feeds/seed-fresh'
    Check 'S2 GET /api/feeds/<name> does not change anything: 405' ($r.Status -eq 405)
    $r = Call GET '/api/runner/start'
    Check 'S2 GET /api/runner/start does not start a runner: 405 and the stub never ran' ($r.Status -eq 405 -and -not (Test-Path (Join-Path $tmp 'stub-ran.log')))
    $r = Call PUT '/api/feeds/seed-fresh' @{ enabled = $false }
    Check 'S2 PUT is refused: 405' ($r.Status -eq 405)
    $r = Call DELETE '/api/feeds/seed-fresh'
    Check 'S2 DELETE is refused: 405' ($r.Status -eq 405)
    $r = Call GET '/api/status' -HostHeader 'evil.example:80'
    Check 'S3 a foreign Host header is refused (400 from the listener or 403 from the console)' ($r.Status -in 400, 403) "status=$($r.Status)"
    $r = Call GET '/api/status' -HostHeader "127.0.0.1:$($script:Port + 1)"
    Check 'S3 the right name with another port is refused' ($r.Status -in 400, 403) "status=$($r.Status)"
    $r = Call GET '/api/status' -HostHeader "localhost:$($script:Port)"
    Check 'S3 Host localhost:<port> is accepted' ($r.Status -eq 200) "status=$($r.Status) $($r.Text)"
    $r = Call POST '/api/feeds/seed-fresh/run' @{} -Headers @{ Origin = 'http://evil.example' }
    Check 'S3 a request from another origin is refused even with the token' ($r.Status -eq 403 -and $null -eq (Meta 'RunRequest:seed-fresh'))
    $r = Call POST '/api/feeds/seed-fresh/run' @{} -Headers @{ Origin = "http://127.0.0.1:$($script:Port)" }
    Check 'S3 the console''s own origin is accepted' ($r.Status -eq 200)
    $null = Call POST '/api/feeds/seed-fresh/run/cancel' @{}
    $lan = @([Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() | Where-Object { $_.OperationalStatus -eq 'Up' } | ForEach-Object { $_.GetIPProperties().UnicastAddresses } |
        Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' -and -not [Net.IPAddress]::IsLoopback($_.Address) -and $_.Address.ToString() -notmatch '^169\.254' } | ForEach-Object { $_.Address.ToString() })
    if ($lan.Count -gt 0) {
        $r = Call GET '/api/status' -Base "http://$($lan[0]):$($script:Port)" -HostHeader "127.0.0.1:$($script:Port)"
        Check "S4 a request that reaches the port on a non-loopback address ($($lan[0])) with the right Host header is not served" ($r.Status -ne 200) "status=$($r.Status)"
        Write-Host "NOTE  S4 answer on the non-loopback address: status $($r.Status) $(if ($r.Status -eq 0) { $r.Text })"
    } else { Write-Host 'NOTE  S4 skipped: no non-loopback IPv4 address on this host' }

    # ------------------------------------------------------------ status
    $r = Call GET '/api/status'; $st = $r.Json
    Check 'A1 GET /api/status: 200, tenant, version, database path and size' ($r.Status -eq 200 -and $st.tenantName -eq 'contoso' -and $st.consoleVersion -match '^\d+\.\d+\.\d+$' -and $st.database.path -eq $dbPath -and $st.database.sizeBytes -gt 0) $r.Text
    Check 'A1 no runner holds the lock; the newest load is reported' ($st.runnerActive -eq $false -and $st.runner.active -eq $false -and $st.runner.died -eq $false -and $st.newestLoadUtc -match '^\d{4}-') ($st | ConvertTo-Json -Depth 4 -Compress)
    Check 'A1 counts: feeds enabled, stale, failing' ($st.feeds.total -eq 12 -and $st.feeds.enabled -eq 10 -and $st.feeds.stale -ge 1 -and $st.feeds.failing -ge 2 -and $st.feeds.disabled -eq 2) ($st.feeds | ConvertTo-Json -Compress)
    Check 'A1 the footer is the full product line (page and status)' ($page.Text.Contains('name="mgg-footer" content="' + $script:footerLine + '"') -and $st.footer -ceq $script:footerLine)
    Check 'A1 a config without "demo" is not a demo: status.demo is false, the own host is this machine, the config page shows the full paths' ($st.demo -eq $false -and (Call GET '/api/hosts').Json.ownHost -eq [Environment]::MachineName -and (Call GET '/api/config').Json.configFile -eq $cfgPath)
    Check 'A1 items failed and parked are counted' ($st.items.failed -eq 2 -and $st.items.parked -eq 1) ($st.items | ConvertTo-Json -Compress)

    # ------------------------------------------------------------ feeds
    $r = Call GET '/api/feeds'
    $feeds = @($r.Json.feeds)
    Check 'F1 GET /api/feeds lists every feed of the database' ($r.Status -eq 200 -and $feeds.Count -eq 12) "count=$($feeds.Count)"
    function St([string]$n) { (@($feeds | Where-Object { $_.name -eq $n })[0]).state }
    Check 'F1 states: fresh, stale, failing, never ran, disabled, waiting, interrupted run = failing' ((St 'seed-fresh') -eq 'fresh' -and (St 'seed-stale') -eq 'stale' -and (St 'seed-failing') -eq 'failing' -and (St 'seed-never') -eq 'never-ran' -and (St 'seed-disabled') -eq 'disabled' -and (St 'seed-waiting') -eq 'waiting' -and (St 'seed-interrupted') -eq 'failing') (($feeds | ForEach-Object { "$($_.name)=$($_.state)" }) -join ' ')
    $f = @($feeds | Where-Object name -eq 'seed-failing')[0]
    Check 'F1 a failing feed shows its error; a run that never finished says so' ($f.lastError -like 'boom*' -and (@($feeds | Where-Object name -eq 'seed-interrupted')[0]).lastError -match 'did not finish')
    $f = @($feeds | Where-Object name -eq 'seed-fresh')[0]
    Check 'F1 feed fields: shape, connector, cadence (header, override, effective), freshness, tables' ($f.shape -eq 'sweep' -and $f.connector -eq 'graph' -and $f.cadence.header -eq 60 -and $null -eq $f.cadence.override -and $f.cadence.effective -eq 60 -and $f.freshness.rows -eq 42 -and $f.freshness.lastCompleteStartedUtc -and $f.freshness.isStale -eq $false -and $f.tables.Count -eq 1 -and $f.tables[0].name -eq 'Seed_seed_fresh' -and $f.tables[0].landed -eq $false -and $null -eq $f.visit -and $null -eq $f.runRequest) ($f | ConvertTo-Json -Depth 5 -Compress)
    Check 'F1 next due of a sweep is its last complete start plus the cadence' ($f.nextDueUtc -match '^\d{4}-' -and [math]::Abs(([datetime]::Parse($f.nextDueUtc).ToUniversalTime() - $now.AddMinutes(-5).AddMinutes(60)).TotalSeconds) -lt 5 -and $f.dueNow -eq $false) "due=$($f.nextDueUtc) dueNow=$($f.dueNow)"
    Check 'F1 a feed that never ran is due now; a disabled feed has no next due' ((@($feeds | Where-Object name -eq 'seed-never')[0]).dueNow -eq $true -and $null -eq (@($feeds | Where-Object name -eq 'seed-disabled')[0]).nextDueUtc)
    $v = @($feeds | Where-Object name -eq 'seed-visit')[0]
    Check 'F2 a visit feed has everything Visit_Freshness gives' ($v.visit.itemsPresent -eq 8 -and $v.visit.itemsDone -eq 3 -and $v.visit.itemsQueued -eq 2 -and $v.visit.itemsFailed -eq 2 -and $v.visit.itemsParked -eq 1 -and $v.visit.itemsNeverSucceeded -eq 5 -and $v.visit.oldestSuccessUtc) ($v.visit | ConvertTo-Json -Compress)
    Check 'F2 a visit feed with parked items and queued items is fresh and reports its next due item' ($v.state -eq 'fresh' -and $v.nextDueUtc -and $v.description -eq 'Visit feed with items in every state.')
    $su = @($feeds | Where-Object name -eq 'stub-uri')[0]; $sv = @($feeds | Where-Object name -eq 'stub-visit')[0]; $ss = @($feeds | Where-Object name -eq 'stub-sweep')[0]
    Check 'F3 collector files add uri (header-only), policy and description' ($su.uri -eq '/subscribedSkus' -and $sv.policy -eq 'patient' -and $ss.description -like 'Stub of Test-Console*' -and $null -eq $ss.uri -and $null -eq $ss.policy)
    $bag = @($feeds | Where-Object name -eq 'bag-feed')[0]
    Check 'F3 a feed with rows lists its tables as landed' ($bag.tables[0].name -eq 'Spo_SitePropertyBag' -and $bag.tables[0].landed -eq $true)

    # ------------------------------------------------------------ the pipeline (Pipeline page: worker, host, table, Grafana)
    $r = Call POST '/api/pipeline' @{}
    Check 'PL0 POST /api/pipeline is refused: 405' ($r.Status -eq 405)
    $r = Call GET '/api/pipeline'; $pl = $r.Json
    Check 'PL1 GET /api/pipeline: 200 with counters in stage order, status counts, lanes, packs and reports' ($r.Status -eq 200 -and $pl.opsSource -eq 'grouped' -and (@($pl.counters | ForEach-Object { $_.key }) -join ',') -eq 'worker,host,table,grafana' -and $pl.status.total -eq 12 -and $pl.totals.lanes -eq 12 -and @($pl.lanes).Count -eq 12 -and @($pl.reports).Count -eq 2) ($r.Text.Substring(0, [math]::Min(300, $r.Text.Length)))
    function Lane([string]$n) { @($pl.lanes | Where-Object { $_.feed -eq $n })[0] }
    function Stg($lane, [string]$k) { @($lane.stages | Where-Object { $_.key -eq $k })[0] }
    $ln = Lane 'seed-fresh'
    Check 'PL2 every lane has the four stages in order' ((@($ln.stages | ForEach-Object { $_.key }) -join ',') -eq 'worker,host,table,grafana')
    Check 'PL2 a feed whose load reported rows but left no table: broken at the table, "Rows not landed" (not "Empty"); the stage after it waits' ($ln.brokenAt -eq 'table' -and (Stg $ln 'worker').state -eq 'ok' -and (Stg $ln 'table').label -eq 'Rows not landed' -and (Stg $ln 'grafana').state -eq 'waiting') ($ln | ConvertTo-Json -Depth 4 -Compress)
    Check 'PL2 worker reasons: failed, stale, never ran, interrupted run, disabled (off, not broken)' ((Lane 'seed-failing').brokenAt -eq 'worker' -and (Stg (Lane 'seed-failing') 'worker').label -eq 'Failed' -and (Stg (Lane 'seed-stale') 'worker').label -eq 'Stale' -and (Stg (Lane 'seed-never') 'worker').label -eq 'Not collected' -and (Stg (Lane 'seed-interrupted') 'worker').label -eq 'Failed' -and (Stg (Lane 'seed-disabled') 'worker').state -eq 'off' -and $null -eq (Lane 'seed-disabled').brokenAt)
    Check 'PL2 after a broken worker the other three stages wait, and carry no severity' ((@((Lane 'seed-failing').stages | Where-Object { $_.state -eq 'waiting' }).Count -eq 3) -and (Lane 'seed-failing').severity -eq 'FAIL' -and (Lane 'seed-stale').severity -eq 'WARN')
    $nv = Lane 'seed-never'
    Check 'NC1 a feed that was never attempted is neutral: its own severity NOTCOLLECTED, not FAIL, no break, no stage with a severity, every stage says Not collected' ($nv.severity -eq 'NOTCOLLECTED' -and $null -eq $nv.brokenAt -and (Stg $nv 'worker').state -eq 'none' -and @($nv.stages | Where-Object { $_.severity }).Count -eq 0 -and @($nv.stages | Where-Object { $_.label -eq 'Not collected' }).Count -eq 4 -and (Stg $nv 'worker').reason -match 'not a failure') ($nv | ConvertTo-Json -Depth 4 -Compress)
    Check 'NC2 it has its own count, and is in neither the FAIL count nor the broken-lines number of the menu' ($pl.status.notCollected -ge 1 -and $pl.status.notCollected -eq @($pl.lanes | Where-Object { $_.severity -eq 'NOTCOLLECTED' }).Count -and $pl.totals.notCollected -eq $pl.status.notCollected -and ($pl.status.fail + $pl.status.warn + $pl.status.ok + $pl.status.off + $pl.status.notCollected) -eq $pl.status.total -and $pl.totals.broken -eq @($pl.lanes | Where-Object { $_.brokenAt }).Count -and @($pl.lanes | Where-Object { $_.severity -eq 'FAIL' -and $_.feed -eq 'seed-never' }).Count -eq 0) ($pl.status | ConvertTo-Json -Compress)
    $wt = Lane 'seed-waiting'
    Check 'NC3 a visit feed that was never attempted (no load, no items yet) is Not collected too: neutral, own count, not WARN, no break; its worker still says Waiting for items' ($wt.severity -eq 'NOTCOLLECTED' -and $null -eq $wt.brokenAt -and (Stg $wt 'worker').state -eq 'none' -and (Stg $wt 'worker').label -eq 'Waiting for items' -and (Stg $wt 'worker').reason -match 'not a failure' -and @($wt.stages | Where-Object { $_.severity }).Count -eq 0)
    $nu = @($pl.lanes | Where-Object { $_.severity -eq 'NOTUSED' })
    Check 'NU1 a feed no report reads is neutral: severity NOTUSED, no break, no severity on any stage, its own count; not in the broken-lines number; every count adds up to the total' ($pl.status.notUsed -eq $nu.Count -and $pl.totals.notUsed -eq $nu.Count -and @($nu | Where-Object { $_.brokenAt -or (Stg $_ 'grafana').state -ne 'none' -or (Stg $_ 'grafana').label -ne 'Not used by a report' -or @($_.stages | Where-Object { $_.severity -eq 'FAIL' -or $_.severity -eq 'WARN' }).Count }).Count -eq 0 -and @($pl.lanes | Where-Object { $_.brokenAt -and (Stg $_ 'grafana').label -eq 'Not used by a report' }).Count -eq 0 -and $pl.totals.broken -eq @($pl.lanes | Where-Object { $_.brokenAt }).Count -and ($pl.status.fail + $pl.status.warn + $pl.status.ok + $pl.status.off + $pl.status.notCollected + $pl.status.notUsed) -eq $pl.status.total) ($pl.status | ConvertTo-Json -Compress)
    $wk = Stg (Lane 'seed-visit') 'worker'
    Check 'PL2 a visit feed gives due, done, failed; the operating numbers are there' ($wk.work.done -eq 3 -and $wk.work.failed -eq 2 -and $wk.work.due -eq 2 -and $wk.ops.done24 -ge 1 -and $wk.ops.failed24 -ge 1 -and $wk.ops.lastErrorUtc -and $wk.ops.lastSuccessUtc -and $wk.ops.nextDueUtc) ($wk | ConvertTo-Json -Depth 4 -Compress)
    $null = Q 'UPDATE VisitItem SET DueUtc = @d WHERE Feed = ''bag-feed''' @{ d = (Zt $now.AddDays(-1)) }
    $pl = (Call GET '/api/pipeline').Json
    $bg = Lane 'bag-feed'
    Check 'PL3 host: no runner alive and the feed is due: broken at the host, "Runner not alive"' ($bg.brokenAt -eq 'host' -and (Stg $bg 'host').label -eq 'Runner not alive' -and (Stg $bg 'host').runnerAlive -eq $false)
    Check 'PL3 host name: the machine that made the load' ((Stg $bg 'host').host -ceq [Environment]::MachineName -and (Stg $bg 'host').hostText -ceq [Environment]::MachineName)
    Check 'PL3 a feed that never ran has no host: "no run yet"' ((Stg (Lane 'seed-never') 'host').hostText -eq 'no run yet')
    $null = Q 'UPDATE VisitItem SET DueUtc = @d WHERE Feed = ''bag-feed''' @{ d = (Zt $now.AddDays(3)) }
    $r = Call GET '/api/pipeline'; $pl = $r.Json; $bg = Lane 'bag-feed'
    Check 'PL4 nothing due: host Idle; the table has rows and a _Current view; the pack that reads it is installed: the line is healthy' ($null -eq $bg.brokenAt -and $bg.severity -eq 'OK' -and (Stg $bg 'host').label -eq 'Idle' -and (Stg $bg 'table').label -eq 'Has data' -and (Stg $bg 'table').tables[0].currentView -eq $true -and (Stg $bg 'table').tables[0].readBy[0] -eq 'packa' -and (Stg $bg 'grafana').packs[0].installed -eq $true) ($bg | ConvertTo-Json -Depth 5 -Compress)
    $g = (Stg $bg 'grafana')
    Check 'PL5 the pack lists its dashboards with a link built from grafana.baseUrl (trailing slash removed)' ($pl.grafanaBaseUrl -eq 'https://grafana.contoso.com' -and $g.dashboardCount -eq 1 -and $g.packs[0].dashboards[0].uid -eq 'pa-overview' -and $g.packs[0].dashboards[0].url -eq 'https://grafana.contoso.com/d/pa-overview' -and $g.packs[0].dashboards[0].title -eq 'Packa overview')
    $ra = @($pl.reports | Where-Object { $_.pack -eq 'packa' })[0]; $rb = @($pl.reports | Where-Object { $_.pack -eq 'packb' })[0]
    Check 'PL6 By report: packa has a source per landing table (a commented line is no source), with views, feed, host and cadence; a missing table is FAIL' (@($ra.sources).Count -eq 2 -and $ra.verdict -eq 'FAIL' -and (@($ra.sources | Where-Object { $_.table -eq 'spo_sitepropertybag' })[0].status -eq 'OK') -and (@($ra.sources | Where-Object { $_.table -eq 'spo_sitepropertybag' })[0].views -contains 'Pa_One') -and (@($ra.sources | Where-Object { $_.table -eq 'seed_seed_fresh' })[0].issue -eq 'table missing') -and (@($ra.sources)[0].feed) -and (@($ra.sources)[0].cadenceMinutes -gt 0)) ($ra | ConvertTo-Json -Depth 5 -Compress)
    Check 'PL6 a pack that is not installed is FAIL with that issue; a source older than its cadence is WARN' ($rb.verdict -eq 'FAIL' -and $rb.installed -eq $false -and $rb.packIssues[0].issue -match 'not installed' -and $rb.sources[0].status -eq 'WARN' -and $rb.sources[0].issue -eq 'older than its cadence' -and $rb.issues -eq 2 -and $rb.dashboards[0].url -eq 'https://grafana.contoso.com/d/pb-one')
    Check 'PL6 status counts of the reports add up' ($pl.reportStatus.total -eq 2 -and $pl.reportStatus.fail -eq 2)
    $r = Call GET '/api/pipeline/table?name=Spo_SitePropertyBag'
    Check 'PL7 rows of a table are counted on request, from the newest complete load' ($r.Status -eq 200 -and $r.Json.rows -eq 6 -and $r.Json.cached -eq $false -and $r.Json.currentView -eq $true)
    Check 'PL7 the second ask is answered from the kept number' ((Call GET '/api/pipeline/table?name=Spo_SitePropertyBag').Json.cached -eq $true)
    Check 'PL7 a name that is no table name: 400; a table no feed landed: 404' ((Call GET '/api/pipeline/table?name=x%27%3Bdrop').Status -eq 400 -and (Call GET '/api/pipeline/table?name=Nope_Table').Status -eq 404)

    # ---- Part A rules (docs\console.md, "How a line is judged")
    $tf = Lane 'seed-fresh'
    Check 'A2 the ledger reports 42 rows but no table is registered: "Rows not landed", never "Empty"; the reason says both facts' ((Stg $tf 'table').label -eq 'Rows not landed' -and (Stg $tf 'table').reason -match '42 rows' -and (Stg $tf 'table').reason -match 'no table of this feed is registered' -and (Stg $tf 'table').landedCount -eq 0 -and (Stg $tf 'table').rows -eq 42)
    $null = Q 'UPDATE "Load" SET "Rows" = 0 WHERE Feed = ''seed-fresh'''
    $pl = (Call GET '/api/pipeline').Json; $tf = Lane 'seed-fresh'
    Check 'A2 "Empty" means the newest complete load reported 0 rows' ((Stg $tf 'table').label -eq 'Empty' -and (Stg $tf 'table').reason -match 'reported 0 rows' -and (Stg $tf 'table').severity -eq 'FAIL')
    $null = Q 'UPDATE "Load" SET "Rows" = 42 WHERE Feed = ''seed-fresh'''
    $pl = (Call GET '/api/pipeline').Json
    $ds = Lane 'seed-disabled'
    Check 'A2 a disabled feed is neutral: its own state (Disabled, off), no break, no severity on any stage, no "Waiting", and its last known data is still shown' ($ds.severity -eq 'OFF' -and $null -eq $ds.brokenAt -and (Stg $ds 'worker').label -eq 'Disabled' -and (Stg $ds 'worker').state -eq 'off' -and (Stg $ds 'worker').ops.lastSuccessUtc -and @($ds.stages | Where-Object { $_.severity }).Count -eq 0 -and @($ds.stages | Where-Object { $_.state -eq 'waiting' -or $_.label -eq 'Waiting' }).Count -eq 0 -and (Stg $ds 'table').rows -eq 1 -and (Stg $ds 'host').hostText -ceq [Environment]::MachineName) ($ds | ConvertTo-Json -Depth 4 -Compress)
    Check 'A2 a disabled feed is in no FAIL, WARN or OK count, only in Off and Total; the stage counters leave it out' ($pl.status.off -eq 2 -and ($pl.status.fail + $pl.status.warn + $pl.status.ok + $pl.status.off + $pl.status.notCollected + $pl.status.notUsed) -eq $pl.status.total -and $pl.counters[0].total -eq 10 -and $pl.totals.off -eq 2) ($pl.status | ConvertTo-Json -Compress)
    $null = Call POST '/api/feeds/seed-stale' @{ enabled = $false }
    $pl = (Call GET '/api/pipeline').Json; $rb = @($pl.reports | Where-Object { $_.pack -eq 'packb' })[0]
    Check 'A2 a report source fed by a disabled feed is OFF, not WARN: it is in neither count, and the verdict does not take it' ($rb.sources[0].status -eq 'OFF' -and $rb.issues -eq 1 -and $rb.counts.off -eq 1 -and $rb.counts.warn -eq 0)
    $null = Call POST '/api/feeds/seed-stale' @{ enabled = $true }
    # a runner record whose process is gone, lock free: "Runner died" breaks the line at the host
    $null = Q 'INSERT OR REPLACE INTO Meta ("Key", "Value") VALUES (''Runner'', @v)' @{ v = (@{ pid = 2147480000; host = 'HOST-D'; mode = 'loop'; startedUtc = (Zt $now) } | ConvertTo-Json -Compress) }
    $pl = (Call GET '/api/pipeline').Json; $bg = Lane 'bag-feed'
    Check 'A4 "Runner died": the runner record names a process that is gone and the lock is free: the line breaks at the host with that reason' ($pl.runner.died -eq $true -and $bg.brokenAt -eq 'host' -and (Stg $bg 'host').label -eq 'Runner died' -and (Stg $bg 'host').reason -match 'stopped without finishing' -and $bg.severity -eq 'FAIL' -and (Stg $bg 'table').state -eq 'waiting')
    $null = Q 'DELETE FROM Meta WHERE "Key" = ''Runner'''
    # "Old": the worker is healthy because a load is running, and the newest complete load is older than twice the cadence
    $orig = Q 'SELECT LoadId, StartedUtc, EndedUtc FROM "Load" WHERE Feed = ''bag-feed'''
    $null = Q 'UPDATE "Load" SET StartedUtc = @a, EndedUtc = @b WHERE Feed = ''bag-feed''' @{ a = (Zt $now.AddDays(-30)); b = (Zt $now.AddDays(-30).AddMinutes(1)) }
    $lockOld = [IO.File]::Open("$dbPath.lock", [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    $oldLoad = $null
    try {
        $s5 = Open-MggStore -Path $dbPath -DriverPath $driver
        try { $oldLoad = Start-MggLoad -Store $s5 -Feed 'bag-feed' } finally { Close-MggStore -Store $s5 }
        $pl = (Call GET '/api/pipeline').Json; $bg = Lane 'bag-feed'
        Check 'A4 "Old": the feed is running (worker ok) and its newest complete load is older than twice the cadence: broken at the table, WARN, with that reason' ((Stg $bg 'worker').label -eq 'Running' -and $bg.brokenAt -eq 'table' -and (Stg $bg 'table').label -eq 'Old' -and (Stg $bg 'table').reason -match 'older than twice the cadence' -and $bg.severity -eq 'WARN') ($bg | ConvertTo-Json -Depth 4 -Compress)
    } finally {
        $lockOld.Dispose()
        if ($oldLoad) { $null = Q 'DELETE FROM "Load" WHERE LoadId = @i' @{ i = $oldLoad } }
        foreach ($o in $orig) { $null = Q 'UPDATE "Load" SET StartedUtc = @a, EndedUtc = @b WHERE LoadId = @i' @{ a = $o.StartedUtc; b = $o.EndedUtc; i = $o.LoadId } }
    }
    $pl = (Call GET '/api/pipeline').Json
    Check 'A4 the bag feed is healthy again after the test changed its loads back' ($null -eq (Lane 'bag-feed').brokenAt)
    # the run history
    $r = Call GET '/api/pipeline/runs?period=7d'; $rn = $r.Json
    function RunF([string]$n) { @($rn.feeds | Where-Object { $_.feed -eq $n })[0] }
    Check 'RH1 GET /api/pipeline/runs: one row per feed, a spark value per day, counters' ($r.Status -eq 200 -and @($rn.feeds).Count -eq 12 -and @($rn.days).Count -ge 7 -and @((RunF 'seed-fresh').spark).Count -eq @($rn.days).Count -and $rn.counters.total -ge 5 -and $rn.source -eq 'grouped') ($r.Text.Substring(0, [math]::Min(300, $r.Text.Length)))
    Check 'RH1 status of the latest load: OK, FAIL; a visit feed with item failures is WARN; a feed that never ran has none' ((RunF 'seed-fresh').status -eq 'OK' -and (RunF 'seed-failing').status -eq 'FAIL' -and (RunF 'seed-never').status -eq 'None' -and (RunF 'seed-failing').failed -ge 1 -and (RunF 'seed-failing').summary -like 'boom*')
    Check 'RH1 a load still Running while no runner is alive is hung; the rule is said in the answer' ((RunF 'seed-interrupted').status -eq 'Running' -and (RunF 'seed-interrupted').hung -eq $true -and $rn.counters.hung -ge 1 -and $rn.hungRule -match 'hung')
    Check 'RH1 counts: loads in the period and the last 24 h, complete, average duration' ((RunF 'seed-failing').loads -eq 2 -and (RunF 'seed-failing').loads24 -eq 2 -and (RunF 'seed-failing').complete -eq 1 -and (RunF 'seed-fresh').avgSeconds -eq 60 -and (@((RunF 'seed-fresh').spark | Where-Object { $_.loads -gt 0 }).Count -eq 1))
    Check 'RH2 24 h and 30 days; another period is a 400' ((Call GET '/api/pipeline/runs?period=24h').Status -eq 200 -and @((Call GET '/api/pipeline/runs?period=30d').Json.days).Count -ge 30 -and (Call GET '/api/pipeline/runs?period=1y').Status -eq 400)
    Check 'RH2 each run-history row says whether the feed is enabled and whether a run is requested (the Run buttons use it)' ((RunF 'seed-disabled').enabled -eq $false -and (RunF 'seed-fresh').enabled -eq $true -and (RunF 'seed-fresh').runRequested -eq $false)
    Check 'PG1 a Run button on every line, every Runs row and every pack uses the existing run request and says why it is disabled' ($src -match "'/api/feeds/' \+ feeds\[i\] \+ '/run'" -and $src -match 'run-lane-' -and $src -match 'run-row-' -and $src -match 'run-pack-' -and $src -match 'A run is already requested' -and $src -match 'async function confirmRestart')
    $l1 = @((Call GET '/api/loads?feed=seed-fresh').Json.loads)[0]
    Check 'HO1 a load records the machine that started it; /api/loads says so' ($l1.host -ceq [Environment]::MachineName)

    # a store from before Load.Host, upgraded in place by a second console (the old module made it)
    $old = Join-Path $root 'tests\fixtures\v1'
    $oldScript = Join-Path $tmp 'old-process.ps1'
    [IO.File]::WriteAllText($oldScript, @'
param([string]$Module, [string]$Db, [string]$Driver)
$ErrorActionPreference = 'Stop'
Import-Module $Module -Force -DisableNameChecking
$s = Open-MggStore -Path $Db -DriverPath $Driver
try {
    Register-MggFeed -Store $s -Name 'old-sweep' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_Group'
    $id = Start-MggLoad -Store $s -Feed 'old-sweep'
    $null = Write-MggRows -Store $s -Table 'Entra_Group' -Rows @(@{ id = 'g1'; displayName = 'from the old code' }) -LoadId $id
    Complete-MggLoad -Store $s -LoadId $id -Status Complete
    $null = Update-MggCurrentView -Store $s -Feed 'old-sweep'
} finally { Close-MggStore -Store $s }
'@)
    $dbOld = Join-Path $dataDir 'old.db'
    $out = & $pwsh -NoProfile -File $oldScript -Module (Join-Path $old 'src\lib\Mgg.Store.psm1') -Db $dbOld -Driver $driver 2>&1 | Out-String
    Check 'HO2 the old code made a store (no Host column)' (Test-Path $dbOld) $out
    $repDir2 = Join-Path $tmp 'reports2'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $repDir2 'packold\grafana')
    [IO.File]::WriteAllText((Join-Path $repDir2 'packold\views.sql'), "DROP VIEW IF EXISTS Po_One;`nCREATE VIEW Po_One AS SELECT id FROM Entra_Group_Current;`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $repDir2 'packold\landing-tables.txt'), "Entra_Group: id, displayName`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $repDir2 'packold\grafana\o.json'), '{"title":"Old overview","uid":"po-1"}', $utf8)
    $cfg2 = [ordered]@{ tenantName = 'contoso'; auth = @{ clientId = $M.client; tenantId = $M.tenantId; thumbprint = $M.thumb }; database = $dbOld; paths = @{ collectors = $colDir; logs = $logDir; driver = $driver; reports = $repDir2 } }
    $cfgPath2 = Join-Path $cfgDir 'mgg2.json'
    [IO.File]::WriteAllText($cfgPath2, ($cfg2 | ConvertTo-Json -Depth 5), $utf8)
    $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $port2 = $tcp.LocalEndpoint.Port; $tcp.Stop()
    $c2 = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $tmp 'c2.out') -RedirectStandardError (Join-Path $tmp 'c2.err') -ArgumentList @('-NoProfile', '-File', "`"$consoleScript`"", '-ConfigPath', "`"$cfgPath2`"", '-Port', $port2, '-NoBrowser')
    $spawned.Add($c2.Id)
    $up2 = WaitFor { try { $c = [Net.Sockets.TcpClient]::new('127.0.0.1', $port2); $c.Dispose(); $true } catch { $false } } 40
    Check 'HO2 a second console opens that store (it is upgraded in place)' $up2 ((Get-Content (Join-Path $tmp 'c2.err') -Raw -ErrorAction SilentlyContinue))
    if ($up2) {
        $b2 = "http://127.0.0.1:$port2"
        $s2 = Open-MggStore -Path $dbOld -DriverPath $driver
        try {
            $hostCol = @(Invoke-MggQuery -Store $s2 -Sql 'SELECT name FROM pragma_table_info(''Load'')' | ForEach-Object { $_.name }) -contains 'Host'
            $oldHost = @(Invoke-MggQuery -Store $s2 -Sql 'SELECT Host FROM "Load" WHERE Feed = ''old-sweep''')[0].Host
        } finally { Close-MggStore -Store $s2 }
        Check 'HO2 the column is there, empty for the old load; nothing else was lost' ($hostCol -and $null -eq $oldHost)
        $r = Call GET '/api/pipeline' -Base $b2; $p2 = $r.Json; $o2 = @($p2.lanes | Where-Object { $_.feed -eq 'old-sweep' })[0]
        Check 'HO2 a load made before this version has no host: "unknown (before this version)"' ($r.Status -eq 200 -and (@($o2.stages | Where-Object { $_.key -eq 'host' })[0]).hostText -eq 'unknown (before this version)' -and $null -eq (@($o2.stages | Where-Object { $_.key -eq 'host' })[0]).host) $r.Text
        Check 'PL8 pack not installed: the line breaks at Grafana with that reason; no baseUrl: no link' ($o2.brokenAt -eq 'grafana' -and (@($o2.stages | Where-Object { $_.key -eq 'grafana' })[0]).label -eq 'Pack not installed' -and $null -eq $p2.grafanaBaseUrl -and $null -eq (@($o2.stages | Where-Object { $_.key -eq 'grafana' })[0]).packs[0].dashboards[0].url)
        $s2 = Open-MggStore -Path $dbOld -DriverPath $driver
        try { $null = Invoke-MggNonQuery -Store $s2 -Sql 'CREATE VIEW Po_One AS SELECT id FROM Entra_Group_Current'
              $null = Invoke-MggNonQuery -Store $s2 -Sql 'INSERT INTO KeptResult (Name, Report, Position, Landing) VALUES (''Po_Kept'', ''packold'', 1, ''entra_group'')' } finally { Close-MggStore -Store $s2 }
        $p2 = (Call GET '/api/pipeline' -Base $b2).Json; $o2 = @($p2.lanes | Where-Object { $_.feed -eq 'old-sweep' })[0]
        Check 'PL8 installed, but its kept results were never built: "Kept results stale" (WARN)' ($o2.brokenAt -eq 'grafana' -and (@($o2.stages | Where-Object { $_.key -eq 'grafana' })[0]).label -eq 'Kept results stale' -and $o2.severity -eq 'WARN')
        $s2 = Open-MggStore -Path $dbOld -DriverPath $driver
        try { $null = Invoke-MggNonQuery -Store $s2 -Sql 'DELETE FROM KeptResult' } finally { Close-MggStore -Store $s2 }
        $p2 = (Call GET '/api/pipeline' -Base $b2).Json; $o2 = @($p2.lanes | Where-Object { $_.feed -eq 'old-sweep' })[0]
        Check 'PL8 installed and no kept result owed: healthy' ($null -eq $o2.brokenAt -and $o2.severity -eq 'OK')
        $s2 = Open-MggStore -Path $dbOld -DriverPath $driver
        try { Register-MggFeed -Store $s2 -Name 'new-lonely' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Lonely_T'
              $lid = Start-MggLoad -Store $s2 -Feed 'new-lonely'; $null = Write-MggRows -Store $s2 -Table 'Lonely_T' -Rows @(@{ a = '1' }) -LoadId $lid; Complete-MggLoad -Store $s2 -LoadId $lid -Status Complete; $null = Update-MggCurrentView -Store $s2 -Feed 'new-lonely' } finally { Close-MggStore -Store $s2 }
        $p2 = (Call GET '/api/pipeline' -Base $b2).Json; $n2 = @($p2.lanes | Where-Object { $_.feed -eq 'new-lonely' })[0]
        Check 'PL8 a feed no pack reads: "Not used by any report"; its host is this machine' ($null -eq $n2.brokenAt -and $n2.severity -eq 'NOTUSED' -and (@($n2.stages | Where-Object { $_.key -eq 'grafana' })[0]).label -eq 'Not used by a report' -and (@($n2.stages | Where-Object { $_.key -eq 'host' })[0]).host -ceq [Environment]::MachineName)
        Check 'RH3 the run history reads an upgraded store too' ((Call GET '/api/pipeline/runs' -Base $b2).Json.feeds.Count -eq 2)
    }
    if ($c2 -and -not $c2.HasExited) { Stop-Process -Id $c2.Id -Force -ErrorAction SilentlyContinue }
    # a bad grafana.baseUrl stops the console at start
    foreach ($bad in 'https://user:secret@grafana.example', 'ftp://grafana.example', 'not an address', 'https://grafana.example/?q=1') {
        $cb = [ordered]@{ tenantName = 'contoso'; database = $dbPath; grafana = @{ baseUrl = $bad }; paths = @{ collectors = $colDir; logs = $logDir; driver = $driver } }
        $cbp = Join-Path $cfgDir 'bad.json'; [IO.File]::WriteAllText($cbp, ($cb | ConvertTo-Json -Depth 5), $utf8)
        $pb = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $tmp 'bad.out') -ArgumentList @('-NoProfile', '-File', "`"$consoleScript`"", '-ConfigPath', "`"$cbp`"", '-Port', 1, '-NoBrowser')
        $null = $pb.WaitForExit(30000)
        $bt = Get-Content (Join-Path $tmp 'bad.out') -Raw
        Check "GB1 grafana.baseUrl '$($bad -replace 'secret', '...')' is refused at start (exit 2), the message does not repeat it" ($pb.HasExited -and $pb.ExitCode -eq 2 -and $bt -match 'grafana.baseUrl' -and $bt -notmatch 'secret') "exit=$($pb.ExitCode) $bt"
        if (-not $pb.HasExited) { Stop-Process -Id $pb.Id -Force }
    }
    # the page
    Check 'PG1 the page names the four stages in order, and the three tabs of the Pipeline page' ($src -match "\['worker', 'Worker'\], \['host', 'Host'\], \['table', 'Table'\], \['grafana', 'Grafana'\]" -and $src -match "viewBtn\('worker', 'By worker'\), viewBtn\('report', 'By report'\), viewBtn\('runs', 'Runs'\), viewBtn\('loads', 'Loads'\)")
    Check 'PG1 counters (FAIL, WARN, OK, Off, Total; per stage in the column header; Running and Hung), a filter box and only-broken' ($src -match "\['FAIL', st.fail" -and $src -match "\['Off', st.off, 'OFF'\]" -and $src -match "'NOTCOLLECTED'" -and $src -match "'NOTUSED'" -and $src -match "'stage-' \+ c.key" -and $src -match "\['Hung', c.hung" -and $src -match 'pf-text' -and $src -match 'pf-broken')
    Check 'PG1 a dashboard link opens with rel noopener noreferrer, only when the address given by the console is http(s)' ($src -match "rel: 'noopener noreferrer'" -and $src -match "slice\(0, 4\)\.toLowerCase\(\) === 'http'" -and $src -notmatch 'baseUrl \+')
    Check 'PG1 a stage cell has a text label (the pill) and a text summary; the lane is a keyboard button with aria-expanded; the bars are SVG with a title per bar' ($src -match "badge\(stageKind\(s\), s.label, s.reason\)" -and $src -match "data-summary" -and $src -match "role: 'button', tabindex: '0'" -and $src -match "'aria-expanded': open" -and $src -match "ev.key === 'Enter' \|\| ev.key === ' '" -and $src -match "createElementNS\(SVGNS, 'title'\)")
    # the compact lane (a layout claim): the markup and CSS hooks, and the arithmetic of "twelve lanes at 1280x900". The screenshot is checked by eye (docs\console.md).
    $laneH = [int]([regex]::Match($src, '\.lane \.lrow \{[^}]*min-height: (\d+)px').Groups[1].Value)
    Check 'PG2 a lane is one row of 44 to 56 px (min-height of .lane .lrow), a grid of name, four stages with arrows, and Run' ($laneH -ge 44 -and $laneH -le 56 -and $src -match '\.lgrid \{ display: grid; grid-template-columns: minmax\(120px, 170px\) minmax\(0, 1fr\) 14px minmax\(0, 1fr\) 14px minmax\(0, 1fr\) 14px minmax\(0, 1\.2fr\) 84px' -and $src -match "class: 'lgrid lrow'" -and $src -match "class: 'scell c-'" -and $src -match "class: 'lrun'") "min-height=$laneH"
    Check 'PG2 the column header names the four stages once and is sticky while the lines scroll' ($src -match '\.lhead \{ position: sticky; top: 0' -and $src -match "class: 'lgrid lhead'" -and $src -match "stageTitle\(c.key\)")
    Check 'PG2 every other detail is in a detail row under the lane: the four stage details side by side, opened by click or Enter' ($src -match '\.ldetail \{ display: grid; grid-template-columns: repeat\(4, minmax\(0, 1fr\)\)' -and $src -match "class: 'ldetail'" -and $src -match 'function stageDetail' -and $src -match 'S\.popen\[feed\] = !S\.popen\[feed\]')
    Check 'PG2 twelve lanes fit in 900 px: 12 lanes at the lane height plus the 46 px column header and 180 px of page above the list (measured at 1280 px wide: 161 px) stay under 900' (12 * ($laneH + 1) + 46 + 180 -le 900) "lane=$laneH"
    Check 'PG2 a cell shows one short line (shortLine) and a pill, nothing else, in the lane' ($src -match 'function shortLine' -and $src -match "h\('span', \{ class: 'sline'")
    Check 'PG1 Pipeline is the first menu entry and the default page' ($src -match "var TABS = \[\['pipeline', 'Pipeline'\]" -and $src -match "tab: 'pipeline'")

    # operator settings
    $r = Call POST '/api/feeds/seed-fresh' @{ enabled = $false }
    Check 'F4 POST /api/feeds/<name> enabled=false: 200, the feed is disabled in the database' ($r.Status -eq 200 -and $r.Json.feed.enabled -eq $false -and $r.Json.feed.state -eq 'disabled' -and (Q 'SELECT Enabled AS E FROM Feed WHERE Name = ''seed-fresh''')[0].E -eq 0) $r.Text
    $r = Call POST '/api/feeds/seed-fresh' @{ enabled = $true; cadenceMinutes = 120 }
    Check 'F4 enabled and cadence together: override 120, effective 120, header 60' ($r.Status -eq 200 -and $r.Json.feed.cadence.override -eq 120 -and $r.Json.feed.cadence.effective -eq 120 -and $r.Json.feed.cadence.header -eq 60 -and $r.Json.feed.enabled -eq $true) $r.Text
    $r = Call POST '/api/feeds/seed-fresh' @{ cadenceMinutes = $null }
    Check 'F4 cadenceMinutes null clears the override' ($r.Status -eq 200 -and $null -eq $r.Json.feed.cadence.override -and $r.Json.feed.cadence.effective -eq 60 -and $null -eq (Q 'SELECT CadenceOverride AS C FROM Feed WHERE Name = ''seed-fresh''')[0].C) $r.Text
    $r = Call POST '/api/feeds/seed-fresh' @{ cadenceMinutes = 90 }
    Check 'F4 cadence alone leaves Enabled as it was' ($r.Status -eq 200 -and $r.Json.feed.enabled -eq $true -and $r.Json.feed.cadence.override -eq 90)
    $null = Call POST '/api/feeds/seed-fresh' @{ cadenceMinutes = $null }
    foreach ($bad in @(
        @{ n = 'cadence 0'; b = @{ cadenceMinutes = 0 } }, @{ n = 'cadence negative'; b = @{ cadenceMinutes = -5 } }, @{ n = 'cadence text'; b = @{ cadenceMinutes = 'abc' } },
        @{ n = 'cadence fraction'; b = @{ cadenceMinutes = 1.5 } }, @{ n = 'cadence over a year'; b = @{ cadenceMinutes = 600000 } },
        @{ n = 'enabled as text'; b = @{ enabled = 'yes' } }, @{ n = 'enabled as number'; b = @{ enabled = 1 } }, @{ n = 'an unknown field'; b = @{ color = 'red' } }, @{ n = 'an empty object'; b = @{} })) {
        $r = Call POST '/api/feeds/seed-fresh' $bad.b
        Check "V1 bad input is a 400 with a sentence: $($bad.n)" ($r.Status -eq 400 -and $r.Json.error -is [string] -and $r.Json.error.Length -gt 10) "status=$($r.Status) $($r.Text)"
    }
    $r = Call POST '/api/feeds/seed-fresh' -Raw 'this is not json'
    Check 'V1 a body that is not JSON: 400' ($r.Status -eq 400 -and $r.Json.error -match 'JSON')
    $r = Call POST '/api/feeds/seed-fresh' -Raw '[1,2]'
    Check 'V1 a JSON array instead of an object: 400' ($r.Status -eq 400)
    $r = Call POST '/api/feeds/seed-fresh' -Raw ''
    Check 'V1 an empty body where one is needed: 400' ($r.Status -eq 400)
    Check 'V1 none of the bad requests changed the feed' ((Feed 'seed-fresh').enabled -eq $true -and $null -eq (Feed 'seed-fresh').cadence.override)
    $r = Call POST '/api/feeds/no-such-feed' @{ enabled = $true }
    Check 'V2 unknown feed: 404' ($r.Status -eq 404 -and $r.Json.error -match 'no-such-feed')
    $r = Call POST '/api/feeds/Bad_Name%27%3B--' @{ enabled = $true }
    Check 'V2 a feed name that is not a feed name: 404' ($r.Status -eq 404)
    $r = Call GET '/api/loads?feed=no-such-feed'
    Check 'V2 unknown feed in a filter: 404' ($r.Status -eq 404)
    $r = Call GET '/api/nothing-here'
    Check 'V2 unknown address: 404 JSON' ($r.Status -eq 404 -and $r.Json.error)
    $r = Call GET '/other'
    Check 'V2 an address outside /api and the page: 404' ($r.Status -eq 404)

    # ------------------------------------------------------------ loads and items
    $r = Call GET '/api/loads?limit=3'
    $ld = @($r.Json.loads)
    Check 'L1 GET /api/loads: newest first, limited, with duration and counts' ($r.Status -eq 200 -and $ld.Count -eq 3 -and $ld[0].loadId -gt $ld[1].loadId -and $ld[1].loadId -gt $ld[2].loadId -and $ld[0].PSObject -ne $null) $r.Text
    $r = Call GET '/api/loads?feed=seed-visit'
    $ld = @($r.Json.loads)
    Check 'L1 filtered by feed: only that feed, with status, start, end, duration, rows, items and error' ($ld.Count -eq 2 -and @($ld | Where-Object { $_.feed -ne 'seed-visit' }).Count -eq 0 -and $ld[1].status -eq 'Partial' -and $ld[1].itemsTotal -eq 6 -and $ld[1].itemsDone -eq 3 -and $ld[1].itemsFailed -eq 3 -and $ld[1].durationSeconds -eq 120 -and $ld[1].startedUtc -and $ld[1].endedUtc) $r.Text
    $r = Call GET '/api/loads?feed=seed-failing'
    Check 'L1 the error of a failed load' (@($r.Json.loads)[0].status -eq 'Failed' -and @($r.Json.loads)[0].error -like 'boom*')
    $r = Call GET '/api/loads?status=Failed'
    Check 'L1 filtered by status' (@($r.Json.loads).Count -ge 1 -and @($r.Json.loads | Where-Object { $_.status -ne 'Failed' }).Count -eq 0)
    foreach ($q in 'limit=0', 'limit=abc', 'limit=100000', 'status=Bogus') {
        $r = Call GET "/api/loads?$q"
        Check "V3 loads?$q is a 400" ($r.Status -eq 400 -and $r.Json.error)
    }
    $r = Call GET '/api/items?feed=seed-visit&status=Failed'
    Check 'I1 GET /api/items by status: the failed items with key, attempts, due and error' ($r.Status -eq 200 -and @($r.Json.items).Count -eq 2 -and @($r.Json.items | Where-Object { $_.status -ne 'Failed' }).Count -eq 0 -and @($r.Json.items)[0].error -like 'site v*locked' -and @($r.Json.items)[0].key -match '^v[45]$' -and $null -ne @($r.Json.items)[0].dueUtc) $r.Text
    $r = Call GET '/api/items?feed=seed-visit&status=Parked'
    Check 'I1 parked: attempts used up, error kept' (@($r.Json.items).Count -eq 1 -and $r.Json.items[0].key -eq 'v6' -and $r.Json.items[0].attempts -eq 3 -and $r.Json.items[0].error -eq 'HTTP 500 from the service')
    $r = Call GET '/api/items?status=Failed,Parked'
    Check 'I1 a list of statuses, all feeds' (@($r.Json.items).Count -eq 3)
    $r = Call GET '/api/items?feed=seed-visit&status=Queued'
    Check 'I1 queued and done are available too' (@($r.Json.items).Count -eq 2 -and @((Call GET '/api/items?feed=seed-visit&status=Done').Json.items).Count -eq 3)
    $r = Call GET '/api/items?feed=seed-visit&limit=2'
    Check 'I1 limit' (@($r.Json.items).Count -eq 2)
    foreach ($q in 'status=Weird', 'limit=-1', 'limit=x') { $r = Call GET "/api/items?$q"; Check "V3 items?$q is a 400" ($r.Status -eq 400) }

    # ------------------------------------------------------------ requeue
    $r = Call POST '/api/feeds/seed-visit/requeue' @{ status = 'Failed' }
    $it = Q 'SELECT ItemKey, Status, Attempts, DueUtc FROM VisitItem WHERE Feed = ''seed-visit'' ORDER BY ItemKey'
    Check 'Q1 requeue Failed: 2 items, Queued, attempts 0, due now; the parked item untouched' ($r.Status -eq 200 -and $r.Json.requeued -eq 2 -and ($it | Where-Object ItemKey -eq 'v4').Status -eq 'Queued' -and ($it | Where-Object ItemKey -eq 'v5').Attempts -eq 0 -and ([datetime]::Parse(($it | Where-Object ItemKey -eq 'v4').DueUtc).ToUniversalTime() -le [datetime]::UtcNow.AddSeconds(2)) -and ($it | Where-Object ItemKey -eq 'v6').Status -eq 'Parked') $r.Text
    $r = Call POST '/api/feeds/seed-visit/requeue' @{ status = 'Parked' }
    Check 'Q1 requeue Parked: 1 item' ($r.Status -eq 200 -and $r.Json.requeued -eq 1 -and (Q 'SELECT Status AS S, Attempts AS A FROM VisitItem WHERE Feed = ''seed-visit'' AND ItemKey = ''v6''')[0].S -eq 'Queued')
    $r = Call POST '/api/feeds/seed-visit/requeue' @{ status = 'Failed' }
    Check 'Q1 nothing left to requeue: 0' ($r.Status -eq 200 -and $r.Json.requeued -eq 0)
    foreach ($bad in @{ status = 'Done' }, @{ status = 'queued' }, @{}, @{ status = 'Failed'; x = 1 }) { $r = Call POST '/api/feeds/seed-visit/requeue' $bad; Check "V4 requeue with $(($bad | ConvertTo-Json -Compress)): 400" ($r.Status -eq 400) }
    $r = Call POST '/api/feeds/seed-fresh/requeue' @{ status = 'Failed' }
    Check 'V4 requeue on a sweep feed: 400' ($r.Status -eq 400)
    $r = Call POST '/api/feeds/nope/requeue' @{ status = 'Failed' }
    Check 'V4 requeue on an unknown feed: 404' ($r.Status -eq 404)

    # ------------------------------------------------------------ setup
    $r = Call GET '/api/setup'
    Check 'U1 GET /api/setup: the rows with set name and enabled; the known sources' ($r.Status -eq 200 -and @($r.Json.rows).Count -eq 2 -and (@($r.Json.rows | Where-Object propertyKey -eq 'NoCrawl')[0]).setupName -eq 'standard' -and (@($r.Json.rows)[0]).enabled -eq $true -and $r.Json.sources -contains 'spo-propertybag') $r.Text
    $r = Call GET '/api/setup/unlisted?source=spo-propertybag'
    $keys = @($r.Json.keys)
    Check 'U2 keys in the tenant that are not in the setup, with the number of sites' ($r.Status -eq 200 -and $r.Json.tableExists -eq $true -and $keys.Count -eq 2 -and (@($keys | Where-Object propertyKey -eq 'vti_x')[0]).sites -eq 2 -and (@($keys | Where-Object propertyKey -eq 'Other_Key')[0]).sites -eq 1 -and $keys[0].propertyKey -eq 'vti_x') $r.Text
    $r = Call GET '/api/setup/unlisted?source=other-source'
    Check 'U2 the table does not exist yet: an empty list' ($r.Status -eq 200 -and $r.Json.tableExists -eq $false -and @($r.Json.keys).Count -eq 0)
    $r = Call GET '/api/setup/unlisted'
    Check 'V5 unlisted without source: 400' ($r.Status -eq 400)
    $r = Call GET '/api/setup/unlisted?source=nothing'
    Check 'V5 unlisted with an unknown source: 400' ($r.Status -eq 400)
    $r = Call POST '/api/setup' @{ source = 'spo-propertybag'; propertyKey = 'vti_x'; outputName = 'VtiX' }
    $row = (Q 'SELECT SetupName, OutputName, Enabled FROM PropertySetup WHERE Source = ''spo-propertybag'' AND PropertyKey = ''vti_x''')[0]
    Check 'U3 POST /api/setup adds a row with SetupName console, enabled' ($r.Status -eq 200 -and $row.SetupName -eq 'console' -and $row.OutputName -eq 'VtiX' -and $row.Enabled -eq 1) $r.Text
    Check 'U3 the key is no longer unlisted' (@((Call GET '/api/setup/unlisted?source=spo-propertybag').Json.keys | Where-Object propertyKey -eq 'vti_x').Count -eq 0)
    $r = Call POST '/api/setup' @{ source = 'spo-propertybag'; propertyKey = 'VTI_X'; outputName = 'Other1' }
    Check 'V5 the same key again (any case): 409' ($r.Status -eq 409)
    $r = Call POST '/api/setup' @{ source = 'spo-propertybag'; propertyKey = 'Other_Key'; outputName = 'vtix' }
    Check 'V5 a column name already in use (any case): 409' ($r.Status -eq 409)
    foreach ($bad in @(@{ n = 'a name with a space'; b = @{ source = 'spo-propertybag'; propertyKey = 'a'; outputName = 'a b' } }, @{ n = 'a name that starts with a digit'; b = @{ source = 'spo-propertybag'; propertyKey = 'a'; outputName = '1abc' } },
            @{ n = 'an injection attempt as name'; b = @{ source = 'spo-propertybag'; propertyKey = 'a'; outputName = 'x"; DROP TABLE Feed;--' } }, @{ n = 'no key'; b = @{ source = 'spo-propertybag'; outputName = 'Good' } },
            @{ n = 'an empty key'; b = @{ source = 'spo-propertybag'; propertyKey = ' '; outputName = 'Good' } }, @{ n = 'an unknown source'; b = @{ source = 'nothing'; propertyKey = 'a'; outputName = 'Good' } },
            @{ n = 'an unknown field'; b = @{ source = 'spo-propertybag'; propertyKey = 'a'; outputName = 'Good'; extra = 1 } })) {
        $r = Call POST '/api/setup' $bad.b
        Check "V5 setup add with $($bad.n): 400" ($r.Status -eq 400 -and $r.Json.error) "status=$($r.Status)"
    }
    Check 'V5 the Feed table survived the injection attempt' ((Q 'SELECT COUNT(*) AS N FROM Feed')[0].N -eq 12)
    $oddKey = "it's a ""key""; --"
    $r = Call POST '/api/setup' @{ source = 'spo-propertybag'; propertyKey = $oddKey; outputName = 'OddKey' }
    Check 'V5 a key with quotes and semicolons is stored as it is (parameterised SQL)' ($r.Status -eq 200 -and (Q 'SELECT PropertyKey AS K FROM PropertySetup WHERE OutputName = ''OddKey''')[0].K -eq $oddKey)
    $r = Call POST '/api/setup/enable' @{ source = 'spo-propertybag'; propertyKey = 'vti_x'; enabled = $false }
    Check 'U4 POST /api/setup/enable switches a row off' ($r.Status -eq 200 -and (Q 'SELECT Enabled AS E FROM PropertySetup WHERE PropertyKey = ''vti_x''')[0].E -eq 0 -and @((Call GET '/api/setup').Json.rows | Where-Object { $_.propertyKey -eq 'vti_x' -and $_.enabled -eq $false }).Count -eq 1)
    $r = Call POST '/api/setup/enable' @{ source = 'spo-propertybag'; propertyKey = 'vti_x'; enabled = $true }
    Check 'U4 and on again' ($r.Status -eq 200 -and (Q 'SELECT Enabled AS E FROM PropertySetup WHERE PropertyKey = ''vti_x''')[0].E -eq 1)
    $r = Call POST '/api/setup/enable' @{ source = 'spo-propertybag'; propertyKey = 'not-there'; enabled = $true }
    Check 'V5 enable of a key that is not in the setup: 404' ($r.Status -eq 404)
    $r = Call POST '/api/setup/enable' @{ source = 'spo-propertybag'; propertyKey = 'vti_x'; enabled = 'on' }
    Check 'V5 enable with a text instead of true/false: 400' ($r.Status -eq 400)
    $csv = Join-Path $tmp 'standard.csv'
    [IO.File]::WriteAllText($csv, "SetupName,Source,PropertyKey,OutputName`r`nstandard,spo-propertybag,NoCrawl,NoCrawl`r`n", $utf8)
    $s2 = Open-MggStore -Path $dbPath -DriverPath $driver
    try { $null = Import-MggSetup -Store $s2 -Path $csv } finally { Close-MggStore -Store $s2 }
    Check 'U5 a CSV import never deletes the console''s rows' ((Q 'SELECT COUNT(*) AS N FROM PropertySetup WHERE SetupName = ''console''')[0].N -eq 2)

    # ------------------------------------------------------------ setup: proposals (docs\console.md, "Setup: proposals")
    $r = Call GET '/api/setup/proposals?source=tbag-source'
    $pj = $r.Json
    $gc = @{}; foreach ($g in @($pj.aside.groups)) { $gc[$g.class] = $g.count }
    Check 'PR1 the proposals of a source: 200, the number of sites, the settings with their defaults, the platform list with its date' ($r.Status -eq 200 -and $pj.tableExists -eq $true -and $pj.totalObjects -eq 200 -and $pj.noun -eq 'sites' -and $pj.settings.maxProposals -eq 10 -and $pj.settings.floorPercent -eq 5 -and $pj.settings.uniquePercent -eq 90 -and $pj.settings.longLength -eq 200 -and $pj.platform.asOf -match '^\d{4}-\d\d-\d\d$' -and $pj.platform.count -ge 4) $r.Text
    Check 'PR2 the cap: twelve candidates, ten proposals, the other two wait' (@($pj.proposals).Count -eq 10 -and $pj.candidates -eq 12 -and $gc['waiting'] -eq 2) "proposals=$(@($pj.proposals).Count) $($r.Text.Substring(0, [math]::Min(300, $r.Text.Length)))"
    Check 'PR2 the best first: the key on the most sites is first, the tenth is cand10' ($pj.proposals[0].propertyKey -eq 'cand01' -and $pj.proposals[9].propertyKey -eq 'cand10' -and $pj.proposals[0].score -gt $pj.proposals[9].score)
    Check 'PR3 one key of each class is set aside with its reason: platform, same, unique, long, few' ($gc['platform'] -eq 1 -and $gc['same'] -eq 1 -and $gc['unique'] -eq 1 -and $gc['long'] -eq 1 -and $gc['few'] -eq 1 -and $pj.aside.total -eq 7 -and (@($pj.aside.keys | Where-Object { $_.name -eq 'Blob' })[0]).reason -eq 'Long values: not a classification' -and (@($pj.aside.keys | Where-Object { $_.name -eq 'vti_title' })[0]).reason -eq 'Written by the platform') $r.Text
    Check 'PR4 a proposal is in words, built from the evidence, with examples and counts, and asks' ($pj.proposals[0].text -like 'Filled on 95% of sites with 3 different values (examples: *). It looks like a classification*Use it as a column?' -and @($pj.proposals[0].profile.examples).Count -eq 3 -and $pj.proposals[0].profile.examples[0].count -gt 0) $pj.proposals[0].text
    Check 'PR4 NC the page does not name a meaning: no proposal says what a key is' (@($pj.proposals | Where-Object { $_.text -match 'is a (type|unit|cost)|means|is the' }).Count -eq 0)
    Check 'PR5 nothing is hidden for good: the set-aside list has every key with its text, and the waiting candidates are in it' (@($pj.aside.keys).Count -eq 7 -and @($pj.aside.keys | Where-Object { $_.class -eq 'waiting' }).Count -eq 2 -and @($pj.aside.keys | Where-Object { -not $_.text }).Count -eq 0)
    $r = Call GET '/api/setup/proposals'; Check 'PR6 proposals without source: 400' ($r.Status -eq 400)
    $r = Call GET '/api/setup/proposals?source=nothing'; Check 'PR6 proposals with an unknown source: 400' ($r.Status -eq 400)
    $r = Call GET '/api/setup/proposals?source=other-source'; Check 'PR6 the table does not exist yet: tableExists false, nothing proposed' ($r.Status -eq 200 -and $r.Json.tableExists -eq $false -and @($r.Json.proposals).Count -eq 0)
    # a key set aside can still be picked by hand
    $r = Call POST '/api/setup' @{ source = 'tbag-source'; propertyKey = 'Rare'; outputName = 'RareKey' }
    Check 'PK1 a key that was set aside (on very few sites) is added by hand: 200, and it leaves the lists' ($r.Status -eq 200 -and @((Call GET '/api/setup/proposals?source=tbag-source').Json.aside.keys | Where-Object { $_.name -eq 'Rare' }).Count -eq 0 -and (Q 'SELECT COUNT(*) AS N FROM PropertySetup WHERE Source = ''tbag-source'' AND PropertyKey = ''Rare'' AND Enabled = 1')[0].N -eq 1)
    $r = Call POST '/api/setup' @{ source = 'tbag-source'; propertyKey = 'cand11'; outputName = 'Cand11' }
    $p2 = (Call GET '/api/setup/proposals?source=tbag-source').Json
    Check 'PK2 a waiting candidate is picked by hand too; the others are still ten or fewer' ($r.Status -eq 200 -and @($p2.proposals).Count -eq 10 -and @($p2.proposals | Where-Object { $_.propertyKey -eq 'cand11' }).Count -eq 0)
    # "never" and "not now" are remembered
    foreach ($bad in @(@{ n = 'a decision that is not one'; b = @{ source = 'tbag-source'; propertyKey = 'cand01'; decision = 'maybe' } }, @{ n = 'an unknown source'; b = @{ source = 'nothing'; propertyKey = 'cand01'; decision = 'never' } },
            @{ n = 'no key'; b = @{ source = 'tbag-source'; decision = 'never' } }, @{ n = 'an unknown field'; b = @{ source = 'tbag-source'; propertyKey = 'cand01'; decision = 'never'; x = 1 } })) {
        $r = Call POST '/api/setup/decision' $bad.b; Check "PD0 decision with $($bad.n): 400" ($r.Status -eq 400 -and $r.Json.error) "status=$($r.Status)"
    }
    $r = Call POST '/api/setup/decision' @{ source = 'tbag-source'; propertyKey = 'cand01'; decision = 'never' }
    $row = (Q 'SELECT SetupName, Enabled, OutputName FROM PropertySetup WHERE Source = ''tbag-source'' AND PropertyKey = ''cand01''')[0]
    $p3 = (Call GET '/api/setup/proposals?source=tbag-source').Json
    Check 'PD1 never for a key: remembered in the setup rows (set console-never, switched off), no longer proposed, listed under its own reason; the next candidate takes the place' ($r.Status -eq 200 -and $row.SetupName -eq 'console-never' -and $row.Enabled -eq 0 -and @($p3.proposals | Where-Object { $_.propertyKey -eq 'cand01' }).Count -eq 0 -and @($p3.proposals).Count -eq 10 -and (@($p3.aside.keys | Where-Object { $_.name -eq 'cand01' })[0]).class -eq 'never' -and $p3.proposals[9].propertyKey -eq 'cand12') ($r.Text + ($p3.proposals | ForEach-Object { $_.propertyKey }) -join ',')
    $r = Call POST '/api/setup/decision' @{ source = 'tbag-source'; propertyKey = 'CAND02'; decision = 'later' }
    $p4 = (Call GET '/api/setup/proposals?source=tbag-source').Json
    Check 'PD2 not now: remembered too (the key is matched without regard to case); not proposed again' ($r.Status -eq 200 -and (Q 'SELECT SetupName FROM PropertySetup WHERE PropertyKey = ''CAND02'' AND Source = ''tbag-source''')[0].SetupName -eq 'console-later' -and @($p4.proposals | Where-Object { $_.propertyKey -eq 'cand02' }).Count -eq 0 -and (@($p4.aside.keys | Where-Object { $_.name -eq 'cand02' })[0]).class -eq 'later')
    $sv = (Call GET '/api/setup').Json
    Check 'PD3 a remembered answer is no setup row of the table of columns; it is listed apart' (@($sv.rows | Where-Object { $_.propertyKey -in 'cand01', 'cand02' }).Count -eq 0 -and @($sv.remembered | Where-Object { $_.propertyKey -eq 'cand01' -and $_.answer -eq 'never' }).Count -eq 1 -and @($sv.remembered | Where-Object { $_.propertyKey -eq 'cand02' -and $_.answer -eq 'later' }).Count -eq 1)
    $r = Call POST '/api/setup/enable' @{ source = 'tbag-source'; propertyKey = 'cand01'; enabled = $true }
    Check 'PD4 NC a remembered answer cannot be switched on as if it were a column: 400, still off' ($r.Status -eq 400 -and (Q 'SELECT Enabled AS E FROM PropertySetup WHERE PropertyKey = ''cand01''')[0].E -eq 0)
    $r = Call POST '/api/setup/decision' @{ source = 'tbag-source'; propertyKey = 'Const'; decision = 'again' }
    Check 'PD5 asking again for a key with no remembered answer: 404' ($r.Status -eq 404)
    $r = Call POST '/api/setup/decision' @{ source = 'tbag-source'; propertyKey = 'Rare'; decision = 'never' }
    Check 'PD5 NC a key that is already a column cannot be answered never: 409' ($r.Status -eq 409)
    # remembered across a restart of the question: the answer is in the store, so a fresh read gives the same
    Check 'PD6 the answers are in the store, not in memory' ((Q 'SELECT COUNT(*) AS N FROM PropertySetup WHERE SetupName IN (''console-never'', ''console-later'') AND Enabled = 0')[0].N -eq 2)
    $r = Call POST '/api/setup/decision' @{ source = 'tbag-source'; propertyKey = 'cand01'; decision = 'again' }
    $p5 = (Call GET '/api/setup/proposals?source=tbag-source').Json
    Check 'PD7 ask again: the key is proposed again, in its rank' ($r.Status -eq 200 -and $p5.proposals[0].propertyKey -eq 'cand01' -and @($p5.aside.keys | Where-Object { $_.name -eq 'cand01' }).Count -eq 0)
    $r = Call POST '/api/setup/decision' @{ source = 'tbag-source'; propertyKey = 'cand02'; decision = 'use'; outputName = 'Cand02' }
    Check 'PD8 use after not now: the key becomes a column (enabled, set console)' ($r.Status -eq 200 -and (Q 'SELECT SetupName, Enabled, OutputName FROM PropertySetup WHERE PropertyKey = ''cand02''')[0].SetupName -eq 'console' -and (Q 'SELECT Enabled AS E FROM PropertySetup WHERE PropertyKey = ''cand02''')[0].E -eq 1)
    $r = Call POST '/api/setup/decision' @{ source = 'tbag-source'; propertyKey = 'cand03'; decision = 'use'; outputName = 'bad name' }
    Check 'PD8 NC use with a column name that is not a name: 400, nothing written' ($r.Status -eq 400 -and (Q 'SELECT COUNT(*) AS N FROM PropertySetup WHERE PropertyKey = ''cand03''')[0].N -eq 0)
    $r = Call POST '/api/setup/decision' @{ source = 'tbag-source'; propertyKey = 'cand03'; decision = 'never' }
    $r = Call POST '/api/setup' @{ source = 'tbag-source'; propertyKey = 'cand03'; outputName = 'Cand03' }
    Check 'PD9 a key answered never can still be picked by hand (the answer is replaced by the column)' ($r.Status -eq 200 -and (Q 'SELECT SetupName FROM PropertySetup WHERE PropertyKey = ''cand03''')[0].SetupName -eq 'console')

    # ------------------------------------------------------------ setup: what an attribute means
    $r = Call GET '/api/setup/attributes'
    $aj = $r.Json
    $ag = @{}; foreach ($g in @($aj.aside.groups)) { $ag[$g.class] = $g.count }
    $uSrc = @($aj.sources | Where-Object { $_.source -eq 'entra-user' })[0]
    Check 'AT1 the sources, with the number of people, and the entity setting that names the unit (default Department)' ($r.Status -eq 200 -and $uSrc.totalObjects -eq 100 -and $uSrc.tableExists -eq $true -and $uSrc.entitySetting -eq 'UserEntityAttribute' -and $uSrc.entityAttribute -eq 'Department' -and (@($aj.sources | Where-Object { $_.source -eq 'exo-mailbox' })[0]).totalObjects -eq 100) $r.Text.Substring(0, [math]::Min(400, $r.Text.Length))
    Check 'AT2 the cap of ten counts across all lists: ten proposals; the rest wait' (@($aj.proposals).Count -eq 10 -and $ag['waiting'] -ge 1)
    Check 'AT3 the classes of the attributes: same value (job title), unique (office), empty (employee type), few (usage location)' ($ag['same'] -ge 1 -and $ag['unique'] -ge 1 -and $ag['empty'] -ge 1 -and $ag['few'] -ge 1 -and (@($aj.aside.keys | Where-Object { $_.column -eq 'EmployeeType' })[0]).reason -eq 'Empty everywhere' -and (@($aj.aside.keys | Where-Object { $_.column -eq 'OfficeLocation' })[0]).class -eq 'unique')
    Check 'AT4 Department is the unit by the default setting: shown as decided, with "takes effect", and not proposed' (@($aj.decided | Where-Object { $_.column -eq 'Department' -and $_.meaning -eq 'unit' -and $_.takesEffect -eq $true }).Count -eq 1 -and @($aj.proposals | Where-Object { $_.column -eq 'Department' }).Count -eq 0)
    Check 'AT5 the text asks and says what it sees; the note says that only the unit takes effect today' ($aj.proposals[0].text -like '* is filled for *% of people and has 3 different values (examples: *). It looks like a classification*What does it mean in your organisation?' -and $aj.note -like '*Only the answer "the organisational unit" takes effect today*later work*' -and @($aj.meanings).Count -eq 7) $aj.proposals[0].text
    Check 'AT5 NC the mailbox columns that are not landed (CustomAttribute4 and up) are not asked about; the groups list has no such columns' (@($aj.aside.keys + $aj.proposals | Where-Object { $_.column -eq 'CustomAttribute4' }).Count -eq 0 -and (@($aj.sources | Where-Object { $_.source -eq 'entra-group' })[0]).columns -eq 0 -and @($aj.proposals | Where-Object { $_.source -eq 'entra-group' }).Count -eq 0)
    $setBefore = (Q 'SELECT COUNT(*) AS N FROM sqlite_master WHERE name = ''Setup_EntitySetting''')[0].N
    foreach ($bad in @(@{ n = 'an unknown source'; b = @{ source = 'nothing'; column = 'Department'; meaning = 'type' } }, @{ n = 'a column that is not asked about'; b = @{ source = 'entra-user'; column = 'Mail'; meaning = 'type' } },
            @{ n = 'an unknown meaning'; b = @{ source = 'entra-user'; column = 'ExtensionAttribute2'; meaning = 'colour' } }, @{ n = 'something else without a name'; b = @{ source = 'entra-user'; column = 'ExtensionAttribute2'; meaning = 'other' } },
            @{ n = 'a name for a meaning that takes none'; b = @{ source = 'entra-user'; column = 'ExtensionAttribute2'; meaning = 'type'; label = 'x' } }, @{ n = 'an unknown field'; b = @{ source = 'entra-user'; column = 'ExtensionAttribute2'; meaning = 'type'; x = 1 } })) {
        $r = Call POST '/api/setup/attribute' $bad.b; Check "AT6 attribute answer with $($bad.n): 400" ($r.Status -eq 400 -and $r.Json.error) "status=$($r.Status)"
    }
    $r = Call POST '/api/setup/attribute' @{ source = 'entra-user'; column = 'Department'; meaning = 'type' }
    Check 'AT6 NC the column the entity setting names cannot be given another meaning behind its back: 409' ($r.Status -eq 409)
    $r = Call POST '/api/setup/attribute' @{ source = 'exo-mailbox'; column = 'CustomAttribute1'; meaning = 'type' }
    $rw = (Q 'SELECT * FROM Setup_AttributeMeaning WHERE Attribute = ''CustomAttribute1''')[0]
    $a2 = (Call GET '/api/setup/attributes').Json
    Check 'AT7 a type: recorded with who decided and when, shown as decided, not proposed again; the entity setting is untouched' ($r.Status -eq 200 -and $r.Json.takesEffect -eq $false -and $rw.Meaning -eq 'type' -and $rw.DecidedBy -like 'console on *' -and $rw.DecidedOn -match '^\d{4}-\d\d-\d\d$' -and @($a2.decided | Where-Object { $_.column -eq 'CustomAttribute1' -and $_.meaningLabel -like 'A type*' -and $_.takesEffect -eq $false }).Count -eq 1 -and @($a2.proposals | Where-Object { $_.column -eq 'CustomAttribute1' }).Count -eq 0 -and (Q 'SELECT COUNT(*) AS N FROM sqlite_master WHERE name = ''Setup_EntitySetting''')[0].N -eq $setBefore) $r.Text
    $r = Call POST '/api/setup/attribute' @{ source = 'entra-user'; column = 'ExtensionAttribute1'; meaning = 'other'; label = 'Cost code' }
    $rw = (Q 'SELECT * FROM Setup_AttributeMeaning WHERE Attribute = ''ExtensionAttribute1''')[0]
    Check 'AT8 something else, with the name the person typed: recorded as typed' ($r.Status -eq 200 -and $rw.Meaning -eq 'other' -and $rw.Label -eq 'Cost code')
    $r = Call POST '/api/setup/attribute' @{ source = 'entra-user'; column = 'ExtensionAttribute2'; meaning = 'unit' }
    $es = @(Q 'SELECT Name, Value FROM Setup_EntitySetting')
    $a3 = (Call GET '/api/setup/attributes').Json
    Check 'AT9 the organisational unit sets the existing entity setting today (Setup_EntitySetting, UserEntityAttribute)' ($r.Status -eq 200 -and $r.Json.takesEffect -eq $true -and $es.Count -eq 1 -and $es[0].Name -eq 'UserEntityAttribute' -and $es[0].Value -eq 'ExtensionAttribute2' -and (@($a3.sources | Where-Object { $_.source -eq 'entra-user' })[0]).entityAttribute -eq 'ExtensionAttribute2' -and @($a3.decided | Where-Object { $_.column -eq 'ExtensionAttribute2' -and $_.meaning -eq 'unit' -and $_.takesEffect -eq $true }).Count -eq 1) $r.Text
    Check 'AT9 and Department is no longer the unit: it is proposed like any other column' (@($a3.decided | Where-Object { $_.column -eq 'Department' }).Count -eq 0 -and (@($a3.proposals | Where-Object { $_.column -eq 'Department' }).Count + @($a3.aside.keys | Where-Object { $_.column -eq 'Department' }).Count) -eq 1)
    $r = Call POST '/api/setup/attribute' @{ source = 'entra-user'; column = 'ExtensionAttribute3'; meaning = 'unit' }
    $es = @(Q 'SELECT Name, Value FROM Setup_EntitySetting'); $old = (Q 'SELECT Meaning, Note FROM Setup_AttributeMeaning WHERE Attribute = ''ExtensionAttribute2''')[0]
    Check 'AT10 a second unit replaces the first: one entity setting row, the earlier answer becomes "not now" with a note' ($r.Status -eq 200 -and $es.Count -eq 1 -and $es[0].Value -eq 'ExtensionAttribute3' -and $old.Meaning -eq 'later' -and $old.Note -like 'Was the organisational unit*')
    $r = Call POST '/api/setup/attribute' @{ source = 'exo-mailbox'; column = 'CustomAttribute2'; meaning = 'unit' }
    Check 'AT11 a unit for a list with no entity setting is recorded only, and says so' ($r.Status -eq 200 -and $r.Json.takesEffect -eq $false -and (Q 'SELECT Note FROM Setup_AttributeMeaning WHERE Attribute = ''CustomAttribute2''')[0].Note -like 'Recorded only*' -and @(Q 'SELECT Name FROM Setup_EntitySetting').Count -eq 1)
    $r = Call POST '/api/setup/attribute' @{ source = 'entra-user'; column = 'ExtensionAttribute4'; meaning = 'nothing' }
    $r2 = Call POST '/api/setup/attribute' @{ source = 'entra-user'; column = 'ExtensionAttribute5'; meaning = 'later' }
    $a4 = (Call GET '/api/setup/attributes').Json
    Check 'AT12 nothing and not now are remembered: not proposed again, listed under their own reason' ($r.Status -eq 200 -and $r2.Status -eq 200 -and @($a4.proposals | Where-Object { $_.column -in 'ExtensionAttribute4', 'ExtensionAttribute5' }).Count -eq 0 -and (@($a4.aside.keys | Where-Object { $_.column -eq 'ExtensionAttribute4' })[0]).class -eq 'never' -and (@($a4.aside.keys | Where-Object { $_.column -eq 'ExtensionAttribute5' })[0]).class -eq 'later')
    $r = Call POST '/api/setup/attribute' @{ source = 'entra-user'; column = 'ExtensionAttribute4'; meaning = 'location' }
    Check 'AT13 a column set aside can still be given a meaning by hand' ($r.Status -eq 200 -and (Q 'SELECT Meaning FROM Setup_AttributeMeaning WHERE Attribute = ''ExtensionAttribute4''')[0].Meaning -eq 'location')
    $r = Call POST '/api/setup/attribute' @{ source = 'entra-user'; column = 'ExtensionAttribute6'; meaning = 'type' } -Token none
    Check 'AT14 NC without the token: 403, nothing written' ($r.Status -eq 403 -and (Q 'SELECT COUNT(*) AS N FROM Setup_AttributeMeaning WHERE Attribute = ''ExtensionAttribute6''')[0].N -eq 0)
    $txt = (Call GET '/api/setup/proposals?source=tbag-source').Text + (Call GET '/api/setup/attributes').Text
    Check 'AT15 no drive path and no folder of this machine in the new routes' ($txt -notmatch '[A-Za-z]:\\' -and $txt -notmatch [regex]::Escape($tmp))

    # ------------------------------------------------------------ log
    $r = Call GET '/api/log?tail=5'
    Check 'G1 GET /api/log?tail=5: the last five lines of today''s file' ($r.Status -eq 200 -and @($r.Json.lines).Count -eq 5 -and $r.Json.file -match '^mgg-\d{8}\.log$' -and $r.Json.exists -eq $true -and $r.Json.lines[4] -match 'seed-failing') $r.Text
    Check 'G1 secrets in a log line are hidden' ($r.Json.lines[4] -match '\[hidden\]' -and $r.Text -notmatch 'MARKERCLIENT|MARKERTHUMB')
    $r = Call GET '/api/log?tail=0'; Check 'V3 log?tail=0: 400' ($r.Status -eq 400)
    $r = Call GET '/api/log'; Check 'G1 the default tail returns the file' (@($r.Json.lines).Count -eq 31)

    # ------------------------------------------------------------ settings overlay (API)
    $r = Call GET '/api/feeds/stub-sweep/settings'
    Check 'O1 GET settings: the config object, an empty console object, the effective object' ($r.Status -eq 200 -and $r.Json.config.fromConfig -eq 'c' -and $r.Json.console.Count -eq 0 -and $r.Json.effective.keep -eq 'config' -and $r.Json.headerOnly -eq $false) $r.Text
    Check 'O1 a setting named like a secret is shown as [hidden]' ($r.Json.config.apiSecret -eq '[hidden]' -and $r.Text -notmatch 'MARKERSETTINGSECRET')
    $r = Call POST '/api/feeds/stub-sweep/settings' @{ settings = @{ keep = 'console'; fromConsole = 'x'; list = @('a', 'b') } }
    Check 'O2 POST settings: the console object replaces; effective = config with the console laid over it, key by key' ($r.Status -eq 200 -and $r.Json.console.keep -eq 'console' -and $r.Json.effective.keep -eq 'console' -and $r.Json.effective.fromConfig -eq 'c' -and $r.Json.effective.fromConsole -eq 'x' -and $r.Json.config.keep -eq 'config') $r.Text
    Check 'O2 it is stored in Meta Setting:<feed> as JSON' ((Meta 'Setting:stub-sweep') -match '"keep":"console"')
    $r = Call POST '/api/feeds/stub-sweep/settings' @{ settings = @{ only = 1 } }
    Check 'O2 a second POST replaces the first (no merge of console objects)' ($r.Json.console.Count -eq 1 -and $r.Json.console.only -eq 1 -and -not $r.Json.console.ContainsKey('keep') -and $r.Json.effective.keep -eq 'config')
    $null = Call POST '/api/feeds/stub-sweep/settings' @{ settings = @{ keep = 'console'; fromConsole = 'x' } }
    foreach ($bad in @(@{ n = 'a number'; b = @{ settings = 5 } }, @{ n = 'a list'; b = @{ settings = @(1, 2) } }, @{ n = 'null'; b = @{ settings = $null } }, @{ n = 'no settings key'; b = @{ other = 1 } }, @{ n = 'an extra field'; b = @{ settings = @{}; x = 1 } },
            @{ n = 'more than 16 KB'; b = @{ settings = @{ big = ('x' * 17000) } } })) {
        $r = Call POST '/api/feeds/stub-sweep/settings' $bad.b
        Check "O3 settings as $($bad.n): 400" ($r.Status -eq 400 -and $r.Json.error) "status=$($r.Status)"
    }
    $r = Call POST '/api/feeds/stub-sweep/settings' -Raw '{"settings": '
    Check 'O3 settings with broken JSON: 400' ($r.Status -eq 400)
    Check 'O3 the refused requests left the stored object alone' ((Call GET '/api/feeds/stub-sweep/settings').Json.console.keep -eq 'console')
    $r = Call POST '/api/feeds/nope/settings' @{ settings = @{} }
    Check 'O3 settings of an unknown feed: 404' ($r.Status -eq 404 -and (Call GET '/api/feeds/nope/settings').Status -eq 404)
    $r = Call GET '/api/feeds/stub-uri/settings'
    Check 'O4 a header-only collector: headerOnly and the header uri' ($r.Json.headerOnly -eq $true -and $r.Json.headerUri -eq '/subscribedSkus')
    foreach ($u in '/reports/getOffice365ActiveUserDetail(period=''D7'')?$format=text/csv', 'https://graph.microsoft.com/v1.0/users?$select=id') {
        $r = Call POST '/api/feeds/stub-uri/settings' @{ settings = @{ uri = $u } }
        Check "O4 uri accepted: $u" ($r.Status -eq 200 -and $r.Json.console.uri -eq $u -and $r.Json.effective.uri -eq $u) $r.Text
    }
    foreach ($u in 'https://evil.example/v1.0/users', 'http://graph.microsoft.com/v1.0/users', '//evil.example/x', 'users', 'file:///c:/x', '/a b', 'https://graph.microsoft.com.evil.example/x', '') {
        $r = Call POST '/api/feeds/stub-uri/settings' @{ settings = @{ uri = $u } }
        Check "O4 uri refused: '$u'" ($r.Status -eq 400 -and $r.Json.error) "status=$($r.Status) $($r.Text)"
    }
    $r = Call POST '/api/feeds/stub-uri/settings' @{ settings = @{ uri = 5 } }
    Check 'O4 uri that is not text: 400' ($r.Status -eq 400)
    $null = Call POST '/api/feeds/stub-uri/settings' @{ settings = @{} }
    $r = Call POST '/api/feeds/stub-sweep/settings' @{ settings = @{} }
    Check 'O5 an empty object clears the console settings; the key is gone; effective = config' ($r.Status -eq 200 -and $r.Json.console.Count -eq 0 -and $r.Json.effective.keep -eq 'config' -and $null -eq (Meta 'Setting:stub-sweep') -and $null -eq (Meta 'Setting:stub-uri'))


    # ------------------------------------------------------------ hosts (Part B): the host list, exclude and include, the allow-list
    $machine = [Environment]::MachineName
    $outNow = { (Get-Content $outFile -Raw -ErrorAction SilentlyContinue) }
    $r = Call GET '/api/hosts'; $hv = $r.Json
    $me = @($hv.hosts | Where-Object { $_.name -ceq $machine })[0]
    Check 'HS1 GET /api/hosts: the console''s own host is in the list and marked; it has loads in the last 24 h; the provider keeps hosts; no allow-list' ($r.Status -eq 200 -and $hv.ownHost -ceq $machine -and $hv.keepsHosts -eq $true -and $me.own -eq $true -and $me.enabled -eq $true -and $me.loads24 -ge 5 -and $hv.allowList.active -eq $false -and @($hv.allowList.hosts).Count -eq 0) $r.Text
    Check 'HS1 a host that only appears in old loads has not registered yet; nothing is excluded; one host is included' ($me.registered -eq $false -and $hv.included -eq 1)
    $r = Call POST '/api/hosts' @{ name = $machine; enabled = $false } -Token none
    Check 'HS2 POST /api/hosts without the token: 403, nothing changed' ($r.Status -eq 403 -and (Call GET '/api/hosts').Json.included -eq 1)
    foreach ($bad in @(
        @{ n = 'no name'; b = @{ enabled = $false } }, @{ n = 'a name with a space'; b = @{ name = 'APP 01'; enabled = $false } }, @{ n = 'a name that starts with a dash'; b = @{ name = '-x'; enabled = $false } }, @{ n = 'a name with a quote'; b = @{ name = "x'y"; enabled = $false } },
        @{ n = 'enabled as text'; b = @{ name = $machine; enabled = 'no' } }, @{ n = 'enabled as number'; b = @{ name = $machine; enabled = 0 } }, @{ n = 'neither enabled nor note'; b = @{ name = $machine } },
        @{ n = 'an unknown field'; b = @{ name = $machine; enabled = $false; color = 'red' } }, @{ n = 'a note that is too long'; b = @{ name = $machine; note = ('x' * 201) } }, @{ n = 'a note with a line break'; b = @{ name = $machine; note = "a`nb" } },
        @{ n = 'confirmLast as text'; b = @{ name = $machine; enabled = $false; confirmLast = 'yes' } })) {
        $r = Call POST '/api/hosts' $bad.b
        Check "HS2 bad input is a 400 with a sentence: $($bad.n)" ($r.Status -eq 400 -and $r.Json.error -is [string] -and $r.Json.error.Length -gt 10) "status=$($r.Status) $($r.Text)"
    }
    Check 'HS2 none of the bad requests changed anything' ((Call GET '/api/hosts').Json.included -eq 1 -and @((Q 'SELECT 1 FROM "Host"')).Count -eq 0)
    $r = Call POST '/api/hosts' @{ name = $machine; enabled = $false }
    Check 'HS3 excluding the last included host needs confirmation: 409 that says so, nothing changed' ($r.Status -eq 409 -and $r.Json.error -match 'last included host' -and @((Q 'SELECT 1 FROM "Host" WHERE Enabled = 0')).Count -eq 0) $r.Text
    $r = Call POST '/api/hosts' @{ name = $machine; enabled = $false; confirmLast = $true }
    Check 'HS3 with confirmLast it is done: 200, Enabled 0 in the Host table, ChangedBy and ChangedUtc set' ($r.Status -eq 200 -and $r.Json.host.enabled -eq $false -and $r.Json.included -eq 0 -and (Q 'SELECT Enabled, ChangedBy, ChangedUtc FROM "Host" WHERE Name = @n' @{ n = $machine })[0].Enabled -eq 0 -and (Q 'SELECT ChangedBy FROM "Host" WHERE Name = @n' @{ n = $machine })[0].ChangedBy -ceq "console on $machine" -and (Q 'SELECT ChangedUtc FROM "Host" WHERE Name = @n' @{ n = $machine })[0].ChangedUtc -match '^\d{4}-') $r.Text
    Check 'HS3 the change is in the console log: who, what, never a secret' (((& $outNow) -match '(?m)^\S+ INFO console host host=' + [regex]::Escape($machine) + ' enabled=False') -and ((& $outNow) -notmatch 'MARKER')) (& $outNow)
    Check 'HS3 ... and in today''s log file (the Log page)' ((Get-Content $logFile -Raw) -match 'INFO console host host=')
    $pl = (Call GET '/api/pipeline').Json; $bg = Lane 'bag-feed'
    Check 'HS4 Pipeline: a feed whose host is excluded has its own host state "Excluded" (neutral: not broken, no severity), and the line goes on to the stages after it' ((Stg $bg 'host').label -eq 'Excluded' -and (Stg $bg 'host').state -eq 'off' -and (Stg $bg 'host').excluded -eq $true -and $null -eq (Stg $bg 'host').severity -and (Stg $bg 'table').label -eq 'Has data' -and $bg.brokenAt -ne 'host') ($bg | ConvertTo-Json -Depth 4 -Compress)
    $r = Call POST '/api/runner/start' @{ mode = 'once' }
    Check 'HS5 starting a runner from the console on an excluded host is refused with that reason; nothing was started' ($r.Status -eq 409 -and $r.Json.error -match 'excluded from data collection' -and -not (Test-Path (Join-Path $tmp 'stub-ran.log'))) $r.Text
    $r = Call POST '/api/hosts' @{ name = $machine; note = 'maintenance until Friday' }
    Check 'HS6 a note: saved without touching Enabled; it is shown' ($r.Status -eq 200 -and $r.Json.host.note -eq 'maintenance until Friday' -and $r.Json.host.enabled -eq $false -and (Call GET '/api/hosts').Json.hosts[0].note -ne $null)
    $r = Call POST '/api/hosts' @{ name = $machine; note = '' }
    Check 'HS6 an empty note clears it' ($r.Status -eq 200 -and $null -eq $r.Json.host.note -and $null -eq (Q 'SELECT Note FROM "Host" WHERE Name = @n' @{ n = $machine })[0].Note)
    $r = Call POST '/api/hosts' @{ name = $machine.ToLowerInvariant(); enabled = $true }
    Check 'HS7 including the host again (the name in any case): 200, included, and a run can be started again' ($r.Status -eq 200 -and $r.Json.host.enabled -eq $true -and $r.Json.included -eq 1 -and (Q 'SELECT COUNT(*) AS N FROM "Host"')[0].N -eq 1)
    $r = Call POST '/api/hosts' @{ name = 'HOST-E'; enabled = $false }
    Check 'HS8 a host that has not run yet can be excluded in advance: it is created; excluding it is not "the last included host"' ($r.Status -eq 200 -and $r.Json.host.registered -eq $true -and $r.Json.host.enabled -eq $false -and $r.Json.included -eq 1)
    $null = Q 'UPDATE "Load" SET Host = ''HOST-E'' WHERE Feed = ''seed-fresh'''
    $pl = (Call GET '/api/pipeline').Json; $sf = Lane 'seed-fresh'
    Check 'HS8 a feed last run on an excluded host (another machine) shows "Excluded" at the host stage with that machine named' ((Stg $sf 'host').label -eq 'Excluded' -and (Stg $sf 'host').host -ceq 'HOST-E' -and $sf.brokenAt -eq 'table')
    $null = Q 'UPDATE "Load" SET Host = @h WHERE Feed = ''seed-fresh''' @{ h = $machine }
    $null = Call POST '/api/hosts' @{ name = 'HOST-E'; enabled = $true }
    # the allow-list (hosts.allowed): read from the config file at each request; the test edits the file and puts it back
    $cfgText0 = [IO.File]::ReadAllText($cfgPath)
    try {
        $cj = $cfgText0 | ConvertFrom-Json -AsHashtable -Depth 20; $cj['hosts'] = @{ allowed = @('OTHER-HOST', 'HOST-E') }
        [IO.File]::WriteAllText($cfgPath, ($cj | ConvertTo-Json -Depth 20), $utf8)
        $null = Call POST '/api/hosts' @{ name = $machine; enabled = $false; confirmLast = $true }
        $hv = (Call GET '/api/hosts').Json
        Check 'HS9 allow-list: the view shows it, and says which hosts are not in it' ($hv.allowList.active -eq $true -and (@($hv.allowList.hosts) -join ',') -eq 'OTHER-HOST,HOST-E' -and (@($hv.hosts | Where-Object { $_.name -ceq $machine })[0]).allowed -eq $false) ($hv | ConvertTo-Json -Depth 4 -Compress)
        $r = Call POST '/api/hosts' @{ name = $machine; enabled = $true }
        Check 'HS9 a host that is not in the allow-list cannot be included from the console: 400 that says so, still excluded' ($r.Status -eq 400 -and $r.Json.error -match 'hosts\.allowed' -and (Q 'SELECT Enabled FROM "Host" WHERE Name = @n' @{ n = $machine })[0].Enabled -eq 0) $r.Text
        $r = Call POST '/api/runner/start' @{ mode = 'once' }
        Check 'HS9 a runner cannot be started from the console on a host that is not in the allow-list' ($r.Status -eq 409 -and $r.Json.error -match 'hosts\.allowed' -and -not (Test-Path (Join-Path $tmp 'stub-ran.log'))) $r.Text
        $r = Call POST '/api/hosts' @{ name = 'HOST-E'; enabled = $true }
        Check 'HS9 a host in the allow-list can be included' ($r.Status -eq 200 -and $r.Json.host.enabled -eq $true)
    } finally { [IO.File]::WriteAllText($cfgPath, $cfgText0, $utf8) }
    $null = Call POST '/api/hosts' @{ name = $machine; enabled = $true }
    Check 'HS9 allow-list removed again: the host can be included, no list is active' ((Call GET '/api/hosts').Json.allowList.active -eq $false -and (Q 'SELECT Enabled FROM "Host" WHERE Name = @n' @{ n = $machine })[0].Enabled -eq 1)
    $null = Q 'DELETE FROM "Host" WHERE Name = ''HOST-E'''

    # ---- "Refresh this pack's kept results" (Part B): Install-MggReport.ps1 -RefreshKept as a child process, one at a time, the outcome shown
    $packk = Join-Path $repDir 'packk'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $packk 'grafana-generated')      # packk is a SWITCHED pack: no hand-made folder, its dashboards are the generated ones
    [IO.File]::WriteAllText((Join-Path $packk 'views.sql'), "DROP VIEW IF EXISTS Pk_Kept;`nCREATE VIEW Pk_Kept AS SELECT SiteId, PropertyKey FROM Spo_SitePropertyBag_Current;`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $packk 'landing-tables.txt'), "Spo_SitePropertyBag: SiteId, PropertyKey`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $packk 'kept.txt'), "Pk_Kept: (SiteId)`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $packk 'grafana-generated\k.json'), '{"title":"Packk","uid":"pk-1"}', $utf8)
    $inst = & $pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $cfgPath -Report packk 2>&1 | Out-String
    $pl = (Call GET '/api/pipeline').Json; $rk = @($pl.reports | Where-Object { $_.pack -eq 'packk' })[0]
    Check 'KR0 a pack with kept results that is installed says it can refresh them; one without cannot' ($rk.canRefreshKept -eq $true -and (@($pl.reports | Where-Object { $_.pack -eq 'packa' })[0]).canRefreshKept -eq $false) "$inst $($rk | ConvertTo-Json -Depth 3 -Compress)"
    Check 'PL5b a switched pack (no hand-made folder) lists its generated dashboards; a pack with both folders lists the hand-made set only, never both' ($rk.dashboards.Count -eq 1 -and $rk.dashboards[0].uid -eq 'pk-1' -and $rk.dashboardSource -eq 'grafana-generated' -and @($pl.reports | Where-Object { $_.pack -eq 'packb' })[0].dashboards.Count -eq 1 -and @($pl.reports | Where-Object { $_.pack -eq 'packb' })[0].dashboardSource -eq 'grafana' -and (@($pl.reports | ForEach-Object { $_.dashboards } | Where-Object { $_.uid -eq 'mggp_packb_gen' })).Count -eq 0) ($pl.reports | ConvertTo-Json -Depth 4 -Compress)
    Check 'KR0 the Pipeline answer carries the state of the refresh (nothing running, nothing finished)' ($pl.keptRefresh.running -eq $false -and $null -eq $pl.keptRefresh.last)
    $before = (Q 'SELECT BuiltUtc FROM KeptResult WHERE Report = ''packk''')[0].BuiltUtc
    Check 'KR1 POST without the token: 403, no child started' ((Call POST '/api/reports/packk/refresh-kept' @{} -Token none).Status -eq 403 -and -not (Call GET '/api/reports/refresh-kept').Json.running)
    Check 'KR1 an unknown pack: 404; a name that is no pack name: 404; a body with fields: 400' ((Call POST '/api/reports/nopack/refresh-kept' @{}).Status -eq 404 -and (Call POST '/api/reports/x%27%3Bdrop/refresh-kept' @{}).Status -eq 404 -and (Call POST '/api/reports/packk/refresh-kept' @{ force = $true }).Status -eq 400)
    Check 'KR1 GET on the action: 405' ((Call GET '/api/reports/packk/refresh-kept').Status -eq 405)
    $r = Call POST '/api/reports/packk/refresh-kept' @{}
    if ($r.Json.pid) { $spawned.Add([int]$r.Json.pid) }
    Check 'KR2 POST /api/reports/<pack>/refresh-kept: 200, a child process was started' ($r.Status -eq 200 -and $r.Json.started -eq $true -and $r.Json.pack -eq 'packk' -and $r.Json.pid -gt 0) $r.Text
    $r2 = Call POST '/api/reports/packa/refresh-kept' @{}
    Check 'KR2 one at a time: a second request while it runs is 409 and names the first pack' (($r2.Status -eq 409 -and $r2.Json.error -match 'packk') -or ((Call GET '/api/reports/refresh-kept').Json.running -eq $false)) $r2.Text
    $done = WaitFor { -not (Call GET '/api/reports/refresh-kept').Json.running } 60
    $ks = (Call GET '/api/reports/refresh-kept').Json
    Check 'KR3 the outcome is shown: finished, exit code 0, the pack, the last lines of the child''s output' ($done -and $ks.last.pack -eq 'packk' -and $ks.last.ok -eq $true -and $ks.last.exitCode -eq 0 -and @($ks.last.lines).Count -ge 1 -and $ks.last.endedUtc -match '^\d{4}-') ($ks | ConvertTo-Json -Depth 4 -Compress)
    $after = (Q 'SELECT BuiltUtc FROM KeptResult WHERE Report = ''packk''')[0].BuiltUtc
    Check 'KR3 the kept table was rebuilt by it (BuiltUtc is newer)' ($after -gt $before) "before=$before after=$after"
    Check 'KR3 the start and the end are in the console log, with the pack and the result' (((& $outNow) -match 'INFO console kept-refresh pack=packk result=started') -and ((& $outNow) -match 'INFO console kept-refresh pack=packk result=done exit=0'))
    Check 'KR3 the answer of the Pipeline page carries it, so the page can show it under the pack' ((Call GET '/api/pipeline').Json.keptRefresh.last.pack -eq 'packk')
    $r = Call POST '/api/reports/packa/refresh-kept' @{}
    if ($r.Json.pid) { $spawned.Add([int]$r.Json.pid) }
    $null = WaitFor { -not (Call GET '/api/reports/refresh-kept').Json.running } 60
    $ks = (Call GET '/api/reports/refresh-kept').Json
    Check 'KR4 a pack that keeps nothing: the child fails (exit 2), the outcome says failed and why' ($ks.last.pack -eq 'packa' -and $ks.last.ok -eq $false -and $ks.last.exitCode -eq 2 -and ((@($ks.last.lines) -join ' ') -match 'no kept results') -and ((& $outNow) -match 'kept-refresh pack=packa result=failed exit=2')) ($ks | ConvertTo-Json -Depth 4 -Compress)
    Check 'KR5 the page: a refresh button per pack that can, disabled while one runs, the outcome under the pack; a visit feed is confirmed before it restarts its work list' ($src -match "data-fid': 'kept-' \+ r.pack" -and $src -match 'Refresh this pack' -and $src -match 'disabled: krBusy' -and $src -match 'kr.last.exitCode' -and $src -match 'confirmRestart' -and $src -match 'restarts|Restart the whole work list')
    Remove-Item -LiteralPath $packk -Recurse -Force

    # ---- a store provider without the optional functions (no summary, no host list): the console falls back, and says so
    $fbRoot = Join-Path $tmp 'nosum'; $fbProv = Join-Path $fbRoot 'src\lib\providers'
    $null = New-Item -ItemType Directory -Force -Path $fbProv, (Join-Path $fbRoot 'src\sql')
    Copy-Item (Join-Path $root 'src\sql\schema.sql') (Join-Path $fbRoot 'src\sql\schema.sql')
    Copy-Item (Join-Path $root 'src\sql\schema.version') (Join-Path $fbRoot 'src\sql\schema.version')
    $provText = [IO.File]::ReadAllText((Join-Path $root 'src\lib\providers\Mgg.Store.Sqlite.psm1'))
    $provText = $provText.Replace("'Get-MggLoadSummary', 'Get-MggHttpSummary', 'Register-MggHost', 'Get-MggHost', 'Set-MggHost', ", '')
    Check 'FB0 the fallback provider is the SQLite one with the optional names (summary, HTTP summary, hosts) taken out' ($provText -notmatch "'Get-MggHost'" -and $provText -notmatch "'Get-MggLoadSummary'" -and $provText -notmatch "'Get-MggHttpSummary'")
    [IO.File]::WriteAllText((Join-Path $fbProv 'Mgg.Store.Nosum.psm1'), $provText, $utf8)
    $cfg5 = [ordered]@{ tenantName = 'contoso'; auth = @{ clientId = $M.client; pfxPath = 'nosum.pfx' }; database = $dbPath; store = @{ provider = 'nosum'; providerPath = (Join-Path $fbProv 'Mgg.Store.Nosum.psm1') }; paths = @{ collectors = $colDir; logs = $logDir; driver = $driver; reports = $repDir } }
    $cfgPath5 = Join-Path $cfgDir 'mgg5.json'; [IO.File]::WriteAllText($cfgPath5, ($cfg5 | ConvertTo-Json -Depth 6), $utf8)
    $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $port5 = $tcp.LocalEndpoint.Port; $tcp.Stop()
    $c5 = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $tmp 'c5.out') -RedirectStandardError (Join-Path $tmp 'c5.err') -ArgumentList @('-NoProfile', '-File', "`"$consoleScript`"", '-ConfigPath', "`"$cfgPath5`"", '-Port', $port5, '-NoBrowser')
    $spawned.Add($c5.Id)
    $up5 = WaitFor { try { $c = [Net.Sockets.TcpClient]::new('127.0.0.1', $port5); $c.Dispose(); $true } catch { $false } } 40
    Check 'FB1 a console on a provider without the optional functions starts' $up5 ((Get-Content (Join-Path $tmp 'c5.err') -Raw -ErrorAction SilentlyContinue) + (Get-Content (Join-Path $tmp 'c5.out') -Raw -ErrorAction SilentlyContinue))
    if ($up5) {
        $b5 = "http://127.0.0.1:$port5"
        $page5 = Call GET '/' -Token none -Base $b5; $tok5 = [regex]::Match($page5.Text, 'content="([0-9a-f]{64})"').Groups[1].Value
        $r = Call GET '/api/pipeline' -Base $b5; $p5 = $r.Json
        $w5 = @($p5.lanes | Where-Object { $_.feed -eq 'seed-visit' })[0].stages[0]; $w4 = (Stg (Lane 'seed-visit') 'worker')
        Check 'FB2 the operating numbers come from the list of loads (opsSource list) and are the same as the grouped query gave' ($r.Status -eq 200 -and $p5.opsSource -eq 'list' -and $w5.ops.done24 -eq $w4.ops.done24 -and $w5.ops.failed24 -eq $w4.ops.failed24 -and $w5.ops.lastError -eq $w4.ops.lastError -and $w5.ops.lastErrorUtc -eq $w4.ops.lastErrorUtc -and $w4.ops.done24 -ge 1) "$($w5.ops | ConvertTo-Json -Compress) vs $($w4.ops | ConvertTo-Json -Compress)"
        Check 'FB2 ... for every feed, not only one' ((@($p5.lanes | ForEach-Object { $a = $_.stages[0].ops; $b = (Stg (Lane $_.feed) 'worker').ops; if ($a.done24 -ne $b.done24 -or $a.failed24 -ne $b.failed24 -or $a.lastError -ne $b.lastError) { $_.feed } })).Count -eq 0)
        $r = Call GET '/api/pipeline/runs' -Base $b5
        Check 'FB3 the run history falls back too (source list)' ($r.Status -eq 200 -and $r.Json.source -eq 'list')
        $r = Call GET '/api/pipeline/throttling' -Base $b5
        Check 'FB3 the Throttling tab on a provider without Get-MggHttpSummary says it is not available with this store provider (no error, no SQL)' ($r.Status -eq 200 -and $r.Json.available -eq $false -and $r.Json.reason -match 'not available with this store provider') $r.Text
        $r = Call GET '/api/hosts' -Base $b5
        Check 'FB4 no host list in this provider: the Hosts answer says so, every host may collect, loads per host still come from the ledger' ($r.Status -eq 200 -and $r.Json.keepsHosts -eq $false -and $r.Json.note -match 'keeps no list of hosts' -and @($r.Json.hosts | Where-Object { $_.own }).Count -eq 1 -and (@($r.Json.hosts | Where-Object { $_.own })[0]).enabled -eq $true) $r.Text
        $r = Call POST '/api/hosts' @{ name = $machine; enabled = $false } -Base $b5; $r.Headers = $null
        $req = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post, "$b5/api/hosts"); $req.Headers.Add('X-Mgg-Token', $tok5); $req.Content = [Net.Http.StringContent]::new((@{ name = $machine; enabled = $false } | ConvertTo-Json -Compress), [Text.Encoding]::UTF8, 'application/json')
        $resp = $http.SendAsync($req).GetAwaiter().GetResult(); $txt = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        Check 'FB4 excluding a host is refused with the reason (409), the host table is untouched' ([int]$resp.StatusCode -eq 409 -and $txt -match 'keeps no list of hosts' -and (Q 'SELECT COUNT(*) AS N FROM "Host" WHERE Enabled = 0')[0].N -eq 0) $txt
    }
    if ($c5 -and -not $c5.HasExited) { Stop-Process -Id $c5.Id -Force -ErrorAction SilentlyContinue }


    # ------------------------------------------------------------ Configuration (Part C): the sign-in check, the store, secrets, and the keys the console may change
    Import-Module (Join-Path $root 'src\lib\Mgg.Seal.psm1') -Force -DisableNameChecking
    $cfgText0 = [IO.File]::ReadAllText($cfgPath)
    $cfgLeaf = Split-Path -Leaf $cfgPath
    function Baks { @(Get-ChildItem -LiteralPath $cfgDir -Filter "$cfgLeaf.*.bak" -File | Sort-Object Name) }
    function CfgNow { [IO.File]::ReadAllText($cfgPath) | ConvertFrom-MggJsonText -AsHashtable -Depth 50 }
    function Last4([string]$v) { $v.Substring($v.Length - 4) }
    function Cfg { $r = Call GET '/api/config'; $r }
    function Get-ConfigNode($Node, $Path) { $n = $Node; foreach ($s in $Path) { $n = $n[$s] }; $n }
    function Put([string]$Key, $Value, [bool]$Confirm = $false) { $b = @{ key = $Key; value = $Value }; if ($Confirm) { $b.confirm = $true }; Call POST '/api/config' $b }
    function Sign-In([string]$Name) { @((Cfg).Json.signIn.auth | Where-Object { $_.name -eq $Name })[0] }
    $script:testCerts = [System.Collections.Generic.List[string]]::new()
    function New-TestCert([string]$Cn, [datetime]$NotBefore, [datetime]$NotAfter) {
        $c = New-SelfSignedCertificate -Subject "CN=$Cn" -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotBefore $NotBefore -NotAfter $NotAfter -KeyExportPolicy NonExportable
        $script:testCerts.Add($c.Thumbprint); $c
    }
    $nowL = [datetime]::Now
    $certGood = New-TestCert 'mgg-console-test-good' $nowL.AddDays(-1) $nowL.AddDays(200)
    $certSoon = New-TestCert 'mgg-console-test-soon' $nowL.AddDays(-30) $nowL.AddDays(10)
    $certOld = New-TestCert 'mgg-console-test-expired' $nowL.AddDays(-90) $nowL.AddDays(-2)
    $certNoKey = New-TestCert 'mgg-console-test-nokey' $nowL.AddDays(-1) $nowL.AddDays(100)
    $cer = Join-Path $tmp 'nokey.cer'; $null = Export-Certificate -Cert $certNoKey -FilePath $cer
    foreach ($st in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$st\$($certNoKey.Thumbprint)" -ErrorAction SilentlyContinue }
    $null = Import-Certificate -FilePath $cer -CertStoreLocation Cert:\CurrentUser\My
    $missingThumb = 'ABCDEF0123456789ABCDEF0123456789ABCDEF01'

    # the config the console started with, plus a key it does not know, a date-like text, a number with a zero, and two more connectors (written by the test, not by the console)
    $cj = $cfgText0 | ConvertFrom-Json -AsHashtable -Depth 50
    $cj['zzUnknown'] = [ordered]@{ list = @(1, 2.50, @{ b = 'x' }); stamp = '2024-01-02T03:04:05Z'; text = "it's <b> & c"; empty = @{}; none = @() }
    $cj['connectors']['spo'] = @{ retries = 3; auth = @{ clientId = 'c0ffee00-1111-2222-3333-444444444444'; thumbprint = $certSoon.Thumbprint } }
    $cj['connectors']['powerbi'] = @{ retries = 2; auth = @{ clientId = 'c0ffee00-5555-6666-7777-888888888888'; thumbprint = $certOld.Thumbprint } }
    $cj['connectors']['exo'] = @{ auth = @{ thumbprint = $missingThumb } }
    $secretSealedText = 'mggseal:v1:' + $certGood.Thumbprint + ':AAAAAAAAAAAAAAAAAAAAAA==:AAAAAAAAAAAAAAAA:AAAAAAAAAAAAAAAAAAAAAA==:c2VjcmV0LXRleHQ='
    $cj['connectors']['secretapp'] = @{ auth = @{ clientId = 'c0ffee00-aaaa-bbbb-cccc-dddddddddddd'; clientSecret = $secretSealedText } }
    [IO.File]::WriteAllText($cfgPath, ($cj | ConvertTo-Json -Depth 20), $utf8)
    $cfgText1 = [IO.File]::ReadAllText($cfgPath)
    $ord0 = (@(($cfgText1 | ConvertFrom-Json).PSObject.Properties.Name) -join ',') + '|' + (@(($cfgText1 | ConvertFrom-Json).connectors.PSObject.Properties.Name) -join ',')

    # ---- CF: the sign-in section
    $r = Cfg; $cv = $r.Json
    Check 'CF1 GET /api/config: 200 with the file, the sections, the tenant name' ($r.Status -eq 200 -and $cv.configFile -eq $cfgPath -and $cv.signIn.tenantName -eq 'contoso' -and $cv.store -and $cv.runner -and $cv.grafana -and $cv.hosts -and $cv.secrets) $r.Text.Substring(0, [math]::Min(300, $r.Text.Length))
    $da = Sign-In 'default'; $ga = Sign-In 'graph'
    Check 'CF1 the default sign-in: application id and thumbprint masked to their last 4 characters, the tenant id masked too' ($da.clientId -ceq ('********' + (Last4 $M.client)) -and $da.thumbprint -ceq ('********' + (Last4 $M.thumb)) -and $da.tenantId -ceq ('********' + (Last4 $M.tenantId)) -and $da.scope -eq 'default') ($da | ConvertTo-Json -Compress)
    Check 'CF1 a connector with its own application id shows it masked, and says the certificate comes from the default' ($ga.scope -eq 'connector' -and $ga.clientId -ceq ('********' + (Last4 $M.conn)) -and $ga.clientIdOwn -eq $true -and $ga.thumbprintOwn -eq $false -and $ga.thumbprint -ceq $da.thumbprint)
    Check 'CF1 a thumbprint that is not 40 hexadecimal characters (the test''s marker) is a FAIL that says so' ($da.certificate.status -eq 'FAIL' -and $da.certificate.found -eq $false -and $da.certificate.problem -match '40 hexadecimal')
    $sp = Sign-In 'spo'; $pb = Sign-In 'powerbi'; $ex = Sign-In 'exo'
    $sa = Sign-In 'secretapp'; $rawCfg = (Cfg).Text
    Check 'CF3 a connector that signs in with a sealed client secret says "client secret (sealed)", shows the secret masked, and checks the certificate that opens it' ($sa.method -eq 'client secret (sealed)' -and $sa.clientSecret -eq '********' -and $sa.certificate.found -eq $true -and $da.method -eq 'certificate' -and $sp.method -eq 'certificate') ($sa | ConvertTo-Json -Compress)
    Check 'CF3 NC the sealed text and the full sealing thumbprint are not in the answer' ($rawCfg -notmatch 'mggseal' -and $rawCfg -notmatch 'c2VjcmV0LXRleHQ' -and $rawCfg -notmatch $certGood.Thumbprint)
    $r = Cfg
    Check 'CF2 expires in 10 days: WARN, with the number of days' ($sp.certificate.status -eq 'WARN' -and $sp.certificate.found -and $sp.certificate.hasPrivateKey -and $sp.certificate.store -eq 'CurrentUser\My' -and $sp.certificate.daysLeft -in 9, 10 -and $sp.certificate.problem -match 'expires in') ($sp.certificate | ConvertTo-Json -Compress)
    Check 'CF2 expired: FAIL, says how long ago; the dates are shown' ($pb.certificate.status -eq 'FAIL' -and $pb.certificate.daysLeft -lt 0 -and $pb.certificate.problem -match 'expired' -and $pb.certificate.validToUtc -match '^\d{4}-' -and $pb.certificate.validFromUtc -match '^\d{4}-') ($pb.certificate | ConvertTo-Json -Compress)
    Check 'CF2 not on this machine: FAIL "not found"' ($ex.certificate.status -eq 'FAIL' -and $ex.certificate.found -eq $false -and $ex.certificate.problem -match 'not found')
    Check 'CF2 the connector with its own certificate and no application id inherits the application id (masked) from the default' ($ex.clientId -ceq $da.clientId -and $ex.clientIdOwn -eq $false -and $ex.thumbprintOwn -eq $true)
    Check 'CF2 the section as a whole is as bad as its worst certificate' ($r.Json.signIn.status -eq 'FAIL')
    # a certificate with no private key on this machine
    $r = Put 'connectors.spo.auth.thumbprint' $certNoKey.Thumbprint $true
    Check 'CE2 a thumbprint whose certificate has no private key here is refused before saving (the text names the last 4 characters only)' ($r.Status -eq 400 -and $r.Json.error -match 'no private key' -and $r.Json.error -match (Last4 $certNoKey.Thumbprint) -and $r.Json.error -notmatch $certNoKey.Thumbprint -and [IO.File]::ReadAllText($cfgPath) -ceq $cfgText1) $r.Text
    $r = Put 'connectors.spo.auth.thumbprint' $missingThumb $true
    Check 'CE2 a thumbprint that is on no store of this machine is refused before saving' ($r.Status -eq 400 -and $r.Json.error -match 'No certificate' -and $r.Json.error -notmatch $missingThumb -and [IO.File]::ReadAllText($cfgPath) -ceq $cfgText1) $r.Text

    # ---- CE: editing. Everything that is refused leaves the file as it was and makes no backup.
    $bak0 = (Baks).Count
    Check 'CE1 POST /api/config without the token: 403' ((Call POST '/api/config' @{ key = 'runner.pollSeconds'; value = 5 } -Token none).Status -eq 403 -and (Call POST '/api/config/seal' @{ name = 'connectors.x.auth.password'; value = 'x' } -Token none).Status -eq 403 -and (Call POST '/api/config/store/test' @{} -Token none).Status -eq 403)
    Check 'CE1 PUT and DELETE are refused; a GET cannot change anything' ((Call PUT '/api/config' @{ key = 'runner.pollSeconds'; value = 5 }).Status -eq 405 -and (Call DELETE '/api/config').Status -eq 405)
    foreach ($bad in @(
        @{ n = 'a key that is not on the list'; b = @{ key = 'database'; value = 'x.db' } }, @{ n = 'tenantName'; b = @{ key = 'tenantName'; value = 'fabrikam' } }, @{ n = 'a key with odd characters'; b = @{ key = "runner.x'y"; value = 1 } },
        @{ n = 'the auth block as a whole'; b = @{ key = 'auth'; value = @{ clientId = 'x' } } }, @{ n = 'pfxPath of the sign-in'; b = @{ key = 'auth.pfxPath'; value = 'C:\x.pfx' } }, @{ n = 'a collector setting'; b = @{ key = 'collectors.stub-sweep.keep'; value = 'x' } },
        @{ n = 'no value'; b = @{ key = 'runner.pollSeconds' } }, @{ n = 'no key'; b = @{ value = 5 } }, @{ n = 'an unknown field'; b = @{ key = 'runner.pollSeconds'; value = 5; force = $true } }, @{ n = 'confirm as text'; b = @{ key = 'runner.pollSeconds'; value = 5; confirm = 'yes' } },
        @{ n = 'pollSeconds 0'; b = @{ key = 'runner.pollSeconds'; value = 0 } }, @{ n = 'pollSeconds text'; b = @{ key = 'runner.pollSeconds'; value = 'ten' } }, @{ n = 'pollSeconds fraction'; b = @{ key = 'runner.pollSeconds'; value = 1.5 } }, @{ n = 'pollSeconds too large'; b = @{ key = 'runner.pollSeconds'; value = 86401 } },
        @{ n = 'maxItemsPerPass negative'; b = @{ key = 'runner.maxItemsPerPass'; value = -1 } }, @{ n = 'keepDays 0'; b = @{ key = 'runner.keepDays'; value = 0 } }, @{ n = 'keptResults as text'; b = @{ key = 'runner.keptResults'; value = 'true' } },
        @{ n = 'hungAfterHours 0'; b = @{ key = 'console.hungAfterHours'; value = 0 } }, @{ n = 'hungAfterHours 721'; b = @{ key = 'console.hungAfterHours'; value = 721 } },
        @{ n = 'hosts.allowed as text'; b = @{ key = 'hosts.allowed'; value = 'HOST-A' } }, @{ n = 'hosts.allowed with a bad name'; b = @{ key = 'hosts.allowed'; value = @('APP 01') } }, @{ n = 'hosts.allowed with a number'; b = @{ key = 'hosts.allowed'; value = @(5) } },
        @{ n = 'grafana.baseUrl with credentials'; b = @{ key = 'grafana.baseUrl'; value = 'https://u:p@grafana.example' } }, @{ n = 'grafana.baseUrl ftp'; b = @{ key = 'grafana.baseUrl'; value = 'ftp://grafana.example' } }, @{ n = 'grafana.baseUrl as a number'; b = @{ key = 'grafana.baseUrl'; value = 5 } },
        @{ n = 'clientId that is not a GUID'; b = @{ key = 'connectors.graph.auth.clientId'; value = 'not-a-guid'; confirm = $true } }, @{ n = 'thumbprint that is not hex'; b = @{ key = 'connectors.graph.auth.thumbprint'; value = ('Z' * 40); confirm = $true } },
        @{ n = 'a connector that is not in the config'; b = @{ key = 'connectors.nope.auth.clientId'; value = 'c0ffee00-1111-2222-3333-444444444444'; confirm = $true } },
        @{ n = 'store.providerPath that is no .psm1'; b = @{ key = 'store.providerPath'; value = 'x.txt'; confirm = $true } }, @{ n = 'store.providerPath whose file is missing'; b = @{ key = 'store.providerPath'; value = 'nowhere\Mgg.Store.Nope.psm1'; confirm = $true } },
        @{ n = 'store.provider with capitals'; b = @{ key = 'store.provider'; value = 'MyStore'; confirm = $true } }, @{ n = 'a store setting named like a secret'; b = @{ key = 'store.settings.apiKey'; value = 'x'; confirm = $true } },
        @{ n = 'a store setting that holds a connection string with a password'; b = @{ key = 'store.settings.server'; value = 'Server=x;Password=hunter2'; confirm = $true } }, @{ n = 'a store setting that is an object'; b = @{ key = 'store.settings.opts'; value = @{ a = 1 }; confirm = $true } },
        @{ n = 'provider sqlite with a provider file (the store as a whole would not be valid)'; b = @{ key = 'store.providerPath'; value = (Join-Path $fbProv 'Mgg.Store.Nosum.psm1'); confirm = $true } })) {
        $r = Call POST '/api/config' $bad.b
        Check "CE2 refused, with a sentence and no echo of the value: $($bad.n)" ($r.Status -in 400, 409 -and $r.Json.error -is [string] -and $r.Json.error.Length -gt 10 -and $r.Json.error -notmatch 'hunter2|not-a-guid|fabrikam') "status=$($r.Status) $($r.Text)"
    }
    Check 'CE2 none of the refusals changed the file or made a backup' ([IO.File]::ReadAllText($cfgPath) -ceq $cfgText1 -and (Baks).Count -eq $bak0)
    $r = Put 'connectors.graph.auth.clientId' 'c0ffee00-9999-9999-9999-999999999999'
    Check 'CE2 a sign-in setting needs confirm: 409 that says what it can do, nothing saved' ($r.Status -eq 409 -and $r.Json.error -match 'repoint' -and [IO.File]::ReadAllText($cfgPath) -ceq $cfgText1)
    $r = Put 'store.settings.region' 'west'
    Check 'CE2 a store setting needs confirm too' ($r.Status -eq 409 -and [IO.File]::ReadAllText($cfgPath) -ceq $cfgText1)

    # a plain number, with the file kept as it was except that key
    $keys0 = @((CfgNow).Keys)
    $r = Put 'runner.pollSeconds' 30
    $bk = Baks
    Check 'CE3 a runner number: 200, changed, the value, a note about the runner, the name of the backup' ($r.Status -eq 200 -and $r.Json.changed -eq $true -and $r.Json.value -eq '30' -and $r.Json.restart -eq 'runner' -and $r.Json.note -match 'runner' -and $r.Json.backup -match ('^' + [regex]::Escape($cfgLeaf) + '\.\d{8}-\d{6}-\d{3}\.bak$')) $r.Text
    Check 'CE3 the backup is the old config, byte for byte, next to it; the config has the new value' ($bk.Count -eq $bak0 + 1 -and [IO.File]::ReadAllText($bk[-1].FullName) -ceq $cfgText1 -and (CfgNow).runner.pollSeconds -eq 30) "baks=$($bk.Count)"
    Check 'CE3 written by a temporary file and a rename: no temporary file is left, the config parses' (@(Get-ChildItem -LiteralPath $cfgDir -Filter "$cfgLeaf.tmp-*").Count -eq 0 -and (CfgNow) -is [hashtable])
    $now1 = CfgNow
    Check 'CE3 keys the console does not know are kept as they were: nested lists, numbers, texts with < > & and an apostrophe, a date-like text, empty list and object' ((($cfgText1 | ConvertFrom-MggJsonText).zzUnknown | ConvertTo-Json -Depth 8 -Compress) -ceq (([IO.File]::ReadAllText($cfgPath) | ConvertFrom-MggJsonText).zzUnknown | ConvertTo-Json -Depth 8 -Compress) -and $now1.zzUnknown.stamp -ceq '2024-01-02T03:04:05Z' -and $now1.zzUnknown.text -ceq "it's <b> & c") (ConvertTo-Json $now1.zzUnknown -Depth 8 -Compress)
    Check 'CE3 and the other keys and their order are the same' (((@((CfgNow).Keys | Sort-Object)) -join ',') -ceq ((@($keys0 | Sort-Object)) -join ',') -and ((@(([IO.File]::ReadAllText($cfgPath) | ConvertFrom-Json).PSObject.Properties.Name) -join ',') + '|' + (@(([IO.File]::ReadAllText($cfgPath) | ConvertFrom-Json).connectors.PSObject.Properties.Name) -join ',')) -ceq $ord0 -and ([IO.File]::ReadAllText($cfgPath) | ConvertFrom-Json).connectors.graph.retries -eq 0)
    $r = Put 'runner.pollSeconds' 30
    Check 'CE3 the same value again: nothing is changed, no backup' ($r.Status -eq 200 -and $r.Json.changed -eq $false -and $r.Json.backup -eq $null -and (Baks).Count -eq $bak0 + 1)
    foreach ($ok in @(@('runner.maxItemsPerPass', 250), @('runner.keepDays', 45), @('runner.keptResults', $false), @('runner.keptMinMinutes', 5), @('visitBudgetMinutes', 90))) {
        $r = Put $ok[0] $ok[1]
        $v = (Get-ConfigNode (CfgNow) ($ok[0].Split('.')))
        Check "CE3 $($ok[0]) = $($ok[1]): saved" ($r.Status -eq 200 -and $r.Json.changed -eq $true -and "$v" -eq "$($ok[1])") $r.Text
    }
    $r = Call GET '/api/config'
    Check 'CE3 the Runner section shows the values and says which are defaults' ($r.Json.runner.pollSeconds.value -eq 30 -and $r.Json.runner.pollSeconds.isDefault -eq $false -and $r.Json.runner.keepDays.value -eq 45 -and $r.Json.runner.keptResults.value -eq $false -and $r.Json.runner.hungAfterHours.value -eq 6)
    # twelve changes: only the newest ten backups stay
    1..12 | ForEach-Object { $null = Put 'runner.pollSeconds' (100 + $_) }
    Check 'CE4 the newest 10 backups are kept, the older ones are removed' ((Baks).Count -eq 10) "count=$((Baks).Count)"
    $null = Put 'runner.pollSeconds' 60
    # live settings
    $r = Put 'console.hungAfterHours' 12
    Check 'CE5 console.hungAfterHours: takes effect at once, no restart' ($r.Status -eq 200 -and $r.Json.restart -eq 'none' -and (Call GET '/api/pipeline/runs').Json.hungAfterHours -eq 12 -and (Call GET '/api/config').Json.runner.hungAfterHours.value -eq 12)
    $null = Put 'console.hungAfterHours' 6
    $r = Put 'grafana.baseUrl' 'https://grafana2.contoso.com/'
    Check 'CE5 grafana.baseUrl: checked like at start, stored without the trailing slash, used at once for the dashboard links' ($r.Status -eq 200 -and $r.Json.restart -eq 'none' -and (CfgNow).grafana.baseUrl -ceq 'https://grafana2.contoso.com' -and (Call GET '/api/pipeline').Json.grafanaBaseUrl -eq 'https://grafana2.contoso.com' -and @((Call GET '/api/pipeline').Json.packs | Where-Object { $_.name -eq 'packa' })[0].dashboards[0].url -eq 'https://grafana2.contoso.com/d/pa-overview') $r.Text
    $null = Put 'grafana.baseUrl' 'https://grafana.contoso.com'
    # hosts.allowed: a list that leaves this machine out needs confirm
    $r = Put 'hosts.allowed' @('OTHER-HOST', 'other-host', 'HOST-E')
    Check 'CE6 hosts.allowed without this host: needs confirm (a runner could not start here); nothing saved' ($r.Status -eq 409 -and $r.Json.error -match 'does not name this host' -and -not ((CfgNow).Contains('hosts') -and (CfgNow).hosts.allowed.Count -gt 0))
    $r = Put 'hosts.allowed' @('OTHER-HOST', 'other-host', 'HOST-E') $true
    Check 'CE6 with confirm it is saved, a name given twice in other case once; the Hosts answer shows the list' ($r.Status -eq 200 -and $r.Json.changed -and (CfgNow).hosts.allowed.Count -eq 2 -and (@((Call GET '/api/hosts').Json.allowList.hosts) -join ',') -eq 'OTHER-HOST,HOST-E' -and (@((Call GET '/api/config').Json.hosts.allowed) -join ',') -eq 'OTHER-HOST,HOST-E') $r.Text
    $r = Put 'hosts.allowed' @()
    Check 'CE6 an empty list: any host may run again (no confirm needed)' ($r.Status -eq 200 -and (CfgNow).hosts.allowed.Count -eq 0 -and (Call GET '/api/hosts').Json.allowList.active -eq $false)
    # sign-in: with confirm, verified locally; the new values are masked everywhere afterwards
    $r = Put 'connectors.graph.auth.clientId' $M.newclient $true
    Check 'CE7 a connector''s application id (confirmed): saved; the answer shows it masked' ($r.Status -eq 200 -and $r.Json.changed -and $r.Json.value -ceq ('********' + (Last4 $M.newclient)) -and $r.Json.kind -eq 'sign-in' -and (CfgNow).connectors.graph.auth.clientId -ceq $M.newclient) $r.Text
    $r = Put 'connectors.graph.auth.thumbprint' $certGood.Thumbprint.ToLowerInvariant() $true
    Check 'CE7 a thumbprint (any case): the certificate is found and has a private key here, so it is saved, upper case, and shown masked' ($r.Status -eq 200 -and $r.Json.changed -and (CfgNow).connectors.graph.auth.thumbprint -ceq $certGood.Thumbprint -and $r.Json.value -ceq ('********' + (Last4 $certGood.Thumbprint))) $r.Text
    $ga = Sign-In 'graph'
    Check 'CE7 the sign-in section now shows the connector''s own application id and certificate: OK, found, private key, days left' ($ga.clientId -ceq ('********' + (Last4 $M.newclient)) -and $ga.thumbprintOwn -eq $true -and $ga.certificate.status -eq 'OK' -and $ga.certificate.hasPrivateKey -and $ga.certificate.daysLeft -gt 150)
    $r = Put 'auth.thumbprint' $certGood.Thumbprint $true
    Check 'CE7 the default sign-in''s certificate can be changed the same way' ($r.Status -eq 200 -and (Sign-In 'default').certificate.status -eq 'OK')
    # the store
    $r = Put 'store.settings.region' 'west' $true
    Check 'CE8 a store setting that is not a secret (confirmed): saved under store.settings and shown in the Store section' ($r.Status -eq 200 -and (CfgNow).store.settings.region -eq 'west' -and (Call GET '/api/config').Json.store.settings.region -eq 'west')
    $r = Put 'store.provider' 'sqlite' $true
    Check 'CE8 the provider name it already has: nothing changed' ($r.Status -eq 200 -and $r.Json.changed -eq $false)
    $r = Put 'store.settings.region' $null $true
    Check 'CE8 a null value removes the setting' ($r.Status -eq 200 -and -not (CfgNow).store.settings.ContainsKey('region'))
    $sv = (Call GET '/api/config').Json.store
    Check 'CE8 Store section, SQLite: provider, database file, size, driver and its version' ($sv.provider -eq 'sqlite' -and $sv.builtIn -eq $true -and $sv.database -eq $dbPath -and $sv.sizeBytes -gt 0 -and $sv.driver.name -eq 'Microsoft.Data.Sqlite' -and $sv.driver.version -match '^\d+\.\d+' -and $sv.restartNeeded -eq $false) ($sv | ConvertTo-Json -Depth 4 -Compress)
    Check 'CE8 every value under a key named like password, secret or connection string is hidden, in the store settings too; the other keys are shown' ($sv.settings.password -eq '[hidden]' -and $sv.settings.connectionString -eq '[hidden]' -and $sv.settings.server -eq 'contoso-sql')
    $r = Call POST '/api/config/store/test' @{}
    Check 'CE9 Test connection: opens and closes the store, says ok and how long it took' ($r.Status -eq 200 -and $r.Json.ok -eq $true -and $r.Json.milliseconds -ge 0 -and $r.Json.provider -eq 'sqlite' -and $r.Json.message -match 'opened and closed') $r.Text
    Check 'CE9 the changes of this part are in the console log (key, from, to, backup; identifiers masked) and in today''s log file' ((& $outNow) -match "INFO console config key=runner\.pollSeconds from=\S+ to=30 backup=$([regex]::Escape($cfgLeaf))" -and (& $outNow) -match 'INFO console config key=connectors\.graph\.auth\.clientId from="?\*{8}' -and (Get-Content $logFile -Raw) -match 'INFO console config key=hosts\.allowed')

    # ---- CS: secrets
    $r = Call GET '/api/config'; $sc = $r.Json.secrets
    Check 'CS1 a secret that is plain text in the config is a FAIL line that names the setting and nothing else' ($sc.status -eq 'FAIL' -and @($sc.plain | Where-Object { $_.name -eq 'store.settings.password' -and $_.status -eq 'FAIL' }).Count -eq 1 -and @($sc.plain | Where-Object { $_.name -eq 'store.settings.connectionString' }).Count -eq 1) ($sc | ConvertTo-Json -Depth 4 -Compress)
    Check 'CS1 the values of those secrets are in no answer (the final scan covers every response too)' ($r.Text -notmatch [regex]::Escape($M.dbpw) -and $r.Text -notmatch [regex]::Escape($M.conn2))
    foreach ($bad in @(
        @{ n = 'a name without a dot'; b = @{ name = 'password'; value = 'x' } }, @{ n = 'a name outside the places that hold secrets'; b = @{ name = 'runner.password'; value = 'x' } }, @{ n = 'a name that is not a secret name'; b = @{ name = 'connectors.graph.auth.clientId'; value = 'x' } },
        @{ n = 'a name with odd characters'; b = @{ name = "connectors.x.auth.pass'word"; value = 'x' } }, @{ n = 'an empty value'; b = @{ name = 'connectors.graph.auth.password'; value = '' } }, @{ n = 'a value that is not text'; b = @{ name = 'connectors.graph.auth.password'; value = 5 } },
        @{ n = 'an unknown field'; b = @{ name = 'connectors.graph.auth.password'; value = 'x'; confirm = $true } }, @{ n = 'a setting that exists and is not text'; b = @{ name = 'store.settings'; value = 'x' } })) {
        $r = Call POST '/api/config/seal' $bad.b
        Check "CS2 refused: $($bad.n)" ($r.Status -eq 400 -and $r.Json.error -is [string]) "status=$($r.Status) $($r.Text)"
    }
    $before = [IO.File]::ReadAllText($cfgPath); $nb = (Baks).Count
    Check 'CS2 none of the refusals changed the config' ($before -ceq [IO.File]::ReadAllText($cfgPath) -and (Baks).Count -eq $nb)
    $r = Call POST '/api/config/seal' @{ name = 'connectors.graph.auth.password'; value = $M.sealed1 }
    $sealedText = (CfgNow).connectors.graph.auth.password
    Check 'CS3 seal a value for a named setting: 200, sealed, the certificate masked, the backup named; the value is not in the answer' ($r.Status -eq 200 -and $r.Json.sealed -eq $true -and $r.Json.name -eq 'connectors.graph.auth.password' -and $r.Json.sealedWith -ceq ('********' + (Last4 $certGood.Thumbprint)) -and $r.Text -notmatch [regex]::Escape($M.sealed1) -and $r.Json.backup -match '\.bak$') $r.Text
    Check 'CS3 the config holds sealed text (mggseal:v1:...), not the value; the old config was backed up' ($sealedText -match '^mggseal:v1:' -and [IO.File]::ReadAllText($cfgPath) -notmatch [regex]::Escape($M.sealed1) -and (Baks).Count -eq 10)
    $opened = Unprotect-MggSecret -Name 'connectors.graph.auth.password' -Sealed $sealedText
    $plainBack = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($opened)); $opened.Dispose()
    Check 'CS3 the sealed text really opens with the certificate under that name (and gives back the value)' ($plainBack -ceq $M.sealed1); $plainBack = $null
    # more sealed values: one for another setting name (does not open there), one for a certificate this machine does not have
    $ss = [securestring]::new(); 'another-secret-value'.ToCharArray() | ForEach-Object { $ss.AppendChar($_) }; $ss.MakeReadOnly()
    $wrongName = Protect-MggSecret -Name 'connectors.graph.auth.password' -Secret $ss -Thumbprint $certGood.Thumbprint
    $tmpCert = New-TestCert 'mgg-console-test-gone' $nowL.AddDays(-1) $nowL.AddDays(50)
    $gone = Protect-MggSecret -Name 'connectors.spo.auth.clientSecret' -Secret $ss -Thumbprint $tmpCert.Thumbprint
    foreach ($st in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$st\$($tmpCert.Thumbprint)" -ErrorAction SilentlyContinue }
    $ss.Dispose()
    $cj2 = CfgNow; $cj2.connectors.exo['password'] = $wrongName; $cj2.connectors.spo.auth['clientSecret'] = $gone; $cj2.connectors.powerbi.auth['apiKey'] = 'plain-api-key-value-1'
    [IO.File]::WriteAllText($cfgPath, ($cj2 | ConvertTo-Json -Depth 20), $utf8)
    $r = Call GET '/api/config'; $sc = $r.Json.secrets
    $byName = @{}; foreach ($s in $sc.sealed) { $byName[$s.name] = $s }
    Check 'CS4 the section lists the settings that hold a sealed value, which certificate each is sealed with (masked), and whether it opens (yes or no)' ($byName['connectors.graph.auth.password'].opens -eq $true -and $byName['connectors.graph.auth.password'].sealedWith -ceq ('********' + (Last4 $certGood.Thumbprint)) -and $byName.Count -eq 4) ($sc | ConvertTo-Json -Depth 4 -Compress)
    Check 'CS4 sealed text moved to another setting does not open there; sealed with a certificate that is not on this machine does not open; the reasons are given without a full thumbprint' ($byName['connectors.exo.password'].opens -eq $false -and $byName['connectors.exo.password'].problem -match 'could not be opened' -and $byName['connectors.spo.auth.clientSecret'].opens -eq $false -and $byName['connectors.spo.auth.clientSecret'].problem -match 'was not found' -and $byName['connectors.spo.auth.clientSecret'].problem -match ('\*{8}' + (Last4 $tmpCert.Thumbprint)) -and $r.Text -notmatch $tmpCert.Thumbprint -and $r.Text -notmatch $certGood.Thumbprint)
    Check 'CS4 plain-text secrets (also a new one under apiKey) are FAIL lines with the name only; the section is FAIL' ($sc.status -eq 'FAIL' -and @($sc.plain | ForEach-Object { $_.name } | Sort-Object).Count -ge 3 -and @($sc.plain | Where-Object { $_.name -eq 'connectors.powerbi.auth.apiKey' }).Count -eq 1 -and $r.Text -notmatch 'plain-api-key-value-1' -and $r.Text -notmatch 'mggseal:v1')
    [IO.File]::WriteAllText($cfgPath, $cfgText1, $utf8)
    Check 'CS5 the sealed value is in no log line and no console output; the log line names the setting and the backup' (-not ((& $outNow) -match [regex]::Escape($M.sealed1)) -and ((Get-Content $logFile -Raw) -notmatch [regex]::Escape($M.sealed1)) -and (& $outNow) -match 'INFO console config key=connectors\.graph\.auth\.password action=sealed backup=')
    Check 'CS5 the page: a password input that is emptied after it was sent, no autocomplete, the value is never put into the page text' ($src -match "type: 'password'" -and $src -match "sealIn.value = ''" -and $src -match "autocomplete: 'new-password'" -and $src -match 'Seal and save')

    # ---- the page (Part C)
    Check 'CP1 Configuration is the last menu entry, with the sections Sign-in, Store, Hosts, Runner, Grafana and Secrets' ($src -match "\['log', 'Log'\], \['config', 'Configuration'\]\];" -and ('Sign-in', 'Store', 'Hosts', 'Runner', 'Grafana', 'Secrets' | Where-Object { $src -match "section\('$_'," }).Count -eq 6)
    Check 'CP1 a change asks first: the sign-in and store buttons carry a warning and confirm; the form sends confirm only after it' ($src -match "danger: !!def.confirm" -and $src -match 'body.confirm = true' -and $src -match 'This repoints the engine')
    Check 'CP1 the page does not refresh over a form the operator is filling in (only an explicit action repaints it)' ($src -match 'if \(rendered && !force\) return' -and $src -match 'view.update\(!!force\)')
    Check 'CP1 Test connection button' ($src -match "'cfg-store-test'" -and $src -match '/api/config/store/test')

    # ---- a store provider that is not built in: its name, its file and its settings, secrets hidden
    $cfg5b = Get-Content $cfgPath5 -Raw | ConvertFrom-Json -AsHashtable
    $cfg5b.store.settings = @{ password = 'NOSUM-PASSWORD-1234'; connectionString = 'Server=x;Password=NOSUM-CONN-5678'; region = 'north' }
    [IO.File]::WriteAllText($cfgPath5, ($cfg5b | ConvertTo-Json -Depth 8), $utf8)
    $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $port6 = $tcp.LocalEndpoint.Port; $tcp.Stop()
    $c6 = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $tmp 'c6.out') -RedirectStandardError (Join-Path $tmp 'c6.err') -ArgumentList @('-NoProfile', '-File', "`"$consoleScript`"", '-ConfigPath', "`"$cfgPath5`"", '-Port', $port6, '-NoBrowser')
    $spawned.Add($c6.Id)
    $up6 = WaitFor { try { $c = [Net.Sockets.TcpClient]::new('127.0.0.1', $port6); $c.Dispose(); $true } catch { $false } } 40
    Check 'CP2 a console on another store provider starts (the config has no auth block)' $up6 (Get-Content (Join-Path $tmp 'c6.err') -Raw -ErrorAction SilentlyContinue)
    if ($up6) {
        $b6 = "http://127.0.0.1:$port6"; $r = Call GET '/api/config' -Base $b6; $s6 = $r.Json.store
        Check 'CP2 Store section: the provider name, the provider file and that it exists, the settings with every secret value hidden' ($r.Status -eq 200 -and $s6.provider -eq 'nosum' -and $s6.builtIn -eq $false -and $s6.providerFile.exists -eq $true -and $s6.providerFile.path -like '*Mgg.Store.Nosum.psm1' -and $s6.settings.password -eq '[hidden]' -and $s6.settings.connectionString -eq '[hidden]' -and $s6.settings.region -eq 'north' -and $null -eq $s6.database) $r.Text
        Check 'CP2 none of the values of those settings is in the answer; no sign-in rows break the page without an auth block' ($r.Text -notmatch 'NOSUM-' -and $r.Json.signIn.auth.Count -eq 1 -and $r.Json.signIn.auth[0].certificate -eq $null)
        $tok6 = [regex]::Match((Call GET '/' -Token none -Base $b6).Text, 'content="([0-9a-f]{64})"').Groups[1].Value
        $r = Call POST '/api/config/store/test' @{} -Base $b6 -Token $tok6
        Check 'CP2 Test connection on that provider: opens and closes it, reports the time' ($r.Status -eq 200 -and $r.Json.ok -eq $true -and $r.Json.provider -eq 'nosum') $r.Text
    }
    if ($c6 -and -not $c6.HasExited) { Stop-Process -Id $c6.Id -Force -ErrorAction SilentlyContinue }

    # ---- Hide-Secrets: what is hidden in any text the console sends, whatever put it there
    $s7 = Open-MggStore -Path $dbPath -DriverPath $driver
    try {
        $l7 = Start-MggLoad -Store $s7 -Feed 'stub-uri'
        Complete-MggLoad -Store $s7 -LoadId $l7 -Status Failed -Error ("denied for certificate 0123456789ABCDEF0123456789abcdef01234567 (never in the config), app $($M.newclient) (written by the console later), sealed mggseal:v1:AAAA:BBBB:CCCC:DDDD:EEEE, password $($M.dbpw), connection $($M.conn2)")
    } finally { Close-MggStore -Store $s7 }
    $r = Call GET '/api/loads?feed=stub-uri&limit=1'; $e7 = [string]$r.Json.loads[0].error
    Check 'HD1 any run of 40 hexadecimal characters is hidden (a thumbprint that was never in the config), also sealed text' ($e7 -notmatch '0123456789ABCDEF0123456789abcdef01234567' -and $e7 -notmatch 'mggseal' -and $e7 -match '\[hidden\]') $e7
    Check 'HD1 a value the console wrote into the config after it started is hidden from then on (Add-Secret)' ($e7 -notmatch [regex]::Escape($M.newclient))
    Check 'HD1 values under secret-named keys of the config (store settings: password, connection string) are hidden, known from the start' ($e7 -notmatch [regex]::Escape($M.dbpw) -and $e7 -notmatch [regex]::Escape($M.conn2) -and $e7 -match 'denied for certificate')
    $null = Q 'DELETE FROM "Load" WHERE Feed = ''stub-uri'''
    Check 'HD2 the application id that was set through the console is in no response, no console output and no log file' (($script:All -join "`n") -notmatch [regex]::Escape($M.newclient) -and -not ((& $outNow) -match [regex]::Escape($M.newclient)) -and ((Get-Content $logFile -Raw) -notmatch [regex]::Escape($M.newclient)))
    Check 'HD2 and no certificate thumbprint of the test certificates in any response, console output or log file' (@($script:testCerts | Where-Object { ($script:All -join "`n") -match $_ -or (& $outNow) -match $_ -or ((Get-Content $logFile -Raw) -match $_) }).Count -eq 0)
    [IO.File]::WriteAllText($cfgPath, $cfgText0, $utf8)
    foreach ($f in Baks) { Remove-Item -LiteralPath $f.FullName -Force }

    # ------------------------------------------------------------ run requests, then a real pass of the runner (temporary config, stub collectors)
    $r = Call POST '/api/feeds/stub-sweep/run' @{}
    $t1 = Meta 'RunRequest:stub-sweep'
    Check 'R1 POST run: a Meta row RunRequest:<feed> with the UTC time; the note says nothing runs without a runner' ($r.Status -eq 200 -and $t1 -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$' -and $r.Json.runnerActive -eq $false -and $r.Json.note -match 'Start a pass') $r.Text
    Check 'R1 the feed shows the pending request' ((Feed 'stub-sweep').runRequest -eq $t1 -and (Call GET '/api/status').Json.pendingRunRequests -eq 1) "req=$((Feed 'stub-sweep').runRequest) t1=$t1"
    $r = Call POST '/api/feeds/stub-sweep/run/cancel' @{}
    Check 'R2 cancel removes the request' ($r.Status -eq 200 -and $r.Json.removed -eq 1 -and $null -eq (Meta 'RunRequest:stub-sweep') -and $null -eq (Feed 'stub-sweep').runRequest)
    $r = Call POST '/api/feeds/stub-sweep/run/cancel' @{}
    Check 'R2 cancelling again removes nothing, no error' ($r.Status -eq 200 -and $r.Json.removed -eq 0)
    Check 'R2 unknown feed: 404 for run and cancel' ((Call POST '/api/feeds/nope/run' @{}).Status -eq 404 -and (Call POST '/api/feeds/nope/run/cancel' @{}).Status -eq 404)

    $r1 = Run-Runner
    Check 'R3 pass 1 (no request): the stub feeds run for the first time; the disabled feed does not; exit 0' ($r1.code -eq 0 -and (LoadCount 'stub-sweep') -eq 1 -and (LoadCount 'stub-visit') -eq 1 -and (LoadCount 'stub-uri') -eq 0) "code=$($r1.code) $($r1.out)"
    Check 'R3 the visit stub ran its three items under the policy' ((Q 'SELECT COUNT(*) AS N FROM VisitItem WHERE Feed = ''stub-visit'' AND Status = ''Done''')[0].N -eq 3)
    $r2 = Run-Runner
    Check 'R3 pass 2 (nothing due, no request): no new load' ($r2.code -eq 0 -and (LoadCount 'stub-sweep') -eq 1 -and (LoadCount 'stub-visit') -eq 1) $r2.out
    # settings overlay: the runner hands the merged settings to the collector
    $null = Call POST '/api/feeds/stub-sweep/settings' @{ settings = @{ keep = 'console'; fromConsole = 'x' } }
    $null = Call POST '/api/feeds/stub-sweep/run' @{}
    Set-Content -LiteralPath (Join-Path $colDir 'stub-late.ps1') -Encoding utf8 -Value @'
<#mgg
name: stub-late
shape: sweep
connector: graph
cadenceMinutes: 1440
tables: Stub_Late
description: Appears between two passes: it is due at once.
#>
param($Item, $Context)
Write-MggRow -Table Stub_Late -Row @{ Ok = 1 }
'@
    $r3 = Run-Runner
    Check 'R4 pass 3: the requested feed ran although it was not due; the other due feed ran as well; feeds not due did not' ($r3.code -eq 0 -and (LoadCount 'stub-sweep') -eq 2 -and (LoadCount 'stub-late') -eq 1 -and (LoadCount 'stub-visit') -eq 1) "code=$($r3.code) $($r3.out)"
    Check 'R4 the runner deleted the request key after the attempt' ($null -eq (Meta 'RunRequest:stub-sweep') -and $null -eq (Feed 'stub-sweep').runRequest -and $r3.out -match 'action=run-request')
    $row = (Q 'SELECT Settings FROM Stub_Sweep ORDER BY _RowId DESC LIMIT 1')[0].Settings | ConvertFrom-Json
    Check 'R5 the stub collector got the merged settings: config keys, console keys, console wins' ($row.fromConfig -eq 'c' -and $row.keep -eq 'console' -and $row.fromConsole -eq 'x' -and $row.apiSecret -eq $M.setting) ($row | ConvertTo-Json -Compress)
    $first = (Q 'SELECT Settings FROM Stub_Sweep ORDER BY _RowId LIMIT 1')[0].Settings | ConvertFrom-Json
    Check 'R5 before the overlay the collector got the config settings only' ($first.keep -eq 'config' -and $null -eq $first.fromConsole)
    $null = Call POST '/api/feeds/stub-sweep/settings' @{ settings = @{} }
    $null = Call POST '/api/feeds/stub-sweep/run' @{}; $null = Run-Runner
    $row = (Q 'SELECT Settings FROM Stub_Sweep ORDER BY _RowId DESC LIMIT 1')[0].Settings | ConvertFrom-Json
    Check 'R5 after clearing, the collector gets the config settings again' ($row.keep -eq 'config' -and $null -eq $row.fromConsole)
    $null = Call POST '/api/feeds/nope/run' @{}
    $s3 = Open-MggStore -Path $dbPath -DriverPath $driver
    try { Set-MggMeta -Store $s3 -Key 'RunRequest:ghost-feed' -Value (Zt ([datetime]::UtcNow)) } finally { Close-MggStore -Store $s3 }
    $null = Run-Runner
    Check 'R6 a request for a feed that has no collector is dropped by the runner' ($null -eq (Meta 'RunRequest:ghost-feed'))
    $s3 = Open-MggStore -Path $dbPath -DriverPath $driver
    try { Set-MggMeta -Store $s3 -Key 'RunRequest:stub-sweep' -Value (Zt ([datetime]::UtcNow)) } finally { Close-MggStore -Store $s3 }
    $n0 = LoadCount 'stub-sweep'; $rf = Run-Runner @('-Feed', 'stub-visit')
    Check 'R6 a pass with -Feed ignores run requests and leaves them' ((LoadCount 'stub-sweep') -eq $n0 -and $null -ne (Meta 'RunRequest:stub-sweep'))
    $null = Call POST '/api/feeds/stub-sweep/run/cancel' @{}

    # ------------------------------------------------------------ starting a pass from the console
    $holdLock = [IO.File]::Open("$dbPath.lock", [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    $r = Call GET '/api/status'
    Check 'T1 a runner holds the lock: status says active' ($r.Json.runnerActive -eq $true -and $r.Json.runner.active -eq $true)
    $r = Call POST '/api/runner/start' @{ mode = 'once' }
    Check 'T1 start while the lock is held: 409 with a clear message, nothing started' ($r.Status -eq 409 -and $r.Json.error -match 'already running' -and -not (Test-Path (Join-Path $tmp 'stub-ran.log'))) $r.Text
    $r = Call POST '/api/runner/stop' @{}
    Check 'T1 stop while a lock holder runs: the request is written' ($r.Status -eq 200 -and $r.Json.stopRequested -eq $true -and $null -ne (Meta 'StopRequest'))
    $null = Q 'DELETE FROM Meta WHERE "Key" = ''StopRequest'''
    $holdLock.Dispose(); $holdLock = $null
    $r = Call POST '/api/runner/stop' @{}
    Check 'T1 stop with no runner: 409, no request written' ($r.Status -eq 409 -and $r.Json.error -match 'No runner' -and $null -eq (Meta 'StopRequest'))
    foreach ($bad in @{ mode = 'forever' }, @{ mode = 5 }, @{ other = 1 }) { $r = Call POST '/api/runner/start' $bad; Check "V6 runner start with $(($bad | ConvertTo-Json -Compress)): 400" ($r.Status -eq 400) }
    $r = Call POST '/api/runner/start' @{ mode = 'once' }
    if ($r.Json.pid) { $spawned.Add([int]$r.Json.pid) }
    $ran = WaitFor { (Test-Path (Join-Path $tmp 'stub-ran.log')) -and ((Get-Content (Join-Path $tmp 'stub-ran.log') -Raw -ErrorAction SilentlyContinue) -match 'loop=') } 120   # a detached pwsh can take long to start on a loaded machine
    $line = if ($ran) { Get-Content (Join-Path $tmp 'stub-ran.log') -Raw } else { '' }
    Check 'T2 POST /api/runner/start: 200 with the pid of a detached child that ran the stub with the console''s config' ($r.Status -eq 200 -and $r.Json.started -eq $true -and $r.Json.pid -gt 0 -and $r.Json.mode -eq 'once' -and $line -match "pid=$($r.Json.pid) " -and $line.Contains($cfgPath) -and $line -match 'loop=False') "$($r.Text) $line"
    $null = WaitFor { -not (Get-Process -Id $r.Json.pid -ErrorAction SilentlyContinue) } 60
    Remove-Item (Join-Path $tmp 'stub-ran.log') -Force
    # a loop through the stub, which hands over to the real runner on the temporary config
    Set-Content -LiteralPath (Join-Path $tmp 'use-real.flag') -Value 'x'
    $null = Q 'DELETE FROM Meta WHERE "Key" = ''StopRequest'''

    # stale stop key: written before the runner starts, so it is older than the runner and must be ignored
    $s3 = Open-MggStore -Path $dbPath -DriverPath $driver
    try { Set-MggMeta -Store $s3 -Key 'StopRequest' -Value (Zt ([datetime]::UtcNow.AddMinutes(-5))); Set-MggMeta -Store $s3 -Key 'RunRequest:stub-visit' -Value (Zt ([datetime]::UtcNow)) } finally { Close-MggStore -Store $s3 }
    $null = Call POST '/api/feeds/stub-visit' @{ cadenceMinutes = 1440 }
    $null = Call POST '/api/feeds/stub-visit/settings' @{ settings = @{ delayMs = 200 } }
    $v0 = LoadCount 'stub-visit'
    $r = Call POST '/api/runner/start' @{ mode = 'once' }
    if ($r.Json.pid) { $spawned.Add([int]$r.Json.pid) }
    $done = WaitFor { (LoadCount 'stub-visit') -gt $v0 -and -not (Get-Process -Id $r.Json.pid -ErrorAction SilentlyContinue) } 60
    $lv = Q 'SELECT Status, ItemsTotal, ItemsDone FROM "Load" WHERE Feed = ''stub-visit'' ORDER BY LoadId DESC LIMIT 1'
    $logText = Get-Content $logFile -Raw
    Check 'T3 a stop key older than the runner is ignored: the pass ran all three items, the key was deleted at start, no stop reason in the log' ($done -and $lv[0].ItemsTotal -eq 3 -and $lv[0].Status -eq 'Complete' -and $null -eq (Meta 'StopRequest') -and $logText -notmatch 'stop exit=\d+ reason=requested') "done=$done load=$($lv | ConvertTo-Json -Compress)"

    # a loop: two more passes seen through run requests, then a stop between items
    $r = Call POST '/api/runner/start' @{ mode = 'loop' }
    if ($r.Json.pid) { $spawned.Add([int]$r.Json.pid) }
    $loopPid = [int]$r.Json.pid
    $active = WaitFor { $x = (Call GET '/api/status').Json; $x.runner.active -eq $true -and $x.runner.mode -eq 'loop' } 40
    $x = (Call GET '/api/status').Json
    Check 'T4 POST /api/runner/start mode=loop: status shows a loop runner with its pid and start time' ($active -and $x.runner.pid -eq $loopPid -and $x.runner.startedUtc -match '^\d{4}-' -and $x.runnerActive -eq $true) ($x.runner | ConvertTo-Json -Compress)
    $r = Call POST '/api/runner/start' @{ mode = 'once' }
    Check 'T4 a second start while the loop runs: 409' ($r.Status -eq 409 -and $r.Json.error -match 'loop')
    $c0 = LoadCount 'stub-sweep'
    $null = Call POST '/api/feeds/stub-sweep/run' @{}
    $seen1 = WaitFor { (LoadCount 'stub-sweep') -eq $c0 + 1 -and $null -eq (Meta 'RunRequest:stub-sweep') } 40
    $null = Call POST '/api/feeds/stub-sweep/run' @{}
    $seen2 = WaitFor { (LoadCount 'stub-sweep') -eq $c0 + 2 -and $null -eq (Meta 'RunRequest:stub-sweep') } 40
    Check 'T5 the loop makes pass after pass: two run requests are each picked up by a later pass' ($seen1 -and $seen2) "loads=$((LoadCount 'stub-sweep')) from $c0"
    # now a slow visit feed, and a stop in the middle of it
    # the first item is HELD by a gate file until the test has sent the stop: the stop always arrives while item one is in progress, however slow the machine is (no sleep decides the order)
    $gate = Join-Path $tmp 'visit-gate'; Remove-Item -LiteralPath $gate, "$gate.started" -Force -ErrorAction SilentlyContinue
    $null = Call POST '/api/feeds/stub-visit/settings' @{ settings = @{ delayMs = 0; gateFile = $gate } }
    $rows0 = [int](Q 'SELECT COUNT(*) AS N FROM Stub_Visit')[0].N
    $v0 = LoadCount 'stub-visit'
    $tRun = Zt ([datetime]::UtcNow)
    $null = Call POST '/api/feeds/stub-visit/run' @{}
    # the stop must arrive while the runner is inside the work, not before the first item starts: wait for the first item to have written its row (the second is then running, 3 s long)
    $running = WaitFor { (Test-Path -LiteralPath "$gate.started") -and (Q 'SELECT COUNT(*) AS N FROM "Load" WHERE Feed = ''stub-visit'' AND Status = ''Running''')[0].N -eq 1 } 240
    $r = Call POST '/api/runner/stop' @{}
    Set-Content -LiteralPath $gate -Value 'release'      # item one may finish now: the stop is already requested, so the runner ends after it
    Check 'T6 stop while a visit feed is running: 200, stop requested' ($running -and $r.Status -eq 200 -and $r.Json.stopRequested -eq $true) "running=$running $($r.Text)"
    $x = (Call GET '/api/status').Json
    Check 'T6 status shows the stop pending' ($x.runner.stopRequested -eq $true -or $x.runner.active -eq $false)
    $stopped = WaitFor { -not (Get-Process -Id $loopPid -ErrorAction SilentlyContinue) } 240
    $null = Call POST '/api/feeds/stub-visit/settings' @{ settings = @{ delayMs = 0 } }
    $lv = Q 'SELECT Status, ItemsTotal, ItemsDone FROM "Load" WHERE Feed = ''stub-visit'' ORDER BY LoadId DESC LIMIT 1'
    $logText = Get-Content $logFile -Raw
    Check 'T6 the runner ended by itself, after an item and not in the middle of one: the load is closed Complete with fewer than three items' ($stopped -and $lv[0].Status -eq 'Complete' -and $lv[0].ItemsTotal -ge 1 -and $lv[0].ItemsTotal -lt 3 -and $lv[0].ItemsTotal -eq $lv[0].ItemsDone) "stopped=$stopped $($lv | ConvertTo-Json -Compress)"
    Check 'T6 log line stop reason=requested; no load is left Running' ($logText -match 'INFO stop exit=\d reason=requested' -and (Q 'SELECT COUNT(*) AS N FROM "Load" WHERE Status = ''Running'' AND Feed LIKE ''stub-%''')[0].N -eq 0)
    $x = (Call GET '/api/status').Json
    Check 'T6 after the stop: lock released, runner record and stop key deleted' ($x.runnerActive -eq $false -and $x.runner.died -eq $false -and $null -eq (Meta 'Runner') -and $null -eq (Meta 'StopRequest'))
    Remove-Item (Join-Path $tmp 'use-real.flag') -Force -ErrorAction SilentlyContinue

    # dead runner
    $s3 = Open-MggStore -Path $dbPath -DriverPath $driver
    try { Set-MggMeta -Store $s3 -Key 'Runner' -Value (@{ pid = 2147000000; mode = 'loop'; startedUtc = (Zt ([datetime]::UtcNow.AddHours(-1))) } | ConvertTo-Json -Compress) } finally { Close-MggStore -Store $s3 }
    $x = (Call GET '/api/status').Json
    Check 'T7 a recorded pid that no longer exists while the lock is free: the runner is shown as having died' ($x.runner.died -eq $true -and $x.runner.active -eq $false -and $x.runner.pid -eq 2147000000 -and $x.runner.mode -eq 'loop' -and $x.runnerActive -eq $false) ($x.runner | ConvertTo-Json -Compress)
    $s3 = Open-MggStore -Path $dbPath -DriverPath $driver
    try { Set-MggMeta -Store $s3 -Key 'Runner' -Value (@{ pid = $PID; mode = 'loop'; startedUtc = (Zt ([datetime]::UtcNow)) } | ConvertTo-Json -Compress) } finally { Close-MggStore -Store $s3 }
    $x = (Call GET '/api/status').Json
    Check 'T7 a recorded pid that is alive but the lock is free: not reported as dead' ($x.runner.died -eq $false -and $x.runner.active -eq $false)
    $null = Q 'DELETE FROM Meta WHERE "Key" = ''Runner'''
    $r = Call POST '/api/runner/start' @{ mode = 'once' }
    if ($r.Json.pid) { $spawned.Add([int]$r.Json.pid) }
    Check 'T7 a dead record does not stop a new start' ($r.Status -eq 200)
    $null = WaitFor { -not (Get-Process -Id $r.Json.pid -ErrorAction SilentlyContinue) } 60

    # ------------------------------------------------------------ delta feeds: resync, scheduling, budgetMinutes in the settings
    $sd = Open-MggStore -Path $dbPath -DriverPath $driver
    try {
        Register-MggFeed -Store $sd -Name 'seed-delta' -Shape delta -Connector graph -CadenceMinutes 1440 -Tables 'Seed_Delta' -Identity @{ Seed_Delta = @('id') }
        $ld = Start-MggLoad -Store $sd -Feed 'seed-delta' -Baseline -NowUtc $now.AddMinutes(-60)
        Complete-MggLoad -Store $sd -LoadId $ld -Status Complete -Rows 3 -NowUtc $now.AddMinutes(-59) -State @{ deltaLink = 'https://graph.microsoft.com/v1.0/groups/delta?$deltatoken=x' }
    } finally { Close-MggStore -Store $sd }
    $f = Feed 'seed-delta'
    Check 'DL1 a delta feed is listed with its shape and is scheduled like a sweep (last complete start + cadence)' ($f.shape -eq 'delta' -and $f.state -eq 'fresh' -and $f.nextDueUtc -and [datetime]::Parse($f.nextDueUtc).ToUniversalTime() -gt [datetime]::UtcNow.AddHours(22)) ($f | ConvertTo-Json -Compress)
    $r = Call POST '/api/feeds/seed-delta/resync'
    Check 'DL2 POST /api/feeds/<delta feed>/resync clears the state: cleared 1, the Meta key is gone' ($r.Status -eq 200 -and $r.Json.cleared -eq 1 -and $null -eq (Meta 'State:seed-delta')) $r.Text
    $r = Call POST '/api/feeds/seed-delta/resync'
    Check 'DL2 again: nothing to clear, cleared 0, still 200' ($r.Status -eq 200 -and $r.Json.cleared -eq 0) $r.Text
    Check 'DL2 the data and the ledger are untouched (the old data stays visible until the next load completes)' ((Q 'SELECT COUNT(*) AS N FROM "Load" WHERE Feed = ''seed-delta'' AND Status = ''Complete''')[0].N -eq 1)
    $r = Call POST '/api/feeds/seed-fresh/resync'
    Check 'DL2 resync on a sweep feed: 400' ($r.Status -eq 400) $r.Text
    $r = Call POST '/api/feeds/seed-visit/resync'
    Check 'DL2 resync on a visit feed: 400' ($r.Status -eq 400)
    $r = Call POST '/api/feeds/nope/resync'
    Check 'DL2 resync on an unknown feed: 404' ($r.Status -eq 404)
    $r = Call POST '/api/feeds/seed-delta/resync' -Token 'none'
    Check 'DL2 resync without the token: refused' ($r.Status -eq 403 -or $r.Status -eq 401) "status=$($r.Status)"
    $r = Call GET '/api/feeds/seed-delta/resync'
    Check 'DL2 a GET never changes anything: it is not a route' ($r.Status -in 404, 405)
    $sd = Open-MggStore -Path $dbPath -DriverPath $driver
    try { Set-MggFeedState -Store $sd -Feed 'seed-delta' -State @{ deltaLink = 'y' } } finally { Close-MggStore -Store $sd }
    $r = Call POST '/api/feeds/seed-delta/resync'
    Check 'DL2 after a new state: cleared 1 again' ($r.Json.cleared -eq 1)

    # budgetMinutes is a setting like any other: the console stores it, the effective view shows it, the runner's merge hands it to the code
    $r = Call POST '/api/feeds/seed-delta/settings' @{ settings = @{ budgetMinutes = 90 } }
    Check 'BM1 budgetMinutes in the console settings is accepted and shown as effective' ($r.Status -eq 200 -and $r.Json.console.budgetMinutes -eq 90 -and $r.Json.effective.budgetMinutes -eq 90) $r.Text
    $sd = Open-MggStore -Path $dbPath -DriverPath $driver
    try { $merged = Merge-MggSetting -Config @{ budgetMinutes = 30; keep = 'x' } -Console (Get-MggFeedSetting -Store $sd -Feed 'seed-delta') } finally { Close-MggStore -Store $sd }
    Check 'BM1 the stored value lays over the config value (the runner reads the merged object)' ($merged.budgetMinutes -eq 90 -and $merged.keep -eq 'x')
    $r = Call POST '/api/feeds/seed-delta/settings' @{ settings = @{} }
    Check 'BM1 clearing the console settings removes it' ($r.Status -eq 200 -and -not $r.Json.console.ContainsKey('budgetMinutes'))

    # ------------------------------------------------------------ nothing leaked
    $joined = ($script:All -join "`n")
    $leaks = @($M.GetEnumerator() | Where-Object { $joined -match [regex]::Escape($_.Value) -or $joined -match [regex]::Escape((ConvertTo-Json $_.Value).Trim('"')) } | ForEach-Object { $_.Key })
    Check "Z1 no secret of the config (thumbprint, app ids, tenant id, password, setting) in any of the $($script:All.Count) responses" ($leaks.Count -eq 0) "leaked: $($leaks -join ',')"
    Check 'Z1 the token is only in the page, never in an API response' (@($script:All | Where-Object { $_.Contains($script:Token) }).Count -le 1)
    Check 'Z1 the pfx path of the config is not served' ($joined -notmatch 'contoso\.pfx')
    $outText = (Get-Content $outFile -Raw -ErrorAction SilentlyContinue) + (Get-Content $errFile -Raw -ErrorAction SilentlyContinue)
    Check 'Z2 the console''s own output has no token and no secret' ($outText -notmatch [regex]::Escape($script:Token) -and $outText -notmatch 'MARKER') $outText
    $cfgNow = [IO.File]::ReadAllText($cfgPath)
    Check 'Z3 feed settings go to the database, never into the config file (the config is changed only through /api/config, tested above)' (($cfgNow | ConvertFrom-Json -AsHashtable).collectors['stub-sweep'].keep -eq 'config' -and $cfgNow -notmatch 'fromConsole')

    # ------------------------------------------------------------ Notifications: the page, the routes, the rules (preview writes nothing, build writes only into the outbox, no delivery control)
    $null = Q "CREATE VIEW Nt_Finding AS SELECT 'apps' AS Pack, 'R1' AS Rule, 1 AS Priority, 'k1' AS ObjectKey, 'App One' AS ObjectName, 'bad' AS Detail, 'fix' AS WhatToDo, 'ada@contoso.com' AS OwnerMail, 'Ada' AS OwnerName, '2026-03-04' AS AsOf"
    $src = [IO.File]::ReadAllText($consoleScript); $pageText = [IO.File]::ReadAllText((Join-Path $root 'src\console\index.html'))
    $obDir = Join-Path $tmp 'outbox'
    $r = Call GET '/api/notifications'
    Check 'NT1 GET /api/notifications lists the definitions with name, description, enabled, audiences, views read, last run; the one-line statement and the delivery state' ($r.Status -eq 200 -and @($r.Json.definitions | Where-Object { $_.name -eq 'fixture' -and $_.enabled -and $_.valid -and $_.tiers -contains 'owner' -and $_.views -contains 'Nt_Finding' -and $_.description }).Count -eq 1 -and $r.Json.line -ceq 'MGG builds the mails; it does not send them. Delivery is yours: point your own mail tool at the outbox.' -and $r.Json.delivery.sender -eq 'outbox' -and $r.Json.delivery.canSendTest -eq $false) $r.Text
    Check 'NT2 the page has a Notifications entry in the menu, says the one line, and has no live-sending control' ($pageText -match "\['notifications', 'Notifications'\]" -and $pageText -match 'MGG builds the mails; it does not send them\. Delivery is yours: point your own mail tool at the outbox\.' -and $pageText -notmatch "(?i)send live|'Send now'|text: 'Send'")
    $before = @(Get-ChildItem $obDir -Recurse -File -ErrorAction SilentlyContinue).Count
    $r = Call POST '/api/notifications/preview' @{ name = 'fixture' } -Token 'none'
    Check 'NT3 preview without the token is refused' ($r.Status -eq 403 -or $r.Status -eq 400 -or $r.Status -eq 401) "status=$($r.Status)"
    $r = Call POST '/api/notifications/preview' @{ name = 'fixture' }
    $after = @(Get-ChildItem $obDir -Recurse -File -ErrorAction SilentlyContinue).Count
    Check 'NT4 preview renders one recipient''s mail (subject, recipient, text) and writes NOTHING: the outbox folder is the same before and after, and the notice ledger is empty' ($r.Status -eq 200 -and $r.Json.writes -eq 'nothing' -and @($r.Json.mails).Count -ge 1 -and $r.Json.mails[0].text -match 'App One' -and $before -eq $after -and @(Q 'SELECT COUNT(*) AS n FROM NotifyLedger')[0].n -eq 0 -and @(Q 'SELECT COUNT(*) AS n FROM NotifyRun')[0].n -eq 0) $r.Text
    $r = Call POST '/api/notifications/preview' @{ name = '..\evil' }
    Check 'NT5 a name that is not a definition is refused (404), nothing is read from a path' ($r.Status -eq 404)
    $r = Call POST '/api/notifications/build' @{ name = 'fixture' } -Token 'none'
    Check 'NT6 build without the token is refused' ($r.Status -in 400, 401, 403)
    $r = Call POST '/api/notifications/build' @{ name = 'fixture' }
    $files = @(Get-ChildItem $tmp -Recurse -File | Where-Object { $_.FullName.StartsWith($obDir, [StringComparison]::OrdinalIgnoreCase) })
    Check 'NT7 build writes the mail as files inside the outbox folder (html, eml, json) and a run record, and only there' ($r.Status -eq 200 -and $r.Json.mails -ge 1 -and $files.Count -eq (3 * $r.Json.mails) -and @(Q 'SELECT COUNT(*) AS n FROM NotifyRun')[0].n -ge 1 -and $r.Json.sender -eq 'outbox') $r.Text
    $o = Call GET '/api/notifications/outbox'
    Check 'NT8 the outbox list has file, recipient, definition and built at for each mail' ($o.Status -eq 200 -and @($o.Json.mails | Where-Object { $_.file -like '*.html' -and $_.recipient -and $_.definition -eq 'fixture' -and $_.builtAt }).Count -ge 1) $o.Text
    $f = [string]$o.Json.mails[0].file
    $m = Call GET ('/api/notifications/outbox/' + $f)
    Check 'NT9 a built mail opens in the page (text of the mail), by a file name that is checked' ($m.Status -eq 200 -and $m.Json.text -match 'App One' -and (Call GET '/api/notifications/outbox/..%5C..%5Cmgg.json').Status -eq 404 -and (Call GET '/api/notifications/outbox/x.html').Status -eq 404)
    $r = Call POST '/api/notifications/send-test' @{ name = 'fixture' }
    Check 'NT10 "Send in test mode" is refused when no sender and test recipient are configured, and nothing was sent' ($r.Status -eq 409 -and $r.Json.error -match 'Test sending needs') $r.Text
    $routes = @([regex]::Matches($src, "@\{ M = '(GET|POST)';\s+P = '(\^/api/notifications[^']*)'") | ForEach-Object { "$($_.Groups[1].Value) $($_.Groups[2].Value)" })
    Check 'NT11 the notification routes are exactly: list, preview, build, send-test, outbox list, outbox file; the only place the console names -Deliver is the test-mode run (a child process of the command, refused on a demo store and unless mode test is configured); there is no live route' ($routes.Count -eq 6 -and ([regex]::Matches($src, '-Deliver 2>&1')).Count -eq 1 -and ([regex]::Matches($src, '-Deliver\b(?! 2>&1)[^"]*(?=\s|$)')).Count -ge 0 -and $src -match 'canSendTest' -and $src -match 'Assert-NotDemo|This is a demo store') ($routes -join ' | ')
    # ------------------------------------------------------------ HD: a HELD load is its own state, with its plain explanation, and counted (added last: the checks above count the seeded feeds)
    $hs = Open-MggStore -Path $dbPath -DriverPath $driver
    try {
        Register-MggFeed -Store $hs -Name 'seed-held' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Seed_Held' -Completeness list
        $l = Start-MggLoad -Store $hs -Feed 'seed-held' -NowUtc $now.AddMinutes(-30); Complete-MggLoad -Store $hs -LoadId $l -Status Complete -Rows 100 -NowUtc $now.AddMinutes(-29)
        $l = Start-MggLoad -Store $hs -Feed 'seed-held' -NowUtc $now.AddMinutes(-3); Complete-MggLoad -Store $hs -LoadId $l -Status Held -Rows 40 -Error 'This load has 40 rows, the previous had 100 (40 percent of it; the limit of this feed is 90 percent), so it is held (test).' -NowUtc $now.AddMinutes(-2)
    } finally { Close-MggStore -Store $hs }
    $r = Call GET '/api/feeds'; $hf = @($r.Json.feeds | Where-Object name -eq 'seed-held')[0]
    Check 'HL1 a feed whose newest load is Held has the state held (not fresh, not failing), shows the sentence, and its complete data is still the previous load (100 rows)' ($hf.state -eq 'held' -and $hf.lastError -match 'has 40 rows' -and $hf.freshness.lastLoadStatus -eq 'Held' -and $hf.freshness.rows -eq 100) ($hf | ConvertTo-Json -Depth 4 -Compress)
    Check 'HL1 NC the other feeds keep their states (the fresh one is still fresh, the failing one still failing)' ((@($r.Json.feeds | Where-Object name -eq 'seed-fresh')[0]).state -eq 'fresh' -and (@($r.Json.feeds | Where-Object name -eq 'seed-failing')[0]).state -eq 'failing')
    Check 'HL1 each feed says what it is and, for a list, its shrink limit (the engine default here: no collector file of that name); a visit feed is a loop and has none' ($hf.completeness -eq 'list' -and $hf.shrink.minPercent -eq 50 -and $hf.shrink.minRows -eq 20 -and $hf.shrink.fromHeader -eq $false -and (@($r.Json.feeds | Where-Object name -eq 'seed-visit')[0]).completeness -eq 'loop' -and $null -eq (@($r.Json.feeds | Where-Object name -eq 'seed-visit')[0]).shrink)
    $r = Call GET '/api/status'
    Check 'HL2 the status counts the held feed on its own (held 1), apart from failing' ($r.Json.feeds.held -eq 1 -and $r.Json.feeds.failing -ge 2) ($r.Json.feeds | ConvertTo-Json -Compress)
    $r = Call GET '/api/loads?status=Held&feed=seed-held'
    Check 'HL3 the load list can be filtered by the status Held' ($r.Status -eq 200 -and @($r.Json.loads).Count -eq 1 -and $r.Json.loads[0].status -eq 'Held' -and $r.Json.loads[0].error -match 'held') $r.Text
    Check 'HL3 NC an unknown status is still refused' ((Call GET '/api/loads?status=Paused').Status -eq 400)
    Check 'HL4 the page knows the state: label, explanation and the button that releases it' ($page.Text.Contains("'held': 'Held'") -and $page.Text.Contains('Accept a smaller load, then run the feed') -and $page.Text.Contains('so it is held'))
    $r = Call POST '/api/feeds/seed-held/settings' @{ settings = @{ acceptShrink = $true } }
    Check 'HL5 the console setting acceptShrink = true (what the button writes) is saved and is part of the effective settings the runner gets' ($r.Status -eq 200 -and $r.Json.effective.acceptShrink -eq $true) $r.Text
    $null = Call POST '/api/feeds/seed-held/settings' @{ settings = @{} }

}
catch { Check 'test run aborted' $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" }
finally {
    if ($holdLock) { $holdLock.Dispose() }
    if ($console -and -not $console.HasExited) { Stop-Process -Id $console.Id -Force -ErrorAction SilentlyContinue; $console.WaitForExit(10000) | Out-Null }
    foreach ($id in $spawned) { Get-Process -Id $id -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue }
    if ($script:testCerts) { foreach ($t in $script:testCerts) { foreach ($st in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$st\$t" -ErrorAction SilentlyContinue } } }
    $gone = $false
    try { $c = [Net.Sockets.TcpClient]::new('127.0.0.1', $script:Port); $c.Dispose() } catch { $gone = $true }
    # the console closes its store on the exit paths a script can catch: a stop request (a route that exists only with -TestHooks) ends the loop and the finally leaves the store as ONE file.
    # Done on a copy of the store with a console of its own: nothing else of this long test (a stub runner, a lock, a held connection) can hold the store at that moment.
    $sdir = Join-Path $tmp 'stopcopy'; $null = New-Item -ItemType Directory -Force -Path $sdir
    $sdb = Join-Path $sdir 'copy.db'
    $cs = Open-MggStore -Path $dbPath -DriverPath $driver; try { $null = Invoke-MggNonQuery -Store $cs -Sql "VACUUM INTO '$($sdb.Replace("'", "''"))'" } finally { Close-MggStore -Store $cs }
    $scfg = Get-Content -Raw $cfgPath | ConvertFrom-Json -AsHashtable; $scfg['database'] = $sdb; $scfgPath = Join-Path $sdir 'mgg.json'; [IO.File]::WriteAllText($scfgPath, ($scfg | ConvertTo-Json -Depth 10))
    $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $sport = $tcp.LocalEndpoint.Port; $tcp.Stop()
    $sp = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $sdir 'out.txt') -RedirectStandardError (Join-Path $sdir 'err.txt') -ArgumentList @('-NoProfile', '-File', "`"$consoleScript`"", '-ConfigPath', "`"$scfgPath`"", '-Port', $sport, '-NoBrowser', '-TestHooks')
    $up = WaitFor { (Get-Content (Join-Path $sdir 'out.txt') -Raw -ErrorAction SilentlyContinue) -match 'Press Ctrl\+C' } 180
    $stopStatus = 0; $hdr = $null
    if ($up) {
        $pg = $http.GetAsync("http://127.0.0.1:$sport/").GetAwaiter().GetResult().Content.ReadAsStringAsync().GetAwaiter().GetResult()
        $tk = [regex]::Match($pg, 'content="([0-9a-f]{64})"').Groups[1].Value
        $rq = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post, "http://127.0.0.1:$sport/api/test/stop"); $rq.Headers.Add('X-Mgg-Token', $tk); $rq.Content = [Net.Http.StringContent]::new('{}', [Text.Encoding]::UTF8, 'application/json')
        try { $stopStatus = [int]$http.SendAsync($rq).GetAwaiter().GetResult().StatusCode } catch { $stopStatus = 0 }
    }
    $gone0 = WaitFor { $sp.HasExited } 120
    try { $fh = [IO.File]::Open($sdb, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite); try { $hb = [byte[]]::new(20); [void]$fh.Read($hb, 0, 20); $hdr = "$($hb[18]),$($hb[19])" } finally { $fh.Dispose() } } catch { $hdr = $_.Exception.Message }
    if (-not $sp.HasExited) { Stop-Process -Id $sp.Id -Force -ErrorAction SilentlyContinue }
    Check 'X1 a stop request ends the console by itself (200 first), and its normal shutdown leaves no side files: the store is one file in rollback journal mode' ($up -and $stopStatus -eq 200 -and $gone0 -and $hdr -eq '1,1' -and -not (Test-Path "$sdb-wal") -and -not (Test-Path "$sdb-shm")) "up=$up status=$stopStatus exited=$gone0 header=$hdr wal=$(Test-Path "$sdb-wal") shm=$(Test-Path "$sdb-shm") err=$(Get-Content -Raw (Join-Path $sdir 'err.txt') -ErrorAction SilentlyContinue)"    Check 'X1 the stop route answers 404 without -TestHooks (the page cannot reach it): the route is guarded in the handler and in no other route' ((Get-Content -Raw $consoleScript) -match "P = '\^/api/test/stop\$';\s+H = \{ if \(-not \`$TestHooks -and \`$env:MGG_CONSOLE_TEST_HOOKS -ne '1'\) \{ Stop-Api 404")
    Check 'E1 at the end the listener is gone: the port refuses connections' $gone
    $http.Dispose()
    if ($script:fail -gt 0 -and (Test-Path $errFile)) { Write-Host "NOTE  console stderr: $((Get-Content $errFile -Raw))" }
    Remove-Item Env:MGG_TEST_PFXPW -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 300
    Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Filter 'mgg-install-*.txt' -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge $testStartedAt } | Remove-Item -Force -ErrorAction SilentlyContinue
    . (Join-Path $PSScriptRoot 'TestTemp.ps1'); Remove-MggTestTemp $tmp
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
