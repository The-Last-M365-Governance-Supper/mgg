<#mgg
name: graph-room-schedule
shape: visit
completeness: loop
connector: graph
policy: patient
cadenceMinutes: 1440
tables: Place_RoomSchedule, Place_RoomScheduleVisit
indexes: Place_RoomSchedule(RoomEmail), Place_RoomScheduleVisit(RoomEmail)
keys: from Exo_Mailbox_Current select PrimarySmtpAddress trim lower where RecipientTypeDetails = 'RoomMailbox' and PrimarySmtpAddress like '%@%' batch 20
permissions: Microsoft Graph Calendars.ReadBasic.All (application)
purpose: When each room is free or booked, without subjects or organisers, so room use can be measured.
source: Microsoft Graph POST /users/{viewer}/calendar/getSchedule (a read-only call), one call per 20 rooms and 28 days
description: Free/busy of every room mailbox, one row per room and window of up to 28 days (the availability string as Graph returns it: one character per half hour, in UTC, from midnight of FirstDay) and the working hours the room's calendar states. One call per 20 rooms and 28 days; no subjects, no organisers. Item key = up to 20 room addresses, comma separated.
#>
param($Item, $Context)

# The one read-only POST of the product: calendar getSchedule (v1.0), which only reads. Written from the Microsoft Learn page "calendar: getSchedule"
# (POST /users/{id|upn}/calendar/getSchedule; application permission Calendars.ReadBasic.All least privileged, Calendars.Read higher; body schedules,
# startTime, endTime, availabilityViewInterval 5 to 1440 minutes default 30; answer: scheduleId, availabilityView, scheduleItems, workingHours, error;
# digits of availabilityView: 0 free (and working elsewhere), 1 tentative, 2 busy, 3 out of office, 4 working elsewhere), read in December 2026. Not run against a tenant.
# With Calendars.ReadBasic.All the answer carries times and status only, no subject or location: this collector asks for the availability view and keeps nothing else.
# VERIFY ON TENANT: (1) that an application with Calendars.ReadBasic.All may call getSchedule on the calendar of a room mailbox and read other rooms through it (the call is made
# on the calendar of the first room of the batch; an Exchange application access policy may limit which mailboxes the application reaches);
# (2) the number of schedules one call accepts (the page names none; 20 is used here) and the longest time span (none named; 28 days per call is used here);
# (3) that startTime and endTime in UTC at midnight give exactly 48 characters a day at an interval of 30 minutes; (4) the shape of a per-schedule error
# (an unknown or unreadable room); (5) the throttling of Outlook free/busy calls at a large room count; (6) that workingHours.timeZone.name is the room's time zone
# (a room often carries the default zone of the tenant).
# Settings (collectors.graph-room-schedule): daysBack (default 28, 1 to 365: complete days before today), daysAhead (default 0, 0 to 90: days from today on).

$interval = 30
$slots = 1440 / $interval
$daysBack = 28; $daysAhead = 0
if ($Context.settings['daysBack'])  { $daysBack  = [math]::Min(365, [math]::Max(1, [int]$Context.settings['daysBack'])) }
if ($Context.settings['daysAhead']) { $daysAhead = [math]::Min(90,  [math]::Max(0, [int]$Context.settings['daysAhead'])) }

$emails = @(([string]$Item.key) -split ',' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })
if ($emails.Count -eq 0 -or $emails.Count -gt 20) { Stop-MggItem -Fail "Item key is not a list of 1 to 20 addresses: $($emails.Count) found" }
foreach ($e in $emails) { if ($e -notmatch '^[^@\s/\\?#,]+@[^@\s/\\?#,]+$') { Stop-MggItem -Fail "Item key holds something that is not an address: $e" } }

$today = [datetime]::UtcNow.Date
$first = $today.AddDays(-$daysBack)
$last = $today.AddDays($daysAhead)          # the last day, inclusive
$dayList = @(); for ($d = $first; $d -le $last; $d = $d.AddDays(1)) { $dayList += $d }

$state = @{}; foreach ($e in $emails) { $state[$e] = @{ Days = 0; State = 'NotReturned'; Code = $null; Message = $null } }
$rows = [System.Collections.Generic.List[object]]::new()

for ($i = 0; $i -lt $dayList.Count; $i += 28) {
    $chunk = @($dayList[$i..([math]::Min($i + 27, $dayList.Count - 1))])
    $body = @{ schedules = $emails
               startTime = @{ dateTime = $chunk[0].ToString('yyyy-MM-ddT00:00:00', [Globalization.CultureInfo]::InvariantCulture); timeZone = 'UTC' }
               endTime   = @{ dateTime = $chunk[-1].AddDays(1).ToString('yyyy-MM-ddT00:00:00', [Globalization.CultureInfo]::InvariantCulture); timeZone = 'UTC' }
               availabilityViewInterval = $interval }
    $answer = $null
    foreach ($viewer in $emails) {
        # The call is made on the calendar of one of the rooms; a room that was deleted since the last sweep (404) is replaced by the next one.
        $answer = Invoke-MggApi -Connector graph -Uri "/users/$viewer/calendar/getSchedule" -Method POST -Body $body -Headers @{ Prefer = 'outlook.timezone="UTC"' } -ReadPost -AllowStatus 404
        if ($answer.Status -ne 404) { break }
    }
    if ($answer.Status -eq 404) { continue }
    foreach ($s in @($answer.Body['value'])) {
        if (-not $s) { continue }
        $id = ([string]$s['scheduleId']).Trim().ToLowerInvariant()
        if (-not $state.ContainsKey($id)) { continue }
        $err = $s['error']
        if ($err) { $state[$id].State = 'Error'; $state[$id].Code = [string]$err['responseCode']; $state[$id].Message = [string]$err['message']; continue }
        $view = [string]$s['availabilityView']
        $wh = $s['workingHours']
        $whDays = if ($wh -and $wh['daysOfWeek']) { (@($wh['daysOfWeek']) | ForEach-Object { [string]$_ }) -join ',' } else { $null }
        $zone = if ($wh -and $wh['timeZone']) { [string]$wh['timeZone']['name'] } else { $null }
        if ($view.Length -ne $slots * $chunk.Count) { $state[$id].State = 'UnexpectedLength'; $state[$id].Message = "availabilityView has $($view.Length) characters, expected $($slots * $chunk.Count)"; continue }
        # One row per room and window of up to 28 days, the string as Graph returned it; the views cut it into days (so N rooms are N rows a window, not one row per room and day).
        $rows.Add([ordered]@{ RoomEmail = $id; FirstDay = $chunk[0].ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture); DayCount = $chunk.Count; IntervalMinutes = $interval; AvailabilityView = $view
                              WorkDays = $whDays; WorkStart = $(if ($wh) { [string]$wh['startTime'] } else { $null }); WorkEnd = $(if ($wh) { [string]$wh['endTime'] } else { $null }); WorkTimeZone = $zone })
        $state[$id].Days += $chunk.Count
        if ($state[$id].State -notin 'Error', 'UnexpectedLength') { $state[$id].State = 'Active' }
    }
}

foreach ($r in $rows) { Write-MggRow -Table Place_RoomSchedule -Row $r }
foreach ($e in $emails) {
    Write-MggRow -Table Place_RoomScheduleVisit -Row ([ordered]@{ RoomEmail = $e; State = $state[$e].State; Days = $state[$e].Days; ErrorCode = $state[$e].Code; ErrorMessage = $state[$e].Message })
}
