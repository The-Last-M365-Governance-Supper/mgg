# DemoCopilot.ps1 - demo data of the Copilot pack (tools\New-MggDemoStore.ps1, area Copilot). All invented, contoso.
#   graph-report-copilot-usage-user-detail, graph-report-copilot-user-count-summary, graph-report-copilot-user-count-trend (Microsoft's usage report of Microsoft 365 Copilot),
#   and the Copilot licences themselves: two licence products added to the pool and the user licences of the demo (graph-licenses, graph-user-licenses, every complete load),
#   with their price, class and name in the customer's licence files.
# What it plants, on purpose (tests\Test-CopilotPack.ps1 and Test-Demo.ps1 rely on it):
#   - holders in seven entities (Finance, Sales, Engineering, IT, Marketing, Human Resources, Operations) and ONE small entity under the floor of five seats (Legal, three holders);
#   - all four states: Used (one exactly three days before the refresh date), No recent use, Never used (nothing recorded), Not known (two seats with no row in the report);
#   - two people in the report who hold no Copilot seat (one with the name in capitals: the join ignores case);
#   - four people holding Microsoft Copilot Studio, which the setting CopilotProductExclude keeps out of the seats;
#   - the report's refresh date is four days before the demo's "now" (the reports are days behind).
# The random choices come from the generator's own seed (Seed + 4242), not from the shared one, so no other area's data moves when this one is on or off.
# Runs after Identity (it adds to the licence loads) and before Engine.

function Add-MggDemoCopilot($ctx) {
    $s = $ctx.Store; $now = $ctx.Now; $total = 0
    $rng = [Random]::new($ctx.Seed + 4242)
    function Day([datetime]$d) { $d.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    function Col([string]$Raw) { ($Raw -replace '[^A-Za-z0-9_]', '_') }          # the collector's column names: Write-MggRow replaces every other character by _
    function Q($sql, $p = @{}) { @(Invoke-MggQuery -Store $s -Sql $sql -Parameters $p) }

    $refresh = $now.Date.AddDays(-4)                                              # Microsoft's refresh date of the report: days behind
    $apps = @(                                                                    # label, detail column, seat key, summary prefix
        @('Microsoft 365 Copilot', 'Microsoft 365 Copilot Last Activity Date', 'Microsoft 365 Copilot'), @('Copilot Chat', 'Copilot Chat Last Activity Date', 'Copilot Chat'),
        @('Teams', 'Microsoft Teams Copilot Last Activity Date', 'Microsoft Teams'), @('Word', 'Word Copilot Last Activity Date', 'Word'), @('Excel', 'Excel Copilot Last Activity Date', 'Excel'),
        @('PowerPoint', 'PowerPoint Copilot Last Activity Date', 'PowerPoint'), @('Outlook', 'Outlook Copilot Last Activity Date', 'Outlook'), @('OneNote', 'OneNote Copilot Last Activity Date', 'OneNote'),
        @('Loop', 'Loop Copilot Last Activity Date', 'Loop'), @('Edge', 'Edge Last Activity Date', 'Edge'))

    # ---------------------------------------------------------------- who holds a seat: by entity (department), in a fixed order of the world's members
    $plan = [ordered]@{ 'Finance' = 12; 'Sales' = 18; 'Engineering' = 26; 'IT' = 11; 'Marketing' = 9; 'Human Resources' = 7; 'Operations' = 8; 'Legal' = 3 }
    $holders = [System.Collections.Generic.List[object]]::new()
    foreach ($d in $plan.Keys) {
        $want = if ($d -eq 'Legal') { 3 } else { [int][math]::Max(5, [math]::Round($plan[$d] * $ctx.Scale)) }
        $pool = @($ctx.Members | Where-Object { $_.Dept -eq $d -and $_.Enabled } | Select-Object -Skip 3 -First $want)
        foreach ($u in $pool) { $holders.Add([ordered]@{ U = $u; Dept = $d }) }
    }
    # the state of each seat: by position inside its entity, so every entity but the small one has every state
    $byDept = $holders | Group-Object { $_.Dept }
    foreach ($g in $byDept) {
        $i = 0
        foreach ($h in $g.Group) {
            if ($g.Name -eq 'Legal') { $h.State = @('Used', 'Never', 'Used')[$i] }
            else { $h.State = switch ($i % 7) { 0 { 'Never' } 1 { 'Old' } 2 { 'Used' } 3 { 'Used' } 4 { 'Old' } 5 { 'Used' } default { 'Used' } } }
            $i++
        }
    }
    $nokno = @($holders | Where-Object { $_.Dept -in 'Sales', 'Engineering' -and $_.State -eq 'Used' } | Select-Object -First 2)       # seats with no row in the report
    foreach ($h in $nokno) { $h.State = 'NoRow' }
    $three = @($holders | Where-Object { $_.State -eq 'Used' -and $_.Dept -eq 'Finance' } | Select-Object -First 1)               # used exactly three days before the refresh date
    $reportOnly = @($ctx.Members | Where-Object { $_.Dept -eq 'Research' -and $_.Enabled } | Select-Object -Skip 5 -First 2)     # in the report, no seat in the licence data
    $studio = @($ctx.Members | Where-Object { $_.Dept -eq 'Marketing' -and $_.Enabled } | Select-Object -Skip 30 -First 4)         # Copilot Studio holders: not Copilot seats

    # ---------------------------------------------------------------- the report rows
    $fixed = 'Report Refresh Date', 'User Principal Name', 'Display Name', 'Report Period', 'Prompts submitted for all apps', 'Prompts submitted for Copilot Chat (work)', 'Prompts submitted for Copilot Chat (web)',
             'Active Usage Days for all apps', 'Last Activity Date', 'Copilot Chat Last Activity Date', 'Microsoft Teams Copilot Last Activity Date', 'Word Copilot Last Activity Date', 'Excel Copilot Last Activity Date',
             'PowerPoint Copilot Last Activity Date', 'Outlook Copilot Last Activity Date', 'OneNote Copilot Last Activity Date', 'Loop Copilot Last Activity Date', 'Copilot Chat (work) Last Activity Date',
             'Copilot Chat (web) Last Activity Date', 'Microsoft 365 Copilot Last Activity Date', 'Edge Last Activity Date'
    $appCount = @{}; foreach ($a in $apps) { $appCount[$a[0]] = 0 }
    function New-UsageRow($u, [string]$state, [datetime]$asOf, [bool]$threeDays, [bool]$capitals, [bool]$count) {
        $row = [ordered]@{}; foreach ($c in $fixed) { $row[(Col $c)] = $null }
        $row[(Col 'Report Refresh Date')] = Day $asOf; $row[(Col 'User Principal Name')] = $(if ($capitals) { $u.Upn.ToUpperInvariant() } else { $u.Upn }); $row[(Col 'Display Name')] = $u.Display; $row[(Col 'Report Period')] = '180'
        $row[(Col 'Prompts submitted for all apps')] = 0; $row[(Col 'Prompts submitted for Copilot Chat (work)')] = 0; $row[(Col 'Prompts submitted for Copilot Chat (web)')] = 0; $row[(Col 'Active Usage Days for all apps')] = 0
        if ($state -eq 'Never') { return $row }
        $last = if ($state -eq 'Old') { $asOf.AddDays(-$rng.Next(35, 150)) } elseif ($threeDays) { $asOf.AddDays(-3) } else { $asOf.AddDays(-$rng.Next(0, 26)) }
        $row[(Col 'Last Activity Date')] = Day $last
        $take = 1 + $rng.Next(0, 4); $order = 0..($apps.Count - 1) | Sort-Object { $rng.Next() }
        for ($k = 0; $k -lt $take; $k++) {
            $a = $apps[$order[$k]]; $when = if ($k -eq 0) { $last } else { $last.AddDays(-$rng.Next(0, 30)) }
            $row[(Col $a[1])] = Day $when; if ($count) { $appCount[$a[0]]++ }
        }
        $row[(Col 'Prompts submitted for all apps')] = $rng.Next(3, 400); $row[(Col 'Prompts submitted for Copilot Chat (work)')] = $rng.Next(0, 90); $row[(Col 'Prompts submitted for Copilot Chat (web)')] = $rng.Next(0, 30)
        $row[(Col 'Active Usage Days for all apps')] = $rng.Next(1, 60)
        $row
    }
    $rowsNew = [System.Collections.Generic.List[object]]::new(); $rowsOld = [System.Collections.Generic.List[object]]::new()
    $capDone = $false
    foreach ($h in $holders) {
        if ($h.State -eq 'NoRow') { continue }
        $is3 = ($three.Count -gt 0 -and $h -eq $three[0]); $cap = (-not $capDone -and $h.State -eq 'Used' -and $h.Dept -eq 'IT'); if ($cap) { $capDone = $true }
        $rowsNew.Add((New-UsageRow $h.U $h.State $refresh $is3 $cap $true))
        $rowsOld.Add((New-UsageRow $h.U $h.State $refresh.AddDays(-7) $false $false $false))
    }
    foreach ($u in $reportOnly) { $rowsNew.Add((New-UsageRow $u 'Used' $refresh $false $false $true)); $rowsOld.Add((New-UsageRow $u 'Used' $refresh.AddDays(-7) $false $false $false)) }
    # the older load carries the refresh date of a week before: the same people, other dates (history for the loads panel, nothing reads it)
    $dates = @($now.AddDays(-7).AddHours(-3), $now.AddHours(-3))
    $total += Demo-LandSweep $ctx -Feed 'graph-report-copilot-usage-user-detail' -Dates $dates -Build {
        param($when, $isNewest)
        @{ Report_CopilotUsageUserDetail = @($(if ($isNewest) { $rowsNew } else { $rowsOld })) }
    }

    # ---------------------------------------------------------------- Microsoft's own summary: close to the seats' counts, an app or two off on purpose
    $shown = @($holders | Where-Object { $_.State -ne 'NoRow' }).Count + $reportOnly.Count
    $sum = [ordered]@{}
    foreach ($c in 'Report Refresh Date', 'Report Period') { $sum[(Col $c)] = $null }
    $sum[(Col 'Report Refresh Date')] = Day $refresh; $sum[(Col 'Report Period')] = '180'
    $enabled = @($holders).Count + $reportOnly.Count + 1
    $any = @($rowsNew | Where-Object { $_[(Col 'Last Activity Date')] }).Count
    $sum[(Col 'Any App Enabled Users')] = $enabled; $sum[(Col 'Any App Active Users')] = $any
    $di = 0
    foreach ($a in $apps) {
        $mine = $appCount[$a[0]]
        $delta = switch ($di % 4) { 1 { 2 } 3 { -1 } default { 0 } }                  # every other app differs by a little
        $sum[(Col "$($a[2]) Enabled Users")] = $enabled; $sum[(Col "$($a[2]) Active Users")] = [math]::Max(0, $mine + $delta); $di++
    }
    $sum[(Col 'Total Prompts Submitted')] = $rng.Next(2000, 9000); $sum[(Col 'Average Prompts Submitted Per User')] = $rng.Next(20, 60)
    $total += Demo-LandSweep $ctx -Feed 'graph-report-copilot-user-count-summary' -Dates $dates -Build {
        param($when, $isNewest)
        $r = [ordered]@{}; foreach ($k in $sum.Keys) { $r[$k] = $sum[$k] }
        if (-not $isNewest) { $r[(Col 'Report Refresh Date')] = Day $refresh.AddDays(-7) }
        @{ Report_CopilotUserCountSummary = @(, $r) }
    }

    # ---------------------------------------------------------------- Microsoft's trend: one row per day of the period, enabled grows, active moves with the week
    $trend = [System.Collections.Generic.List[object]]::new()
    for ($d = 179; $d -ge 0; $d--) {
        $day = $refresh.AddDays(-$d); $grow = [int]($enabled * [math]::Min(1.0, 0.35 + (180 - $d) / 180.0 * 0.65))
        $wk = if ($day.DayOfWeek -in 'Saturday', 'Sunday') { 0.15 } else { 0.55 }
        $act = [int]($grow * ($wk + $rng.NextDouble() * 0.25))
        $row = [ordered]@{}
        $row[(Col 'Report Refresh Date')] = Day $refresh; $row[(Col 'Report Date')] = Day $day
        $row[(Col 'Any App Enabled Users')] = $grow; $row[(Col 'Any App Active Users')] = $act
        $row[(Col 'Microsoft Teams Enabled Users')] = $grow; $row[(Col 'Microsoft Teams Active Users')] = [int]($act * 0.4)
        $row[(Col 'Report Period')] = '180'; $row[(Col 'Prompts Submitted')] = $act * 6
        $trend.Add($row)
    }
    $total += Demo-LandSweep $ctx -Feed 'graph-report-copilot-user-count-trend' -Dates @($now.AddHours(-3)) -Build {
        param($when, $isNewest)
        @{ Report_CopilotUserCountTrend = @($trend) }
    }

    # ---------------------------------------------------------------- the licences: two products added to every complete load of the pool and of the user licences
    $cop = @{ Id = (Demo-Guid 'sku' 21); Part = 'Microsoft_365_Copilot'; Name = 'Microsoft 365 Copilot' }
    $stu = @{ Id = (Demo-Guid 'sku' 22); Part = 'Microsoft_Copilot_Studio'; Name = 'Microsoft Copilot Studio' }
    $plan1 = ConvertTo-Json -InputObject @([ordered]@{ servicePlanId = (Demo-Guid 'plan-copilot' 1); servicePlanName = 'COPILOT_M365'; provisioningStatus = 'Success'; appliesTo = 'User' }) -Compress -Depth 4
    foreach ($ld in (Q 'SELECT LoadId, StartedUtc FROM "Load" WHERE Feed = @f AND Status = ''Complete'' ORDER BY LoadId' @{ f = 'graph-licenses' })) {
        $when = [datetime]::Parse([string]$ld.StartedUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal)
        $pool = @(
            [ordered]@{ skuId = $cop.Id; skuPartNumber = $cop.Part; capabilityStatus = 'Enabled'; appliesTo = 'User'; prepaidUnits = (@{ enabled = $holders.Count + 6; suspended = 0; warning = 0; lockedOut = 0 } | ConvertTo-Json -Compress); consumedUnits = $holders.Count; servicePlans = $plan1 }
            [ordered]@{ skuId = $stu.Id; skuPartNumber = $stu.Part; capabilityStatus = 'Enabled'; appliesTo = 'User'; prepaidUnits = (@{ enabled = 25; suspended = 0; warning = 0; lockedOut = 0 } | ConvertTo-Json -Compress); consumedUnits = $studio.Count; servicePlans = $plan1 })
        $total += Demo-WriteTable $ctx 'Entra_License' $pool ([long]$ld.LoadId) $when
        $null = Invoke-MggNonQuery -Store $s -Sql 'UPDATE "Load" SET "Rows" = COALESCE("Rows", 0) + @n WHERE LoadId = @id' -Parameters @{ n = 2; id = [long]$ld.LoadId }
    }
    foreach ($ld in (Q 'SELECT LoadId, StartedUtc FROM "Load" WHERE Feed = @f AND Status = ''Complete'' ORDER BY LoadId' @{ f = 'graph-user-licenses' })) {
        $when = [datetime]::Parse([string]$ld.StartedUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal)
        $ul = [System.Collections.Generic.List[object]]::new()
        foreach ($h in $holders) { $ul.Add([ordered]@{ UserId = $h.U.Id; UserPrincipalName = $h.U.Upn; SkuId = $cop.Id; AssignedByGroup = $null; State = 'Active'; Error = $null; LastUpdatedDateTime = (Demo-Iso $now.AddDays(-90)); DisabledPlans = $null }) }
        foreach ($u in $studio) { $ul.Add([ordered]@{ UserId = $u.Id; UserPrincipalName = $u.Upn; SkuId = $stu.Id; AssignedByGroup = $null; State = 'Active'; Error = $null; LastUpdatedDateTime = (Demo-Iso $now.AddDays(-90)); DisabledPlans = $null }) }
        $total += Demo-WriteTable $ctx 'Entra_UserLicense' $ul ([long]$ld.LoadId) $when
        $null = Invoke-MggNonQuery -Store $s -Sql 'UPDATE "Load" SET "Rows" = COALESCE("Rows", 0) + @n WHERE LoadId = @id' -Parameters @{ n = $ul.Count; id = [long]$ld.LoadId }
    }

    # ---------------------------------------------------------------- the customer's licence files: one row more in price, class and name (the files of DemoIdentity are read back and written whole)
    Import-Module (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'src\lib\Mgg.Materialize.psm1') -DisableNameChecking
    $dir = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demo-copilot-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $null = New-Item -ItemType Directory -Force -Path $dir
    try {
        function Add-SetupRows([string]$Table, [string]$File, [string[]]$Columns, [string[]]$Extra) {
            $lines = [System.Collections.Generic.List[string]]::new(); $lines.Add(($Columns -join ','))
            foreach ($r in (Q "SELECT * FROM Setup_$Table")) { $lines.Add((($Columns | ForEach-Object { $v = [string]$r.$_; if ($v -match '[,"]') { '"' + $v.Replace('"', '""') + '"' } else { $v } }) -join ',')) }
            foreach ($e in $Extra) { $lines.Add($e) }
            Set-Content -LiteralPath (Join-Path $dir $File) $lines -Encoding utf8
            $null = Mgg.Materialize\Import-MggSetupTable -Store $s -Path (Join-Path $dir $File)
        }
        Add-SetupRows 'LicencePrice' 'LicencePrice.csv' @('SkuPartNumber', 'YearlyPrice', 'Currency', 'ValidFrom') @('Microsoft_365_Copilot,360,EUR,')
        Add-SetupRows 'LicenceClass' 'LicenceClass.csv' @('SkuPartNumber', 'Class') @('Microsoft_365_Copilot,Add-on', 'Microsoft_Copilot_Studio,Add-on')
        Add-SetupRows 'LicenceProduct' 'LicenceProduct.csv' @('SkuPartNumber', 'ProductName') @('Microsoft_365_Copilot,Microsoft 365 Copilot', 'Microsoft_Copilot_Studio,Microsoft Copilot Studio')
    }
    finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
    $total
}
