# Page definition of the rooms pack in one file: data only, pages in the order of the side rail.
@{
    Format = 1
    Pack = 'rooms'
    Title = 'Rooms'
    StatusView = 'Room_Status'
    VerdictView = 'Room_Verdict'
    PackStatusView = 'Room_PackStatus'
    Needs = @{
        Compared = @{
            View = 'Room_Status'
            Where = @(
                @{
                    Column = 'Topic'
                    Op = 'eq'
                    Value = 'changes'
                }
                @{
                    Column = 'Figure'
                    Op = 'filled'
                }
            )
            Words = 'Not comparable'
        }
        Devices = @{
            View = 'Room_RuleState'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'LIC-NODEVICE'
                }
                @{
                    Column = 'State'
                    Op = 'eq'
                    Value = 'Evaluated'
                }
            )
            Words = 'No device data'
        }
        PriceList = @{
            Money = $true
            View = 'Room_PackStatus'
            Where = @(
                @{
                    Column = 'Currencies'
                    Op = 'filled'
                }
            )
            Words = 'No price list'
        }
        RestsRoomApproverBooking = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Approver'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'exo-calendar-processing'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomBookingBookingFolderMbx = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Booking'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-calendar-processing'
                        'exo-mailbox-folder-permissions'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomBookingBookingFolderMbxUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Booking'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-calendar-processing'
                        'exo-mailbox-folder-permissions'
                        'exo-mailboxes'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomBookingBookingMbx = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Booking'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-calendar-processing'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomBookingBookingMbxUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Booking'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-calendar-processing'
                        'exo-mailboxes'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomBookingFolderMbx = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Booking'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomBookingFullAccessMbx = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Booking'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomBookingMbx = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Booking'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'exo-mailboxes'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomBookingMbxSendAs = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Booking'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomCalendarAccessFolderMbx = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_CalendarAccess'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomChangeBookingMbx = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Change'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-calendar-processing'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomChangeBookingMbxPlacesSeats = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Change'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-calendar-processing'
                        'exo-mailboxes'
                        'graph-places'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomChangeBookingMbxPlacesSeatsSkus = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Change'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-calendar-processing'
                        'exo-mailboxes'
                        'graph-licenses'
                        'graph-places'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomChangeMbx = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Change'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'exo-mailboxes'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomChangeMbxPlaces = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Change'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomChangeMbxSeats = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Change'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomCleanupBookingFolderFullAccessMbxPlacesScheduleSeatsSendAs = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Cleanup'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-calendar-processing'
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-places'
                        'graph-room-schedule'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomCleanupBookingFolderFullAccessMbxPlacesScheduleSeatsSendAsSkusUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Cleanup'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-calendar-processing'
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-licenses'
                        'graph-places'
                        'graph-room-schedule'
                        'graph-user-licenses'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomCleanupBookingFolderFullAccessMbxPlacesScheduleSeatsSendAsUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Cleanup'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-calendar-processing'
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-places'
                        'graph-room-schedule'
                        'graph-user-licenses'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomCounterMbxPlacesSchedule = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Counter'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                        'graph-room-schedule'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomCounterMbxSchedule = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Counter'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-room-schedule'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomDemandSiteMbxPlacesSchedule = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_DemandSite'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                        'graph-room-schedule'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomDemandSiteMbxPlacesScheduleUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_DemandSite'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                        'graph-room-schedule'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomDemandSlotMbxPlacesSchedule = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_DemandSlot'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                        'graph-room-schedule'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomDemandSlotMbxSchedule = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_DemandSlot'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-room-schedule'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomDuplicateMbxPlaces = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Duplicate'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomDuplicateMbxPlacesScheduleSeats = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Duplicate'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                        'graph-room-schedule'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomFullAccessFullAccessMbx = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_FullAccess'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomFullAccessFullAccessMbxUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_FullAccess'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomInventoryMbx = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Inventory'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'exo-mailboxes'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomInventoryMbxPlaces = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Inventory'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomInventoryMbxPlacesUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Inventory'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomLicenceCostMbxPlacesScheduleSeatsSkus = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_LicenceCost'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-licenses'
                        'graph-places'
                        'graph-room-schedule'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomLicenceCostMbxScheduleSeatsSkus = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_LicenceCost'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-licenses'
                        'graph-room-schedule'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomLicenceCostMbxSeatsSkus = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_LicenceCost'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-licenses'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomLicenceNeedMbxPlacesSeatsSkus = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_LicenceNeed'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-licenses'
                        'graph-places'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomLicenceNeedMbxSeats = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_LicenceNeed'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomLicenceNeedMbxSeatsSkus = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_LicenceNeed'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-licenses'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomLicenceSeatMbxSeats = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_LicenceSeat'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomLicenceSeatMbxSeatsSkus = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_LicenceSeat'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-licenses'
                        'graph-user-licenses'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomLicenceSeatMbxSeatsSkusUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_LicenceSeat'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-licenses'
                        'graph-user-licenses'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomLicenceSummaryMbxSeatsSkusUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_LicenceSummary'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-licenses'
                        'graph-user-licenses'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomListMembershipMbxPlaces = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_ListMembership'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomListSummaryMbxPlaces = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_ListSummary'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomSendAsMbxSendAs = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_SendAs'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomUsageByDayMbxPlacesSchedule = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_UsageByDay'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                        'graph-room-schedule'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomUsageByWeekdayMbxPlacesSchedule = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_UsageByWeekday'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                        'graph-room-schedule'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomUtilisationMbxPlacesSchedule = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Utilisation'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                        'graph-room-schedule'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomUtilisationMbxPlacesScheduleUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Utilisation'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-places'
                        'graph-room-schedule'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsRoomUtilisationMbxSchedule = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Room_Utilisation'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-room-schedule'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RulesEvaluated = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'rooms'
                }
                @{
                    Column = 'State'
                    Op = 'eq'
                    Value = 'Evaluated'
                }
            )
            Words = 'Not evaluated'
        }
    }
    Dimensions = @{
        Country = @{
            Key = 'Country'
            Label = 'Country'
            Title = 'Country'
            View = 'Room_Inventory'
        }
        Room = @{
            Key = 'RoomKey'
            Label = 'DisplayName'
            Search = $true
            Title = 'Room'
            View = 'Room_Inventory'
        }
        Site = @{
            Key = 'Site'
            Label = 'Site'
            Title = 'Site'
            View = 'Room_Inventory'
        }
    }
    Views = @{
        Room_ActionEntity = @{
            Country = 'Country'
            Room = 'ObjectKey'
            Site = 'Site'
        }
        Room_Approver = @{
            Room = 'RoomKey'
        }
        Room_Booking = @{
            Room = 'RoomKey'
        }
        Room_CalendarAccess = @{
            Room = 'RoomKey'
        }
        Room_Change = @{
            Room = 'RoomKey'
        }
        Room_FullAccess = @{
            Room = 'RoomKey'
        }
        Room_Inventory = @{
            Country = 'Country'
            Room = 'RoomKey'
            Site = 'Site'
        }
        Room_LicenceCost = @{
            Country = 'Country'
            Site = 'Site'
        }
        Room_LicenceNeed = @{
            Country = 'Country'
            Room = 'RoomKey'
            Site = 'Site'
        }
        Room_LicenceSeat = @{
            Country = 'Country'
            Room = 'RoomKey'
            Site = 'Site'
        }
        Room_ListMembership = @{
            Room = 'RoomKey'
        }
        Room_SendAs = @{
            Room = 'RoomKey'
        }
        Room_Utilisation = @{
            Room = 'RoomKey'
        }
    }
    Pages = @(
        @{
            Filters = @()
            Name = 'Overview'
            Question = 'How many rooms there are, and what the pack says about them'
            Rows = @(
                , @(
                    @{
                        Id = 'RMO.0'
                        Kind = 'Verdict'
                        Size = 'Lead'
                        Source = 'Room_Verdict'
                        Span = 12
                        Verdict = 'first-look'
                    }
                )
                , @(
                    @{
                        Id = 'RMO.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Room and equipment mailboxes of the tenant, with where they are, how they can be booked, who approves, who has access, what licence the account holds and how much the room is booked. A disabled account on a room is normal and is not a finding. Not known is not none: where a source is not collected or not set up the page says so in words, never zero. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RMO.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbx'
                        )
                        Note = 'Every mailbox of kind room or equipment'
                        Source = 'Room_Inventory'
                        Span = 6
                        Title = 'Rooms and equipment'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                        }
                    }
                    @{
                        Id = 'RMO.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbx'
                        )
                        Note = 'Room mailboxes'
                        Source = @(
                            'Room_Inventory'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'overview'
                        Title = 'Rooms'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RMO.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbx'
                        )
                        Note = 'Equipment mailboxes'
                        Source = 'Room_Inventory'
                        Span = 6
                        Title = 'Equipment'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Equipment'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RMO.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'The open list of the rules that are on'
                        Source = @(
                            'Room_Action'
                            'Room_Status'
                            'Mgg_RuleState'
                        )
                        Span = 6
                        StateFrom = 'actions'
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Action'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RMO.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'Capacity, building, floor, city or country missing, or no Places entry'
                        Source = @(
                            'Room_Inventory'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'location'
                        Title = 'Rooms with a gap in the location'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'FieldsFilled'
                                    Op = 'lt'
                                    Value = 5
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RMO.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbxUsers'
                        )
                        Note = 'By the booking settings as read'
                        Source = @(
                            'Room_Booking'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'booking'
                        Title = 'Rooms nobody can book'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'NobodyCanBook'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RMO.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'A request path and nobody to answer'
                        Source = @(
                            'Room_Booking'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'approvers'
                        Title = 'Rooms with no approver'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'NoApprover'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'RMO.8'
                        Kind = 'Tile'
                        Note = 'Someone other than the approvers can open the mailbox'
                        Source = @(
                            'Room_Booking'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'access'
                        Title = 'Rooms with full access held'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'AccessState'
                                    Op = 'eq'
                                    Value = 'Full access held'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RMO.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkus'
                        )
                        Note = 'A room needs none for booking'
                        Source = @(
                            'Room_LicenceSeat'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'licences'
                        Title = 'Rooms holding a user licence'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'RoomKey'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'Outcome'
                                    Op = 'eq'
                                    Value = 'Oversized'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RMO.10'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'No booking in the whole free/busy window'
                        Source = @(
                            'Room_Utilisation'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'use'
                        Title = 'Rooms never booked'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                            Where = @(
                                @{
                                    Column = 'UtilStatus'
                                    Op = 'eq'
                                    Value = 'Never booked'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RMO.11'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomDuplicateMbxPlaces'
                        )
                        Note = 'Candidates for a person to look at, never certain'
                        Source = @(
                            'Room_Duplicate'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'duplicates'
                        Title = 'Possible duplicate pairs'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Duplicate'
                        }
                    }
                    @{
                        Id = 'RMO.12'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                        )
                        Note = 'Every row of the change list'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'changes'
                        Title = 'Changes since the previous load'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Change'
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Room_Action'
                        )
                        Id = 'RMO.12b'
                        Kind = 'Tile'
                        Note = 'Rooms and equipment with at least one reason to look, from any page'
                        Source = 'Room_Cleanup'
                        Span = 12
                        Title = 'Rooms to look at'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Cleanup'
                            Where = @(
                                @{
                                    Column = 'FlagCount'
                                    Op = 'gt'
                                    Value = 0
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Room_ListMembership'
                        )
                        Category = 'CapacityBand'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RMO.13'
                        Kind = 'Chart'
                        Note = 'One bar per band of seats; the bands are settings.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Rooms'
                            }
                        )
                        Source = 'Room_Inventory'
                        Span = 4
                        Title = 'Rooms by capacity band'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Rooms'
                            }
                        )
                        View = 'Room_Inventory'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Room'
                            }
                        )
                    }
                    @{
                        Category = 'Site'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RMO.14'
                        Kind = 'Chart'
                        Note = 'The site is the Places building, else the city of the room.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Rooms'
                            }
                        )
                        Source = 'Room_Inventory'
                        Span = 4
                        Title = 'Rooms by site'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Rooms'
                            }
                        )
                        View = 'Room_Inventory'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Room'
                            }
                        )
                    }
                    @{
                        Category = 'BookingMode'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RMO.15'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'How the settings let the mailbox be booked.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 4
                        Title = 'Rooms and equipment by booking mode'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Room_Booking'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Room_Action'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Building'
                                Header = 'Building'
                            }
                            @{
                                Column = 'City'
                                Header = 'City'
                            }
                            @{
                                Column = 'Capacity'
                                Format = 'whole'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'FlagCount'
                                Format = 'whole'
                                Header = 'Reasons'
                            }
                            @{
                                Column = 'BookingMode'
                                Header = 'Booking'
                            }
                            @{
                                Column = 'LicenceOutcomeLabel'
                                Header = 'Licence'
                            }
                            @{
                                Column = 'Band'
                                Header = 'Use'
                            }
                            @{
                                Column = 'BookedPercent'
                                Format = 'percent'
                                Header = 'Booked, percent'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'RMO.16'
                        Kind = 'Table'
                        Note = 'Reasons is how many rules that are on find something about the room. The room opens its file.'
                        Sort = @(
                            @{
                                Column = 'FlagCount'
                                Order = 'desc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Cleanup'
                        Span = 12
                        Title = 'Rooms, most reasons to look first'
                        View = 'Room_Cleanup'
                    }
                )
            )
            Topic = 'overview'
            WaitsForViews = @(
                'Mailbox_AccessChange'
                'Room_Action'
                'Room_ListMembership'
            )
        }
        @{
            Filters = @(
                'Site'
                'Country'
            )
            ListsFindings = $true
            Name = 'Action list'
            Question = 'What needs doing now, most urgent first'
            Rows = @(
                , @(
                    @{
                        Id = 'RAL.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'actions'
                    }
                )
                , @(
                    @{
                        Id = 'RAL.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The open findings of the rules that are on, one row each. A finding about a list of rooms, a pair of rooms or the whole estate has no room file. The detail names counts, never a person. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RAL.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'The open list of the rules that are on'
                        Source = @(
                            'Room_ActionEntity'
                            'Room_Status'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        StateFrom = 'actions'
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_ActionEntity'
                        }
                    }
                    @{
                        Id = 'RAL.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'Part of the open findings'
                        Source = @(
                            'Room_ActionEntity'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Priority 1'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_ActionEntity'
                            Where = @(
                                @{
                                    Column = 'Priority'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAL.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'Part of the open findings'
                        Source = @(
                            'Room_ActionEntity'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Priority 2'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_ActionEntity'
                            Where = @(
                                @{
                                    Column = 'Priority'
                                    Op = 'eq'
                                    Value = 2
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAL.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'Part of the open findings'
                        Source = @(
                            'Room_ActionEntity'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Priority 3'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_ActionEntity'
                            Where = @(
                                @{
                                    Column = 'Priority'
                                    Op = 'eq'
                                    Value = 3
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RAL.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'Distinct mailboxes in the open list'
                        Source = @(
                            'Room_ActionEntity'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Rooms and equipment with a finding'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ObjectKey'
                            View = 'Room_ActionEntity'
                            Where = @(
                                @{
                                    Column = 'ObjectType'
                                    Op = 'in'
                                    Value = @(
                                        'Room'
                                        'Equipment'
                                    )
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAL.6'
                        Kind = 'Tile'
                        Note = 'Evaluated or waiting for a source'
                        Source = 'Room_Rule'
                        Span = 3
                        Title = 'Rules that are on'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Rule'
                            Where = @(
                                @{
                                    Column = 'Mode'
                                    Op = 'eq'
                                    Value = 'On'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RAL.7'
                        Kind = 'Tile'
                        Note = 'A source is not collected or a setting is not set; they are listed below'
                        Source = 'Room_RuleState'
                        Span = 3
                        Title = 'Rules that cannot say yet'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_RuleState'
                            Where = @(
                                @{
                                    Column = 'State'
                                    Op = 'ne'
                                    Value = 'Evaluated'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAL.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'A list, a pair of rooms or the estate'
                        Source = @(
                            'Room_ActionEntity'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Findings with no room file'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_ActionEntity'
                            Where = @(
                                @{
                                    Column = 'ObjectType'
                                    Op = 'ne'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'ObjectType'
                                    Op = 'ne'
                                    Value = 'Equipment'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Area'
                        Form = 'stacked'
                        Height = 'M'
                        Id = 'RAL.9'
                        Kind = 'Chart'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'One bar per area of the rules, split by priority.'
                        Series = 'Priority'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Findings'
                            }
                        )
                        Source = @(
                            'Room_ActionEntity'
                            'Mgg_RuleState'
                        )
                        Span = 6
                        Title = 'Findings by area and priority'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Findings'
                            }
                        )
                        View = 'Room_ActionEntity'
                    }
                    @{
                        Category = 'Issue'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'RAL.10'
                        Kind = 'Chart'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'One bar per rule that has findings.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Findings'
                            }
                        )
                        Source = @(
                            'Room_ActionEntity'
                            'Mgg_RuleState'
                        )
                        Span = 6
                        Title = 'Findings by rule'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Findings'
                            }
                        )
                        View = 'Room_ActionEntity'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'Area'
                                Header = 'Area'
                            }
                            @{
                                Column = 'RuleTitle'
                                Header = 'Finding'
                            }
                            @{
                                Column = 'ObjectName'
                                Header = 'Room or object'
                            }
                            @{
                                Column = 'ObjectType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Country'
                                Header = 'Country'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'What'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Drill = @{
                            Key = 'ObjectKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'RAL.11'
                        Kind = 'Table'
                        Note = 'Priority one is the highest. The room opens its file.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RuleTitle'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ObjectName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_ActionEntity'
                        Span = 12
                        Title = 'Open findings, most urgent first'
                        View = 'Room_ActionEntity'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Rule'
                            }
                            @{
                                Column = 'Area'
                                Header = 'Area'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'StateReason'
                                Header = 'Why'
                            }
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority now'
                            }
                            @{
                                Column = 'Mode'
                                Header = 'Mode'
                            }
                        )
                        Height = 'M'
                        Id = 'RAL.12'
                        Kind = 'Table'
                        Note = 'A rule that is not evaluated has no findings; it is listed here and is never silently absent.'
                        Sort = @(
                            @{
                                Column = 'State'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_RuleState'
                        Span = 12
                        Title = 'Rules that cannot say yet'
                        View = 'Room_RuleState'
                        Where = @(
                            @{
                                Column = 'State'
                                Op = 'ne'
                                Value = 'Evaluated'
                            }
                        )
                    }
                )
            )
            Topic = 'actions'
        }
        @{
            Filters = @(
                'Site'
                'Country'
            )
            Name = 'Location'
            Question = 'Where the rooms are and what the directory does not say about them'
            Rows = @(
                , @(
                    @{
                        Id = 'RLO.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'location'
                    }
                )
                , @(
                    @{
                        Id = 'RLO.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Where each room is, as the directory holds it: capacity, building, floor, city and country. The Places directory holds rooms, not equipment, so equipment is not judged. A naming or location convention is the customer setup; what breaks it is a finding on the action list. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RLO.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbx'
                        )
                        Note = 'Room mailboxes in view'
                        Source = 'Room_Inventory'
                        Span = 6
                        Title = 'Rooms'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLO.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'One of the five fields is missing, or no Places entry'
                        Source = @(
                            'Room_Inventory'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'location'
                        Title = 'Rooms with a gap in the location'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'FieldsFilled'
                                    Op = 'lt'
                                    Value = 5
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RLO.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'Capacity, building, floor, city and country'
                        Source = 'Room_Inventory'
                        Span = 6
                        Title = 'Rooms with the five fields filled'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'FieldsFilled'
                                    Op = 'eq'
                                    Value = 5
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLO.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'The directory has no entry with the address of the mailbox'
                        Source = 'Room_Inventory'
                        Span = 6
                        Title = 'Rooms with no Places entry'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'NoPlaceRecord'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RLO.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'Neither the Places entry nor the mailbox says'
                        Source = 'Room_Inventory'
                        Span = 3
                        Title = 'Missing capacity'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'MissingCapacity'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLO.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'The Places entry has no building'
                        Source = 'Room_Inventory'
                        Span = 3
                        Title = 'Missing building'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'MissingBuilding'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLO.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'The Places entry has no floor'
                        Source = 'Room_Inventory'
                        Span = 3
                        Title = 'Missing floor'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'MissingFloor'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLO.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'Neither the entry nor the account says'
                        Source = 'Room_Inventory'
                        Span = 3
                        Title = 'Missing city'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'MissingCity'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RLO.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'Neither the entry nor the account says'
                        Source = 'Room_Inventory'
                        Span = 3
                        Title = 'Missing country'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'MissingCountry'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLO.10'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'Counted only where a room list exists'
                        Source = 'Room_Inventory'
                        Span = 3
                        Title = 'Not in a room list'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'NotInRoomList'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLO.11'
                        Kind = 'Tile'
                        Note = 'The Places building, else the city'
                        Source = 'Room_Inventory'
                        Span = 3
                        Title = 'Rooms with a site'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'Site'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Room_ListMembership'
                        )
                        Id = 'RLO.12'
                        Kind = 'Tile'
                        Note = 'From Places, else the mailbox'
                        Source = 'Room_Inventory'
                        Span = 3
                        Title = 'Rooms with a capacity'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'Capacity'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Room_ListMembership'
                        )
                        Category = 'CapacitySource'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RLO.13'
                        Kind = 'Chart'
                        Note = 'Places entry, mailbox, or none.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Rooms'
                            }
                        )
                        Source = 'Room_Inventory'
                        Span = 4
                        Title = 'Where the capacity comes from'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Rooms'
                            }
                        )
                        View = 'Room_Inventory'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Room'
                            }
                        )
                    }
                    @{
                        Category = 'Site'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RLO.14'
                        Kind = 'Chart'
                        Note = 'The site is the Places building, else the city.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Rooms'
                            }
                        )
                        Source = 'Room_Inventory'
                        Span = 4
                        Title = 'Rooms by site'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Rooms'
                            }
                        )
                        View = 'Room_Inventory'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Room'
                            }
                        )
                    }
                    @{
                        Category = 'Country'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RLO.15'
                        Kind = 'Chart'
                        Note = 'The country as the directory holds it.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Rooms'
                            }
                        )
                        Source = 'Room_Inventory'
                        Span = 4
                        Title = 'Rooms by country'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Rooms'
                            }
                        )
                        View = 'Room_Inventory'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Room'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Building'
                                Header = 'Building'
                            }
                            @{
                                Column = 'Floor'
                                Header = 'Floor'
                            }
                            @{
                                Column = 'City'
                                Header = 'City'
                            }
                            @{
                                Column = 'Country'
                                Header = 'Country'
                            }
                            @{
                                Column = 'Capacity'
                                Format = 'whole'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'FieldsFilled'
                                Format = 'whole'
                                Header = 'Fields filled of five'
                            }
                            @{
                                Column = 'MissingCapacity'
                                Format = 'whole'
                                Header = 'No capacity'
                            }
                            @{
                                Column = 'MissingBuilding'
                                Format = 'whole'
                                Header = 'No building'
                            }
                            @{
                                Column = 'MissingFloor'
                                Format = 'whole'
                                Header = 'No floor'
                            }
                            @{
                                Column = 'MissingCity'
                                Format = 'whole'
                                Header = 'No city'
                            }
                            @{
                                Column = 'MissingCountry'
                                Format = 'whole'
                                Header = 'No country'
                            }
                            @{
                                Column = 'NoPlaceRecord'
                                Format = 'whole'
                                Header = 'No Places entry'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'L'
                        Id = 'RLO.16'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomInventoryMbxPlacesUsers'
                        )
                        Note = 'One is missing, zero is present, empty is not known. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'FieldsFilled'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Inventory'
                        Span = 12
                        Title = 'Rooms with a gap'
                        View = 'Room_Inventory'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Room'
                            }
                            @{
                                Column = 'FieldsFilled'
                                Op = 'lt'
                                Value = 5
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'PrimarySmtpAddress'
                                Header = 'Address'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Building'
                                Header = 'Building'
                            }
                            @{
                                Column = 'Floor'
                                Header = 'Floor'
                            }
                            @{
                                Column = 'City'
                                Header = 'City'
                            }
                            @{
                                Column = 'Country'
                                Header = 'Country'
                            }
                            @{
                                Column = 'Capacity'
                                Format = 'whole'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'CapacityBand'
                                Header = 'Capacity band'
                            }
                            @{
                                Column = 'CapacitySource'
                                Header = 'Capacity from'
                            }
                            @{
                                Column = 'ListCount'
                                Format = 'whole'
                                Header = 'In room lists'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'RLO.17'
                        Kind = 'Table'
                        Note = 'Every room mailbox. The room opens its file.'
                        Sort = @(
                            @{
                                Column = 'Site'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Inventory'
                        Span = 12
                        Title = 'Rooms as the directory holds them'
                        View = 'Room_Inventory'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Room'
                            }
                        )
                    }
                )
            )
            Topic = 'location'
            WaitsForViews = @(
                'Room_ListMembership'
            )
        }
        @{
            Filters = @()
            Name = 'Booking'
            Question = 'How the rooms can be booked, as their settings say'
            Rows = @(
                , @(
                    @{
                        Id = 'RBK.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'booking'
                    }
                )
                , @(
                    @{
                        Id = 'RBK.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'How each room or equipment mailbox can be booked, as its calendar processing settings say: who may book, whether it answers itself, how far ahead, how long, and what the calendar shows. These are settings of the room, shown as facts. Which of them is a problem is the rule set; the findings are on the action list. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RBK.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'The booking settings have been read'
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Rooms and equipment read'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'BookingRead'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbxUsers'
                        )
                        Note = 'No way to book, or requests with no one who can answer'
                        Source = @(
                            'Room_Booking'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'booking'
                        Title = 'Nobody can book'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'NobodyCanBook'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RBK.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'The mailbox does not answer requests itself'
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'No automatic processing'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'NoAutoProcessing'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Outside messages processed and everyone books'
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Open to outsiders'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'OpenToOutsiders'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RBK.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Part of the rooms and equipment read'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Auto-accept, everyone'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'BookingMode'
                                    Op = 'eq'
                                    Value = 'Auto-accept, everyone'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Part of the rooms and equipment read'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Auto-accept for listed people'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'BookingMode'
                                    Op = 'eq'
                                    Value = 'Auto-accept for listed people'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Part of the rooms and equipment read'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Listed people book, others ask'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'BookingMode'
                                    Op = 'eq'
                                    Value = 'Listed people book, others ask'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Part of the rooms and equipment read'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Approval required'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'BookingMode'
                                    Op = 'eq'
                                    Value = 'Approval required'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RBK.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Part of the rooms and equipment read'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'No automatic processing'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'BookingMode'
                                    Op = 'eq'
                                    Value = 'No automatic processing'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.10'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Part of the rooms and equipment read'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Mode: nobody can book'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'BookingMode'
                                    Op = 'eq'
                                    Value = 'Nobody can book'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.11'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Two bookings may overlap'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Conflicts allowed'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'ConflictsAllowed'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.12'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Recurring allowed and the horizon not enforced'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Series with no end'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'OpenSeries'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RBK.13'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Longer than the window setting'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Booking window is wide'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'WideWindow'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.14'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Longer than the duration setting'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Longest booking is long'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'LongDuration'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.15'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingFolderMbx'
                        )
                        Note = 'The setting keeps the subject and the default calendar permission shows it'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Calendar subject readable by everyone'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'SubjectOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RBK.16'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'The setting removes the subject of a booking'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Calendar subject removed'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'SubjectState'
                                    Op = 'eq'
                                    Value = 'Subject deleted'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'WhoMayBook'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RBK.17'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'One bar per answer of the settings.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Who may book'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Room_Booking'
                    }
                    @{
                        Category = 'Outsiders'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RBK.18'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Whether meeting messages from outside the organisation are processed.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Outside messages'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Room_Booking'
                    }
                )
                , @(
                    @{
                        Category = 'DefaultCalendarLevel'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RBK.19'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomBookingFolderMbx'
                        )
                        Note = 'The level of everyone in the organisation on the calendar folder.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'What the default calendar permission shows'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Room_Booking'
                    }
                    @{
                        Category = 'SubjectState'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RBK.20'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomBookingBookingFolderMbx'
                        )
                        Note = 'A setting of the room; no subject of any booking is read.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'What the booking settings do with the subject'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Room_Booking'
                    }
                )
                , @(
                    @{
                        Category = 'WindowBand'
                        Form = 'bars'
                        Height = 'S'
                        Id = 'RBK.23'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'How far ahead a room can be booked, in the bands the engine gives.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 12
                        Title = 'Booking window, by band'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Room_Booking'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'BookingMode'
                                Header = 'Mode'
                            }
                            @{
                                Column = 'WhoMayBook'
                                Header = 'Who may book'
                            }
                            @{
                                Column = 'NobodyCanBook'
                                Format = 'whole'
                                Header = 'Nobody'
                            }
                            @{
                                Column = 'NoAutoProcessing'
                                Format = 'whole'
                                Header = 'No auto'
                            }
                            @{
                                Column = 'ConflictsAllowed'
                                Format = 'whole'
                                Header = 'Conflicts'
                            }
                            @{
                                Column = 'WideWindow'
                                Format = 'whole'
                                Header = 'Wide'
                            }
                            @{
                                Column = 'LongDuration'
                                Format = 'whole'
                                Header = 'Long'
                            }
                            @{
                                Column = 'OpenToOutsiders'
                                Format = 'whole'
                                Header = 'Outsiders'
                            }
                            @{
                                Column = 'SubjectOpen'
                                Format = 'whole'
                                Header = 'Subject'
                            }
                            @{
                                Column = 'OpenSeries'
                                Format = 'whole'
                                Header = 'Series'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'L'
                        Id = 'RBK.21'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomBookingBookingFolderMbxUsers'
                        )
                        Note = 'One is yes, zero is no. Nobody: nobody can book. No auto: no automatic processing. Conflicts: overlaps allowed. Wide and Long: a wide window and a long booking. Outsiders: open to outsiders. Subject: readable by everyone. Series: no end. A room appears when any is one. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 12
                        Title = 'Rooms with a booking setting to look at'
                        View = 'Room_Booking'
                        Where = @(
                            @{
                                Any = @(
                                    @{
                                        Column = 'NobodyCanBook'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'NoAutoProcessing'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'ConflictsAllowed'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'WideWindow'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'LongDuration'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'OpenToOutsiders'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'SubjectOpen'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'OpenSeries'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                )
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'BookingMode'
                                Header = 'Mode'
                            }
                            @{
                                Column = 'WhoMayBook'
                                Header = 'Who may book'
                            }
                            @{
                                Column = 'WindowDays'
                                Format = 'whole'
                                Header = 'Window, days'
                            }
                            @{
                                Column = 'WindowBand'
                                Header = 'Window band'
                            }
                            @{
                                Column = 'MaxDurationMinutes'
                                Format = 'whole'
                                Header = 'Longest, minutes'
                            }
                            @{
                                Column = 'AllowConflicts'
                                Format = 'whole'
                                Header = 'Conflicts'
                            }
                            @{
                                Column = 'AllowRecurring'
                                Format = 'whole'
                                Header = 'Recurring'
                            }
                            @{
                                Column = 'ApproverCount'
                                Format = 'whole'
                                Header = 'Approvers'
                            }
                            @{
                                Column = 'WorkingApprovers'
                                Format = 'whole'
                                Header = 'Working'
                            }
                            @{
                                Column = 'SubjectState'
                                Header = 'Subject'
                            }
                            @{
                                Column = 'DefaultCalendarLevel'
                                Header = 'Default calendar'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'RBK.22'
                        Kind = 'Table'
                        Note = 'Every room and equipment mailbox. Conflicts and Recurring: one is allowed, zero is not. Working: approvers whose account can act. The room opens its file.'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 12
                        Title = 'Booking settings per room'
                        View = 'Room_Booking'
                    }
                )
            )
            Topic = 'booking'
        }
        @{
            Filters = @()
            Name = 'Approvers'
            Question = 'Which rooms have approvers who cannot act'
            Rows = @(
                , @(
                    @{
                        Id = 'RAP.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'approvers'
                    }
                )
                , @(
                    @{
                        Id = 'RAP.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Approvers and delegates are relations of the room and are shown. A room whose approvers cannot act cannot answer a request: no approver at all, an approver whose account is disabled, an approver who is gone. The engine says what is wrong with each entry; the page adds nothing to that. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RAP.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'A request path and nobody to answer'
                        Source = @(
                            'Room_Booking'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'approvers'
                        Title = 'Rooms with no approver'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'NoApprover'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAP.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbxUsers'
                        )
                        Note = 'At least one approver has a disabled account'
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Rooms with a disabled approver'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'ApproverDisabled'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RAP.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbxUsers'
                        )
                        Note = 'A name that is deleted or not found'
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Rooms with an approver that is gone'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'ApproverGone'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAP.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbxUsers'
                        )
                        Note = 'Approvers exist and none can act'
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Rooms where no approver works'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'OnlyDisabledApprovers'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RAP.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomApproverBooking'
                        )
                        Note = 'Entries of the approver lists'
                        Source = 'Room_Approver'
                        Span = 3
                        Title = 'Approver entries'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Approver'
                            Where = @(
                                @{
                                    Column = 'Role'
                                    Op = 'eq'
                                    Value = 'Approver'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAP.6'
                        Kind = 'Tile'
                        Note = 'The engine names the problem'
                        Source = 'Room_Approver'
                        Span = 3
                        Title = 'Approver entries with a problem'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Approver'
                            Where = @(
                                @{
                                    Column = 'Role'
                                    Op = 'eq'
                                    Value = 'Approver'
                                }
                                @{
                                    Column = 'Problem'
                                    Op = 'ne'
                                    Value = 'OK'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAP.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Rooms and equipment with an approver list'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Rooms with at least one approver'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'ApproverCount'
                                    Op = 'gt'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAP.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbxUsers'
                        )
                        Note = 'An approver list and nobody who can act'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Rooms with no working approver'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'ApproverCount'
                                    Op = 'gt'
                                    Value = 0
                                }
                                @{
                                    Column = 'WorkingApprovers'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Problem'
                        Form = 'stacked'
                        Height = 'M'
                        Id = 'RAP.9'
                        Kind = 'Chart'
                        Note = 'The approver list and the lists of people who may book, by what the engine found.'
                        Series = 'Role'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Entries'
                            }
                        )
                        Source = 'Room_Approver'
                        Span = 6
                        Title = 'Entries by problem and role'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Entries'
                            }
                        )
                        View = 'Room_Approver'
                    }
                    @{
                        Basis = @(
                            'Room_Booking'
                            'Room_Approver'
                        )
                        Category = 'WorkingApprovers'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RAP.10'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomBookingBookingMbxUsers'
                        )
                        Note = 'Approvers whose account can act, one bar per number.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Rooms by number of working approvers'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Room_Booking'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'BookingMode'
                                Header = 'Booking mode'
                            }
                            @{
                                Column = 'ApproverCount'
                                Format = 'whole'
                                Header = 'Approvers'
                            }
                            @{
                                Column = 'WorkingApprovers'
                                Format = 'whole'
                                Header = 'Working'
                            }
                            @{
                                Column = 'DisabledApprovers'
                                Format = 'whole'
                                Header = 'Disabled'
                            }
                            @{
                                Column = 'GoneApprovers'
                                Format = 'whole'
                                Header = 'Gone'
                            }
                            @{
                                Column = 'NoApprover'
                                Format = 'whole'
                                Header = 'No approver'
                            }
                            @{
                                Column = 'OnlyDisabledApprovers'
                                Format = 'whole'
                                Header = 'Only disabled'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'L'
                        Id = 'RAP.11'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomBookingBookingMbxUsers'
                        )
                        Note = 'A room appears when it has no approver, a disabled one, one that is gone, or none that works. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 12
                        Title = 'Rooms whose approvers cannot act'
                        View = 'Room_Booking'
                        Where = @(
                            @{
                                Any = @(
                                    @{
                                        Column = 'NoApprover'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'ApproverDisabled'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'ApproverGone'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'OnlyDisabledApprovers'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                )
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'RoomKey'
                                Header = 'Room (mailbox address)'
                            }
                            @{
                                Column = 'Role'
                                Header = 'List'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind of entry'
                            }
                            @{
                                Column = 'Problem'
                                Header = 'Problem'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'L'
                        Id = 'RAP.12'
                        Kind = 'Table'
                        Note = 'The list is the approvers or the people who may book without approval. No account name is shown for a deleted account. The room opens its file.'
                        Sort = @(
                            @{
                                Column = 'Problem'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RoomKey'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Approver'
                        Span = 12
                        Title = 'Entries with a problem'
                        View = 'Room_Approver'
                        Where = @(
                            @{
                                Column = 'Problem'
                                Op = 'ne'
                                Value = 'OK'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'RoomKey'
                                Header = 'Room (mailbox address)'
                            }
                            @{
                                Column = 'Role'
                                Header = 'List'
                            }
                            @{
                                Column = 'ApproverNameShown'
                                Header = 'Name'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind of entry'
                            }
                            @{
                                Column = 'AccountEnabled'
                                Format = 'whole'
                                Header = 'Account enabled'
                            }
                            @{
                                Column = 'Problem'
                                Header = 'Problem'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'RAP.13'
                        Kind = 'Table'
                        Note = 'Entries that name a person or another mailbox. Account enabled: one is yes, zero is no, empty is not known. The room opens its file.'
                        Sort = @(
                            @{
                                Column = 'RoomKey'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Role'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ApproverName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Approver'
                        Span = 12
                        Title = 'Approvers and who may book, by name'
                        View = 'Room_Approver'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'ne'
                                Value = 'Deleted account'
                            }
                        )
                    }
                )
            )
            Topic = 'approvers'
        }
        @{
            Filters = @()
            Name = 'Access'
            Question = 'Who holds access to the room mailboxes'
            Rows = @(
                , @(
                    @{
                        Id = 'RAC.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'access'
                    }
                )
                , @(
                    @{
                        Id = 'RAC.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Who holds access to the room mailboxes. The designed way to manage a room is a calendar delegate; full access to the mailbox is a different thing and is listed here. Holders of access are relations of the room and are shown. Not read yet means the permission feed has not read that mailbox. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RAC.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingMbx'
                        )
                        Note = 'Every mailbox the booking settings were read for'
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Rooms and equipment'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'RAC.2'
                        Kind = 'Tile'
                        Note = 'Someone other than the approvers can open the mailbox'
                        Source = @(
                            'Room_Booking'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'access'
                        Title = 'Full access held'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'AccessState'
                                    Op = 'eq'
                                    Value = 'Full access held'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'RAC.3'
                        Kind = 'Tile'
                        Note = 'The designed way'
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Delegates only'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'AccessState'
                                    Op = 'eq'
                                    Value = 'Delegates only'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'RAC.4'
                        Kind = 'Tile'
                        Note = 'No delegate and no full access'
                        Source = 'Room_Booking'
                        Span = 6
                        Title = 'Neither'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'AccessState'
                                    Op = 'eq'
                                    Value = 'Neither'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'RAC.5'
                        Kind = 'Tile'
                        Note = 'A permission feed has not read the mailbox'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Not read yet'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'AccessState'
                                    Op = 'eq'
                                    Value = 'Not read yet'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAC.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomFullAccessFullAccessMbx'
                        )
                        Note = 'Entries that are not inherited and not a deny'
                        Source = 'Room_FullAccess'
                        Span = 3
                        Title = 'Full access entries'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_FullAccess'
                        }
                    }
                    @{
                        Id = 'RAC.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingMbxSendAs'
                        )
                        Note = 'Someone may send as the room'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Rooms with a Send As entry'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'SendAsFlag'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAC.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomSendAsMbxSendAs'
                        )
                        Note = 'Entries that are not inherited and not a deny'
                        Source = 'Room_SendAs'
                        Span = 3
                        Title = 'Send As entries'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_SendAs'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RAC.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomCalendarAccessFolderMbx'
                        )
                        Note = 'Explicit entries that can edit the calendar'
                        Source = 'Room_CalendarAccess'
                        Span = 3
                        Title = 'Calendar delegates'
                        Value = @{
                            Agg = 'sum'
                            Column = 'DelegateCount'
                            Format = 'whole'
                            View = 'Room_CalendarAccess'
                        }
                    }
                    @{
                        Id = 'RAC.10'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingMbx'
                        )
                        Note = 'Outside messages processed and everyone books'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Open to outsiders'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'OpenToOutsiders'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAC.11'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingBookingFolderMbx'
                        )
                        Note = 'The calendar keeps the subject and the default permission shows it'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Subject readable by everyone'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'SubjectOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RAC.12'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomBookingFullAccessMbx'
                        )
                        Note = 'The Full Access feed has not read them'
                        Source = 'Room_Booking'
                        Span = 3
                        Title = 'Mailboxes where full access was not read'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Booking'
                            Where = @(
                                @{
                                    Column = 'FullAccessRead'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Category = 'AccessState'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RAC.13'
                        Kind = 'Chart'
                        Note = 'One bar per state of access.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 4
                        Title = 'Access to the mailbox'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Room_Booking'
                    }
                    @{
                        Category = 'HolderKind'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RAC.14'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomFullAccessFullAccessMbxUsers'
                        )
                        Note = 'The kind of holder as the engine reads it.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Entries'
                            }
                        )
                        Source = 'Room_FullAccess'
                        Span = 4
                        Title = 'Who holds full access'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Entries'
                            }
                        )
                        View = 'Room_FullAccess'
                    }
                    @{
                        Category = 'DefaultLevel'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RAC.15'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomCalendarAccessFolderMbx'
                        )
                        Note = 'The level of the default entry on the calendar folder.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Room_CalendarAccess'
                        Span = 4
                        Title = 'What everyone sees of the calendar'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Room_CalendarAccess'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'AccessState'
                                Header = 'Access'
                            }
                            @{
                                Column = 'FullAccessEntries'
                                Format = 'whole'
                                Header = 'Full access entries'
                            }
                            @{
                                Column = 'DelegateCount'
                                Format = 'whole'
                                Header = 'Calendar delegates'
                            }
                            @{
                                Column = 'SendAsEntries'
                                Format = 'whole'
                                Header = 'Send As entries'
                            }
                            @{
                                Column = 'Outsiders'
                                Header = 'Outside messages'
                            }
                            @{
                                Column = 'DefaultCalendarLevel'
                                Header = 'Default calendar shows'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'RAC.16'
                        Kind = 'Table'
                        Note = 'Every room and equipment mailbox. The room opens its file.'
                        Sort = @(
                            @{
                                Column = 'AccessState'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 12
                        Title = 'Rooms and their access'
                        View = 'Room_Booking'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'RoomKey'
                                Header = 'Room (mailbox address)'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Header = 'Holder'
                            }
                            @{
                                Column = 'RightsWords'
                                Header = 'Rights'
                            }
                            @{
                                Column = 'HolderKind'
                                Header = 'Kind of holder'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'L'
                        Id = 'RAC.17'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomFullAccessFullAccessMbxUsers'
                        )
                        Note = 'The holder as Exchange writes it. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'RoomKey'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Trustee'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_FullAccess'
                        Span = 6
                        Title = 'Holders of full access'
                        View = 'Room_FullAccess'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'RoomKey'
                                Header = 'Room (mailbox address)'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Header = 'Holder'
                            }
                            @{
                                Column = 'RightsWords'
                                Header = 'Rights'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'L'
                        Id = 'RAC.18'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomSendAsMbxSendAs'
                        )
                        Note = 'The holder as Exchange writes it. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'RoomKey'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Trustee'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_SendAs'
                        Span = 6
                        Title = 'Who may send as a room'
                        View = 'Room_SendAs'
                    }
                )
            )
            Topic = 'access'
            WaitsForViews = @(
                'Mailbox_AccessChange'
            )
        }
        @{
            Filters = @(
                'Site'
                'Country'
            )
            Name = 'Licences'
            Question = 'What licences the rooms hold, and what they cost'
            Rows = @(
                , @(
                    @{
                        Id = 'RLI.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'licences'
                    }
                )
                , @(
                    @{
                        Id = 'RLI.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The licences held by the accounts of the rooms and the equipment. A room needs no user licence for booking; a room device needs a room licence. The outcome of each seat is the engine rule, not a judgement of the page; a disabled account on a room is normal. Money is the price table of the licences report, in its currency, and is shown only while a usable price exists. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RLI.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeats'
                        )
                        Note = 'One row per licence held by a room or equipment account'
                        Source = 'Room_LicenceSeat'
                        Span = 6
                        Title = 'Seats on room accounts'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceSeat'
                        }
                    }
                    @{
                        Id = 'RLI.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkus'
                        )
                        Note = 'Distinct mailboxes with an oversized seat'
                        Source = @(
                            'Room_LicenceSeat'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'licences'
                        Title = 'Rooms holding a user licence'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'RoomKey'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'Outcome'
                                    Op = 'eq'
                                    Value = 'Oversized'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RLI.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeats'
                        )
                        Note = 'Distinct mailboxes with at least one seat'
                        Source = 'Room_LicenceSeat'
                        Span = 6
                        Title = 'Accounts holding a licence'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'RoomKey'
                            View = 'Room_LicenceSeat'
                        }
                    }
                    @{
                        Id = 'RLI.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkus'
                        )
                        Note = 'Licences made for rooms and shared devices'
                        Source = 'Room_LicenceSeat'
                        Span = 6
                        Title = 'Room licences'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'Class'
                                    Op = 'eq'
                                    Value = 'Room licence'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RLI.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkus'
                        )
                        Note = 'A user licence on a room account'
                        Source = 'Room_LicenceSeat'
                        Span = 3
                        Title = 'Oversized seats'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'Outcome'
                                    Op = 'eq'
                                    Value = 'Oversized'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLI.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkusUsers'
                        )
                        Note = 'Dead: cannot be used; paid and does nothing'
                        Source = 'Room_LicenceSeat'
                        Span = 3
                        Title = 'Dead seats'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'Outcome'
                                    Op = 'eq'
                                    Value = 'Dead'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLI.7'
                        Kind = 'Tile'
                        Needs = @(
                            'Devices'
                            'RestsRoomLicenceSeatMbxSeats'
                        )
                        Note = 'A room licence on a room with a device that shows no booking'
                        Source = @(
                            'Room_LicenceSeat'
                            'Room_RuleState'
                        )
                        Span = 3
                        Title = 'Merely entitled seats'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'Outcome'
                                    Op = 'eq'
                                    Value = 'Merely entitled'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLI.8'
                        Kind = 'Tile'
                        Needs = @(
                            'Devices'
                            'RestsRoomLicenceSeatMbxSeats'
                        )
                        Note = 'A room licence on a room with a device that is booked'
                        Source = @(
                            'Room_LicenceSeat'
                            'Room_RuleState'
                        )
                        Span = 3
                        Title = 'Justified seats'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'Outcome'
                                    Op = 'eq'
                                    Value = 'Justified'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RLI.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkusUsers'
                        )
                        Note = 'What the data does not tell, for example devices not collected'
                        Source = 'Room_LicenceSeat'
                        Span = 3
                        Title = 'Seats that cannot be judged'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'Outcome'
                                    Op = 'eq'
                                    Value = 'Cannot judge'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLI.10'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkusUsers'
                        )
                        Note = 'Not priced in the price table, so no money is counted for them'
                        Source = 'Room_LicenceSeat'
                        Span = 3
                        Title = 'Seats with no price'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'YearlyPrice'
                                    Op = 'empty'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLI.11'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceNeedMbxSeatsSkus'
                        )
                        Note = 'Rooms without a room licence; devices are not collected'
                        Source = 'Room_LicenceNeed'
                        Span = 3
                        Title = 'Unmet needs that cannot be judged'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceNeed'
                        }
                    }
                    @{
                        Id = 'RLI.12'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceCostMbxScheduleSeatsSkus'
                        )
                        Note = 'Judged, and no booking in the window'
                        Source = 'Room_LicenceCost'
                        Span = 3
                        Title = 'Rooms licensed and never booked'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceCost'
                            Where = @(
                                @{
                                    Column = 'NeverBooked'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RLI.13'
                        Kind = 'Tile'
                        Needs = @(
                            'PriceList'
                            'RestsRoomLicenceSeatMbxSeatsSkusUsers'
                        )
                        NoteColumn = @{
                            Column = 'MoneyNote'
                            View = 'Room_PackStatus'
                        }
                        Source = @(
                            'Room_LicenceSeat'
                            'Room_PackStatus'
                        )
                        Span = 4
                        Title = 'Licence cost per year'
                        Value = @{
                            Agg = 'sum'
                            Column = 'YearlyPrice'
                            Format = 'whole'
                            UnitFrom = 'Currency'
                            View = 'Room_LicenceSeat'
                        }
                    }
                    @{
                        Id = 'RLI.14'
                        Kind = 'Tile'
                        Needs = @(
                            'PriceList'
                            'RestsRoomLicenceSeatMbxSeatsSkusUsers'
                        )
                        NoteColumn = @{
                            Column = 'MoneyNote'
                            View = 'Room_PackStatus'
                        }
                        Source = @(
                            'Room_LicenceSeat'
                            'Room_PackStatus'
                        )
                        Span = 4
                        Title = 'Saving if the dead seats were released'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Saving'
                            Format = 'whole'
                            UnitFrom = 'Currency'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'Outcome'
                                    Op = 'eq'
                                    Value = 'Dead'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RLI.15'
                        Kind = 'Tile'
                        Needs = @(
                            'PriceList'
                            'RestsRoomLicenceSeatMbxSeats'
                        )
                        NoteColumn = @{
                            Column = 'MoneyNote'
                            View = 'Room_PackStatus'
                        }
                        Source = @(
                            'Room_LicenceSeat'
                            'Room_PackStatus'
                        )
                        Span = 4
                        Title = 'Saving on oversized seats'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Saving'
                            Format = 'whole'
                            UnitFrom = 'Currency'
                            View = 'Room_LicenceSeat'
                            Where = @(
                                @{
                                    Column = 'Outcome'
                                    Op = 'eq'
                                    Value = 'Oversized'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RLI.16'
                        Kind = 'Tile'
                        Needs = @(
                            'PriceList'
                            'RestsRoomLicenceCostMbxScheduleSeatsSkus'
                        )
                        NoteColumn = @{
                            Column = 'MoneyNote'
                            View = 'Room_PackStatus'
                        }
                        Source = @(
                            'Room_LicenceCost'
                            'Room_PackStatus'
                        )
                        Span = 6
                        Title = 'Cost of licensed rooms never booked'
                        Value = @{
                            Agg = 'sum'
                            Column = 'CostNeverBooked'
                            Format = 'whole'
                            UnitFrom = 'Currency'
                            View = 'Room_LicenceCost'
                        }
                    }
                    @{
                        Id = 'RLI.17'
                        Kind = 'Tile'
                        Needs = @(
                            'PriceList'
                            'RestsRoomLicenceCostMbxSeatsSkus'
                        )
                        NoteColumn = @{
                            Column = 'MoneyNote'
                            View = 'Room_PackStatus'
                        }
                        Source = @(
                            'Room_LicenceCost'
                            'Room_PackStatus'
                        )
                        Span = 6
                        Title = 'Highest licence cost of one room'
                        Value = @{
                            Agg = 'max'
                            Column = 'YearlyCost'
                            Format = 'whole'
                            UnitFrom = 'Currency'
                            View = 'Room_LicenceCost'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'SkuPartNumber'
                        Form = 'stacked'
                        Height = 'M'
                        Id = 'RLI.18'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkusUsers'
                        )
                        Note = 'One bar per licence, split by what the engine finds.'
                        Series = 'OutcomeLabel'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Seats'
                            }
                        )
                        Source = 'Room_LicenceSeat'
                        Span = 6
                        Title = 'Seats by licence and outcome'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Seats'
                            }
                        )
                        View = 'Room_LicenceSeat'
                    }
                    @{
                        Category = 'AssignmentKind'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RLI.19'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeats'
                        )
                        Note = 'Direct or through a licensing group.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Seats'
                            }
                        )
                        Source = 'Room_LicenceSeat'
                        Span = 6
                        Title = 'Seats by how they are assigned'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Seats'
                            }
                        )
                        View = 'Room_LicenceSeat'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'RoomName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'SkuPartNumber'
                                Header = 'Licence'
                            }
                            @{
                                Column = 'Class'
                                Header = 'Class'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Tier'
                            }
                            @{
                                Column = 'AssignmentKind'
                                Header = 'Assigned'
                            }
                            @{
                                Column = 'OutcomeLabel'
                                Header = 'Outcome'
                            }
                            @{
                                Column = 'Reason'
                                Header = 'Why'
                            }
                            @{
                                Column = 'Check'
                                Header = 'Check'
                            }
                            @{
                                Column = 'YearlyPrice'
                                Format = 'whole'
                                Header = 'Price per year'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'Currency'
                                Header = 'Currency'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'Saving'
                                Format = 'whole'
                                Header = 'Saving'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'SavingNote'
                                Header = 'About the saving'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'RLI.20'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkusUsers'
                        )
                        Note = 'One row per licence. The price is empty without a usable price; a seat that cannot be judged carries no money. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Precedence'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RoomName'
                                Order = 'asc'
                            }
                        )
                        Source = @(
                            'Room_LicenceSeat'
                            'Room_PackStatus'
                        )
                        Span = 12
                        Title = 'Seats on room accounts'
                        View = 'Room_LicenceSeat'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'RoomName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'YearlyCost'
                                Format = 'whole'
                                Header = 'Cost per year'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'Currency'
                                Header = 'Currency'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'PricedSeats'
                                Format = 'whole'
                                Header = 'Priced'
                            }
                            @{
                                Column = 'UnpricedSeats'
                                Format = 'whole'
                                Header = 'No price'
                            }
                            @{
                                Column = 'WindowDays'
                                Format = 'whole'
                                Header = 'Window, days'
                            }
                            @{
                                Column = 'BookedHours'
                                Format = 'one'
                                Header = 'Booked hours'
                            }
                            @{
                                Column = 'CostPerBookedHour'
                                Format = 'one'
                                Header = 'Per booked hour'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'NeverBooked'
                                Format = 'whole'
                                Header = 'Never booked'
                            }
                            @{
                                Column = 'CostNeverBooked'
                                Format = 'whole'
                                Header = 'Cost, never booked'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'L'
                        Id = 'RLI.21'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomLicenceCostMbxPlacesScheduleSeatsSkus'
                        )
                        Note = 'What holding the licences costs, one row per room and currency; a cost, not a judgement. Priced and No price are seats. Never booked: one is yes. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'RoomName'
                                Order = 'asc'
                            }
                        )
                        Source = @(
                            'Room_LicenceCost'
                            'Room_PackStatus'
                        )
                        Span = 12
                        Title = 'Cost per room'
                        View = 'Room_LicenceCost'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'RoomName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Need'
                                Header = 'Need'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'Reason'
                                Header = 'Why'
                            }
                            @{
                                Column = 'Check'
                                Header = 'Check'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Country'
                                Header = 'Country'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'M'
                        Id = 'RLI.22'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomLicenceNeedMbxPlacesSeatsSkus'
                        )
                        Note = 'Rooms without a room licence. Until Teams Rooms devices are collected no room can be said to need one, so every row cannot be judged. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'RoomName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_LicenceNeed'
                        Span = 12
                        Title = 'Unmet needs'
                        View = 'Room_LicenceNeed'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'SkuPartNumber'
                                Header = 'Licence'
                            }
                            @{
                                Column = 'Class'
                                Header = 'Class'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Tier'
                            }
                            @{
                                Column = 'Rooms'
                                Format = 'whole'
                                Header = 'Rooms'
                            }
                            @{
                                Column = 'Seats'
                                Format = 'whole'
                                Header = 'Seats'
                            }
                            @{
                                Column = 'Dead'
                                Format = 'whole'
                                Header = 'Dead'
                            }
                            @{
                                Column = 'Oversized'
                                Format = 'whole'
                                Header = 'Oversized'
                            }
                            @{
                                Column = 'MerelyEntitled'
                                Format = 'whole'
                                Header = 'Merely entitled'
                            }
                            @{
                                Column = 'Justified'
                                Format = 'whole'
                                Header = 'Justified'
                            }
                            @{
                                Column = 'CannotJudge'
                                Format = 'whole'
                                Header = 'Cannot be judged'
                            }
                            @{
                                Column = 'YearlyPrice'
                                Format = 'whole'
                                Header = 'Price per year'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'Currency'
                                Header = 'Currency'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'YearlyCost'
                                Format = 'whole'
                                Header = 'Cost per year'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                        )
                        Height = 'M'
                        Id = 'RLI.23'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomLicenceSummaryMbxSeatsSkusUsers'
                        )
                        Note = 'One row for each licence held by a room or equipment account, with the seats by outcome. Money only from the price table, with its currency.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Seats'
                                Order = 'desc'
                            }
                            @{
                                Column = 'SkuPartNumber'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_LicenceSummary'
                        Span = 12
                        Title = 'Each licence on room accounts, with what it costs'
                        View = 'Room_LicenceSummary'
                    }
                )
            )
            Topic = 'licences'
        }
        @{
            Filters = @()
            Name = 'Use'
            Question = 'How much the rooms are booked'
            Rows = @(
                , @(
                    @{
                        Id = 'RUS.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'use'
                    }
                )
                , @(
                    @{
                        Id = 'RUS.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'How much each room is booked inside its working hours over the free/busy window of the feed. Counts of booked hours only: no meeting subject, no organiser and no attendee is read or shown. The window and the days of use are measured against the data date of the free/busy feed, never against the clock. A room is judged only after enough days of data; the bands and limits are settings. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RUS.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'Room mailboxes in the use list'
                        Source = 'Room_Utilisation'
                        Span = 3
                        Title = 'Rooms'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                        }
                    }
                    @{
                        Id = 'RUS.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomCounterMbxPlacesSchedule'
                        )
                        Note = 'All rooms with data, over the window'
                        Source = 'Room_Counter'
                        Span = 3
                        Title = 'Booked share of working hours, percent'
                        Value = @{
                            Agg = 'max'
                            Column = 'BookedPercent'
                            Format = 'percent'
                            View = 'Room_Counter'
                        }
                    }
                    @{
                        Id = 'RUS.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomCounterMbxSchedule'
                        )
                        Note = 'The longest free/busy window of a room'
                        Source = 'Room_Counter'
                        Span = 3
                        Title = 'Window, days'
                        Value = @{
                            Agg = 'max'
                            Column = 'WindowDays'
                            Format = 'whole'
                            View = 'Room_Counter'
                        }
                    }
                    @{
                        Id = 'RUS.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'The free/busy feed returned days for the room'
                        Source = 'Room_Utilisation'
                        Span = 3
                        Title = 'Rooms with data'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                            Where = @(
                                @{
                                    Column = 'DaysWithData'
                                    Op = 'gt'
                                    Value = 0
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RUS.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'Part of the rooms'
                        Source = 'Room_Utilisation'
                        Span = 3
                        Title = 'Never booked'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                            Where = @(
                                @{
                                    Column = 'Band'
                                    Op = 'eq'
                                    Value = 'Never booked'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RUS.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'Part of the rooms; under the low limit'
                        Source = 'Room_Utilisation'
                        Span = 3
                        Title = 'Low use'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                            Where = @(
                                @{
                                    Column = 'Band'
                                    Op = 'eq'
                                    Value = 'Low'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RUS.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'Part of the rooms'
                        Source = 'Room_Utilisation'
                        Span = 3
                        Title = 'Medium use'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                            Where = @(
                                @{
                                    Column = 'Band'
                                    Op = 'eq'
                                    Value = 'Medium'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RUS.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'Part of the rooms; from the high limit'
                        Source = 'Room_Utilisation'
                        Span = 3
                        Title = 'High use'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                            Where = @(
                                @{
                                    Column = 'Band'
                                    Op = 'eq'
                                    Value = 'High'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RUS.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'Part of the rooms; days exist but too few to judge'
                        Source = 'Room_Utilisation'
                        Span = 6
                        Title = 'Too little data'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                            Where = @(
                                @{
                                    Column = 'Band'
                                    Op = 'eq'
                                    Value = 'Too little data'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RUS.10'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'Part of the rooms; no day of the room in the feed'
                        Source = 'Room_Utilisation'
                        Span = 6
                        Title = 'No data'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                            Where = @(
                                @{
                                    Column = 'Band'
                                    Op = 'eq'
                                    Value = 'No data'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RUS.11'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'No busy slot in the whole window'
                        Source = @(
                            'Room_Utilisation'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'use'
                        Title = 'Rooms never booked'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                            Where = @(
                                @{
                                    Column = 'UtilStatus'
                                    Op = 'eq'
                                    Value = 'Never booked'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RUS.12'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxPlacesSchedule'
                        )
                        Note = 'The week is the default week or the time zone is not in the table'
                        Source = 'Room_Utilisation'
                        Span = 6
                        Title = 'Working week not known'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Utilisation'
                            Where = @(
                                @{
                                    Column = 'WeekUnknown'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Day'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RUS.13'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomUsageByDayMbxPlacesSchedule'
                        )
                        Note = 'One point per day of the window, working days only; all rooms with data.'
                        ShowSentence = $true
                        Source = 'Room_UsageByDay'
                        Span = 6
                        Title = 'Booked share per day'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'BookedPercent'
                                Format = 'percent'
                                Label = 'Booked share, percent'
                            }
                        )
                        View = 'Room_UsageByDay'
                    }
                    @{
                        Category = 'LoadedUtc'
                        Form = 'line'
                        Height = 'M'
                        Id = 'RUS.14'
                        Kind = 'Chart'
                        Note = 'One point per stored load; windows overlap, so a change shows a few days late. All hours of all days.'
                        Source = 'Room_UtilHistory'
                        Span = 6
                        Title = 'Booked share per stored load'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'BusyAllHoursPercent'
                                Format = 'percent'
                                Label = 'All hours busy, percent'
                            }
                        )
                        View = 'Room_UtilHistory'
                    }
                )
                , @(
                    @{
                        Category = 'WeekdayName'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RUS.15'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomUsageByWeekdayMbxPlacesSchedule'
                        )
                        Note = 'Working hours of rooms with data.'
                        ShowSentence = $true
                        Source = 'Room_UsageByWeekday'
                        Span = 4
                        Title = 'Booked share per weekday'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'BookedPercent'
                                Format = 'percent'
                                Label = 'Booked share, percent'
                            }
                        )
                        View = 'Room_UsageByWeekday'
                    }
                    @{
                        Basis = @(
                            'Room_DayUsage'
                        )
                        Category = 'Building'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RUS.16'
                        Kind = 'Chart'
                        Note = 'The Places building of the room.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Booked share, percent'
                            }
                        )
                        Source = 'Room_UsageByBuilding'
                        Span = 4
                        Title = 'Booked share per site'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'BookedPercent'
                                Format = 'percent'
                                Label = 'Booked share, percent'
                            }
                        )
                        View = 'Room_UsageByBuilding'
                    }
                    @{
                        Basis = @(
                            'Room_DayUsage'
                        )
                        Category = 'CapacityBand'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RUS.17'
                        Kind = 'Chart'
                        Note = 'Small, medium and large rooms; the bands are settings.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Booked share, percent'
                            }
                        )
                        Source = 'Room_UsageByBand'
                        Span = 4
                        Title = 'Booked share by capacity band'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'BookedPercent'
                                Format = 'percent'
                                Label = 'Booked share, percent'
                            }
                        )
                        View = 'Room_UsageByBand'
                    }
                )
                , @(
                    @{
                        Category = 'Band'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RUS.18'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'One bar per band.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Rooms'
                            }
                        )
                        Source = 'Room_Utilisation'
                        Span = 6
                        Title = 'Rooms by use band'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Rooms'
                            }
                        )
                        View = 'Room_Utilisation'
                    }
                    @{
                        Category = 'WeekSource'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RUS.19'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomUtilisationMbxPlacesSchedule'
                        )
                        Note = 'The room''s own setting, the customer''s week for the country, or the default week.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Rooms'
                            }
                        )
                        Source = 'Room_Utilisation'
                        Span = 6
                        Title = 'Where the working week comes from'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Rooms'
                            }
                        )
                        View = 'Room_Utilisation'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Building'
                                Header = 'Building'
                            }
                            @{
                                Column = 'Capacity'
                                Format = 'whole'
                                Header = 'Seats'
                            }
                            @{
                                Column = 'Band'
                                Header = 'Band'
                            }
                            @{
                                Bar = @{
                                    Column = 'BookedPercent'
                                    Of = 100
                                }
                                Header = 'Booked'
                            }
                            @{
                                Column = 'BookedPercent'
                                Format = 'percent'
                                Header = 'Booked, percent'
                            }
                            @{
                                Column = 'BusyHoursPerWorkday'
                                Format = 'one'
                                Header = 'Busy hours a day'
                            }
                            @{
                                Column = 'DaysWithData'
                                Format = 'whole'
                                Header = 'Days of data'
                            }
                            @{
                                Column = 'LastBookedDay'
                                Format = 'date'
                                Header = 'Last booked day'
                            }
                            @{
                                Column = 'DaysSinceBooked'
                                Format = 'whole'
                                Header = 'Days since'
                            }
                            @{
                                Column = 'WeekSource'
                                Header = 'Week from'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'RUS.20'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomUtilisationMbxPlacesScheduleUsers'
                        )
                        Note = 'Over the free/busy window. Days since is the days since the last booked day, counted to the data date of the feed. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'BookedPercent'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Utilisation'
                        Span = 12
                        Title = 'Rooms, least booked first'
                        View = 'Room_Utilisation'
                    }
                )
            )
            Topic = 'use'
            WaitsForViews = @(
                'Room_DayUsage'
            )
        }
        @{
            Filters = @()
            Name = 'Demand'
            Question = 'When the rooms of a site are busy together'
            RailHint = 'Reads the free/busy window by site; no status topic of its own'
            Rows = @(
                , @(
                    @{
                        Id = 'RDM.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'How many of the rooms of a site are busy at the same moment, over the free/busy window. A peak figure needs enough rooms with data at the site; below that the engine says so. Counts of busy rooms only; no booking is read. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RDM.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomDemandSiteMbxPlacesSchedule'
                        )
                        Note = 'Sites with rooms in the free/busy feed'
                        Source = 'Room_DemandSite'
                        Span = 3
                        Title = 'Sites'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_DemandSite'
                        }
                    }
                    @{
                        Id = 'RDM.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomDemandSiteMbxPlacesSchedule'
                        )
                        Note = 'Enough rooms with data'
                        Source = 'Room_DemandSite'
                        Span = 3
                        Title = 'Sites with a peak figure'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_DemandSite'
                            Where = @(
                                @{
                                    Column = 'PeakBusyPercent'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RDM.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomDemandSiteMbxPlacesSchedule'
                        )
                        Note = 'Of the rooms of one site, on any day'
                        Source = 'Room_DemandSite'
                        Span = 3
                        Title = 'Highest share busy at once, percent'
                        Value = @{
                            Agg = 'max'
                            Column = 'PeakBusyPercent'
                            Format = 'percent'
                            View = 'Room_DemandSite'
                        }
                    }
                    @{
                        Id = 'RDM.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomDemandSiteMbxPlacesSchedule'
                        )
                        Note = 'The largest figure of a site'
                        Source = 'Room_DemandSite'
                        Span = 3
                        Title = 'Hours a week with no room free'
                        Value = @{
                            Agg = 'max'
                            Column = 'FullHoursPerWeek'
                            Format = 'one'
                            View = 'Room_DemandSite'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Site'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RDM.5'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomDemandSiteMbxPlacesScheduleUsers'
                        )
                        Note = 'Sites without a peak figure have no bar.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Peak, percent'
                            }
                        )
                        Source = 'Room_DemandSite'
                        Span = 6
                        Title = 'Highest share of rooms busy at once, by site'
                        Values = @(
                            @{
                                Agg = 'max'
                                Column = 'PeakBusyPercent'
                                Format = 'percent'
                                Label = 'Peak, percent'
                            }
                        )
                        View = 'Room_DemandSite'
                    }
                    @{
                        Category = 'SlotStart'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'RDM.6'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomDemandSlotMbxPlacesSchedule'
                        )
                        Note = 'The highest share of the rooms of any site busy at the same moment, by half hour of the local day.'
                        ShowSentence = $true
                        Source = 'Room_DemandSlot'
                        Span = 6
                        Title = 'Highest share busy at once, by half hour'
                        Values = @(
                            @{
                                Agg = 'max'
                                Column = 'BusyPercentPeak'
                                Format = 'percent'
                                Label = 'Peak, percent'
                            }
                        )
                        View = 'Room_DemandSlot'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Rooms'
                                Format = 'whole'
                                Header = 'Rooms'
                            }
                            @{
                                Column = 'RoomsWithData'
                                Format = 'whole'
                                Header = 'Rooms with data'
                            }
                            @{
                                Column = 'WindowDays'
                                Format = 'whole'
                                Header = 'Window, days'
                            }
                            @{
                                Column = 'PeakBusyPercent'
                                Format = 'percent'
                                Header = 'Highest share busy, percent'
                            }
                            @{
                                Column = 'PeakWeekdayName'
                                Header = 'Day of the peak'
                            }
                            @{
                                Column = 'PeakSlotStart'
                                Header = 'Half hour of the peak'
                            }
                            @{
                                Column = 'FullHoursPerWeek'
                                Format = 'one'
                                Header = 'Hours a week with no room free'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                        )
                        Height = 'L'
                        Id = 'RDM.7'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomDemandSiteMbxPlacesScheduleUsers'
                        )
                        Note = 'One row per site. The setting says how many rooms a site needs, and what share counts as full.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'PeakBusyPercent'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Site'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_DemandSite'
                        Span = 12
                        Title = 'Sites'
                        View = 'Room_DemandSite'
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @()
            Name = 'Duplicates'
            Question = 'Which rooms may be the same room, and which show no sign of use'
            Rows = @(
                , @(
                    @{
                        Id = 'RDU.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'duplicates'
                    }
                )
                , @(
                    @{
                        Id = 'RDU.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Rooms of one site and floor whose names are nearly the same, and the signs of a room nobody uses. A possible duplicate is a candidate for a person to look at, never certain and never merged. Hidden, in no room list, or never booked are signs, not proof. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RDU.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomDuplicateMbxPlaces'
                        )
                        Note = 'Two rooms of the same site and floor with near-identical names'
                        Source = @(
                            'Room_Duplicate'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'duplicates'
                        Title = 'Possible duplicate pairs'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Duplicate'
                        }
                    }
                    @{
                        Basis = @(
                            'Room_Action'
                        )
                        Id = 'RDU.2'
                        Kind = 'Tile'
                        Note = 'The mailbox does not show in the address book'
                        Source = 'Room_Cleanup'
                        Span = 6
                        Title = 'Hidden from the address lists'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Cleanup'
                            Where = @(
                                @{
                                    Column = 'Hidden'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RDU.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomCleanupBookingFolderFullAccessMbxPlacesScheduleSeatsSendAs'
                        )
                        Note = 'Hidden from the lists and holding a licence'
                        Source = 'Room_Cleanup'
                        Span = 6
                        Title = 'Hidden and licensed'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Cleanup'
                            Where = @(
                                @{
                                    Column = 'HiddenLicensed'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RDU.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomCleanupBookingFolderFullAccessMbxPlacesScheduleSeatsSendAs'
                        )
                        Note = 'Counted only where a room list exists'
                        Source = 'Room_Cleanup'
                        Span = 6
                        Title = 'In no room list'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Cleanup'
                            Where = @(
                                @{
                                    Column = 'NotInRoomList'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RDU.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomCleanupBookingFolderFullAccessMbxPlacesScheduleSeatsSendAs'
                        )
                        Note = 'Judged, and no busy slot'
                        Source = 'Room_Cleanup'
                        Span = 3
                        Title = 'Never booked in the window'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Cleanup'
                            Where = @(
                                @{
                                    Column = 'NeverBooked'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RDU.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomCleanupBookingFolderFullAccessMbxPlacesScheduleSeatsSendAs'
                        )
                        Note = 'A licence on a room that shows no booking'
                        Source = 'Room_Cleanup'
                        Span = 3
                        Title = 'Licensed and never booked'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Cleanup'
                            Where = @(
                                @{
                                    Column = 'LicensedNeverBooked'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RDU.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomCleanupBookingFolderFullAccessMbxPlacesScheduleSeatsSendAs'
                        )
                        Note = 'No booking in as many days as the setting says'
                        Source = 'Room_Cleanup'
                        Span = 3
                        Title = 'Unused for the whole setting'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Cleanup'
                            Where = @(
                                @{
                                    Column = 'Unused'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RDU.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomCleanupBookingFolderFullAccessMbxPlacesScheduleSeatsSendAs'
                        )
                        Note = 'At least one of the signs below'
                        Source = 'Room_Cleanup'
                        Span = 3
                        Title = 'Rooms with a sign'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Cleanup'
                            Where = @(
                                @{
                                    Any = @(
                                        @{
                                            Column = 'HiddenLicensed'
                                            Op = 'eq'
                                            Value = 1
                                        }
                                        @{
                                            Column = 'NotInRoomList'
                                            Op = 'eq'
                                            Value = 1
                                        }
                                        @{
                                            Column = 'NeverBooked'
                                            Op = 'eq'
                                            Value = 1
                                        }
                                        @{
                                            Column = 'Unused'
                                            Op = 'eq'
                                            Value = 1
                                        }
                                        @{
                                            Column = 'LicensedNeverBooked'
                                            Op = 'eq'
                                            Value = 1
                                        }
                                    )
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'RoomA'
                                Header = 'Room'
                            }
                            @{
                                Column = 'RoomB'
                                Header = 'Other room'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Floor'
                                Header = 'Floor'
                            }
                            @{
                                Column = 'SimilarityPercent'
                                Format = 'percent'
                                Header = 'Name likeness, percent'
                            }
                            @{
                                Column = 'SameCapacity'
                                Format = 'whole'
                                Header = 'Same capacity'
                            }
                            @{
                                Column = 'BusyShareA'
                                Format = 'percent'
                                Header = 'Busy, percent'
                            }
                            @{
                                Column = 'BusyShareB'
                                Format = 'percent'
                                Header = 'Other busy, percent'
                            }
                            @{
                                Column = 'LicenceA'
                                Header = 'Licence'
                            }
                            @{
                                Column = 'LicenceB'
                                Header = 'Other licence'
                            }
                            @{
                                Column = 'Certainty'
                                Header = 'Certainty'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKeyA'
                            Page = 'Room file'
                        }
                        Height = 'M'
                        Id = 'RDU.9'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomDuplicateMbxPlacesScheduleSeats'
                        )
                        Note = 'Same capacity: one is yes, zero is no. Busy and Licence are the first room, Other busy and Other licence the other room. The first room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'SimilarityPercent'
                                Order = 'desc'
                            }
                            @{
                                Column = 'RoomA'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Duplicate'
                        Span = 12
                        Title = 'Possible duplicate pairs'
                        View = 'Room_Duplicate'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'AgeDays'
                                Format = 'whole'
                                Header = 'Age, days'
                            }
                            @{
                                Column = 'Hidden'
                                Format = 'whole'
                                Header = 'Hidden'
                            }
                            @{
                                Column = 'HiddenLicensed'
                                Format = 'whole'
                                Header = 'Hidden and licensed'
                            }
                            @{
                                Column = 'NotInRoomList'
                                Format = 'whole'
                                Header = 'In no room list'
                            }
                            @{
                                Column = 'NeverBooked'
                                Format = 'whole'
                                Header = 'Never booked'
                            }
                            @{
                                Column = 'Unused'
                                Format = 'whole'
                                Header = 'Unused'
                            }
                            @{
                                Column = 'LicensedNeverBooked'
                                Format = 'whole'
                                Header = 'Licensed and never booked'
                            }
                            @{
                                Column = 'LicenceOutcomeLabel'
                                Header = 'Licence'
                            }
                            @{
                                Column = 'Band'
                                Header = 'Use'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'L'
                        Id = 'RDU.10'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomCleanupBookingFolderFullAccessMbxPlacesScheduleSeatsSendAsSkusUsers'
                        )
                        Note = 'One is yes, zero is no, empty is not known. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Cleanup'
                        Span = 12
                        Title = 'Rooms with a sign of no use'
                        View = 'Room_Cleanup'
                        Where = @(
                            @{
                                Any = @(
                                    @{
                                        Column = 'HiddenLicensed'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'NotInRoomList'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'NeverBooked'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'Unused'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                    @{
                                        Column = 'LicensedNeverBooked'
                                        Op = 'eq'
                                        Value = 1
                                    }
                                )
                            }
                        )
                    }
                )
            )
            Topic = 'duplicates'
            WaitsForViews = @(
                'Room_Action'
            )
        }
        @{
            Filters = @()
            Name = 'Changes'
            Question = 'What changed between the two newest stored loads'
            Rows = @(
                , @(
                    @{
                        Id = 'RCH.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'changes'
                    }
                )
                , @(
                    @{
                        Id = 'RCH.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'What changed on the object between two stored loads, not who changed it.'
                    }
                )
                , @(
                    @{
                        Id = 'RCH.n2'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Each area compares the two newest complete loads of its own source: rooms and equipment that appeared or disappeared, a location field, a room list, a booking setting, a licence on the account. A source with fewer than two loads, or one stored as a full load, cannot be compared yet and the topic says which.'
                    }
                )
                , @(
                    @{
                        Id = 'RCH.1'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                        )
                        Note = 'Every row of the change list'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'changes'
                        Title = 'Changes since the previous load'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Change'
                        }
                    }
                    @{
                        Id = 'RCH.2'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                            'RestsRoomChangeMbx'
                        )
                        Note = 'Part of the changes'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 6
                        Title = 'Rooms added'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Change'
                            Where = @(
                                @{
                                    Column = 'Area'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'Change'
                                    Op = 'eq'
                                    Value = 'Added'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RCH.3'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                            'RestsRoomChangeMbx'
                        )
                        Note = 'Part of the changes'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 6
                        Title = 'Rooms removed'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Change'
                            Where = @(
                                @{
                                    Column = 'Area'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'Change'
                                    Op = 'eq'
                                    Value = 'Removed'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RCH.4'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                            'RestsRoomChangeMbxPlaces'
                        )
                        Note = 'Part of the changes'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 6
                        Title = 'Location fields changed'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Change'
                            Where = @(
                                @{
                                    Column = 'Area'
                                    Op = 'eq'
                                    Value = 'Location'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RCH.5'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                            'RestsRoomChangeMbxPlaces'
                        )
                        Note = 'Part of the changes'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 3
                        Title = 'Room list joined or left'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Change'
                            Where = @(
                                @{
                                    Column = 'Area'
                                    Op = 'eq'
                                    Value = 'Room list'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RCH.6'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                            'RestsRoomChangeBookingMbx'
                        )
                        Note = 'Part of the changes'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 3
                        Title = 'Booking settings changed'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Change'
                            Where = @(
                                @{
                                    Column = 'Area'
                                    Op = 'eq'
                                    Value = 'Booking'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RCH.7'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                            'RestsRoomChangeMbxSeats'
                        )
                        Note = 'Part of the changes'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 3
                        Title = 'Licences gained'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Change'
                            Where = @(
                                @{
                                    Column = 'Area'
                                    Op = 'eq'
                                    Value = 'Licence'
                                }
                                @{
                                    Column = 'Change'
                                    Op = 'eq'
                                    Value = 'Gained'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RCH.8'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                            'RestsRoomChangeMbxSeats'
                        )
                        Note = 'Part of the changes'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 3
                        Title = 'Licences lost'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Change'
                            Where = @(
                                @{
                                    Column = 'Area'
                                    Op = 'eq'
                                    Value = 'Licence'
                                }
                                @{
                                    Column = 'Change'
                                    Op = 'eq'
                                    Value = 'Lost'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'RCH.9'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                        )
                        Note = 'Distinct rooms and equipment'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 4
                        Title = 'Rooms with a change'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'RoomKey'
                            View = 'Room_Change'
                        }
                    }
                    @{
                        Id = 'RCH.9b'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbx'
                        )
                        Note = 'The mailbox list as stored last'
                        Source = 'Room_Inventory'
                        Span = 4
                        Title = 'Rooms and equipment now'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                        }
                    }
                    @{
                        Id = 'RCH.9c'
                        Kind = 'Tile'
                        Note = 'One point on the chart below for each'
                        Source = 'Room_CounterHistory'
                        Span = 4
                        Title = 'Stored loads of the mailbox list'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_CounterHistory'
                            Where = @(
                                @{
                                    Column = 'Subject'
                                    Op = 'eq'
                                    Value = 'Rooms'
                                }
                                @{
                                    Column = 'Metric'
                                    Op = 'eq'
                                    Value = 'Rooms'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Area'
                        Form = 'stacked'
                        Height = 'M'
                        Id = 'RCH.10'
                        Kind = 'Chart'
                        Needs = @(
                            'Compared'
                        )
                        Note = 'One bar per area, split by the kind of change.'
                        Series = 'Change'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Changes'
                            }
                        )
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 6
                        Title = 'Changes by area and kind'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Changes'
                            }
                        )
                        View = 'Room_Change'
                    }
                    @{
                        Category = 'LoadedUtc'
                        Form = 'line'
                        Height = 'M'
                        Id = 'RCH.11'
                        Kind = 'Chart'
                        Note = 'One point per stored load of the mailbox list.'
                        Series = 'Metric'
                        ShowSentence = $true
                        Source = 'Room_CounterHistory'
                        Span = 6
                        Title = 'Rooms and equipment per stored load'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Value'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Room_CounterHistory'
                        Where = @(
                            @{
                                Column = 'Subject'
                                Op = 'eq'
                                Value = 'Rooms'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Area'
                                Header = 'Area'
                            }
                            @{
                                Column = 'Change'
                                Header = 'Change'
                            }
                            @{
                                Column = 'RoomName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Field'
                                Header = 'Field'
                            }
                            @{
                                Column = 'OldValue'
                                Header = 'Before'
                            }
                            @{
                                Column = 'NewValue'
                                Header = 'After'
                            }
                            @{
                                Column = 'LoadedUtc'
                                Format = 'datetime'
                                Header = 'Stored load (UTC)'
                            }
                            @{
                                Column = 'PreviousLoadedUtc'
                                Format = 'datetime'
                                Header = 'Compared with (UTC)'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'RCH.12'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomChangeBookingMbxPlacesSeatsSkus'
                        )
                        Note = 'What changed on the object between two stored loads, not who changed it. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Area'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RoomName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Change'
                        Span = 12
                        Title = 'What changed'
                        View = 'Room_Change'
                        Where = @(
                            @{
                                Column = 'Area'
                                Op = 'ne'
                                Value = 'Room'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Change'
                                Header = 'Change'
                            }
                            @{
                                Column = 'RoomName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'LoadedUtc'
                                Format = 'datetime'
                                Header = 'Stored load (UTC)'
                            }
                            @{
                                Column = 'PreviousLoadedUtc'
                                Format = 'datetime'
                                Header = 'Compared with (UTC)'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'S'
                        Id = 'RCH.12b'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomChangeMbx'
                        )
                        Note = 'What changed on the object between two stored loads, not who changed it. A removed room has only its address.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Change'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RoomName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Change'
                        Span = 12
                        Title = 'Rooms and equipment added or removed'
                        View = 'Room_Change'
                        Where = @(
                            @{
                                Column = 'Area'
                                Op = 'eq'
                                Value = 'Room'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Subject'
                                Header = 'Subject'
                            }
                            @{
                                Column = 'Loads'
                                Format = 'whole'
                                Header = 'Complete loads or days'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'Sentence'
                                Header = 'What it says'
                            }
                        )
                        Height = 'S'
                        Id = 'RCH.13'
                        Kind = 'Table'
                        Note = 'Below two there is nothing to compare.'
                        Sort = @(
                            @{
                                Column = 'Subject'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_TrendState'
                        Span = 12
                        Title = 'What the stored history supports'
                        View = 'Room_TrendState'
                    }
                )
            )
            Topic = 'changes'
        }
        @{
            Filters = @()
            Name = 'Room lists'
            Question = 'Which room lists exist and which rooms are in them'
            RailHint = 'Reads the room lists of the Places directory; no status topic of its own'
            Rows = @(
                , @(
                    @{
                        Id = 'RRL.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Room lists of the Places directory and the rooms in them. A room in no list cannot be found in the room finder. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'RRL.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomListSummaryMbxPlaces'
                        )
                        Note = 'Lists of the Places directory'
                        Source = 'Room_ListSummary'
                        Span = 3
                        Title = 'Room lists'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_ListSummary'
                        }
                    }
                    @{
                        Id = 'RRL.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomListSummaryMbxPlaces'
                        )
                        Note = 'No room in the list'
                        Source = 'Room_ListSummary'
                        Span = 3
                        Title = 'Empty lists'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_ListSummary'
                            Where = @(
                                @{
                                    Column = 'IsEmpty'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RRL.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomListMembershipMbxPlaces'
                        )
                        Note = 'Distinct room mailboxes that are members'
                        Source = 'Room_ListMembership'
                        Span = 3
                        Title = 'Rooms in a list'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'RoomKey'
                            View = 'Room_ListMembership'
                            Where = @(
                                @{
                                    Column = 'InStore'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'RRL.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomInventoryMbxPlaces'
                        )
                        Note = 'Counted only where a room list exists'
                        Source = 'Room_Inventory'
                        Span = 3
                        Title = 'Rooms in no list'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                                @{
                                    Column = 'NotInRoomList'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'ListName'
                        Form = 'bars'
                        Height = 'S'
                        Id = 'RRL.5'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsRoomListSummaryMbxPlaces'
                        )
                        Note = 'One bar per room list.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Rooms'
                            }
                        )
                        Source = 'Room_ListSummary'
                        Span = 12
                        Title = 'Members per list'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Members'
                                Format = 'whole'
                                Label = 'Rooms'
                            }
                        )
                        View = 'Room_ListSummary'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'ListName'
                                Header = 'List'
                            }
                            @{
                                Column = 'City'
                                Header = 'City'
                            }
                            @{
                                Column = 'Country'
                                Header = 'Country'
                            }
                            @{
                                Column = 'Members'
                                Format = 'whole'
                                Header = 'Rooms in the list'
                            }
                            @{
                                Column = 'MembersInStore'
                                Format = 'whole'
                                Header = 'Of them mailboxes of the store'
                            }
                            @{
                                Column = 'Buildings'
                                Format = 'whole'
                                Header = 'Buildings'
                            }
                            @{
                                Column = 'IsEmpty'
                                Format = 'whole'
                                Header = 'Empty'
                            }
                        )
                        Height = 'S'
                        Id = 'RRL.6'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomListSummaryMbxPlaces'
                        )
                        Note = 'Empty: one is yes, zero is no.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'ListName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_ListSummary'
                        Span = 12
                        Title = 'Room lists'
                        View = 'Room_ListSummary'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'ListName'
                                Header = 'List'
                            }
                            @{
                                Column = 'RoomName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'InStore'
                                Format = 'whole'
                                Header = 'Mailbox in the store'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'M'
                        Id = 'RRL.7'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomListMembershipMbxPlaces'
                        )
                        Note = 'One row per list and room. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'ListName'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RoomName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_ListMembership'
                        Span = 12
                        Title = 'Rooms and their lists'
                        View = 'Room_ListMembership'
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @()
            Name = 'Indicators'
            Question = 'Which rules stand behind the action list, and which settings they use'
            RailHint = 'Reads the rules and settings; no status topic of its own'
            Rows = @(
                , @(
                    @{
                        Id = 'RIN.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The rules behind the open list. On means evaluated and in the list; only observed means evaluated and recorded but not in the list; off means not evaluated. A rule can be on and still not be evaluated while its source is not collected or its setting is not set. The settings are what the customer or the default put in force.'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'RIN.1'
                        Kind = 'Tile'
                        Note = 'Every rule of the pack'
                        Source = 'Room_Rule'
                        Span = 3
                        Title = 'Rules'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Rule'
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.2'
                        Kind = 'Tile'
                        Note = 'In the open list'
                        Source = 'Room_Rule'
                        Span = 3
                        Title = 'Rules that are on'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Rule'
                            Where = @(
                                @{
                                    Column = 'Mode'
                                    Op = 'eq'
                                    Value = 'On'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.3'
                        Kind = 'Tile'
                        Note = 'Recorded, not in the open list'
                        Source = 'Room_Rule'
                        Span = 3
                        Title = 'Rules only observed'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Rule'
                            Where = @(
                                @{
                                    Column = 'Mode'
                                    Op = 'eq'
                                    Value = 'Observe'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.4'
                        Kind = 'Tile'
                        Note = 'Not evaluated'
                        Source = 'Room_Rule'
                        Span = 3
                        Title = 'Rules that are off'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Rule'
                            Where = @(
                                @{
                                    Column = 'Mode'
                                    Op = 'eq'
                                    Value = 'Off'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'RIN.5'
                        Kind = 'Tile'
                        Note = 'The data they need is collected'
                        Source = 'Room_RuleState'
                        Span = 3
                        Title = 'Rules evaluated'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_RuleState'
                            Where = @(
                                @{
                                    Column = 'State'
                                    Op = 'eq'
                                    Value = 'Evaluated'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.6'
                        Kind = 'Tile'
                        Note = 'No rows until the source is collected'
                        Source = 'Room_RuleState'
                        Span = 3
                        Title = 'Rules whose source is not collected'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_RuleState'
                            Where = @(
                                @{
                                    Column = 'State'
                                    Op = 'eq'
                                    Value = 'Not collected'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.7'
                        Kind = 'Tile'
                        Note = 'A pattern or an allowance the customer has not entered'
                        Source = 'Room_RuleState'
                        Span = 3
                        Title = 'Rules whose setting is not set'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_RuleState'
                            Where = @(
                                @{
                                    Column = 'State'
                                    Op = 'eq'
                                    Value = 'Setting not set'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.8'
                        Kind = 'Tile'
                        Note = 'Every rule has a state row'
                        Source = 'Room_RuleState'
                        Span = 3
                        Title = 'Rules listed'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_RuleState'
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'RIN.9'
                        Kind = 'Tile'
                        Note = 'A setting'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'Low use below, percent'
                        Value = @{
                            Agg = 'max'
                            Column = 'LowBelowPercent'
                            Format = 'whole'
                            View = 'Room_Setting'
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.10'
                        Kind = 'Tile'
                        Note = 'A setting'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'High use from, percent'
                        Value = @{
                            Agg = 'max'
                            Column = 'HighFromPercent'
                            Format = 'whole'
                            View = 'Room_Setting'
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.11'
                        Kind = 'Tile'
                        Note = 'A setting'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'Wide booking window, days'
                        Value = @{
                            Agg = 'max'
                            Column = 'WideWindowDays'
                            Format = 'whole'
                            View = 'Room_Setting'
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.12'
                        Kind = 'Tile'
                        Note = 'A setting'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'Long booking, minutes'
                        Value = @{
                            Agg = 'max'
                            Column = 'LongDurationMinutes'
                            Format = 'whole'
                            View = 'Room_Setting'
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'RIN.13'
                        Kind = 'Tile'
                        Note = 'A setting'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'Days of data before a room is judged'
                        Value = @{
                            Agg = 'max'
                            Column = 'UtilMinDays'
                            Format = 'whole'
                            View = 'Room_Setting'
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.14'
                        Kind = 'Tile'
                        Note = 'A setting'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'Unused after, days'
                        Value = @{
                            Agg = 'max'
                            Column = 'UnusedDays'
                            Format = 'whole'
                            View = 'Room_Setting'
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.15'
                        Kind = 'Tile'
                        Note = 'A setting'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'Small rooms up to, seats'
                        Value = @{
                            Agg = 'max'
                            Column = 'CapacitySmallMax'
                            Format = 'whole'
                            View = 'Room_Setting'
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.16'
                        Kind = 'Tile'
                        Note = 'A setting'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'Medium rooms up to, seats'
                        Value = @{
                            Agg = 'max'
                            Column = 'CapacityMediumMax'
                            Format = 'whole'
                            View = 'Room_Setting'
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'RIN.17'
                        Kind = 'Tile'
                        Note = 'A setting for a peak figure'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'Sites need at least, rooms'
                        Value = @{
                            Agg = 'max'
                            Column = 'SiteMinRooms'
                            Format = 'whole'
                            View = 'Room_Setting'
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.18'
                        Kind = 'Tile'
                        Note = 'A setting'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'Name likeness for a pair, percent'
                        Value = @{
                            Agg = 'max'
                            Column = 'DuplicateNameSimilarity'
                            Format = 'whole'
                            View = 'Room_Setting'
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.19'
                        Kind = 'Tile'
                        Note = 'One is set, zero is not set; the rule is not evaluated without it'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'A naming pattern is set'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Setting'
                            Where = @(
                                @{
                                    Column = 'NamePattern'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RIN.20'
                        Kind = 'Tile'
                        Note = 'One is set, zero is not set; the rule is not evaluated without it'
                        Source = 'Room_Setting'
                        Span = 3
                        Title = 'The free room licence allowance is set'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Setting'
                            Where = @(
                                @{
                                    Column = 'BasicAllowance'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Rule'
                            }
                            @{
                                Column = 'Area'
                                Header = 'Area'
                            }
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority now'
                            }
                            @{
                                Column = 'Mode'
                                Header = 'Mode'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'StateReason'
                                Header = 'Why'
                            }
                            @{
                                Column = 'Meaning'
                                Header = 'What it means'
                            }
                        )
                        Height = 'XL'
                        Id = 'RIN.21'
                        Kind = 'Table'
                        Note = 'Priority one is the highest. The mode is On, Observe or Off.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_RuleState'
                        Span = 12
                        Title = 'The rules behind the action list'
                        View = 'Room_RuleState'
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @()
            Name = 'About'
            Question = 'How old the data is, and what the report cannot see'
            Rows = @(
                , @(
                    @{
                        Id = 'RAB.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'data-age'
                    }
                )
                , @(
                    @{
                        Id = 'RAB.0b'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Room_Status'
                        Span = 12
                        Topic = 'setup'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'RAB.1'
                        Kind = 'Tile'
                        Note = 'Sources of this pack whose last load is older than expected'
                        Source = @(
                            'Mgg_PackFreshnessKept'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'data-age'
                        Title = 'Sources not fresh'
                        Value = @{
                            Agg = 'count'
                            View = 'Mgg_PackFreshnessKept'
                            Where = @(
                                @{
                                    Column = 'Pack'
                                    Op = 'eq'
                                    Value = 'rooms'
                                }
                                @{
                                    Column = 'Feed'
                                    Op = 'filled'
                                }
                                @{
                                    Column = 'State'
                                    Op = 'ne'
                                    Value = 'Fresh'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RAB.2'
                        Kind = 'Tile'
                        Note = 'Every source the pack reads'
                        Source = 'Mgg_PackFreshnessKept'
                        Span = 6
                        Title = 'Sources of this pack'
                        Value = @{
                            Agg = 'count'
                            View = 'Mgg_PackFreshnessKept'
                            Where = @(
                                @{
                                    Column = 'Pack'
                                    Op = 'eq'
                                    Value = 'rooms'
                                }
                                @{
                                    Column = 'Feed'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'RAB.3'
                        Kind = 'Tile'
                        Note = 'The day every age of the pack is counted to'
                        Source = 'Room_DataDate'
                        Span = 6
                        Title = 'Data date'
                        Value = @{
                            Agg = 'value'
                            Column = 'AsOfDate'
                            Format = 'text'
                            View = 'Room_DataDate'
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'RAB.4'
                        Kind = 'Tile'
                        Note = 'Customer setup tables of this pack that hold a row'
                        Source = @(
                            'Room_PackStatus'
                            'Room_Status'
                        )
                        Span = 6
                        StateFrom = 'setup'
                        Title = 'Setup tables filled'
                        Value = @{
                            Agg = 'value'
                            Column = 'SetupFilled'
                            Format = 'whole'
                            View = 'Room_PackStatus'
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Columns = @(
                            @{
                                Column = 'Feed'
                                Header = 'Source'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'LastCompleteUtc'
                                Format = 'datetime'
                                Header = 'Last complete (UTC)'
                            }
                            @{
                                Column = 'AgeMinutes'
                                Format = 'whole'
                                Header = 'Age, minutes'
                            }
                            @{
                                Column = 'CadenceMinutes'
                                Format = 'whole'
                                Header = 'Expected every'
                            }
                            @{
                                Column = 'LastLoadStatus'
                                Header = 'Last load'
                            }
                            @{
                                Column = 'StaleItems'
                                Format = 'whole'
                                Header = 'Items out of date'
                            }
                        )
                        Height = 'L'
                        Id = 'RAB.5'
                        Kind = 'Table'
                        Note = 'Times are in UTC; age and the expected interval are in minutes.'
                        Sort = @(
                            @{
                                Column = 'State'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Feed'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mgg_PackFreshnessKept'
                        Span = 12
                        Title = 'Data as of, per source'
                        View = 'Mgg_PackFreshnessKept'
                        Where = @(
                            @{
                                Column = 'Pack'
                                Op = 'eq'
                                Value = 'rooms'
                            }
                            @{
                                Column = 'Feed'
                                Op = 'filled'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Columns = @(
                            @{
                                Column = 'SetupNote'
                                Header = 'What is set up'
                            }
                            @{
                                Column = 'SetupCount'
                                Format = 'whole'
                                Header = 'Setup tables'
                            }
                            @{
                                Column = 'SetupFilled'
                                Format = 'whole'
                                Header = 'Filled'
                            }
                        )
                        Height = 'S'
                        Id = 'RAB.6'
                        Kind = 'Table'
                        Note = 'The customer setup tables the pack reads that the customer is expected to fill.'
                        Sort = @(
                            @{
                                Column = 'SetupNote'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_PackStatus'
                        Span = 6
                        Title = 'Setup of this pack'
                        View = 'Room_PackStatus'
                    }
                    @{
                        Basis = 'off'
                        Columns = @(
                            @{
                                Column = 'MailboxDate'
                                Header = 'Mailbox list'
                            }
                            @{
                                Column = 'ScheduleDate'
                                Header = 'Free/busy'
                            }
                            @{
                                Column = 'AsOfDate'
                                Header = 'Day the ages are counted to'
                            }
                        )
                        Height = 'S'
                        Id = 'RAB.7'
                        Kind = 'Table'
                        Note = 'Ages of mailboxes are counted to the first, days since a booking to the second.'
                        Sort = @(
                            @{
                                Column = 'AsOfDate'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_DataDate'
                        Span = 6
                        Title = 'The two data dates'
                        View = 'Room_DataDate'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Rule'
                            }
                            @{
                                Column = 'Area'
                                Header = 'Area'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'StateReason'
                                Header = 'Why'
                            }
                        )
                        Height = 'M'
                        Id = 'RAB.8'
                        Kind = 'Table'
                        Note = 'Rules whose source is not collected or whose setting is not set. They have no findings until it is.'
                        Sort = @(
                            @{
                                Column = 'State'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_RuleState'
                        Span = 12
                        Title = 'What the report cannot see yet'
                        View = 'Room_RuleState'
                        Where = @(
                            @{
                                Column = 'State'
                                Op = 'ne'
                                Value = 'Evaluated'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Id = 'RAB.9'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Signals, not proof. Every figure names the view it comes from. The report adds nothing of its own: it shows what the rooms pack says.'
                    }
                )
                , @(
                    @{
                        Id = 'RAB.10'
                        Kind = 'Note'
                        Span = 12
                        Text = 'What this report cannot see. Teams Rooms devices and the Teams activity of room accounts are not collected, so a room licence cannot be judged against a device and a booking cannot be set beside Teams use. Calendar entries are not read: no organiser and no subject is known. A room without a Places entry has no building or floor. Equipment is not read for free/busy.'
                    }
                )
            )
            Topic = 'data-age'
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Export'
            Question = 'The lists of the pack to take away'
            RailHint = 'Lists to take away; no status topic of its own'
            Rows = @(
                , @(
                    @{
                        Id = 'REX.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The lists of the pack, one row each, as the views hold them. No sign-in time, no logon time and nobody who did an action is in any list. Approvers and holders of access are relations of the room. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'PrimarySmtpAddress'
                                Header = 'Address'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Created'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Building'
                                Header = 'Building'
                            }
                            @{
                                Column = 'Floor'
                                Header = 'Floor'
                            }
                            @{
                                Column = 'City'
                                Header = 'City'
                            }
                            @{
                                Column = 'Country'
                                Header = 'Country'
                            }
                            @{
                                Column = 'Capacity'
                                Format = 'whole'
                                Header = 'Seats'
                            }
                            @{
                                Column = 'CapacitySource'
                                Header = 'Seats from'
                            }
                            @{
                                Column = 'ListCount'
                                Format = 'whole'
                                Header = 'Lists'
                            }
                            @{
                                Column = 'Hidden'
                                Format = 'whole'
                                Header = 'Hidden'
                            }
                            @{
                                Column = 'FieldsFilled'
                                Format = 'whole'
                                Header = 'Filled of five'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'REX.1'
                        Kind = 'Table'
                        Note = 'Every room and equipment mailbox. The room opens its file.'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Inventory'
                        Span = 12
                        Title = 'Rooms, one row each'
                        View = 'Room_Inventory'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'BookingMode'
                                Header = 'Mode'
                            }
                            @{
                                Column = 'WhoMayBook'
                                Header = 'Who may book'
                            }
                            @{
                                Column = 'Outsiders'
                                Header = 'Outside'
                            }
                            @{
                                Column = 'WindowDays'
                                Format = 'whole'
                                Header = 'Window, days'
                            }
                            @{
                                Column = 'MaxDurationMinutes'
                                Format = 'whole'
                                Header = 'Longest, minutes'
                            }
                            @{
                                Column = 'ApproverCount'
                                Format = 'whole'
                                Header = 'Approvers'
                            }
                            @{
                                Column = 'AccessState'
                                Header = 'Access'
                            }
                            @{
                                Column = 'FullAccessEntries'
                                Format = 'whole'
                                Header = 'Full access'
                            }
                            @{
                                Column = 'DelegateCount'
                                Format = 'whole'
                                Header = 'Delegates'
                            }
                            @{
                                Column = 'SendAsEntries'
                                Format = 'whole'
                                Header = 'Send As'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'REX.2'
                        Kind = 'Table'
                        Note = 'One is yes, zero is no. The room opens its file.'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 12
                        Title = 'Booking settings, one row each'
                        View = 'Room_Booking'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'RoomName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'SkuPartNumber'
                                Header = 'Licence'
                            }
                            @{
                                Column = 'Class'
                                Header = 'Class'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Tier'
                            }
                            @{
                                Column = 'AssignmentKind'
                                Header = 'Assigned'
                            }
                            @{
                                Column = 'OutcomeLabel'
                                Header = 'Outcome'
                            }
                            @{
                                Column = 'Reason'
                                Header = 'Why'
                            }
                            @{
                                Column = 'YearlyPrice'
                                Format = 'whole'
                                Header = 'Price per year'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'Currency'
                                Header = 'Currency'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'Saving'
                                Format = 'whole'
                                Header = 'Saving'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'SavingNote'
                                Header = 'About the saving'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'L'
                        Id = 'REX.3'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkusUsers'
                        )
                        Note = 'The price is empty without a usable price. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'RoomName'
                                Order = 'asc'
                            }
                        )
                        Source = @(
                            'Room_LicenceSeat'
                            'Room_PackStatus'
                        )
                        Span = 12
                        Title = 'Seats on room accounts, one row each'
                        View = 'Room_LicenceSeat'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Capacity'
                                Format = 'whole'
                                Header = 'Seats'
                            }
                            @{
                                Column = 'Band'
                                Header = 'Band'
                            }
                            @{
                                Column = 'BookedPercent'
                                Format = 'percent'
                                Header = 'Booked, percent'
                            }
                            @{
                                Column = 'BusyHoursPerWorkday'
                                Format = 'one'
                                Header = 'Busy hours a day'
                            }
                            @{
                                Column = 'DaysWithData'
                                Format = 'whole'
                                Header = 'Days of data'
                            }
                            @{
                                Column = 'LastBookedDay'
                                Format = 'date'
                                Header = 'Last booked'
                            }
                            @{
                                Column = 'DaysSinceBooked'
                                Format = 'whole'
                                Header = 'Days since'
                            }
                            @{
                                Column = 'WeekSource'
                                Header = 'Week from'
                            }
                            @{
                                Column = 'WorkStart'
                                Header = 'From'
                            }
                            @{
                                Column = 'WorkEnd'
                                Header = 'To'
                            }
                        )
                        Drill = @{
                            Key = 'RoomKey'
                            Page = 'Room file'
                        }
                        Height = 'L'
                        Id = 'REX.4'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomUtilisationMbxPlacesScheduleUsers'
                        )
                        Note = 'Over the free/busy window. The room opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Utilisation'
                        Span = 12
                        Title = 'Use, one row each'
                        View = 'Room_Utilisation'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'Area'
                                Header = 'Area'
                            }
                            @{
                                Column = 'RuleTitle'
                                Header = 'Finding'
                            }
                            @{
                                Column = 'ObjectName'
                                Header = 'Room or object'
                            }
                            @{
                                Column = 'ObjectType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Country'
                                Header = 'Country'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'What'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Drill = @{
                            Key = 'ObjectKey'
                            Page = 'Room file'
                        }
                        Height = 'XL'
                        Id = 'REX.5'
                        Kind = 'Table'
                        Note = 'The open list. The room opens its file.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RuleTitle'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ObjectName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_ActionEntity'
                        Span = 12
                        Title = 'Open findings, one row each'
                        View = 'Room_ActionEntity'
                    }
                )
            )
            Topic = $null
        }
        @{
            DrillKey = 'Room'
            Filters = @(
                'Room'
            )
            Hidden = $true
            ListsFindings = $true
            Name = 'Room file'
            NothingChosen = 'Empty until one room is chosen'
            Question = 'Everything about one room'
            RailHint = 'Opened from a row of any table that names a room'
            Rows = @(
                , @(
                    @{
                        Id = 'RRF.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Opened from a row of any table that names a room, on any page of this pack. The name, address, building and city of the room are its labels and are shown on purpose. Approvers, delegates and holders of access are relations of the room. The change table says what changed on the object between two stored loads, not who changed it. A disabled account on a room is normal. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Room'
                            }
                            @{
                                Column = 'PrimarySmtpAddress'
                                Header = 'Address'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Created'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'Site'
                                Header = 'Site'
                            }
                            @{
                                Column = 'Building'
                                Header = 'Building'
                            }
                            @{
                                Column = 'Floor'
                                Header = 'Floor'
                            }
                            @{
                                Column = 'City'
                                Header = 'City'
                            }
                            @{
                                Column = 'Country'
                                Header = 'Country'
                            }
                            @{
                                Column = 'Capacity'
                                Format = 'whole'
                                Header = 'Seats'
                            }
                            @{
                                Column = 'CapacitySource'
                                Header = 'Seats from'
                            }
                            @{
                                Column = 'ListCount'
                                Format = 'whole'
                                Header = 'Lists'
                            }
                            @{
                                Column = 'Hidden'
                                Format = 'whole'
                                Header = 'Hidden'
                            }
                            @{
                                Column = 'FieldsFilled'
                                Format = 'whole'
                                Header = 'Filled of five'
                            }
                        )
                        Height = 'S'
                        Id = 'RRF.1'
                        Kind = 'Table'
                        Note = 'Location as the directory holds it. Hidden from the lists: one is yes, zero is no. Lists: room lists the room is in.'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Inventory'
                        Span = 12
                        Title = 'The room'
                        View = 'Room_Inventory'
                    }
                )
                , @(
                    @{
                        Id = 'RRF.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'The open list for this room'
                        Source = @(
                            'Room_ActionEntity'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_ActionEntity'
                        }
                    }
                    @{
                        Id = 'RRF.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeats'
                        )
                        Note = 'Licences held by the account'
                        Source = 'Room_LicenceSeat'
                        Span = 3
                        Title = 'Seats on the account'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_LicenceSeat'
                        }
                    }
                    @{
                        Id = 'RRF.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'Over the free/busy window'
                        Source = 'Room_Utilisation'
                        Span = 3
                        Title = 'Booked share of working hours, percent'
                        Value = @{
                            Agg = 'max'
                            Column = 'BookedPercent'
                            Format = 'percent'
                            View = 'Room_Utilisation'
                        }
                    }
                    @{
                        Id = 'RRF.5'
                        Kind = 'Tile'
                        Needs = @(
                            'Compared'
                        )
                        Note = 'Rows of the change list for this room'
                        Source = @(
                            'Room_Change'
                            'Room_Status'
                        )
                        Span = 3
                        Title = 'Changes since the previous load'
                        Value = @{
                            Agg = 'count'
                            View = 'Room_Change'
                        }
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'BookingMode'
                                Header = 'Mode'
                            }
                            @{
                                Column = 'WhoMayBook'
                                Header = 'Who may book'
                            }
                            @{
                                Column = 'Outsiders'
                                Header = 'Outside'
                            }
                            @{
                                Column = 'WindowDays'
                                Format = 'whole'
                                Header = 'Window, days'
                            }
                            @{
                                Column = 'MaxDurationMinutes'
                                Format = 'whole'
                                Header = 'Longest, minutes'
                            }
                            @{
                                Column = 'AllowConflicts'
                                Format = 'whole'
                                Header = 'Conflicts'
                            }
                            @{
                                Column = 'OpenSeries'
                                Format = 'whole'
                                Header = 'Series, no end'
                            }
                            @{
                                Column = 'ApproverCount'
                                Format = 'whole'
                                Header = 'Approvers'
                            }
                            @{
                                Column = 'WorkingApprovers'
                                Format = 'whole'
                                Header = 'Working'
                            }
                            @{
                                Column = 'SubjectState'
                                Header = 'Subject'
                            }
                            @{
                                Column = 'DefaultCalendarLevel'
                                Header = 'Calendar shows'
                            }
                            @{
                                Column = 'AccessState'
                                Header = 'Access'
                            }
                        )
                        Height = 'S'
                        Id = 'RRF.6'
                        Kind = 'Table'
                        Note = 'The settings as read. One is yes, zero is no, empty is not known.'
                        Sort = @(
                            @{
                                Column = 'BookingMode'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Booking'
                        Span = 12
                        Title = 'Booking settings'
                        View = 'Room_Booking'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Role'
                                Header = 'List'
                            }
                            @{
                                Column = 'ApproverNameShown'
                                Header = 'Name'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind of entry'
                            }
                            @{
                                Column = 'AccountEnabled'
                                Format = 'whole'
                                Header = 'Account enabled'
                            }
                            @{
                                Column = 'Problem'
                                Header = 'Problem'
                            }
                        )
                        Height = 'M'
                        Id = 'RRF.7'
                        Kind = 'Table'
                        Note = 'Relations of the room. Account enabled: one is yes, zero is no.'
                        Sort = @(
                            @{
                                Column = 'Role'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ApproverName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Approver'
                        Span = 6
                        Title = 'Approvers and who may book'
                        View = 'Room_Approver'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'ne'
                                Value = 'Deleted account'
                            }
                        )
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'TrusteeNameShown'
                                Header = 'Holder'
                            }
                            @{
                                Column = 'HolderKind'
                                Header = 'Kind of holder'
                            }
                        )
                        Height = 'M'
                        Id = 'RRF.8'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomFullAccessFullAccessMbxUsers'
                        )
                        Note = 'Full access to the mailbox, as Exchange writes the holder.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Trustee'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_FullAccess'
                        Span = 6
                        Title = 'Holders of access'
                        View = 'Room_FullAccess'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'TrusteeNameShown'
                                Header = 'Holder'
                            }
                        )
                        Height = 'S'
                        Id = 'RRF.9'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomSendAsMbxSendAs'
                        )
                        Note = 'Send As entries.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Trustee'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_SendAs'
                        Span = 6
                        Title = 'Who may send as the room'
                        View = 'Room_SendAs'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'DefaultLevel'
                                Header = 'Default entry'
                            }
                            @{
                                Column = 'AnonymousLevel'
                                Header = 'Anonymous entry'
                            }
                            @{
                                Column = 'DelegateCount'
                                Format = 'whole'
                                Header = 'Delegates'
                            }
                            @{
                                Column = 'ExplicitCount'
                                Format = 'whole'
                                Header = 'Explicit entries'
                            }
                        )
                        Height = 'S'
                        Id = 'RRF.10'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomCalendarAccessFolderMbx'
                        )
                        Note = 'The calendar folder permissions as read.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'DefaultLevel'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_CalendarAccess'
                        Span = 6
                        Title = 'Calendar permissions'
                        View = 'Room_CalendarAccess'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'SkuPartNumber'
                                Header = 'Licence'
                            }
                            @{
                                Column = 'Class'
                                Header = 'Class'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Tier'
                            }
                            @{
                                Column = 'AssignmentKind'
                                Header = 'Assigned'
                            }
                            @{
                                Column = 'OutcomeLabel'
                                Header = 'Outcome'
                            }
                            @{
                                Column = 'Reason'
                                Header = 'Why'
                            }
                            @{
                                Column = 'YearlyPrice'
                                Format = 'whole'
                                Header = 'Price per year'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'Currency'
                                Header = 'Currency'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'Saving'
                                Format = 'whole'
                                Header = 'Saving'
                                Needs = @(
                                    'PriceList'
                                )
                            }
                            @{
                                Column = 'SavingNote'
                                Header = 'About the saving'
                            }
                        )
                        Height = 'S'
                        Id = 'RRF.11'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomLicenceSeatMbxSeatsSkus'
                        )
                        Note = 'Seats on the account. The price is empty without a usable price.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Precedence'
                                Order = 'asc'
                            }
                        )
                        Source = @(
                            'Room_LicenceSeat'
                            'Room_PackStatus'
                        )
                        Span = 12
                        Title = 'Licences'
                        View = 'Room_LicenceSeat'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Band'
                                Header = 'Band'
                            }
                            @{
                                Column = 'BookedPercent'
                                Format = 'percent'
                                Header = 'Booked, percent'
                            }
                            @{
                                Column = 'BusyHoursPerWorkday'
                                Format = 'one'
                                Header = 'Busy hours per working day'
                            }
                            @{
                                Column = 'DaysWithData'
                                Format = 'whole'
                                Header = 'Days of data'
                            }
                            @{
                                Column = 'LastBookedDay'
                                Format = 'date'
                                Header = 'Last booked day'
                            }
                            @{
                                Column = 'DaysSinceBooked'
                                Format = 'whole'
                                Header = 'Days since booked'
                            }
                            @{
                                Column = 'WeekDays'
                                Header = 'Working days'
                            }
                            @{
                                Column = 'WorkStart'
                                Header = 'Working from'
                            }
                            @{
                                Column = 'WorkEnd'
                                Header = 'Working to'
                            }
                            @{
                                Column = 'WeekSource'
                                Header = 'Week from'
                            }
                            @{
                                Column = 'WorkTimeZone'
                                Header = 'Time zone'
                            }
                        )
                        Height = 'S'
                        Id = 'RRF.12'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomUtilisationMbxSchedule'
                        )
                        Note = 'Over the free/busy window of the room.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Band'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Utilisation'
                        Span = 12
                        Title = 'Use'
                        View = 'Room_Utilisation'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'Area'
                                Header = 'Area'
                            }
                            @{
                                Column = 'RuleTitle'
                                Header = 'Finding'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'What'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Height = 'M'
                        Id = 'RRF.13'
                        Kind = 'Table'
                        Note = 'The open list for this room.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RuleTitle'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_ActionEntity'
                        Span = 12
                        Title = 'Open findings'
                        View = 'Room_ActionEntity'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Area'
                                Header = 'Area'
                            }
                            @{
                                Column = 'Change'
                                Header = 'Change'
                            }
                            @{
                                Column = 'Field'
                                Header = 'Field'
                            }
                            @{
                                Column = 'OldValue'
                                Header = 'Before'
                            }
                            @{
                                Column = 'NewValue'
                                Header = 'After'
                            }
                            @{
                                Column = 'LoadedUtc'
                                Format = 'datetime'
                                Header = 'Stored load (UTC)'
                            }
                            @{
                                Column = 'PreviousLoadedUtc'
                                Format = 'datetime'
                                Header = 'Compared with (UTC)'
                            }
                        )
                        Height = 'S'
                        Id = 'RRF.14'
                        Kind = 'Table'
                        Note = 'What changed on the object between two stored loads, not who changed it.'
                        Sort = @(
                            @{
                                Column = 'Area'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Field'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_Change'
                        Span = 12
                        Title = 'Changes'
                        View = 'Room_Change'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'ListName'
                                Header = 'List'
                            }
                        )
                        Height = 'S'
                        Id = 'RRF.15'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomListMembershipMbxPlaces'
                        )
                        Note = 'The room lists the room is a member of.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'ListName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_ListMembership'
                        Span = 6
                        Title = 'Room lists'
                        View = 'Room_ListMembership'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'Need'
                                Header = 'Need'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'Reason'
                                Header = 'Why'
                            }
                        )
                        Height = 'S'
                        Id = 'RRF.16'
                        Kind = 'Table'
                        Needs = @(
                            'RestsRoomLicenceNeedMbxSeats'
                        )
                        Note = 'Until devices are collected the need cannot be judged.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Need'
                                Order = 'asc'
                            }
                        )
                        Source = 'Room_LicenceNeed'
                        Span = 6
                        Title = 'Unmet needs'
                        View = 'Room_LicenceNeed'
                    }
                )
            )
            Topic = $null
        }
    )
}
