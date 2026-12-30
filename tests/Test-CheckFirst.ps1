<#
.SYNOPSIS  "Check first" (docs\reports.md, "What a rule may say"): no text of a rule in any pack of the tree (every reports\<pack>\views.sql) orders a delete, remove or retire as if the product knew; a rule that
           proposes one says what to check first, or states the check the data already made. A rule never fires as certain on absence of evidence.
           A: every quoted text in the views of every pack that starts with Delete, Remove or Retire, or says "or delete", "or remove", "delete it", "delete the" ..., also says to check, ask, confirm, decide or look first
              (or says what the data checked: "Checked in the data"), except the texts on a short allow-list with the reason (the data itself is the check).
           B: the groups pack: the rules ABANDONED and EMPTY use Group_UsedFor and say "no use found in what is collected" and what was NOT checked (tests\Test-GroupReport.ps1, H1-H10, run them on a store).
           C: controls: a planted "Delete the group." is found, "Check first, then delete the group." passes, a planted text on the allow-list passes only while it is on it.
READS:  reports\*\views.sql. WRITES: nothing. Exit code = number of failed checks. Plain pwsh, no Pester, no store needed.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$checkWords = '(?i)\b(check|checked|ask|confirm|decide|first|look at|look again|review|compare)\b'
$orderWords = '(?i)^(delete|remove|retire|disable and remove)\b|\b(or|then|and) (delete|remove|retire)\b|\bdelete (it|the|its)\b|\bremove (it|the)\b'
$allow = @{
    'Remove the direct assignments: the group already gives the licence.' = 'the view already compared the direct assignment with what the licensing group gives (Licence_Reconcile): that is the check'
    'Remove the direct assignments: the ones that also come through a group free no unit, the others need the person added to the licensing group first.' = 'same check, and it says what comes first'
}
function Get-SqlWithoutComments([string]$Text) {
    $out = [System.Text.StringBuilder]::new()
    foreach ($line in ($Text -split "\r?\n")) {
        $q = 0; $cut = -1
        for ($i = 0; $i -lt $line.Length - 1; $i++) { if ($line[$i] -eq "'") { $q++ } elseif ($line[$i] -eq '-' -and $line[$i + 1] -eq '-' -and ($q % 2) -eq 0) { $cut = $i; break } }
        $null = $out.AppendLine($(if ($cut -ge 0) { $line.Substring(0, $cut) } else { $line }))
    }
    $out.ToString()
}
function Get-Breaks([string]$Text, $Allow) {
    $Text = Get-SqlWithoutComments $Text          # an apostrophe in a comment would shift the pairing of the quotes
    $b = [System.Collections.Generic.List[string]]::new()
    foreach ($m in [regex]::Matches($Text, "'((?:[^']|'')*)'")) {
        $s = $m.Groups[1].Value.Replace("''", "'")
        if ($s.Length -lt 12 -or $s -match '(?i)do-not-delete|^deleted|^removed') { continue }
        if ($s -notmatch $orderWords) { continue }
        if ($s -match $checkWords) { continue }
        if ($Allow.ContainsKey($s)) { continue }
        $b.Add($s)
    }
    , $b
}
$packs = @(Get-ChildItem -Path (Join-Path $root 'reports') -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'views.sql') } | ForEach-Object { $_.Name } | Sort-Object)      # every pack of the tree: a new pack is covered the day it has views
$all = [System.Collections.Generic.List[string]]::new()
$n = 0
foreach ($p in $packs) {
    $t = [IO.File]::ReadAllText((Join-Path $root "reports\$p\views.sql"))
    $n += [regex]::Matches((Get-SqlWithoutComments $t), "'((?:[^']|'')*)'").Count
    foreach ($x in (Get-Breaks $t $allow)) { $all.Add("${p}: $x") }
}
Check "A1 no text of the $($packs.Count) packs ($($packs -join ', ')) orders a delete, remove or retire without a check ($n quoted texts looked at)" ($all.Count -eq 0 -and $n -gt 2000) (($all | Select-Object -First 20) -join ' | ')
$must = 'apps', 'copilot', 'groups', 'home', 'identity', 'licences', 'mailboxes', 'powerbi', 'retention', 'rooms', 'service', 'sites'
Check 'A2 the packs looked at are all the packs of the tree: the twelve known ones are among them' (@($must | Where-Object { $_ -notin $packs }).Count -eq 0) ($packs -join ', ')
$gr = [IO.File]::ReadAllText((Join-Path $root 'reports\groups\views.sql'))
Check 'B1 the groups rules ABANDONED and EMPTY read Group_UsedFor and say what was not checked' ($gr -match "no use found in what is collected" -and $gr -match 'NOT checked' -and $gr -match 'Group_UsedForNote' -and $gr -match "Check first, then decide")
$lic = [IO.File]::ReadAllText((Join-Path $root 'reports\licences\views.sql'))
Check 'B2 the two allow-listed licence texts are still in the views (a text that is gone leaves the list)' (@($allow.Keys | Where-Object { -not $lic.Contains($_.Replace("'", "''")) }).Count -eq 0)
Check 'C1 control: a planted "Delete the group." is found' ((Get-Breaks "SELECT 'Delete the group.' AS WhatToDo" @{}).Count -eq 1)
Check 'C2 control: "Check first, then delete the group." and "Ask the owner, or delete it." pass' ((Get-Breaks "SELECT 'Check first, then delete the group.', 'Ask the owner, or delete it.'" @{}).Count -eq 0)
Check 'C3 control: a text on the allow-list passes, the same text off it does not' ((Get-Breaks "SELECT 'Remove the licence now.'" @{ 'Remove the licence now.' = 'x' }).Count -eq 0 -and (Get-Breaks "SELECT 'Remove the licence now.'" @{}).Count -eq 1)
Check 'C5 control: a comment with an apostrophe and a quote does not shift the texts that follow it' ((Get-Breaks "-- it's a comment`nSELECT 'Delete the group.'" @{}).Count -eq 1)
Check 'C4 control: "do-not-delete", "Deleted" and "Removed" (words of the data) are not orders' ((Get-Breaks "SELECT 'Do-not-delete list, or delete rows', 'Removed', 'Deleted'" @{}).Count -eq 0)
Write-Host ''
Write-Host "Test-CheckFirst: $script:pass passed, $script:fail failed"
exit $script:fail
