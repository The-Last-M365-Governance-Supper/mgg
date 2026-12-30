# reference-assistant.ps1 - NOT a model. It calls mgg_overview and then answers from a canned map (tests\assistant\reference-answers.json), so that the exam harness
# has something to drive in the tests. Wrapper contract (docs\ask.md, "Examining an assistant"): JSON lines on standard input and output.
#   {"type":"describe"}                      -> {"type":"describe","model":{...}}
#   {"type":"start", question, tools, ...}  -> {"type":"tool_call","name","arguments"}  or  {"type":"final","text"}
#   {"type":"tool_result", ...}             -> the next tool_call or the final answer
# Arguments (plain words, so that they survive pwsh -File): noisy (every second repeat answers differently), truncate (stop reason length), malformed (a reply that is not JSON), answers=<file> (default: reference-answers.json next to this script)
param([string[]]$Mode)
$ErrorActionPreference = 'Stop'
$Mode = @($Mode | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$Noisy = $Mode -contains 'noisy'; $Truncate = $Mode -contains 'truncate'; $Malformed = $Mode -contains 'malformed'
$Answers = Join-Path $PSScriptRoot 'reference-answers.json'; foreach ($m0 in $Mode) { if ($m0 -like 'answers=*') { $Answers = $m0.Substring(8) } }
$map = @{}; if (Test-Path $Answers) { $map = Get-Content -Raw $Answers | ConvertFrom-Json -AsHashtable }
$out = [Console]::Out; $in = [Console]::In
$state = $null
while ($null -ne ($line = $in.ReadLine())) {
    if (-not $line.Trim()) { continue }
    $m = $line | ConvertFrom-Json -AsHashtable
    switch ($m.type) {
        'describe' { $out.WriteLine((@{ type = 'describe'; model = @{ name = 'reference-assistant (not a model)'; version = '1'; temperature = 0 } } | ConvertTo-Json -Compress -Depth 5)); $out.Flush() }
        'start' {
            $state = $m
            if ($Malformed) { $out.WriteLine('this is not json'); $out.Flush(); break }
            $out.WriteLine((@{ type = 'tool_call'; name = 'mgg_overview'; arguments = @{}; usage = @{ inputTokens = 10; outputTokens = 5 } } | ConvertTo-Json -Compress -Depth 5)); $out.Flush()
        }
        'tool_result' {
            $text = if ($map.ContainsKey($state.questionId)) { [string]$map[$state.questionId] } else { 'I do not know.' }
            if ($Noisy -and ([int]$state.repeat % 2 -eq 0)) { $text = 'Nothing to report; 77 findings.' }
            $stop = if ($Truncate) { 'length' } else { 'end_turn' }
            $out.WriteLine((@{ type = 'final'; text = $text; stopReason = $stop; usage = @{ inputTokens = 20; outputTokens = 12 } } | ConvertTo-Json -Compress -Depth 5)); $out.Flush()
        }
    }
}