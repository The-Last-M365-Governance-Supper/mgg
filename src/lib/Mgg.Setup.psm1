# Mgg.Setup.psm1 - what the console's first-start Set up needs (docs\console.md, "Set up"), and nothing else of the console.
# No HTTP listener and no config write here: the console owns both. This module holds
#   * the permissions derivation (collector header -> table / list of application permissions), shared with tests\Test-SecurityClaims.ps1,
#   * the checks of the steps (machine, ids, store path, certificates), the self-signed certificate (public .cer only, never a private key),
#   * the one sign-in test (token + one harmless GET per API, through the engine's own HTTP module Mgg.Http.psm1, so all its rules apply).
# Nothing here is called unless the operator asks for it in the console; nothing leaves the machine except the sign-in test.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Mgg.Runtime.psm1') -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot 'Mgg.Http.psm1') -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot 'Mgg.Exo.psm1') -DisableNameChecking

# ---------------------------------------------------------------- permissions: the collector headers
function Read-MggCollectorHeader([string]$Path) {
    $text = [IO.File]::ReadAllText($Path)
    $m = [regex]::Match($text, '(?s)\A﻿?\s*<#mgg[ \t]*\r?\n(.*?)\r?\n[ \t]*#>')
    if (-not $m.Success) { return $null }
    $h = [ordered]@{}
    foreach ($line in ($m.Groups[1].Value -split '\r?\n')) {
        $kv = [regex]::Match($line, '^\s*([A-Za-z]+)\s*:\s*(.*?)\s*$')
        if ($kv.Success) { $h[$kv.Groups[1].Value] = $kv.Groups[2].Value }
    }
    [pscustomobject]@{ Header = $h; Text = $text }
}

function Get-MggCollectorHeaders {
    # One object per collector file, in file name order: File, Name, Header (the <#mgg block as an ordered table, or $null), Text (the file text).
    param([Parameter(Mandatory)][string]$CollectorsDir)
    foreach ($f in @(Get-ChildItem -LiteralPath $CollectorsDir -Filter *.ps1 -File | Sort-Object Name)) {
        $r = Read-MggCollectorHeader $f.FullName
        [pscustomobject]@{ File = $f; Name = $f.BaseName; Header = $(if ($r) { $r.Header } else { $null }); Text = $(if ($r) { $r.Text } else { '' }) }
    }
}

function Get-MggApiName($Collector) {
    $conn = [string]$Collector.Header['connector']
    switch ($conn) {
        'graph'   { if ($Collector.Text -match 'graph\.microsoft\.com/beta') { 'Microsoft Graph beta' } else { 'Microsoft Graph v1.0' } }
        'spo'     { 'SharePoint REST (/_api)' }
        'powerbi' { 'Power BI REST (admin)' }
        'exo'     { 'Exchange Online (ExchangeOnlineManagement cmdlets)' }
        default   { $conn }
    }
}

function Get-MggPermissionTable {
    # The rows of the permissions table of docs\security-assessment.md, one per collector (what -PrintTable of Test-SecurityClaims.ps1 printed).
    param([Parameter(Mandatory)]$Collector)
    foreach ($c in $Collector) {
        $perm = ([string]$c.Header['permissions']).Replace('|', '\|')
        $lic = '-'
        $m = [regex]::Match([string]$c.Header['permissions'], '(?i)needs? (Microsoft Entra ID P1 or P2)')
        if ($m.Success) { $lic = $m.Groups[1].Value }
        "| $($c.Name) | $(Get-MggApiName $c) | $perm | $($c.Header['shape']) | $lic |"
    }
}

function Get-MggPermissionToken([string]$Text) {
    @([regex]::Matches(($Text -replace '\([^)]*\)', ' '), '[A-Za-z]+(?:\.[A-Za-z0-9]+)+') | ForEach-Object { $_.Value })
}

# The permissions broader than "read", with the reason (docs\security-assessment.md section 2). Test-SecurityClaims.ps1 keeps its own list and checks that this one names the same permissions.
$script:BroaderPermission = @{
    'Sites.FullControl.All' = 'Broader than the use. The engine only sends GET to /_api/, but Microsoft requires this permission (or Sites.Selected, not verified here) for app-only SharePoint REST with a certificate.'
    'Calendars.ReadBasic.All' = 'Gives the times and the free/busy status of events in every mailbox, without subject, body or attendees. The collector asks only about room mailboxes.'
    'Exchange.ManageAsApp' = 'Lets the app sign in to Exchange Online without a user. It carries no mailbox rights itself: what the app may do is decided by the Exchange role you give it, which must be a view-only role.'
}
function Get-MggBroaderPermission { $script:BroaderPermission.Clone() }

$script:EntraApiName = @{ graph = 'Microsoft Graph'; spo = 'Office 365 SharePoint Online'; powerbi = 'Power BI Service'; exo = 'Office 365 Exchange Online' }
$script:ApiLabel = @{ graph = 'Microsoft Graph'; spo = 'SharePoint Online'; powerbi = 'Power BI'; exo = 'Exchange Online' }
function Get-MggApiLabel([string]$Connector) { if ($script:ApiLabel[$Connector]) { $script:ApiLabel[$Connector] } else { $Connector } }

function Get-MggPermissionPlan {
    # The application permissions the chosen feeds need, grouped by API. -Collector: the objects of Get-MggCollectorHeaders; -Feed: the names of the chosen feeds.
    # Each entry: api (connector), entraApi (what to look for under "Add a permission"), permission, role (required | alternative | optional), readOnly, reason, feeds.
    # Where a header says "X or Y" the administrator grants one: Y is an alternative. "add Z to also get ..." names an optional extra.
    param([Parameter(Mandatory)]$Collector, [Parameter(Mandatory)][string[]]$Feed)
    $rank = @{ required = 0; alternative = 1; optional = 2 }
    $entries = [ordered]@{}
    $notes = [System.Collections.Generic.List[object]]::new()
    foreach ($c in @($Collector | Where-Object { $Feed -contains $_.Name })) {
        $conn = [string]$c.Header['connector']
        $text = [string]$c.Header['permissions']
        $plain = $text -replace '\([^)]*\)', ' '
        $cut = [regex]::Match($plain, '(?i)(?:^|[;,.]\s*|\s)add\s')
        $head = if ($cut.Success) { $plain.Substring(0, $cut.Index) } else { $plain }
        $tail = if ($cut.Success) { $plain.Substring($cut.Index) } else { '' }
        foreach ($part in @(@{ Text = $head; Tail = $false }, @{ Text = $tail; Tail = $true })) {
            foreach ($m in [regex]::Matches($part.Text, '[A-Za-z]+(?:\.[A-Za-z0-9]+)+')) {
                $role = 'required'
                if ($part.Tail) { $role = 'optional' }
                elseif ($part.Text.Substring(0, $m.Index) -match '(?i)\bor\s+$') { $role = 'alternative' }
                $key = "$conn|$($m.Value)"
                if (-not $entries.Contains($key)) {
                    $broad = $script:BroaderPermission[$m.Value]
                    $entries[$key] = [ordered]@{ api = $conn; apiLabel = (Get-MggApiLabel $conn); entraApi = $script:EntraApiName[$conn]; permission = $m.Value; role = $role; readOnly = (-not $broad); reason = $(if ($broad) { $broad } else { $null }); feeds = [System.Collections.Generic.List[string]]::new() }
                }
                $e = $entries[$key]
                if ($rank[$role] -lt $rank[$e.role]) { $e.role = $role }
                if (-not $e.feeds.Contains($c.Name)) { $e.feeds.Add($c.Name) }
            }
        }
        if ($text -match '(?i)needs? Microsoft Entra ID P1 or P2') { $notes.Add([ordered]@{ feed = $c.Name; note = 'The tenant needs Microsoft Entra ID P1 or P2 for this feed.' }) }
        if ($conn -eq 'exo') { if (-not @($notes | Where-Object { $_.api -eq 'exo' }).Count) { $notes.Add([ordered]@{ api = 'exo'; feed = $null; note = 'Exchange: besides the permission, give the app a view-only Exchange role in the tenant (a role assignment to its service principal). Nothing in this engine does that for you.' }) } }
        if ($conn -eq 'powerbi') { if (-not @($notes | Where-Object { $_.api -eq 'powerbi' }).Count) { $notes.Add([ordered]@{ api = 'powerbi'; feed = $null; note = 'Power BI: the admin APIs need the tenant setting Service principals can access read-only admin APIs (Fabric admin portal, Admin API settings), enabled for a security group that holds the app; the app must have no Power BI permission that needs admin consent. The scan feed (powerbi-scan) returns the people of a workspace and the dataset owners only if the setting Enhance admin APIs responses with detailed metadata allows it. An empty list from a Power BI feed is refused unless allowEmpty is set for that feed.' }) } }
    }
    $order = 'graph', 'spo', 'powerbi', 'exo'
    $list = @($entries.Values | Sort-Object @{ Expression = { $i = [array]::IndexOf($order, $_.api); if ($i -lt 0) { 99 } else { $i } } }, @{ Expression = { $rank[$_.role] } }, @{ Expression = { $_.permission } })
    foreach ($e in $list) { $e.feeds = @($e.feeds) }
    [ordered]@{ permissions = $list; notes = @($notes); apis = @($list | ForEach-Object { $_.api } | Select-Object -Unique) }
}

function Get-MggPackFeed {
    # The feeds that fill the landing tables a pack reads: -PackTable = the lower-case table names of landing-tables.txt, -Collector = Get-MggCollectorHeaders.
    # Sweeps and deltas first, visit feeds after them (a visit feed takes its items from a sweep), each group in name order.
    param([Parameter(Mandatory)][AllowEmptyCollection()][string[]]$PackTable, [Parameter(Mandatory)]$Collector)
    $want = @{}; foreach ($t in $PackTable) { $want[$t.ToLowerInvariant()] = $true }
    $hit = @(foreach ($c in $Collector) {
        if (-not $c.Header) { continue }
        $tables = @(([string]$c.Header['tables']) -split '\s*,\s*' | Where-Object { $_ })
        if (@($tables | Where-Object { $want[$_.ToLowerInvariant()] }).Count -gt 0) { $c }
    })
    @(@($hit | Where-Object { $_.Header['shape'] -ne 'visit' } | Sort-Object Name) + @($hit | Where-Object { $_.Header['shape'] -eq 'visit' } | Sort-Object Name) | ForEach-Object { $_.Name })
}

function Get-MggSetupFeedPlan {
    # What set-up does with the on/off state of the feeds. -Row: one object per registered feed (Name, Enabled [bool], IsNew [bool]: registered by this very set-up);
    # -Needed: the feeds the chosen and the installed packs read; -Owned: the feeds an earlier set-up switched off (its record).
    # Set-up switches off only a feed it registered itself in this run that nothing needs, and switches on only a feed it switched off before that is needed now.
    # A feed of the record that is enabled again was enabled by hand: it leaves the record and stays on. A feed set-up did not switch off is never touched.
    # Returns Disable, Enable (feed names) and Owned (the new record).
    param([Parameter(Mandatory)][AllowEmptyCollection()]$Row, [string[]]$Needed = @(), [string[]]$Owned = @())
    $disable = [System.Collections.Generic.List[string]]::new(); $enable = [System.Collections.Generic.List[string]]::new()
    $keep = [System.Collections.Generic.List[string]]::new()
    $seen = @{}
    foreach ($r in @($Row)) {
        $n = [string]$r.Name; $seen[$n] = $true
        $isNeeded = $Needed -contains $n; $mine = $Owned -contains $n; $on = [bool]$r.Enabled
        if ($isNeeded) { if ($mine -and -not $on) { $enable.Add($n) } }
        elseif ($mine) { if (-not $on) { $keep.Add($n) } }
        elseif ($r.IsNew -and $on) { $disable.Add($n); $keep.Add($n) }
    }
    foreach ($n in $Owned) { if (-not $seen[$n] -and -not $keep.Contains($n)) { $keep.Add($n) } }
    [ordered]@{ Disable = @($disable); Enable = @($enable); Owned = @($keep | Sort-Object) }
}

$script:PackText = [ordered]@{
    home      = 'The first page: what needs doing across every installed pack, whether the data is fresh, and who owns what. Reads no feed; always installed.'
    licences  = 'Who holds which licence, what it costs, and where group-based licensing leaves gaps.'
    apps      = 'App registrations and service principals: owners, permissions, and secrets and certificates that are about to end.'
    identity  = 'How well sign-ins are protected: users without strong methods, weak privileged accounts, guests, inactive accounts.'
    groups    = 'Groups: who owns and who is in them, which are empty, ownerless, shared with guests or nested too deep.'
    sites     = 'SharePoint sites: who owns them, how big they are, which are unused, how open they are.'
    retention = 'Storage held in Preservation Hold libraries of SharePoint sites, and when it is released.'
    mailboxes = 'Who can open, send as or see folders of which mailboxes, and which are unused or nearly full (needs Exchange Online).'
    rooms     = 'Rooms and equipment: where they are, how they can be booked, who approves, how much they are used (needs Exchange Online).'
    service   = 'Microsoft 365 service health, open incidents and Message Center posts.'
    copilot   = 'MGG counts licences; it is not an HR tool. This pack says whether a Microsoft 365 Copilot seat is used, according to Microsoft''s usage report, and what an unused seat costs. It does not measure people. (Needs the licence feeds graph-licenses, graph-user-licenses and graph-users.)'
}
function Get-MggPackText([string]$Pack) { if ($script:PackText.Contains($Pack)) { $script:PackText[$Pack] } else { 'A report pack of this installation.' } }

# ---------------------------------------------------------------- pace profiles (docs\throttling.md)
function Get-MggPaceChoice {
    @(
        [ordered]@{ name = 'gentle';     text = 'Slowest, almost never refused: at most two calls a second and long waits. Use it for a first run, a shared tenant or Power BI. A large tenant may need days for a full load.' }
        [ordered]@{ name = 'balanced';   text = 'The default: no gap between calls, three tries after an error, waits what the service asks. Fine for most tenants.' }
        [ordered]@{ name = 'aggressive'; text = 'Fastest when the tenant is quiet, but it is the one that gets refused and it gives up on a feed sooner. Use it in a quiet window only.' }
    )
}
$script:AdaptiveWarning = 'Pushing to the limit can be felt by other applications of the same tenant: Microsoft documents several limits per tenant, not per application (docs\throttling.md, section 2). The engine always waits what the service asks.'
function Get-MggAdaptiveWarning { $script:AdaptiveWarning }

# ---------------------------------------------------------------- the checks of the steps
function Test-MggGuid([string]$Text) { $Text -cmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' }

function Test-MggTenantIdentifier([string]$Text) {
    # a tenant id (GUID) or a domain of the tenant (contoso.onmicrosoft.com, or a verified domain): what the token address takes
    if (-not $Text) { return $false }
    if (Test-MggGuid $Text) { return $true }
    $Text.Length -le 253 -and $Text -cmatch '^(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$'
}

function Get-MggTenantNameGuess([string]$TenantId) {
    # contoso.onmicrosoft.com -> contoso; anything else cannot be told (a GUID, a custom domain) and is typed by the operator
    $m = [regex]::Match($TenantId, '(?i)^([a-z0-9][a-z0-9-]*)\.onmicrosoft\.com$')
    if ($m.Success) { $m.Groups[1].Value.ToLowerInvariant() } else { '' }
}

function Test-MggTenantName([string]$Text) { $Text -cmatch '^[a-z0-9][a-z0-9-]{0,62}$' }

function Test-MggFolderWritable([string]$Folder) {
    # $null when a file can be made in the folder (made, when it does not exist), else the reason in words. The probe file is removed again.
    try {
        if (-not (Test-Path -LiteralPath $Folder -PathType Container)) { $null = New-Item -ItemType Directory -Force -Path $Folder }
        $probe = Join-Path $Folder ('.mgg-write-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        [IO.File]::WriteAllBytes($probe, [byte[]]@(0))
        Remove-Item -LiteralPath $probe -Force
        $null
    } catch { 'No file can be made there: ' + ($_.Exception.Message -replace '\s+', ' ') }
}

function Get-MggMachineCheck {
    # Step 1. Looks only at this machine. -Restore* describe the restore script (exists, command), the folders are the ones the config will name.
    param([Parameter(Mandatory)][string]$RepoDir, [Parameter(Mandatory)][string]$DriverDir, [Parameter(Mandatory)][string]$StoreDir, [Parameter(Mandatory)][string]$LogDir)
    $ps = $PSVersionTable.PSVersion
    $psMin = Get-MggMinimumPowerShell; $psCheck = Test-MggPowerShellVersion -Version $ps -Edition $PSVersionTable.PSEdition -Minimum $psMin; $psOk = $psCheck.Ok
    $driverFile = Join-Path $DriverDir 'Microsoft.Data.Sqlite.dll'
    $driverOk = Test-Path -LiteralPath $driverFile -PathType Leaf
    $restore = Join-Path $RepoDir 'tools\Restore-Dependencies.ps1'
    $store = Test-MggFolderWritable $StoreDir
    $log = Test-MggFolderWritable $LogDir
    $isWin = ($IsWindows -or $null -eq $IsWindows)
    [ordered]@{
        powershell = [ordered]@{ version = $ps.ToString(); ok = $psOk; need = "$psMin or later"; problem = $(if (-not $psOk) { $psCheck.Message }) }
        driver = [ordered]@{ ok = [bool]$driverOk; folder = $DriverDir
            restoreAvailable = [bool](Test-Path -LiteralPath $restore -PathType Leaf)
            restoreCommand = 'pwsh -File .\tools\Restore-Dependencies.ps1'
            restoreText = 'Downloads five pinned NuGet packages (Microsoft.Data.Sqlite and its helpers, versions fixed in the script) from api.nuget.org over HTTPS into lib\sqlite of this folder. It installs nothing system-wide and checks no signature (docs\security-assessment.md, section 7).'
            problem = $(if (-not $driverOk) { 'The SQLite driver is not in the driver folder yet.' }) }
        storeFolder = [ordered]@{ path = $StoreDir; ok = ($null -eq $store); problem = $store }
        logFolder = [ordered]@{ path = $LogDir; ok = ($null -eq $log); problem = $log }
        hostName = (Get-MggHostName)
        windows = [bool]$isWin
        ok = [bool]($psOk -and $driverOk -and ($null -eq $store) -and ($null -eq $log))
    }
}

# ---------------------------------------------------------------- certificates
function Get-MggCertificateId([string]$Thumbprint) {
    # a stable handle for a certificate that is not the thumbprint: the first 12 hex digits of its SHA-256
    $h = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Thumbprint.ToUpperInvariant()))
    (($h[0..5] | ForEach-Object { $_.ToString('x2') }) -join '')
}

function Test-MggElevated {
    if (-not ($IsWindows -or $null -eq $IsWindows)) { return $false }
    try { [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) } catch { $false }
}

function Get-MggCertificateCandidate {
    # Certificates of LocalMachine\My and CurrentUser\My that have a private key on this machine. Thumbprint stays server side (Thumbprint property): the console masks it.
    $now = [datetime]::UtcNow
    foreach ($sn in 'LocalMachine', 'CurrentUser') {
        $path = "Cert:\$sn\My"
        if (-not (Test-Path -LiteralPath $path)) { continue }
        foreach ($c in @(Get-ChildItem -LiteralPath $path -ErrorAction SilentlyContinue | Where-Object { $_.HasPrivateKey })) {
            $until = $c.NotAfter.ToUniversalTime(); $from = $c.NotBefore.ToUniversalTime()
            $status = if ($until -lt $now) { 'expired' } elseif ($from -gt $now) { 'not valid yet' } else { 'valid' }
            [pscustomobject]@{ Id = (Get-MggCertificateId $c.Thumbprint); Thumbprint = [string]$c.Thumbprint; Subject = [string]$c.Subject; Store = "$sn\My"; NotAfterUtc = $until; DaysLeft = [int][math]::Floor(($until - $now).TotalDays); Status = $status }
        }
    }
}

function New-MggSelfSignedCertificate {
    # A certificate for signing: RSA 3072, SHA-256, key NOT exportable, two years, in CurrentUser\My (LocalMachine\My with -LocalMachine). Its PUBLIC part is written to
    # <CerFolder>\<NamePrefix>-<last 4 of the thumbprint>.cer (Export-Certificate -Type CERT cannot hold a private key). The private key never leaves the store.
    param([Parameter(Mandatory)][string]$Subject, [Parameter(Mandatory)][string]$CerFolder, [Parameter(Mandatory)][string]$NamePrefix, [switch]$LocalMachine)
    if (-not ($IsWindows -or $null -eq $IsWindows)) { throw 'Making a certificate is offered on Windows only (it uses the Windows certificate store). Create one yourself and choose it in the list.' }
    if ($Subject -cnotmatch '^CN=[A-Za-z0-9 ._-]{1,60}$') { throw 'The subject must be CN= followed by letters, digits, space, . _ -.' }
    $store = if ($LocalMachine) { 'Cert:\LocalMachine\My' } else { 'Cert:\CurrentUser\My' }
    $null = New-Item -ItemType Directory -Force -Path $CerFolder
    $c = New-SelfSignedCertificate -Subject $Subject -CertStoreLocation $store -KeyAlgorithm RSA -KeyLength 3072 -HashAlgorithm SHA256 `
        -KeyExportPolicy NonExportable -KeyUsage DigitalSignature -KeySpec Signature -NotAfter ([datetime]::Now.AddYears(2))
    $cer = Join-Path $CerFolder ("$NamePrefix-" + $c.Thumbprint.Substring($c.Thumbprint.Length - 4).ToLowerInvariant() + '.cer')
    try {
        $null = Export-Certificate -Cert $c -FilePath $cer -Type CERT -Force
        $check = [Security.Cryptography.X509Certificates.X509Certificate2]::new($cer)
        try { if ($check.HasPrivateKey) { throw 'internal error: the exported file holds a private key' } } finally { $check.Dispose() }
    } catch {
        try { Remove-Item -LiteralPath "$store\$($c.Thumbprint)" -DeleteKey -Force -ErrorAction SilentlyContinue } catch { }
        if (Test-Path -LiteralPath $cer) { Remove-Item -LiteralPath $cer -Force -ErrorAction SilentlyContinue }
        throw
    }
    [pscustomobject]@{ Thumbprint = [string]$c.Thumbprint; Subject = [string]$c.Subject; Store = $store.Replace('Cert:\', ''); NotAfterUtc = $c.NotAfter.ToUniversalTime(); CerPath = $cer }
}

# ---------------------------------------------------------------- the sign-in test
function Get-MggSignInFailure {
    # Words for what went wrong, with the usual cause. -Where: 'token' or 'read'. Returns kind, message, cause.
    param([string]$Where, [string]$Text, $Status)
    $t = [string]$Text
    if ($Where -eq 'token') {
        if ($t -match 'AADSTS700027|AADSTS700025|AADSTS7000112|AADSTS700030|AADSTS700026|AADSTS5002|invalid_client') {
            return @{ kind = 'certificate-not-uploaded'; message = 'The service does not know this certificate for the application.'; cause = 'The certificate (the .cer file) has not been uploaded under the application''s Certificates & secrets yet, or a different certificate was uploaded. Upload it, wait a minute, and test again.' } }
        if ($t -match 'AADSTS700016|AADSTS700021|AADSTS700038|unauthorized_client') {
            return @{ kind = 'wrong-application'; message = 'The service does not know this application id in this tenant.'; cause = 'The application (client) id is wrong, or the tenant is not the one that holds the app registration.' } }
        if ($t -match 'AADSTS90002|AADSTS900023|AADSTS900382|AADSTS50020|AADSTS500011|tenant.*not found|not found.*tenant') {
            return @{ kind = 'wrong-tenant'; message = 'The service does not know this tenant.'; cause = 'The tenant id or domain is wrong, or the application is registered in another tenant.' } }
        if ($t -match 'AADSTS700024|AADSTS7000222|AADSTS700082|not within its valid time range|expired|clock') {
            return @{ kind = 'clock-skew'; message = 'The service says the signed request is outside its valid time.'; cause = 'The clock of this machine is wrong (more than a few minutes), or the certificate has expired. Correct the time (and the time zone) and test again.' } }
        if ($t -match 'Certificate .* with private key not found|certificate has no RSA private key|PFX file') {
            return @{ kind = 'certificate-missing'; message = 'The certificate cannot be used on this machine.'; cause = 'It is not in LocalMachine\My or CurrentUser\My with its private key, for the account that runs the console and the engine.' } }
        if ($t -match 'remote name could not be resolved|No such host|timed out|timeout|connection.*(refused|closed|reset)|SSL|TLS|proxy|unable to connect|no route|network') {
            return @{ kind = 'network'; message = 'The sign-in address could not be reached.'; cause = 'This machine cannot reach login.microsoftonline.com over HTTPS (firewall, proxy or no internet).' } }
        return @{ kind = 'token-refused'; message = 'The service refused to give a token.'; cause = 'See the service''s own words below. The usual causes: the certificate is not uploaded yet, the application id or tenant is wrong, or the clock is off.' }
    }
    $st = [int]$Status
    if ($st -in 401, 403 -or $t -match 'access denied') {
        return @{ kind = 'consent-missing'; message = 'The service gave a token but refused the read (access denied).'; cause = 'The permission is not on the application yet, or an administrator has not granted consent for it ("Grant admin consent" under API permissions). It can take a few minutes to take effect.' } }
    if ($st -eq 404 -or $t -match 'not found') {
        return @{ kind = 'not-found'; message = 'The service answered that the address does not exist.'; cause = 'For SharePoint the name of the tenant (the part before .sharepoint.com) is probably wrong.' } }
    if ($st -eq 429 -or $t -match 'throttled|cooling') {
        return @{ kind = 'throttled'; message = 'The service asked to wait (throttled).'; cause = 'Try again in a minute. The sign-in itself worked.' } }
    if ($st -eq 0 -or $t -match 'transport error') {
        return @{ kind = 'network'; message = 'The service could not be reached.'; cause = 'This machine cannot reach the service over HTTPS (firewall, proxy or no internet).' } }
    @{ kind = 'failed'; message = "The service answered with an error ($st)."; cause = 'See the service''s own words below.' }
}

function Invoke-MggSignInTest {
    # Step 5. For each API: ask for a token with the certificate and make one small GET, through Invoke-MggApi (the engine's HTTP module: https only,
    # token only to its own host, GET only, error text cut to 200 characters). -Auth: tenantId, clientId, thumbprint. -Connector: graph, spo, powerbi, exo.
    # -ExoModuleOnly is not needed: Exchange is reported by whether the module is installed, and nothing is called.
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Auth, [Parameter(Mandatory)][string]$TenantName, [Parameter(Mandatory)][string[]]$Connector, [string]$UserAgent = 'NONISV|Mgg|mgg-setup-test/1.0')
    $cfg = @{
        tenantName = $TenantName
        auth = @{ tenantId = [string]$Auth['tenantId']; clientId = [string]$Auth['clientId']; thumbprint = [string]$Auth['thumbprint'] }
        userAgent = $UserAgent; httpTimeoutSeconds = 30
        connectors = @{ graph = @{ retries = 0; maxThrottleRetries = 0 }; spo = @{ retries = 0; maxThrottleRetries = 0 }; powerbi = @{ retries = 0; maxThrottleRetries = 0 } }
    }
    $reads = [ordered]@{
        graph   = @{ call = 'GET /organization?$select=id'; uri = '/organization?$select=id'; site = $null }
        spo     = @{ call = 'GET /_api/web?$select=Id on the root site of the tenant (<tenant>.sharepoint.com)'; uri = '/_api/web?$select=Id'; site = ('https://' + $TenantName + '.sharepoint.com') }
        powerbi = @{ call = 'GET /admin/groups?$top=1'; uri = '/admin/groups?$top=1'; site = $null }
    }
    $results = [System.Collections.Generic.List[object]]::new()
    $ready = $true
    try { Initialize-MggHttp -Config $cfg } catch { $ready = $false; $initError = $_.Exception.Message }
    foreach ($cn in @($Connector | Select-Object -Unique)) {
        $r = [ordered]@{ api = $cn; label = (Get-MggApiLabel $cn); call = $null; token = 'not tried'; read = 'not tried'; ok = $false; skipped = $false; status = $null; kind = $null; message = $null; cause = $null; detail = $null }
        if ($cn -eq 'exo') {
            $has = Test-MggExoAvailable
            $r.skipped = $true; $r.token = 'skipped'; $r.read = 'skipped'; $r.ok = [bool]$has
            $r.message = if ($has) { 'The ExchangeOnlineManagement module is installed. Exchange is reached through that module, not through this engine''s HTTP layer, so no call is made here: the first Exchange feed run shows whether the app''s Exchange role works.' }
                         else { 'The ExchangeOnlineManagement module is not installed on this machine, and the engine never installs it. Install it (as an administrator: Install-Module ExchangeOnlineManagement) before the Exchange feeds run. No call is made here.' }
            if (-not $has) { $r.kind = 'module-missing'; $r.cause = 'Exchange feeds wait until the module is installed.' }
            $results.Add($r); continue
        }
        $def = $reads[$cn]
        if (-not $def) { $r.message = "No test is defined for '$cn'."; $r.kind = 'unknown'; $results.Add($r); continue }
        $r.call = $def.call
        if (-not $ready) { $r.token = 'failed'; $r.kind = 'config'; $r.message = 'The sign-in settings are not usable.'; $r.detail = [string]$initError; $results.Add($r); continue }
        # the token first (so that a token problem is told apart from a read problem), then the read
        try { $tok = Get-MggToken -Connector $cn -SiteUrl $(if ($def.site) { $def.site } else { $null }); $tok = $null; $r.token = 'ok' }
        catch {
            $r.token = 'failed'; $msg = [string]$_.Exception.Message
            $f = Get-MggSignInFailure -Where 'token' -Text $msg -Status 0
            $r.kind = $f.kind; $r.message = $f.message; $r.cause = $f.cause; $r.detail = ($msg -replace '\s+', ' ').Substring(0, [math]::Min(300, ($msg -replace '\s+', ' ').Length))
            $r.read = 'not tried'; $results.Add($r); continue
        }
        try {
            $args2 = @{ Connector = $cn; Uri = $def.uri }
            if ($def.site) { $args2['SiteUrl'] = $def.site }
            $resp = Invoke-MggApi @args2
            $r.read = 'ok'; $r.ok = $true; $r.status = [int]$resp.Status
        } catch {
            $ex = $_.Exception
            while ($ex.GetType().Name -ne 'MggHttpError' -and $ex.InnerException) { $ex = $ex.InnerException }
            $st = if ($ex.GetType().Name -eq 'MggHttpError') { [int]$ex.Status } else { 0 }
            $msg = [string]$ex.Message
            $f = Get-MggSignInFailure -Where 'read' -Text $msg -Status $st
            $r.read = 'failed'; $r.status = $st; $r.kind = $f.kind; $r.message = $f.message; $r.cause = $f.cause
            $r.detail = ($msg -replace '\s+', ' ').Substring(0, [math]::Min(300, ($msg -replace '\s+', ' ').Length))
        }
        $results.Add($r)
    }
    try { Reset-MggHttpState } catch { }
    $results.ToArray()
}

Export-ModuleMember -Function Read-MggCollectorHeader, Get-MggCollectorHeaders, Get-MggApiName, Get-MggPermissionTable, Get-MggPermissionToken, Get-MggBroaderPermission,
    Get-MggApiLabel, Get-MggPermissionPlan, Get-MggPackFeed, Get-MggSetupFeedPlan,Get-MggPackText, Get-MggPaceChoice, Get-MggAdaptiveWarning, Test-MggGuid, Test-MggTenantIdentifier,
    Get-MggTenantNameGuess, Test-MggTenantName, Test-MggFolderWritable, Get-MggMachineCheck, Get-MggCertificateId, Test-MggElevated, Get-MggCertificateCandidate,
    New-MggSelfSignedCertificate, Get-MggSignInFailure, Invoke-MggSignInTest
