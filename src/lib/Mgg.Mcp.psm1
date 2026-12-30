# Mgg.Mcp.psm1 - the Model Context Protocol, server side, over standard input/output (docs\ask.md).
# JSON-RPC 2.0, one message per line, UTF-8. This module knows the protocol and nothing about MGG: tools, resources and instructions are handed to it.
# It opens no socket and no file, reads no store and writes nothing but the response lines it returns. No package is used.
#
# Implemented: protocol version 2025-06-18 (also answers an older one a client asks for: 2025-03-26, 2024-11-05, with the same messages).
#   initialize, notifications/initialized, ping, tools/list, tools/call, resources/list, resources/read.
# NOT implemented (answered with method-not-found or ignored, as stated): prompts, logging/setLevel, completion, resources/subscribe and templates,
#   sampling, roots and elicitation (client features), progress and cancellation (a call is answered when it is done), JSON-RPC batches (2025-06-18 removed them: an array is an invalid request),
#   list-changed notifications (the lists are fixed for the life of the server).
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:Latest    = '2025-06-18'
$script:Supported = @('2025-06-18', '2025-03-26', '2024-11-05')
$script:MaxRequestChars = 1048576          # one request line; a larger one is refused with -32600 and never parsed

$script:Runtime = Join-Path $PSScriptRoot 'Mgg.Runtime.psm1'
Import-Module $script:Runtime -DisableNameChecking -Scope Local

function Get-MggMcpProtocolVersion { [CmdletBinding()] param() [pscustomobject]@{ Implemented = $script:Latest; Accepted = $script:Supported } }

function New-MggMcpServer {
    # -Name/-Version: serverInfo. -Instructions: the text of initialize.instructions.
    # -Tools: array of @{ name; description; inputSchema (a hashtable, JSON Schema); handler = { param($Arguments, $State) ... } }. The handler returns
    #         @{ Text = <string>; Structured = <object, optional>; IsError = <bool, optional>; ExtraText = <string[], optional> } .
    # -ResourceList: scriptblock param($State) returning @{ uri; name; description; mimeType } items. -ResourceRead: scriptblock param($Uri, $State) returning @{ uri; mimeType; text } or $null.
    # -OnCall: optional scriptblock param($Tool, $Arguments, $Outcome, $State) called after every tools/call (the caller's log).
    [CmdletBinding()]
    param([string]$Name = 'mgg', [string]$Version = '0.0.0', [string]$Title, [string]$Instructions, [object[]]$Tools = @(), [scriptblock]$ResourceList, [scriptblock]$ResourceRead, [scriptblock]$OnCall, [int]$MaxRequestChars = $script:MaxRequestChars, $State)
    $map = @{}
    foreach ($t in $Tools) { $map[[string]$t.name] = $t }
    @{ Name = $Name; Version = $Version; Title = $Title; Instructions = $Instructions; Tools = $map; ToolOrder = @($Tools | ForEach-Object { [string]$_.name })
       ResourceList = $ResourceList; ResourceRead = $ResourceRead; OnCall = $OnCall; State = $State; MaxRequestChars = $MaxRequestChars
       Initialized = $false; GotInitialize = $false; ClientVersion = $null; NegotiatedVersion = $null; ClientInfo = $null }
}

function ConvertTo-MggMcpLine {
    param($Object)
    # one line: ConvertTo-Json -Compress escapes every line break inside strings; U+2028/2029 are escaped as well so that no reader splits on them
    $s = $Object | ConvertTo-Json -Compress -Depth 30
    $s.Replace([string][char]0x2028, ' ').Replace([string][char]0x2029, ' ')
}

function New-MggMcpError {
    param($Id, [int]$Code, [string]$Message, $Data)
    $e = [ordered]@{ code = $Code; message = $Message }
    if ($null -ne $Data) { $e['data'] = $Data }
    ConvertTo-MggMcpLine ([ordered]@{ jsonrpc = '2.0'; id = $Id; error = $e })
}

function New-MggMcpResult {
    param($Id, $Result)
    ConvertTo-MggMcpLine ([ordered]@{ jsonrpc = '2.0'; id = $Id; result = $Result })
}

function Test-MggMcpArguments {
    # A small JSON Schema check: object with properties, required, additionalProperties=false, types string/integer/number/boolean/array/object, enum, minimum/maximum.
    # Returns a list of problems (empty = fine).
    param($Schema, $Arguments)
    $problems = [System.Collections.Generic.List[string]]::new()
    if ($null -eq $Arguments) { $Arguments = @{} }
    if ($Arguments -isnot [System.Collections.IDictionary]) { return @('arguments must be an object') }
    $props = if ($Schema.properties) { $Schema.properties } else { @{} }
    foreach ($r in @($Schema.required)) { if ($r -and -not $Arguments.Contains($r)) { $problems.Add("missing required argument '$r'") } }
    foreach ($k in @($Arguments.Keys)) {
        if (-not $props.Contains($k)) { if ($Schema.additionalProperties -eq $false) { $problems.Add("unknown argument '$k'") }; continue }
        $p = $props[$k]; $v = $Arguments[$k]
        switch ([string]$p.type) {
            'string'  { if ($v -isnot [string]) { $problems.Add("argument '$k' must be a string") } }
            'integer' { if ($v -isnot [long] -and $v -isnot [int]) { $problems.Add("argument '$k' must be an integer") } elseif ($null -ne $p.minimum -and $v -lt $p.minimum) { $problems.Add("argument '$k' must be at least $($p.minimum)") } elseif ($null -ne $p.maximum -and $v -gt $p.maximum) { $problems.Add("argument '$k' must be at most $($p.maximum)") } }
            'number'  { if ($v -isnot [long] -and $v -isnot [int] -and $v -isnot [double]) { $problems.Add("argument '$k' must be a number") } }
            'boolean' { if ($v -isnot [bool]) { $problems.Add("argument '$k' must be true or false") } }
            'array'   { if ($v -isnot [System.Collections.IList]) { $problems.Add("argument '$k' must be an array") } }
            'object'  { if ($v -isnot [System.Collections.IDictionary]) { $problems.Add("argument '$k' must be an object") } }
        }
        if ($p.enum -and $v -is [string] -and @($p.enum) -cnotcontains $v) { $problems.Add("argument '$k' must be one of: $(@($p.enum) -join ', ')") }
    }
    $problems.ToArray()
}

function Invoke-MggMcpLine {
    # One request line in, one response line out ($null when none is due: a notification, an empty line).
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Server, [AllowNull()][AllowEmptyString()][string]$Line)
    if ([string]::IsNullOrWhiteSpace($Line)) { return $null }
    if ($Line.Length -gt $Server.MaxRequestChars) { return (New-MggMcpError $null -32600 "request too large ($($Line.Length) characters; the limit is $($Server.MaxRequestChars))") }
    if ($Line.TrimStart().StartsWith('[')) { try { $null = ConvertFrom-MggJsonText -Text $Line -AsHashtable -Depth 32 } catch { return (New-MggMcpError $null -32700 'parse error: the line is not valid JSON') }; return (New-MggMcpError $null -32600 'invalid request: batches are not supported (send one message per line)') }
    try { $msg = ConvertFrom-MggJsonText -Text $Line -AsHashtable -Depth 32 }
    catch { return (New-MggMcpError $null -32700 'parse error: the line is not valid JSON') }
    if ($msg -is [System.Collections.IList]) { return (New-MggMcpError $null -32600 'invalid request: batches are not supported (send one message per line)') }
    if ($msg -isnot [System.Collections.IDictionary]) { return (New-MggMcpError $null -32600 'invalid request: a JSON object is expected') }
    $hasId = $msg.Contains('id')
    $id = if ($hasId) { $msg['id'] } else { $null }
    if ($hasId -and $id -isnot [string] -and $id -isnot [long] -and $id -isnot [int] -and $id -isnot [double]) { return (New-MggMcpError $null -32600 'invalid request: id must be a string or a number') }
    if ($msg['jsonrpc'] -cne '2.0' -or $msg['method'] -isnot [string] -or [string]::IsNullOrEmpty($msg['method'])) {
        if ($hasId) { return (New-MggMcpError $id -32600 'invalid request: jsonrpc must be "2.0" and method a string') }
        return $null
    }
    $method = [string]$msg['method']
    $params = $msg['params']
    if ($null -ne $params -and $params -isnot [System.Collections.IDictionary]) {
        if ($hasId) { return (New-MggMcpError $id -32602 'invalid params: an object is expected') }
        return $null
    }
    if ($null -eq $params) { $params = @{} }

    # ---- notifications (no id): never answered
    if (-not $hasId) {
        if ($method -eq 'notifications/initialized') { if ($Server.GotInitialize) { $Server.Initialized = $true } }
        return $null                                    # cancelled, roots/list_changed, unknown: ignored
    }

    try {
        switch ($method) {
            'initialize' {
                $cv = [string]$params['protocolVersion']
                if (-not $cv) { return (New-MggMcpError $id -32602 'invalid params: protocolVersion is required') }
                $Server.ClientVersion = $cv
                $Server.NegotiatedVersion = if ($script:Supported -contains $cv) { $cv } else { $script:Latest }
                $Server.ClientInfo = $params['clientInfo']
                $Server.GotInitialize = $true
                $caps = [ordered]@{ tools = [ordered]@{ listChanged = $false } }
                if ($Server.ResourceList) { $caps['resources'] = [ordered]@{ subscribe = $false; listChanged = $false } }
                $info = [ordered]@{ name = $Server.Name; version = $Server.Version }
                if ($Server.Title) { $info['title'] = $Server.Title }
                $res = [ordered]@{ protocolVersion = $Server.NegotiatedVersion; capabilities = $caps; serverInfo = $info }
                if ($Server.Instructions) { $res['instructions'] = $Server.Instructions }
                return (New-MggMcpResult $id $res)
            }
            'ping' { return (New-MggMcpResult $id ([ordered]@{})) }
        }
        if (-not $Server.GotInitialize) { return (New-MggMcpError $id -32002 'server not initialized: send initialize first') }
        switch ($method) {
            'tools/list' {
                $list = foreach ($n in $Server.ToolOrder) {
                    $t = $Server.Tools[$n]
                    # a tool may carry a lighter schema for the list only (ask.shortTools); calls are always checked against the full inputSchema
                    $o = [ordered]@{ name = $n; description = [string]$t.description; inputSchema = $(if ($t.listSchema) { $t.listSchema } else { $t.inputSchema }) }
                    if ($t.title) { $o['title'] = [string]$t.title }
                    $o['annotations'] = [ordered]@{ readOnlyHint = $true; destructiveHint = $false; idempotentHint = $true; openWorldHint = $false }
                    $o
                }
                return (New-MggMcpResult $id ([ordered]@{ tools = @($list) }))
            }
            'tools/call' {
                $name = [string]$params['name']
                if (-not $name -or -not $Server.Tools.ContainsKey($name)) { return (New-MggMcpError $id -32602 "unknown tool '$name'") }
                $tool = $Server.Tools[$name]
                $arguments = $params['arguments']
                if ($null -eq $arguments) { $arguments = @{} }
                $problems = @(Test-MggMcpArguments -Schema $tool.inputSchema -Arguments $arguments)
                if ($problems.Count -gt 0) { return (New-MggMcpError $id -32602 ('invalid params: ' + ($problems -join '; '))) }
                try { $out = & $tool.handler $arguments $Server.State }
                catch { $out = @{ Text = 'The tool failed: ' + $_.Exception.Message; IsError = $true } }
                $isErr = [bool]$out.IsError
                $content = [System.Collections.Generic.List[object]]::new()
                $content.Add([ordered]@{ type = 'text'; text = [string]$out.Text })
                foreach ($x in @($out.ExtraText)) { if ($x) { $content.Add([ordered]@{ type = 'text'; text = [string]$x }) } }
                $res = [ordered]@{ content = $content.ToArray(); isError = $isErr }
                if ($null -ne $out.Structured -and -not $isErr) { $res['structuredContent'] = $out.Structured }
                if ($Server.OnCall) { try { & $Server.OnCall $name $arguments $out $Server.State } catch { } }
                return (New-MggMcpResult $id $res)
            }
            'resources/list' {
                if (-not $Server.ResourceList) { return (New-MggMcpError $id -32601 'method not found: resources/list') }
                return (New-MggMcpResult $id ([ordered]@{ resources = @(& $Server.ResourceList $Server.State) }))
            }
            'resources/read' {
                if (-not $Server.ResourceRead) { return (New-MggMcpError $id -32601 'method not found: resources/read') }
                $uri = [string]$params['uri']
                if (-not $uri) { return (New-MggMcpError $id -32602 'invalid params: uri is required') }
                $r = & $Server.ResourceRead $uri $Server.State
                if (-not $r) { return (New-MggMcpError $id -32002 "resource not found: $uri" ([ordered]@{ uri = $uri })) }
                return (New-MggMcpResult $id ([ordered]@{ contents = @([ordered]@{ uri = [string]$r.uri; mimeType = [string]$r.mimeType; text = [string]$r.text }) }))
            }
            default { return (New-MggMcpError $id -32601 "method not found: $method") }
        }
    }
    catch { return (New-MggMcpError $id -32603 'internal error' ([ordered]@{ detail = $_.Exception.Message })) }
}

function Start-MggMcpStdio {
    # Reads lines from -In until it ends, writes each response line to -Out (UTF-8, no BOM, LF). Nothing else is written to -Out.
    # -Diagnostic: optional scriptblock param($Text) for diagnostics (the caller sends them to standard error or a file).
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Server, [Parameter(Mandatory)][IO.Stream]$In, [Parameter(Mandatory)][IO.Stream]$Out, [scriptblock]$Diagnostic)
    $utf8 = [Text.UTF8Encoding]::new($false)
    $reader = [IO.StreamReader]::new($In, $utf8, $false, 65536)
    $writer = [IO.StreamWriter]::new($Out, $utf8, 65536)
    $writer.NewLine = "`n"; $writer.AutoFlush = $true
    try {
        while ($true) {
            # a line is read in pieces so that a request without a line end cannot fill the memory: past the limit the rest of the line is dropped
            $sb = [System.Text.StringBuilder]::new(); $over = $false; $eof = $false
            while ($true) {
                $c = $reader.Read()
                if ($c -lt 0) { $eof = $true; break }
                if ($c -eq 10) { break }
                if ($c -eq 13) { continue }
                if ($sb.Length -le $Server.MaxRequestChars) { [void]$sb.Append([char]$c) } else { $over = $true }
            }
            if ($eof -and $sb.Length -eq 0 -and -not $over) { break }
            $line = $sb.ToString()
            if ($over) { $resp = New-MggMcpError $null -32600 "request too large (the limit is $($Server.MaxRequestChars) characters)" }
            else { $resp = Invoke-MggMcpLine -Server $Server -Line $line }
            if ($null -ne $resp) { $writer.WriteLine($resp) }
            if ($eof) { break }
        }
    }
    finally { try { $writer.Flush() } catch { } }
}

Export-ModuleMember -Function 'New-MggMcpServer', 'Invoke-MggMcpLine', 'Start-MggMcpStdio', 'Get-MggMcpProtocolVersion', 'Test-MggMcpArguments', 'ConvertTo-MggMcpLine'
