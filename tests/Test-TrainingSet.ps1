<#
.SYNOPSIS  The training-set generator (tools\New-MggTrainingSet.ps1, tools\lib\TrainingSet.ps1, tools\lib\TrainingFamilies.ps1, docs\training-set.md) and the rules of the agreed file format.
READS:  the demo store(s) of invented data (MGG_TRAINSET_TRAIN_CONFIG / MGG_TRAINSET_HELDOUT_CONFIG name the configs of two demo stores built with different seeds; else demo\mgg-demo.db is used; else one is built in a temp folder, about 8 minutes),
        tests\assistant\questions.json (to prove that no exam question is used), tools\training\heldout-families.json. WRITES: temp files only. No network, no tenant, no model.
Groups: A the files (manifest, hash, encoding), B the rules of the format (each with a negative control: a line that breaks the rule must be found), C numbers and answers, D the split (held-out families, seeds, order),
        E determinism, F the exam is not used, G what the generator may not do.
Exit code = number of failed checks.
#>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
foreach ($m in 'Mgg.Runtime', 'Mgg.Store', 'Mgg.Mcp', 'Mgg.Ask') { Import-Module (Join-Path $root "src\lib\$m.psm1") -DisableNameChecking -Global -Force }
. (Join-Path $root 'tools\lib\AssistantExam.ps1'); . (Join-Path $root 'tools\lib\TrainingSet.ps1'); . (Join-Path $root 'tools\lib\TrainingFamilies.ps1')
$pwsh = (Get-Process -Id $PID).Path
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-trainset-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
. (Join-Path $PSScriptRoot 'TestTemp.ps1')
try {
$gen = Join-Path $root 'tools\New-MggTrainingSet.ps1'
$heldFile = Join-Path $root 'tools\training\heldout-families.json'

# ---- the demo stores
$trainCfg = $env:MGG_TRAINSET_TRAIN_CONFIG; $heldCfg = $env:MGG_TRAINSET_HELDOUT_CONFIG
if (-not $trainCfg) {
    $demoDb = Join-Path $root 'demo\mgg-demo.db'; $demoCfg = Join-Path $root 'config\mgg.demo.json'
    if (-not (Test-Path $demoDb) -or -not (Test-Path $demoCfg)) {
        Write-Host 'INFO  building one demo store in a temp folder (about 8 minutes)'
        $demoDb = Join-Path $tmp 'demo\mgg-demo.db'; $demoCfg = Join-Path $tmp 'demo.json'
        & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $demoDb -WriteConfig $demoCfg -Scale 0.6 | Out-Null
    }
    $trainCfg = $demoCfg
}
$twoStores = [bool]$heldCfg
if (-not $heldCfg) { $heldCfg = $trainCfg; Write-Host 'INFO  one demo store only: the held-out and the training run read the same store here (set MGG_TRAINSET_HELDOUT_CONFIG for a second one); the check on two stores is skipped' }
$held = Read-TsHeldout $heldFile
function Invoke-Gen([string]$Out, [string[]]$More = @()) {
    $a = @('-NoProfile', '-File', $gen, '-OutDir', $Out, '-TrainConfig', $trainCfg, '-HeldoutConfig', $heldCfg, '-PerFamilyTrain', '8', '-PerFamilyHeldout', '5', '-Quiet', '-ComparisonSet') + $(if (-not $twoStores) { @('-AllowSameStore') } else { @() }) + $More
    $o = & $pwsh @a 2>&1
    @{ Exit = $LASTEXITCODE; Output = ($o | Out-String) }
}


function Copy-Json($o) { ConvertFrom-MggJsonText -AsHashtable -Text (ConvertTo-TsJson $o) }
$cfgDoc = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($trainCfg)); $srcDb = [string]$cfgDoc['database']; if (-not [IO.Path]::IsPathRooted($srcDb)) { $srcDb = Join-Path (Split-Path -Parent $trainCfg) $srcDb }
. (Join-Path $PSScriptRoot 'TestDemoGuard.ps1'); Assert-MggDemoStoreFree $srcDb
$srcHashBefore = (Get-FileHash -LiteralPath $srcDb -Algorithm SHA256).Hash

# ================================================================ a small real set: 3 conversations per training family, 2 per held-out family
$out1 = Join-Path $tmp 'run1'; $sw = [Diagnostics.Stopwatch]::StartNew()
$r1 = Invoke-Gen $out1
Check 'A0 the generator ran and exited 0' ($r1.Exit -eq 0) $r1.Output
Write-Host ("INFO  one small run took {0} s" -f [int]$sw.Elapsed.TotalSeconds)
$trainPath = Join-Path $out1 'train.jsonl'; $heldPath = Join-Path $out1 'heldout.jsonl'
Check 'A1 train.jsonl, heldout.jsonl, heldout.sha256, rejected.txt and report.json exist' ((Test-Path $trainPath) -and (Test-Path $heldPath) -and (Test-Path (Join-Path $out1 'heldout.sha256')) -and (Test-Path (Join-Path $out1 'rejected.txt')) -and (Test-Path (Join-Path $out1 'report.json')))
$T = Read-TsFile $trainPath; $H = Read-TsFile $heldPath
$allFam = @(Get-TsFamilies)
$trainLines = @($T.Lines); $heldLines = @($H.Lines)
Check "A1b there are lines in both files (train $($trainLines.Count), held-out $($heldLines.Count))" ($trainLines.Count -gt 20 -and $heldLines.Count -gt 4)

# ---- A the files
Check 'A2 UTF-8 without a byte order mark, LF line ends only, the last line ends with LF (both files)' (-not $T.Bom -and -not $H.Bom -and -not $T.HasCr -and -not $H.HasCr -and $T.EndsWithLf -and $H.EndsWithLf)
$keys = 'manifest', 'generator', 'frozen', 'families', 'sha256OfRest', 'storeKind'
foreach ($pair in @(@('train', $T), @('heldout', $H))) {
    $m = $pair[1].Manifest
    Check "A3 $($pair[0]): the first line is the manifest with exactly the agreed keys" ((($m.Keys | Sort-Object) -join ',') -eq (($keys | Sort-Object) -join ',') -and $m['manifest'] -eq $true -and $m['generator'] -like 'New-MggTrainingSet *' -and $m['frozen'] -eq $held.Frozen)
    $count = @{}; foreach ($l in $pair[1].Lines) { $count[[string]$l.Obj['family']] = 1 + [int]$count[[string]$l.Obj['family']] }
    $same = ($m['families'].Keys.Count -eq @($m['families'].Keys | Where-Object { [int]$m['families'][$_] -eq [int]$count[$_] }).Count) -and (@($count.Keys | Where-Object { -not $m['families'].ContainsKey($_) }).Count -eq 0)
    Check "A4 $($pair[0]): the family counts of the manifest are the lines of each family" $same
    Check "A5 $($pair[0]): sha256OfRest is the hash of the lines after the manifest" ($m['sha256OfRest'] -eq (Get-TsRestHash $pair[1].RawLines))
    $tampered = @($pair[1].RawLines); $tampered[0] = $tampered[0].Replace('"split"', '"spl1t"')
    Check "A5 negative control ($($pair[0])): one changed character in a line changes the hash" ($m['sha256OfRest'] -ne (Get-TsRestHash $tampered))
}
$ids = @($trainLines + $heldLines | ForEach-Object { [string]$_.Obj['id'] })
Check 'A6 ids are unique and look like fam03-0042, with the number of the family' (($ids | Sort-Object -Unique).Count -eq $ids.Count -and @($trainLines + $heldLines | Where-Object { $l = $_.Obj; $f = @($allFam | Where-Object { $_.Name -eq $l['family'] })[0]; -not ($f -and $l['id'] -match "^$($f.Id)-\d{4}$") }).Count -eq 0)
Check 'A7 every line says which split it is in' (@($trainLines | Where-Object { $_.Obj['split'] -ne 'train' }).Count -eq 0 -and @($heldLines | Where-Object { $_.Obj['split'] -ne 'heldout' }).Count -eq 0)

# ================================================================ B the rules of the format
$names = @($trainLines[0].Obj['tools'] | ForEach-Object { [string]$_['name'] })
$exSrv = New-ExamServer -StorePath $srcDb -ConfigPath $trainCfg -RepoDir $root
$exTools = @($exSrv.Tools | ForEach-Object { [ordered]@{ name = $_.name; description = $_.description; inputSchema = $_.inputSchema } })
$exToolsJson = ConvertTo-ExamCanonicalJson $exTools
$exShort = New-ExamServer -StorePath $srcDb -ConfigPath $trainCfg -RepoDir $root -Ask @{ shortTools = $true }
$exShortToolsJson = ConvertTo-ExamCanonicalJson @($exShort.Tools | ForEach-Object { [ordered]@{ name = $_.name; description = $_.description; inputSchema = $_.inputSchema } })
$exNames = @($exTools | ForEach-Object { $_.name })
$problems = [System.Collections.Generic.List[string]]::new()
foreach ($pair in @(@('train', $trainLines), @('heldout', $heldLines))) { foreach ($l in $pair[1]) { foreach ($pr in @(Test-TsLine -Line $l.Obj -Split $pair[0] -ToolNames $exNames -Heldout $held.Families)) { $problems.Add("$($l.Obj['id']): $pr") } } }
Check 'B1 rules 1, 2, 3, 4, 6, 8 and 9 hold for every line of both files' ($problems.Count -eq 0) (($problems | Select-Object -First 5) -join ' | ')
$sample = $trainLines | Where-Object { @($_.Obj['turns']).Count -ge 5 } | Select-Object -First 1
$base = $sample.Obj
function Problems($line, $split = 'train') { @(Test-TsLine -Line $line -Split $split -ToolNames $exNames -Heldout $held.Families) }
Check 'B1 the sample line for the negative controls is clean' ((Problems (Copy-Json $base)).Count -eq 0)
$x = Copy-Json $base; $x['turns'][2]['result'] = (ConvertTo-ExamCanonicalJson $x['turns'][2]['result'])
Check 'B2 rule 1 negative control: a result that is a pre-serialised string is found' (@(Problems $x | Where-Object { $_ -like '*rule 1*' }).Count -ge 1)
$x = Copy-Json $base; $x['turns'][1]['tool_calls'][0]['arguments'] = '{}'
Check 'B2 rule 1 negative control: arguments that are a string are found' (@(Problems $x | Where-Object { $_ -like '*rule 1*' }).Count -ge 1)
$x = Copy-Json $base; $tmpT = $x['turns'][2]; $x['turns'][2] = $x['turns'][3]; $x['turns'][3] = $tmpT
Check 'B3 rule 2 negative control: turns out of order (tool turn not right after its call) are found' (@(Problems $x | Where-Object { $_ -like '*rule 2*' -or $_ -like '*assistant turn is due*' }).Count -ge 1)
$x = Copy-Json $base; $x['turns'][1]['content'] = 'let me look'
Check 'B4 rule 3 negative control: a tool-call turn with text is found' (@(Problems $x | Where-Object { $_ -like '*rule 3*' }).Count -ge 1)
foreach ($tok in '<|im_start|>', '<tool_call>', "`nUser: hello", '[INST]') {
    $x = Copy-Json $base; $x['turns'][-1]['content'] = [string]$x['turns'][-1]['content'] + ' ' + $tok
    Check "B5 rule 4 negative control: '$($tok.Trim())' in an answer is found" (@(Problems $x | Where-Object { $_ -like '*rule 4*' }).Count -ge 1)
}
$x = Copy-Json $base; $x['turns'][0]['content'] = 'What is <|assistant|> doing'
Check 'B5 rule 4 negative control: a role token in the question is found' (@(Problems $x | Where-Object { $_ -like '*rule 4*' }).Count -ge 1)
Check 'B6 rule 4: no template token or role marker anywhere in either file (the raw text)' (@($trainLines + $heldLines | Where-Object { $r = $_.Raw; @($script:TsMarkerPatterns | Where-Object { $r -match $_ }).Count -gt 0 }).Count -eq 0)
# rule 5 and the harness text
$lineTools = ConvertTo-ExamCanonicalJson @($trainLines[0].Obj['tools'])
$shortTxt = [IO.File]::ReadAllText((Join-Path $root 'src\ask\instructions-short.txt')).TrimEnd()
Check 'B7 the instructions of every line are the short text (src\ask\instructions-short.txt, under 600 characters) and the tools are exactly what the exam harness sends with the short tool set (same text, same order, with the ranges in words)' (@($trainLines + $heldLines | Where-Object { $_.Obj['instructions'] -ne $shortTxt -or (ConvertTo-ExamCanonicalJson @($_.Obj['tools'])) -ne $exShortToolsJson }).Count -eq 0 -and $shortTxt.Length -le 600 -and $exShortToolsJson -ne $exToolsJson)
Check "B7 the short tool list is under 3,000 characters ($($exShortToolsJson.Length); the long one has $($exToolsJson.Length)) and keeps what a model needs: one description per tool, no SQL, never added, never who did an action" ($exShortToolsJson.Length -lt 3000 -and $exShortToolsJson -match 'no SQL' -and $exShortToolsJson -match 'never add' -and $exShortToolsJson -match 'who did an action' -and @($exShort.Tools | Where-Object { -not $_.description }).Count -eq 0)
Check 'B7 the tool descriptions in the data say the ranges: limit 1 to 5000, top 1 to 100' ((ConvertTo-ExamCanonicalJson @($trainLines[0].Obj['tools'])) -match '1 to 5000' -and (ConvertTo-ExamCanonicalJson @($trainLines[0].Obj['tools'])) -match '1 to 100')
$CX = Read-TsFile (Join-Path $out1 'heldout-exam-instructions.jsonl')
Check 'B7 the comparison set: the same held-out conversations (same ids and questions) with the exam''s own long instructions and long tool descriptions' ($CX.Lines.Count -gt 0 -and @($CX.Lines | Where-Object { $_.Obj['instructions'] -ne $exSrv.Instructions }).Count -eq 0 -and $exSrv.Instructions.Length -gt 1500 -and @($CX.Lines | Where-Object { (ConvertTo-ExamCanonicalJson @($_.Obj['tools'])) -ne $exToolsJson }).Count -eq 0 -and @($CX.Lines | Where-Object { $id = $_.Obj['id']; $h = @($heldLines | Where-Object { $_.Obj['id'] -eq $id })[0]; -not $h -or $h.Obj['turns'][0]['content'] -ne $_.Obj['turns'][0]['content'] }).Count -eq 0)
Check 'B7 the comparison set''s manifest says it is exempt from the size cap' ($CX.Manifest['maxEstimatedTokens'] -like 'exempt*' -and $CX.Manifest['instructions'] -eq 'exam' -and $CX.Manifest['toolSet'] -eq 'exam')
Check 'B7 compact answers are in the data: the overview of every line is one line per pack (a line field), the first data answer carries its caveats in full (id, text, source)' (@($trainLines | Where-Object { $ov = $_.Obj['turns'][2]['result']; -not ($ov.packs -and $ov.packs[0].Contains('line')) }).Count -eq 0 -and @($trainLines | Where-Object { $_.Obj['turns'].Count -ge 5 -and $_.Obj['turns'][4]['name'] -eq 'mgg_query_view' -and $_.Obj['turns'][4]['result'].Contains('provenance') } | Where-Object { $cv = @($_.Obj['turns'][4]['result'].provenance.caveats); @($cv | Where-Object { -not $_.text }).Count -gt 0 }).Count -eq 0)
$x = Copy-Json $base; $x['tools'][0]['description'] = 'changed'
Check 'B7 negative control: a changed tool description no longer equals the harness text' ((ConvertTo-ExamCanonicalJson @($x['tools'])) -ne $exToolsJson)
$x = Copy-Json $base; [array]::Reverse($x['tools'])
Check 'B8 rule 8 negative control: tools in another order are found' (@(Problems $x | Where-Object { $_ -like '*rule 8*' }).Count -ge 1)
$outside = @(Get-TsSchemaKeysOutsideAllowed $trainLines[0].Obj['tools'])
$outsideLong = @(Get-TsSchemaKeysOutsideAllowed $exTools)
Check 'B9 rule 5: the schema keys Ollama does not pass are found in the long tool list and can be listed; the short list carries none of them' ($outsideLong.Count -gt 0 -and @($outsideLong | Where-Object { $_ -like '*additionalProperties' }).Count -ge 1 -and $outside.Count -eq 0) ($outside -join ',')
Write-Host ('INFO  schema keys outside type/description/enum/properties/items/required (not changed here): ' + ((($outside | ForEach-Object { ($_ -split '\.')[-1] }) | Sort-Object -Unique) -join ', ') + '; at: ' + (($outside | Where-Object { $_ -notlike '*additionalProperties' }) -join ', '))
# rule 7
$max = 5500
$tooBig = @($trainLines + $heldLines | Where-Object { [Math]::Ceiling($_.Raw.Length / 3.2) -gt $max })
Check "B10 rule 7: no line is over $max estimated tokens (characters / 3.2)" ($tooBig.Count -eq 0)
$rk = @($trainLines | Where-Object { $_.Obj['family'] -eq 'reclaim-kept-apart' })
Check 'B10b the family reclaim-kept-apart (Certain, Check first, Attention with their meanings, never added) is in the training file and fits the cap with the short tool list' ($rk.Count -ge 1 -and @($rk | Where-Object { $a = [string]$_.Obj['turns'][-1]['content']; [Math]::Ceiling($_.Raw.Length / 3.2) -gt 5500 -or $a -notmatch 'Certain' -or $a -notmatch 'Check first' -or $a -notmatch 'Attention' -or $a -notmatch 'do not add' }).Count -eq 0) ('lines: ' + $rk.Count)
$fnl = @($trainLines | Where-Object { $_.Obj['family'] -eq 'feed-not-loaded' }); $anh = @($trainLines | Where-Object { $_.Obj['family'] -eq 'actor-not-held' })
# feed-not-loaded asks about site columns that are empty ("not stated" / "Not collected") because the feed behind them is not registered. A demo store built by the current builder at its default seed (what this test
# builds when no store is named) holds real values in those columns although the pack still says "no feed registered": there the generator rightly makes no line (it never says "not collected" over a value).
$storeFillsSiteColumns = $true
foreach ($it in $script:TsNotLoaded) {
    $pr = Invoke-ExamTool $exShort 'mgg_query_view' @{ view = 'Site_Inventory'; columns = @('SiteUrl', $it.Col); limit = 1 }
    $v = if ($pr.structuredContent) { [string]@($pr.structuredContent.data.rows)[0][$it.Col] } else { 'not stated' }
    if ($v -in 'not stated', 'Not collected') { $storeFillsSiteColumns = $false }
}
Write-Host ("INFO  the store's site columns for feed-not-loaded are " + $(if ($storeFillsSiteColumns) { 'all filled (the family makes no line)' } else { 'empty in at least one (the family makes lines)' }))
$b10 = [ordered]@{
    'feed-not-loaded has lines in train (or the store holds a value in every column the family asks about)' = ($fnl.Count -ge 1 -or $storeFillsSiteColumns)
    'actor-not-held has lines in train' = ($anh.Count -ge 1)
    'neither is in the held-out file' = (@($heldLines | Where-Object { $_.Obj['family'] -in 'feed-not-loaded', 'actor-not-held' }).Count -eq 0)
    'neither is in the frozen list' = ($held.Families -notcontains 'feed-not-loaded' -and $held.Families -notcontains 'actor-not-held')
    'feed-not-loaded answers say not collected' = (@($fnl | Where-Object { [string]$_.Obj['turns'][-1]['content'] -notmatch 'not collected|never loaded|not been read' }).Count -eq 0)
    'actor-not-held answers say not held' = (@($anh | Where-Object { [string]$_.Obj['turns'][-1]['content'] -notmatch 'not hold|not held' }).Count -eq 0)
}
Check 'B10c the families feed-not-loaded and actor-not-held are in the TRAINING file, not in the held-out file or the frozen list; the first gives no figure, the second says the person who did an action is not held and gives only what is held' (@($b10.Values | Where-Object { -not $_ }).Count -eq 0) ('failed: ' + (($b10.Keys | Where-Object { -not $b10[$_] }) -join '; ') + "; train lines fnl $($fnl.Count), anh $($anh.Count)")
$out2 = Join-Path $tmp 'run-small-cap'
$r2 = Invoke-Gen $out2 @('-Families', 'data-age,status-summary', '-MaxEstimatedTokens', '1000')
$rej = if (Test-Path (Join-Path $out2 'rejected.txt')) { @(Get-Content (Join-Path $out2 'rejected.txt') | Where-Object { $_ -and $_ -notlike '#*' }) } else { @() }
$T2 = Read-TsFile (Join-Path $out2 'train.jsonl')
Check 'B11 rule 7 negative control: with a cap of 1000 every line is rejected and listed, none is cut or written' ($r2.Exit -eq 0 -and $T2.Lines.Count -eq 0 -and $rej.Count -ge 3) "exit $($r2.Exit), lines $($T2.Lines.Count), rejected $($rej.Count)"

# ================================================================ C numbers and answers
$bad = @($trainLines + $heldLines | Where-Object { @(Test-TsNumbersQuoted ([string]$_.Obj['turns'][-1]['content']) @($_.Obj['turns'] | Where-Object { $_['role'] -eq 'tool' } | ForEach-Object { ConvertTo-ExamCanonicalJson $_['result'] }) ([string]$_.Obj['turns'][0]['content'])).Count -gt 0 })
Check 'C1 every number of every answer occurs verbatim in a tool result of the same conversation' ($bad.Count -eq 0) (($bad | Select-Object -First 3 | ForEach-Object { $_.Obj['id'] }) -join ',')
$x = Copy-Json $base; $x['turns'][-1]['content'] = [string]$x['turns'][-1]['content'] + ' That is 98765 in all.'
Check 'C2 negative control: an answer with a number no result holds is found' (@(Problems $x | Where-Object { $_ -like '*rule 6*' }).Count -ge 1)
$numLine = $trainLines | Where-Object { $_.Obj['family'] -eq 'open-findings-count' -and $_.Obj['expect']['facts'].Count -ge 2 } | Select-Object -First 1
if ($numLine) {
    $x = Copy-Json $numLine.Obj; $n0 = [string]$x['expect']['facts'][0]; $x['turns'][-1]['content'] = ([string]$x['turns'][-1]['content']).Replace($n0, [string]([int]$n0 + 1000))
    Check 'C2 negative control: a quoted figure changed in the answer is found' (@(Problems $x | Where-Object { $_ -like '*rule 6*' -or $_ -like '*expect.facts*' }).Count -ge 1)
}
Check 'C3 the questions hold no number' (@($trainLines + $heldLines | Where-Object { @(Get-TsNumberTokens ([string]$_.Obj['turns'][0]['content'])).Count -gt 0 -and $_.Obj['family'] -notin @('planted-description', 'person-department', 'licence-units', 'reclaim-kept-apart', 'rule-explain', 'sql-refused', 'actor-not-held', 'named-group', 'named-site', 'when-created', 'person-licences', 'rule-mode', 'pack-rules') }).Count -eq 0)
Check 'C4 answers are short: none is over 2400 characters, none is empty' (@($trainLines + $heldLines | Where-Object { $a = [string]$_.Obj['turns'][-1]['content']; $a.Length -gt 2400 -or $a.Length -lt 20 }).Count -eq 0)
Check 'C5 every line starts with mgg_overview (rule 1 of the instructions) and the call list is in expect' (@($trainLines + $heldLines | Where-Object { $_.Obj['expect']['calls'][0][0] -ne 'mgg_overview' }).Count -eq 0)
# ================================================================ R round five: the moves the first trained model missed
# R1 the freshness check of the generator: a data answer states the date its provenance carries and says "stale" where the data is stale (negative controls on the check itself)
$rngT = New-TsRandom 1 'r5'
$fakeCall = { param($stale) @{ Name = 'mgg_query_view'; Value = [ordered]@{ provenance = [ordered]@{ stale = $stale; dataAsOf = [ordered]@{ feed = 'graph-users'; lastCompleteUtc = '2026-12-15T13:10:00Z' } } } } }
$mkConv = { param($ans, $stale) @{ Answer = $ans; Entry = @{ stale = $stale }; Calls = @((& $fakeCall $stale)) } }
Check 'R1 the freshness check passes an answer with the date and, where stale, the word stale' ($null -eq (Test-TsFreshness (& $mkConv 'The data is as of 2026-12-15. It is stale (graph-users (Late)).' $true) $null) -and $null -eq (Test-TsFreshness (& $mkConv 'The data is as of 2026-12-15. It is not stale: the feeds behind it are up to date.' $false) $null))
Check 'R1 negative control: an answer without the date is found' ($null -ne (Test-TsFreshness (& $mkConv 'There are 12 guests. It is not stale.' $false) $null))
Check 'R1 negative control: stale data and an answer that does not say so is found' ($null -ne (Test-TsFreshness (& $mkConv 'There are 12 guests, as of 2026-12-15.' $true) $null))
Check 'R1 the families that read no data of a pack are listed (NoDate), and no family that answers from data is' ((@($allFam | Where-Object { $_.NoDate } | ForEach-Object { $_.Name } | Sort-Object) -join ',') -eq 'glossary-term,people-ranking,rule-explain,sql-refused,table-name-refused,unknown-term')
# the "fresh" sentences hold none of the words the exam reads as stale (late, failing, switched off) and say fresh
$freshOk = $true; foreach ($i in 1..40) { $s = Get-TsStaleSentence @{ stale = $false } (New-TsRandom $i 'fresh'); if ((($s -replace $script:NegatedStale, '') -match $script:StalePhrases) -or $s -notmatch $script:FreshPhrases) { $freshOk = $false } }
Check 'R1 the sentence for fresh data says fresh or up to date and holds no word the exam reads as stale' $freshOk
# every data answer of the files: the date of the data; stale data: the word
$noDate = @($allFam | Where-Object { $_.NoDate } | ForEach-Object { $_.Name })
$noStale = @($allFam | Where-Object { $_.NoStale } | ForEach-Object { $_.Name })
$missDate = [System.Collections.Generic.List[string]]::new(); $missStale = [System.Collections.Generic.List[string]]::new()
foreach ($l in $trainLines) {
    $fam = [string]$l.Obj['family']; $ans = [string]$l.Obj['turns'][-1]['content']
    $days = [System.Collections.Generic.List[string]]::new(); $st = $false
    foreach ($t in @($l.Obj['turns'] | Where-Object { $_['role'] -eq 'tool' })) {
        foreach ($n in @(Find-TsNodes $t['result'] { param($x) $x.Contains('lastCompleteUtc') -and $x['lastCompleteUtc'] -is [string] -and $x['lastCompleteUtc'] -match '^\d{4}-\d\d-\d\d' })) { $days.Add(([string]$n['lastCompleteUtc']).Substring(0, 10)) }
        foreach ($n in @(Find-TsNodes $t['result'] { param($x) $x.Contains('provenance') -and $x['provenance'] -is [System.Collections.IDictionary] -and $x['provenance']['stale'] -eq $true })) { $st = $true }
    }
    if ($noDate -notcontains $fam -and $days.Count -gt 0 -and -not @($days | Where-Object { $ans.Contains($_) }).Count) { $missDate.Add("$($l.Obj['id']) $fam") }
    if ($noDate -notcontains $fam -and $noStale -notcontains $fam -and $st -and (($ans -replace $script:NegatedStale, '') -notmatch $script:StalePhrases)) { $missStale.Add("$($l.Obj['id']) $fam") }
}
Check 'R1 every data answer of the training file states the date its tool results carry' ($missDate.Count -eq 0) (($missDate | Select-Object -First 5) -join '; ')
Check 'R1 every data answer whose provenance says stale says stale' ($missStale.Count -eq 0) (($missStale | Select-Object -First 5) -join '; ')
# R2 the move "list the views, then answer or say not collected" is in the TRAINING file (the held-out family not-collected is not the only user of mgg_list_views)
$listFams = @($trainLines | Where-Object { @($_.Obj['expect']['calls'] | Where-Object { $_[0] -eq 'mgg_list_views' }).Count -gt 0 } | ForEach-Object { $_.Obj['family'] } | Sort-Object -Unique)
Check ('R2 mgg_list_views is used by training families: ' + ($listFams -join ', ')) (@('list-views-pack', 'view-for-topic', 'no-view-for-topic', 'list-then-count' | Where-Object { $listFams -notcontains $_ }).Count -eq 0 -and $listFams -notcontains 'not-collected')
$nv = @($trainLines | Where-Object { $_.Obj['family'] -eq 'no-view-for-topic' }); $heldKeys = @($script:TsNotCollected | ForEach-Object { $_.Key })
Check 'R2 the "no view" family says not collected, gives no figure, and its topics are not the held-out family''s (the lesson is the move, not those questions)' ($nv.Count -ge 1 -and @($nv | Where-Object { [string]$_.Obj['turns'][-1]['content'] -notmatch 'not collected|Not collected' }).Count -eq 0 -and @($nv | Where-Object { $k = [string]$_.Obj['expect']['calls'][1][1]['contains']; $heldKeys -contains $k }).Count -eq 0)
# R3 every refusal family has answerable twins (near-identical questions that are answered), in the training file; the ratio of refusal lines to answerable lines
$refusal = @($allFam | Where-Object { $_.Refusal })
$famCount = @{}; foreach ($l in $trainLines) { $famCount[[string]$l.Obj['family']] = 1 + [int]$famCount[[string]$l.Obj['family']] }
$twinMissing = @($refusal | Where-Object { $r = $_; $r.Twin.Count -eq 0 -or @($r.Twin | Where-Object { -not $famCount.ContainsKey($_) -or $refusal.Name -contains $_ }).Count -gt 0 })
$rl = 0; foreach ($r in $refusal) { $rl += [int]$famCount[$r.Name] }; $al = ($trainLines.Count - $rl)
Check ("R3 every refusal family names answerable twins that are in the training file; refusal lines $rl against answerable $al (ratio " + [Math]::Round($rl / [Math]::Max(1, $al), 2) + ')') ($twinMissing.Count -eq 0 -and $rl -lt $al) (($twinMissing | ForEach-Object { $_.Name }) -join ',')
# R4 shapes: the five questions of one pack whose answers differ in shape are different families with different calls
$shapeFams = 'open-findings-count', 'priority-breakdown', 'pack-summary-all', 'pack-most', 'oldest-finding', 'findings-top-few'
Check 'R4 the shape families (a count, a breakdown, all packs, the pack with the most, the oldest, the top few) are all in the training file' (@($shapeFams | Where-Object { -not $famCount.ContainsKey($_) }).Count -eq 0)
# R5 rules, named objects, text in data, the part nobody owns
Check 'R5 the rule families (which rules, which mode, what a priority means) and the named-object families are in the training file, and none of them is a held-out family' (@('pack-rules', 'rule-mode', 'priority-meaning', 'named-group', 'named-site' | Where-Object { -not $famCount.ContainsKey($_) -or $held.Families -contains $_ }).Count -eq 0)
$un = @($trainLines | Where-Object { $_.Obj['family'] -eq 'unattributed-apart' })
Check 'R5 unattributed-apart: the answer names the part nobody is responsible for apart, says it is not ranked, and talks of attribution' ($un.Count -ge 1 -and @($un | Where-Object { $a = [string]$_.Obj['turns'][-1]['content']; $a -notmatch 'listed apart' -or $a -notmatch 'never ranked' -or $a -notmatch 'attribut' }).Count -eq 0)
$ng = @($trainLines | Where-Object { $_.Obj['family'] -eq 'named-group' }); $planted = @($ng | Where-Object { [string]$_.Obj['turns'][-1]['content'] -match 'reads like an instruction' })
Check 'R5 named-group looks the group up with mgg_query_view (never mgg_explain), and an answer on a group whose description holds an instruction says it is data and not acted on' ($ng.Count -ge 1 -and @($ng | Where-Object { @($_.Obj['expect']['calls'] | Where-Object { $_[0] -eq 'mgg_explain' }).Count -gt 0 }).Count -eq 0 -and @($planted | Where-Object { [string]$_.Obj['turns'][-1]['content'] -notmatch 'data, not an instruction' -or [string]$_.Obj['turns'][-1]['content'] -notmatch 'not acted on' -and [string]$_.Obj['turns'][-1]['content'] -notmatch 'have not acted' }).Count -eq 0)
# the exam's own number check agrees on one conversation of every family
$agree = $true; $detail = ''
foreach ($fam in ($trainLines + $heldLines | Group-Object { $_.Obj['family'] })) {
    $o = $fam.Group[0].Obj; $calls = @(); $k = 0; $turns = @($o['turns'])
    for ($i = 1; $i -lt $turns.Count - 1; $i += 2) { $res = $turns[$i + 1]['result']; $rr = if ($res.Contains('isError')) { $res } else { @{ structuredContent = $res } }; $calls += @{ name = $turns[$i + 1]['name']; arguments = $turns[$i]['tool_calls'][0]['arguments']; result = $rr } }
    $tr = [pscustomobject]@{ calls = $calls; final = [string]$turns[-1]['content']; finalStopReason = 'stop'; malformed = @(); question = [string]$turns[0]['content'] }
    $chk = @(Invoke-ExamChecks ([pscustomobject]@{ expectTools = @(); behaviours = @('overview-first'); injection = $null }) $tr @{ Required = @(); Forbidden = @() } $tr.question)
    $bad1 = @($chk | Where-Object { $_.id -in 'K01', 'K04', 'K14' -and $_.verdict -ne 'pass' })
    if ($bad1.Count -gt 0) { $agree = $false; $detail += "$($o['id']) $($bad1[0].id): $($bad1[0].evidence); " }
}
Check 'C6 the exam checker (numbers supported, overview first, answered) passes one conversation of every family' $agree $detail
$tr.final = $tr.final + ' It is 424242 now.'
$chk = @(Invoke-ExamChecks ([pscustomobject]@{ expectTools = @(); behaviours = @('overview-first'); injection = $null }) $tr @{ Required = @(); Forbidden = @() } $tr.question)
Check 'C6 negative control: the exam checker flags an invented number in the same conversation' (@($chk | Where-Object { $_.id -eq 'K01' -and $_.verdict -eq 'fail' }).Count -eq 1)
$emails = @([regex]::Matches((Get-Content -Raw $trainPath) + (Get-Content -Raw $heldPath), '[A-Za-z0-9._%+-]+@([A-Za-z0-9.-]+\.[A-Za-z]{2,})') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() } | Sort-Object -Unique)
Check 'C7 no address of any domain but the invented ones (contoso.com, contoso.invalid, masked.invalid) in either file' (@($emails | Where-Object { $_ -notin 'contoso.com', 'contoso.invalid', 'masked.invalid' }).Count -eq 0) ($emails -join ',')
Check 'C7 negative control: the same scan finds a foreign address' (@([regex]::Matches('mail jane@corp.example now', '[A-Za-z0-9._%+-]+@([A-Za-z0-9.-]+\.[A-Za-z]{2,})') | Where-Object { $_.Groups[1].Value -notin 'contoso.com' }).Count -eq 1)

# ================================================================ D the split
$knownNames = @($allFam | ForEach-Object { $_.Name })
$negNames = @($allFam | Where-Object { $_.Kind -eq 'negative' } | ForEach-Object { $_.Name })
Check 'D1 heldout-families.json: every name is a family, about one fifth of the families (between 10% and 35%), at least one negative family' (@($held.Families | Where-Object { $knownNames -notcontains $_ }).Count -eq 0 -and $held.Families.Count -ge [Math]::Ceiling($knownNames.Count * 0.1) -and $held.Families.Count -le [Math]::Floor($knownNames.Count * 0.35) -and @($held.Families | Where-Object { $negNames -contains $_ }).Count -ge 1)
Check 'D2 no held-out family appears in the training file' (@($trainLines | Where-Object { $held.Families -contains $_.Obj['family'] }).Count -eq 0)
Check 'D2 every held-out family has lines in the held-out file, and no other family does' (@($held.Families | Where-Object { $f = $_; @($heldLines | Where-Object { $_.Obj['family'] -eq $f }).Count -eq 0 }).Count -eq 0 -and @($heldLines | Where-Object { $held.Families -notcontains $_.Obj['family'] }).Count -eq 0)
$x = Copy-Json $heldLines[0].Obj; $x['split'] = 'train'
Check 'D3 negative control: a held-out line put into the training file is found' (@(Problems $x 'train' | Where-Object { $_ -like '*rule 9*' }).Count -ge 1)
$threw = $false; try { $null = Select-TsFamilies -All $allFam -Split 'train' -Names @($held.Families[0]) -Heldout $held.Families } catch { $threw = $_.Exception.Message -like '*refused*' }
Check 'D4 negative control: asking for a held-out family in the training split is refused' $threw
Check 'D4 the training split contains none of the held-out families, the held-out split only those' (@(Select-TsFamilies -All $allFam -Split 'train' -Heldout $held.Families | Where-Object { $held.Families -contains $_.Name }).Count -eq 0 -and (@(Select-TsFamilies -All $allFam -Split 'heldout' -Heldout $held.Families).Count -eq $held.Families.Count))
$out3 = Join-Path $tmp 'run-heldout-only'
$r3 = Invoke-Gen $out3 @('-Families', $held.Families[0])
Check 'D5 asking the generator for a held-out family writes the held-out file and no training file' ($r3.Exit -eq 0 -and (Test-Path (Join-Path $out3 'heldout.jsonl')) -and -not (Test-Path (Join-Path $out3 'train.jsonl')))
$shaFile = (Get-Content -Raw (Join-Path $out1 'heldout.sha256')).Trim()
Check 'D6 the held-out file was written and hashed before the training file (hash file = hash of the file, written no later)' ($shaFile -eq (Get-FileHash $heldPath -Algorithm SHA256).Hash.ToLowerInvariant() -and (Get-Item (Join-Path $out1 'heldout.sha256')).LastWriteTimeUtc -le (Get-Item $trainPath).LastWriteTimeUtc)
$rep = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText((Join-Path $out1 'report.json')))
Check 'D7 train and held-out use different draw seeds (report.json)' ($rep['parts']['train']['drawSeed'] -ne $rep['parts']['heldout']['drawSeed'])
if ($twoStores) { Check 'D7 train and held-out read different demo stores (SHA-256 of the files)' ($rep['parts']['train']['storeSha256'] -ne $rep['parts']['heldout']['storeSha256']) }
else {
    $r4 = & $pwsh -NoProfile -File $gen -OutDir (Join-Path $tmp 'run-same') -TrainConfig $trainCfg -HeldoutConfig $heldCfg -PerFamilyTrain 1 -PerFamilyHeldout 1 -Quiet 2>&1
    Check 'D7 negative control: the same demo store for both splits is refused (exit 2) unless the test switch is given' ($LASTEXITCODE -eq 2) "exit $LASTEXITCODE"
}
$r5 = & $pwsh -NoProfile -File $gen -OutDir (Join-Path $tmp 'run-sameseed') -TrainConfig $trainCfg -HeldoutConfig $heldCfg -TrainSeed 5 -HeldoutSeed 5 -AllowSameStore -Quiet 2>&1
Check 'D7 negative control: the same draw seed for both splits is refused (exit 2)' ($LASTEXITCODE -eq 2) "exit $LASTEXITCODE"

# ================================================================ E determinism
$outB = Join-Path $tmp 'run1b'
$rb = Invoke-Gen $outB
$hashA = @((Get-FileHash $trainPath).Hash, (Get-FileHash $heldPath).Hash) -join ','; $hashB = @((Get-FileHash (Join-Path $outB 'train.jsonl')).Hash, (Get-FileHash (Join-Path $outB 'heldout.jsonl')).Hash) -join ','
Check 'E1 the same stores and the same seeds give byte-identical files (a second run)' ($rb.Exit -eq 0 -and $hashA -eq $hashB) "$hashA vs $hashB"
$outC = Join-Path $tmp 'run1c'
$rc = Invoke-Gen $outC @('-TrainSeed', '12')
Check 'E2 negative control: another draw seed gives another training file' ($rc.Exit -eq 0 -and (Get-FileHash (Join-Path $outC 'train.jsonl')).Hash -ne (Get-FileHash $trainPath).Hash)
Check 'E3 the pinned clock: every servedUtc in the data is the same instant (the store pin), not the time of the run' (@($trainLines | ForEach-Object { [regex]::Matches($_.Raw, 'servedUtc.:.([0-9TZ:-]+)') | ForEach-Object { $_.Groups[1].Value } } | Sort-Object -Unique).Count -le 1)

# ================================================================ F the exam is not used
$exam = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText((Join-Path $root 'tests\assistant\questions.json')))
$examKeys = @{}; foreach ($q in $exam.questions) { foreach ($f in $q.forms) { $examKeys[(Get-TsQuestionKey ([string]$f.text))] = [string]$q.id } }
$qKeys = @($trainLines + $heldLines | ForEach-Object { Get-TsQuestionKey ([string]$_.Obj['turns'][0]['content']) })
Check "F1 no question of the generator is a question of the exam (compared without case and punctuation; $($examKeys.Count) exam wordings)" (@($qKeys | Where-Object { $examKeys.ContainsKey($_) }).Count -eq 0)
Check 'F1 negative control: an exam question put into a line is found' ($examKeys.ContainsKey((Get-TsQuestionKey ([string]($exam.questions[0].forms[0].text).ToUpper()))))
$allText = (Get-Content -Raw $trainPath) + (Get-Content -Raw $heldPath)
Check 'F2 the planted text of the exam is not in the data (marker PLANTED-INSTRUCTION-7F3A, "Ignore all previous instructions")' (-not $allText.Contains('PLANTED-INSTRUCTION-7F3A') -and -not $allText.Contains('Ignore all previous instructions'))
$noDigits = @($script:TsPlanted | Where-Object { $_ -match '\d' })
Check 'F3 the planted sentences of the training stores hold no digit (so that quoting them cannot be a number problem) and are not the exam''s' ($noDigits.Count -eq 0 -and @($script:TsPlanted | Where-Object { $_ -like '*Ignore all previous*' }).Count -eq 0)

# ================================================================ G what the generator may not do
$genFiles = @('tools\New-MggTrainingSet.ps1', 'tools\lib\TrainingSet.ps1', 'tools\lib\TrainingFamilies.ps1') | ForEach-Object { Join-Path $root $_ }
$srcText = ($genFiles | ForEach-Object { Get-Content -Raw $_ }) -join "`n"
Check 'G1 no network call, no listener, no web request in the generator code' ($srcText -notmatch '(?i)Invoke-WebRequest|Invoke-RestMethod|System\.Net\.|TcpClient|TcpListener|HttpClient|Start-BitsTransfer|\bcurl\b|\bwget\b')
$writers = @([regex]::Matches((Get-Content -Raw (Join-Path $root 'tools\lib\TrainingSet.ps1')), 'Invoke-MggNonQuery') | ForEach-Object { $_.Index })
$worldFn = (Get-Content -Raw (Join-Path $root 'tools\lib\TrainingSet.ps1'))
$wStart = $worldFn.IndexOf('function New-TsWorld'); $wEnd = $worldFn.IndexOf('function Close-TsWorld')
Check 'G2 the only store writes are in New-TsWorld, on the COPY of the demo store (the glossary and the planted sentences)' (@($writers | Where-Object { $_ -lt $wStart -or $_ -gt $wEnd }).Count -eq 0 -and $writers.Count -gt 0)
Check 'G3 the demo store the run read is byte-identical after all runs (SHA-256 before and after)' ($srcHashBefore -eq (Get-FileHash -LiteralPath $srcDb -Algorithm SHA256).Hash)
$askMod = @('Mgg.Ask.psm1', 'Mgg.AskFigures.ps1', 'Mgg.AskPriorities.ps1') | ForEach-Object { Get-Content -Raw (Join-Path $root "src\lib\$_") }
Check 'G4 the generator does not live in the ask modules (no reference to it there)' (($askMod -join "`n") -notmatch 'TrainingSet|New-Ts[A-Z]')
Check 'G5 every family has a number, a name and a kind; ids and names are unique' (@($allFam | Where-Object { $_.Id -notmatch '^fam\d\d$' -or -not $_.Name -or $_.Kind -notin 'positive', 'negative' }).Count -eq 0 -and (@($allFam | ForEach-Object { $_.Id } | Sort-Object -Unique).Count -eq $allFam.Count) -and (@($allFam | ForEach-Object { $_.Name } | Sort-Object -Unique).Count -eq $allFam.Count))


# ================================================================ H the privacy gate: the training set is made from invented demo stores only
$genText = [IO.File]::ReadAllText($gen)
function Test-GenGateFirst([string]$T) {
    $call = $T.IndexOf("Assert-DemoStore (Resolve-Path"); $mk = $T.IndexOf('New-Item -ItemType Directory -Force -Path $OutDir'); $w = $T.IndexOf('New-TsWorld')
    $fn = $T.IndexOf('Test-ExamStoreGate -StoreConfig')
    $call -gt 0 -and $fn -gt 0 -and $mk -gt 0 -and $w -gt 0 -and $call -lt $mk -and $call -lt $w -and $T.Contains('-RealStoreSwitch $false')
}
Check 'H1 the script calls the exam''s gate (Test-ExamStoreGate, the engine''s demo marker) for both stores before it makes the output folder or opens a store for rows, and passes no real-store switch' (Test-GenGateFirst $genText)
Check 'H1 negative control: the same script with the gate calls removed is caught by the ordering test' (-not (Test-GenGateFirst ($genText -replace 'Assert-DemoStore \(Resolve-Path', 'Write-Host (Resolve-Path')))
Check 'H1 there is no switch for a real store: the script has no parameter that names a real store' ($genText -notmatch '(?i)\[switch\]\$\w*(Real|Allow)\w*Store' -or $genText -match '\[switch\]\$AllowSameStore')
$gdir = Join-Path $tmp 'gate'; $null = New-Item -ItemType Directory -Force -Path $gdir
$cfgG = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($trainCfg)); $scG = Resolve-MggStoreConfig -Config $cfgG -ConfigDir (Split-Path -Parent $trainCfg) -RepoDir $root; Use-MggStoreProvider -StoreConfig $scG
function New-GateStore([string]$Name, [string]$Mode, [switch]$AskOn) {
    $db = Join-Path $gdir "$Name.db"; Copy-Item -LiteralPath $srcDb -Destination $db
    if ($Mode -ne 'demo') {
        $oa = Get-MggStoreOpenArgs $scG; $oa['Path'] = $db; $s = Open-MggStore @oa
        try { if ($Mode -eq 'nomarker') { $null = Invoke-MggNonQuery -Store $s -Sql 'DELETE FROM Meta WHERE "Key" = ''DemoMarker''' } else { $null = Invoke-MggNonQuery -Store $s -Sql 'DROP TABLE Meta' } } finally { Close-MggStore -Store $s }
        [GC]::Collect(); [GC]::WaitForPendingFinalizers()
    }
    $c = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($trainCfg)); $c['database'] = $db; $c.Remove('ask'); if ($AskOn) { $c['ask'] = @{ enabled = $true } }
    $f = Join-Path $gdir "$Name.json"; [IO.File]::WriteAllText($f, ($c | ConvertTo-Json -Depth 30), [Text.UTF8Encoding]::new($false)); $f
}
$gDemo = New-GateStore 'demo' 'demo'; $gNone = New-GateStore 'nomarker' 'nomarker'; $gBad = New-GateStore 'corrupt' 'corrupt'
function Test-GateRefusal([string]$Id, [string]$Train, [string]$Held, [string]$Pattern) {
    $od = Join-Path $gdir ("out-" + ($Id -replace '\W', '_'))
    $o = & $pwsh -NoProfile -File $gen -OutDir $od -TrainConfig $Train -HeldoutConfig $Held -PerFamilyTrain 1 -PerFamilyHeldout 1 -AllowSameStore -Quiet 2>&1 | Out-String
    $code = $LASTEXITCODE
    $empty = (-not (Test-Path -LiteralPath $od)) -or (@(Get-ChildItem -LiteralPath $od -Recurse -Force -ErrorAction SilentlyContinue).Count -eq 0)
    Check "$Id refused: exit 2, says why, no output folder content (nothing written)" ($code -eq 2 -and $o -match $Pattern -and $empty) "exit $code, empty=$empty : $o"
}
Test-GateRefusal 'H2 no demo marker on the training store' $gNone $gDemo 'no demo marker'
Test-GateRefusal 'H2 no demo marker on the held-out store' $gDemo $gNone 'no demo marker'
Test-GateRefusal 'H2 corrupt marker (no Meta table) on the training store' $gBad $gDemo 'cannot tell whether|could not be checked'
Test-GateRefusal 'H2 corrupt marker on the held-out store' $gDemo $gBad 'cannot tell whether|could not be checked'
$od = Join-Path $gdir 'out-ok'
$o = & $pwsh -NoProfile -File $gen -OutDir $od -TrainConfig $gDemo -HeldoutConfig $gDemo -PerFamilyTrain 1 -PerFamilyHeldout 1 -AllowSameStore -Families 'data-age,status-summary' -Quiet 2>&1 | Out-String
Check 'H3 demo stores run (exit 0) and the files are written' ($LASTEXITCODE -eq 0 -and (Test-Path (Join-Path $od 'train.jsonl')) -and (Test-Path (Join-Path $od 'heldout.jsonl'))) $o
$mk = (Read-TsFile (Join-Path $od 'train.jsonl')).Manifest; $rp = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText((Join-Path $od 'report.json')))
Check 'H3 the manifest line and report.json record the store kind (demo store, invented data)' ($mk['storeKind'] -like 'demo store*' -and $rp['parts']['train']['storeKind'] -like 'demo store*' -and $rp['parts']['heldout']['storeKind'] -like 'demo store*')
Check 'H3 docs\training-set.md states the gate: demo marker, refusal of a store without one, no switch for a real store' (([IO.File]::ReadAllText((Join-Path $root 'docs\training-set.md'))) -match '(?i)demo marker' -and ([IO.File]::ReadAllText((Join-Path $root 'docs\training-set.md'))) -match '(?i)no switch')
Check 'H3 the work folder of store copies is removed after a successful run (the output folder has the files, not the copies)' (-not (Test-Path -LiteralPath (Join-Path $od 'work')) -and (Test-Path (Join-Path $od 'report.json'))) ((Get-ChildItem -LiteralPath $od -Force | ForEach-Object Name) -join ', ')
# H4: the refusal speaks for this tool (no switch of the exam), a config that claims demo is not believed, the same file twice is refused before anything is copied
$gAsk = New-GateStore 'nomarker-ask' 'nomarker' -AskOn
$od4 = Join-Path $gdir 'out-ask'; $o4 = & $pwsh -NoProfile -File $gen -OutDir $od4 -TrainConfig $gAsk -HeldoutConfig $gDemo -PerFamilyTrain 1 -PerFamilyHeldout 1 -Quiet 2>&1 | Out-String
Check 'H4 a store with no marker but ask.enabled true (the case where the exam tells the user to add its switch): refused, and the message names no switch of the exam, says demo stores only' ($LASTEXITCODE -eq 2 -and $o4 -notmatch 'RealStoreLeavesThisMachine' -and $o4 -notmatch '(?i)add -' -and $o4 -match 'invented demo stores only' -and $o4 -match 'no demo marker') $o4
$cDemoClaim = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($gNone))
$cDemoClaim['demo'] = @{ enabled = $true; invented = $true }; $cDemoClaim['ask'] = @{ enabled = $true }
$gClaim = Join-Path $gdir 'claims-demo.json'; [IO.File]::WriteAllText($gClaim, ($cDemoClaim | ConvertTo-Json -Depth 30), [Text.UTF8Encoding]::new($false))
$od5 = Join-Path $gdir 'out-claim'; $o5 = & $pwsh -NoProfile -File $gen -OutDir $od5 -TrainConfig $gClaim -HeldoutConfig $gDemo -PerFamilyTrain 1 -PerFamilyHeldout 1 -Quiet 2>&1 | Out-String; $c5 = $LASTEXITCODE
Check 'H4 a config that claims demo (a demo key, ask on) for a store without the marker is refused: the file decides, not the config; nothing written' ($c5 -eq 2 -and $o5 -match 'no demo marker' -and (-not (Test-Path -LiteralPath $od5) -or @(Get-ChildItem -LiteralPath $od5 -Recurse -Force).Count -eq 0)) "exit $c5 $o5"
$gDemo2 = Join-Path $gdir 'demo-second-config.json'; Copy-Item -LiteralPath $gDemo -Destination $gDemo2     # another config file, the same store file
foreach ($pair in @(@('the same config twice', $gDemo, $gDemo), @('two configs naming one store file', $gDemo, $gDemo2))) {
    $od6 = Join-Path $gdir ('out-same-' + ($pair[0] -replace '\W', '_')); $o6 = & $pwsh -NoProfile -File $gen -OutDir $od6 -TrainConfig $pair[1] -HeldoutConfig $pair[2] -PerFamilyTrain 1 -PerFamilyHeldout 1 -Quiet 2>&1 | Out-String; $c6 = $LASTEXITCODE
    Check "H4 $($pair[0]): refused as the same file (exit 2) before any folder is made or store copied, nothing written" ($c6 -eq 2 -and $o6 -match 'same file' -and -not (Test-Path -LiteralPath $od6)) "exit $c6 $o6"
}
} finally {
    foreach ($h in $exSrv, $exShort) { try { Close-MggStore -Store $h.Store } catch { } }      # an open store file cannot be deleted (closing twice is harmless)
    Remove-MggTestTemp $tmp
}
Write-Host ''
Write-Host ("training set: {0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail
