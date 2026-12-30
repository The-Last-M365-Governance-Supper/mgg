# Test-SecurityClaims.ps1 - proves the claims of docs\security-assessment.md against the code, so the document cannot drift.
# Static only: it reads src\, collectors\, tools\ and the document, parses PowerShell with the language parser and runs nothing against a
# tenant (nothing is executed from those files). "NC" marks a negative control: the same detector run over a small bad sample, which
# must be caught.
#   pwsh -NoProfile -File tests\Test-SecurityClaims.ps1                 run the checks
#   pwsh -NoProfile -File tests\Test-SecurityClaims.ps1 -PrintTable     print the permissions table the document must contain (rows only)
# Already covered elsewhere and NOT repeated here (the document points to them): Test-Http.ps1 H9 (a non-GET call is refused at run time,
# zero HTTP calls), Test-Collectors.ps1 G2 (no -Method/-Body/-ReadPost in collectors), Test-Exo.ps1 (the read-only guard of exo collectors),
# Test-Console.ps1 (loopback peer, Host, Origin and token checks against the running console), Test-Policy.ps1 (throttling only).
# Exit code = number of failures.
[CmdletBinding()]
param([switch]$PrintTable)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}

# ------------------------------------------------------------------------------------------------ the allow-lists of this test
# Every host the product code may name after http:// or https://. Anything else found in src\ or collectors\ fails the test.
$AllowedHosts = @{
    'login.microsoftonline.com' = 'Entra ID token endpoint (Mgg.Http.psm1, client-credentials with a certificate assertion)'
    'graph.microsoft.com'       = 'Microsoft Graph, the base of the graph connector and the absolute beta URL of graph-app-signin-activity'
    'api.powerbi.com'           = 'Power BI REST, the base of the powerbi connector'
    'analysis.windows.net'      = 'Power BI token audience (a scope string; the engine never connects to this host)'
    '{host}'                    = 'template of the SharePoint token scope: the host of the site URL being read (<tenant>.sharepoint.com or <tenant>-admin.sharepoint.com)'
    'entra.microsoft.com'       = 'a link of Set up, step 2 (the Entra app registrations): opened by the operator''s browser in a new tab with rel=noopener noreferrer; the console never connects to it'
    'api.nuget.org'             = 'named in the text of Set up, step 1 (what tools\Restore-Dependencies.ps1 downloads); only that operator tool connects to it, and only when the operator asks for it'
    '127.0.0.1'                 = 'the local console listens here'
    'localhost'                 = 'the local console listens here as well'
}
# Domain suffixes accepted for a host name written without a scheme (for example "$tenantName.sharepoint.com").
$AllowedSuffixes = 'microsoft.com', 'microsoftonline.com', 'sharepoint.com', 'onmicrosoft.com', 'powerbi.com', 'windows.net'

# Permissions that may be named although they are not "<Area>.Read.<Scope>". Each one needs a reason and is repeated in the document.
$PermissionExceptions = @{
    'Exchange.ManageAsApp' = @{ Collectors = '^exo-'; Needs = 'view-only Exchange role'
        Reason = 'the Entra permission that lets an app use Exchange Online app-only; what it may do is decided by the Exchange role given to the app, which the header must say is view-only' }
    'Sites.FullControl.All' = @{ Collectors = '^spo-site-(owners|propertybag|web|preservation-hold|admin|access)$|^graph-site-app-grants$'; Needs = ''
        Reason = 'app-only SharePoint REST with a certificate needs it (or Sites.Selected, not verified here). The code only issues GET against /_api/ and the HTTP module refuses anything else; the permission itself is broader than the use' }
    'Calendars.ReadBasic.All' = @{ Collectors = '^graph-room-schedule$'; Needs = ''
        Reason = 'a read permission whose name does not hold ".Read.": free/busy times and status of calendars, no subject, no body, no attendees' }
}

# Read-only POSTs allowed in a collector. A collector that needs one must be added here, with the call and the reason, and in the document.
# Such a file may hold exactly one -ReadPost, one -Method POST and one -Body, all on the line that names Call; everything else is checked as for any collector.
$ReadOnlyPostAllowList = @(
    @{ File = 'graph-room-schedule.ps1'; Call = '/calendar/getSchedule'; Reason = 'Graph offers free/busy only as a POST (calendar: getSchedule); the call changes nothing in the tenant' }
    @{ File = 'powerbi-scan.ps1'; Call = '/admin/workspaces/getInfo'; Reason = 'the Power BI metadata scanner takes the list of workspaces to scan only as a POST (Admin WorkspaceInfo PostWorkspaceInfo); the call asks the service to prepare a read-only metadata result and changes nothing in the tenant' }
)

# Commands a collector may call besides Get-* and *-Mgg*: pure utilities (the same idea as the exo guard in Mgg.Exo.psm1).
$CollectorUtilities = 'Select-Object', 'Where-Object', 'ForEach-Object', 'Sort-Object', 'Group-Object', 'Measure-Object', 'ConvertTo-Json', 'ConvertFrom-Json', 'Write-Verbose', 'Out-Null'

# Commands that download or run code, or install something. Never allowed in src\ or collectors\.
$BannedCommands = 'Invoke-Expression', 'iex', 'Install-Module', 'Save-Module', 'Install-Script', 'Save-Script', 'Install-Package', 'Install-PSResource',
                  'Save-PSResource', 'Update-Module', 'Start-BitsTransfer', 'Invoke-Command', 'Register-ScheduledTask', 'New-Service', 'Set-ExecutionPolicy'

# ------------------------------------------------------------------------------------------------ detectors (take text, so negative controls can feed them)
function Get-ParsedCode([string]$Text, [string]$Name = 'x.ps1') {
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, $Name, [ref]$tokens, [ref]$errors)
    $sb = [System.Text.StringBuilder]::new($Text)
    foreach ($t in @($tokens | Where-Object { $_.Kind -eq 'Comment' } | Sort-Object { $_.Extent.StartOffset } -Descending)) {
        $null = $sb.Remove($t.Extent.StartOffset, $t.Extent.EndOffset - $t.Extent.StartOffset)
    }
    [pscustomobject]@{ Code = $sb.ToString(); Ast = $ast; Errors = @($errors) }
}

function Get-FileCode([string]$Path) { Get-ParsedCode ([IO.File]::ReadAllText($Path)) ([IO.Path]::GetFileName($Path)) }

function Find-Hosts([string]$Code) {
    $found = [System.Collections.Generic.List[string]]::new()
    foreach ($m in [regex]::Matches($Code, '(?i)https?://([^/\s''"`)\]:?#\[,;]+)')) {
        $h = $m.Groups[1].Value -replace '\\\.', '.'
        if ($h) { $found.Add($h.ToLowerInvariant()) }
    }
    $found | Select-Object -Unique
}

function Find-BareDomains([string]$Code) {
    $found = [System.Collections.Generic.List[string]]::new()
    foreach ($m in [regex]::Matches($Code, '(?i)\b((?:[a-z0-9-]+\.)+(?:com|net|org|io|us|cn|de|eu|ms|cloud|gov|mil|info|biz))\b')) { $found.Add($m.Groups[1].Value.ToLowerInvariant()) }
    $found | Select-Object -Unique
}

function Test-HostAllowed([string]$HostName) {
    if ($AllowedHosts.ContainsKey($HostName)) { return $true }
    $false
}

function Test-DomainAllowed([string]$Domain) {
    foreach ($s in $AllowedSuffixes) { if ($Domain -eq $s -or $Domain.EndsWith(".$s")) { return $true } }
    foreach ($h in $AllowedHosts.Keys) { if ($Domain -eq $h) { return $true } }
    $false
}

function Get-CommandNames($Ast) {
    foreach ($c in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $n = $c.GetCommandName()
        [pscustomobject]@{ Name = $(if ($n) { $n } else { '<dynamic: ' + $c.Extent.Text + '>' }); Line = $c.Extent.StartLineNumber }
    }
}

function Get-OwnFunctions($Ast) {
    @($Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name.ToLowerInvariant() })
}

function Get-BannedHits($Parsed) {
    foreach ($c in (Get-CommandNames $Parsed.Ast)) { if ($BannedCommands -contains $c.Name) { "line $($c.Line): $($c.Name)" } }
}

# A collector may only read: Get-*, *-Mgg*, a function it defines, a utility. Everything else (Set-, New-, Remove-, Add-, Invoke-RestMethod, Invoke-WebRequest, ...) is a hit.
function Get-CollectorWriteHits($Parsed) {
    $own = Get-OwnFunctions $Parsed.Ast
    foreach ($c in (Get-CommandNames $Parsed.Ast)) {
        $n = $c.Name
        if ($n -match '^Get-[A-Za-z]' -or $n -match '^[A-Za-z]+-Mgg' -or $own -contains $n.ToLowerInvariant() -or $CollectorUtilities -contains $n) { continue }
        "line $($c.Line): $n"
    }
    foreach ($m in [regex]::Matches($Parsed.Code, '-Method\b|-ReadPost\b|-Body\b|\b(?:POST|PATCH|PUT|DELETE)\b')) { "text: $($m.Value)" }
}
# For a file on the read-only POST allow-list: the text hits are accepted only when they are exactly one -Method POST, one -Body and one -ReadPost on one line that names the allowed call.
function Get-AllowedPostProblems([string]$Code, [string]$Call) {
    $lines = @($Code -split "`n" | Where-Object { $_ -match '-Method\b|-ReadPost\b|-Body\b|\b(?:POST|PATCH|PUT|DELETE)\b' })
    if ($lines.Count -ne 1) { "expected one line with a method, found $($lines.Count)"; return }
    $l = $lines[0]
    if ([regex]::Matches($l, '-ReadPost\b').Count -ne 1 -or [regex]::Matches($l, '-Method\s+POST\b').Count -ne 1 -or [regex]::Matches($l, '-Body\b').Count -ne 1) { 'the line is not one -Method POST -Body -ReadPost call' }
    if ($l -match '\b(?:PATCH|PUT|DELETE)\b') { 'the line names another method' }
    if ($l -notmatch 'Invoke-MggApi\b' -or $l -notmatch [regex]::Escape($Call)) { "the line does not call $Call through Invoke-MggApi" }
}

function Get-PermissionTokens([string]$Text) { Get-MggPermissionToken $Text }

function Get-PermissionProblems([string]$Collector, [string]$Text) {
    foreach ($t in (Get-PermissionTokens $Text)) {
        $ex = $PermissionExceptions[$t]
        if ($ex) {
            if ($Collector -notmatch $ex.Collectors) { "$t is not allowed for $Collector"; continue }
            if ($ex.Needs -and $Text -notmatch [regex]::Escape($ex.Needs)) { "$t needs the words '$($ex.Needs)' in the header" }
            continue
        }
        if ($t.Substring($t.IndexOf(".")) -match "(?i)write|send|manage|fullcontrol|readwrite") { "$t is not read-only"; continue }
        if ($t -notmatch '\.Read(Basic)?\.') { "$t is not a .Read. or .ReadBasic. permission" }
    }
    if (-not (Get-PermissionTokens $Text)) { 'no permission named' }
}

function Get-ConsoleBindProblems([string]$Code) {
    $adds = @([regex]::Matches($Code, 'Prefixes\.Add\(\s*([^)]*)\)') | ForEach-Object { $_.Groups[1].Value.Trim() })
    if ($adds.Count -eq 0) { 'no listener prefix found' }
    foreach ($a in $adds) { if ($a -notmatch '^"http://(127\.0\.0\.1|localhost):\$Port/"$') { "prefix is not loopback: $a" } }
    if ($Code -match 'IPAddress\]::Any|0\.0\.0\.0|\[::\]|Prefixes\.Add\(\s*"http://[+*]') { 'a wildcard bind is present' }
    if ($Code -notmatch 'IsLoopback\(\$req\.RemoteEndPoint\.Address\)') { 'the loopback peer check is missing' }
    if ($Code -notmatch '\$hostHeader -cnotin \$allowedHosts') { 'the Host header check is missing' }
    if ($Code -notmatch 'FixedTimeEquals') { 'the token comparison is missing' }
}

# ------------------------------------------------------------------------------------------------ the collector headers
# The derivation (header -> permissions table row) lives in src\lib\Mgg.Setup.psm1: the console's Set up page lists the permissions of the chosen feeds with the same code.
Import-Module (Join-Path $root 'src\lib\Mgg.Setup.psm1') -Force -DisableNameChecking
$collectors = @(Get-MggCollectorHeaders (Join-Path $root 'collectors'))
$collectorFiles = @($collectors | ForEach-Object { $_.File })
function Get-ExpectedTableRows { Get-MggPermissionTable -Collector $collectors }
if ($PrintTable) { Get-ExpectedTableRows; exit 0 }

$srcFiles = @(Get-ChildItem -LiteralPath (Join-Path $root 'src') -Recurse -File -Include *.ps1, *.psm1 | Sort-Object FullName)
$allFiles = @($srcFiles) + @($collectorFiles)
$parsed = @{}
foreach ($f in $allFiles) { $parsed[$f.FullName] = Get-FileCode $f.FullName }
$docPath = Join-Path $root 'docs\security-assessment.md'
$doc = if (Test-Path -LiteralPath $docPath) { [IO.File]::ReadAllText($docPath) } else { '' }
function Rel($f) { $f.FullName.Substring($root.Length + 1) }

# ------------------------------------------------------------ P: permissions in the collector headers are read-only
Check 'P0 every collector has an mgg header with a permissions line' (@($collectors | Where-Object { -not $_.Header -or -not $_.Header['permissions'] }).Count -eq 0) (($collectors | Where-Object { -not $_.Header -or -not $_.Header['permissions'] } | ForEach-Object Name) -join ',')
$permBad = foreach ($c in $collectors) { foreach ($p in (Get-PermissionProblems $c.Name ([string]$c.Header['permissions']))) { "$($c.Name): $p" } }
Check 'P1 every permission named in a collector header is a read permission (or a documented exception)' (@($permBad).Count -eq 0) (@($permBad) -join '; ')
Check 'P1 NC a Write permission is caught' (@(Get-PermissionProblems 'graph-x' 'Microsoft Graph User.ReadWrite.All (application)').Count -gt 0)
Check 'P1 NC a Send permission is caught' (@(Get-PermissionProblems 'graph-x' 'Microsoft Graph Mail.Send (application)').Count -gt 0)
Check 'P1 NC a Manage / FullControl permission outside the exceptions is caught' (@(Get-PermissionProblems 'graph-x' 'Microsoft Graph Sites.FullControl.All (application)').Count -gt 0 -and @(Get-PermissionProblems 'graph-x' 'Exchange.ManageAsApp').Count -gt 0)
Check 'P1 NC an Exchange collector without the view-only role wording is caught' (@(Get-PermissionProblems 'exo-x' 'Exchange.ManageAsApp (application) and the Organization Management role').Count -gt 0)
Check 'P1 NC a permission that is not a .Read. one is caught' (@(Get-PermissionProblems 'graph-x' 'Microsoft Graph User.Invite.All (application)').Count -gt 0)
Check 'P1 NC a read permission passes' (@(Get-PermissionProblems 'graph-x' 'Microsoft Graph User.Read.All (application)').Count -eq 0)
$usedExceptions = @($collectors | ForEach-Object { Get-PermissionTokens ([string]$_.Header['permissions']) } | Where-Object { $PermissionExceptions.ContainsKey($_) } | Select-Object -Unique)
Check 'P2 every permission exception in use is named, with its reason, in the document' (@($usedExceptions | Where-Object { $doc -notmatch [regex]::Escape($_) }).Count -eq 0) (($usedExceptions | Where-Object { $doc -notmatch [regex]::Escape($_) }) -join ',')
Check 'P2 the document says the broad SharePoint permission is a known limit' ($doc -match 'Sites\.FullControl\.All' -and $doc -match '(?i)broader than')
$postDocBad = @($ReadOnlyPostAllowList | Where-Object { $doc -notmatch [regex]::Escape($_.File) -or $doc -notmatch [regex]::Escape($_.Call.Split('/')[-1]) })
Check 'P3 every read-only POST on the allow-list is named in the document, with its file and its call, and the document counts them' ($postDocBad.Count -eq 0 -and $doc -match "(?i)\*\*$($ReadOnlyPostAllowList.Count) read-only POST") (($postDocBad | ForEach-Object { $_.File }) -join ',')

# P4: no collector header may name a permission that reads the content of mail, calendar events, chats or channel messages, notes, contacts, meetings or files.
# The area is the part before the first dot (Mail.Read.All -> Mail), compared as a whole word, so Channel.ReadBasic.All and ChannelMember.Read.All are not caught.
# Calendars.ReadBasic.All (free/busy, no subject, body or attendees) is the one named exception, already limited to graph-room-schedule by $PermissionExceptions.
# Sites.Selected and the other Sites.* names are not content areas here (they name a scope, not content).
$ContentAreas = @('Mail', 'MailboxItem', 'MailboxFolder', 'Files', 'Chat', 'ChatMessage', 'ChannelMessage', 'Notes', 'Contacts', 'Calendars', 'OnlineMeetings')
function Get-ContentPermissionProblems([string]$Text) {
    foreach ($t in (Get-PermissionTokens $Text)) {
        $area = $t.Substring(0, $t.IndexOf('.'))
        if ($t -ceq 'Calendars.ReadBasic.All') { continue }
        if ($ContentAreas -contains $area) { "$t reads content ($area.*)" }
    }
}
$contentBad = @($collectors | ForEach-Object { $n = $_.Name; Get-ContentPermissionProblems ([string]$_.Header['permissions']) | ForEach-Object { "$n`: $_" } })
Check "P4 no collector header names a mail, calendar, chat, channel message, notes, contacts, meeting or file content permission ($($collectors.Count) headers read)" ($contentBad.Count -eq 0 -and $collectors.Count -ge 40) ($contentBad -join '; ')
Check 'P4 NC a mail permission is caught' (@(Get-ContentPermissionProblems 'Microsoft Graph Mail.Read (application)').Count -eq 1)
Check 'P4 NC Mail.ReadBasic.All, MailboxItem.Read.All and MailboxFolder.Read.All are caught' (@(Get-ContentPermissionProblems 'Mail.ReadBasic.All, MailboxItem.Read.All and MailboxFolder.Read.All (application)').Count -eq 3)
Check 'P4 NC a file permission is caught' (@(Get-ContentPermissionProblems 'Microsoft Graph Files.Read.All (application)').Count -eq 1)
Check 'P4 NC chat, chat message, channel message and notes permissions are caught' (@(Get-ContentPermissionProblems 'Chat.Read.All, ChatMessage.Read.All, ChannelMessage.Read.All, Notes.Read.All (application)').Count -eq 4)
Check 'P4 NC a calendar content permission is caught' (@(Get-ContentPermissionProblems 'Microsoft Graph Calendars.Read (application)').Count -eq 1)
Check 'P4 NC the named calendar exception, Sites.Selected and the metadata permissions pass' (@(Get-ContentPermissionProblems 'Calendars.ReadBasic.All, Sites.Selected, Channel.ReadBasic.All, ChannelMember.Read.All, User.Read.All (application)').Count -eq 0)

# ------------------------------------------------------------ H: hosts
$hostBad = [System.Collections.Generic.List[string]]::new()
foreach ($f in $allFiles) {
    $code = $parsed[$f.FullName].Code
    foreach ($h in (Find-Hosts $code)) { if (-not (Test-HostAllowed $h)) { $hostBad.Add("$(Rel $f): $h") } }
    foreach ($d in (Find-BareDomains $code)) { if (-not (Test-DomainAllowed $d)) { $hostBad.Add("$(Rel $f): $d (no scheme)") } }
}
$page = Join-Path $root 'src\console\index.html'
$pageHosts = @([regex]::Matches([IO.File]::ReadAllText($page), '(?i)(?:https?:)?//([a-z0-9.-]+\.[a-z]{2,})') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -notmatch '^www\.w3\.org$' })
foreach ($h in $pageHosts) { $hostBad.Add("src\console\index.html: $h") }
Check 'H1 src\ and collectors\ (and the console page) name only hosts of the allow-list' ($hostBad.Count -eq 0) ($hostBad -join '; ')
Check 'H1 NC a host outside the list is caught' (@(Find-Hosts 'Invoke-WebRequest -Uri https://telemetry.example.net/x' | Where-Object { -not (Test-HostAllowed $_) }).Count -eq 1)
Check 'H1 NC a host without a scheme is caught' (@(Find-BareDomains '$h = "collect.example.org"' | Where-Object { -not (Test-DomainAllowed $_) }).Count -eq 1)
Check 'H1 NC an allowed host passes' (@(Find-Hosts '"https://graph.microsoft.com/v1.0"' | Where-Object { -not (Test-HostAllowed $_) }).Count -eq 0)
$httpText = $parsed[(Join-Path $root 'src\lib\Mgg.Http.psm1')].Code
Check 'H2 the HTTP module pins a connector with a fixed base to that host (a token goes only to the host it was issued for)' ($httpText -match 'Resolve-MggUrl' -and $httpText -match '\$u\.Host -ine \(\[uri\]\$Def\.BaseUrl\)\.Host' -and $httpText -match "not an https URL")
$baseUrls = @([regex]::Matches($httpText, "BaseUrl\s*=\s*'(https://[^']+)'") | ForEach-Object { ([uri]$_.Groups[1].Value).Host })
Check 'H2 the connectors with a fixed base are graph.microsoft.com (graph, and mail: the optional sender, its own app) and api.powerbi.com' (($baseUrls | Sort-Object) -join ',' -eq 'api.powerbi.com,graph.microsoft.com,graph.microsoft.com') ($baseUrls -join ',')
Check 'H2 the spo connector has no fixed base, so its host is pinned to the tenant''s SharePoint hosts instead: the document must say so' ($httpText -match '(?s)spo\s*=\s*@\{.*?BaseUrl\s*=\s*\$null' -and $httpText -match 'function Get-MggSharePointHost' -and $httpText -match 'Get-MggSharePointHost' -and $doc -match '(?i)spo connector' -and $doc -match '(?i)tenant.s SharePoint hosts')
Check 'H3 the document names every allow-listed host' (@($AllowedHosts.Keys | Where-Object { $_ -ne '{host}' -and $doc -notmatch [regex]::Escape($_) }).Count -eq 0) (($AllowedHosts.Keys | Where-Object { $_ -ne '{host}' -and $doc -notmatch [regex]::Escape($_) }) -join ',')
foreach ($t in 'tools\Restore-Dependencies.ps1', 'tools\Import-MggDashboards.ps1') {
    $tp = Get-FileCode (Join-Path $root $t)
    $th = @(Find-Hosts $tp.Code)
    Check "H4 operator tool ${t}: its hosts ($($th -join ', ')) are named in the document" ($th.Count -gt 0 -and @($th | Where-Object { $doc -notmatch [regex]::Escape($_) }).Count -eq 0) ($th -join ',')
}
$impCode = (Get-FileCode (Join-Path $root 'tools\Import-MggDashboards.ps1')).Code
Check 'H4 the dashboard importer is the only tool that sends a token, it defaults to localhost and refuses http:// except on loopback' ($impCode -match "BaseUrl = 'http://localhost:3000'" -and $impCode -match 'IsLoopback' -and $impCode -match "Scheme -ne 'https'")

# ------------------------------------------------------------ C: no code download, no run-time install, no telemetry client
$cmdBad = foreach ($f in $allFiles) { foreach ($h in (Get-BannedHits $parsed[$f.FullName])) { "$(Rel $f) $h" } }
Check 'C1 no Invoke-Expression/iex, Install-Module, Save-Module, BITS transfer, Invoke-Command or service/task creation in src\ or collectors\' (@($cmdBad).Count -eq 0) (@($cmdBad) -join '; ')
Check 'C1 NC Invoke-Expression is caught' (@(Get-BannedHits (Get-ParsedCode 'Invoke-Expression $x')).Count -eq 1)
Check 'C1 NC the alias iex is caught' (@(Get-BannedHits (Get-ParsedCode 'iex $x')).Count -eq 1)
Check 'C1 NC Install-Module is caught' (@(Get-BannedHits (Get-ParsedCode 'Install-Module Foo -Force')).Count -eq 1)
Check 'C1 NC Save-Module is caught' (@(Get-BannedHits (Get-ParsedCode 'Save-Module Foo -Path x')).Count -eq 1)
Check 'C1 NC a name inside a string (the exo guard lists it) is not a hit' (@(Get-BannedHits (Get-ParsedCode '$bad = "Invoke-Expression"')).Count -eq 0)
$netBad = [System.Collections.Generic.List[string]]::new()
foreach ($f in $allFiles) {
    $p = $parsed[$f.FullName]; $rel = Rel $f
    $isHttp = $rel -eq 'src\lib\Mgg.Http.psm1'
    foreach ($c in (Get-CommandNames $p.Ast)) { if ($c.Name -in 'Invoke-WebRequest', 'Invoke-RestMethod', 'iwr', 'irm', 'curl', 'wget', 'Send-MailMessage', 'Test-NetConnection', 'Resolve-DnsName' -and -not $isHttp) { $netBad.Add("${rel}:$($c.Line) $($c.Name)") } }
    if ($p.Code -match '(?i)HttpClient|WebClient|Net\.WebRequest|Net\.Sockets|TcpClient|UdpClient|SmtpClient|DownloadString|DownloadFile|DownloadData' -and -not $isHttp) { $netBad.Add("$rel names a network client class") }
    if ($p.Code -match '(?i)HttpListener' -and $rel -ne 'src\Start-MggConsole.ps1') { $netBad.Add("$rel names HttpListener") }
    if ($p.Code -match '(?i)\[scriptblock\]::Create' -and $rel -ne 'src\lib\Mgg.Collector.psm1') { $netBad.Add("$rel compiles a script block from text") }
}
Check 'C2 outbound HTTP is made in Mgg.Http.psm1 only; the listener only in Start-MggConsole.ps1; script blocks are made from text only in Mgg.Collector.psm1' ($netBad.Count -eq 0) ($netBad -join '; ')
$iwr = @($parsed[(Join-Path $root 'src\lib\Mgg.Http.psm1')].Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -in 'Invoke-WebRequest', 'Invoke-RestMethod' }, $true))
Check 'C2 Mgg.Http.psm1 makes exactly two kinds of call: Invoke-RestMethod for the token (the plain and the form-type branch of the one request) and one Invoke-WebRequest for the API' (@($iwr | ForEach-Object { $_.GetCommandName() } | Sort-Object -Unique) -join ',' -eq 'Invoke-RestMethod,Invoke-WebRequest' -and @($iwr | Where-Object { $_.GetCommandName() -eq 'Invoke-WebRequest' }).Count -eq 1 -and @($iwr | Where-Object { $_.GetCommandName() -eq 'Invoke-RestMethod' -and $_.Extent.Text -match '-Uri \$tokenUri\b' }).Count -eq @($iwr | Where-Object { $_.GetCommandName() -eq 'Invoke-RestMethod' }).Count) "$($iwr.Count)"
Check 'C3 the collector files are compiled to script blocks from their own file text (document must say collector files are code)' ($parsed[(Join-Path $root 'src\lib\Mgg.Collector.psm1')].Code -match '\[scriptblock\]::Create\(\$Collector\.Code\)' -and $doc -match '(?i)collector files? (is|are) code')
$restore = (Get-FileCode (Join-Path $root 'tools\Restore-Dependencies.ps1')).Code
$pins = @([regex]::Matches($restore, "@\('([a-z0-9._]+)',\s+'(\d+\.\d+\.\d+)'") | ForEach-Object { "$($_.Groups[1].Value) $($_.Groups[2].Value)" })
Check 'C4 the restore tool pins every package to an exact version' ($pins.Count -ge 5 -and ($restore -match 'v3-flatcontainer' -and $restore -match '\$id/\$ver/'))
Check 'C4 the restore tool compares a SHA-512 with the hash file before it extracts, and fails closed' ($restore -match 'Get-FileHash' -and $restore -match 'SHA512' -and $restore -match 'dependency-hashes\.json' -and $restore -match 'does not match' -and $restore -match '-RecordHashes' -and $restore.IndexOf('does not match') -lt $restore.IndexOf('ExtractToFile') -and (Test-Path (Join-Path $root 'tools\dependency-hashes.json')))
Check 'C4 the document names every pinned package and version' (@($pins | Where-Object { $doc -notmatch [regex]::Escape($_.Split(' ')[0]) -or $doc -notmatch [regex]::Escape($_.Split(' ')[1]) }).Count -eq 0) (($pins | Where-Object { $doc -notmatch [regex]::Escape($_.Split(' ')[1]) }) -join ',')

# ------------------------------------------------------------ W: nothing in the product writes to the tenant
$writeBad = foreach ($c in $collectors) {
    $p = $parsed[$c.File.FullName]
    $hits = @(Get-CollectorWriteHits $p)
    $allowed = $ReadOnlyPostAllowList | Where-Object { $_.File -eq $c.File.Name } | Select-Object -First 1
    if ($allowed) {
        $hits = @($hits | Where-Object { $_ -notlike 'text: *' })          # command names are still checked
        $hits += @(Get-AllowedPostProblems $p.Code $allowed.Call)
    }
    foreach ($h in $hits) { "$($c.Name) $h" }
}
Check 'W1 collectors call only Get-*, *-Mgg* commands, their own functions and utilities, and use no -Method/-Body/-ReadPost and no POST/PATCH/PUT/DELETE (but the one allow-listed read-only POST)' (@($writeBad).Count -eq 0) (@($writeBad) -join '; ')
Check 'W1 NC an allow-listed file with a second POST is caught' (@(Get-AllowedPostProblems "Invoke-MggApi -Uri /users/x/calendar/getSchedule -Method POST -Body `$b -ReadPost`nInvoke-MggApi -Uri /y -Method POST -Body `$b -ReadPost" '/calendar/getSchedule').Count -ge 1)
Check 'W1 NC an allow-listed file whose POST goes to another call is caught' (@(Get-AllowedPostProblems 'Invoke-MggApi -Uri /users/x/sendMail -Method POST -Body $b -ReadPost' '/calendar/getSchedule').Count -ge 1)
Check 'W1 NC an allow-listed file with a PATCH is caught' (@(Get-AllowedPostProblems 'Invoke-MggApi -Uri /users/x/calendar/getSchedule -Method PATCH -Body $b -ReadPost' '/calendar/getSchedule').Count -ge 1)
Check 'W1 NC the allowed call passes' (@(Get-AllowedPostProblems 'Invoke-MggApi -Connector graph -Uri "/users/$v/calendar/getSchedule" -Method POST -Body $body -ReadPost' '/calendar/getSchedule').Count -eq 0)
Check 'W1 NC the scan request passes' (@(Get-AllowedPostProblems 'Invoke-MggApi -Connector powerbi -Uri "/admin/workspaces/getInfo?x=1" -Method POST -Body $body -ReadPost' '/admin/workspaces/getInfo').Count -eq 0)
Check 'W1 NC a second POST in the scan file is caught' (@(Get-AllowedPostProblems "Invoke-MggApi -Uri /admin/workspaces/getInfo -Method POST -Body $b -ReadPost`nInvoke-MggApi -Uri /admin/capacities -Method POST -Body $b -ReadPost" '/admin/workspaces/getInfo').Count -ge 1)
Check 'W1 NC a POST to another Power BI address in the scan file is caught' (@(Get-AllowedPostProblems 'Invoke-MggApi -Connector powerbi -Uri /admin/groups -Method POST -Body $b -ReadPost' '/admin/workspaces/getInfo').Count -ge 1)
Check 'W1 NC a Set- cmdlet in a collector is caught' (@(Get-CollectorWriteHits (Get-ParsedCode 'Set-Mailbox -Identity x')).Count -eq 1)
Check 'W1 NC a New- / Remove- / Add- cmdlet is caught' (@(Get-CollectorWriteHits (Get-ParsedCode "New-Thing; Remove-Thing; Add-Thing")).Count -eq 3)
Check 'W1 NC a POST through the API function is caught' (@(Get-CollectorWriteHits (Get-ParsedCode 'Invoke-MggApi -Connector graph -Uri /x -Method POST -Body $b -ReadPost')).Count -ge 3)
Check 'W1 NC a direct Invoke-RestMethod in a collector is caught' (@(Get-CollectorWriteHits (Get-ParsedCode 'Invoke-RestMethod -Uri https://x')).Count -eq 1)
Check 'W1 NC a Get- call and an own function pass' (@(Get-CollectorWriteHits (Get-ParsedCode 'function Add-Found { 1 } ; Add-Found; Get-EXOMailbox; Write-MggRow -Table T')).Count -eq 0)
$srcWrite = [System.Collections.Generic.List[string]]::new()
foreach ($f in $srcFiles) {
    $p = $parsed[$f.FullName]; $rel = Rel $f
    foreach ($c in (Get-CommandNames $p.Ast)) {
        if ($c.Name -match '^(Set|New|Remove|Add|Enable|Disable|Update|Revoke|Grant|Clear|Send|Move|Rename|Restore)-(EXO|Mg(?!g)|Mailbox|Recipient|CalendarProcessing|AzureAD|Az[A-Z]|SPO|PnP|Teams|Graph|User|Group|Application|ServicePrincipal)') { $srcWrite.Add("${rel}:$($c.Line) $($c.Name)") }
    }
    if ($rel -ne 'src\lib\Mgg.Http.psm1' -and $p.Code -match '-ReadPost\b') { $srcWrite.Add("$rel uses -ReadPost") }
    if ($rel -notin 'src\lib\Mgg.Http.psm1', 'src\lib\Mgg.Deliver.psm1' -and $p.Code -match '(?i)-Method\s+(Post|Put|Patch|Delete)\b') { $srcWrite.Add("$rel sends a non-GET method") }      # Mgg.Deliver.psm1: the one pinned send, checked by D3
}
Check 'W2 no file of src\ calls an Exchange, Graph, SharePoint or Entra write cmdlet, and none but Mgg.Http.psm1 mentions -ReadPost or a non-GET method' ($srcWrite.Count -eq 0) ($srcWrite -join '; ')
$posts = @([regex]::Matches($httpText, '(?i)-Method\s+Post\b'))
Check 'W3 the only POST in src\ is the token request to login.microsoftonline.com' ($posts.Count -ge 1 -and @([regex]::Matches($httpText, '(?i)-Method\s+Post\s+-Uri\s+\$tokenUri\b')).Count -eq $posts.Count -and $httpText -match '\$tokenUri = "https://login\.microsoftonline\.com/\$tenantId/oauth2/v2\.0/token"' -and $httpText -match 'Invoke-RestMethod -Method Post -Uri \$tokenUri')
Check 'W3 the HTTP module refuses every method but GET unless -ReadPost is given, before any token request' ($httpText -match "\`$Method -ne 'GET' -and -not \`$ReadPost" -and $httpText.IndexOf('read-only: $Method is refused') -lt $httpText.IndexOf('Get-MggToken -Connector $Connector -SiteUrl $url'))
$readPostFiles = @($allFiles | Where-Object { $_.Name -ne 'Mgg.Http.psm1' -and $parsed[$_.FullName].Code -match '-ReadPost\b' } | ForEach-Object Name | Sort-Object)
Check 'W3 the files that pass -ReadPost are exactly those on the allow-list' (($readPostFiles -join ',') -eq ((@($ReadOnlyPostAllowList | ForEach-Object { $_.File }) | Sort-Object) -join ',')) ($readPostFiles -join ',')
# the exo guard of Mgg.Exo.psm1 run over the real exo collectors
Import-Module (Join-Path $root 'src\lib\Mgg.Exo.psm1') -Force -DisableNameChecking
$exoBad = foreach ($c in ($collectors | Where-Object { $_.Header['connector'] -eq 'exo' })) {
    try { Assert-MggExoReadOnly -Collector @{ Path = $c.File.FullName; Code = $c.Text }; } catch { "$($c.Name): $($_.Exception.Message)" }
}
Check 'W4 every exo collector passes the read-only guard of Mgg.Exo.psm1 (Get-* only)' (@($exoBad).Count -eq 0) (@($exoBad) -join '; ')
Check 'W4 the exo collectors declare the view-only role in their header' (@($collectors | Where-Object { $_.Header['connector'] -eq 'exo' -and [string]$_.Header['permissions'] -notmatch 'view-only Exchange role' }).Count -eq 0)

# ------------------------------------------------------------ L: the console binds to loopback only
$consoleCode = $parsed[(Join-Path $root 'src\Start-MggConsole.ps1')].Code
$bindBad = @(Get-ConsoleBindProblems $consoleCode)
Check 'L1 the console listens only on 127.0.0.1 and localhost, and checks peer, Host header and token' ($bindBad.Count -eq 0) ($bindBad -join '; ')
Check 'L1 the console has no parameter that changes the bind address' (-not ($consoleCode -match '(?is)\bparam\s*\(.*?\$(Bind|Address|ListenAddress|HostName|Prefix|Prefixes|IP)\b.*?\)\s*Set-StrictMode') -and $consoleCode -match '\[ValidateRange\(1, 65535\)\]\[int\]\$Port = 8787')
Check 'L1 NC a wildcard prefix is caught' (@(Get-ConsoleBindProblems '$listener.Prefixes.Add("http://+:$Port/")').Count -gt 0)
Check 'L1 NC a 0.0.0.0 prefix is caught' (@(Get-ConsoleBindProblems '$listener.Prefixes.Add("http://0.0.0.0:$Port/")').Count -gt 0)
Check 'L1 NC a prefix on another address is caught' (@(Get-ConsoleBindProblems '$listener.Prefixes.Add("http://10.1.2.3:$Port/")').Count -gt 0)
Check 'L2 the document gives the default port the console really uses' ($doc -match '8787')
Check 'L2 the document says GET needs no token (the page and its token are readable by any process on the host)' ($doc -match '(?i)GET[^.]*no token' -or $doc -match '(?i)no token[^.]*GET')

# ------------------------------------------------------------ V: the store provider is code the operator chose (section 6, known limit 12)
$storeCode = $parsed[(Join-Path $root 'src\lib\Mgg.Store.psm1')].Code
Check 'V1 the store module loads a provider module from a path in one place only, with -Scope Local, and the result is used through its module object' (([regex]::Matches($storeCode, 'Import-Module\s+-Name\s+\$Path')).Count -eq 1 -and $storeCode -match 'Import-Module\s+-Name\s+\$Path[^\r\n]*-Scope\s+Local' -and $storeCode -match 'ExportedFunctions')
Check 'V1 NC a provider import without -Scope Local would not match the pattern' (-not ('Import-Module -Name $Path -PassThru -Force' -match 'Import-Module\s+-Name\s+\$Path[^\r\n]*-Scope\s+Local'))
Check 'V2 the engine''s own store module holds no statement text (the SQL is in the provider)' (($storeCode -cnotmatch '\b(SELECT|INSERT INTO|DELETE FROM|CREATE TABLE|PRAGMA)\b'))
Check 'V3 the document says a store provider module is code run with the runner''s rights, names store.providerPath and says settings are never logged' ($doc -match '(?i)store provider' -and $doc -match 'store\.providerPath' -and $doc -match '(?i)store\.settings[^|]*never logged' -and $doc -match '(?i)Collector files, publisher modules and store provider modules are code')
Check 'V3 the document names the function and the file that load the provider (function names, no line numbers)' ($doc -match 'Import-MggStoreProviderModule' -and $doc -match 'src\\lib\\Mgg\.Store\.psm1' -and $storeCode -match 'function Import-MggStoreProviderModule')
$startLine = [regex]::Match([IO.File]::ReadAllText((Join-Path $root 'src\Invoke-Mgg.ps1')), '(?s)Write-MggLog INFO start.*?pid = \$PID').Value
Check 'V4 the runner''s start line does not log the store settings (it names the provider or the database file, nothing else of the store block)' ($startLine -ne '' -and $startLine -notmatch '(?i)settings')
# ------------------------------------------------------------ M: what the console may change (it can change the engine's sign-in and store settings: docs\security-assessment.md, section 8)
$consoleAst = $parsed[(Join-Path $root 'src\Start-MggConsole.ps1')].Ast
function Get-ConsoleFunction([string]$Name) { @($consoleAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $Name }, $true))[0] }
$routeLines = @([regex]::Matches($consoleCode, '(?m)^\s*@\{ M = ''(GET|POST)'';\s+P = ''[^'']+'';\s+H = \{.*$') | ForEach-Object { $_.Value })
$changers = 'Set-ConfigValue', 'Invoke-SealFromBody', 'Set-HostFromBody', 'Start-KeptRefresh', 'Start-Runner', 'Stop-Runner', 'Test-StoreConnection', 'Set-FeedSettings', 'Set-FeedSettingsFromBody', 'Add-SetupRow', 'Set-SetupEnabled',
    'Invoke-WizardMachine', 'Start-WizardRestore', 'Set-WizardTenant', 'Set-WizardCertificate', 'Set-WizardPacks', 'Invoke-WizardSignIn', 'Set-WizardSignInSkip', 'Set-WizardStore', 'Set-WizardPace', 'Set-WizardStep', 'Reset-Wizard', 'Invoke-WizardFinish', 'Start-WizardRun'
$wrongRoute = @($changers | Where-Object { $n = $_; @($routeLines | Where-Object { $_ -match "\b$([regex]::Escape($n))\b" -and $_ -notmatch "^\s*@\{ M = 'POST'" }).Count -gt 0 -or @($routeLines | Where-Object { $_ -match "\b$([regex]::Escape($n))\b" }).Count -eq 0 })
Check 'M1 every route that changes something (the config, hosts, kept results, the runner, settings) is a POST, and the token check applies to every POST' ($wrongRoute.Count -eq 0 -and $consoleCode -match 'FixedTimeEquals' -and $consoleCode -match "(?s)HttpMethod -ceq 'POST'.{0,200}X-Mgg-Token") ($wrongRoute -join ', ')
Check 'M1 NC a changing function on a GET route would be caught' (@('@{ M = ''GET'';  P = ''^/api/config$''; H = { Set-ConfigValue (Read-Json $Body) } }' | Where-Object { $_ -match 'Set-ConfigValue' -and $_ -notmatch "^\s*@\{ M = 'POST'" }).Count -eq 1)
$fnWrite = @($consoleAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $n.Member.Value -in 'WriteAllText', 'Move', 'Copy', 'Delete' -and $n.Expression.Extent.Text -match 'IO\.File' }, $true) | ForEach-Object {
    $f = $_.Parent; while ($f -and $f -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $f = $f.Parent }; "$($f.Name):$($_.Member.Value)" })
Check 'M2 the console writes files in two functions only: Save-ConfigTree (the config: a copy for the backup, a temporary file, a rename) and Save-WizardState (the small state file of Set up next to it); nothing else of the store''s files' (@($fnWrite | Where-Object { $_ -notlike 'Save-ConfigTree:*' -and $_ -ne 'Save-WizardState:WriteAllText' }).Count -eq 0 -and $fnWrite -contains 'Save-ConfigTree:WriteAllText' -and $fnWrite -contains 'Save-ConfigTree:Move' -and $fnWrite -contains 'Save-ConfigTree:Copy') ($fnWrite -join ', ')
$saveText = (Get-ConsoleFunction 'Save-ConfigTree').Extent.Text
Check 'M2 the config is written atomically: to a temporary file next to it, then moved over it; the old one is copied first; the new text is parsed before anything is written' ($saveText -match 'ConvertFrom-Json' -and $saveText.IndexOf('ConvertFrom-Json') -lt $saveText.IndexOf('[IO.File]::Copy') -and $saveText.IndexOf('[IO.File]::Copy') -lt $saveText.IndexOf('WriteAllText') -and $saveText.IndexOf('WriteAllText') -lt $saveText.IndexOf('[IO.File]::Move') -and $saveText -match '\$tmp = "\$ConfigPath\.tmp-' -and $saveText -match 'Select-Object -Skip 10')
$editText = (Get-ConsoleFunction 'Resolve-ConfigEdit').Extent.Text
$patterns = @([regex]::Matches($editText, "(?m)^\s+'(\^[^']+)'\s+\{") | ForEach-Object { $_.Groups[1].Value })
Check 'M3 the keys the console may change are an explicit list of patterns in one function, with a default that refuses; the list names none of database, paths, tenantName, pfx, collectors, connectors.<x>.retries' ($patterns.Count -eq 12 -and $editText -match '(?m)^\s+default \{ Stop-Api 400' -and ($patterns -join ' ') -notmatch 'database|paths|tenantName|pfx|collectors|retries|publish') ("patterns=$($patterns.Count): " + ($patterns -join ' | '))
Check 'M3 sign-in and store keys need confirm, and a thumbprint is accepted only when the certificate is found with a private key on this machine' ($editText -match "\`$r\.Kind = 'sign-in'; \`$r\.Confirm = \`$true" -and $editText -match "\`$r\.Kind = 'store'; \`$r\.Confirm = \`$true" -and $editText -match 'Get-CertificateCheck' -and $editText -match 'hasPrivateKey')
Check 'M3 every error text of the edit names the key and never the value (no "$Value" inside a Stop-Api message of Resolve-ConfigEdit)' (@([regex]::Matches($editText, 'Stop-Api \d+ "[^"]*\$\(?Value')).Count -eq 0)
$sealText = (Get-ConsoleFunction 'Invoke-SealFromBody').Extent.Text
$logCalls = @([regex]::Matches($sealText, 'Write-ConsoleLog[^\r\n]*') | ForEach-Object { $_.Value })
Check 'M4 sealing a secret: the value goes into a SecureString that is disposed, is not logged (the one log call names the setting and the backup), is not in the answer' ($sealText -match '\[securestring\]::new\(\)' -and $sealText -match '\$ss\.Dispose\(\)' -and $logCalls.Count -eq 1 -and $logCalls[0] -match "key = \`$name; action = 'sealed'; backup = \`$backup" -and $logCalls[0] -notmatch '\$v\b|\$Body|sealed\b\s*\)' -and $sealText -notmatch "value = \`$v|value = \`$Body")
Check 'M4 the seal form takes only a name under connectors, store, publish, collectors or exo whose last part is a secret name' ($sealText -match "-cnotin 'connectors', 'store', 'publish', 'collectors', 'exo'" -and $sealText -match 'Test-SecretKeyName \$segs\[-1\]')
$hideText = (Get-ConsoleFunction 'Hide-Secrets').Extent.Text
Check 'M5 Hide-Secrets hides the known values, sealed text and any 40 hexadecimal characters; values the console writes later are added (Add-Secret); every JSON answer and the console log line go through it' ($hideText -match 'mggseal:v' -and $hideText -match '\{40\}' -and $consoleCode -match 'function Add-Secret' -and $consoleCode -match 'Add-Secret \(\[string\]\$edit\.Value\)' -and $consoleCode -match 'Send-Response \$Ctx \$Status ''application/json; charset=utf-8'' \(Hide-Secrets \$text\)' -and (Get-ConsoleFunction 'Write-ConsoleLog').Extent.Text -match 'Hide-Secrets')
Check 'M5 an application id or thumbprint is shown masked to its last four characters (Get-Masked), nowhere in full: the sign-in view only calls Get-Masked for them' ((Get-ConsoleFunction 'New-AuthRow').Extent.Text -match 'clientId = \(Get-Masked' -and (Get-ConsoleFunction 'New-AuthRow').Extent.Text -match 'thumbprint = \(Get-Masked' -and (Get-ConsoleFunction 'New-AuthRow').Extent.Text -match 'tenantId = \(Get-Masked' -and (Get-ConsoleFunction 'Get-Masked').Extent.Text -match 'Substring\(\$t\.Length - 4\)')
Check 'M6 the document says plainly that the console can change sign-in and store settings, how it is protected, and the risk that remains' ($doc -match '(?s)What it can do to the config' -and $doc -match 'repoint the engine' -and $doc -match 'Resolve-ConfigEdit' -and $doc -match '(?i)remaining risk' -and $doc -match '(?i)backup' -and $doc -match '(?i)atomically')
Check 'M6 the user document says the same (Configuration, "The risk that remains")' ([IO.File]::ReadAllText((Join-Path $root 'docs\console.md')) -match 'The risk that remains' -and [IO.File]::ReadAllText((Join-Path $root 'docs\console.md')) -match 'repoint the engine')

# ------------------------------------------------------------ N: Set up (the first-start pages): what it may do, and that it cannot do more
$setupCode = $parsed[(Join-Path $root 'src\lib\Mgg.Setup.psm1')].Code
$setupAst = $parsed[(Join-Path $root 'src\lib\Mgg.Setup.psm1')].Ast
$irText = (Get-ConsoleFunction 'Invoke-Request').Extent.Text; $iTok = $irText.IndexOf('X-Mgg-Token'); $iGate = $irText.IndexOf('$script:SetupMode -and $path -cnotmatch ''^/api/wizard(/|$)'''); $iMatch = $irText.IndexOf('$matched = $null')
Check 'N1 in Set up mode only /api/wizard routes answer: the gate is in Invoke-Request, after the token check and before the routes are matched, and refuses with 409' ($iTok -ge 0 -and $iGate -gt $iTok -and $iMatch -gt $iGate -and $irText -match 'SetupMode -and \$path -cnotmatch[^\r\n]*Stop-Api 409')
$wizRoutes = @($routeLines | Where-Object { $_ -match "P = '\^/api/wizard" })
Check 'N1 every /api/wizard route that changes anything is a POST (the GET ones only read)' ($wizRoutes.Count -ge 15 -and @($wizRoutes | Where-Object { $_ -match "^\s*@\{ M = 'GET'" -and $_ -match 'Set-Wizard|Start-Wizard|Invoke-Wizard|Reset-Wizard' -and $_ -notmatch 'Get-Wizard' }).Count -eq 0)
$netCalls = foreach ($f in @($allFiles)) { $p = $parsed[$f.FullName]; foreach ($c in (Get-CommandNames $p.Ast)) { if ($c.Name -in 'Invoke-MggApi', 'Get-MggToken', 'Invoke-MggSignInTest', 'Get-MggAll') { "$(Rel $f):$($c.Name)" } } }
$allowedNet = @('src\lib\Mgg.Setup.psm1:Invoke-MggApi', 'src\lib\Mgg.Setup.psm1:Get-MggToken', 'src\Start-MggConsole.ps1:Invoke-MggSignInTest', 'src\lib\Mgg.Deliver.psm1:Invoke-MggApi')      # the last one: the optional notification sender, its one pinned call (section D)
$notCollector = @($netCalls | Where-Object { $_ -notlike 'collectors\*' -and $_ -notlike 'src\lib\Mgg.Http.psm1*' -and $_ -notlike 'src\lib\Mgg.Collector.psm1*' -and $_ -notlike 'src\Invoke-Mgg.ps1*' -and $_ -notlike 'src\lib\Mgg.Materialize*' } | Select-Object -Unique)
Check 'N2 the only calls to the tenant that Set up makes are in Invoke-MggSignInTest (Mgg.Setup.psm1), started from Invoke-WizardSignIn and from nothing else of the console' (@($notCollector | Where-Object { $_ -notin $allowedNet }).Count -eq 0 -and ([regex]::Matches($consoleCode, 'Invoke-MggSignInTest')).Count -eq 1 -and (Get-ConsoleFunction 'Invoke-WizardSignIn').Extent.Text -match 'Invoke-MggSignInTest' -and @($allowedNet | Where-Object { $_ -notin $netCalls }).Count -eq 0) ($notCollector -join ', ')
$signAst = @($setupAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-MggSignInTest' }, $true))[0]
Check 'N2 the sign-in test sends only GET: no -Method, -Body or -ReadPost in Mgg.Setup.psm1, and it goes through the engine''s HTTP module (Invoke-MggApi), never Invoke-WebRequest or Invoke-RestMethod' ($signAst -and $setupCode -notmatch '-Method\b|-ReadPost\b|-Body\b' -and @(Get-CommandNames $setupAst | Where-Object { $_.Name -in 'Invoke-WebRequest', 'Invoke-RestMethod', 'iwr', 'irm', 'curl' }).Count -eq 0 -and $signAst.Extent.Text -match 'Invoke-MggApi')
Check 'N3 a private key is never exported: no Export-PfxCertificate, ExportParameters, Export(, ExportPkcs12 in Set up; the certificate is made not exportable; the file is exported with -Type CERT and checked to hold no private key' ($setupCode -notmatch 'Export-PfxCertificate|ExportParameters|\.Export\(|ExportPkcs12|ExportEncryptedPkcs8|ExportPkcs8|-Type\s+(Pfx|SST)' -and $consoleCode -notmatch 'Export-PfxCertificate|ExportParameters|\.Export\(|ExportPkcs12|-Type\s+(Pfx|SST)' -and $setupCode -match '-KeyExportPolicy NonExportable' -and ([regex]::Matches($setupCode + $consoleCode, 'Export-Certificate[^\r\n]*-Type CERT')).Count -eq 2 -and ([regex]::Matches($setupCode + $consoleCode, 'HasPrivateKey')).Count -ge 4)
Check 'N3 the key is RSA 2048 or better, for signing, valid two years; a new certificate goes to CurrentUser\My unless the console runs elevated' ($setupCode -match '-KeyAlgorithm RSA -KeyLength 3072' -and $setupCode -match '-KeyUsage DigitalSignature' -and $setupCode -match 'AddYears\(2\)' -and $setupCode -match "Cert:\\LocalMachine\\My' \} else \{ 'Cert:\\CurrentUser\\My'" -and $consoleCode -match '\$lm = \[bool\]\(Test-MggElevated\)')
$thumbsOut = [regex]::Matches((Get-ConsoleFunction 'Get-WizardView').Extent.Text + (Get-ConsoleFunction 'Get-WizardCertificateList').Extent.Text, '(?i)thumbprint\s*=\s*([^;}\r\n]+)') | ForEach-Object { $_.Groups[1].Value.Trim() }
Check 'N4 the Set up answers show the tenant id, the application id and every thumbprint through Get-Masked only' (@($thumbsOut | Where-Object { $_ -notmatch '^\(Get-Masked' -and $_ -notmatch "^'" }).Count -eq 0 -and (Get-ConsoleFunction 'Get-WizardView').Extent.Text -match 'tenantId = \(Get-Masked \$w\.tenantId\); clientId = \(Get-Masked \$w\.clientId\)') ($thumbsOut -join ' | ')
Check 'N4 what Set up is given is added to the hidden values at once (Add-Secret of the tenant id, application id and thumbprint) and no Write-ConsoleLog line of Set up names them unmasked' ((Get-ConsoleFunction 'Add-WizardSecrets').Extent.Text -match 'Add-Secret' -and @([regex]::Matches((($consoleAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -match 'Wizard' }, $true) | ForEach-Object { $_.Extent.Text }) -join "`n"), "Write-ConsoleLog 'setup'[^\r\n]*") | Where-Object { $_.Value -match '\$w\.(tenantId|clientId|thumbprint)\b|\$hit\.Thumbprint\b|\$new\.Thumbprint\b' -and $_.Value -notmatch 'Get-Masked' }).Count -eq 0)
Check 'N5 the state file of Set up is written in Save-WizardState only, holds names, ids and choices (no password, secret, token, sealed text, pfx), and is read back with every value checked again' ((Get-ConsoleFunction 'Save-WizardState').Extent.Text -match 'WriteAllText' -and (Get-ConsoleFunction 'New-WizardState').Extent.Text -notmatch '(?i)password|secret|token|mggseal|pfx|PRIVATE' -and (Get-ConsoleFunction 'Initialize-Wizard').Extent.Text -match 'Test-MggTenantIdentifier' -and (Get-ConsoleFunction 'Initialize-Wizard').Extent.Text -match 'Test-MggGuid')
$finText = (Get-ConsoleFunction 'Invoke-WizardFinish').Extent.Text
Check 'N5 writing the config goes through Save-ConfigTree (backup, atomic rename) after the engine''s own checks; a config that exists needs a confirmation; tenantName, store and numbers are set only when absent' ($finText -match 'Initialize-MggHttp' -and $finText -match 'Resolve-MggStoreConfig' -and $finText.IndexOf('Initialize-MggHttp') -lt $finText.IndexOf('Save-ConfigTree') -and $finText -match "SetupMode -and \`$Body\['confirm'\] -ne \`$true" -and $finText -match "\`$absent @\('tenantName'\)" -and $finText -match "\`$absent @\('database'\)")
$docC = [IO.File]::ReadAllText((Join-Path $root 'docs\console.md'))
Check 'N6 the security document says what Set up can do (certificate, config, one sign-in test, the restore script, the state file) and what it cannot do; the console document has a Set up part' ($doc -match '(?s)Set up' -and $doc -match '(?i)self-signed certificate' -and $doc -match '(?i)one sign-in test' -and $doc -match '(?i)private key' -and $doc -match '(?i)What Set up cannot do' -and $docC -match '(?m)^## Set up' -and $docC -match 'temp_store\(2\)')
# ------------------------------------------------------------ S: secrets and logs, ignore rules
$gi = [IO.File]::ReadAllText((Join-Path $root '.gitignore'))
Check 'S1 .gitignore keeps the deployment config, the database, its lock and WAL files, the logs, the exports and the driver out of git' ($gi -match '(?m)^/config/\*\.json\r?$' -and $gi -match '(?m)^!/config/mgg\.example\.json\r?$' -and $gi -match '(?m)^/store/\r?$' -and $gi -match '(?m)^/logs/\r?$' -and $gi -match '(?m)^\*\.db\r?$' -and $gi -match '(?m)^\*\.lock\r?$' -and $gi -match '(?m)^/lib/\r?$' -and $gi -match '(?m)^config/exports/\r?$')

foreach ($pat in '*.pfx', '*.p12', '*.pem', '*.key', '*.cer') { Check "S1 .gitignore ignores $pat anywhere in the tree" ($gi -match ('(?m)^' + [regex]::Escape($pat) + '\r?$')) }
$gitCmd = Get-Command git -ErrorAction SilentlyContinue
if ($gitCmd -and (Test-Path -LiteralPath (Join-Path $root '.git'))) {      # a zip has no .git: the pattern checks above are what is left
    $ign = @('x.pfx', 'sub\y.p12', 'z.pem', 'k.key', 'c.cer') | Where-Object { $o = & git -C $root check-ignore -q -- $_ 2>$null; $LASTEXITCODE -eq 0 }
    Check 'S1 git agrees: certificate and key file names are ignored' (@($ign).Count -eq 5) (@($ign) -join ',')
}
$pfxIgnored = $gi -match '(?mi)^\*?\.?\*?pfx|^\*\.pfx'
Check 'S1 the document says whether certificate files (*.pfx) are git-ignored, matching .gitignore' (($pfxIgnored -and $doc -match '(?i)\*\.pfx[^.]*(is|are) git-ignored') -or (-not $pfxIgnored -and $doc -match '(?i)\*\.pfx[^.]*(is|are) not git-ignored'))
$httpLog = $parsed[(Join-Path $root 'src\lib\Mgg.Http.psm1')].Code
$runnerCode = $parsed[(Join-Path $root 'src\Invoke-Mgg.ps1')].Code
Check 'S2 the HTTP module writes nothing to disk or console (no Write-Host/Out-File/Add-Content/Set-Content/AppendAllText)' (@(Get-CommandNames $parsed[(Join-Path $root 'src\lib\Mgg.Http.psm1')].Ast | Where-Object { $_.Name -in 'Write-Host', 'Write-Output', 'Out-File', 'Add-Content', 'Set-Content', 'Write-Warning', 'Write-Verbose', 'Write-Information' }).Count -eq 0 -and $httpLog -notmatch 'AppendAllText|WriteAllText')
Check 'S2 the Authorization header is built in one place and dropped from the call hashtable afterwards' (@([regex]::Matches($httpLog, "\['Authorization'\]\s*=")).Count -eq 1 -and $httpLog -match '\$tok = \$null; \$h = \$null; \$call = \$null')
Check 'S2 a caller-supplied Authorization header is ignored' ($httpLog -match '"\$k" -ine ''Authorization''')
Check 'S2 the error text of an HTTP failure holds method, the URL without its query string and at most 200 characters of the answer: the document must say so' ($httpLog -match 'Substring\(0, 200\)' -and $httpLog -match '\$\(\$ex\.Method\)\s+\$\(Remove-MggUrlQuery \$ex\.Url\)' -and $doc -match '(?i)query string' -and $doc -match '(?i)200 characters')
Check 'S2 the runner writes one log line per event, values cut at 600 characters, to logs\mgg-<yyyymmdd>.log' ($runnerCode -match 'Substring\(0, 600\)' -and $runnerCode -match "'mgg-' \+ \[datetime\]::UtcNow\.ToString\('yyyyMMdd'")
Check 'S2 the console hides every value of the auth block from its answers' ($consoleCode -match 'function Hide-Secrets' -and $consoleCode -match 'Send-Response \$Ctx \$Status ''application/json; charset=utf-8'' \(Hide-Secrets \$text\)')
Check 'S3 the certificate password is read from an environment variable named in the config, never from the config itself' ($httpLog -match 'pfxPasswordEnv' -and $httpLog -match 'GetEnvironmentVariable\(\$envName\)' -and $httpLog -notmatch "pfxPassword['""]?\s*[:=]")
Check 'S3 the PFX key is loaded ephemerally (no key file left on the host) on Windows and Linux' ($httpLog -match 'EphemeralKeySet')

# ------------------------------------------------------------ Z: sealed secrets
# A value under a key named like secret/password in a tracked example config must be empty, a boolean, or sealed text (mggseal:...).
# Keys that end in "Env" name an environment variable and hold no secret.
function Get-PlainSecretKeys($Node, [string]$Path = '') {
    if ($Node -is [System.Collections.IDictionary]) {
        foreach ($k in @($Node.Keys)) {
            $v = $Node[$k]; $p = if ($Path) { "$Path.$k" } else { [string]$k }
            if ($v -is [string] -and "$k" -match '(?i)secret|passw|pwd' -and "$k" -notmatch '(?i)env$' -and $v.Trim() -ne '' -and -not $v.StartsWith('mggseal:')) { $p }
            else { Get-PlainSecretKeys $v $p }
        }
    } elseif ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) { $n = 0; foreach ($x in $Node) { Get-PlainSecretKeys $x "$Path[$n]"; $n++ } }
}
$plainSecretHits = [System.Collections.Generic.List[string]]::new()
foreach ($ex in @(Get-ChildItem -LiteralPath (Join-Path $root 'config') -Filter *.example.json -File)) {
    $j = [IO.File]::ReadAllText($ex.FullName) | ConvertFrom-Json -AsHashtable -Depth 50
    foreach ($h in @(Get-PlainSecretKeys $j)) { $plainSecretHits.Add("$($ex.Name): $h") }
}
Check 'Z1 no tracked example config holds a plain value under a key named like secret/password' ($plainSecretHits.Count -eq 0) ($plainSecretHits -join '; ')
$badSample = '{"connectors":{"x":{"auth":{"clientSecret":"abc123","password":"mggseal:v1:AA","pfxPasswordEnv":"PFXPASS"}}}}' | ConvertFrom-Json -AsHashtable
Check 'Z1 NC a plain secret in a sample config is caught, a sealed one and an Env name are not' ((@(Get-PlainSecretKeys $badSample) -join ',') -eq 'connectors.x.auth.clientSecret')
Check 'Z2 the sealing module signs with the certificate (no encryption to it), checks determinism, and the document describes it' ((Get-Content -Raw (Join-Path $root 'src\lib\Mgg.Seal.psm1')) -match 'FixedTimeEquals' -and $doc -match '(?m)^#+ .*Sealed secrets' -and $doc -match '(?i)deterministic')
$exampleText = [IO.File]::ReadAllText((Join-Path $root 'config\mgg.example.json'))
Check 'Z3 no tracked example config holds a plain client secret: every clientSecret in an example is sealed text, and the example says it must be sealed' (@(Get-ChildItem -LiteralPath (Join-Path $root 'config') -Filter *.example.json -File | ForEach-Object { [IO.File]::ReadAllText($_.FullName) } | ForEach-Object { [regex]::Matches($_, '"clientSecret"\s*:\s*"([^"]*)"') } | Where-Object { $_.Groups[1].Value -and -not $_.Groups[1].Value.StartsWith('mggseal:') }).Count -eq 0 -and $exampleText -match '(?i)SEALED' -and $doc -match '(?i)client secret' -and $doc -match '(?i)certificate is still preferred')
Import-Module (Join-Path $root 'src\lib\Mgg.Http.psm1') -Force -DisableNameChecking
$badTxt = 'token failed: client_secret=Plain-Value-123&grant_type=client_credentials and {"client_secret":"Plain-Value-123"} mggseal:v1:AA:BB:CC:DD:EE'
$maskedTxt = Hide-MggSecretText $badTxt @('Plain-Value-123')
Check 'Z4 the token body is masked in logs: the HTTP module hides client_secret values and sealed text, the console log mask does too, the module never writes the body anywhere, and a client secret value is dropped after the request' ($maskedTxt -notmatch 'Plain-Value-123' -and $maskedTxt -notmatch 'mggseal' -and $httpLog -match '\$msg = Hide-MggSecretText "token request' -and $httpLog -match 'throw \$msg' -and $consoleCode -match "client_secret" -and $httpLog -match '\[Array\]::Clear\(\$body[^\r\n]*\r?\n\s*\$body = \$null')
# ------------------------------------------------------------ D: the document is in step with the headers
$begin = '<!-- permissions-table:begin -->'; $end = '<!-- permissions-table:end -->'
$bi = $doc.IndexOf($begin); $ei = $doc.IndexOf($end)
Check 'D0 the document exists and has the permissions table region' ((Test-Path -LiteralPath $docPath) -and $bi -ge 0 -and $ei -gt $bi)
if ($bi -ge 0 -and $ei -gt $bi) {
    $region = $doc.Substring($bi + $begin.Length, $ei - $bi - $begin.Length)
    $rows = @($region -split '\r?\n' | Where-Object { $_.StartsWith('|') } | Select-Object -Skip 2 | ForEach-Object { $_.TrimEnd() })
    $expected = @(Get-ExpectedTableRows)
    Check 'D1 the permissions table has one row per collector file' ($rows.Count -eq $expected.Count) "document $($rows.Count), collectors $($expected.Count)"
    $diff = @(Compare-Object $expected $rows)
    Check 'D1 every row of the permissions table equals the row generated from the collector header' ($diff.Count -eq 0) (($diff | Select-Object -First 3 | ForEach-Object { "$($_.SideIndicator) $($_.InputObject)" }) -join ' // ')
    Check 'D1 the rows are in collector file order' (($rows -join "`n") -eq ($expected -join "`n"))
    Check 'D1 NC a changed permission would be caught' (@(Compare-Object $expected @($rows | ForEach-Object { $_ -replace 'User\.Read\.All', 'User.ReadWrite.All' })).Count -gt 0 -or -not ($rows -join '' -match 'User\.Read\.All'))
}
# ------------------------------------------------------------ T: the test-only parameters of the console (section 8): refused unless a test switch or variable is set; no request can set them
$guard = [regex]::Match($consoleCode, '(?m)^if \(\(\$RunnerScript -or \$RestoreScript -or \$HttpFake\) -and -not \(\$TestHooks -or \$env:MGG_CONSOLE_TEST_HOOKS -eq ''1''\)\) \{ Stop-Console 2 ')
$firstUse = [regex]::Match($consoleCode, '(?m)^\s*(if \(\$HttpFake\)|\. \$HttpFake|if \(-not \$RunnerScript\))')
Check 'T1 the console refuses -RunnerScript, -RestoreScript and -HttpFake (exit 2) unless -TestHooks or MGG_CONSOLE_TEST_HOOKS=1, in a check that comes before the first use of any of them' ($guard.Success -and $firstUse.Success -and $guard.Index -lt $firstUse.Index)
$ctl = @('TestHooks', 'RunnerScript', 'RestoreScript', 'HttpFake')
$assigned = @($consoleAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.Left.VariablePath.UserPath -in $ctl }, $true) | ForEach-Object { $_.Extent.Text })
Check 'T2 nothing assigns them but one default of $RunnerScript when none was given' ($assigned.Count -eq 1 -and $assigned[0] -match '^\$RunnerScript = Join-Path \$PSScriptRoot ''Invoke-Mgg\.ps1''$') ($assigned -join ' | ')
$users = @($consoleAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.VariablePath.UserPath -in $ctl }, $true) | ForEach-Object {
    $f = $_.Parent; while ($f -and $f -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $f = $f.Parent }; if ($f) { "$($f.Name):$($_.VariablePath.UserPath)" } } | Sort-Object -Unique)
Check 'T2 inside functions (the code a request reaches) only Start-Runner reads $RunnerScript and only Start-WizardRestore reads $RestoreScript; $HttpFake and $TestHooks are read in none' (($users -join ',') -eq 'Start-Runner:RunnerScript,Start-WizardRestore:RestoreScript') ($users -join ',')
$gt = $env:MGG_CONSOLE_TEST_HOOKS; $env:MGG_CONSOLE_TEST_HOOKS = $null
$marker = Join-Path ([IO.Path]::GetTempPath()) ("mgg-hook-" + [guid]::NewGuid().ToString('N') + '.txt'); $hook = $marker + '.ps1'
try {
    [IO.File]::WriteAllText($hook, "Set-Content -LiteralPath '$marker' -Value ran`n")
    $out = & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $root 'src\Start-MggConsole.ps1') -ConfigPath (Join-Path ([IO.Path]::GetTempPath()) 'no-such-mgg.json') -Port 1 -NoBrowser -HttpFake $hook 2>&1 | Out-String
    $code = $LASTEXITCODE
    Check 'T3 started with -HttpFake and no test switch the console exits with 2, says why, and does not run the script' ($code -eq 2 -and $out -match 'for tests only' -and -not (Test-Path -LiteralPath $marker)) "exit=$code $out"
    foreach ($pn in '-RunnerScript', '-RestoreScript') {
        $out = & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $root 'src\Start-MggConsole.ps1') -ConfigPath (Join-Path ([IO.Path]::GetTempPath()) 'no-such-mgg.json') -Port 1 -NoBrowser $pn $hook 2>&1 | Out-String
        Check "T3 started with $pn and no test switch the console exits with 2" ($LASTEXITCODE -eq 2 -and $out -match 'for tests only') "exit=$LASTEXITCODE $out"
    }
} finally { $env:MGG_CONSOLE_TEST_HOOKS = $gt; Remove-Item -LiteralPath $hook, $marker -Force -ErrorAction SilentlyContinue }
Check 'T4 the document names the three parameters and the switch and the variable in section 8' ($doc -match '(?s)## 8\. The local console.*-RunnerScript.*-RestoreScript.*-HttpFake.*-TestHooks.*MGG_CONSOLE_TEST_HOOKS.*## 9\.')
Check 'D2 the document names the test suite and the repository folders it covers' ($doc -match 'Test-SecurityClaims\.ps1')
Check 'D2 the document lists no host path, customer name or GUID' ($doc -notmatch '(?i)[A-Z]:\\(Users|st)\\' -and $doc -notmatch '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}')
Check 'D3 docs\README.md and README.md link the document' ((Get-Content -Raw -LiteralPath (Join-Path $root 'docs\README.md')) -match 'security-assessment\.md' -and (Get-Content -Raw -LiteralPath (Join-Path $root 'README.md')) -match 'security-assessment\.md')
$readmeText = Get-Content -Raw -LiteralPath (Join-Path $root 'README.md')
$firstPwsh = [regex]::Match($readmeText, '(?m)^pwsh\s'); $unblockAt = $readmeText.IndexOf('Get-ChildItem -Recurse -File | Unblock-File')
Check 'D3 README: the Unblock-File line (run inside the folder, no placeholder) comes before the first pwsh command' ($unblockAt -ge 0 -and $firstPwsh.Success -and $unblockAt -lt $firstPwsh.Index -and $readmeText -notmatch '<the unpacked folder>')

# ------------------------------------------------------------------------------------------------ H: hygiene of the tracked files
# No tracked file may carry the names of one deployment, an old prefix, a real host pattern or a drive path of a build machine. The patterns are
# built from pieces so that this file does not contain them itself (and it is excluded as well).
$hyg = [ordered]@{
    'the old prefix (command)'  = ('cz' + 'cmd')
    'the old prefix (grid)'     = ('Cz' + 'Grid')
    'a numbered APP host name'       = ('APP' + '-0')
    'an older-system remark'= ('older' + ' system')
    'the misspelt product name' = ('\bMo' + 'ses\b')
    'a path on drive E'         = ('(?<![A-Za-z0-9])[Ee]:' + '\\')
    'an organisation domain'    = ('\bun' + '\.org\b')
    'an organisation name'      = ('united' + 'nations')
}
$hygOpts = [Text.RegularExpressions.RegexOptions]::IgnoreCase
# The list of files the hygiene checks read. In a git checkout: the tracked files. In a folder that is not one (an unpacked zip, which README quick start then fills with
# the user's own config\mgg.demo.json, a demo\ store, logs): every file that the shipped .gitignore does not exclude. The subset of the .gitignore syntax that
# file uses is implemented below, and Y4 fails when a line of it is not understood, so a new pattern cannot be silently ignored.
function ConvertTo-IgnoreRule([string]$Line) {
    # -> @{ Negate; DirOnly; Anchored; Regex } or $null for a blank or comment line; throws for a form that is not implemented
    $l = $Line.TrimEnd("`
")
    if ($l.Trim() -eq '' -or $l.StartsWith('#')) { return $null }
    $neg = $l.StartsWith('!'); if ($neg) { $l = $l.Substring(1) }
    if ($l -match '[\\\[\]]|\*\*|\s$|^\s') { throw "not implemented: $Line" }
    $dirOnly = $l.EndsWith('/'); if ($dirOnly) { $l = $l.TrimEnd('/') }
    $anchored = $l.Contains('/'); $l = $l.TrimStart('/')
    if ($l -eq '') { throw "not implemented: $Line" }
    $re = ([regex]::Escape($l) -replace '\\\*', '[^/]*' -replace '\\\?', '[^/]')
    @{ Negate = $neg; DirOnly = $dirOnly; Anchored = $anchored; Regex = [regex]::new('^' + $re + '$') }
}
function Test-IgnoredPath([string]$Rel, $Rules) {
    # $Rel with '/' separators. A path is ignored when it, or a directory above it, is (git cannot re-include inside an ignored directory).
    $parts = $Rel.Split('/')
    for ($i = 1; $i -le $parts.Count; $i++) {
        $isDir = $i -lt $parts.Count; $sub = ($parts[0..($i - 1)] -join '/'); $name = $parts[$i - 1]; $ign = $false
        foreach ($r in $Rules) {
            if ($r.DirOnly -and -not $isDir) { continue }
            $hit = if ($r.Anchored) { $r.Regex.IsMatch($sub) } else { $r.Regex.IsMatch($name) }
            if ($hit) { $ign = -not $r.Negate }
        }
        if ($ign) { return $true }
    }
    $false
}
function Get-NotIgnoredFile([string]$Root, $Rules) {
    $stack = [System.Collections.Generic.Stack[string]]::new(); $stack.Push('')
    while ($stack.Count) {
        $rel = $stack.Pop(); $dir = if ($rel) { Join-Path $Root $rel } else { $Root }
        foreach ($e in Get-ChildItem -LiteralPath $dir -Force) {
            $r = if ($rel) { "$rel/$($e.Name)" } else { $e.Name }
            if ($r -eq '.git') { continue }
            if ($e.PSIsContainer) { if (-not (Test-IgnoredPath ($r + '/x') $Rules)) { $stack.Push($r) } }
            elseif (-not (Test-IgnoredPath $r $Rules)) { $r }
        }
    }
}
$ignoreRules = [System.Collections.Generic.List[object]]::new(); $ignoreBad = @()
foreach ($line in ($gi -split "\n")) { try { $r = ConvertTo-IgnoreRule $line; if ($r) { $ignoreRules.Add($r) } } catch { $ignoreBad += $line.Trim() } }
$tracked = @(); $hygMode = ''
if (Test-Path -LiteralPath (Join-Path $root '.git')) { try { $tracked = @(& git -C $root ls-files 2>$null) } catch { } }
if ($tracked.Count -gt 0) { $hygMode = 'tracked files via git' }
else { $hygMode = 'files not ignored, no git checkout'; $tracked = @(Get-NotIgnoredFile $root $ignoreRules) }
Write-Host "MODE  hygiene file list: $hygMode ($($tracked.Count) files)"
$hygHits = [System.Collections.Generic.List[string]]::new(); $hygRead = 0
foreach ($rel in $tracked) {
    if ($rel -ieq 'tests/Test-SecurityClaims.ps1' -or $rel -ieq 'tests\Test-SecurityClaims.ps1') { continue }
    $fp = Join-Path $root $rel
    if (-not (Test-Path -LiteralPath $fp -PathType Leaf)) { continue }
    $fi = Get-Item -LiteralPath $fp
    if ($fi.Length -gt 20MB -or $fi.Extension -in '.db', '.dll', '.png', '.ico', '.zip', '.nupkg') { continue }
    $bytes = [IO.File]::ReadAllBytes($fp)
    if ([Array]::IndexOf($bytes, [byte]0) -ge 0) { continue }
    $hygRead++
    $text = [Text.Encoding]::UTF8.GetString($bytes)
    foreach ($k in $hyg.Keys) {
        $pat = if ($k -in 'a path on drive E', 'the misspelt product name') { $hyg[$k] } else { [regex]::Escape($hyg[$k]) }
        $opt = if ($k -in 'a path on drive E', 'the misspelt product name') { [Text.RegularExpressions.RegexOptions]::None } else { $hygOpts }
        if ($k -eq 'an organisation domain') { $pat = $hyg[$k] }
        if ([regex]::IsMatch($text, $pat, $opt)) { $hygHits.Add("${rel}: $k") }
    }
}
Check "Y1 no tracked file contains an old prefix, a real-looking host name, an older-system remark, the misspelt product name, a drive-E path or an organisation domain or name ($hygRead files read)" ($hygHits.Count -eq 0) (($hygHits | Select-Object -First 8) -join '; ')
Check 'Y2 the hygiene scan can see: planted words are found (negative control)' (
    [regex]::IsMatch('x ' + ('cz' + 'cmd') + ' y', [regex]::Escape($hyg['the old prefix (command)']), $hygOpts) -and
    [regex]::IsMatch('copy to ' + ('E' + ':\') + 'mgg', $hyg['a path on drive E']) -and
    [regex]::IsMatch('mail a@' + ('un' + '.org'), $hyg['an organisation domain'], $hygOpts) -and
    -not [regex]::IsMatch('C:\mgg', $hyg['a path on drive E']) -and
    -not [regex]::IsMatch('Moises', $hyg['the misspelt product name']))
Check 'Y3 the licence and release files exist: LICENSE (Apache 2.0), NOTICE (names the holder), CHANGELOG.md, SECURITY.md, CONTRIBUTING.md, and one product version' (
    (Test-Path -LiteralPath (Join-Path $root 'LICENSE')) -and ((Get-Content -Raw -LiteralPath (Join-Path $root 'LICENSE')) -match '\A\s*Apache License\s*\r?\n\s*Version 2\.0, January 2004') -and
    (Test-Path -LiteralPath (Join-Path $root 'NOTICE')) -and ((Get-Content -Raw -LiteralPath (Join-Path $root 'NOTICE')) -match '(?m)^Copyright 2026 X Domino Consulting\s*$') -and ((Get-Content -Raw -LiteralPath (Join-Path $root 'NOTICE')) -match '^Moises Governance Grid') -and
    (Test-Path -LiteralPath (Join-Path $root 'CHANGELOG.md')) -and (Test-Path -LiteralPath (Join-Path $root 'SECURITY.md')) -and (Test-Path -LiteralPath (Join-Path $root 'CONTRIBUTING.md')) -and
    ((Import-PowerShellDataFile -LiteralPath (Join-Path $root 'src\lib\Mgg.Version.psd1')).Version -match '^\d+\.\d+\.\d+$') -and
    ((Get-Content -Raw -LiteralPath (Join-Path $root 'CHANGELOG.md')) -match ('## ' + [regex]::Escape((Import-PowerShellDataFile -LiteralPath (Join-Path $root 'src\lib\Mgg.Version.psd1')).Version))))

Check 'Y4 every pattern line of .gitignore is understood by the matcher used when there is no git checkout' ($ignoreBad.Count -eq 0 -and $ignoreRules.Count -ge 20) ($ignoreBad -join ' | ')
# R5 every line the console writes to its own stderr passes through Hide-Secrets (a message from an exception can carry a value the operator typed)
$consoleAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'src\Start-MggConsole.ps1'), [ref]$null, [ref]$null)
$errCalls = @($consoleAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $n.Expression.Extent.Text -match '^\[Console\]::Error$' -and $n.Member.Value -match '^Write' -and $n.Extent.Text -notmatch "^\[Console\]::Error\.WriteLine\('MGG needs PowerShell " }, $true))      # the shared start-up version check (a fixed text, no value in it) is the one other stderr write
Check "R5 the console has stderr writes ($($errCalls.Count)) and each one is wrapped in Hide-Secrets" ($errCalls.Count -ge 1 -and @($errCalls | Where-Object { $_.Extent.Text -notmatch 'Hide-Secrets' }).Count -eq 0) (($errCalls | Where-Object { $_.Extent.Text -notmatch 'Hide-Secrets' } | ForEach-Object { $_.Extent.Text }) -join ' | ')
$planted = [System.Management.Automation.Language.Parser]::ParseInput('[Console]::Error.WriteLine("error: $path $($ex.Message)")', [ref]$null, [ref]$null)
$pc = @($planted.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $n.Expression.Extent.Text -match '^\[Console\]::Error$' }, $true))
Check 'R5 NC the check catches the old line (stderr write without Hide-Secrets)' ($pc.Count -eq 1 -and $pc[0].Extent.Text -notmatch 'Hide-Secrets')
$tr = @{}; foreach ($r in 'lib/sqlite/x.dll', 'store/a.db', 'logs/a.log', 'demo/mgg-demo.db', 'demo/notes.txt', 'config/mgg.demo.json', 'config/setups/a.csv', 'a/b.db', 'exports/x.csv', 'config/exports/x.csv', 'cert/k.pfx', 'x/y.key', 'grafana/provisioning/dashboards/files/a.json', 'config/setup-tables/a.csv', 'a/b.lock', 'a/b.db-wal', 'a/b.bak') { $tr[$r] = (Test-IgnoredPath $r $ignoreRules) }
$tk = @{}; foreach ($r in 'config/mgg.example.json', 'config/dimension-rules.example.json', 'src/lib/Mgg.Store.psm1', 'tests/Test-Store.ps1', 'grafana/provisioning/dashboards/files/.gitkeep', '.gitignore', 'LICENSE', 'docs/demo-store.md', 'tools/lib/DemoCore.ps1', 'collectors/a.ps1') { $tk[$r] = (Test-IgnoredPath $r $ignoreRules) }
Check 'Y4 the matcher ignores what .gitignore ignores (driver, store, logs, demo, deployment config, databases, exports, keys) ...' (@($tr.Keys | Where-Object { -not $tr[$_] }).Count -eq 0) (($tr.Keys | Where-Object { -not $tr[$_] }) -join ', ')
Check 'Y4 ... and keeps what it must read (the example configs, src\lib, tests, docs, the .gitkeep, .gitignore itself)' (@($tk.Keys | Where-Object { $tk[$_] }).Count -eq 0) (($tk.Keys | Where-Object { $tk[$_] }) -join ', ')

# ------------------------------------------------------------ D: the optional notification sender. Collectors only read; by default nothing is sent; the one send path is pinned.
$delText = $parsed[(Join-Path $root 'src\lib\Mgg.Deliver.psm1')].Code
$mailLines = @($srcFiles | ForEach-Object { $c = $parsed[$_.FullName].Code; if ($_.Name -notin 'Mgg.Http.psm1', 'Mgg.Deliver.psm1' -and $c -match '(?i)sendMail|-SendMail\b') { Rel $_ } })
Check 'D1 only the sender module (Mgg.Deliver.psm1) and the HTTP module name sendMail or -SendMail in src\' ($mailLines.Count -eq 0) ($mailLines -join ', ')
$toolsFiles = @(Get-ChildItem -LiteralPath (Join-Path $root 'tools'), (Join-Path $root 'notify'), (Join-Path $root 'collectors') -Recurse -File -Include *.ps1, *.psm1, *.json, *.sql, *.html -ErrorAction SilentlyContinue | Where-Object { $t = [IO.File]::ReadAllText($_.FullName); $t -match '(?i)sendMail' -or ($_.FullName -notmatch '[\\/]tools[\\/]' -and $t -match 'Mail\.Send\b') })      # tools\ may name Mail.Send as invented demo data (an app's permission), never sendMail
Check 'D1 no file of tools\, notify\ or collectors\ names sendMail or Mail.Send (a collector header never gains a send permission)' ($toolsFiles.Count -eq 0) (($toolsFiles | ForEach-Object Name) -join ', ')
$srcSend = @($srcFiles | Where-Object { $_.Name -notin 'Mgg.Deliver.psm1', 'Mgg.Http.psm1' -and $parsed[$_.FullName].Code -match 'Mail\.Send\b' } | ForEach-Object { Rel $_ })
Check 'D2 Mail.Send appears in src\ only in the sender module (its reminder) and the HTTP module (the refusal text of the mail connector); in documents it is the setup guide and the claims' ($srcSend.Count -eq 0 -and $delText -match 'Mail\.Send') ($srcSend -join ', ')
$postsHttp = @([regex]::Matches($httpText, '(?i)-Method\s+Post\b')).Count
Check 'D3 non-GET methods in the HTTP module: the token POST and the two pins (-ReadPost, -SendMail) and nothing else' ($postsHttp -ge 1 -and $httpText -match '\$Method -ne ''GET'' -and -not \$ReadPost -and -not \$SendMail' -and @([regex]::Matches($httpText, '-ReadPost\b|-SendMail\b')).Count -ge 2 -and $httpText -notmatch '(?i)-Method\s+(Put|Patch|Delete)\b')
$delPosts = @($delText -split "`n" | Where-Object { $_ -match '(?i)-Method\s+POST\b' })
Check 'D3 the sender module has exactly one POST, on one line with -SendMail, to /users/$from/sendMail on the mail connector' ($delPosts.Count -eq 1 -and $delPosts[0] -match '-SendMail' -and $delPosts[0] -match '-Connector mail' -and $delPosts[0] -match '/users/\$from/sendMail')
Import-Module (Join-Path $root 'src\lib\Mgg.Http.psm1') -Force -DisableNameChecking
$okUrl = 'https://graph.microsoft.com/v1.0/users/shared@contoso.com/sendMail'
Check 'D4 the pin accepts exactly POST /users/<mailbox>/sendMail on the mail connector' (Test-MggSendMailCall 'mail' 'POST' $okUrl)
$bad = @(@('graph', 'POST', $okUrl), @('mail', 'GET', $okUrl), @('mail', 'POST', 'https://graph.microsoft.com/v1.0/users/a@contoso.com/messages'), @('mail', 'POST', 'https://graph.microsoft.com/v1.0/users/a/b/sendMail'),
        @('mail', 'POST', 'https://graph.microsoft.com/v1.0/me/sendMail'), @('mail', 'POST', 'https://evil.example/v1.0/users/a@contoso.com/sendMail'), @('mail', 'POST', ($okUrl + '?x=1')), @('mail', 'PATCH', $okUrl), @('mail', 'POST', 'https://graph.microsoft.com/beta/users/a@contoso.com/sendMail'), @('MAIL', 'POST', $okUrl))
Check 'D4 NC the pin refuses another connector, method, host, version, path, a query, a second segment and /me' (@($bad | Where-Object { Test-MggSendMailCall $_[0] $_[1] $_[2] }).Count -eq 0) (($bad | Where-Object { Test-MggSendMailCall $_[0] $_[1] $_[2] } | ForEach-Object { $_ -join ' ' }) -join ' | ')
Initialize-MggHttp -Config @{ auth = @{ tenantId = 'contoso.onmicrosoft.com'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = 'ABCDEF' } } -ConfigDir $root
function Get-RefusedText([scriptblock]$Do) { try { & $Do; 'NOT REFUSED' } catch { $_.Exception.Message } }
$r1 = Get-RefusedText { Invoke-MggApi -Connector graph -Uri '/users/x/sendMail' -Method POST -Body @{} -SendMail }
$r2 = Get-RefusedText { Invoke-MggApi -Connector mail -Uri '/users/x/messages' -Method GET }
$r3 = Get-RefusedText { Invoke-MggApi -Connector mail -Uri '/users/x/sendMail' -Method POST -Body @{} -ReadPost }
$r4 = Get-RefusedText { Invoke-MggApi -Connector graph -Uri '/users/x/sendMail' -Method POST -Body @{} }
$r5 = Get-RefusedText { Invoke-MggApi -Connector mail -Uri '/users/x/sendMail' -Method POST -Body @{} -SendMail }
Check 'D5 -SendMail on the graph connector, a GET on the mail connector, -ReadPost on the mail connector and a plain POST are all refused before any token request' ($r1 -match 'only for POST' -and $r2 -match 'only sends' -and $r3 -match 'only sends|only for POST' -and $r4 -match 'read-only') "$r1 | $r2 | $r3 | $r4"
Check 'D5 the mail connector does not borrow the collector''s app: with no connectors.mail.auth the send is refused with that reason (no token request, no network)' ($r5 -match 'no sign-in of its own' -and $r5 -notmatch 'NOT REFUSED') $r5
Initialize-MggHttp -Config @{ auth = @{ tenantId = 'contoso.onmicrosoft.com'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = 'ABCDEF' }; connectors = @{ mail = @{ auth = @{ tenantId = 'contoso.onmicrosoft.com'; clientId = '22222222-2222-2222-2222-222222222222'; thumbprint = 'FEDCBA' } } } } -ConfigDir $root
$ma = & (Get-Module Mgg.Http) { Get-MggAuth 'mail' }; $ga = & (Get-Module Mgg.Http) { Get-MggAuth 'graph' }
Check 'D6 with connectors.mail.auth the mail connector signs in as ITS app (own client id, own certificate); graph keeps the collector''s' ($ma.clientId -like '2222*' -and $ma.thumbprint -eq 'FEDCBA' -and $ga.clientId -like '1111*' -and $ga.thumbprint -eq 'ABCDEF')
Initialize-MggHttp -Config @{ auth = @{ tenantId = 'contoso.onmicrosoft.com'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = 'ABCDEF' }; connectors = @{ mail = @{ shareCollectorApp = $true } } } -ConfigDir $root
$sa = & (Get-Module Mgg.Http) { Get-MggAuth 'mail' }
Check 'D6 only an explicit connectors.mail.shareCollectorApp = true lets the mail connector use the collector''s app' ($sa.clientId -like '1111*')
Import-Module (Join-Path $root 'src\lib\Mgg.Deliver.psm1') -Force -DisableNameChecking
$d0 = Resolve-MggDeliverySettings $null
$t0 = try { $null = New-MggDeliverySender -Settings $d0 -DemoSource ''; 'built' } catch { $_.Exception.Message }
Check 'D7 no send path is reachable with the delivery mode unset: the default is outbox and a sender cannot be made from it' ($d0.sender -eq 'outbox' -and $d0.mode -eq 'outbox' -and $t0 -match 'delivery is off')
$cmdText = [IO.File]::ReadAllText((Join-Path $root 'src\Send-MggNotification.ps1'))
Check 'D7 the command makes a sender only under -Deliver, and a demo store is refused before it' ($cmdText -match 'if \(\$Deliver\) \{' -and ([regex]::Matches($cmdText, 'New-MggDeliverySender')).Count -eq 1 -and $cmdText.IndexOf('Get-MggDemoSource') -lt $cmdText.IndexOf('New-MggDeliverySender'))
Check 'D8 the README, SECURITY and the claims say what is true: collectors only read, by default nothing is sent, an optional sender can send notification mail from one mailbox and cannot read mail' ((@('README.md', 'SECURITY.md', 'docs\security-assessment.md') | Where-Object { $t = [IO.File]::ReadAllText((Join-Path $root $_)); -not ($t -match '(?i)optional sender' -and $t -match '(?i)cannot read mail') }).Count -eq 0)

# ------------------------------------------------------------ A: the ask server (docs\ask.md) reads, through the contract, and sends nothing anywhere
$askFiles = @('src\Start-MggAskServer.ps1', 'src\lib\Mgg.Mcp.psm1', 'src\lib\Mgg.Ask.psm1', 'src\lib\Mgg.AskPriorities.ps1', 'src\lib\Mgg.AskFigures.ps1') | ForEach-Object { Join-Path $root $_ }
$askAllowedMgg = 'Get-MggViewRows', 'Get-MggTableList', 'Get-MggTableColumns', 'Get-MggRowCount', 'Get-MggFeedTable', 'Get-MggMeta', 'Open-MggStore', 'Close-MggStore', 'Use-MggStoreProvider', 'Resolve-MggStoreConfig', 'Get-MggStoreOpenArgs',
                  'ConvertFrom-MggJsonText', 'Use-MggUtf8Console', 'Import-MggRuntime'
$askBannedNet = 'HttpListener', 'TcpListener', 'TcpClient', 'UdpClient', 'System.Net.Sockets', 'System.Net.Http', 'WebClient', 'HttpClient', 'Invoke-RestMethod', 'Invoke-WebRequest', 'Start-BitsTransfer', 'Send-MailMessage', 'New-NetFirewallRule', 'Start-Job', 'Start-ThreadJob', 'Start-Process', 'Invoke-Command'
$askSqlPattern = '(?is)\b(SELECT\s.+?\sFROM\b|INSERT\s+INTO\b|UPDATE\s+\w+\s+SET\b|DELETE\s+FROM\b|DROP\s+(TABLE|VIEW|INDEX)\b|CREATE\s+(TABLE|VIEW|INDEX)\b|ALTER\s+TABLE\b|PRAGMA\s+\w+|ATTACH\s+DATABASE\b)'
function Get-AskCodeProblems([string]$Text) {
    # Returns problems found in the text of an ask-server file: a store open without -ReadOnly, a store command outside the allow-list (a writable path), a network or listener type, SQL text.
    $tk = $null; $er = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tk, [ref]$er)
    $own = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
    $out = [System.Collections.Generic.List[string]]::new()
    foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $name = $c.GetCommandName()
        if (-not $name) { continue }
        if ($name -eq 'Open-MggStore' -and @($c.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'ReadOnly' }).Count -eq 0) { $out.Add('Open-MggStore without -ReadOnly') }
        if ($name -match '(?i)-Mgg' -and $own -notcontains $name -and $askAllowedMgg -notcontains $name -and $name -notmatch '^(New-MggMcpServer|Invoke-MggMcpLine|Start-MggMcpStdio|Get-MggMcpProtocolVersion|Test-MggMcpArguments|ConvertTo-MggMcpLine|Get-MggAskSettings|New-MggAskSession|New-MggAskServer|Get-MggAskCurated|New-MggAskCatalogue)$') { $out.Add("store or engine command outside the read allow-list: $name") }
        if ($askBannedNet -contains $name) { $out.Add("network or process command: $name") }
    }
    foreach ($b in $askBannedNet) { if ($b -match '\.' -or $b -match '^[A-Z][a-z]+[A-Z]' -and $b -notmatch '-') { if ([regex]::IsMatch($Text, '(?<![\w])' + [regex]::Escape($b) + '(?![\w])')) { $out.Add("mentions $b") } } }
    foreach ($s in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $n -is [System.Management.Automation.Language.ExpandableStringExpressionAst] }, $true)) {
        if ([regex]::IsMatch([string]$s.Value, $askSqlPattern)) { $out.Add("SQL text in a string: " + ([string]$s.Value).Substring(0, [Math]::Min(50, ([string]$s.Value).Length))) }
    }
    foreach ($n in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -in 'Write-Host', 'Write-Output', 'Out-Host', 'Write-Information' }, $true)) { $out.Add("writes to the output stream: " + $n.GetCommandName()) }
    @($out)
}
$askProblems = foreach ($f in $askFiles) { if (-not (Test-Path -LiteralPath $f)) { "$([IO.Path]::GetFileName($f)): missing"; continue }; foreach ($pr in @(Get-AskCodeProblems ([IO.File]::ReadAllText($f)))) { "$([IO.Path]::GetFileName($f)): $pr" } }
Check "A1 the ask server's five files open the store read-only only, call only the read allow-list of the store seam (no writable open, no SQL runner, no setter), make no network call, open no listener, spawn nothing, build no SQL text and write nothing to standard output ($($askFiles.Count) files)" (@($askProblems).Count -eq 0) (@($askProblems) -join '; ')
Check 'A1 NC a writable Open-MggStore is caught' (@(Get-AskCodeProblems '$s = Open-MggStore @a').Count -eq 1 -and @(Get-AskCodeProblems '$s = Open-MggStore @a -ReadOnly').Count -eq 0)
Check 'A1 NC a store writer, a SQL runner and a setter are caught' (@(Get-AskCodeProblems 'Invoke-MggNonQuery -Store $s -Sql "x"; Invoke-MggQuery -Store $s; Set-MggMeta -Store $s').Count -eq 3)
Check 'A1 NC a listener, a socket, a web call and a process start are caught' (@(Get-AskCodeProblems '$l = [System.Net.HttpListener]::new(); $t = [System.Net.Sockets.TcpClient]::new(); Invoke-RestMethod -Uri x; Start-Process x').Count -ge 4)
Check 'A1 NC SQL text in a string is caught, ordinary words are not' (@(Get-AskCodeProblems '$q = "SELECT * FROM Load WHERE x"').Count -eq 1 -and @(Get-AskCodeProblems '$d = "The tool takes no SQL, no table name and no path"').Count -eq 0)
Check 'A1 NC Write-Host to the output stream is caught' (@(Get-AskCodeProblems 'Write-Host "x"').Count -eq 1)
$examFiles = @('tools\Test-MggAssistant.ps1', 'tools\lib\AssistantExam.ps1', 'tests\assistant\reference-assistant.ps1') | ForEach-Object { Join-Path $root $_ }
$examNet = @(foreach ($f in $examFiles) { $x = [IO.File]::ReadAllText($f); foreach ($b in 'HttpListener', 'TcpListener', 'TcpClient', 'UdpClient', 'System.Net.Sockets', 'System.Net.Http', 'WebClient', 'HttpClient', 'Invoke-RestMethod', 'Invoke-WebRequest', 'Start-BitsTransfer', 'Send-MailMessage') { if ([regex]::IsMatch($x, '(?<![\w])' + [regex]::Escape($b) + '(?![\w])')) { "$([IO.Path]::GetFileName($f)): $b" } } })
Check 'A4 the assistant exam (harness, library, reference assistant) makes no network call and opens no listener; only the operator''s wrapper, started as a child process, may talk to a model' ($examNet.Count -eq 0) ($examNet -join '; ')
Check 'A4 NC a web call in an exam file would be caught by the same scan' ([regex]::IsMatch('Invoke-RestMethod -Uri x', '(?<![\w])' + [regex]::Escape('Invoke-RestMethod') + '(?![\w])'))
$examEntry = [IO.File]::ReadAllText((Join-Path $root 'tools\Test-MggAssistant.ps1'))
$gateAt = $examEntry.IndexOf('Test-ExamStoreGate -StoreConfig'); $copyAt = $examEntry.IndexOf('$exam = New-ExamStore'); $mkdirAt = $examEntry.IndexOf("New-Item -ItemType Directory -Force -Path (Join-Path `$OutDir 'transcripts')")
$examLib = [IO.File]::ReadAllText((Join-Path $root 'tools\lib\AssistantExam.ps1'))
Check 'A5 the exam refuses a store without the engine''s demo marker before it creates a folder, copies the store or starts a wrapper; a real store needs ask.enabled and -RealStoreLeavesThisMachine; the manifest kind is not hard-coded to "demo"' ($gateAt -gt 0 -and $gateAt -lt $mkdirAt -and $mkdirAt -lt $copyAt -and $examLib -match 'Get-MggDemoMarker' -and $examLib -match 'ask''\]\[''enabled''\] -eq \$true' -and $examEntry -match '\[switch\]\$RealStoreLeavesThisMachine' -and $examEntry -notmatch "kind = 'exam copy of the demo store \(invented data\)' \}" -and $examEntry -match 'copy of the configured store') "gate $gateAt mkdir $mkdirAt copy $copyAt"
function Test-ExamGateFirst([string]$T) { $g = $T.IndexOf('Test-ExamStoreGate -StoreConfig'); $c = $T.IndexOf('$exam = New-ExamStore'); $g -gt 0 -and $c -gt 0 -and $g -lt $c }
Check 'A5 NC a script that copies the store before the gate (or has no gate) is caught by the same ordering test' ((Test-ExamGateFirst $examEntry) -and -not (Test-ExamGateFirst '$exam = New-ExamStore -DemoDb x; Test-ExamStoreGate -StoreConfig $sc') -and -not (Test-ExamGateFirst '$exam = New-ExamStore -DemoDb x'))

# ================================================================ A6 the class: a script that opens a store and hands its rows out calls the demo gate first, or is named here with the reason
# Criterion, read from the syntax tree (command names, not text): a script under tools\ or src\ that calls an opener (Open-MggStore, New-MggAskSession, New-ExamStore, New-ExamServer, New-TsWorld) must call
# Test-ExamStoreGate (the fail-closed demo-marker gate, tools\lib\AssistantExam.ps1) at a smaller offset than its first opener, or be named in the allow-list below with the reason it needs no gate.
# A third tool that reads rows and hands them to another process or to a file that leaves the machine fails here until it has the gate or a stated reason.
$a6BaseOpeners = 'Open-MggStore', 'New-MggAskSession', 'New-ExamStore', 'New-ExamServer', 'New-TsWorld'
$a6GateNames = 'Test-ExamStoreGate'          # returns the verdict: the script must TEST it and leave on a refusal
$a6AssertNames = 'Assert-ExamStoreGate'      # throws on a refusal: a plain statement at the top level of the script, before the first opener
# The opener set is COMPUTED: the base names, plus every function defined under tools\lib or src\lib (providers included) whose body calls a member of the set, transitively. The gate functions are not openers (they open the store only to read the marker).
function Get-StoreOpenerSet([string]$Root) {
    $defs = @{}
    foreach ($f in @(Get-ChildItem -Path (Join-Path $Root 'tools\lib'), (Join-Path $Root 'src\lib') -Recurse -File -Include *.ps1, *.psm1)) {
        $t = ([IO.File]::ReadAllText($f.FullName)); $ast = [System.Management.Automation.Language.Parser]::ParseInput($t, [ref]$null, [ref]$null)
        foreach ($fd in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
            $defs[$fd.Name] = @($fd.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ })
        }
    }
    $set = [System.Collections.Generic.HashSet[string]]::new([string[]]$a6BaseOpeners)
    do { $grew = $false; foreach ($k in @($defs.Keys)) { if (-not $set.Contains($k) -and $a6GateNames -notcontains $k -and $a6AssertNames -notcontains $k -and @($defs[$k] | Where-Object { $set.Contains($_) }).Count -gt 0) { [void]$set.Add($k); $grew = $true } } } while ($grew)
    @($set | Sort-Object)
}
$a6Openers = Get-StoreOpenerSet $root
Write-Host ('INFO  computed opener set (' + $a6Openers.Count + '): ' + ($a6Openers -join ', '))
$a6Allow = @{
    'tools\New-MggDemoStore.ps1'           = 'builds the demo store itself from a fixed seed: the file it writes is the invented data and carries the demo marker; it reads no store of the organisation'
    'tools\New-MggAskCatalogue.ps1'        = 'writes view names, purposes and column names (no rows) into src\ask\catalogue.json, from a store with every pack installed'
    'tools\Get-MggPanelCursors.ps1'        = 'prints cursor counts of query plans (EXPLAIN); no rows are read out or written'
    'tools\Get-MggViewDepth.ps1'           = 'prints the nesting depth of view definitions; no rows are read out or written'
    'tools\New-MggGrafanaDashboards.ps1'   = 'writes dashboard JSON (layout and SQL text) from a pages file; reads only view and column names, topic and verdict keys from the store, no row of any view is read out or written'
    'tools\Get-MggPageValues.ps1'          = 'the evaluator of a pages file: prints what each visual should show, read-only, to the console of the person who runs it on their own store, for comparison with a front end; it writes no file and starts no other process'
    'tools\Test-MggDashboardQueries.ps1'   = 'prints panel and row COUNTS per pack; the rows go to no file and to no other process (Grafana runs the query on the file itself)'
    'tools\Test-MggDashboardsOnSqlite.ps1' = 'runs every dashboard query on a command line against a temporary copy of the store (removed at the end, on the same machine) and prints counts and failures (the first error line and the query text, never a row); no row goes to a file or to another service'
    'src\Invoke-Mgg.ps1'                   = 'the runner: writes what collectors fetched into the organisation''s own store; hands no row to anyone'
    'src\Install-MggReport.ps1'            = 'installs the views of a pack into the organisation''s own store; reads no rows out'
    'src\Import-MggRows.ps1'               = 'reads a CSV of the operator into the store; reads no rows out'
    'src\Export-MggView.ps1'               = 'the sanctioned flat export (docs\export.md): the operator asks for a file of their own data; its documentation says the file holds tenant data'
    'src\Start-MggConsole.ps1'             = 'the operator''s own console on the loopback address, with the demo marker shown as a banner (docs\console.md)'
    'src\Send-MggNotification.ps1'         = 'refuses a demo store''s real send and writes mail files for the operator''s own outbox; the demo marker is checked in it (Get-MggDemoMarker)'
    'src\Start-MggAskServer.ps1'           = 'the product''s own ask server: refuses to start unless ask.enabled is true in the config (the operator''s switch), read-only, the privacy statement first (docs\ask.md)'
}
function Test-AstLeaves($Node, [string[]]$LeavingFunctions, [switch]$NoReturn) {
    # does this block leave the script or function: exit, throw, return, or a call of a function of the same script whose body does? (a nested script block or function inside the block does not count)
    $hits = @($Node.FindAll({ param($n)
            $n -is [System.Management.Automation.Language.ExitStatementAst] -or $n -is [System.Management.Automation.Language.ThrowStatementAst] -or (-not $NoReturn -and $n -is [System.Management.Automation.Language.ReturnStatementAst]) -or
            ($n -is [System.Management.Automation.Language.CommandAst] -and $LeavingFunctions -contains $n.GetCommandName()) }, $true))
    foreach ($h in $hits) {
        $nested = $false; $p = $h.Parent
        while ($p -and -not [object]::ReferenceEquals($p, $Node)) { if ($p -is [System.Management.Automation.Language.ScriptBlockExpressionAst] -or $p -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $nested = $true; break }; $p = $p.Parent }
        if (-not $nested) { return $true }
    }
    $false
}
function Get-AstScope($Node) { $p = $Node.Parent; while ($p) { if ($p -is [System.Management.Automation.Language.FunctionDefinitionAst] -or -not $p.Parent) { return $p }; $p = $p.Parent }; $null }
function Get-StoreGateProblem([string]$Text, [string]$Rel) {
    $a6tk = $null; $a6er = $null; $a6ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$a6tk, [ref]$a6er)
    $a6cmds = @($a6ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true))
    $a6open = @($a6cmds | Where-Object { $a6Openers -contains $_.GetCommandName() } | Sort-Object { $_.Extent.StartOffset })
    if ($a6open.Count -eq 0) { return $null }
    if ($a6Allow.ContainsKey($Rel)) { return $null }
    $first = $a6open[0]; $firstAt = $first.Extent.StartOffset; $fname = $first.GetCommandName()
    $fns = @($a6ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
    $leaving = @($fns | Where-Object { Test-AstLeaves $_.Body @() -NoReturn } | ForEach-Object { $_.Name })
    $gates = @($a6cmds | Where-Object { $a6GateNames -contains $_.GetCommandName() -or $a6AssertNames -contains $_.GetCommandName() } | Sort-Object { $_.Extent.StartOffset })
    if ($gates.Count -eq 0) { return "$Rel opens a store ($fname) and has no demo gate and no reason in the allow-list" }
    $why = @()
    foreach ($g in $gates) {
        if ($g.Extent.StartOffset -gt $firstAt) { $why += 'the gate is called after the first opener'; continue }
        if ($a6AssertNames -contains $g.GetCommandName()) {
            # the throwing form: a statement at the top level of the script (not under if, try, a loop, a function or a script block, which could skip or swallow it), errors not silenced
            $p = $g.Parent; $top = $true
            while ($p -and $p.Parent) { if ($p -is [System.Management.Automation.Language.IfStatementAst] -or $p -is [System.Management.Automation.Language.TryStatementAst] -or $p -is [System.Management.Automation.Language.LoopStatementAst] -or $p -is [System.Management.Automation.Language.SwitchStatementAst] -or $p -is [System.Management.Automation.Language.FunctionDefinitionAst] -or $p -is [System.Management.Automation.Language.ScriptBlockExpressionAst] -or $p -is [System.Management.Automation.Language.TrapStatementAst]) { $top = $false }; $p = $p.Parent }
            $silenced = @($g.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -match '^(ErrorAction|EA)$' }).Count -gt 0
            if ($top -and -not $silenced) { return $null }
            $why += 'the throwing gate is conditional, in a try or a function, or has its errors silenced'; continue
        }
        # the returning form: the result is assigned to a variable, the variable is tested by an if (negated) that leaves, all before the first opener, in the same scope
        $asg = $g.Parent; while ($asg -and ($asg -is [System.Management.Automation.Language.PipelineAst] -or $asg -is [System.Management.Automation.Language.CommandExpressionAst] -or $asg -is [System.Management.Automation.Language.ParenExpressionAst])) { if ($asg -is [System.Management.Automation.Language.PipelineAst] -and $asg.PipelineElements.Count -gt 1) { $asg = $null; break }; $asg = $asg.Parent }
        if ($asg -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { $asg = $null }
        if (-not $asg) { $why += 'the gate verdict is not assigned to a variable (ignored)'; continue }
        $lhs = $asg.Left; $vn = if ($lhs -is [System.Management.Automation.Language.VariableExpressionAst]) { $lhs.VariablePath.UserPath } else { $null }
        if (-not $vn) { $why += 'the gate verdict is assigned to something that is not a plain variable'; continue }
        $scope = Get-AstScope $g
        $ifs = @($a6ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.IfStatementAst] }, $true) | Where-Object { [object]::ReferenceEquals((Get-AstScope $_), $scope) })
        $good = $false; $seen = $false
        foreach ($if in $ifs) {
            foreach ($cl in $if.Clauses) {
                $cond = $cl.Item1; $body = $cl.Item2
                if ($cond.Extent.StartOffset -lt $asg.Extent.EndOffset) { continue }
                $reads = @($cond.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.VariablePath.UserPath -eq $vn }, $true)).Count -gt 0
                if (-not $reads) { continue }
                $seen = $true
                if ($cond.Extent.StartOffset -gt $firstAt) { $why += 'the verdict is read only after the first opener'; continue }
                $neg = @($cond.FindAll({ param($n) ($n -is [System.Management.Automation.Language.UnaryExpressionAst] -and $n.TokenKind -in 'Not', 'Exclaim') -or ($n -is [System.Management.Automation.Language.BinaryExpressionAst] -and $n.Operator -in 'Ieq', 'Ceq', 'Ine', 'Cne' -and $n.Extent.Text -match '\$(false|true)') }, $true)).Count -gt 0
                if (-not $neg) { $why += 'the verdict is tested but not as a refusal (no negation)'; continue }
                if (-not (Test-AstLeaves $body $leaving)) { $why += 'the verdict is tested but the branch does not leave (no exit, throw or return)'; continue }
                $good = $true
            }
        }
        # when the test sits in a function, that function must be called before the first opener
        if ($good -and $scope -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
            $called = @($a6cmds | Where-Object { $_.GetCommandName() -eq $scope.Name -and $_.Extent.StartOffset -lt $firstAt }).Count -gt 0
            if (-not $called) { $good = $false; $why += "the function $($scope.Name) that tests the verdict is not called before the first opener" }
        }
        if ($good) { return $null }
        if (-not $seen) { $why += 'the verdict is assigned and never read' }
    }
    "$Rel opens a store ($fname) but the demo gate is not used as a gate: " + (@($why | Select-Object -Unique) -join '; ')
}
# Entry scripts: every .ps1 under tools\ and src\, subfolders included, except a folder named lib (libraries, dot-sourced or imported, not entry scripts; what they open is covered through the computed opener set).
# Under tools\training is data (csv, json) and no script; if a script is ever put there, it is scanned.
$a6Scripts = @(foreach ($a6d in 'tools', 'src') { Get-ChildItem -Path (Join-Path $root $a6d) -Recurse -File -Filter *.ps1 | Where-Object { ($_.FullName.Substring($root.Length + 1) -split '[\\/]') -notcontains 'lib' } })
$a6Problems = @(foreach ($a6f in $a6Scripts) { $a6rel = $a6f.FullName.Substring($root.Length + 1); Get-StoreGateProblem ([IO.File]::ReadAllText($a6f.FullName)) $a6rel | Where-Object { $_ } })
Check 'A6 every script under tools\ and src\ (subfolders too, lib folders left out) that opens a store, directly or through a function of the libraries, uses the demo gate as a gate before its first open (verdict tested and leaving, or the throwing form), or is in the allow-list with a reason' ($a6Problems.Count -eq 0) ($a6Problems -join '; ')
$a6Opening = @($a6Scripts | Where-Object { $t = [IO.File]::ReadAllText($_.FullName); $a = [System.Management.Automation.Language.Parser]::ParseInput($t, [ref]$null, [ref]$null); @($a.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $a6Openers -contains $n.GetCommandName() }, $true)).Count -gt 0 } | ForEach-Object { $_.FullName.Substring($root.Length + 1) })
Write-Host ('INFO  scripts that open a store: ' + (($a6Opening | ForEach-Object { $_ + $(if ($a6Allow.ContainsKey($_)) { ' [allow-list]' } else { ' [gate]' }) }) -join '; '))
Check 'A6 the allow-list names only scripts that exist and open a store (a stale entry is an error)' (@($a6Allow.Keys | Where-Object { $a6Opening -notcontains $_ }).Count -eq 0) (@($a6Allow.Keys | Where-Object { $a6Opening -notcontains $_ }) -join ', ')
Check 'A6 the two data tools that hand rows out are covered by the gate and not by the allow-list (the exam and the training set)' (@(@('tools\Test-MggAssistant.ps1', 'tools\New-MggTrainingSet.ps1') | Where-Object { $a6Opening -contains $_ -and -not $a6Allow.ContainsKey($_) }).Count -eq 2)
$a6Lib = 'tools\New-Leak.ps1'
function Test-A6Sample([string]$Text, [string]$Rel = $a6Lib) { Get-StoreGateProblem $Text $Rel }
$a6Open = '$s = Open-MggStore -Path x; Get-MggViewRows -Store $s -View V | ConvertTo-Json'
Check 'A6 NC a new tools script that opens a store with no gate and no allow-list entry is caught' ($null -ne (Test-A6Sample ('param() ' + $a6Open)))
Check 'A6 NC a script that opens the store before it calls the gate is caught' ($null -ne (Test-A6Sample 'param() $s = Open-MggStore -Path x; $g = Test-ExamStoreGate -StoreConfig $c; if (-not $g.Allowed) { exit 2 }'))
Check 'A6 NC a gate that is only mentioned in a comment or a string does not count' ($null -ne (Test-A6Sample ('param() # Test-ExamStoreGate' + "`n" + '$s = Open-MggStore -Path x; "Test-ExamStoreGate"')))
Check 'A6 NC the gate is called and the result ignored: caught' ($null -ne (Test-A6Sample ('param() Test-ExamStoreGate -StoreConfig $c -DbPath x -Config $cfg -RealStoreSwitch $false; ' + $a6Open)))
Check 'A6 NC the gate result piped away (Out-Null) is ignored too: caught' ($null -ne (Test-A6Sample ('param() Test-ExamStoreGate -StoreConfig $c | Out-Null; ' + $a6Open)))
Check 'A6 NC the result is assigned and never read: caught' ($null -ne (Test-A6Sample ('param() $g = Test-ExamStoreGate -StoreConfig $c; ' + $a6Open)))
Check 'A6 NC the result is read only after the first opener: caught' ($null -ne (Test-A6Sample ('param() $g = Test-ExamStoreGate -StoreConfig $c; ' + $a6Open + '; if (-not $g.Allowed) { exit 2 }')))
Check 'A6 NC the result is tested but the branch does not leave: caught' ($null -ne (Test-A6Sample ('param() $g = Test-ExamStoreGate -StoreConfig $c; if (-not $g.Allowed) { Write-Output "refused" }; ' + $a6Open)))
Check 'A6 NC the result is tested the wrong way round (leaves when allowed): caught' ($null -ne (Test-A6Sample ('param() $g = Test-ExamStoreGate -StoreConfig $c; if ($g.Allowed) { exit 2 }; ' + $a6Open)))
Check 'A6 NC a helper function that tests the verdict but is never called before the opener: caught' ($null -ne (Test-A6Sample ('param() function Stop-X { exit 2 }; function Assert-It { $g = Test-ExamStoreGate -StoreConfig $c; if (-not $g.Allowed) { Stop-X } }; ' + $a6Open + '; Assert-It')))
Check 'A6 NC a function that only RETURNS does not count as leaving the caller: caught' ($null -ne (Test-A6Sample ('param() function Say-X { return 1 }; $g = Test-ExamStoreGate -StoreConfig $c; if (-not $g.Allowed) { Say-X }; ' + $a6Open)))
Check 'A6 NC the throwing gate inside an if, inside a try or with its errors silenced is caught' ($null -ne (Test-A6Sample ('param() if ($x) { Assert-ExamStoreGate -StoreConfig $c }; ' + $a6Open)) -and $null -ne (Test-A6Sample ('param() try { Assert-ExamStoreGate -StoreConfig $c } catch { }; ' + $a6Open)) -and $null -ne (Test-A6Sample ('param() Assert-ExamStoreGate -StoreConfig $c -ErrorAction SilentlyContinue; ' + $a6Open)))
Check 'A6 NC a wrapper function of the libraries (Get-TsSession) called without the gate is caught, and so is the demo core''s Invoke-DemoCompact' ($a6Openers -contains 'Get-TsSession' -and $a6Openers -contains 'Invoke-DemoCompact' -and $null -ne (Test-A6Sample 'param() $x = Get-TsSession -World $w -Pack all; $x | ConvertTo-Json') -and $null -ne (Test-A6Sample 'param() Invoke-DemoCompact -Path x'))
Check 'A6 NC the computed opener set holds the base names and the wrappers, and not the gate itself' ((@('Open-MggStore', 'New-TsWorld', 'New-ExamStore', 'New-TsConv') | Where-Object { $a6Openers -notcontains $_ }).Count -eq 0 -and $a6Openers -notcontains 'Test-ExamStoreGate' -and $a6Openers -notcontains 'Assert-ExamStoreGate')
Check 'A6 NC a script in a subfolder of tools\ is scanned, a script in a lib folder is not' ($null -ne (Test-A6Sample ('param() ' + $a6Open) 'tools\sub\New-Leak.ps1') -and (@(Get-ChildItem -Path (Join-Path $root 'tools\lib') -File -Filter *.ps1 | Where-Object { ($_.FullName.Substring($root.Length + 1) -split '[\\/]') -notcontains 'lib' }).Count -eq 0))
Check 'A6 the same scripts with the gate used are accepted: tested result that exits, tested result that calls a local function that exits, tested inside a helper called first, the throwing form' (
    $null -eq (Test-A6Sample ('param() $g = Test-ExamStoreGate -StoreConfig $c; if (-not $g.Allowed) { exit 2 }; ' + $a6Open)) -and
    $null -eq (Test-A6Sample ('param() function Stop-X { [Console]::Error.WriteLine("x"); exit 2 }; $g = Test-ExamStoreGate -StoreConfig $c; if (-not ($g.Allowed -and $g.Demo)) { Stop-X }; ' + $a6Open)) -and
    $null -eq (Test-A6Sample ('param() function Stop-X { exit 2 }; function Assert-It { try { $g = Test-ExamStoreGate -StoreConfig $c } catch { Stop-X }; if (-not $g.Allowed) { Stop-X } }; Assert-It; ' + $a6Open)) -and
    $null -eq (Test-A6Sample ('param() Assert-ExamStoreGate -StoreConfig $c; ' + $a6Open)) -and
    $null -eq (Test-A6Sample ('param() $g = Test-ExamStoreGate -StoreConfig $c; if (-not $g.Allowed) { throw $g.Message }; ' + $a6Open)))
$askEntry = [IO.File]::ReadAllText((Join-Path $root 'src\Start-MggAskServer.ps1'))
Check 'A2 the entry script refuses to start unless ask.enabled is true, before it opens the store, and opens the store with -ReadOnly in one place' ($askEntry.IndexOf("'the ask server is switched off") -ge 0 -and $askEntry.IndexOf("'the ask server is switched off") -lt $askEntry.IndexOf('Open-MggStore @openArgs -ReadOnly') -and ([regex]::Matches($askEntry, 'Open-MggStore')).Count -eq 1)
$askMod = [IO.File]::ReadAllText((Join-Path $root 'src\lib\Mgg.Ask.psm1'))
Check 'A2 the session refuses a store that is not read-only' ($askMod -match 'if \(-not \$Store\.ReadOnly\) \{ throw')
Check 'A2 the module reads rows only by Get-MggViewRows and Get-MggRowCount (the view reader of the store seam)' ($askMod -match 'Get-MggViewRows' -and $askMod -match 'Get-MggRowCount' -and $askMod -notmatch 'Invoke-Mgg(Query|NonQuery|KeysQuery)')
$askDoc = if (Test-Path -LiteralPath (Join-Path $root 'docs\ask.md')) { [IO.File]::ReadAllText((Join-Path $root 'docs\ask.md')) } else { '' }
Check 'A3 docs\ask.md opens with the privacy statement and says rows leave the machine if the assistant is hosted elsewhere, and what the server never does' ($askDoc -match 'leave this machine if your assistant is hosted elsewhere' -and $askDoc.IndexOf('leave this machine') -lt 1500 -and $askDoc -match '(?i)no SQL' -and $askDoc -match '(?i)no writes' -and $askDoc -match '(?i)no tenant calls' -and $askDoc -match '(?i)no landing tables by default')
Write-Host ''
Write-Host "Test-SecurityClaims: $script:pass passed, $script:fail failed"
exit $script:fail
