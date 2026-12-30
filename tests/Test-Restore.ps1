# Test-Restore.ps1 - tools\Restore-Dependencies.ps1 checks a SHA-512 for every package before it extracts anything.
# Fake packages (zip files with the entries the script looks for) in a temporary folder, used through -Source: no network, nothing outside the temp folder.
#   pwsh -NoProfile -File tests\Test-Restore.ps1        Exit code = number of failures.
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
$tool = Join-Path $root 'tools\Restore-Dependencies.ps1'
function Invoke-Restore([string[]]$Arguments) {
    # a child pwsh: the tool throws or returns, and its exit code and text are what a person would see
    $out = & pwsh -NoProfile -File $tool @Arguments 2>&1 | Out-String
    @{ Exit = $LASTEXITCODE; Out = $out }
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-test-restore-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $tmp
try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $src = Join-Path $tmp 'src'; $null = New-Item -ItemType Directory -Path $src
    $pkgs = @(
        @('microsoft.data.sqlite.core', '8.0.11', @('lib/net8.0/Microsoft.Data.Sqlite.dll')),
        @('sqlitepclraw.core', '2.1.10', @('lib/netstandard2.0/SQLitePCLRaw.core.dll')),
        @('sqlitepclraw.provider.e_sqlite3', '2.1.10', @('lib/net6.0/SQLitePCLRaw.provider.e_sqlite3.dll')),
        @('sqlitepclraw.bundle_e_sqlite3', '2.1.10', @('lib/netstandard2.0/SQLitePCLRaw.batteries_v2.dll')),
        @('sqlitepclraw.lib.e_sqlite3', '2.1.10', @('win-x64', 'win-x86', 'linux-x64', 'linux-arm64', 'osx-x64', 'osx-arm64' | ForEach-Object { "runtimes/$_/native/e_sqlite3.bin" }))
    )
    function New-FakePackages([string]$Folder, [string]$Marker) {
        foreach ($p in $pkgs) {
            $f = Join-Path $Folder "$($p[0]).$($p[1]).nupkg"
            if (Test-Path $f) { Remove-Item $f }
            $z = [IO.Compression.ZipFile]::Open($f, 'Create')
            try { foreach ($e in $p[2]) { $en = $z.CreateEntry($e); $w = [IO.StreamWriter]::new($en.Open()); $w.Write("fake $Marker $e"); $w.Dispose() } } finally { $z.Dispose() }
        }
    }
    New-FakePackages $src 'a'
    $hf = Join-Path $tmp 'hashes.json'
    $d1 = Join-Path $tmp 'out1'

    $r = Invoke-Restore @('-Source', $src, '-HashFile', $hf, '-Destination', $d1)
    Check 'R1 no hash file: refused, nothing extracted' ($r.Exit -ne 0 -and $r.Out -match 'hash file missing' -and -not (Test-Path $d1)) $r.Out

    $r = Invoke-Restore @('-RecordHashes', '-Source', $src, '-HashFile', $hf, '-Destination', $d1)
    $rec = Get-Content $hf -Raw | ConvertFrom-Json
    $names = @($rec.packages.PSObject.Properties.Name | Sort-Object)
    Check 'R2 -RecordHashes writes five SHA-512 values (128 hex digits) and extracts nothing' ($r.Exit -eq 0 -and $rec.algorithm -eq 'SHA512' -and $names.Count -eq 5 -and @($rec.packages.PSObject.Properties.Value | Where-Object { $_ -match '^[0-9a-f]{128}$' }).Count -eq 5 -and -not (Test-Path $d1)) $r.Out
    $one = (Get-FileHash -LiteralPath (Join-Path $src 'sqlitepclraw.core.2.1.10.nupkg') -Algorithm SHA512).Hash.ToLowerInvariant()
    Check 'R2 the recorded value is the SHA-512 of the file' ($rec.packages.'sqlitepclraw.core/2.1.10' -eq $one)

    $r = Invoke-Restore @('-Source', $src, '-HashFile', $hf, '-Destination', $d1)
    Check 'R3 packages that match their hashes are extracted' ($r.Exit -eq 0 -and (Test-Path (Join-Path $d1 'Microsoft.Data.Sqlite.dll')) -and (Test-Path (Join-Path $d1 'SQLitePCLRaw.batteries_v2.dll')) -and (Test-Path (Join-Path $d1 'e_sqlite3.bin'))) $r.Out

    # a changed package: fails closed, and no file is written
    $bad = Join-Path $tmp 'src-bad'; $null = New-Item -ItemType Directory -Path $bad
    New-FakePackages $bad 'b'
    $d2 = Join-Path $tmp 'out2'
    $r = Invoke-Restore @('-Source', $bad, '-HashFile', $hf, '-Destination', $d2)
    Check 'R4 a package whose SHA-512 differs is refused and nothing is extracted' ($r.Exit -ne 0 -and $r.Out -match 'does not match' -and -not (Test-Path $d2)) $r.Out

    # only the LAST package changed: the earlier ones are good, still nothing may be written
    $bad2 = Join-Path $tmp 'src-bad2'; $null = New-Item -ItemType Directory -Path $bad2
    Copy-Item (Join-Path $src '*.nupkg') $bad2
    $lastPkg = Join-Path $bad2 'sqlitepclraw.lib.e_sqlite3.2.1.10.nupkg'
    $keep = New-Object System.Collections.Generic.List[string]; Remove-Item $lastPkg
    $z = [IO.Compression.ZipFile]::Open($lastPkg, 'Create'); try { $en = $z.CreateEntry('runtimes/win-x64/native/e_sqlite3.bin'); $w = [IO.StreamWriter]::new($en.Open()); $w.Write('tampered'); $w.Dispose() } finally { $z.Dispose() }
    $d3 = Join-Path $tmp 'out3'
    $r = Invoke-Restore @('-Source', $bad2, '-HashFile', $hf, '-Destination', $d3)
    Check 'R5 one tampered package among good ones: refused, no partial extraction' ($r.Exit -ne 0 -and $r.Out -match 'does not match' -and -not (Test-Path $d3)) $r.Out

    # a package without a stored hash
    $partial = Join-Path $tmp 'partial.json'
    $o = [ordered]@{ algorithm = 'SHA512'; packages = [ordered]@{ 'microsoft.data.sqlite.core/8.0.11' = $rec.packages.'microsoft.data.sqlite.core/8.0.11' } }
    $o | ConvertTo-Json | Set-Content -LiteralPath $partial -Encoding utf8
    $d4 = Join-Path $tmp 'out4'
    $r = Invoke-Restore @('-Source', $src, '-HashFile', $partial, '-Destination', $d4)
    Check 'R6 a package with no recorded hash is refused' ($r.Exit -ne 0 -and $r.Out -match 'no SHA-512 recorded' -and -not (Test-Path $d4)) $r.Out

    $empty = Join-Path $tmp 'empty.json'; '{"algorithm":"SHA512","packages":{}}' | Set-Content -LiteralPath $empty
    $r = Invoke-Restore @('-Source', $src, '-HashFile', $empty, '-Destination', $d4)
    Check 'R7 an empty hash file refuses everything' ($r.Exit -ne 0 -and -not (Test-Path $d4)) $r.Out

    $r = Invoke-Restore @('-Source', 'http://example.invalid/x', '-HashFile', $hf, '-Destination', $d4)
    Check 'R8 a plain http source is refused' ($r.Exit -ne 0 -and $r.Out -match 'https address or an existing folder' -and -not (Test-Path $d4)) $r.Out

    $h = Get-Content (Join-Path $root 'tools\dependency-hashes.json') -Raw | ConvertFrom-Json
    Check 'R9 the hash file in the repository is valid and names the SHA512 algorithm' ($h.algorithm -eq 'SHA512' -and $null -ne $h.packages)
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "$($script:pass) passed, $($script:fail) failed"
exit $script:fail
