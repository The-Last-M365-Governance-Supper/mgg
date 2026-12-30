<#
.SYNOPSIS  Downloads the SQLite driver the engine needs into lib\sqlite (not committed). Run once after cloning.
READS:  api.nuget.org (five packages, versions pinned below).
WRITES: lib\sqlite\*.dll in this repository only. Nothing is installed system-wide.
CHECK:  every package is compared with the SHA-512 stored in tools\dependency-hashes.json BEFORE anything is extracted. A package whose hash differs,
        or that has no stored hash, stops the restore and nothing is written to lib\sqlite (fail closed).
.PARAMETER RecordHashes  Downloads the pinned packages, writes their SHA-512 into the hash file and stops (nothing is extracted). Use it once when a
        version is changed, then check the new values against a source you trust (nuget.org package page) and commit the file.
.PARAMETER Source        Where the packages come from: a base address with the layout of the NuGet flat container (default nuget.org), or a folder that
        holds <id>.<version>.nupkg files (an offline mirror; the hash check applies just the same).
.PARAMETER HashFile      The file of expected hashes. .PARAMETER Destination  The folder the DLLs are copied to (default lib\sqlite).
#>
[CmdletBinding()]
param([switch]$Force, [switch]$RecordHashes, [string]$Source = 'https://api.nuget.org/v3-flatcontainer', [string]$HashFile, [string]$Destination)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dest = if ($Destination) { $Destination } else { Join-Path $root 'lib\sqlite' }
if (-not $HashFile) { $HashFile = Join-Path $PSScriptRoot 'dependency-hashes.json' }
$rid = if ($IsWindows -or $null -eq $IsWindows) { if ([Environment]::Is64BitProcess) { 'win-x64' } else { 'win-x86' } }
       elseif ($IsMacOS) { if ([Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -eq 'Arm64') { 'osx-arm64' } else { 'osx-x64' } }
       else { if ([Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -eq 'Arm64') { 'linux-arm64' } else { 'linux-x64' } }

# package, version, path inside the nupkg (a nupkg is a zip)
$files = @(
    @('microsoft.data.sqlite.core',        '8.0.11', 'lib/net8.0/Microsoft.Data.Sqlite.dll'),
    @('sqlitepclraw.core',                 '2.1.10', 'lib/netstandard2.0/SQLitePCLRaw.core.dll'),
    @('sqlitepclraw.provider.e_sqlite3',   '2.1.10', 'lib/net6.0/SQLitePCLRaw.provider.e_sqlite3.dll'),
    @('sqlitepclraw.bundle_e_sqlite3',     '2.1.10', 'lib/netstandard2.0/SQLitePCLRaw.batteries_v2.dll'),
    @('sqlitepclraw.lib.e_sqlite3',        '2.1.10', "runtimes/$rid/native/*")
)
if ((Test-Path (Join-Path $dest 'Microsoft.Data.Sqlite.dll')) -and -not $Force -and -not $RecordHashes) { Write-Host "lib\sqlite already restored (use -Force to repeat)."; return }
if (-not $Source.StartsWith('https://') -and -not (Test-Path -LiteralPath $Source -PathType Container)) { throw "-Source must be an https address or an existing folder: $Source" }
$expected = @{}
if (-not $RecordHashes) {
    if (-not (Test-Path -LiteralPath $HashFile -PathType Leaf)) { throw "hash file missing: $HashFile (nothing was downloaded). Record it with -RecordHashes." }
    $doc = Get-Content -LiteralPath $HashFile -Raw | ConvertFrom-Json
    if ($doc.algorithm -ne 'SHA512') { throw "hash file ${HashFile}: algorithm must be SHA512" }
    foreach ($pr in $doc.packages.PSObject.Properties) { $expected[[string]$pr.Name] = ([string]$pr.Value).ToLowerInvariant() }
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("mgg-restore-" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $tmp
try {
    # 1. fetch and check every package; nothing is extracted until all of them have passed
    $got = [ordered]@{}; $pkgs = @{}
    foreach ($f in $files) {
        $id, $ver, $inner = $f
        $pkg = Join-Path $tmp "$id.$ver.zip"
        if ($Source.StartsWith('https://')) { Invoke-WebRequest -Uri "$($Source.TrimEnd('/'))/$id/$ver/$id.$ver.nupkg" -OutFile $pkg -UseBasicParsing -UserAgent 'restore-script' }
        else { Copy-Item -LiteralPath (Join-Path $Source "$id.$ver.nupkg") -Destination $pkg }
        $hash = (Get-FileHash -LiteralPath $pkg -Algorithm SHA512).Hash.ToLowerInvariant()
        $got["$id/$ver"] = $hash; $pkgs["$id/$ver"] = $pkg
        if (-not $RecordHashes) {
            if (-not $expected.ContainsKey("$id/$ver") -or -not $expected["$id/$ver"]) { throw "no SHA-512 recorded for $id $ver in ${HashFile}: refusing to use it (record with -RecordHashes and check the value). Nothing was extracted." }
            if ($expected["$id/$ver"] -ne $hash) { throw "SHA-512 of $id $ver does not match ${HashFile} (expected $($expected["$id/$ver"]), got $hash). Nothing was extracted." }
        }
    }
    if ($RecordHashes) {
        $out = [ordered]@{ algorithm = 'SHA512'; note = 'Expected SHA-512 (lowercase hex) of each pinned nupkg, checked by tools\Restore-Dependencies.ps1 before extraction.'; packages = $got }
        Set-Content -LiteralPath $HashFile -Value ($out | ConvertTo-Json -Depth 4) -Encoding utf8
        Write-Host "recorded $($got.Count) hashes in $HashFile. Compare them with a trusted source before committing." -ForegroundColor Yellow
        return
    }
    # 2. extract
    $null = New-Item -ItemType Directory -Force -Path $dest
    foreach ($f in $files) {
        $id, $ver, $inner = $f
        $zip = [IO.Compression.ZipFile]::OpenRead($pkgs["$id/$ver"])
        try {
            $hit = @($zip.Entries | Where-Object { $_.FullName -like $inner -and $_.Name })
            if (-not $hit) { throw "$id $ver has no entry '$inner'" }
            foreach ($e in $hit) {
                [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $dest $e.Name), $true)
                Write-Host "  $($e.Name)  ($id $ver)"
            }
        } finally { $zip.Dispose() }
    }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "restored to $dest" -ForegroundColor Green
