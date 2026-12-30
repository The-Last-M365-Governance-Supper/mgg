# Expected state of every figure of the pack's pages when one feed is never attempted or failed. Expected: figure (no mark), words (the visual says words and draws no figure), figure-partial (figure with the partial mark). Ideal is given only where the generator cannot express the decision exactly and shows the other state.
@{
    Format = 1
    Entries = @(
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'data-age'; VisualId = 'IAB.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.17'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.18'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'actions'; VisualId = 'IAL.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.10'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.10'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.11'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.11'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.12'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.12'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.13'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.13'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.5'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.5'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.6'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.6'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.7'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.7'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.9'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.9'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'changes'; VisualId = 'ICH.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'entities'; VisualId = 'IEN.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-user-signin-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-user-signin-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-user-signin-activity'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-user-signin-activity'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'export'; VisualId = 'IEX.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guest-domains'; VisualId = 'IGD.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'guests'; VisualId = 'IGU.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'indicators'; VisualId = 'IIN.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'indicators'; VisualId = 'IIN.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.0t'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.0t'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.12'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.12'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'methods'; VisualId = 'IME.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'no-protection'; VisualId = 'INP.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9b'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'overview'; VisualId = 'IOV.9c'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'privileged'; VisualId = 'IPA.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.10'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.10'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11g'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11g'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11g'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11g'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11g'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.11g'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.13'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.13'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'person-file'; VisualId = 'IPF.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.10'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.10'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.12'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.12'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.12'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.4'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.4'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.5'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.5'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.6'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.6'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.7'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.7'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.9'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.9'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'roles'; VisualId = 'IRO.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'strength'; VisualId = 'ISS.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15a'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15b'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15c'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.15d'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.18'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.19'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.20'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'use'; VisualId = 'IUW.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'exo-mailbox-statistics'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'exo-mailboxes'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'exo-mailboxes'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-directory-role-assignments'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-groups'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-groups'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-licenses'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-licenses'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-report-active-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-report-active-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-report-mailbox-usage'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-report-teams-user-activity'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-user-auth-methods'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-user-auth-methods'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-user-licenses'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-user-licenses'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'identity'; Page = 'weak-methods'; VisualId = 'IWM.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
    )
}

