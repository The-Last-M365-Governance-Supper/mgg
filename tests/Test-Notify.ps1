<#
.SYNOPSIS  Tests of the notification engine: src\lib\Mgg.Notify.psm1, Get-MggViewRows of the store seam, src\Send-MggNotification.ps1's engine calls (docs\notifications.md).
READS:  src\lib\Mgg.Store.psm1, Mgg.Notify.psm1, Mgg.Http.psm1, notify\themes and notify\templates (shipped), the SQLite driver in lib\sqlite.
WRITES: temporary databases, notify folders and outboxes under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\. No network: Invoke-WebRequest and Invoke-RestMethod are replaced by global functions.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester. Invented data only (tenant contoso).
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
foreach ($m in 'Mgg.Store', 'Mgg.Http', 'Mgg.Notify', 'Mgg.Deliver') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
function Throws([scriptblock]$Do, [string]$Like) { try { $null = & $Do; $script:lastError = ''; $false } catch { $script:lastError = $_.Exception.Message; $_.Exception.Message -like $Like } }
function Section([string]$Name, [scriptblock]$Do) { try { & $Do } catch { Check "$Name (section aborted)" $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" } }
function Count([string]$Text, [string]$Pattern) { [regex]::Matches($Text, $Pattern).Count }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-notify-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$nd = Join-Path $tmp 'notify'                       # the notify folder of the tests
$null = New-Item -ItemType Directory -Force -Path (Join-Path $nd 'templates')
Copy-Item -LiteralPath (Join-Path $root 'notify\themes') -Destination (Join-Path $nd 'themes') -Recurse
$now = [datetime]::new(2026, 3, 4, 9, 0, 0, [DateTimeKind]::Utc)
$store = $null

# a sender that records what it was given; attachment text is read at the moment of the call (the temp folder is gone afterwards)
$global:Sent = [System.Collections.Generic.List[object]]::new()
$global:AttPaths = [System.Collections.Generic.List[string]]::new()
$recorder = {
    param($To, $Cc, $Subject, $HtmlBody, $Attachments, $Info)
    $att = @(foreach ($a in @($Attachments)) { $global:AttPaths.Add([string]$a.Path); @{ Name = $a.Name; Text = [IO.File]::ReadAllText($a.Path); Bytes = [IO.File]::ReadAllBytes($a.Path) } })
    $global:Sent.Add(@{ To = @($To); Cc = @($Cc); Subject = $Subject; Html = $HtmlBody; Att = $att; Info = $Info })
}
$global:Lines = [System.Collections.Generic.List[string]]::new()
$logger = { param($level, $what, $data) $global:Lines.Add("$level $what " + (($data.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' ')) }

function Save-Json([string]$Name, $Obj) { [IO.File]::WriteAllText((Join-Path $nd $Name), ($Obj | ConvertTo-Json -Depth 30)) }
$tplText = '<html><head><title>{{SUBJECT}}</title><style>{{THEME_CSS}}</style></head><body>{{THEME_OPEN}}{{BANNER}}<p>{{#if OWNER_NAME}}Dear {{OWNER_NAME}},{{/if}}</p>{{#unless TOTAL}}<i>no total</i>{{/unless}}{{#if TOTAL}}<b>total {{TOTAL}} as of {{AS_OF}} on {{DATE}}</b>{{/if}}{{BODY_SECTIONS}}<p>{{NOTE}}</p>{{THEME_CLOSE}}</body></html>'
[IO.File]::WriteAllText((Join-Path $nd 'templates\t.html'), $tplText)
[IO.File]::WriteAllText((Join-Path $nd 'templates\plain.html'), '<html><head></head><body>{{THEME_OPEN}}{{BANNER}}<p>{{#if OWNER_NAME}}Dear {{OWNER_NAME}},{{/if}}</p>{{BODY_SECTIONS}}{{THEME_CLOSE}}</body></html>')

$cols = @(@{ field = 'GroupName'; label = 'Group'; link = 'https://contoso.example/g/{GroupName}' }, @{ field = 'Detail'; maxLength = 60 },
          @{ field = 'Url'; link = '{Url|raw}' }, @{ field = 'Status'; cssClassMap = @{ Critical = 'st-critical'; Warning = 'st-warning' } })
function New-Def([hashtable]$Over = @{}) {
    $d = [ordered]@{
        resultSets = [ordered]@{ sum = @{ view = 'Demo_Summary' }; f = @{ view = 'Demo_Finding'; orderBy = @('Priority', 'GroupName') } }
        scalars = @{ resultSet = 'sum'; fields = @(@{ token = 'TOTAL'; field = 'Total'; format = 'number' }, @{ token = 'ONLYGONE'; field = 'Nope'; format = 'none' }) }
        asOfField = 'AsOf'; allowedLinkHosts = @('contoso.example')
        bodyTemplate = 'templates\t.html'; theme = 'light'
        tokens = @{ NOTE = 'static {{NOTE}} $0 <b>' }
        sections = @(@{ id = 'main'; resultSet = 'f'; heading = 'Findings'; countLabel = '{{COUNT}} items'; emptyText = 'None.'; maxRows = 2; columns = $cols
                        aggregates = @(@{ name = 'maxprio'; op = 'max'; field = 'Priority' }, @{ name = 'sumprio'; op = 'sum'; field = 'Priority'; format = 'number' }, @{ name = 'first'; op = 'first'; field = 'GroupName' }, @{ name = 'n'; op = 'count' }, @{ name = 'minprio'; op = 'min'; field = 'Priority' }) })
        tiers = [ordered]@{ all = @{ to = @('team@contoso.com', 'TEAM@contoso.com'); subject = 'All {{SEC_MAIN_COUNT}}' } }
    }
    if (-not $Over.ContainsKey('bodyTemplate') -and ($Over.ContainsKey('scalars') -or $Over.ContainsKey('tokens'))) { $d['bodyTemplate'] = 'templates\plain.html' }
    foreach ($k in $Over.Keys) { if ($null -eq $Over[$k]) { $d.Remove($k) } else { $d[$k] = $Over[$k] } }
    $d
}
$tierScope = @{ scopeColumn = 'Department'; subject = 'Scope {{SCOPE}} {{SEC_MAIN_COUNT}}' }
$tierOwner = @{ groupBy = 'OwnerMail'; toFields = @('OwnerMail', 'DeputyMail'); nameField = 'OwnerName'; ccScopeColumn = 'Department'; subject = 'Owner {{OWNER}} {{SEC_MAIN_COUNT}}' }
function Run([string]$Name, [hashtable]$More = @{}) {
    $global:Sent.Clear(); $global:Lines.Clear()
    $a = @{ Store = $store; Name = $Name; NotifyDir = $nd; Sender = $recorder; Log = $logger; Now = $now }
    foreach ($k in $More.Keys) { $a[$k] = $More[$k] }
    Invoke-MggNotification @a
}
function Tier($r, [string]$Name) { $r.Tiers | Where-Object Tier -eq $Name }

try {
    # ---------------------------------------------------------------- a small store with invented rows, read through the facade
    $db = Join-Path $tmp 'mgg.db'
    $store = Open-MggStore -Path $db -DriverPath $DriverPath
    $null = Invoke-MggNonQuery -Store $store -Sql @"
CREATE VIEW Demo_Finding AS
SELECT 'NOOWNER' AS Rule, 1 AS Priority, 'Alpha' AS GroupName, 'plain' AS Detail, 'Sales' AS Department, 'ada@contoso.com' AS OwnerMail, 'bob@contoso.com' AS DeputyMail, 'Ada' AS OwnerName, 'Critical' AS Status, 'https://contoso.example/a?x=1' AS Url
UNION ALL SELECT 'ONEOWNER', 2, 'Beta', 'two', 'Sales', 'ADA@contoso.com', 'BOB@contoso.com', 'Ada', 'Warning', 'https://contoso.example/b'
UNION ALL SELECT 'NOOWNER', 1, 'Gamma', 'three', 'Finance', 'eve@contoso.com', 'ada@contoso.com', 'Eve', 'Critical', NULL
UNION ALL SELECT 'ONEOWNER', 3, '<script>alert(1)</script>', 'x {{#if X}}hi{{/if}} {{NOTE}} `$0', 'Sales', 'cy@contoso.com', NULL, 'Cy', 'x" onmouseover="y', 'javascript:alert(1)'
UNION ALL SELECT 'EMPTY', 3, 'Delta', '=HYPERLINK("http://x")', 'Ops', 'not-an-address', NULL, NULL, 'Weird', 'http://insecure.example/'
"@
    $null = Invoke-MggNonQuery -Store $store -Sql "CREATE VIEW Demo_Summary AS SELECT 5 AS Total, '2026-02-27T10:00:00Z' AS AsOf"
    $null = Invoke-MggNonQuery -Store $store -Sql 'CREATE VIEW Demo_Nothing AS SELECT 1 AS A, 1 AS Total, NULL AS AsOf WHERE 0'
    $null = Invoke-MggNonQuery -Store $store -Sql "CREATE VIEW Demo_Many AS WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 30) SELECT i AS N, 'row ' || i AS Name, 'Sales' AS Department, 'ada@contoso.com' AS OwnerMail, CASE WHEN i % 2 = 0 THEN 'Critical' ELSE 'Warning' END AS Status FROM n"
    $null = Invoke-MggNonQuery -Store $store -Sql "CREATE VIEW Demo_Formula AS SELECT '=1+1' AS A, '+x' AS B, '-x' AS C, '@x' AS D, 'a,b' AS E, 'say ""hi""' AS F, -5 AS G, 'ok' AS H, 'line1' || char(10) || 'line2' AS I, ' pad ' AS J"
    Save-Json 'recipients.json' ([ordered]@{ Sales = @('sales-ops@contoso.com', 'SALES-OPS@contoso.com'); Ops = 'not valid'; Eng = 'eng@contoso.com' })

    # ---------------------------------------------------------------- V: the store function that reads a view
    Section 'viewrows' {
        $all = @(Get-MggViewRows -Store $store -View 'demo_finding')
        Check 'V1 a view by name (any case), all rows' ($all.Count -eq 5)
        Check 'V2 column-equals filter' (@(Get-MggViewRows -Store $store -View Demo_Finding -Where ([ordered]@{ Department = 'Sales' })).Count -eq 3)
        Check 'V3 two filters are ANDed, column named in any case' (@(Get-MggViewRows -Store $store -View Demo_Finding -Where ([ordered]@{ department = 'Sales'; priority = 1 })).Count -eq 1)
        Check 'V4 NULL value means IS NULL' (@(Get-MggViewRows -Store $store -View Demo_Finding -Where ([ordered]@{ Url = $null })).Count -eq 1)
        $o = @(Get-MggViewRows -Store $store -View Demo_Finding -OrderBy 'Priority DESC', 'GroupName')
        Check 'V5 ordered (DESC then ASC)' ($o[0].Priority -eq 3 -and $o[-1].Priority -eq 1)
        Check 'V6 capped' (@(Get-MggViewRows -Store $store -View Demo_Many -Limit 4).Count -eq 4)
        Check 'V7 unknown view refused' (Throws { Get-MggViewRows -Store $store -View 'Nope' } 'Unknown table or view*')
        Check 'V8 unknown column refused' (Throws { Get-MggViewRows -Store $store -View Demo_Finding -Where @{ 'x"; DROP TABLE y; --' = 1 } } 'Unknown column*')
        Check 'V9 a value that looks like SQL is data' (@(Get-MggViewRows -Store $store -View Demo_Finding -Where @{ Department = "x' OR '1'='1" }).Count -eq 0)
        Check 'V10 bad order refused' (Throws { Get-MggViewRows -Store $store -View Demo_Finding -OrderBy 'Priority; DROP' } 'Invalid order*')
        Check 'V11 the contract lists it as optional' ((Get-MggStoreContract).Optional -contains 'Get-MggViewRows')
    }

    # ---------------------------------------------------------------- T: tokens
    Section 'tokens' {
        $m = @{ A = 'x$0y'; B = '{{A}}'; C = '$1 \d [a-z] ${x}'; D = '' }
        Check 'T1 a value with $0 comes through unchanged' ((Expand-MggTemplate '[{{A}}]' $m) -ceq '[x$0y]')
        Check 'T2 a value that holds {{OTHER}} is not expanded again (single pass)' ((Expand-MggTemplate '{{B}}' $m) -ceq '{{A}}')
        Check 'T3 regex characters and $1 stay literal' ((Expand-MggTemplate '{{C}}' $m) -ceq '$1 \d [a-z] ${x}')
        Check 'T4 an empty value is empty' ((Expand-MggTemplate 'a{{D}}b' $m) -ceq 'ab')
        Check 'T5 strict: unknown tokens are an error that lists every name' (Throws { Expand-MggTemplate '{{X1}} {{A}} {{X2}} {{X1}}' $m } '*X1, X2*')
        Check 'T6 not strict: unknown token stays as written' ((Expand-MggTemplate '{{X1}}{{A}}' $m -Strict $false) -ceq '{{X1}}x$0y')
        Check 'T7 a lower-case or malformed token is no token' ((Expand-MggTemplate '{{a}} {{ A }} {A}' $m) -ceq '{{a}} {{ A }} {A}')
    }

    # ---------------------------------------------------------------- B: blocks
    Section 'blocks' {
        $m = @{ ON = '3'; ZERO = '0'; EMPTY = ''; TXT = 'x{{#if ON}}evil{{/if}}' }
        Check 'B1 if: true for a non-empty, non-zero token' ((Resolve-MggBlock 'a{{#if ON}}[yes]{{/if}}b' $m) -ceq 'a[yes]b')
        Check 'B2 if: false for 0, empty and a missing token' ((Resolve-MggBlock '{{#if ZERO}}1{{/if}}{{#if EMPTY}}2{{/if}}{{#if NONE}}3{{/if}}' $m) -ceq '')
        Check 'B3 unless: the reverse' ((Resolve-MggBlock '{{#unless ZERO}}z{{/unless}}{{#unless ON}}o{{/unless}}' $m) -ceq 'z')
        Check 'B4 a block may span lines' ((Resolve-MggBlock "{{#if ON}}a`r`nb{{/if}}" $m) -ceq "a`r`nb")
        Check 'B5 the text inside a kept block is not searched for blocks of the values' ((Resolve-MggBlock '{{#if ON}}{{TXT}}{{/if}}' $m) -ceq '{{TXT}}')
        Check 'B6 nested block is a fault' (@(Test-MggTemplateBlock '{{#if A}}{{#if B}}x{{/if}}{{/if}}').Count -ge 1)
        Check 'B7 unclosed block is a fault' (@(Test-MggTemplateBlock '{{#if A}}x') -match 'never closed')
        Check 'B8 stray end is a fault' (@(Test-MggTemplateBlock 'x{{/if}}') -match 'no opening')
        Check 'B9 malformed tag is a fault' (@(Test-MggTemplateBlock '{{#if a b}}x{{/if}}') -match 'malformed')
        Check 'B10 mismatched end is a fault' (@(Test-MggTemplateBlock '{{#if A}}x{{/unless}}') -match 'closes')
        Check 'B11 a good template has no fault' (@(Test-MggTemplateBlock '{{#if A}}x{{/if}} {{#unless B}}y{{/unless}}').Count -eq 0)
    }

    # ---------------------------------------------------------------- O: output safety
    Section 'output' {
        $s = @{ id = 'x'; resultSet = 'f'; heading = 'H'; maxRows = 50; columns = $cols + @(@{ field = 'Priority'; format = 'number'; cssClassMap = @{ '1' = 'cell-critical'; '3' = 'bad class' } }) }
        $rows = @(Get-MggViewRows -Store $store -View Demo_Finding -OrderBy 'GroupName')
        $h = (New-MggSection -Section $s -Rows $rows -AttachIfOver 20 -AllowMailto $false -AllowedLinkHosts 'contoso.example').Html
        Check 'O1 <script> in a value is encoded' ($h -notmatch '<script' -and $h -match '&lt;script&gt;alert\(1\)&lt;/script&gt;')
        Check 'O2 a value with a quote and onmouseover never reaches an attribute' ($h -notmatch 'onmouseover="y' -and $h -notmatch 'class="[^"]*onmouseover')
        Check 'O3 a status that is not in the class map gets no class, whatever it holds' ($h -notmatch 'st-x"' -and (Count $h 'class="st-') -eq 3)
        Check 'O4 a javascript: URL is not a link' ($h -notmatch 'href="javascript')
        Check 'O5 an http:// URL is not a link' ($h -notmatch 'href="http://')
        Check 'O6 an https URL from data (raw) is a link' ($h -match 'href="https://contoso\.example/a\?x=1"')
        Check 'O7 a placeholder is URL-escaped inside the link' ($h -match 'href="https://contoso\.example/g/%3Cscript%3Ealert%281%29%3C%2Fscript%3E"')
        Check 'O8 every link is https' (@([regex]::Matches($h, 'href="([^"]*)"') | Where-Object { $_.Groups[1].Value -notmatch '^https://' }).Count -eq 0)
        Check 'O9 class from the class map: valid kept, an invalid class in the map dropped' ($h -match 'class="cell-critical"' -and $h -notmatch 'bad class')
        Check 'O10 a $0 in a value stays' ($h -match 'x \{\{#if X\}\}hi\{\{/if\}\} \{\{NOTE\}\} \$0')
        Check 'O11 hostile link template result refused (quote in the URL)' ($null -eq (Get-MggLinkUrl '{u|raw}' @{ u = 'https://a.example/x"onclick="y' } $false))
        Check 'O12 mailto only when allowed' ($null -eq (Get-MggLinkUrl 'mailto:{m}' @{ m = 'a@contoso.com' } $false) -and (Get-MggLinkUrl 'mailto:{m|raw}' @{ m = 'a@contoso.com' } $true) -eq 'mailto:a@contoso.com')
        Check 'O13 user info in the host is refused' ($null -eq (Get-MggLinkUrl '{u|raw}' @{ u = 'https://evil@contoso.example/' } $false))
        Check 'O14 numbers: number, decimal, percent, date; a text that does not fit its format stays' (
            ((New-MggSection -Section @{ id = 'n'; resultSet = 'f'; columns = @(@{ field = 'V'; format = 'number' }, @{ field = 'W'; format = 'decimal' }, @{ field = 'X'; format = 'percent' }, @{ field = 'Y'; format = 'date' }, @{ field = 'Z'; format = 'number' }) } -Rows @([pscustomobject]@{ V = 1234567.4; W = 2; X = 0.256; Y = '2026-02-27T10:00:00Z'; Z = 'n/a' }) -AttachIfOver 20 -AllowMailto $false).Html) -match '<td>1,234,567</td><td>2\.00</td><td>25\.6%</td><td>2026-02-27</td><td>n/a</td>')
        Check 'O15 maxLength cuts with ...' ((New-MggSection -Section @{ id = 'n'; resultSet = 'f'; columns = @(@{ field = 'V'; maxLength = 10 }) } -Rows @([pscustomobject]@{ V = 'abcdefghijklmnop' }) -AttachIfOver 20 -AllowMailto $false).Html -match '<td>abcdefg\.\.\.</td>')
        $ok = @('*.example.com'); $u = { param($tpl, $row, $list) Get-MggLinkUrl $tpl $row $false $list }
        Check 'O16 a host that comes from data: allowed host is a link (case-insensitive)' ((& $u '{u|raw}' @{ u = 'https://A.Example.COM/x' } $ok) -eq 'https://A.Example.COM/x' -and (& $u 'https://{h}/x' @{ h = 'ok.example.com' } $ok) -eq 'https://ok.example.com/x')
        Check 'O17 a host that comes from data: another host is plain text' ($null -eq (& $u '{u|raw}' @{ u = 'https://evil.test/' } $ok) -and $null -eq (& $u 'https://{h}/x' @{ h = 'evil.test' } $ok))
        Check 'O18 *.example.com does not match evil-example.com, nor example.com itself' ($null -eq (& $u '{u|raw}' @{ u = 'https://evil-example.com/' } $ok) -and $null -eq (& $u '{u|raw}' @{ u = 'https://example.com/' } $ok) -and $null -eq (& $u '{u|raw}' @{ u = 'https://example.com.evil.test/' } $ok))
        Check 'O19 the user-info trick https://allowed.example@evil.test/ is rejected, with an exact entry too' ($null -eq (& $u '{u|raw}' @{ u = 'https://allowed.example@evil.test/' } @('allowed.example')) -and (& $u '{u|raw}' @{ u = 'https://allowed.example/p' } @('allowed.example')) -eq 'https://allowed.example/p')
        Check 'O20 no allowedLinkHosts: a data-driven host is plain text' ($null -eq (& $u '{u|raw}' @{ u = 'https://a.example.com/x' } @()) -and $null -eq (& $u '{u|raw}' @{ u = 'https://a.example.com/x' } $null))
        Check 'O21 a fixed literal host is unaffected by the list' ((& $u 'https://contoso.example/g/{n}' @{ n = 'a b' } @()) -eq 'https://contoso.example/g/a%20b')
        Check 'O22 in a section: without the list the {Url|raw} column is plain text, with it a link' ((New-MggSection -Section $s -Rows $rows -AttachIfOver 20 -AllowMailto $false).Html -notmatch 'href="https://contoso\.example/a\?x=1"')
        # C: row classes only from the map
        $rc = @{ id = 'r'; resultSet = 'f'; maxRows = 50; rowClass = @{ field = 'Status'; map = @{ Critical = 'row-critical'; Warning = 'row-warning' } }; columns = @(@{ field = 'GroupName' }) }
        $hr = (New-MggSection -Section $rc -Rows $rows -AttachIfOver 20 -AllowMailto $false).Html
        Check 'C1 mapped status gets its class' ((Count $hr '<tr class="row-critical">') -eq 2 -and (Count $hr '<tr class="row-warning">') -eq 1)
        Check 'C2 an unmapped status gets no class (plain <tr>), and no data value is in a class' ((Count $hr '<tr>') -eq 3 -and $hr -notmatch 'Weird' -and $hr -notmatch 'onmouseover')
        Check 'C3 every theme ships the six status classes' ((@('light', 'dark', 'unicorn') | Where-Object { $css = [IO.File]::ReadAllText((Join-Path $root "notify\themes\$_.css")); @('row-critical', 'row-warning', 'row-ok', 'cell-critical', 'cell-warning', 'cell-ok') | Where-Object { $css -notmatch [regex]::Escape(".$_") } }).Count -eq 0)
    }

    # ---------------------------------------------------------------- A, D: scalars, where
    Section 'sections' {
        Save-Json 'a.json' (New-Def @{ tiers = @{ all = @{ to = @('team@contoso.com', 'TEAM@contoso.com'); subject = 'All {{SEC_MAIN_COUNT}} {{TOTAL}}' } } })
        $r = Run 'a'
        $m = $global:Sent[0]
        Check 'A1 one mail to the fixed recipients, de-duplicated without regard to case' ($global:Sent.Count -eq 1 -and $m.To.Count -eq 1)
        Check 'A2 scalar token in the subject and the body' ($m.Subject -ceq 'All 5 5' -and $m.Html -match 'total 5 as of')
        Check 'A3 {{DATE}} is the run date as dd MMM yyyy' ($m.Html -match 'on 04 Mar 2026')
        Check 'A4 {{AS_OF}} comes from asOfField of the first result set' ($m.Html -match 'as of 27 Feb 2026')
        # aggregates in a template
        [IO.File]::WriteAllText((Join-Path $nd 'templates\agg.html'), '<html><body>{{SEC_MAIN_MAXPRIO}}|{{SEC_MAIN_SUMPRIO}}|{{SEC_MAIN_FIRST}}|{{SEC_MAIN_N}}|{{SEC_MAIN_MINPRIO}}|{{SEC_MAIN_COUNT}}</body></html>')
        Save-Json 'agg.json' (New-Def @{ bodyTemplate = 'templates\agg.html'; scalars = $null; asOfField = $null; tokens = @{} })
        $null = Run 'agg'
        Check 'A5 aggregates: max 3, sum 10, first Alpha, count 5, min 1, rows 5' ($global:Sent[0].Html -match '3\|10\|Alpha\|5\|1\|5')
        Check 'A6 a scalar of a missing column is an empty string' ($m.Html -notmatch '\{\{ONLYGONE\}\}')
        Check 'A7 the footer says how many rows are not shown (no attachment yet: 5 rows, attachIfOver 20)' ($m.Html -match '3 more rows not shown' -and $m.Att.Count -eq 0)
        # scalars from an empty set: empty tokens, unless/if
        Save-Json 'a2.json' (New-Def @{ scalars = @{ resultSet = 'none'; fields = @(@{ token = 'TOTAL'; field = 'Total' }) }; resultSets = [ordered]@{ f = @{ view = 'Demo_Finding' }; none = @{ view = 'Demo_Nothing' } }; asOfField = 'AsOf'; bodyTemplate = 'templates\t.html' })
        $null = Run 'a2'
        Check 'A8 empty one-row set: tokens are empty, {{#unless}} shows, as-of falls back to the run date' ($global:Sent[0].Html -match 'no total' -and $global:Sent[0].Html -notmatch 'as of 27')
        <#a3 (New-Def @{ resultSets = [ordered]@{ f = @{ view = 'Demo_Finding'; orderBy = @('GroupName') }; sum = @{ view = 'Demo_Summary' } }; asOfField = 'Url'; scalars = $null })
        $null = Run 'a3'
        a3#>
        # D: one view, several sections with where (value and list)
        $two = @(@{ id = 'crit'; resultSet = 'f'; where = @{ Status = 'Critical' }; heading = 'C'; columns = @(@{ field = 'GroupName' }) },
                 @{ id = 'both'; resultSet = 'f'; where = @{ Status = @('Critical', 'warning') }; heading = 'B'; columns = @(@{ field = 'GroupName' }) },
                 @{ id = 'two'; resultSet = 'f'; where = @{ Rule = 'NOOWNER'; Department = 'Sales' }; heading = 'T'; columns = @(@{ field = 'GroupName' }) })
        [IO.File]::WriteAllText((Join-Path $nd 'templates\cnt.html'), '<html><body>{{SEC_CRIT_COUNT}}/{{SEC_BOTH_COUNT}}/{{SEC_TWO_COUNT}}</body></html>')
        Save-Json 'd.json' (New-Def @{ sections = $two; bodyTemplate = 'templates\cnt.html'; scalars = $null; asOfField = $null; tokens = @{}; tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's' } } })
        $null = Run 'd'
        Check 'D1 sections filter one result set: value, list (case-insensitive), two columns' ($global:Sent[0].Html -match '2/3/1')
    }

    # ---------------------------------------------------------------- the tiers
    Section 'tiers' {
        Save-Json 'tiers.json' (New-Def @{ tiers = [ordered]@{ all = @{ to = 'team@contoso.com'; subject = 'All' }; scope = $tierScope; owner = $tierOwner } })
        $r = Run 'tiers'
        $all = Tier $r 'all'; $sc = Tier $r 'scope'; $ow = Tier $r 'owner'
        Check 'U1 tier all: one mail' ($all.Sent -eq 1 -and $all.Planned -eq 1)
        Check 'U2 tier scope: Sales is sent; Finance (unmapped) and Ops (invalid address) are skipped, not failed' ($sc.Sent -eq 1 -and $sc.Skipped -eq 2 -and $sc.Failed -eq 0)
        Check 'U3 tier owner: three owners sent, "not-an-address" skipped' ($ow.Sent -eq 3 -and $ow.Skipped -eq 1)
        Check 'U4 independence: Finance has no scope mapping, yet its owner eve@ still got her tier 3 mail' (@($global:Sent | Where-Object { $_.To -contains 'eve@contoso.com' }).Count -eq 1)
        $ada = $global:Sent | Where-Object { $_.Subject -like 'Owner ada@*' -or $_.Subject -like 'Owner ADA@*' }
        Check 'U5 toFields: distinct addresses of all listed columns and all rows of the group, case-insensitive' ($ada.To.Count -eq 2 -and $ada.To -contains 'bob@contoso.com' -and $ada.To -contains 'ada@contoso.com')
        $eve = $global:Sent | Where-Object { $_.To -contains 'eve@contoso.com' }
        Check 'U6 eve gets her deputy column too (ada@), and no cc as Finance is unmapped' ($eve.To.Count -eq 2 -and $eve.Cc.Count -eq 0)
        Check 'U7 ada: cc is the scope recipients, de-duplicated, not repeating a To address' ($ada.Cc.Count -eq 1 -and $ada.Cc[0] -eq 'sales-ops@contoso.com')
        Check 'U8 the greeting name comes from nameField' ($ada.Html -match 'Dear Ada,' -and $eve.Html -match 'Dear Eve,')
        Check 'U9 a log line per tier with counts' (@($global:Lines | Where-Object { $_ -match 'tier=scope .*skipped=2' }).Count -eq 1)
        $r = Run 'tiers' @{ Tier = 'owner' }
        Check 'U10 -Tier selects: only owner mails' ($r.Tiers.Count -eq 1 -and $global:Sent.Count -eq 3)
        $r = Run 'tiers' @{ Tier = 'scope'; Scope = 'sales' }
        Check 'U11 -Scope narrows the scope tier (case-insensitive)' ($global:Sent.Count -eq 1 -and $global:Sent[0].Subject -like 'Scope Sales*')
        $r = Run 'tiers' @{ Tier = 'owner'; Scope = 'Finance' }
        Check 'U12 -Scope narrows the owner tier through ccScopeColumn' ($global:Sent.Count -eq 1 -and $global:Sent[0].To -contains 'eve@contoso.com')
        Check 'U13 an unknown -Tier is refused' (Throws { Run 'tiers' @{ Tier = 'x' } } "*unknown*")
        $null = Invoke-MggNonQuery -Store $store -Sql "CREATE VIEW Demo_Unscoped AS SELECT 'Sales' AS Department, 'a1@contoso.com' AS OwnerMail, 'g1' AS GroupName UNION ALL SELECT '', 'a2@contoso.com', 'g2' UNION ALL SELECT NULL, 'a3@contoso.com', 'g3' UNION ALL SELECT '  ', 'a4@contoso.com', 'g4'"
        Save-Json 'uns.json' (New-Def @{ resultSets = @{ u = @{ view = 'Demo_Unscoped' } }; scalars = $null; asOfField = $null; tokens = @{}
            sections = @(@{ id = 'main'; resultSet = 'u'; heading = 'G'; columns = @(@{ field = 'GroupName' }) })
            tiers = [ordered]@{ scope = $tierScope; owner = @{ groupBy = 'OwnerMail'; toFields = @('OwnerMail'); subject = 'Owner {{OWNER}}' } } })
        $r = Run 'uns'
        $sc = Tier $r 'scope'; $ow = Tier $r 'owner'
        Check 'U18 rows with a blank scope: one bucket, no scope mail, not a skip, not a failure' ($sc.Sent -eq 1 -and $sc.Skipped -eq 0 -and $sc.Failed -eq 0 -and $sc.Unscoped -eq 3)
        Check 'U19 they still flow to tier owner (four owners, four mails)' ($ow.Sent -eq 4 -and $ow.Unscoped -eq 0)
        Check 'U20 the tier summary says unscoped="3 rows"; the owner line has none' (@($global:Lines | Where-Object { $_ -match 'tier=scope .*unscoped=3 rows' }).Count -eq 1 -and @($global:Lines | Where-Object { $_ -match 'tier=owner .*unscoped=\d' }).Count -eq 0)
        $r = Run 'uns' @{ WhatIf = $true; Sender = $null; OutboxDir = (Join-Path $tmp 'never2') }
        Check 'U21 -WhatIf reports the same unscoped count' ((Tier $r 'scope').Unscoped -eq 3 -and @($global:Lines | Where-Object { $_ -match 'whatIf=true .*unscoped=3 rows' }).Count -eq 1)
        # any result set
        Save-Json 'any.json' (New-Def @{ resultSets = [ordered]@{ e = @{ view = 'Demo_Nothing' }; f = @{ view = 'Demo_Finding' } }
            sections = @(@{ id = 's1'; resultSet = 'e'; columns = @(@{ field = 'A' }) }, @{ id = 's2'; resultSet = 'f'; columns = @(@{ field = 'GroupName' }) }); scalars = $null; asOfField = $null; tokens = @{}
            tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's' } } })
        $r = Run 'any'
        Check 'U14 rows in ANY result set (the first is empty): the mail goes' ($global:Sent.Count -eq 1)
        Save-Json 'none.json' (New-Def @{ resultSets = @{ e = @{ view = 'Demo_Nothing' } }; sections = @(@{ id = 's1'; resultSet = 'e'; emptyText = 'Nothing at all.'; columns = @(@{ field = 'A' }) }); scalars = $null; asOfField = $null; tokens = @{}; tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's' } } })
        $r = Run 'none'
        Check 'U15 no rows in any set: nothing to send' ($global:Sent.Count -eq 0 -and $r.NothingToSend)
        Save-Json 'none2.json' (New-Def @{ sendIfEmpty = $true; resultSets = @{ e = @{ view = 'Demo_Nothing' } }; sections = @(@{ id = 's1'; resultSet = 'e'; emptyText = 'Nothing at all.'; columns = @(@{ field = 'A' }) }); scalars = $null; asOfField = $null; tokens = @{}; tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's' } } })
        $r = Run 'none2'
        Check 'U16 sendIfEmpty: the mail goes with the empty text' ($global:Sent.Count -eq 1 -and $global:Sent[0].Html -match 'Nothing at all\.')
        # a scalar-only set does not count as rows
        Save-Json 'scal.json' (New-Def @{ resultSets = [ordered]@{ s = @{ view = 'Demo_Summary' }; e = @{ view = 'Demo_Nothing' } }; scalars = @{ resultSet = 's'; fields = @(@{ token = 'TOTAL'; field = 'Total' }) }
            sections = @(@{ id = 's1'; resultSet = 'e'; columns = @(@{ field = 'A' }) }); asOfField = $null; tokens = @{}; tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's' } } })
        $null = Run 'scal'
        Check 'U17 a set that only feeds scalars (one summary row) does not make a mail' ($global:Sent.Count -eq 0)
    }

    # ---------------------------------------------------------------- attachments
    Section 'attachments' {
        $secMany = @{ id = 'm'; resultSet = 'm'; heading = 'Many'; maxRows = 5; columns = @(@{ field = 'N' }, @{ field = 'Name' }) }
        $defMany = { param($over) $o = @{ resultSets = @{ m = @{ view = 'Demo_Many' } }; sections = @($secMany); scalars = $null; asOfField = $null; tokens = @{}; tiers = @{ all = @{ to = 'team@contoso.com'; subject = 'Many {{SEC_M_COUNT}}' } } }; foreach ($k in $over.Keys) { $o[$k] = $over[$k] }; New-Def $o }
        $before = @(Get-ChildItem ([IO.Path]::GetTempPath()) -Directory -Filter 'mgg-notify-*' | Where-Object { $_.Name -notlike 'mgg-notify-test-*' }).Count
        Save-Json 'many.json' (& $defMany @{})
        $null = Run 'many'
        $m = $global:Sent[0]
        Check 'F1 30 rows over the threshold (default 20): one CSV attached' ($m.Att.Count -eq 1 -and $m.Att[0].Name -match '^many-20260304\.csv$')
        Check 'F2 the footer says "25 more rows in the attachment"' ($m.Html -match '25 more rows in the attachment')
        Check 'F3 CSV: UTF-8 BOM, header from the section columns, 30 rows, CRLF' ($m.Att[0].Bytes[0] -eq 0xEF -and $m.Att[0].Bytes[1] -eq 0xBB -and $m.Att[0].Bytes[2] -eq 0xBF -and $m.Att[0].Text.TrimStart([char]0xFEFF).StartsWith("N,Name`r`n1,row 1`r`n") -and (Count $m.Att[0].Text "`r`n") -eq 31)
        Check 'F4 the temp attachment file is gone after the run' (($global:AttPaths | Where-Object { Test-Path -LiteralPath $_ }).Count -eq 0 -and @($global:AttPaths | ForEach-Object { Split-Path $_ } | Select-Object -Unique | Where-Object { Test-Path -LiteralPath $_ }).Count -eq 0)
        Save-Json 'many2.json' (& $defMany @{ attachIfOver = 30 })
        $null = Run 'many2'
        Check 'F5 exactly at the threshold: no attachment, "not shown" footer' ($global:Sent[0].Att.Count -eq 0 -and $global:Sent[0].Html -match '25 more rows not shown')
        $s2 = $secMany.Clone(); $s2['attachmentColumns'] = @('Name'); $s2['attachIfOver'] = 3
        Save-Json 'many3.json' (& $defMany @{ sections = @($s2) })
        $null = Run 'many3'
        Check 'F6 attachmentColumns and a section threshold are honoured' ($global:Sent[0].Att[0].Text.TrimStart([char]0xFEFF).StartsWith("Name`r`nrow 1`r`n"))
        $s3 = $secMany.Clone(); $s3.Remove('columns')
        Save-Json 'many4.json' (& $defMany @{ sections = @($s3) })
        $null = Run 'many4'
        Check 'F7 no columns at all: every column of the rows' ($global:Sent[0].Att[0].Text.TrimStart([char]0xFEFF).StartsWith('N,Name,Department,OwnerMail,Status'))
        $after = @(Get-ChildItem ([IO.Path]::GetTempPath()) -Directory -Filter 'mgg-notify-*' | Where-Object { $_.Name -notlike 'mgg-notify-test-*' }).Count
        Check 'F8 no per-run temp folder is left behind' ($after -eq $before)
        # CSV cells
        $rows = @(Get-MggViewRows -Store $store -View Demo_Formula)
        $p = Join-Path $tmp 'f.csv'
        Write-MggCsv -Path $p -Columns @('A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J') -Rows $rows
        $txt = [IO.File]::ReadAllText($p).TrimStart([char]0xFEFF)
        $line = ($txt -split "`r`n")[1]
        Check 'F9 formula injection: = + - @ get a leading apostrophe' ($line.StartsWith("'=1+1,'+x,'-x,'@x,"))
        Check 'F10 RFC 4180: comma and quote quoted, quote doubled, number not touched, newline quoted, padding quoted' ($txt -match '"a,b","say ""hi""",-5,ok,"line1\r?\nline2"," pad "')
        Check 'F11 tab and CR starts are guarded; an empty cell is empty' ((ConvertTo-MggCsvCell "`tx") -ceq "'`tx" -and (ConvertTo-MggCsvCell "`rx").StartsWith("`"'") -and (ConvertTo-MggCsvCell $null) -ceq '')
    }

    # ---------------------------------------------------------------- test recipient, limits, senders
    Section 'delivery' {
        Save-Json 'tiers2.json' (New-Def @{ tiers = [ordered]@{ all = @{ to = 'team@contoso.com'; subject = 'All' }; owner = $tierOwner } })
        $r = Run 'tiers2' @{ TestRecipient = @('qa@contoso.com', 'QA@contoso.com') }
        Check 'R1 every mail goes to the test recipient only (once), no cc' (@($global:Sent | Where-Object { $_.To.Count -ne 1 -or $_.To[0] -ne 'qa@contoso.com' -or $_.Cc.Count }).Count -eq 0 -and $global:Sent.Count -eq 4)
        $ada = $global:Sent | Where-Object { $_.Subject -like 'Owner ada*' -or $_.Subject -like 'Owner ADA*' }
        Check 'R2 the banner names the original recipients' ($ada.Html -match 'would have gone to: [^<]*bob@contoso\.com' -and $ada.Html -match 'cc: sales-ops@contoso\.com')
        Check 'R3 no banner without a test recipient' ((Run 'tiers2' @{ Tier = 'all' }) -and $global:Sent[0].Html -notmatch 'mgg-banner"')
        Check 'R4 a bad -TestRecipient is refused' (Throws { Run 'tiers2' @{ TestRecipient = 'nope' } } '*valid addresses*')
        Check 'R5 -Tier all and a log line without full addresses' (@($global:Lines | Where-Object { $_ -match '[A-Za-z0-9._]{2,}@contoso' }).Count -eq 0)
        $null = Run 'tiers2' @{ TestRecipient = 'qa@contoso.com'; Tier = 'all' }
        Check 'R6 the log masks the test recipient as q***@contoso.com' (@($global:Lines | Where-Object { $_ -match 'testRecipient=q\*\*\*@contoso\.com' }).Count -eq 1)
        Check 'R7 Hide-MggAddress masks every address in a text' ((Hide-MggAddress 'x ada@contoso.com, bob.b@contoso.com y') -ceq 'x a***@contoso.com, b***@contoso.com y')
        # WhatIf
        $r = Run 'tiers2' @{ WhatIf = $true; Sender = $null; OutboxDir = (Join-Path $tmp 'never') }
        Check 'R8 -WhatIf: counts per tier, nothing written, nothing sent' ($r.WhatIf -and (Tier $r 'owner').Sent -eq 3 -and -not (Test-Path (Join-Path $tmp 'never')) -and $global:Sent.Count -eq 0)
        # the cap
        Check 'R9 notify.maxMailsPerRun: a run over the cap sends nothing and says the count' ((Throws { Run 'tiers2' @{ Settings = @{ maxMailsPerRun = 3 } } } '*would send 4 mails*maxMailsPerRun is 3*') -and $global:Sent.Count -eq 0)
        Check 'R10 the cap is equal-ok' ((Run 'tiers2' @{ Settings = @{ maxMailsPerRun = 4 } }) -and $global:Sent.Count -eq 4)
        # the cap limits DELIVERY (a sender); building to the outbox or -WhatIf without a sender sends nothing, so it reports the count and goes on (README: the demo's first command)
        $ob = Join-Path $tmp 'outbox-over'
        $ro = Run 'tiers2' @{ Settings = @{ maxMailsPerRun = 3 }; Sender = $null; OutboxDir = $ob }
        Check 'R9b outbox build over the cap proceeds: 4 mails built as files, the result says it is over the delivery limit' ($ro.OverDeliveryLimit -and (Tier $ro 'owner').Sent -eq 3 -and @(Get-ChildItem -LiteralPath $ob -Recurse -Filter *.json -File).Count -eq 4 -and @($global:Lines | Where-Object { $_ -match 'over-delivery-limit .*mails=4 limit=3' }).Count -eq 1) ((@($global:Lines) -join ' | '))
        $rw = Run 'tiers2' @{ Settings = @{ maxMailsPerRun = 3 }; WhatIf = $true; Sender = $null; OutboxDir = (Join-Path $tmp 'never2') }
        Check 'R9c -WhatIf without a sender over the cap proceeds, writes nothing' ($rw.OverDeliveryLimit -and (Tier $rw 'owner').Sent -eq 3 -and -not (Test-Path (Join-Path $tmp 'never2')))
        Check 'R9d NC -WhatIf WITH a sender (a delivery) over the cap is still refused, before the first mail' ((Throws { Run 'tiers2' @{ Settings = @{ maxMailsPerRun = 3 }; WhatIf = $true } } '*would send 4 mails*maxMailsPerRun is 3*') -and $global:Sent.Count -eq 0)
        # wording: the outbox is built, never sent; "sent" is for a real delivery
        $null = Run 'tiers2' @{ Settings = @{ maxMailsPerRun = 3 }; Sender = $null; OutboxDir = (Join-Path $tmp 'outbox-w') }
        $tl = @($global:Lines | Where-Object { $_ -match '^\w+ notify .*tier=' })
        Check 'R9e outbox tier log lines say built=, never sent=' ($tl.Count -ge 1 -and @($tl | Where-Object { $_ -match ' built=\d+' -and $_ -notmatch ' sent=' }).Count -eq $tl.Count) ($tl -join ' | ')
        $null = Run 'tiers2'
        $tl2 = @($global:Lines | Where-Object { $_ -match '^\w+ notify .*tier=' })
        Check 'R9f NC a delivery (a sender) still says sent=, never built=' ($tl2.Count -ge 1 -and @($tl2 | Where-Object { $_ -match ' sent=\d+' -and $_ -notmatch ' built=' }).Count -eq $tl2.Count) ($tl2 -join ' | ')
        Check 'R14 config: unknown notify key (allowSend is gone) and wrong type refused, default cap 200' ((Throws { Resolve-MggNotifySettings @{ allowSend = $true } } '*unknown key*') -and (Throws { Resolve-MggNotifySettings @{ maxMailsPerRun = 'x' } } '*maxMailsPerRun*') -and (Resolve-MggNotifySettings $null).maxMailsPerRun -eq 200)
        # a failing sender: counted failed, other mails still go, the message is masked
        $bad = { param($To, $Cc, $Subject, $Html, $Att, $Info) if ($To -contains 'cy@contoso.com') { throw 'refused for cy@contoso.com' }; $global:Sent.Add(@{ To = $To }) }
        $r = Run 'tiers2' @{ Sender = $bad; Tier = 'owner' }
        Check 'R15 one failing mail: failed 1, the others sent; the log line masks the address' ((Tier $r 'owner').Failed -eq 1 -and (Tier $r 'owner').Sent -eq 2 -and @($global:Lines | Where-Object { $_ -match 'refused for c\*\*\*@contoso\.com' }).Count -eq 1 -and @($global:Lines | Where-Object { $_ -match 'cy@contoso' }).Count -eq 0)
        # outbox
        $ob = Join-Path $tmp 'outbox'
        $r = Run 'many' @{ Sender = $null; OutboxDir = $ob }
        $files = @(Get-ChildItem $ob -File | Select-Object -ExpandProperty Name)
        Check 'R16 outbox: html, json and the CSV copy written' ($files -contains '001-many.html' -and $files -contains '001-many.json' -and @($files | Where-Object { $_ -like '001-many.*.csv' }).Count -eq 1) ($files -join ',')
        $j = [IO.File]::ReadAllText((Join-Path $ob '001-many.json')) | ConvertFrom-Json
        Check 'R17 the json: to, cc, subject, attachment names, row count' (@($j.to) -contains 'team@contoso.com' -and $j.subject -eq 'Many 30' -and @($j.attachments).Count -eq 1 -and $j.rows -eq 30 -and @($j.cc).Count -eq 0)
        $null = Run 'many' @{ Sender = $null; OutboxDir = $ob }
        Check 'R18 a second run does not overwrite: numbering goes on' ((Test-Path (Join-Path $ob '002-many.html')) -and (Test-Path (Join-Path $ob '001-many.html')))
        Check 'R19 the per-run temp folder of the outbox run is gone' (@(Get-ChildItem ([IO.Path]::GetTempPath()) -Directory -Filter 'mgg-notify-*' | Where-Object { $_.Name -notlike 'mgg-notify-test-*' }).Count -eq 0)
    }

    # ---------------------------------------------------------------- the definition: validation
    Section 'validation' {
        $bad = [ordered]@{
            colour = 'red'; sender = 'pigeon'; allowedLinkHosts = @('not a host')
            resultSets = @{ a = @{ view = 'Demo_Finding'; extra = 1 }; 'b c' = @{ view = 'x' } }
            sections = @(@{ id = 's1'; resultSet = 'missing'; columns = @(@{ field = 'A'; format = 'roman'; link = 'ftp://x/{A}'; cssClass = 'a b'; cssClassField = 'A'; cssClassPrefix = 'x' }) },
                         @{ id = 's1'; resultSet = 'a'; aggregates = @(@{ name = 'n'; op = 'median'; field = 'A' }); rowClass = @{ field = 'X'; map = @{ a = 'bad class' } }; where = @{ A = @{ x = 1 } } })
            tiers = @{ scope = @{ subject = 's' }; owner = @{ subject = 's'; groupBy = 'A' }; weekly = @{} }
            bodyTemplate = 'templates\nope.html'; tokens = @{ lower = 'x'; THEME_CSS = 'x' }
            scalars = @{ resultSet = 'zzz'; fields = @(@{ token = 'bad'; field = 'A'; format = 'q' }) }
        }
        Save-Json 'bad.json' $bad
        $d = [IO.File]::ReadAllText((Join-Path $nd 'bad.json')) | ConvertFrom-Json -AsHashtable
        $faults = @(Test-MggNotifyDefinition -Definition $d -NotifyDir $nd)
        Check 'D1 many faults, all at once, one message each' ($faults.Count -ge 20) "$($faults.Count)"
        foreach ($pair in @(@('unknown top key', "unknown key 'colour'"), @('sender key is gone', "unknown key 'sender'"), @('bad allowed host', 'is not a host name'), @('unknown result set key', 'resultSets.a has an unknown key'), @('bad result set name', "'b c' is not a name"),
                            @('section points to missing set', "missing result set 'missing'"), @('unknown format', "format 'roman' is unknown"), @('bad link', 'link must start with'), @('cssClassField is an unknown column key', "has an unknown key 'cssClassField'"), @('bad class', 'cssClass must match'),
                            @('duplicate id', "'s1' is used twice"), @('unknown op', "op 'median'"), @('bad rowClass class', 'rowClass.map'), @('where not flat', 'flat list'),
                            @('scope without column', 'scopeColumn is needed'), @('owner without toFields', 'toFields needs'), @('unknown tier', "'weekly' is not a tier"),
                            @('missing template', 'does not exist'), @('lower-case token', "'lower' is not a token name"), @('reserved token', 'built-in token'),
                            @('scalars missing set', "missing result set 'zzz'"), @('scalars bad token', 'token must be a token name'))) {
            Check "D2 fault listed: $($pair[0])" (@($faults | Where-Object { $_ -like "*$($pair[1])*" }).Count -ge 1) ($faults -join ' / ')
        }
        # template faults
        [IO.File]::WriteAllText((Join-Path $nd 'templates\badtpl.html'), '<html><body>{{#if TOTAL}}{{#if TOTAL}}x{{/if}}{{/if}} {{NOSUCH}} {{#if GHOST}}y{{/if}}{{BODY_SECTIONS}}</body></html>')
        Save-Json 'badtpl.json' (New-Def @{ bodyTemplate = 'templates\badtpl.html'; tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's {{BODY_SECTIONS}} {{WHO}}' } } })
        $f2 = @(Get-MggNotification -NotifyDir $nd -Name 'badtpl')[0].Faults
        Check 'D3 template: nested block, unknown token, unknown token in a block, HTML token in a subject, all reported' (@($f2 | Where-Object { $_ -like '*nested*' }).Count -eq 1 -and @($f2 | Where-Object { $_ -like '*NOSUCH*' }).Count -eq 1 -and @($f2 | Where-Object { $_ -like '*GHOST*' }).Count -eq 1 -and @($f2 | Where-Object { $_ -like '*subject uses unknown*' }).Count -eq 1) ($f2 -join ' / ')
        Check 'D4 a path outside the notify folder is refused' (@((Test-MggNotifyDefinition -Definition (New-Def @{ bodyTemplate = '..\x.html' }) -NotifyDir $nd) | Where-Object { $_ -like '*inside the notify folder*' }).Count -eq 1)
        $fd1 = @(Test-MggNotifyDefinition -Definition (New-Def @{ tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's' } }; allowedLinkHosts = $null; sections = @(@{ id = 'x'; resultSet = 'f'; columns = @(@{ field = 'Url'; link = '{Url|raw}' }) }) }) -NotifyDir $nd)
        $fd2 = @(Test-MggNotifyDefinition -Definition (New-Def @{ tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's' } }; allowedLinkHosts = $null; sections = @(@{ id = 'x'; resultSet = 'f'; columns = @(@{ field = 'Url'; link = 'https://{Host}/x' }) }) }) -NotifyDir $nd)
        $fd3 = @(Test-MggNotifyDefinition -Definition (New-Def @{ tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's' } }; allowedLinkHosts = @('*.example.com'); sections = @(@{ id = 'x'; resultSet = 'f'; columns = @(@{ field = 'Url'; link = '{Url|raw}' }, @{ field = 'N'; link = 'https://contoso.example/{N}' }) }) }) -NotifyDir $nd)
        $fd4 = @(Test-MggNotifyDefinition -Definition (New-Def @{ tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's' } }; allowedLinkHosts = $null; sections = @(@{ id = 'x'; resultSet = 'f'; columns = @(@{ field = 'N'; link = 'https://contoso.example/{N}' }) }) }) -NotifyDir $nd)
        Check 'D4b a link whose host comes from data needs a non-empty allowedLinkHosts (both forms); a literal host does not' (@($fd1 | Where-Object { $_ -like '*needs a non-empty allowedLinkHosts*' }).Count -eq 1 -and @($fd2 | Where-Object { $_ -like '*needs a non-empty allowedLinkHosts*' }).Count -eq 1 -and $fd3.Count -eq 0 -and $fd4.Count -eq 0) (($fd1 + $fd2 + $fd3 + $fd4) -join ' / ')
        Check 'D4c cssClassField / cssClassPrefix on a column are rejected as unknown keys' (@(Test-MggNotifyDefinition -Definition (New-Def @{ tiers = @{ all = @{ to = 'team@contoso.com'; subject = 's' } }; sections = @(@{ id = 'x'; resultSet = 'f'; columns = @(@{ field = 'Status'; cssClassField = 'Status' }) }) }) -NotifyDir $nd) | Where-Object { $_ -like "*unknown key 'cssClassField'*" }).Count -eq 1
        Check 'D5 a tier without any recipient and an invalid address' (@((Test-MggNotifyDefinition -Definition (New-Def @{ tiers = @{ all = @{ to = @('x@@y', 'ok@contoso.com'); subject = 's' } } }) -NotifyDir $nd) | Where-Object { $_ -like '*invalid address*' }).Count -eq 1)
        Check 'D6 Invoke refuses an invalid definition before any query, listing the faults' (Throws { Run 'bad' } "*fault(s):*unknown key 'colour'*")
        [IO.File]::WriteAllText((Join-Path $nd 'templates\ghost.html'), '<html><body>{{BODY_SECTIONS}}{{GHOST}}</body></html>')
        Save-Json 'strict.json' (New-Def @{ bodyTemplate = 'templates\ghost.html'; scalars = $null; asOfField = $null; tokens = @{} })
        Check 'D7 strict (default): an unknown token in the template is a fault that names it, before any query' (Throws { Run 'strict' } '*unknown token(s): GHOST*')
        Save-Json 'lax.json' (New-Def @{ strictTokens = $false; bodyTemplate = 'templates\ghost.html'; scalars = $null; asOfField = $null; tokens = @{} })
        $null = Run 'lax'
        Check 'D7 NC strictTokens false: the mail goes and the token stays as written' ($global:Sent.Count -eq 1 -and $global:Sent[0].Html -match '\{\{GHOST\}\}')
        Save-Json 'good.json' (New-Def @{})
        $list = @(Get-MggNotification -NotifyDir $nd)
        Check 'D8 Get-MggNotification: a valid and an invalid definition with their state' (@($list | Where-Object { $_.Name -eq 'good' -and $_.Valid -and $_.Tiers -contains 'all' }).Count -eq 1 -and @($list | Where-Object { $_.Name -eq 'bad' -and -not $_.Valid -and $_.Faults.Count -ge 20 }).Count -eq 1 -and @($list | Where-Object Name -eq 'recipients').Count -eq 0)
        [IO.File]::WriteAllText((Join-Path $nd 'broken.json'), '{ not json')
        Check 'D9 broken JSON is one fault, not a crash' (@((Get-MggNotification -NotifyDir $nd -Name 'broken')[0].Faults).Count -eq 1)
        Check 'D10 a disabled definition sends nothing' (&{ Save-Json 'off.json' (New-Def @{ enabled = $false }); $o = Run 'off'; $o.Disabled -and $global:Sent.Count -eq 0 })
        # strict at render time: a template token the definition does not know can only be reached when validation is off; the engine still refuses
        [IO.File]::WriteAllText((Join-Path $nd 'templates\late.html'), '<html><body>{{BODY_SECTIONS}}</body></html>')
        Check 'D11 Expand strict at render: unknown token error text' (Throws { Expand-MggTemplate 'a {{NOPE}} b' @{} } '*NOPE*')
    }

    # ---------------------------------------------------------------- themes
    Section 'themes' {
        $d = New-Def @{ theme = 'unicorn'; tiers = @{ owner = $tierOwner } }
        Save-Json 'uni.json' $d
        $null = Run 'uni' @{ Tier = 'owner' }
        $h = ($global:Sent | Where-Object { $_.To -contains 'eve@contoso.com' }).Html
        Check 'M1 unicorn: two stripes of 42 cells each (84 cells with bgcolor and width)' ((Count $h '<td bgcolor="#[0-9a-f]{6}" width=') -eq 84)
        $stripes = [regex]::Matches($h, '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="width:100%;border-collapse:collapse;"><tr>((?:<td bgcolor="#[0-9a-f]{6}" [^>]*>&nbsp;</td>)+)</tr></table>')
        Check 'M2 two stripe tables, 42 cells each, heights 9 and 5' ($stripes.Count -eq 2 -and (Count $stripes[0].Value 'height="9"') -eq 42 -and (Count $stripes[1].Value 'height="5"') -eq 42)
        $c = [regex]::Matches($stripes[0].Value, 'bgcolor="(#[0-9a-f]{6})"') | ForEach-Object { $_.Groups[1].Value }
        Check 'M3 first and last colours differ, and the hue walk starts red' ($c[0] -ne $c[-1] -and $c[0] -eq '#ff0000' -and @($c | Select-Object -Unique).Count -gt 30)
        Check 'M4 pink emoji banner at the top and again under the bottom stripe' ((Count $h 'bgcolor="#ff6eb4"') -eq 2 -and (Count $h '&#129412; &#127752; &#10024; &#127984; &#11088; &#129419;') -eq 2)
        Check 'M5 emoji only as entities: the output and the theme files are ASCII' (-not ($h -cmatch '[^\x00-\x7F]') -and ((@('unicorn.css', 'unicorn.theme.json') | Where-Object { $b = [IO.File]::ReadAllBytes((Join-Path $root "notify\themes\$_")); @($b | Where-Object { $_ -gt 127 }).Count }).Count -eq 0))
        Check 'M6 the greeting decoration is applied once, unicorn before Dear, rainbow after the comma' ((Count $h '&#129412; Dear Eve, &#127752;') -eq 1 -and (Count $h 'Dear ') -eq 1)
        Check 'M7 every theme: colour-scheme metas in the head, white bgcolor on the body' ($h -match '<meta name="color-scheme" content="light only">' -and $h -match '<meta name="supported-color-schemes" content="light only">' -and $h -match '<body bgcolor="#ffffff">')
        Check 'M8 the stripes sit right after <body> and before </body>' ($h -match '<body bgcolor="#ffffff"><table role="presentation" width="100%"' -and $h -match '</table></body>')
        $null = Run 'tiers2' @{ Tier = 'owner' }
        $hl = $global:Sent[0].Html
        Check 'M9 a theme without .theme.json (light) gets no decoration' ($hl -notmatch 'bgcolor="#ff6eb4"' -and (Count $hl '<td bgcolor=') -eq 0 -and $hl -notmatch '&#129412;' -and $hl -match 'color-scheme')
        Check 'M10 dark theme loads, plain CSS' ((Get-MggTheme -NotifyDir $nd -Theme dark).Css -match 'background-color: #121820')
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $tmp 'nt2\themes'); Copy-Item (Join-Path $nd 'themes\light.css') (Join-Path $tmp 'nt2\themes\light.css')
        $t = Get-MggTheme -NotifyDir (Join-Path $tmp 'nt2') -Theme 'nosuch'
        Check 'M11 a missing theme falls back to light with a warning' ($t.Name -eq 'light' -and $t.Warning -like "*nosuch*")
        [IO.File]::WriteAllText((Join-Path $tmp 'nt2\themes\evil.css'), 'body { background: url(http://x/y.png); }')
        Check 'M12 a theme with url() or markup is refused' (Throws { Get-MggTheme -NotifyDir (Join-Path $tmp 'nt2') -Theme evil } '*refused*')
        [IO.File]::WriteAllText((Join-Path $tmp 'nt2\themes\emo.css'), 'body {}'); [IO.File]::WriteAllText((Join-Path $tmp 'nt2\themes\emo.theme.json'), '{"bodyOpen":[{"emojiBanner":["<b>x</b>"]}]}')
        Check 'M13 an emoji that is not an entity is refused' (Throws { Get-MggTheme -NotifyDir (Join-Path $tmp 'nt2') -Theme emo } '*entities*')
        Check 'M14 the shipped light and dark themes have no external resource' ((@('light', 'dark') | Where-Object { [IO.File]::ReadAllText((Join-Path $root "notify\themes\$_.css")) -match 'url\(|@import|http' }).Count -eq 0)
    }

    # ---------------------------------------------------------------- the shipped examples validate and run on a store with the packs' columns
    Section 'shipped' {
        $shipped = Join-Path $root 'notify'
        foreach ($n in 'app-credentials', 'group-ownership') {
            $x = @(Get-MggNotification -NotifyDir $shipped -Name $n)
            Check "S1 shipped example '$n' is valid" ($x.Count -eq 1 -and $x[0].Valid) ($x[0].Faults -join ' / ')
        }
        Check 'S2 the shipped files are ASCII' (@(Get-ChildItem $shipped -Recurse -File | Where-Object { @([IO.File]::ReadAllBytes($_.FullName) | Where-Object { $_ -gt 127 }).Count }).Count -eq 0)
        # app credentials on invented rows with the real column names of the views
        $null = Invoke-MggNonQuery -Store $store -Sql "CREATE VIEW Notify_AppCredential AS SELECT 'Payroll app' AS Name, 'Application' AS HolderKind, 'Secret' AS CredentialType, '2026-02-20T00:00:00Z' AS EndDateTime, -12 AS DaysToExpiry, 'Critical' AS Status UNION ALL SELECT 'Badge sync', 'Service principal', 'Certificate', '2026-03-20T00:00:00Z', 16, 'Warning'"
        $null = Invoke-MggNonQuery -Store $store -Sql "CREATE VIEW Notify_AppCredentialSummary AS SELECT 40 AS Total, 1 AS Expired, 1 AS Expiring, 38 AS Healthy, '2026-03-04' AS AsOf"
        $global:Sent.Clear()
        $r = Invoke-MggNotification -Store $store -Name 'app-credentials' -NotifyDir $shipped -Sender $recorder -Now $now -Log $logger
        $h = $global:Sent[0].Html
        Check 'S3 app credentials: tiles, the red banner (expired > 0), two sections with row classes' ($h -match 'mgg-tile-n">40<' -and $h -match 'mgg-alert">1 credential' -and $h -match '<tr class="row-critical">' -and $h -match '<tr class="row-warning">' -and $global:Sent[0].Subject -like 'App credentials: 1 expired, 1 expiring*')
        $null = Invoke-MggNonQuery -Store $store -Sql 'DROP VIEW Notify_AppCredentialSummary'
        $null = Invoke-MggNonQuery -Store $store -Sql "CREATE VIEW Notify_AppCredentialSummary AS SELECT 40 AS Total, 0 AS Expired, 1 AS Expiring, 39 AS Healthy, '2026-03-04' AS AsOf"
        $null = Invoke-MggNotification -Store $store -Name 'app-credentials' -NotifyDir $shipped -Sender $recorder -Now $now
        Check 'S4 no expired credential: no red banner' ($global:Sent[-1].Html -notmatch 'mgg-alert"')
        # groups
        $null = Invoke-MggNonQuery -Store $store -Sql "CREATE VIEW Notify_GroupAction AS SELECT 'NOOWNER' AS Rule, 1 AS Priority, 'Team Alpha' AS GroupName, 'no owner' AS Detail, 'name one' AS WhatToDo, NULL AS OwnerName, NULL AS OwnerMail, NULL AS Department UNION ALL SELECT 'ONEOWNER', 2, 'Team Beta', 'single owner', 'add one', 'Ada Lovelace', 'ada@contoso.com', 'Sales'"
        Copy-Item (Join-Path $root 'notify\recipients.json') (Join-Path $tmp 'recipients-shipped.json')
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $tmp 'sn'); Copy-Item (Join-Path $root 'notify\*') (Join-Path $tmp 'sn') -Recurse -Force
        Save-Json 'zz.json' @{}    # keep $nd tidy; the next call uses the copy
        [IO.File]::WriteAllText((Join-Path $tmp 'sn\recipients.json'), '{"Sales": ["sales-ops@contoso.com"]}')
        $global:Sent.Clear()
        $r = Invoke-MggNotification -Store $store -Name 'group-ownership' -NotifyDir (Join-Path $tmp 'sn') -Sender $recorder -Now $now -Log $logger
        Check 'S5 group ownership: all three tiers, one mail each; the owner mail has cc to the scope' ($global:Sent.Count -eq 3 -and (Tier $r 'owner').Sent -eq 1 -and (@($global:Sent | Where-Object { $_.Cc -contains 'sales-ops@contoso.com' }).Count -eq 1) -and (@($global:Sent | Where-Object { $_.Html -match 'Dear Ada Lovelace,' }).Count -eq 1))
    }

    # ================================================================ audiences, modes, the notice ledger, delivery (fakes only), the outbox contract
    $nd2 = Join-Path $tmp 'notify2'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $nd2 'templates')
    Copy-Item -LiteralPath (Join-Path $root 'notify\themes') -Destination (Join-Path $nd2 'themes') -Recurse
    Copy-Item -LiteralPath (Join-Path $root 'notify\templates\owner-list.html') -Destination (Join-Path $nd2 'templates\owner-list.html')
    function Save-Def([string]$Name, $Obj) { [IO.File]::WriteAllText((Join-Path $nd2 "$Name.json"), ($Obj | ConvertTo-Json -Depth 30)) }
    $db2 = Join-Path $tmp 'ledger.db'
    $s2 = Open-MggStore -Path $db2 -DriverPath $DriverPath
    function Q2([string]$Sql) { $null = Invoke-MggNonQuery -Store $s2 -Sql $Sql }
    Q2 @"
CREATE VIEW Fx_Finding AS
SELECT 'apps' AS Pack, 'R1' AS Rule, 1 AS Priority, 'k1' AS ObjectKey, 'App One' AS ObjectName, 'bad one' AS Detail, 'fix one' AS WhatToDo, 'ada@contoso.com' AS OwnerMail, 'Ada' AS OwnerName, 'Sales' AS Entity, 10.5 AS Cost, '2026-03-04' AS AsOf
UNION ALL SELECT 'apps', 'R1', 2, 'k2', 'App Two', 'bad two', 'fix two', 'ada@contoso.com', 'Ada', 'Sales', 20.0, '2026-03-04'
UNION ALL SELECT 'apps', 'R2', 2, 'k3', 'App Three', 'bad three', 'fix three', 'eve@contoso.com', 'Eve', 'Finance', 5.0, '2026-03-04'
UNION ALL SELECT 'apps', 'R2', 3, 'k4', 'App Four', 'bad four', 'fix four', 'cy@contoso.com', 'Cy', 'Nowhere', 1.0, '2026-03-04'
UNION ALL SELECT 'apps', 'R3', 3, 'k5', 'App Five', 'no owner', 'name one', NULL, NULL, 'Sales', 2.0, '2026-03-04'
"@
    [IO.File]::WriteAllText((Join-Path $nd2 'recipients.json'), '{ "Sales": ["sales-focal@contoso.com"], "Finance": ["fin-focal@contoso.com"], "Governance team": ["gov@contoso.com"] }')
    $fcols = @(@{ field = 'ObjectName'; label = 'What' }, @{ field = 'Detail' }, @{ field = 'OpenDays'; label = 'Open'; format = 'number' }, @{ field = 'Notice'; format = 'number' }, @{ field = 'Cost'; format = 'decimal'; money = $true }, @{ field = 'WhatToDo' })
    $ledgerDef = {
        param($Over)
        $d = [ordered]@{
            resultSets = [ordered]@{ f = @{ view = 'Fx_Finding'; orderBy = @('Priority', 'ObjectName') } }
            asOfField = 'AsOf'; bodyTemplate = 'templates\owner-list.html'; theme = 'light'
            tokens = @{ INTRO = 'intro'; FOOTER = 'foot' }
            ledger = [ordered]@{ resultSet = 'f'; pack = 'Pack'; rule = 'Rule'; key = 'ObjectKey'; remindEveryDays = 7; escalateAfterDays = 21; digestOver = 25 }
            sections = @(
                [ordered]@{ id = 'mine'; resultSet = 'f'; heading = 'Mine'; columns = $fcols; maxRows = 25 },
                [ordered]@{ id = 'unit'; resultSet = 'f'; heading = 'Unit'; columns = $fcols; maxRows = 25 },
                [ordered]@{ id = 'none'; resultSet = 'f'; where = @{ Rule = 'R3' }; heading = 'No owner'; columns = $fcols; maxRows = 25 },
                [ordered]@{ id = 'esc'; resultSet = 'escalated'; heading = 'Open longer than 21 days'; hideIfEmpty = $true; columns = @(@{ field = 'ObjectName' }, @{ field = 'OpenDays'; format = 'number' }, @{ field = 'Notices'; format = 'number' }) },
                [ordered]@{ id = 'held'; resultSet = 'held'; heading = 'Held'; hideIfEmpty = $true; columns = @(@{ field = 'Pack' }, @{ field = 'Findings'; format = 'number' }, @{ field = 'Why' }) },
                [ordered]@{ id = 'obs'; resultSet = 'observed'; heading = 'Observed'; hideIfEmpty = $true; columns = @(@{ field = 'Rule' }, @{ field = 'Findings'; format = 'number' }) },
                [ordered]@{ id = 'unk'; resultSet = 'unknown'; heading = 'Unknown'; hideIfEmpty = $true; columns = @(@{ field = 'ObjectName' }, @{ field = 'Why' }) },
                [ordered]@{ id = 'clo'; resultSet = 'closed'; heading = 'Closed'; hideIfEmpty = $true; columns = @(@{ field = 'Rule' }, @{ field = 'Closed'; format = 'number' }) },
                [ordered]@{ id = 'byr'; resultSet = 'byrule'; heading = 'By rule'; hideIfEmpty = $true; columns = @(@{ field = 'Rule' }, @{ field = 'Findings'; format = 'number' }) })
            tiers = [ordered]@{
                all = @{ toScope = 'Governance team'; listUnresolved = $true; sections = @('none', 'esc', 'held', 'obs', 'unk', 'clo'); subject = 'Gov {{SEC_NONE_COUNT}}' }
                scope = @{ scopeColumn = 'Entity'; sections = @('unit', 'esc'); subject = 'Unit {{SCOPE}} {{SEC_UNIT_COUNT}}' }
                owner = @{ groupBy = 'OwnerMail'; toFields = @('OwnerMail'); nameField = 'OwnerName'; sections = @('mine', 'byr'); subject = 'Mine {{SEC_MINE_COUNT}}' } }
        }
        foreach ($k in $Over.Keys) { if ($null -eq $Over[$k]) { $d.Remove($k) } else { $d[$k] = $Over[$k] } }
        $d
    }
    Save-Def 'ledgerdef' (& $ledgerDef @{})
    $t0 = [datetime]::new(2026, 3, 4, 9, 0, 0, [DateTimeKind]::Utc)
    function Run2([hashtable]$More = @{}) {
        $global:Sent.Clear(); $global:Lines.Clear()
        $a = @{ Store = $s2; Name = 'ledgerdef'; NotifyDir = $nd2; Sender = $recorder; Log = $logger; Now = $t0 }
        foreach ($k in $More.Keys) { $a[$k] = $More[$k] }
        Invoke-MggNotification @a
    }
    function Ledger { @(Get-MggViewRows -Store $s2 -View NotifyLedger) }

    Section 'audiences' {
        $def = @(Get-MggNotification -NotifyDir $nd2 -Name ledgerdef)[0]
        Check 'A1 the fixture definition is valid' $def.Valid ($def.Faults -join '; ')
        $null = Run2
        $own = @($global:Sent | Where-Object { $_.Subject -like 'Mine*' }); $unit = @($global:Sent | Where-Object { $_.Subject -like 'Unit*' }); $gov = @($global:Sent | Where-Object { $_.Subject -like 'Gov*' })
        Check 'A2 three audiences in one run: owner mails (ada, eve, cy), unit mails (Sales, Finance), one governance mail' ($own.Count -eq 3 -and $unit.Count -eq 2 -and $gov.Count -eq 1) "own $($own.Count) unit $($unit.Count) gov $($gov.Count)"
        $g = $gov[0].Html
        Check 'A3 a gap in one audience never suppresses another: the unit Nowhere has no focal point, owner cy is still written to, and the governance mail lists the unit under "Nobody to write to"' (@($own | Where-Object { $_.To -contains 'cy@contoso.com' }).Count -eq 1 -and $g -match 'Nobody to write to' -and $g -match 'Nowhere')
        Check 'A4 an object with no owner reaches the governance team instead of being dropped' ($g -match 'App Five')
        Check 'A5 the governance recipient is the name in recipients.json (toScope); the owner''s is the address in the data' ($gov[0].To -contains 'gov@contoso.com' -and @($own | Where-Object { $_.To -contains 'ada@contoso.com' }).Count -eq 1)
        $null = Run2 @{ Tier = 'owner' }
        Check 'A6 an audience can be chosen per run (-Tier owner)' ($global:Sent.Count -eq 3 -and @($global:Sent | Where-Object { $_.Subject -notlike 'Mine*' }).Count -eq 0)
        $null = Run2 @{ Only = 'nobody@contoso.com' }
        Check 'A7 a person with nothing to do gets no mail' ($global:Sent.Count -eq 0)
        $null = Run2 @{ Tier = 'owner' }
        Check 'A8 the data''s as-of date and the caveat are in the mail' ($global:Sent[0].Html -match '04 Mar 2026' -and $global:Sent[0].Html -match 'Signals, not proof')
        Q2 'CREATE TABLE Setup_EntityContact (Entity TEXT, EntityGroup TEXT, Role TEXT, Address TEXT, DecidedBy TEXT, DecidedOn TEXT)'
        Q2 "INSERT INTO Setup_EntityContact VALUES ('Sales', '', 'Focal point', 'sales-new@contoso.com', 'x', '2026-01-01'), ('', 'Corp', 'Focal point', 'corp@contoso.com', 'x', '2026-01-01')"
        Q2 'CREATE TABLE Setup_Entity (Entity TEXT, EntityGroup TEXT)'; Q2 "INSERT INTO Setup_Entity VALUES ('Nowhere', 'Corp'), ('Sales', 'Corp')"
        $null = Run2 @{ Tier = 'scope' }
        $salesMail = $global:Sent | Where-Object { $_.Subject -like 'Unit Sales*' }; $nowMail = $global:Sent | Where-Object { $_.Subject -like 'Unit Nowhere*' }
        Check 'A9 Setup_EntityContact wins over recipients.json for an entity that has a row; an entity with no row anywhere uses its entity group''s contact' ($salesMail.To -contains 'sales-new@contoso.com' -and $salesMail.To -notcontains 'sales-focal@contoso.com' -and $nowMail.To -contains 'corp@contoso.com')
        Q2 'DROP TABLE Setup_EntityContact'; Q2 'DROP TABLE Setup_Entity'
    }

    Section 'ledger' {
        Check 'L0 nothing has been written yet' (@(Ledger).Count -eq 0 -and @(Get-MggViewRows -Store $s2 -View NotifyRun).Count -eq 0)
        $null = Run2 @{ WhatIf = $true; LedgerStore = $s2 }; $null = Run2 @{ Only = 'ada@contoso.com'; LedgerStore = $s2 }; $null = Run2 @{ Limit = 1; LedgerStore = $s2 }
        Check 'L1 -WhatIf and a preview (-Only, -Limit) write nothing, even with a writable store' (@(Ledger).Count -eq 0 -and @(Get-MggViewRows -Store $s2 -View NotifyRun).Count -eq 0)
        $null = Run2 @{ Tier = 'owner'; LedgerStore = $s2 }
        $led = @(Ledger)
        Check 'L2 a real run writes one ledger row per recipient and finding (4 owned findings), told once, and one run row' ($led.Count -eq 4 -and @($led | Where-Object { $_.TimesNotified -ne 1 -or -not $_.FirstNotifiedUtc }).Count -eq 0 -and @(Get-MggViewRows -Store $s2 -View NotifyRun).Count -eq 1)
        $null = Run2 @{ Now = $t0.AddDays(1); Tier = 'owner'; LedgerStore = $s2 }
        Check 'L3 reminder window: a day later (remindEveryDays 7) nobody is told again and the ledger is unchanged' ($global:Sent.Count -eq 0 -and @(Ledger | Where-Object TimesNotified -ne 1).Count -eq 0)
        $null = Run2 @{ Now = $t0.AddDays(8); Tier = 'owner'; LedgerStore = $s2 }
        Check 'L4 after the window the same open findings go out again as notice number 2, and the ledger counts it' ($global:Sent.Count -eq 3 -and $global:Sent[0].Html -match '<td>2</td>' -and @(Ledger | Where-Object TimesNotified -eq 2).Count -eq 4)
        Q2 'DROP VIEW Fx_Finding'
        Q2 "CREATE VIEW Fx_Finding AS SELECT 'apps' AS Pack, 'R1' AS Rule, 1 AS Priority, 'k1' AS ObjectKey, 'App One' AS ObjectName, 'bad one' AS Detail, 'fix one' AS WhatToDo, 'ada@contoso.com' AS OwnerMail, 'Ada' AS OwnerName, 'Sales' AS Entity, 10.5 AS Cost, '2026-03-04' AS AsOf UNION ALL SELECT 'apps', 'R1', 2, 'k9', 'App Nine', 'new one', 'fix nine', 'ada@contoso.com', 'Ada', 'Sales', 3.0, '2026-03-04'"
        $null = Run2 @{ Now = $t0.AddDays(9); Tier = 'owner'; Mode = 'new'; LedgerStore = $s2 }
        Check 'L5 mode new: only what appeared since (App Nine); the unchanged App One is not sent' ($global:Sent.Count -eq 1 -and $global:Sent[0].Html -match 'App Nine' -and $global:Sent[0].Html -notmatch 'App One')
        $null = Run2 @{ Now = $t0.AddDays(10); Tier = 'owner'; Mode = 'open' }
        Check 'L6 mode open: App One (told 2 days ago) and App Nine (told 1 day ago) are both open, neither is due again inside 7 days, so nothing goes' ($global:Sent.Count -eq 0)
        $null = Run2 @{ Now = $t0.AddDays(17); Tier = 'owner'; Mode = 'open' }
        Check 'L7 mode open a week after: both are due again' ($global:Sent.Count -eq 1 -and $global:Sent[0].Html -match 'App One' -and $global:Sent[0].Html -match 'App Nine')
        Q2 'DROP VIEW Fx_Finding'
        Q2 "CREATE VIEW Fx_Finding AS SELECT 'apps' AS Pack, 'R1' AS Rule, 1 AS Priority, 'k1' AS ObjectKey, 'App One' AS ObjectName, 'bad one' AS Detail, 'fix one' AS WhatToDo, 'ada@contoso.com' AS OwnerMail, 'Ada' AS OwnerName, 'Sales' AS Entity, 10.5 AS Cost, '2026-03-04' AS AsOf"
        $global:Sent.Clear()
    }

    Section 'finding state' {
        Q2 'DROP VIEW IF EXISTS Mgg_FindingState'; Q2 'DROP VIEW IF EXISTS Mgg_FindingGuard'      # the engine's own (empty) views are in every store now; the degrade path (views absent) is tested first
        $null = Run2 @{ Now = $t0.AddDays(30); Tier = 'owner'; Mode = 'open' }
        Check 'FS1 without Mgg_FindingState the age is not known and the mail is still built' ($global:Sent.Count -ge 1 -and $global:Sent[0].Html -notmatch 'NaN')
        Q2 @"
CREATE VIEW Mgg_FindingState AS SELECT 'apps' AS Pack, 'R1' AS Rule, 'k1' AS ObjectKey, 'Open' AS State, 25 AS DaysOpen, 0 AS DataIsStale, '2026-03-04' AS DataAsOfUtc, NULL AS ExceptionEndsOn, NULL AS ClosedUtc, 'App One' AS ObjectName, NULL AS ExceptionReason, NULL AS ExceptionApprovedBy
UNION ALL SELECT 'apps', 'R1', 'k2', 'Observed', 3, 0, '2026-03-04', NULL, NULL, 'App Two', NULL, NULL
UNION ALL SELECT 'apps', 'R2', 'k3', 'Accepted', 40, 0, '2026-03-04', '2026-03-01', NULL, 'App Three', 'known', 'Ann'
UNION ALL SELECT 'apps', 'R2', 'k4', 'Unknown', NULL, 0, '2026-03-04', NULL, NULL, 'App Four', NULL, NULL
UNION ALL SELECT 'apps', 'R9', 'k8', 'Closed', 50, 0, '2026-03-04', NULL, '2026-03-25T10:00:00Z', 'Gone', NULL, NULL
"@
        Q2 'DROP VIEW Fx_Finding'
        Q2 @"
CREATE VIEW Fx_Finding AS SELECT 'apps' AS Pack, 'R1' AS Rule, 1 AS Priority, 'k1' AS ObjectKey, 'App One' AS ObjectName, 'bad one' AS Detail, 'fix one' AS WhatToDo, 'ada@contoso.com' AS OwnerMail, 'Ada' AS OwnerName, 'Sales' AS Entity, 10.5 AS Cost, '2026-03-04' AS AsOf
UNION ALL SELECT 'apps', 'R1', 2, 'k2', 'App Two', 'obs', 'x', 'ada@contoso.com', 'Ada', 'Sales', 1.0, '2026-03-04'
UNION ALL SELECT 'apps', 'R2', 2, 'k3', 'App Three', 'acc', 'x', 'eve@contoso.com', 'Eve', 'Finance', 1.0, '2026-03-04'
UNION ALL SELECT 'apps', 'R2', 3, 'k4', 'App Four', 'unk', 'x', 'cy@contoso.com', 'Cy', 'Nowhere', 1.0, '2026-03-04'
"@
        $null = Run2 @{ Now = $t0.AddDays(30) }
        $ownersHtml = (@($global:Sent | Where-Object { $_.Subject -like 'Mine*' } | ForEach-Object { $_.Html }) -join ' ')
        $unitHtml = (@($global:Sent | Where-Object { $_.Subject -like 'Unit*' } | ForEach-Object { $_.Html }) -join ' ')
        $gov = ($global:Sent | Where-Object { $_.Subject -like 'Gov*' }).Html
        Check 'FS2 only Open findings are noticed: Observed, Accepted and Unknown go to no owner and no focal point' ($ownersHtml -match 'App One' -and $ownersHtml -notmatch 'App Two|App Three|App Four' -and $unitHtml -notmatch 'App Two|App Three|App Four')
        Check 'FS3 the governance mail counts the observed, says "could not be judged: data missing" and the closed per rule' ($gov -match 'Observed' -and $gov -match 'could not be judged: data missing' -and $gov -match 'R9')
        Check 'FS4 the age comes from the engine: App One shows 25 days open' ($ownersHtml -match '<td>25</td>')
        Check 'FS5 stepping up: a finding open longer than 21 days that the owner was told about is also in the focal point''s mail and the governance mail, in its own section' (($global:Sent | Where-Object { $_.Subject -like 'Unit Sales*' }).Html -match 'Open longer than 21 days' -and $gov -match 'Open longer than 21 days')
        $null = Run2 @{ Now = $t0.AddDays(31); LedgerStore = $s2 }
        Check 'FS6 after a real run the stepped-up notice is marked in the ledger (SteppedUpUtc)' (@(Ledger | Where-Object { $_.SteppedUpUtc }).Count -ge 1)
        Q2 "INSERT INTO NotifyLedger (Definition, Audience, Recipient, Pack, Rule, ObjectKey, FirstNotifiedUtc, LastNotifiedUtc, TimesNotified) VALUES ('ledgerdef', 'owner', 'ada@contoso.com', 'apps', 'R9', 'k8', '2026-01-01T00:00:00Z', '2026-01-01T00:00:00Z', 3)"
        $null = Run2 @{ Now = $t0.AddDays(40); Tier = 'owner'; LedgerStore = $s2 }
        Check 'FS7 a finding the engine has closed leaves the notice ledger' (@(Ledger | Where-Object { $_.ObjectKey -eq 'k8' }).Count -eq 0)
        Q2 'DROP VIEW Mgg_FindingState'
        Q2 "CREATE VIEW Mgg_FindingState AS SELECT 'apps' AS Pack, 'R1' AS Rule, 'k1' AS ObjectKey, 'Open' AS State, 25 AS DaysOpen, 1 AS DataIsStale, '2026-02-20' AS DataAsOfUtc, NULL AS ExceptionEndsOn, NULL AS ClosedUtc, 'App One' AS ObjectName, NULL AS ExceptionReason, NULL AS ExceptionApprovedBy"
        $null = Run2 @{ Now = $t0.AddDays(60); Tier = 'owner,all' }
        Check 'FS8 stale data is held by default: nothing for ada (whose finding is stale), and the governance mail says findings are held because the data is stale' ((($global:Sent | Where-Object { $_.Subject -like 'Mine*' -and $_.To -contains 'ada@contoso.com' }).Html -join ' ') -notmatch 'App One' -and ($global:Sent | Where-Object { $_.Subject -like 'Gov*' }).Html -match 'stale')
        $d2 = & $ledgerDef @{}; $d2.ledger.whenStale = 'say'; Save-Def 'ledgerdef' $d2
        $null = Run2 @{ Now = $t0.AddDays(60); Tier = 'owner' }
        Check 'FS9 whenStale = say sends them' ((($global:Sent | Where-Object { $_.Subject -like 'Mine*' -and $_.To -contains 'ada@contoso.com' }).Html -join ' ') -match 'App One')
        Save-Def 'ledgerdef' (& $ledgerDef @{})
        Q2 'DROP VIEW Mgg_FindingState'
        Q2 "CREATE VIEW Mgg_FindingGuard AS SELECT 'apps' AS Pack, 1 AS Held, 'count fell by 90 percent' AS Reason, 100 AS PreviousCount, 10 AS CurrentCount"
        $null = Run2 @{ Now = $t0.AddDays(90) }
        Check 'FS10 a pack held by the engine''s guard sends nothing, and the governance mail says why' (@($global:Sent | Where-Object { $_.Subject -like 'Mine*' -or $_.Subject -like 'Unit*' }).Count -eq 0 -and ($global:Sent | Where-Object { $_.Subject -like 'Gov*' }).Html -match 'mass-change guard')
        Q2 'DROP VIEW Mgg_FindingGuard'
    }

    Section 'digest and money' {
        Q2 'DROP VIEW Fx_Finding'
        Q2 "CREATE VIEW Fx_Finding AS WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 40) SELECT 'apps' AS Pack, 'R' || (i % 3) AS Rule, 2 AS Priority, 'k' || i AS ObjectKey, 'App ' || i AS ObjectName, 'bad' AS Detail, 'fix' AS WhatToDo, 'big@contoso.com' AS OwnerMail, 'Big' AS OwnerName, 'Sales' AS Entity, 2.5 AS Cost, '2026-03-04' AS AsOf FROM n"
        $null = Run2 @{ Now = $t0.AddDays(100); Tier = 'owner' }
        $m = $global:Sent[0]
        Check 'DG1 more than digestOver (25) findings for one owner: counts per rule, the worst ten shown, the full list attached' ($global:Sent.Count -eq 1 -and $m.Html -match 'By rule' -and ([regex]::Matches($m.Html, '<td>App \d+</td>')).Count -eq 10 -and $m.Att.Count -eq 1 -and ([regex]::Matches($m.Att[0].Text, 'App \d+')).Count -ge 40)
        Check 'DG2 the money switch: the owner sees no cost column or cost in the attachment by default' ($m.Html -notmatch '2\.50' -and $m.Att[0].Text -notmatch 'Cost')
        $d3 = & $ledgerDef @{}; $d3.showMoney = @{ owner = $true }; Save-Def 'ledgerdef' $d3
        $null = Run2 @{ Now = $t0.AddDays(100); Tier = 'owner' }
        Check 'DG2 showMoney.owner = true brings the cost back' ($global:Sent[0].Html -match '2\.50')
        $null = Run2 @{ Now = $t0.AddDays(100); Tier = 'scope' }
        Check 'DG2 the focal point sees money by default' ($global:Sent[0].Html -match '2\.50')
        Save-Def 'ledgerdef' (& $ledgerDef @{})
        $null = Run2 @{ Now = $t0.AddDays(100); Tier = 'owner'; LedgerStore = $s2 }
        $null = Run2 @{ Now = $t0.AddDays(101); Tier = 'owner' }
        Check 'DG3 a digest and a full mail of the same content do not both go: the second run inside the window sends nothing' ($global:Sent.Count -eq 0)
    }

    Section 'shipped on the demo' {
        $demoDb = Join-Path $tmp 'demo.db'
        $o = & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $demoDb -Scale 0.5 2>&1 | Out-String
        $ok = ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $demoDb))
        Check 'SH10 a demo store is built (the demo tool installs the notification views)' $ok $o
        if ($ok) {
            $shipped = Join-Path $root 'notify'
            $dstore = Open-MggStore -Path $demoDb -DriverPath $DriverPath -ReadOnly
            try {
                $all = @(Get-MggNotification -NotifyDir $shipped)
                Check 'SH11 every shipped definition loads without faults' (@($all | Where-Object { -not $_.Valid }).Count -eq 0 -and $all.Count -ge 10) ((@($all | Where-Object { -not $_.Valid } | ForEach-Object { $_.Name + ': ' + ($_.Faults -join ', ') })) -join ' | ')
                $mails = @{}; $unres = @{}
                foreach ($d in $all) {
                    $global:Sent.Clear(); $global:Lines.Clear()
                    try { $null = Invoke-MggNotification -Store $dstore -Name $d.Name -NotifyDir $shipped -Sender $recorder -Log $logger -Settings @{ maxMailsPerRun = 1000 }; $mails[$d.Name] = $global:Sent.Count; $unres[$d.Name] = (@($global:Sent | Where-Object { $_.Html -match 'Nobody to write to' }).Count) }
                    catch { $mails[$d.Name] = -1; Write-Host "      $($d.Name): $($_.Exception.Message)" }
                }
                Check 'SH12 every shipped definition renders on the demo store and produces at least one mail' (@($mails.Keys | Where-Object { $mails[$_] -lt 1 }).Count -eq 0) (($mails.Keys | Sort-Object | ForEach-Object { "$_=$($mails[$_])" }) -join ' ')
                Write-Host ('INFO  mails on the demo per definition: ' + (($mails.Keys | Sort-Object | ForEach-Object { "$_=$($mails[$_])" }) -join ' '))
                $global:Sent.Clear()
                $null = Invoke-MggNotification -Store $dstore -Name 'my-actions' -NotifyDir $shipped -Sender $recorder -Only 'nobody@contoso.com' -Settings @{ maxMailsPerRun = 1000 }
                Check 'SH13 a recipient with no rows gets no mail' ($global:Sent.Count -eq 0)
                Check 'SH14 unresolved recipients are reported for the governance team (a unit with no focal point is listed in the entity-actions governance mail)' ($unres['entity-actions'] -ge 1)
                $global:Sent.Clear()
                $null = Invoke-MggNotification -Store $dstore -Name 'licence-reclaim' -NotifyDir $shipped -Sender $recorder -Tier scope -Settings @{ maxMailsPerRun = 1000 }
                $lrDef = [IO.File]::ReadAllText((Join-Path $shipped 'licence-reclaim.json'))
                Check 'SH15 licence-reclaim: Certain and Check first are separate sections in the mail and nothing adds them (no aggregate in the definition, no "Total" in a mail)' (@($global:Sent | Where-Object { $_.Html -match 'Certain: remove' -and $_.Html -match 'Check first: possible' }).Count -ge 1 -and $lrDef -notmatch '"aggregates"' -and @($global:Sent | Where-Object { $_.Html -match '>Total<|Total value' }).Count -eq 0 -and ([regex]::Matches($lrDef, '"id":\s*"(certain|checkfirst|attention)"')).Count -eq 3)
                Check 'SH16 licence-reclaim goes per entity: every unit mail names its unit' (@($global:Sent | Where-Object { $_.Subject -notmatch 'Licence reclaim for ' }).Count -eq 0)
            } finally { Close-MggStore -Store $dstore }
            # the command itself: -Deliver on a demo store is refused (exit 2, the demo message) before any sender or network
            $cfgPath = Join-Path $tmp 'demo-cfg.json'
            [IO.File]::WriteAllText($cfgPath, (@{ database = $demoDb; demo = $true; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); outbox = (Join-Path $tmp 'demo-outbox') }; notify = @{ delivery = @{ sender = 'graph'; from = 'notices@contoso.com'; mode = 'test'; testRecipient = 'qa@contoso.com' } } } | ConvertTo-Json -Depth 6))
            $co = & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $root 'src\Send-MggNotification.ps1') -ConfigPath $cfgPath -Name licence-runway -Deliver 2>&1 | Out-String
            Check 'SH20 the command refuses -Deliver on a demo store with exit 2 and the demo message, and builds nothing' ($LASTEXITCODE -eq 2 -and $co -match 'demo store' -and -not (Test-Path (Join-Path $tmp 'demo-outbox'))) $co
            $co = & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $root 'src\Send-MggNotification.ps1') -ConfigPath $cfgPath -Name licence-runway 2>&1 | Out-String
            Check 'SH21 without -Deliver the same command builds to the outbox on the demo store (files only)' ($LASTEXITCODE -eq 0 -and @(Get-ChildItem (Join-Path $tmp 'demo-outbox') -Filter '*.eml').Count -eq 1) $co
        }
        $bad = foreach ($f in @(Get-ChildItem (Join-Path $root 'notify') -Filter *.json | Where-Object { $_.Name -ne 'recipients.json' -and $_.Name -notlike '*.theme.json' })) {
            $j = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -AsHashtable -Depth 30
            foreach ($sec in @($j.sections)) { if (-not $sec.where) { continue }; foreach ($k in @($sec.where.Keys)) { foreach ($v in @($sec.where[$k])) { if ($v -isnot [string]) { "$($f.Name) section $($sec.id) where $k is not text" } } } }
            if ([IO.File]::ReadAllText($f.FullName) -match '(?i)"(threshold|warnDays|minDays|maxDays|limit|percent)') { "$($f.Name) names a threshold" }
        }
        Check 'SH17 no definition contains a threshold: every where is text, no threshold-like key; the numbers are display and rhythm settings' (@($bad).Count -eq 0) (@($bad) -join '; ')
    }

    Section 'outbox contract' {
        $ob = Join-Path $tmp 'outbox2'
        $null = Run2 @{ Now = $t0.AddDays(200); Sender = $null; OutboxDir = $ob; Tier = 'all' }
        $null = Run2 @{ Now = $t0.AddDays(200); Sender = $null; OutboxDir = $ob; Tier = 'owner' }
        $files = @(Get-ChildItem $ob -File | Sort-Object Name)
        $j = [IO.File]::ReadAllText((Join-Path $ob '001-ledgerdef.json')) | ConvertFrom-Json
        Check 'O1 each mail is three files with one stem (.html, .eml, .json) and numbering continues across runs' (@($files | Where-Object Extension -eq '.html').Count -eq @($files | Where-Object Extension -eq '.eml').Count -and @($files | Where-Object Extension -eq '.json').Count -eq @($files | Where-Object Extension -eq '.html').Count -and (Test-Path (Join-Path $ob '002-ledgerdef-big-contoso-com.json')))
        Check 'O2 the envelope has contract, definition, tier, builtAt, to, cc, subject, html, eml, attachments, rows' ($j.contract -eq 1 -and $j.definition -eq 'ledgerdef' -and $j.tier -eq 'all' -and "$($j.builtAt)" -match '2026' -and $j.to -contains 'gov@contoso.com' -and $j.html -eq '001-ledgerdef.html' -and $j.eml -eq '001-ledgerdef.eml' -and $null -ne $j.PSObject.Properties['cc'] -and $null -ne $j.PSObject.Properties['attachments'] -and $null -ne $j.PSObject.Properties['rows'])
        $eml = [IO.File]::ReadAllText((Join-Path $ob '001-ledgerdef.eml'))
        Check 'O3 the .eml is RFC 5322 MIME: To, Subject, Date, MIME-Version, an HTML part in base64, X-Unsent, no From' ($eml -match '(?m)^To: gov@contoso.com' -and $eml -match '(?m)^Subject: Gov' -and $eml -match '(?m)^Date: ' -and $eml -match '(?m)^MIME-Version: 1.0' -and $eml -match 'Content-Type: text/html; charset=utf-8' -and $eml -match 'Content-Transfer-Encoding: base64' -and $eml -notmatch '(?m)^From:' -and $eml -match '(?m)^X-Unsent: 1')
        $body64 = [regex]::Match($eml, '(?s)Content-Transfer-Encoding: base64\r?\n\r?\n(.*?)\r?\n--').Groups[1].Value -replace '\s', ''
        Check 'O4 the base64 part of the .eml decodes to exactly the .html file' ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($body64)) -ceq [IO.File]::ReadAllText((Join-Path $ob '001-ledgerdef.html')))
        $bigEml = [IO.File]::ReadAllText((Join-Path $ob '002-ledgerdef-big-contoso-com.eml'))
        Check 'O5 an attachment (the 40-row list) is carried in the .eml as base64 CSV and next to it as a file' ($bigEml -match 'Content-Disposition: attachment; filename="ledgerdef-big-contoso-com-\d{8}.csv"' -and @(Get-ChildItem $ob -Filter '002-ledgerdef-big-contoso-com.*.csv').Count -eq 1)
    }

    Section 'delivery (fakes, no network)' {
        Save-Def 'deliverdef' (& $ledgerDef @{})      # its own name: its own notice ledger, so the earlier sections do not suppress these mails
        $script:sent2 = [System.Collections.Generic.List[object]]::new()
        $script:fakeMode = 'ok'
        $fake = { param($from, $body) if ($script:fakeMode -eq 'eve' -and $body.message.toRecipients[0].emailAddress.address -eq 'eve@contoso.com') { throw 'the service said no' }; $script:sent2.Add(@{ From = $from; Body = $body }) }
        $base = @{ sender = 'graph'; from = 'notices@contoso.com'; replyTo = 'reply@contoso.com'; mode = 'live'; allowedRecipientDomains = @('contoso.com'); testRecipient = 'qa@contoso.com'; maxPerRun = 50; resendAfterDays = 7 }
        function Merge($a, $b) { $o = @{}; foreach ($k in $a.Keys) { $o[$k] = $a[$k] }; foreach ($k in $b.Keys) { $o[$k] = $b[$k] }; $o }
        function Dsend($over, $src = '', $force = $false, $now = $t0) {
            $set = Resolve-MggDeliverySettings (Merge $base $over)
            $d = New-MggDeliverySender -Settings $set -DemoSource $src -SentStore $s2 -Log $logger -Transport $fake -Force:$force -Now $now
            $global:Lines.Clear(); $script:sent2.Clear()
            $a = @{ Store = $s2; Name = 'deliverdef'; NotifyDir = $nd2; Sender = $d.Send; SenderName = $set.sender; Log = $logger; Now = $now; Tier = 'owner' }
            if ($set.mode -eq 'test') { $a['TestRecipient'] = @($set.testRecipient) }
            [pscustomobject]@{ Result = (Invoke-MggNotification @a); Stats = $d.Stats }
        }
        Q2 'DROP VIEW Fx_Finding'
        Q2 "CREATE VIEW Fx_Finding AS SELECT 'apps' AS Pack, 'R1' AS Rule, 1 AS Priority, 'k1' AS ObjectKey, 'App One' AS ObjectName, 'bad one' AS Detail, 'fix one' AS WhatToDo, 'ada@contoso.com' AS OwnerMail, 'Ada' AS OwnerName, 'Sales' AS Entity, 10.5 AS Cost, '2026-03-04' AS AsOf UNION ALL SELECT 'apps', 'R2', 2, 'k3', 'App Three', 'bad three', 'fix three', 'eve@contoso.com', 'Eve', 'Finance', 5.0, '2026-03-04' UNION ALL SELECT 'apps', 'R2', 3, 'k4', 'App Four', 'bad four', 'fix four', 'cy@contoso.com', 'Cy', 'Nowhere', 1.0, '2026-03-04'"
        Check 'X1 outbox mode and the default config build no sender: delivery is off' ((Throws { New-MggDeliverySender -Settings (Resolve-MggDeliverySettings $null) -DemoSource '' } '*delivery is off*') -and (Throws { Resolve-MggDeliverySettings @{ mode = 'live'; allowedRecipientDomains = @('contoso.com') } } '*needs a sender*'))
        Check 'X2 a demo store (config or marker) is refused with the demo message' (Throws { New-MggDeliverySender -Settings (Resolve-MggDeliverySettings $base) -DemoSource 'store' } '*demo store*nothing is delivered*')
        Check 'X3 live needs allowedRecipientDomains; test needs testRecipient; from must be one address; unknown keys and senders are refused' ((Throws { Resolve-MggDeliverySettings (Merge $base @{ allowedRecipientDomains = @() }) } '*allowedRecipientDomains*') -and (Throws { Resolve-MggDeliverySettings (Merge $base @{ mode = 'test'; testRecipient = '' }) } '*testRecipient*') -and (Throws { Resolve-MggDeliverySettings (Merge $base @{ from = 'not an address' }) } '*from*') -and (Throws { Resolve-MggDeliverySettings @{ sender = 'smtp' } } '*sender*unknown*') -and (Throws { Resolve-MggDeliverySettings @{ port = 25 } } '*unknown key*'))
        $r = Dsend @{ mode = 'test' }
        Check 'X4 test mode: every mail goes to the test recipient only, with [TEST for <real recipient>] in the subject and the real recipient at the top of the body' ($script:sent2.Count -eq 3 -and @($script:sent2 | Where-Object { @($_.Body.message.toRecipients).Count -ne 1 -or $_.Body.message.toRecipients[0].emailAddress.address -ne 'qa@contoso.com' }).Count -eq 0 -and $script:sent2[0].Body.message.subject -match '^\[TEST for [a-z]+@contoso.com\] ' -and $script:sent2[0].Body.message.body.content -match 'would have gone to')
        $r = Dsend @{ mode = 'test' } '' $false ($t0.AddDays(3))
        Check 'X4b the resend window applies in test mode too (nothing the second time within 7 days)' ($script:sent2.Count -eq 0)
        $r = Dsend @{ mode = 'live' } '' $false ($t0.AddDays(3))
        Check 'X5 live: sent as the one mailbox, replyTo set, HTML body, one send per mail, to the real recipient' ($script:sent2.Count -eq 3 -and @($script:sent2 | Where-Object From -ne 'notices@contoso.com').Count -eq 0 -and $script:sent2[0].Body.message.replyTo[0].emailAddress.address -eq 'reply@contoso.com' -and $script:sent2[0].Body.message.body.contentType -eq 'HTML' -and $r.Stats.Sent -eq 3 -and @($script:sent2 | Where-Object { $_.Body.message.toRecipients[0].emailAddress.address -notmatch '^(ada|eve|cy)@contoso.com$' }).Count -eq 0)
        $r = Dsend @{ mode = 'live' } '' $false ($t0.AddDays(4))
        Check 'X6 the resend window: not sent again to the same recipient inside resendAfterDays (refused, logged, the run goes on)' ($script:sent2.Count -eq 0 -and $r.Stats.Refused -eq 3 -and @($global:Lines | Where-Object { $_ -match 'refused' -and $_ -match 'resendAfterDays' }).Count -eq 3)
        $r = Dsend @{ mode = 'live' } '' $false ($t0.AddDays(11))
        Check 'X7 after the window it is sent again' ($script:sent2.Count -eq 3)
        $r = Dsend @{ mode = 'live'; allowedRecipientDomains = @('fabrikam.com') } '' $false ($t0.AddDays(30))
        Check 'X8 live refuses a recipient outside allowedRecipientDomains: nothing is sent and each refusal is reported' ($script:sent2.Count -eq 0 -and $r.Result.Tiers[0].Failed -eq 3 -and @($r.Result.Tiers[0].Reasons | Where-Object { $_ -match 'allowedRecipientDomains' }).Count -ge 1)
        $script:fakeMode = 'eve'
        $r = Dsend @{ mode = 'live' } '' $false ($t0.AddDays(60))
        Check 'X9 a failed send is counted, logged and recorded, and does not stop the run; the others go' ($r.Result.Tiers[0].Failed -eq 1 -and $script:sent2.Count -eq 2 -and @(Get-MggViewRows -Store $s2 -View NotifySent -Where @{ Result = 'failed' }).Count -eq 1)
        Check 'X10 every send or refusal is one log line (definition, masked recipient, mode, result) and none holds a body or a full address' (@($global:Lines | Where-Object { $_ -match '^(INFO|WARN) deliver ' -and $_ -match 'definition=deliverdef' -and $_ -match 'mode=live' -and $_ -match 'result=' }).Count -ge 3 -and @($global:Lines | Where-Object { $_ -match '<html|<table|fix one' }).Count -eq 0 -and @($global:Lines | Where-Object { $_ -match '^(INFO|WARN) deliver ' -and $_ -match '[a-z0-9._]{3,}@contoso' }).Count -eq 0)
        $script:fakeMode = 'ok'
        $cap = Throws { $set = Resolve-MggDeliverySettings (Merge $base @{ mode = 'live'; maxPerRun = 2 }); $null = Invoke-MggNotification -Store $s2 -Name 'deliverdef' -NotifyDir $nd2 -Sender { throw 'must not be called' } -Tier owner -Settings @{ maxMailsPerRun = [math]::Min(200, $set.maxPerRun) } -Now ($t0.AddDays(90)) } '*would send 3 mails*maxMailsPerRun is 2*'
        Check 'X11 maxPerRun: a run that would send more stops before sending anything and says how many it would send' $cap $script:lastError
        Q2 'DROP VIEW Fx_Finding'
        Q2 "CREATE VIEW Fx_Finding AS WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 30) SELECT 'apps' AS Pack, 'R1' AS Rule, 2 AS Priority, 'k' || i AS ObjectKey, 'App ' || i AS ObjectName, 'bad' AS Detail, 'fix' AS WhatToDo, 'big@contoso.com' AS OwnerMail, 'Big' AS OwnerName, 'Sales' AS Entity, 2.5 AS Cost, '2026-03-04' AS AsOf FROM n"
        $r = Dsend @{ mode = 'live' } '' $false ($t0.AddDays(120))
        Check 'X12 attachments are carried: the digest list goes as a base64 CSV file attachment' ($script:sent2.Count -eq 1 -and @($script:sent2[0].Body.message.attachments).Count -eq 1 -and $script:sent2[0].Body.message.attachments[0].'@odata.type' -eq '#microsoft.graph.fileAttachment' -and [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($script:sent2[0].Body.message.attachments[0].contentBytes)) -match 'App 30')
        Check 'X13 the reminder about Mail.Send and the one mailbox is a function the command prints at the first live run' ((Get-MggDeliveryReminder 'notices@contoso.com') -match 'ANY mailbox' -and (Get-MggDeliveryReminder 'notices@contoso.com') -match 'cannot read mail')
    }

    Section 'no delivery code outside the sender (boundary)' {
        $scan = @(foreach ($d in 'src', 'tools', 'collectors', 'notify') { Get-ChildItem -LiteralPath (Join-Path $root $d) -Recurse -File -Include *.ps1, *.psm1, *.psd1, *.json, *.sql, *.html -ErrorAction SilentlyContinue })
        $hits = foreach ($f in $scan) {
            $rel = $f.FullName.Substring($root.Length + 1)
            $t = [IO.File]::ReadAllText($f.FullName)
            if ($t -match '(?i)Send-MailMessage|System\.Net\.Mail|SmtpClient|MailKit|webhook') { "${rel}: SMTP or webhook" }
            if ($t -match '(?i)sendMail' -and $rel -notin 'src\lib\Mgg.Http.psm1', 'src\lib\Mgg.Deliver.psm1') { "${rel}: sendMail" }
            if ($rel -eq 'src\lib\Mgg.Notify.psm1' -and $t -match 'Invoke-WebRequest|Invoke-RestMethod|Invoke-MggApi|Get-MggToken|Net\.Http') { "${rel}: a network call in the engine" }
        }
        Check 'B1 the scan of src\, tools\, collectors\ and notify\ finds no SMTP, no webhook, no sendMail outside the sender and its pin, and no network call in the notification engine' (@($hits).Count -eq 0) (@($hits) -join '; ')
        Check 'B1 NC the scan pattern catches a planted SmtpClient' ('$c = [Net.Mail.SmtpClient]::new()' -match '(?i)Send-MailMessage|System\.Net\.Mail|SmtpClient')
        Check 'B2 the command reaches the sender only with -Deliver' ([IO.File]::ReadAllText((Join-Path $root 'src\Send-MggNotification.ps1')) -match 'if \(\$Deliver\) \{')
        Check 'B3 documentation is not scanned: the guide names sendMail and Exchange commands without being flagged' ([IO.File]::ReadAllText((Join-Path $root 'docs\notifications.md')) -match 'sendMail' -and @($scan | Where-Object { $_.Extension -eq '.md' }).Count -eq 0)
    }
    Close-MggStore -Store $s2
}
finally {
    if ($store) { Close-MggStore -Store $store }
    . (Join-Path $PSScriptRoot 'TestTemp.ps1'); Remove-MggTestTemp $tmp
}
Write-Host ''
Write-Host "Test-Notify: $script:pass passed, $script:fail failed"
exit $script:fail
