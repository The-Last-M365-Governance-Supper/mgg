# Mgg.AskFigures.ps1 - dot-sourced into Mgg.Ask.psm1 (shares its private functions).
# Two jobs that exist so that a small model is not tempted:
#  1. Figures that must not be added together are returned as SEPARATE NAMED OBJECTS (label, unit, meaning, values), never as sibling numeric columns of one row.
#     A total is returned only where the figures are additive, and then it is computed here, by the server.
#  2. "Not stated", "not known", "not collected" and "none" are legal values: where something is absent the answer says so in words, in its own field.
#     A null, a 0 or an empty list is never used for "absent" in a field this server makes.

$script:NotStated = 'not stated'
$script:NotKnown = 'not known'

function Get-AskFigureConfig {
    # The figure groups of a view: from src\ask\curated.json (figureViews) or, for the one-row counter views (*_Counter), one group per count.
    param($Ctx, $Entry)
    $n = [string]$Entry.name
    $fv = $Ctx.Curated.figureViews
    foreach ($k in @($fv.Keys)) { if ($k -ieq $n) { return $fv[$k] } }
    if ($n -match '_Counter$') { return @{ counters = $true } }
    $null
}

function Test-AskNumber($v) { $v -is [long] -or $v -is [int] -or $v -is [double] -or $v -is [decimal] }

function Convert-AskFigureRow {
    # -Row: an ordered dictionary of the columns asked for. Returns the row without the figure columns and with a `figures` object of named groups; $null for "no figures here".
    param($Ctx, $Entry, [System.Collections.IDictionary]$Row, [string[]]$Cols, $Config, [System.Collections.IDictionary]$GroupInfo)
    $out = [ordered]@{}; foreach ($k in $Row.Keys) { $out[$k] = $Row[$k] }
    $figs = [ordered]@{}
    $take = { param($c) $out.Remove($c) }
    if ($Config.groups) {
        foreach ($gn in @($Config.groups.Keys)) {
            $g = $Config.groups[$gn]; $obj = $null
            foreach ($fn in @($g.fields.Keys)) {
                $col = [string]$g.fields[$fn]
                if (-not $Row.Contains($col)) { continue }
                if ($null -eq $obj) { $obj = [ordered]@{ label = [string]$g.label; unit = $null; meaning = [string]$g.meaning; additive = $false } }
                $v = $Row[$col]
                if ($v -is [string] -and $v -ceq $script:NotStated) { $v = $(if ($fn -eq 'perYear') { 'not priced' } else { $script:NotStated }) }
                $obj[$fn] = $v
                & $take $col
            }
            if ($obj) {
                $units = @(); foreach ($fn in @($g.fields.Keys)) { if ($obj.Contains($fn) -and $g.units[$fn]) { $units += "$fn = $($g.units[$fn])" } }
                $obj['unit'] = $units -join '; '
                if ($g.currency -and $Row.Contains([string]$g.currency)) { $obj['currency'] = $Row[[string]$g.currency] }
                $figs[$gn] = $obj
                if ($GroupInfo -ne $null -and -not $GroupInfo.Contains($gn)) { $GroupInfo[$gn] = [ordered]@{ name = $gn; label = $obj.label; unit = $obj.unit; meaning = $obj.meaning; additive = $false } }
            }
        }
    }
    if ($Config.counters) {
        $notes = @{}; foreach ($c in $Entry.columns) { if ($c.note) { $notes[[string]$c.name] = [string]$c.note } }
        foreach ($col in @($Row.Keys)) {
            $v = $Row[$col]
            if (-not (Test-AskNumber $v) -and -not ($v -is [string] -and $v -ceq $script:NotStated)) { continue }
            if ($figs.Contains($col) -or -not $out.Contains($col)) { continue }
            $meaning = if ($notes.ContainsKey($col)) { $notes[$col] } elseif ($Ctx.Curated.figureNotes[$col]) { [string]$Ctx.Curated.figureNotes[$col] } else { 'no description recorded' }
            $figs[$col] = [ordered]@{ label = $col; unit = 'count of rows or items (a different population from the other counts here)'; meaning = $meaning; additive = $false; value = $v }
            if ($GroupInfo -ne $null -and -not $GroupInfo.Contains($col)) { $GroupInfo[$col] = [ordered]@{ name = $col; label = $col; unit = 'count'; meaning = $meaning; additive = $false } }
            & $take $col
        }
    }
    if ($figs.Count -gt 0) { $out['figures'] = $figs }
    $out
}

function ConvertTo-AskListOrState {
    # An empty list is never returned for "none": it reads as an answer. -Known $false: the information does not exist.
    param($List, [string]$None, [bool]$Known = $true)
    if (-not $Known) { return $script:NotKnown }
    $l = @($List | Where-Object { $null -ne $_ -and "$_" -ne '' })
    if ($l.Count -eq 0) { return $None }
    ,$l
}

function ConvertTo-AskFreshnessView {
    # The freshness record as the answer shows it: every absent thing as words.
    param($Fresh)
    $known = ($null -ne $Fresh.stale)
    [ordered]@{
        source = $Fresh.source
        dataAsOf = $(if ($Fresh.oldest) { $Fresh.oldest } else { [ordered]@{ state = $script:NotKnown; reason = 'no feed has a completed load that this server can see for this pack' } })
        stale = $(if ($known) { $Fresh.stale } else { $script:NotKnown })
        staleFeeds = ConvertTo-AskListOrState $Fresh.staleFeeds 'none: no feed behind this pack is late, failing, never run or switched off' $known
        notCollected = ConvertTo-AskListOrState $Fresh.notCollected 'none: every feed behind this pack has completed at least once' $known
        previewFeeds = ConvertTo-AskListOrState $Fresh.preview 'none: no feed behind this pack is preview' $known
        feeds = $(if (@($Fresh.feeds).Count -gt 0) { @(@($Fresh.feeds) | ForEach-Object { ConvertTo-AskFeedView $_ }) } else { $script:NotKnown })
    }
}

function Get-AskAdditiveTotals {
    # A total only where the view's figures are additive (src\ask\curated.json, additiveViews), computed here over the rows returned, and only when no row was cut.
    param($Ctx, $Entry, $Rows, [string]$CutBy)
    $n = [string]$Entry.name; $cfg = $null
    foreach ($k in @($Ctx.Curated.additiveViews.Keys)) { if ($k -ieq $n) { $cfg = $Ctx.Curated.additiveViews[$k] } }
    if (-not $cfg) { return 'none: this view carries no figure that is additive across its rows' }
    if ($CutBy) { return 'not computed: the answer shows only part of the rows' }
    $t = [ordered]@{}
    foreach ($c in @($cfg.columns)) { $s = [double]0; foreach ($r in $Rows) { if (Test-AskNumber $r[$c]) { $s += [double]$r[$c] } }; $t[$c] = $s }
    [ordered]@{ computedBy = 'server'; over = "the $(@($Rows).Count) rows returned"; meaning = [string]$cfg.meaning; totals = $t }
}

# ------------------------------------------------------------------------------------------------ the words: the organisation's glossary and MGG's own narrow meanings

function Get-AskOrgGlossary {
    # The organisation's own words (the setup table Setup_Glossary, loaded from Glossary.csv). Read here, by name; it is not an offered view.
    param($Ctx)
    if ($Ctx.Cache.ContainsKey('orgglossary')) { return $Ctx.Cache['orgglossary'] }
    $res = [ordered]@{ State = 'not installed: this store has no Setup_Glossary table'; Rows = @() }
    if ($Ctx.Exist.ContainsKey('setup_glossary')) {
        $rows = @(Get-MggViewRows -Store $Ctx.Store -View 'Setup_Glossary')
        $res.Rows = @($rows)
        $res.State = $(if ($rows.Count -eq 0) { 'empty: the organisation has not recorded any term' } else { 'loaded' })
    }
    $Ctx.Cache['orgglossary'] = $res
    $res
}

function Get-AskGlossarySummary($Ctx) {
    $g = Get-AskOrgGlossary $Ctx
    $terms = @($g.Rows | ForEach-Object { [string]$_.Term } | Where-Object { $_ } | Sort-Object | Select-Object -First 40)
    [ordered]@{ state = $g.State; terms = $(if ($terms.Count -gt 0) { $terms } else { 'none recorded' }); use = 'mgg_explain gives the organisation''s own meaning of a term. A term that is in neither this glossary nor the MGG documents is not defined here: say you do not know it.' }
}

function Get-AskNarrowWords {
    # "Words that mean something narrower here than in plain language", from the catalogue (made from the documents by tools\New-MggAskCatalogue.ps1).
    param($Ctx)
    if (@($Ctx.Glossary).Count -eq 0) { return 'not known: this catalogue holds no glossary' }
    @($Ctx.Glossary | ForEach-Object {
        $m = @($_.means)[0]; $q = [string]$m.quote
        if ($q.Length -gt 260) { $q = $q.Substring(0, 257) + '...' }
        [ordered]@{ term = [string]$_.term; plainLanguage = [string]$_.plain; hereItMeans = $q; source = [string]$m.source }
    })
}

function Find-AskNarrowTerm($Ctx, [string]$Term) {
    $t = $Term.Trim().ToLowerInvariant()
    @($Ctx.Glossary | Where-Object { $_.term.ToLowerInvariant() -eq $t -or @($_.aliases | Where-Object { ([string]$_).ToLowerInvariant() -eq $t }).Count -gt 0 })
}

function Find-AskOrgTerm($Ctx, [string]$Term) {
    $t = $Term.Trim().ToLowerInvariant()
    $g = Get-AskOrgGlossary $Ctx
    foreach ($r in $g.Rows) {
        if (([string]$r.Term).Trim().ToLowerInvariant() -eq $t) {
            $by = $r.DecidedBy; if ($Ctx.Settings.MaskPersons -and $by) { $by = Get-AskPseudonym $Ctx ([string]$by) 'name' }
            [ordered]@{ kind = 'organisation glossary'; term = [string]$r.Term; means = [string]$r.Means; example = $(if ($r.Example) { [string]$r.Example } else { $script:NotStated }); scope = $(if ($r.Scope) { [string]$r.Scope } else { 'not stated' }); decidedBy = $(if ($by) { [string]$by } else { $script:NotStated }); decidedOn = $(if ($r.DecidedOn) { [string]$r.DecidedOn } else { $script:NotStated }); source = 'Setup_Glossary (the organisation''s own words)'; untrusted_text = $true }
        }
    }
}

function Get-AskViewFigureGroups($Ctx, $Entry, [string[]]$Visible) {
    $cfg = Get-AskFigureConfig $Ctx $Entry
    if (-not $cfg) { return 'none: this view carries no figure that is kept in separate groups' }
    $out = [System.Collections.Generic.List[object]]::new()
    if ($cfg.groups) { foreach ($gn in @($cfg.groups.Keys)) { $g = $cfg.groups[$gn]; $cols = @($g.fields.Values | Where-Object { $Visible -contains [string]$_ }); if ($cols.Count -gt 0) { $out.Add([ordered]@{ name = $gn; label = [string]$g.label; meaning = [string]$g.meaning; additive = $false; fromColumns = $cols }) } } }
    if ($cfg.counters) { $out.Add([ordered]@{ name = 'one group per count'; meaning = 'Every numeric column of this one-row view is a count of a different population; each comes back as its own named figure with its own meaning.'; additive = $false }) }
    if ($out.Count -eq 0) { return 'none: the columns of this view that would be figures are not asked for' }
    @($out.ToArray())
}
function ConvertTo-AskFeedView($F) {
    [ordered]@{
        feed = $F.feed; state = $F.state
        lastCompleteUtc = $(if ($F.lastCompleteUtc) { $F.lastCompleteUtc } else { 'never completed' })
        ageMinutes = $(if ($null -ne $F.ageMinutes) { $F.ageMinutes } else { 'not known' })
        preview = $(if ($null -ne $F.preview) { $F.preview } else { 'not known' })
    }
}