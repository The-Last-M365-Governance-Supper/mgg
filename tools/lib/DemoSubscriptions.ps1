# Demo area: the commercial subscriptions of the tenant (feed graph-subscriptions, GET /directory/subscriptions). Invented data, derived from the licences the Identity area landed (it must run first):
# one or two subscriptions per licence whose units add up to the pool, so that the next lifecycle dates cover every state of Licence_Subscription:
#   within 30 days (Office 365 E5, Visio, a trial), within 90 days (Teams Phone, Power BI Pro), later, no date (the project add-on), ended (a deleted subscription of the compliance add-on),
#   and one licence whose subscriptions do not add up to the pool (Microsoft 365 F3: 5 units fewer).
# Feeds: graph-subscriptions. Tables: Entra_Subscription.
function Add-MggDemoSubscriptions($ctx) {
    $now = $ctx.Now
    $when = $now.AddMinutes(-45)
    $pool = @(Invoke-MggQuery -Store $ctx.Store -Sql 'SELECT skuId, skuPartNumber, prepaidUnits FROM Entra_License_Current')
    if ($pool.Count -eq 0) { return 0 }
    $owner = '00000000-0000-0000-0000-00000000a001'
    function Guid-Of([string]$Text) { [guid]::new([Security.Cryptography.MD5]::HashData([Text.Encoding]::UTF8.GetBytes($Text))).ToString() }
    # part number -> subscriptions: units as a share of the pool, days to the next lifecycle date (null = none), status, trial
    $plan = @{
        ENTERPRISEPREMIUM  = @(@{ Share = 0.6; Days = 21 }, @{ Share = 0.4; Days = 200 })
        MCOEV              = @(@{ Share = 1.0; Days = 64 })
        SPE_E3             = @(@{ Share = 1.0; Days = 320 })
        SPE_F1             = @(@{ Share = 1.0; Days = 150; Minus = 5 })
        POWER_BI_PRO       = @(@{ Share = 1.0; Days = 85 })
        AAD_PREMIUM_P2     = @(@{ Share = 1.0; Days = 400 })
        VISIOCLIENT        = @(@{ Share = 1.0; Days = 10 })
        COMPLIANCE_ADDON   = @(@{ Share = 1.0; Days = 365 }, @{ Share = 0.0; Days = -40; Status = 'Deleted' })
        GROWING_ADDON      = @(@{ Share = 1.0; Days = 120 })
        PROJECT_ADDON      = @(@{ Share = 1.0; Days = $null })
        TEAMS_EXPLORATORY  = @(@{ Share = 1.0; Days = 14; Trial = $true })
        FLOW_FREE          = @(@{ Share = 1.0; Days = 700 })
        POWER_BI_STANDARD  = @(@{ Share = 1.0; Days = 700 })
        Microsoft_Teams_Rooms_Pro = @(@{ Share = 1.0; Days = 180 })
    }
    $rows = [System.Collections.Generic.List[object]]::new()
    foreach ($p in ($pool | Sort-Object skuPartNumber)) {
        if (-not $plan.ContainsKey([string]$p.skuPartNumber)) { continue }
        $enabled = [int](($p.prepaidUnits | ConvertFrom-Json).enabled)
        $i = 0; $left = $enabled
        $subs = @($plan[[string]$p.skuPartNumber])
        foreach ($s in $subs) {
            $i++
            $units = if ($s.Status -eq 'Deleted') { [int]($enabled * 0.1) } elseif ($i -eq @($subs | Where-Object { $_.Status -ne 'Deleted' }).Count) { $left } else { [int]($enabled * $s.Share) }
            if ($s.Status -ne 'Deleted') { $left -= $units }
            if ($s.Minus) { $units -= $s.Minus }
            $created = $now.AddDays(-365 + ($i * 7)).Date
            $next = if ($null -eq $s.Days) { $null } else { $now.AddDays($s.Days).Date.AddHours(0) }
            $rows.Add([ordered]@{
                id = (Guid-Of "sub-$($p.skuPartNumber)-$i"); commerceSubscriptionId = (Guid-Of "commerce-$($p.skuPartNumber)-$i")
                createdDateTime = $created; isTrial = [bool]$s.Trial; nextLifecycleDateTime = $next
                ownerId = $owner; ownerTenantId = (Guid-Of 'partner-contoso'); ownerType = 'User'
                serviceStatus = (@(@{ appliesTo = 'User'; provisioningStatus = 'Success'; servicePlanId = (Guid-Of "plan-$($p.skuPartNumber)"); servicePlanName = "$($p.skuPartNumber)_PLAN" }) | ConvertTo-Json -Compress -AsArray)
                skuId = $p.skuId; skuPartNumber = $p.skuPartNumber; status = $(if ($s.Status) { $s.Status } else { 'Enabled' }); totalLicenses = $units })
        }
    }
    Demo-LandSweep $ctx -Feed 'graph-subscriptions' -Dates @($when) -Build { param($w, $newest) @{ Entra_Subscription = @($rows) } }
}
