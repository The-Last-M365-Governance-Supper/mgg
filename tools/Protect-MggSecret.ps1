<#
.SYNOPSIS
Seals a secret with the engine's sign-in certificate and prints the sealed text. Nothing else is printed.

.DESCRIPTION
Use this for a config value that the engine documents as a secret (a service account password, a client secret). Put the printed text
in the config in place of the value. Only the holder of the certificate's private key on this machine can open it.

THIS TOOL HAS NO PARAMETER THAT TAKES THE SECRET. A secret given on the command line lands in shell history and in process lists. The
secret is read in one of three ways:
  1. interactive:  Read-Host -AsSecureString (the secret is not shown on the screen)
  2. pipeline:     'the-secret' | .\Protect-MggSecret.ps1 -Name ... -ConfigPath ...   (also standard input of a child process)
  3. environment:  -FromEnvironment MYVAR   (the name of a variable that holds the secret; for automation)

.PARAMETER Name
The name of the setting the sealed text will be stored under, for example connectors.x.auth.password (the config path). It is bound
into the text: a sealed value does not open under another name. Resolve-MggSecretSetting uses the config path by default.

.PARAMETER ConfigPath
The config file. The certificate thumbprint is taken from its auth section.

.PARAMETER Thumbprint
The certificate thumbprint. Overrides the config (and then -ConfigPath is not needed).

.PARAMETER FromEnvironment
The name of an environment variable that holds the secret.

.EXAMPLE
.\tools\Protect-MggSecret.ps1 -Name connectors.contosoapi.auth.password -ConfigPath .\config\mgg.json
#>
param(
    [string]$Name,
    [string]$ConfigPath,
    [string]$Thumbprint,
    [string]$FromEnvironment
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
$ErrorActionPreference = 'Stop'
if (-not $Name) { throw 'give -Name (the name of the setting the sealed text is stored under)' }
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\lib\Mgg.Seal.psm1') -Force -DisableNameChecking

if (-not $Thumbprint) {
    if (-not $ConfigPath) { throw 'give -ConfigPath (the thumbprint is read from its auth section) or -Thumbprint' }
    $cfg = [IO.File]::ReadAllText((Convert-Path -LiteralPath $ConfigPath)) | ConvertFrom-Json -AsHashtable -Depth 50
    if ($cfg['auth'] -isnot [System.Collections.IDictionary] -or -not $cfg['auth']['thumbprint']) { throw "the config has no auth.thumbprint; give -Thumbprint" }
    $Thumbprint = [string]$cfg['auth']['thumbprint']
}

function ConvertTo-SealSecure([string]$Text) {
    $ss = [securestring]::new()
    foreach ($c in $Text.ToCharArray()) { $ss.AppendChar($c) }
    $ss.MakeReadOnly(); $ss
}

$secure = $null
if ($FromEnvironment) {
    $v = [Environment]::GetEnvironmentVariable($FromEnvironment)
    if ([string]::IsNullOrEmpty($v)) { throw "environment variable $FromEnvironment is not set or is empty" }
    $secure = ConvertTo-SealSecure $v; $v = $null
} elseif ($MyInvocation.ExpectingInput) {
    $line = @($input) | Select-Object -First 1
    $secure = ConvertTo-SealSecure ([string]$line).TrimEnd("`r", "`n"); $line = $null
} elseif ([Console]::IsInputRedirected) {
    $line = [Console]::In.ReadLine()
    if ($null -eq $line) { throw 'no secret on standard input' }
    $secure = ConvertTo-SealSecure $line.TrimEnd("`r", "`n"); $line = $null
} else {
    $secure = Read-Host -Prompt 'Secret' -AsSecureString
}
if ($secure.Length -eq 0) { throw 'the secret is empty' }
Protect-MggSecret -Name $Name -Secret $secure -Thumbprint $Thumbprint
