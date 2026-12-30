<#mgg
name: exo-mailbox-statistics
shape: visit
completeness: loop
connector: exo
cadenceMinutes: 10080
tables: Exo_MailboxStatistics, Exo_MailboxStatisticsVisit
sourceTime: utc
indexes: Exo_MailboxStatistics(Mailbox), Exo_MailboxStatisticsVisit(Mailbox)
keys: from Exo_Mailbox_Current select UserPrincipalName
maxAttempts: 3
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app
purpose: How large each mailbox and its archive is and when it was last used, so storage and unused mailboxes can be judged.
source: Exchange Online cmdlet Get-EXOMailboxStatistics, one call per mailbox and one for its archive
description: Size, item counts and last logon of a mailbox and of its archive, one row per statistics object. Item key = user principal name. Setting archive = false skips the archive call.
#>
param($Item, $Context)

$upn = ([string]$Item.key).Trim()

# Optional setting: collectors.exo-mailbox-statistics.archive = false skips the second call (-Archive). Absent or anything else = read the archive too.
$withArchive = -not ($null -ne $Context.settings.archive -and $Context.settings.archive -eq $false)

# Checked offline against the installed module (3.9.0): Get-EXOMailboxStatistics has -Identity, -Archive (switch), -Properties and -PropertySets
# (Minimum, All), and every name below is a property of its MailboxStatistics type. Which of them the default (Minimum) set already returns
# could not be seen offline, so all are asked for with -Properties. VERIFY ON TENANT: that every name is accepted and returned.
$properties = 'DisplayName', 'MailboxGuid', 'ItemCount', 'TotalItemSize', 'DeletedItemCount', 'TotalDeletedItemSize',
              'LastLogonTime', 'LastUserActionTime', 'LastInteractionTime', 'IsArchiveMailbox'

function Test-NotFound($ErrorRecord) {
    # VERIFY ON TENANT: the exact exception type and text of a mailbox that does not exist (see exo-mailbox-folder-permissions).
    $e = $ErrorRecord.Exception
    "$($e.GetType().Name) $($ErrorRecord.FullyQualifiedErrorId) $($e.Message)" -match 'NotFound|couldn''t be found|could not be found|wasn''t found|was not found|doesn''t exist|does not exist'
}

function Test-NoArchive($ErrorRecord) {
    # VERIFY ON TENANT: what -Archive does for a mailbox without an archive. Either it returns nothing, or it throws. The text below is a
    # guess ("... doesn't have an archive", "... isn't enabled for archive", "... couldn't be found"): the primary call has already
    # worked, so a not-found text here means "no archive". Any other error is not swallowed.
    $e = $ErrorRecord.Exception
    $text = "$($e.GetType().Name) $($ErrorRecord.FullyQualifiedErrorId) $($e.Message)"
    ($text -match 'NotFound|couldn''t be found|could not be found|wasn''t found|was not found|doesn''t exist|does not exist') -or
        ($text -match 'archive' -and $text -match 'no archive|not enabled|isn''t enabled|is not enabled|does not have|doesn''t have|hasn''t|has not|not present|not exist')
}

function ConvertTo-MggBytes($Value) {
    # "1.5 GB (1,610,612,736 bytes)" -> 1610612736. $null when there is no such part.
    if ($null -eq $Value) { return $null }
    $m = [regex]::Match([string]$Value, '\(([0-9][0-9,\.\s]*)\s*bytes\)')
    if (-not $m.Success) { return $null }
    $digits = $m.Groups[1].Value -replace '[,\.\s]', ''
    $n = 0L
    if ([long]::TryParse($digits, [ref]$n)) { $n } else { $null }
}

function ConvertTo-MggText($Value) { if ($null -eq $Value) { $null } else { [string]$Value } }

function Write-StatRows($Stats, [int]$Archive) {
    foreach ($s in $Stats) {
        if ($null -eq $s) { continue }
        Write-MggRow -Table Exo_MailboxStatistics -Row ([ordered]@{
            Mailbox = $upn; Archive = $Archive
            DisplayName = ConvertTo-MggText $s.DisplayName
            MailboxGuid = ConvertTo-MggText $s.MailboxGuid
            ItemCount = $s.ItemCount
            TotalItemSize = ConvertTo-MggText $s.TotalItemSize                         # as returned, for example "1.5 GB (1,610,612,736 bytes)"
            TotalItemSizeBytes = ConvertTo-MggBytes $s.TotalItemSize
            DeletedItemCount = $s.DeletedItemCount
            TotalDeletedItemSize = ConvertTo-MggText $s.TotalDeletedItemSize
            TotalDeletedItemSizeBytes = ConvertTo-MggBytes $s.TotalDeletedItemSize
            LastLogonTime = $s.LastLogonTime
            LastUserActionTime = $s.LastUserActionTime
            LastInteractionTime = $s.LastInteractionTime
            IsArchiveMailbox = $s.IsArchiveMailbox
        })
    }
}

# 1. the primary mailbox. A mailbox that is gone is an answer (NotFound), not a failure.
# DATES: the cmdlets return [datetime] values (WhenCreated, WhenChanged, ...). Their Kind decides how they are stored: Utc stays, Local is converted, Unspecified is taken as UTC ONLY
# because this header says `sourceTime: utc` (without it Write-MggRow refuses such a date). VERIFY ON TENANT: that the module returns these dates in UTC (Kind Utc, or Unspecified
# holding the UTC time); if it returns the time of the machine that runs MGG with Kind Unspecified, remove `sourceTime: utc` and convert in the collector.
# LISTS: every list is read by Get-MggExoList (src\lib\Mgg.Exo.psm1): no error of the read is suppressed, a paging failure of the module fails the feed, nothing partial lands.
$primaryList = [System.Collections.Generic.List[object]]::new()
try { $null = Get-MggExoList -Command Get-EXOMailboxStatistics -Style Rest -Parameters @{ Identity = $upn; Properties = $properties } -OnItem { param($o) $primaryList.Add($o) }; $primary = @($primaryList) }
catch {
    if (-not (Test-NotFound $_)) { throw }
    Write-MggRow -Table Exo_MailboxStatisticsVisit -Row ([ordered]@{ Mailbox = $upn; State = 'NotFound'; HasArchive = 0 })
    return
}
Write-StatRows $primary 0

# 2. the archive. A mailbox without an archive is an answer, not a failure.
$archive = @()
if ($withArchive) {
    $archiveList = [System.Collections.Generic.List[object]]::new()
    try { $null = Get-MggExoList -Command Get-EXOMailboxStatistics -Style Rest -Parameters @{ Identity = $upn; Archive = $true; Properties = $properties } -OnItem { param($o) $archiveList.Add($o) }; $archive = @($archiveList) }
    catch {
        if (-not (Test-NoArchive $_)) { throw }
        $archive = @()
    }
    Write-StatRows $archive 1
}

Write-MggRow -Table Exo_MailboxStatisticsVisit -Row ([ordered]@{
    Mailbox = $upn; State = 'Active'; HasArchive = $(if (@($archive | Where-Object { $null -ne $_ }).Count -gt 0) { 1 } else { 0 }) })
