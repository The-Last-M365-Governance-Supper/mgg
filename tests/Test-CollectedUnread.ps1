<#
.SYNOPSIS  The list of landing tables that a collector fills and that no view reads (docs\status.md, "Collected and read by no view"), made from the code so that it cannot go stale.
           Collected = the `tables:` line of every collector header (collectors\*.ps1). Read = the table name (or its _Current view) appears in a view of a report pack (reports\*\views.sql), of the engine
           (src\sql\*.sql) or of the notifications (notify\views.sql), comments left out. A: the list in docs\status.md equals the computed one, table by table, with the feed that fills it.
           B: the tables the brief names are on it (the usage reports for active users, Teams user and team activity; teams, team settings, channels, channel members; distribution groups, dynamic distribution
           groups and their members; mail contacts; Power BI workspaces), unless a view reads them now. C: controls: a planted view that reads a listed table takes it off the list; a row taken out of the document
           or a row added to it is found; a table that is read is not listed.
READS:  collectors\*.ps1 (headers), reports\*\views.sql, src\sql\*.sql, notify\views.sql, docs\status.md. WRITES: nothing. Exit code = number of failed checks. Plain pwsh, no Pester, no store needed.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

function Get-SqlWithoutComments([string]$Text) {
    $out = [System.Text.StringBuilder]::new()
    foreach ($line in ($Text -split "\r?\n")) {
        $q = 0; $cut = -1
        for ($i = 0; $i -lt $line.Length - 1; $i++) { if ($line[$i] -eq "'") { $q++ } elseif ($line[$i] -eq '-' -and $line[$i + 1] -eq '-' -and ($q % 2) -eq 0) { $cut = $i; break } }
        $null = $out.AppendLine($(if ($cut -ge 0) { $line.Substring(0, $cut) } else { $line }))
    }
    $out.ToString()
}
function Get-Collected {
    $r = [ordered]@{}
    foreach ($c in Get-ChildItem -LiteralPath (Join-Path $root 'collectors') -Filter *.ps1 | Sort-Object Name) {
        $head = ([IO.File]::ReadAllText($c.FullName) -split '#>')[0]
        $name = [regex]::Match($head, '(?m)^name:\s*(\S+)').Groups[1].Value; $tables = [regex]::Match($head, '(?m)^tables:\s*(.+)$').Groups[1].Value
        foreach ($t in @($tables -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) { $r[$t] = $name }
    }
    $r
}
function Get-ViewText {
    $sb = [System.Text.StringBuilder]::new()
    $files = @(Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Recurse -Filter views.sql) + @(Get-ChildItem -LiteralPath (Join-Path $root 'src\sql') -Filter *.sql) + @(Get-Item -LiteralPath (Join-Path $root 'notify\views.sql'))
    foreach ($f in $files) { $null = $sb.AppendLine((Get-SqlWithoutComments ([IO.File]::ReadAllText($f.FullName)))) }
    $sb.ToString()
}
function Get-Unread($Collected, [string]$ViewText) {
    $u = [ordered]@{}
    foreach ($t in $Collected.Keys) {
        # the table, or its _Current view, as a whole word (a longer name such as Spo_SiteWeb does not read Spo_Site)
        if (-not [regex]::IsMatch($ViewText, '(?i)(?<![A-Za-z0-9_])' + [regex]::Escape($t) + '(_Current)?(?![A-Za-z0-9_])')) { $u[$t] = $Collected[$t] }
    }
    $u
}
function Get-Documented([string]$Text) {
    $d = [ordered]@{}
    $i = $Text.IndexOf('## Collected and read by no view'); if ($i -lt 0) { return $d }
    $rest = $Text.Substring($i + 10); $j = $rest.IndexOf("`n## "); $sec = if ($j -ge 0) { $rest.Substring(0, $j) } else { $rest }
    foreach ($m in [regex]::Matches($sec, '(?m)^\|\s*`([A-Za-z0-9_]+)`\s*\|\s*`([a-z0-9-]+)`\s*\|')) { $d[$m.Groups[1].Value] = $m.Groups[2].Value }
    $d
}

$collected = Get-Collected
$viewText = Get-ViewText
$unread = Get-Unread $collected $viewText
$doc = Get-Documented ([IO.File]::ReadAllText((Join-Path $root 'docs\status.md')))
$missing = @($unread.Keys | Where-Object { -not $doc.Contains($_) }); $extra = @($doc.Keys | Where-Object { -not $unread.Contains($_) })
$wrongFeed = @($doc.Keys | Where-Object { $unread.Contains($_) -and $unread[$_] -ne $doc[$_] })
Check "A1 collectors declare tables ($($collected.Count)) and the views read most of them (unread: $($unread.Count))" ($collected.Count -gt 60 -and $unread.Count -gt 5 -and $unread.Count -lt $collected.Count)
Check 'A2 docs\status.md lists every collected table that no view reads' ($missing.Count -eq 0) ("missing from the document: " + ($missing -join ', '))
Check 'A3 docs\status.md lists no table that a view reads (or that no collector fills)' ($extra.Count -eq 0) ("listed but read or unknown: " + ($extra -join ', '))
Check 'A4 each listed table names the feed that fills it' ($wrongFeed.Count -eq 0) ($wrongFeed -join ', ')

$brief = @('Report_ActiveUserDetail', 'Report_TeamsUserActivityDetail', 'Report_TeamsTeamActivityDetail', 'Teams_Team', 'Teams_TeamSettings', 'Teams_Channel', 'Teams_ChannelMember', 'Exo_DistributionGroup',
           'Exo_DynamicDistributionGroup', 'Exo_DynamicDistributionGroupMember', 'Exo_MailContact', 'PowerBi_Workspace')
$read = @($brief | Where-Object { -not $unread.Contains($_) })
Check 'B1 the tables the brief names are on the list, but the three a view reads now: the two usage reports of the activity definition (identity and licences packs) and Teams_Team (Group_UsedFor)' (($read -join ',') -eq 'Report_ActiveUserDetail,Report_TeamsUserActivityDetail,Teams_Team') ($read -join ', ')
if ($read.Count) { Write-Host "NOTE  read by a view now, so not on the list: $($read -join ', ')" }

# ---------------------------------------------------------------- C: controls
$first = @($unread.Keys)[0]
$planted = $viewText + "`nCREATE VIEW Planted AS SELECT * FROM ${first}_Current;"
$u2 = Get-Unread $collected $planted
Check "C1 control: a planted view that reads $first takes it off the list" ($unread.Contains($first) -and -not $u2.Contains($first) -and $u2.Count -eq $unread.Count - 1)
$longer = Get-Unread ([ordered]@{ Spo_Site = 'x' }) 'SELECT * FROM Spo_SiteWeb_Current'
Check 'C2 control: a longer table name (Spo_SiteWeb) does not count as a read of Spo_Site' ($longer.Contains('Spo_Site'))
$dropped = [ordered]@{}; foreach ($k in @($doc.Keys)[1..($doc.Count - 1)]) { $dropped[$k] = $doc[$k] }
Check 'C3 control: a row taken out of the document is found as missing' (@($unread.Keys | Where-Object { -not $dropped.Contains($_) }).Count -eq 1)
$grown = [ordered]@{}; foreach ($k in $doc.Keys) { $grown[$k] = $doc[$k] }; $grown['Entra_User'] = 'graph-users'
Check 'C4 control: a row for a table that a view reads (Entra_User) is found as extra' (@($grown.Keys | Where-Object { -not $unread.Contains($_) }).Count -eq 1)
$commented = Get-Unread ([ordered]@{ Svc_Message = 'x' }) (Get-SqlWithoutComments "-- reads Svc_Message_Current`nSELECT 1")
Check 'C5 control: a name that appears only in a comment is not a read' ($commented.Contains('Svc_Message'))
Write-Host ''
Write-Host "Test-CollectedUnread: $script:pass passed, $script:fail failed"
exit $script:fail
