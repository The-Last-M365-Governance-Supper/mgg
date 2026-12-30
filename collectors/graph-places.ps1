<#mgg
name: graph-places
shape: sweep
completeness: list
connector: graph
policy: patient
cadenceMinutes: 1440
tables: Place_Room, Place_RoomList, Place_RoomListMember
indexes: Place_Room(EmailAddress), Place_RoomList(EmailAddress), Place_RoomListMember(RoomListEmail), Place_RoomListMember(RoomEmail)
permissions: Microsoft Graph Place.Read.All (application)
purpose: Which rooms and room lists exist and which room is in which list, with capacity and booking type.
source: Microsoft Graph GET /places/microsoft.graph.room, GET /places/microsoft.graph.roomlist and GET /places/{list}/microsoft.graph.roomlist/rooms
description: Every room of the Places directory (capacity, building, floor, address, booking type, device names), every room list, and which room is in which list (one row per list and room, one call per list). Rooms only: equipment mailboxes are not places.
#>
param($Item, $Context)

# Written from the Microsoft Learn pages "List place objects" (GET /places/microsoft.graph.room, /places/microsoft.graph.roomlist and
# /places/{room-list-email}/microsoft.graph.roomlist/rooms, v1.0, permission Place.Read.All, default page of 100) and "room resource type",
# read in December 2026; not run against a tenant.
# VERIFY ON TENANT: that the Places directory is set up for the tenant (the page lists prerequisites; an unset tenant may answer with an empty
# list or an error), that the application permission Place.Read.All is enough, that the property names below come back as documented
# (floorNumber, floorLabel, building, capacity, bookingType, address, teamsEnabledState), that a room list is addressed by its email address in the path, and that a
# room list that cannot be read (404) is an answer to keep as a row without members.

function Get-Prop($Object, [string]$Name) {
    if ($Object -is [System.Collections.IDictionary] -and $Object.Contains($Name)) { return $Object[$Name] }
    $null
}
function Get-Text($Object, [string]$Name) { $v = Get-Prop $Object $Name; if ($null -eq $v) { $null } else { [string]$v } }
function Get-Address($Object) {
    $a = Get-Prop $Object 'address'; $g = Get-Prop $Object 'geoCoordinates'
    [ordered]@{ Street = (Get-Text $a 'street'); City = (Get-Text $a 'city'); State = (Get-Text $a 'state'); CountryOrRegion = (Get-Text $a 'countryOrRegion')
                PostalCode = (Get-Text $a 'postalCode'); Latitude = (Get-Prop $g 'latitude'); Longitude = (Get-Prop $g 'longitude') }
}

# $select = exactly the properties that are landed below. VERIFY ON TENANT: that the places collections accept $select (the page lists it for the room and roomList types;
# if a tenant answers 400, take the $select off the three calls: the rows are built from the properties by name, so the landing does not change).
$roomSelect = 'id,placeId,displayName,emailAddress,nickname,label,phone,capacity,building,floorNumber,floorLabel,bookingType,isWheelChairAccessible,teamsEnabledState,audioDeviceName,videoDeviceName,displayDeviceName,parentId,tags,lastUpdatedTime,address,geoCoordinates'
$listSelect = 'id,placeId,displayName,emailAddress,phone,address,geoCoordinates'

# Rooms: one row per room, every documented property, the address spread over columns, tags as a JSON list.
$null = Get-MggAll -Connector graph -Uri ('/places/microsoft.graph.room?$select=' + $roomSelect) -OnPage {
    param($values)
    foreach ($r in $values) {
        if (-not $r) { continue }
        $row = [ordered]@{
            Id = (Get-Text $r 'id'); PlaceId = (Get-Text $r 'placeId'); DisplayName = (Get-Text $r 'displayName'); EmailAddress = (Get-Text $r 'emailAddress')
            Nickname = (Get-Text $r 'nickname'); Label = (Get-Text $r 'label'); Phone = (Get-Text $r 'phone')
            Capacity = (Get-Prop $r 'capacity'); Building = (Get-Text $r 'building'); FloorNumber = (Get-Prop $r 'floorNumber'); FloorLabel = (Get-Text $r 'floorLabel')
            BookingType = (Get-Text $r 'bookingType'); IsWheelChairAccessible = (Get-Prop $r 'isWheelChairAccessible'); TeamsEnabledState = (Get-Text $r 'teamsEnabledState')
            AudioDeviceName = (Get-Text $r 'audioDeviceName'); VideoDeviceName = (Get-Text $r 'videoDeviceName'); DisplayDeviceName = (Get-Text $r 'displayDeviceName')
            ParentId = (Get-Text $r 'parentId'); Tags = @((Get-Prop $r 'tags') | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ })
            LastUpdatedTime = (Get-Text $r 'lastUpdatedTime')
        }
        foreach ($e in (Get-Address $r).GetEnumerator()) { $row[$e.Key] = $e.Value }
        Write-MggRow -Table Place_Room -Require Id -Row $row
    }
}

# Room lists, kept in memory to read the members of each one afterwards.
$lists = [System.Collections.Generic.List[object]]::new()
$null = Get-MggAll -Connector graph -Uri ('/places/microsoft.graph.roomlist?$select=' + $listSelect) -OnPage {
    param($values)
    foreach ($l in $values) {
        if (-not $l) { continue }
        $row = [ordered]@{ Id = (Get-Text $l 'id'); PlaceId = (Get-Text $l 'placeId'); DisplayName = (Get-Text $l 'displayName'); EmailAddress = (Get-Text $l 'emailAddress'); Phone = (Get-Text $l 'phone') }
        foreach ($e in (Get-Address $l).GetEnumerator()) { $row[$e.Key] = $e.Value }
        Write-MggRow -Table Place_RoomList -Require Id -Row $row
        $lists.Add(@{ Email = (Get-Text $l 'emailAddress'); Name = (Get-Text $l 'displayName') })
    }
}

# Members: one call per list (a list is addressed by its email address). Only an address is put into the path.
foreach ($l in $lists) {
    $email = [string]$l.Email
    if ($email -notmatch '^[^@\s/\\?#]+@[^@\s/\\?#]+$') { continue }
    $uri = "/places/$email/microsoft.graph.roomlist/rooms?`$select=emailAddress,placeId,displayName"
    $res = @{}
    $members = @(Invoke-MggPaged -Connector graph -Uri $uri -AllowStatus 404 -Result $res)
    if ($res.status -eq 404) { continue }
    foreach ($m in $members) {
        if (-not $m) { continue }
        Write-MggRow -Table Place_RoomListMember -Require RoomEmail -Row ([ordered]@{
            RoomListEmail = $email; RoomListName = $l.Name; RoomEmail = (Get-Text $m 'emailAddress'); RoomPlaceId = (Get-Text $m 'placeId'); RoomDisplayName = (Get-Text $m 'displayName') })
    }
}
