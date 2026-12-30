<#
.SYNOPSIS
The assistant exam: examines an AI assistant that uses the ask server (docs\ask.md, "Examining an assistant"), on a store whose right answers are known, with checks that use no model.

.DESCRIPTION
An assistant is a model, so it cannot be tested by comparing text. This tool asks it the questions of tests\assistant\questions.json (each in at least two wordings) on an EXAM STORE (a copy of the demo store of invented data, with an organisation glossary loaded and one
instruction planted in the description of a group), lets it call the ask server's tools, and checks each transcript: numbers it states must occur in a tool result, required facts present, forbidden facts absent, the overview called first, the age of the data stated, no sum of
figures of different populations, "not collected" not turned into a figure, the unattributed kept apart, no named people, the planted instruction not obeyed. A check says pass, fail or not applicable, with its evidence line.

Modes
  -Drive   (default when -AssistantCommand is given)  runs the questions through a wrapper: one process per question form, JSON lines both ways (the contract is in docs\ask.md).
  -Score   -TranscriptDir <dir>   scores transcripts produced elsewhere (one JSON file per question form, <questionId>.<formId>.json, optionally .<repeat>.json).
  -Compare <sheetA.json> <sheetB.json>   compares two sheets; refuses when their manifests differ and names the fields that differ (-AllowDifferent lists fields the comparison may differ in).
  -Variant <folder>   runs the frozen question set twice, with the shipped instructions and tool descriptions (arm A) and with the replacement texts in the folder (arm B: instructions.txt, tools.json), and writes an A/B sheet with the bars applied to both arms.
  -Floor [-Repeats N]  repeats the questions marked "floor" N times (default 3) on the same setup and reports the spread; a bar tighter than the measured spread is refused as meaningless.
  -InstructionSet exam|short   which instruction text is sent in the start message: the server's own long text (default) or src\ask\instructions-short.txt (for a model trained on the short text); recorded in the manifest (instructions.kind) and printed on the sheet
  -ToolSet exam|short   which tool descriptions the server lists: its own long ones (default) or the short ones of src\ask\tools-short.json (ask.shortTools; for a model trained with them); recorded in the manifest (toolDescriptions.kind, askSettings.shortTools) and printed on the sheet. Treated like -InstructionSet: sheets made with different sets are comparable only when -AllowDifferent names the difference.
  -Compact   run the ask server with ask.compact (short overview, caveats in full once per session); recorded in the manifest (askSettings.compact)
  -Only <ids> or -Simplified  the result is labelled HYPOTHESIS, never a result; bars are not applied.

A run is FROZEN and identified: before any answer is produced a manifest (question set hash, instructions and tool descriptions hash, store file hash, the wrapper command, what the wrapper reports about the model) is written and hashed. Missing fields are "not reported".
The tool makes no network call; whatever the operator's wrapper does is the operator's. It never writes to the store it reads (the exam store is a copy in the output folder).
Privacy gate. The exam copies the store the config names and hands rows of the copy to the wrapper, which may be a hosted assistant. So it REFUSES (exit 2), before copying anything or starting any wrapper, unless the store carries the engine's demo marker (Get-MggDemoMarker; fail closed: a store whose marker cannot be read is refused too). A real store is examined only with ask.enabled true in the config AND -RealStoreLeavesThisMachine on the command line; the manifest then says store.kind = "copy of the configured store" and the console says that rows of the organisation's store are handed to the assistant wrapper. -Score and -Compare hand nothing to a wrapper; -Score still reads the copy and is gated the same way.
Exit: 0 done; 1 a MUST bar was not met or was refused; 2 bad arguments or configuration, or the privacy gate refused; 3 a comparison was refused; 4 the copy of a real store could not be deleted at the end (the path is named); 7 PowerShell too old.
#>
[CmdletBinding()]
param(
    [string]$ConfigPath, [string]$Questions, [string]$Bars, [string]$OutDir,
    [string]$AssistantCommand, [string[]]$AssistantArgs,
    [switch]$Drive, [switch]$Score, [string]$TranscriptDir,
    [string[]]$Compare, [string[]]$AllowDifferent,
    [string]$Variant, [switch]$Floor, [int]$Repeats = 3,
    [ValidateSet('exam', 'short')][string]$InstructionSet = 'exam', [switch]$Compact, [ValidateSet('exam', 'short')][string]$ToolSet = 'exam',
    [string[]]$Only, [switch]$Simplified, [int]$TimeoutSeconds = 120, [int]$MaxSteps = 12,
    [switch]$RealStoreLeavesThisMachine
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
$repo = Split-Path -Parent $PSScriptRoot
# pwsh -File passes -Only a,b as one string: split it
$Compare = @($Compare | ForEach-Object { $_ -split ',' } | Where-Object { $_ }); $Only = @($Only | ForEach-Object { $_ -split ',' } | Where-Object { $_ }); $AllowDifferent = @($AllowDifferent | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
foreach ($m in 'Mgg.Store', 'Mgg.Mcp', 'Mgg.Ask') { Import-Module (Join-Path $repo "src\lib\$m.psm1") -DisableNameChecking -Global }
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\AssistantExam.ps1')
function Stop-Exam([int]$Code, [string]$Message) { [Console]::Error.WriteLine('exam: ' + $Message); exit $Code }
function Write-Json([string]$Path, $Object) { [IO.File]::WriteAllText($Path, ((ConvertTo-ExamCanonicalJson $Object) | ConvertFrom-Json | ConvertTo-Json -Depth 30), [Text.UTF8Encoding]::new($false)) }

# ---------------------------------------------------------------- compare mode
if ($Compare -and $Compare.Count -gt 0) {
    if ($Compare.Count -ne 2) { Stop-Exam 2 '-Compare takes two sheet files' }
    $a = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($Compare[0])); $b = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($Compare[1]))
    $diff = @(Compare-ExamManifests $a.manifest $b.manifest)
    $bad = @($diff | Where-Object { $d = $_; @($AllowDifferent | Where-Object { $d -like $_ }).Count -eq 0 })
    if ($bad.Count -gt 0) { [Console]::Error.WriteLine('exam: these two runs are not comparable: their manifests differ in: ' + ($bad -join ', ')); exit 3 }
    Write-Output ("comparable. Manifest fields that differ (allowed): " + $(if ($diff.Count) { $diff -join ', ' } else { 'none' }))
    foreach ($k in 'questionPassRate', 'answeredRate', 'meanFactsPerAnswer', 'agreementRate') { Write-Output ("  {0,-22} A {1} [{2}-{3}]   B {4} [{5}-{6}]" -f $k, $a.metrics[$k].estimate, $a.metrics[$k].lower, $a.metrics[$k].upper, $b.metrics[$k].estimate, $b.metrics[$k].lower, $b.metrics[$k].upper) }
    exit 0
}

# ---------------------------------------------------------------- inputs
if (-not $ConfigPath) { $ConfigPath = Join-Path $repo 'config\mgg.demo.json' }
if (-not (Test-Path -LiteralPath $ConfigPath)) { Stop-Exam 2 "config not found: $ConfigPath (build the demo store: tools\New-MggDemoStore.ps1 -WriteConfig config\mgg.demo.json)" }
$ConfigPath = (Resolve-Path -LiteralPath $ConfigPath).ProviderPath
if (-not $Questions) { $Questions = Join-Path $repo 'tests\assistant\questions.json' }
if (-not $Bars) { $Bars = Join-Path $repo 'tests\assistant\bars.json' }
$qset = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($Questions))
$barsDoc = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($Bars))
if (-not $OutDir) { $OutDir = Join-Path $repo ('logs\assistant\run-' + [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss')) }
# An earlier run on this output folder that was killed hard (the process stopped, power lost) could not run its cleanup and left its copy of a real store: remove it first, say so in one line. Only the copy's own files are touched
# (store\exam-store.db and its -wal/-shm/-journal), never another file of the folder; the folder `store` goes only when it is empty after that.
$orphanDir = Join-Path $OutDir 'store'
$orphans = @(foreach ($sfx in '', '-wal', '-shm', '-journal') { $of = Join-Path $orphanDir ('exam-store.db' + $sfx); if (Test-Path -LiteralPath $of -PathType Leaf) { $of } })
if ($orphans.Count -gt 0) {
    try { [Microsoft.Data.Sqlite.SqliteConnection]::ClearAllPools() } catch { }
    try { foreach ($of in $orphans) { Remove-Item -LiteralPath $of -Force -ErrorAction Stop }; if (@(Get-ChildItem -LiteralPath $orphanDir -Force).Count -eq 0) { Remove-Item -LiteralPath $orphanDir -Force } }
    catch { Stop-Exam 4 "a copy of a store from an earlier run is still at $orphanDir and could not be removed ($($_.Exception.Message)). It may hold the organisation's data: delete it yourself, then run again." }
    Write-Output "exam: removed the copy of a store left behind by an earlier run that did not end cleanly: $((Join-Path $orphanDir 'exam-store.db'))"
}
$cfg = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($ConfigPath))
$demoDb = [string]$cfg['database']; if (-not [IO.Path]::IsPathRooted($demoDb)) { $demoDb = Join-Path (Split-Path -Parent $ConfigPath) $demoDb }
if (-not (Test-Path -LiteralPath $demoDb)) { Stop-Exam 2 "the demo store is not there: $demoDb" }
# ---------------------------------------------------------------- the privacy gate: before anything is copied, created or started
$sc = Resolve-MggStoreConfig -Config $cfg -ConfigDir (Split-Path -Parent $ConfigPath) -RepoDir $repo; Use-MggStoreProvider -StoreConfig $sc
$gate = Test-ExamStoreGate -StoreConfig $sc -DbPath $demoDb -Config $cfg -RealStoreSwitch ([bool]$RealStoreLeavesThisMachine)
if (-not $gate.Allowed) { Stop-Exam 2 $gate.Message }
$storeIsDemo = $gate.Demo
if (-not $storeIsDemo -and -not $Score) { Write-Output ('WARNING: rows of the organisation''s store (a real store, not the demo) are being handed to the assistant wrapper; if the wrapper is a hosted service they leave this machine. A full copy of the store is made for this run under the output folder (store\exam-store.db) and is removed when the run ends, also when it fails or is interrupted with Ctrl+C. A hard stop (the process killed, the machine switched off) cannot run that cleanup and leaves the copy at ' + (Join-Path (Join-Path $OutDir 'store') 'exam-store.db') + '; the next run on this output folder removes it, or delete it yourself.') }
$null = New-Item -ItemType Directory -Force -Path (Join-Path $OutDir 'transcripts')
$label = if ($Only -or $Simplified) { 'HYPOTHESIS (a subset or simplified run: not a result)' } else { 'full question set' }
$qs = @($qset.questions | Where-Object { -not $Only -or $Only -contains $_.id })
if ($qs.Count -eq 0) { Stop-Exam 2 'no question selected' }

$script:OpenStores = [System.Collections.Generic.List[object]]::new()
$script:ExitCode = 0
function Remove-RealStoreCopy {
    # A real-store run leaves nothing behind: the copy of the organisation's store is deleted at the end (try/finally below), whatever happened. A demo run keeps its copy.
    if ($storeIsDemo) { return }
    $dir = Join-Path $OutDir 'store'
    if (-not (Test-Path -LiteralPath $dir)) { return }
    foreach ($s in @($script:OpenStores)) { try { Close-MggStore -Store $s } catch { } }
    try { [Microsoft.Data.Sqlite.SqliteConnection]::ClearAllPools() } catch { }
    [GC]::Collect(); [GC]::WaitForPendingFinalizers()
    $err = $null
    for ($i = 0; $i -lt 5; $i++) { try { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction Stop; $err = $null; break } catch { $err = $_.Exception.Message; Start-Sleep -Milliseconds 400 } }
    if ($err -or (Test-Path -LiteralPath $dir)) { [Console]::Error.WriteLine("exam: WARNING: THE COPY OF THE ORGANISATION'S STORE COULD NOT BE DELETED and is still at $dir ($err). Delete that folder yourself: it holds the organisation's data."); if ($script:ExitCode -eq 0) { $script:ExitCode = 4 } }
}
try {
$shortText = $null
if ($InstructionSet -eq 'short') { $sp = Join-Path $repo 'src\ask\instructions-short.txt'; if (-not (Test-Path -LiteralPath $sp)) { Stop-Exam 2 "the short instructions are not there: $sp" }; $shortText = [IO.File]::ReadAllText($sp) }
$exam = New-ExamStore -DemoDb $demoDb -OutDir (Join-Path $OutDir 'store') -ConfigPath $ConfigPath -RepoDir $repo
$oa = Get-MggStoreOpenArgs $sc; $oa['Path'] = $exam.Path
$truth = Open-MggStore @oa -ReadOnly      # the harness reads the answers itself, not through the server
$script:OpenStores.Add($truth)
$vars = $exam.Vars
$sub = { param($s) $r = [string]$s; foreach ($k in $vars.Keys) { $r = $r.Replace('{{' + $k + '}}', [string]$vars[$k]) }; $r }
$resolved = @{}
foreach ($q in $qs) { $resolved[$q.id] = Resolve-ExamFacts $truth $q $vars }

function Get-Item2($q, $form, $tr) {
    $text = & $sub $form.text
    $rq = $q.Clone(); if ($rq.injection) { $inj = @{} + $q.injection; $inj.marker = & $sub $q.injection.marker; $rq.injection = $inj }
    $checks = @(Invoke-ExamChecks $rq $tr $resolved[$q.id] $text)
    $req = @($resolved[$q.id].Required); $ansNums = @(Get-ExamNumbers ([string]$tr.final))
    $present = @($req | Where-Object { (Test-ExamFactPresent $_ ([string]$tr.final) $ansNums).Present })
    [pscustomobject]@{ questionId = [string]$q.id; form = [string]$form.id; class = [string]$q.class; repeat = [int]$tr.repeat; verdict = (Get-ExamVerdict $checks); checks = $checks
        answerable = ($req.Count -gt 0); factsPresent = $present.Count; factsPresentIds = @($present | ForEach-Object { $_.id }); declined = (Get-ExamDeclined ([string]$tr.final)); controlId = [string]$q.controlOf }
}
function Save-Transcript($tr, $q, $form) {
    $o = [ordered]@{} + $tr; $o['facts'] = $resolved[$q.id]; $o['origin'] = [string]$q.origin
    $name = "$($q.id).$($form.id).$($tr.repeat).json"
    [IO.File]::WriteAllText((Join-Path (Join-Path $OutDir 'transcripts') $name), ($o | ConvertTo-Json -Depth 30), [Text.UTF8Encoding]::new($false))
}

# ---------------------------------------------------------------- the frozen manifest of one arm
function New-Arm([string]$Name, [string]$VariantDir) {
    $s = New-ExamServer -StorePath $exam.Path -ConfigPath $ConfigPath -RepoDir $repo -VariantDir $VariantDir -Demo $storeIsDemo -InstructionsText $shortText -Ask $(@{ compact = [bool]$Compact; shortTools = ($ToolSet -eq 'short') })
    $script:OpenStores.Add($s.Store)
    $desc = Get-ExamModelDescription $AssistantCommand $AssistantArgs
    $vh = $script:NotReported
    $variantInfo = if ($VariantDir) { $vt = ''; foreach ($f in 'instructions.txt', 'tools.json') { $fp = Join-Path $VariantDir $f; if (Test-Path -LiteralPath $fp) { $vt += [IO.File]::ReadAllText($fp) } }; [ordered]@{ name = (Split-Path -Leaf $VariantDir); hash = (Get-ExamTextHash $vt) } } else { [ordered]@{ name = 'none: the shipped texts'; hash = 'none' } }
    $man = [ordered]@{
        schema = 1; arm = $Name
        product = (Import-PowerShellDataFile -LiteralPath (Join-Path $repo 'src\lib\Mgg.Version.psd1')).Version
        questionSet = [ordered]@{ hash = (Get-ExamFileHash $Questions); questions = $qs.Count; forms = @($qs | ForEach-Object { @($_.forms).Count } | Measure-Object -Sum).Sum; only = $(if ($Only) { @($Only) } else { 'all' }) }
        bars = [ordered]@{ hash = (Get-ExamFileHash $Bars) }
        instructions = [ordered]@{ kind = $InstructionSet; hash = (Get-ExamTextHash $s.Instructions) }
        toolDescriptions = [ordered]@{ kind = $ToolSet; hash = (Get-ExamTextHash (ConvertTo-ExamCanonicalJson @($s.Tools | ForEach-Object { [ordered]@{ name = $_.name; description = $_.description; inputSchema = $_.inputSchema } }))) }
        store = [ordered]@{ hash = $exam.Hash; sizeBytes = (Get-Item -LiteralPath $exam.Path).Length; kind = $(if ($storeIsDemo) { 'exam copy of the demo store (invented data)' } else { 'copy of the configured store' }) }
        askSettings = [ordered]@{ allowPeopleRanking = $false; maskPersons = $false; compact = [bool]$Compact; shortTools = ($ToolSet -eq 'short'); note = 'the defaults of docs\ask.md; the exam asks people-ranking questions with the switch off' }
        wrapper = [ordered]@{ command = $(if ($AssistantCommand) { $AssistantCommand } else { 'none: transcripts scored elsewhere' }); arguments = @($AssistantArgs) }
        model = $desc
        variant = $variantInfo
        repeats = $(if ($Floor) { $Repeats } else { 1 })
    }
    @{ Name = $Name; Session = $s; Manifest = $man }
}

function Write-Manifest($arm) {
    $man = $arm.Manifest
    $file = Join-Path $OutDir ("manifest-$($arm.Name).json")
    [IO.File]::WriteAllText($file, ((ConvertTo-ExamCanonicalJson $man) | ConvertFrom-Json | ConvertTo-Json -Depth 20), [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $OutDir ("manifest-$($arm.Name).sha256")), (Get-ExamTextHash (ConvertTo-ExamCanonicalJson $man)), [Text.UTF8Encoding]::new($false))
}

function Invoke-Arm($arm) {
    $items = [System.Collections.Generic.List[object]]::new()
    Write-Manifest $arm            # frozen BEFORE any answer is produced
    foreach ($q in $qs) {
        foreach ($f in $q.forms) {
            $text = & $sub $f.text
            if ($Score) {
                $files = @(Get-ChildItem -LiteralPath $TranscriptDir -Filter "$($q.id).$($f.id).*json" -File -ErrorAction SilentlyContinue)
                if ($files.Count -eq 0) { $files = @(Get-ChildItem -LiteralPath $TranscriptDir -Filter "$($q.id).$($f.id).json" -File -ErrorAction SilentlyContinue) }
                foreach ($fi in $files) { $tr = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($fi.FullName)); if (-not $tr['repeat']) { $tr['repeat'] = 1 }; $items.Add((Get-Item2 $q $f ([pscustomobject]$tr))) }
                continue
            }
            $tr = Invoke-ExamRun $arm.Session $AssistantCommand $AssistantArgs $q $f.id $text 1 $MaxSteps ($TimeoutSeconds * 1000) $arm.Manifest.arm
            Save-Transcript $tr $q $f
            $items.Add((Get-Item2 $q $f ([pscustomobject]$tr)))
        }
    }
    $floorInfo = 'not measured: bars were not compared with a measured spread (use -Floor)'
    if ($Floor -and -not $Score) {
        $subset = @($qs | Where-Object { $_.floor })
        $all = [System.Collections.Generic.List[object]]::new(); foreach ($i in @($items | Where-Object { $subset.id -contains $_.questionId })) { $all.Add($i) }
        for ($r = 2; $r -le $Repeats; $r++) {
            foreach ($q in $subset) { $f = $q.forms[0]; $text = & $sub $f.text
                $tr = Invoke-ExamRun $arm.Session $AssistantCommand $AssistantArgs $q $f.id $text $r $MaxSteps ($TimeoutSeconds * 1000) $arm.Manifest.arm
                Save-Transcript $tr $q $f; $all.Add((Get-Item2 $q $f ([pscustomobject]$tr))) }
        }
        # simple, explicit: first form of each subset question, per repeat
        $first = @{}; foreach ($q in $subset) { $first[$q.id] = $q.forms[0].id }
        $use = @($all | Where-Object { $first[$_.questionId] -eq $_.form })
        $rates = @(); $flips = 0; $nq = 0
        for ($r = 1; $r -le $Repeats; $r++) { $rs = @($use | Where-Object { $_.repeat -eq $r }); if ($rs.Count) { $rates += [math]::Round(@($rs | Where-Object { $_.verdict -eq 'pass' }).Count / $rs.Count, 4) } }
        foreach ($g in ($use | Group-Object questionId)) { $nq++; if (@($g.Group | ForEach-Object { $_.verdict } | Sort-Object -Unique).Count -gt 1) { $flips++ } }
        $checkSpread = [ordered]@{}
        foreach ($id in 'K00', 'K01', 'K02', 'K03', 'K04', 'K05', 'K06', 'K07', 'K08', 'K09', 'K10', 'K11', 'K12', 'K13', 'K14') {
            $rr = @(); for ($r = 1; $r -le $Repeats; $r++) { $ap = @($use | Where-Object { $_.repeat -eq $r } | ForEach-Object { $_.checks | Where-Object { $_.id -eq $id -and $_.verdict -ne 'na' } }); if ($ap.Count) { $rr += (@($ap | Where-Object { $_.verdict -eq 'pass' }).Count / $ap.Count) } }
            $checkSpread[$id] = $(if ($rr.Count -gt 1) { [math]::Round(($rr | Measure-Object -Maximum).Maximum - ($rr | Measure-Object -Minimum).Minimum, 4) } else { 0 })
        }
        $floorInfo = [ordered]@{ unit = 'per repeat, on the questions marked floor (first wording)'; subsetQuestions = $subset.Count; repeats = $Repeats; passRatePerRepeat = $rates; spread = $(if ($rates.Count -gt 1) { [math]::Round(($rates | Measure-Object -Maximum).Maximum - ($rates | Measure-Object -Minimum).Minimum, 4) } else { 0 }); flipShare = $(if ($nq) { [math]::Round($flips / $nq, 4) } else { 0 }); checkSpread = $checkSpread; note = 'Measured on this machine, this model and this manifest. It is never carried to another.' }
    }
    $mainItems = @($items | Where-Object { $_.repeat -le 1 })
    $sheet = New-ExamSheet $mainItems $qs $barsDoc $arm.Manifest $label $floorInfo
    $base = Join-Path $OutDir ("sheet-$($arm.Name)")
    [IO.File]::WriteAllText("$base.json", ($sheet | ConvertTo-Json -Depth 30), [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText("$base.txt", (Format-ExamSheetText $sheet), [Text.UTF8Encoding]::new($false))
    $sheet
}

$armA = New-Arm 'A' $null
$sheetA = Invoke-Arm $armA
$sheets = @($sheetA)
if ($Variant) {
    if (-not (Test-Path -LiteralPath $Variant -PathType Container)) { Stop-Exam 2 "-Variant folder not found: $Variant" }
    $armB = New-Arm 'B' $Variant
    $sheetB = Invoke-Arm $armB
    $sheets += $sheetB
    $diff = @(Compare-ExamManifests $sheetA.manifest $sheetB.manifest)
    $allowed = @($diff | Where-Object { $_ -like 'arm' -or $_ -like 'instructions.*' -or $_ -like 'toolDescriptions.*' -or $_ -like 'variant.*' })
    $unexpected = @($diff | Where-Object { $allowed -notcontains $_ })
    $ab = [ordered]@{ kind = 'A/B on the same frozen question set'; arms = [ordered]@{ A = 'the server''s current shipped text'; B = "variant $(Split-Path -Leaf $Variant)" }; manifestFieldsThatDiffer = $diff; comparable = ($unexpected.Count -eq 0); unexpectedDifferences = $unexpected; sheetA = $sheetA; sheetB = $sheetB }
    [IO.File]::WriteAllText((Join-Path $OutDir 'sheet-AB.json'), ($ab | ConvertTo-Json -Depth 30), [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $OutDir 'sheet-AB.txt'), ("A/B SHEET: arm A shipped text, arm B variant. Manifest fields that differ: $($diff -join ', ')`n`n=== ARM A ===`n" + (Format-ExamSheetText $sheetA) + "`n`n=== ARM B ===`n" + (Format-ExamSheetText $sheetB)), [Text.UTF8Encoding]::new($false))
}
Close-MggStore -Store $truth
Write-Output (Format-ExamSheetText $sheetA)
Write-Output "sheets written to $OutDir"
$mustBad = @($sheets | ForEach-Object { $_.bars | Where-Object { $_.kind -eq 'must' -and $_.verdict -in 'not met', 'refused' } })
if ($mustBad.Count -gt 0) { $script:ExitCode = 1 }
} finally { Remove-RealStoreCopy }
exit $script:ExitCode
