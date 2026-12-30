# RetentionFixture.ps1 - dot-sourced by Test-RetentionReport.ps1 and Test-RetentionDashboards.ps1: builds a small store of invented contoso data in the
# landing tables of the retention collector (and the sweeps it reads), so the views of reports\retention can be checked by hand. No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'RetentionFixture.ps1')
#   New-RetentionFixture -Path <db> -Loads 2 -DriverPath <dir> [-Minimal]
#
# Loads: 1 = "yesterday" (finance and hr only), 2 = "today" (every site). Dates are ABSOLUTE (the tests set AsOfDate 2026-06-15), only the load times are relative.
# -Minimal lands only the site list and the preservation hold feed: no property bag, no usage report.
# Sites (load 2):  finance (classification Confidential), hr (Internal), legal (none), dates (none)           visited, library with items
#                  empty (no library), gone (deleted), locked (locked)                                         visited
#                  queued (never visited), broken (Fail, ledger Failed), parked (three Errors, ledger Parked)  not visited / failed / parked
# Items  (id site ext size / total created modified entered label):
#    1 finance docx 1,000,000 / 5,000,000 v4  2023-01-10 2024-07-31 2025-01-05
#    2 finance xlsx 2,000,000 / 2,000,000 v1  2023-01-10 2024-06-15 2025-12-01
#    3 finance pdf    500,000 / 1,500,000 v3  2019-01-01 2020-01-01 2020-02-01
#    4 finance docx   300,000 /   300,000 v1  2024-03-01 2025-03-01 2025-03-05  label Contract
#    5 hr      pptx   400,000 /   400,000 v1  2024-01-01 2025-01-01 2026-05-01
#    6 hr      docx   100,000 /   100,000 v1  2024-01-01 2025-01-01 2026-03-17
#    7 hr      (no extension) 10,000 / 10,000 v1  2024-01-01 2025-01-01 2026-06-10
#    9 legal   docx   200,000 /   800,000 v2  2025-06-15 2025-06-16 2026-06-01
#   10 legal   docx   700,000 /   700,000 v1  2023-01-01 2023-01-01 2023-02-01  label LegalHold
#   11 legal   msg     50,000 /    50,000 v1  2024-02-29 2024-02-29 2025-01-01
#   12 dates   docx 1,000,000 / 1,000,000 v1  created 1601-01-01 (before 1990)
#   13 dates   docx   500,000 /   500,000 v1  created 2099-01-01 (in the future)
#   14 dates   docx    10,000 /    10,000 v1  no date at all
#   15 dates   docx    20,000 /    20,000 v1  2025-12-31 2025-12-31 2026-01-10
# Load 1 has items 1, 2, 3, 5, 6 only (finance and hr).
# Held bytes: finance 8,800,000, hr 510,000, legal 1,550,000, dates 1,530,000; 12,390,000 in all (version bytes 4,000,000 + 1,000,000 + 600,000 = 5,600,000).
$script:RetFx = @{ Sites = [ordered]@{
        finance = @{ Url = 'https://contoso.sharepoint.com/sites/finance'; Id = 'f0000000-0000-0000-0000-000000000001'; Name = 'Finance' }
        hr      = @{ Url = 'https://contoso.sharepoint.com/sites/hr';      Id = 'f0000000-0000-0000-0000-000000000002'; Name = 'Human Resources' }
        legal   = @{ Url = 'https://contoso.sharepoint.com/sites/legal';   Id = 'f0000000-0000-0000-0000-000000000003'; Name = 'Legal' }
        dates   = @{ Url = 'https://contoso.sharepoint.com/sites/dates';   Id = 'f0000000-0000-0000-0000-000000000004'; Name = 'Odd dates' }
        empty   = @{ Url = 'https://contoso.sharepoint.com/sites/empty';   Id = 'f0000000-0000-0000-0000-000000000005'; Name = 'No library' }
        gone    = @{ Url = 'https://contoso.sharepoint.com/sites/gone';    Id = 'f0000000-0000-0000-0000-000000000006'; Name = 'Deleted' }
        locked  = @{ Url = 'https://contoso.sharepoint.com/sites/locked';  Id = 'f0000000-0000-0000-0000-000000000007'; Name = 'Locked' }
        queued  = @{ Url = 'https://contoso.sharepoint.com/sites/queued';  Id = 'f0000000-0000-0000-0000-000000000008'; Name = 'Waiting' }
        broken  = @{ Url = 'https://contoso.sharepoint.com/sites/broken';  Id = 'f0000000-0000-0000-0000-000000000009'; Name = 'Broken' }
        parked  = @{ Url = 'https://contoso.sharepoint.com/sites/parked';  Id = 'f0000000-0000-0000-0000-00000000000a'; Name = 'Parked' } } }

function Get-RetentionFixtureItems {
    # The item list as plain data: used by the fixture to land rows and by the tests to compute the expected values independently of the views.
    function It($id, $site, $ext, [long]$size, [long]$total, [int]$ver, $created, $modified, $entered, $label = $null) {
        [pscustomobject]@{ Id = $id; Site = $site; Ext = $ext; Size = $size; Total = $total; Ver = $ver; Created = $created; Modified = $modified; Entered = $entered; Label = $label }
    }
    @(
        (It 1 'finance' 'docx' 1000000 5000000 4 '2023-01-10' '2024-07-31' '2025-01-05')
        (It 2 'finance' 'xlsx' 2000000 2000000 1 '2023-01-10' '2024-06-15' '2025-12-01')
        (It 3 'finance' 'pdf'   500000 1500000 3 '2019-01-01' '2020-01-01' '2020-02-01')
        (It 4 'finance' 'docx'  300000  300000 1 '2024-03-01' '2025-03-01' '2025-03-05' 'Contract')
        (It 5 'hr' 'pptx' 400000 400000 1 '2024-01-01' '2025-01-01' '2026-05-01')
        (It 6 'hr' 'docx' 100000 100000 1 '2024-01-01' '2025-01-01' '2026-03-17')
        (It 7 'hr' $null   10000  10000 1 '2024-01-01' '2025-01-01' '2026-06-10')
        (It 9 'legal' 'docx' 200000 800000 2 '2025-06-15' '2025-06-16' '2026-06-01')
        (It 10 'legal' 'docx' 700000 700000 1 '2023-01-01' '2023-01-01' '2023-02-01' 'LegalHold')
        (It 11 'legal' 'msg'   50000  50000 1 '2024-02-29' '2024-02-29' '2025-01-01')
        (It 12 'dates' 'docx' 1000000 1000000 1 '1601-01-01' '2025-01-01' '2025-01-02')
        (It 13 'dates' 'docx'  500000  500000 1 '2099-01-01' '2025-01-01' '2025-01-02')
        (It 14 'dates' 'docx'   10000   10000 1 $null $null $null)
        (It 15 'dates' 'docx'   20000   20000 1 '2025-12-31' '2025-12-31' '2026-01-10')
    )
}

function New-RetentionFixture {
    param([Parameter(Mandatory)][string]$Path, [int]$Loads = 2, [Parameter(Mandatory)][string]$DriverPath, [switch]$Minimal)
    $now = [datetime]::UtcNow
    function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
    function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
    function DateIso($d) { if ($d) { "${d}T10:00:00Z" } else { $null } }
    $day2 = $now; $day1 = $now.AddDays(-1)
    $fx = $script:RetFx
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $keysUrl = 'SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0'
        $feeds = [ordered]@{
            'spo-sites'                   = @('graph', 'sweep', 'Spo_Site')
            'spo-site-propertybag'        = @('spo', 'visit', 'Spo_SitePropertyBag', 'Spo_SitePropertyBagVisit')
            'graph-report-sharepoint-site-usage' = @('graph', 'sweep', 'Report_SharePointSiteUsageDetail')
            'spo-site-preservation-hold'  = @('spo', 'visit', 'Spo_SitePreservationHold', 'Spo_SitePreservationHoldVisit')
        }
        foreach ($f in $feeds.Keys) {
            if ($Minimal -and $f -in 'spo-site-propertybag', 'graph-report-sharepoint-site-usage') { continue }
            $reg = @{ Store = $s; Name = $f; Shape = $feeds[$f][1]; Connector = $feeds[$f][0]; CadenceMinutes = 1440; Tables = [string[]]@($feeds[$f][2..($feeds[$f].Count - 1)]) }
            if ($feeds[$f][1] -eq 'visit') { $reg.KeysSql = $keysUrl }
            Register-MggFeed @reg
        }
        function Land($feed, [hashtable]$tables, $when, $items, $allKeys) {
            $id = Start-MggLoad -Store $s -Feed $feed -NowUtc $when
            if ($items) {
                $null = Update-MggCurrentView -Store $s -Feed 'spo-sites'
                $null = Sync-MggVisitItems -Store $s -Feed $feed -Keys ([string[]]@($allKeys)) -NowUtc $when
                $null = Use-MggTransaction -Store $s -Script {
                    foreach ($k in $items.Keys) {
                        $it = $items[$k]
                        if (@($it.Rows).Count -gt 0) { $null = Write-MggRows -Store $s -Table $it.Table -Rows (Rows $it.Rows) -LoadId $id -ItemKey $k -NowUtc $when }
                        $null = Write-MggRows -Store $s -Table $it.VisitTable -Rows (Rows @($it.Visit)) -LoadId $id -ItemKey $k -NowUtc $when
                        $null = Set-MggVisitItem -Store $s -Feed $feed -ItemKey $k -Outcome Done -LoadId $id -NowUtc $when
                    }
                }
            }
            else { foreach ($t in $tables.Keys) { if (@($tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $tables[$t]) -LoadId $id -NowUtc $when } } }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $when.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed $feed
            $id
        }
        $allItems = @(Get-RetentionFixtureItems)
        $allKeys = @($fx.Sites.Values | ForEach-Object { $_.Url })
        for ($k = 1; $k -le $Loads; $k++) {
            $when = if ($k -eq 1 -and $Loads -ge 2) { $day1 } else { $day2 }
            $two = ($k -ge 2) -or ($Loads -eq 1)
            $siteRows = @($fx.Sites.Values | ForEach-Object { [ordered]@{ SiteId = $_.Id; WebUrl = $_.Url; DisplayName = $_.Name; CreatedDateTime = '2020-01-01T00:00:00Z'; LastModifiedDateTime = '2026-06-01T00:00:00Z'; IsPersonalSite = 0 } })
            $siteRows += [ordered]@{ SiteId = 'f0000000-0000-0000-0000-0000000000ff'; WebUrl = 'https://contoso-my.sharepoint.com/personal/ada_contoso_com'; DisplayName = 'Ada'; CreatedDateTime = '2020-01-01T00:00:00Z'; LastModifiedDateTime = '2026-06-01T00:00:00Z'; IsPersonalSite = 1 }
            $null = Land 'spo-sites' @{ Spo_Site = $siteRows } $when $null $null
            if (-not $Minimal) {
                $bag = @{}
                foreach ($c in @(@('finance', 'Confidential'), @('hr', 'Internal'))) {
                    $st = $fx.Sites[$c[0]]
                    $bag[$st.Url] = @{ Table = 'Spo_SitePropertyBag'; VisitTable = 'Spo_SitePropertyBagVisit'
                        Rows = @([ordered]@{ SiteId = $st.Id; SiteUrl = $st.Url; PropertyKey = 'Classification'; PropertyKeyRaw = 'Classification'; PropertyValue = $c[1] }, [ordered]@{ SiteId = $st.Id; SiteUrl = $st.Url; PropertyKey = 'vti_title'; PropertyKeyRaw = 'vti_title'; PropertyValue = $st.Name })
                        Visit = [ordered]@{ SiteId = $st.Id; SiteUrl = $st.Url; State = 'Active'; GroupId = $null; KeyCount = 2 } }
                }
                $null = Land 'spo-site-propertybag' @{} $when $bag $allKeys
                $ur = @(
                    [ordered]@{ Report_Refresh_Date = '2026-06-14'; Site_Id = $fx.Sites.finance.Id; Site_URL = $fx.Sites.finance.Url; Is_Deleted = 'False'; Last_Activity_Date = '2026-06-10'; File_Count = 100; Storage_Used__Byte_ = '20000000'; Storage_Allocated__Byte_ = '100000000'; Root_Web_Template = 'Team site' }
                    [ordered]@{ Report_Refresh_Date = '2026-06-14'; Site_Id = $fx.Sites.legal.Id;   Site_URL = $fx.Sites.legal.Url;   Is_Deleted = 'False'; Last_Activity_Date = '2026-06-10'; File_Count = 10;  Storage_Used__Byte_ = '1000000';  Storage_Allocated__Byte_ = '100000000'; Root_Web_Template = 'Team site' }
                    [ordered]@{ Report_Refresh_Date = '2026-06-14'; Site_Id = $fx.Sites.hr.Id;      Site_URL = $fx.Sites.hr.Url;      Is_Deleted = 'False'; Last_Activity_Date = '2026-06-10'; File_Count = 50;  Storage_Used__Byte_ = '3000000';  Storage_Allocated__Byte_ = '100000000'; Root_Web_Template = 'Team site' })
                $null = Land 'graph-report-sharepoint-site-usage' @{ Report_SharePointSiteUsageDetail = $ur } $when $null $null
            }
            # the preservation hold feed
            $hold = [ordered]@{}
            $siteList = if ($two) { @('finance', 'hr', 'legal', 'dates', 'empty', 'gone', 'locked') } else { @('finance', 'hr') }
            foreach ($key in $siteList) {
                $st = $fx.Sites[$key]
                $mine = @($allItems | Where-Object { $_.Site -eq $key -and ($two -or $_.Id -in 1, 2, 3, 5, 6) })
                $rows = @($mine | ForEach-Object {
                    [ordered]@{ SiteId = $st.Id; SiteUrl = $st.Url; ItemId = $_.Id; Extension = $_.Ext; SizeBytes = $_.Size; TotalSizeBytes = $_.Total; TotalFileStreamSizeBytes = $_.Size
                        VersionString = "$($_.Ver).0"; VersionCount = $_.Ver; Created = (DateIso $_.Created); Modified = (DateIso $_.Modified); EnteredUtc = (DateIso $_.Entered)
                        FileModifiedUtc = (DateIso $_.Modified); RetentionLabel = $_.Label; LabelAppliedUtc = $null } })
                $state = switch ($key) { 'empty' { 'NoLibrary' } 'gone' { 'Deleted' } 'locked' { 'Locked' } default { 'Active' } }
                $held = [long](@($mine | ForEach-Object { [math]::Max($_.Size, $_.Total) } | Measure-Object -Sum).Sum)
                $sz = [long](@($mine | ForEach-Object { $_.Size } | Measure-Object -Sum).Sum)
                $hold[$st.Url] = @{ Table = 'Spo_SitePreservationHold'; VisitTable = 'Spo_SitePreservationHoldVisit'; Rows = $rows
                    Visit = [ordered]@{ SiteId = $(if ($state -in 'Deleted', 'Locked') { $null } else { $st.Id }); SiteUrl = $st.Url; State = $state; GroupId = $null; ItemsRead = $rows.Count; Pages = 1; FoldersSkipped = 0
                                        Truncated = 0; TruncatedReason = $null; LibraryItemCount = $rows.Count; FieldsUsed = 'ext,label,total,ver'; HeldBytes = $held; SizeBytes = $sz } }
            }
            $lid = Land 'spo-site-preservation-hold' @{} $when $hold $allKeys
            if ($k -eq $Loads) {
                # the ledger: a site that failed, a site that is parked after three errors; 'queued' is never touched
                $null = Set-MggVisitItem -Store $s -Feed 'spo-site-preservation-hold' -ItemKey $fx.Sites.broken.Url -Outcome Fail -LoadId $lid -Error 'Item key is not a SharePoint Online site URL' -NowUtc $when.AddMinutes(5)
                1..3 | ForEach-Object { $null = Set-MggVisitItem -Store $s -Feed 'spo-site-preservation-hold' -ItemKey $fx.Sites.parked.Url -Outcome Error -LoadId $lid -Error 'access denied' -NowUtc $when.AddMinutes(5 + $_) }
            }
        }
        foreach ($f in $feeds.Keys) { if (-not ($Minimal -and $f -in 'spo-site-propertybag', 'graph-report-sharepoint-site-usage')) { $null = Sync-MggIndexes -Store $s -Feed $f -Analyze } }
    }
    finally { Close-MggStore -Store $s }
}
