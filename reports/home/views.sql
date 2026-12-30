-- Home report views (the page an operator opens first): what needs doing across every report pack that is installed, whether the data is fresh and
-- complete, which kept results are stale or failed, and who owns what (with the people who left and still own something).
-- Reads ONLY the engine's own views, never a pack: Mgg_Action and Mgg_Ownership (the union of every pack's <Prefix>_Action and <Prefix>_Ownership, made by the
-- installer; docs\reports.md "Joining the home page"), Mgg_Contract (which pack views were joined or skipped), Mgg_KeptResult, and the ledger (Feed, Load,
-- VisitItem through Feed_Freshness). It works with no pack installed, with one, or with all of them: with none it shows empty tables that say so.
-- No landing tables and no setup tables are read, so there is no landing-tables.txt or setup-tables.txt for this report.
-- Rules that are a choice are stated at the view that makes them.

-- The data date of the home pack: one row per feed, the start of its newest complete load, or of its newest partial load that carried rows (a visit feed that ran out of
-- time still visited items); Feed = '' is the whole store: the newest of those. The counts of this pack that need a "now" (is an item collected, how old is a feed or a kept result) count from
-- it, never from the clock (tests\Test-NoClock.ps1, parts A and F). The pages that say collection stopped (the console, the notifier) read the engine's Feed_Freshness, which counts from the clock; no report view does.
DROP VIEW IF EXISTS Home_DataDate;
CREATE VIEW Home_DataDate AS
SELECT Feed AS Feed, MAX(StartedUtc) AS DataDateUtc FROM "Load" WHERE Status = 'Complete' OR (Status = 'Partial' AND COALESCE("Rows", 0) > 0) GROUP BY Feed
UNION ALL
SELECT '', MAX(StartedUtc) FROM "Load" WHERE Status = 'Complete' OR (Status = 'Partial' AND COALESCE("Rows", 0) > 0) HAVING COUNT(*) > 0;

-- COPIES OF THE ENGINE'S CONTRACT VIEWS, KEPT AS TABLES (kept.txt, depends-on-all.txt). Mgg_Action and Mgg_Ownership are unions of every pack's own view, so a page that reads them opens
-- cursors in proportion to the number of packs installed (the SQLite plugin counts them while it expands the views: 316 of a budget of 320 with eleven packs). These two kept copies are read
-- by every panel of the home pages instead: a few cursors however many packs there are. They are rebuilt after every other kept table (a kept table that depends on everything is built last),
-- after every install, and once a day (an exception that ended). Same columns as the contract views.
--   Home_OpenActions  = Mgg_Action (the open list: observed, unknown and accepted findings are already out)    Home_OwnerRows = Mgg_Ownership
-- The open list as one kept table (Mgg_Action: observed, unknown and accepted findings are already out).
DROP VIEW IF EXISTS Home_OpenActions;
CREATE VIEW Home_OpenActions AS
SELECT Pack, Rule, Priority, ObjectType, ObjectKey, ObjectName, Detail, WhatToDo FROM Mgg_Action;

-- Every owner of every object as one kept table (Mgg_Ownership).
DROP VIEW IF EXISTS Home_OwnerRows;
CREATE VIEW Home_OwnerRows AS
SELECT Pack, ObjectType, ObjectKey, ObjectName, PersonKey, PersonName, PersonState, OwnerCount, IsSoleOwner FROM Mgg_Ownership;

-- Open actions per pack: how many by priority (1 high, 2 medium, 3 low; Other = any other number) and the rule with most actions (ties: the more urgent, then by name).
-- TopRuleTitle is the display title of that rule from the pack's own rule view (Mgg_RuleTitle); NULL when the pack gives none, then pages show the key.
-- A pack with no open action has no row: a pack that is installed and clean looks the same as one that is not installed. Mgg_Contract says what is installed. Exception (round 17): a pack whose main feed has no completed load has a row with NULL counts (never no row, never 0); MainCollected and RulesNotCollected (appended) say what the counts rest on.
DROP VIEW IF EXISTS Home_PackAction;
CREATE VIEW Home_PackAction AS
WITH a AS MATERIALIZED (SELECT Pack, Rule, Priority FROM Home_OpenActions),
     r AS MATERIALIZED (SELECT Pack, Rule, COUNT(*) AS N, MIN(Priority) AS P FROM a GROUP BY Pack, Rule),
     t AS MATERIALIZED (SELECT Pack, Rule, N, ROW_NUMBER() OVER (PARTITION BY Pack ORDER BY N DESC, P, Rule) AS Rn FROM r),
     c AS MATERIALIZED (
         SELECT Pack, COUNT(*) AS Open,
                SUM(CASE WHEN Priority = 1 THEN 1 ELSE 0 END) AS High, SUM(CASE WHEN Priority = 2 THEN 1 ELSE 0 END) AS Medium, SUM(CASE WHEN Priority = 3 THEN 1 ELSE 0 END) AS Low,
                SUM(CASE WHEN Priority IS NULL OR Priority NOT IN (1, 2, 3) THEN 1 ELSE 0 END) AS Other
         FROM a GROUP BY Pack),
     -- round 17: what the findings of a pack rest on. MainCollected: the state of the main feed of the pack (complete, partial, none; Mgg_PackFreshnessKept); RulesNotCollected: the rules of the pack that are Not collected
     -- (Mgg_RuleStateKept): they give no finding, so a count of findings beside a number above 0 is a count of the rules that could be judged. A pack whose main feed has no completed load has a row with NULL counts, never none and never 0.
     m AS MATERIALIZED (SELECT Pack, MAX(CASE WHEN Role = 'main' THEN Collected END) AS Main FROM Mgg_PackFreshnessKept GROUP BY Pack),
     n AS MATERIALIZED (SELECT Pack, COUNT(*) AS N FROM Mgg_RuleStateKept WHERE State = 'Not collected' GROUP BY Pack)
SELECT c.Pack AS Pack, CASE WHEN m.Main = 'none' THEN NULL ELSE c.Open END AS Open, CASE WHEN m.Main = 'none' THEN NULL ELSE c.High END AS High, CASE WHEN m.Main = 'none' THEN NULL ELSE c.Medium END AS Medium,
       CASE WHEN m.Main = 'none' THEN NULL ELSE c.Low END AS Low, CASE WHEN m.Main = 'none' THEN NULL ELSE c.Other END AS Other, t.Rule AS TopRule, t.N AS TopRuleCount,
       (SELECT MIN(rt.Title) FROM Mgg_RuleTitle rt WHERE rt.Pack = t.Pack AND rt.Rule = t.Rule) AS TopRuleTitle,
       m.Main AS MainCollected, COALESCE(n.N, 0) AS RulesNotCollected
FROM c LEFT JOIN t ON t.Pack = c.Pack AND t.Rn = 1 LEFT JOIN m ON m.Pack = c.Pack LEFT JOIN n ON n.Pack = c.Pack
UNION ALL
SELECT m.Pack, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, m.Main, COALESCE(n.N, 0)
FROM m LEFT JOIN n ON n.Pack = m.Pack WHERE m.Main = 'none' AND m.Pack NOT IN (SELECT Pack FROM c);

-- How fresh each feed is: one row per feed, and one row for every feed a pack declares (Mgg_PackFeed) that nobody registered (State Never: it never ran). The engine's rule (Feed_DataFreshness) says when a
-- feed is late: its newest complete load started more than twice the feed's cadence before the newest load of the store (the data's own date, never the clock). State, first rule that fits:
--   Off      the feed is switched off (Enabled = 0): it is not counted as late or failing.
--   Failing  the newest load of the feed failed (a later good load clears it).
--   Never    no complete load yet.
--   Late     the newest complete load is older than twice the cadence.
--   Fresh    otherwise.
-- AgeVsCadence is the age divided by the cadence (1.0 = one cadence old). AgeText and CadenceText say the same in words.
DROP VIEW IF EXISTS Home_Freshness;
CREATE VIEW Home_Freshness AS
WITH x AS (
    SELECT f.Feed AS Feed, f.Shape AS Shape, f.Enabled AS Enabled, f.CadenceMinutes AS CadenceMinutes, f.LastCompleteStartedUtc AS LastCompleteUtc, f.AgeMinutes AS AgeMinutes,
           f."Rows" AS "Rows", f.LastLoadStatus AS LastLoadStatus, f.LastLoadStartedUtc AS LastLoadUtc, f.LastLoadError AS LastLoadError,
           CASE WHEN f.Enabled = 0 THEN 'Off' WHEN f.LastLoadStatus = 'Failed' THEN 'Failing' WHEN f.LastCompleteLoadId IS NULL THEN 'Never' WHEN f.IsStale = 1 THEN 'Late' ELSE 'Fresh' END AS State
    FROM Feed_DataFreshness f
    UNION ALL
    -- a feed a pack declares (Mgg_PackFeed) that nobody registered: it never ran. One row, State Never, no cadence (the pack feed list is the install's, no load is read).
    SELECT d.Feed, NULL, 1, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'Never'
    FROM (SELECT DISTINCT Feed FROM Mgg_PackFeed) AS d WHERE NOT EXISTS (SELECT 1 FROM Feed AS g WHERE g.Name = d.Feed))
SELECT x.Feed, x.Shape, x.Enabled, x.State,
       CASE x.State WHEN 'Failing' THEN 1 WHEN 'Never' THEN 2 WHEN 'Late' THEN 3 WHEN 'Fresh' THEN 4 ELSE 5 END AS StateSort,
       x.CadenceMinutes, x.LastCompleteUtc, x.AgeMinutes,
       CASE WHEN x.AgeMinutes IS NULL OR x.CadenceMinutes IS NULL OR x.CadenceMinutes = 0 THEN NULL ELSE ROUND(x.AgeMinutes * 1.0 / x.CadenceMinutes, 2) END AS AgeVsCadence,
       CASE WHEN x.AgeMinutes IS NULL THEN 'never' WHEN x.AgeMinutes < 120 THEN x.AgeMinutes || ' min' WHEN x.AgeMinutes < 2880 THEN (x.AgeMinutes / 60) || ' h' ELSE (x.AgeMinutes / 1440) || ' d' END AS AgeText,
       CASE WHEN x.CadenceMinutes IS NULL THEN '' WHEN x.CadenceMinutes < 120 THEN x.CadenceMinutes || ' min' WHEN x.CadenceMinutes < 2880 THEN (x.CadenceMinutes / 60) || ' h' ELSE (x.CadenceMinutes / 1440) || ' d' END AS CadenceText,
       x."Rows" AS "Rows", x.LastLoadStatus, x.LastLoadUtc, x.LastLoadError
FROM x;

-- Did we collect everything: one row per feed.
-- A visit feed has items (one per object, from VisitItem; only items the keys query still returns count, the others are Gone). An item is
--   Collected   when its last successful visit is newer than twice the feed's cadence before the feed's data date (Home_DataDate: its newest load; the data for it is as fresh as the feed is meant to be).
--               A feed that never loaded has no data date: none of its items is collected.
-- An item that is not collected is
--   Missing with a known reason  when the ledger says why: Parked (the collector gave up after repeated errors, Error says why), Failed (the collector
--                                refused the item and said why, Error), or Waiting (never visited yet, in a feed that is moving: its state is Fresh).
--   Missing that needs a look    when the ledger says nothing: parked or failed with no error text, an item that was never visited in a feed that is not
--                                Fresh, or an item whose last visit is older than twice the cadence and that is not parked or failed (it is overdue and nobody says why).
-- An object that was deleted between the list and the call is answered by the collector (a "not found" row in its own table) and counts as Collected here.
-- A feed that is not a visit feed has no items: Unit is 'rows', Collected is the rows of its newest complete load, and nothing is missing at item level (a
-- feed that is late, failing or never loaded is shown by Home_Freshness and the verdict). Note says in words what is missing.
DROP VIEW IF EXISTS Home_Collection;
CREATE VIEW Home_Collection AS
WITH fc AS MATERIALIZED (SELECT f.Name AS Name, strftime('%Y-%m-%dT%H:%M:%SZ', d.DataDateUtc, '-' || (2 * COALESCE(f.CadenceOverride, f.CadenceMinutes)) || ' minutes') AS Cut
                         FROM Feed f LEFT JOIN Home_DataDate d ON d.Feed = f.Name WHERE f.Shape = 'visit'),
     it AS (
    SELECT i.Feed AS Feed,
           CASE WHEN i.Present = 0 THEN 'G'
                WHEN i.LastSuccessUtc >= fc.Cut THEN 'C'
                WHEN i.Status = 'Parked' THEN CASE WHEN COALESCE(i.Error, '') = '' THEN 'PN' ELSE 'P' END
                WHEN i.Status = 'Failed' THEN CASE WHEN COALESCE(i.Error, '') = '' THEN 'FN' ELSE 'F' END
                WHEN i.LastSuccessUtc IS NULL THEN 'W'
                ELSE 'O' END AS K
    FROM VisitItem i JOIN fc ON fc.Name = i.Feed),
     v AS MATERIALIZED (
    SELECT Feed, SUM(CASE WHEN K <> 'G' THEN 1 ELSE 0 END) AS Total, SUM(CASE WHEN K = 'G' THEN 1 ELSE 0 END) AS Gone, SUM(CASE WHEN K = 'C' THEN 1 ELSE 0 END) AS Collected,
           SUM(CASE WHEN K IN ('P', 'PN') THEN 1 ELSE 0 END) AS Parked, SUM(CASE WHEN K IN ('F', 'FN') THEN 1 ELSE 0 END) AS Failed,
           SUM(CASE WHEN K = 'PN' THEN 1 ELSE 0 END) AS ParkedNoText, SUM(CASE WHEN K = 'FN' THEN 1 ELSE 0 END) AS FailedNoText,
           SUM(CASE WHEN K = 'W' THEN 1 ELSE 0 END) AS NeverVisited, SUM(CASE WHEN K = 'O' THEN 1 ELSE 0 END) AS Overdue
    FROM it GROUP BY Feed),
     y AS (
    SELECT h.Feed AS Feed, h.Shape AS Shape, h.State AS State, h.StateSort AS StateSort, h."Rows" AS FeedRows, h.Enabled AS Enabled,
           COALESCE(v.Total, 0) AS Total, COALESCE(v.Gone, 0) AS Gone, COALESCE(v.Collected, 0) AS Collected,
           COALESCE(v.Parked, 0) AS Parked, COALESCE(v.Failed, 0) AS Failed, COALESCE(v.NeverVisited, 0) AS NeverVisited, COALESCE(v.Overdue, 0) AS Overdue,
           COALESCE(v.ParkedNoText, 0) AS ParkedNoText, COALESCE(v.FailedNoText, 0) AS FailedNoText
    FROM Home_Freshness h LEFT JOIN v ON v.Feed = h.Feed)
SELECT y.Feed, y.Shape, y.State, y.StateSort,
       CASE WHEN y.Shape = 'visit' THEN 'items' ELSE 'rows' END AS Unit,
       CASE WHEN y.Shape = 'visit' THEN y.Total ELSE y.FeedRows END AS Total,
       CASE WHEN y.Shape = 'visit' THEN y.Collected ELSE y.FeedRows END AS Collected,
       CASE WHEN y.Shape = 'visit' THEN y.Parked + y.Failed - y.ParkedNoText - y.FailedNoText + CASE WHEN y.State = 'Fresh' THEN y.NeverVisited ELSE 0 END ELSE 0 END AS MissingKnown,
       CASE WHEN y.Shape = 'visit' THEN y.ParkedNoText + y.FailedNoText + CASE WHEN y.State = 'Fresh' THEN 0 ELSE y.NeverVisited END + y.Overdue ELSE 0 END AS MissingLook,
       CASE WHEN y.Shape = 'visit' THEN y.Parked ELSE 0 END AS Parked,
       CASE WHEN y.Shape = 'visit' THEN y.Failed ELSE 0 END AS Failed,
       CASE WHEN y.Shape = 'visit' THEN y.NeverVisited ELSE 0 END AS Waiting,
       CASE WHEN y.Shape = 'visit' THEN y.Overdue ELSE 0 END AS Overdue,
       y.Gone AS Gone,
       CASE WHEN y.Shape = 'visit' AND y.Total > 0 THEN ROUND(100.0 * y.Collected / y.Total, 1) END AS PercentCollected,
       CASE WHEN y.Shape <> 'visit' THEN CASE y.State WHEN 'Never' THEN 'No complete load yet.' WHEN 'Failing' THEN 'The newest load failed.' WHEN 'Late' THEN 'The newest complete load is older than twice the cadence.' ELSE '' END
            ELSE substr(CASE WHEN y.Parked > 0 THEN ', ' || y.Parked || ' parked' ELSE '' END || CASE WHEN y.Failed > 0 THEN ', ' || y.Failed || ' refused' ELSE '' END
                     || CASE WHEN y.NeverVisited > 0 THEN ', ' || y.NeverVisited || ' not visited yet' ELSE '' END || CASE WHEN y.Overdue > 0 THEN ', ' || y.Overdue || ' overdue' ELSE '' END
                     || CASE WHEN y.Gone > 0 THEN ', ' || y.Gone || ' no longer in the list' ELSE '' END
                     || CASE WHEN y.State = 'Late' THEN ', the feed is late: the counts are as of its newest load' ELSE '' END, 3) END AS Note
FROM y
WHERE y.Enabled = 1;

-- One row, the answer to "is the store in order", as a sentence. Disabled feeds are left out of every count.
--   Level  ok (every feed fresh, no item needs a look, no kept result failed), warn (a feed is late or never loaded, or items need a look), bad (a feed is
--          failing or a kept result failed), none (no feed is registered).
--   FeedsToLook  feeds with at least one missing item that needs a look: missing with no reason on record (Home_Collection.MissingLook).
--   FeedsParked  feeds with at least one item the collector gave up on (Parked) or refused (Failed). The ledger has a reason for them, so they are not "needs a look" in the Collection page,
--                but they are not collected either and a person decides: the sentence says so, and the level is at least warn. "Waiting" (not visited yet in a feed that is moving) is not counted.
-- A kept result is "failed" when its last build failed (Mgg_KeptResult.Error); a stale one is only counted (KeptStale), the runner rebuilds it after the next pass.
DROP VIEW IF EXISTS Home_Verdict;
CREATE VIEW Home_Verdict AS
WITH h AS MATERIALIZED (SELECT State, Enabled FROM Home_Freshness),
     c AS (
    SELECT (SELECT COUNT(*) FROM h WHERE Enabled = 1) AS N,
           (SELECT COUNT(*) FROM h WHERE State = 'Fresh') AS Fresh,
           (SELECT COUNT(*) FROM h WHERE State = 'Late') AS Late,
           (SELECT COUNT(*) FROM h WHERE State = 'Failing') AS Failing,
           (SELECT COUNT(*) FROM h WHERE State = 'Never') AS Never,
           (SELECT COUNT(*) FROM h WHERE State = 'Off') AS Off,
           (SELECT COUNT(*) FROM Home_Collection WHERE MissingLook > 0) AS Look,
           (SELECT COUNT(*) FROM Home_Collection WHERE Parked > 0 OR Failed > 0) AS Parked,
           (SELECT COUNT(*) FROM Mgg_KeptResult WHERE COALESCE(Error, '') <> '') AS KeptFailed,
           (SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 1 AND COALESCE(Error, '') = '') AS KeptStale)
SELECT
    CASE WHEN c.N = 0 THEN 'No feed is registered yet.'
         WHEN c.Fresh = c.N AND c.N = 1 THEN 'The only feed is fresh.'
         WHEN c.Fresh = c.N THEN 'All ' || c.N || ' feeds are fresh.'
         ELSE c.Fresh || ' of ' || c.N || ' feeds are fresh (' || substr(CASE WHEN c.Failing > 0 THEN ', ' || c.Failing || ' failing' ELSE '' END || CASE WHEN c.Never > 0 THEN ', ' || c.Never || ' never loaded' ELSE '' END
                                                                         || CASE WHEN c.Late > 0 THEN ', ' || c.Late || ' late' ELSE '' END, 3) || ').' END
    || CASE WHEN c.N = 0 THEN ''
            WHEN c.Look = 0 THEN ' No feed has items that need a look.'
            WHEN c.Look = 1 THEN ' 1 feed has items that need a look.'
            ELSE ' ' || c.Look || ' feeds have items that need a look.' END
    || CASE WHEN c.Parked = 0 THEN '' WHEN c.Parked = 1 THEN ' 1 feed has parked or refused items (a reason is on record; they are not collected).' ELSE ' ' || c.Parked || ' feeds have parked or refused items (a reason is on record; they are not collected).' END
    || CASE WHEN c.KeptFailed = 0 THEN '' WHEN c.KeptFailed = 1 THEN ' 1 kept result failed to build.' ELSE ' ' || c.KeptFailed || ' kept results failed to build.' END AS Verdict,
    CASE WHEN c.N = 0 THEN 'none' WHEN c.Failing > 0 OR c.KeptFailed > 0 THEN 'bad' WHEN c.Late > 0 OR c.Never > 0 OR c.Look > 0 OR c.Parked > 0 THEN 'warn' ELSE 'ok' END AS Level,
    c.N AS Feeds, c.Fresh AS Fresh, c.Late AS Late, c.Failing AS Failing, c.Never AS Never, c.Off AS Off, c.Look AS FeedsToLook, c.KeptFailed AS KeptFailed, c.KeptStale AS KeptStale, c.Parked AS FeedsParked
FROM c;

-- Kept results (docs\reports.md) that are not in order: never built, stale (a feed or setup table is newer than the table) or failed (the last build failed;
-- the old rows stay). AgeMinutes is counted from the start of the last build to the data date of the store (the newest load, Home_DataDate; 0 when the table was built after it: the table is newer than the data). A kept result that is current is not listed.
DROP VIEW IF EXISTS Home_KeptProblem;
CREATE VIEW Home_KeptProblem AS
SELECT k.Report AS Report, k.Name AS Name,
       CASE WHEN COALESCE(k.Error, '') <> '' THEN 'Failed' WHEN k.BuiltUtc IS NULL THEN 'Never built' ELSE 'Stale' END AS State,
       CASE WHEN COALESCE(k.Error, '') <> '' THEN 1 WHEN k.BuiltUtc IS NULL THEN 2 ELSE 3 END AS StateSort,
       k.BuiltUtc AS BuiltUtc,
       CASE WHEN k.BuiltUtc IS NULL THEN NULL ELSE MAX(0, CAST((julianday((SELECT DataDateUtc FROM Home_DataDate WHERE Feed = '')) - julianday(k.BuiltUtc)) * 1440 AS INTEGER)) END AS AgeMinutes,
       k."Rows" AS "Rows", k.Seconds AS Seconds, k.Error AS Error
FROM Mgg_KeptResult k
WHERE k.Stale = 1 OR COALESCE(k.Error, '') <> '';

-- Every owner of every object, as the packs give it (Mgg_Ownership), with the person key in lower case so the same person from different packs is one person.
-- A row without a person key is left out.
DROP VIEW IF EXISTS Home_Owned;
CREATE VIEW Home_Owned AS
SELECT lower(PersonKey) AS PersonKey, PersonName, PersonState, Pack, ObjectType, ObjectKey, ObjectName, OwnerCount, IsSoleOwner
FROM Home_OwnerRows
WHERE PersonKey IS NOT NULL AND PersonKey <> '';

-- One row per person: how many objects the person owns, how many of them alone, in how many packs.
--   PersonState  the worst state any pack reports, in the order Gone, Disabled, Guest, Active; NULL when no pack could tell.
--   A pack gives one row per object and owner (the ownership contract), so the counts are counts of rows.
DROP VIEW IF EXISTS Home_Person;
CREATE VIEW Home_Person AS
SELECT PersonKey, COALESCE(MAX(PersonName), PersonKey) AS PersonName,
       CASE MAX(CASE PersonState WHEN 'Gone' THEN 4 WHEN 'Disabled' THEN 3 WHEN 'Guest' THEN 2 WHEN 'Active' THEN 1 ELSE 0 END)
            WHEN 4 THEN 'Gone' WHEN 3 THEN 'Disabled' WHEN 2 THEN 'Guest' WHEN 1 THEN 'Active' END AS PersonState,
       COUNT(*) AS Owned, SUM(IsSoleOwner) AS SoleOwned, COUNT(DISTINCT Pack) AS Packs, group_concat(DISTINCT Pack) AS PackList
FROM Home_Owned
GROUP BY PersonKey;

-- One row per person, pack and kind of object: how many of that kind the person owns, how many alone.
DROP VIEW IF EXISTS Home_PersonPack;
CREATE VIEW Home_PersonPack AS
SELECT PersonKey, Pack, ObjectType, COUNT(*) AS Owned, SUM(IsSoleOwner) AS SoleOwned
FROM Home_Owned
GROUP BY PersonKey, Pack, ObjectType;

-- The leaver list: people whose state is Disabled or Gone (in any pack) and who still own something. Sole owners first: the objects they own alone are the
-- ones that lose their only owner. LeaverRank is the order (1 = first).
DROP VIEW IF EXISTS Home_Leaver;
CREATE VIEW Home_Leaver AS
SELECT PersonKey, PersonName, PersonState, Owned, SoleOwned, Packs, PackList,
       ROW_NUMBER() OVER (ORDER BY SoleOwned DESC, Owned DESC, PersonName, PersonKey) AS LeaverRank
FROM Home_Person
WHERE PersonState IN ('Disabled', 'Gone');

-- ===== What a figure rests on (docs\reports.md, "What a figure rests on"): two kept tables with engine names, rebuilt after every install, after every load that changes a feed (also a load that failed) and once a day =====

-- The freshness of the feeds of every pack, kept: the SAME columns as the engine view Mgg_PackFreshness, as a table. Pages read THIS name (one cursor); the engine view stays for the readers that exist.
DROP VIEW IF EXISTS Mgg_PackFreshnessKept;
CREATE VIEW Mgg_PackFreshnessKept AS SELECT * FROM Mgg_PackFreshness;

-- The state of every rule that names the feeds it judges from, kept: the columns of the engine view Mgg_RuleState (Pack, Rule, State, Missing) and, appended, Title (the title of the rule as the pack's own rule view
-- says it, Mgg_RuleTitle; NULL when the pack gives none; a page shows it, never the key of the rule), as a table. A page that carries a rule need reads THIS name (one cursor; the live view costs 73), so that a tile
-- can hold a rule state and a second view within the budget of a panel (round 16, asks 58 and 64). The title is here and not in Mgg_RuleState: the rule lists of every pack read that view, and a join to the rule
-- titles of all packs there made the sources of five kept tables too deep for the SQLite of a Grafana data source (3.54.1: 'VIEWs and/or subqueries nested too deep').
DROP VIEW IF EXISTS Mgg_RuleStateKept;
CREATE VIEW Mgg_RuleStateKept AS
SELECT s.Pack AS Pack, s.Rule AS Rule, s.State AS State, s.Missing AS Missing,
       (SELECT MIN(rt.Title) FROM Mgg_RuleTitle AS rt WHERE rt.Pack = s.Pack COLLATE NOCASE AND rt.Rule = s.Rule COLLATE NOCASE) AS Title
FROM Mgg_RuleState AS s;

-- One row per report view AND feed it rests on (round 16, asks 57, 60, 63): the truth is per figure, a view is only as complete as the feeds behind the figure a tile draws. A tile tests the row of the one feed
-- its figure stands on (Pack, View, Feed), where Mgg_ViewBasis (below, built from this table, so the two agree) gives one verdict per view.
--   View, Pack     the view and its pack
--   Feed           the feed (Mgg_ViewFeed: the landing tables the view reads, through the views and kept tables it reads); a view that reads no feed has no row here
--   Role           main (the feed the figure of the view is about: reports\<pack>\basis.txt, or derived), other (the view needs it), evidence (the view uses it where it can: an evidence-only landing table of the pack,
--                  Mgg_PackFeed Role evidence: the usage reports behind a use check, the sources behind "is it used"); a feed is evidence for ONE view when only an evidence-only table of it is read
--   FeedTitle      the feed in words (Mgg_FeedWord, reports\engine\feed-words.txt); the feed name where there is no title
--   Collected      complete (a complete load exists), partial (no complete load, a partial one with rows) or none
--   HasCompleteLoad 1 when a complete load exists
--   State          the same in words: read, read in part, never attempted (no Feed row), not read (attempted: failed, abandoned or only running)
--   Sentence       what a page says next to the figure when the feed is not complete (NULL when it is); for the main feed: there is no figure
DROP VIEW IF EXISTS Mgg_ViewFeedState;
CREATE VIEW Mgg_ViewFeedState AS
WITH fs AS MATERIALIZED (SELECT x.Feed AS Feed, CASE WHEN EXISTS (SELECT 1 FROM "Load" AS lc WHERE lc.Feed = x.Feed AND lc.Status = 'Complete') THEN 'complete'
                                                      WHEN EXISTS (SELECT 1 FROM "Load" AS lp WHERE lp.Feed = x.Feed AND lp.Status = 'Partial' AND COALESCE(lp."Rows", 0) > 0) THEN 'partial' ELSE 'none' END AS S,
                                EXISTS (SELECT 1 FROM Feed AS fd WHERE fd.Name = x.Feed) AS Reg
                         FROM (SELECT DISTINCT Feed FROM Mgg_ViewFeed WHERE Feed <> '') AS x),
     v AS MATERIALIZED (SELECT vf.Pack AS Pack, vf.ViewName AS ViewName, vf.Feed AS Feed, vf.IsMain AS IsMain, COALESCE(fs.S, 'none') AS S, COALESCE(fs.Reg, 0) AS Reg,
                               COALESCE(w.Title, vf.Feed) AS T, w.MissingSentence AS Ms
                        FROM Mgg_ViewFeed AS vf LEFT JOIN fs ON fs.Feed = vf.Feed LEFT JOIN Mgg_FeedWord AS w ON w.Feed = vf.Feed WHERE vf.Feed <> '')
SELECT ViewName AS "View", Pack AS Pack, Feed AS Feed, CASE IsMain WHEN 1 THEN 'main' WHEN 2 THEN 'evidence' ELSE 'other' END AS Role, T AS FeedTitle, S AS Collected,
       CASE WHEN S = 'complete' THEN 1 ELSE 0 END AS HasCompleteLoad,
       CASE WHEN S = 'complete' THEN 'read' WHEN S = 'partial' THEN 'read in part' WHEN Reg = 0 THEN 'never attempted' ELSE 'not read' END AS State,
       CASE WHEN S = 'complete' THEN NULL
            WHEN S = 'partial' THEN upper(substr(T, 1, 1)) || substr(T, 2) || ' was read only in part; the figure counts what was read'
            WHEN IsMain = 1 THEN upper(substr(T, 1, 1)) || substr(T, 2) || ' was not read; there is no figure'
            ELSE COALESCE(NULLIF(Ms, ''), upper(substr(T, 1, 1)) || substr(T, 2) || ' was not read; the figure leaves it out') END AS Sentence
FROM v;

-- One row per report view that a page can read, in every pack: does the figure of that view rest on data that was collected? A page tile tests ONE row of this table (or, for one figure of a view that rests
-- on several feeds, the row of its feed in Mgg_ViewFeedState). Built from Mgg_ViewFeedState, so the two agree.
--   View, Pack      the view and its pack ('home' views rest on the main feed of every installed pack)
--   MainFeed        the feed the figure of the view is about (derived from the views it reads; declared in reports\<pack>\basis.txt where it cannot be derived); '' = the view rests on no single feed
--   FeedsNeeded     the feeds the view rests on, evidence feeds included (Mgg_ViewFeed)
--   FeedsMissing    of those, the feeds with no completed load: never attempted, failed, abandoned, running only, or only partly loaded
--   MissingFeeds    their names in words (Mgg_FeedWord, reports\engine\feed-words.txt), comma separated; the feed name where there is no title
--   Basis           'complete' (every feed it rests on has a completed load), 'partial' (the main feed is complete or partly loaded and another feed it rests on, evidence included, is missing or partly loaded; or, for a view
--                   without a main feed, some feeds are missing) or 'not collected' (the main feed has no completed load and no partial one; or, without a main feed, every feed is missing). A view that rests on evidence
--                   feeds only (a view that says itself what was read) is complete.
--   Sentence        plain words for the page: what was not read and what the figure then counts; '' when the basis is complete
--   FeedsPartial    of the missing feeds, those that were read in part (a partial load with rows)
--   EvidenceMissing of the missing feeds, the evidence feeds (a use check, a source that is used where it can be)
--   Short           two or three words for a tile that has no room for the Sentence (Grafana draws the Sentence in the panel description): 'Not collected' for not collected, 'Partly collected' for partial; NULL when complete
-- Never 0 for a figure that was never collected: a page says Sentence next to the figure, or shows no figure when Basis is 'not collected'.
DROP VIEW IF EXISTS Mgg_ViewBasis;
CREATE VIEW Mgg_ViewBasis AS
WITH vv AS MATERIALIZED (SELECT DISTINCT Pack AS Pack, ViewName AS ViewName FROM Mgg_ViewFeed),
     g AS MATERIALIZED (SELECT Pack, "View" AS ViewName,
                               MAX(CASE WHEN Role = 'main' THEN Feed END) AS MainFeed, MAX(CASE WHEN Role = 'main' THEN Collected END) AS MainS,
                               COUNT(*) AS Needed, SUM(Collected <> 'complete') AS Missing, SUM(Collected = 'partial') AS Part,
                               SUM(Role <> 'evidence') AS ReqNeeded, SUM(Role <> 'evidence' AND Collected <> 'complete') AS ReqMissing, SUM(Role <> 'evidence' AND Collected = 'partial') AS ReqPart,
                               SUM(Role = 'evidence' AND Collected <> 'complete') AS EvMissing,
                               group_concat(CASE WHEN Collected <> 'complete' THEN FeedTitle END, ', ' ORDER BY CASE Role WHEN 'main' THEN 0 WHEN 'other' THEN 1 ELSE 2 END, Feed) AS Names,
                               group_concat(Sentence, '. ' ORDER BY CASE Role WHEN 'main' THEN 0 WHEN 'other' THEN 1 ELSE 2 END, Feed) AS Sentences,
                               MAX(CASE WHEN Role = 'main' THEN Sentence END) AS MainSentence
                        FROM Mgg_ViewFeedState GROUP BY Pack, "View")
SELECT vv.ViewName AS "View", vv.Pack AS Pack, COALESCE(g.MainFeed, '') AS MainFeed, COALESCE(g.Needed, 0) AS FeedsNeeded, COALESCE(g.Missing, 0) AS FeedsMissing, COALESCE(g.Names, '') AS MissingFeeds,
       CASE WHEN COALESCE(g.ReqNeeded, 0) = 0 THEN 'complete'
            WHEN g.MainFeed IS NOT NULL THEN CASE WHEN g.MainS = 'none' THEN 'not collected' WHEN g.MainS = 'partial' OR g.Missing > 0 THEN 'partial' ELSE 'complete' END
            WHEN g.ReqMissing = 0 THEN CASE WHEN g.EvMissing > 0 THEN 'partial' ELSE 'complete' END
            WHEN g.ReqMissing = g.ReqNeeded AND g.ReqPart = 0 THEN 'not collected' ELSE 'partial' END AS Basis,
       CASE WHEN COALESCE(g.ReqNeeded, 0) = 0 OR g.Missing = 0 THEN ''
            WHEN g.MainFeed IS NOT NULL AND g.MainS = 'none' THEN g.MainSentence || '.'
            ELSE COALESCE(g.Sentences, '') || '.' END AS Sentence,
       COALESCE(g.Part, 0) AS FeedsPartial, COALESCE(g.EvMissing, 0) AS EvidenceMissing,
       CASE WHEN COALESCE(g.ReqNeeded, 0) = 0 OR g.Missing = 0 THEN NULL
            WHEN g.MainFeed IS NOT NULL AND g.MainS = 'none' THEN 'Not collected'
            WHEN g.MainFeed IS NULL AND g.ReqMissing = g.ReqNeeded AND g.ReqPart = 0 THEN 'Not collected'
            ELSE 'Partly collected' END AS Short
FROM vv LEFT JOIN g ON g.Pack = vv.Pack AND g.ViewName = vv.ViewName;
