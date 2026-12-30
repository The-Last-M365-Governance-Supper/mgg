# Mgg.Notify - the notification engine (docs\notifications.md): rows of any report view become e-mails for the people who have to act.
# Everything report-specific lives in a definition file (notify\<name>.json); this module knows no view, no column and no pack.
# Rows are read through the store seam only (Get-MggViewRows, the optional contract function); nothing here writes SQL.
# Delivery is a seam: a sender is a scriptblock (To, Cc, Subject, HtmlBody, Attachments, Info). The only sender that ships is the outbox (files on disk);
# a sender that delivers is a write to the tenant: it must live outside src\ (tests\Test-SecurityClaims.ps1) and is passed in with -Sender (docs\notifications.md).
# The caller (src\Send-MggNotification.ps1, or a test) has loaded Mgg.Store.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:Inv = [Globalization.CultureInfo]::InvariantCulture
$script:Formats = @('number', 'decimal', 'percent', 'date', 'none')
$script:Ops = @('sum', 'count', 'max', 'min', 'first')
$script:TierNames = @('all', 'scope', 'owner')
$script:TopKeys = @('enabled', 'description', 'resultSets', 'sections', 'tiers', 'bodyTemplate', 'theme', 'attachIfOver', 'tokens', 'sendIfEmpty', 'strictTokens', 'allowMailto', 'allowedLinkHosts', 'scalars', 'asOfField', 'ledger', 'showMoney')
$script:SetKeys = @('view', 'where', 'orderBy', 'maxRows')
$script:SectionKeys = @('id', 'resultSet', 'heading', 'countLabel', 'emptyText', 'maxRows', 'columns', 'aggregates', 'attachIfOver', 'attachmentColumns', 'where', 'rowClass', 'hideIfEmpty')
$script:ColumnKeys = @('field', 'label', 'format', 'maxLength', 'link', 'cssClass', 'cssClassMap', 'money')
$script:AggKeys = @('name', 'op', 'field', 'format')
$script:TierKeys = @('enabled', 'subject', 'sections', 'to', 'scopeColumn', 'groupBy', 'toFields', 'nameField', 'ccScopeColumn', 'listUnresolved', 'toScope')
$script:Reserved = @('THEME_CSS', 'THEME_OPEN', 'THEME_CLOSE', 'BANNER', 'SUBJECT', 'NAME', 'DATE', 'TIER', 'SCOPE', 'OWNER', 'OWNER_NAME', 'AS_OF', 'TOTAL_ROWS', 'BODY_SECTIONS', 'UNRESOLVED', 'UNRESOLVED_COUNT')
$script:IdPattern = '^[A-Za-z][A-Za-z0-9]{0,30}\z'
$script:ClassPattern = '^[A-Za-z0-9_-]{1,40}\z'
$script:AddrPattern = '^[A-Za-z0-9](?:[A-Za-z0-9._+-]{0,62}[A-Za-z0-9])?@(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,24}\z'
$script:MaxAttachmentBytes = 3000000

# ---------------------------------------------------------------- small helpers

function ConvertTo-MggHtml([AllowNull()]$Value) {
    if ($null -eq $Value) { return '' }
    ([string]$Value).Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;').Replace("'", '&#39;')
}

function Test-MggAddress([AllowNull()][string]$Address) {
    if ([string]::IsNullOrEmpty($Address) -or $Address.Length -gt 254) { return $false }
    if ($Address.Contains('..')) { return $false }
    $Address -cmatch $script:AddrPattern
}

function Get-MggValidAddress {
    # Valid addresses of a list (items may hold several separated by ; or ,), trimmed, de-duplicated without regard to case. Invalid ones are returned in .Invalid.
    param([AllowNull()]$List)
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $ok = [System.Collections.Generic.List[string]]::new(); $bad = [System.Collections.Generic.List[string]]::new()
    foreach ($item in @($List)) {
        if ($null -eq $item) { continue }
        foreach ($a in ([string]$item -split '[;,]')) {
            $a = $a.Trim(); if ($a -eq '') { continue }
            if (Test-MggAddress $a) { if ($seen.Add($a)) { $ok.Add($a) } } else { $bad.Add($a) }
        }
    }
    [pscustomobject]@{ Valid = $ok.ToArray(); Invalid = $bad.ToArray() }
}

function Hide-MggAddress([AllowNull()][string]$Text) {
    # Every e-mail address in a text becomes a***@domain (a log line never holds a full address).
    if (-not $Text) { return $Text }
    [regex]::Replace($Text, '([A-Za-z0-9._%+\-])[A-Za-z0-9._%+\-]*@([A-Za-z0-9.\-]+)', '$1***@$2')
}

function ConvertTo-MggSlug([AllowNull()][string]$Text) {
    $s = ([string]$Text).ToLowerInvariant() -replace '[^a-z0-9]+', '-'
    $s = $s.Trim('-'); if ($s.Length -gt 60) { $s = $s.Substring(0, 60).Trim('-') }
    if ($s -eq '') { 'x' } else { $s }
}

function ConvertTo-MggList($x) { if ($null -eq $x) { , @() } else { , @($x) } }

function Get-MggText([AllowNull()]$Value) {
    if ($null -eq $Value) { return '' }
    if ($Value -is [datetime]) { return $Value.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $script:Inv) }
    [string]::Format($script:Inv, '{0}', $Value)
}

function Get-MggField($Row, [string]$Name) {
    if ($null -eq $Row) { return $null }
    if ($Row -is [System.Collections.IDictionary]) { foreach ($k in $Row.Keys) { if ("$k" -ieq $Name) { return $Row[$k] } }; return $null }
    foreach ($p in $Row.PSObject.Properties) { if ($p.Name -ieq $Name) { return $p.Value } }
    $null
}

function Test-MggField($Row, [string]$Name) {
    if ($null -eq $Row) { return $false }
    if ($Row -is [System.Collections.IDictionary]) { foreach ($k in $Row.Keys) { if ("$k" -ieq $Name) { return $true } }; return $false }
    foreach ($p in $Row.PSObject.Properties) { if ($p.Name -ieq $Name) { return $true } }
    $false
}

function Format-MggValue([AllowNull()]$Value, [string]$Format, [int]$MaxLength = 0) {
    # Plain text (not yet encoded). A value that does not fit its format is shown as it is.
    if ($null -eq $Value) { return '' }
    $t = Get-MggText $Value
    $d = 0.0
    switch ($Format) {
        'number'  { if ($t -ne '' -and [double]::TryParse($t, 'Float', $script:Inv, [ref]$d)) { $t = [math]::Round($d, 0, 'AwayFromZero').ToString('#,##0', $script:Inv) } }
        'decimal' { if ($t -ne '' -and [double]::TryParse($t, 'Float', $script:Inv, [ref]$d)) { $t = $d.ToString('#,##0.00', $script:Inv) } }
        'percent' { if ($t -ne '' -and [double]::TryParse($t, 'Float', $script:Inv, [ref]$d)) { $t = ($d * 100).ToString('0.0', $script:Inv) + '%' } }
        'date'    { $dt = [datetimeoffset]::MinValue
                    if ($t -ne '' -and [datetimeoffset]::TryParse($t, $script:Inv, 'AssumeUniversal', [ref]$dt)) { $t = $dt.UtcDateTime.ToString('yyyy-MM-dd', $script:Inv) } }
    }
    if ($MaxLength -gt 0 -and $t.Length -gt $MaxLength) { $t = $t.Substring(0, [math]::Max(1, $MaxLength - 3)) + '...' }
    $t
}

# ---------------------------------------------------------------- tokens

function Expand-MggTemplate {
    # {{TOKEN}} -> value, literal and in one pass: the replacement text is never searched again and never read as a pattern.
    # Strict (default): a token that is not in the map is an error that lists every such name. Not strict: it stays as written.
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Template, [Parameter(Mandatory)][System.Collections.IDictionary]$Map, [bool]$Strict = $true)
    $unknown = [System.Collections.Generic.List[string]]::new()
    $out = [regex]::Replace($Template, '\{\{([A-Z][A-Z0-9_]*)\}\}', [System.Text.RegularExpressions.MatchEvaluator] {
        param($m)
        $n = $m.Groups[1].Value
        if ($Map.Contains($n)) { return [string]$Map[$n] }
        if (-not $unknown.Contains($n)) { $unknown.Add($n) }
        $m.Value
    })
    if ($Strict -and $unknown.Count -gt 0) { throw "unknown token(s) in template: $($unknown -join ', ')" }
    $out
}

function Get-MggTemplateToken([string]$Template) {
    @([regex]::Matches($Template, '\{\{([A-Z][A-Z0-9_]*)\}\}') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
}

function Get-MggBlockToken([string]$Template) {
    @([regex]::Matches($Template, '\{\{#(?:if|unless) ([A-Z][A-Z0-9_]*)\}\}') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
}

function Test-MggTemplateBlock {
    # Faults of the {{#if TOKEN}}...{{/if}} and {{#unless TOKEN}}...{{/unless}} blocks of a template: malformed tags, nesting, unclosed or stray ends.
    param([AllowEmptyString()][string]$Template)
    $f = [System.Collections.Generic.List[string]]::new(); $open = $null
    foreach ($m in [regex]::Matches($Template, '\{\{[#/][^{}]*\}\}')) {
        $tag = $m.Value
        if ($tag -cmatch '^\{\{#(if|unless) [A-Z][A-Z0-9_]*\}\}\z') {
            if ($open) { $f.Add("a block is nested inside another: $tag") } else { $open = $Matches[1] }
        } elseif ($tag -cmatch '^\{\{/(if|unless)\}\}\z') {
            if (-not $open) { $f.Add("$tag has no opening tag") }
            elseif ($open -ne $Matches[1]) { $f.Add("$tag closes a {{#$open}} block"); $open = $null }
            else { $open = $null }
        } else { $f.Add("malformed block tag: $tag") }
    }
    if ($open) { $f.Add("a {{#$open}} block is never closed") }
    $f.ToArray()
}

function Resolve-MggBlock {
    # Resolves the blocks on the TEMPLATE text, before any value is put in (so a value can never open or close a block).
    # True = the token is in the map and its value is neither empty nor "0".
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Template, [Parameter(Mandatory)][System.Collections.IDictionary]$Map)
    [regex]::Replace($Template, '\{\{#(if|unless) ([A-Z][A-Z0-9_]*)\}\}(.*?)\{\{/\1\}\}', [System.Text.RegularExpressions.MatchEvaluator] {
        param($m)
        $v = if ($Map.Contains($m.Groups[2].Value)) { [string]$Map[$m.Groups[2].Value] } else { '' }
        $truth = ($v -ne '' -and $v -ne '0')
        if (($m.Groups[1].Value -eq 'if') -eq $truth) { $m.Groups[3].Value } else { '' }
    }, 'Singleline')
}

# ---------------------------------------------------------------- the definition

function Read-MggJsonFile([string]$Path) {
    [IO.File]::ReadAllText($Path) | ConvertFrom-Json -AsHashtable -Depth 30
}

function Test-MggNotifyDefinition {
    # Every fault of a parsed definition, one message each; an empty list = valid. Checks the files it names (template) but runs no query.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Definition, [Parameter(Mandatory)][string]$NotifyDir)
    $f = [System.Collections.Generic.List[string]]::new()
    $d = $Definition
    if ($d -isnot [System.Collections.IDictionary]) { return @('the definition must be a JSON object') }
    $dict = { param($x) $x -is [System.Collections.IDictionary] }
    $isInt = { param($x, $min) ($x -is [int] -or $x -is [long]) -and $x -ge $min }
    foreach ($k in $d.Keys) { if ($script:TopKeys -cnotcontains [string]$k) { $f.Add("unknown key '$k' (known: $($script:TopKeys -join ', '))") } }
    foreach ($b in 'enabled', 'sendIfEmpty', 'strictTokens', 'allowMailto') { if ($d.Contains($b) -and $d[$b] -isnot [bool]) { $f.Add("'$b' must be true or false") } }
    if ($d.Contains('attachIfOver') -and -not (& $isInt $d['attachIfOver'] 0)) { $f.Add("'attachIfOver' must be a whole number, 0 or more") }
    if ($d.Contains('allowedLinkHosts')) { foreach ($h in (ConvertTo-MggList $d['allowedLinkHosts'])) { if ([string]$h -cnotmatch '^(?:\*\.)?[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?\z') { $f.Add("allowedLinkHosts: '$h' is not a host name or *.suffix") } } }
    if ($d.Contains('theme') -and ([string]$d['theme'] -cnotmatch '^[A-Za-z0-9_-]{1,40}\z')) { $f.Add("'theme' must be a theme name (letters, digits, _ -)") }

    $staticNames = @()
    if ($d.Contains('tokens')) {
        if (-not (& $dict $d['tokens'])) { $f.Add("'tokens' must be an object") }
        else {
            foreach ($k in $d['tokens'].Keys) {
                if ([string]$k -cnotmatch '^[A-Z][A-Z0-9_]*\z') { $f.Add("tokens: '$k' is not a token name (capitals, digits, _)") }
                elseif ($script:Reserved -contains [string]$k) { $f.Add("tokens: '$k' is a built-in token") }
                else { $staticNames += [string]$k }
                $v = $d['tokens'][$k]; if ($v -is [System.Collections.IDictionary] -or ($v -is [System.Collections.IEnumerable] -and $v -isnot [string])) { $f.Add("tokens: '$k' must be text or a number") }
            }
        }
    }

    # result sets
    $sets = @{}
    if (-not $d.Contains('resultSets') -or -not (& $dict $d['resultSets']) -or $d['resultSets'].Count -eq 0) { $f.Add("'resultSets' must be an object with at least one result set") }
    else {
        foreach ($sn in $d['resultSets'].Keys) {
            $s = $d['resultSets'][$sn]; $sets[[string]$sn] = $true
            if ([string]$sn -cnotmatch $script:IdPattern) { $f.Add("resultSets: '$sn' is not a name (letters and digits, starts with a letter)"); continue }
            if (-not (& $dict $s)) { $f.Add("resultSets.$sn must be an object"); continue }
            foreach ($k in $s.Keys) { if ($script:SetKeys -cnotcontains [string]$k) { $f.Add("resultSets.$sn has an unknown key '$k'") } }
            if (-not $s.Contains('view') -or [string]$s['view'] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]{0,127}\z') { $f.Add("resultSets.$sn.view must be a view name") }
            if ($s.Contains('where')) {
                if (-not (& $dict $s['where'])) { $f.Add("resultSets.$sn.where must be an object of column: value") }
                else { foreach ($wk in $s['where'].Keys) { $wv = $s['where'][$wk]; if ($wv -is [System.Collections.IDictionary] -or ($wv -is [System.Collections.IEnumerable] -and $wv -isnot [string])) { $f.Add("resultSets.$sn.where.$wk must be one value") } } }
            }
            if ($s.Contains('orderBy')) { foreach ($o in @($s['orderBy'])) { if ([string]$o -cnotmatch '^\s*[A-Za-z_][A-Za-z0-9_]*(\s+(?i:asc|desc))?\s*\z') { $f.Add("resultSets.$sn.orderBy: '$o' is not 'Column' or 'Column DESC'") } } }
            if ($s.Contains('maxRows') -and -not (& $isInt $s['maxRows'] 1)) { $f.Add("resultSets.$sn.maxRows must be a whole number, 1 or more") }
        }
    }

    # ledger and showMoney
    if ($d.Contains('ledger')) {
        $lg = $d['ledger']
        if (-not (& $dict $lg)) { $f.Add("'ledger' must be an object") }
        else {
            foreach ($k in $lg.Keys) { if (@('resultSet', 'pack', 'rule', 'key', 'remindEveryDays', 'escalateAfterDays', 'whenStale', 'digestOver', 'exceptionWarnDays') -cnotcontains [string]$k) { $f.Add("ledger has an unknown key '$k'") } }
            if (-not $sets.ContainsKey([string]$lg['resultSet'])) { $f.Add("ledger.resultSet points to the missing result set '$($lg['resultSet'])'") }
            if ($lg.Contains('whenStale') -and @('hold', 'say') -cnotcontains [string]$lg['whenStale']) { $f.Add('ledger.whenStale must be hold or say') }
            foreach ($k in 'digestOver', 'exceptionWarnDays') { if ($lg.Contains($k) -and -not (& $isInt $lg[$k] 1)) { $f.Add("ledger.$k must be a whole number, 1 or more") } }
            foreach ($k in 'pack', 'rule', 'key') { if ($lg.Contains($k) -and [string]$lg[$k] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("ledger.$k must be a column name") } }
            if ($lg.Contains('remindEveryDays') -and -not (& $isInt $lg['remindEveryDays'] 0)) { $f.Add('ledger.remindEveryDays must be a whole number, 0 or more') }
            if ($lg.Contains('escalateAfterDays') -and -not (& $isInt $lg['escalateAfterDays'] 1)) { $f.Add('ledger.escalateAfterDays must be a whole number, 1 or more') }
        }
    }
    if ($d.Contains('showMoney')) {
        if (-not (& $dict $d['showMoney'])) { $f.Add("'showMoney' must be an object { all, scope, owner: true or false }") }
        else { foreach ($k in $d['showMoney'].Keys) { if (@('all', 'scope', 'owner') -cnotcontains [string]$k -or $d['showMoney'][$k] -isnot [bool]) { $f.Add("showMoney.$k must be all, scope or owner, with true or false") } } }
    }

    # sections
    $secIds = [System.Collections.Generic.List[string]]::new(); $tokenNames = [System.Collections.Generic.List[string]]::new()
    if (-not $d.Contains('sections') -or $d['sections'] -isnot [System.Collections.IEnumerable] -or $d['sections'] -is [string] -or @($d['sections']).Count -eq 0) { $f.Add("'sections' must be a list with at least one section") }
    else {
        $i = 0
        foreach ($s in @($d['sections'])) {
            $i++; $where = "sections[$i]"
            if (-not (& $dict $s)) { $f.Add("$where must be an object"); continue }
            foreach ($k in $s.Keys) { if ($script:SectionKeys -cnotcontains [string]$k) { $f.Add("$where has an unknown key '$k'") } }
            $id = [string]$s['id']
            if ($id -cnotmatch $script:IdPattern) { $f.Add("$where.id must be letters and digits, starting with a letter") }
            elseif ($secIds -contains $id) { $f.Add("$where.id '$id' is used twice") }
            else { $secIds.Add($id); $where = "section '$id'"; $u = $id.ToUpperInvariant(); $tokenNames.Add("SEC_$u"); $tokenNames.Add("SEC_${u}_COUNT") }
            if (-not $s.Contains('resultSet') -or -not ($sets.ContainsKey([string]$s['resultSet']) -or ($d['ledger'] -and @('escalated', 'closed', 'held', 'observed', 'unknown', 'exceptions', 'byrule') -ccontains [string]$s['resultSet']))) { $f.Add("$where points to the missing result set '$($s['resultSet'])'") }
            if ($s.Contains('maxRows') -and -not (& $isInt $s['maxRows'] 1)) { $f.Add("$where.maxRows must be a whole number, 1 or more") }
            if ($s.Contains('attachIfOver') -and -not (& $isInt $s['attachIfOver'] 0)) { $f.Add("$where.attachIfOver must be a whole number, 0 or more") }
            if ($s.Contains('where')) {
                if (-not (& $dict $s['where'])) { $f.Add("$where.where must be an object of column: value or column: [values]") }
                else { foreach ($wk in $s['where'].Keys) {
                    if ([string]$wk -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("$where.where: '$wk' is not a column name") }
                    foreach ($wv in @($s['where'][$wk])) { if ($wv -is [System.Collections.IDictionary] -or ($wv -is [System.Collections.IEnumerable] -and $wv -isnot [string])) { $f.Add("$where.where.$wk must be a value or a flat list of values") } }
                } }
            }
            if ($s.Contains('rowClass')) {
                $rc = $s['rowClass']
                if (-not (& $dict $rc)) { $f.Add("$where.rowClass must be an object { field, map }") }
                else {
                    foreach ($k in $rc.Keys) { if (@('field', 'map') -cnotcontains [string]$k) { $f.Add("$where.rowClass has an unknown key '$k'") } }
                    if ([string]$rc['field'] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("$where.rowClass.field must be a column name") }
                    if (-not (& $dict $rc['map'])) { $f.Add("$where.rowClass.map must be an object: value -> class") }
                    else { foreach ($mk in $rc['map'].Keys) { if ([string]$rc['map'][$mk] -cnotmatch $script:ClassPattern) { $f.Add("$where.rowClass.map: the class for '$mk' must match $($script:ClassPattern -replace '\\z','$')") } } }
                }
            }
            if ($s.Contains('attachmentColumns')) { foreach ($c in @($s['attachmentColumns'])) { if ([string]$c -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("$where.attachmentColumns: '$c' is not a column name") } } }
            if ($s.Contains('countLabel')) { foreach ($t in (Get-MggTemplateToken ([string]$s['countLabel']))) { if ($t -ne 'COUNT') { $f.Add("$where.countLabel may use {{COUNT}} only (found {{$t}})") } } }
            if ($s.Contains('columns')) {
                $j = 0
                foreach ($c in @($s['columns'])) {
                    $j++; $cw = "$where.columns[$j]"
                    if (-not (& $dict $c)) { $f.Add("$cw must be an object"); continue }
                    foreach ($k in $c.Keys) { if ($script:ColumnKeys -cnotcontains [string]$k) { $f.Add("$cw has an unknown key '$k'") } }
                    if ([string]$c['field'] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("$cw.field must be a column name") }
                    if ($c.Contains('money') -and $c['money'] -isnot [bool]) { $f.Add("$cw.money must be true or false") }
                    if ($c.Contains('format') -and $script:Formats -cnotcontains [string]$c['format']) { $f.Add("$cw.format '$($c['format'])' is unknown (known: $($script:Formats -join ', '))") }
                    if ($c.Contains('maxLength') -and -not (& $isInt $c['maxLength'] 4)) { $f.Add("$cw.maxLength must be a whole number, 4 or more") }
                    if ($c.Contains('cssClass') -and [string]$c['cssClass'] -cnotmatch $script:ClassPattern) { $f.Add("$cw.cssClass must match $($script:ClassPattern -replace '\\z','$')") }
                    if ($c.Contains('cssClassMap')) {
                        if (-not (& $dict $c['cssClassMap'])) { $f.Add("$cw.cssClassMap must be an object: value -> class") }
                        else { foreach ($mk in $c['cssClassMap'].Keys) { if ([string]$c['cssClassMap'][$mk] -cnotmatch $script:ClassPattern) { $f.Add("$cw.cssClassMap: the class for '$mk' must match $($script:ClassPattern -replace '\\z','$')") } } }
                    }
                    if ($c.Contains('link')) {
                        $l = [string]$c['link']
                        if ((Test-MggLinkHostFromData $l) -and ((ConvertTo-MggList $d['allowedLinkHosts']).Count -eq 0)) { $f.Add("$cw.link takes its host from data: the definition needs a non-empty allowedLinkHosts") }
                        if ($l -cnotmatch '^(?:https:/{2}|mailto:|\{[A-Za-z_][A-Za-z0-9_]*\|raw\})') { $f.Add("$cw.link must start with https://, or mailto:, or a {Field|raw} placeholder") }
                        elseif ($l.StartsWith('mailto:') -and $d['allowMailto'] -ne $true) { $f.Add("$cw.link is a mailto: link but allowMailto is not true") }
                        $rest = [regex]::Replace($l, '\{[A-Za-z_][A-Za-z0-9_]*(\|raw)?\}', '')
                        if ($rest.Contains('{') -or $rest.Contains('}')) { $f.Add("$cw.link has a placeholder that is not {Field} or {Field|raw}") }
                    }
                }
            }
            if ($s.Contains('aggregates')) {
                $j = 0
                foreach ($a in @($s['aggregates'])) {
                    $j++; $aw = "$where.aggregates[$j]"
                    if (-not (& $dict $a)) { $f.Add("$aw must be an object"); continue }
                    foreach ($k in $a.Keys) { if ($script:AggKeys -cnotcontains [string]$k) { $f.Add("$aw has an unknown key '$k'") } }
                    if ([string]$a['name'] -cnotmatch $script:IdPattern) { $f.Add("$aw.name must be letters and digits, starting with a letter") }
                    elseif ($id -cmatch $script:IdPattern) { $tokenNames.Add("SEC_$($id.ToUpperInvariant())_$(([string]$a['name']).ToUpperInvariant())") }
                    if ($script:Ops -cnotcontains [string]$a['op']) { $f.Add("$aw.op '$($a['op'])' is unknown (known: $($script:Ops -join ', '))") }
                    elseif ([string]$a['op'] -ne 'count' -and [string]$a['field'] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("$aw.field is needed for $($a['op'])") }
                    if ($a.Contains('format') -and $script:Formats -cnotcontains [string]$a['format']) { $f.Add("$aw.format '$($a['format'])' is unknown (known: $($script:Formats -join ', '))") }
                }
            }
        }
    }

    # scalars: tokens from the first row of one result set
    if ($d.Contains('asOfField') -and [string]$d['asOfField'] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("'asOfField' must be a column name") }
    if ($d.Contains('scalars')) {
        $sc = $d['scalars']
        if (-not (& $dict $sc)) { $f.Add("'scalars' must be an object { resultSet, fields }") }
        else {
            foreach ($k in $sc.Keys) { if (@('resultSet', 'fields') -cnotcontains [string]$k) { $f.Add("scalars has an unknown key '$k'") } }
            if (-not $sets.ContainsKey([string]$sc['resultSet'])) { $f.Add("scalars points to the missing result set '$($sc['resultSet'])'") }
            if ((ConvertTo-MggList $sc['fields']).Count -eq 0) { $f.Add('scalars.fields must list at least one field') }
            $j = 0
            foreach ($sf in (ConvertTo-MggList $sc['fields'])) {
                $j++; $sw = "scalars.fields[$j]"
                if (-not (& $dict $sf)) { $f.Add("$sw must be an object { token, field, format }"); continue }
                foreach ($k in $sf.Keys) { if (@('token', 'field', 'format') -cnotcontains [string]$k) { $f.Add("$sw has an unknown key '$k'") } }
                if ([string]$sf['token'] -cnotmatch '^[A-Z][A-Z0-9_]*\z') { $f.Add("$sw.token must be a token name (capitals, digits, _)") }
                elseif ($script:Reserved -contains [string]$sf['token'] -or $staticNames -contains [string]$sf['token'] -or $tokenNames -contains [string]$sf['token']) { $f.Add("$sw.token '$($sf['token'])' is already a token") }
                else { $tokenNames.Add([string]$sf['token']) }
                if ([string]$sf['field'] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("$sw.field must be a column name") }
                if ($sf.Contains('format') -and $script:Formats -cnotcontains [string]$sf['format']) { $f.Add("$sw.format '$($sf['format'])' is unknown (known: $($script:Formats -join ', '))") }
            }
        }
    }

    # tiers
    $anyTier = $false
    $subjects = @()
    if (-not $d.Contains('tiers') -or -not (& $dict $d['tiers']) -or $d['tiers'].Count -eq 0) { $f.Add("'tiers' must be an object with at least one of: $($script:TierNames -join ', ')") }
    else {
        foreach ($tn in $d['tiers'].Keys) {
            $t = $d['tiers'][$tn]
            if ($script:TierNames -cnotcontains [string]$tn) { $f.Add("tiers: '$tn' is not a tier (known: $($script:TierNames -join ', '))"); continue }
            if (-not (& $dict $t)) { $f.Add("tiers.$tn must be an object"); continue }
            foreach ($k in $t.Keys) { if ($script:TierKeys -cnotcontains [string]$k) { $f.Add("tiers.$tn has an unknown key '$k'") } }
            if ($t.Contains('enabled') -and $t['enabled'] -isnot [bool]) { $f.Add("tiers.$tn.enabled must be true or false") }
            if ($t['enabled'] -ne $false) { $anyTier = $true }
            if ([string]::IsNullOrWhiteSpace([string]$t['subject'])) { $f.Add("tiers.$tn.subject is missing") } else { $subjects += , @("tiers.$tn.subject", [string]$t['subject']) }
            if ($t.Contains('sections')) { foreach ($sid in @($t['sections'])) { if ($secIds -cnotcontains [string]$sid) { $f.Add("tiers.$tn.sections names the missing section '$sid'") } } }
            switch ([string]$tn) {
                'all' {
                    $r = Get-MggValidAddress $t['to']
                    if ($t.Contains('toScope') -and [string]$t['toScope'] -cnotmatch '^[A-Za-z0-9][A-Za-z0-9 _.-]{0,59}\z') { $f.Add("tiers.all.toScope must be a name in recipients.json (letters, digits, space, _ . -)") }
                    if ($r.Valid.Count -eq 0 -and -not $t['toScope']) { $f.Add("tiers.all.to needs at least one valid address (or toScope: a name in recipients.json)") }
                    if ($r.Invalid.Count -gt 0) { $f.Add("tiers.all.to holds $($r.Invalid.Count) invalid address(es)") }
                }
                'scope' { if ([string]$t['scopeColumn'] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("tiers.scope.scopeColumn is needed (the column whose value picks the recipients)") } }
                'owner' {
                    if ([string]$t['groupBy'] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("tiers.owner.groupBy is needed (the one column that makes a group: one mail per value)") }
                    if ((ConvertTo-MggList $t['toFields']).Count -eq 0 -or @($t['toFields'] | Where-Object { [string]$_ -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z' }).Count) { $f.Add("tiers.owner.toFields needs a list of column names that hold addresses") }
                    if ($t.Contains('nameField') -and [string]$t['nameField'] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("tiers.owner.nameField must be a column name") }
                    if ($t.Contains('ccScopeColumn') -and [string]$t['ccScopeColumn'] -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { $f.Add("tiers.owner.ccScopeColumn must be a column name") }
                }
            }
        }
        if (-not $anyTier) { $f.Add('every tier is switched off') }
    }

    # template and tokens
    $known = [System.Collections.Generic.List[string]]::new(); foreach ($n in ($script:Reserved + $staticNames + @($tokenNames))) { $known.Add($n) }
    $body = $null
    if (-not $d.Contains('bodyTemplate') -or [string]::IsNullOrWhiteSpace([string]$d['bodyTemplate'])) { $f.Add("'bodyTemplate' is missing") }
    else {
        $tp = Resolve-MggNotifyPath -NotifyDir $NotifyDir -Relative ([string]$d['bodyTemplate'])
        if (-not $tp) { $f.Add("bodyTemplate '$($d['bodyTemplate'])' must be a path inside the notify folder") }
        elseif (-not (Test-Path -LiteralPath $tp -PathType Leaf)) { $f.Add("bodyTemplate '$($d['bodyTemplate'])' does not exist") }
        else { $body = [IO.File]::ReadAllText($tp); foreach ($bf in (Test-MggTemplateBlock $body)) { $f.Add("bodyTemplate: $bf") } }
    }
    if ($d['strictTokens'] -ne $false) {
        if ($null -ne $body) { $u = @(Get-MggTemplateToken $body | Where-Object { $known -cnotcontains $_ }); if ($u.Count) { $f.Add("bodyTemplate uses unknown token(s): $($u -join ', ')") } }
        if ($null -ne $body) { $u = @(Get-MggBlockToken $body | Where-Object { $known -cnotcontains $_ }); if ($u.Count) { $f.Add("bodyTemplate: {{#if}} / {{#unless}} name unknown token(s): $($u -join ', ')") } }
        $textKnown = @($known | Where-Object { @('THEME_CSS', 'THEME_OPEN', 'THEME_CLOSE', 'BANNER', 'BODY_SECTIONS', 'SUBJECT') -cnotcontains $_ -and $_ -cnotmatch '^SEC_[A-Z0-9]+\z' })
        foreach ($sj in $subjects) { $u = @(Get-MggTemplateToken $sj[1] | Where-Object { $textKnown -cnotcontains $_ }); if ($u.Count) { $f.Add("$($sj[0]) uses unknown token(s): $($u -join ', ')") } }
    }
    $f.ToArray()
}

function Resolve-MggNotifyPath([string]$NotifyDir, [string]$Relative) {
    # A path under the notify folder, or $null when it would leave it.
    if ([IO.Path]::IsPathRooted($Relative)) { return $null }
    $base = [IO.Path]::GetFullPath($NotifyDir).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    $full = [IO.Path]::GetFullPath((Join-Path $NotifyDir $Relative))
    if ($full.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { $full } else { $null }
}

function Get-MggNotification {
    # The definitions in a notify folder with their validation state: Name, Path, Enabled, Tiers, Valid, Faults.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NotifyDir, [string]$Name)
    if (-not (Test-Path -LiteralPath $NotifyDir -PathType Container)) { return @() }
    foreach ($file in @(Get-ChildItem -LiteralPath $NotifyDir -Filter '*.json' -File | Where-Object { $_.Name -notin 'recipients.json' -and $_.Name -notlike '*.theme.json' } | Sort-Object Name)) {
        $n = [IO.Path]::GetFileNameWithoutExtension($file.Name)
        if ($Name -and $n -ne $Name) { continue }
        $faults = @(); $enabled = $null; $tiers = @(); $desc = ''; $views = @()
        try {
            $d = Read-MggJsonFile $file.FullName
            $faults = @(Test-MggNotifyDefinition -Definition $d -NotifyDir $NotifyDir)
            if ($d -is [System.Collections.IDictionary]) {
                $enabled = ($d['enabled'] -ne $false); $desc = [string]$d['description']; if ($d['resultSets'] -is [System.Collections.IDictionary]) { $views = @($d['resultSets'].Values | ForEach-Object { [string]$_['view'] } | Where-Object { $_ } | Select-Object -Unique) }
                if ($d['tiers'] -is [System.Collections.IDictionary]) { $tiers = @($d['tiers'].Keys | Where-Object { $d['tiers'][$_] -is [System.Collections.IDictionary] -and $d['tiers'][$_]['enabled'] -ne $false } | Sort-Object) }
            }
        } catch { $faults = @("not valid JSON: $($_.Exception.Message)") }
        [pscustomobject]@{ Name = $n; Path = $file.FullName; Enabled = $enabled; Tiers = $tiers; Description = $desc; Views = $views; Valid = ($faults.Count -eq 0); Faults = $faults }
    }
}

# ---------------------------------------------------------------- themes

function ConvertTo-MggStripe([int]$Height, [int]$Cells) {
    # One table of one row; each cell its own bgcolor (Outlook ignores gradients). The hue goes once round the circle, full saturation and value.
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.Append('<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="width:100%;border-collapse:collapse;"><tr>')
    $w = [string]::Format($script:Inv, '{0:0.####}', 100.0 / $Cells)
    for ($i = 0; $i -lt $Cells; $i++) {
        $h = 360.0 * $i / $Cells / 60.0; $x = 1 - [math]::Abs(($h % 2) - 1)
        $sector = [int][math]::Floor($h)
        $rgb = switch ($sector) { 0 { 1, $x, 0 } 1 { $x, 1, 0 } 2 { 0, 1, $x } 3 { 0, $x, 1 } 4 { $x, 0, 1 } default { 1, 0, $x } }
        $hex = '#' + ((@($rgb) | ForEach-Object { ([int][math]::Round($_ * 255)).ToString('x2') }) -join '')
        [void]$sb.Append("<td bgcolor=`"$hex`" width=`"$w%`" height=`"$Height`" style=`"height:${Height}px;line-height:${Height}px;font-size:1px;`">&nbsp;</td>")
    }
    [void]$sb.Append('</tr></table>')
    $sb.ToString()
}

function Get-MggThemeDecoration {
    # The parts of a theme's <name>.theme.json, as HTML strings: Open, Close, GreetingBefore, GreetingAfter. A theme without that file has none.
    # The vocabulary is fixed: stripe {height, cells}, emojiBanner [entities] + background, greeting {before, after}. Emoji are HTML entities only.
    param([string]$Path)
    $r = [pscustomobject]@{ Open = ''; Close = ''; GreetingBefore = ''; GreetingAfter = '' }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $r }
    $j = Read-MggJsonFile $Path
    $entity = '^&#(?:\d{2,7}|[xX][0-9A-Fa-f]{2,6});\z'
    $one = {
        param($item)
        if ($item.Contains('stripe')) {
            $h = [int]$item['stripe']['height']; $c = [int]$item['stripe']['cells']
            if ($h -lt 1 -or $h -gt 40 -or $c -lt 2 -or $c -gt 120) { throw "theme file $Path : stripe height 1-40 and cells 2-120" }
            return (ConvertTo-MggStripe $h $c)
        }
        if ($item.Contains('emojiBanner')) {
            $list = @($item['emojiBanner'])
            foreach ($e in $list) { if ([string]$e -cnotmatch $entity) { throw "theme file $Path : emojiBanner holds '$e' (only entities like &#129412; are allowed)" } }
            $bg = if ($item.Contains('background')) { [string]$item['background'] } else { '#ffffff' }
            if ($bg -cnotmatch '^#[0-9A-Fa-f]{6}\z') { throw "theme file $Path : background must be #rrggbb" }
            return ('<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr><td align="center" bgcolor="' + $bg + '" style="background-color:' + $bg + ';font-size:22px;padding:6px 0;">' + ($list -join ' ') + '</td></tr></table>')
        }
        throw "theme file $Path : an item must be stripe or emojiBanner"
    }
    foreach ($side in 'bodyOpen', 'bodyClose') {
        if ($j.Contains($side)) { $r.($(if ($side -eq 'bodyOpen') { 'Open' } else { 'Close' })) = (@($j[$side]) | ForEach-Object { & $one $_ }) -join '' }
    }
    if ($j.Contains('greeting')) {
        foreach ($k in 'before', 'after') { if ($j['greeting'].Contains($k) -and [string]$j['greeting'][$k] -cnotmatch '^(?:&#(?:\d{2,7}|[xX][0-9A-Fa-f]{2,6});| )*\z') { throw "theme file $Path : greeting.$k must be entities only" } }
        $r.GreetingBefore = [string]$j['greeting']['before']; $r.GreetingAfter = [string]$j['greeting']['after']
    }
    $r
}

function Get-MggTheme {
    # @{ Name; Css; Open; Close; GreetingBefore; GreetingAfter; Warning }. A missing theme falls back to light with a warning.
    param([Parameter(Mandatory)][string]$NotifyDir, [string]$Theme)
    if (-not $Theme) { $Theme = 'light' }
    $dir = Join-Path $NotifyDir 'themes'
    $warn = $null
    $css = Join-Path $dir ($Theme + '.css')
    if ($Theme -cnotmatch '^[A-Za-z0-9_-]{1,40}\z' -or -not (Test-Path -LiteralPath $css -PathType Leaf)) {
        $warn = "theme '$Theme' not found; using light"
        $Theme = 'light'; $css = Join-Path $dir 'light.css'
    }
    if (-not (Test-Path -LiteralPath $css -PathType Leaf)) { throw "theme file not found: $css" }
    $text = [IO.File]::ReadAllText($css)
    if ($text -match '<|@import|url\s*\(|expression\s*\(') { throw "theme '$Theme' is refused: a theme is plain CSS with no markup, imports or url()" }
    $dec = Get-MggThemeDecoration -Path (Join-Path $dir ($Theme + '.theme.json'))
    [pscustomobject]@{ Name = $Theme; Css = $text; Open = $dec.Open; Close = $dec.Close; GreetingBefore = $dec.GreetingBefore; GreetingAfter = $dec.GreetingAfter; Warning = $warn }
}

function Set-MggThemeOnTemplate {
    # Applies what every theme does and what a theme with a .theme.json adds, to the template text (before tokens are expanded, so no data is in it yet):
    # colour-scheme metas in the head, a white bgcolor on a body that has none, the open/close decoration, the greeting decoration (once).
    param([Parameter(Mandatory)][string]$Template, [Parameter(Mandatory)]$Theme)
    $t = $Template
    if ($t -notmatch '\{\{THEME_OPEN\}\}' -and $Theme.Open) { $t = [regex]::Replace($t, '(<body\b[^>]*>)', '$1{{THEME_OPEN}}', 'IgnoreCase') }
    if ($t -notmatch '\{\{THEME_CLOSE\}\}' -and $Theme.Close) { $t = [regex]::Replace($t, '(</body>)', '{{THEME_CLOSE}}$1', 'IgnoreCase') }
    if ($t -match '<head\b[^>]*>' -and $t -notmatch 'name="color-scheme"') {
        $t = [regex]::Replace($t, '(<head\b[^>]*>)', '$1<meta name="color-scheme" content="light only"><meta name="supported-color-schemes" content="light only">', 'IgnoreCase')
    }
    $t = [regex]::Replace($t, '<body\b(?![^>]*\bbgcolor\b)', '<body bgcolor="#ffffff"', 'IgnoreCase')
    if ($Theme.GreetingBefore -or $Theme.GreetingAfter) {
        $gb = $Theme.GreetingBefore; $ga = $Theme.GreetingAfter
        $t = ([regex]::new('Dear [^,<\r\n]{1,80},')).Replace($t, [System.Text.RegularExpressions.MatchEvaluator] { param($m) $gb + $m.Value + $ga }, 1)
    }
    $t
}

# ---------------------------------------------------------------- sections

function Test-MggLinkHostFromData([string]$Template) {
    # $true when the host part of a link template holds a placeholder: it starts with one ({Url|raw}) or has one before the first / ? # of https://...
    if ($Template -cmatch '^https:/{2}([^/?#]*)') { return $Matches[1].Contains('{') }
    $Template.StartsWith('{')
}

function Test-MggHostAllowed([string]$HostName, [string[]]$Allowed) {
    # Exact host or *.suffix, without regard to case. *.example.com matches a.example.com, never example.com or evil-example.com.
    $h = $HostName.ToLowerInvariant().TrimEnd('.')
    foreach ($a in @($Allowed)) {
        $a = ([string]$a).Trim().ToLowerInvariant(); if ($a -eq '') { continue }
        if ($a.StartsWith('*.')) { if ($h.EndsWith($a.Substring(1)) -and $h.Length -gt $a.Length - 1) { return $true } }
        elseif ($h -ceq $a) { return $true }
    }
    $false
}

function Get-MggLinkUrl {
    # The URL of a link template for one row, or $null when it is not safe. {Field} is URL-escaped; {Field|raw} is not (for a value that is a URL itself).
    # The result must be an absolute https URL (or a plain mailto: address when allowed), free of white space, quotes and angle brackets.
    param([string]$Template, $Row, [bool]$AllowMailto, [string[]]$AllowedHosts)
    $url = [regex]::Replace($Template, '\{([A-Za-z_][A-Za-z0-9_]*)(\|raw)?\}', [System.Text.RegularExpressions.MatchEvaluator] {
        param($m)
        $v = Get-MggText (Get-MggField $Row $m.Groups[1].Value)
        if ($m.Groups[2].Success) { $v } else { [uri]::EscapeDataString($v) }
    })
    if ($url -cmatch '^https://') {
        if ($url -cnotmatch '^https://[^\s"''<>\\/?#@]+(?::\d{1,5})?(?:[/?#][^\s"''<>\\]*)?\z') { return $null }
        $u = $null
        if (-not [uri]::TryCreate($url, [UriKind]::Absolute, [ref]$u) -or $u.Scheme -ne 'https' -or -not $u.Host) { return $null }
        # a host that comes from data is emitted only when it is on the definition's allowedLinkHosts (exact host or *.suffix); a fixed literal host is the author's own
        if (Test-MggLinkHostFromData $Template) { if (-not (Test-MggHostAllowed $u.Host $AllowedHosts)) { return $null } }
        return $url
    }
    if ($AllowMailto -and $url -cmatch '^mailto:[A-Za-z0-9._%+\-]+(?:@|%40)[A-Za-z0-9.\-]+\.[A-Za-z]{2,24}(?:\?[A-Za-z0-9=&%._+\-]*)?\z') { return $url }
    $null
}

function Get-MggCellClass($Col, $Row) {
    $cls = @()
    if ($Col['cssClassMap']) {
        $cv = Get-MggText (Get-MggField $Row ([string]$Col['field']))
        foreach ($mk in $Col['cssClassMap'].Keys) { if ([string]$mk -ceq $cv -and [string]$Col['cssClassMap'][$mk] -cmatch $script:ClassPattern) { $cls += [string]$Col['cssClassMap'][$mk] } }
    }
    if ($Col['cssClass'] -and [string]$Col['cssClass'] -cmatch $script:ClassPattern) { $cls += [string]$Col['cssClass'] }
    $cls -join ' '
}

function Get-MggAggregate {
    param($Rows, $Agg)
    $op = [string]$Agg['op']; $field = [string]$Agg['field']
    $vals = @(foreach ($r in $Rows) { $v = Get-MggField $r $field; if ($null -ne $v -and "$v" -ne '') { $v } })
    $res = switch ($op) {
        'count' { if ($field) { $vals.Count } else { @($Rows).Count } }
        'first' { if (@($Rows).Count) { Get-MggField @($Rows)[0] $field } else { $null } }
        default {
            $nums = @(); $allNum = $true; $d = 0.0
            foreach ($v in $vals) { if ([double]::TryParse((Get-MggText $v), 'Float', $script:Inv, [ref]$d)) { $nums += $d } else { $allNum = $false } }
            if ($op -eq 'sum') { if ($nums.Count) { ($nums | Measure-Object -Sum).Sum } else { 0 } }
            elseif (-not $vals.Count) { $null }
            elseif ($allNum) { if ($op -eq 'max') { ($nums | Measure-Object -Maximum).Maximum } else { ($nums | Measure-Object -Minimum).Minimum } }
            else { $s = @($vals | ForEach-Object { Get-MggText $_ } | Sort-Object { $_ } -CaseSensitive); if ($op -eq 'max') { $s[-1] } else { $s[0] } }
        }
    }
    Format-MggValue $res $(if ($Agg['format']) { [string]$Agg['format'] } else { 'none' })
}

function Select-MggSectionRow {
    # The rows of a section: the rows of its result set that match section.where (every column equal to the value, or to any value of a list; text compared without regard to case).
    param($Section, [object[]]$Rows)
    $w = $Section['where']
    if (-not $w -or $w.Count -eq 0) { return @($Rows) }
    @(foreach ($r in @($Rows)) {
        $ok = $true
        foreach ($k in $w.Keys) {
            $have = Get-MggText (Get-MggField $r ([string]$k)); $hit = $false
            foreach ($v in @($w[$k])) { if ((Get-MggText $v) -ieq $have) { $hit = $true; break } }
            if (-not $hit) { $ok = $false; break }
        }
        if ($ok) { $r }
    })
}

function Get-MggMailSection {
    # The section as this mail shows it: money columns dropped for an audience that does not see money; a long list (a digest) shows its worst ten, the rest is in the attachment.
    param($Section, [bool]$ShowMoney, [bool]$Digest, [string]$LedgerSet)
    if ($ShowMoney -and -not $Digest) { return $Section }
    $c = @{}; foreach ($k in $Section.Keys) { $c[$k] = $Section[$k] }
    if (-not $ShowMoney -and $Section['columns']) {
        $money = @($Section['columns'] | Where-Object { $_['money'] -eq $true } | ForEach-Object { [string]$_['field'] })
        $c['columns'] = @($Section['columns'] | Where-Object { $_['money'] -ne $true })
        if ($c['attachmentColumns']) { $c['attachmentColumns'] = @($c['attachmentColumns'] | Where-Object { $money -cnotcontains [string]$_ }) }
    }
    if ($Digest -and $LedgerSet -and [string]$Section['resultSet'] -eq $LedgerSet) { $c['maxRows'] = 10 }
    $c
}

function New-MggSection {
    # Renders one section for the given rows. Returns Html, Count, Aggregates (name -> text), Truncated (rows not shown), Attach (the section's CSV is wanted).
    param([Parameter(Mandatory)]$Section, [object[]]$Rows, [int]$AttachIfOver, [bool]$AllowMailto, [string[]]$AllowedLinkHosts)
    $Rows = @($Rows)
    $cnt = $Rows.Count
    if ($cnt -eq 0 -and $Section['hideIfEmpty'] -eq $true) { return [pscustomobject]@{ Html = ''; Count = 0; Aggregates = [ordered]@{}; Attach = $false } }
    $maxRows = if ($Section['maxRows']) { [int]$Section['maxRows'] } else { 20 }
    $cols = ConvertTo-MggList $Section['columns']
    if ($cols.Count -eq 0 -and $cnt -gt 0) { $cols = @($Rows[0].PSObject.Properties | ForEach-Object { @{ field = $_.Name } }) }
    $attach = ($cnt -gt $AttachIfOver)
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.Append('<div class="mgg-section">')
    $label = if ($Section['countLabel']) { Expand-MggTemplate ([string]$Section['countLabel']) @{ COUNT = [string]$cnt } $true } else { [string]$cnt }
    if ($Section['heading']) { [void]$sb.Append('<h2 class="mgg-h">' + (ConvertTo-MggHtml $Section['heading']) + ' <span class="mgg-count">' + (ConvertTo-MggHtml $label) + '</span></h2>') }
    $shown = [math]::Min($cnt, $maxRows)
    if ($cnt -eq 0) { [void]$sb.Append('<p class="mgg-empty">' + (ConvertTo-MggHtml $(if ($Section['emptyText']) { $Section['emptyText'] } else { 'Nothing to show.' })) + '</p>') }
    else {
        [void]$sb.Append('<table class="mgg-grid" role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><thead><tr>')
        foreach ($c in $cols) { [void]$sb.Append('<th>' + (ConvertTo-MggHtml $(if ($c['label']) { $c['label'] } else { $c['field'] })) + '</th>') }
        [void]$sb.Append('</tr></thead><tbody>')
        for ($i = 0; $i -lt $shown; $i++) {
            $row = $Rows[$i]
            $rcls = ''
            if ($Section['rowClass']) {      # the class comes from the map only: a value that is not in it gets none
                $rv = Get-MggText (Get-MggField $row ([string]$Section['rowClass']['field']))
                foreach ($mk in $Section['rowClass']['map'].Keys) { if ([string]$mk -ceq $rv) { $cand = [string]$Section['rowClass']['map'][$mk]; if ($cand -cmatch $script:ClassPattern) { $rcls = $cand } } }
            }
            [void]$sb.Append($(if ($rcls) { '<tr class="' + $rcls + '">' } else { '<tr>' }))
            foreach ($c in $cols) {
                $text = ConvertTo-MggHtml (Format-MggValue (Get-MggField $row $c['field']) ([string]$c['format']) $(if ($c['maxLength']) { [int]$c['maxLength'] } else { 0 }))
                $url = if ($c['link']) { Get-MggLinkUrl ([string]$c['link']) $row $AllowMailto $AllowedLinkHosts } else { $null }
                if ($url) { $text = '<a href="' + (ConvertTo-MggHtml $url) + '">' + $text + '</a>' }
                $cls = Get-MggCellClass $c $row
                [void]$sb.Append($(if ($cls) { '<td class="' + $cls + '">' } else { '<td>' }) + $text + '</td>')
            }
            [void]$sb.Append('</tr>')
        }
        [void]$sb.Append('</tbody></table>')
        $more = $cnt - $shown
        if ($more -gt 0) {
            [void]$sb.Append('<p class="mgg-more">' + $more.ToString('#,##0', $script:Inv) + $(if ($attach) { ' more rows in the attachment' } else { ' more rows not shown' }) + '</p>')
        }
    }
    [void]$sb.Append('</div>')
    $aggs = [ordered]@{}
    foreach ($a in (ConvertTo-MggList $Section['aggregates'])) { $aggs[([string]$a['name']).ToUpperInvariant()] = Get-MggAggregate $Rows $a }
    [pscustomobject]@{ Html = $sb.ToString(); Count = $cnt; Aggregates = $aggs; Attach = ($attach -and $cnt -gt 0) }
}

# ---------------------------------------------------------------- CSV

function ConvertTo-MggCsvCell([AllowNull()]$Value) {
    # RFC 4180. A text that starts with = + - @ tab or CR gets a leading apostrophe (spreadsheet formula injection); numbers are not text and stay as they are.
    if ($null -eq $Value) { return '' }
    $s = Get-MggText $Value
    if ($Value -is [string] -and $s.Length -gt 0 -and '=+-@' + "`t`r" -match [regex]::Escape($s[0])) { $s = "'" + $s }
    if ($s -eq '') { return '' }
    if ($s.IndexOfAny([char[]]@(',', '"', "`r", "`n")) -ge 0 -or $s[0] -eq ' ' -or $s[$s.Length - 1] -eq ' ') { return '"' + $s.Replace('"', '""') + '"' }
    $s
}

function Write-MggCsv {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string[]]$Columns, [object[]]$Rows)
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.Append((($Columns | ForEach-Object { ConvertTo-MggCsvCell $_ }) -join ',') + "`r`n")
    foreach ($r in @($Rows)) { [void]$sb.Append((($Columns | ForEach-Object { ConvertTo-MggCsvCell (Get-MggField $r $_) }) -join ',') + "`r`n") }
    $bytes = [Text.UTF8Encoding]::new($true).GetPreamble() + [Text.UTF8Encoding]::new($false).GetBytes($sb.ToString())
    [IO.File]::WriteAllBytes($Path, $bytes)
}

# ---------------------------------------------------------------- senders

function ConvertTo-MggMimeWord([string]$Text) {
    # RFC 2047 encoded word for a header value that is not plain ASCII (UTF-8, base64); plain ASCII is returned as it is, without CR or LF.
    $Text = $Text -replace '[\r\n]+', ' '
    if ($Text -cmatch '^[\x20-\x7E]*\z') { return $Text }
    '=?UTF-8?B?' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Text)) + '?='
}

function ConvertTo-MggBase64Lines([byte[]]$Bytes) {
    # base64 in lines of 76 characters, CRLF between them (RFC 2045)
    $b = [Convert]::ToBase64String($Bytes)
    $sb = [System.Text.StringBuilder]::new()
    for ($i = 0; $i -lt $b.Length; $i += 76) { [void]$sb.Append($b.Substring($i, [math]::Min(76, $b.Length - $i))).Append("`r`n") }
    $sb.ToString()
}

function New-MggEml {
    # The mail as an .eml (RFC 5322 / MIME): To, Cc, Subject, Date, an HTML body and each attachment as base64. No From: the sender of the mail is the operator's mail
    # system; X-Unsent: 1 makes a mail client open it as a draft. Built from the same body and attachments the outbox writes as .html, so every sender sends the same mail.
    param($To, $Cc, [string]$Subject, [string]$HtmlBody, $Attachments, [datetime]$Date, [string]$Definition)
    $nl = "`r`n"
    $boundary = '=_mgg_' + [guid]::NewGuid().ToString('N')
    $h = [System.Text.StringBuilder]::new()
    [void]$h.Append('X-Unsent: 1').Append($nl)
    [void]$h.Append('To: ' + (@($To) -join ', ')).Append($nl)
    if (@($Cc).Count) { [void]$h.Append('Cc: ' + (@($Cc) -join ', ')).Append($nl) }
    [void]$h.Append('Subject: ' + (ConvertTo-MggMimeWord $Subject)).Append($nl)
    [void]$h.Append('Date: ' + $Date.ToUniversalTime().ToString('ddd, dd MMM yyyy HH:mm:ss', $script:Inv) + ' +0000').Append($nl)
    if ($Definition) { [void]$h.Append('X-MGG-Definition: ' + ($Definition -replace '[^A-Za-z0-9._-]', '')).Append($nl) }
    [void]$h.Append('MIME-Version: 1.0').Append($nl)
    [void]$h.Append('Content-Type: multipart/mixed; boundary="' + $boundary + '"').Append($nl).Append($nl)
    [void]$h.Append('--' + $boundary).Append($nl).Append('Content-Type: text/html; charset=utf-8').Append($nl).Append('Content-Transfer-Encoding: base64').Append($nl).Append($nl)
    [void]$h.Append((ConvertTo-MggBase64Lines ([Text.Encoding]::UTF8.GetBytes($HtmlBody))))
    foreach ($a in @($Attachments)) {
        if (-not $a -or -not $a.Path) { continue }
        $n = ([string]$a.Name) -replace '[^A-Za-z0-9._-]', '_'
        [void]$h.Append('--' + $boundary).Append($nl).Append('Content-Type: text/csv; name="' + $n + '"').Append($nl).Append('Content-Transfer-Encoding: base64').Append($nl)
        [void]$h.Append('Content-Disposition: attachment; filename="' + $n + '"').Append($nl).Append($nl)
        [void]$h.Append((ConvertTo-MggBase64Lines ([IO.File]::ReadAllBytes($a.Path))))
    }
    [void]$h.Append('--' + $boundary + '--').Append($nl)
    $h.ToString()
}

function New-MggOutboxSender {
    # A sender that writes a mail as files into a folder: <n>-<slug>.html (the body), <n>-<slug>.eml (the whole mail), <n>-<slug>.json (the envelope) and a copy of each
    # attachment as <n>-<slug>.<name>. Nothing leaves the computer. The files are a stable contract (docs\notifications.md, "The outbox").
    param([Parameter(Mandatory)][string]$Folder)
    $null = New-Item -ItemType Directory -Force -Path $Folder
    $Folder = (Resolve-Path -LiteralPath $Folder).ProviderPath
    {
        param($To, $Cc, $Subject, $HtmlBody, $Attachments, $Info)
        $max = 0
        foreach ($f in [IO.Directory]::GetFiles($Folder)) { if ([IO.Path]::GetFileName($f) -match '^(\d+)-') { $max = [math]::Max($max, [int]$Matches[1]) } }
        $n = ($max + 1).ToString('000'); $slug = if ($Info -and $Info.Slug) { [string]$Info.Slug } else { 'mail' }
        $base = Join-Path $Folder "$n-$slug"; $stem = "$n-$slug"
        $now = if ($Info -and $Info.BuiltAt) { [datetime]$Info.BuiltAt } else { [datetime]::UtcNow }
        [IO.File]::WriteAllText("$base.html", $HtmlBody, [Text.UTF8Encoding]::new($false))
        $names = @()
        foreach ($a in @($Attachments)) { Copy-Item -LiteralPath $a.Path -Destination "$base.$($a.Name)"; $names += $a.Name }
        $def = if ($Info -and $Info.Definition) { [string]$Info.Definition } else { '' }
        [IO.File]::WriteAllText("$base.eml", (New-MggEml -To $To -Cc $Cc -Subject $Subject -HtmlBody $HtmlBody -Attachments $Attachments -Date $now -Definition $def), [Text.UTF8Encoding]::new($false))
        $meta = [ordered]@{ contract = 1; definition = $def; tier = $(if ($Info) { [string]$Info.Tier } else { '' }); builtAt = $now.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $script:Inv)
                            to = @($To); cc = @($Cc); subject = $Subject; html = "$stem.html"; eml = "$stem.eml"; attachments = $names; attachmentFiles = @($names | ForEach-Object { "$stem.$_" })
                            rows = $(if ($Info) { [int]$Info.RowCount } else { 0 }) }
        [IO.File]::WriteAllText("$base.json", ($meta | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
    }.GetNewClosure()
}


# ---------------------------------------------------------------- the run

function Resolve-MggNotifySettings {
    # The `notify` block of the config with its defaults. Throws on an unknown key or a wrong type.
    param($Settings)
    $known = 'maxMailsPerRun', 'delivery'
    $s = @{ maxMailsPerRun = 200 }
    if ($null -eq $Settings) { return $s }
    if ($Settings -isnot [System.Collections.IDictionary]) { throw "config: 'notify' must be an object" }
    foreach ($k in $Settings.Keys) { if ($known -cnotcontains [string]$k) { throw "config: notify has an unknown key '$k' (known: $($known -join ', '))" }; $s[[string]$k] = $Settings[$k] }
    if (($s.maxMailsPerRun -isnot [int] -and $s.maxMailsPerRun -isnot [long]) -or $s.maxMailsPerRun -lt 1) { throw 'config: notify.maxMailsPerRun must be a whole number, 1 or more' }
    $s
}

function Read-MggRecipientMap {
    # notify\recipients.json: scope -> address or list of addresses. Case-insensitive on the scope. A missing file = no mapping.
    param([string]$Path)
    $map = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::OrdinalIgnoreCase)
    if ($Path -and (Test-Path -LiteralPath $Path -PathType Leaf)) {
        $j = Read-MggJsonFile $Path
        if ($j -isnot [System.Collections.IDictionary]) { throw 'recipients.json must be an object: scope -> address(es)' }
        foreach ($k in $j.Keys) { $map[[string]$k] = $j[$k] }
    }
    $map
}

# ---------------------------------------------------------------- the notice ledger (docs\notifications.md, "A finding and its notices")
# The life of a FINDING (first seen, closed, accepted, observed, stale) is the engine's: Mgg_FindingState. The ledger keeps only the life of a NOTICE: who was told about which
# finding, when, how many times, when it stepped up to the next audience. When Mgg_FindingState does not exist (an older store) the age is not known and mails are still built.

function Get-MggLedgerKey { param($Audience, $Recipient, $Pack, $Rule, $Key) (@($Audience, $Recipient, $Pack, $Rule, $Key) | ForEach-Object { ([string]$_).ToLowerInvariant() }) -join '|' }

function Read-MggLedger {
    # The notice rows of one definition, by key. A store without the table (an old one opened read-only) has an empty ledger.
    param($Store, [string]$Name)
    $d = @{}
    try { foreach ($r in @(Get-MggViewRows -Store $Store -View 'NotifyLedger' -Where @{ Definition = $Name })) { $d[(Get-MggLedgerKey $r.Audience $r.Recipient $r.Pack $r.Rule $r.ObjectKey)] = $r } } catch { }
    $d
}

function Copy-MggRow {
    param($Row, [hashtable]$Extra)
    $o = [ordered]@{}
    foreach ($p in $Row.PSObject.Properties) { $o[$p.Name] = $p.Value }
    foreach ($k in $Extra.Keys) { $o[$k] = $Extra[$k] }
    [pscustomobject]$o
}

function ConvertTo-MggUtcDate([string]$Text) { $d = [datetime]::MinValue; if ($Text -and [datetime]::TryParse($Text, $script:Inv, 'AdjustToUniversal,AssumeUniversal', [ref]$d)) { $d } else { $null } }

function Get-MggRowFate {
    # What the engine says about one finding, so that only an Open one is sent: send | held (a held pack, or stale data with whenStale = hold) | observed | accepted | closed | unknown.
    # A finding the state view does not list (or no state view at all) is sent, with its age not known.
    param($State, $HeldPacks, [string]$Pack, [string]$WhenStale)
    if ($HeldPacks.ContainsKey($Pack.ToLowerInvariant())) { return 'held' }
    if (-not $State) { return 'send' }
    switch ([string]$State.State) {
        'Observed' { return 'observed' } 'Accepted' { return 'accepted' } 'Closed' { return 'closed' } 'Unknown' { return 'unknown' }
    }
    if ([string]$State.DataIsStale -eq '1' -and $WhenStale -ne 'say') { return 'held' }
    'send'
}

function Select-MggLedgerRows {
    # Which rows of one recipient go into this mail (new = never told before; open = also an open one last told about at least remindEveryDays ago), with OpenDays (from the
    # engine, empty when not known), Notice (the number of this notice) and BasedOn (the data's date, when the data is stale and the definition says so).
    param([object[]]$Rows, $Ledger, $Existing, $FindingState, $HeldPacks, [string]$Audience, [string]$Recipient, [datetime]$Now, [string]$Mode)
    $remind = if ($null -ne $Ledger['remindEveryDays']) { [int]$Ledger['remindEveryDays'] } else { 7 }
    $ws = if ($Ledger['whenStale']) { [string]$Ledger['whenStale'] } else { 'hold' }
    $cp = if ($Ledger['pack']) { [string]$Ledger['pack'] } else { 'Pack' }; $cr = if ($Ledger['rule']) { [string]$Ledger['rule'] } else { 'Rule' }; $ck = if ($Ledger['key']) { [string]$Ledger['key'] } else { 'ObjectKey' }
    $out = [System.Collections.Generic.List[object]]::new(); $inc = [System.Collections.Generic.List[object]]::new(); $seen = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($r in $Rows) {
        $pk = Get-MggText (Get-MggField $r $cp); $ru = Get-MggText (Get-MggField $r $cr); $ky = Get-MggText (Get-MggField $r $ck)
        $id = Get-MggLedgerKey $Audience $Recipient $pk $ru $ky
        if (-not $seen.Add($id)) { continue }
        $st = $FindingState[(Get-MggLedgerKey '' '' $pk $ru $ky)]
        if ((Get-MggRowFate $st $HeldPacks $pk $ws) -ne 'send') { continue }
        $e = $Existing[$id]; $take = (-not $e)
        if (-not $take -and $Mode -eq 'open') {
            $ln = if ($e.LastNotifiedUtc) { ConvertTo-MggUtcDate ([string]$e.LastNotifiedUtc) } else { $null }
            $take = ($remind -le 0 -or -not $ln -or ($Now - $ln).TotalDays -ge $remind)
        }
        if (-not $take) { continue }
        $days = if ($st -and $null -ne $st.DaysOpen -and "$($st.DaysOpen)" -ne '') { [int]$st.DaysOpen } else { $null }
        $based = if ($st -and [string]$st.DataIsStale -eq '1') { Get-MggText $st.DataAsOfUtc } else { '' }
        $out.Add((Copy-MggRow $r @{ OpenDays = $days; Notice = $(if ($e) { [int]$e.TimesNotified + 1 } else { 1 }); BasedOn = $based }))
        $inc.Add([pscustomobject]@{ Id = $id; Audience = $Audience; Recipient = $Recipient; Pack = $pk; Rule = $ru; Key = $ky; Entry = $e })
    }
    [pscustomobject]@{ Rows = @($out); Included = @($inc) }
}

function Get-MggEscalatedRows {
    # Findings the LOWER audience was told about, still open for at least the limit (days open from the engine): they also go to the next audience, with the notices the lower one received.
    param($Existing, [string[]]$Lower, [int]$Days, $RowById, $FindingState, $HeldPacks, [string]$WhenStale, [int]$RemindDays, [datetime]$Now)
    $out = @{}
    if ($Days -lt 1 -or @($Lower).Count -eq 0) { return @() }
    foreach ($ek in @($Existing.Keys)) {
        $e = $Existing[$ek]
        if (@($Lower) -notcontains [string]$e.Audience -or [int]$e.TimesNotified -lt 1) { continue }
        $fk = Get-MggLedgerKey '' '' $e.Pack $e.Rule $e.ObjectKey
        $row = $RowById[$fk]; if (-not $row) { continue }
        $st = $FindingState[$fk]; if (-not $st -or $null -eq $st.DaysOpen -or "$($st.DaysOpen)" -eq '') { continue }
        if ((Get-MggRowFate $st $HeldPacks ([string]$e.Pack) $WhenStale) -ne 'send') { continue }
        if ([int]$st.DaysOpen -lt $Days) { continue }
        $su = if ($e.SteppedUpUtc) { ConvertTo-MggUtcDate ([string]$e.SteppedUpUtc) } else { $null }
        if ($su -and $RemindDays -gt 0 -and ($Now - $su).TotalDays -lt $RemindDays) { continue }
        if ($out.ContainsKey($fk)) { $o = $out[$fk]; $o.EntryKeys += $ek; if ([int]$e.TimesNotified -gt [int]$o.Notices) { $o.Notices = [int]$e.TimesNotified }; continue }
        $out[$fk] = Copy-MggRow $row @{ OpenDays = [int]$st.DaysOpen; Notice = [int]$e.TimesNotified + 1; Notices = [int]$e.TimesNotified; LowerAudience = [string]$e.Audience; EntryKeys = @($ek); BasedOn = '' }
    }
    @($out.Values | Sort-Object @{ Expression = { -[int]$_.OpenDays } })
}

function Invoke-MggNotification {
    # Runs one definition. Returns @{ Name; Sender; WhatIf; Mails; Tiers = list of @{ Tier; Planned; Sent; Skipped; Failed; Reasons }; NothingToSend }.
    # Throws (nothing sent) for an invalid definition, a refused sender or a run over notify.maxMailsPerRun.
    #   -Tier        all | scope | owner (any of them; default: every tier the definition switches on)
    #   -Scope       only this scope value, for the scope tier and (through ccScopeColumn) the owner tier
    #   -TestRecipient   every mail goes to these addresses only, no cc; the banner names the real recipients
    #   -Sender      a scriptblock (To, Cc, Subject, HtmlBody, Attachments, Info) that delivers a mail; without it the outbox (files in -OutboxDir) is used
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$NotifyDir,
        $Settings, [string[]]$Tier, [string]$Scope, [string[]]$TestRecipient, [scriptblock]$Sender, [string]$OutboxDir,
        [scriptblock]$Log, [switch]$WhatIf, [datetime]$Now = [datetime]::UtcNow, [string]$Only, [int]$Limit,
        [ValidateSet('new', 'open')][string]$Mode = 'open', $LedgerStore, [string]$SenderName
    )
    $say = { param($level, $what, $data) if ($Log) { & $Log $level $what $data } }
    if ($Name -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,60}\z') { throw "notification name '$Name' is not a name" }
    $cfg = Resolve-MggNotifySettings $Settings
    $file = Join-Path $NotifyDir ($Name + '.json')
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "definition not found: $Name" }
    try { $def = Read-MggJsonFile $file } catch { throw "definition '$Name' is not valid JSON: $($_.Exception.Message)" }
    $faults = @(Test-MggNotifyDefinition -Definition $def -NotifyDir $NotifyDir)
    if ($faults.Count -gt 0) { throw "definition '$Name' has $($faults.Count) fault(s):`n  " + ($faults -join "`n  ") }
    $result = [pscustomobject]@{ Name = $Name; Sender = $null; WhatIf = [bool]$WhatIf; Mails = 0; Tiers = @(); NothingToSend = $false; Disabled = $false; OverDeliveryLimit = $false }
    if ($def['enabled'] -eq $false) { & $say 'INFO' 'notify' ([ordered]@{ name = $Name; action = 'disabled' }); $result.Disabled = $true; return $result }

    $senderName = if ($SenderName) { $SenderName } elseif ($Sender) { 'custom' } else { 'outbox' }
    $result.Sender = $senderName
    $test = @()
    if ($TestRecipient) {
        $tr = Get-MggValidAddress $TestRecipient
        if ($tr.Invalid.Count -or $tr.Valid.Count -eq 0) { throw '-TestRecipient must be one or more valid addresses' }
        $test = $tr.Valid
    }
    $theme = Get-MggTheme -NotifyDir $NotifyDir -Theme ([string]$def['theme'])
    if ($theme.Warning) { & $say 'WARN' 'notify' ([ordered]@{ name = $Name; warning = $theme.Warning }) }
    $strict = ($def['strictTokens'] -ne $false)
    $allowMailto = ($def['allowMailto'] -eq $true)
    $allowedHosts = [string[]](ConvertTo-MggList $def['allowedLinkHosts'])
    $attachDefault = if ($null -ne $def['attachIfOver']) { [int]$def['attachIfOver'] } else { 20 }
    $template = Set-MggThemeOnTemplate -Template ([IO.File]::ReadAllText((Resolve-MggNotifyPath $NotifyDir ([string]$def['bodyTemplate'])))) -Theme $theme
    $recipients = Read-MggRecipientMap (Join-Path $NotifyDir 'recipients.json')
    # focal points from the setup table Setup_EntityContact (Entity, EntityGroup, Role, Address, ...). Precedence for an entity: its own contact row, its entry in recipients.json,
    # then the contact row of its entity group (a row with no Entity and an EntityGroup). A store without the table has none.
    $contactMap = @{}
    try {
        foreach ($c in @(Get-MggViewRows -Store $Store -View 'Setup_EntityContact')) {
            $en = (Get-MggText $c.Entity).Trim(); $eg = (Get-MggText (Get-MggField $c 'EntityGroup')).Trim(); $ad = (Get-MggText $c.Address).Trim(); $ro = (Get-MggText $c.Role).Trim()
            if (-not $ad -or ($ro -and $ro -notmatch '(?i)focal|lead|manager|contact')) { continue }
            $mapKey = if ($en) { $en } elseif ($eg) { "group:$eg" } else { continue }
            if (-not $contactMap.ContainsKey($mapKey)) { $contactMap[$mapKey] = [System.Collections.Generic.List[string]]::new() }
            $contactMap[$mapKey].Add($ad)
        }
    } catch { }
    foreach ($en in @($contactMap.Keys | Where-Object { -not $_.StartsWith('group:') })) { $recipients[$en] = @($contactMap[$en]) }
    try {
        foreach ($e in @(Get-MggViewRows -Store $Store -View 'Setup_Entity')) {
            $en = (Get-MggText $e.Entity).Trim(); $eg = (Get-MggText $e.EntityGroup).Trim()
            if ($en -and $eg -and -not $recipients.ContainsKey($en) -and $contactMap.ContainsKey("group:$eg")) { $recipients[$en] = @($contactMap["group:$eg"]) }
        }
    } catch { }
    $static = [ordered]@{}; foreach ($k in @($def['tokens'].Keys)) { $static[[string]$k] = Get-MggText $def['tokens'][$k] }
    if (-not (Get-Command Get-MggViewRows -ErrorAction SilentlyContinue)) { throw 'the store provider does not offer Get-MggViewRows' }

    # the result sets, read once
    $sets = @{}
    foreach ($sn in @($def['resultSets'].Keys)) {
        $rs = $def['resultSets'][$sn]; $cap = if ($rs['maxRows']) { [int]$rs['maxRows'] } else { 50000 }
        $a = @{ Store = $Store; View = [string]$rs['view']; Limit = ($cap + 1) }
        if ($rs['where'] -and $rs['where'].Count) { $a['Where'] = $rs['where'] }
        if ($rs['orderBy']) { $a['OrderBy'] = [string[]]@($rs['orderBy']) }
        $rows = @(Get-MggViewRows @a)
        if ($rows.Count -gt $cap) { throw "result set '$sn' (view $($rs['view'])) has more than $cap rows; narrow it with 'where' or raise maxRows" }
        $sets[[string]$sn] = $rows
    }
    $sections = @($def['sections'])
    # run-wide tokens: the run date, the "as of" date (a column of the first result set's first row, else the run date), the scalar tiles
    $runDate = $Now.ToString('dd MMM yyyy', $script:Inv)
    $asOf = $runDate
    if ($def['asOfField']) {
        $firstSet = [string]@($def['resultSets'].Keys)[0]
        if ($sets[$firstSet].Count -gt 0) {
            $dt = [datetimeoffset]::MinValue
            if ([datetimeoffset]::TryParse((Get-MggText (Get-MggField $sets[$firstSet][0] ([string]$def['asOfField']))), $script:Inv, 'AssumeUniversal', [ref]$dt)) { $asOf = $dt.UtcDateTime.ToString('dd MMM yyyy', $script:Inv) }
        }
    }
    $scalarTokens = @{}
    if ($def['scalars']) {
        $first = @($sets[[string]$def['scalars']['resultSet']])
        foreach ($sf in @($def['scalars']['fields'])) {
            $scalarTokens[[string]$sf['token']] = if ($first.Count) { Format-MggValue (Get-MggField $first[0] ([string]$sf['field'])) $(if ($sf['format']) { [string]$sf['format'] } else { 'none' }) } else { '' }
        }
    }
    # "nothing to send" = no rows in ANY result set a section uses (a set that only feeds scalars, such as a one-row summary, does not count)
    $anyRows = $false; foreach ($sn in @($sections | ForEach-Object { [string]$_['resultSet'] } | Select-Object -Unique)) { if ($sets[$sn].Count) { $anyRows = $true } }
    if (-not $anyRows -and $def['sendIfEmpty'] -ne $true) {
        & $say 'INFO' 'notify' ([ordered]@{ name = $Name; action = 'nothing-to-send'; reason = 'no rows in any result set' })
        $result.NothingToSend = $true; return $result
    }

    # the notice ledger and the engine's view of each finding (Mgg_FindingState, Mgg_FindingGuard; both optional): which findings may be sent, which are held, observed, accepted or not judged
    $ledger = $def['ledger']; $ledgerOn = ($null -ne $ledger)
    $existing = @{}; $rowById = @{}; $findingState = @{}; $heldPacks = @{}; $stateKnown = $false; $enabledTiers = @(); $escDays = 0; $whenStale = 'hold'; $digestOver = 25; $remindDays = 7
    foreach ($syn in 'escalated', 'closed', 'held', 'observed', 'unknown', 'exceptions', 'byrule') { $sets[$syn] = @() }
    $synAll = @{}
    if ($ledgerOn) {
        $lcp = if ($ledger['pack']) { [string]$ledger['pack'] } else { 'Pack' }; $lcr = if ($ledger['rule']) { [string]$ledger['rule'] } else { 'Rule' }; $lck = if ($ledger['key']) { [string]$ledger['key'] } else { 'ObjectKey' }
        if ($ledger['whenStale']) { $whenStale = [string]$ledger['whenStale'] }
        if ($null -ne $ledger['digestOver']) { $digestOver = [int]$ledger['digestOver'] }
        if ($null -ne $ledger['remindEveryDays']) { $remindDays = [int]$ledger['remindEveryDays'] }
        $existing = Read-MggLedger -Store $Store -Name $Name
        $titles = @{}; try { foreach ($t in @(Get-MggViewRows -Store $Store -View 'Mgg_RuleTitle')) { $titles[(([string]$t.Pack) + '|' + ([string]$t.Rule)).ToLowerInvariant()] = [string]$t.Title } } catch { }
        $titleOf = { param($pk, $ru) $k = ((([string]$pk) + '|' + ([string]$ru))).ToLowerInvariant(); if ($titles.ContainsKey($k) -and $titles[$k]) { $titles[$k] } else { [string]$ru } }.GetNewClosure()
        try {
            foreach ($r in @(Get-MggViewRows -Store $Store -View 'Mgg_FindingState')) { $findingState[(Get-MggLedgerKey '' '' $r.Pack $r.Rule $r.ObjectKey)] = $r }
            $stateKnown = $true
        } catch { $findingState = @{} }
        try { foreach ($r in @(Get-MggViewRows -Store $Store -View 'Mgg_FindingGuard' -Where @{ Held = 1 })) { $heldPacks[([string]$r.Pack).ToLowerInvariant()] = $r } } catch { }
        foreach ($r in $sets[[string]$ledger['resultSet']]) { $i2 = Get-MggLedgerKey '' '' (Get-MggField $r $lcp) (Get-MggField $r $lcr) (Get-MggField $r $lck); if (-not $rowById.ContainsKey($i2)) { $rowById[$i2] = $r } }
        # what the governance mail says about the findings that are NOT sent
        $fates = @{}; foreach ($i2 in $rowById.Keys) { $r = $rowById[$i2]; $fates[$i2] = Get-MggRowFate $findingState[$i2] $heldPacks ([string](Get-MggField $r $lcp)) $whenStale }
        $heldBy = [ordered]@{}; $obsBy = [ordered]@{}; $unk = [System.Collections.Generic.List[object]]::new()
        foreach ($i2 in $rowById.Keys) {
            $r0 = $rowById[$i2]; $pk0 = [string](Get-MggField $r0 $lcp); $ru0 = [string](Get-MggField $r0 $lcr)
            switch ($fates[$i2]) {
                'held' { $heldBy[$pk0] = 1 + [int]$heldBy[$pk0] }
            }
        }
        # observed and unknown findings are not in Mgg_Action (the engine leaves them out), so they are counted from the engine's own state view
        foreach ($fsr in $findingState.Values) {
            $pk0 = [string]$fsr.Pack; $ru0 = [string]$fsr.Rule
            switch ([string]$fsr.State) {
                'Observed' { $kk = "$pk0|$ru0"; if (-not $obsBy.Contains($kk)) { $obsBy[$kk] = [pscustomobject]@{ Pack = $pk0; Rule = $ru0; RuleTitle = (& $titleOf $pk0 $ru0); Findings = 0 } }; $obsBy[$kk].Findings++ }
                'Unknown' { $unk.Add([pscustomobject]@{ Pack = $pk0; Rule = $ru0; ObjectName = (Get-MggText $fsr.ObjectName); Why = 'could not be judged: data missing' }) }
            }
        }
        $synAll['held'] = @(foreach ($pk0 in $heldBy.Keys) {
            $g = $heldPacks[$pk0.ToLowerInvariant()]
            [pscustomobject]@{ Pack = $pk0; Why = $(if ($g) { "held by the engine's mass-change guard: $($g.Reason) ($($g.PreviousCount) before, $($g.CurrentCount) now)" } else { 'the data this is based on is stale (a feed did not load in time)' }); Findings = $heldBy[$pk0] } })
        $synAll['observed'] = @($obsBy.Values)
        $synAll['unknown'] = @($unk)
        $warnDays = if ($null -ne $ledger['exceptionWarnDays']) { [int]$ledger['exceptionWarnDays'] } else { 14 }
        $synAll['exceptions'] = @(foreach ($fsr in $findingState.Values) {
            if ([string]$fsr.State -ne 'Accepted' -or -not $fsr.ExceptionEndsOn) { continue }
            $ends = ConvertTo-MggUtcDate ([string]$fsr.ExceptionEndsOn)
            if ($ends -and ($ends - $Now).TotalDays -le $warnDays) { [pscustomobject]@{ Pack = $fsr.Pack; Rule = $fsr.Rule; ObjectName = $fsr.ObjectName; ExceptionReason = $fsr.ExceptionReason; ExceptionApprovedBy = $fsr.ExceptionApprovedBy; ExceptionEndsOn = $fsr.ExceptionEndsOn; Status = $(if ($ends -lt $Now) { 'ended' } else { 'ends soon' }) } } })
        $prevRun = $null; try { $pr = @(Get-MggViewRows -Store $Store -View 'NotifyRun' -Where @{ Definition = $Name } -OrderBy 'RunUtc DESC' -Limit 1); if ($pr.Count) { $prevRun = ConvertTo-MggUtcDate ([string]$pr[0].RunUtc) } } catch { }
        $since = if ($prevRun) { $prevRun } else { $Now.AddDays(-7) }
        $cloBy = [ordered]@{}
        foreach ($fsr in $findingState.Values) {
            if ([string]$fsr.State -ne 'Closed' -or -not $fsr.ClosedUtc) { continue }
            $cd = ConvertTo-MggUtcDate ([string]$fsr.ClosedUtc); if (-not $cd -or $cd -le $since) { continue }
            $kk = "$($fsr.Pack)|$($fsr.Rule)"; if (-not $cloBy.Contains($kk)) { $cloBy[$kk] = [pscustomobject]@{ Pack = $fsr.Pack; Rule = $fsr.Rule; RuleTitle = (& $titleOf $fsr.Pack $fsr.Rule); Closed = 0 } }; $cloBy[$kk].Closed++
        }
        $synAll['closed'] = @($cloBy.Values)
        if ($Scope) { $synAll['closed'] = @() }
        $enabledTiers = @('owner', 'scope', 'all' | Where-Object { $def['tiers'][$_] -and $def['tiers'][$_]['enabled'] -ne $false })
        $escDays = if ($ledger['escalateAfterDays']) { [int]$ledger['escalateAfterDays'] } else { 0 }
    }


    # the plan: every mail of every selected tier, before anything is rendered or sent
    $want = if ($Tier) { @($Tier | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) } else { @('all', 'scope', 'owner') }
    foreach ($w in $want) { if ($script:TierNames -cnotcontains $w) { throw "-Tier '$w' is unknown (all, scope, owner)" } }
    $plan = [System.Collections.Generic.List[object]]::new(); $tierStats = [ordered]@{}
    foreach ($tn in $script:TierNames) {
        $t = $def['tiers'][$tn]
        if ($null -eq $t -or $t['enabled'] -eq $false -or $want -cnotcontains $tn) { continue }
        $st = [pscustomobject]@{ Tier = $tn; Planned = 0; Sent = 0; Skipped = 0; Failed = 0; Unscoped = 0; Reasons = [System.Collections.Generic.List[string]]::new(); Unresolved = [System.Collections.Generic.List[object]]::new() }
        $tierStats[$tn] = $st
        $secs = if ($t['sections']) { @($sections | Where-Object { @($t['sections']) -ccontains $_['id'] }) } else { $sections }
        $setNames = @($secs | ForEach-Object { [string]$_['resultSet'] } | Select-Object -Unique)
        if ($ledgerOn) {      # rows that step up to this audience from the one below it; the closed findings (for the governance mail)
            $ix = [array]::IndexOf($enabledTiers, $tn); $lower = if ($ix -gt 0) { @($enabledTiers[0..($ix - 1)]) } else { @() }
            $sets['escalated'] = @(if (@($lower).Count) { @(Get-MggEscalatedRows -Existing $existing -Lower $lower -Days $escDays -RowById $rowById -FindingState $findingState -HeldPacks $heldPacks -WhenStale $whenStale -RemindDays $remindDays -Now $Now) })
            foreach ($syn in 'closed', 'held', 'observed', 'unknown', 'exceptions') { $sets[$syn] = @(if ($tn -eq 'all' -and $synAll.ContainsKey($syn)) { $synAll[$syn] }) }
        }
        $mk = {
            param($rowsBySet, $to, $cc, $scopeV, $ownerV, $who)
            [pscustomobject]@{ Tier = $tn; Tdef = $t; Sections = $secs; Rows = $rowsBySet; To = $to; Cc = $cc; Scope = $scopeV; Owner = $ownerV; Who = $who }
        }
        if ($tn -eq 'all') {
            $to = if ($t['toScope'] -and $recipients.ContainsKey([string]$t['toScope'])) { Get-MggValidAddress $recipients[[string]$t['toScope']] } else { Get-MggValidAddress $t['to'] }
            if ($to.Valid.Count -eq 0) { $st.Skipped++; $st.Reasons.Add("tier all has no valid recipient (to, or '$($t['toScope'])' in recipients.json)"); continue }
            $rbs = @{}; foreach ($sn in $setNames) { $rbs[$sn] = @($sets[$sn]) }
            $plan.Add((& $mk $rbs $to.Valid @() '' '' 'all')); $st.Planned++
            continue
        }
        $col = if ($tn -eq 'scope') { [string]$t['scopeColumn'] } else { [string]$t['groupBy'] }
        if ($tn -eq 'owner') {
            foreach ($tf in @($t['toFields']) + @($t['nameField'] | Where-Object { $_ })) { foreach ($sn in $setNames) { if ($sets[$sn].Count -gt 0 -and -not (Test-MggField $sets[$sn][0] ([string]$tf))) { throw "tier 'owner': result set '$sn' has no column '$tf'" } } }
        }
        foreach ($sn in $setNames) { if ($sets[$sn].Count -gt 0 -and -not (Test-MggField $sets[$sn][0] $col)) { throw "tier '$tn': result set '$sn' has no column '$col'" } }
        $ccCol = if ($tn -eq 'owner') { [string]$t['ccScopeColumn'] } else { '' }
        if ($ccCol) { foreach ($sn in $setNames) { if ($sets[$sn].Count -gt 0 -and -not (Test-MggField $sets[$sn][0] $ccCol)) { throw "tier 'owner': result set '$sn' has no column '$ccCol'" } } }
        $scopeFilterCol = if ($tn -eq 'scope') { $col } else { $ccCol }
        $keys = [System.Collections.Generic.List[string]]::new(); $seenK = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($sn in $setNames) { foreach ($r in $sets[$sn]) { $k = Get-MggText (Get-MggField $r $col); if ($seenK.Add($k)) { $keys.Add($k) } } }
        # the rows of each key, grouped once (in the order of the set): a filter of every row for every key took time with the square of the number of rows
        $byKey = @{}
        foreach ($sn in $setNames) {
            $g = @{}
            foreach ($r in $sets[$sn]) { $kk = (Get-MggText (Get-MggField $r $col)).ToLowerInvariant(); if (-not $g.ContainsKey($kk)) { $g[$kk] = [System.Collections.Generic.List[object]]::new() }; $g[$kk].Add($r) }
            $byKey[$sn] = $g
        }
        foreach ($k in ($keys | Sort-Object { $_ })) {
            $rbs = @{}
            foreach ($sn in $setNames) {
                $mine = $byKey[$sn][$k.ToLowerInvariant()]
                $rbs[$sn] = @(); if ($null -ne $mine) { $rbs[$sn] = @($mine | Where-Object { -not $Scope -or -not $scopeFilterCol -or (Get-MggText (Get-MggField $_ $scopeFilterCol)) -ieq $Scope }) }
            }
            $included = @(); $digestNow = $false
            if ($ledgerOn -and $k.Trim() -ne '' -and $setNames -contains [string]$ledger['resultSet']) {
                $ls = [string]$ledger['resultSet']
                $shown = @(foreach ($s2 in ($secs | Where-Object { [string]$_['resultSet'] -eq $ls })) { Select-MggSectionRow $s2 @($rbs[$ls]) })
                $sel = Select-MggLedgerRows -Rows $shown -Ledger $ledger -Existing $existing -FindingState $findingState -HeldPacks $heldPacks -Audience $tn -Recipient $k -Now $Now -Mode $Mode
                $rbs[$ls] = $sel.Rows; $included = $sel.Included
                if ($sel.Rows.Count -gt $digestOver -and $setNames -contains 'byrule') {      # a long list: counts per rule here, the worst ten and the full list attached
                    $rbs['byrule'] = @($sel.Rows | Group-Object { "$(Get-MggField $_ $lcp)|$(Get-MggField $_ $lcr)" } | ForEach-Object { [pscustomobject]@{ Pack = (Get-MggField $_.Group[0] $lcp); Rule = (Get-MggField $_.Group[0] $lcr); RuleTitle = (& $titleOf (Get-MggField $_.Group[0] $lcp) (Get-MggField $_.Group[0] $lcr)); Findings = $_.Count } })
                    $digestNow = $true
                }
            }
            $inSections = 0; foreach ($s2 in $secs) { $inSections += @(Select-MggSectionRow $s2 @($rbs[[string]$s2['resultSet']])).Count }
            if ($inSections -eq 0) { continue }       # nothing for this group in the sections of this tier
            if ($tn -eq 'scope') {
                if ($Scope -and $k -ine $Scope) { continue }
                if ($k.Trim() -eq '') { $st.Unscoped += $inSections; continue }       # rows with no scope value: one bucket, no mail, neither a skip nor a failure (the owner tier still sees them)
                $to = if ($k -ne '' -and $recipients.ContainsKey($k)) { Get-MggValidAddress $recipients[$k] } else { $null }
                if (-not $to -or $to.Valid.Count -eq 0) { $st.Skipped++; $st.Reasons.Add("scope '$k' has no valid recipients in recipients.json"); $st.Unresolved.Add([pscustomobject]@{ Kind = 'unit'; Who = $k; Rows = $inSections; Why = 'no valid address for this unit in recipients.json' }); continue }
                $pm = & $mk $rbs $to.Valid @() $k '' $k; $pm | Add-Member -NotePropertyName LedgerIncluded -NotePropertyValue $included; $pm | Add-Member -NotePropertyName LedgerRecipient -NotePropertyValue $k; $pm | Add-Member -NotePropertyName Digest -NotePropertyValue $digestNow
                $plan.Add($pm); $st.Planned++
            } else {
                $found = [System.Collections.Generic.List[object]]::new(); $nm = ''
                foreach ($sn in $setNames) { foreach ($r in $rbs[$sn]) {
                    foreach ($tf in @($t['toFields'])) { $found.Add((Get-MggField $r ([string]$tf))) }
                    if (-not $nm -and $t['nameField']) { $nm = Get-MggText (Get-MggField $r ([string]$t['nameField'])) }
                } }
                $to = Get-MggValidAddress $found.ToArray()
                if ($to.Valid.Count -eq 0) { $st.Skipped++; $st.Reasons.Add("group '$(Hide-MggAddress $k)' has no valid address in $(@($t['toFields']) -join ', ')"); $st.Unresolved.Add([pscustomobject]@{ Kind = 'person'; Who = $(if ($k.Trim()) { $k } else { '(no address on record)' }); Rows = $inSections; Why = 'no valid address in the data' }); continue }
                $cc = @()
                if ($ccCol) {
                    $sv = @($rbs.Values | ForEach-Object { $_ } | ForEach-Object { Get-MggText (Get-MggField $_ $ccCol) } | Select-Object -Unique)
                    $cc = @((Get-MggValidAddress @($sv | Where-Object { $_ -ne '' -and $recipients.ContainsKey($_) } | ForEach-Object { $recipients[$_] })).Valid | Where-Object { $to.Valid -notcontains $_ })
                }
                $pm = & $mk $rbs $to.Valid $cc '' $k $k; $pm | Add-Member -NotePropertyName OwnerName -NotePropertyValue $nm
                $pm | Add-Member -NotePropertyName LedgerIncluded -NotePropertyValue $included; $pm | Add-Member -NotePropertyName LedgerRecipient -NotePropertyValue $k; $pm | Add-Member -NotePropertyName Digest -NotePropertyValue $digestNow
                $plan.Add($pm); $st.Planned++
            }
        }
    }
    if ($Only -or $Limit -gt 0) {      # a preview: only the mails to one recipient (an address, a scope or an owner key) and/or the first N of each tier
        $kept = [System.Collections.Generic.List[object]]::new(); $perTier = @{}
        foreach ($m in $plan) {
            $ok = $true
            if ($Only) { $ok = (@(@($m.To) + @($m.Cc)) -contains $Only) -or ([string]$m.Scope -ieq $Only) -or ([string]$m.Owner -ieq $Only) -or (@(@($m.To) | Where-Object { $_ -ieq $Only }).Count -gt 0) }
            if ($ok -and $Limit -gt 0) { $perTier[$m.Tier] = 1 + [int]$perTier[$m.Tier]; if ($perTier[$m.Tier] -gt $Limit) { $ok = $false } }
            if ($ok) { $kept.Add($m) }
        }
        $plan.Clear(); foreach ($m in $kept) { $plan.Add($m) }
        foreach ($st in $tierStats.Values) { $st.Planned = @($plan | Where-Object Tier -eq $st.Tier).Count }
    }
    $result.Mails = $plan.Count
    # notify.maxMailsPerRun is a limit on DELIVERY (a run handed a sender). Building files to the outbox, or -WhatIf without a sender, sends nothing: it reports the count and proceeds.
    $delivering = [bool]$Sender
    $result.OverDeliveryLimit = ($plan.Count -gt [int]$cfg.maxMailsPerRun)
    if ($result.OverDeliveryLimit) {
        if ($delivering) { throw "this run would send $($plan.Count) mails; notify.maxMailsPerRun is $($cfg.maxMailsPerRun). Nothing was sent." }
        & $say 'INFO' 'notify' ([ordered]@{ name = $Name; action = 'over-delivery-limit'; mails = $plan.Count; limit = [int]$cfg.maxMailsPerRun; note = "this run builds $($plan.Count) mails, nothing is sent; with -Deliver notify.maxMailsPerRun ($($cfg.maxMailsPerRun)) would stop it before the first mail" })
    }

    # the sender (not made for -WhatIf, which writes and sends nothing)
    $send = $Sender
    if (-not $send -and -not $WhatIf) { if (-not $OutboxDir) { throw 'no outbox folder' }; $send = New-MggOutboxSender -Folder $OutboxDir }
    $tmpDir = $null
    try {
        $n = 0; $sentOk = [System.Collections.Generic.List[object]]::new()
        foreach ($m in $plan) {
            $n++; $st = $tierStats[$m.Tier]
            try {
                $tokens = @{}      # text tokens (encoded for the body, raw for the subject)
                $html = @{}
                $total = 0
                $sectionHtml = [System.Text.StringBuilder]::new()
                $attachWanted = [System.Collections.Generic.List[object]]::new()
                $sm = $def['showMoney']; $showMoney = if ($sm -and $sm.Contains($m.Tier)) { [bool]$sm[$m.Tier] } else { $m.Tier -ne 'owner' }
                $isDigest = ($m.PSObject.Properties['Digest'] -and $m.Digest -eq $true)
                foreach ($s0 in $m.Sections) {
                    $s = Get-MggMailSection -Section $s0 -ShowMoney $showMoney -Digest $isDigest -LedgerSet $(if ($ledgerOn) { [string]$ledger['resultSet'] } else { '' })
                    $rows = @(Select-MggSectionRow $s @($m.Rows[[string]$s['resultSet']]))
                    $over = if ($null -ne $s['attachIfOver']) { [int]$s['attachIfOver'] } else { $attachDefault }
                    $r = New-MggSection -Section $s -Rows $rows -AttachIfOver $over -AllowMailto $allowMailto -AllowedLinkHosts $allowedHosts
                    $u = ([string]$s['id']).ToUpperInvariant()
                    $html["SEC_$u"] = $r.Html; [void]$sectionHtml.Append($r.Html)
                    $tokens["SEC_${u}_COUNT"] = [string]$r.Count
                    foreach ($ak in $r.Aggregates.Keys) { $tokens["SEC_${u}_$ak"] = $r.Aggregates[$ak] }
                    $total += $r.Count
                    if ($r.Attach) { $attachWanted.Add(@{ Section = $s; Rows = $rows }) }
                }
                $who = if ($m.Tier -eq 'scope') { $m.Scope } elseif ($m.Tier -eq 'owner') { $m.Owner } else { '' }
                foreach ($k in $static.Keys) { $tokens[$k] = $static[$k] }
                $tokens['NAME'] = $Name; $tokens['DATE'] = $runDate; $tokens['TIER'] = $m.Tier; $tokens['AS_OF'] = $asOf
                $tokens['SCOPE'] = [string]$m.Scope; $tokens['OWNER'] = [string]$m.Owner; $tokens['TOTAL_ROWS'] = [string]$total
                $tokens['OWNER_NAME'] = if ($m.PSObject.Properties['OwnerName']) { [string]$m.OwnerName } else { '' }
                foreach ($k in $scalarTokens.Keys) { $tokens[$k] = $scalarTokens[$k] }
                $unres = @(); if ($m.Tier -eq 'all' -and $m.Tdef['listUnresolved'] -eq $true) { $unres = @($tierStats.Values | ForEach-Object { $_.Unresolved } | ForEach-Object { $_ }) }
                $tokens['UNRESOLVED_COUNT'] = [string]$unres.Count
                $html['UNRESOLVED'] = if ($unres.Count) { (New-MggSection -Section @{ heading = 'Nobody to write to'; countLabel = '{{COUNT}} recipients'; maxRows = 50; columns = @(@{ field = 'Who'; label = 'Unit or person' }, @{ field = 'Rows'; label = 'Rows'; format = 'number' }, @{ field = 'Why'; label = 'Why' }) } -Rows $unres -AttachIfOver 100000 -AllowMailto $false -AllowedLinkHosts @()).Html } else { '' }
                $subject = (Expand-MggTemplate ([string]$m.Tdef['subject']) $tokens $strict) -replace '[\r\n]+', ' '
                $subject = $subject.Trim()
                $tokens['SUBJECT'] = $subject
                $to = @($m.To); $cc = @($m.Cc)
                $banner = ''; $realTo = @()
                if ($test.Count) {
                    $realTo = @($to) + @($cc)
                    $banner = '<div class="mgg-banner"><b>TEST</b> - this mail would have gone to: ' + (ConvertTo-MggHtml ($to -join ', ')) + $(if ($cc.Count) { '; cc: ' + (ConvertTo-MggHtml ($cc -join ', ')) } else { '' }) + '</div>'
                    $to = @($test); $cc = @()
                }
                if ($to.Count -eq 0) { throw 'no valid recipient' }
                $bodyMap = [ordered]@{}
                foreach ($k in $tokens.Keys) { $bodyMap[$k] = ConvertTo-MggHtml $tokens[$k] }
                foreach ($k in $html.Keys) { $bodyMap[$k] = $html[$k] }
                $bodyMap['BODY_SECTIONS'] = $sectionHtml.ToString(); $bodyMap['THEME_CSS'] = $theme.Css; $bodyMap['BANNER'] = $banner
                $bodyMap['THEME_OPEN'] = $theme.Open; $bodyMap['THEME_CLOSE'] = $theme.Close
                $tpl = $template
                if ($banner -and $tpl -notmatch '\{\{BANNER\}\}') { $tpl = if ($tpl -match '<body\b[^>]*>') { [regex]::Replace($tpl, '(<body\b[^>]*>)', '$1{{BANNER}}', 'IgnoreCase') } else { '{{BANNER}}' + $tpl } }
                $tpl = Resolve-MggBlock $tpl $bodyMap
                $body = Expand-MggTemplate $tpl $bodyMap $strict

                $atts = @()
                if ($attachWanted.Count -and -not $WhatIf) {
                    if (-not $tmpDir) { $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ('mgg-notify-' + [guid]::NewGuid().ToString('N')); $null = New-Item -ItemType Directory -Path $tmpDir }
                    foreach ($aw in $attachWanted) {
                        $s = $aw.Section
                        $cols = if ($s['attachmentColumns']) { [string[]]@($s['attachmentColumns']) } elseif ($s['columns']) { [string[]]@($s['columns'] | ForEach-Object { $_['field'] }) } else { [string[]]@($aw.Rows[0].PSObject.Properties.Name) }
                        $nm = (ConvertTo-MggSlug $Name) + $(if ($who) { '-' + (ConvertTo-MggSlug $who) } else { '' }) + '-' + $Now.ToString('yyyyMMdd', $script:Inv) + $(if ($attachWanted.Count -gt 1) { '-' + (ConvertTo-MggSlug $s['id']) } else { '' }) + '.csv'
                        $p = Join-Path $tmpDir ("$n-" + $nm)
                        Write-MggCsv -Path $p -Columns $cols -Rows $aw.Rows
                        $atts += @{ Name = $nm; Path = $p }
                    }
                } elseif ($attachWanted.Count) { $atts = @($attachWanted | ForEach-Object { @{ Name = '(attachment)'; Path = $null } }) }
                if ($WhatIf) { $st.Sent++; & $say 'INFO' 'notify-mail' ([ordered]@{ name = $Name; tier = $m.Tier; to = ((@($to) | ForEach-Object { Hide-MggAddress $_ }) -join ','); subject = $subject; bytes = [Text.Encoding]::UTF8.GetByteCount($body); attachments = $atts.Count; rows = $total }); continue }
                & $send $to $cc $subject $body $atts @{ RowCount = $total; Definition = $Name; BuiltAt = $Now; RealTo = $realTo; Slug = ((ConvertTo-MggSlug $Name) + $(if ($who) { '-' + (ConvertTo-MggSlug $who) } else { '' })); Tier = $m.Tier; Subject = $subject }
                $st.Sent++; $sentOk.Add($m)
            } catch {
                $st.Failed++; $st.Reasons.Add((Hide-MggAddress ($_.Exception.Message -replace '\s+', ' ')))
            }
        }
    } finally {
        if ($tmpDir -and (Test-Path -LiteralPath $tmpDir)) { Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue }
    }
    # the notice ledger is written only when mails were really built or sent: never for -WhatIf, never for a preview (-Only, -Limit), never without a writable store
    if ($LedgerStore -and -not $WhatIf -and -not $Only -and $Limit -le 0 -and $sentOk.Count -gt 0) {
        $nowT = $Now.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $script:Inv)
        $notices = [System.Collections.Generic.List[object]]::new(); $stepped = [System.Collections.Generic.List[object]]::new(); $forget = [System.Collections.Generic.List[object]]::new()
        foreach ($m in $sentOk) {
            if ($m.PSObject.Properties['LedgerIncluded']) { foreach ($i in $m.LedgerIncluded) { $notices.Add([pscustomobject]@{ Audience = $i.Audience; Recipient = $i.Recipient; Pack = $i.Pack; Rule = $i.Rule; ObjectKey = $i.Key }) } }
            foreach ($er in @($m.Rows['escalated']) | Where-Object { $_ }) { foreach ($ek in @($er.EntryKeys) | Where-Object { $_ }) { if ($existing[$ek]) { $stepped.Add($existing[$ek]) } } }
        }
        foreach ($le in $existing.Values) {       # a finding the engine has closed starts over if it comes back: its notices are forgotten
            $fk = Get-MggLedgerKey '' '' $le.Pack $le.Rule $le.ObjectKey
            if ($stateKnown -and $findingState[$fk] -and [string]$findingState[$fk].State -eq 'Closed') { $forget.Add($le) }
        }
        try { Save-MggNotifyState -Store $LedgerStore -Definition $Name -NowUtc $nowT -Notices $notices.ToArray() -SteppedUp $stepped.ToArray() -Forget $forget.ToArray() -Run ([pscustomobject]@{ Mode = $Mode; Sender = $senderName; Mails = $sentOk.Count }) }
        catch { & $say 'ERROR' 'notify' ([ordered]@{ name = $Name; action = 'ledger-not-written'; error = (Hide-MggAddress $_.Exception.Message) }) }
    }
    foreach ($st in $tierStats.Values) {
        $data = [ordered]@{ name = $Name; tier = $st.Tier; sender = $senderName; whatIf = $(if ($WhatIf) { 'true' }); testRecipient = $(if ($test.Count) { (@($test | ForEach-Object { Hide-MggAddress $_ }) -join ',') })
                            planned = $st.Planned; skipped = $st.Skipped; failed = $st.Failed; unscoped = $(if ($st.Unscoped) { "$($st.Unscoped) rows" }) }
        $data[$(if ($delivering) { 'sent' } else { 'built' })] = $st.Sent      # "sent" only for a real delivery; the outbox is built, never sent
        if ($st.Reasons.Count) { $data['reasons'] = (@($st.Reasons | Select-Object -First 3) -join ' | ') }
        & $say $(if ($st.Failed) { 'ERROR' } elseif ($st.Skipped) { 'WARN' } else { 'INFO' }) 'notify' $data
    }
    $result.Tiers = @($tierStats.Values)
    $result
}

Export-ModuleMember -Function Invoke-MggNotification, Get-MggNotification, Test-MggNotifyDefinition, Expand-MggTemplate, Test-MggAddress, Get-MggValidAddress, Hide-MggAddress,
    New-MggSection, New-MggEml, ConvertTo-MggCsvCell, Write-MggCsv, New-MggOutboxSender, Get-MggTheme, Set-MggThemeOnTemplate,
    ConvertTo-MggStripe, Get-MggLinkUrl, Resolve-MggNotifySettings, Resolve-MggBlock, Test-MggTemplateBlock, Select-MggSectionRow, Get-MggThemeDecoration
