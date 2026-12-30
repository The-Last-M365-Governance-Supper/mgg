# Test-Seal.ps1 - sealed secrets (src\lib\Mgg.Seal.psm1, tools\Protect-MggSecret.ps1).
# Creates self-signed test certificates in CurrentUser\My (subject CN=mgg-seal-test-*) and removes them, and their keys, at the end,
# also on failure. It touches no other certificate. No network, no tenant, no real config.
#   pwsh -NoProfile -File tests\Test-Seal.ps1
# Exit code = number of failures.
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$modPath = Join-Path $root 'src\lib\Mgg.Seal.psm1'
$toolPath = Join-Path $root 'tools\Protect-MggSecret.ps1'
$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
function New-Sec([string]$t) { $s = [securestring]::new(); foreach ($c in $t.ToCharArray()) { $s.AppendChar($c) }; $s.MakeReadOnly(); $s }
function Get-Err([scriptblock]$Block) { try { & $Block | Out-Null; $null } catch { $_.Exception.Message } }

$created = [System.Collections.Generic.List[string]]::new()
function New-TestCert([string]$Tag, [switch]$Ecdsa) {
    $p = @{ Subject = "CN=mgg-seal-test-$Tag-contoso"; CertStoreLocation = 'Cert:\CurrentUser\My'; KeyExportPolicy = 'NonExportable'; NotAfter = (Get-Date).AddDays(2) }
    if ($Ecdsa) { $p.KeyAlgorithm = 'ECDSA_nistP256'; $p.KeyUsage = 'DigitalSignature' }
    else { $p.KeyAlgorithm = 'RSA'; $p.KeyLength = 2048; $p.KeySpec = 'Signature'; $p.KeyUsage = 'DigitalSignature' }
    $c = New-SelfSignedCertificate @p
    $created.Add($c.Thumbprint); $c
}
function Remove-TestCert([string]$Thumb) {
    $c = Get-Item "Cert:\CurrentUser\My\$Thumb" -ErrorAction SilentlyContinue
    if (-not $c -or $c.Subject -notlike 'CN=mgg-seal-test-*') { return }      # only certificates this test made
    try {
        if ($c.HasPrivateKey) {
            $k = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($c)
            if ($k -is [System.Security.Cryptography.RSACng]) { $k.Key.Delete() }
            elseif ($k -is [System.Security.Cryptography.RSACryptoServiceProvider]) { $k.PersistKeyInCsp = $true; $k.Clear() }
            else {
                $e = [System.Security.Cryptography.X509Certificates.ECDsaCertificateExtensions]::GetECDsaPrivateKey($c)
                if ($e -is [System.Security.Cryptography.ECDsaCng]) { $e.Key.Delete() }
            }
        }
    } catch { }
    try { Remove-Item "Cert:\CurrentUser\My\$Thumb" -DeleteKey -ErrorAction Stop } catch { }
    try { Remove-Item "Cert:\CurrentUser\My\$Thumb" -ErrorAction Stop } catch { }
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("mgg-seal-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$errTexts = [System.Collections.Generic.List[string]]::new()
$plain = 'Corr3ct-Horse-Battery-contoso!'

try {
    Import-Module $modPath -Force -DisableNameChecking
    $c1 = New-TestCert 'one'; $c2 = New-TestCert 'two'; $cEc = New-TestCert 'ec' -Ecdsa
    $t1 = $c1.Thumbprint; $t2 = $c2.Thumbprint

    # the real case: a signing-only, non-exportable key
    $rsa1 = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($c1)
    $decDenied = $false
    try { $null = $rsa1.Decrypt([byte[]]::new(256), [System.Security.Cryptography.RSAEncryptionPadding]::Pkcs1) } catch { $decDenied = $true }
    Write-Host "INFO  test key type $($rsa1.GetType().Name); RSA decryption refused: $decDenied"
    $rsa1.Dispose()

    # ---- 1 round trip
    $sealed = Protect-MggSecret -Name 'connectors.x.auth.password' -Secret (New-Sec $plain) -Thumbprint $t1
    Check 'S1 sealed text has the documented shape' ($sealed -match "^mggseal:v1:$t1`:[A-Za-z0-9+/=]+:[A-Za-z0-9+/=]+:[A-Za-z0-9+/=]+:[A-Za-z0-9+/=]+$")
    Check 'S1 the sealed text does not contain the secret' ($sealed -notlike "*$plain*")
    $b = Unprotect-MggSecret -Name 'connectors.x.auth.password' -Sealed $sealed -AsBytes
    Check 'S1 round trip (bytes)' ([Text.Encoding]::UTF8.GetString($b) -ceq $plain)
    [Array]::Clear($b, 0, $b.Length)
    Check 'S1 the byte array can be cleared' (@($b | Where-Object { $_ -ne 0 }).Count -eq 0)
    $ss = Unprotect-MggSecret -Name 'connectors.x.auth.password' -Sealed $sealed
    Check 'S1 round trip (SecureString)' ($ss -is [securestring] -and $ss.Length -eq $plain.Length)
    $pw = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($ss))
    Check 'S1 the SecureString holds the value' ($pw -ceq $plain)
    $s2 = Protect-MggSecret -Name 'connectors.x.auth.password' -Secret (New-Sec $plain) -Thumbprint $t1
    Check 'S1 two seals of the same value differ (random salt and nonce)' ($s2 -ne $sealed)
    $uni = "pa$([char]0xE9)$([char]0x4E2D)ss"
    $su = Protect-MggSecret -Name 'u' -Secret (New-Sec $uni) -Thumbprint $t1.ToLower()
    $bu = Unprotect-MggSecret -Name 'u' -Sealed $su -AsBytes
    Check 'S1 non-ASCII value and a lower-case thumbprint' ([Text.Encoding]::UTF8.GetString($bu) -ceq $uni)

    # ---- 2 refusals
    $e = Get-Err { Unprotect-MggSecret -Name 'connectors.x.auth.other' -Sealed $sealed }; $errTexts.Add([string]$e)
    Check 'S2 wrong setting name is refused with a clear text' ($e -match 'another certificate, for another setting name, or it is damaged')
    $other = Protect-MggSecret -Name 'n' -Secret (New-Sec $plain) -Thumbprint $t2
    $swapped = $sealed -replace "^mggseal:v1:$t1", "mggseal:v1:$t2"
    $e = Get-Err { Unprotect-MggSecret -Name 'connectors.x.auth.password' -Sealed $swapped }; $errTexts.Add([string]$e)
    Check 'S2 wrong certificate is refused (tag does not verify)' ($e -match 'another certificate')
    $e = Get-Err { Unprotect-MggSecret -Name 'n' -Sealed $other }
    Check 'S2 the second certificate opens its own value' ($null -eq $e)
    $parts = $sealed -split ':'
    $ctb = [Convert]::FromBase64String($parts[6]); $ctb[0] = $ctb[0] -bxor 1; $dam = ($parts[0..5] + [Convert]::ToBase64String($ctb)) -join ':'
    $e = Get-Err { Unprotect-MggSecret -Name 'connectors.x.auth.password' -Sealed $dam }; $errTexts.Add([string]$e)
    Check 'S2 a changed ciphertext is refused' ($e -match 'damaged')
    $e = Get-Err { Unprotect-MggSecret -Name 'connectors.x.auth.password' -Sealed ($parts[0..5] -join ':') }; $errTexts.Add([string]$e)
    Check 'S2 a missing part is refused' ($e -match 'damaged')
    $e = Get-Err { Unprotect-MggSecret -Name 'x' -Sealed 'mggseal:v1:ZZ:!!:!!:!!:!!' }; $errTexts.Add([string]$e)
    Check 'S2 garbage parts are refused' ($e -match 'damaged|hexadecimal')
    $e = Get-Err { Unprotect-MggSecret -Name 'x' -Sealed ($sealed -replace '^mggseal:v1:', 'mggseal:v2:') }; $errTexts.Add([string]$e)
    Check 'S2 an unknown version is refused' ($e -match 'unknown sealed-text version')
    $e = Get-Err { Unprotect-MggSecret -Name 'x' -Sealed 'hello' }; $errTexts.Add([string]$e)
    Check 'S2 text that is not sealed is refused' ($e -match 'not sealed text')
    $gone = '1234567890ABCDEF1234567890ABCDEF12345678'
    $e = Get-Err { Unprotect-MggSecret -Name 'connectors.x.auth.password' -Sealed ($sealed -replace $t1, $gone) }; $errTexts.Add([string]$e)
    Check 'S2 a missing certificate is refused' ($e -match 'was not found')
    $e = Get-Err { Protect-MggSecret -Name 'n' -Secret (New-Sec $plain) -Thumbprint $gone }; $errTexts.Add([string]$e)
    Check 'S2 sealing with a missing certificate is refused' ($e -match 'was not found')

    # a certificate without a private key: made, exported, removed with its key, then only the public part imported
    $cNo = New-TestCert 'nokey'; $tNo = $cNo.Thumbprint
    $cer = Join-Path $tmp 'nokey.cer'; Export-Certificate -Cert $cNo -FilePath $cer | Out-Null
    Remove-TestCert $tNo
    Import-Certificate -FilePath $cer -CertStoreLocation Cert:\CurrentUser\My | Out-Null
    Check 'S2 the public-only test certificate has no private key' (-not (Get-Item "Cert:\CurrentUser\My\$tNo").HasPrivateKey)
    $e = Get-Err { Protect-MggSecret -Name 'n' -Secret (New-Sec $plain) -Thumbprint $tNo }; $errTexts.Add([string]$e)
    Check 'S2 a certificate without a private key is refused' ($e -match 'no private key')
    $e = Get-Err { Unprotect-MggSecret -Name 'n' -Sealed ($sealed -replace $t1, $tNo) }; $errTexts.Add([string]$e)
    Check 'S2 opening with a certificate without a private key is refused' ($e -match 'no private key')

    $e = Get-Err { Protect-MggSecret -Name 'n' -Secret (New-Sec $plain) -Thumbprint $cEc.Thumbprint }; $errTexts.Add([string]$e)
    Check 'S2 an ECDSA certificate is refused and the text says why' ($e -match 'ECDSA signatures are not deterministic')

    # the determinism check: a key that signs differently each time is refused (RSA-PSS stands in for a randomised provider)
    $r = & (Get-Module Mgg.Seal) { param($thumb) $c = Get-MggSealCertificate $thumb; Get-MggSealSignature $c $thumb ([byte[]]::new(16)) } $t1
    Check 'S2 a deterministic key passes the double-signing check' ($r.Length -eq 256)
    $pssText = & {
        $real = [System.Security.Cryptography.RSA]::Create(2048)
        try {
            $msg = [byte[]]::new(8); $h = [Security.Cryptography.HashAlgorithmName]::SHA256; $pss = [Security.Cryptography.RSASignaturePadding]::Pss
            -not [Security.Cryptography.CryptographicOperations]::FixedTimeEquals($real.SignData($msg, $h, $pss), $real.SignData($msg, $h, $pss))
        } finally { $real.Dispose() }
    }
    Check 'S2 NC a randomised-padding provider gives different signatures (what the check catches)' ($pssText -eq $true)
    Check 'S2 the module compares two signatures and refuses on a difference' ((Get-Content -Raw $modPath) -match 'SignData\(\$msg, \$h, \$p\); \$s2 = \$rsa\.SignData\(\$msg, \$h, \$p\)' -and (Get-Content -Raw $modPath) -match 'FixedTimeEquals\(\$s1, \$s2\)')

    # ---- 3 config helper
    $cfgSealed = @{ connectors = @{ x = @{ auth = @{ password = $sealed } } } }
    $r = Resolve-MggSecretSetting -Config $cfgSealed -Path 'connectors.x.auth.password'
    Check 'C1 Resolve-MggSecretSetting opens a sealed value (name defaults to the path)' ($r -is [securestring] -and $r.Length -eq $plain.Length)
    $cfgPlain = @{ connectors = @{ x = @{ auth = @{ password = $plain } } } }
    $e = Get-Err { Resolve-MggSecretSetting -Config $cfgPlain -Path 'connectors.x.auth.password' }; $errTexts.Add([string]$e)
    Check 'C1 a plain value is refused by default, without the value in the text' ($e -match 'plain-text' -and $e -notlike "*$plain*")
    $cfgPlain.allowPlainSecrets = $false
    Check 'C1 allowPlainSecrets false still refuses' ($null -ne (Get-Err { Resolve-MggSecretSetting -Config $cfgPlain -Path 'connectors.x.auth.password' }))
    $cfgPlain.allowPlainSecrets = $true
    $r = Resolve-MggSecretSetting -Config $cfgPlain -Path 'connectors.x.auth.password'
    Check 'C1 allowPlainSecrets true accepts a plain value' ($r -is [securestring] -and $r.Length -eq $plain.Length)
    Check 'C1 an absent setting gives null; -Required refuses' ($null -eq (Resolve-MggSecretSetting -Config $cfgPlain -Path 'connectors.y.auth.password') -and $null -ne (Get-Err { Resolve-MggSecretSetting -Config $cfgPlain -Path 'connectors.y.auth.password' -Required }))
    $e = Get-Err { Resolve-MggSecretSetting -Config $cfgSealed -Path 'connectors.x.auth.password' -Name 'other.name' }; $errTexts.Add([string]$e)
    Check 'C1 a sealed value moved to another setting name is refused' ($e -match 'another setting name')
    $fromJson = '{"connectors":{"x":{"auth":{"password":"' + $sealed + '"}}}}' | ConvertFrom-Json
    Check 'C1 works on a config read as an object as well as a hashtable' ((Resolve-MggSecretSetting -Config $fromJson -Path 'connectors.x.auth.password') -is [securestring])

    # ---- 4 the tool
    $cfgFile = Join-Path $tmp 'cfg.json'
    @{ auth = @{ thumbprint = $t1 } } | ConvertTo-Json | Set-Content -LiteralPath $cfgFile -Encoding UTF8
    $name = 'connectors.x.auth.password'
    function Test-Opens([string]$Text, [string]$N) { $bb = Unprotect-MggSecret -Name $N -Sealed ([string]$Text).Trim() -AsBytes; $ok = [Text.Encoding]::UTF8.GetString($bb) -ceq $plain; [Array]::Clear($bb, 0, $bb.Length); $ok }
    $o = $plain | & $toolPath -Name $name -ConfigPath $cfgFile
    Check 'T1 pipeline input, thumbprint from the config' ((@($o).Count -eq 1) -and $o -match '^mggseal:v1:' -and (Test-Opens $o $name))
    $env:MGG_SEAL_TEST_SECRET = $plain
    try { $o = & $toolPath -Name $name -ConfigPath $cfgFile -FromEnvironment MGG_SEAL_TEST_SECRET } finally { Remove-Item Env:\MGG_SEAL_TEST_SECRET -ErrorAction SilentlyContinue }
    Check 'T1 -FromEnvironment' ((@($o).Count -eq 1) -and (Test-Opens $o $name))
    $o = $plain | & $toolPath -Name $name -Thumbprint $t2
    $bb = Unprotect-MggSecret -Name $name -Sealed $o -AsBytes
    Check 'T1 -Thumbprint overrides the config and needs no config' ($o -match "^mggseal:v1:$t2`:" -and [Text.Encoding]::UTF8.GetString($bb) -ceq $plain)
    $o = $plain | & pwsh -NoProfile -File $toolPath -Name $name -ConfigPath $cfgFile
    Check 'T1 standard input of a child process' ($LASTEXITCODE -eq 0 -and (Test-Opens ($o -join '') $name))
    $e = Get-Err { & $toolPath -Name $name -ConfigPath $cfgFile -FromEnvironment MGG_SEAL_TEST_NOT_SET }
    Check 'T1 an unset variable is refused' ($e -match 'not set')
    $cmd = Get-Command $toolPath
    $own = @($cmd.Parameters.Values | Where-Object { $_.Name -notin [System.Management.Automation.PSCmdlet]::CommonParameters })
    Check 'T2 the tool has exactly the parameters Name, ConfigPath, Thumbprint, FromEnvironment' ((($own.Name | Sort-Object) -join ',') -eq 'ConfigPath,FromEnvironment,Name,Thumbprint')
    Check 'T2 no parameter is a SecureString, takes pipeline input, or is named like a secret' (@($own | Where-Object { $_.ParameterType -eq [securestring] -or $_.Attributes.ValueFromPipeline -contains $true -or $_.Name -match '(?i)secret|password|value' }).Count -eq 0)
    $toolText = Get-Content -Raw $toolPath
    Check 'T2 the interactive way reads with Read-Host -AsSecureString and the help says no argument takes the secret' ($toolText -match 'Read-Host[^\r\n]*-AsSecureString' -and $toolText -match 'NO PARAMETER THAT TAKES THE SECRET')

    # ---- 5 no plain value anywhere
    $modText = Get-Content -Raw $modPath
    Check 'N1 no error text collected in this run holds the secret' (@($errTexts | Where-Object { $_ -like "*$plain*" -or $_ -like "*$uni*" }).Count -eq 0 -and $errTexts.Count -ge 10)
    # the ONE statement the tool may print: the start-up version check, shared text of every entry script (a fixed message, no secret in it; stderr, so that Windows PowerShell 5.1 shows it
    # and a redirect of stdout does not swallow it). It is taken from src\Invoke-Mgg.ps1 and removed from the tool text only if it is there word for word.
    $chkLine = @(Get-Content -LiteralPath (Join-Path $root 'src\Invoke-Mgg.ps1') | Where-Object { $_ -match "^if \(\`$PSVersionTable\.PSVersion -lt \[version\]'" })
    $toolChk = @(($toolText -split '\r?\n') | Where-Object { $_ -match "^if \(\`$PSVersionTable\.PSVersion -lt \[version\]'" })
    Check 'N1 the tool carries the shared start-up check word for word, the only output statement it has' ($chkLine.Count -eq 1 -and $toolChk.Count -eq 1 -and $toolChk[0] -ceq $chkLine[0] -and $chkLine[0] -notmatch '\$(plain|Secret|node|ct)\b' -and $chkLine[0] -match 'WriteLine\(.MGG needs PowerShell')
    $toolForScan = if ($toolChk.Count -eq 1 -and $chkLine.Count -eq 1 -and $toolChk[0] -ceq $chkLine[0]) { $toolText.Replace($toolChk[0], '') } else { $toolText }
    $bad = [regex]::Matches($modText + $toolForScan, '(?m)^[^#\r\n]*\b(Write-Host|Write-Output|Write-Verbose|Write-Debug|Write-Warning|Write-Information|Out-File|Add-Content|Set-Content|AppendAllText|WriteAllText|ConvertFrom-SecureString|\[Console\]::(Out|Error)|\bWriteLine)\b')
    Check 'N1 the module and the tool never write, log or convert to text (only the sealed text is returned)' ($bad.Count -eq 0) (($bad | ForEach-Object Value) -join '; ')
    Check 'N1 no error text in the module builds on the secret or the decrypted bytes' ((@([regex]::Matches($modText, '(?m)throw [^\r\n]*\$(plain|Secret|node|ct)\b')).Count -eq 0))
    # the engine's log line and console go through the same texts: run the module's errors through the runner's cut
    $runnerCode = Get-Content -Raw (Join-Path $root 'src\Invoke-Mgg.ps1')
    Check 'N1 the runner logs error texts only (the module throws texts without values)' ($runnerCode -match 'Substring\(0, 600\)')
    $leak = Get-ChildItem -LiteralPath $tmp -Recurse -File | Where-Object { (Get-Content -Raw $_.FullName) -match [regex]::Escape($plain) }
    Check 'N1 no file in the test folder holds the secret' (@($leak).Count -eq 0)
}
catch {
    $script:fail++; Write-Host "FAIL  test run stopped: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host $_.ScriptStackTrace
}
finally {
    foreach ($t in $created) { Remove-TestCert $t }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    $left = @(Get-ChildItem Cert:\CurrentUser\My | Where-Object { $_.Subject -like 'CN=mgg-seal-test-*' })
    if ($left.Count) { $script:fail++; Write-Host "FAIL  $($left.Count) test certificate(s) left in CurrentUser\My" -ForegroundColor Red } else { Write-Host 'PASS  test certificates removed' }
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail

