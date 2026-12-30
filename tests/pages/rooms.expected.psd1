# Expected state of every figure of the pack's pages when one feed is never attempted or failed. Expected: figure (no mark), words (the visual says words and draws no figure), figure-partial (figure with the partial mark). Ideal is given only where the generator cannot express the decision exactly and shows the other state.
@{
    Format = 1
    Entries = @(
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.14'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.14'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.14'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.14'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.15'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.15'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.15'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.15'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.17'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.17'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.17'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.17'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.17'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.17'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.18'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.18'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.18'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.18'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.8'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.8'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.9'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.9'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'access'; VisualId = 'RAC.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.12'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.7'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'actions'; VisualId = 'RAL.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.12'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.12'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.13'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.13'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.5'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.5'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.6'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.6'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.9'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.9'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'approvers'; VisualId = 'RAP.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.17'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.18'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.19'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.20'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.21'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.22'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.23'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'booking'; VisualId = 'RBK.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.1'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.1'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.10'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.10'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.10'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.10'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.10'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.10'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.10'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.10'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.11'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.11'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.11'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.11'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12b'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12b'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12b'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12b'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12b'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12b'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12b'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12b'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12b'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.12b'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.2'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.2'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.2'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.2'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.3'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.3'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.4'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.4'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.5'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.5'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.6'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.6'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.6'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.6'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.7'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.7'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.7'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.7'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.8'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.8'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.8'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.8'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9b'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9b'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9b'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9b'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9b'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9b'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9c'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9c'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9c'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9c'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9c'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'changes'; VisualId = 'RCH.9c'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'data-age'; VisualId = 'RAB.8'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.1'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.1'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.2'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.2'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.2'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.2'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.3'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.3'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.4'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.4'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.5'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.5'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.6'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.6'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.6'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.6'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.7'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.7'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.7'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.7'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'demand'; VisualId = 'RDM.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'duplicates'; VisualId = 'RDU.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.4'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.4'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'export'; VisualId = 'REX.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.21'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.5'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.6'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.7'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'indicators'; VisualId = 'RIN.8'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.10'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.10'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.10'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.10'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.10'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.10'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.11'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.11'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.11'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.11'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.11'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.11'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.13'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.13'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.13'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.13'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.13'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.13'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.14'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.14'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.14'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.14'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.14'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.14'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.14'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.14'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.15'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.15'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.15'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.15'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.15'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.15'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.15'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.15'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.17'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.18'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.18'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.18'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.18'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.18'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.18'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.18'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.18'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.18'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.18'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.19'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.19'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.19'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.19'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.19'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.19'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.19'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.19'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.19'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.19'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.2'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.2'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.20'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.20'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.20'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.20'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.20'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.20'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.20'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.20'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.20'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.20'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.21'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.22'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.22'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.22'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.22'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.22'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.22'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.22'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.22'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.22'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.22'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.23'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.23'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.23'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.23'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.23'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.23'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.23'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.23'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.23'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.23'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.6'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.6'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.7'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.7'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.8'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.8'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.9'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.9'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'licences'; VisualId = 'RLI.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.10'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.10'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.11'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.11'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.12'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.12'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.13'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.13'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.14'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.14'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.14'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.14'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.15'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.15'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.15'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.15'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.16'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.16'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.16'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.16'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.17'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.17'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.17'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.17'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.17'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.17'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.2'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.2'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.6'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.6'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.7'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.7'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.8'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.8'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.9'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.9'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'location'; VisualId = 'RLO.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.10'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.10'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.10'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.10'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.12b'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.13'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.13'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.14'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.14'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.14'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.14'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.2'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.2'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.9'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.9'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'overview'; VisualId = 'RMO.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.10'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.11'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.11'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.11'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.11'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.11'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.11'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.12'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.12'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.12'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.12'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.14'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.14'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.14'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.14'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.14'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.14'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.14'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.14'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.14'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.14'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.15'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.15'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.15'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.15'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.16'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.16'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.16'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.16'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.16'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.16'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.16'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.16'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.4'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.4'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.5'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.5'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.7'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.7'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.8'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.9'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-file'; VisualId = 'RRF.9'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.2'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.2'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.6'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.6'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.7'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'room-lists'; VisualId = 'RRL.7'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.1'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.1'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.1'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.1'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.10'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.10'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.10'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.10'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.11'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.11'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.11'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.11'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.12'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.12'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.12'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.12'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.13'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.13'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.13'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.13'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.14'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.14'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.15'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.15'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.15'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.15'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.15'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.15'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.16'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.16'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.16'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.16'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.16'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.16'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.17'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.17'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.17'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.17'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.17'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.17'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.17'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.17'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.18'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.18'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.18'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.18'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.18'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.18'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.18'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.18'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.19'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.19'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.19'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.19'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.19'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.19'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.19'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.19'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.20'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.20'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.20'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.20'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.20'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.20'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.20'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.20'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'exo-calendar-processing'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'exo-calendar-processing'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'exo-mailbox-folder-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'exo-mailbox-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'exo-recipient-permissions'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'exo-recipient-permissions'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.4'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.4'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.4'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.4'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.5'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.5'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.5'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.5'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.6'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.6'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.6'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.6'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.7'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.7'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.7'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.7'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.8'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.8'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.8'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.8'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.9'; Feed = 'graph-places'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.9'; Feed = 'graph-places'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.9'; Feed = 'graph-room-schedule'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.9'; Feed = 'graph-room-schedule'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'rooms'; Page = 'use'; VisualId = 'RUS.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
    )
}
