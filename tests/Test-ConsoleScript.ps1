<#
.SYNOPSIS  The console page's script parses in a real browser engine. A page whose script has a syntax error renders nothing, and no check of the page's text can see that.
READS: src\console\index.html. WRITES: a temporary folder under $env:TEMP, removed at the end. Starts a headless browser (Edge or Chrome) on local temporary files only. No network.
The browser is found in the usual install folders or named by the environment variable MGG_TEST_BROWSER.
Exit code = number of failed checks. Without a browser: one SKIPPED line, exit 0.
#>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$candidates = @($env:MGG_TEST_BROWSER,
    (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'), (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
    (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'), (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
    '/usr/bin/chromium', '/usr/bin/chromium-browser', '/usr/bin/google-chrome', '/usr/bin/microsoft-edge') | Where-Object { $_ }
$browser = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $browser) { Write-Host 'SKIPPED: no Edge or Chrome found (set MGG_TEST_BROWSER to a Chromium-based browser to run this test)'; exit 0 }

$page = [IO.File]::ReadAllText((Join-Path $root 'src\console\index.html'))
$blocks = [regex]::Matches($page, '(?s)<script\b[^>]*>(.*?)</script>')
Check 'P1 the console page has exactly one inline script' ($blocks.Count -eq 1) "found $($blocks.Count)"
$js = if ($blocks.Count) { $blocks[0].Groups[1].Value } else { '' }
Check 'P1 the script is not empty' ($js.Trim().Length -gt 1000)

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-cjs-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
function Get-ParseVerdictOnce([string]$Name, [string]$Source, [int]$LimitSeconds, [string]$ProfileName) {
    # Writes a page that hands the text to the engine's parser (new Function compiles, it does not run) and reads the verdict from the page title of the dumped document.
    $lit = ($Source | ConvertTo-Json).Replace('</', '<\/')
    $html = '<!doctype html><meta charset="utf-8"><title>START</title><script>var s=' + $lit + ';try{new Function(s);document.title="PARSE-OK"}catch(e){document.title="PARSE-ERR "+e.message}</script>'
    $file = Join-Path $tmp "$Name.html"; $out = Join-Path $tmp "$Name.out"; $err = Join-Path $tmp "$Name.err"
    [IO.File]::WriteAllText($file, $html, [Text.UTF8Encoding]::new($false))
    $args = @('--headless', '--disable-gpu', '--no-first-run', '--no-sandbox', "--user-data-dir=`"$(Join-Path $tmp $ProfileName)`"", '--dump-dom', ([Uri]$file).AbsoluteUri)
    $p = Start-Process -FilePath $browser -ArgumentList $args -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -WindowStyle Hidden
    if (-not $p.WaitForExit($LimitSeconds * 1000)) { try { $p.Kill($true) } catch { }; return 'TIMEOUT' }
    # The browser's helper processes can hold the output file a moment after the main process has ended: read it shared, and wait for the title.
    $until = [DateTime]::UtcNow.AddSeconds(30); $dom = ''
    do {
        try { $fs = [IO.File]::Open($out, 'Open', 'Read', 'ReadWrite'); try { $dom = [IO.StreamReader]::new($fs).ReadToEnd() } finally { $fs.Dispose() } } catch { $dom = '' }
        $m = [regex]::Match($dom, '<title>([^<]*)</title>')
        if ($m.Success) { return $m.Groups[1].Value }
        Start-Sleep -Milliseconds 300
    } while ([DateTime]::UtcNow -lt $until)
    'NO-TITLE'
}
# A cold browser on a loaded host (new profile, first start) can need minutes. So: one warm-up start before any check (not counted, its verdict is ignored) with a long limit; a normal limit after it;
# and ONE retry, on a fresh profile, when a start gives TIMEOUT or NO-TITLE (the browser did not answer). A PARSE-ERR or a PARSE-OK is the parser's verdict and is never retried: a real syntax error cannot be retried into a pass.
$script:Retries = 0
function Get-ParseVerdict([string]$Name, [string]$Source) {
    $v = Get-ParseVerdictOnce $Name $Source 90 'profile'
    if ($v -eq 'TIMEOUT' -or $v -eq 'NO-TITLE') { $script:Retries++; Write-Host "INFO  $Name : browser start gave $v, one retry on a fresh profile"; $v = Get-ParseVerdictOnce "$Name-retry" $Source 120 'profile-retry' }
    $v
}
try {
    $warm = Get-ParseVerdictOnce 'warmup' 'function w() {}' 240 'profile'
    Write-Host "INFO  warm-up start (not counted): $warm"
    $v = Get-ParseVerdict 'page' $js
    Check 'P2 the console script parses (a syntax error leaves every page of the console empty)' ($v -eq 'PARSE-OK') $v
    $bad = Get-ParseVerdict 'bad' ($js + "`nfunction mggBroken() { return (1)); }")
    Check 'P2 NC the same check reports a script with one parenthesis too many' ($bad -like 'PARSE-ERR*') $bad
    $ok = Get-ParseVerdict 'ok' 'function mggFine() { return (1); }'
    Check 'P2 NC and passes a small correct script (the verdict is the parser''s, not a constant)' ($ok -eq 'PARSE-OK') $ok
    # the retry rule itself, on a stand-in for the browser start: TIMEOUT or NO-TITLE gets one retry; a parser verdict is final
    $realRetries = $script:Retries; $realOnce = ${function:Get-ParseVerdictOnce}
    function Test-RetryRule([string[]]$Sequence) { $script:Seq = [System.Collections.Generic.Queue[string]]::new($Sequence); $script:Retries = 0; ${function:global:Get-ParseVerdictOnce} = { param($n, $s, $l, $p) $script:Seq.Dequeue() }; $r = Get-ParseVerdict 'x' 'y'; [pscustomobject]@{ Verdict = $r; Left = $script:Seq.Count } }
    $t1 = Test-RetryRule @('TIMEOUT', 'PARSE-OK'); $t2 = Test-RetryRule @('NO-TITLE', 'PARSE-OK'); $t3 = Test-RetryRule @('PARSE-ERR bad', 'PARSE-OK'); $t4 = Test-RetryRule @('TIMEOUT', 'TIMEOUT', 'PARSE-OK'); $t5 = Test-RetryRule @('PARSE-OK', 'PARSE-ERR x')
    ${function:global:Get-ParseVerdictOnce} = $realOnce; $script:Retries = $realRetries
    Check 'P3 a TIMEOUT or a NO-TITLE is retried once and the retry decides' ($t1.Verdict -eq 'PARSE-OK' -and $t2.Verdict -eq 'PARSE-OK')
    Check 'P3 NC a real PARSE-ERR is never retried into a pass (the second answer is not even asked for)' ($t3.Verdict -eq 'PARSE-ERR bad' -and $t3.Left -eq 1)
    Check 'P3 NC two failed starts stay a TIMEOUT: one retry only, never a pass by waiting' ($t4.Verdict -eq 'TIMEOUT' -and $t4.Left -eq 1)
    Check 'P3 a PARSE-OK is final and not retried' ($t5.Verdict -eq 'PARSE-OK' -and $t5.Left -eq 1)
    if ($script:Retries -gt 0) { Write-Host "INFO  $script:Retries browser start(s) needed the one retry" }
}
finally { . (Join-Path $PSScriptRoot 'TestTemp.ps1'); Remove-MggTestTemp $tmp }      # the browser may still be closing its profile folder: a few tries
Write-Host ''
Write-Host "Test-ConsoleScript: $script:pass passed, $script:fail failed"
exit $script:fail
