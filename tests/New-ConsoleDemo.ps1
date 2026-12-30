# New-ConsoleDemo.ps1 - a throw-away console on a free loopback port over invented data (contoso), for looking at the pages and for screenshots.
#
#   pwsh -NoProfile -File tests\New-ConsoleDemo.ps1 [-Port 0] [-Dir <empty folder>] [-Thumbprint <a test certificate>]    prints one line of JSON: port, pid, dir
# With -Thumbprint (a throw-away certificate the caller made in CurrentUser\My, and removes) the sign-in is real on this machine and one secret is sealed with it.
#
# It builds a temporary deployment: a copy of src\ in which the machine name is the invented HOST-A (so no real machine name shows on a page; the product
# code is not changed), a store with one feed per collector in collectors\ (headers only, nothing is collected), their loads in every state, two hosts, and
# report packs installed from reports\. Then it starts the console from that copy and leaves it running: stop it with Stop-Process -Id <pid>.
# No tenant call, no network other than the loopback port of this console.
[CmdletBinding()]
param([int]$Port = 0, [string]$Dir, [string]$Thumbprint)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Dir) { $Dir = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demo-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) }
$null = New-Item -ItemType Directory -Force -Path $Dir
$utf8 = [Text.UTF8Encoding]::new($false)
$driver = Join-Path $root 'lib\sqlite'

# the copy of src\ with an invented machine name
$src = Join-Path $Dir 'src'
Copy-Item -LiteralPath (Join-Path $root 'src') -Destination $src -Recurse
foreach ($f in Get-ChildItem -LiteralPath $src -Recurse -Include *.ps1, *.psm1) {
    $t = [IO.File]::ReadAllText($f.FullName)
    if ($t.Contains('[Environment]::MachineName')) { [IO.File]::WriteAllText($f.FullName, $t.Replace('[Environment]::MachineName', "'HOST-A'"), $utf8) }
}
$cfgDir = Join-Path $Dir 'config'; $logDir = Join-Path $Dir 'logs'; $dataDir = Join-Path $Dir 'data'
foreach ($d in $cfgDir, $logDir, $dataDir) { $null = New-Item -ItemType Directory -Force -Path $d }
$cfgPath = Join-Path $cfgDir 'mgg.json'; $db = Join-Path $dataDir 'mgg.db'
$cfg = [ordered]@{
    tenantName = 'contoso'; database = '..\data\mgg.db'
    auth = [ordered]@{ tenantId = '11111111-2222-3333-4444-555555555555'; clientId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'; thumbprint = '0123456789ABCDEF0123456789ABCDEF01234567' }
    runner = [ordered]@{ pollSeconds = 60; maxItemsPerPass = 500; keepDays = 30 }
    grafana = [ordered]@{ baseUrl = 'https://grafana.contoso.com' }
    paths = [ordered]@{ collectors = (Join-Path $root 'collectors'); logs = $logDir; driver = $driver; reports = (Join-Path $root 'reports') }
}
if ($Thumbprint) {
    Import-Module (Join-Path $src 'lib\Mgg.Seal.psm1') -Force -DisableNameChecking
    $cfg.auth.thumbprint = $Thumbprint
    $ss = [securestring]::new(); 'contoso-demo-value'.ToCharArray() | ForEach-Object { $ss.AppendChar($_) }; $ss.MakeReadOnly()
    $cfg['connectors'] = [ordered]@{
        graph = [ordered]@{ retries = 3; auth = [ordered]@{ clientId = 'c0ffee00-1111-2222-3333-444444443a7f' } }
        contosoapi = [ordered]@{ auth = [ordered]@{ clientId = 'c0ffee00-5555-6666-7777-8888888881b2'; password = (Protect-MggSecret -Name 'connectors.contosoapi.auth.password' -Secret $ss -Thumbprint $Thumbprint) } }
    }
    $cfg['store'] = [ordered]@{ provider = 'sqlite'; settings = [ordered]@{ region = 'west' } }
    $cfg['hosts'] = [ordered]@{ allowed = @() }
    $ss.Dispose()
}
[IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 6), $utf8)

Import-Module (Join-Path $src 'lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $src 'lib\Mgg.Collector.psm1') -Force -DisableNameChecking
$now = [datetime]::UtcNow
$s = Open-MggStore -Path $db -DriverPath $driver
try {
    $i = 0
    foreach ($f in Get-ChildItem -LiteralPath (Join-Path $root 'collectors') -Filter *.ps1 | Sort-Object Name) {
        $c = Read-MggCollectorFile -Path $f.FullName
        $reg = @{ Store = $s; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables; MaxAttempts = $c.MaxAttempts }
        if ($c.Keys) { $reg.KeysSql = $c.Keys }
        if ($c.Identity) { $reg.Identity = $c.Identity }
        if ($c.Description) { $reg.Description = $c.Description }
        Register-MggFeed @reg
        $i++
        $cad = [int]$c.CadenceMinutes
        $kind = switch ($i % 12) { 5 { 'stale' } 7 { 'failing' } 9 { 'never' } 10 { 'disabled' } 11 { 'empty' } default { 'fresh' } }
        if ($i -eq 3) { $kind = 'running' }
        if ($kind -eq 'never') { continue }
        $age = if ($kind -eq 'stale') { $cad * 5 } elseif ($kind -eq 'disabled') { 90 } else { [math]::Max(2, [int]($cad * 0.3)) }
        if ($c.Shape -eq 'visit') { $null = Sync-MggVisitItems -Store $s -Feed $c.Name -Keys (1..12 | ForEach-Object { "item$_" }) }
        # earlier loads: a few more per feed, so the run history has something to sum up
        foreach ($back in 1..3) {
            $l = Start-MggLoad -Store $s -Feed $c.Name -NowUtc $now.AddMinutes(-$age - $cad * $back)
            Complete-MggLoad -Store $s -LoadId $l -Status Complete -Rows 20 -NowUtc $now.AddMinutes(-$age - $cad * $back + 1)
        }
        $l = Start-MggLoad -Store $s -Feed $c.Name -NowUtc $now.AddMinutes(-$age)
        if ($kind -eq 'running') { continue }
        if ($kind -eq 'failing') { Complete-MggLoad -Store $s -LoadId $l -Status Failed -Error 'The service answered 503 (service unavailable) after 3 tries.' -NowUtc $now.AddMinutes(-$age + 1); continue }
        $rows = 0
        if ($kind -ne 'empty') {
            foreach ($t in $c.Tables) {
                $idCols = @(if ($c.Identity -and $c.Identity[$t]) { $c.Identity[$t] } else { 'Id' })
                $rowSet = @(1..3 | ForEach-Object { $n = $_; $r = @{ Name = "contoso item $n" }; foreach ($col in $idCols) { $r[$col] = "$col-$n" }; $r })
                $null = Write-MggRows -Store $s -Table $t -Rows $rowSet -LoadId $l -ItemKey 'item1'
                $rows += 3
            }
            $null = Update-MggCurrentView -Store $s -Feed $c.Name
        }
        if ($c.Shape -eq 'visit') { Complete-MggLoad -Store $s -LoadId $l -Status Complete -Rows $rows -ItemsTotal 12 -ItemsDone 12 -ItemsFailed 0 -NowUtc $now.AddMinutes(-$age + 1) }
        else { Complete-MggLoad -Store $s -LoadId $l -Status Complete -Rows $rows -NowUtc $now.AddMinutes(-$age + 1) }
        if ($kind -eq 'disabled') { Set-MggFeed -Store $s -Name $c.Name -Enabled $false }
    }
    # two hosts: most loads were made on HOST-A, a few on HOST-B
    $null = Invoke-MggNonQuery -Store $s -Sql 'UPDATE "Load" SET Host = ''HOST-A'''
    $null = Invoke-MggNonQuery -Store $s -Sql 'UPDATE "Load" SET Host = ''HOST-B'' WHERE LoadId % 9 = 0'
    $null = Register-MggHost -Store $s -Name 'HOST-A'
    $null = Register-MggHost -Store $s -Name 'HOST-B'
    $null = Set-MggHost -Store $s -Name 'HOST-B' -Note 'second collection host, standby' -ChangedBy 'demo'
} finally { Close-MggStore -Store $s }

# report packs: installed from reports\ into the demo store
$pwsh = (Get-Process -Id $PID).Path
foreach ($pack in 'apps', 'groups', 'identity', 'licences', 'mailboxes') {
    $null = & $pwsh -NoProfile -File (Join-Path $src 'Install-MggReport.ps1') -ConfigPath $cfgPath -Report $pack 2>&1
}

if ($Port -le 0) { $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $Port = $tcp.LocalEndpoint.Port; $tcp.Stop() }
$out = Join-Path $Dir 'console.out'; $err = Join-Path $Dir 'console.err'
$p = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err -ArgumentList @('-NoProfile', '-File', "`"$(Join-Path $src 'Start-MggConsole.ps1')`"", '-ConfigPath', "`"$cfgPath`"", '-Port', $Port, '-NoBrowser')
$end = [datetime]::UtcNow.AddSeconds(40); $up = $false
while ([datetime]::UtcNow -lt $end -and -not $up) { try { $c = [Net.Sockets.TcpClient]::new('127.0.0.1', $Port); $c.Dispose(); $up = $true } catch { Start-Sleep -Milliseconds 300 } }
if (-not $up) { Write-Host ('the console did not start: ' + (Get-Content $err -Raw -ErrorAction SilentlyContinue)); exit 1 }
([ordered]@{ port = $Port; pid = $p.Id; dir = $Dir } | ConvertTo-Json -Compress)
