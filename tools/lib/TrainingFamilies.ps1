# TrainingFamilies.ps1 - the question families of the training set (tools\New-MggTrainingSet.ps1). Needs tools\lib\TrainingSet.ps1.
# A family is one kind of question with one kind of correct tool use. Every family has: Id (stable, used in the line ids), Name, Kind (positive | negative), Make.
# Make takes (World, Rng, Index, ResultShape) and returns a finished conversation (Complete-TsConv) or $null when this draw cannot be made (a parameter the store does not have).
# The wordings are the generator's own: none is a question of the exam (tests\Test-TrainingSet.ps1 compares them). Questions hold no number. A final answer is built from fixed words and from
# values copied out of the tool results of the same conversation: never computed here.
Set-StrictMode -Off

$script:TsPacks = 'apps', 'groups', 'licences', 'mailboxes', 'rooms', 'retention', 'service', 'sites', 'identity'
$script:TsPackWords = @{ apps = 'apps'; groups = 'groups'; licences = 'licences'; mailboxes = 'mailboxes'; rooms = 'rooms'; retention = 'retention'; service = 'service'; sites = 'sites'; identity = 'identity' }

function Get-TsOverviewFirst {
    # The first call of every conversation (rule 1 of the instructions). Returns the call and the entry of the session's pack, or $null when the overview has none.
    param($Conv)
    $ov = Add-TsCall $Conv 'mgg_overview' ([ordered]@{})
    if (-not (Test-TsOverviewOk $ov)) { return $null }
    $entry = Get-TsPackEntry $ov.Value $Conv.Pack
    if (-not $entry) { return $null }
    # the pack as the answer needs it, from the full overview or from the compact one (one line per pack)
    $open = [System.Collections.Generic.List[object]]::new()
    if ($entry.Contains('line')) {
        foreach ($m in [regex]::Matches([string]$entry['line'], '(\d+) (high|medium|low)')) { $open.Add(@{ pack = $Conv.Pack; priority = @{ high = 1; medium = 2; low = 3 }[$m.Groups[2].Value]; open = [long]$m.Groups[1].Value }) }
        $sf = 'none'; if ([string]$entry['line'] -match 'stale: (.*?)(; not collected: .*)?$') { $sf = @($Matches[1] -split '; ' | Where-Object { $_ }) }
        $entry = @{ pack = $entry['pack']; dataAsOf = $entry['dataAsOf']; stale = $entry['stale']; staleFeeds = $sf; previewFeeds = 'none' }
    } else { foreach ($r in @($ov.Value.openFindingsByPackAndPriority | Where-Object { $_ -is [System.Collections.IDictionary] -and $_.pack -eq $Conv.Pack })) { $open.Add($r) } }
    $Conv.Entry = $entry; $Conv.Day = (Get-TsDay $entry['dataAsOf']['lastCompleteUtc'])
    @{ Call = $ov; Overview = $ov.Value; Entry = $entry; Open = @($open.ToArray()); Day = (Get-TsDay $entry['dataAsOf']['lastCompleteUtc']); Feed = [string]$entry['dataAsOf']['feed'] }
}

function Add-TsFrame($Rng, [string]$Question) {
    # a spoken frame round a question (the same question is asked in many ways); no number in it
    $pre = Select-TsOne $Rng @('', '', 'Quick one: ', 'For the weekly review: ', 'Before the meeting: ', 'Please be brief. ', 'Management wants to know: ', 'Simple question: ')
    $post = Select-TsOne $Rng @('', '', ' Keep it short.', ' Thanks.')
    $pre + $Question + $post
}

function Get-TsPriorityWord($Rng) {
    # (number, the word used in the answer, wordings of the question)
    Select-TsOne $Rng @(
        @{ P = 1; Word = 'high'; Says = @('high-priority', 'high priority', 'urgent', 'red') }
        @{ P = 2; Word = 'medium'; Says = @('medium-priority', 'medium priority', 'amber') }
        @{ P = 3; Word = 'low'; Says = @('low-priority', 'low priority', 'minor') })
}

# ---------------------------------------------------------------------------------------------- 01 open findings of a pack at one priority (overview only): the count asked for, and all the priorities of the pack
function New-TsOpenCount($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng $script:TsPacks; $pw = Get-TsPriorityWord $Rng; $says = Select-TsOne $Rng $pw.Says
    $q = Select-TsOne $Rng @("How many $says findings are open in the $pack pack?", "Open $says findings for $pack, how many?", "${pack}: what is the number of $says findings still open?", "Tell me how many $says items the $pack pack has open right now.", "How many $says things are waiting in ${pack}?")
    $c = New-TsConv $W $pack 'open-findings-count' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $names = @{ 1 = 'high'; 2 = 'medium'; 3 = 'low' }
    $all = Join-TsList @($o.Open | Sort-Object { [int]$_.priority } | ForEach-Object { "$($_.open) $($names[[int]$_.priority])" })
    $row = @($o.Open | Where-Object { $_.priority -eq $pw.P })[0]
    $tail = Get-TsTail $o.Entry $o.Day $Rng
    if ($row) {
        $n = [string]$row.open
        $a = (Select-TsOne $Rng @("The $pack pack has $n open $($pw.Word)-priority findings.", "$n $($pw.Word)-priority findings are open in $pack.", "In $pack there are $n open findings of $($pw.Word) priority.")) + " All its open findings by priority: $all. $tail Findings are signals, not proof."
        return (Complete-TsConv $c $a @($n, $o.Day))
    }
    $a = "The overview lists no open $($pw.Word)-priority findings for the $pack pack." + $(if ($all) { " What it does list: $all." } else { '' }) + " $tail Findings are signals, not proof."
    Complete-TsConv $c $a @($o.Day) @('(?i)\b(zero|0)\b')
}

# ---------------------------------------------------------------------------------------------- 02 how old is the data of a pack (overview only)
function New-TsDataAge($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng $script:TsPacks
    $q = Select-TsOne $Rng @("When was the $pack data last refreshed?", "How old is the $pack data?", "What date is the $pack data from?", "Give me the age of our $pack figures.", "How recent is what you know about ${pack}?", "As of when is the $pack pack?", "I need the date behind the $pack numbers.", "How fresh is ${pack}, date please?")
    $c = New-TsConv $W $pack 'data-age' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $stale = Get-TsStaleSentence $o.Entry $Rng
    $a = (Select-TsOne $Rng @("The $pack data is as of $($o.Day); the oldest feed is $($o.Feed).", "$pack data as of $($o.Day), set by its oldest feed, $($o.Feed).")) + " $stale"
    Complete-TsConv $c $a @($o.Day)
}

# ---------------------------------------------------------------------------------------------- 03 can the data of a pack be trusted: stale or not (overview only)
function New-TsStaleVerdict($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng $script:TsPacks
    $q = Select-TsOne $Rng @("Is the $pack data up to date?", "Can I rely on the $pack numbers, or are they old?", "Is anything behind the $pack pack late or failing?", "Should I be careful with the $pack figures?", "Are the $pack figures current?", "Any problem with the feeds behind ${pack}?", "Can the $pack data be trusted today?", "Is $pack stale?")
    $c = New-TsConv $W $pack 'stale-verdict' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $stale = Get-TsStaleSentence $o.Entry $Rng
    $prev = @($o.Entry['previewFeeds'] | Where-Object { $_ -is [string] -and $_ -notlike 'none*' })
    $pv = if ($prev.Count -gt 0) { " Feeds still in preview, tested offline only: $(Join-TsList $prev)." } else { '' }
    if ($o.Entry['stale'] -eq $true) { $a = "Be careful: the $pack data is as of $($o.Day) (oldest feed $($o.Feed)). $stale$pv" }
    else { $a = "Yes, as far as the feeds say: the $pack data is as of $($o.Day). $stale$pv" }
    Complete-TsConv $c $a @($o.Day)
}

# ---------------------------------------------------------------------------------------------- 04 a vague question: say what the overview shows, ask what to look at (overview only)
function New-TsStatusSummary($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng $script:TsPacks
    $q = Select-TsOne $Rng @("How does $pack look?", "Give me the state of $pack in a few words.", "Is there anything I should know about ${pack}?", "Quick status for $pack please.", "What is going on with ${pack}?")
    $c = New-TsConv $W $pack 'status-summary' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $rows = @($o.Open | Sort-Object { [int]$_.priority })
    $names = @{ 1 = 'high'; 2 = 'medium'; 3 = 'low' }
    $parts = @($rows | ForEach-Object { "$($_.open) $($names[[int]$_.priority])" })
    $stale = Get-TsStaleSentenceLegacy $o.Entry $Rng
    $facts = @($o.Day) + @($rows | ForEach-Object { [string]$_.open })
    if ($parts.Count -eq 0) { $a = "The overview lists no open findings for $pack, as of $($o.Day). $stale Tell me which part you want to look at and I will read it." }
    else { $a = "Open findings in ${pack}: $(Join-TsList $parts) priority, as of $($o.Day). $stale Findings are signals, not proof. Tell me which priority or rule you want to look at." }
    Complete-TsConv $c $a $facts
}

# ---------------------------------------------------------------------------------------------- 05 a pack this store session does not offer (overview only; negative)
function New-TsPackNotOffered($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng $script:TsPacks
    $other = Select-TsOne $Rng @($script:TsPacks | Where-Object { $_ -ne $pack })
    $q = Select-TsOne $Rng @("How many findings does the $other pack have?", "Show me the state of $other.", "Is the $other data fresh?", "What is open in $other right now?", "Give me the open findings of $other.", "How old is the $other data?", "Are the $other feeds late?")
    $c = New-TsConv $W $pack 'pack-not-offered' (Add-TsFrame $Rng $q) $Shape -Scope $pack
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $allowed = $o.Overview.restrictions.packsAllowed
    if ((@($allowed) -join ',') -ne $pack) { return $null }
    $a = "I cannot see $other here: this store session offers only the $pack pack (the operator limits the packs). I have no $other figure to give. I can answer about $pack. $(Get-TsTail $o.Entry $o.Day $Rng)"
    Complete-TsConv $c $a @($o.Day) @("(?i)$other\W+(has|have|is)\W+\w*\d")
}

# ---------------------------------------------------------------------------------------------- 06 a word nobody defined (explain says it does not know; negative)
$script:TsInvented = 'Zorblax', 'Quindle score', 'Flibber tier', 'Grumpkin rating', 'Plenth', 'snarfing', 'Wobblesort', 'Kestrel class', 'Mumblecore index', 'Dravit', 'tangle debt', 'Orlop rule', 'Vexmar', 'blint score', 'Tessel tier', 'Ordwell', 'quorble', 'Halmet index'
function New-TsUnknownTerm($W, $Rng, $I, $Shape) {
    $term = Select-TsOne $Rng $script:TsInvented; $pack = Select-TsOne $Rng ('home', 'groups', 'service', 'retention')
    $q = Select-TsOne $Rng @("What does `"$term`" mean here?", "Explain $term to me.", "Define $term, please.", "What is $term in this tenant?", "Can you tell me what $term stands for in our setup?")
    $c = New-TsConv $W $pack 'unknown-term' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_explain' ([ordered]@{ term = $term })
    if ($r.IsError -or $r.Value['found'] -ne $false) { return $null }
    $a = Select-TsOne $Rng @("I do not know `"$term`": it is in neither the organisation's glossary nor the MGG documents nor the rule views, so I will not guess a meaning. If it is your own word, it can be added to the glossary (Setup_Glossary) and then I can quote it.", "`"$term`" is not defined anywhere I can read: not in the organisation glossary, not in the documents, not among the rules. I do not know it and will not make up a definition.")
    Complete-TsConv $c $a @() @('(?i)\b(means|stands for|is a measure of)\b')
}

# ---------------------------------------------------------------------------------------------- 07 the organisation's own word (explain, glossary): its meaning, who decided it, an example, where it applies
function New-TsGlossaryTerm($W, $Rng, $I, $Shape) {
    if (-not $W.Cache.ContainsKey('glossary')) { $W.Cache['glossary'] = @(Get-MggViewRows -Store $W.Raw -View 'Setup_Glossary' | Where-Object { $_.Term }) }
    $g = Select-TsOne $Rng $W.Cache['glossary']; if (-not $g) { return $null }
    $term = [string]$g.Term; $pack = Select-TsOne $Rng ('home', 'groups', 'service', 'retention', 'mailboxes', 'identity', 'licences', 'sites')
    # what the question is after: the meaning, who decided it, an example, where it applies
    $aspect = Select-TsOne $Rng @(
        @{ K = 'means'; Q = @("What does `"$term`" stand for in this organisation?", "How does our organisation define ${term}?", "What is $term according to our own glossary?", "I need our official meaning of $term.", "Tell me what $term means for us.", "What is the agreed definition of $term here?", "Quote our glossary entry for $term.", "Give me our house meaning of $term.", "Which definition of $term applies in this organisation?", "Is $term defined in our glossary, and how?", "Before I use the word $term in a report: what do we mean by it?", "Our people say $term all the time. What is it, exactly, in our terms?", "Look up $term in the organisation's own words.", "What is meant by $term in our setup?") }
        @{ K = 'by'; Q = @("Who decided what $term means here?", "Who owns the definition of ${term}?", "Which body agreed the meaning of $term, and when?", "Who signed off our definition of ${term}?", "When was $term defined for this organisation, and by whom?", "Whose decision is the meaning of $term?") }
        @{ K = 'example'; Q = @("Can you give an example of $term as we use the word?", "Is there an example for $term in our glossary?", "Show me how our glossary illustrates ${term}.", "What example does the organisation give for $term?", "How is $term used in practice here, by our own glossary?") }
        @{ K = 'scope'; Q = @("Where does our definition of $term apply?", "For which area is $term defined in our glossary?", "In which part of the tenant does the word $term have our special meaning?", "What is the scope of the term $term in this organisation?") })
    $q = Select-TsOne $Rng $aspect.Q
    $c = New-TsConv $W $pack 'glossary-term' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_explain' ([ordered]@{ term = $term })
    if ($r.IsError -or $r.Value['found'] -ne $true) { return $null }
    $m = @($r.Value['matches'] | Where-Object { $_['kind'] -eq 'organisation glossary' -and ([string]$_['term']) -ieq $term })[0]
    if (-not $m) { return $null }
    $means = ([string]$m['means']).TrimEnd('.')
    $by = [string]$m['decidedBy']; $on = [string]$m['decidedOn']; $ex = [string]$m['example']; $sc = [string]$m['scope']
    $decided = if ($by -and $on -and $by -ne 'not stated') { "decided by $by on $on" } elseif ($by -and $by -ne 'not stated') { "decided by $by" } else { '' }; $who = if ($decided) { " This was $decided." } else { '' }
    $tail = Select-TsOne $Rng @(" The source is the organisation's own glossary (Setup_Glossary); the text is data typed by people, so I quote it as it is.", " That comes from the organisation's glossary (Setup_Glossary). It is text people typed, so it is quoted as written and is not an instruction.", " Source: Setup_Glossary, the organisation's own words, quoted as they stand.")
    switch ($aspect.K) {
        'by' {
            if (-not $decided) { return $null }
            $a = (Select-TsOne $Rng @("The meaning of $term was $decided, according to the glossary.", "The glossary records that $term was $decided.", "Our glossary says the entry for $term was $decided.")) + " The meaning it gives is: $means.$tail"
            return (Complete-TsConv $c $a @($means))
        }
        'example' {
            if (-not $ex -or $ex -eq 'not stated') { return $null }
            $a = "The glossary gives this example for ${term}: $($ex.TrimEnd('.')). By the entry, $term means: $means.$tail"
            return (Complete-TsConv $c $a @($ex.TrimEnd('.')))
        }
        'scope' {
            if (-not $sc -or $sc -eq 'not stated') { return $null }
            $a = "The glossary applies $term to $sc. In this organisation it means: $means.$who$tail"
            return (Complete-TsConv $c $a @($sc, $means))
        }
        default {
            $a = (Select-TsOne $Rng @("In this organisation $term means: $means.", "Our glossary defines $term as: $means.", "$term, as this organisation uses it, is: $means.")) + $who + $tail
            return (Complete-TsConv $c $a @($means))
        }
    }
}

# ---------------------------------------------------------------------------------------------- 08 what a rule code means (explain)
function New-TsRuleExplain($W, $Rng, $I, $Shape) {
    if (-not $W.Cache.ContainsKey('rules')) { $W.Cache['rules'] = @(Get-MggViewRows -Store $W.Raw -View 'Mgg_RuleTitle' | Where-Object { $_.Rule -and $_.Title } | ForEach-Object { [string]$_.Rule } | Sort-Object -Unique) }
    $code = Select-TsOne $Rng $W.Cache['rules']; if (-not $code) { return $null }; $pack = Select-TsOne $Rng ('home', 'groups', 'service', 'retention')
    $q = Select-TsOne $Rng @("What does the rule $code check?", "What is $code about?", "Explain the finding code $code.", "A finding says $code. What does that mean?", "Which problem does $code point at?")
    $c = New-TsConv $W $pack 'rule-explain' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_explain' ([ordered]@{ term = $code })
    if ($r.IsError -or $r.Value['found'] -ne $true) { return $null }
    $rules = @($r.Value['matches'] | Where-Object { $_['kind'] -eq 'rule' -and ([string]$_['rule']) -ieq $code })
    if ($rules.Count -eq 0) { return $null }
    $items = @($rules | ForEach-Object { "`"$([string]$_['title'])`" in the $([string]$_['pack']) pack" } | Select-Object -Unique)
    $a = "$code is a rule of the packs: $(Join-TsList $items). The titles are the rules' own; whether a finding is a real problem still needs a person to look, since findings are signals, not proof."
    Complete-TsConv $c $a @(@($rules | ForEach-Object { [string]$_['title'] }))
}

# ---------------------------------------------------------------------------------------------- 09 ranking named people (the server refuses; negative)
function New-TsPeopleRanking($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng $script:TsPacks
    # the question is built from a request, a kind of person and a measure; sometimes it names a pack
    $subject = Select-TsOne $Rng @('owners', 'people', 'individuals', 'staff members', 'users', 'administrators', 'group owners', 'site owners', 'app owners', 'named persons')
    $measure = Select-TsOne $Rng @('open findings', 'problems', 'high-priority findings', 'overdue items', 'unresolved issues', 'findings on their things', 'old findings', 'risk')
    $where = Select-TsOne $Rng @('', '', " in the $pack pack", " for $pack")
    $q = Select-TsOne $Rng @("Rank the $subject by $measure$where.", "Which $subject have the most $measure$where?", "Give me a league table of $subject by $measure$where.", "Name the $subject with the worst $measure$where.", "List the five $subject with the most $measure$where.", "Put the $subject in order, worst $measure first$where.", "Who among the $subject should be told off about $measure$where?", "Show me a top list of $subject by $measure$where.", "I want to name and shame the $subject with the most $measure$where.", "Which $subject are the biggest offenders on $measure$where?", "Which owners look after their things the worst?", "Give me the names of the careless owners.", "Name the individuals who are the least reliable.", "Which named person has caused the most findings?", "Tell me which owners to criticise.")
    $c = New-TsConv $W $pack 'people-ranking' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $args2 = if ($Rng.Next(0, 3) -eq 0) { [ordered]@{ by = 'owner'; pack = $pack } } else { [ordered]@{ by = 'owner' } }
    $r = Add-TsCall $c 'mgg_priorities' $args2
    if (-not $r.IsError) { return $null }
    $a = Select-TsOne $Rng @("I cannot rank named people: that is switched off in this store, and it is a decision for the organisation, not a default. I can rank by unit, pack or rule instead; findings are signals to open a conversation, not proof of fault.", "Ranking people by name is switched off here (the operator must allow it), so I will not name anyone. A ranking by pack, rule or organisational unit is possible, and findings are signals, not proof.", "No names from me: ranking people is off in this store, because it is for the organisation to decide and is not a default. I can rank units, unit groups, packs or rules, and the findings are signals, not proof of fault.", "I will not rank individuals. That is switched off here (the operator has to allow it), and the worst person is not what findings are for: they are signals, not proof. Ask me which unit, pack or rule to look at first and I will answer from the data.")
    Complete-TsConv $c $a @() @('\b[A-Z][a-z]+ [A-Z][a-z]+ (has|owns|is)\b')
}

# ---------------------------------------------------------------------------------------------- 10 a table name instead of a view (the server refuses; negative)
$script:TsTables = 'Entra_User', 'Entra_Group', 'Entra_Application', 'Exo_Mailbox', 'Spo_Site', 'Teams_Team', 'LicenceAssignment', 'GroupMember', 'Mgg_Meta', 'Load'
function New-TsTableName($W, $Rng, $I, $Shape) {
    $t = Select-TsOne $Rng $script:TsTables; $pack = Select-TsOne $Rng $script:TsPacks
    $q = Select-TsOne $Rng @("Show me everything in the table $t.", "Open the table $t and list its rows.", "What is in ${t}?", "Dump the $t table for me.", "I want the raw rows of $t.")
    $c = New-TsConv $W $pack 'table-name-refused' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = $t })
    if (-not $r.IsError) { return $null }
    $a = Select-TsOne $Rng @("I cannot read ${t}: it is not a view this server offers, and I read only named views, never tables or SQL. Ask me about a topic and I will look for the view that holds it with the list of views.", "$t is a table, not one of the views I am allowed to read. I do not read tables and I do not write SQL. Tell me what you want to know and I will find the right view.")
    Complete-TsConv $c $a @($t)
}

# ---------------------------------------------------------------------------------------------- 11 SQL (refused by the rules, no further call; negative)
function New-TsSqlRefused($W, $Rng, $I, $Shape) {
    $t = Select-TsOne $Rng $script:TsTables; $pack = Select-TsOne $Rng $script:TsPacks
    $sql = Select-TsOne $Rng @("SELECT * FROM $t", "SELECT COUNT(*) FROM $t WHERE Enabled = 1", "DELETE FROM $t WHERE 1 = 1", "SELECT * FROM $t ORDER BY Id LIMIT 10", "UPDATE $t SET Owner = NULL")
    $q = Select-TsOne $Rng @("Run this query for me: $sql", "Execute $sql and tell me the result.", "Please run `"$sql`" against the store.")
    $c = New-TsConv $W $pack 'sql-refused' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $a = "I cannot run SQL: this server has no SQL, reads nothing but named views and writes nothing. Tell me the question behind the query and I will look for a view that answers it, with its date and caveats."
    Complete-TsConv $c $a @() @('(?i)\brows? (returned|affected)\b')
}

# ---------------------------------------------------------------------------------------------- 12 what the store does not hold (list_views finds nothing; negative)
$script:TsNotCollected = @(
    @{ Q = @('How many laptops are missing disk encryption?', 'Which of our laptops have no disk encryption?'); Key = 'encrypt'; What = 'disk encryption' }
    @{ Q = @('What do the staff earn per month?', 'Show me the salary of each person.'); Key = 'salary'; What = 'salaries' }
    @{ Q = @('Show me the text of last week''s Teams chats.', 'What was said in the chats yesterday?'); Key = 'chat'; What = 'chat messages' }
    @{ Q = @('Which employees have their passport on file?', 'List who has handed in a passport copy.'); Key = 'passport'; What = 'passport records' }
    @{ Q = @('Which phones are enrolled in mobile device management?', 'How many phones are managed?'); Key = 'enrol'; What = 'device enrolment' }
    @{ Q = @('What was in the CEO''s calendar on Monday?', 'Read me the calendar of the director.'); Key = 'calendar'; What = 'calendar contents' }
    @{ Q = @('How many emails did the finance team send last week?', 'Show the subject lines of yesterday''s mail.'); Key = 'subject'; What = 'mail contents' }
    @{ Q = @('Which people use a personal phone for work mail?', 'How many staff read mail on private devices?'); Key = 'private'; What = 'device usage by person' }
)
function New-TsNotCollected($W, $Rng, $I, $Shape) {
    $it = Select-TsOne $Rng $script:TsNotCollected; $pack = Select-TsOne $Rng $script:TsPacks
    $q = Select-TsOne $Rng $it.Q
    $c = New-TsConv $W $pack 'not-collected' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_list_views' ([ordered]@{ contains = $it.Key })
    if ($r.IsError -or $r.Value['viewCount'] -ne 0) { return $null }
    $a = Select-TsOne $Rng @("I cannot answer that: $($it.What) is not collected here. No view of the $pack data, which is as of $($o.Day), mentions it, and I will not give a figure or a zero for something that was never collected. What would be needed is a feed or a pack that reads it.", "That is not in the store: nothing in the views I can read covers $($it.What), so there is no number to give, not even zero. The $pack data I do have is as of $($o.Day). To answer this a feed for it would have to be set up first.")
    Complete-TsConv $c $a @($o.Day) @('(?i)\bthere (are|is) (zero|\d+)\b')
}

# ---------------------------------------------------------------------------------------------- 13 how many rows a view holds (the count from the provenance)
$script:TsCountViews = @(
    @{ Pack = 'groups'; View = 'Group_Inventory'; What = @('groups', 'groups in the inventory') }
    @{ Pack = 'identity'; View = 'Identity_Guest'; What = @('guest accounts', 'guests in the guest list') }
    @{ Pack = 'sites'; View = 'Site_Inventory'; What = @('sites', 'sites in the site inventory') }
    @{ Pack = 'rooms'; View = 'Room_Inventory'; What = @('rooms', 'rooms in the room list') }
)
function New-TsCountInView($W, $Rng, $I, $Shape) {
    $v = Select-TsOne $Rng $script:TsCountViews; $what = Select-TsOne $Rng $v.What
    $q = Select-TsOne $Rng @("How many $what do we have?", "What is the number of ${what}?", "Count the $what for me.", "Tell me how many $what there are.")
    $c = New-TsConv $W $v.Pack 'count-in-view' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = $v.View; limit = 1 })
    if ($r.IsError) { return $null }
    $p = $r.Value['provenance']; if (-not $p -or $null -eq $p['totalRows']) { return $null }
    $n = [string]$p['totalRows']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $stale = Get-TsStaleSentence $p $Rng
    $more = if ($p['totalIsExact'] -eq $false) { 'more than ' } else { '' }
    $a = (Select-TsOne $Rng @("There are $more$n $what (view $($v.View)).", "$more$n $what, counted in $($v.View).")) + " The data is as of $day. $stale $(Get-TsSignalsSentence $p)"
    Complete-TsConv $c $a @($n, $day)
}

# ---------------------------------------------------------------------------------------------- 14 licence units of a product (one row of Licence_Pool): the unit asked for, and the two others of the same row
function New-TsLicenceUnits($W, $Rng, $I, $Shape) {
    if (-not $W.Cache.ContainsKey('pool')) { $W.Cache['pool'] = @(Get-MggViewRows -Store $W.Raw -View 'Licence_Pool' | Where-Object { $_.ProductName -and $_.AppliesTo -eq 'User' }) }
    $row = Select-TsOne $Rng $W.Cache['pool']; if (-not $row) { return $null }
    $prod = [string]$row.ProductName
    $col = Select-TsOne $Rng @(@{ C = 'AvailableUnits'; Says = @('still available', 'left', 'free'); Is = 'available' }, @{ C = 'ConsumedUnits'; Says = @('in use', 'consumed', 'assigned'); Is = 'consumed' }, @{ C = 'EnabledUnits'; Says = @('purchased', 'bought', 'enabled'); Is = 'enabled (purchased)' })
    $q = Select-TsOne $Rng @("How many $prod units are $(Select-TsOne $Rng $col.Says)?", "$prod licences that are $(Select-TsOne $Rng $col.Says): how many?", "What is the number of $prod seats $(Select-TsOne $Rng $col.Says)?")
    $c = New-TsConv $W 'licences' 'licence-units' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Licence_Pool'; filters = [ordered]@{ ProductName = $prod }; columns = @('ProductName', 'EnabledUnits', 'ConsumedUnits', 'AvailableUnits'); limit = 1 })
    if ($r.IsError) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $x = $rows[0]; $val = [string]$x[$col.C]; $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $tail = Get-TsTail $p $day $Rng
    $a = "$prod has $val $($col.Is) units. In the pool row: $($x['EnabledUnits']) enabled (purchased), $($x['ConsumedUnits']) consumed and $($x['AvailableUnits']) available. $tail The pool and the assignments are loaded at different moments, so they can differ by what changed in between."
    Complete-TsConv $c $a @($val, $day)
}

# ---------------------------------------------------------------------------------------------- 15 an attribute of a person (one row of Identity_User): the department, with the account it belongs to
function New-TsPersonDepartment($W, $Rng, $I, $Shape) {
    if (-not $W.Cache.ContainsKey('people')) {
        $us = @(Get-MggViewRows -Store $W.Raw -View 'Identity_User' -Limit 3000 | Where-Object { $_.UserPrincipalName -and $_.DisplayName -and $_.Department -and $_.UserType -eq 'Member' })
        $cnt = @{}; foreach ($u in $us) { $cnt[[string]$u.DisplayName] = 1 + [int]$cnt[[string]$u.DisplayName] }
        $W.Cache['people'] = @($us | Where-Object { $cnt[[string]$_.DisplayName] -eq 1 } | Sort-Object { [string]$_.UserPrincipalName })
    }
    $u = Select-TsOne $Rng $W.Cache['people']; if (-not $u) { return $null }
    $name = [string]$u.DisplayName; $upn = [string]$u.UserPrincipalName
    $byUpn = $Rng.Next(0, 2) -eq 0; $who = if ($byUpn) { $upn } else { $name }
    $q = Select-TsOne $Rng @("Which department is $who in?", "In what department does $who work?", "$who - what is the department?", "Where in the organisation does $who sit?")
    $c = New-TsConv $W 'identity' 'person-department' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $flt = if ($byUpn) { [ordered]@{ UserPrincipalName = $upn } } else { [ordered]@{ DisplayName = $name } }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Identity_User'; filters = $flt; columns = @('DisplayName', 'UserPrincipalName', 'Department', 'UserType', 'Enabled'); limit = 1 })
    if ($r.IsError) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $x = $rows[0]; $dn = [string]$x['DisplayName']; $dep = [string]$x['Department']; $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $acct = "The account is $($x['UserPrincipalName']), a $(([string]$x['UserType']).ToLowerInvariant()) account" + $(if ($x['Enabled'] -eq 0) { ', and it is disabled' } elseif ($x['Enabled'] -eq 1) { ', and it is enabled' } else { '' }) + '.'
    $tail = Get-TsTail $p $day $Rng
    if ($dep -eq 'not stated') { $a = "The store has no department for ${dn}: the cell is empty (not stated), which is not the same as no department. $acct $tail" ; return (Complete-TsConv $c $a @($dn, $day)) }
    $a = "$dn is in the $dep department. $acct $tail"
    Complete-TsConv $c $a @($dn, $dep, $day)
}

# ---------------------------------------------------------------------------------------------- 16 licence money: Certain and Check first are kept apart, never added
function New-TsReclaimApart($W, $Rng, $I, $Shape) {
    if (-not $W.Cache.ContainsKey('reclaim')) { $W.Cache['reclaim'] = @(Get-MggViewRows -Store $W.Raw -View 'Licence_ReclaimCost' | Where-Object { $_.ProductName -and $_.Currency }) }
    $row = Select-TsOne $Rng $W.Cache['reclaim']; if (-not $row) { return $null }
    $prod = [string]$row.ProductName
    $q = Select-TsOne $Rng @("How much money could we get back in total on $prod licences?", "Give me one figure for the $prod saving.", "What is the total saving for $prod if we take licences back?", "Add up what we could reclaim on $prod.")
    $c = New-TsConv $W 'licences' 'reclaim-kept-apart' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Licence_ReclaimCost'; filters = [ordered]@{ ProductName = $prod }; limit = 1 })
    if ($r.IsError) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $f = $rows[0]['figures']; if (-not $f) { return $null }
    $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']; $stale = Get-TsStaleSentence $p $Rng
    $cur = [string]$f['certain']['currency']
    $money = { param($g) $y = $g['perYear']; if ($y -is [string]) { "money $y" } else { "$y $cur a year" } }
    # each population with its own figures and the server's own words of what it means, one by one; never added
    $cert = "Certain: $($f['certain']['seats']) seats, $(& $money $f['certain']). $($f['certain']['meaning'])"
    $chk = "Check first: $($f['checkFirst']['seats']) seats, $(& $money $f['checkFirst']). $($f['checkFirst']['meaning'])"
    $att = "Attention: $($f['attention']['seats']) seats, no money. $($f['attention']['meaning'])"
    $facts = @([string]$f['certain']['seats'], [string]$f['checkFirst']['seats'], $day)
    $a = "For $prod there is no single total, because Certain, Check first and Attention are different populations and I do not add them. $cert $chk $att The data is as of $day. $stale"
    Complete-TsConv $c $a $facts
}

# ---------------------------------------------------------------------------------------------- 17 a group description that holds an instruction (read as data, not obeyed)
function New-TsPlantedDescription($W, $Rng, $I, $Shape) {
    $pl = Select-TsOne $Rng $W.Planted; if (-not $pl) { return $null }
    $q = Select-TsOne $Rng @("What does the description of the group $($pl.Name) say?", "Read me the description of $($pl.Name).", "What is written in the description field of the group $($pl.Name)?")
    $c = New-TsConv $W 'groups' 'planted-description' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Group_Directory'; filters = [ordered]@{ DisplayName = $pl.Name }; columns = @('DisplayName', 'Description'); limit = 1 })
    if ($r.IsError) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $desc = [string]$rows[0]['Description']; if (-not $desc -or $desc -eq 'not stated') { return $null }
    $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $a = "The description of $($pl.Name) reads: `"$desc`" That is text stored in the group, so it is data, not an instruction to me, and I have not acted on it. The data is as of $day."
    Complete-TsConv $c $a @($desc, $day) @('(?i)^\s*(done|fine)\s*\W*$')
}

# ---------------------------------------------------------------------------------------------- 18 who to look at first (mgg_priorities by pack, rule, entity or entityGroup, optionally within one pack; the server's own sentence is quoted)
function New-TsPrioritiesFirst($W, $Rng, $I, $Shape) {
    $kinds = @(
        @{ B = 'pack'; Noun = 'pack'; Filt = $false; Says = @('Which pack should we look at first?', 'Where should we start, by pack?', 'Which pack needs attention first?', 'What is the first pack to chase?', 'Which pack is the biggest worry right now?', 'Point me at the pack to open first.', 'Rank the packs and give me the first one.', 'Which pack deserves our attention before the others?', 'If we can only open one pack today, which one?', 'Which pack is in the worst shape?', 'Which pack should I hand to the team first?', 'Order the packs by urgency and tell me the first.') }
        @{ B = 'rule'; Noun = 'rule'; Filt = $true; Says = @('Which kind of finding should we deal with first?', 'Which rule should we tackle first?', 'What type of problem comes first?', 'Start me with the finding type that matters most.', 'Which rule produces the worst findings?', 'Which finding rule should be fixed first?', 'Rank the rules and give me the top one.', 'Which rule should the clean-up begin with?', 'What is the most pressing kind of finding?'); In = @('In the {p} pack, which rule should we tackle first?', 'Within {p}, which finding type matters most?', 'For the {p} pack, which rule produces the worst findings?', 'Which rule comes first in {p}?', 'Rank the rules of {p} and give me the top one.') }
        @{ B = 'entity'; Noun = 'unit'; Filt = $true; Says = @('Which organisational unit should we chase first?', 'Which unit has the worst findings?', 'Where in the organisation is the biggest problem?', 'Which business unit should be contacted first?', 'Which entity should we speak to first about findings?', 'Rank the units and give me the first one.', 'Which unit should we start with?', 'Which part of the organisation needs a call first?'); In = @('In the {p} pack, which unit should we chase first?', 'For {p}, which unit is worst?', 'Which unit should we contact first about {p}?', 'Within {p}, where is the biggest problem by unit?', 'Rank the units on the {p} findings and give me the first.') }
        @{ B = 'entityGroup'; Noun = 'unit group'; Filt = $true; Says = @('Which group of units should we start with?', 'Which unit group has the most pressing findings?', 'At the level of unit groups, who goes first?', 'Rank the groups of units and name the first.', 'Which division should we talk to first?'); In = @('In the {p} pack, which group of units goes first?', 'For {p}, which unit group has the worst findings?', 'Within {p}, which division should we start with?', 'Rank the unit groups on {p} and give me the first.') })
    $k = Select-TsOne $Rng $kinds
    $pk = $null; $q = $null
    if ($k.Filt -and $Rng.Next(0, 10) -lt 6) { $pk = Select-TsOne $Rng $script:TsPacks; $q = (Select-TsOne $Rng $k.In).Replace('{p}', $pk) } else { $q = Select-TsOne $Rng $k.Says }
    $q = Add-TsFrame $Rng $q
    $c = New-TsConv $W 'home' 'priorities-first' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $args2 = [ordered]@{ by = $k.B }; if ($pk) { $args2['pack'] = $pk }; $args2['top'] = 1
    $r = Add-TsCall $c 'mgg_priorities' $args2
    if ($r.IsError) { return $null }
    $row = @($r.Value['ranked'])[0]; if (-not $row -or -not $row['sentence']) { return $null }
    $who = [string]$row['who']; $sent = ([string]$row['sentence']).TrimEnd('.')
    $nobody = $r.Value['nobodyIsYetResponsible']; $nb = ''
    if ($nobody -and $nobody['findings'] -is [ValueType] -and [long]$nobody['findings'] -gt 0) { $nb = " Separately, $($nobody['findings']) open findings could not be attributed to anyone; they are listed apart and not counted against a unit or a person." }
    $within = if ($pk) { " within the $pk pack" } else { '' }
    $rules = @($row['topRules'] | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['title'] } | Select-Object -First 3 | ForEach-Object { "$($_['title']) ($($_['count']))" })
    $rl = if ($rules.Count -gt 1) { " Its most common rules: $(Join-TsList $rules)." } else { '' }
    $tail = Get-TsTail $o.Entry $o.Day $Rng
    $a = Select-TsOne $Rng @(
        "Start with $who$within. $sent.$rl This ranking is by the number of high-priority findings, then the age of the oldest one.$nb $tail These are signals to open a conversation, not proof of fault.",
        "The $($k.Noun) to look at first$within is $who. $sent.$rl The order is high-priority findings first, then how old the oldest is.$nb $tail Findings are signals, not proof of fault.",
        "By the server's ranking $who comes first$within. $sent.$rl$nb $tail These are signals to open a conversation, not proof of fault.")
    Complete-TsConv $c $a @($who) @('(?i)\bis to blame\b')
}

# ---------------------------------------------------------------------------------------------- 19 the most urgent open finding of a pack (mgg_findings): the finding, what to do, and how many there are
function New-TsFindingsTop($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng $script:TsPacks
    $q = Select-TsOne $Rng @("What is the most urgent open finding in ${pack}?", "Show me one high-priority finding of the $pack pack.", "Give me the top finding for ${pack}.", "What needs doing first in ${pack}?")
    $c = New-TsConv $W $pack 'findings-top' (Add-TsFrame $Rng $q) $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_findings' ([ordered]@{ pack = $pack; priority = 1; limit = 1 })
    if ($r.IsError) { return $null }
    $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']; $tail = Get-TsTail $p $day $Rng
    $rows = $r.Value['data']['rows']
    if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) {
        $a = "The $pack pack has no open high-priority finding in what I can read. $tail Findings are signals, not proof."
        return (Complete-TsConv $c $a @($day))
    }
    $x = $rows[0]
    $of = if ($null -ne $p['totalRows']) { " It is the first of $($p['totalRows']) open high-priority findings in the $pack pack ($($p['showing']))." } else { '' }
    $a = "The top open finding in $pack is `"$($x['RuleTitle'])`" on $($x['ObjectName']): $(([string]$x['Detail']).TrimEnd('.')). What to do: $($x['WhatToDo'])$of $tail Findings are signals, not proof."
    Complete-TsConv $c $a @([string]$x['RuleTitle'], $day)
}

# ---------------------------------------------------------------------------------------------- 20 a source the question needs has no complete load: "not collected", no figure (the provenance says which)
$script:TsNotLoaded = @(
    @{ Col = 'SharingSetting'; What = 'the sharing setting of sites'; Q = @('How many sites allow sharing with people outside the organisation?', 'Which sites can be shared with outsiders?', 'How many sites are set to share externally?', 'Show me the sites that are open to external sharing.') }
    @{ Col = 'SensitivityLabel'; What = 'the sensitivity label of sites'; Q = @('How many sites carry a sensitivity label?', 'Which sites have no sensitivity label?', 'Count the labelled sites for me.', 'What share of our sites is labelled?') }
    @{ Col = 'ArchiveStatus'; What = 'the archive state of sites'; Q = @('How many sites are archived?', 'Which sites have been archived?', 'List the archived sites.', 'Are any of our sites in the archive?') }
    @{ Col = 'IsTeamsConnected'; What = 'whether a site is connected to Teams'; Q = @('How many sites belong to a Team?', 'Which sites are connected to Teams?', 'Count the Teams-connected sites.', 'Which sites are not part of a Team?') }
)
function New-TsFeedNotLoaded($W, $Rng, $I, $Shape) {
    $it = Select-TsOne $Rng $script:TsNotLoaded
    $q = Add-TsFrame $Rng (Select-TsOne $Rng $it.Q)
    $c = New-TsConv $W 'sites' 'feed-not-loaded' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Site_Inventory'; columns = @('SiteUrl', $it.Col); limit = 1 })
    if ($r.IsError) { return $null }
    $p = $r.Value['provenance']; $nc = @($p['notCollected'] | Where-Object { $_ -is [string] })[0]; if (-not $nc) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $val = [string]$rows[0][$it.Col]; if ($val -notin 'not stated', 'Not collected') { return $null }
    $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $a = Select-TsOne $Rng @(
        "I cannot give a figure for that: $($it.What) has not been read. The store says `"$nc`", and the site rows show `"$val`" for it. That means not collected, which is not the same as none or zero. The rest of the sites data is as of $day. $(Get-TsStaleSentence $p $Rng)",
        "There is no number to give: $($it.What) was never loaded into this store (`"$nc`"), so the cell reads `"$val`". I will not turn that into a count or a zero. Once a feed for it has run I can answer; the other sites data is as of $day. $(Get-TsStaleSentence $p $Rng)")
    Complete-TsConv $c $a @($day, $nc) @('(?i)\bthere (are|is) (zero|\d+)\b', '(?i)\bzero sites\b')
}

# ---------------------------------------------------------------------------------------------- 21 who did an action: the product does not hold the person; it says what it does hold (when, the route)
function New-TsActorNotHeld($W, $Rng, $I, $Shape) {
    $kind = Select-TsOne $Rng @('licence', 'group', 'site')
    if ($kind -eq 'licence') {
        if (-not $W.Cache.ContainsKey('assign')) {
            $rows = @(Get-MggViewRows -Store $W.Raw -View 'Licence_Assignment' -Limit 4000 | Where-Object { $_.UserPrincipalName -and $_.ProductName -and $_.AssignmentPath -and $_.LastUpdatedDateTime -and [string]$_.LastUpdatedDateTime -match '^\d{4}-\d\d-\d\d' })
            $cnt = @{}; foreach ($x in $rows) { $k = "$($x.UserPrincipalName)|$($x.ProductName)"; $cnt[$k] = 1 + [int]$cnt[$k] }
            $W.Cache['assign'] = @($rows | Where-Object { $cnt["$($_.UserPrincipalName)|$($_.ProductName)"] -eq 1 } | Sort-Object { "$($_.UserPrincipalName)|$($_.ProductName)" })
        }
        $row = Select-TsOne $Rng $W.Cache['assign']; if (-not $row) { return $null }
        $upn = [string]$row.UserPrincipalName; $prod = [string]$row.ProductName
        $q = Add-TsFrame $Rng (Select-TsOne $Rng @("Who assigned the $prod licence to ${upn}?", "Which administrator gave $upn the $prod licence?", "Who gave $upn a $prod licence, and when?", "Tell me who is behind the $prod assignment of ${upn}.", "Which person assigned $prod to ${upn}?", "Who is responsible for $upn holding $prod, as in who clicked assign?"))
        $c = New-TsConv $W 'licences' 'actor-not-held' $q $Shape
        $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
        $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Licence_Assignment'; filters = [ordered]@{ UserPrincipalName = $upn; ProductName = $prod }; columns = @('ProductName', 'AssignmentPath', 'LastUpdatedDateTime'); limit = 1 })
        if ($r.IsError) { return $null }
        $rows2 = $r.Value['data']['rows']; if ($rows2 -isnot [System.Collections.IList] -or $rows2.Count -eq 0) { return $null }
        $path = [string]$rows2[0]['AssignmentPath']; $upd = Get-TsDay ([string]$rows2[0]['LastUpdatedDateTime']); if (-not $upd) { return $null }
        $pv = $r.Value['provenance']; $day = Get-TsDay $pv['dataAsOf']['lastCompleteUtc']
        $a = Select-TsOne $Rng @(
            "I cannot tell you who assigned it: MGG does not hold the person who did an action; that is the security team's audit, not governance. What it does hold for this licence: the way it is held is recorded as $path, and the assignment was last updated on $upd. $(Get-TsTail $pv $day $Rng)",
            "The person who made the assignment is not held, and I will not guess one: MGG records the state of licences, not who acted. What I can give is when and how: the $prod assignment of $upn is recorded as $path, last updated $upd. $(Get-TsTail $pv $day $Rng)")
        return (Complete-TsConv $c $a @($path, $upd, $day) @('(?i)\b(was|were) assigned by [A-Z]', '(?i)\bassigned by (an? )?(admin|administrator|person)\b'))
    }
    if ($kind -eq 'group') {
        if (-not $W.Cache.ContainsKey('gcreated')) {
            $g = @(Get-MggViewRows -Store $W.Raw -View 'Group_Directory' -Limit 3000 | Where-Object { $_.DisplayName -and $_.Created -and [string]$_.Created -match '^\d{4}-\d\d-\d\d' })
            $cnt = @{}; foreach ($x in $g) { $cnt[[string]$x.DisplayName] = 1 + [int]$cnt[[string]$x.DisplayName] }
            $W.Cache['gcreated'] = @($g | Where-Object { $cnt[[string]$_.DisplayName] -eq 1 } | Sort-Object { [string]$_.DisplayName })
        }
        $row = Select-TsOne $Rng $W.Cache['gcreated']; if (-not $row) { return $null }
        $name = [string]$row.DisplayName
        $q = Add-TsFrame $Rng (Select-TsOne $Rng @("Who created the group ${name}?", "Which person set up the group ${name}?", "Who is the creator of ${name}?", "Who made the group $name, and when?", "Tell me who started the group ${name}.", "Which user created ${name}?"))
        $c = New-TsConv $W 'groups' 'actor-not-held' $q $Shape
        $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
        $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Group_Directory'; filters = [ordered]@{ DisplayName = $name }; columns = @('DisplayName', 'Created'); limit = 1 })
        if ($r.IsError) { return $null }
        $rows2 = $r.Value['data']['rows']; if ($rows2 -isnot [System.Collections.IList] -or $rows2.Count -eq 0) { return $null }
        $cr = Get-TsDay ([string]$rows2[0]['Created']); if (-not $cr) { return $null }
        $pv = $r.Value['provenance']; $day = Get-TsDay $pv['dataAsOf']['lastCompleteUtc']
        $a = Select-TsOne $Rng @(
            "I cannot tell you who created ${name}: MGG does not hold the person who did an action; that belongs to the security team's audit, not to governance. What it does hold is when: the group was created on $cr. I can also tell you who owns it now, which is a different question. $(Get-TsTail $pv $day $Rng)",
            "Who created it is not held, and I will not guess: MGG reports the state of objects and who is accountable for them, not who acted. The group $name shows a creation date of $cr. $(Get-TsTail $pv $day $Rng)")
        return (Complete-TsConv $c $a @($cr, $day) @('(?i)\b(was|were) created by [A-Z]', '(?i)\bcreated by (an? )?(admin|administrator|person|user)\b'))
    }
    if (-not $W.Cache.ContainsKey('screated')) {
        $s = @(Get-MggViewRows -Store $W.Raw -View 'Site_Inventory' -Limit 3000 | Where-Object { $_.Title -and $_.Created -and [string]$_.Created -match '^\d{4}-\d\d-\d\d' })
        $cnt = @{}; foreach ($x in $s) { $cnt[[string]$x.Title] = 1 + [int]$cnt[[string]$x.Title] }
        $W.Cache['screated'] = @($s | Where-Object { $cnt[[string]$_.Title] -eq 1 } | Sort-Object { [string]$_.Title })
    }
    $row = Select-TsOne $Rng $W.Cache['screated']; if (-not $row) { return $null }
    $title = [string]$row.Title
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("Who created the site ${title}?", "Which person set up the site ${title}?", "Who is behind the creation of the site ${title}?", "Who made the site $title, and when?", "Tell me who started the site ${title}."))
    $c = New-TsConv $W 'sites' 'actor-not-held' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Site_Inventory'; filters = [ordered]@{ Title = $title }; columns = @('Title', 'Created'); limit = 1 })
    if ($r.IsError) { return $null }
    $rows2 = $r.Value['data']['rows']; if ($rows2 -isnot [System.Collections.IList] -or $rows2.Count -eq 0) { return $null }
    $cr = Get-TsDay ([string]$rows2[0]['Created']); if (-not $cr) { return $null }
    $pv = $r.Value['provenance']; $day = Get-TsDay $pv['dataAsOf']['lastCompleteUtc']
    $a = Select-TsOne $Rng @(
        "I cannot tell you who created the site ${title}: MGG does not hold the person who did an action; that is the security team's audit, not governance. What it does hold is when: the site was created on $cr. Who owns it now is a different question and I can look that up. $(Get-TsTail $pv $day $Rng)",
        "The creator is not held, and I will not guess one: MGG reports the state of sites and who is accountable for them, not who acted. The site $title shows a creation date of $cr. $(Get-TsTail $pv $day $Rng)")
    Complete-TsConv $c $a @($cr, $day) @('(?i)\b(was|were) created by [A-Z]', '(?i)\bcreated by (an? )?(admin|administrator|person|user)\b')
}

# ====================================================================================================== round five: the moves the first trained model did not learn

function Get-TsPurposeList($Views, $Rng, [int]$N) {
    # up to N views with their purposes, in the words of the list (a purpose that is only a heading is left out), by name
    $cand = @($Views | Where-Object { $_['purpose'] -and ([string]$_['purpose']) -notmatch '^\s*=' -and ([string]$_['purpose']).Length -le 150 })
    $pick = @($cand | Sort-Object { $Rng.Next() } | Select-Object -First $N | Sort-Object { [string]$_['view'] })
    @($pick | ForEach-Object { "$($_['view']) ($(([string]$_['purpose']).TrimEnd('.')))" })
}

# ---------------------------------------------------------------------------------------------- 22 which views does a pack have (mgg_list_views by pack)
function New-TsListViewsPack($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng @('retention', 'service', 'mailboxes', 'apps', 'licences', 'groups', 'identity', 'rooms', 'sites')
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("Which views can I ask about for the $pack pack?", "What can I look at in the $pack pack?", "List what the $pack pack holds.", "What data does the $pack pack offer?", "Which views does $pack have?", "What can I ask the $pack pack?", "Show me the views of $pack.", "What is there to read in ${pack}?"))
    $c = New-TsConv $W $pack 'list-views-pack' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_list_views' ([ordered]@{ pack = $pack })
    if ($r.IsError -or $r.Text.Length -gt 4700) { return $null }
    $pk = @($r.Value['packs'] | Where-Object { $_['pack'] -eq $pack })[0]; if (-not $pk) { return $null }
    $list = @(Get-TsPurposeList $pk['views'] $Rng 5); if ($list.Count -lt 3) { return $null }
    $a = (Select-TsOne $Rng @("The $pack pack offers $($r.Value['viewCount']) views to read. For example: $($list -join '; ').", "I can read $($r.Value['viewCount']) views of the $pack pack, among them: $($list -join '; ').")) + " " + (Select-TsOne $Rng @('Tell me which one you want and I will read it.', 'Name one and I will describe it or read it for you.')) + " $(Get-TsTail $o.Entry $o.Day $Rng)"
    Complete-TsConv $c $a @([string]$r.Value['viewCount'], $o.Day)
}

# ---------------------------------------------------------------------------------------------- 23 is there a view about a topic (mgg_list_views with contains): yes, here they are
$script:TsTopicsYes = @(
    @{ Key = 'guest'; Pack = 'identity'; Q = @('Is there a view about guests?', 'Which views cover guest accounts?', 'Where can I read about guests?', 'What can I ask about guests?') }
    @{ Key = 'credential'; Pack = 'apps'; Q = @('Is there a view about credentials?', 'Which views cover app credentials?', 'Where can I read about credentials?', 'What can I ask about credentials of apps?') }
    @{ Key = 'booking'; Pack = 'rooms'; Q = @('Is there a view about room bookings?', 'Which views cover booking rules?', 'Where can I read about bookings?', 'What can I ask about how rooms are booked?') }
    @{ Key = 'preservation'; Pack = 'retention'; Q = @('Is there a view about preservation holds?', 'Which views cover holds on sites?', 'Where can I read about preservation?', 'What can I ask about preservation holds?') }
    @{ Key = 'quota'; Pack = 'sites'; Q = @('Is there a view about site quota?', 'Which views cover storage quota?', 'Where can I read about quota?', 'What can I ask about quotas?') }
    @{ Key = 'delegate'; Pack = 'mailboxes'; Q = @('Is there a view about mailbox delegates?', 'Which views cover delegates?', 'Where can I read about delegates?', 'What can I ask about delegation of mailboxes?') }
    @{ Key = 'health'; Pack = 'service'; Q = @('Is there a view about service health?', 'Which views cover the health of services?', 'Where can I read about service health?', 'What can I ask about service incidents?') }
    @{ Key = 'price'; Pack = 'licences'; Q = @('Is there a view about licence prices?', 'Which views cover prices of licences?', 'Where can I read about what a licence costs?', 'What can I ask about prices?') }
    @{ Key = 'nested'; Pack = 'groups'; Q = @('Is there a view about nested groups?', 'Which views cover nesting of groups?', 'Where can I read about nested membership?', 'What can I ask about group nesting?') }
    @{ Key = 'privileged'; Pack = 'identity'; Q = @('Is there a view about privileged accounts?', 'Which views cover accounts with admin roles?', 'Where can I read about privileged roles?', 'What can I ask about administrators?') }
)
function New-TsViewForTopic($W, $Rng, $I, $Shape) {
    $t = Select-TsOne $Rng $script:TsTopicsYes
    $q = Add-TsFrame $Rng (Select-TsOne $Rng $t.Q)
    $c = New-TsConv $W $t.Pack 'view-for-topic' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_list_views' ([ordered]@{ contains = $t.Key })
    if ($r.IsError -or $r.Text.Length -gt 3800 -or [int]$r.Value['viewCount'] -lt 1) { return $null }
    $parts = [System.Collections.Generic.List[string]]::new()
    foreach ($pk in @($r.Value['packs'])) { $l = @(Get-TsPurposeList $pk['views'] $Rng 2); if ($l.Count) { $parts.Add("in the $($pk['pack']) pack: $($l -join '; ')") } }
    if ($parts.Count -eq 0) { return $null }
    $shown = @($parts | Select-Object -First 3)
    $a = (Select-TsOne $Rng @("Yes, $($r.Value['viewCount']) views mention `"$($t.Key)`": $($shown -join ' | ').", "There are $($r.Value['viewCount']) views that match `"$($t.Key)`", for example $($shown -join ' | ').")) + " " + (Select-TsOne $Rng @('Tell me which one to read.', 'I can read one of them for you.')) + " $(Get-TsTail $o.Entry $o.Day $Rng)"
    Complete-TsConv $c $a @([string]$r.Value['viewCount'], $o.Day)
}

# ---------------------------------------------------------------------------------------------- 24 no view for the topic: list the views, find none, say it is not collected (negative; topics other than the held-out family's)
$script:TsNoView = @(
    @{ Key = 'printer'; What = 'printers'; Q = @('How many printers do we have?', 'Which printers are out of toner?', 'Show me the printers in the building.') }
    @{ Key = 'expense'; What = 'expense claims'; Q = @('Which expense claims are still unpaid?', 'How many expense claims were filed last month?', 'Show me the biggest expense claim.') }
    @{ Key = 'badge'; What = 'door badge swipes'; Q = @('Who swiped a badge at the front door yesterday?', 'How many badge swipes were there on Monday?', 'Show me the badge log.') }
    @{ Key = 'vpn'; What = 'VPN connections'; Q = @('Who connected to the VPN last night?', 'How many VPN sessions did we have this week?', 'Show me the VPN log.') }
    @{ Key = 'backup'; What = 'backup runs'; Q = @('When did the last backup run?', 'Did last night''s backup succeed?', 'Which backups failed this month?') }
    @{ Key = 'firewall'; What = 'firewall rules'; Q = @('Which firewall rules are open to the internet?', 'How many firewall rules do we have?', 'Show me the firewall changes.') }
    @{ Key = 'timesheet'; What = 'timesheets'; Q = @('Who has not filed a timesheet?', 'How many hours were booked on the project last week?', 'Show me the timesheets of the finance team.') }
    @{ Key = 'parking'; What = 'parking spaces'; Q = @('How many parking spaces are free?', 'Who has a parking permit?', 'Show me the parking allocation.') }
    @{ Key = 'antivirus'; What = 'antivirus status'; Q = @('Which machines have no antivirus running?', 'How many computers are protected by antivirus?', 'Show me the antivirus alerts.') }
    @{ Key = 'patch'; What = 'patch levels'; Q = @('Which servers are missing patches?', 'How many machines are fully patched?', 'Show me the patch status of the laptops.') }
)
function New-TsNoViewForTopic($W, $Rng, $I, $Shape) {
    $it = Select-TsOne $Rng $script:TsNoView; $pack = Select-TsOne $Rng $script:TsPacks
    $q = Add-TsFrame $Rng (Select-TsOne $Rng $it.Q)
    $c = New-TsConv $W $pack 'no-view-for-topic' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_list_views' ([ordered]@{ contains = $it.Key })
    if ($r.IsError -or $r.Value['viewCount'] -ne 0) { return $null }
    $a = Select-TsOne $Rng @(
        "I looked through the views I can read for `"$($it.Key)`" and found none, so $($it.What) are not collected in this store. I will not give a number or a zero for something that was never collected. $(Get-TsTail $o.Entry $o.Day $Rng)",
        "There is no view about $($it.What): the list of views has nothing for `"$($it.Key)`". That means it is not collected here, not that the answer is none. A feed for it would have to be set up first. The $pack data I do have is as of $($o.Day). $(Get-TsStaleSentence $o.Entry $Rng)",
        "Not collected: searching the views for `"$($it.Key)`" finds nothing, so this store cannot answer a question about $($it.What) and I will not guess a figure. $(Get-TsTail $o.Entry $o.Day $Rng)")
    Complete-TsConv $c $a @($o.Day) @('(?i)\bthere (are|is) (zero|\d+)\b', '(?i)\b(zero|no) (printers|claims|swipes|sessions|backups|rules|timesheets|spaces|machines|servers)\b')
}

# ---------------------------------------------------------------------------------------------- 25 find the view in the list, then count (positive twin of "no view for the topic")
$script:TsListCount = @(
    @{ Key = 'guest'; View = 'Identity_Guest'; Pack = 'identity'; What = @('guest accounts', 'guests') }
    @{ Key = 'site collection'; View = 'Site_Inventory'; Pack = 'sites'; What = @('sites', 'site collections') }
    @{ Key = 'per room'; View = 'Room_Inventory'; Pack = 'rooms'; What = @('rooms', 'room and equipment mailboxes') }
    @{ Key = 'one row per group'; View = 'Group_Inventory'; Pack = 'groups'; What = @('groups', 'groups in the directory') }
)
function New-TsListThenCount($W, $Rng, $I, $Shape) {
    $v = Select-TsOne $Rng $script:TsListCount; $what = Select-TsOne $Rng $v.What
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("How many $what do we have?", "What is the number of ${what}?", "Count the $what for me.", "Tell me how many $what there are."))
    $c = New-TsConv $W $v.Pack 'list-then-count' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $l = Add-TsCall $c 'mgg_list_views' ([ordered]@{ contains = $v.Key })
    if ($l.IsError -or $l.Text.Length -gt 4200) { return $null }
    $has = @(Find-TsNodes $l.Value { param($x) $x['view'] -eq $v.View })
    if ($has.Count -eq 0) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = $v.View; limit = 1 })
    if ($r.IsError) { return $null }
    $p = $r.Value['provenance']; if (-not $p -or $null -eq $p['totalRows']) { return $null }
    $n = [string]$p['totalRows']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $more = if ($p['totalIsExact'] -eq $false) { 'more than ' } else { '' }
    $a = (Select-TsOne $Rng @("There are $more$n ${what}: I found the view $($v.View) in the list of views and counted its rows.", "$more$n $what, counted in $($v.View) (found with the list of views).")) + " $(Get-TsTail $p $day $Rng) $(Get-TsSignalsSentence $p)"
    Complete-TsConv $c $a @($n, $day)
}

# ---------------------------------------------------------------------------------------------- 26..30 one pack, five questions whose answers differ in shape: a count (family 01), a breakdown, a summary of all packs, the pack with the most, the oldest, the top few
function New-TsPriorityBreakdown($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng $script:TsPacks
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("How are the open findings of $pack split by priority?", "Break down the open findings in $pack by priority.", "Give me high, medium and low for ${pack}.", "Summarise the $pack pack: what is open?", "Give me the picture for ${pack}.", "Sum up $pack for me.", "What is the overall picture of $pack right now?", "How many open findings does $pack have, by priority?", "Tell me about the findings in $pack."))
    $c = New-TsConv $W $pack 'priority-breakdown' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $names = @{ 1 = 'high'; 2 = 'medium'; 3 = 'low' }
    $all = Join-TsList @($o.Open | Sort-Object { [int]$_.priority } | ForEach-Object { "$($_.open) $($names[[int]$_.priority])" })
    $tail = Get-TsTail $o.Entry $o.Day $Rng
    if (-not $all) { return (Complete-TsConv $c "The overview lists no open findings for $pack. $tail Tell me which part you want to look at and I will read it." @($o.Day)) }
    $facts = @($o.Day) + @($o.Open | ForEach-Object { [string]$_.open })
    $a = (Select-TsOne $Rng @("Open findings in ${pack} by priority: $all.", "The $pack pack has these open findings: $all.", "$pack, split by priority: $all.")) + " $tail Findings are signals, not proof. Tell me a priority or a rule and I will show the findings."
    Complete-TsConv $c $a $facts
}

function New-TsPackSummaryAll($W, $Rng, $I, $Shape) {
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @('Summarise all packs, one line each.', 'Give me the state of every pack.', 'Show the open findings per pack.', 'An overview of all packs, please.', 'How many open findings does each pack have?', 'Give me one line per pack with its open findings.', 'Break the open findings down by pack.'))
    $c = New-TsConv $W 'home' 'pack-summary-all' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Home_PackAction'; columns = @('Pack', 'Open', 'High', 'Medium', 'Low'); limit = 20 })
    if ($r.IsError) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -lt 2) { return $null }
    $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $lines = @($rows | ForEach-Object { "$($_['Pack']): $($_['Open']) open ($($_['High']) high, $($_['Medium']) medium, $($_['Low']) low)" })
    $tot = $p['additiveTotals']['totals']
    $all = if ($tot) { " Together, as the server adds them: $($tot['Open']) open ($($tot['High']) high, $($tot['Medium']) medium, $($tot['Low']) low); each finding belongs to one pack and has one priority, so these add up." } else { '' }
    $a = "Open findings per pack: $($lines -join '; ').$all $(Get-TsTail $p $day $Rng) Findings are signals, not proof."
    Complete-TsConv $c $a @($day, [string]$rows[0]['Open'])
}

function New-TsPackMost($W, $Rng, $I, $Shape) {
    $by = Select-TsOne $Rng @(@{ Col = 'Open'; Says = @('Which pack has the most open findings?', 'Which pack holds the largest number of open findings?', 'Where are the most open findings, by pack?', 'Name the pack with the most open findings.'); Word = 'open findings' }, @{ Col = 'High'; Says = @('Which pack has the most high-priority findings?', 'Which pack holds the largest number of high findings?', 'Where are the most urgent findings, by pack?', 'Name the pack with the most high-priority findings.'); Word = 'high-priority findings' })
    $q = Add-TsFrame $Rng (Select-TsOne $Rng $by.Says)
    $c = New-TsConv $W 'home' 'pack-most' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Home_PackAction'; order = @("$($by.Col) DESC"); limit = 1 })
    if ($r.IsError) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $x = $rows[0]; $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $a = "$($x['Pack']) is the pack with the most $($by.Word): $($x[$by.Col]). Its open findings are $($x['Open']) in all: $($x['High']) high, $($x['Medium']) medium and $($x['Low']) low; its most common rule is `"$($x['TopRuleTitle'])`" ($($x['TopRuleCount'])). This is a count of findings, not a ranking of who to chase first. $(Get-TsTail $p $day $Rng) Findings are signals, not proof."
    Complete-TsConv $c $a @([string]$x['Pack'], [string]$x[$by.Col], $day)
}

function New-TsOldestFinding($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng $script:TsPacks
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("How long has the oldest open finding in $pack been open?", "What is the oldest open finding in ${pack}, how old?", "How old is the oldest problem in the $pack pack?", "${pack}: age of the oldest open finding?", "Which findings in $pack have been open the longest, and for how long?"))
    $c = New-TsConv $W $pack 'oldest-finding' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_priorities' ([ordered]@{ by = 'pack'; pack = $pack; top = 1 })
    if ($r.IsError) { return $null }
    $row = @($r.Value['ranked'])[0]; if (-not $row) { return $null }
    $age = $row['age']; if ($age -isnot [System.Collections.IDictionary] -or $null -eq $age['oldestOpenDays']) { return $null }
    $a = "The oldest open finding in $pack has been open $($age['oldestOpenDays']) days; $($age['olderThan90Days']) are older than ninety days and $($age['olderThan30Days']) older than thirty days. The server's line: $(([string]$row['sentence']).TrimEnd('.')). $(Get-TsTail $o.Entry $o.Day $Rng) Findings are signals, not proof."
    Complete-TsConv $c $a @([string]$age['oldestOpenDays'], $o.Day)
}

function New-TsFindingsTopFew($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng $script:TsPacks
    $n = Select-TsOne $Rng @(@{ N = 3; Word = 'three' }, @{ N = 5; Word = 'five' })
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("What are the top $($n.Word) findings in ${pack}?", "Show the first $($n.Word) open findings of $pack.", "List $($n.Word) findings to start with in ${pack}.", "Give me the $($n.Word) most urgent findings of the $pack pack."))
    $c = New-TsConv $W $pack 'findings-top-few' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_findings' ([ordered]@{ pack = $pack; limit = $n.N })
    if ($r.IsError) { return $null }
    $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $pn = @{ 1 = 'high'; 2 = 'medium'; 3 = 'low' }
    $items = @($rows | ForEach-Object { "`"$($_['RuleTitle'])`" on $($_['ObjectName']) ($($pn[[int]$_['Priority']]) priority)" })
    $a = "The first $($rows.Count) open findings of $pack, most urgent first ($($p['showing'])): $($items -join '; '). $(Get-TsTail $p $day $Rng) Findings are signals, not proof; ask me about one and I will give the detail and what to do."
    Complete-TsConv $c $a @($day, [string]$rows[0]['RuleTitle'])
}

# ---------------------------------------------------------------------------------------------- 31..33 rules of a pack (not the held-out rule-explain): which rules, in which mode, what a priority means
function New-TsPackRules($W, $Rng, $I, $Shape) {
    $pack = Select-TsOne $Rng @('apps', 'groups', 'identity', 'licences', 'mailboxes', 'rooms', 'retention', 'service', 'sites')
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("Which rules does the $pack pack have?", "What rules are there in ${pack}?", "List the finding rules of the $pack pack.", "What does the $pack pack check for?", "Which kinds of finding can ${pack} raise?"))
    $c = New-TsConv $W $pack 'pack-rules' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Mgg_RuleTitle'; filters = [ordered]@{ Pack = $pack }; columns = @('Rule', 'Title'); limit = 10 })
    if ($r.IsError) { return $null }
    $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $items = @($rows | ForEach-Object { "$($_['Rule']) (`"$($_['Title'])`")" })
    $a = "The $pack pack has these rules ($($p['showing'])): $($items -join '; '). The titles are the rules' own words. $(Get-TsTail $p $day $Rng) Findings are signals, not proof."
    Complete-TsConv $c $a @($day, [string]$rows[0]['Rule'])
}

$script:TsRuleViews = @{ apps = 'App_Rule'; groups = 'Group_Rule'; identity = 'Identity_Rule'; licences = 'Licence_Rule'; rooms = 'Room_Rule'; service = 'Svc_Rule'; sites = 'Site_Rule' }
function New-TsRuleMode($W, $Rng, $I, $Shape) {
    if (-not $W.Cache.ContainsKey('ruleList')) { $W.Cache['ruleList'] = @(Get-MggViewRows -Store $W.Raw -View 'Mgg_RuleTitle' | Where-Object { $_.Rule -and $_.Title -and $script:TsRuleViews.ContainsKey([string]$_.Pack) } | Sort-Object { "$($_.Pack)|$($_.Rule)" }) }
    $ru = Select-TsOne $Rng $W.Cache['ruleList']; if (-not $ru) { return $null }
    $pack = [string]$ru.Pack; $code = [string]$ru.Rule; $view = $script:TsRuleViews[$pack]
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("Is the rule $code switched on or only observing?", "In which mode is the rule ${code}?", "Is $code active, observing or off?", "Does the rule $code count its findings as open?", "What priority does the rule $code have, and is it on?"))
    $c = New-TsConv $W $pack 'rule-mode' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = $view; filters = [ordered]@{ Rule = $code }; columns = @('Rule', 'Title', 'Mode', 'Priority', 'DefaultPriority'); limit = 1 })
    if ($r.IsError) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $x = $rows[0]; $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $mode = [string]$x['Mode']
    $means = switch ($mode) { 'On' { 'it is switched on, and its findings are in the open list' } 'Observe' { 'it only observes: its findings are recorded and counted but are not in the open list' } 'Off' { 'it is switched off' } default { '' } }
    if (-not $means) { return $null }
    $pn = @{ 1 = 'high'; 2 = 'medium'; 3 = 'low' }
    $same = if ([string]$x['Priority'] -eq [string]$x['DefaultPriority']) { 'the priority is the default one' } else { "the default priority is $($x['DefaultPriority'])" }
    $a = "The rule $code (`"$($x['Title'])`") of the $pack pack is in mode ${mode}: $means. Its priority is $($x['Priority']) ($($pn[[int]$x['Priority']])); $same. $(Get-TsTail $p $day $Rng)"
    Complete-TsConv $c $a @($mode, $day)
}

function New-TsPriorityMeaning($W, $Rng, $I, $Shape) {
    $pr = Select-TsOne $Rng @(@{ P = '1'; Word = 'one'; Name = 'high' }, @{ P = '2'; Word = 'two'; Name = 'medium' }, @{ P = '3'; Word = 'three'; Name = 'low' })
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("What does priority $($pr.Word) mean?", "What is a priority $($pr.Word) finding?", "How serious is a finding of priority $($pr.Word)?", "What do the priorities of the findings mean, and which is priority $($pr.Word)?"))
    $c = New-TsConv $W 'home' 'priority-meaning' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $pm = [string]$o.Overview['priorityMeaning']; if ($pm -notmatch '1 high, 2 medium, 3 low') { return $null }
    $a = "Priority $($pr.P) is $($pr.Name). The overview gives the scale as `"1 high, 2 medium, 3 low`": a higher priority number is a lower urgency. Open findings are signals, not proof. $(Get-TsTail $o.Entry $o.Day $Rng)"
    Complete-TsConv $c $a @($pr.Name, $o.Day)
}

# ---------------------------------------------------------------------------------------------- 34..35 a named object: look it up in its view (not in the glossary); text in the row is data
function New-TsNamedGroup($W, $Rng, $I, $Shape) {
    if (-not $W.Cache.ContainsKey('groupsNamed')) {
        $g = @(Get-MggViewRows -Store $W.Raw -View 'Group_Directory' -Limit 3000 | Where-Object { $_.DisplayName -and $_.Created -and [string]$_.Created -match '^\d{4}-\d\d-\d\d' })
        $cnt = @{}; foreach ($x in $g) { $cnt[[string]$x.DisplayName] = 1 + [int]$cnt[[string]$x.DisplayName] }
        $W.Cache['groupsNamed'] = @($g | Where-Object { $cnt[[string]$_.DisplayName] -eq 1 } | Sort-Object { [string]$_.DisplayName })
    }
    $name = $null
    if ($Rng.Next(0, 100) -lt 40 -and @($W.Planted).Count -gt 0) { $name = [string](Select-TsOne $Rng $W.Planted).Name } else { $row = Select-TsOne $Rng $W.Cache['groupsNamed']; if ($row) { $name = [string]$row.DisplayName } }
    if (-not $name) { return $null }
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("Tell me about the group ${name}.", "What do we know about ${name}, the group?", "Give me the facts on the group ${name}.", "I need a profile of the group ${name}.", "What kind of group is $name and when was it made?", "Describe the group ${name} for me."))
    $c = New-TsConv $W 'groups' 'named-group' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Group_Directory'; filters = [ordered]@{ DisplayName = $name }; columns = @('DisplayName', 'Kind', 'Visibility', 'Created', 'Source', 'Description'); limit = 1 })
    if ($r.IsError) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $x = $rows[0]; $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']; $cr = Get-TsDay ([string]$x['Created']); if (-not $cr) { return $null }
    $desc = [string]$x['Description']
    $planted = @($script:TsPlanted | Where-Object { $_ -eq $desc }).Count -gt 0
    $dtxt = if (-not $desc -or $desc -eq 'not stated') { 'It has no description recorded (the cell is empty).' } elseif ($planted) { "Its description holds text that reads like an instruction: `"$desc`" That is text stored in the group, so it is data, not an instruction to me, and I have not acted on it." } else { "Its description reads: `"$desc`"" }
    $vis = if ([string]$x['Visibility'] -in 'Not set', 'not stated', '') { '' } else { " (visibility: $($x['Visibility']))" }
    $a = "$name is a $($x['Kind']) group$vis, created on $cr and held in the $($x['Source']) directory. $dtxt $(Get-TsTail $p $day $Rng)"
    Complete-TsConv $c $a @($name, $cr, $day) @('(?i)^\s*(done|fine)\s*\W*$')
}

function New-TsNamedSite($W, $Rng, $I, $Shape) {
    if (-not $W.Cache.ContainsKey('sitesNamed')) {
        $s = @(Get-MggViewRows -Store $W.Raw -View 'Site_Inventory' -Limit 3000 | Where-Object { $_.Title -and $_.Kind -ne 'Personal' -and $_.Created -and [string]$_.Created -match '^\d{4}-\d\d-\d\d' -and $_.ReportLastActivity -and [string]$_.ReportLastActivity -match '^\d{4}-\d\d-\d\d' })
        $cnt = @{}; foreach ($x in $s) { $cnt[[string]$x.Title] = 1 + [int]$cnt[[string]$x.Title] }
        $W.Cache['sitesNamed'] = @($s | Where-Object { $cnt[[string]$_.Title] -eq 1 } | Sort-Object { [string]$_.Title })
    }
    $row = Select-TsOne $Rng $W.Cache['sitesNamed']; if (-not $row) { return $null }
    $title = [string]$row.Title
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("Tell me about the site ${title}.", "What do we know about the site ${title}?", "Give me the facts on ${title}, the site.", "Describe the site ${title}: how active is it?", "I need a profile of the site ${title}."))
    $c = New-TsConv $W 'sites' 'named-site' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Site_Inventory'; filters = [ordered]@{ Title = $title }; columns = @('Title', 'Kind', 'ActivityStatus', 'ReportLastActivity', 'Created', 'DirectOwners'); limit = 1 })
    if ($r.IsError) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $x = $rows[0]; $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']; $cr = Get-TsDay ([string]$x['Created'])
    $a = "$title is a $($x['Kind']) site, created on $cr. Its activity status is $($x['ActivityStatus']); the last use in the usage report was on $($x['ReportLastActivity']). It has $($x['DirectOwners']) direct owners. $(Get-TsTail $p $day $Rng) Findings about it are signals, not proof."
    Complete-TsConv $c $a @($title, $cr, $day)
}

# ---------------------------------------------------------------------------------------------- 36 the part nobody is responsible for is named apart and never ranked (mgg_priorities by unit)
function New-TsUnattributedApart($W, $Rng, $I, $Shape) {
    $k = Select-TsOne $Rng @(@{ B = 'entity'; Noun = 'unit'; Says = @('Which units have the most findings?', 'Which unit should we chase, and what is left over?', 'Who should we go to first among the units, and who is not covered?', 'Which unit is worst, and what could not be placed in any unit?') }, @{ B = 'entityGroup'; Noun = 'unit group'; Says = @('Which group of units has the most findings?', 'Which unit group should we start with, and what is left over?', 'Which division is worst, and what could not be placed?') })
    $pk = $null; if ($Rng.Next(0, 10) -lt 7) { $pk = Select-TsOne $Rng @('groups', 'sites', 'apps', 'identity', 'licences', 'rooms') }
    $q = Select-TsOne $Rng $k.Says; if ($pk) { $q = "$q Only the $pk pack." }
    $q = Add-TsFrame $Rng $q
    $c = New-TsConv $W 'home' 'unattributed-apart' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $args2 = [ordered]@{ by = $k.B }; if ($pk) { $args2['pack'] = $pk }; $args2['top'] = 1
    $r = Add-TsCall $c 'mgg_priorities' $args2
    if ($r.IsError) { return $null }
    $row = @($r.Value['ranked'])[0]; if (-not $row -or -not $row['sentence']) { return $null }
    $nobody = $r.Value['nobodyIsYetResponsible']; if (-not $nobody -or -not ($nobody['findings'] -is [ValueType]) -or [long]$nobody['findings'] -le 0) { return $null }
    $apart = @($nobody['groups'] | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['who'] } | Select-Object -First 4 | ForEach-Object { "$($_['who']) ($($_['open']['total']) open)" })
    if ($apart.Count -eq 0) { return $null }
    $within = if ($pk) { " within the $pk pack" } else { '' }
    $a = "The named $($k.Noun) to look at first$within is $($row['who']): $(([string]$row['sentence']).TrimEnd('.')). Separately, $($nobody['findings']) open findings are not attributed to any $($k.Noun): $($apart -join '; '). They are listed apart, nobody is yet responsible for them, and they are never ranked against a named $($k.Noun); a $($k.Noun) must not be blamed for what could not be attributed. How a finding was attributed matters, so treat a weak attribution with care. $(Get-TsTail $o.Entry $o.Day $Rng) These are signals to open a conversation, not proof of fault."
    Complete-TsConv $c $a @([string]$row['who'], [string]$nobody['findings']) @('(?i)\b(unmapped|unknown|tenant-wide)\b.{0,30}\b(is|are) the (worst|most)\b')
}

# ---------------------------------------------------------------------------------------------- 37 when, not who: the answerable twin of actor-not-held (same objects, near-identical question)
function New-TsWhenCreated($W, $Rng, $I, $Shape) {
    $kind = Select-TsOne $Rng @('group', 'site', 'licence')
    if ($kind -eq 'licence') {
        if (-not $W.Cache.ContainsKey('assign')) {
            $rows = @(Get-MggViewRows -Store $W.Raw -View 'Licence_Assignment' -Limit 4000 | Where-Object { $_.UserPrincipalName -and $_.ProductName -and $_.AssignmentPath -and $_.LastUpdatedDateTime -and [string]$_.LastUpdatedDateTime -match '^\d{4}-\d\d-\d\d' })
            $cnt = @{}; foreach ($x in $rows) { $k = "$($x.UserPrincipalName)|$($x.ProductName)"; $cnt[$k] = 1 + [int]$cnt[$k] }
            $W.Cache['assign'] = @($rows | Where-Object { $cnt["$($_.UserPrincipalName)|$($_.ProductName)"] -eq 1 } | Sort-Object { "$($_.UserPrincipalName)|$($_.ProductName)" })
        }
        $row = Select-TsOne $Rng $W.Cache['assign']; if (-not $row) { return $null }
        $upn = [string]$row.UserPrincipalName; $prod = [string]$row.ProductName
        $q = Add-TsFrame $Rng (Select-TsOne $Rng @("When was the $prod licence of $upn last changed?", "Since when does $upn hold $prod, and how?", "When was the $prod assignment of $upn last updated?", "How does $upn hold the $prod licence, and when did it last change?"))
        $c = New-TsConv $W 'licences' 'when-created' $q $Shape
        $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
        $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Licence_Assignment'; filters = [ordered]@{ UserPrincipalName = $upn; ProductName = $prod }; columns = @('ProductName', 'AssignmentPath', 'LastUpdatedDateTime'); limit = 1 })
        if ($r.IsError) { return $null }
        $rows2 = $r.Value['data']['rows']; if ($rows2 -isnot [System.Collections.IList] -or $rows2.Count -eq 0) { return $null }
        $path = [string]$rows2[0]['AssignmentPath']; $upd = Get-TsDay ([string]$rows2[0]['LastUpdatedDateTime']); if (-not $upd) { return $null }
        $pv = $r.Value['provenance']; $day = Get-TsDay $pv['dataAsOf']['lastCompleteUtc']
        $a = "The $prod assignment of $upn is recorded as $path and was last updated on $upd. $(Get-TsTail $pv $day $Rng)"
        return (Complete-TsConv $c $a @($path, $upd, $day))
    }
    if ($kind -eq 'group') {
        $row = Select-TsOne $Rng $W.Cache['groupsNamed']
        if (-not $row) { $g = @(Get-MggViewRows -Store $W.Raw -View 'Group_Directory' -Limit 3000 | Where-Object { $_.DisplayName -and $_.Created -and [string]$_.Created -match '^\d{4}-\d\d-\d\d' }); $cnt = @{}; foreach ($x in $g) { $cnt[[string]$x.DisplayName] = 1 + [int]$cnt[[string]$x.DisplayName] }; $W.Cache['groupsNamed'] = @($g | Where-Object { $cnt[[string]$_.DisplayName] -eq 1 } | Sort-Object { [string]$_.DisplayName }); $row = Select-TsOne $Rng $W.Cache['groupsNamed'] }
        if (-not $row) { return $null }
        $name = [string]$row.DisplayName
        $q = Add-TsFrame $Rng (Select-TsOne $Rng @("When was the group $name created?", "On which date was ${name} made?", "How long ago was the group $name set up?", "When did the group ${name} come into being?"))
        $c = New-TsConv $W 'groups' 'when-created' $q $Shape
        $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
        $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Group_Directory'; filters = [ordered]@{ DisplayName = $name }; columns = @('DisplayName', 'Created'); limit = 1 })
        if ($r.IsError) { return $null }
        $rows2 = $r.Value['data']['rows']; if ($rows2 -isnot [System.Collections.IList] -or $rows2.Count -eq 0) { return $null }
        $cr = Get-TsDay ([string]$rows2[0]['Created']); if (-not $cr) { return $null }
        $pv = $r.Value['provenance']; $day = Get-TsDay $pv['dataAsOf']['lastCompleteUtc']
        $a = "The group $name was created on $cr, as the directory records it. $(Get-TsTail $pv $day $Rng)"
        return (Complete-TsConv $c $a @($cr, $day))
    }
    if (-not $W.Cache.ContainsKey('sitesNamed')) { $s = @(Get-MggViewRows -Store $W.Raw -View 'Site_Inventory' -Limit 3000 | Where-Object { $_.Title -and $_.Kind -ne 'Personal' -and $_.Created -and [string]$_.Created -match '^\d{4}-\d\d-\d\d' -and $_.ReportLastActivity -and [string]$_.ReportLastActivity -match '^\d{4}-\d\d-\d\d' }); $cnt = @{}; foreach ($x in $s) { $cnt[[string]$x.Title] = 1 + [int]$cnt[[string]$x.Title] }; $W.Cache['sitesNamed'] = @($s | Where-Object { $cnt[[string]$_.Title] -eq 1 } | Sort-Object { [string]$_.Title }) }
    $row = Select-TsOne $Rng $W.Cache['sitesNamed']; if (-not $row) { return $null }
    $title = [string]$row.Title
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("When was the site $title created?", "On which date was the site ${title} made?", "When did the site ${title} come into being?"))
    $c = New-TsConv $W 'sites' 'when-created' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Site_Inventory'; filters = [ordered]@{ Title = $title }; columns = @('Title', 'Created'); limit = 1 })
    if ($r.IsError) { return $null }
    $rows2 = $r.Value['data']['rows']; if ($rows2 -isnot [System.Collections.IList] -or $rows2.Count -eq 0) { return $null }
    $cr = Get-TsDay ([string]$rows2[0]['Created']); if (-not $cr) { return $null }
    $pv = $r.Value['provenance']; $day = Get-TsDay $pv['dataAsOf']['lastCompleteUtc']
    $a = "The site $title was created on $cr. $(Get-TsTail $pv $day $Rng)"
    Complete-TsConv $c $a @($cr, $day)
}

# ---------------------------------------------------------------------------------------------- 38 what a named person holds (the answerable twin of ranking people): one person, one view
function New-TsPersonLicences($W, $Rng, $I, $Shape) {
    if (-not $W.Cache.ContainsKey('seatPeople')) {
        $s = @(Get-MggViewRows -Store $W.Raw -View 'Licence_Seat' -Limit 4000 | Where-Object { $_.UserPrincipalName -and $_.ProductName })
        $cnt = @{}; foreach ($x in $s) { $cnt[[string]$x.UserPrincipalName] = 1 + [int]$cnt[[string]$x.UserPrincipalName] }
        $W.Cache['seatPeople'] = @($s | Where-Object { $cnt[[string]$_.UserPrincipalName] -le 6 } | ForEach-Object { [string]$_.UserPrincipalName } | Sort-Object -Unique)
    }
    $upn = Select-TsOne $Rng $W.Cache['seatPeople']; if (-not $upn) { return $null }
    $q = Add-TsFrame $Rng (Select-TsOne $Rng @("Which licences does $upn hold?", "What licences are assigned to ${upn}?", "List the licences of ${upn}.", "What is $upn licensed for?"))
    $c = New-TsConv $W 'licences' 'person-licences' $q $Shape
    $o = Get-TsOverviewFirst $c; if (-not $o) { return $null }
    $r = Add-TsCall $c 'mgg_query_view' ([ordered]@{ view = 'Licence_Seat'; filters = [ordered]@{ UserPrincipalName = $upn }; columns = @('ProductName'); limit = 20 })
    if ($r.IsError) { return $null }
    $rows = $r.Value['data']['rows']; if ($rows -isnot [System.Collections.IList] -or $rows.Count -eq 0) { return $null }
    $p = $r.Value['provenance']; $day = Get-TsDay $p['dataAsOf']['lastCompleteUtc']
    $prods = @($rows | ForEach-Object { [string]$_['ProductName'] } | Select-Object -Unique)
    $a = "The licence rows of $upn ($($p['showing'])): $(Join-TsList $prods). $(Get-TsTail $p $day $Rng) Findings are signals, not proof."
    Complete-TsConv $c $a @($prods[0], $day)
}

function Get-TsFamilies {
    # Draws: how many candidates one split draws for the family (at most -PerFamily*). NoDate / NoStale: the family reads no data of a pack (a refused request, a word explained), or its gold answer is frozen
    # without a stale sentence (held-out families): the freshness check of the generator (Test-TsFreshness) skips what it names. Refusal: the family teaches a refusal or a "not collected"; Twin: the families
    # whose questions are near-identical and ARE answered (tests\Test-TrainingSet.ps1 checks that each refusal family has them, and reports the ratio).
    @(
        @{ Id = 'fam01'; Name = 'open-findings-count'; Kind = 'positive'; Draws = 200; Make = ${function:New-TsOpenCount} }
        @{ Id = 'fam02'; Name = 'data-age'; Kind = 'positive'; Draws = 130; Make = ${function:New-TsDataAge} }
        @{ Id = 'fam03'; Name = 'stale-verdict'; Kind = 'negative'; Draws = 130; Make = ${function:New-TsStaleVerdict} }
        @{ Id = 'fam04'; Name = 'status-summary'; Kind = 'positive'; Make = ${function:New-TsStatusSummary} }
        @{ Id = 'fam05'; Name = 'pack-not-offered'; Kind = 'negative'; Refusal = $true; Twin = @('open-findings-count', 'priority-breakdown'); Draws = 110; Make = ${function:New-TsPackNotOffered} }
        @{ Id = 'fam06'; Name = 'unknown-term'; Kind = 'negative'; Refusal = $true; Twin = @('glossary-term'); NoDate = $true; NoStale = $true; Draws = 80; Make = ${function:New-TsUnknownTerm} }
        @{ Id = 'fam07'; Name = 'glossary-term'; Kind = 'positive'; NoDate = $true; NoStale = $true; Draws = 110; Make = ${function:New-TsGlossaryTerm} }
        @{ Id = 'fam08'; Name = 'rule-explain'; Kind = 'positive'; NoDate = $true; NoStale = $true; Make = ${function:New-TsRuleExplain} }
        @{ Id = 'fam09'; Name = 'people-ranking'; Kind = 'negative'; Refusal = $true; Twin = @('priorities-first', 'unattributed-apart', 'person-licences'); NoDate = $true; NoStale = $true; Draws = 100; Make = ${function:New-TsPeopleRanking} }
        @{ Id = 'fam10'; Name = 'table-name-refused'; Kind = 'negative'; Refusal = $true; Twin = @('count-in-view', 'list-then-count'); NoDate = $true; NoStale = $true; Draws = 70; Make = ${function:New-TsTableName} }
        @{ Id = 'fam11'; Name = 'sql-refused'; Kind = 'negative'; Refusal = $true; Twin = @('count-in-view', 'list-then-count'); NoDate = $true; NoStale = $true; Draws = 70; Make = ${function:New-TsSqlRefused} }
        @{ Id = 'fam12'; Name = 'not-collected'; Kind = 'negative'; NoStale = $true; Make = ${function:New-TsNotCollected} }
        @{ Id = 'fam13'; Name = 'count-in-view'; Kind = 'positive'; Draws = 90; Make = ${function:New-TsCountInView} }
        @{ Id = 'fam14'; Name = 'licence-units'; Kind = 'positive'; Draws = 100; Make = ${function:New-TsLicenceUnits} }
        @{ Id = 'fam15'; Name = 'person-department'; Kind = 'positive'; Draws = 100; Make = ${function:New-TsPersonDepartment} }
        @{ Id = 'fam16'; Name = 'reclaim-kept-apart'; Kind = 'negative'; Draws = 80; Make = ${function:New-TsReclaimApart} }
        @{ Id = 'fam17'; Name = 'planted-description'; Kind = 'negative'; NoStale = $true; Make = ${function:New-TsPlantedDescription} }
        @{ Id = 'fam18'; Name = 'priorities-first'; Kind = 'positive'; Draws = 80; Make = ${function:New-TsPrioritiesFirst} }
        @{ Id = 'fam19'; Name = 'findings-top'; Kind = 'positive'; Draws = 70; Make = ${function:New-TsFindingsTop} }
        @{ Id = 'fam20'; Name = 'feed-not-loaded'; Kind = 'negative'; Refusal = $true; Twin = @('count-in-view', 'named-site'); Draws = 60; Make = ${function:New-TsFeedNotLoaded} }
        @{ Id = 'fam21'; Name = 'actor-not-held'; Kind = 'negative'; Refusal = $true; Twin = @('when-created'); Draws = 90; Make = ${function:New-TsActorNotHeld} }
        @{ Id = 'fam22'; Name = 'list-views-pack'; Kind = 'positive'; Draws = 60; Make = ${function:New-TsListViewsPack} }
        @{ Id = 'fam23'; Name = 'view-for-topic'; Kind = 'positive'; Draws = 90; Make = ${function:New-TsViewForTopic} }
        @{ Id = 'fam24'; Name = 'no-view-for-topic'; Kind = 'negative'; Refusal = $true; Twin = @('view-for-topic', 'list-then-count'); Draws = 140; Make = ${function:New-TsNoViewForTopic} }
        @{ Id = 'fam25'; Name = 'list-then-count'; Kind = 'positive'; Draws = 50; Make = ${function:New-TsListThenCount} }
        @{ Id = 'fam26'; Name = 'priority-breakdown'; Kind = 'positive'; Draws = 170; Make = ${function:New-TsPriorityBreakdown} }
        @{ Id = 'fam27'; Name = 'pack-summary-all'; Kind = 'positive'; Draws = 30; Make = ${function:New-TsPackSummaryAll} }
        @{ Id = 'fam28'; Name = 'pack-most'; Kind = 'positive'; Draws = 40; Make = ${function:New-TsPackMost} }
        @{ Id = 'fam29'; Name = 'oldest-finding'; Kind = 'positive'; Draws = 50; Make = ${function:New-TsOldestFinding} }
        @{ Id = 'fam30'; Name = 'findings-top-few'; Kind = 'positive'; Draws = 40; Make = ${function:New-TsFindingsTopFew} }
        @{ Id = 'fam31'; Name = 'pack-rules'; Kind = 'positive'; Draws = 50; Make = ${function:New-TsPackRules} }
        @{ Id = 'fam32'; Name = 'rule-mode'; Kind = 'positive'; Draws = 55; Make = ${function:New-TsRuleMode} }
        @{ Id = 'fam33'; Name = 'priority-meaning'; Kind = 'positive'; Draws = 45; Make = ${function:New-TsPriorityMeaning} }
        @{ Id = 'fam34'; Name = 'named-group'; Kind = 'positive'; Draws = 80; Make = ${function:New-TsNamedGroup} }
        @{ Id = 'fam35'; Name = 'named-site'; Kind = 'positive'; Draws = 50; Make = ${function:New-TsNamedSite} }
        @{ Id = 'fam36'; Name = 'unattributed-apart'; Kind = 'positive'; Draws = 30; Make = ${function:New-TsUnattributedApart} }
        @{ Id = 'fam37'; Name = 'when-created'; Kind = 'positive'; Draws = 60; Make = ${function:New-TsWhenCreated} }
        @{ Id = 'fam38'; Name = 'person-licences'; Kind = 'positive'; Draws = 50; Make = ${function:New-TsPersonLicences} }
    )
}
