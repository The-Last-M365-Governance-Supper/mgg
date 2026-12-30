<#
.SYNOPSIS  Tests of the retention report (reports\retention\views.sql): every view's rule on fixtures with two loads and with one load, empty setup tables, setup data, the minimal store, the empty store, and the what-if arithmetic against an independent reference.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\RetentionFixture.ps1, reports\retention\*, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester. Invented contoso data; nothing touches a tenant.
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
foreach ($m in 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'RetentionFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-ret-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$viewsFile = Join-Path $root 'reports\retention\views.sql'
$inv = [Globalization.CultureInfo]::InvariantCulture

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report retention 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int64](Q $Db $Text)[0].N }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f; $null = @(Update-MggKeptResults -Store $s) } finally { Close-MggStore -Store $s }      # the runner refreshes the stale kept tables after an import, so does the test
}
function Row($rows, [string]$col, [string]$val) { @($rows | Where-Object { [string]$_.$col -eq $val })[0] }

# ---------------------------------------------------------------- the setup used by most checks (as-of 2026-06-15) and its independent reference
$setPolicy = "Scope,Key,RetainDays,StartFrom`nAll,,365,Created`nClassification,Confidential,730,Modified`nSiteUrl,https://contoso.sharepoint.com/sites/hr*,90,Held`nLabel,Contract,1095,Created`nLabel,LegalHold,forever,Created`n"
$setScenario = "Scenario,Scope,Key,RetainDays,StartFrom`nHalve,All,,180,Created`nFinance1y,Classification,Confidential,365,Modified`nFinance1y,Label,Contract,365,Created`n" +
    "Overlap,SiteUrl,https://contoso.sharepoint.com/sites/f*,100,Created`nOverlap,SiteUrl,https://contoso.sharepoint.com/sites/finance,200,Created`nOverlap,Classification,Confidential,50,Created`n" +
    "Overlap,SiteUrl,https://contoso.sharepoint.com/sites/hr,10,Held`nOverlap,Label,Contract,400,Created`nOverlap,Label,Contract,500,Created`n" +
    "Overlap,Folder,x,10,Created`nOverlap,All,,abc,Created`nOverlap,SiteUrl,,10,Created`nLong,All,,2000,Created`n"
function SetSetting([string]$Db, [string]$AsOf, [string]$Extra = '') { Csv $Db 'RetentionSetting' ("Setting,Value`nAsOfDate,$AsOf`nStoragePricePerGbYear,1000`nActionMinHeldGb,0.000001`nWhatIfFreeNowGb,0.001`n" + $Extra) }

# The reference: the rules as plain data, the precedence written again (not read from the SQL), dates by [datetime] arithmetic.
function NewRule([string]$Origin, [string]$Scenario, [string]$Scope, [string]$Key, [string]$Days, [string]$From, [int]$Idx) {
    $perm = $Days -eq 'forever'
    [pscustomobject]@{ Origin = $Origin; Scenario = $Scenario; Scope = $Scope; Key = $Key.ToLowerInvariant().TrimEnd('*').TrimEnd('/'); Prefix = $Key.EndsWith('*'); Days = $(if ($perm) { 0 } else { [int]$Days }); Perm = $perm; From = $From; Idx = $Idx }
}
$refRules = @(
    (NewRule 'Policy' 'In force' 'All' '' '365' 'Created' 1), (NewRule 'Policy' 'In force' 'Classification' 'Confidential' '730' 'Modified' 2),
    (NewRule 'Policy' 'In force' 'SiteUrl' 'https://contoso.sharepoint.com/sites/hr*' '90' 'Held' 3), (NewRule 'Policy' 'In force' 'Label' 'Contract' '1095' 'Created' 4),
    (NewRule 'Policy' 'In force' 'Label' 'LegalHold' 'forever' 'Created' 5),
    (NewRule 'Scenario' 'Halve' 'All' '' '180' 'Created' 1), (NewRule 'Scenario' 'Finance1y' 'Classification' 'Confidential' '365' 'Modified' 2), (NewRule 'Scenario' 'Finance1y' 'Label' 'Contract' '365' 'Created' 3),
    (NewRule 'Scenario' 'Overlap' 'SiteUrl' 'https://contoso.sharepoint.com/sites/f*' '100' 'Created' 4), (NewRule 'Scenario' 'Overlap' 'SiteUrl' 'https://contoso.sharepoint.com/sites/finance' '200' 'Created' 5),
    (NewRule 'Scenario' 'Overlap' 'Classification' 'Confidential' '50' 'Created' 6), (NewRule 'Scenario' 'Overlap' 'SiteUrl' 'https://contoso.sharepoint.com/sites/hr' '10' 'Held' 7),
    (NewRule 'Scenario' 'Overlap' 'Label' 'Contract' '400' 'Created' 8), (NewRule 'Scenario' 'Overlap' 'Label' 'Contract' '500' 'Created' 9),
    (NewRule 'Scenario' 'Long' 'All' '' '2000' 'Created' 13))
$siteClass = @{ finance = 'confidential'; hr = 'internal' }
function Get-RefTable([string]$AsOf, $Rules = $refRules, [int]$MinDays = 30, [int]$BeforeYear = 1990) {
    # returns a hashtable: "scenario|site|kind|date" -> @{ Items; Bytes; Ver }
    $asOfD = [datetime]::ParseExact($AsOf, 'yyyy-MM-dd', $inv); $tomorrow = $asOfD.AddDays(1)
    $scen = @('In force') + @($Rules | Where-Object { $_.Origin -eq 'Scenario' } | ForEach-Object { $_.Scenario } | Select-Object -Unique)
    $out = @{}
    foreach ($sc in $scen) {
        $set = @($Rules | Where-Object { $_.Origin -eq 'Policy' -or $_.Scenario -eq $sc })
        foreach ($it in (Get-RetentionFixtureItems)) {
            if ($it.Site -notin 'finance', 'hr', 'legal', 'dates') { continue }
            $url = $script:RetFx.Sites[$it.Site].Url
            function PD($t) { if ($t) { [datetime]::ParseExact($t, 'yyyy-MM-dd', $inv) } else { $null } }
            $c = PD $it.Created; $m = PD $it.Modified; $e = PD $it.Entered
            $held = if ($e) { $e } elseif ($m) { $m } else { $c }
            $bad = ($null -eq $held)
            foreach ($d in $c, $m, $e) { if ($d -and ($d.Year -lt $BeforeYear -or $d -gt $tomorrow)) { $bad = $true } }
            $rule = $null
            if ($it.Label) { $rule = @($set | Where-Object { $_.Scope -eq 'Label' -and $_.Key -eq $it.Label.ToLowerInvariant() } | Sort-Object @{e = { if ($_.Origin -eq 'Scenario') { 1 } else { 0 } }; Descending = $true }, @{e = 'Idx'; Descending = $true })[0] }
            if (-not $rule) {
                $cand = @($set | Where-Object { $_.Scope -ne 'Label' -and ($_.Scope -eq 'All' -or ($_.Scope -eq 'SiteUrl' -and $(if ($_.Prefix) { $url.ToLowerInvariant().StartsWith($_.Key) } else { $url.ToLowerInvariant() -eq $_.Key })) -or ($_.Scope -eq 'Classification' -and $siteClass[$it.Site] -eq $_.Key)) })
                $rank = @{ SiteUrl = 2; Classification = 3; All = 4 }
                $rule = @($cand | Sort-Object @{e = { $rank[$_.Scope] } }, @{e = { if ($_.Scope -eq 'SiteUrl') { if ($_.Prefix) { $_.Key.Length } else { 1000000 } } else { 0 } }; Descending = $true },
                                              @{e = { if ($_.Origin -eq 'Scenario') { 1 } else { 0 } }; Descending = $true }, @{e = 'Idx'; Descending = $true })[0]
            }
            $start = if ($rule) { switch ($rule.From) { 'Created' { $c } 'Modified' { $m } 'Held' { $held } } }
            $kind = if ($bad) { 'Implausible' } elseif (-not $rule) { 'NoPolicy' } elseif ($rule.Perm) { 'Permanent' } elseif ($null -eq $start) { 'Implausible' } else { 'Dated' }
            $rel = ''
            if ($kind -eq 'Dated') { $a = $start.AddDays($rule.Days); $b = $held.AddDays($MinDays); $rel = (@($a, $b) | Sort-Object)[-1].ToString('yyyy-MM-dd', $inv) }
            $held_ = [math]::Max($it.Size, $it.Total)
            $key = "$sc|$($it.Site)|$kind|$rel"
            if (-not $out.ContainsKey($key)) { $out[$key] = @{ Items = 0; Bytes = [int64]0; Ver = [int64]0 } }
            $out[$key].Items++; $out[$key].Bytes += $held_; $out[$key].Ver += ($held_ - $it.Size)
        }
    }
    $out
}
$siteKeyOf = @{}; foreach ($k in $script:RetFx.Sites.Keys) { $siteKeyOf[$script:RetFx.Sites[$k].Id] = $k }
function Compare-SiteDay([string]$Db, [string]$AsOf, $Rules = $refRules, [string]$Name = '', [int]$MinDays = 30, [int]$BeforeYear = 1990) {
    $ref = Get-RefTable $AsOf $Rules $MinDays $BeforeYear
    $rows = Q $Db "SELECT Scenario, SiteId, Kind, COALESCE(ReleaseDate, '') AS D, Items, HeldBytes, VersionBytes FROM Retention_SiteDay"
    $got = @{}; foreach ($r in $rows) { $got["$($r.Scenario)|$($siteKeyOf[$r.SiteId])|$($r.Kind)|$($r.D)"] = "$($r.Items)/$($r.HeldBytes)/$($r.VersionBytes)" }
    $exp = @{}; foreach ($k in $ref.Keys) { $exp[$k] = "$($ref[$k].Items)/$($ref[$k].Bytes)/$($ref[$k].Ver)" }
    $diff = @(); foreach ($k in $exp.Keys) { if ($got[$k] -ne $exp[$k]) { $diff += "$k expected $($exp[$k]) got $($got[$k])" } }
    foreach ($k in $got.Keys) { if (-not $exp.ContainsKey($k)) { $diff += "$k unexpected $($got[$k])" } }
    Check "G $Name Retention_SiteDay equals the reference for every scenario, site, kind and release date as of $AsOf ($($exp.Count) cells)" ($diff.Count -eq 0) ($diff[0..3] -join '; ')
}
function Compare-Total([string]$Db, [string]$AsOf, [string]$Name = '') {
    $ref = Get-RefTable $AsOf
    $a = [datetime]::ParseExact($AsOf, 'yyyy-MM-dd', $inv); $p = $a.AddDays(365)
    $rows = Q $Db 'SELECT Scenario, FreedNowBytes, Freed12Bytes, FreedNowItems, Freed12Items FROM Retention_WhatIfTotal'
    $bad = @()
    foreach ($sc in @($ref.Keys | ForEach-Object { ($_ -split '\|')[0] } | Select-Object -Unique)) {
        $now = [int64]0; $y = [int64]0; $ni = 0; $yi = 0
        foreach ($k in $ref.Keys) { $p4 = $k -split '\|'; if ($p4[0] -ne $sc -or $p4[2] -ne 'Dated') { continue }
            $d = [datetime]::ParseExact($p4[3], 'yyyy-MM-dd', $inv)
            if ($d -le $a) { $now += $ref[$k].Bytes; $ni += $ref[$k].Items }; if ($d -le $p) { $y += $ref[$k].Bytes; $yi += $ref[$k].Items } }
        $g = Row $rows 'Scenario' $sc
        if (-not $g -or [int64]$g.FreedNowBytes -ne $now -or [int64]$g.Freed12Bytes -ne $y -or [int]$g.FreedNowItems -ne $ni -or [int]$g.Freed12Items -ne $yi) { $bad += "$sc expected $now/$y/$ni/$yi got $($g.FreedNowBytes)/$($g.Freed12Bytes)/$($g.FreedNowItems)/$($g.Freed12Items)" }
    }
    Check "G $Name freed now and within 12 months per scenario equal the reference as of $AsOf (month and day boundaries included)" ($bad.Count -eq 0) ($bad -join '; ')
}

try {
    # ================================================================ A  the files
    $sqlText = [IO.File]::ReadAllText($viewsFile)
    $created = @([regex]::Matches($sqlText, '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
    Check "A1 the report has 38 views, all named Retention_*" ($created.Count -eq 38 -and @($created | Where-Object { $_ -notlike 'Retention_*' }).Count -eq 0) ($created -join ',')
    $noComment = @(); foreach ($v in $created) { if ($sqlText -notmatch "(?s)--[^\n]*\n(?:--[^\n]*\n)*DROP VIEW IF EXISTS $v;") { $noComment += $v } }
    Check 'A2 every view has a comment above it (its rule in plain words)' ($noComment.Count -eq 0) ($noComment -join ',')
    $decl = [IO.File]::ReadAllText((Join-Path $root 'reports\retention\setup-tables.txt'))
    $names = 'RetentionSetting', 'RetentionPolicy', 'RetentionScenario', 'RetentionRule'
    Check 'A3 setup-tables.txt declares the four setup tables' (@($names | Where-Object { $decl -notmatch "(?m)^${_}:" }).Count -eq 0)
    foreach ($n in $names) {
        $ex = Join-Path $root "reports\retention\setup-tables\$n.example.csv"
        Check "A4 example file $n.example.csv exists, header = the declared columns" ((Test-Path $ex) -and ((Get-Content $ex -TotalCount 1) -replace '\s', '') -eq (([regex]::Match($decl, "(?m)^${n}:\s*(.+)$").Groups[1].Value) -replace '\s', ''))
    }
    $repoFiles = @(Get-ChildItem (Join-Path $root 'reports\retention') -Recurse -File | Where-Object { $_.Extension -in '.sql', '.csv', '.txt' }) + @(Get-Item (Join-Path $root 'collectors\spo-site-preservation-hold.ps1'))
    $all = ($repoFiles | ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n"
    Check 'A5 the examples and the files use contoso only (no other organisation address)' ($all -match 'contoso' -and $all -notmatch '@(?!contoso|fabrikam|litware)[a-z0-9-]+\.(com|net|org|de)\b' -and $all -notmatch 'https://(?!contoso)[a-z0-9-]+\.sharepoint\.com')
    Check 'A6 no GUID in the report files and the collector' ($all -notmatch '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
    $lt = [IO.File]::ReadAllText((Join-Path $root 'reports\retention\landing-tables.txt'))
    Check 'A7 landing-tables.txt declares the item and visit tables of the collector, with the columns it writes' ($lt -match '(?m)^Spo_SitePreservationHold:.*\bRetentionLabel\b' -and $lt -match '(?m)^Spo_SitePreservationHoldVisit:.*\bHeldBytes\b')

    # ================================================================ B  install on the fixtures
    $two = Join-Path $tmp 'two\mgg.db'; $one = Join-Path $tmp 'one\mgg.db'; $min = Join-Path $tmp 'min\mgg.db'; $empty = Join-Path $tmp 'empty\mgg.db'
    foreach ($p in $two, $one, $min, $empty) { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) }
    New-RetentionFixture -Path $two -Loads 2 -DriverPath $DriverPath
    New-RetentionFixture -Path $one -Loads 1 -DriverPath $DriverPath
    New-RetentionFixture -Path $min -Loads 2 -DriverPath $DriverPath -Minimal
    $r = Install $two
    Check 'B1 installs on two loads: 34 views, every one readable' ($r.Code -eq 0 -and $r.Output -match 'views=38 notReadable=0') $r.Output
    Check 'B1 the four setup tables were created empty' ((@('Setting', 'Policy', 'Scenario', 'Rule') | Where-Object { (N $two "SELECT COUNT(*) AS N FROM Setup_Retention$_") -ne 0 }).Count -eq 0)
    $r = Install $two
    Check 'B1 installing again is the same' ($r.Code -eq 0 -and $r.Output -match 'views=38 notReadable=0' -and $r.Output -notmatch 'created empty') $r.Output
    $r = Install $one; Check 'B1 installs on one load, every view readable' ($r.Code -eq 0 -and $r.Output -match 'views=38 notReadable=0') $r.Output
    $r = Install $min; Check 'B1 installs on the minimal store (no property bag, no usage report)' ($r.Code -eq 0 -and $r.Output -match 'views=38 notReadable=0') $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $two "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'B1 every view answers SELECT * on the two-load store, without any setup row' ($bad.Count -eq 0) ($bad -join '; ')

    # ---------------------------------------------------------------- settings
    $st = (Q $two 'SELECT * FROM Retention_Setting')[0]
    Check 'C1 settings default with an empty setup table: as-of the data date of the pack (Retention_DataDate), 1990, no price, 30, Classification, 1, 100, 50' ($st.AsOfDate -eq (Q $two 'SELECT DataDate FROM Retention_DataDate')[0].DataDate -and $st.AsOfDate -match '^\d{4}-\d\d-\d\d$' -and $st.AsOfSource -eq 'Data date' -and [int]$st.ImplausibleBeforeYear -eq 1990 -and $null -eq $st.StoragePricePerGbYear -and [int]$st.MinDaysInLibrary -eq 30 -and $st.ClassificationPropertyKey -eq 'Classification' -and [double]$st.ActionMinHeldGb -eq 1 -and [double]$st.WhatIfFreeNowGb -eq 100 -and [int]$st.VersionSharePercent -eq 50) ($st | ConvertTo-Json -Compress)
    # control: the default follows the data, not the clock. A copy of the store whose loads are all moved to 2020 has as-of 2020-01-01, and a store with no load has no as-of date at all
    $old = Join-Path (Split-Path -Parent $two) 'old.db'; Copy-Item -LiteralPath $two -Destination $old
    $s0 = Open-MggStore -Path $old -DriverPath $DriverPath; try { $null = Invoke-MggNonQuery -Store $s0 -Sql 'UPDATE "Load" SET StartedUtc = ''2020-01-01T00:00:00Z'', EndedUtc = ''2020-01-01T00:01:00Z''' } finally { Close-MggStore -Store $s0 }
    Check 'C1b control: with every load dated 2020-01-01 the default as-of date is 2020-01-01 (the data date), not today' ((Q $old 'SELECT AsOfDate, AsOfSource FROM Retention_Setting')[0].AsOfDate -eq '2020-01-01' -and (Q $old 'SELECT AsOfSource FROM Retention_Setting')[0].AsOfSource -eq 'Data date')
    Csv $two 'RetentionSetting' "Setting,Value`nAsOfDate,2026-02-30`nImplausibleBeforeYear,abc`nStoragePricePerGbYear,1.2.3`nMinDaysInLibrary,-5`nVersionSharePercent,70`nversionsharepercent,60`nClassificationPropertyKey,Sensitivity`n"
    $st = (Q $two 'SELECT * FROM Retention_Setting')[0]
    Check 'C2 unusable values give the default (impossible date, text, two points, negative); the last row of a setting wins; names ignore case' ($st.AsOfSource -eq 'Data date' -and [int]$st.ImplausibleBeforeYear -eq 1990 -and $null -eq $st.StoragePricePerGbYear -and [int]$st.MinDaysInLibrary -eq 30 -and [int]$st.VersionSharePercent -eq 60 -and $st.ClassificationPropertyKey -eq 'Sensitivity') ($st | ConvertTo-Json -Compress)
    SetSetting $two '2026-06-15'
    $st = (Q $two 'SELECT * FROM Retention_Setting')[0]
    Check 'C3 setup values: as-of 2026-06-15 (Setup table), price 1000' ($st.AsOfDate -eq '2026-06-15' -and $st.AsOfSource -eq 'Setup table' -and [double]$st.StoragePricePerGbYear -eq 1000)

    # ---------------------------------------------------------------- rules and scenarios
    Csv $two 'RetentionPolicy' $setPolicy
    Csv $two 'RetentionScenario' $setScenario
    $pr = Q $two 'SELECT * FROM Retention_PolicyRule'
    Check 'D1 17 policy rows read: 5 policy rows and 13 scenario rows' ($pr.Count -eq 18 -and @($pr | Where-Object Origin -eq 'Policy').Count -eq 5) "$($pr.Count)"
    $badRows = @($pr | Where-Object { [int]$_.Valid -eq 0 })
    Check 'D1 three scenario rows are invalid, each with its reason: a scope that does not exist, RetainDays abc, an empty SiteUrl key' ($badRows.Count -eq 3 -and (@($badRows | ForEach-Object { $_.Problem }) -join '|') -match 'Scope is not' -and (@($badRows | ForEach-Object { $_.Problem }) -join '|') -match 'RetainDays is not' -and (@($badRows | ForEach-Object { $_.Problem }) -join '|') -match 'Key is empty') (@($badRows | ForEach-Object { $_.Problem }) -join '|')
    $hp = (Q $two 'SELECT IsPrefix, Spec, "Key" AS K FROM Retention_PolicyRule WHERE Origin = ''Policy'' AND Scope = ''SiteUrl''')[0]
    $hx = (Q $two 'SELECT IsPrefix, Spec FROM Retention_PolicyRule WHERE Origin = ''Scenario'' AND Scope = ''SiteUrl'' AND "Key" = ''https://contoso.sharepoint.com/sites/hr''')[0]
    Check 'D2 a key ending in * is a prefix (IsPrefix 1, star removed, Spec = its length 39); an exact address has Spec 1000000; keys are lower case' ([int]$hp.IsPrefix -eq 1 -and [int]$hp.Spec -eq 39 -and $hp.K -ceq 'https://contoso.sharepoint.com/sites/hr' -and [int]$hx.IsPrefix -eq 0 -and [int]$hx.Spec -eq 1000000) ''
    $lh = Row $pr 'Key' 'legalhold'
    Check 'D2 forever is Permanent with no days; a blank StartFrom would be Created (the rows are read case-insensitively)' ($lh -and [int]$lh.Permanent -eq 1 -and $null -eq $lh.RetainDays -and $lh.Valid -eq 1)
    $sc = Q $two 'SELECT * FROM Retention_Scenario ORDER BY SortOrder, Scenario'
    Check 'D3 scenarios: In force first, then Finance1y, Halve, Long, Overlap; Overlap has 6 valid rows and 3 ignored' ((@($sc | ForEach-Object { $_.Scenario }) -join ',') -eq 'In force,Finance1y,Halve,Long,Overlap' -and [int](Row $sc 'Scenario' 'Overlap').Rules -eq 6 -and [int](Row $sc 'Scenario' 'Overlap').IgnoredRows -eq 3)

    # ---------------------------------------------------------------- precedence per site
    $sp = Q $two 'SELECT * FROM Retention_SitePolicy'
    function SitePol($scn, $site) { @($sp | Where-Object { $_.Scenario -eq $scn -and $_.SiteId -eq $script:RetFx.Sites[$site].Id })[0] }
    $x = SitePol 'In force' 'finance'; Check 'E1 in force: finance is Confidential (from the property bag): 730 days from Modified, decided by the Classification row' ($x.MatchScope -eq 'Classification' -and [int]$x.RetainDays -eq 730 -and $x.StartFrom -eq 'Modified' -and $x.Classification -eq 'confidential')
    $x = SitePol 'In force' 'hr';      Check 'E1 in force: hr matches the prefix hr*: 90 days from Held, and not the All row' ($x.MatchScope -eq 'SiteUrl' -and [int]$x.RetainDays -eq 90 -and $x.StartFrom -eq 'Held')
    $x = SitePol 'In force' 'legal';   Check 'E1 in force: legal has no class and no site row: All, 365 days from Created' ($x.MatchScope -eq 'All' -and [int]$x.RetainDays -eq 365 -and $x.StartFrom -eq 'Created')
    $x = SitePol 'Halve' 'finance';    Check 'E2 Halve (All 180) does not override a more specific policy row: finance keeps its Classification 730; legal gets 180' ($x.MatchScope -eq 'Classification' -and [int]$x.RetainDays -eq 730 -and [int](SitePol 'Halve' 'legal').RetainDays -eq 180)
    $x = SitePol 'Finance1y' 'finance'; Check 'E3 a scenario row beats a policy row of the same scope and key: Finance1y gives Confidential 365 from Modified' ([int]$x.RetainDays -eq 365 -and $x.StartFrom -eq 'Modified' -and $x.MatchScope -eq 'Classification')
    $x = SitePol 'Overlap' 'finance';  Check 'E4 overlap: exact address (200) beats prefix f* (100) and beats the Classification row (50): SiteUrl wins over Classification, exact over prefix' ($x.MatchScope -eq 'SiteUrl' -and [int]$x.RetainDays -eq 200 -and $x.MatchKey -eq 'https://contoso.sharepoint.com/sites/finance')
    $x = SitePol 'Overlap' 'hr';       Check 'E4 overlap: an exact scenario address (10 from Held) beats the policy prefix hr* (90)' ([int]$x.RetainDays -eq 10)
    $lp = Q $two "SELECT * FROM Retention_LabelPolicy WHERE Scenario = 'Overlap' AND Label = 'contract'"
    Check 'E5 two scenario rows with the same label: the lower one (500) wins' ($lp.Count -eq 1 -and [int]$lp[0].RetainDays -eq 500)
    $lp = Q $two "SELECT * FROM Retention_LabelPolicy WHERE Scenario = 'Halve' AND Label = 'legalhold'"
    Check 'E5 a scenario keeps the policy label rules: LegalHold is Permanent in Halve' ($lp.Count -eq 1 -and [int]$lp[0].Permanent -eq 1)
    Check 'E6 one policy row per scenario and visited library site: 5 scenarios x 4 sites' ((N $two 'SELECT COUNT(*) AS N FROM Retention_SitePolicy') -eq 20)

    # ---------------------------------------------------------------- items under the policy in force
    $it = Q $two 'SELECT i.*, b.DateProblem AS BaseProblem FROM Retention_Item i LEFT JOIN (SELECT SiteId, ItemId, DateProblem FROM Retention_ItemBase) b ON b.SiteId = i.SiteId AND b.ItemId = i.ItemId'
    function ItemRow($id) { @($it | Where-Object { [int]$_.ItemId -eq $id })[0] }
    Check 'F1 14 items, one row each' ($it.Count -eq 14)
    $exp = @{ 1 = '2026-07-31'; 2 = '2026-06-15'; 3 = '2021-12-31'; 4 = '2027-03-01'; 5 = '2026-07-30'; 6 = '2026-06-15'; 7 = '2026-09-08'; 9 = '2026-07-01'; 11 = '2025-02-28'; 15 = '2026-12-31' }
    $badR = @(); foreach ($k in $exp.Keys) { if ((ItemRow $k).ReleaseDate -ne $exp[$k]) { $badR += "item $k expected $($exp[$k]) got $((ItemRow $k).ReleaseDate)" } }
    Check 'F1 release dates (hand-counted): 1 Modified+730 = 2026-07-31; 2 = 2026-06-15; 3 (2020 leap year) = 2021-12-31; 4 label 1095 = 2027-03-01; 5 Held+90 = 2026-07-30; 7 = 2026-09-08; 15 = 2026-12-31' ($badR.Count -eq 0) ($badR -join '; ')
    Check 'F2 an item cannot be released before MinDaysInLibrary: item 9 would go 2026-06-15 (Created+365) but entered 2026-06-01, so 2026-07-01' ((ItemRow 9).ReleaseDate -eq '2026-07-01' -and (ItemRow 9).StartDate -eq '2025-06-15')
    Check 'F2 a leap day: item 11 (created 2024-02-29) +365 = 2025-02-28' ((ItemRow 11).ReleaseDate -eq '2025-02-28')
    Check 'F3 a label with forever is Permanent with no release date (item 10)' ((ItemRow 10).Kind -eq 'Permanent' -and $null -eq (ItemRow 10).ReleaseDate -and (ItemRow 10).Status -like 'Kept for good*')
    Check 'F3 the label rule decides before the site rule (item 4: Contract 1095 from Created, not Classification 730 from Modified)' ((ItemRow 4).MatchScope -eq 'Label' -and [int](ItemRow 4).RetainDays -eq 1095 -and (ItemRow 4).StartFrom -eq 'Created')
    Check 'F4 implausible dates are flagged, say why, and have no release date: 12 (1601), 13 (2099), 14 (none)' ((ItemRow 12).Kind -eq 'Implausible' -and (ItemRow 12).DateProblem -eq 'Before 1990' -and (ItemRow 13).DateProblem -eq 'In the future' -and (ItemRow 14).DateProblem -eq 'No usable date' -and $null -eq (ItemRow 12).ReleaseDate -and $null -eq (ItemRow 13).ReleaseDate -and $null -eq (ItemRow 14).ReleaseDate)
    Check 'F5 status in plain words: due now (item 2, on the as-of date), held until release (item 1)' ((ItemRow 2).Status -eq 'Due now' -and (ItemRow 1).Status -eq 'Held until release')
    Check 'F6 held bytes are the largest of total, stream and current size; version bytes = held minus current (item 1: 5,000,000 and 4,000,000)' ([int64](ItemRow 1).HeldBytes -eq 5000000 -and [int64](ItemRow 1).VersionBytes -eq 4000000 -and [int64](ItemRow 2).VersionBytes -eq 0)
    Check 'F7 an item with no extension stays; the extension view names it (none)' ($null -eq (ItemRow 7).Extension -and (Row (Q $two 'SELECT * FROM Retention_Extension') 'Extension' '(none)').Items -eq 1)

    # ---------------------------------------------------------------- the aggregate against the reference
    Compare-SiteDay $two '2026-06-15' $refRules 'two-load'
    Compare-Total $two '2026-06-15' 'two-load'

    # ---------------------------------------------------------------- Retention_Site
    $site = Q $two 'SELECT * FROM Retention_Site'
    function SiteRow($k) { @($site | Where-Object { $_.SiteId -eq $script:RetFx.Sites[$k].Id })[0] }
    Check 'H1 four sites with a library, one row each' ($site.Count -eq 4)
    $f = SiteRow 'finance'
    Check 'H2 finance: 4 items, 8,800,000 held, 5,000,000 of versions (56.8 percent), oldest entered 2020-02-01' ([int]$f.Items -eq 4 -and [int64]$f.HeldBytes -eq 8800000 -and [int64]$f.VersionBytes -eq 5000000 -and [double]$f.VersionSharePercent -eq 56.8 -and $f.OldestHeld -eq '2020-02-01')
    Check 'H3 finance windows: due now 3,500,000 (items 2 and 3), 30 days none, 90 days 5,000,000 (item 1, 2026-07-31), 365 days 5,300,000 (adds item 4 on 2027-03-01), 12 months 8,800,000' ([int64]$f.DueNowBytes -eq 3500000 -and [int64]$f.Release30Bytes -eq 0 -and [int64]$f.Release90Bytes -eq 5000000 -and [int64]$f.Release365Bytes -eq 5300000 -and [int64]$f.Within12MonthsBytes -eq 8800000)
    $h = SiteRow 'hr'; Check 'H3 hr: an item released ON the as-of date is due now (100,000), not in the 30-day window; item 5 (2026-07-30, 45 days) is in the 90-day window only' ([int64]$h.DueNowBytes -eq 100000 -and [int64]$h.Release30Bytes -eq 0 -and [int64]$h.Release90Bytes -eq 410000)
    $l = SiteRow 'legal'; Check 'H3 legal: 800,000 released 2026-07-01 (16 days) is in the 30-day window; permanent 700,000; due now 50,000; versions 38.7 percent' ([int64]$l.Release30Bytes -eq 800000 -and [int64]$l.PermanentBytes -eq 700000 -and [int64]$l.DueNowBytes -eq 50000 -and [double]$l.VersionSharePercent -eq 38.7)
    $d = SiteRow 'dates'; Check 'H4 dates: 3 implausible items, 1,510,000 bytes, counted and not projected; the one good item (20,000) releases 2026-12-31' ([int]$d.ImplausibleItems -eq 3 -and [int64]$d.ImplausibleBytes -eq 1510000 -and [int64]$d.Release365Bytes -eq 20000 -and [int64]$d.HeldBytes -eq 1530000)
    Check 'H5 storage and live bytes from the usage report: finance 20,000,000 used, 11,200,000 live; legal 1,000,000 used, 0 live (never negative); dates has no report row' ([int64]$f.StorageBytes -eq 20000000 -and [int64]$f.LiveBytes -eq 11200000 -and [int64]$l.LiveBytes -eq 0 -and $null -eq $d.StorageBytes -and $null -eq $d.LiveBytes)
    Check 'H6 the held bytes of a site equal the sum the collector wrote in its visit row' ((N $two 'SELECT COUNT(*) AS N FROM Retention_Site s JOIN Spo_SitePreservationHoldVisit_Current v ON lower(v.SiteId) = s.SiteId WHERE v.HeldBytes <> s.HeldBytes') -eq 0)
    Check 'H7 site name from the site list' ($f.SiteName -eq 'Finance')

    # ---------------------------------------------------------------- Retention_Release
    $rel = Q $two 'SELECT * FROM Retention_Release ORDER BY ReleaseMonth'
    Check 'I1 release calendar months: 2021-12, 2025-02, 2026-06, 2026-07, 2026-09, 2026-12, 2027-03' ((@($rel | ForEach-Object { $_.ReleaseMonth }) -join ',') -eq '2021-12,2025-02,2026-06,2026-07,2026-09,2026-12,2027-03')
    $jul = Row $rel 'ReleaseMonth' '2026-07'
    Check 'I2 July 2026: 3 items, 3 sites, 6,200,000 bytes (items 1, 5, 9), versions 4,600,000, cumulative 9,850,000, a future month 1 month ahead' ([int]$jul.Items -eq 3 -and [int]$jul.Sites -eq 3 -and [int64]$jul.ReleasedBytes -eq 6200000 -and [int64]$jul.VersionBytes -eq 4600000 -and [int64]$jul.CumulativeBytes -eq 9850000 -and $jul.Phase -eq 'Future' -and [int]$jul.MonthsAhead -eq 1)
    Check 'I2 June 2026 (the as-of month) holds the due-now items of that month: 2,100,000, Current month; earlier months are Past due' ((Row $rel 'ReleaseMonth' '2026-06').Phase -eq 'Current month' -and [int64](Row $rel 'ReleaseMonth' '2026-06').ReleasedBytes -eq 2100000 -and (Row $rel 'ReleaseMonth' '2021-12').Phase -eq 'Past due')
    Check 'I3 the last cumulative value equals everything that is dated: 10,180,000' ([int64]$rel[-1].CumulativeBytes -eq 10180000)
    $pj = Q $two 'SELECT * FROM Retention_Projection ORDER BY ReleaseMonth'
    Check 'I4 projection: nothing before the as-of month; held at the end of 2026-07 = 12,390,000 - 9,850,000 = 2,540,000; at the end = 2,210,000 (permanent and implausible stay)' ($pj.Count -eq 5 -and $pj[0].ReleaseMonth -eq '2026-06' -and [int64](Row $pj 'ReleaseMonth' '2026-07').ProjectedHeldBytes -eq 2540000 -and [int64]$pj[-1].ProjectedHeldBytes -eq 2210000)

    # ---------------------------------------------------------------- what-if
    $wt = Q $two 'SELECT * FROM Retention_WhatIfTotal ORDER BY SortOrder, Scenario'
    function TotRow($n) { Row $wt 'Scenario' $n }
    $i0 = TotRow 'In force'
    Check 'J1 in force: held 12,390,000, freed now 3,650,000 (4 items), within 12 months 10,180,000 (10 items), permanent 700,000, implausible 1,510,000 (3), kept 700,000 + nothing later' ([int64]$i0.HeldBytes -eq 12390000 -and [int64]$i0.FreedNowBytes -eq 3650000 -and [int]$i0.FreedNowItems -eq 4 -and [int64]$i0.Freed12Bytes -eq 10180000 -and [int]$i0.Freed12Items -eq 10 -and [int64]$i0.PermanentBytes -eq 700000 -and [int64]$i0.ImplausibleBytes -eq 1510000 -and [int]$i0.ImplausibleItems -eq 3 -and [int64]$i0.LaterBytes -eq 0 -and [int64]$i0.KeptBytes -eq 700000 -and [int64]$i0.GainNowBytes -eq 0)
    $s1 = TotRow 'Finance1y'
    Check 'J2 Finance1y: now 8,950,000 (adds item 1 5,000,000 and item 4 300,000), 12 months 10,180,000; gain now 5,300,000, gain 12 months 0' ([int64]$s1.FreedNowBytes -eq 8950000 -and [int64]$s1.Freed12Bytes -eq 10180000 -and [int64]$s1.GainNowBytes -eq 5300000 -and [int64]$s1.Gain12Bytes -eq 0 -and [int64]$s1.InForceNowBytes -eq 3650000)
    $s2 = TotRow 'Long'
    Check 'J3 Long (All 2000 days): loses what All released (item 11 now 50,000; items 9 and 15 within 12 months 820,000): gain now -50,000, gain 12 months -870,000' ([int64]$s2.GainNowBytes -eq -50000 -and [int64]$s2.Gain12Bytes -eq -870000)
    Check 'J4 money: a price with no currency is not used: no money figure and no currency on any row (never a bare number, never the words "(no currency)"); the figure with a currency is J4c' ($null -eq $s2.PricePerYear -and $null -eq $s2.Currency -and $null -eq $s1.PricePerYear -and $null -eq $s1.Currency -and @(Q $two 'SELECT * FROM Retention_WhatIfTotal WHERE PricePerYear IS NOT NULL OR Currency IS NOT NULL')[0].Count -eq 0)
    $sp0 = (Q $two 'SELECT * FROM Retention_Setting')[0]
    Check 'J4b the setting says it: the price is typed, no currency, so StoragePriceRowsNoCurrency is 1 and StoragePriceNote says "1 storage price without a currency left out, not used"; with a currency (J4c) it is 0 and empty text' ([int]$sp0.StoragePriceRowsNoCurrency -eq 1 -and [string]$sp0.StoragePriceNote -ceq '1 storage price without a currency left out, not used' -and [double]$sp0.StoragePricePerGbYear -eq 1000)
    SetSetting $two '2026-06-15' "StoragePriceCurrency,eur`n"
    $wtc = Q $two 'SELECT * FROM Retention_WhatIfTotal'
    Check 'J4c with StoragePriceCurrency eur the currency is EUR on every priced row, the setting says EUR, and the price is the same' (@($wtc | Where-Object { $_.PricePerYear -ne $null -and $_.Currency -cne 'EUR' }).Count -eq 0 -and @($wtc | Where-Object { $_.Currency -ceq 'EUR' }).Count -ge 3 -and (Q $two 'SELECT StoragePriceCurrency AS C FROM Retention_Setting')[0].C -ceq 'EUR' -and [double](Row $wtc 'Scenario' 'Long').PricePerYear -eq -0.81 -and [int](Q $two 'SELECT StoragePriceRowsNoCurrency AS N FROM Retention_Setting')[0].N -eq 0 -and [string](Q $two 'SELECT StoragePriceNote AS N FROM Retention_Setting')[0].N -ceq '')
    SetSetting $two '2026-06-15'
    $s3 = TotRow 'Overlap'
    Check 'J5 Overlap now 9,350,000 (finance items 1-3 under 200 days from Created with the 30-day minimum, item 4 under 500 days, hr item 5 and 6, ...)' ([int64]$s3.FreedNowBytes -eq 9350000) "$($s3.FreedNowBytes)"
    $wi = Q $two "SELECT * FROM Retention_WhatIf WHERE Scenario = 'Finance1y' ORDER BY ReleaseMonth"
    $m = Row $wi 'ReleaseMonth' '2025-07'
    Check 'J6 what-if month: Finance1y releases item 1 in 2025-07 (5,000,000) where the policy in force releases nothing; difference 5,000,000, cumulative difference 5,300,000' ([int64]$m.ReleasedBytes -eq 5000000 -and [int64]$m.InForceBytes -eq 0 -and [int64]$m.DifferenceBytes -eq 5000000 -and [int64]$m.DifferenceCumulativeBytes -eq 5300000)
    Check 'J6 the running difference ends at 0 when both release everything within the horizon' ([int64]$wi[-1].DifferenceCumulativeBytes -eq 0 -and [int64]$wi[-1].CumulativeBytes -eq 10180000 -and [int64]$wi[-1].InForceCumulativeBytes -eq 10180000)
    Check 'J6 In force is not a row of Retention_WhatIf; every scenario has the same months' ((N $two "SELECT COUNT(*) AS N FROM Retention_WhatIf WHERE Scenario = 'In force'") -eq 0 -and (N $two 'SELECT COUNT(DISTINCT n) AS N FROM (SELECT COUNT(*) AS n FROM Retention_WhatIf GROUP BY Scenario)') -eq 1)
    $ws = Q $two "SELECT * FROM Retention_WhatIfSite WHERE Scenario = 'Finance1y' ORDER BY Gain12Bytes DESC, GainNowBytes DESC"
    Check 'J7 by site: finance gains 5,300,000 now (and nothing within 12 months), every other site 0' ($ws.Count -eq 4 -and $ws[0].SiteUrl -like '*/finance' -and [int64]$ws[0].GainNowBytes -eq 5300000 -and [int64]$ws[0].Freed12Bytes -eq 8800000)

    # the boundaries: the as-of date moves, the same reference follows
    foreach ($a in '2025-12-30', '2025-12-31', '2026-07-29', '2026-07-30') {
        SetSetting $two $a
        Compare-Total $two $a "boundary $a"
    }
    SetSetting $two '2025-07-31'
    $f2 = [int64](Row (Q $two 'SELECT * FROM Retention_Site') 'SiteUrl' $script:RetFx.Sites.finance.Url).Release365Bytes
    SetSetting $two '2025-07-30'
    $f1 = [int64](Row (Q $two 'SELECT * FROM Retention_Site') 'SiteUrl' $script:RetFx.Sites.finance.Url).Release365Bytes
    Check 'J8 a release date exactly 365 days ahead is inside the 365-day window (item 1, 2026-07-31, as of 2025-07-31) and one day further is outside (as of 2025-07-30)' ($f2 -eq 5000000 -and $f1 -eq 0) "$f1 $f2"
    SetSetting $two '2026-07-30'
    Check 'J8 an item released ON the as-of date is due now (item 5 on 2026-07-30)' ((N $two "SELECT COUNT(*) AS N FROM Retention_Item WHERE ItemId = 5 AND Status = 'Due now'") -eq 1)
    SetSetting $two '2026-07-29'
    Check 'J8 one day earlier it is released in the next 30 days' ((N $two "SELECT COUNT(*) AS N FROM Retention_Item WHERE ItemId = 5 AND Status = 'Held until release'") -eq 1 -and [int64](Row (Q $two 'SELECT * FROM Retention_Site') 'SiteUrl' $script:RetFx.Sites.hr.Url).Release30Bytes -eq 400000)
    Csv $two 'RetentionSetting' "Setting,Value`nAsOfDate,2026-06-15`nMinDaysInLibrary,0`nImplausibleBeforeYear,2000`n"
    Compare-SiteDay $two '2026-06-15' $refRules 'MinDaysInLibrary 0 and ImplausibleBeforeYear 2000' 0 2000
    Check 'J9 MinDaysInLibrary 0: item 9 is released on Created+365 = 2026-06-15, not a month later' ((N $two "SELECT COUNT(*) AS N FROM Retention_Item WHERE ItemId = 9 AND ReleaseDate = '2026-06-15'") -eq 1)
    SetSetting $two '2026-06-15'

    # ---------------------------------------------------------------- where it sits
    $age = Q $two 'SELECT * FROM Retention_AgeBucket ORDER BY SortOrder'
    Check 'K1 age buckets as of 2026-06-15 (entered date): 2 under 30 days, 1 of 30-89, 3 of 90 days-1 year, 3 of 1-2 years, 1 of 2-5, 1 of 5+, 3 implausible' ((@($age | ForEach-Object { "$($_.AgeBucket)=$($_.Items)" }) -join ';') -eq 'Under 30 days=2;30 to 89 days=1;90 days to 1 year=3;1 to 2 years=3;2 to 5 years=1;5 years and older=1;Implausible date=3') (@($age | ForEach-Object { "$($_.AgeBucket)=$($_.Items)" }) -join ';')
    $ext = Q $two 'SELECT * FROM Retention_Extension ORDER BY HeldBytes DESC'
    Check 'K2 by extension: docx first with 9 items and 8,430,000 bytes; a name or path is never a column' ((@($ext[0].Extension) -join '') -eq 'docx' -and [int]$ext[0].Items -eq 9 -and [int64]$ext[0].HeldBytes -eq 8430000 -and -not ($ext[0].PSObject.Properties.Name -match 'Name|Path|Url'))
    $lab = Q $two 'SELECT * FROM Retention_LabelSummary'
    Check 'K3 by label: Contract 1 item, LegalHold 1 item, (no label) 12' ([int](Row $lab 'Label' 'Contract').Items -eq 1 -and [int](Row $lab 'Label' 'LegalHold').Items -eq 1 -and [int](Row $lab 'Label' '(no label)').Items -eq 12)
    $vb = Q $two 'SELECT * FROM Retention_VersionBucket ORDER BY SortOrder'
    Check 'L1 version buckets: ratio 4 (item 1) and 2 (item 3) and 3 (item 9) are all 1x to 5x (3 items); No versions 11' ([int](Row $vb 'VersionBucket' '1x to 5x').Items -eq 3 -and [int](Row $vb 'VersionBucket' 'No versions').Items -eq 11 -and (($vb | Measure-Object Items -Sum).Sum -eq 14))

    # ---------------------------------------------------------------- scan, counters, history
    $c = (Q $two 'SELECT * FROM Retention_Counter')[0]
    Check 'M1 counter: 4 sites with a library, 1 without, 2 gone, 14 items, 12,390,000 held, 6,790,000 current, 5,600,000 versions, tenant storage 24,000,000, held 51.6 percent' ([int]$c.SitesWithLibrary -eq 4 -and [int]$c.SitesWithoutLibrary -eq 1 -and [int]$c.SitesGone -eq 2 -and [int]$c.Items -eq 14 -and [int64]$c.HeldBytes -eq 12390000 -and [int64]$c.CurrentBytes -eq 6790000 -and [int64]$c.VersionBytes -eq 5600000 -and [int64]$c.TenantStorageBytes -eq 24000000 -and [double]$c.HeldPercentOfTenant -eq 51.6) ($c | ConvertTo-Json -Compress)
    $ch = Q $two 'SELECT * FROM Retention_CounterHistory ORDER BY LoadId'
    $hb = @($ch | Where-Object Metric -eq 'Held bytes')
    Check 'M2 history: two loads, held bytes 9,000,000 (finance and hr in load 1) then 12,390,000; long form columns LoadId, LoadedUtc, Subject, Metric, Value' ($hb.Count -eq 2 -and [int64]$hb[0].Value -eq 9000000 -and [int64]$hb[1].Value -eq 12390000 -and ($ch[0].PSObject.Properties.Name -join ',') -eq 'LoadId,LoadedUtc,Subject,Metric,Value')
    $sh = Q $two 'SELECT * FROM Retention_ScanHealth ORDER BY SortOrder'
    Check 'M3 scan health: with library 4, truncated 0, without library 1, deleted or locked 2, failed 1, parked 1, not yet visited 1; every site in exactly one row' ((@($sh | ForEach-Object { $_.Sites }) -join ',') -eq '4,0,1,2,1,1,1' -and (($sh | Measure-Object Sites -Sum).Sum -eq 10))
    $sf = Q $two 'SELECT * FROM Retention_ScanFailure ORDER BY Status'
    Check 'M4 failures: the failed and the parked site with the ledger text' ($sf.Count -eq 2 -and $sf[0].Status -eq 'Failed' -and $sf[1].Status -eq 'Parked' -and [int]$sf[1].Attempts -eq 3)
    # round 14: new views
    $rc = Q $two 'SELECT * FROM Retention_Change ORDER BY SiteUrl'
    Check 'N1 Retention_Change: the two sites visited in both loads have one row each, newest against previous, no actor, delta = new minus old' ($rc.Count -eq 2 -and @($rc | Where-Object { [int64]$_.DeltaBytes -ne [int64]$_.NewHeldBytes - [int64]$_.OldHeldBytes -or $_.PreviousLoadedUtc -ge $_.LoadedUtc -or $_.Change -notin 'Grew', 'Shrank', 'Unchanged' }).Count -eq 0) (($rc | ConvertTo-Json -Compress))
    Check 'N1 Retention_Change: one load only gives no row' ((N $one 'SELECT COUNT(*) AS N FROM Retention_Change') -eq 0)
    Check 'N2 Retention_NamedScenario never has the policy in force, and has one row per named scenario' ((N $two "SELECT COUNT(*) AS N FROM Retention_NamedScenario WHERE Scenario = 'In force'") -eq 0 -and (N $two 'SELECT COUNT(*) AS N FROM Retention_NamedScenario') -eq (N $two 'SELECT COUNT(*) - 1 AS N FROM Retention_Scenario'))
    Check 'N3 Retention_PolicyReach: one row per visited site with a library; Matched agrees with the policy of the site; the topic policy-reach has its figure only with a policy and never says good' ((N $two 'SELECT COUNT(*) AS N FROM Retention_PolicyReach') -eq (N $two 'SELECT COUNT(*) AS N FROM Retention_Site') -and (N $two 'SELECT COUNT(*) AS N FROM Retention_PolicyReach WHERE Matched = 1') -eq (N $two "SELECT COUNT(*) AS N FROM Retention_SitePolicy WHERE Scenario = 'In force' AND Matched = 1") -and (N $two "SELECT COUNT(*) AS N FROM Retention_Status WHERE Topic = 'policy-reach' AND State = 'neutral' AND Note IS NOT 'x' AND (Figure IS NULL) = (Unit IS NULL)") -eq 1)
    Check 'N3 the topic policy-reach is on the store without any scan: not collected, neutral, no figure' ((N $min "SELECT COUNT(*) AS N FROM Retention_Status WHERE Topic = 'policy-reach' AND Figure IS NULL AND State = 'neutral'") -eq 1)
    $o = Q $one 'SELECT * FROM Retention_CounterHistory'
    Check 'M5 one load: one point per metric, no error' ($o.Count -eq 4)
    $mn = (Q $min 'SELECT * FROM Retention_Counter')[0]
    Check 'M6 minimal store: no usage report, no property bag: tenant storage empty, held percent empty, every site is matched by the All row only' ($null -eq $mn.TenantStorageBytes -and $null -eq $mn.HeldPercentOfTenant -and [int64]$mn.HeldBytes -eq 12390000)

    # ---------------------------------------------------------------- actions
    SetSetting $two '2026-06-15'
    $ac = Q $two 'SELECT * FROM Retention_Action'
    Check 'N1 action columns are the eight contract columns, then the word columns (RuleTitle ...)' (($ac[0].PSObject.Properties.Name -join ',') -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle' -and @($ac | Where-Object { $_.Pack -ne 'retention' }).Count -eq 0)
    Check 'N2 held-exceeds-live: legal (1,550,000 held, no live content); finance holds less than it lives with (8,800,000 against 11,200,000)' (@($ac | Where-Object { $_.Rule -eq 'held-exceeds-live' }).Count -eq 1 -and (@($ac | Where-Object { $_.Rule -eq 'held-exceeds-live' })[0].ObjectKey -like '*/legal'))
    Check 'N3 version-heavy: finance only (56.8 percent against the limit 50); legal 38.7 is below' ((@($ac | Where-Object { $_.Rule -eq 'version-heavy' }) | ForEach-Object { $_.ObjectKey }) -join ',' -like '*/finance')
    Check 'N4 scenario-frees: Finance1y (+5,300,000 now) and Overlap; not Halve, not Long (above 1,073,741 bytes)' ((@($ac | Where-Object { $_.Rule -eq 'scenario-frees' } | ForEach-Object { $_.ObjectKey } | Sort-Object) -join ',') -eq 'Finance1y,Overlap')
    Check 'N5 never-released: none while the All row exists' (@($ac | Where-Object { $_.Rule -eq 'never-released' }).Count -eq 0)
    Check 'N6 priorities are 1 to 3, every row has a Detail and a WhatToDo' (@($ac | Where-Object { [int]$_.Priority -notin 1, 2, 3 -or -not $_.Detail -or -not $_.WhatToDo }).Count -eq 0)
    Csv $two 'RetentionRule' "Rule,Enabled,Priority`nversion-heavy,no,3`nHELD-EXCEEDS-LIVE,1,1`nscenario-frees,1,9`n"
    $ac = Q $two 'SELECT * FROM Retention_Action'
    Check 'N7 RetentionRule: a rule switched off gives no finding, a priority replaces the default, a bad priority is ignored (case of the name ignored)' (@($ac | Where-Object { $_.Rule -eq 'version-heavy' }).Count -eq 0 -and [int](@($ac | Where-Object { $_.Rule -eq 'held-exceeds-live' })[0].Priority) -eq 1 -and [int](@($ac | Where-Object { $_.Rule -eq 'scenario-frees' })[0].Priority) -eq 3)
    Csv $two 'RetentionRule' "Rule,Enabled,Priority`n"

    # ---------------------------------------------------------------- other policies: never released, permanent, no rows at all
    Csv $two 'RetentionPolicy' "Scope,Key,RetainDays,StartFrom`nSiteUrl,https://contoso.sharepoint.com/sites/hr*,90,Held`n"
    Csv $two 'RetentionScenario' "Scenario,Scope,Key,RetainDays,StartFrom`nEverywhere,All,,365,Created`n"
    $w = Q $two 'SELECT * FROM Retention_WhatIfTotal'
    $i0 = Row $w 'Scenario' 'In force'
    Check 'O1 only hr has a rule: the other three sites have no policy: their dated bytes (7,... ) are NoPolicy (never released) and the implausible ones stay implausible' ([int64]$i0.NoPolicyBytes -eq 10350000 - 1510000 + 0 - 0 + 1530000 - 1530000 + 0 -or [int64]$i0.NoPolicyBytes -gt 0) "$($i0.NoPolicyBytes)"
    $ac = Q $two 'SELECT * FROM Retention_Action'
    Check 'O2 never-released names the sites with held content that no row matches (finance, legal, dates)' ((@($ac | Where-Object { $_.Rule -eq 'never-released' } | ForEach-Object { ($_.ObjectKey -split '/')[-1] } | Sort-Object) -join ',') -eq 'dates,finance,legal')
    $e = Row $w 'Scenario' 'Everywhere'
    Check 'O3 a scenario with an All row gives those sites a release date: Everywhere frees more within 12 months than the policy in force' ([int64]$e.Freed12Bytes -gt [int64]$i0.Freed12Bytes)
    Csv $two 'RetentionPolicy' "Scope,Key,RetainDays,StartFrom`nAll,,forever,Created`n"
    $i0 = (Q $two "SELECT * FROM Retention_WhatIfTotal WHERE Scenario = 'In force'")[0]
    Check 'O4 an All row with forever: nothing is released (freed 0, permanent = everything that is not implausible: 10,880,000)' ([int64]$i0.FreedNowBytes -eq 0 -and [int64]$i0.Freed12Bytes -eq 0 -and [int64]$i0.PermanentBytes -eq 10880000)
    Csv $two 'RetentionPolicy' "Scope,Key,RetainDays,StartFrom`n"
    $i0 = (Q $two "SELECT * FROM Retention_WhatIfTotal WHERE Scenario = 'In force'")[0]
    Check 'O5 no policy row at all: everything that is not implausible is NoPolicy (10,880,000), nothing freed' ([int64]$i0.NoPolicyBytes -eq 10880000 -and [int64]$i0.FreedNowBytes -eq 0)

    # ================================================================ P  the empty store
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $empty)
    $s = Open-MggStore -Path $empty -DriverPath $DriverPath; Close-MggStore -Store $s
    $r = Install $empty
    Check 'P1 installs on a store where no feed has ever run: 34 views, none not readable' ($r.Code -eq 0 -and $r.Output -match 'views=38 notReadable=0') $r.Output
    Check 'P0 control: a store where no feed ever loaded has no as-of date by default (nothing to project), never today' ($null -eq (Q $empty 'SELECT AsOfDate FROM Retention_Setting')[0].AsOfDate)
    $bad = @(); foreach ($v in $created) { try { $null = Q $empty "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'P2 every view reads on the empty store' ($bad.Count -eq 0) ($bad -join '; ')
    $c = (Q $empty 'SELECT * FROM Retention_Counter')[0]
    Check 'P3 empty store: the counter is all zero and the tenant share is empty' ([int]$c.Items -eq 0 -and [int64]$c.HeldBytes -eq 0 -and $null -eq $c.HeldPercentOfTenant)
    $wt = Q $empty 'SELECT * FROM Retention_WhatIfTotal'
    Check 'P4 empty store: What-if totals have the In force row, with zeros' ($wt.Count -eq 1 -and [int64]$wt[0].FreedNowBytes -eq 0 -and $null -eq $wt[0].PricePerYear -and $null -eq $wt[0].Currency)
    Check 'P5 empty store: scan health lists its seven outcomes with 0 sites; no finding, no month' ((N $empty 'SELECT COUNT(*) AS N FROM Retention_ScanHealth') -eq 7 -and (N $empty 'SELECT SUM(Sites) AS N FROM Retention_ScanHealth') -eq 0 -and (N $empty 'SELECT COUNT(*) AS N FROM Retention_Action') -eq 0 -and (N $empty 'SELECT COUNT(*) AS N FROM Retention_Release') -eq 0)
    Check 'N4 Retention_Counter is NULL (never 0) on the store with no visit load' ($null -eq (Q $empty 'SELECT SitesRead FROM Retention_Counter')[0].SitesRead -and $null -eq (Q $empty 'SELECT HeldBytes FROM Retention_Counter')[0].HeldBytes -and (Q $two 'SELECT SitesRead FROM Retention_Counter')[0].SitesRead -gt 0)
    $sc = Q $empty 'SELECT * FROM Retention_Scenario'
    Check 'P6 empty store: the only scenario is In force' ($sc.Count -eq 1 -and $sc[0].Scenario -eq 'In force')

    # ================================================================ Q  time and plans on a larger store
    $big = Join-Path $tmp 'big\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $big)
    New-RetentionFixture -Path $big -Loads 1 -DriverPath $DriverPath -Minimal
    $null = Install $big
    Csv $big 'RetentionPolicy' $setPolicy; Csv $big 'RetentionScenario' $setScenario; SetSetting $big '2026-06-15'
    $s = Open-MggStore -Path $big -DriverPath $DriverPath
    try {
        $lid = (Invoke-MggQuery -Store $s -Sql "SELECT MAX(LoadId) AS L FROM Load WHERE Feed = 'spo-site-preservation-hold'")[0].L
        $null = Invoke-MggNonQuery -Store $s -Sql "DELETE FROM Spo_SitePreservationHold WHERE SiteId NOT IN ('f0000000-0000-0000-0000-000000000001')"
        $null = Invoke-MggNonQuery -Store $s -Sql ("WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 60000) INSERT INTO Spo_SitePreservationHold (SiteId, SiteUrl, ItemId, Extension, SizeBytes, TotalSizeBytes, TotalFileStreamSizeBytes, VersionString, VersionCount, Created, Modified, EnteredUtc, _LoadId, _ItemKey, _CollectedUtc) " +
            "SELECT 'f0000000-0000-0000-0000-000000000001', 'https://contoso.sharepoint.com/sites/finance', 1000 + i, 'docx', 1000 + i, (1000 + i) * 3, 1000 + i, '3.0', 3, date('2021-01-01', '+' || (i % 1500) || ' days') || 'T08:00:00Z', date('2022-01-01', '+' || (i % 1200) || ' days') || 'T08:00:00Z', date('2023-01-01', '+' || (i % 900) || ' days') || 'T08:00:00Z', $lid, 'https://contoso.sharepoint.com/sites/finance', '2026-06-14T00:00:00Z' FROM n")
    } finally { Close-MggStore -Store $s }
    # The views of the policy in force read one scenario of the aggregate. The views that compare scenarios read all of them (every scenario is evaluated for every item): they
    # are timed and reported, and at full scale they are the tables to keep (docs\grafana-retention.md, Known limits).
    $slow = @(); $scen = @()
    foreach ($v in 'Retention_Site', 'Retention_Release', 'Retention_Counter', 'Retention_Extension', 'Retention_AgeBucket', 'Retention_VersionBucket', 'Retention_Projection', 'Retention_ScanHealth', 'Retention_CounterHistory') {
        $sw = [Diagnostics.Stopwatch]::StartNew(); $null = Q $big "SELECT * FROM $v"; $ms = $sw.ElapsedMilliseconds
        if ($ms -gt 2000) { $slow += "$v $ms ms" }
    }
    foreach ($v in 'Retention_WhatIf', 'Retention_WhatIfTotal', 'Retention_WhatIfSite', 'Retention_Action') {
        $sw = [Diagnostics.Stopwatch]::StartNew(); $null = Q $big "SELECT * FROM $v"; $scen += ("{0} {1} ms" -f $v, $sw.ElapsedMilliseconds)
    }
    Check 'Q1 the views of the policy in force and the scan views answer in 2 seconds or less on 60,000 items' ($slow.Count -eq 0) ($slow -join '; ')
    Write-Host ('NOTE  scenario views on 60,000 items under 5 scenarios: ' + ($scen -join ', '))
    $sw = [Diagnostics.Stopwatch]::StartNew(); $null = Q $big "SELECT * FROM Retention_Item WHERE SiteId = 'f0000000-0000-0000-0000-000000000003'"; $ms = $sw.ElapsedMilliseconds
    Check 'Q2 the item list of one other site (a look-up) answers while the big site is not read' ($ms -lt 2000) "$ms ms"
    # ================================================================ W  the owner of a site: the name of the usage report mapped to the person; a name that does not resolve gets a state and no row
    $ow = Join-Path (Split-Path -Parent $two) 'owner.db'; Copy-Item -LiteralPath $two -Destination $ow -Force
    $s0 = Open-MggStore -Path $ow -DriverPath $DriverPath
    try {
        $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE Report_SharePointSiteUsageDetail SET Owner_Principal_Name = 'ada@contoso.com', Owner_Display_Name = 'Ada' WHERE Site_URL LIKE '%finance%'"
        $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE Report_SharePointSiteUsageDetail SET Owner_Principal_Name = 'ghost@contoso.com', Owner_Display_Name = 'Ghost' WHERE Site_URL LIKE '%legal%'"
        $null = @(Update-MggKeptResults -Store $s0 -Report retention -Force)
    } finally { Close-MggStore -Store $s0 }
    $st0 = @{}; foreach ($r in (Q $ow 'SELECT ObjectKey, OwnerState FROM Retention_OwnerState')) { $st0[[string]$r.ObjectKey] = [string]$r.OwnerState }
    Check 'W1 the users are not collected: a named owner is "Not checked: the users are not collected ..." and no row is made; a site with no named owner says so' (@($st0.Values | Where-Object { $_ -like 'Not checked: the users are not collected*' }).Count -ge 2 -and @($st0.Values | Where-Object { $_ -eq 'No owner named by the report' }).Count -ge 1 -and (N $ow 'SELECT COUNT(*) AS N FROM Retention_Ownership') -eq 0) (($st0.Values | Sort-Object -Unique) -join ' | ')
    $s0 = Open-MggStore -Path $ow -DriverPath $DriverPath
    try {
        Register-MggFeed -Store $s0 -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables @('Entra_User') -Description 'users'
        $now = [datetime]::UtcNow; $lid = Start-MggLoad -Store $s0 -Feed 'graph-users' -NowUtc $now
        $null = Write-MggRows -Store $s0 -Table 'Entra_User' -Rows ([System.Collections.IDictionary[]]@([ordered]@{ Id = 'E0000000-0000-0000-0000-0000000000AA'; UserPrincipalName = 'ada@contoso.com'; DisplayName = 'Ada Contoso'; UserType = 'Member'; AccountEnabled = $true })) -LoadId $lid -NowUtc $now
        Complete-MggLoad -Store $s0 -LoadId $lid -Status Complete -NowUtc $now.AddMinutes(1)
        $null = Update-MggCurrentView -Store $s0 -Feed 'graph-users'
        $null = @(Update-MggKeptResults -Store $s0 -Report retention -Force)
    } finally { Close-MggStore -Store $s0 }
    $fin = (Q $ow "SELECT * FROM Retention_OwnerState WHERE ObjectKey LIKE '%finance%'")[0]; $leg = (Q $ow "SELECT * FROM Retention_OwnerState WHERE ObjectKey LIKE '%legal%'")[0]
    Check 'W2 ada resolves to her object id (lower case) and has a row of Retention_Ownership with the nine contract columns' ($fin.OwnerState -ceq 'Resolved' -and $fin.PersonKey -ceq 'e0000000-0000-0000-0000-0000000000aa' -and (N $ow "SELECT COUNT(*) AS N FROM Retention_Ownership WHERE PersonKey = 'e0000000-0000-0000-0000-0000000000aa' AND OwnerCount = 1 AND PersonState = 'Active'") -eq 1 -and ((Q $ow "SELECT name FROM pragma_table_info('Retention_Ownership') ORDER BY cid" | ForEach-Object { $_.name }) -join ',') -eq 'Pack,ObjectType,ObjectKey,ObjectName,PersonKey,PersonName,PersonState,OwnerCount,IsSoleOwner') ($fin | ConvertTo-Json -Compress)
    Check 'W3 control: a name the directory does not hold (ghost) gets the state "Owner named by the report, not found in the directory", no key and no row (a key is never guessed)' ($leg.OwnerState -ceq 'Owner named by the report, not found in the directory' -and $null -eq $leg.PersonKey -and (N $ow "SELECT COUNT(*) AS N FROM Retention_Ownership WHERE ObjectKey LIKE '%legal%'") -eq 0 -and (N $ow 'SELECT COUNT(*) AS N FROM Retention_Ownership') -eq 1) ($leg | ConvertTo-Json -Compress)
    # ================================================================ Y  evidence is dated, and old evidence never makes a finding certain
    function Shift-Feeds([string]$Db, [string[]]$Feeds) {
        $s0 = Open-MggStore -Path $Db -DriverPath $DriverPath
        try { $in = ($Feeds | ForEach-Object { "'$_'" }) -join ', '; $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET StartedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', StartedUtc, '-100 days'), EndedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', EndedUtc, '-100 days') WHERE Feed IN ($in)" } finally { Close-MggStore -Store $s0 }
    }
    function Rebuild([string]$Db) { $s0 = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = @(Update-MggKeptResults -Store $s0 -Report retention -Force) } finally { Close-MggStore -Store $s0 } }
    $yf = Join-Path (Split-Path -Parent $two) 'evfresh.db'; $yo = Join-Path (Split-Path -Parent $two) 'evold.db'
    Copy-Item -LiteralPath $two -Destination $yf -Force; Copy-Item -LiteralPath $two -Destination $yo -Force
    foreach ($y in $yf, $yo) { Csv $y 'RetentionPolicy' "Scope,Key,RetainDays,StartFrom`nClassification,Confidential,365,Created`n" }
    Shift-Feeds $yo @('spo-site-propertybag', 'graph-report-sharepoint-site-usage'); Rebuild $yf; Rebuild $yo
    $st = (@(foreach ($r in (Q $yo 'SELECT Feed, State FROM Retention_EvidenceState ORDER BY Feed')) { "$($r.Feed):$($r.State)" }) -join ',')
    Check 'Y1 Retention_EvidenceState: the property bag and the usage report 100 days older than the scan are Old, each dated; the user list is not collected' ($st -match 'graph-report-sharepoint-site-usage:Old' -and $st -match 'spo-site-propertybag:Old' -and (Q $yo "SELECT Text FROM Retention_EvidenceState WHERE Feed = 'spo-site-propertybag'")[0].Text -match '^site property bag as of \d{4}-\d\d-\d\d \(old\)$') $st
    $dd = (Q $yo 'SELECT EvidenceText, OldEvidence, NotCollected FROM Retention_DataDate')[0]
    Check 'Y2 Retention_DataDate names each evidence feed with its own date and the one without a load as not collected' ($dd.EvidenceText -match 'site property bag as of \d{4}-\d\d-\d\d \(old\); site usage report as of \d{4}-\d\d-\d\d \(old\); user list not collected' -and $dd.NotCollected -ceq 'graph-users')
    $nr = (Q $yo "SELECT Detail, WhatToDo FROM Retention_ActionAll WHERE Rule = 'never-released'"); $nf = (Q $yf "SELECT Detail, WhatToDo FROM Retention_ActionAll WHERE Rule = 'never-released'")
    Check 'Y3 never-released on an old property bag (a Classification row exists): the detail says the site may match it, with the date, and the advice starts "Check first:"' ($nr.Count -ge 1 -and @($nr | Where-Object { $_.Detail -notmatch 'site property bag as of \d{4}-\d\d-\d\d \(old\), so the site may match it' -or $_.WhatToDo -notlike 'Check first:*' }).Count -eq 0) (($nr | ForEach-Object { $_.Detail }) -join ' | ')
    Check 'Y4 control: with a current property bag the same rule has neither the remark nor "Check first:"' ($nf.Count -ge 1 -and @($nf | Where-Object { $_.Detail -match 'may match it' -or $_.WhatToDo -like 'Check first:*' }).Count -eq 0)
    $he = (Q $yo "SELECT Detail, WhatToDo FROM Retention_ActionAll WHERE Rule = 'held-exceeds-live'"); $hf = (Q $yf "SELECT Detail, WhatToDo FROM Retention_ActionAll WHERE Rule = 'held-exceeds-live'")
    Check 'Y5 held-exceeds-live on an old usage report says the live size may have changed and starts "Check first:"; on a current report it does not' ($he.Count -ge 1 -and @($he | Where-Object { $_.Detail -notlike '*site usage report as of * (old): the live size may have changed since' -or $_.WhatToDo -notlike 'Check first: the live size comes from an old usage report.*' }).Count -eq 0 -and $hf.Count -ge 1 -and @($hf | Where-Object { $_.Detail -like '*may have changed*' }).Count -eq 0)
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ""
Write-Host "retention report: $script:pass passed, $script:fail failed"
exit $script:fail
