# Checks of the generated pages of the mailboxes pack. Data only: each entry names figures of the pages that must agree (CHECKS.md says how each kind is read).
@{
    Sums = @(
        @{ File = 'mailboxes-overview'; Parent = 'OV.1'; Parts = @('OV.2', 'OV.3', 'OV.4', 'OV.5', 'OV.6'); Says = 'Mailboxes = user + shared + room + equipment + other kinds (the engine''s Kind words)' }
        @{ File = 'mailboxes-overview'; Parent = 'OV.1'; Parts = @(); PartsOfChart = 'OV.10'; Says = 'Mailboxes = the bars of the chart by kind' }
        @{ File = 'mailboxes-overview'; Parent = 'OV.1'; Parts = @(); PartsOfChart = 'OV.11'; Says = 'Mailboxes = the bars of the chart by use' }
        @{ File = 'mailboxes-access-to-clean-up'; Parent = 'CU.1'; Parts = @('CU.3', 'CU.4', 'CU.5', 'CU.6'); Says = 'Entries to clean up = deleted + disabled + name not found + ambiguous (the four reasons of the engine)' }
        @{ File = 'mailboxes-access-to-clean-up'; Parent = 'CU.1'; Parts = @(); PartsOfChart = 'CU.7'; Says = 'Entries to clean up = the bars of the chart by reason and right' }
        @{ File = 'mailboxes-changes'; Parent = 'CH.1'; Parts = @('CH.2', 'CH.3'); Says = 'Changes since the previous load = gained + lost' }
        @{ File = 'mailboxes-changes'; Parent = 'CH.1'; Parts = @(); PartsOfChart = 'CH.5'; Says = 'Changes since the previous load = the bars of the chart by right' }
        @{ File = 'mailboxes-size-and-archive'; Parent = 'SZ.1'; Parts = @('SZ.2', 'SZ.3', 'SZ.4'); Says = 'Mailboxes in view = near or over the limit + within the limit + no size or limit data (the engine''s three states)' }
        @{ File = 'mailboxes-size-and-archive'; Parent = 'SZ.1'; Parts = @(); PartsOfChart = 'SZ.6'; Says = 'Mailboxes in view = the bars of the chart against the limit' }
        @{ File = 'mailboxes-entities'; Parent = 'EN.1'; Parts = @('EN.2', 'EN.3', 'EN.4', 'EN.5'); Says = 'Mailboxes = set explicitly + from the account + department not in the map + unknown (the four confidences of the engine)' }
        @{ File = 'mailboxes-sign-in-account'; Parent = 'SI.1'; Parts = @('SI.2', 'SI.3', 'SI.4'); Says = 'Shared mailboxes = account enabled + disabled + state not known (the engine''s three words)' }
        @{ File = 'mailboxes-still-used'; Parent = 'SU.1'; Parts = @('SU.2', 'SU.3', 'SU.4', 'SU.4b'); Says = 'Show no use = people can still open + nobody can open + Full Access not collected + other states of access (the five states of access)' }
    )
    Equal = @(
        @{ Name = 'Open findings of mailboxes: Home against the pack status topic'
           A = @{ File = 'home-overview'; Id = 'HOV.mailboxes.2' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'actions' } }
        @{ Name = 'Sources not fresh of mailboxes: Home against the pack status topic'
           A = @{ File = 'home-overview'; Id = 'HOV.mailboxes.3' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'data-age' } }
        @{ Name = 'Shared mailboxes nobody can open: Briefing against Shared without delegate'
           A = @{ File = 'mailboxes-briefing'; Id = 'BR.2' }
           B = @{ File = 'mailboxes-shared-without-delegate'; Id = 'SD.1' } }
        @{ Name = 'Shared mailboxes nobody can open: Shared without delegate against the status topic'
           A = @{ File = 'mailboxes-shared-without-delegate'; Id = 'SD.1' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'shared-no-delegate' } }
        @{ Name = 'Open findings: Overview against the Action list'
           A = @{ File = 'mailboxes-overview'; Id = 'OV.7' }
           B = @{ File = 'mailboxes-action-list'; Id = 'AL.1' } }
        @{ Name = 'Open findings: Action list against the status topic'
           A = @{ File = 'mailboxes-action-list'; Id = 'AL.1' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'actions' } }
        @{ Name = 'Changes: Overview against Changes'
           A = @{ File = 'mailboxes-overview'; Id = 'OV.8' }
           B = @{ File = 'mailboxes-changes'; Id = 'CH.1' } }
        @{ Name = 'Changes: Changes against the status topic'
           A = @{ File = 'mailboxes-changes'; Id = 'CH.1' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'changes' } }
        @{ Name = 'Holders: Overview against Who can open (the filters on All)'
           A = @{ File = 'mailboxes-overview'; Id = 'OV.9' }
           B = @{ File = 'mailboxes-who-can-open'; Id = 'WO.2' } }
        @{ Name = 'Holders: Who can open against Wide reach (the engine counts the holder once, as the trustee view does)'
           A = @{ File = 'mailboxes-who-can-open'; Id = 'WO.2' }
           B = @{ File = 'mailboxes-wide-reach'; Id = 'WR.1' } }
        @{ Name = 'Holders: Wide reach against the status topic'
           A = @{ File = 'mailboxes-wide-reach'; Id = 'WR.1' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'access' } }
        @{ Name = 'Entries to clean up: Access to clean up against the status topic'
           A = @{ File = 'mailboxes-access-to-clean-up'; Id = 'CU.1' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'orphan-access' } }
        @{ Name = 'Mailboxes that show no use: Still used against the status topic'
           A = @{ File = 'mailboxes-still-used'; Id = 'SU.1' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'unused' } }
        @{ Name = 'Mailboxes near their limit: Size and archive against the status topic'
           A = @{ File = 'mailboxes-size-and-archive'; Id = 'SZ.2' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'quota' } }
        @{ Name = 'Mailboxes: Overview against the status topic'
           A = @{ File = 'mailboxes-overview'; Id = 'OV.1' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'overview' } }
        @{ Name = 'Mailboxes: Overview against Entities (one entity row per mailbox)'
           A = @{ File = 'mailboxes-overview'; Id = 'OV.1' }
           B = @{ File = 'mailboxes-entities'; Id = 'EN.1' } }
        @{ Name = 'Shared mailboxes: Briefing against Overview'
           A = @{ File = 'mailboxes-briefing'; Id = 'BR.1' }
           B = @{ File = 'mailboxes-overview'; Id = 'OV.3' } }
        @{ Name = 'Shared mailboxes: Briefing against Sign-in account'
           A = @{ File = 'mailboxes-briefing'; Id = 'BR.1' }
           B = @{ File = 'mailboxes-sign-in-account'; Id = 'SI.1' } }
        @{ Name = 'Sources not fresh: About against the status topic'
           A = @{ File = 'mailboxes-about'; Id = 'AB.1' }
           B = @{ StatusView = 'Mailbox_Status'; Topic = 'data-age' } }
    )
    Rules = @(
        @{ Check = 'NoViewTwice'; Says = 'No generated query names one view twice: SQLite expands a view once per mention and then fails where other versions run; the rule holds for every view.' }
        @{ Check = 'NeedNotOnOwnView'; Says = 'A Needs entry never looks at the view its own tile, table, strip or chart reads: the generated query would name that view twice. It looks at the setup table, the basis row or the status view instead.' }
    )
}
