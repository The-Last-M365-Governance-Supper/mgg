# Mgg.Deliver - the OPTIONAL notification sender (docs\notifications.md, "Delivery"). Off by default: nothing in the product calls it unless config notify.delivery names a sender
# other than 'outbox' AND the command is run with -Deliver. Collectors only read; this module is the one place that can send, and what it sends is notification mail built by
# Mgg.Notify.psm1 (the same body, subject and attachments the outbox writes), from ONE mailbox, through ONE call: POST /users/{from}/sendMail on the 'mail' connector (-SendMail pin in
# Mgg.Http.psm1). It cannot read mail. Providers: outbox (default, in Mgg.Notify), graph. There is no SMTP provider: see the decision in docs\notifications.md.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$script:Inv = [Globalization.CultureInfo]::InvariantCulture
$script:DeliveryKeys = @('sender', 'from', 'replyTo', 'mode', 'testRecipient', 'allowedRecipientDomains', 'maxPerRun', 'resendAfterDays')
$script:Senders = @('outbox', 'graph')
$script:Modes = @('outbox', 'test', 'live')

function Resolve-MggDeliverySettings {
    # The notify.delivery block with defaults, validated. Throws on an unknown key, a wrong value, or a mode that lacks what it needs. $null block = outbox only.
    param($Block)
    $s = [ordered]@{ sender = 'outbox'; from = ''; replyTo = ''; mode = 'outbox'; testRecipient = ''; allowedRecipientDomains = @(); maxPerRun = 50; resendAfterDays = 7 }
    if ($null -eq $Block) { return [pscustomobject]$s }
    if ($Block -isnot [System.Collections.IDictionary]) { throw "config: notify.delivery must be an object" }
    foreach ($k in $Block.Keys) { if ($script:DeliveryKeys -cnotcontains [string]$k) { throw "config: notify.delivery has an unknown key '$k' (known: $($script:DeliveryKeys -join ', '))" }; $s[[string]$k] = $Block[$k] }
    if ($script:Senders -cnotcontains [string]$s.sender) { throw "config: notify.delivery.sender '$($s.sender)' is unknown (known: $($script:Senders -join ', '))" }
    if ($script:Modes -cnotcontains [string]$s.mode) { throw "config: notify.delivery.mode '$($s.mode)' is unknown (known: $($script:Modes -join ', '))" }
    foreach ($k in 'maxPerRun') { if (($s[$k] -isnot [int] -and $s[$k] -isnot [long]) -or $s[$k] -lt 1) { throw "config: notify.delivery.$k must be a whole number, 1 or more" } }
    if (($s.resendAfterDays -isnot [int] -and $s.resendAfterDays -isnot [long]) -or $s.resendAfterDays -lt 0) { throw 'config: notify.delivery.resendAfterDays must be a whole number, 0 or more' }
    $s.allowedRecipientDomains = @(@($s.allowedRecipientDomains) | Where-Object { $_ } | ForEach-Object { ([string]$_).Trim().ToLowerInvariant().TrimStart('@') })
    foreach ($d in $s.allowedRecipientDomains) { if ($d -cnotmatch '^[a-z0-9](?:[a-z0-9.-]{0,251}[a-z0-9])?\.[a-z]{2,24}\z') { throw "config: notify.delivery.allowedRecipientDomains: '$d' is not a domain" } }
    if ($s.sender -ne 'outbox') {
        if ([string]$s.from -cnotmatch '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,24}\z') { throw 'config: notify.delivery.from must be the ONE mailbox address the mail is sent from' }
        if ($s.replyTo -and [string]$s.replyTo -cnotmatch '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,24}\z') { throw 'config: notify.delivery.replyTo must be an address' }
    }
    if ($s.mode -eq 'test' -and [string]$s.testRecipient -cnotmatch '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,24}\z') { throw 'config: mode test needs notify.delivery.testRecipient (one address)' }
    if ($s.mode -eq 'live' -and $s.allowedRecipientDomains.Count -eq 0) { throw 'config: mode live needs notify.delivery.allowedRecipientDomains (a recipient outside the list is never sent to)' }
    if ($s.mode -ne 'outbox' -and $s.sender -eq 'outbox') { throw "config: mode '$($s.mode)' needs a sender other than outbox (graph)" }
    [pscustomobject]$s
}

function Get-MggContentHash([string]$Subject, [string]$Html, [string[]]$To) {
    $text = (($To | Sort-Object) -join ',') + "`n" + $Subject + "`n" + $Html
    (([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)) | ForEach-Object { $_.ToString('x2') }) -join '')
}

function New-MggGraphMessage {
    # The body of POST /users/{from}/sendMail: the mail exactly as the outbox wrote it (subject, HTML body, attachments), to the given recipients.
    param([string]$Subject, [string]$HtmlBody, [string[]]$To, [string[]]$Cc, $Attachments, [string]$ReplyTo)
    $msg = [ordered]@{ subject = $Subject; body = [ordered]@{ contentType = 'HTML'; content = $HtmlBody }
        toRecipients = @($To | ForEach-Object { @{ emailAddress = @{ address = $_ } } }) }
    if (@($Cc).Count) { $msg.ccRecipients = @($Cc | ForEach-Object { @{ emailAddress = @{ address = $_ } } }) }
    if ($ReplyTo) { $msg.replyTo = @(@{ emailAddress = @{ address = $ReplyTo } }) }
    $att = @(foreach ($a in @($Attachments)) { if ($a -and $a.Path) { [ordered]@{ '@odata.type' = '#microsoft.graph.fileAttachment'; name = [string]$a.Name; contentType = 'text/csv'; contentBytes = [Convert]::ToBase64String([IO.File]::ReadAllBytes($a.Path)) } } })
    if ($att.Count) { $msg.attachments = $att }
    [ordered]@{ message = $msg; saveToSentItems = $true }
}

function New-MggDeliverySender {
    # A sender scriptblock (To, Cc, Subject, HtmlBody, Attachments, Info) for Invoke-MggNotification -Sender. Refuses on a demo store, in outbox mode, outside the allowed domains, inside the
    # resend window; sends through -Transport (default: the pinned Graph call); records every send or refusal as one log line and, when -SentStore is given, one NotifySent row.
    #   -Transport  scriptblock ($from, $body): the call that hands one message to the mail system (a test passes a fake; the default calls Invoke-MggApi -Connector mail -SendMail)
    param([Parameter(Mandatory)]$Settings, [Parameter(Mandatory)][AllowEmptyString()][string]$DemoSource, $SentStore, [scriptblock]$Log, [scriptblock]$Transport, [switch]$Force, [datetime]$Now = [datetime]::UtcNow)
    if ($DemoSource) { throw "this is a demo store (demo mode from: $DemoSource, invented data): nothing is delivered from it. Build to the outbox instead." }
    if ($Settings.sender -eq 'outbox' -or $Settings.mode -eq 'outbox') { throw 'delivery is off: notify.delivery.sender is outbox or mode is outbox. Set a sender and mode test or live, and run with -Deliver.' }
    if (-not $Transport) { $Transport = { param($from, $body) $null = Invoke-MggApi -Connector mail -Uri "/users/$from/sendMail" -Method POST -Body $body -SendMail -NotJson } }
    $say = { param($level, $what, $data) if ($Log) { & $Log $level $what $data } }.GetNewClosure()
    $st = @{ Sent = 0; Refused = 0; Failed = 0 }
    $nowT = $Now.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $script:Inv)
    $record = {
        param($def, $rcpt, $hash, $result)
        if ($SentStore) { try { Add-MggNotifySent -Store $SentStore -Definition $def -Recipient $rcpt -ContentHash $hash -SentUtc $nowT -Mode $Settings.mode -Sender $Settings.sender -Result $result } catch { } }
    }.GetNewClosure()
    $sender = {
        param($To, $Cc, $Subject, $HtmlBody, $Attachments, $Info)
        $def = if ($Info -and $Info.Definition) { [string]$Info.Definition } else { '' }
        $all = @(@($To) + @($Cc) | Where-Object { $_ })
        $mask = { param($a) ([string]$a) -replace '^(.).*?(@.*)$', '$1***$2' }
        $recipientsText = (@($all | ForEach-Object { & $mask $_ }) -join ',')
        $log = { param($result, $why) & $say $(if ($result -eq 'sent') { 'INFO' } else { 'WARN' }) 'deliver' ([ordered]@{ definition = $def; recipient = $recipientsText; mode = $Settings.mode; sender = $Settings.sender; result = $result; reason = $why }) }
        if ($Settings.mode -eq 'test') {
            if (@($To).Count -ne 1 -or [string]$To[0] -ine [string]$Settings.testRecipient -or @($Cc).Count) { $st.Refused++; & $log 'refused' 'test mode sends only to the test recipient'; throw 'test mode: every mail goes to the test recipient only' }
        } else {
            foreach ($a in $all) {
                $dom = ($a -split '@')[-1].ToLowerInvariant()
                if ($Settings.allowedRecipientDomains -cnotcontains $dom -and -not ($Settings.allowedRecipientDomains | Where-Object { $dom.EndsWith('.' + $_) })) {
                    $st.Refused++; & $log 'refused' "recipient domain '$dom' is not in allowedRecipientDomains"; throw "recipient domain '$dom' is not in allowedRecipientDomains: not sent"
                }
            }
        }
        if ($Settings.mode -eq 'test' -and $Info -and @($Info.RealTo).Count) { $Subject = '[TEST for ' + (@($Info.RealTo) -join ', ') + '] ' + $Subject }
        $key = if ($Info -and @($Info.RealTo).Count) { ([string]@($Info.RealTo)[0]).ToLowerInvariant() } else { ([string]$To[0]).ToLowerInvariant() }      # the window is per INTENDED recipient (in test mode every mail goes to one address)
        $hash = Get-MggContentHash $Subject $HtmlBody @($To)
        if ($SentStore -and $Settings.resendAfterDays -gt 0 -and $def) {
            $prev = @(Get-MggViewRows -Store $SentStore -View 'NotifySent' -Where @{ Definition = $def; Recipient = $key; Result = 'sent'; Mode = [string]$Settings.mode } -OrderBy 'SentUtc DESC' -Limit 1)
            if ($prev.Count) {
                $when = [datetime]::Parse([string]$prev[0].SentUtc, $script:Inv, 'AdjustToUniversal,AssumeUniversal')
                if (($Now - $when).TotalDays -lt $Settings.resendAfterDays -and -not ($Force -and [string]$prev[0].ContentHash -cne $hash)) {
                    $st.Refused++; & $log 'refused' "already sent to this recipient inside resendAfterDays ($($Settings.resendAfterDays))$(if ([string]$prev[0].ContentHash -cne $hash) { '; the content changed, -Force sends it again' })"
                    throw 'not sent again inside the resend window'
                }
            }
        }
        $body = New-MggGraphMessage -Subject $Subject -HtmlBody $HtmlBody -To @($To) -Cc @($Cc) -Attachments $Attachments -ReplyTo ([string]$Settings.replyTo)
        try { & $Transport ([string]$Settings.from) $body }
        catch { $st.Failed++; & $record $def $key $hash 'failed'; & $log 'failed' ((Hide-MggSecretText ([string]$_.Exception.Message)) -replace '\s+', ' '); throw }
        $st.Sent++; & $record $def $key $hash 'sent'; & $log 'sent' ''
    }.GetNewClosure()
    [pscustomobject]@{ Send = $sender; Stats = $st }
}

function Get-MggDeliveryReminder {
    # The text printed at the first live run: the permission Mail.Send as an application permission can send as ANY mailbox unless the tenant restricts the app to the one mailbox.
    param([string]$From)
    "Reminder before the first live send: the application permission Mail.Send lets this app send as ANY mailbox in the tenant unless the tenant restricts the app to one mailbox. Restrict it to $From (Exchange RBAC for Applications with a management scope, or an application access policy) and check that a send from another mailbox is refused. See docs\notifications.md, Delivery. This app cannot read mail."
}

Export-ModuleMember -Function Resolve-MggDeliverySettings, New-MggDeliverySender, New-MggGraphMessage, Get-MggContentHash, Get-MggDeliveryReminder
