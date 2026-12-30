<#
.SYNOPSIS  Tests of the one definition of activity (the block "Recorded use of the licensed services" of reports\identity\views.sql and reports\licences\views.sql): the states, the reference date, the concealed-names status,
           the two copies agreeing, and the rule that a SIGN-IN DATE NEVER DECIDES whether an account is active, inactive or unused. Invented contoso rows, temporary databases.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, reports\*\views.sql, the SQLite driver in lib\sqlite.
WRITES: temporary databases and configs under $env:TEMP, removed at the end.
Exit code = number of failed checks. Without the driver: one SKIPPED line, exit 0.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-activity-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
function Land($s, [string]$Feed, [hashtable]$Tables, [datetime]$When) {
    $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $When
    foreach ($t in $Tables.Keys) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $Tables[$t]) -LoadId $id -NowUtc $When }
    Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $When.AddMinutes(5)
    $null = Update-MggCurrentView -Store $s -Feed $Feed
}
function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text) } finally { Close-MggStore -Store $st } }
function CsvOn([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $st -Path $f; $null = @(Update-MggKeptResults -Store $st) } finally { Close-MggStore -Store $st }      # the runner refreshes the stale kept tables after an import
}
function WOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Invoke-MggNonQuery -Store $st -Sql $Text; $null = @(Update-MggKeptResults -Store $st) } finally { Close-MggStore -Store $st } }      # the kept tables follow a changed setup table, as the runner does after an import
function Install([string]$Db, [string]$Report) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $Report 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
$now = [datetime]::UtcNow
function Day([double]$d) { $now.AddDays($d).ToString('yyyy-MM-dd') }
function Iso([double]$d) { $now.AddDays($d).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") }

try {
    # ================================================================ A  the files: the copies are the same, the scan
    $idSql = ([IO.File]::ReadAllText((Join-Path $root 'reports\identity\views.sql'))) -replace "`r`n", "`n"
    $lcSql = ([IO.File]::ReadAllText((Join-Path $root 'reports\licences\views.sql'))) -replace "`r`n", "`n"
    function Block([string]$t, [string]$p) {
        $a = $t.IndexOf('-- ===== Recorded use'); $b = $t.IndexOf('-- ===== The open list')
        if ($a -lt 0 -or $b -lt $a) { return $null }
        $x = $t.Substring($a, $b - $a)
        $x = $x -replace ", \(SELECT CAST\(trim\(Value\) AS INTEGER\) FROM Setup_IdentitySetting[^\n]*?LIMIT 1\)", ''        # the identity pack alone also reads its old InactiveDays row as a fallback
        $x.Replace($p, '{P}')
    }
    $bi = Block $idSql 'Identity'; $bl = Block $lcSql 'Licence'
    Check 'A1 both packs have the block "Recorded use of the licensed services" before the findings-loop section' ($bi -and $bl)
    Check 'A1 the two copies are the same text once the prefix is replaced' ($bi -ceq $bl) "identity $($bi.Length) chars, licences $($bl.Length) chars"
    Check 'A1 the block names every activity input and no sign-in table or column' ($bi -match 'Report_ActiveUserDetail_Current' -and $bi -match 'Report_MailboxUsageDetail_Current' -and $bi -match 'Report_TeamsUserActivityDetail_Current' -and $bi -match 'Exo_MailboxStatistics_Current' -and $bi -notmatch 'Entra_UserSignInActivity|LastSignInDateTime|LastSuccessful|LastNonInteractive')
    function EvOf([string]$b) { $x = $b.IndexOf('ev AS MATERIALIZED'); $y = $b.IndexOf('GROUP BY K)', $x); if ($x -lt 0 -or $y -lt $x) { '' } else { $b.Substring($x, $y - $x) } }
    Check 'A2 the evidence of use (ev) reads the three usage reports and NOT the mailbox statistics; the statistics date is a separate column, and the later of the two is never computed' ((EvOf $bi) -match 'Report_ActiveUserDetail_Current' -and (EvOf $bi) -notmatch 'Exo_MailboxStatistics' -and (EvOf $bl) -notmatch 'Exo_MailboxStatistics' -and $bi -match 'AS ExchangeStatsLastActivity' -and $bi -notmatch "'exo-mailbox-statistics'")
    $oldText = $(if (Get-Command git -ErrorAction SilentlyContinue) { (git -C $root show b659f78:reports/identity/views.sql 2>$null) -join "`n" })
    if ($oldText -match 'ev AS MATERIALIZED') { Check 'A2 NEGATIVE CONTROL: the block of the activity branch, where the statistics were a source of Exchange use measured to their load date, is caught by the same test' ((EvOf $oldText) -match 'Exo_MailboxStatistics') } else { Write-Host 'NOTE  A2 negative control skipped: the history of the activity branch is not available here' }
    foreach ($p in 'identity', 'licences') {
        $decl = [IO.File]::ReadAllText((Join-Path $root "reports\$p\setup-tables.txt"))
        Check "A2 $p declares the setup tables ActivitySetting and ActivityExempt and ships examples with the declared header" ($decl -match '(?m)^ActivitySetting:\s*Setting, Value' -and $decl -match '(?m)^ActivityExempt:\s*Kind, Value, Note' -and ((Get-Content (Join-Path $root "reports\$p\setup-tables\ActivitySetting.example.csv") -TotalCount 1) -eq 'Setting,Value') -and ((Get-Content (Join-Path $root "reports\$p\setup-tables\ActivityExempt.example.csv") -TotalCount 1) -eq 'Kind,Value,Note'))
    }

    # the scan: no view computes an activity, inactivity or unused state from a sign-in column. A sign-in column may be SELECTed (shown) and may be the input of a column that says what is known about the
    # sign-in itself (LastSignInState). It may not appear in a CASE, WHERE, HAVING, ORDER BY, GROUP BY or ON, except in the allow-list.
    $signCols = 'LastSignIn', 'DaysSinceSignIn', 'LastSignInUtc', 'LastSignInDateTime', 'LastNonInteractiveSignInDateTime', 'LastSuccessfulSignInDateTime', 'SignedInRecently', 'SignInFeed'
    $allow = @("THEN 'No sign-in on record'")        # the display column LastSignInState ('Known' / 'No sign-in on record' / 'Not collected'): a statement about the sign-in feed, not about activity
    function Find-SignInUse([string]$Sql) {
        $hits = @()
        $clean = ($Sql -split "`n" | ForEach-Object { $_ -replace '--.*$', '' }) -join "`n"
        $names = ($signCols | ForEach-Object { [regex]::Escape($_) }) -join '|'
        foreach ($stmt in [regex]::Split($clean, '(?i)(?=\bCREATE VIEW\b)')) {
            $m = [regex]::Match($stmt, '(?i)^CREATE VIEW (\w+)'); if (-not $m.Success) { continue }
            $view = $m.Groups[1].Value
            # (a) inside a CASE ... END (innermost first, every nesting level is looked at)
            $open = New-Object System.Collections.Generic.List[int]
            foreach ($t in [regex]::Matches($stmt, '(?i)\bCASE\b|\bEND\b')) {
                if ($t.Value -ieq 'CASE') { $open.Add($t.Index) } elseif ($open.Count -gt 0) {
                    $st = $open[$open.Count - 1]; $open.RemoveAt($open.Count - 1)
                    $span = $stmt.Substring($st, $t.Index + 3 - $st)
                    if ($span -match "(?i)\b($names)\b" -and -not ($allow | Where-Object { $span.Contains($_) })) { $hits += "$view : CASE uses a sign-in column: $($span.Substring(0, [Math]::Min(110, $span.Length)) -replace '\s+', ' ')" }
                }
            }
            # (b) after WHERE / HAVING / ORDER BY / GROUP BY / ON
            foreach ($o in [regex]::Matches($stmt, "(?i)\b($names)\b")) {
                $kw = [regex]::Matches($stmt.Substring(0, $o.Index), '(?i)\b(SELECT|FROM|WHERE|HAVING|ORDER BY|GROUP BY|ON|JOIN)\b')
                if ($kw.Count -gt 0 -and $kw[$kw.Count - 1].Value -match '(?i)^(WHERE|HAVING|ORDER BY|GROUP BY|ON)$') { $hits += "$view : $($kw[$kw.Count - 1].Value) uses $($o.Value)" }
            }
        }
        $hits
    }
    $all = @()
    foreach ($d in @(Get-ChildItem (Join-Path $root 'reports') -Directory | Where-Object { $_.Name -ne 'apps' })) {        # the apps pack reads an APPLICATION's own sign-in record, a different thing (reported to the owner)
        $f = Join-Path $d.FullName 'views.sql'; if (Test-Path $f) { $all += Find-SignInUse ([IO.File]::ReadAllText($f)) }
    }
    $nf = Join-Path $root 'notify\views.sql'; if (Test-Path $nf) { $all += Find-SignInUse ([IO.File]::ReadAllText($nf)) }
    Check 'A3 no view of any pack (user accounts and guests) uses a sign-in column in a CASE, WHERE, HAVING, ORDER BY, GROUP BY or ON' ($all.Count -eq 0) ($all -join ' | ')
    $bad1 = Find-SignInUse "CREATE VIEW X_Bad AS SELECT UserId, CASE WHEN LastSignIn < date('now') THEN 'Inactive' ELSE 'Active' END AS S FROM t;"
    $bad2 = Find-SignInUse "CREATE VIEW X_Bad2 AS SELECT UserId FROM t WHERE DaysSinceSignIn > 90;"
    $bad3 = Find-SignInUse "CREATE VIEW X_Bad3 AS SELECT UserId, LastSignIn FROM t ORDER BY LastSignIn;"
    $ok1 = Find-SignInUse "CREATE VIEW X_Ok AS SELECT UserId, LastSignIn, DaysSinceSignIn FROM t;"
    Check 'A3 the scan itself: it finds a CASE, a WHERE and an ORDER BY on a sign-in column and lets a plain display column pass' ($bad1.Count -ge 1 -and $bad2.Count -ge 1 -and $bad3.Count -ge 1 -and $ok1.Count -eq 0) "$($bad1.Count) $($bad2.Count) $($bad3.Count) $($ok1.Count)"
    # the wording rule: the new texts describe the USE of the licensed services, never the person, and show no count of what a person did
    $forbid = '\b(inactive|idle|dormant)\b'          # case-sensitive on the all-capitals rule codes (GUEST-INACTIVE and INACTIVE-LICENSED are codes): only words in lower case or capitalised count
    function Find-Words([string]$Text, [string]$Where) { foreach ($m in [regex]::Matches($Text, $forbid, 'IgnoreCase')) { if ($m.Value -cne $m.Value.ToUpper()) { "$Where : $($m.Value)" } } }
    $words = @()
    $words += Find-Words $bi 'identity activity block'; $words += Find-Words $bl 'licences activity block'
    foreach ($lit in [regex]::Matches(($idSql -split "`n" | Where-Object { $_ -notmatch '^\s*--' }) -join "`n", "'((?:[^']|'')*)'")) { $words += Find-Words $lit.Groups[1].Value 'identity string literal' }
    $lcA = $lcSql.IndexOf('-- ===== Recorded use'); $lcPerson = $lcSql.IndexOf('CREATE VIEW Licence_Person')
    $words += Find-Words $lcSql.Substring($lcPerson, [Math]::Min(3200, $lcSql.Length - $lcPerson)) 'Licence_Person'
    Check 'A5 the texts that describe use (the activity blocks, every string of the identity pack, Licence_Person) have no word inactive, idle or dormant for a person or an account' ($words.Count -eq 0) ($words -join ' | ')
    Check 'A5 the activity blocks read only dates of use: no count of messages, mails, meetings or files per person is read or shown' ($bi -cnotmatch 'Item_Count|Active_File|Team_Chat|Private_Chat|Meetings|Calls|Post_Messages|Reply_Messages|Storage_Used|ItemCount|TotalItemSize')
    $h = [IO.File]::ReadAllText((Join-Path $root 'collectors\graph-user-signin-activity.ps1')); $dm = [IO.File]::ReadAllText((Join-Path $root 'docs\field-guide\data-mapping.md'))
    Check 'A4 the sign-in collector is still there, lands Entra_UserSignInActivity and says in its header and doc that the date is a fact, not used for activity' ($h -match 'tables:\s*Entra_UserSignInActivity' -and $h -match '(?i)not used for activity' -and $dm -match '(?i)not used for activity')

    # ================================================================ B  a store per pack and mode: the cases
    # Refresh dates: the active-user and mailbox usage reports are 6 days old, the Teams report 2 days old; the mailbox statistics were loaded now.
    $rA = Day -6; $rT = Day -2
    $u = [ordered]@{}; $n = 0
    foreach ($k in 'recent', 'nosign', 'shared', 'room', 'svc', 'quiet', 'border', 'over', 'mixed', 'stats', 'pat') { $n++; $u[$k] = ('c0000000-0000-0000-0000-{0:D12}' -f $n) }
    function Upn($k) { if ($k -eq 'svc') { 'svc-backup@contoso.com' } else { "$k@contoso.com" } }
    function UserRow($k) { $r = [ordered]@{ Id = $u[$k]; UserPrincipalName = (Upn $k); DisplayName = "Name $k"; Mail = (Upn $k); UserType = 'Member'; AccountEnabled = 1; Department = 'Finance'; CompanyName = 'Contoso'
        CreatedDateTime = (Iso -500); ExternalUserState = $null; ExternalUserStateChangeDateTime = $null; JobTitle = $null; OfficeLocation = $null; City = $null; Country = $null; UsageLocation = $null; EmployeeType = $null }
        foreach ($i in 1..15) { $r["ExtensionAttribute$i"] = $null }
        $r }
    function Au($upn, $mail = $null, $teams = $null, $refresh = $rA) { [ordered]@{ Report_Refresh_Date = $refresh; User_Principal_Name = $upn; Is_Deleted = 'False'; Exchange_Last_Activity_Date = $mail; OneDrive_Last_Activity_Date = $null; SharePoint_Last_Activity_Date = $null; Teams_Last_Activity_Date = $teams; Yammer_Last_Activity_Date = $null } }
    function Build([string]$Path, [string]$Mode) {
        $s = Open-MggStore -Path $Path -DriverPath $DriverPath
        try {
            foreach ($f in @(@('graph-users', 'Entra_User'), @('graph-user-signin-activity', 'Entra_UserSignInActivity'), @('graph-user-licenses', 'Entra_UserLicense'), @('graph-report-active-users', 'Report_ActiveUserDetail'), @('graph-report-teams-user-activity', 'Report_TeamsUserActivityDetail'),
                           @('exo-mailboxes', 'Exo_Mailbox'), @('exo-mailbox-statistics', 'Exo_MailboxStatistics'), @('graph-report-mailbox-usage', 'Report_MailboxUsageDetail'))) {
                Register-MggFeed -Store $s -Name $f[0] -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables $f[1]
            }
            Land $s 'graph-users' @{ Entra_User = @($u.Keys | ForEach-Object { UserRow $_ }) } $now.AddHours(-1)
            Land $s 'graph-user-licenses' @{ Entra_UserLicense = @($u.Keys | ForEach-Object { [ordered]@{ UserId = $u[$_]; UserPrincipalName = (Upn $_); SkuId = 'f0000000-0000-0000-0000-000000000001'; AssignedByGroup = $null; State = 'Active'; Error = $null; LastUpdatedDateTime = $null; DisabledPlans = '' } }) } $now.AddHours(-1)
            if ($Mode -ne 'nofeeds') {
                # 'recent' signed in YESTERDAY; 'quiet' has an older sign-in; nobody else has a row. In the nofeeds mode the sign-in feed has nothing at all.
                Land $s 'graph-user-signin-activity' @{ Entra_UserSignInActivity = @([ordered]@{ UserId = $u['recent']; UserPrincipalName = $null; LastSignInDateTime = (Iso -1); LastNonInteractiveSignInDateTime = $null; LastSuccessfulSignInDateTime = (Iso -1) },
                                                                                  [ordered]@{ UserId = $u['quiet']; UserPrincipalName = $null; LastSignInDateTime = (Iso -3); LastNonInteractiveSignInDateTime = $null; LastSuccessfulSignInDateTime = $null }) } $now.AddHours(-1)
            }
            if ($Mode -eq 'normal') {
                Land $s 'exo-mailboxes' @{ Exo_Mailbox = @(
                    [ordered]@{ ExternalDirectoryObjectId = $u['shared']; UserPrincipalName = (Upn 'shared'); PrimarySmtpAddress = (Upn 'shared'); DisplayName = 'Name shared'; RecipientTypeDetails = 'SharedMailbox'; Alias = 'shared'; ArchiveStatus = 'None'; LitigationHoldEnabled = 0 },
                    [ordered]@{ ExternalDirectoryObjectId = $u['room']; UserPrincipalName = (Upn 'room'); PrimarySmtpAddress = (Upn 'room'); DisplayName = 'Name room'; RecipientTypeDetails = 'RoomMailbox'; Alias = 'room'; ArchiveStatus = 'None'; LitigationHoldEnabled = 0 },
                    [ordered]@{ ExternalDirectoryObjectId = $u['stats']; UserPrincipalName = (Upn 'stats'); PrimarySmtpAddress = (Upn 'stats'); DisplayName = 'Name stats'; RecipientTypeDetails = 'UserMailbox'; Alias = 'stats'; ArchiveStatus = 'None'; LitigationHoldEnabled = 0 }) } $now.AddHours(-1)
                Land $s 'exo-mailbox-statistics' @{ Exo_MailboxStatistics = @([ordered]@{ Mailbox = (Upn 'stats'); Archive = 0; ItemCount = $null; TotalItemSizeBytes = 1000; LastLogonTime = $null; LastUserActionTime = (Iso -10); LastInteractionTime = $null }) } $now.AddHours(-1)
                Land $s 'graph-report-mailbox-usage' @{ Report_MailboxUsageDetail = @([ordered]@{ Report_Refresh_Date = $rA; User_Principal_Name = (Upn 'quiet'); Last_Activity_Date = $null; Item_Count = $null; Storage_Used__Byte_ = $null }) } $now.AddHours(-1)
                Land $s 'graph-report-active-users' @{ Report_ActiveUserDetail = @(
                    (Au (Upn 'recent') (Day -200)),                              # signed in yesterday, but no service activity for 200 days: Inactive
                    (Au (Upn 'nosign') (Day -9)),                                # no sign-in on record; mail 3 days before a refresh date that is 6 days old: Active, 3 days
                    (Au (Upn 'quiet')),                                          # listed, no dates: No activity on record
                    (Au (Upn 'border') (Day -96)),                               # 90 days before the refresh date (-6): Active (the limit is "longer than")
                    (Au (Upn 'over') (Day -97)),                                 # 91 days before the refresh date: Inactive
                    (Au (Upn 'mixed') (Day -9)),
                    (Au 'bf3a9c11d0e24b0f9a77c1d2e3f4a5b6' (Day -1))) } $now.AddHours(-1)     # a name that matches no account is ignored
                Land $s 'graph-report-teams-user-activity' @{ Report_TeamsUserActivityDetail = @([ordered]@{ Report_Refresh_Date = $rT; User_Principal_Name = (Upn 'mixed'); Last_Activity_Date = (Day -8); Is_Deleted = 'False' }) } $now.AddHours(-1)
            }
            if ($Mode -eq 'concealed') {
                Land $s 'graph-report-active-users' @{ Report_ActiveUserDetail = @((Au 'bf3a9c11d0e24b0f9a77c1d2e3f4a5b6' (Day -1)), (Au '0c1d2e3f4a5b6c7d8e9f0a1b2c3d4e5f' (Day -2))) } $now.AddHours(-1)
            }
        } finally { Close-MggStore -Store $s }
    }
    $res = @{}
    foreach ($p in @(@('identity', 'Identity'), @('licences', 'Licence'))) {
        foreach ($mode in 'normal', 'nofeeds', 'concealed') {
            $db = Join-Path $tmp "$($p[0])-$mode\mgg.db"; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $db)
            Build $db $mode
            $r = Install $db $p[0]
            Check "B0 $($p[0]) installs on the $mode store, every view readable" ($r.Code -eq 0 -and $r.Output -match 'notReadable=0') (($r.Output -split "`n" | Select-Object -Last 4) -join ' | ')
            $res["$($p[0])-$mode"] = $db
        }
    }
    foreach ($p in @(@('identity', 'Identity'), @('licences', 'Licence'))) {
        $v = "$($p[1])_Activity"; $db = $res["$($p[0])-normal"]
        $a = @{}; foreach ($x in (QOn $db "SELECT * FROM $v")) { $a[$x.UserPrincipalName] = $x }
        function S($k) { $a[(Upn $k)] }
        Check "B1 $v one row per directory user (11)" ($a.Count -eq 11)
        Check "B2 $v a recent sign-in does not make an account active: recent signed in yesterday, no service activity for 200 days = Inactive" ((S 'recent').ActivityState -eq 'No recent use' -and (S 'recent').LastActivityService -eq 'Exchange')
        Check "B3 $v no sign-in on record but mail 3 days before the refresh date: Active (3 days counted to the refresh date, never 9 to today), ActivityAsOfUtc is the refresh date" ((S 'nosign').ActivityState -eq 'Used' -and [int](S 'nosign').DaysSinceActivity -eq 3 -and (S 'nosign').ActivityAsOfUtc -eq $rA -and (S 'nosign').LastActivityUtc -eq (Day -9))
        Check "B4 $v a shared and a room mailbox are Not applicable, with a reason; a name that looks like a service account (svc-backup) is NOT guessed from its name (BuiltInServiceAccountPatterns is 0 by default)" ((S 'shared').ActivityState -eq 'Not applicable' -and (S 'room').ActivityState -eq 'Not applicable' -and (S 'svc').ActivityState -ne 'Not applicable' -and (S 'shared').ActivityReason -like '*SharedMailbox*')
        Check "B5 $v listed with no use: No use recorded, ListedInReports 1; listed nowhere: Not known (nobody looked), reason not listed in Microsoft's usage reports, ListedInReports 0" ((S 'quiet').ActivityState -eq 'No use recorded' -and (S 'quiet').ListedInReports -eq 1 -and (S 'pat').ActivityState -eq 'Not known' -and (S 'pat').ActivityReason -like 'not listed in Microsoft*' -and (S 'pat').ListedInReports -eq 0 -and (S 'pat').ActivityNote -like 'Not listed in Microsoft*')
        Check "B6 $v the limit: 90 days before the refresh date is Active, 91 is Inactive (InactiveDays 90)" ((S 'border').ActivityState -eq 'Used' -and [int](S 'border').DaysSinceActivity -eq 90 -and (S 'over').ActivityState -eq 'No recent use' -and [int](S 'over').DaysSinceActivity -eq 91)
        Check "B7 $v each date is measured against its own report: Teams (refresh 2 days old, activity 8 days ago) supplies the newest date, so ActivityAsOfUtc is the Teams refresh date and the age is 6; the Exchange date stays a separate column" ((S 'mixed').LastActivityService -eq 'Teams' -and (S 'mixed').ActivityAsOfUtc -eq $rT -and [int](S 'mixed').DaysSinceActivity -eq 6 -and (S 'mixed').ExchangeLastActivity -eq (Day -9) -and (S 'mixed').TeamsLastActivity -eq (Day -8))
        Check "B8 $v the mailbox statistics are NOT a source of use: an account that only the statistics know (10 days ago) is Not known, has no last recorded use and no day count; the statistics date is its own column, ExchangeStatsLastActivity, and is never combined with a report's date" ((S 'stats').ActivityState -eq 'Not known' -and (S 'stats').ListedInReports -eq 0 -and $null -eq (S 'stats').LastActivityUtc -and $null -eq (S 'stats').DaysSinceActivity -and (S 'stats').ExchangeStatsLastActivity -like "$(Day -10)*")
        Check "B9 $v ActivitySource names the feeds with their data as of date" ((S 'recent').ActivitySource -like "*Microsoft 365 usage report, one row per user (data as of $rA)*" -and (S 'recent').ActivitySource -like "*Teams user activity report (data as of $rT)*")
        # the operator's list
        CsvOn $db 'ActivityExempt' "Kind,Value,Note`nUserPrincipalName,quiet@contoso.com,meeting kiosk`nNamePattern,pat*,pattern from the operator`n"
        $x = @{}; foreach ($y in (QOn $db "SELECT UserPrincipalName, ActivityState, ActivityReason FROM $v WHERE UserPrincipalName IN ('quiet@contoso.com', 'pat@contoso.com')")) { $x[$y.UserPrincipalName] = $y }
        Check "B10 $v the operator can extend the list of accounts that are Not applicable (an address, a name pattern)" ($x['quiet@contoso.com'].ActivityState -eq 'Not applicable' -and $x['quiet@contoso.com'].ActivityReason -like '*meeting kiosk*' -and $x['pat@contoso.com'].ActivityState -eq 'Not applicable') ($x.Values | ConvertTo-Json -Compress)
        CsvOn $db 'ActivityExempt' "Kind,Value,Note`n"
        CsvOn $db 'ActivitySetting' "Setting,Value`nInactiveDays,30`nBuiltInServiceAccountPatterns,1`n"
        $y = @{}; foreach ($z in (QOn $db "SELECT UserPrincipalName, ActivityState FROM $v")) { $y[$z.UserPrincipalName] = $z.ActivityState }
        Check "B11 $v InactiveDays 30 and the built-in patterns switched on: border (90 days) is No recent use, the svc account is now Not applicable" ($y['border@contoso.com'] -eq 'No recent use' -and $y['svc-backup@contoso.com'] -eq 'Not applicable') ($y | ConvertTo-Json -Compress)
        CsvOn $db 'ActivitySetting' "Setting,Value`n"
        # no feeds at all
        $nfa = @{}; foreach ($z in (QOn $res["$($p[0])-nofeeds"] "SELECT UserPrincipalName, ActivityState, ActivityReason, LastActivityUtc FROM $v")) { $nfa[$z.UserPrincipalName] = $z }
        Check "B12 $v with no usage report and no statistics collected: every person is Not collected (with the reason), nobody is called inactive; the svc name is not guessed" ($nfa['recent@contoso.com'].ActivityState -eq 'Not known' -and $nfa['recent@contoso.com'].ActivityReason -eq 'usage reports not collected' -and $null -eq $nfa['recent@contoso.com'].LastActivityUtc -and $nfa['svc-backup@contoso.com'].ActivityState -eq 'Not known' -and @($nfa.Values | Where-Object { $_.ActivityState -eq 'No recent use' }).Count -eq 0)
        # concealed names: the one case
        $cdb = $res["$($p[0])-concealed"]; $cc = QOn $cdb "SELECT * FROM $v"; $cs = (QOn $cdb "SELECT * FROM $($p[1])_ActivityStatus")[0]; $ns = (QOn $db "SELECT Note FROM $($p[1])_ActivityStatus")[0]
        $badc = @($cc | Where-Object { (@('Used', 'No recent use', 'No use recorded', 'Not known') -contains $_.ActivityState) -or $_.LastActivityUtc -or $_.LastActivityService -or $_.ActivityAsOfUtc -or $_.DaysSinceActivity -or $_.ActivityNote })
        Check "B13 $v the reports carry names that match no account (concealed): every column of recorded use is NULL, and $($p[1])_ActivityStatus says in one sentence which admin setting to switch off (and says nothing on the healthy store)" ($badc.Count -eq 0 -and $cs.ReportRows -eq 2 -and $cs.ReportRowsMatched -eq 0 -and $cs.Note -like '*Display concealed user, group, and site names in all reports*' -and $null -eq $ns.Note) (($badc | Select-Object -First 1 | ConvertTo-Json -Compress) + ' | ' + $cs.Note)
    }
    $ia = QOn $res['identity-normal'] 'SELECT ActivityState AS S, UserPrincipalName AS U FROM Identity_Activity ORDER BY UserPrincipalName'
    $la = QOn $res['licences-normal'] 'SELECT ActivityState AS S, UserPrincipalName AS U FROM Licence_Activity ORDER BY UserPrincipalName'
    Check 'B14 the two copies give the same state for every account on the same data' ((($ia | ForEach-Object { "$($_.U)=$($_.S)" }) -join ',') -ceq (($la | ForEach-Object { "$($_.U)=$($_.S)" }) -join ','))

    # ================================================================ C  the per-person views show the sign-in as a fact and the activity beside it
    $lp = @{}; foreach ($x in (QOn $res['licences-normal'] 'SELECT * FROM Licence_Person')) { $lp[$x.UserPrincipalName] = $x }
    Check 'C1 Licence_Person ends with LastSignInInteractive, LastSignInNonInteractive, LastSignInSuccessful, SignInDataCollected, LastActivityUtc, LastActivityService, ActivityState (the sign-in times plain and not combined, then the activity)' ((@($lp['recent@contoso.com'].PSObject.Properties.Name)[-7..-1] -join ',') -eq 'LastSignInInteractive,LastSignInNonInteractive,LastSignInSuccessful,SignInDataCollected,LastActivityUtc,LastActivityService,ActivityState')
    Check 'C1 recent: the interactive sign-in is yesterday (a fact) and ActivityState is No recent use; nosign: no sign-in dates and ActivityState Used (two different facts)' ($lp['recent@contoso.com'].LastSignInInteractive -like "$(Day -1)*" -and $lp['recent@contoso.com'].ActivityState -eq 'No recent use' -and $null -eq $lp['nosign@contoso.com'].LastSignInInteractive -and $lp['nosign@contoso.com'].SignInDataCollected -eq 1 -and $lp['nosign@contoso.com'].ActivityState -eq 'Used')
    $lpn = QOn $res['licences-nofeeds'] 'SELECT * FROM Licence_Person'
    Check 'C2 with the sign-in feed not collected the dates are empty and SignInDataCollected says 0 (never an empty date that reads as never signed in)' ($lpn.Count -gt 0 -and @($lpn | Where-Object { $_.SignInDataCollected -ne 0 -or $null -ne $_.LastSignInInteractive }).Count -eq 0)
    $iu = @{}; foreach ($x in (QOn $res['identity-normal'] 'SELECT * FROM Identity_User')) { $iu[$x.UserPrincipalName] = $x }
    Check 'C3 Identity_User carries no sign-in column; the state and flags follow service activity: recent = No recent use, nosign = Used, shared = Not applicable and never flagged' (@($iu['recent@contoso.com'].PSObject.Properties.Name | Where-Object { $_ -match 'SignIn' }).Count -eq 0 -and $iu['recent@contoso.com'].ActivityState -eq 'No recent use' -and $iu['recent@contoso.com'].NoRecentUse -eq 1 -and $iu['nosign@contoso.com'].ActivityState -eq 'Used' -and $iu['nosign@contoso.com'].NoRecentUse -eq 0 -and $iu['shared@contoso.com'].ActivityState -eq 'Not applicable' -and $iu['shared@contoso.com'].NoRecentUse -eq 0)
    $ct = (QOn $res['identity-normal'] 'SELECT * FROM Identity_Counter')[0]; $ist = (QOn $res['identity-normal'] 'SELECT * FROM Identity_ActivityStatus')[0]; $lst = (QOn $res['licences-normal'] 'SELECT * FROM Licence_ActivityStatus')[0]
    Check 'C4 Not known raises no finding and is counted apart: Identity_Counter has ActivityNotKnown 3 (pat, svc-backup, stats: only the statistics list it) = ActivityNotListed 3, ActivityNotCollected 0, the states add up to Users, and both ActivityStatus views say 3 accounts are not listed' ([int]$ct.ActivityNotKnown -eq 3 -and [int]$ct.ActivityNotListed -eq 3 -and [int]$ct.ActivityNotCollected -eq 0 -and ([int]$ct.ActivityUsed + [int]$ct.ActivityNoRecentUse + [int]$ct.ActivityNoUseRecorded + [int]$ct.ActivityNotKnown + [int]$ct.ActivityNotApplicable) -eq [int]$ct.Users -and [int]$ist.AccountsNotListed -eq 3 -and [int]$lst.AccountsNotListed -eq 3 -and $iu['pat@contoso.com'].NoRecentUse -eq 0 -and $iu['svc-backup@contoso.com'].NoRecentUse -eq 0 -and $iu['pat@contoso.com'].FlagNoUseLicensed -eq 0 -and $iu['svc-backup@contoso.com'].FlagNoUseLicensed -eq 0) ($ct | ConvertTo-Json -Compress)
    $in = QOn $res['identity-normal'] 'SELECT UserPrincipalName FROM Identity_NoUse'
    Check 'C3 Identity_NoUse lists recent (signed in yesterday) and over (91 days) only: quiet (listed, no use recorded) is not in it, nor pat or svc-backup (listed nowhere: Not known is not unused), shared, room or nosign' ((@($in | ForEach-Object UserPrincipalName | Sort-Object) -join ',') -eq 'over@contoso.com,recent@contoso.com') (@($in | ForEach-Object UserPrincipalName) -join ',')
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ("Test-ActivityDefinition: {0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail
