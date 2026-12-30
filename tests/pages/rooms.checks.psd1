# Checks of the generated pages of the rooms pack. Data only: each entry names figures of the pages that must agree (CHECKS.md says how each kind is read).
@{
    Sums = @(
        @{ File = 'rooms-overview'; Parent = 'RMO.1'; Parts = @('RMO.2', 'RMO.3'); Says = 'Rooms and equipment = rooms + equipment (the two kinds of the pack)' }
        @{ File = 'rooms-overview'; Parent = 'RMO.1'; Parts = @(); PartsOfChart = 'RMO.15'; Says = 'Rooms and equipment = the bars of the chart by booking mode' }
        @{ File = 'rooms-overview'; Parent = 'RMO.2'; Parts = @(); PartsOfChart = 'RMO.13'; Says = 'Rooms = the bars of the chart by capacity band' }
        @{ File = 'rooms-overview'; Parent = 'RMO.2'; Parts = @(); PartsOfChart = 'RMO.14'; Says = 'Rooms = the bars of the chart by site' }
        @{ File = 'rooms-action-list'; Parent = 'RAL.1'; Parts = @('RAL.2', 'RAL.3', 'RAL.4'); Says = 'Open findings = priority 1 + priority 2 + priority 3' }
        @{ File = 'rooms-action-list'; Parent = 'RAL.1'; Parts = @(); PartsOfChart = 'RAL.9'; Says = 'Open findings = the bars of the chart by area and priority' }
        @{ File = 'rooms-action-list'; Parent = 'RAL.1'; Parts = @(); PartsOfChart = 'RAL.10'; Says = 'Open findings = the bars of the chart by rule' }
        @{ File = 'rooms-booking'; Parent = 'RBK.1'; Parts = @('RBK.5', 'RBK.6', 'RBK.7', 'RBK.8', 'RBK.9', 'RBK.10'); Says = 'Rooms and equipment read = the six booking modes of the engine' }
        @{ File = 'rooms-booking'; Parent = 'RBK.1'; Parts = @(); PartsOfChart = 'RBK.17'; Says = 'Rooms and equipment read = the bars of the chart by who may book' }
        @{ File = 'rooms-booking'; Parent = 'RBK.1'; Parts = @(); PartsOfChart = 'RBK.18'; Says = 'Rooms and equipment read = the bars of the chart by outside messages' }
        @{ File = 'rooms-booking'; Parent = 'RBK.1'; Parts = @(); PartsOfChart = 'RBK.19'; Says = 'Rooms and equipment read = the bars of the chart by default calendar permission' }
        @{ File = 'rooms-booking'; Parent = 'RBK.1'; Parts = @(); PartsOfChart = 'RBK.20'; Says = 'Rooms and equipment read = the bars of the chart by what the settings do with the subject' }
        @{ File = 'rooms-access'; Parent = 'RAC.1'; Parts = @('RAC.2', 'RAC.3', 'RAC.4', 'RAC.5'); Says = 'Rooms and equipment = full access held + delegates only + neither + not read yet (the four states of access)' }
        @{ File = 'rooms-access'; Parent = 'RAC.1'; Parts = @(); PartsOfChart = 'RAC.13'; Says = 'Rooms and equipment = the bars of the chart by state of access' }
        @{ File = 'rooms-licences'; Parent = 'RLI.1'; Parts = @('RLI.5', 'RLI.6', 'RLI.7', 'RLI.8', 'RLI.9'); Says = 'Seats = oversized + dead + merely entitled + justified + cannot judge (the five outcomes of the engine)' }
        @{ File = 'rooms-licences'; Parent = 'RLI.1'; Parts = @(); PartsOfChart = 'RLI.18'; Says = 'Seats = the bars of the chart by licence and outcome' }
        @{ File = 'rooms-licences'; Parent = 'RLI.1'; Parts = @(); PartsOfChart = 'RLI.19'; Says = 'Seats = the bars of the chart by how they are assigned' }
        @{ File = 'rooms-use'; Parent = 'RUS.1'; Parts = @('RUS.5', 'RUS.6', 'RUS.7', 'RUS.8', 'RUS.9', 'RUS.10'); Says = 'Rooms = never booked + low + medium + high + too little data + no data (the six bands of the engine)' }
        @{ File = 'rooms-use'; Parent = 'RUS.1'; Parts = @(); PartsOfChart = 'RUS.18'; Says = 'Rooms = the bars of the chart by use band' }
        @{ File = 'rooms-use'; Parent = 'RUS.1'; Parts = @(); PartsOfChart = 'RUS.19'; Says = 'Rooms = the bars of the chart by where the working week comes from' }
        @{ File = 'rooms-changes'; Parent = 'RCH.1'; Parts = @('RCH.2', 'RCH.3', 'RCH.4', 'RCH.5', 'RCH.6', 'RCH.7', 'RCH.8'); Says = 'Changes since the previous load = rooms added + removed + location fields + room lists + booking settings + licences gained + lost (the areas and kinds of the engine)' }
        @{ File = 'rooms-changes'; Parent = 'RCH.1'; Parts = @(); PartsOfChart = 'RCH.10'; Says = 'Changes since the previous load = the bars of the chart by area and kind' }
        @{ File = 'rooms-indicators'; Parent = 'RIN.1'; Parts = @('RIN.2', 'RIN.3', 'RIN.4'); Says = 'Rules = on + only observed + off (the engines three modes)' }
        @{ File = 'rooms-indicators'; Parent = 'RIN.1'; Parts = @('RIN.5', 'RIN.6', 'RIN.7'); Says = 'Rules = evaluated + source not collected + setting not set (the three states of a rule)' }
        @{ File = 'rooms-location'; Parent = 'RLO.1'; Parts = @(); PartsOfChart = 'RLO.13'; Says = 'Rooms = the bars of the chart by where the capacity comes from' }
        @{ File = 'rooms-location'; Parent = 'RLO.1'; Parts = @(); PartsOfChart = 'RLO.14'; Says = 'Rooms = the bars of the chart by site' }
        @{ File = 'rooms-location'; Parent = 'RLO.1'; Parts = @('RLO.2', 'RLO.3'); Says = 'Rooms = with a gap in the location + with the five fields filled' }
    )
    Equal = @(
        @{ Name = 'Open findings of rooms: Home against the pack status topic'
           A = @{ File = 'home-overview'; Id = 'HOV.rooms.2' }
           B = @{ StatusView = 'Room_Status'; Topic = 'actions' } }
        @{ Name = 'Sources not fresh of rooms: Home against the pack status topic'
           A = @{ File = 'home-overview'; Id = 'HOV.rooms.3' }
           B = @{ StatusView = 'Room_Status'; Topic = 'data-age' } }
        @{ Name = 'Rooms: Overview against the status topic overview'
           A = @{ File = 'rooms-overview'; Id = 'RMO.2' }
           B = @{ StatusView = 'Room_Status'; Topic = 'overview' } }
        @{ Name = 'Open findings: Overview against the status topic actions'
           A = @{ File = 'rooms-overview'; Id = 'RMO.4' }
           B = @{ StatusView = 'Room_Status'; Topic = 'actions' } }
        @{ Name = 'Open findings: Action list against the status topic actions'
           A = @{ File = 'rooms-action-list'; Id = 'RAL.1' }
           B = @{ StatusView = 'Room_Status'; Topic = 'actions' } }
        @{ Name = 'Open findings: Overview against the Action list'
           A = @{ File = 'rooms-overview'; Id = 'RMO.4' }
           B = @{ File = 'rooms-action-list'; Id = 'RAL.1' } }
        @{ Name = 'Rooms with a gap in the location: Location against the status topic location'
           A = @{ File = 'rooms-location'; Id = 'RLO.2' }
           B = @{ StatusView = 'Room_Status'; Topic = 'location' } }
        @{ Name = 'Rooms with a gap in the location: Overview against Location'
           A = @{ File = 'rooms-overview'; Id = 'RMO.5' }
           B = @{ File = 'rooms-location'; Id = 'RLO.2' } }
        @{ Name = 'Nobody can book: Booking against the status topic booking'
           A = @{ File = 'rooms-booking'; Id = 'RBK.2' }
           B = @{ StatusView = 'Room_Status'; Topic = 'booking' } }
        @{ Name = 'Nobody can book: Overview against Booking'
           A = @{ File = 'rooms-overview'; Id = 'RMO.6' }
           B = @{ File = 'rooms-booking'; Id = 'RBK.2' } }
        @{ Name = 'Rooms with no approver: Approvers against the status topic approvers'
           A = @{ File = 'rooms-approvers'; Id = 'RAP.1' }
           B = @{ StatusView = 'Room_Status'; Topic = 'approvers' } }
        @{ Name = 'Rooms with no approver: Overview against Approvers'
           A = @{ File = 'rooms-overview'; Id = 'RMO.7' }
           B = @{ File = 'rooms-approvers'; Id = 'RAP.1' } }
        @{ Name = 'Full access held: Access against the status topic access'
           A = @{ File = 'rooms-access'; Id = 'RAC.2' }
           B = @{ StatusView = 'Room_Status'; Topic = 'access' } }
        @{ Name = 'Full access held: Overview against Access'
           A = @{ File = 'rooms-overview'; Id = 'RMO.8' }
           B = @{ File = 'rooms-access'; Id = 'RAC.2' } }
        @{ Name = 'Rooms holding a user licence: Licences against the status topic licences'
           A = @{ File = 'rooms-licences'; Id = 'RLI.2' }
           B = @{ StatusView = 'Room_Status'; Topic = 'licences' } }
        @{ Name = 'Rooms holding a user licence: Overview against Licences'
           A = @{ File = 'rooms-overview'; Id = 'RMO.9' }
           B = @{ File = 'rooms-licences'; Id = 'RLI.2' } }
        @{ Name = 'Rooms never booked: Use against the status topic use'
           A = @{ File = 'rooms-use'; Id = 'RUS.11' }
           B = @{ StatusView = 'Room_Status'; Topic = 'use' } }
        @{ Name = 'Rooms never booked: Overview against Use'
           A = @{ File = 'rooms-overview'; Id = 'RMO.10' }
           B = @{ File = 'rooms-use'; Id = 'RUS.11' } }
        @{ Name = 'Possible duplicate pairs: Duplicates against the status topic duplicates'
           A = @{ File = 'rooms-duplicates'; Id = 'RDU.1' }
           B = @{ StatusView = 'Room_Status'; Topic = 'duplicates' } }
        @{ Name = 'Possible duplicate pairs: Overview against Duplicates'
           A = @{ File = 'rooms-overview'; Id = 'RMO.11' }
           B = @{ File = 'rooms-duplicates'; Id = 'RDU.1' } }
        @{ Name = 'Changes since the previous load: Changes against the status topic changes'
           A = @{ File = 'rooms-changes'; Id = 'RCH.1' }
           B = @{ StatusView = 'Room_Status'; Topic = 'changes' } }
        @{ Name = 'Changes since the previous load: Overview against Changes'
           A = @{ File = 'rooms-overview'; Id = 'RMO.12' }
           B = @{ File = 'rooms-changes'; Id = 'RCH.1' } }
        @{ Name = 'Sources not fresh: About against the status topic data-age'
           A = @{ File = 'rooms-about'; Id = 'RAB.1' }
           B = @{ StatusView = 'Room_Status'; Topic = 'data-age' } }
        @{ Name = 'Setup tables filled: About against the status topic setup'
           A = @{ File = 'rooms-about'; Id = 'RAB.4' }
           B = @{ StatusView = 'Room_Status'; Topic = 'setup' } }
        @{ Name = 'Rooms: Location against Overview'
           A = @{ File = 'rooms-location'; Id = 'RLO.1' }
           B = @{ File = 'rooms-overview'; Id = 'RMO.2' } }
        @{ Name = 'Rooms: Use against Overview'
           A = @{ File = 'rooms-use'; Id = 'RUS.1' }
           B = @{ File = 'rooms-overview'; Id = 'RMO.2' } }
        @{ Name = 'Rooms and equipment: Access against the Overview'
           A = @{ File = 'rooms-access'; Id = 'RAC.1' }
           B = @{ File = 'rooms-overview'; Id = 'RMO.1' } }
        @{ Name = 'Rooms and equipment read: Booking against the Overview'
           A = @{ File = 'rooms-booking'; Id = 'RBK.1' }
           B = @{ File = 'rooms-overview'; Id = 'RMO.1' } }
        @{ Name = 'Open to outsiders: Booking against Access'
           A = @{ File = 'rooms-booking'; Id = 'RBK.4' }
           B = @{ File = 'rooms-access'; Id = 'RAC.10' } }
        @{ Name = 'Rooms in no list: Room lists against Location'
           A = @{ File = 'rooms-room-lists'; Id = 'RRL.4' }
           B = @{ File = 'rooms-location'; Id = 'RLO.10' } }
        @{ Name = 'Never booked: Duplicates against Use'
           A = @{ File = 'rooms-duplicates'; Id = 'RDU.5' }
           B = @{ File = 'rooms-use'; Id = 'RUS.5' } }
    )
    Rules = @(
        @{ Check = 'NoViewTwice'; Says = 'No generated query names one view twice: SQLite expands a view once per mention and then fails where other versions run; the rule holds for every view.' }
        @{ Check = 'NeedNotOnOwnView'; Says = 'A Needs entry never looks at the view its own tile, table, strip or chart reads: the generated query would name that view twice. It looks at the setup table, the basis row or the status view instead.' }
    )
}
