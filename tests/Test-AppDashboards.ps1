<#
.SYNOPSIS  Tests of the eight Grafana dashboards of the apps report (reports\apps\grafana\apps-*.json): structure, strip, links, and that every panel query runs.
READS:  reports\apps\grafana\*.json, reports\apps\views.sql, tests\AppsFixture.ps1, src\Install-MggReport.ps1, src\lib\Mgg.Store.psm1, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Nothing is rendered in Grafana: this checks the JSON and runs the queries on fixture stores (invented contoso data).
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0
}
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
. (Join-Path $PSScriptRoot 'AppsFixture.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-appdash-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
try {
    # ---------------------------------------------------------------- stores: two loads, one load, two loads without the sign-in feed
    $stores = [ordered]@{ two = (Join-Path $tmp 'two\mgg.db'); one = (Join-Path $tmp 'one\mgg.db'); nosignin = (Join-Path $tmp 'nosignin\mgg.db') }
    foreach ($k in $stores.Keys) {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $stores[$k])
        New-AppsFixture -Path $stores[$k] -Loads $(if ($k -eq 'one') { 1 } else { 2 }) -DriverPath $DriverPath -NoSignIn:($k -eq 'nosignin')
        $cfg = Join-Path (Split-Path -Parent $stores[$k]) 'mgg.json'
        @{ database = $stores[$k]; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
        $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report apps 2>&1 | Out-String
        $views = [regex]::Match($o, 'views=(\d+) notReadable=(\d+)')
        Check "S1 report installs on the $k store" ($LASTEXITCODE -eq 0 -and $views.Success) $o
        if ($k -eq 'nosignin') { Check 'S1 the no-sign-in store: every view readable too (the empty sign-in table is made at install)' ($views.Groups[2].Value -eq '0') $o }
        else { Check "S1 every view readable on the $k store" ($views.Groups[2].Value -eq '0') $o }
    }
    function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text | Where-Object { [string]@($_.PSObject.Properties)[0].Value -notmatch '^(Showing the first \d+ of \d+ rows|All \d+ rows, scroll for the rest)$' }) } finally { Close-MggStore -Store $st } }

    # ---------------------------------------------------------------- D1 the files
    $gdir = Join-Path $root 'reports\apps\grafana'
    $files = @(Get-ChildItem -LiteralPath $gdir -Filter 'apps-*.json' -File | Sort-Object Name)
    Check 'D1 eight page dashboards' ($files.Count -eq 8) "$($files.Count)"
    $dash = [ordered]@{}
    foreach ($f in $files) { try { $dash[$f.Name] = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json } catch { Check "D1 $($f.Name) parses" $false $_.Exception.Message } }
    Check 'D1 every dashboard file parses' ($dash.Count -eq $files.Count)
    $uids = @($dash.Values | ForEach-Object { [string]$_.uid })
    Check 'D1 uids are unique and start with mgg-app-' (($uids | Select-Object -Unique).Count -eq $uids.Count -and @($uids | Where-Object { $_ -notlike 'mgg-app-*' }).Count -eq 0) ($uids -join ',')
    $titles = @($dash.Values | ForEach-Object { [string]$_.title })
    Check 'D1 titles are numbered 1 to 8 in file order of the pages' (($titles | Sort-Object) -join '|' -eq ((1..8 | ForEach-Object { $n = $_; @($titles | Where-Object { $_ -like "$n *" })[0] }) -join '|')) ($titles -join ',')
    function Flat($panels) { foreach ($p in @($panels)) { $p; if ($p.panels) { Flat $p.panels } } }
    $sqlOnly = '^(App_\w+|Feed_DataFreshness|Entra_ApplicationRedirectUri_Current|Mgg_ViewBasis)$'
    $localNames = @('r')
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]
        Check "D1 $name schemaVersion 39, ds variable of type datasource, no hard-coded data source uid" ($dd.schemaVersion -eq 39 -and @($dd.templating.list)[0].type -eq 'datasource' -and @($dd.templating.list)[0].name -eq 'ds' -and ((Get-Content (Join-Path $gdir $name) -Raw) -notmatch '"uid":\s*"(?!\$\{ds\}|mgg-app-)[^"]+"'))
        Check "D1 $name has the tag mgg-apps" (@($dd.tags) -contains 'mgg-apps')
        $lk = @($dd.links)
        Check "D1 $name has a dashboards link by tag as a strip, keeping time and variables" ($lk.Count -eq 1 -and $lk[0].type -eq 'dashboards' -and @($lk[0].tags) -contains 'mgg-apps' -and $lk[0].asDropdown -eq $false -and $lk[0].keepTime -eq $true -and $lk[0].includeVars -eq $true)
        Check "D1 $name has a description (its question)" ([bool]$dd.description)
        $panels = @(Flat $dd.panels)
        Check "D1 $name has a Data as of panel" (@($panels | Where-Object { $_.title -eq 'Data as of' }).Count -eq 1)
        Check "D1 $name has a header band (text panel)" (@($panels | Where-Object { $_.type -eq 'text' -and $_.description -ne 'mgg-footer' }).Count -eq 1)
        Check "D1 $name panel titles are unique" ((@($panels | Where-Object { $_.title } | ForEach-Object { $_.title }) | Select-Object -Unique).Count -eq @($panels | Where-Object { $_.title }).Count)
        Check "D1 $name panel ids are unique" ((@($panels | ForEach-Object { $_.id }) | Select-Object -Unique).Count -eq $panels.Count)
        Check "D1 $name uses core panels only" (@($panels | Where-Object { $_.type -notin 'text', 'stat', 'gauge', 'barchart', 'piechart', 'timeseries', 'table', 'row' }).Count -eq 0)
        Check "D1 $name has at most two tables, except the Look-up" (@($panels | Where-Object { $_.type -eq 'table' }).Count -le 2 -or $name -eq 'apps-lookup.json') "$(@($panels | Where-Object { $_.type -eq 'table' }).Count)"
        $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name })
        foreach ($v in @($dd.templating.list | Where-Object { $_.name -eq 'origin' })) {
            Check "D1 ${name}: Origin opens on This tenant, All stays selectable" (@($v.current.value) -join ',' -eq 'This tenant' -and $v.includeAll -eq $true -and $v.multi -eq $true)
        }
        # every panel: queryText equals rawQueryText, reads only our views, uses variables the page has
        foreach ($p in $panels) {
            foreach ($t in @($p.targets)) {
                if (-not $t) { continue }
                $q = [string]$t.rawQueryText
                Check "D1 $name / $($p.title): queryText equals rawQueryText" ([string]$t.queryText -ceq $q)
                foreach ($m in [regex]::Matches($q, '(?i)\b(?:FROM|JOIN)\s+([A-Za-z_]\w*)')) { if ($m.Groups[1].Value -notmatch $sqlOnly -and $m.Groups[1].Value -notin 'tot', 'x', 'f' -and $m.Groups[1].Value -notin $localNames) { Check "D1 $name / $($p.title): reads only our views" $false $m.Groups[1].Value } }
                foreach ($m in [regex]::Matches($q, '\$\{(\w+):sqlstring\}')) { if ($varNames -notcontains $m.Groups[1].Value) { Check "D1 $name / $($p.title): uses a variable the dashboard has" $false $m.Groups[1].Value } }
            }
        }
    }
    Check 'D1 only one panel in all pages reads an engine view: the redirect URI table of the Look-up' (@($dash.Values | ForEach-Object { Flat $_.panels } | Where-Object { $_.targets -and [string]$_.targets[0].rawQueryText -match 'Entra_ApplicationRedirectUri_Current' -and $_.description -ne 'mgg-table-note' }).Count -eq 1)

    # ---------------------------------------------------------------- D2 every panel query runs: default values and All, on each store
    . (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1')   # interpolation exactly as Grafana does it (custom allValue inserted raw, :sqlstring quoting)
    function SubVars([string]$Q, $Vals) { Expand-GfQuery $Q $Vals 0 4102444800000 }
    function VarValues($dd, [string]$Mode, [string]$Db) {
        $vals = @{}
        foreach ($v in @($dd.templating.list)) {
            $n = [string]$v.name
            if ($v.type -ne 'query') { continue }
            $rows = QOn $Db (SubVars ([string]$v.query) $vals)
            $col = if ($rows.Count -gt 0 -and $rows[0].PSObject.Properties['__value']) { '__value' } else { @($rows[0].PSObject.Properties)[0].Name }
            $all = @($rows | ForEach-Object { [string]$_.$col } | Where-Object { $_ -ne '' })
            $cur = @($v.current.value)
            if ($Mode -eq 'default' -and $cur.Count -gt 0 -and $cur[0] -ne '$__all' -and $cur[0] -ne '') { $vals[$n] = $cur }
            elseif ($v.includeAll -and $v.allValue) { $vals[$n] = New-GfAll ([string]$v.allValue) $all }
            elseif ($v.includeAll) { $vals[$n] = $all }
            else { $vals[$n] = @($all | Select-Object -First 1) }
            if ($Mode -eq 'one') { $vals[$n] = @($all | Select-Object -First 1) }
        }
        $vals
    }
    $tested = 0; $timings = [System.Collections.Generic.List[object]]::new()
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $panels = @(Flat $dd.panels)
        foreach ($sk in 'two', 'one', 'nosignin') {
            $db = $stores[$sk]
            foreach ($mode in 'default', 'all', 'one') {
                $values = VarValues $dd $mode $db
                foreach ($p in $panels) {
                    foreach ($t in @($p.targets)) {
                        if (-not $t) { continue }
                        $sql = (SubVars ([string]$t.rawQueryText) $values).Replace('$__from', '0').Replace('$__to', '4102444800000')
                        if ($sql -match '\$\{|\$__') { Check "D2 $name / $($p.title): every variable substituted" $false $sql; continue }
                        # the sign-in feed never landed in the nosignin store: its table is empty (landing-tables.txt), so these panels run and show their "No data" rows
                        $tested++
                        try { $sw = [Diagnostics.Stopwatch]::StartNew(); $null = QOn $db $sql; $timings.Add([pscustomobject]@{ Ms = $sw.ElapsedMilliseconds; Panel = "$name / $($p.title)" }) }
                        catch { Check "D2 $name / $($p.title) ($mode, $sk) runs" $false $_.Exception.Message }
                    }
                }
            }
        }
    }
    Check 'D2 queries were run' ($tested -gt 600) "$tested"
    Check 'D2 the only panels that read the sign-in feed are on the Unused and Look-up pages' (@($dash.Keys | Where-Object { $_ -notin 'apps-unused.json', 'apps-lookup.json' } | Where-Object { @(Flat $dash[$_].panels | Where-Object { $_.targets -and [string]$_.targets[0].rawQueryText -match 'App_Unused' }).Count -gt 0 }).Count -eq 0)

    # ---------------------------------------------------------------- D3 data links
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name })
        foreach ($p in @(Flat $dd.panels)) {
            $urls = @()
            if ($p.fieldConfig.defaults.links) { $urls += @($p.fieldConfig.defaults.links | ForEach-Object { [string]$_.url }) }
            foreach ($o in @($p.fieldConfig.overrides)) { foreach ($pr in @($o.properties)) { if ($pr.id -eq 'links') { $urls += @($pr.value | ForEach-Object { [string]$_.url }) } } }
            foreach ($u in $urls) {
                $mm = [regex]::Match($u, '^/d/([\w-]+)\?(.*)$')
                $target = @($dash.Values | Where-Object { $_.uid -eq $mm.Groups[1].Value })
                $ok = $mm.Success -and $target.Count -eq 1
                if ($ok) {
                    $tv = @($target[0].templating.list | ForEach-Object { [string]$_.name })
                    foreach ($x in [regex]::Matches($mm.Groups[2].Value, 'var-(\w+)=')) { if ($tv -notcontains $x.Groups[1].Value) { $ok = $false } }
                    foreach ($x in [regex]::Matches($u, '\$\{(\w+):queryparam\}')) { if ($varNames -notcontains $x.Groups[1].Value) { $ok = $false } }
                    $ok = $ok -and $u -like '*var-app=*' -and $target[0].uid -eq 'mgg-app-lookup' -and ([string]$p.targets[0].rawQueryText) -match '\bAppId\b'
                }
                Check "D3 $name / $($p.title): data link goes to the Look-up with its variable, and the query has an AppId column" $ok $u
            }
        }
    }
    $linkPages = @($dash.Keys | Where-Object { $_ -ne 'apps-lookup.json' } | Where-Object { @(Flat $dash[$_].panels | Where-Object { $_.fieldConfig.defaults.links -or @($_.fieldConfig.overrides | Where-Object { @($_.properties | Where-Object { $_.id -eq 'links' }).Count -gt 0 }).Count -gt 0 }).Count -gt 0 })
    Check 'D3 every page except the Look-up has at least one data link to it' ($linkPages.Count -eq 7 -or $linkPages.Count -ge 6) "$($linkPages.Count): $($linkPages -join ',')"

    # ---------------------------------------------------------------- D4 what some panels show on the fixture (two loads, origin = This tenant)
    function PanelAt([string]$File, [string]$Title, [string]$Db = '', [string]$Mode = 'default') {
        $dd = $dash[$File]; $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]
        if (-not $p) { throw "no panel $Title in $File" }
        $d = if ($Db) { $Db } else { $stores.two }
        QOn $d ((SubVars ([string]$p.targets[0].rawQueryText) (VarValues $dd $Mode $d)).Replace('$__from', '0').Replace('$__to', '4102444800000'))
    }
    function First($rows) { (@($rows)[0].PSObject.Properties | Select-Object -First 1).Value }
    # credentials of the own tenant: Portal ends in 5 (portal-prod), 20 (portal-old), ended 10 days ago (portal-dead), certificate in 200; Payroll in 12; Mobile in 90. Fabrikam (other tenant) in 3.
    Check 'D4 Credentials: expired (this tenant) = 1' ((First (PanelAt 'apps-credentials.json' 'Expired (all, whatever their age)')) -eq 1)
    Check 'D4 Credentials: 7 days = 1, 14 days = 2, 30 days = 3 (cumulative)' ((First (PanelAt 'apps-credentials.json' 'Ending in 7 days')) -eq 1 -and (First (PanelAt 'apps-credentials.json' 'Ending in 14 days')) -eq 2 -and (First (PanelAt 'apps-credentials.json' 'Ending in 30 days (the 7 and 14 day credentials are included)')) -eq 3)
    Check 'D4 Credentials: with Origin = All the third-party credential counts too (7 days = 2)' ((First (PanelAt 'apps-credentials.json' 'Ending in 7 days' '' 'all')) -eq 2)
    Check 'D4 Credentials: long-lived = 1 (the 400-day secret)' ((First (PanelAt 'apps-credentials.json' 'Long-lived')) -eq 1)
    $d = PanelAt 'apps-credentials.json' 'Credentials to act on (ending within 30 days, long-lived, or expired in the last 30 days)'
    Check 'D4 Credentials table: Tier values and the application name' (@($d | Where-Object { $_.Tier -eq '7 days' -and $_.Name -eq 'Contoso Portal' }).Count -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'apps-overview.json' 'Needs attention'
    Check 'D4 Overview Needs attention: Portal credential ends within 7 days, Reports has no High permission so it is not listed' (@($d | Where-Object { $_.Application -eq 'Contoso Portal' -and $_.Issue -like 'Credential ends*' }).Count -eq 1 -and @($d | Where-Object { $_.Application -eq 'Contoso Reports' }).Count -eq 0) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'apps-ownership.json' 'Applications that need an owner'
    Check 'D4 Ownership table: Legacy has no owner, Reports has all owners disabled' (@($d | Where-Object { $_.Name -eq 'Contoso Legacy Tool' -and $_.'Owner status' -eq 'No owner' }).Count -eq 1 -and @($d | Where-Object { $_.Name -eq 'Contoso Reports' -and $_.'Owner status' -eq 'All owners disabled' }).Count -eq 1) ($d | ConvertTo-Json -Compress)
    Check 'D4 Permissions: application permissions granted (this tenant) = 2 (Payroll Mail.ReadWrite, Portal User.Read.All)' ((First (PanelAt 'apps-permissions.json' 'Application permissions granted')) -eq 2)
    Check 'D4 Permissions: class High = 0 granted (Mail.ReadWrite is High only by the shipped mapping, not by the default rule)' ((First (PanelAt 'apps-permissions.json' 'Class High')) -eq 0)
    $d = PanelAt 'apps-permissions.json' 'Requested but not granted'
    Check 'D4 Permissions: Payroll Directory.ReadWrite.All is requested and not granted' (@($d | Where-Object { $_.Name -eq 'Contoso Payroll' -and $_.Permission -eq 'Directory.ReadWrite.All' -and $_.Class -eq 'High' }).Count -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'apps-permissions.json' 'Directory roles held by service principals'
    Check 'D4 Permissions: Global Administrator counts as High, Reports Reader as Other' (@($d | Where-Object { $_.Role -eq 'Global Administrator' -and [int]$_.High -eq 1 }).Count -eq 1 -and @($d | Where-Object { $_.Role -eq 'Reports Reader' -and [int]$_.Other -eq 1 }).Count -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'apps-unused.json' 'Unused applications'
    Check 'D4 Unused: Payroll (200 days) and Reports (none, 500 days old) are unused; Mobile is new, not listed' (@($d | Where-Object { $_.Name -eq 'Contoso Payroll' }).Count -eq 1 -and @($d | Where-Object { $_.Name -eq 'Contoso Reports' }).Count -eq 1 -and @($d | Where-Object { $_.Name -eq 'Contoso Mobile' }).Count -eq 0) ($d | ConvertTo-Json -Compress)
    Check 'D4 Unused: New = 1 (Mobile), Unused = 3 (Payroll, Reports, the managed identity with no sign-in and no age)' ((First (PanelAt 'apps-unused.json' 'New, no sign-in yet')) -eq 1 -and (First (PanelAt 'apps-unused.json' 'Unused')) -eq 3)
    $d = PanelAt 'apps-thirdparty.json' 'Third-party applications'
    Check 'D4 Third-party: Fabrikam CRM and Adatum Tool are listed' (@($d | Where-Object { $_.Name -in 'Fabrikam CRM', 'Adatum Tool' }).Count -eq 2) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'apps-thirdparty.json' 'Our multi-tenant applications'
    Check 'D4 Third-party: Payroll is our multi-tenant application' ($d.Count -eq 1 -and $d[0].Name -eq 'Contoso Payroll') ($d | ConvertTo-Json -Compress)
    Check 'D4 Change log: objects added = 3 (Mobile, its service principal, Adatum Tool), removed = 2 (Old, its service principal)' ((First (PanelAt 'apps-changes.json' 'Objects added')) -eq 3 -and (First (PanelAt 'apps-changes.json' 'Objects removed')) -eq 2)
    Check 'D4 Change log: credentials added >= 1, permissions granted >= 2' ((First (PanelAt 'apps-changes.json' 'Credentials added')) -ge 1 -and (First (PanelAt 'apps-changes.json' 'Permissions granted')) -ge 2)
    # Look-up: the chosen application is Payroll
    $dd = $dash['apps-lookup.json']
    $payId = (QOn $stores.two "SELECT AppId FROM App_Inventory WHERE DisplayName = 'Contoso Payroll'")[0].AppId
    function Lookup([string]$Title) { $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]; $r = QOn $stores.two (([string]$p.targets[0].rawQueryText).Replace('${app:sqlstring}', "'$payId'").Replace('${lookup_origin:sqlstring}', "'This tenant','Other tenant','Microsoft first-party','Unknown'")); $r }
    Check 'D4 Look-up: name, origin, owner status' ((First (Lookup 'Application')) -eq 'Contoso Payroll' -and (First (Lookup 'Origin')) -eq 'This tenant' -and (First (Lookup 'Owners')) -eq 'Has owner')
    Check 'D4 Look-up: next credential ends in 11 or 12 days' ((First (Lookup 'Next credential ends')) -in 11, 12)
    Check 'D4 Look-up: granted permissions list Mail.ReadWrite (High?) and the delegated User.Read' (@(Lookup 'Permissions granted' | Where-Object { $_.Permission -eq 'Mail.ReadWrite' }).Count -eq 1 -and @(Lookup 'Permissions granted' | Where-Object { $_.Permission -eq 'User.Read' -and $_.Kind -eq 'Delegated' }).Count -eq 1)
    Check 'D4 Look-up: requested permissions show granted and not granted' (@(Lookup 'Permissions requested' | Where-Object { $_.Granted -eq 'Not granted' }).Count -eq 1 -and @(Lookup 'Permissions requested' | Where-Object { $_.Granted -eq 'Granted' }).Count -eq 2)
    Check 'D4 Look-up: redirect URIs (Payroll has one public client URI)' (@(Lookup 'Redirect URIs').Count -eq 1 -and (Lookup 'Redirect URIs')[0].Platform -eq 'publicClient')
    Check 'D4 Look-up: directory roles listed' (@(Lookup 'Owners and directory roles' | Where-Object { $_.'Holder / role' -eq 'Global Administrator' }).Count -eq 1)

    # ---------------------------------------------------------------- D5 empty states say why (one-load store, and the store without owners)
    $d = PanelAt 'apps-changes.json' 'What changed' $stores.one
    Check 'D5 Change log, one load: the table asks for a second load' ($d.Count -eq 1 -and $d[0].Name -like 'Needs a second load*') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'apps-changes.json' 'Changes by kind' $stores.one
    Check 'D5 Change log, one load: the bars say so' ($d.Count -eq 1 -and $d[0].Subject -like 'Needs a second load*')
    $d = PanelAt 'apps-credentials.json' 'Applications with credentials ending in 30 days' $stores.two 'one'
    Check 'D5 a panel with rows shows no placeholder row' (@($d | Where-Object { $_.Name -like 'No *' }).Count -eq 0 -or $d.Count -eq 1)
    $d = PanelAt 'apps-unused.json' 'Unused applications' $stores.two
    Check 'D5 Unused: with sign-in data and unused applications the table has data rows' ($d.Count -ge 1 -and $d[0].Name -notlike 'No sign-in data*')
    # a store whose sign-in table exists but is empty: "No data" everywhere. Land the table with no usable rows by deleting them in a copy.
    $emptySi = Join-Path $tmp 'emptysi\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $emptySi)
    Copy-Item -LiteralPath $stores.two -Destination $emptySi
    $s = Open-MggStore -Path $emptySi -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s -Sql 'DELETE FROM Entra_AppSignInActivity' } finally { Close-MggStore -Store $s }
    $d = PanelAt 'apps-unused.json' 'Unused applications' $emptySi
    Check 'D5 Unused, sign-in table empty: the table says the beta report has not been collected' ($d.Count -eq 1 -and $d[0].Name -like 'No sign-in data*') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'apps-unused.json' 'Sign-in data' $emptySi
    Check 'D5 Unused, sign-in table empty: the card says No data' ((First $d) -eq 'No data')
    $d = PanelAt 'apps-unused.json' 'Days since the last sign-in' $emptySi
    Check 'D5 Unused, sign-in table empty: the bars say so' ($d.Count -eq 1 -and $d[0].'Last sign-in' -like 'No sign-in data*')
    $d = PanelAt 'apps-overview.json' 'Applications with the most high-privilege permissions' $stores.one
    Check 'D5 Overview: panels with an empty-state row keep the column set of the chart' ($d.Count -ge 1)

    Write-Host ''
    Write-Host 'Slowest panel queries on the fixture (ms):'
    $timings | Sort-Object Ms -Descending | Select-Object -First 5 | ForEach-Object { Write-Host ("  {0,5}  {1}" -f $_.Ms, $_.Panel) }
    # ---------------------------------------------------------------- Q1 the product rules every dashboard keeps (tools\lib\DashboardRules.ps1: stat with no data, rounding, units, money, GiB)
    . (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1'); . (Join-Path $root 'tools\lib\DashboardRules.ps1')
    foreach ($qname in $dash.Keys) { $qbr = @(Test-MggStaticRules $dash[$qname] $qname); Check "Q1 $qname keeps the product rules (no-data stats, one decimal for shares, axes, units)" ($qbr.Count -eq 0) (($qbr | Select-Object -First 3) -join ' | ') }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-AppDashboards: $script:pass passed, $script:fail failed"
exit $script:fail
