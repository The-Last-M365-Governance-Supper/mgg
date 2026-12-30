# Test-HygieneZip.ps1 - "follow the README, then run the tests" in an unpacked zip (no .git folder).
# Copies the files of this checkout that git would track (with no git, from a release zip: every file of the unpacked tree except the driver, stores, logs and the user's own config) (tracked, or new and not ignored) to a temporary folder WITHOUT .git, adds what the README quick start leaves in such a
# folder (config\mgg.demo.json with the user's own store path on drive E, a demo\ store folder, logs\), runs tests\Test-SecurityClaims.ps1 there and expects its hygiene check Y1 to
# pass in the mode "files not ignored, no git checkout"; then plants a forbidden word in a file that is not ignored and expects Y1 to fail. No network. Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
$haveGit = [bool]((Get-Command git -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath (Join-Path $root '.git')))      # from the release zip there is no .git: the unpacked tree itself is the source (that is the case this test is for)
$pwsh = (Get-Process -Id $PID).Path
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-zip-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    $files = if ($haveGit) { @(& git -C $root ls-files --cached --others --exclude-standard) }
             else {      # no git: every file of the unpacked tree except what a user's folder holds that a release does not (the driver, stores, logs, the user's own config)
                 $rootFull = (Resolve-Path -LiteralPath $root).ProviderPath.TrimEnd('\') + '\'
                 @(Get-ChildItem -LiteralPath $root -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($rootFull.Length) } | Where-Object { $_ -notmatch '^(\.git|lib\\sqlite|logs|store|demo)(\\|$)' -and $_ -notmatch '\.(db|db-wal|db-shm|lock)$' -and $_ -ne 'config\mgg.json' -and $_ -ne 'config\mgg.demo.json' })
             }
    Write-Host "INFO  source of the copy: $(if ($haveGit) { 'git file list' } else { 'the unpacked tree itself (no git)' }), $($files.Count) files"
    foreach ($rel in $files) {
        $src = Join-Path $root $rel
        if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { continue }
        $dst = Join-Path $tmp $rel; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst)
        Copy-Item -LiteralPath $src -Destination $dst
    }
    Check 'Z0 the copy has no .git folder and has the tests' (-not (Test-Path -LiteralPath (Join-Path $tmp '.git')) -and (Test-Path -LiteralPath (Join-Path $tmp 'tests\Test-SecurityClaims.ps1')))
    # what a user's folder holds after the README quick start
    $e = ('E' + ':\')
    [IO.File]::WriteAllText((Join-Path $tmp 'config\mgg.demo.json'), "{ `"tenantName`": `"contoso`", `"database`": `"${e}mgg\\demo\\mgg-demo.db`", `"demo`": true }")
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $tmp 'demo'), (Join-Path $tmp 'logs'), (Join-Path $tmp 'store'), (Join-Path $tmp 'lib\sqlite')
    $bad = ('cz' + 'cmd'); $app = ('AP' + 'P-01')
    [IO.File]::WriteAllText((Join-Path $tmp 'demo\notes.txt'), "built in ${e}mgg with $bad and $app")
    [IO.File]::WriteAllText((Join-Path $tmp 'logs\mgg-20261228.log'), "run on ${e}mgg $bad")
    [IO.File]::WriteAllText((Join-Path $tmp 'config\mgg.json'), "{ `"database`": `"${e}x.db`" }")
    [IO.File]::WriteAllText((Join-Path $tmp 'lib\sqlite\readme.txt'), "$bad ${e}")

    $out = & $pwsh -NoProfile -File (Join-Path $tmp 'tests\Test-SecurityClaims.ps1') 2>&1 | Out-String
    $mode = [regex]::Match($out, '(?m)^MODE .*$').Value
    Check 'Z1 with no .git the file list is built from the folder, and says so' ($mode -match 'files not ignored, no git checkout') $mode
    Check 'Z2 Y1 passes in the unpacked folder although config\mgg.demo.json, demo\, logs\ and lib\ hold paths on drive E and a forbidden word' ($out -match '(?m)^PASS  Y1 ') ([regex]::Match($out, '(?m)^FAIL  Y1.*$').Value)
    Check 'Z3 Y4 (every .gitignore line understood) passes there too' ($out -match '(?m)^PASS  Y4 every pattern line')
    # a forbidden word in a file that is not ignored must still be found
    Add-Content -LiteralPath (Join-Path $tmp 'README.md') -Value "see $bad"
    $out2 = & $pwsh -NoProfile -File (Join-Path $tmp 'tests\Test-SecurityClaims.ps1') 2>&1 | Out-String
    Check 'Z4 a forbidden word planted in README.md is found: Y1 fails and names the file' ($out2 -match '(?m)^FAIL  Y1 .*README\.md') ([regex]::Match($out2, '(?m)^.*Y1.*$').Value)
    # the same word in a git-ignored place does not fail it
    (Get-Content -Raw -LiteralPath (Join-Path $root 'README.md')) | Set-Content -LiteralPath (Join-Path $tmp 'README.md') -NoNewline
    Add-Content -LiteralPath (Join-Path $tmp 'docs\console.md') -Value "see ${e}mgg"
    $out3 = & $pwsh -NoProfile -File (Join-Path $tmp 'tests\Test-SecurityClaims.ps1') 2>&1 | Out-String
    Check 'Z5 a drive-E path planted in docs\console.md is found too' ($out3 -match '(?m)^FAIL  Y1 .*console\.md')
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-HygieneZip: $script:pass passed, $script:fail failed"
exit $script:fail
