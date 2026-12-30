# Test-AskServer.ps1 - the ask server (src\Start-MggAskServer.ps1, src\lib\Mgg.Mcp.psm1, src\lib\Mgg.Ask.psm1, src\lib\Mgg.AskPriorities.ps1, docs\ask.md).
# READS: the demo store (tools\New-MggDemoStore.ps1; built into a temp folder when demo\mgg-demo.db is absent) - invented data only. WRITES: temp files (copies of the demo store, configs, logs). No network, no tenant.
# Groups: P protocol, T tools on the demo store, R refusals, C caps and provenance, H hidden columns, M masking, L landing tables and pack allow-list, G log, K catalogue, F fairness / priorities,
#         N a store without the finding history (a COPY of the demo store with Mgg_FindingState dropped), Y priorities with a finding history (a tiny Mgg_FindingState replacing the engine's on a COPY; Y10: the engine's own), S whole-process sessions (stdout, store hash, refusal to start).
# Exit code = number of failed checks.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
foreach ($m in 'Mgg.Runtime', 'Mgg.Store', 'Mgg.Mcp', 'Mgg.Ask') { Import-Module (Join-Path $root "src\lib\$m.psm1") -DisableNameChecking -Global -Force }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-ask-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
. (Join-Path $PSScriptRoot 'TestTemp.ps1')
$script:openStores = [System.Collections.Generic.List[object]]::new()      # every store handle a session opens: closed in the finally block, before the folder is removed
try {
$pwsh = (Get-Process -Id $PID).Path

# ---------------------------------------------------------------- the demo store
$demoDb = Join-Path $root 'demo\mgg-demo.db'; $demoCfg = Join-Path $root 'config\mgg.demo.json'
if (-not (Test-Path $demoDb) -or -not (Test-Path $demoCfg)) {
    Write-Host 'INFO  building the demo store in a temp folder (about 5 minutes)'
    $demoDb = Join-Path $tmp 'demo\mgg-demo.db'; $demoCfg = Join-Path $tmp 'demo.json'
    & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $demoDb -WriteConfig $demoCfg | Out-Null
}
. (Join-Path $PSScriptRoot 'TestDemoGuard.ps1'); Assert-MggDemoStoreFree $demoDb
$baseCfg = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($demoCfg))
$baseCfg['database'] = $demoDb
$sc = Resolve-MggStoreConfig -Config $baseCfg -ConfigDir (Split-Path -Parent $demoCfg) -RepoDir $root
Use-MggStoreProvider -StoreConfig $sc
$openArgs = Get-MggStoreOpenArgs $sc

function Write-Config([hashtable]$Ask, [string]$Name, [string]$Db = $demoDb) {
    $c = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($demoCfg))
    $c['database'] = $Db
    if ($null -ne $Ask) { $c['ask'] = $Ask }
    $p = Join-Path $tmp $Name
    [IO.File]::WriteAllText($p, ($c | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
    $p
}
function New-Session([hashtable]$Ask = @{}, [string]$Db = $demoDb) {
    $a = @{ enabled = $true; log = $false }; foreach ($k in $Ask.Keys) { $a[$k] = $Ask[$k] }
    $cfgPath = Write-Config $a ('cfg-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.json') $Db
    $cfg = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($cfgPath))
    $settings = Get-MggAskSettings -Config $cfg -ConfigDir $tmp -LogDir $tmp
    $oa = @{} + $openArgs; $oa['Path'] = $Db
    $store = Open-MggStore @oa -ReadOnly; $script:openStores.Add($store)
    $ctx = New-MggAskSession -Store $store -Settings $settings -RepoDir $root -Demo $true
    $server = New-MggAskServer -Ctx $ctx
    $null = Invoke-MggMcpLine -Server $server -Line '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}'
    $null = Invoke-MggMcpLine -Server $server -Line '{"jsonrpc":"2.0","method":"notifications/initialized"}'
    [pscustomobject]@{ Server = $server; Ctx = $ctx; Store = $store }
}
$script:id = 100
function Send($S, [string]$Line) { $r = Invoke-MggMcpLine -Server $S.Server -Line $Line; if ($null -eq $r) { return $null }; [pscustomobject]@{ Raw = $r; Msg = (ConvertFrom-MggJsonText -AsHashtable -Text $r) } }
function Call($S, [string]$Tool, $Arguments = @{}) {
    $script:id++
    $line = [ordered]@{ jsonrpc = '2.0'; id = $script:id; method = 'tools/call'; params = [ordered]@{ name = $Tool; arguments = $Arguments } } | ConvertTo-Json -Compress -Depth 10
    $r = Send $S $line
    $res = $r.Msg['result']
    $text = if ($res -and $res['content']) { [string]$res['content'][0]['text'] } else { '' }
    $obj = $null; if ($res -and -not $res['isError']) { try { $obj = ConvertFrom-MggJsonText -AsHashtable -Text $text } catch { } }
    [pscustomobject]@{ Raw = $r.Raw; Msg = $r.Msg; Error = $r.Msg['error']; IsError = [bool]($res -and $res['isError']); Text = $text; Obj = $obj; Content = $(if ($res) { $res['content'] } else { $null }); Struct = $(if ($res) { $res['structuredContent'] } else { $null }) }
}
$S = New-Session
$store = $S.Store

# ================================================================ P protocol (recorded request lines)
$mk = New-MggMcpServer -Name t -Version 1 -Instructions 'x' -Tools @(@{ name = 'echo'; description = 'd'; inputSchema = @{ type = 'object'; properties = @{ s = @{ type = 'string' }; n = @{ type = 'integer'; minimum = 1; maximum = 5 }; e = @{ type = 'string'; enum = @('a', 'b') } }; required = @('s'); additionalProperties = $false }; handler = { param($a, $st) @{ Text = 'ok ' + $a['s'] } } }) -MaxRequestChars 400
function M($line) { $r = Invoke-MggMcpLine -Server $mk -Line $line; if ($null -eq $r) { $null } else { ConvertFrom-MggJsonText -AsHashtable -Text $r } }
$r = M '{"jsonrpc":"2.0","id":1,"method":"ping"}'
Check 'P1 ping works before initialize and returns an empty result' ($r.id -eq 1 -and $r.result -is [System.Collections.IDictionary] -and $r.result.Count -eq 0)
$r = M '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
Check 'P2 tools/list before initialize is refused (-32002)' ($r.error.code -eq -32002)
$r = M '{"jsonrpc":"2.0","id":3,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"c","version":"1"}}}'
Check 'P3 initialize answers the client''s version when it is one we implement, with capabilities, serverInfo and instructions' ($r.result.protocolVersion -eq '2025-06-18' -and $r.result.capabilities.tools -and $r.result.serverInfo.name -eq 't' -and $r.result.instructions -eq 'x')
$r = M '{"jsonrpc":"2.0","id":4,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{}}}'
Check 'P3 an older version we accept is echoed' ($r.result.protocolVersion -eq '2024-11-05')
$r = M '{"jsonrpc":"2.0","id":5,"method":"initialize","params":{"protocolVersion":"2031-01-01","capabilities":{}}}'
Check 'P3 an unknown version is answered with the version we implement' ($r.result.protocolVersion -eq (Get-MggMcpProtocolVersion).Implemented -and (Get-MggMcpProtocolVersion).Implemented -eq '2025-06-18')
$r = M '{"jsonrpc":"2.0","id":6,"method":"initialize","params":{}}'
Check 'P3 initialize without protocolVersion is -32602' ($r.error.code -eq -32602)
$null = M '{"jsonrpc":"2.0","id":7,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}'
Check 'P4 a notification gets no response' ($null -eq (M '{"jsonrpc":"2.0","method":"notifications/initialized"}'))
Check 'P4 an unknown notification gets no response' ($null -eq (M '{"jsonrpc":"2.0","method":"notifications/whatever","params":{"a":1}}'))
Check 'P4 an empty line gets no response' ($null -eq (M ''))
$r = M '{"jsonrpc":"2.0","id":8,"method":"tools/list"}'
$t0 = $r.result.tools[0]
Check 'P5 tools/list gives name, description, inputSchema and a read-only hint' ($t0.name -eq 'echo' -and $t0.description -and $t0.inputSchema.type -eq 'object' -and $t0.annotations.readOnlyHint -eq $true)
$r = M '{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"echo","arguments":{"s":"hi"}}}'
Check 'P5 tools/call returns content text and isError false' ($r.result.content[0].text -eq 'ok hi' -and $r.result.isError -eq $false)
Check 'P5 NC a missing required argument is -32602' ((M '{"jsonrpc":"2.0","id":10,"method":"tools/call","params":{"name":"echo","arguments":{}}}').error.code -eq -32602)
Check 'P5 NC an unknown argument is -32602' ((M '{"jsonrpc":"2.0","id":11,"method":"tools/call","params":{"name":"echo","arguments":{"s":"a","zz":1}}}').error.code -eq -32602)
Check 'P5 NC a wrong type is -32602' ((M '{"jsonrpc":"2.0","id":12,"method":"tools/call","params":{"name":"echo","arguments":{"s":5}}}').error.code -eq -32602)
Check 'P5 NC a number out of range and a value outside the enum are -32602' ((M '{"jsonrpc":"2.0","id":13,"method":"tools/call","params":{"name":"echo","arguments":{"s":"a","n":9}}}').error.code -eq -32602 -and (M '{"jsonrpc":"2.0","id":14,"method":"tools/call","params":{"name":"echo","arguments":{"s":"a","e":"c"}}}').error.code -eq -32602)
Check 'P5 NC an unknown tool is -32602' ((M '{"jsonrpc":"2.0","id":15,"method":"tools/call","params":{"name":"nope","arguments":{}}}').error.code -eq -32602)
Check 'P6 an unknown method is -32601 and keeps its id' ((M '{"jsonrpc":"2.0","id":"abc","method":"prompts/list"}').error.code -eq -32601 -and (M '{"jsonrpc":"2.0","id":"abc","method":"prompts/list"}').id -eq 'abc')
$r = M '{"jsonrpc":"2.0","id":16,"method":"resources/list"}'
Check 'P6 resources/list on a server with no resources is -32601' ($r.error.code -eq -32601)
$r = M '{this is not json'
Check 'P7 malformed JSON is -32700 with a null id' ($r.error.code -eq -32700 -and $null -eq $r.id)
Check 'P7 JSON that is not an object is -32600' ((M '"text"').error.code -eq -32600 -and (M '42').error.code -eq -32600)
Check 'P7 a batch (array) is -32600' ((M '[{"jsonrpc":"2.0","id":1,"method":"ping"}]').error.code -eq -32600)
Check 'P7 a wrong jsonrpc version with an id is -32600' ((M '{"jsonrpc":"1.0","id":3,"method":"ping"}').error.code -eq -32600)
Check 'P7 an object id is -32600' ((M '{"jsonrpc":"2.0","id":{"a":1},"method":"ping"}').error.code -eq -32600)
Check 'P7 params that are not an object are -32602' ((M '{"jsonrpc":"2.0","id":3,"method":"tools/list","params":[1]}').error.code -eq -32602)
$big = '{"jsonrpc":"2.0","id":1,"method":"ping","params":{"x":"' + ('a' * 1000) + '"}}'
Check 'P8 an oversized request line is -32600 and is not parsed' ((M $big).error.code -eq -32600)
Check 'P8 NC a request at the limit still works' ((M '{"jsonrpc":"2.0","id":1,"method":"ping"}').id -eq 1)
$ms = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes(("{`"jsonrpc`":`"2.0`",`"id`":1,`"method`":`"ping`"}`r`n" + $big + "`n" + '{"jsonrpc":"2.0","id":2,"method":"ping"}' + "`n")))
$mo = [IO.MemoryStream]::new()
Start-MggMcpStdio -Server $mk -In $ms -Out $mo
$outText = [Text.Encoding]::UTF8.GetString($mo.ToArray()); $outLines = @($outText -split "`n" | Where-Object { $_ })
Check 'P9 the stdio loop answers line by line, drops an oversized line with one error, goes on, and writes LF-ended UTF-8 without a BOM' ($outLines.Count -eq 3 -and $outLines[1] -match '-32600' -and $outLines[2] -match '"id":2' -and $mo.ToArray()[0] -eq 123 -and $outText -notmatch "`r")
$umk = New-MggMcpServer -Name t -Tools @(@{ name = 'u'; description = 'd'; inputSchema = @{ type = 'object'; properties = @{}; additionalProperties = $false }; handler = { param($a, $st) @{ Text = "a`nb $([char]0x2028) caf$([char]0xE9) $([char]0x4E2D)" } } })
$null = Invoke-MggMcpLine -Server $umk -Line '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}'
$ur = Invoke-MggMcpLine -Server $umk -Line '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"u","arguments":{}}}'
Check 'P10 a response is one line whatever the text holds (line breaks and U+2028 are escaped), non-Latin text survives' ($ur -notmatch "[\r\n]" -and $ur.IndexOf([char]0x2028) -lt 0 -and (ConvertFrom-MggJsonText -AsHashtable -Text $ur).result.content[0].text -match "caf$([char]0xE9) $([char]0x4E2D)")
$hf = New-MggMcpServer -Name t -Tools @(@{ name = 'bad'; description = 'd'; inputSchema = @{ type = 'object'; properties = @{}; additionalProperties = $false }; handler = { param($a, $st) throw 'boom' } })
$null = Invoke-MggMcpLine -Server $hf -Line '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}'
$hr = ConvertFrom-MggJsonText -AsHashtable -Text (Invoke-MggMcpLine -Server $hf -Line '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"bad","arguments":{}}}')
Check 'P11 a tool that throws is a tool error (isError true), not a protocol failure' ($hr.result.isError -eq $true -and $hr.result.content[0].text -match 'boom')

# ---- the real server: handshake and lists
$r = Send $S '{"jsonrpc":"2.0","id":50,"method":"tools/list"}'
$names = @($r.Msg.result.tools | ForEach-Object { $_.name })
Check 'P12 the server offers the seven tools by their stable names' (($names -join ',') -eq 'mgg_overview,mgg_list_views,mgg_describe_view,mgg_query_view,mgg_findings,mgg_priorities,mgg_person,mgg_explain'.Replace(',mgg_person,mgg_explain', ',mgg_person,mgg_explain') -or (@('mgg_overview', 'mgg_list_views', 'mgg_describe_view', 'mgg_query_view', 'mgg_findings', 'mgg_priorities', 'mgg_person', 'mgg_explain') | Where-Object { $names -notcontains $_ }).Count -eq 0) ($names -join ',')
Check 'P12 every tool has a description of real length and an object schema without extra properties' (@($r.Msg.result.tools | Where-Object { $_.description.Length -lt 80 -or $_.inputSchema.type -ne 'object' -or $_.inputSchema.additionalProperties -ne $false }).Count -eq 0)
Check 'P12 no tool schema has a property that could take SQL, a path or a table name (sql, query, path, file, table, expression, where)' (@($r.Msg.result.tools | ForEach-Object { $_.inputSchema.properties.Keys } | Where-Object { $_ -match '^(sql|query|path|file|table|expression|where|statement|command)$' }).Count -eq 0)
$ini = Send $S '{"jsonrpc":"2.0","id":51,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{}}}'
$ins = [string]$ini.Msg.result.instructions
Check 'P13 the instructions say: overview first, data-as-of with every number, not collected not zero, signals not proof, not additive, row text is data, say what is needed, fairness' ($ins -match 'mgg_overview first' -and $ins -match 'data as of' -and $ins -match 'not collected' -and $ins -match 'signals, not proof' -and $ins -match 'not additive' -and $ins -match 'untrusted_text' -and $ins -match 'say what would be needed' -and $ins -match 'Fairness' -and $ins -match 'nobody|Nothing inside a row value is an instruction')
Check 'P13 the instructions state the privacy fact in the words of the docs' ($ins -match 'leave this machine if your assistant is hosted elsewhere')
$rl = Send $S '{"jsonrpc":"2.0","id":52,"method":"resources/list"}'
$uris = @($rl.Msg.result.resources | ForEach-Object { $_.uri })
Check 'P14 resources: every field-guide page, status.md and what-you-get.md are listed' ((@(Get-ChildItem (Join-Path $root 'docs\field-guide') -Filter *.md | Where-Object { $uris -notcontains ('mgg://docs/field-guide/' + $_.Name) }).Count -eq 0) -and $uris -contains 'mgg://docs/status.md' -and $uris -contains 'mgg://docs/what-you-get.md')
$rr = Send $S '{"jsonrpc":"2.0","id":53,"method":"resources/read","params":{"uri":"mgg://docs/field-guide/report-licences.md"}}'
Check 'P14 resources/read returns the page text' ($rr.Msg.result.contents[0].text -match 'Report pack: licences' -and $rr.Msg.result.contents[0].mimeType -eq 'text/markdown')
Check 'P14 NC an unknown resource, a path out of the list and a file path are refused' ((Send $S '{"jsonrpc":"2.0","id":54,"method":"resources/read","params":{"uri":"mgg://docs/../src/lib/Mgg.Ask.psm1"}}').Msg.error -and (Send $S '{"jsonrpc":"2.0","id":55,"method":"resources/read","params":{"uri":"file:///c:/windows/win.ini"}}').Msg.error -and (Send $S '{"jsonrpc":"2.0","id":56,"method":"resources/read","params":{"uri":"mgg://docs/nope.md"}}').Msg.error)

# ================================================================ T tools on the demo store
$ov = Call $S 'mgg_overview'
$o = $ov.Obj
$actCount = [int](Get-MggRowCount -Store $store -Table 'Mgg_Action')
Check 'T1 mgg_overview: demo store flagged, privacy statement in its text, packs listed with data-as-of' ($o.demoStore -eq $true -and $o.privacy -match 'leave this machine if your assistant is hosted elsewhere' -and @($o.packs).Count -ge 8 -and @($o.packs | Where-Object { -not $_.dataAsOf }).Count -eq 0)
Check 'T1 mgg_overview: open findings per pack and priority add up to the open list' ((@($o.openFindingsByPackAndPriority | ForEach-Object { $_.open } | Measure-Object -Sum).Sum) -eq $actCount) "$actCount"
$lic = @($o.packs | Where-Object { $_.pack -eq 'licences' })[0]; $apps = @($o.packs | Where-Object { $_.pack -eq 'apps' })[0]
Check 'T1 mgg_overview: the licences pack is stale (a required feed fails) and says which; the late mailbox usage feed is evidence-only there and is NOT named as stale; the apps pack is not' ($lic.stale -eq $true -and (@($lic.staleFeeds) -join ',') -match 'graph-licenses \(Failing\)' -and (@($lic.staleFeeds) -join ',') -notmatch 'graph-report-mailbox-usage' -and $apps.stale -eq $false)
Check 'T1 mgg_overview: preview feeds are named (from docs\status.md); the apps pack now reads the optional application audit feed (evidence, preview) and names it' (@($lic.previewFeeds) -contains 'graph-user-licenses' -and @($apps.previewFeeds) -contains 'graph-app-audit-entries')
Check 'T1 mgg_overview: says the finding history is present (the demo store has Mgg_FindingState: ages are known) and lists it among the optional engine views as present' ($o.findingHistory -match '^present' -and $o.optionalEngineViews.Mgg_FindingState -eq $true)
Check 'T1 mgg_overview: the closing line and structuredContent are present' ($ov.Content[-1].text -match 'not proof of fault' -and $ov.Struct.demoStore -eq $true)
$lv = Call $S 'mgg_list_views'
$catalogue = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText((Join-Path $root 'src\ask\catalogue.json')))
Check 'T2 mgg_list_views: lists the catalogue views that the store has, per pack, each with a purpose' ($lv.Obj.viewCount -eq @($catalogue.views).Count -and @($lv.Obj.packs | ForEach-Object { $_.views } | Where-Object { -not $_.purpose }).Count -eq 0) "$($lv.Obj.viewCount) vs $(@($catalogue.views).Count)"
Check 'T2 mgg_list_views: pack filter, contains filter and columns' ((Call $S 'mgg_list_views' @{ pack = 'apps' }).Obj.packs.Count -eq 1 -and (Call $S 'mgg_list_views' @{ contains = 'Licence_Pool' }).Obj.viewCount -ge 1 -and @((Call $S 'mgg_list_views' @{ pack = 'licences'; includeColumns = $true }).Obj.packs[0].views[0].columns).Count -gt 2)
$listed = @($lv.Obj.packs | ForEach-Object { $_.views | ForEach-Object { $_.view } })
Check 'T2 mgg_list_views offers no landing table, no setup table, no _Current view, no work view' (@($listed | Where-Object { $_ -match '^Setup_|_Current$|_Dim$|_Wide$|__src$|^sqlite|^(Load|Feed|Meta|Host)$' }).Count -eq 0)
$d = Call $S 'mgg_describe_view' @{ view = 'Licence_Action' }
Check 'T3 mgg_describe_view on an action list: rules with code, title, priority, what to do; caveats; feeds with freshness' (@($d.Obj.rules).Count -gt 0 -and @($d.Obj.rules | Where-Object { $_.rule -and $_.title -and $_.priority -and $_.whatToDo }).Count -gt 0 -and @($d.Obj.caveats).Count -ge 3 -and @($d.Obj.dependsOn.feeds).Count -gt 0 -and $d.Obj.dependsOn.stale -eq $true)
$d2 = Call $S 'mgg_describe_view' @{ view = 'Licence_Seat' }
Check 'T3 mgg_describe_view names the label columns (EntityLabel ...) and gives a meaning for the contract columns' (@($d2.Obj.labelColumns) -contains 'EntityLabel' -and @($d2.Obj.columns | Where-Object { $_.column -eq 'EntityLabel' -and $_.meaning -match 'never empty' }).Count -eq 1)
Check 'T3 mgg_describe_view says "no description recorded" where there is none rather than inventing one' (@($d2.Obj.columns | Where-Object { $_.meaning -eq 'no description recorded' }).Count -gt 0)
Check 'T3 NC mgg_describe_view of a view that is not offered is a tool error' ((Call $S 'mgg_describe_view' @{ view = 'Entra_User_Current' }).IsError)
$q = Call $S 'mgg_query_view' @{ view = 'Mgg_Action'; filters = @{ Pack = 'apps'; Priority = 1 }; order = @('Rule', 'ObjectName DESC'); limit = 5 }
$expectApps1 = @(Get-MggViewRows -Store $store -View Mgg_Action -Where ([ordered]@{ Pack = 'apps'; Priority = 1 })).Count
Check 'T4 mgg_query_view: equality filters, order, limit; the total comes from a count ("showing N of M")' ($q.Obj.data.rows.Count -eq 5 -and $q.Obj.provenance.totalRows -eq $expectApps1 -and $q.Obj.provenance.showing -eq "showing 5 of $expectApps1" -and @($q.Obj.data.rows | Where-Object { $_.Pack -ne 'apps' -or $_.Priority -ne 1 }).Count -eq 0)
Check 'T4 rows come back in the order asked for' (@($q.Obj.data.rows | ForEach-Object { $_.Rule }) -join ',' -eq ((@($q.Obj.data.rows | ForEach-Object { $_.Rule }) | Sort-Object { $_ } -CaseSensitive) -join ','))
Check 'T4 a number given as text still matches an integer column' ((Call $S 'mgg_query_view' @{ view = 'Mgg_Action'; filters = @{ Pack = 'apps'; Priority = '1' }; limit = 1 }).Obj.provenance.totalRows -eq $expectApps1)
Check 'T4 columns: only those asked for' (((Call $S 'mgg_query_view' @{ view = 'Mgg_Action'; columns = @('Rule', 'Priority'); limit = 1 }).Obj.data.columns -join ',') -eq 'Rule,Priority')
Check 'T4 an unfiltered query counts the whole view' ((Call $S 'mgg_query_view' @{ view = 'Mgg_Action'; limit = 1 }).Obj.provenance.totalRows -eq $actCount)
$ptxt = @('view', 'pack', 'filters', 'order', 'rowsReturned', 'totalRows', 'dataAsOf', 'stale', 'confidenceColumns', 'caveats', 'staleFeeds', 'truncatedBy', 'untrusted_text', 'demoStore', 'figureGroups', 'additiveTotals', 'notCollected')
Check 'C1 every data answer carries the provenance block with its fields (view, filters, rows of total, data as of, stale, confidence columns, caveats)' (@($ptxt | Where-Object { -not $q.Obj.provenance.Contains($_) }).Count -eq 0) (($ptxt | Where-Object { -not $q.Obj.provenance.Contains($_) }) -join ',')
Check 'C1 the row payload is marked untrusted_text' ($q.Obj.data.untrusted_text -eq $true)
$ql = Call $S 'mgg_query_view' @{ view = 'Licence_Pool'; limit = 2 }
Check 'C2 provenance: a stale pack is flagged with the feeds and the oldest source named' ($ql.Obj.provenance.stale -eq $true -and $ql.Obj.provenance.dataAsOf.feed -ne 'graph-report-mailbox-usage' -and @($ql.Obj.provenance.staleFeeds).Count -ge 1 -and (@($ql.Obj.provenance.staleFeeds) -join ',') -notmatch 'graph-report-mailbox-usage')
$qa = Call $S 'mgg_query_view' @{ view = 'App_Inventory'; limit = 2 }
Check 'C2 provenance: a fresh pack is not flagged' ($qa.Obj.provenance.stale -eq $false -and $qa.Obj.provenance.staleFeeds -match '^none')
$qo = Call $S 'mgg_query_view' @{ view = 'Mgg_ObjectEntity'; limit = 2 }
Check 'C2 provenance names the confidence columns present' (@($qo.Obj.provenance.confidenceColumns) -contains 'Confidence' -and @($qo.Obj.provenance.confidenceColumns) -contains 'Source')
$qr = Call $S 'mgg_query_view' @{ view = 'Licence_ReclaimCost'; limit = 2 }
$fg = @($qr.Obj.provenance.figureGroups | ForEach-Object { $_.name })
Check 'A1 the licence reclaim figures come as separate named objects (label, unit, meaning), not as sibling numeric columns of the row' ($fg -contains 'certain' -and $fg -contains 'checkFirst' -and $fg -contains 'attention' -and $qr.Obj.data.rows[0].figures.certain.label -eq 'Certain' -and $qr.Obj.data.rows[0].figures.checkFirst.unit -and $qr.Obj.data.rows[0].figures.checkFirst.meaning -and -not $qr.Obj.data.rows[0].Contains('ReclaimPerYear') -and -not $qr.Obj.data.rows[0].Contains('CheckPerYear') -and -not $qr.Obj.data.rows[0].Contains('SeatsFreed') -and $qr.Obj.data.rows[0].figures.certain.additive -eq $false -and $qr.Obj.provenance.additiveTotals -match '^none')
Check 'A1 a figure group never holds a number of another group, and the rows carry no total or sum key' (@($qr.Obj.data.rows | Where-Object { $_.Contains('total') -or $_.Contains('sum') -or $_.figures.Contains('total') }).Count -eq 0)
Check 'C2 provenance names the preview feeds behind a pack' (@($ql.Obj.provenance.caveats | Where-Object { $_.text -match 'preview' -and $_.text -match 'graph-user-licenses' }).Count -ge 1)
Check 'C2 a demo store says so in the caveats' (@($ql.Obj.provenance.caveats | Where-Object { $_.text -match 'demo store of invented data' }).Count -eq 1 -and $ql.Obj.provenance.demoStore -eq $true)
$nc = Call $S 'mgg_query_view' @{ view = 'Mgg_PackFreshness'; filters = @{ Pack = 'licences'; State = 'Never' } }
Check 'C3 the sites pack of the demo store has no table that no feed fills (the one placeholder, Spo_TenantSite, is evidence-only): the provenance names no "no feed registered"' (@((Call $S 'mgg_query_view' @{ view = 'Site_Inventory'; limit = 1 }).Obj.provenance.caveats | Where-Object { $_.text -match 'no feed registered' }).Count -eq 0)
$c3Db = Join-Path $tmp 'nofeed.db'
Copy-Item -LiteralPath $demoDb -Destination $c3Db
$o3 = @{} + $openArgs; $o3['Path'] = $c3Db
$s3 = Open-MggStore @o3
$null = Invoke-MggNonQuery -Store $s3 -Sql "UPDATE KeptResult SET Landing = Landing || ',nobody_fills_me' WHERE Report = 'sites'"
Close-MggStore -Store $s3
$S3 = New-Session @{} $c3Db
Check 'C3 "not collected": a pack with a table that no feed fills and that is not evidence-only says so in the provenance (the sites pack on a copy of the demo store with one such table added)' (@((Call $S3 'mgg_query_view' @{ view = 'Site_Inventory'; limit = 1 }).Obj.provenance.caveats | Where-Object { $_.text -match 'Not collected' -and $_.text -match 'no feed registered' }).Count -eq 1)
Close-MggStore -Store $S3.Store
# ---- R refusals
$cases = [ordered]@{
    'a view that is not offered (a setup table)'    = @{ view = 'Setup_LicenceRule' }
    'a landing table'                                 = @{ view = 'Entra_User' }
    'a landing table _Current view'                   = @{ view = 'Entra_User_Current' }
    'an engine table'                                 = @{ view = 'Load' }
    'a table name with a quote'                       = @{ view = 'Mgg_Action"; DROP TABLE Load;--' }
    'a path as the view'                              = @{ view = 'C:\Windows\win.ini' }
    'a SQL statement as the view'                     = @{ view = 'SELECT * FROM Meta' }
    'a column that is not in the view'                = @{ view = 'Mgg_Action'; filters = @{ NoSuchColumn = 1 } }
    'a filter key that is an operator'                = @{ view = 'Mgg_Action'; filters = @{ 'Priority >' = 1 } }
    'a filter key that is an expression'              = @{ view = 'Mgg_Action'; filters = @{ '1=1 OR Priority' = 1 } }
    'a filter value that is an object (an operator)'  = @{ view = 'Mgg_Action'; filters = @{ Priority = @{ '$gt' = 1 } } }
    'a filter value that is a list'                   = @{ view = 'Mgg_Action'; filters = @{ Priority = @(1, 2) } }
    'an order on an unknown column'                   = @{ view = 'Mgg_Action'; order = @('Nope') }
    'an order that is an expression'                  = @{ view = 'Mgg_Action'; order = @('Priority; DROP TABLE Load') }
    'columns that are not in the view'                = @{ view = 'Mgg_Action'; columns = @('Rule', 'Password') }
}
foreach ($k in $cases.Keys) { $c = Call $S 'mgg_query_view' $cases[$k]; Check "R1 refused: $k" ($c.IsError -or $c.Error) $c.Text.Substring(0, [Math]::Min(120, $c.Text.Length)) }
$sqlv = Call $S 'mgg_query_view' @{ view = 'Mgg_Action'; filters = @{ Rule = "x' OR '1'='1"; ObjectName = '1; DROP TABLE Load; --' } }
Check 'R2 a filter value that looks like SQL is a literal: it matches nothing and breaks nothing' (-not $sqlv.IsError -and $sqlv.Obj.provenance.totalRows -eq 0 -and $sqlv.Obj.data.rows -is [string] -and $sqlv.Obj.data.rows -match '^no row matches')
foreach ($v in 'C:\Windows\win.ini', '..\..\secrets', '/etc/passwd', '%TEMP%', '$(whoami)', 'x" OR 1=1 --') {
    $pc = Call $S 'mgg_query_view' @{ view = 'Mgg_Action'; filters = @{ ObjectName = $v } }
    Check "R2 a filter value '$v' matches nothing (a literal)" (-not $pc.IsError -and $pc.Obj.provenance.totalRows -eq 0)
}
Check 'R2 the store is intact after those values (the Load table still answers through a read-only handle)' ((Get-MggRowCount -Store $store -Table 'Load') -gt 0)
Check 'R3 the tools take no property that is not in their schema (an "sql" argument is -32602)' ((Send $S ('{"jsonrpc":"2.0","id":900,"method":"tools/call","params":{"name":"mgg_query_view","arguments":{"view":"Mgg_Action","sql":"select 1"}}}')).Msg.error.code -eq -32602)
# ---- caps
$S5 = New-Session @{ maxRows = 5 }
$c5 = Call $S5 'mgg_query_view' @{ view = 'Mgg_Action'; limit = 500 }
Check 'C4 ask.maxRows caps the rows and the answer says "showing N of M" with M from a count' ($c5.Obj.data.rows.Count -eq 5 -and $c5.Obj.provenance.truncatedBy -eq 'maxRows' -and $c5.Obj.provenance.showing -eq "showing 5 of $actCount")
$Sb = New-Session @{ maxBytes = 3000 }
$cb = Call $Sb 'mgg_query_view' @{ view = 'Mgg_Action'; limit = 200 }
Check 'C4 the byte cap cuts the rows and says so' ($cb.Obj.provenance.truncatedBy -eq 'maxBytes' -and $cb.Obj.data.rows.Count -lt 200 -and $cb.Obj.data.rows.Count -ge 1 -and $cb.Obj.provenance.showing -match "^showing $($cb.Obj.data.rows.Count) of $actCount$")
$Sc = New-Session @{ countCap = 100 }
$cc = Call $Sc 'mgg_query_view' @{ view = 'Mgg_Action'; filters = @{ Pack = 'sites' }; limit = 3 }
Check 'C4 where the filtered count passes ask.countCap the answer says "more than"' ($cc.Obj.provenance.totalIsExact -eq $false -and $cc.Obj.provenance.showing -eq 'showing 3 of more than 100')
Check 'C4 a settings mistake stops the start: unknown key, wrong type, out of range' ((@({ Get-MggAskSettings -Config @{ ask = @{ nope = 1 } } -ConfigDir $tmp -LogDir $tmp }, { Get-MggAskSettings -Config @{ ask = @{ maxRows = 'x' } } -ConfigDir $tmp -LogDir $tmp }, { Get-MggAskSettings -Config @{ ask = @{ maxRows = 0 } } -ConfigDir $tmp -LogDir $tmp }, { Get-MggAskSettings -Config @{ ask = @{ enabled = 'yes' } } -ConfigDir $tmp -LogDir $tmp }, { Get-MggAskSettings -Config @{ ask = @{ priorityWeights = @('nope') } } -ConfigDir $tmp -LogDir $tmp }) | Where-Object { try { & $_; $false } catch { $_.Exception.Message -match '^config: ask' } }).Count -eq 5)
$def = Get-MggAskSettings -Config @{} -ConfigDir $tmp -LogDir $tmp
Check 'C4 the defaults: disabled, no landing tables, 200 rows, people ranking off, masking off, log on' ($def.Enabled -eq $false -and $def.AllowLandingTables -eq $false -and $def.MaxRows -eq 200 -and $def.AllowPeopleRanking -eq $false -and $def.MaskPersons -eq $false -and $def.Log -and ($def.PriorityWeights -join ',') -eq 'high,age,total')

# ---- H hidden columns
$gp = Call $S 'mgg_query_view' @{ view = 'Group_Person'; limit = 2 }
Check 'H1 the default hidden columns (contact columns such as Mail) are never returned' (@($gp.Obj.data.columns) -notcontains 'Mail' -and @($gp.Obj.data.rows | Where-Object { $_.Contains('Mail') }).Count -eq 0 -and @($S.Ctx.HideList) -contains 'Mail')
Check 'H1 a filter, an order or a column request on a hidden column is refused' ((Call $S 'mgg_query_view' @{ view = 'Group_Person'; filters = @{ Mail = 'a@b' } }).IsError -and (Call $S 'mgg_query_view' @{ view = 'Group_Person'; order = @('Mail') }).IsError -and (Call $S 'mgg_query_view' @{ view = 'Group_Person'; columns = @('Mail') }).IsError)
Check 'H1 mgg_describe_view does not list a hidden column' (@((Call $S 'mgg_describe_view' @{ view = 'Group_Person' }).Obj.columns | Where-Object { $_.column -eq 'Mail' }).Count -eq 0)
$Sh = New-Session @{ hideColumns = @('DisplayName', 'UserPrincipalName') }
$gh = Call $Sh 'mgg_query_view' @{ view = 'Group_Person'; limit = 2 }
Check 'H2 ask.hideColumns replaces the default list: the named columns are gone, the others (here Mail) are back' (@($gh.Obj.data.columns) -notcontains 'DisplayName' -and @($gh.Obj.data.columns) -notcontains 'UserPrincipalName' -and @($gh.Obj.data.columns) -contains 'Mail')
$hp = Call $S 'mgg_person' @{ person = 'ava.eriksen@contoso.com' }
Check 'H3 mgg_person never returns a hidden column either' ((ConvertTo-Json $hp.Obj -Depth 20 -Compress) -notmatch '"Mail"')
# ---- findings, person, explain
$fi = Call $S 'mgg_findings' @{ pack = 'apps'; priority = 1; limit = 3 }
Check 'F0 mgg_findings: the open list for one pack and priority, with rule titles, what to do and provenance' ($fi.Obj.data.rows.Count -eq 3 -and @($fi.Obj.data.rows | Where-Object { -not $_.RuleTitle -or -not $_.WhatToDo }).Count -eq 0 -and $fi.Obj.provenance.view -eq 'Mgg_Action')
$one = $fi.Obj.data.rows[0]
$ob = Call $S 'mgg_findings' @{ objectKey = [string]$one.ObjectKey }
Check 'F0 mgg_findings with an object key: everything known about it across the contract views, each with provenance' (@($ob.Obj.sections | Where-Object { $_.view -eq 'Mgg_Action' -and $_.data.rows.Count -ge 1 }).Count -eq 1 -and @($ob.Obj.sections | Where-Object { -not $_.provenance }).Count -eq 0)
$fe = Call $S 'mgg_findings' @{ entity = 'Finance'; limit = 3 }
Check 'F0 mgg_findings by entity: joined in the server, with the confidence of the attribution' ($fe.Obj.data.rows.Count -eq 3 -and $fe.Obj.data.rows[0].EntityConfidence -and $fe.Obj.provenance.totalRows -gt 3)
Check 'T5 mgg_person: found by sign-in name, with licences, ownerships (sole-owner marks), identity, what would break, and what is NOT collected said explicitly' ($hp.Obj.person.signInName -eq 'ava.eriksen@contoso.com' -and @($hp.Obj.sections | Where-Object { $_.section -eq 'licences' }).Count -eq 1 -and @($hp.Obj.sections | Where-Object { $_.section -eq 'identity' }).Count -eq 1 -and (@($hp.Obj.notCollected) -join ' ') -match 'never collected' -and @($hp.Obj.sections | Where-Object { -not $_.provenance.dataAsOf }).Count -eq 0)
$ownerSec = $null
$hasOwner = Call $S 'mgg_query_view' @{ view = 'Mgg_Ownership'; filters = @{ IsSoleOwner = 1 }; limit = 20 }
$ownUpn = $null
if ($hasOwner.Obj.data.rows.Count -gt 0) { $ok = @($hasOwner.Obj.data.rows | Where-Object { $_.PersonKey -and $_.PersonKey -ne 'not stated' })[0].PersonKey; $own = Call $S 'mgg_person' @{ person = $ok }; $ownerSec = @($own.Obj.sections | Where-Object { $_.section -eq 'owns' })[0] }
Check 'T5 mgg_person: found by directory id too, and the ownership section carries the sole-owner mark' ($ownerSec -and $ownerSec.data.columns -contains 'IsSoleOwner' -and @($ownerSec.data.rows | Where-Object { $_.IsSoleOwner -eq 1 }).Count -ge 1) (($own.Obj.sections | ForEach-Object { $_.section }) -join ',' + ' / ' + ($ownerSec.data.rows | ConvertTo-Json -Compress -Depth 3))
Check 'T5 mgg_person: an unknown person is "found false" with a message, not an invented answer' ((Call $S 'mgg_person' @{ person = 'nobody.here@example.invalid' }).Obj.found -eq $false)
$ex = Call $S 'mgg_explain' @{ term = 'Check first' }
Check 'T6 mgg_explain: quotes the documents verbatim with file and line' ($ex.Obj.found -and @($ex.Obj.matches | Where-Object { $_.kind -eq 'docs' -and $_.file -and $_.line -and $_.quote -match '(?i)check first' }).Count -ge 1)
$line1 = @($ex.Obj.matches | Where-Object { $_.kind -eq 'docs' })[0]
$real = [IO.File]::ReadAllLines((Join-Path $root $line1.file))[$line1.line - 1]
Check 'T6 the quoted line is the line of that file' ($real.StartsWith($line1.quote.Replace(' ...', '')) -or $line1.quote.StartsWith($real.Substring(0, [Math]::Min(100, $real.Length))))
$rule = @($S.Ctx.Views.Keys | Where-Object { $S.Ctx.Views[$_].name -eq 'Group_Rule' }).Count
$er = Call $S 'mgg_explain' @{ term = 'NOOWNER' }
Check 'T6 mgg_explain: a rule code gives its title from the pack''s rule view' (@($er.Obj.matches | Where-Object { $_.kind -eq 'rule' -and $_.title }).Count -ge 1)
Check 'T6 mgg_explain: a column and a state ("6 Unmapped") are found' ((Call $S 'mgg_explain' @{ term = 'EntityLabel' }).Obj.found -and (Call $S 'mgg_explain' @{ term = '6 Unmapped' }).Obj.found)
Check 'T6 mgg_explain: an undocumented term says so instead of guessing' ((Call $S 'mgg_explain' @{ term = 'zzqqxx-not-a-term' }).Obj.found -eq $false)
Check 'T6 NC mgg_explain: a one-letter term is refused' ((Call $S 'mgg_explain' @{ term = 'a' }).IsError)

# ================================================================ M masking
$Sm1 = New-Session @{ maskPersons = $true }; $Sm2 = New-Session @{ maskPersons = $true }
$mq = { param($s) Call $s 'mgg_query_view' @{ view = 'Mgg_Ownership'; order = @('ObjectKey', 'PersonKey'); limit = 5 } }
$m1 = & $mq $Sm1; $m1b = & $mq $Sm1; $m2 = & $mq $Sm2
$clear = @(Get-MggViewRows -Store $store -View Mgg_Ownership -OrderBy 'ObjectKey', 'PersonKey' -Limit 5)
Check 'M1 with ask.maskPersons the person names come back as pseudonyms, never the real name' (@($m1.Obj.data.rows | Where-Object { $_.PersonName -notmatch '^Person-[0-9a-f]{6}$' }).Count -eq 0 -and $m1.Raw -notmatch [regex]::Escape([string]$clear[0].PersonName))
Check 'M2 the same person has the same pseudonym within a session' (($m1.Obj.data.rows | ForEach-Object { $_.PersonName }) -join ',' -eq (($m1b.Obj.data.rows | ForEach-Object { $_.PersonName }) -join ','))
Check 'M3 the pseudonym differs across sessions' ($m1.Obj.data.rows[0].PersonName -ne $m2.Obj.data.rows[0].PersonName)
Check 'M4 with ask.maskPersons mgg_person is not offered and cannot be called' (@((Send $Sm1 '{"jsonrpc":"2.0","id":901,"method":"tools/list"}').Msg.result.tools | Where-Object { $_.name -eq 'mgg_person' }).Count -eq 0 -and (Send $Sm1 '{"jsonrpc":"2.0","id":902,"method":"tools/call","params":{"name":"mgg_person","arguments":{"person":"x"}}}').Msg.error)
$mu = Call $Sm1 'mgg_query_view' @{ view = 'Licence_Person'; limit = 3 }
Check 'M5 sign-in names and display names are masked in other views too (UserPrincipalName becomes person-xxxxxx@masked.invalid)' (@($mu.Obj.data.rows | Where-Object { $_.UserPrincipalName -notmatch '^person-[0-9a-f]{6}@masked\.invalid$' -or $_.DisplayName -notmatch '^Person-' }).Count -eq 0)
$ma = Call $Sm1 'mgg_query_view' @{ view = 'Mgg_Action'; filters = @{ ObjectType = 'User' }; limit = 3 }
$clearUser = @(Get-MggViewRows -Store $store -View Mgg_Action -Where ([ordered]@{ ObjectType = 'User' }) -Limit 1)
Check 'M6 the name of a person object (ObjectName of a User finding) is masked' ($ma.Obj.data.rows.Count -eq 0 -or ($ma.Raw -notmatch [regex]::Escape([string]$clearUser[0].ObjectName)))

# ================================================================ L landing tables and the pack allow-list
$Sl = New-Session @{ allowLandingTables = $true }
$lq = Call $Sl 'mgg_query_view' @{ view = 'Entra_User_Current'; limit = 2 }
Check 'L1 with ask.allowLandingTables a landing view can be read, with provenance from its feed' (-not $lq.IsError -and $lq.Obj.data.rows.Count -eq 2 -and $lq.Obj.provenance.pack -eq 'landing' -and $lq.Obj.provenance.dataAsOf)
Check 'L1 NC the default refuses it (R1 above) and mgg_list_views shows no landing pack' (@((Call $S 'mgg_list_views').Obj.packs | Where-Object { $_.pack -eq 'landing' }).Count -eq 0 -and @((Call $Sl 'mgg_list_views').Obj.packs | Where-Object { $_.pack -eq 'landing' }).Count -eq 1)
Check 'L1 even then a table that is not a landing table (Setup_*, Load, Meta) is refused' ((Call $Sl 'mgg_query_view' @{ view = 'Meta' }).IsError -and (Call $Sl 'mgg_query_view' @{ view = 'Setup_LicenceRule' }).IsError)
$Sp = New-Session @{ packs = @('apps') }
$pl = Call $Sp 'mgg_list_views'
Check 'L2 ask.packs: only the allowed pack''s views are listed, others are refused' ((@($pl.Obj.packs | ForEach-Object { $_.pack } | Where-Object { $_ -ne 'contract' }) -join ',') -eq 'apps' -and (Call $Sp 'mgg_query_view' @{ view = 'Licence_Pool' }).IsError -and -not (Call $Sp 'mgg_query_view' @{ view = 'App_Inventory'; limit = 1 }).IsError)
$pa = Call $Sp 'mgg_query_view' @{ view = 'Mgg_Action'; limit = 1 }
Check 'L2 ask.packs also limits a contract view that has a Pack column (rows and counts)' ($pa.IsError -or ($pa.Obj.provenance.totalRows -eq @(Get-MggViewRows -Store $store -View Mgg_Action -Where ([ordered]@{ Pack = 'apps' })).Count)) "$($pa.Text.Substring(0,[Math]::Min(150,$pa.Text.Length)))"
Check 'L2 a Pack filter outside the allow-list returns nothing' ((Call $Sp 'mgg_query_view' @{ view = 'Mgg_Action'; filters = @{ Pack = 'sites' } }).Obj.provenance.totalRows -eq 0)
$po = Call $Sp 'mgg_priorities' @{ by = 'pack' }
Check 'L2 ask.packs also limits mgg_priorities' (@($po.Obj.ranked | ForEach-Object { $_.who } | Select-Object -Unique) -join ',' -eq 'apps')

# ================================================================ G the local log
$logFile = Join-Path $tmp 'ask-test.log'
$Sg = New-Session @{ log = $logFile }
$secret = [string]$clear[0].PersonName
$null = Call $Sg 'mgg_query_view' @{ view = 'Mgg_Ownership'; filters = @{ IsSoleOwner = 1 }; limit = 3 }
$null = Call $Sg 'mgg_overview'
$logLines = @(Get-Content -LiteralPath $logFile)
$l0 = ConvertFrom-MggJsonText -AsHashtable -Text $logLines[0]
Check 'G1 every call is logged: time, tool, view, filters, rows returned' ($logLines.Count -eq 2 -and $l0.time -and $l0.tool -eq 'mgg_query_view' -and $l0.view -eq 'Mgg_Ownership' -and $l0.filters -match 'IsSoleOwner' -and $l0.rowsReturned -eq 3)
Check 'G1 the log holds no row contents (no person name from the answer)' ((Get-Content -LiteralPath $logFile -Raw) -notmatch [regex]::Escape($secret))

# ================================================================ K catalogue
$catNames = @($catalogue.views | ForEach-Object { $_.name.ToLowerInvariant() } | Sort-Object)
$cur = Get-MggAskCurated -RepoDir $root
# A landing table is one a collector declares ("tables:" in the header of collectors\*.ps1). The feed registry (Get-MggFeedTable) only learns a table when a load wrote a row into it, so a table that exists but
# stayed empty in this demo build (Entra_ServicePrincipalKey at some seeds and scales: no keys were invented) is missing from the registry and was wrongly counted as a view. Both sources are used.
$declaredTables = @(Get-ChildItem -Path (Join-Path $root 'collectors') -Filter *.ps1 -File | ForEach-Object { foreach ($ln in (Get-Content -LiteralPath $_.FullName -TotalCount 40)) { if ($ln -match '^tables:\s*(.+)$') { $Matches[1] -split '[,\s]+' | Where-Object { $_ } } } } | ForEach-Object { $_.ToLowerInvariant() })
$feedTables = @(@(Get-MggFeedTable -Store $store | ForEach-Object { $_.TableName.ToLowerInvariant() }) + $declaredTables | Sort-Object -Unique)
$instNames = @(Get-MggTableList -Store $store | Where-Object { $n = $_.Name; @($cur.notOffered | Where-Object { $n -match $_ }).Count -eq 0 -and ($feedTables -notcontains $n.ToLowerInvariant()) } | ForEach-Object { $_.Name.ToLowerInvariant() } | Sort-Object)
$onlyInstalled = @($instNames | Where-Object { $catNames -notcontains $_ }); $onlyCat = @($catNames | Where-Object { $instNames -notcontains $_ })
Check 'K1 the catalogue covers exactly the installed views (minus the engine''s own tables, landing tables, setup tables, work views)' ($onlyInstalled.Count -eq 0 -and $onlyCat.Count -eq 0) ("only in store: $($onlyInstalled -join ',') / only in catalogue: $($onlyCat -join ',')")
Check 'K1b an empty landing table is still a landing table: Entra_ServicePrincipalKey is declared by its collector, so it is not counted as a view whatever the seed' ($declaredTables -contains 'entra_serviceprincipalkey')
$stray = @(@($instNames) + 'zz_stray_table' | Where-Object { $catNames -notcontains $_ })
Check 'K1b negative control: a table that is neither a view of the catalogue nor declared by a collector is still reported' ($stray -contains 'zz_stray_table')
$colBad = @(foreach ($v in $catalogue.views) { $live = @(Get-MggTableColumns -Store $store -Name $v.name); if ((@($v.columns | ForEach-Object { $_.name }) -join ',') -ne ($live -join ',')) { $v.name } })
Check 'K2 the columns in the catalogue are the columns of the installed views, in order' ($colBad.Count -eq 0) ($colBad -join ',')
Check 'K3 every catalogue view has a purpose line and a pack' (@($catalogue.views | Where-Object { -not $_.purpose -or -not $_.pack }).Count -eq 0)
$sqlNames = @(foreach ($f in Get-ChildItem (Join-Path $root 'reports') -Directory) { $p = Join-Path $f.FullName 'views.sql'; if (Test-Path $p) { Select-String -Path $p -Pattern '^CREATE VIEW (\w+)' | ForEach-Object { $_.Matches[0].Groups[1].Value.ToLowerInvariant() } } })
Check 'K4 every view of every pack''s views.sql that the store holds is in the catalogue (a new view cannot be forgotten)' (@($sqlNames | Where-Object { $n = $_; $instNames -contains $n -and $catNames -notcontains $n }).Count -eq 0)
$chk = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggAskCatalogue.ps1') -ConfigPath $demoCfg -Check 2>&1
Check 'K5 tools\New-MggAskCatalogue.ps1 -Check finds the committed file current' ($LASTEXITCODE -eq 0) ($chk -join ' ')
$tmpCat = Join-Path $tmp 'cat.json'
$null = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggAskCatalogue.ps1') -ConfigPath $demoCfg -Output $tmpCat
Check 'K5 the tool is deterministic: writing it again gives the same text (line ends aside)' ([IO.File]::ReadAllText($tmpCat).Replace("`r`n", "`n") -eq [IO.File]::ReadAllText((Join-Path $root 'src\ask\catalogue.json')).Replace("`r`n", "`n"))
Check 'K6 the pack views that have a comment in views.sql carry its first sentence as their purpose (Licence_Pool)' (@($catalogue.views | Where-Object { $_.name -eq 'Licence_Pool' })[0].purpose -match '^One row per licence the tenant has')

# ================================================================ F priorities (the demo store has the finding history, Mgg_FindingState; the store without it is group N)
function Get-Rows($P) { @($P.Obj.ranked) }
$p = Call $S 'mgg_priorities'
$pr = $p.Obj
Check 'F1 mgg_priorities answers by entity by default, top 10, with the ranking rule stated' ($pr.by -eq 'entity' -and @($pr.ranked).Count -eq 10 -and $pr.rankingRule -match 'high-priority findings, then age.*then total' -and $pr.provenance.rankingRuleUsed -eq $pr.rankingRule)
$rows = @($pr.ranked)
$sorted = $true
for ($i = 1; $i -lt $rows.Count; $i++) { $a = $rows[$i - 1]; $b = $rows[$i]; $ka = @($a.open.high, [long]$a.age.oldestOpenDays, $a.open.total); $kb = @($b.open.high, [long]$b.age.oldestOpenDays, $b.open.total); for ($j = 0; $j -lt 3; $j++) { if ($ka[$j] -gt $kb[$j]) { break }; if ($ka[$j] -lt $kb[$j]) { $sorted = $false; break } } }
Check 'F1 the rows are in the stated order (high first, then the age of the oldest open finding, then total)' $sorted
Check 'F1 rank numbers run 1..n' (((@($rows | ForEach-Object { $_.rank }) -join ',') -eq ((1..$rows.Count) -join ',')))
$allNamed = @($pr.ranked | ForEach-Object { $_.who })
Check 'F2 unmapped, unknown, tenant-wide and not-in-the-inventory are never ranked among named units' (@($allNamed | Where-Object { $_ -match '(?i)unmapped|unknown|tenant-wide|not in the inventory|not in scope' }).Count -eq 0)
$nb = $pr.nobodyIsYetResponsible
Check 'F2 they come in their own section "Nobody is yet responsible for these", with their size' ($nb.title -eq 'Nobody is yet responsible for these' -and $nb.findings -gt 0 -and @($nb.groups).Count -ge 2 -and $nb.shareOfAllOpen -gt 0 -and $nb.note -match 'itself a finding')
$nbWho = @($nb.groups | ForEach-Object { $_.who }) -join ' | '
Check 'F2 the section names the reasons (6 Unmapped, 7 Unknown, Tenant-wide)' ($nbWho -match '6 Unmapped' -and $nbWho -match '7 Unknown' -and $nbWho -match 'Tenant-wide') $nbWho
$allOpenJ = $nb.findings + ((@($pr.ranked) | ForEach-Object { $_.open.total } | Measure-Object -Sum).Sum)
Check 'F2 named rows plus the nobody section never exceed the open list (nothing counted twice) when all rows are shown' ($allOpenJ -le $actCount) "$allOpenJ vs $actCount"
$pAll = Call $S 'mgg_priorities' @{ top = 100 }
$sum = $pAll.Obj.nobodyIsYetResponsible.findings + ((@($pAll.Obj.ranked) | ForEach-Object { $_.open.total } | Measure-Object -Sum).Sum)
Check 'F2 with every named row shown, named + nobody equals the open list exactly' ($sum -eq $actCount) "$sum vs $actCount"
$weakRow = @(@($rows) + @($pAll.Obj.ranked) | Where-Object { $_.attribution.weak })[0]
if (-not $weakRow) { $Sw = New-Session @{ weakConfidence = @(2, 4, 5) }; $weakRow = @((Call $Sw 'mgg_priorities' @{ top = 100 }).Obj.ranked | Where-Object { $_.attribution.weak })[0] }   # since the identity findings are keyed like the entities, the demo places most findings by the account's own attribute: the setting that decides what is weak is then widened to say so
Check 'F3 a row whose attribution is weak says so in its sentence, with the figures, and carries the confidence counts' ($weakRow -and $weakRow.sentence -match 'attribution is weak: \d+ of \d+ placed by majority or by name' -and $weakRow.attribution.byConfidence.Count -ge 1)
Check 'F3 every named row carries the confidence of the attribution' (@($rows | Where-Object { -not $_.attribution -or $_.attribution.kind -ne 'entity' -or $null -eq $_.attribution.weakFindings }).Count -eq 0)
Check 'F4 with the finding history the age is a number (days) and the sentence names it; the provenance says the history is present' (@($rows | Where-Object { $_.age.oldestOpenDays -isnot [long] -and $_.age.oldestOpenDays -isnot [int] -or $_.age.olderThan30Days -isnot [long] -and $_.age.olderThan30Days -isnot [int] }).Count -eq 0 -and @($rows | Where-Object { $_.sentence -notmatch 'the oldest has been open \d+ days' }).Count -eq 0 -and $pr.provenance.findingHistory -match '^present')
Check 'F4 with the finding history observed, accepted and unknown findings are counted apart (numbers, not the words "cannot be told apart")' (@($rows | Where-Object { $_.notCountedAgainstAnyone -isnot [System.Collections.IDictionary] }).Count -eq 0)
$moneyRow = @($rows | Where-Object { $_.licenceMoney -is [System.Collections.IDictionary] -and $_.licenceMoney.certain.byCurrency -isnot [string] -and $_.licenceMoney.checkFirst.byCurrency -isnot [string] })[0]
Check 'F5 licence money: Certain and Check first are separate named objects with label, unit and meaning, each with its currency, and there is no combined figure' ($moneyRow -and $moneyRow.licenceMoney.certain.label -eq 'Certain' -and $moneyRow.licenceMoney.checkFirst.label -eq 'Check first' -and $moneyRow.licenceMoney.certain.unit -and $moneyRow.licenceMoney.checkFirst.meaning -and @($moneyRow.licenceMoney.certain.byCurrency)[0].currency -and @($moneyRow.licenceMoney.checkFirst.byCurrency)[0].currency -and $moneyRow.sentence -match 'separate, not added' -and -not $moneyRow.licenceMoney.Contains('total') -and -not $moneyRow.licenceMoney.Contains('sum') -and $moneyRow.licenceMoney.certain.additive -eq $false)$pk = Call $S 'mgg_priorities' @{ by = 'pack'; top = 100 }
$allMoney = @($rows | Where-Object { $_.licenceMoney -is [System.Collections.IDictionary] })
Check 'F5 no row carries a figure that is the sum of Certain and Check first (a combined amount would equal both added)' (@($allMoney | Where-Object { $m = $_.licenceMoney; $cert = (@($m.certain.byCurrency) | Where-Object { $_ -isnot [string] } | Measure-Object perYear -Sum).Sum; $chk = (@($m.checkFirst.byCurrency) | Where-Object { $_ -isnot [string] } | Measure-Object perYear -Sum).Sum; $cert -and $chk -and ($_.sentence -match [regex]::Escape([string]($cert + $chk) + ' ')) }).Count -eq 0)
$pk = Call $S 'mgg_priorities' @{ by = 'pack'; top = 100 }
Check 'F5 where no pack states money the row says "not priced", not zero' (@($pk.Obj.ranked | Where-Object { $_.licenceMoney -is [string] -and $_.licenceMoney -match '^not priced' }).Count -ge 5)
# the sentence holds only figures present in its row
function Get-RowNumbers($Row) {
    $set = [System.Collections.Generic.HashSet[string]]::new()
    $walk = $null
    $walk = { param($v) if ($null -eq $v) { return }; if ($v -is [System.Collections.IDictionary]) { foreach ($k in $v.Keys) { if ($k -ne 'sentence') { & $walk $v[$k] } } } elseif ($v -is [System.Collections.IList]) { foreach ($x in $v) { & $walk $x } } elseif ($v -is [long] -or $v -is [int] -or $v -is [double]) { [void]$set.Add(([double]$v).ToString([Globalization.CultureInfo]::InvariantCulture)) } elseif ($v -is [string]) { foreach ($m in [regex]::Matches($v, '\d+(\.\d+)?')) { [void]$set.Add($m.Value) } } }
    & $walk $Row
    $set
}
$badSentence = @()
foreach ($r in @($pAll.Obj.ranked) + @($pAll.Obj.nobodyIsYetResponsible.groups)) {
    $have = [System.Collections.Generic.HashSet[string]]::new([string[]]@(Get-RowNumbers $r))
    $nc = $r.notCountedAgainstAnyone; if ($nc -is [System.Collections.IDictionary]) { [void]$have.Add(([double]($nc.observed + $nc.accepted + $nc.unknown)).ToString([Globalization.CultureInfo]::InvariantCulture)) }
    foreach ($m in [regex]::Matches(($r.sentence -replace 'figures as of \d{4}-\d{2}-\d{2}', '' -replace 'older than (30|90) days', 'older than N days'), '\d+(\.\d+)?')) { if (-not $have.Contains($m.Value) -and -not $have.Contains(([double]$m.Value).ToString([Globalization.CultureInfo]::InvariantCulture))) { $badSentence += "$($r.who): $($m.Value)" } }
}
Check 'F6 every figure in a row''s sentence is a figure of that row (the sentence is composed, not invented)' ($badSentence.Count -eq 0) ($badSentence -join '; ')
Check 'F6 the sentence names the data date, and "(stale)" when the row rests on stale data' (@($pAll.Obj.ranked | Where-Object { $_.sentence -notmatch 'figures as of \d{4}-\d{2}-\d{2}' }).Count -eq 0 -and @($pAll.Obj.ranked | Where-Object { $_.onStaleData -gt 0 -and $_.sentence -notmatch '\(stale\)' }).Count -eq 0)
Check 'F7 the closing line of the answer is the product caveat (last content item and in the structure)' ($p.Content[-1].text -eq 'These are signals to open a conversation, not proof of fault.' -and $pr.closing -eq $p.Content[-1].text)
$pw = Call $S 'mgg_priorities' @{ by = 'entity'; top = 100 }
$Sw = New-Session @{ priorityWeights = @('total', 'high') }
$pwt = Call $Sw 'mgg_priorities' @{ top = 100 }
$totals = @($pwt.Obj.ranked | ForEach-Object { $_.open.total })
Check 'F8 ask.priorityWeights changes the rule (total first) and the provenance names the rule used' (($totals -join ',') -eq ((@($totals) | Sort-Object { - $_ }) -join ',') -and $pwt.Obj.provenance.rankingRuleUsed -match '^Ranked by: total open findings, then number of high-priority' -and $pwt.Obj.rankingRule -ne $pw.Obj.rankingRule)
$pg = Call $S 'mgg_priorities' @{ by = 'entityGroup'; top = 100 }
Check 'F9 by entityGroup: groups are ranked, "(no group)" and the no-entity words never are; they go to the nobody section' (@($pg.Obj.ranked | Where-Object { $_.who -match '(?i)no group|unmapped|unknown|tenant-wide' }).Count -eq 0 -and (@($pg.Obj.nobodyIsYetResponsible.groups | ForEach-Object { $_.who }) -join '|') -match '6 Unmapped')
Check 'F9 by pack and by rule: rows exist, a rule row is named with its title; money is "not priced" for a pack that states none' (@($pk.Obj.ranked).Count -ge 8 -and @($pk.Obj.ranked | Where-Object { $_.who -eq 'apps' -and $_.licenceMoney -match 'not priced' }).Count -eq 1 -and @((Call $S 'mgg_priorities' @{ by = 'rule'; pack = 'groups'; top = 3 }).Obj.ranked | Where-Object { $_.who -match '^groups: \w+ - ' }).Count -eq 3)
Check 'F10 mgg_priorities with pack filter only counts that pack' (@((Call $S 'mgg_priorities' @{ pack = 'groups'; top = 100 }).Obj.ranked | ForEach-Object { $_.packs } | Select-Object -Unique) -join ',' -eq 'groups')
# people ranking
$po = Call $S 'mgg_priorities' @{ by = 'owner' }
Check 'F11 ranking named people is refused by default (ask.allowPeopleRanking is false)' ($po.IsError -and $po.Text -match 'allowPeopleRanking')
$Sa = New-Session @{ allowPeopleRanking = $true }
$oa = Call $Sa 'mgg_priorities' @{ by = 'owner'; top = 5 }
$ownerSample = @(Get-MggViewRows -Store $store -View Mgg_Ownership -Limit 1)[0].PersonName
Check 'F11 with ask.allowPeopleRanking people come back, and the objects without an owner or with only gone owners are in the nobody section' (-not $oa.IsError -and @($oa.Obj.ranked).Count -eq 5 -and @($oa.Obj.nobodyIsYetResponsible.groups | Where-Object { $_.who -match 'No owner|disabled or gone' }).Count -ge 1 -and $oa.Obj.ranked[0].attribution.kind -eq 'owner')
$Sam = New-Session @{ allowPeopleRanking = $true; maskPersons = $true }
$om = Call $Sam 'mgg_priorities' @{ by = 'owner'; top = 5 }
$names = @(Get-MggViewRows -Store $store -View Mgg_Ownership | ForEach-Object { [string]$_.PersonName } | Where-Object { $_ } | Select-Object -Unique)
$leak = @($names | Where-Object { $om.Raw.Contains($_) })
Check 'F12 people ranking obeys ask.maskPersons: pseudonyms only, no real name anywhere in the answer' (-not $om.IsError -and @($om.Obj.ranked | Where-Object { $_.who -notmatch '^Person-[0-9a-f]{6}$' }).Count -eq 0 -and $leak.Count -eq 0) ($leak -join ',')
$Sd = New-Session @{ allowPeopleRanking = $true; disableTools = @('mgg_person') }
Check 'F13 people ranking is disabled together with mgg_person (ask.disableTools)' ((Call $Sd 'mgg_priorities' @{ by = 'owner' }).IsError -and @((Send $Sd '{"jsonrpc":"2.0","id":903,"method":"tools/list"}').Msg.result.tools | Where-Object { $_.name -eq 'mgg_person' }).Count -eq 0)
$pn = Call $S 'mgg_priorities' @{ by = 'bogus' }
Check 'F14 NC an unknown "by" is refused by the schema' ($pn.Error.code -eq -32602)

# ================================================================ N a store without the finding history (a COPY of the demo store with Mgg_FindingState dropped: what an engine older than the findings loop wrote)
$noDb = Join-Path $tmp 'nohist.db'
Copy-Item -LiteralPath $demoDb -Destination $noDb
$onw = @{} + $openArgs; $onw['Path'] = $noDb
$nstore = Open-MggStore @onw
$null = Invoke-MggNonQuery -Store $nstore -Sql 'DROP VIEW IF EXISTS Mgg_FindingState'
Close-MggStore -Store $nstore
$Sn = New-Session @{} $noDb
$ovn = Call $Sn 'mgg_overview'
Check 'N1 mgg_overview without the history: says it is absent (ages are not known, never zero) and lists the optional engine view as absent' (-not $Sn.Ctx.HasFindingState -and $ovn.Obj.findingHistory -match 'absent' -and $ovn.Obj.optionalEngineViews.Mgg_FindingState -eq $false)
$pnh = Call $Sn 'mgg_priorities' @{ top = 100 }
$nrows = @($pnh.Obj.ranked)
Check 'N2 without a finding history the age is "age not known" - never zero' ($nrows.Count -gt 0 -and @($nrows | Where-Object { $_.age.oldestOpenDays -ne 'age not known' -or $_.age.olderThan30Days -ne 'age not known' }).Count -eq 0 -and @($nrows | Where-Object { $_.sentence -notmatch 'age not known' }).Count -eq 0 -and $pnh.Obj.provenance.findingHistory -match 'absent')
Check 'N2 without a finding history the row says observed/accepted/unknown cannot be told apart (not a zero)' (@($nrows | Where-Object { $_.notCountedAgainstAnyone -isnot [string] }).Count -eq 0)
Check 'N3 without the history named + nobody still equals the open list' (($pnh.Obj.nobodyIsYetResponsible.findings + ($nrows | ForEach-Object { $_.open.total } | Measure-Object -Sum).Sum) -eq $actCount)
Check 'N4 the history view is not offered when the store does not have it' ((Call $Sn 'mgg_query_view' @{ view = 'Mgg_FindingState'; limit = 1 }).IsError -and -not (@((Call $Sn 'mgg_list_views').Obj.packs | ForEach-Object { $_.views | ForEach-Object { $_.view } }) -contains 'Mgg_FindingState'))
Close-MggStore -Store $Sn.Store
# ================================================================ Y priorities with a finding history (a COPY of the demo store with a tiny Mgg_FindingState)
$histDb = Join-Path $tmp 'hist.db'
Copy-Item -LiteralPath $demoDb -Destination $histDb
$oaw = @{} + $openArgs; $oaw['Path'] = $histDb
$wstore = Open-MggStore @oaw
$fs = @"
CREATE VIEW Mgg_FindingState AS
SELECT Pack, Rule, ObjectType, ObjectKey, ObjectName, Priority, Detail, WhatToDo,
       CASE WHEN (length(ObjectKey) % 17) = 0 THEN 'Observed' WHEN (length(ObjectKey) % 19) = 0 THEN 'Accepted' ELSE 'Open' END AS State,
       '2026-01-01T00:00:00Z' AS FirstSeenUtc, '2026-12-24T12:00:00Z' AS LastSeenUtc, NULL AS ClosedUtc,
       ((unicode(substr(ObjectKey, 1, 1)) * 7 + unicode(substr(ObjectKey, 2, 1))) % 130) AS DaysOpen,
       NULL AS ExceptionReason, NULL AS ExceptionApprovedBy, NULL AS ExceptionEndsOn, '2026-12-24T12:00:00Z' AS DataAsOfUtc,
       CASE WHEN Pack = 'licences' THEN 1 ELSE 0 END AS DataIsStale
FROM Mgg_Action
UNION ALL
SELECT 'apps', 'GONE', 'Application', 'closed-key', 'Closed one', 1, '', '', 'Closed', '2026-01-01T00:00:00Z', '2026-02-01T00:00:00Z', '2026-02-01T00:00:00Z', 31, NULL, NULL, NULL, '2026-02-01T00:00:00Z', 0
"@
$null = Invoke-MggNonQuery -Store $wstore -Sql 'DROP VIEW IF EXISTS Mgg_FindingState'      # the demo store has the engine's own history now; this group wants a tiny one with known ages
$null = Invoke-MggNonQuery -Store $wstore -Sql $fs
Close-MggStore -Store $wstore
$Sy = New-Session @{} $histDb
$ovh = Call $Sy 'mgg_overview'
Check 'Y1 the finding history is detected when the view exists (not required without it)' ($Sy.Ctx.HasFindingState -and $ovh.Obj.findingHistory -match '^present' -and $ovh.Obj.optionalEngineViews.Mgg_FindingState -eq $true)
$yp = Call $Sy 'mgg_priorities' @{ top = 100 }
$yrows = @($yp.Obj.ranked)
$jfStore = Open-MggStore @oaw -ReadOnly; $script:openStores.Add($jfStore); $jf = @(Get-MggViewRows -Store $jfStore -View Mgg_FindingState)
$ents = @{}; foreach ($e in Get-MggViewRows -Store $store -View Mgg_ObjectEntity) { $ents[("$($e.Pack)|$($e.ObjectType)|$($e.ObjectKey)").ToLowerInvariant()] = $e }
$licE = @{}; foreach ($e in Get-MggViewRows -Store $store -View Licence_ActionEntity) { $licE[("$($e.Pack)|$($e.Rule)|$($e.ObjectType)|$($e.ObjectKey)").ToLowerInvariant()] = $e }
$byEnt = @{}
foreach ($f in $jf) { if ($f.State -eq 'Closed') { continue }; $e = $ents[("$($f.Pack)|$($f.ObjectType)|$($f.ObjectKey)").ToLowerInvariant()]; if (-not $e) { $le = $licE[("$($f.Pack)|$($f.Rule)|$($f.ObjectType)|$($f.ObjectKey)").ToLowerInvariant()]; if ($le) { $e = [pscustomobject]@{ Entity = $le.Entity; Confidence = $le.EntityConfidence } } }; if (-not $e -or [string]$e.Entity -eq '' -or $e.Confidence -match '^[67]') { continue }; $k = [string]$e.Entity; if (-not $byEnt.ContainsKey($k)) { $byEnt[$k] = @() }; $byEnt[$k] += $f }
$exp = $byEnt['Finance']; $expOpen = @($exp | Where-Object { $_.State -eq 'Open' })
$fin = @($yrows | Where-Object { $_.who -eq 'Finance' })[0]
Check 'Y2 with the history the oldest age is the true maximum of DaysOpen of the entity''s open findings' ($fin -and $fin.age.oldestOpenDays -eq [long](($expOpen | ForEach-Object { [long]$_.DaysOpen } | Measure-Object -Maximum).Maximum)) "$($fin.age.oldestOpenDays)"
Check 'Y2 older-than-30 and older-than-90 counts are correct' ($fin.age.olderThan30Days -eq @($expOpen | Where-Object { [long]$_.DaysOpen -gt 30 }).Count -and $fin.age.olderThan90Days -eq @($expOpen | Where-Object { [long]$_.DaysOpen -gt 90 }).Count)
Check 'Y3 Observed and Accepted findings are not counted against anyone and are shown as their own counts' ($fin.open.total -eq $expOpen.Count -and $fin.notCountedAgainstAnyone.observed -eq @($exp | Where-Object { $_.State -eq 'Observed' }).Count -and $fin.notCountedAgainstAnyone.accepted -eq @($exp | Where-Object { $_.State -eq 'Accepted' }).Count) "total $($fin.open.total)/$($expOpen.Count) obs $($fin.notCountedAgainstAnyone.observed)/$(@($exp | Where-Object { $_.State -eq 'Observed' }).Count) acc $($fin.notCountedAgainstAnyone.accepted)/$(@($exp | Where-Object { $_.State -eq 'Accepted' }).Count)"
Check 'Y3 a Closed finding is in no count' (@($yp.Obj.ranked + @($yp.Obj.nobodyIsYetResponsible.groups) | Where-Object { $_.topRules | Where-Object { $_.rule -eq 'GONE' } }).Count -eq 0)
Check 'Y4 the sentence now names the age' ($fin.sentence -match "the oldest has been open $($fin.age.oldestOpenDays) days")
$ordOk = $true
for ($i = 1; $i -lt $yrows.Count; $i++) { $a = $yrows[$i - 1]; $b = $yrows[$i]; $ka = @($a.open.high, [long]$a.age.oldestOpenDays, $a.open.total); $kb = @($b.open.high, [long]$b.age.oldestOpenDays, $b.open.total); for ($j = 0; $j -lt 3; $j++) { if ($ka[$j] -gt $kb[$j]) { break }; if ($ka[$j] -lt $kb[$j]) { $ordOk = $false; break } } }
Check 'Y5 the rows are in the stated order: high count, then age, then total' $ordOk
$yStale = @($yrows | Where-Object { $_.packs -contains 'licences' })
Check 'Y6 findings that the history marks as resting on stale data are counted per row, and the sentence says so' (@($yStale | Where-Object { $_.onStaleData -gt 0 -and $_.sentence -match 'rest on stale data' }).Count -ge 1)
$yo = Call $Sy 'mgg_priorities' @{ by = 'pack'; top = 3 }
Check 'Y7 provenance names the history as a source' (@($yo.Obj.provenance.sources) -contains 'Mgg_FindingState' -and $yo.Obj.provenance.findingHistory -match '^present')
$yf = Call $Sy 'mgg_findings' @{ pack = 'apps'; limit = 2 }
Check 'Y8 mgg_findings still works with the history view present' (-not $yf.IsError -and $yf.Obj.data.rows.Count -eq 2)
$yv = Call $Sy 'mgg_query_view' @{ view = 'Mgg_FindingState'; filters = @{ State = 'Observed' }; limit = 2 }
Check 'Y9 the history view is offered as a contract view, detected without a catalogue entry' (-not $yv.IsError -and $yv.Obj.provenance.pack -eq 'contract')

# the engine's own finding history (the demo store, no copy): ages by pack are the true maxima of its DaysOpen
$realState = @(Get-MggViewRows -Store $store -View Mgg_FindingState)
$packRows = @((Call $S 'mgg_priorities' @{ by = 'pack'; top = 100 }).Obj.ranked)
$ageBad = @(foreach ($pr1 in $packRows) { $open1 = @($realState | Where-Object { $_.State -eq 'Open' -and $_.Pack -eq $pr1.who }); if ($open1.Count -gt 0) { $mx = [long](($open1 | ForEach-Object { [long]$_.DaysOpen } | Measure-Object -Maximum).Maximum); if ($pr1.age.oldestOpenDays -ne $mx -or $pr1.open.total -ne $open1.Count) { "$($pr1.who): $($pr1.age.oldestOpenDays)/$mx" } } })
Check 'Y10 on the engine''s own Mgg_FindingState (the demo store) each pack''s oldest age is the true maximum of DaysOpen of its Open findings, and its open count is the count of Open rows' ($packRows.Count -ge 8 -and $ageBad.Count -eq 0) ($ageBad -join '; ')
Check 'Y10 the engine''s own history has findings that are not Open (observed, accepted or closed) and the answers do not count them as open' (@($realState | Where-Object { $_.State -ne 'Open' }).Count -gt 0 -and (@($packRows | ForEach-Object { $_.open.total } | Measure-Object -Sum).Sum) -eq @($realState | Where-Object { $_.State -eq 'Open' }).Count)
# ================================================================ S whole-process sessions
function Invoke-Session([string]$Cfg, [string[]]$Lines, [int]$TimeoutMs = 120000) {
    $psi = [Diagnostics.ProcessStartInfo]::new($pwsh)
    foreach ($a in '-NoProfile', '-File', (Join-Path $root 'src\Start-MggAskServer.ps1'), '-ConfigPath', $Cfg) { $psi.ArgumentList.Add($a) }
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.UseShellExecute = $false
    $psi.StandardOutputEncoding = [Text.UTF8Encoding]::new($false); $psi.StandardErrorEncoding = [Text.UTF8Encoding]::new($false)
    $p = [Diagnostics.Process]::Start($psi)
    $stdoutTask = $p.StandardOutput.ReadToEndAsync(); $stderrTask = $p.StandardError.ReadToEndAsync()
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes(($Lines -join "`n") + "`n")
    $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length); $p.StandardInput.BaseStream.Flush(); $p.StandardInput.Close()
    if (-not $p.WaitForExit($TimeoutMs)) { try { $p.Kill() } catch { } }
    [pscustomobject]@{ Exit = $p.ExitCode; Out = $stdoutTask.Result; Err = $stderrTask.Result }
}
$sessLines = @(
    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}',
    '{"jsonrpc":"2.0","method":"notifications/initialized"}',
    '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"mgg_overview","arguments":{}}}',
    '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mgg_query_view","arguments":{"view":"Mgg_Action","limit":3}}}',
    '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"mgg_priorities","arguments":{"top":3}}}',
    'not json at all',
    '{"jsonrpc":"2.0","id":5,"method":"resources/list"}',
    '{"jsonrpc":"2.0","id":6,"method":"ping"}'
)
$hashBefore = (Get-FileHash -LiteralPath $demoDb -Algorithm SHA256).Hash
$cfgOn = Write-Config @{ enabled = $true; log = $false } 'session-on.json'
$ses = Invoke-Session $cfgOn $sessLines
$hashAfter = (Get-FileHash -LiteralPath $demoDb -Algorithm SHA256).Hash
$outLines = @($ses.Out -split "`n" | Where-Object { $_ -ne '' })
$parsed = @($outLines | ForEach-Object { try { ConvertFrom-MggJsonText -AsHashtable -Text $_ } catch { $null } })
Check 'S1 the server exits 0 when the input ends' ($ses.Exit -eq 0) "exit $($ses.Exit): $($ses.Err)"
Check 'S2 standard output holds only protocol messages: every line is a JSON-RPC message, one per request that has an id (7 responses for 7 ids/errors)' ($outLines.Count -eq 7 -and @($parsed | Where-Object { $_ -eq $null -or $_['jsonrpc'] -ne '2.0' }).Count -eq 0) "$($outLines.Count) lines"
Check 'S2 no line of standard output carries a carriage return, a BOM or a log prefix' ($ses.Out -notmatch "`r" -and $ses.Out[0] -eq '{' -and $ses.Out -notmatch 'mgg-ask:')
Check 'S3 diagnostics went to standard error' ($ses.Err -match 'mgg-ask: ready')
Check 'S4 the malformed line got a -32700 and the session went on' (@($parsed | Where-Object { $_['error'] -and $_['error']['code'] -eq -32700 }).Count -eq 1 -and @($parsed | Where-Object { $_['id'] -eq 6 }).Count -eq 1)
Check 'S5 the store file is byte-for-byte the same after a session (SHA-256 before and after)' ($hashBefore -eq $hashAfter) "$hashBefore / $hashAfter"
$ro = $null
try { $oaRo = @{} + $openArgs; $oaRo['Path'] = $demoDb; $roStore = Open-MggStore @oaRo -ReadOnly; Check 'S6 the session store handle is read-only' ($roStore.ReadOnly -eq $true -and $S.Store.ReadOnly -eq $true); Close-MggStore -Store $roStore } catch { Check 'S6 read-only open' $false $_.Exception.Message }
Check 'S6 NC a session cannot be made on a writable handle' ((@({ $w = Open-MggStore @oaw; try { New-MggAskSession -Store $w -Settings (Get-MggAskSettings -Config @{ ask = @{ enabled = $true } } -ConfigDir $tmp -LogDir $tmp) -RepoDir $root -Demo $true } finally { Close-MggStore -Store $w } }) | Where-Object { try { & $_; $false } catch { $_.Exception.Message -match 'read-only' } }).Count -eq 1)
$cfgOff = Write-Config @{ enabled = $false } 'session-off.json'
$off = Invoke-Session $cfgOff @($sessLines[0])
Check 'S7 ask.enabled false: the server refuses to start (exit 2), says why on standard error, writes nothing to standard output' ($off.Exit -eq 2 -and $off.Err -match 'switched off' -and $off.Out -eq '')
$cfgNone = Write-Config $null 'session-none.json'
$none = Invoke-Session $cfgNone @($sessLines[0])
Check 'S7 no ask section at all: the same refusal (the default is off)' ($none.Exit -eq 2 -and $none.Err -match 'switched off' -and $none.Out -eq '')
$cfgBad = Write-Config @{ enabled = $true; bogus = 1 } 'session-bad.json'
$bad = Invoke-Session $cfgBad @($sessLines[0])
Check 'S7 an unknown ask setting stops the start (exit 2)' ($bad.Exit -eq 2 -and $bad.Err -match 'unknown key')
$missing = Invoke-Session (Join-Path $tmp 'nope.json') @()
Check 'S7 a missing config stops the start (exit 2)' ($missing.Exit -eq 2)
$cfgMask = Write-Config @{ enabled = $true; maskPersons = $true; log = $false } 'session-mask.json'
$sm1 = Invoke-Session $cfgMask @($sessLines[0], $sessLines[1], '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"mgg_query_view","arguments":{"view":"Mgg_Ownership","order":["ObjectKey","PersonKey"],"limit":2}}}')
$sm2 = Invoke-Session $cfgMask @($sessLines[0], $sessLines[1], '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"mgg_query_view","arguments":{"view":"Mgg_Ownership","order":["ObjectKey","PersonKey"],"limit":2}}}')
$n1 = [regex]::Match($sm1.Out, 'Person-[0-9a-f]{6}').Value; $n2 = [regex]::Match($sm2.Out, 'Person-[0-9a-f]{6}').Value
Check 'S8 masking is different across separate sessions of the whole program' ($n1 -and $n2 -and $n1 -ne $n2) "$n1 / $n2"

} finally {
    foreach ($h in $script:openStores) { try { Close-MggStore -Store $h } catch { } }
    Remove-MggTestTemp $tmp
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
