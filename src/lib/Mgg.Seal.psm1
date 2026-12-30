# Mgg.Seal.psm1 - sealed secrets.
# A secret that is not a certificate (a service account password, a client secret) never sits in a config file in plain text. It is
# sealed with the certificate the engine signs in with. Only the holder of that certificate's private key on this machine can open it.
#
# Why not encrypt to the certificate: the sign-in key is usually signing-only and not exportable (RSA decryption answers "Access denied").
# What works: an RSA PKCS#1 v1.5 SHA-256 signature is deterministic, so a key can be derived from a signature.
#   sig  = RSA-PKCS1-v1.5-SHA256 signature by the certificate's private key over  mgg-seal-v1|<THUMBPRINT>|<base64 salt>
#   key  = HKDF-SHA256(ikm = sig, salt = salt, info = 'mgg-seal-v1', 32 bytes)
#   text = AES-256-GCM(key, random 12-byte nonce, aad = 'mgg-seal-v1|<setting name>')
# Sealed text: mggseal:v1:<thumbprint>:<b64 salt>:<b64 nonce>:<b64 tag>:<b64 ciphertext>
# Before the signature is trusted it is made twice and compared: a provider that randomises the padding gives two different signatures
# and is refused. ECDSA signatures are not deterministic and cannot be used.
# The plain value is held as a SecureString (or a byte array the caller clears). It is never written to a log, an error text or the console.
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'Mgg.Runtime.psm1') -DisableNameChecking      # ConvertTo-MggThumbprint: the one cleaner of a thumbprint typed or pasted by a person

$script:SealTag   = 'mgg-seal-v1'
$script:SealPrefix = 'mggseal:'

function ConvertTo-MggSealThumbprint([string]$Thumbprint) {
    $t = ConvertTo-MggThumbprint ([string]$Thumbprint)
    if ($t -notmatch '^[0-9A-F]{40}$') { throw 'the certificate thumbprint must be 40 hexadecimal characters' }
    $t
}

function Get-MggSealCertificate([string]$Thumbprint) {
    # Same places and order as the sign-in certificate of the engine: LocalMachine\My, then CurrentUser\My.
    $found = @(Get-ChildItem Cert:\LocalMachine\My, Cert:\CurrentUser\My -ErrorAction SilentlyContinue | Where-Object { $_.Thumbprint -eq $Thumbprint })
    if ($found.Count -eq 0) { throw "Certificate $Thumbprint was not found in LocalMachine\My or CurrentUser\My" }
    $c = @($found | Where-Object { $_.HasPrivateKey }) | Select-Object -First 1
    if (-not $c) { throw "Certificate $Thumbprint is installed but has no private key on this machine" }
    $c
}

function Get-MggSealSignature($Cert, [string]$Thumbprint, [byte[]]$Salt) {
    # Returns the signature over the seal message. Signs twice and compares: refuses a non-deterministic provider.
    $rsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($Cert)
    if (-not $rsa) {
        $ec = [System.Security.Cryptography.X509Certificates.ECDsaCertificateExtensions]::GetECDsaPrivateKey($Cert)
        if ($ec) { $ec.Dispose(); throw "Certificate $Thumbprint has an ECDSA key. ECDSA signatures are not deterministic, so a sealing key cannot be derived from them; use a certificate with an RSA key" }
        throw "Certificate $Thumbprint has no usable RSA private key"
    }
    try {
        $msg = [Text.Encoding]::UTF8.GetBytes("$($script:SealTag)|$Thumbprint|$([Convert]::ToBase64String($Salt))")
        $h = [Security.Cryptography.HashAlgorithmName]::SHA256; $p = [Security.Cryptography.RSASignaturePadding]::Pkcs1
        try { $s1 = $rsa.SignData($msg, $h, $p); $s2 = $rsa.SignData($msg, $h, $p) }
        catch { throw "Certificate $Thumbprint private key could not sign: $($_.Exception.Message)" }
        if (-not [Security.Cryptography.CryptographicOperations]::FixedTimeEquals($s1, $s2)) {
            [Array]::Clear($s1, 0, $s1.Length); [Array]::Clear($s2, 0, $s2.Length)
            throw "Certificate $Thumbprint private key gives a different signature each time (randomised padding): a sealing key cannot be derived from it"
        }
        [Array]::Clear($s2, 0, $s2.Length)
        , $s1
    } finally { $rsa.Dispose() }
}

function Get-MggSealKey($Cert, [string]$Thumbprint, [byte[]]$Salt) {
    $sig = Get-MggSealSignature $Cert $Thumbprint $Salt
    try {
        , [Security.Cryptography.HKDF]::DeriveKey([Security.Cryptography.HashAlgorithmName]::SHA256, $sig, 32, $Salt, [Text.Encoding]::UTF8.GetBytes($script:SealTag))
    } finally { [Array]::Clear($sig, 0, $sig.Length) }
}

function ConvertTo-MggSealBytes([securestring]$Secret) {
    # SecureString to UTF-8 bytes without making a .NET string. The caller clears the array.
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secret)
    $chars = [char[]]::new($Secret.Length)
    try {
        [Runtime.InteropServices.Marshal]::Copy($bstr, $chars, 0, $chars.Length)
        , [Text.Encoding]::UTF8.GetBytes($chars)
    } finally { [Array]::Clear($chars, 0, $chars.Length); [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

function ConvertFrom-MggSealBytes([byte[]]$Bytes) {
    $chars = [Text.Encoding]::UTF8.GetChars($Bytes)
    try {
        $ss = [securestring]::new()
        foreach ($c in $chars) { $ss.AppendChar($c) }
        $ss.MakeReadOnly(); $ss
    } finally { [Array]::Clear($chars, 0, $chars.Length) }
}

function Protect-MggSecret {
    <#
    .SYNOPSIS
    Seals a secret with a certificate and returns the sealed text.
    .DESCRIPTION
    -Name is the name of the setting the text will be stored under (use the config path, for example connectors.x.auth.password).
    The name is bound into the text: a sealed value cannot be moved to another setting. -Secret is a SecureString, never plain text.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][securestring]$Secret,
        [Parameter(Mandatory)][string]$Thumbprint
    )
    if ([string]::IsNullOrWhiteSpace($Name)) { throw 'a setting name is required' }
    if ($Secret.Length -eq 0) { throw 'the secret is empty' }
    $thumb = ConvertTo-MggSealThumbprint $Thumbprint
    $cert = Get-MggSealCertificate $thumb
    $salt = [byte[]]::new(16); [Security.Cryptography.RandomNumberGenerator]::Fill($salt)
    $nonce = [byte[]]::new(12); [Security.Cryptography.RandomNumberGenerator]::Fill($nonce)
    $key = $null; $plain = $null; $aes = $null
    try {
        $key = Get-MggSealKey $cert $thumb $salt
        $plain = ConvertTo-MggSealBytes $Secret
        $ct = [byte[]]::new($plain.Length); $tag = [byte[]]::new(16)
        $aes = [Security.Cryptography.AesGcm]::new($key, 16)
        $aes.Encrypt($nonce, $plain, $ct, $tag, [Text.Encoding]::UTF8.GetBytes("$($script:SealTag)|$Name"))
        $b = { param($x) [Convert]::ToBase64String($x) }
        "mggseal:v1:${thumb}:$(& $b $salt):$(& $b $nonce):$(& $b $tag):$(& $b $ct)"
    } finally {
        if ($aes) { $aes.Dispose() }
        if ($key) { [Array]::Clear($key, 0, $key.Length) }
        if ($plain) { [Array]::Clear($plain, 0, $plain.Length) }
    }
}

function Unprotect-MggSecret {
    <#
    .SYNOPSIS
    Opens sealed text. Returns a SecureString, or with -AsBytes a byte array (UTF-8) that the caller must clear with [Array]::Clear.
    .DESCRIPTION
    Refuses with a clear error when the certificate is missing, has no private key, is not RSA, gives non-deterministic signatures, when
    the text is damaged, when it was sealed with another certificate or for another setting name, or when the format version is unknown.
    The error texts never contain the secret.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Sealed,
        [switch]$AsBytes
    )
    $parts = $Sealed.Trim() -split ':'
    if ($parts.Count -lt 2 -or $parts[0] -ne 'mggseal') { throw 'this is not sealed text (it must start with mggseal:)' }
    if ($parts[1] -ne 'v1') { throw "unknown sealed-text version '$($parts[1] -replace '[^\w.-]', '?')': this engine opens v1 only" }
    if ($parts.Count -ne 7) { throw 'the sealed text is damaged (wrong number of parts)' }
    try {
        $thumb = ConvertTo-MggSealThumbprint $parts[2]
        $salt = [Convert]::FromBase64String($parts[3]); $nonce = [Convert]::FromBase64String($parts[4])
        $tag = [Convert]::FromBase64String($parts[5]); $ct = [Convert]::FromBase64String($parts[6])
    } catch { throw 'the sealed text is damaged (a part is not valid)' }
    if ($salt.Length -ne 16 -or $nonce.Length -ne 12 -or $tag.Length -ne 16) { throw 'the sealed text is damaged (a part has the wrong length)' }
    $cert = Get-MggSealCertificate $thumb
    $key = $null; $plain = $null; $aes = $null; $ok = $false
    try {
        $key = Get-MggSealKey $cert $thumb $salt
        $plain = [byte[]]::new($ct.Length)
        $aes = [Security.Cryptography.AesGcm]::new($key, 16)
        try { $aes.Decrypt($nonce, $ct, $tag, $plain, [Text.Encoding]::UTF8.GetBytes("$($script:SealTag)|$Name")) }
        catch { throw "the sealed value for '$Name' could not be opened: it was sealed with another certificate, for another setting name, or it is damaged" }
        $ok = $true
        if ($AsBytes) { $out = $plain; $plain = $null; , $out } else { ConvertFrom-MggSealBytes $plain }
    } finally {
        if ($aes) { $aes.Dispose() }
        if ($key) { [Array]::Clear($key, 0, $key.Length) }
        if ($plain) { [Array]::Clear($plain, 0, $plain.Length) }
    }
}

function Get-MggSealConfigValue($Node, [string]$Key) {
    if ($null -eq $Node) { return $null }
    if ($Node -is [System.Collections.IDictionary]) { if ($Node.Contains($Key)) { return $Node[$Key] } else { return $null } }
    $p = $Node.PSObject.Properties[$Key]; if ($p) { $p.Value } else { $null }
}

function Resolve-MggSecretSetting {
    <#
    .SYNOPSIS
    Returns the value of a config setting that the engine documents as a secret. The setting may be sealed text.
    .DESCRIPTION
    -Path is the dotted path in the config (connectors.x.auth.password). -Name is the name the value was sealed under; it defaults to -Path.
    Returns a SecureString (or bytes with -AsBytes), or $null when the setting is absent or empty (use -Required to refuse that).
    A plain-text value is refused unless the config says allowPlainSecrets: true (default false; for tests only).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)][string]$Path,
        [string]$Name,
        [switch]$AsBytes,
        [switch]$Required
    )
    if (-not $Name) { $Name = $Path }
    $node = $Config
    foreach ($seg in $Path.Split('.')) { $node = Get-MggSealConfigValue $node $seg; if ($null -eq $node) { break } }
    if ($null -eq $node -or ($node -is [string] -and [string]::IsNullOrWhiteSpace($node))) {
        if ($Required) { throw "the setting '$Path' is required and is not set" }
        return $null
    }
    if ($node -isnot [string]) { throw "the setting '$Path' must be a text value" }
    if ($node.TrimStart().StartsWith($script:SealPrefix)) { return (Unprotect-MggSecret -Name $Name -Sealed $node -AsBytes:$AsBytes) }
    if ((Get-MggSealConfigValue $Config 'allowPlainSecrets') -ne $true) {
        throw "the setting '$Path' holds a plain-text value. Seal it with tools\Protect-MggSecret.ps1 and put the sealed text in the config"
    }
    if ($AsBytes) { , [Text.Encoding]::UTF8.GetBytes($node) } else { ConvertFrom-MggSealBytes ([Text.Encoding]::UTF8.GetBytes($node)) }
}

Export-ModuleMember -Function Protect-MggSecret, Unprotect-MggSecret, Resolve-MggSecretSetting
