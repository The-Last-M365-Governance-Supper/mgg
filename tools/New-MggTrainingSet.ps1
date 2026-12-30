<#
.SYNOPSIS
Writes training data for a small local model: conversations in which a correct assistant answers governance questions through the ask server's tools (docs\training-set.md).

.DESCRIPTION
Every conversation is produced by RUNNING the real ask server code in this process against an INVENTED demo store (tools\New-MggDemoStore.ps1): the question, the tool calls a correct assistant makes, the real tool
results, and a final answer composed by code from those results (short, plain, the data's date and the caveat the provenance carries; every number is copied from a tool result, none is computed). No model, no network,
no tenant, no customer data, no write to a store of the product (the demo stores are copied into the output folder; the copy gets the example glossary and a few planted sentences in group descriptions).

Two files, one demo store and one set of draw seeds each: heldout.jsonl first (the families listed in tools\training\heldout-families.json, frozen before any training line exists; the file is hashed and the hash
written to heldout.sha256), then train.jsonl (every other family; a held-out family is refused). The first line of each file is the manifest: generator and version, frozen date, family counts, SHA-256 of the lines after it.
UTF-8 without BOM, LF. Same stores and same seeds give byte-identical files (the clock is pinned to the store, not read from the machine). A line over -MaxEstimatedTokens (characters / 3.2) is rejected and listed in
rejected.txt, never cut. report.json holds the rest: store hashes, seeds, counts, rejected lines, size distribution.

Nothing generated is committed to the repository. The format is the one agreed with the tester (training-set-format.md, kept beside the output folder) and summarised in docs\training-set.md.

Exit: 0 done; 2 bad arguments or configuration; 7 PowerShell too old.

.EXAMPLE
pwsh -NoProfile -File tools\New-MggTrainingSet.ps1 -TrainConfig <demo store A>\mgg.demo.json -HeldoutConfig <demo store B>\mgg.demo.json
pwsh -NoProfile -File tools\New-MggTrainingSet.ps1        builds the two demo stores first (seeds 101 and 202, about 8 minutes each)
#>
[CmdletBinding()]
param(
    [string]$OutDir, [string]$TrainConfig, [string]$HeldoutConfig,
    [int]$TrainStoreSeed = 101, [int]$HeldoutStoreSeed = 202,     # the seeds of the demo stores built here when no config is given
    [int]$TrainSeed = 11, [int]$HeldoutSeed = 77,                 # the seeds of the draws (which question, which entity, which wording)
    [int]$PerFamilyTrain = 150, [int]$PerFamilyHeldout = 40,
    [string[]]$Families, [string]$HeldoutFile, [string]$Frozen,
    [ValidateSet('short', 'exam')][string]$Instructions = 'short',     # short: src\ask\instructions-short.txt (what a trained model is meant to get); exam: the server's own long text (comparison sets)
    [ValidateSet('on', 'off')][string]$Compact = 'on',                   # the server setting ask.compact for the conversations (docs\ask.md, "Compact answers")
    [ValidateSet('short', 'exam')][string]$ToolSet = 'short',            # short: the server's short tool descriptions (ask.shortTools, src\ask\tools-short.json; what a trained model is meant to get); exam: the long ones
    [switch]$ComparisonSet,                                                # also write heldout-exam-instructions.jsonl: the same held-out conversations with the exam's long instructions
    [int]$MaxEstimatedTokens = 5500,     # the model is served at a context of 12,288 tokens and the serving software cuts a longer prompt to about half, instructions first
 [ValidateSet('structured', 'mcp')][string]$ResultShape = 'structured',
    [switch]$AllowSameStore,                                      # tests only: one demo store for both splits (a real run refuses it)
    [switch]$Quiet
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
$repo = Split-Path -Parent $PSScriptRoot
$Families = @($Families | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
foreach ($m in 'Mgg.Store', 'Mgg.Mcp', 'Mgg.Ask') { Import-Module (Join-Path $repo "src\lib\$m.psm1") -DisableNameChecking -Global }
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\AssistantExam.ps1')
. (Join-Path $PSScriptRoot 'lib\TrainingSet.ps1')
. (Join-Path $PSScriptRoot 'lib\TrainingFamilies.ps1')
function Stop-Gen([int]$Code, [string]$Message) { [Console]::Error.WriteLine('training set: ' + $Message); exit $Code }
function Say([string]$Text) { if (-not $Quiet) { Write-Host $Text } }

if (-not $HeldoutFile) { $HeldoutFile = Join-Path $PSScriptRoot 'training\heldout-families.json' }
if (-not (Test-Path -LiteralPath $HeldoutFile)) { Stop-Gen 2 "the frozen list of held-out families is not there: $HeldoutFile" }
$held = Read-TsHeldout $HeldoutFile
if (-not $Frozen) { $Frozen = $held.Frozen }
$trainRoot = Join-Path (Split-Path -Qualifier $repo) 'st\mgg-train'      # the working folder of the training work, when this machine has it
if (-not $OutDir) { $OutDir = if (Test-Path -LiteralPath $trainRoot) { Join-Path (Join-Path $trainRoot 'out') ([datetime]::UtcNow.ToString('yyyyMMdd')) } else { Join-Path $repo ('logs\training\' + [datetime]::UtcNow.ToString('yyyyMMdd')) } }
if ($TrainSeed -eq $HeldoutSeed) { Stop-Gen 2 'the draw seeds of train and held-out must differ' }
if (-not $TrainConfig -and -not $HeldoutConfig -and $TrainStoreSeed -eq $HeldoutStoreSeed) { Stop-Gen 2 'the demo store seeds of train and held-out must differ' }
$all = @(Get-TsFamilies)
try { $trainFamilies = @(Select-TsFamilies -All $all -Split 'train' -Names @($Families | Where-Object { $held.Families -notcontains $_ }) -Heldout $held.Families); $heldFamilies = @(Select-TsFamilies -All $all -Split 'heldout' -Names @($Families | Where-Object { $held.Families -contains $_ }) -Heldout $held.Families) } catch { Stop-Gen 2 $_.Exception.Message }
if ($Families.Count -gt 0) { if (@($Families | Where-Object { $held.Families -contains $_ }).Count -eq 0) { $heldFamilies = @() }; if (@($Families | Where-Object { $held.Families -notcontains $_ }).Count -eq 0) { $trainFamilies = @() } }
# ---------------------------------------------------------------- the privacy gate: both stores, before a folder is made, a store is opened for rows or a byte is written
# The same fail-closed check as the exam (Test-ExamStoreGate, the engine's demo marker, Get-MggDemoMarker): a store without a readable demo marker is refused, and there is NO switch for a real store here.
# Rows of a real store (names, departments, licences) must never end up in a file meant to train a model on another machine.
$script:StoreKind = 'demo store (invented data; the engine''s demo marker is present)'
function Assert-DemoStore([string]$CfgPath, [string]$Name) {
    try {
        $c = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($CfgPath))
        $db = [string]$c['database']; if (-not [IO.Path]::IsPathRooted($db)) { $db = Join-Path (Split-Path -Parent $CfgPath) $db }
        if (-not (Test-Path -LiteralPath $db)) { Stop-Gen 2 "the $Name store is not there: $db. Nothing was read or written." }
        $sc0 = Resolve-MggStoreConfig -Config $c -ConfigDir (Split-Path -Parent $CfgPath) -RepoDir $repo; Use-MggStoreProvider -StoreConfig $sc0
        $g = Test-ExamStoreGate -StoreConfig $sc0 -DbPath $db -Config $c -RealStoreSwitch $false
    } catch { Stop-Gen 2 "the $Name store ($CfgPath) was refused: it could not be checked ($($_.Exception.Message)). Nothing was read or written." }
    if (-not ($g.Allowed -and $g.Demo)) {
        # The exam's own refusal text speaks of the exam and, for a store with ask switched on, of a switch this tool does not have and never will: say it in this tool's words. A store that could not be checked keeps the reason.
        $why = if ($g.Message -match 'cannot tell whether the store is the demo store \((?<r>.*)\)\. Nothing') { 'it could not be checked whether it is the demo store (' + $Matches['r'] + ')' } else { 'it has no demo marker, so it is not the demo store' }
        Stop-Gen 2 "the $Name store ($CfgPath) was refused: $why. The training set takes invented demo stores only (tools\New-MggDemoStore.ps1); there is no switch that lets a real store in, and none will be added. Nothing was read or written."
    }
}
if ($TrainConfig) { if (-not (Test-Path -LiteralPath $TrainConfig)) { Stop-Gen 2 "config not found: $TrainConfig" }; Assert-DemoStore (Resolve-Path -LiteralPath $TrainConfig).ProviderPath 'training' }
if ($HeldoutConfig) { if (-not (Test-Path -LiteralPath $HeldoutConfig)) { Stop-Gen 2 "config not found: $HeldoutConfig" }; Assert-DemoStore (Resolve-Path -LiteralPath $HeldoutConfig).ProviderPath 'held-out' }
function Get-StoreFileOf([string]$CfgPath) {
    $c = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($CfgPath)); $db = [string]$c['database']
    if (-not [IO.Path]::IsPathRooted($db)) { $db = Join-Path (Split-Path -Parent $CfgPath) $db }
    [IO.Path]::GetFullPath($db)
}
function Assert-TwoStores([string]$TrainCfgPath, [string]$HeldCfgPath) {
    # the training and the held-out split must come from two different store files: checked by path BEFORE any folder is made or any store copied (the hash of the two copies is compared later as well)
    if ($AllowSameStore) { return }
    $a = Get-StoreFileOf $TrainCfgPath; $b = Get-StoreFileOf $HeldCfgPath
    if ($a -ieq $b) { Stop-Gen 2 "the training store and the held-out store are the same file ($a): use two different demo stores. Nothing was copied or written." }
}
if ($TrainConfig -and $HeldoutConfig) { Assert-TwoStores (Resolve-Path -LiteralPath $TrainConfig).ProviderPath (Resolve-Path -LiteralPath $HeldoutConfig).ProviderPath }
$null = New-Item -ItemType Directory -Force -Path $OutDir
$OutDir = (Resolve-Path -LiteralPath $OutDir).ProviderPath
$clock = [Diagnostics.Stopwatch]::StartNew()
$instrText = $null
if ($Instructions -eq 'short') { $sp = Join-Path $repo 'src\ask\instructions-short.txt'; if (-not (Test-Path -LiteralPath $sp)) { Stop-Gen 2 "the short instructions are not there: $sp" }; $instrText = [IO.File]::ReadAllText($sp) }
$compactOn = ($Compact -eq 'on'); $shortOn = ($ToolSet -eq 'short')

function Resolve-StoreConfig([string]$Given, [int]$StoreSeed, [string]$Name) {
    if ($Given) { if (-not (Test-Path -LiteralPath $Given)) { Stop-Gen 2 "config not found: $Given" }; return (Resolve-Path -LiteralPath $Given).ProviderPath }
    $dir = Join-Path $OutDir "stores\demo-$StoreSeed"; $cfgPath = Join-Path $dir 'mgg.demo.json'
    if (-not (Test-Path -LiteralPath $cfgPath)) {
        Say "building the $Name demo store (seed $StoreSeed, scale 0.6): about 8 minutes"
        $null = New-Item -ItemType Directory -Force -Path $dir
        & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $PSScriptRoot 'New-MggDemoStore.ps1') -Output (Join-Path $dir 'mgg-demo.db') -WriteConfig $cfgPath -Seed $StoreSeed -Scale 0.6 | Out-Null
        if (-not (Test-Path -LiteralPath $cfgPath)) { Stop-Gen 2 "the demo store build failed (seed $StoreSeed)" }
    }
    $cfgPath
}

# ---------------------------------------------------------------- 1. the held-out file first, frozen and hashed before any training line exists
$reportParts = [ordered]@{}
$heldCfg = Resolve-StoreConfig $HeldoutConfig $HeldoutStoreSeed 'held-out'
$trainCfg = Resolve-StoreConfig $TrainConfig $TrainStoreSeed 'training'
Assert-DemoStore $heldCfg 'held-out'; Assert-DemoStore $trainCfg 'training'     # also the stores built here (a build that did not mark its store is refused as well)
Assert-TwoStores $trainCfg $heldCfg                                              # before the first copy
$heldoutSha = $null; $heldRes = $null
if ($heldFamilies.Count -gt 0) {
    $wh = New-TsWorld -ConfigPath $heldCfg -WorkDir (Join-Path $OutDir 'work') -RepoDir $repo -Label 'heldout' -Seed $HeldoutSeed -Compact:$compactOn -InstructionsText $instrText -ShortTools:$shortOn
    try {
        Say "held-out: $($heldFamilies.Count) families x $PerFamilyHeldout"
        $heldRes = Invoke-TsSplit -World $wh -Families $heldFamilies -Split 'heldout' -PerFamily $PerFamilyHeldout -Seed $HeldoutSeed -MaxTokens $MaxEstimatedTokens -ResultShape $ResultShape -Progress { param($n, $c) Say "  heldout $n : $c" }
        $heldoutSha = Write-TsFile -Path (Join-Path $OutDir 'heldout.jsonl') -Lines $heldRes.Lines -Counts $heldRes.Counts -Frozen $Frozen -Extra ([ordered]@{ storeKind = $script:StoreKind })
        [IO.File]::WriteAllText((Join-Path $OutDir 'heldout.sha256'), $heldoutSha + "`n", [Text.UTF8Encoding]::new($false))
        if ($ComparisonSet) {
            $wx = New-TsWorld -ConfigPath $heldCfg -WorkDir (Join-Path $OutDir 'work') -RepoDir $repo -Label 'heldout-exam' -Seed $HeldoutSeed -Compact:$compactOn
            try {
                $hx = Invoke-TsSplit -World $wx -Families $heldFamilies -Split 'heldout' -PerFamily $PerFamilyHeldout -Seed $HeldoutSeed -MaxTokens 1000000 -ResultShape $ResultShape
                $cmpSha = Write-TsFile -Path (Join-Path $OutDir 'heldout-exam-instructions.jsonl') -Lines $hx.Lines -Counts $hx.Counts -Frozen $Frozen -Extra ([ordered]@{ storeKind = $script:StoreKind; maxEstimatedTokens = 'exempt: comparison set with the exam instructions and the exam tool descriptions, run at a larger context'; instructions = 'exam'; toolSet = 'exam' })
                $reportParts['heldoutExamInstructions'] = [ordered]@{ file = 'heldout-exam-instructions.jsonl'; fileSha256 = $cmpSha; counts = $hx.Counts; rejected = @($hx.Rejected).Count; distribution = (Get-TsDistribution $hx.Sizes) }
            } finally { Close-TsWorld $wx }
        }
        $reportParts['heldout'] = [ordered]@{ storeKind = $script:StoreKind; storeSha256 = $wh.SourceHash; drawSeed = $HeldoutSeed; file = 'heldout.jsonl'; fileSha256 = $heldoutSha; counts = $heldRes.Counts; skippedDraws = $heldRes.Skipped; duplicates = $heldRes.Duplicates; rejected = @($heldRes.Rejected).Count; distribution = (Get-TsDistribution $heldRes.Sizes) }
    } finally { Close-TsWorld $wh }
}

# ---------------------------------------------------------------- 2. then the training file (a held-out family is refused again, here, at the last gate)
if ($trainFamilies.Count -gt 0) {
    try { $null = Select-TsFamilies -All $all -Split 'train' -Names @($trainFamilies | ForEach-Object { $_.Name }) -Heldout $held.Families } catch { Stop-Gen 2 $_.Exception.Message }
    $wt = New-TsWorld -ConfigPath $trainCfg -WorkDir (Join-Path $OutDir 'work') -RepoDir $repo -Label 'train' -Seed $TrainSeed -Compact:$compactOn -InstructionsText $instrText -ShortTools:$shortOn
    try {
        if ($heldoutSha -and -not $AllowSameStore -and $wt.SourceHash -eq $reportParts['heldout'].storeSha256) { Stop-Gen 2 'the training store and the held-out store are the same file: use different demo seeds' }
        Say "train: $($trainFamilies.Count) families x $PerFamilyTrain"
        $trainRes = Invoke-TsSplit -World $wt -Families $trainFamilies -Split 'train' -PerFamily $PerFamilyTrain -Seed $TrainSeed -MaxTokens $MaxEstimatedTokens -ResultShape $ResultShape -Progress { param($n, $c) Say "  train $n : $c" }
        $trainSha = Write-TsFile -Path (Join-Path $OutDir 'train.jsonl') -Lines $trainRes.Lines -Counts $trainRes.Counts -Frozen $Frozen -Extra ([ordered]@{ storeKind = $script:StoreKind })
        $reportParts['train'] = [ordered]@{ storeKind = $script:StoreKind; storeSha256 = $wt.SourceHash; drawSeed = $TrainSeed; file = 'train.jsonl'; fileSha256 = $trainSha; counts = $trainRes.Counts; skippedDraws = $trainRes.Skipped; duplicates = $trainRes.Duplicates; rejected = @($trainRes.Rejected).Count; distribution = (Get-TsDistribution $trainRes.Sizes) }
    } finally { Close-TsWorld $wt }
}

# ---------------------------------------------------------------- 3. the rejected lines and the report
$rej = [System.Collections.Generic.List[string]]::new()
foreach ($set in @(@{ N = 'heldout'; R = $heldRes }, @{ N = 'train'; R = $trainRes })) { if ($set.R) { foreach ($r in $set.R.Rejected) { $rej.Add(("{0}`t{1}`t{2}`t{3} estimated tokens`t{4} chars" -f $set.N, $r.Id, $r.Family, $r.EstimatedTokens, $r.Chars)) } } }
[IO.File]::WriteAllText((Join-Path $OutDir 'rejected.txt'), ((@("# lines over $MaxEstimatedTokens estimated tokens (characters / 3.2), rejected, never cut: split, id, family, size") + @($rej.ToArray())) -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
$report = [ordered]@{ generator = "$script:TsGeneratorName $script:TsGeneratorVersion"; instructions = $Instructions; toolSet = $ToolSet; compact = $Compact; frozen = $Frozen; heldoutFamilies = @($held.Families); maxEstimatedTokens = $MaxEstimatedTokens; resultShape = $ResultShape; seconds = [int]$clock.Elapsed.TotalSeconds; parts = $reportParts }
[IO.File]::WriteAllText((Join-Path $OutDir 'report.json'), ((ConvertTo-TsJson $report) + "`n"), [Text.UTF8Encoding]::new($false))
# The copies of the stores (work\, with the glossary and the planted sentences) are working files: removed after a successful run. A failed run keeps them (the exit is not reached) and says nothing more.
try { [Microsoft.Data.Sqlite.SqliteConnection]::ClearAllPools() } catch { }; [GC]::Collect(); [GC]::WaitForPendingFinalizers()
$workDir = Join-Path $OutDir 'work'
if (Test-Path -LiteralPath $workDir) { try { Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction Stop } catch { [Console]::Error.WriteLine("training set: warning: could not remove the work folder of store copies: $workDir ($($_.Exception.Message))") } }
Say ("done in {0} s: {1}" -f [int]$clock.Elapsed.TotalSeconds, $OutDir)
foreach ($k in $reportParts.Keys) { $p = $reportParts[$k]; Say ("{0}: {1} lines, {2} rejected, sha256 {3}" -f $k, (@($p.counts.Values | Measure-Object -Sum).Sum), $p.rejected, $p.fileSha256) }
exit 0
