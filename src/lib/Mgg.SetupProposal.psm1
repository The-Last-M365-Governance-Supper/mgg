# Mgg.SetupProposal.psm1 - what the Setup page of the console proposes (docs\console.md, "Setup": "Proposals").
#
# The rule of the product: facts are detected, meanings are proposed, a person confirms, and nothing is given a meaning by default.
# Here: a profile of a key (a property bag key of a site, or a column of a directory list) comes from the store (Get-MggKeyProfile,
# Get-MggColumnProfile); this module decides a CLASS from that evidence only, with a plain reason, ranks the candidates and writes the
# proposal in words. No store, no HTTP, no clock in here: the same profile and the same settings always give the same answer, so the tests
# can put a fixture in and check every threshold on both sides of its boundary.
#
# Classes (id: reason). The order is the order of the checks; the first that fits decides.
#   platform   Written by the platform          the name matches a pattern of the shipped, dated list (and the customer's own additions)
#   freetext   Free text                        a column declared as free text: only "filled on N%" is said, never more (columns only)
#   empty      Empty everywhere                 no object has a value
#   few        On very few objects              filled on less than FloorPercent of all objects
#   long       Long values                      the typical (average) value is at least LongLength characters
#   same       Same value everywhere            one single value on every object that has one
#   unique     Nearly unique per object         at least UniquePercent of the filled rows hold a value no other row holds, over at least UniqueMinRows rows
#   candidate  Candidate                        the rest, ranked by Score = share of objects filled * (1 - distinct values / filled rows)
# A person's answer is not a class of this module: "not now" and "never" are added by the caller (class later / never).
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:Defaults = [ordered]@{ MaxProposals = 10; FloorPercent = 5.0; UniquePercent = 90.0; UniqueMinRows = 10; LongLength = 200; ExampleCount = 5 }

$script:ClassReason = [ordered]@{
    platform  = 'Written by the platform'
    freetext  = 'Free text: never interpreted'
    empty     = 'Empty everywhere'
    few       = 'On very few objects'
    long      = 'Long values: not a classification'
    same      = 'Same value everywhere'
    unique    = 'Nearly unique per object: looks like an identifier or a date'
    candidate = 'Candidate'
    later     = 'Answered: not now'
    never     = 'Answered: never for this key'
    decided   = 'Already decided'
    waiting   = 'Candidate beyond the limit of proposals'
}

function Get-MggProposalClassReason { param([string]$Class) if ($script:ClassReason.Contains($Class)) { $script:ClassReason[$Class] } else { $Class } }
function Get-MggProposalClassOrder { @($script:ClassReason.Keys) }

function Get-MggProposalSetting {
    # The thresholds: the defaults, with -Override (a table such as the config's console.setupProposals) laid over them. A value that is not a number in its range is an
    # error that names it, never silently the default. Returns an ordered table with the six settings (MaxProposals, FloorPercent, UniquePercent, UniqueMinRows, LongLength, ExampleCount).
    [CmdletBinding()]
    param($Override)
    $s = [ordered]@{}
    foreach ($k in $script:Defaults.Keys) { $s[$k] = $script:Defaults[$k] }
    if ($null -eq $Override) { return $s }
    $ranges = @{ MaxProposals = @(1, 50); FloorPercent = @(0, 100); UniquePercent = @(1, 100); UniqueMinRows = @(2, 100000); LongLength = @(10, 100000); ExampleCount = @(0, 10) }
    foreach ($name in @($Override.Keys)) {
        $k = @($script:Defaults.Keys | Where-Object { $_ -ieq $name })[0]
        if (-not $k) { throw "setupProposals: unknown setting '$name'. Known: $($script:Defaults.Keys -join ', ')." }
        $v = $Override[$name]
        if (-not (($v -is [int] -or $v -is [long] -or $v -is [double] -or $v -is [decimal]) -and $v -ge $ranges[$k][0] -and $v -le $ranges[$k][1])) { throw "setupProposals: $k must be a number from $($ranges[$k][0]) to $($ranges[$k][1])." }
        $s[$k] = $(if ($script:Defaults[$k] -is [int]) { [int]$v } else { [double]$v })
    }
    $s
}

function ConvertTo-MggPlatformRegex {
    # A name pattern with * and ? to an anchored regular expression, case ignored. Everything else is literal.
    param([string]$Pattern)
    '^' + (([regex]::Escape($Pattern.Trim()) -replace '\\\*', '.*') -replace '\\\?', '.') + '$'
}

function Read-MggPlatformKeyFile {
    param([string]$Path, [string]$Origin)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try { $j = [IO.File]::ReadAllText($Path) | ConvertFrom-Json -AsHashtable } catch { throw "platform-keys: $Origin file is not valid JSON ($($_.Exception.Message))." }
    $list = @(foreach ($p in @($j['patterns'])) {
        if ($p -isnot [System.Collections.IDictionary] -or -not $p['pattern'] -or "$($p['pattern'])".Trim() -eq '') { throw "platform-keys: a pattern in the $Origin file has no 'pattern' text." }
        [pscustomobject]@{ Pattern = "$($p['pattern'])".Trim(); Regex = [regex]::new((ConvertTo-MggPlatformRegex "$($p['pattern'])"), 'IgnoreCase'); Certainty = $(if ($p['certainty']) { "$($p['certainty'])" } else { 'unmarked' }); Origin = [string]$p['origin']; From = $Origin }
    })
    [pscustomobject]@{ AsOf = [string]$j['asOf']; Patterns = $list }
}

function Get-MggPlatformKeyPattern {
    # The shipped list (-ShippedPath) and the customer's additions (-LocalPath, optional), as one list; the customer's can only add. Returns @{ AsOf; Patterns }.
    [CmdletBinding()]
    param([string]$ShippedPath, [string]$LocalPath)
    $a = Read-MggPlatformKeyFile $ShippedPath 'shipped'
    $b = Read-MggPlatformKeyFile $LocalPath 'customer'
    $all = @(); if ($a) { $all += @($a.Patterns) }; if ($b) { $all += @($b.Patterns) }
    @{ AsOf = $(if ($a) { $a.AsOf } else { '' }); Patterns = $all }
}

function Find-MggPlatformKey {
    # The first pattern the name matches, or $null.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Key, $Pattern)
    foreach ($p in @($Pattern)) { if ($p -and $p.Regex.IsMatch($Key)) { return $p } }
    $null
}

function Format-MggPercent {
    param([double]$Share)
    $p = $Share * 100
    if ($p -le 0) { return '0%' }
    if ($p -lt 1) { return '<1%' }
    if ($p -gt 99 -and $p -lt 100) { return '99%' }
    '{0}%' -f [int][math]::Round($p, [MidpointRounding]::AwayFromZero)
}

function Format-MggValueCount {
    param([long]$N)
    if ($N -eq 1) { return '1 value' }
    "$N different values"
}

function Get-MggProfileFact {
    # What the evidence says, in numbers, for a key profile (Get-MggKeyProfile: Rows, Objects, FilledObjects, EmptyRows, Distinct, AvgLength) or a column profile
    # (Get-MggColumnProfile: Filled, Distinct, AvgLength). FilledRows = rows that hold a value; Share = filled objects / all objects.
    param($Profile, [long]$TotalObjects)
    $isKey = $null -ne $Profile.Rows
    $filledRows = if ($isKey) { [long]$Profile.Rows - [long]$Profile.EmptyRows } else { [long]$Profile.Filled }
    $filledObj = if ($isKey) { [long]$Profile.FilledObjects } else { [long]$Profile.Filled }
    $share = if ($TotalObjects -gt 0) { [math]::Min(1.0, $filledObj / [double]$TotalObjects) } else { 0.0 }
    $emptyShare = if ($isKey -and [long]$Profile.Rows -gt 0) { [long]$Profile.EmptyRows / [double]$Profile.Rows } else { 0.0 }
    $distinct = [long]$Profile.Distinct
    $sep = if ($filledRows -gt 0) { [math]::Max(0.0, 1.0 - $distinct / [double]$filledRows) } else { 0.0 }
    [pscustomobject]@{ FilledRows = $filledRows; FilledObjects = $filledObj; Share = $share; EmptyShare = $emptyShare; Distinct = $distinct; Separation = $sep; Score = $share * $sep; AvgLength = [double]$Profile.AvgLength }
}

function Get-MggKeyClass {
    # The class of one key or column, from the evidence alone. -Profile as above; -Name the key or column name; -Platform the pattern list; -FreeText for a column declared as free text.
    # Returns @{ Class; Reason; Score; Fact }. Boundaries: few = share below FloorPercent (exactly the floor is not few); long = average length at least LongLength;
    # unique = distinct / filled rows at least UniquePercent and at least UniqueMinRows filled rows.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Profile, [Parameter(Mandatory)][long]$TotalObjects, [Parameter(Mandatory)]$Setting, [string]$Name, $Platform, [switch]$FreeText)
    $f = Get-MggProfileFact $Profile $TotalObjects
    $class = 'candidate'
    if ($Name -and (Find-MggPlatformKey -Key $Name -Pattern $Platform)) { $class = 'platform' }
    elseif ($FreeText) { $class = 'freetext' }
    elseif ($f.FilledRows -eq 0) { $class = 'empty' }
    elseif ($f.Share * 100 -lt [double]$Setting.FloorPercent) { $class = 'few' }
    elseif ($f.AvgLength -ge [double]$Setting.LongLength) { $class = 'long' }
    elseif ($f.Distinct -le 1) { $class = 'same' }
    elseif ($f.FilledRows -ge [long]$Setting.UniqueMinRows -and ($f.Distinct / [double]$f.FilledRows) * 100 -ge [double]$Setting.UniquePercent) { $class = 'unique' }
    @{ Class = $class; Reason = (Get-MggProposalClassReason $class); Score = $(if ($class -eq 'candidate') { $f.Score } else { 0.0 }); Fact = $f }
}

function Format-MggExample {
    param($Example, [int]$Take = 3)
    $t = @($Example | Select-Object -First $Take | ForEach-Object { $v = [string]$_.Value; if ($v.Length -gt 40) { $v = $v.Substring(0, 37) + '...' }; "$v ($($_.Count))" })
    $t -join ', '
}

function Get-MggProposalText {
    # The proposal in words, built from the evidence only. -Subject: the name shown ("Classification" or "Extension attribute 3"); -Noun: sites, people, mailboxes...
    # -Kind key: "Filled on 77% of sites with 4 different values (examples: A (120), B (80)). It looks like a classification. Use it as a column?"
    # -Kind column: "<Subject> is filled for 92% of people and has 11 different values (examples: ...). It looks like a classification. What does it mean in your organisation?"
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Profile, [Parameter(Mandatory)][long]$TotalObjects, [string]$Subject, [string]$Noun = 'objects', [ValidateSet('key', 'column')][string]$Kind = 'key')
    $f = Get-MggProfileFact $Profile $TotalObjects
    $pct = Format-MggPercent $f.Share
    $vals = Format-MggValueCount $f.Distinct
    $ex = Format-MggExample $Profile.Examples
    $exText = if ($ex) { " (examples: $ex)" } else { '' }
    $shape = if ($f.Distinct -le 12) { 'It looks like a classification: a few values shared by many.' } else { 'It has many values, each shared by several: it may be a code list.' }
    $empty = if ($f.EmptyShare -gt 0) { " $(Format-MggPercent $f.EmptyShare) of the rows that carry it are empty." } else { '' }
    if ($Kind -eq 'key') { return "Filled on $pct of $Noun with $vals$exText. $shape$empty Use it as a column?" }
    "$Subject is filled for $pct of $Noun and has $vals$exText. $shape What does it mean in your organisation?"
}

function Get-MggAsideText {
    # One line for a key or column that is not proposed: what the evidence says, no more.
    param([string]$Class, $Profile, [long]$TotalObjects, [string]$Noun = 'objects')
    $f = Get-MggProfileFact $Profile $TotalObjects
    $pct = Format-MggPercent $f.Share
    switch ($Class) {
        'freetext' { "Filled on $pct of $Noun. Free text is not interpreted." }
        'empty'    { "No value on any of the $Noun." }
        'few'      { "Filled on $pct of $Noun." }
        'long'     { "Values are about $([int][math]::Round($f.AvgLength)) characters long, filled on $pct of $Noun." }
        'same'     { "The same value on all $($f.FilledObjects) $Noun that have one." }
        'unique'   { "$($f.Distinct) different values on $($f.FilledRows) rows." }
        default    { "Filled on $pct of $Noun with $(Format-MggValueCount $f.Distinct)." }
    }
}

function Get-MggProposalSet {
    # Classes a list of profiles and splits it into the proposals (at most Setting.MaxProposals candidates, best Score first, name as the tie-break) and the rest.
    # -Item: one hashtable per key or column: @{ Name; Label; Profile; FreeText (optional) }. -Remembered: lower-case name -> 'later' | 'never' | 'decided' (what a person
    # answered or what is already set); those are never proposed and sit in the rest under their own class. Returns
    # @{ Proposals = @(@{ Name; Label; Class; Score; Profile; Text }); Aside = @(@{ Name; Label; Class; Reason; Profile; Text }); Counts = @{ <class> = n }; Candidates = <all candidates> }.
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()]$Item, [Parameter(Mandatory)][long]$TotalObjects, [Parameter(Mandatory)]$Setting, $Platform, [hashtable]$Remembered = @{}, [string]$Noun = 'objects', [ValidateSet('key', 'column')][string]$Kind = 'key')
    $cand = [System.Collections.Generic.List[object]]::new(); $aside = [System.Collections.Generic.List[object]]::new()
    $counts = [ordered]@{}; foreach ($c in (Get-MggProposalClassOrder)) { $counts[$c] = 0 }
    foreach ($it in @($Item)) {
        $name = [string]$it.Name
        $lbl = if ($it.Label) { [string]$it.Label } else { $name }
        $r = $null
        $mem = $Remembered[$name.ToLowerInvariant()]
        if ($mem) { $r = @{ Class = [string]$mem; Reason = (Get-MggProposalClassReason $mem); Score = 0.0 } }
        else { $r = Get-MggKeyClass -Profile $it.Profile -TotalObjects $TotalObjects -Setting $Setting -Name $name -Platform $Platform -FreeText:([bool]$it.FreeText) }
        $counts[$r.Class] = 1 + [int]$counts[$r.Class]
        if ($r.Class -eq 'candidate') { $cand.Add(@{ Name = $name; Label = $lbl; Class = 'candidate'; Score = [double]$r.Score; Profile = $it.Profile }) }
        else { $aside.Add(@{ Name = $name; Label = $lbl; Class = $r.Class; Reason = $r.Reason; Score = 0.0; Profile = $it.Profile; Text = (Get-MggAsideText -Class $r.Class -Profile $it.Profile -TotalObjects $TotalObjects -Noun $Noun) }) }
    }
    $ranked = @($cand | Sort-Object @{ Expression = { $_.Score }; Descending = $true }, @{ Expression = { $_.Name }; Descending = $false })
    $max = [int]$Setting.MaxProposals
    $props = @($ranked | Select-Object -First $max)
    foreach ($p in $props) { $p.Text = Get-MggProposalText -Profile $p.Profile -TotalObjects $TotalObjects -Subject $p.Label -Noun $Noun -Kind $Kind }
    foreach ($p in @($ranked | Select-Object -Skip $max)) {
        # more candidates than the cap: they wait, with their own reason, and are picked by hand like any key set aside
        $counts['candidate'] = [int]$counts['candidate'] - 1
        $counts['waiting'] = 1 + [int]$counts['waiting']
        $aside.Add(@{ Name = $p.Name; Label = $p.Label; Class = 'waiting'; Reason = "Candidate below the first $max"; Score = $p.Score; Profile = $p.Profile; Text = (Get-MggAsideText -Class 'candidate' -Profile $p.Profile -TotalObjects $TotalObjects -Noun $Noun) })
    }
    @{ Proposals = $props; Aside = @($aside); Counts = $counts; Candidates = $ranked.Count }
}

Export-ModuleMember -Function Get-MggProposalSetting, Get-MggPlatformKeyPattern, Find-MggPlatformKey, Get-MggKeyClass, Get-MggProposalText, Get-MggProposalSet, Get-MggProposalClassReason, Get-MggProposalClassOrder, Format-MggPercent, Get-MggProfileFact, Format-MggValueCount
