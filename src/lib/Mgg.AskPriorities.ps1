# Mgg.AskPriorities.ps1 - mgg_priorities and the joined findings table, dot-sourced into Mgg.Ask.psm1 (it shares that module's private functions).
# The combination of findings with their entity, owners, age and licence money is done HERE, in the server's own code, over rows read by name through the view reader
# (Get-MggViewRows via Read-AskRaw): the reader cannot join. An engine view Mgg_Backlog (one row per entity and per owner with the same figures) would make each of these one read;
# see docs\ask.md, "What an engine view would change".
#
# Fairness rules enforced here (docs\ask.md): what could not be attributed (unmapped, unknown, tenant-wide, not in the inventory, no owner, an owner who is disabled or gone, a pack with no
# entity attribution) is returned in its own section and never ranked among named units or people. Findings that the history marks Observed, Accepted or Unknown are counted as their own
# figures and never against anyone. A weak attribution (by majority, by name) is said in the row's sentence.

$script:Closing = 'These are signals to open a conversation, not proof of fault.'
$script:NobodyTitle = 'Nobody is yet responsible for these'

function Get-AskConfLevel([string]$Text) { if ($Text -match '^\s*([1-7])\b') { [int]$Matches[1] } else { $null } }

function Test-AskNoEntityWords([string]$Text) {
    if ([string]::IsNullOrWhiteSpace($Text)) { return $true }
    $Text -match '(?i)^\s*(\d\s+)?(unmapped|unknown|tenant-wide|not in the inventory|not in scope|not applicable|\(no entity\)|entity dimension not installed)'
}

function Get-AskJoinedFindings {
    # The findings of the open list (Mgg_Action) - or, where the engine records finding history, of Mgg_FindingState - each with its entity (Mgg_ObjectEntity, else the pack's own
    # *_ActionEntity), its owners (Mgg_Ownership), its age and its state. Cached per session and pack. -IncludeStates: also Observed, Accepted and Unknown ones (State says which).
    param($Ctx, [string]$Pack, [bool]$IncludeStates = $false)
    $ck = "joined|$Pack|$IncludeStates"
    if ($Ctx.Cache.ContainsKey($ck)) { return $Ctx.Cache[$ck] }
    $where = [ordered]@{}; if ($Pack) { $where['Pack'] = $Pack }
    $cap = $Ctx.Settings.ReadCap
    $useState = [bool]$Ctx.HasFindingState
    if ($useState) { $base = @(Read-AskRaw $Ctx 'Mgg_FindingState' $where @() 0 $true) }
    elseif ($Ctx.Views.Contains('mgg_action')) { $base = @(Read-AskRaw $Ctx 'Mgg_Action' $where @() 0 $true) }
    else { $base = @() }
    $partial = ($base.Count -ge $cap)
    $ents = @{}
    if ($Ctx.Views.Contains('mgg_objectentity')) {
        foreach ($e in @(Read-AskRaw $Ctx 'Mgg_ObjectEntity' $where @() 0 $true)) { $ents[("$($e.Pack)|$($e.ObjectType)|$($e.ObjectKey)").ToLowerInvariant()] = $e }
    }
    $licEnt = @{}
    if ($Ctx.Views.Contains('licence_actionentity') -and (-not $Pack -or $Pack -eq 'licences')) {
        foreach ($e in @(Read-AskRaw $Ctx 'Licence_ActionEntity' ([ordered]@{}) @() 0 $true)) { $licEnt[("$($e.Pack)|$($e.Rule)|$($e.ObjectType)|$($e.ObjectKey)").ToLowerInvariant()] = $e }
    }
    $owners = @{}
    if ($Ctx.Views.Contains('mgg_ownership')) {
        foreach ($o in @(Read-AskRaw $Ctx 'Mgg_Ownership' $where @() 0 $true)) {
            $k = ("$($o.Pack)|$($o.ObjectType)|$($o.ObjectKey)").ToLowerInvariant()
            if (-not $owners.ContainsKey($k)) { $owners[$k] = [System.Collections.Generic.List[object]]::new() }
            $owners[$k].Add($o)
        }
    }
    $packStale = @{}
    $out = [System.Collections.Generic.List[object]]::new()
    foreach ($f in $base) {
        $state = 'Open'; $days = $null; $stale = $null
        if ($useState) {
            $state = [string]$f.State
            if ($state -eq 'Closed') { continue }
            if ($null -ne $f.DaysOpen -and $f.DaysOpen -isnot [DBNull] -and "$($f.DaysOpen)" -ne '') { $days = [long]$f.DaysOpen }
            if ($null -ne $f.DataIsStale -and $f.DataIsStale -isnot [DBNull]) { $stale = [bool]([long]$f.DataIsStale -ne 0) }
        }
        if (-not $IncludeStates -and $state -ne 'Open') { continue }
        $pk = [string]$f.Pack
        if ($null -eq $stale) {
            if (-not $packStale.ContainsKey($pk)) { $packStale[$pk] = (Get-AskFreshness $Ctx $pk $null).stale }
            $stale = $packStale[$pk]
        }
        $key = ("$pk|$($f.ObjectType)|$($f.ObjectKey)").ToLowerInvariant()
        $ent = $null; $grp = $null; $conf = $null; $attrSource = $null
        if ($ents.ContainsKey($key)) { $e = $ents[$key]; $ent = [string]$e.Entity; $grp = [string]$e.EntityGroup; $conf = [string]$e.Confidence; $attrSource = 'Mgg_ObjectEntity' }
        else {
            $lk = ("$pk|$($f.Rule)|$($f.ObjectType)|$($f.ObjectKey)").ToLowerInvariant()
            if ($licEnt.ContainsKey($lk)) { $e = $licEnt[$lk]; $ent = [string]$e.Entity; $grp = [string]$e.EntityGroup; $conf = [string]$e.EntityConfidence; $attrSource = 'Licence_ActionEntity' }
        }
        $pri = 0; if ($null -ne $f.Priority -and "$($f.Priority)" -match '^\d+$') { $pri = [int]$f.Priority }
        $out.Add([pscustomobject]@{
            Pack = $pk; Rule = [string]$f.Rule; Priority = $pri; ObjectType = [string]$f.ObjectType; ObjectKey = [string]$f.ObjectKey; ObjectName = [string]$f.ObjectName
            Detail = [string]$f.Detail; WhatToDo = [string]$f.WhatToDo; State = $state; DaysOpen = $days; Stale = $stale
            HasAttribution = [bool]$attrSource; Entity = $ent; EntityGroup = $grp; Confidence = $conf; ConfLevel = (Get-AskConfLevel $conf); AttrSource = $attrSource
            Owners = $(if ($owners.ContainsKey($key)) { @($owners[$key].ToArray()) } else { @() })
        })
    }
    $res = [pscustomobject]@{ Findings = @($out.ToArray()); Partial = $partial; UsedState = $useState; AttrViews = @($(if ($ents.Count -gt 0) { 'Mgg_ObjectEntity' }), $(if ($licEnt.Count -gt 0) { 'Licence_ActionEntity' }) | Where-Object { $_ }); HasOwnership = [bool]$Ctx.Views.Contains('mgg_ownership') }
    $Ctx.Cache[$ck] = $res
    $res
}

function Get-AskLicenceMoney {
    # Licence money at stake per entity and group, from Licence_Reclaim joined (here, in code) to Licence_Person for the entity. Certain and Check first are kept apart, each with its currency.
    # Returns @{ ByEntity; ByGroup; Total; Available; AsOf } ; each value: @{ Certain = currency -> @{Amount;Seats}; CertainNotPriced; Check = ...; CheckNotPriced }
    param($Ctx)
    if ($Ctx.Cache.ContainsKey('money')) { return $Ctx.Cache['money'] }
    $res = @{ Available = $false; ByEntity = @{}; ByGroup = @{}; Total = $null }
    if ($Ctx.Views.Contains('licence_reclaim') -and $Ctx.Views.Contains('licence_person')) {
        $res.Available = $true
        $people = @{}
        foreach ($p in @(Read-AskRaw $Ctx 'Licence_Person' ([ordered]@{}) @() 0 $false)) { $people[([string]$p.UserId).ToLowerInvariant()] = $p }
        $new = { @{ Certain = @{}; CertainNotPriced = 0; Check = @{}; CheckNotPriced = 0; Rows = 0 } }
        $res.Total = & $new
        $add = {
            param($bucket, [string]$kind, $amount, [string]$cur)
            if ($kind -eq 'Certain') { $map = $bucket.Certain; $np = 'CertainNotPriced' } else { $map = $bucket.Check; $np = 'CheckNotPriced' }
            if ($null -eq $amount -or $amount -is [DBNull] -or "$amount" -eq '') { $bucket[$np]++; return }
            if (-not $cur) { $bucket[$np]++; return }      # a price without a currency is not used: the seat counts as not priced
            if (-not $map.ContainsKey($cur)) { $map[$cur] = @{ Amount = [double]0; Seats = 0 } }
            $map[$cur].Amount += [double]$amount; $map[$cur].Seats++
        }
        foreach ($r in @(Read-AskRaw $Ctx 'Licence_Reclaim' ([ordered]@{}) @() 0 $false)) {
            $d = [string]$r.Decision
            $kind = if ($d -match '^\s*1\b|Certain') { 'Certain' } elseif ($d -match '^\s*2\b|Check first') { 'Check' } else { $null }
            if (-not $kind) { continue }
            $amount = if ($kind -eq 'Certain') { $r.YearlyValue } else { $r.CheckValue }
            $cur = [string]$r.Currency
            & $add $res.Total $kind $amount $cur
            $p = $people[([string]$r.UserId).ToLowerInvariant()]
            if ($p) {
                $en = [string]$p.Entity; $gr = [string]$p.EntityGroup
                if (-not $res.ByEntity.ContainsKey($en)) { $res.ByEntity[$en] = & $new }
                & $add $res.ByEntity[$en] $kind $amount $cur
                if (-not $res.ByGroup.ContainsKey($gr)) { $res.ByGroup[$gr] = & $new }
                & $add $res.ByGroup[$gr] $kind $amount $cur
            }
        }
        $res.AsOf = (Get-AskFreshness $Ctx 'licences' $null).oldest
    }
    $Ctx.Cache['money'] = $res
    $res
}

function ConvertTo-AskMoneyBlock($Bucket) {
    # Two separate named figures, each with its label, unit and meaning: Certain and Check first are different populations. No total of the two is made anywhere.
    if (-not $Bucket) { return 'not priced' }
    $cert = @($Bucket.Certain.Keys | Sort-Object | ForEach-Object { [ordered]@{ currency = $_; perYear = [math]::Round($Bucket.Certain[$_].Amount, 2); seats = $Bucket.Certain[$_].Seats } })
    $chk = @($Bucket.Check.Keys | Sort-Object | ForEach-Object { [ordered]@{ currency = $_; perYear = [math]::Round($Bucket.Check[$_].Amount, 2); seats = $Bucket.Check[$_].Seats } })
    if ($cert.Count -eq 0 -and $chk.Count -eq 0 -and $Bucket.CertainNotPriced -eq 0 -and $Bucket.CheckNotPriced -eq 0) { return 'not priced' }
    [ordered]@{
        certain = [ordered]@{ label = 'Certain'; unit = 'money per year, one entry per currency; seats = priced seats'; meaning = 'Seats whose account is disabled and has no mailbox at all: the licence can be taken back with nothing to check.'; additive = $false
            byCurrency = $(if ($cert.Count -gt 0) { $cert } else { 'none priced' }); notPricedSeats = [int]$Bucket.CertainNotPriced }
        checkFirst = [ordered]@{ label = 'Check first'; unit = 'money per year, one entry per currency; seats = priced seats'; meaning = 'Seats where a mailbox with data exists or cannot be ruled out: a person looks before the licence is taken back. The money is possible, not certain.'; additive = $false
            byCurrency = $(if ($chk.Count -gt 0) { $chk } else { 'none priced' }); notPricedSeats = [int]$Bucket.CheckNotPriced }
    }
}
function New-AskAgg([string]$Who) {
    @{ Who = $Who; High = 0; Medium = 0; Low = 0; Other = 0; Total = 0; Ages = [System.Collections.Generic.List[long]]::new(); AgeKnown = 0; Stale = 0
       Rules = @{}; Packs = @{}; Conf = @{}; Weak = 0; Placed = 0; Shared = 0; Sole = 0
       Observed = 0; Accepted = 0; Unknown = 0; AsOf = $null; PersonKey = $null; Reason = $null }
}

function Add-AskFinding($Agg, $F, $Ctx, $Fresh, [bool]$Counted) {
    if (-not $Counted) {
        switch ($F.State) { 'Observed' { $Agg.Observed++ } 'Accepted' { $Agg.Accepted++ } default { $Agg.Unknown++ } }
        return
    }
    $Agg.Total++
    switch ($F.Priority) { 1 { $Agg.High++ } 2 { $Agg.Medium++ } 3 { $Agg.Low++ } default { $Agg.Other++ } }
    if ($null -ne $F.DaysOpen) { $Agg.Ages.Add([long]$F.DaysOpen); $Agg.AgeKnown++ }
    if ($F.Stale -eq $true) { $Agg.Stale++ }
    $rk = "$($F.Pack)|$($F.Rule)"
    $Agg.Rules[$rk] = 1 + [int]$Agg.Rules[$rk]
    $Agg.Packs[$F.Pack] = 1 + [int]$Agg.Packs[$F.Pack]
    if ($F.HasAttribution -and $F.Confidence) {
        $Agg.Conf[$F.Confidence] = 1 + [int]$Agg.Conf[$F.Confidence]; $Agg.Placed++
        if ($null -ne $F.ConfLevel -and @($Ctx.Settings.WeakConfidence) -contains $F.ConfLevel) { $Agg.Weak++ }
    }
    $pf = $Fresh[$F.Pack]
    if ($pf -and $pf.oldest -and ((-not $Agg.AsOf) -or $pf.oldest.lastCompleteUtc -lt $Agg.AsOf)) { $Agg.AsOf = $pf.oldest.lastCompleteUtc }
}

function ConvertTo-AskRow {
    # One aggregate as the row the manager sees, with the sentence composed from ITS figures only.
    param($Ctx, $Agg, $Rules, [bool]$HistoryOn, $Money, [string]$MoneyNote, [string]$AttributionKind)
    $ageKnown = $HistoryOn -and $Agg.AgeKnown -gt 0
    $oldest = if ($ageKnown) { [long]($Agg.Ages | Measure-Object -Maximum).Maximum } else { $null }
    $o30 = if ($ageKnown) { @($Agg.Ages | Where-Object { $_ -gt 30 }).Count } else { $null }
    $o90 = if ($ageKnown) { @($Agg.Ages | Where-Object { $_ -gt 90 }).Count } else { $null }
    $top = @($Agg.Rules.GetEnumerator() | Sort-Object @{ Expression = { $_.Value }; Descending = $true }, @{ Expression = { $_.Key } } | Select-Object -First 3 | ForEach-Object {
        $pr = $_.Key.Split('|', 2)
        $t = Get-AskRuleTitle $Rules $pr[0] $pr[1]
        [ordered]@{ pack = $pr[0]; rule = $pr[1]; title = $(if ($t) { $t } else { 'no title recorded' }); count = [int]$_.Value }
    })
    $weakShare = if ($Agg.Placed -gt 0) { $Agg.Weak / $Agg.Placed } else { 0 }
    $attr = [ordered]@{ kind = $AttributionKind; byConfidence = [ordered]@{}; weakFindings = $Agg.Weak; placedFindings = $Agg.Placed; weak = [bool]($Agg.Placed -gt 0 -and $weakShare -ge 0.5) }
    foreach ($k in @($Agg.Conf.Keys | Sort-Object)) { $attr.byConfidence[$k] = [int]$Agg.Conf[$k] }
    if ($AttributionKind -eq 'owner') { $attr = [ordered]@{ kind = 'owner'; soleOwnerOf = $Agg.Sole; sharedWithOthers = $Agg.Shared; weak = [bool]($Agg.Total -gt 0 -and ($Agg.Shared / $Agg.Total) -ge 0.5) } }
    $stateCounts = if ($HistoryOn) { [ordered]@{ observed = $Agg.Observed; accepted = $Agg.Accepted; unknown = $Agg.Unknown; note = 'Not counted against anyone.' } } else { 'not available: this engine records no finding history, so every finding on the open list is counted as open' }
    # the sentence: every figure comes from this row
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add("$($Agg.Total) open, $($Agg.High) high")
    if ($ageKnown) { $s = "the oldest has been open $oldest days"; if ($o90 -gt 0) { $s += "; $o90 older than 90 days" }; $parts.Add($s) } else { $parts.Add('age not known') }
    if ($top.Count -gt 0) { $parts.Add("most common: $($top[0].title) ($($top[0].count))") }
    if ($attr.weak) {
        if ($AttributionKind -eq 'owner') { $parts.Add("responsibility is shared: $($Agg.Shared) of $($Agg.Total) have other owners too") }
        else { $parts.Add("attribution is weak: $($Agg.Weak) of $($Agg.Placed) placed by majority or by name, not set explicitly") }
    }
    if ($Agg.Stale -gt 0) { $parts.Add("$($Agg.Stale) rest on stale data") }
    if ($HistoryOn -and ($Agg.Observed + $Agg.Accepted + $Agg.Unknown) -gt 0) { $parts.Add("$($Agg.Observed + $Agg.Accepted + $Agg.Unknown) more are observed, accepted or unknown and not counted") }
    if ($Money -is [System.Collections.IDictionary]) {
        $cs = @(@($Money.certain.byCurrency) | Where-Object { $_ -isnot [string] } | ForEach-Object { "$($_.perYear) $($_.currency)" }); $ck = @(@($Money.checkFirst.byCurrency) | Where-Object { $_ -isnot [string] } | ForEach-Object { "$($_.perYear) $($_.currency)" })
        $ms = @(); if ($cs.Count -gt 0) { $ms += "Certain $($cs -join ' and ') a year" }; if ($ck.Count -gt 0) { $ms += "Check first $($ck -join ' and ') a year" }
        if ($Money.certain.notPricedSeats -gt 0) { $ms += "$($Money.certain.notPricedSeats) Certain seats not priced" }; if ($Money.checkFirst.notPricedSeats -gt 0) { $ms += "$($Money.checkFirst.notPricedSeats) Check first seats not priced" }
        if ($ms.Count -gt 0) { $parts.Add("licence money (separate, not added): $($ms -join '; ')") }
    }
    $when = if ($Agg.AsOf) { ([string]$Agg.AsOf).Substring(0, [Math]::Min(10, ([string]$Agg.AsOf).Length)) } else { $null }
    if ($when) { $parts.Add("figures as of $when" + $(if ($Agg.Stale -gt 0) { ' (stale)' } else { '' })) } else { $parts.Add('data date not known') }
    $row = [ordered]@{
        who = $Agg.Who
        open = [ordered]@{ high = $Agg.High; medium = $Agg.Medium; low = $Agg.Low; other = $Agg.Other; total = $Agg.Total }
        age = [ordered]@{ oldestOpenDays = $(if ($ageKnown) { $oldest } else { 'age not known' }); olderThan30Days = $(if ($ageKnown) { $o30 } else { 'age not known' }); olderThan90Days = $(if ($ageKnown) { $o90 } else { 'age not known' }) }
        onStaleData = $Agg.Stale
        notCountedAgainstAnyone = $stateCounts
        licenceMoney = $(if ($MoneyNote) { $MoneyNote } else { $Money })
        topRules = $top
        attribution = $attr
        dataAsOfUtc = $(if ($Agg.AsOf) { $Agg.AsOf } else { 'not known' })
        packs = @($Agg.Packs.Keys | Sort-Object)
        sentence = (($parts -join '; ') + '.')
    }
    if ($Agg.PersonKey) { $row['personKey'] = $Agg.PersonKey }
    if ($Agg.Reason) { $row['why'] = $Agg.Reason }
    $row
}

function Get-AskPriorities {
    param($Ctx, $a)
    $by = if ($a['by']) { [string]$a['by'] } else { 'entity' }
    $topN = if ($a['top']) { [int]$a['top'] } else { 10 }
    $pack = [string]$a['pack']
    if ($by -eq 'owner') {
        if (-not $Ctx.Settings.AllowPeopleRanking) { return New-AskError 'Ranking named people is off. It is a decision for the organisation, not a default: the operator must set ask.allowPeopleRanking to true. Rank by entity, entityGroup, pack or rule instead.' }
        if (@($Ctx.Settings.DisableTools) -contains 'mgg_person') { return New-AskError 'Ranking people is disabled together with mgg_person (ask.disableTools).' }
    }
    if (-not $Ctx.Views.Contains('mgg_action') -and -not $Ctx.HasFindingState) { return New-AskError 'There is no open action list in this store (Mgg_Action): no pack is installed.' }
    $j = Get-AskJoinedFindings $Ctx $pack $true
    $rules = @(Get-AskRules $Ctx)
    $histOn = [bool]$j.UsedState
    $fresh = @{}; foreach ($p in @($j.Findings | ForEach-Object { $_.Pack } | Select-Object -Unique)) { $fresh[$p] = Get-AskFreshness $Ctx $p $null }
    $money = Get-AskLicenceMoney $Ctx
    $named = @{}; $nobody = @{}
    $nobodyTotal = 0; $namedTotal = 0
    $moneyNoteNone = 'not priced: no pack states money for this grouping'
    $getAgg = { param($map, $who) if (-not $map.ContainsKey($who)) { $map[$who] = New-AskAgg $who }; $map[$who] }
    foreach ($f in $j.Findings) {
        $counted = ($f.State -eq 'Open')
        if ($by -eq 'pack') { Add-AskFinding (& $getAgg $named $f.Pack) $f $Ctx $fresh $counted; if ($counted) { $namedTotal++ }; continue }
        if ($by -eq 'rule') { $t = Get-AskRuleTitle $rules $f.Pack $f.Rule; Add-AskFinding (& $getAgg $named ("$($f.Pack): $($f.Rule)" + $(if ($t) { " - $t" } else { '' }))) $f $Ctx $fresh $counted; if ($counted) { $namedTotal++ }; continue }
        if ($by -eq 'owner') {
            $act = @($f.Owners | Where-Object { [string]$_.PersonState -notin 'Disabled', 'Gone' })
            if ($f.Owners.Count -eq 0 -or $act.Count -eq 0) {
                $reason = if ($f.Owners.Count -eq 0) { $(if ($j.HasOwnership) { 'No owner recorded for the object' } else { 'No ownership list in this store' }) } else { 'Every owner is disabled or gone' }
                Add-AskFinding (& $getAgg $nobody $reason) $f $Ctx $fresh $counted; if ($counted) { $nobodyTotal++ }
                continue
            }
            foreach ($o in $act) {
                $who = [string]$o.PersonName; if (-not $who) { $who = [string]$o.PersonKey }
                $pk = [string]$o.PersonKey
                if ($Ctx.Settings.MaskPersons) { $who = Get-AskPseudonym $Ctx $who 'name'; $pk = Get-AskPseudonym $Ctx $pk 'id' }
                $g = & $getAgg $named $who; $g.PersonKey = $pk
                Add-AskFinding $g $f $Ctx $fresh $counted
                if ($counted) { if ([long]$o.OwnerCount -gt 1) { $g.Shared++ } else { $g.Sole++ } }
            }
            if ($counted) { $namedTotal++ }
            continue
        }
        # entity / entityGroup
        $label = $null; $reason = $null
        if (-not $f.HasAttribution) { $reason = 'No entity attribution for this pack' }
        elseif ($by -eq 'entity') {
            if ($f.ConfLevel -in 6, 7 -or (Test-AskNoEntityWords $f.Entity)) { $reason = $(if ($f.Entity) { [string]$f.Entity } elseif ($f.Confidence) { [string]$f.Confidence } else { 'No entity' }) } else { $label = [string]$f.Entity }
        } else {
            if ($f.ConfLevel -in 6, 7 -or (Test-AskNoEntityWords $f.Entity)) { $reason = $(if ($f.EntityGroup) { [string]$f.EntityGroup } elseif ($f.Entity) { [string]$f.Entity } else { [string]$f.Confidence }) }
            elseif ([string]::IsNullOrWhiteSpace($f.EntityGroup) -or $f.EntityGroup -eq '(no group)' -or (Test-AskNoEntityWords $f.EntityGroup)) { $reason = '(no group): the unit is named but belongs to no group' }
            else { $label = [string]$f.EntityGroup }
        }
        if ($label) { Add-AskFinding (& $getAgg $named $label) $f $Ctx $fresh $counted; if ($counted) { $namedTotal++ } }
        else { Add-AskFinding (& $getAgg $nobody $reason) $f $Ctx $fresh $counted; if ($counted) { $nobodyTotal++ } }
    }
    # rows
    $kind = switch ($by) { 'owner' { 'owner' } 'entity' { 'entity' } 'entityGroup' { 'entity' } default { 'none' } }
    $moneyFor = {
        param($who)
        if (-not $money.Available) { return 'not priced: the licences pack is not installed' }
        if ($by -eq 'entity') { if ($money.ByEntity.ContainsKey($who)) { return (ConvertTo-AskMoneyBlock $money.ByEntity[$who]) } else { return 'not priced' } }
        if ($by -eq 'entityGroup') { if ($money.ByGroup.ContainsKey($who)) { return (ConvertTo-AskMoneyBlock $money.ByGroup[$who]) } else { return 'not priced' } }
        if ($by -eq 'pack') { if ($who -eq 'licences') { return (ConvertTo-AskMoneyBlock $money.Total) } else { return 'not priced: this pack states no money' } }
        'not priced: money is not stated per ' + $by
    }
    $mk = {
        param($agg)
        $mv = & $moneyFor $agg.Who
        if ($mv -is [string]) { ConvertTo-AskRow $Ctx $agg $rules $histOn $null $mv $kind } else { ConvertTo-AskRow $Ctx $agg $rules $histOn $mv $null $kind }
    }
    $w = @($Ctx.Settings.PriorityWeights)
    $keyOf = { param($r, $name) switch ($name) { 'high' { [long]$r.open.high } 'medium' { [long]$r.open.medium } 'total' { [long]$r.open.total } 'age' { if ($r.age.oldestOpenDays -is [string]) { [long]-1 } else { [long]$r.age.oldestOpenDays } } } }
    $rowsAll = @($named.Values | Where-Object { $_.Total -gt 0 -or ($_.Observed + $_.Accepted + $_.Unknown) -gt 0 } | ForEach-Object { & $mk $_ })
    $sortSpec = @(foreach ($name in $w) { $n = $name; @{ Expression = { & $keyOf $_ $n }.GetNewClosure(); Descending = $true } }) + @(@{ Expression = { [string]$_.who }; Descending = $false })
    $ranked = @($rowsAll | Where-Object { $_.open.total -gt 0 } | Sort-Object -Property $sortSpec)
    $rank = 0; $shown = [System.Collections.Generic.List[object]]::new()
    foreach ($r in @($ranked | Select-Object -First $topN)) { $rank++; $r['rank'] = $rank; $shown.Add($r) }
    $nobodyRows = @($nobody.Values | Where-Object { $_.Total -gt 0 } | ForEach-Object { & $mk $_ } | Sort-Object { - [long]$_.open.total })
    $allOpen = $namedTotal + $nobodyTotal
    $rankText = "Ranked by: " + (($w | ForEach-Object { switch ($_) { 'high' { 'number of high-priority findings' } 'medium' { 'number of medium-priority findings' } 'age' { 'age of the oldest open finding (unknown age ranks below any known age)' } 'total' { 'total open findings' } } }) -join ', then ') + '; ties by name. Findings that are observed, accepted or unknown are not counted.'
    $res = [ordered]@{
        by = $by
        rankingRule = $rankText
        weights = $w
        asOf = [ordered]@{ note = 'Each row carries its own data date; onStaleData counts findings resting on a stale feed.' }
        ranked = $(if ($shown.Count -gt 0) { @($shown.ToArray()) } else { 'none: no named unit has an open finding' })
        namedRowsTotal = $ranked.Count
        namedRowsShown = $shown.Count
        nobodyIsYetResponsible = [ordered]@{
            title = $script:NobodyTitle
            note = 'Not ranked, and never counted against a unit or a person: this could not be attributed. The size of this section is itself a finding: someone has to decide who is responsible.'
            findings = $nobodyTotal
            shareOfAllOpen = $(if ($allOpen -gt 0) { [math]::Round(100.0 * $nobodyTotal / $allOpen, 1) } else { 0 })
            groups = $(if ($nobodyRows.Count -gt 0) { @($nobodyRows) } else { 'none: every open finding is attributed' })
        }
        provenance = [ordered]@{
            sources = @(@($(if ($j.UsedState) { 'Mgg_FindingState' } else { 'Mgg_Action' })) + @($j.AttrViews) + @($(if ($j.HasOwnership) { 'Mgg_Ownership' })) + @($(if ($money.Available) { 'Licence_Reclaim'; 'Licence_Person' })))
            rankingRuleUsed = $rankText
            findingHistory = $(if ($histOn) { 'present: ages and states come from Mgg_FindingState' } else { 'absent: the age of a finding is not known and is shown as "age not known", never as zero; observed, accepted and unknown findings cannot be told apart from open ones' })
            noticeLedger = $(if ($Ctx.Views.Contains('notify_findingage')) { 'Notify_FindingAge is present (not needed for these figures)' } else { 'Notify_FindingAge is absent' })
            combinedInServer = 'The server joined findings to entity, owners and licence money over rows it read by name; an engine view Mgg_Backlog would make each ranking one read.'
            partialRead = [bool]$j.Partial
            stalePacks = (ConvertTo-AskListOrState @($fresh.Keys | Where-Object { $fresh[$_].stale } | Sort-Object) 'none: no pack behind these figures is stale')
            caveats = ConvertTo-AskCompactCaveats $Ctx (@($Ctx.Curated.generalCaveats | ForEach-Object { [ordered]@{ text = [string]$_.text; source = [string]$_.source } }) + @([ordered]@{ text = 'Certain and Check first licence money are separate classes and are never summed.'; source = 'docs\field-guide\report-licences.md' }))
            demoStore = [bool]$Ctx.Demo
            untrusted_text = $true
        }
        untrusted_text = $true
        closing = $script:Closing
    }
    $r = New-AskResult $res $script:Closing
    $r.RowsReturned = $shown.Count + $nobodyRows.Count
    $r
}
