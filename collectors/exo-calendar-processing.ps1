<#mgg
name: exo-calendar-processing
shape: visit
completeness: loop
connector: exo
cadenceMinutes: 10080
tables: Exo_CalendarProcessing, Exo_CalendarProcessingVisit
indexes: Exo_CalendarProcessing(Mailbox), Exo_CalendarProcessingVisit(Mailbox)
keys: from Exo_Mailbox_Current select UserPrincipalName where RecipientTypeDetails in ('RoomMailbox','EquipmentMailbox')
maxAttempts: 3
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app
purpose: How each room and equipment mailbox handles booking requests (automatic or by delegate), so a room report can say who decides on bookings.
source: Exchange Online cmdlet Get-CalendarProcessing, one call per room or equipment mailbox
description: Booking settings of a room or equipment mailbox, one row per mailbox. Item key = user principal name.
#>
param($Item, $Context)

$upn = ([string]$Item.key).Trim()

function Test-NotFound($ErrorRecord) {
    # VERIFY ON TENANT: the exact exception type and text of a mailbox that does not exist (see exo-mailbox-folder-permissions).
    $e = $ErrorRecord.Exception
    "$($e.GetType().Name) $($ErrorRecord.FullyQualifiedErrorId) $($e.Message)" -match 'NotFound|couldn''t be found|could not be found|wasn''t found|was not found|doesn''t exist|does not exist'
}

function ConvertTo-MggList($Value) { , @($Value | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ }) }       # a list, stored as JSON (the comma keeps an empty list a list)

# Get-CalendarProcessing is a classic Exchange cmdlet, not a Get-EXO* one: it is not in the exported list of the installed module
# (3.9.0) and could not be checked offline; it exists only once the Exchange session is open. It is a Get-* command, so the read-only guard allows it.
# VERIFY ON TENANT: that it is available to the app with the view-only role, and that every property below exists on the result.
# No date columns. A read by identity; it goes through Get-MggExoList for the error handling (no error suppressed) like every read.
$cal = [System.Collections.Generic.List[object]]::new()
try { $null = Get-MggExoList -Command Get-CalendarProcessing -Style Rest -Parameters @{ Identity = $upn } -OnItem { param($o) $cal.Add($o) }; $c = $cal | Select-Object -First 1 }
catch {
    if (-not (Test-NotFound $_)) { throw }
    Write-MggRow -Table Exo_CalendarProcessingVisit -Row ([ordered]@{ Mailbox = $upn; State = 'NotFound' })
    return
}

Write-MggRow -Table Exo_CalendarProcessing -Row ([ordered]@{
    Mailbox = $upn
    AutomateProcessing = [string]$c.AutomateProcessing
    AllowConflicts = $c.AllowConflicts
    BookingWindowInDays = $c.BookingWindowInDays
    MaximumDurationInMinutes = $c.MaximumDurationInMinutes
    EnforceSchedulingHorizon = $c.EnforceSchedulingHorizon
    ScheduleOnlyDuringWorkHours = $c.ScheduleOnlyDuringWorkHours
    AllBookInPolicy = $c.AllBookInPolicy
    AllRequestInPolicy = $c.AllRequestInPolicy
    AllRequestOutOfPolicy = $c.AllRequestOutOfPolicy
    BookInPolicy = ConvertTo-MggList $c.BookInPolicy
    RequestInPolicy = ConvertTo-MggList $c.RequestInPolicy
    RequestOutOfPolicy = ConvertTo-MggList $c.RequestOutOfPolicy
    ResourceDelegates = ConvertTo-MggList $c.ResourceDelegates
    ForwardRequestsToDelegates = $c.ForwardRequestsToDelegates
    DeleteSubject = $c.DeleteSubject
    AddOrganizerToSubject = $c.AddOrganizerToSubject
    RemovePrivateProperty = $c.RemovePrivateProperty
    DeleteComments = $c.DeleteComments
    DeleteNonCalendarItems = $c.DeleteNonCalendarItems
    AllowRecurringMeetings = $c.AllowRecurringMeetings
    ConflictPercentageAllowed = $c.ConflictPercentageAllowed
    MaximumConflictInstances = $c.MaximumConflictInstances
    ProcessExternalMeetingMessages = $c.ProcessExternalMeetingMessages
    AddAdditionalResponse = $c.AddAdditionalResponse
    AdditionalResponse = [string]$c.AdditionalResponse
})

Write-MggRow -Table Exo_CalendarProcessingVisit -Row ([ordered]@{ Mailbox = $upn; State = 'Active' })
