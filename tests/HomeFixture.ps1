# HomeFixture.ps1 - dot-sourced by Test-HomeReport.ps1 and Test-HomeDashboards.ps1: builds stores of invented contoso data for the home pack
# (reports\home). No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'HomeFixture.ps1')
#   New-HomeFixture -Path <db> -DriverPath <dir>        every pack that has a fixture, in ONE store, and a ledger with every state on it
#   Add-HomeLedger  -Path <db> -DriverPath <dir>        only the ledger part (what makes feeds late, failing, never loaded, off; the demo visit feed; kept results)
#   $script:HomeSyntheticPack                            the text of a small pack file of views that follow (or break) the contracts, for -File installs
#
# The fixtures of the packs (GroupFixture, SiteFixture, AppsFixture, IdentityFixture, RoomFixture, MailboxFixture, RetentionFixture) land into one store
# one after the other; where two of them land the same table (users, groups) the one that comes last is the one the views see. The data in the views is
# therefore NOT the data any single fixture documents: the tests of the home pack compare numbers with what the pack views themselves say, not with the
# numbers in the other fixtures' headers. Only the ledger part and the synthetic pack have numbers known by hand.
#
# Ledger part, by hand (cadence 1440 minutes unless said):
#   exo-mailboxes             the newest complete load started 10 days ago: Late
#   graph-licenses            a load that failed 5 minutes ago, after a good one: Failing
#   demo-never                registered, no load: Never
#   graph-places              switched off: Off
#   demo-visit (visit)        complete load 60 minutes ago: Fresh. Items (key: status, last success, error):
#                               k01 k02 k03 k04  Done, 1 hour ago                      Collected
#                               k05              Done, 5 days ago                       overdue (needs a look)
#                               k06              Parked, never, 'gave up after 3 attempts'   known reason
#                               k07              Parked, never, no text                 needs a look
#                               k08              Failed, never, 'refused: not an object id'  known reason
#                               k09              Queued, never visited                  waiting (known reason while the feed is Fresh)
#                               k10              Present = 0                            gone
#                             Total 9, Collected 4, Known reason 3, Needs a look 2, Parked 2, Failed 1, Waiting 1, Overdue 1, Gone 1, 44.4 percent.
#   kept results              Site_Counter is set to never built, Group_Counter to failed with an error text, Group_GuestSummary to stale
#                             (only when the packs are installed: the rows of Mgg_KeptResult exist after the install)
function Invoke-HomePackFixture {
    # Each fixture file is read inside this function, so the names it defines (Fx-Id, Fx-Gid...) do not meet those of another fixture.
    param([string]$Name, [string]$Path, [string]$DriverPath)
    . (Join-Path $PSScriptRoot "${Name}Fixture.ps1")
    & "New-${Name}Fixture" -Path $Path -Loads 2 -DriverPath $DriverPath
}

function New-HomeFixture {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$DriverPath)
    foreach ($n in 'Retention', 'Mailbox', 'Room', 'Identity', 'Site', 'Apps', 'Group') { Invoke-HomePackFixture -Name $n -Path $Path -DriverPath $DriverPath }
    Add-HomeLedger -Path $Path -DriverPath $DriverPath
}

function Add-HomeLedger {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$DriverPath, [switch]$OnlyDemo)
    $now = [datetime]::UtcNow
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        function Ago([double]$minutes) { $now.AddMinutes(-$minutes).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
        # Never, and a visit feed with known items
        Register-MggFeed -Store $s -Name 'demo-never' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables @('Demo_Never') -NowUtc $now
        Register-MggFeed -Store $s -Name 'demo-visit' -Shape visit -Connector graph -CadenceMinutes 1440 -Tables @('Demo_Visit') -KeysSql 'SELECT 1 AS ItemKey' -NowUtc $now
        $keys = [string[]]@(1..10 | ForEach-Object { 'k{0:D2}' -f $_ })
        $null = Sync-MggVisitItems -Store $s -Feed 'demo-visit' -Keys $keys -NowUtc $now.AddMinutes(-70)
        $id = Start-MggLoad -Store $s -Feed 'demo-visit' -NowUtc $now.AddMinutes(-60)
        Complete-MggLoad -Store $s -LoadId $id -Status Complete -Rows 4 -NowUtc $now.AddMinutes(-59)
        $sql = @(
            "UPDATE VisitItem SET Status = 'Done', LastSuccessUtc = '$(Ago 60)', LastAttemptUtc = '$(Ago 60)' WHERE Feed = 'demo-visit' AND ItemKey IN ('k01', 'k02', 'k03', 'k04')"
            "UPDATE VisitItem SET Status = 'Done', LastSuccessUtc = '$(Ago (5 * 1440))', LastAttemptUtc = '$(Ago (5 * 1440))' WHERE Feed = 'demo-visit' AND ItemKey = 'k05'"
            "UPDATE VisitItem SET Status = 'Parked', Attempts = 3, Error = 'gave up after 3 attempts', LastAttemptUtc = '$(Ago 60)' WHERE Feed = 'demo-visit' AND ItemKey = 'k06'"
            "UPDATE VisitItem SET Status = 'Parked', Attempts = 3, Error = NULL, LastAttemptUtc = '$(Ago 60)' WHERE Feed = 'demo-visit' AND ItemKey = 'k07'"
            "UPDATE VisitItem SET Status = 'Failed', Error = 'refused: not an object id', LastAttemptUtc = '$(Ago 60)' WHERE Feed = 'demo-visit' AND ItemKey = 'k08'"
            "UPDATE VisitItem SET Present = 0 WHERE Feed = 'demo-visit' AND ItemKey = 'k10'")
        foreach ($q in $sql) { $null = Invoke-MggNonQuery -Store $s -Sql $q }
        if ($OnlyDemo) { return }

        # Late: the newest complete load of exo-mailboxes started ten days ago
        $null = Invoke-MggNonQuery -Store $s -Sql 'UPDATE "Load" SET StartedUtc = @a, EndedUtc = @b WHERE Feed = ''exo-mailboxes''' -Parameters @{ a = (Ago (10 * 1440)); b = (Ago (10 * 1440 - 1)) }
        # Failing: a failed load after the good one
        $id = Start-MggLoad -Store $s -Feed 'graph-licenses' -NowUtc $now.AddMinutes(-6)
        Complete-MggLoad -Store $s -LoadId $id -Status Failed -Error 'The connector answered 403' -NowUtc $now.AddMinutes(-5)
        # Off
        Set-MggFeed -Store $s -Name 'graph-places' -Enabled $false
    }
    finally { Close-MggStore -Store $s }
}

# Kept results the way a store has them after the packs are installed and something went wrong: needs the packs installed first.
function Set-HomeKeptProblem {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$DriverPath)
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $null = Invoke-MggNonQuery -Store $s -Sql 'UPDATE KeptResult SET BuiltUtc = NULL, AfterLoadId = NULL WHERE Name = ''Site_Counter'''
        $null = Invoke-MggNonQuery -Store $s -Sql 'UPDATE KeptResult SET Error = ''SQLite Error 1: no such table: Entra_Gone'', ErrorUtc = ''2026-01-01T00:00:00.000Z'' WHERE Name = ''Group_Counter'''
        $null = Invoke-MggNonQuery -Store $s -Sql 'UPDATE KeptResult SET AfterLoadId = 0 WHERE Name = ''Group_GuestSummary'''
    }
    finally { Close-MggStore -Store $s }
}

# A small pack of views for -File installs: two that follow the contracts and three that do not. Nothing but VALUES: no landing table.
#   Demo_Action     3 findings: one of priority 1 (rule A1), two of priority 3 (rule C1, C2)                        joined
#   Extra_Action    the eight columns and a ninth                                                                    joined (the extra column is ignored)
#   Bad_Action      no WhatToDo column                                                                               skipped: missing column
#   Broken_Action   reads a table that is not there                                                                  skipped: cannot be read
#   Demo_Ownership  persons ana (Active, owns o1 and o2, sole of o1), bo (Disabled, sole of o3), cy (Gone, o2), di (Guest, o4 with eve), eve (NULL state, o4),
#                   and bo owns o5 together with ana
#   Odd_Ownership   a view with a wrong column list                                                                  skipped
$script:HomeSyntheticPack = @'
-- Synthetic pack of the home tests.
DROP VIEW IF EXISTS Demo_Action;
CREATE VIEW Demo_Action AS
SELECT 'demo' AS Pack, 'A1' AS Rule, 1 AS Priority, 'Thing' AS ObjectType, 'k1' AS ObjectKey, 'First thing' AS ObjectName, 'something is wrong' AS Detail, 'fix it' AS WhatToDo
UNION ALL SELECT 'demo', 'C1', 3, 'Thing', 'k2', 'Second thing', 'minor', 'look at it'
UNION ALL SELECT 'demo', 'C2', 3, 'Thing', 'k3', 'Third thing', 'minor too', 'look at it too';

DROP VIEW IF EXISTS Extra_Action;
CREATE VIEW Extra_Action AS
SELECT 'extra' AS Pack, 'B1' AS Rule, 2 AS Priority, 'Widget' AS ObjectType, 'w1' AS ObjectKey, 'A widget' AS ObjectName, 'odd' AS Detail, 'check' AS WhatToDo, 'ninth column' AS Spare;

DROP VIEW IF EXISTS Bad_Action;
CREATE VIEW Bad_Action AS
SELECT 'bad' AS Pack, 'X1' AS Rule, 1 AS Priority, 'Thing' AS ObjectType, 'b1' AS ObjectKey, 'Bad thing' AS ObjectName, 'no advice column' AS Detail;

DROP VIEW IF EXISTS Broken_Action;
CREATE VIEW Broken_Action AS
SELECT 'broken' AS Pack, 'X2' AS Rule, 1 AS Priority, 'Thing' AS ObjectType, id AS ObjectKey, id AS ObjectName, id AS Detail, id AS WhatToDo FROM Demo_Table_That_Is_Not_There;

DROP VIEW IF EXISTS Demo_Ownership;
CREATE VIEW Demo_Ownership AS
SELECT 'demo' AS Pack, 'Thing' AS ObjectType, 'o1' AS ObjectKey, 'Object one' AS ObjectName, 'p-ana' AS PersonKey, 'Ana Contoso' AS PersonName, 'Active' AS PersonState, 1 AS OwnerCount, 1 AS IsSoleOwner
UNION ALL SELECT 'demo', 'Thing', 'o2', 'Object two', 'p-ana', 'Ana Contoso', 'Active', 2, 0
UNION ALL SELECT 'demo', 'Thing', 'o2', 'Object two', 'p-cy', 'Cy Contoso', 'Gone', 2, 0
UNION ALL SELECT 'demo', 'Thing', 'o3', 'Object three', 'p-bo', 'Bo Contoso', 'Disabled', 1, 1
UNION ALL SELECT 'demo', 'Thing', 'o4', 'Object four', 'p-di', 'Di Contoso', 'Guest', 2, 0
UNION ALL SELECT 'demo', 'Thing', 'o4', 'Object four', 'P-EVE', 'Eve Contoso', NULL, 2, 0
UNION ALL SELECT 'demo', 'Thing', 'o5', 'Object five', 'p-ana', 'Ana Contoso', 'Active', 2, 0
UNION ALL SELECT 'demo', 'Thing', 'o5', 'Object five', 'p-bo', 'Bo Contoso', 'Disabled', 2, 0;

DROP VIEW IF EXISTS Odd_Ownership;
CREATE VIEW Odd_Ownership AS
SELECT 'odd' AS Pack, 'Thing' AS ObjectType, 'x1' AS ObjectKey, 'Odd' AS ObjectName, 'p-x' AS PersonKey, 'X' AS PersonName, 1 AS OwnerCount;
'@
