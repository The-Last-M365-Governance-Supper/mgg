-- Engine tables and fixed views. Schema version 1.
-- Every statement can run again on an existing database (IF NOT EXISTS; views are dropped and recreated).
-- Times are ISO 8601 UTC text with Z (yyyy-MM-ddTHH:mm:ssZ). Landing tables are not here: the sink creates them.

CREATE TABLE IF NOT EXISTS Meta (
    "Key"   TEXT NOT NULL PRIMARY KEY,
    "Value" TEXT
);

INSERT INTO Meta ("Key", "Value")
SELECT 'SchemaVersion', '1'
WHERE NOT EXISTS (SELECT 1 FROM Meta WHERE "Key" = 'SchemaVersion');

-- One row per collector. Register-MggFeed owns every column except Enabled and CadenceOverride (operator settings).
CREATE TABLE IF NOT EXISTS Feed (
    Name            TEXT    NOT NULL PRIMARY KEY,
    Shape           TEXT    NOT NULL,              -- sweep | visit | delta
    Connector       TEXT    NOT NULL,
    CadenceMinutes  INTEGER NOT NULL,              -- from the collector header
    CadenceOverride INTEGER,                       -- operator; NULL = use CadenceMinutes
    MaxAttempts     INTEGER NOT NULL DEFAULT 3,
    Tables          TEXT    NOT NULL DEFAULT '',   -- declared tables, comma separated
    KeysSql         TEXT,
    Description     TEXT,
    Enabled         INTEGER NOT NULL DEFAULT 1,    -- operator
    RegisteredUtc   TEXT    NOT NULL,
    UpdatedUtc      TEXT    NOT NULL,
    Identity        TEXT,                          -- delta feeds: 'Table(col, col), Table(col)' from the header. Added to older databases on open (Update-MggSchema).
    Indexes         TEXT,                          -- join-key indexes from the header and the config: 'Table(col), Table(col, col)'. Added to older databases on open (Update-MggSchema).
    Completeness    TEXT                           -- list | loop | rolling (the collector header, docs\completeness.md); NULL = from the shape (visit = loop, else list) until the feed is registered again. Added to older databases on open (Update-MggSchema).
);

-- Which feed owns a landing table. Written by the sink on the first write.
CREATE TABLE IF NOT EXISTS FeedTable (
    Feed       TEXT NOT NULL,
    TableName  TEXT NOT NULL COLLATE NOCASE PRIMARY KEY,
    CreatedUtc TEXT NOT NULL
);

-- The ledger: one row per run of a collector.
CREATE TABLE IF NOT EXISTS "Load" (
    LoadId      INTEGER PRIMARY KEY AUTOINCREMENT,
    Feed        TEXT    NOT NULL,
    Status      TEXT    NOT NULL,                  -- Running | Complete | Partial | Failed | Abandoned | Held (a sweep that shrank below the share of the previous Complete load: kept out of the _Current views until accepted, see Error)
    StartedUtc  TEXT    NOT NULL,
    EndedUtc    TEXT,
    "Rows"      INTEGER,
    ItemsTotal  INTEGER,
    ItemsDone   INTEGER,
    ItemsFailed INTEGER,
    Error       TEXT,
    IsBaseline  INTEGER NOT NULL DEFAULT 0,        -- delta feeds: 1 = the load started with empty state (a full load). Added to older databases on open (Update-MggSchema).
    Host        TEXT,                              -- the machine that started the load; NULL for loads made before this column existed. Added to older databases on open (Update-MggSchema).
    ErrorCode   TEXT,                              -- the service's own error code of the failure (Graph error.code, SharePoint odata.error.code), next to Error. Added to older databases on open.
    ErrorStatus INTEGER                            -- the HTTP status of that failure
);

CREATE INDEX IF NOT EXISTS IX_Load_Feed ON "Load" (Feed, Status, LoadId);

-- The machines runners run on. A runner registers its host at start and touches LastSeenUtc each pass. Enabled = 0: the runner on that host does no
-- collection (an operator's setting, made in the console). Name compares without regard to case. Added to older databases on open (Update-MggSchema).
CREATE TABLE IF NOT EXISTS "Host" (
    Name         TEXT    NOT NULL COLLATE NOCASE PRIMARY KEY,
    FirstSeenUtc TEXT    NOT NULL,
    LastSeenUtc  TEXT    NOT NULL,
    Enabled      INTEGER NOT NULL DEFAULT 1,
    Note         TEXT,
    ChangedUtc   TEXT,
    ChangedBy    TEXT
);

-- One row per item of a visit feed.
CREATE TABLE IF NOT EXISTS VisitItem (
    Feed           TEXT    NOT NULL,
    ItemKey        TEXT    NOT NULL,
    Status         TEXT    NOT NULL,               -- Queued | Running | Done | Failed | Parked
    Attempts       INTEGER NOT NULL DEFAULT 0,
    DueUtc         TEXT    NOT NULL,
    Present        INTEGER NOT NULL DEFAULT 1,     -- 0 = the keys query no longer returns it
    FirstSeenUtc   TEXT    NOT NULL,
    LastAttemptUtc TEXT,
    LastSuccessUtc TEXT,
    LastLoadId     INTEGER,                        -- load of the last successful visit
    Error          TEXT,
    ErrorCode      TEXT,                           -- the service's own error code of the last failure (NULL after a success), next to Error. Added to older databases on open.
    ErrorStatus    INTEGER,                        -- the HTTP status of that failure
    PRIMARY KEY (Feed, ItemKey)
);

CREATE INDEX IF NOT EXISTS IX_VisitItem_Due ON VisitItem (Feed, Present, DueUtc);

-- Work table of Sync-MggVisitItems: the keys just returned. Empty between calls.
CREATE TABLE IF NOT EXISTS VisitKeyStage (
    Feed    TEXT NOT NULL,
    ItemKey TEXT NOT NULL,
    PRIMARY KEY (Feed, ItemKey)
);

-- Setup rows: which property keys become columns of a pivot view.
CREATE TABLE IF NOT EXISTS PropertySetup (
    SetupName   TEXT    NOT NULL,
    Source      TEXT    NOT NULL,
    PropertyKey TEXT    NOT NULL COLLATE NOCASE,
    OutputName  TEXT    NOT NULL,
    Enabled     INTEGER NOT NULL DEFAULT 1,
    PRIMARY KEY (Source, PropertyKey)
);

-- Per feed: is the data fresh. Age is counted from the start of the newest Complete load.
DROP VIEW IF EXISTS Feed_Freshness;
CREATE VIEW Feed_Freshness AS
SELECT
    f.Name                                             AS Feed,
    f.Shape                                            AS Shape,
    f.Enabled                                          AS Enabled,
    COALESCE(f.CadenceOverride, f.CadenceMinutes)      AS CadenceMinutes,
    c.LoadId                                           AS LastCompleteLoadId,
    c.StartedUtc                                       AS LastCompleteStartedUtc,
    c.EndedUtc                                         AS LastCompleteEndedUtc,
    CAST((julianday('now') - julianday(c.StartedUtc)) * 1440 AS INTEGER) AS AgeMinutes,
    CASE
        WHEN c.LoadId IS NULL THEN 1
        WHEN (julianday('now') - julianday(c.StartedUtc)) * 1440 > 2 * COALESCE(f.CadenceOverride, f.CadenceMinutes) THEN 1
        ELSE 0
    END                                                AS IsStale,
    c."Rows"                                           AS "Rows",
    l.LoadId                                           AS LastLoadId,
    l.Status                                           AS LastLoadStatus,
    l.StartedUtc                                       AS LastLoadStartedUtc,
    l.Error                                            AS LastLoadError,
    -- IsHeld: the newest load of the feed is HELD (a sweep that came back with far fewer rows than the previous Complete load): the data shown is still the previous load's, the reason is in Note.
    CASE WHEN l.Status = 'Held' THEN 1 ELSE 0 END      AS IsHeld,
    -- Visit feeds: the items whose last good read is older than the stale limit (Meta 'VisitStaleDays', default 14 days). Their rows are kept (a failing item keeps its last good rows); this says how old they are.
    COALESCE(s.N, 0)                                   AS StaleItems,
    s.Oldest                                           AS OldestStaleAsOfUtc,
    COALESCE((SELECT CAST(m."Value" AS REAL) FROM Meta AS m WHERE m."Key" = 'VisitStaleDays'), 14) AS StaleItemDays,
    -- Note: one plain sentence for the two cases above (NULL when there is nothing to say).
    -- Completeness: what the feed is, list (must be whole), loop (arrives over time, per item) or rolling (very large, never a full set): the collector header; derived from the shape when not stored.
    COALESCE(f.Completeness, CASE WHEN f.Shape = 'visit' THEN 'loop' ELSE 'list' END) AS Completeness,
    NULLIF(TRIM(COALESCE(CASE WHEN l.Status = 'Held' THEN l.Error END, '') ||
        CASE WHEN COALESCE(s.N, 0) > 0 THEN ' ' || s.N || ' item(s) of this feed show data that is more than ' || CAST(COALESCE((SELECT CAST(m2."Value" AS REAL) FROM Meta AS m2 WHERE m2."Key" = 'VisitStaleDays'), 14) AS INTEGER) ||
             ' days old; the oldest is as of ' || s.Oldest || ' (the last good read of that item: its rows are kept, but the item keeps failing or is not reached).' ELSE '' END), '') AS Note
FROM Feed AS f
LEFT JOIN "Load" AS c ON c.LoadId = (SELECT MAX(x.LoadId) FROM "Load" AS x WHERE x.Feed = f.Name AND x.Status = 'Complete')
LEFT JOIN "Load" AS l ON l.LoadId = (SELECT MAX(y.LoadId) FROM "Load" AS y WHERE y.Feed = f.Name)
LEFT JOIN (SELECT v.Feed AS Feed, COUNT(*) AS N, MIN(v.LastSuccessUtc) AS Oldest FROM VisitItem AS v
           WHERE v.Present = 1 AND v.LastSuccessUtc IS NOT NULL
             AND (julianday('now') - julianday(v.LastSuccessUtc)) > COALESCE((SELECT CAST(m3."Value" AS REAL) FROM Meta AS m3 WHERE m3."Key" = 'VisitStaleDays'), 14)
           GROUP BY v.Feed) AS s ON s.Feed = f.Name;

-- The same view as Feed_Freshness, counted from the data's own date and not from the clock: "now" is the start of the newest load of the store that completed (or was partial with rows), the same
-- date as Home_DataDate with Feed = ''. A feed is Late here when its newest complete load is more than twice its cadence older than the newest load of any feed. The same store then says the same
-- thing on every day it is read (tests\Test-NoClock.ps1, part F). Every report view reads THIS view; Feed_Freshness (the clock) is for the runner, the console and the notifier: they say that collection stopped.
DROP VIEW IF EXISTS Feed_DataFreshness;
CREATE VIEW Feed_DataFreshness AS
WITH n AS MATERIALIZED (SELECT MAX(StartedUtc) AS T FROM "Load" WHERE Status = 'Complete' OR (Status = 'Partial' AND COALESCE("Rows", 0) > 0))
SELECT
    f.Name                                             AS Feed,
    f.Shape                                            AS Shape,
    f.Enabled                                          AS Enabled,
    COALESCE(f.CadenceOverride, f.CadenceMinutes)      AS CadenceMinutes,
    c.LoadId                                           AS LastCompleteLoadId,
    c.StartedUtc                                       AS LastCompleteStartedUtc,
    c.EndedUtc                                         AS LastCompleteEndedUtc,
    CAST((julianday(n.T) - julianday(c.StartedUtc)) * 1440 AS INTEGER) AS AgeMinutes,
    CASE
        WHEN c.LoadId IS NULL THEN 1
        WHEN (julianday(n.T) - julianday(c.StartedUtc)) * 1440 > 2 * COALESCE(f.CadenceOverride, f.CadenceMinutes) THEN 1
        ELSE 0
    END                                                AS IsStale,
    c."Rows"                                           AS "Rows",
    l.LoadId                                           AS LastLoadId,
    l.Status                                           AS LastLoadStatus,
    l.StartedUtc                                       AS LastLoadStartedUtc,
    l.Error                                            AS LastLoadError,
    -- IsHeld: the newest load of the feed is HELD (a sweep that came back with far fewer rows than the previous Complete load): the data shown is still the previous load's, the reason is in Note.
    CASE WHEN l.Status = 'Held' THEN 1 ELSE 0 END      AS IsHeld,
    -- Visit feeds: the items whose last good read is older than the stale limit (Meta 'VisitStaleDays', default 14 days). Their rows are kept (a failing item keeps its last good rows); this says how old they are.
    COALESCE(s.N, 0)                                   AS StaleItems,
    s.Oldest                                           AS OldestStaleAsOfUtc,
    COALESCE((SELECT CAST(m."Value" AS REAL) FROM Meta AS m WHERE m."Key" = 'VisitStaleDays'), 14) AS StaleItemDays,
    -- Note: one plain sentence for the two cases above (NULL when there is nothing to say).
    -- Completeness: what the feed is, list (must be whole), loop (arrives over time, per item) or rolling (very large, never a full set): the collector header; derived from the shape when not stored.
    COALESCE(f.Completeness, CASE WHEN f.Shape = 'visit' THEN 'loop' ELSE 'list' END) AS Completeness,
    NULLIF(TRIM(COALESCE(CASE WHEN l.Status = 'Held' THEN l.Error END, '') ||
        CASE WHEN COALESCE(s.N, 0) > 0 THEN ' ' || s.N || ' item(s) of this feed show data that is more than ' || CAST(COALESCE((SELECT CAST(m2."Value" AS REAL) FROM Meta AS m2 WHERE m2."Key" = 'VisitStaleDays'), 14) AS INTEGER) ||
             ' days old; the oldest is as of ' || s.Oldest || ' (the last good read of that item: its rows are kept, but the item keeps failing or is not reached).' ELSE '' END), '') AS Note
FROM Feed AS f
CROSS JOIN n
LEFT JOIN "Load" AS c ON c.LoadId = (SELECT MAX(x.LoadId) FROM "Load" AS x WHERE x.Feed = f.Name AND x.Status = 'Complete')
LEFT JOIN "Load" AS l ON l.LoadId = (SELECT MAX(y.LoadId) FROM "Load" AS y WHERE y.Feed = f.Name)
LEFT JOIN (SELECT v.Feed AS Feed, COUNT(*) AS N, MIN(v.LastSuccessUtc) AS Oldest FROM VisitItem AS v
           WHERE v.Present = 1 AND v.LastSuccessUtc IS NOT NULL
             AND (julianday((SELECT T FROM n)) - julianday(v.LastSuccessUtc)) > COALESCE((SELECT CAST(m3."Value" AS REAL) FROM Meta AS m3 WHERE m3."Key" = 'VisitStaleDays'), 14)
           GROUP BY v.Feed) AS s ON s.Feed = f.Name;

-- Per visit feed: where the items stand. Only items the keys query still returns (Present = 1) are counted.
DROP VIEW IF EXISTS Visit_Freshness;
CREATE VIEW Visit_Freshness AS
SELECT
    f.Name                                                                             AS Feed,
    COALESCE(SUM(CASE WHEN v.Present = 1 THEN 1 ELSE 0 END), 0)                        AS ItemsPresent,
    COALESCE(SUM(CASE WHEN v.Present = 1 AND v.Status = 'Done'   THEN 1 ELSE 0 END), 0) AS ItemsDone,
    COALESCE(SUM(CASE WHEN v.Present = 1 AND v.Status = 'Queued' THEN 1 ELSE 0 END), 0) AS ItemsQueued,
    COALESCE(SUM(CASE WHEN v.Present = 1 AND v.Status = 'Failed' THEN 1 ELSE 0 END), 0) AS ItemsFailed,
    COALESCE(SUM(CASE WHEN v.Present = 1 AND v.Status = 'Parked' THEN 1 ELSE 0 END), 0) AS ItemsParked,
    COALESCE(SUM(CASE WHEN v.Present = 1 AND v.LastSuccessUtc IS NULL THEN 1 ELSE 0 END), 0) AS ItemsNeverSucceeded,
    MIN(CASE WHEN v.Present = 1 THEN v.LastSuccessUtc END)                             AS OldestSuccessUtc
FROM Feed AS f
LEFT JOIN VisitItem AS v ON v.Feed = f.Name
WHERE f.Shape = 'visit'
GROUP BY f.Name;

-- The publish hook (DESIGN.md section 14): one row per load that is owed to, or was handed to, the configured publisher.
-- Empty and unused without a `publish` block in the config. Added to older databases on open (Update-MggSchema).
CREATE TABLE IF NOT EXISTS Publish (
    LoadId     INTEGER NOT NULL PRIMARY KEY,
    Feed       TEXT    NOT NULL,
    Provider   TEXT    NOT NULL,                   -- the publisher's name (built-in name or module file name) at the last attempt
    Status     TEXT    NOT NULL,                   -- Pending | Complete | Failed | Superseded
    Attempts   INTEGER NOT NULL DEFAULT 0,         -- failed attempts so far
    "Rows"     INTEGER,                            -- rows the publisher reported for the load
    StartedUtc TEXT,                               -- start of the last attempt
    EndedUtc   TEXT,                               -- end of the last attempt, or when the row was superseded
    Error      TEXT
);

CREATE INDEX IF NOT EXISTS IX_Publish_Feed ON Publish (Feed, Status, LoadId);

-- Per feed: is its newest publishable load published (Complete; for a visit feed also Partial with rows). LastPublishedLoadId = the newest load the publisher took; Owed = loads still waiting or failed.
DROP VIEW IF EXISTS Publish_Freshness;
CREATE VIEW Publish_Freshness AS
SELECT
    f.Name                                             AS Feed,
    c.LoadId                                           AS LastCompleteLoadId,
    c.EndedUtc                                         AS LastCompleteEndedUtc,
    p.Provider                                         AS Provider,
    p.Status                                           AS PublishStatus,
    CASE WHEN p.Status = 'Complete' THEN 1 ELSE 0 END  AS IsPublished,
    p.Attempts                                         AS Attempts,
    p."Rows"                                           AS "Rows",
    p.EndedUtc                                         AS PublishEndedUtc,
    p.Error                                            AS LastError,
    (SELECT MAX(x.LoadId) FROM Publish AS x WHERE x.Feed = f.Name AND x.Status = 'Complete') AS LastPublishedLoadId,
    (SELECT COUNT(*) FROM Publish AS y WHERE y.Feed = f.Name AND y.Status IN ('Pending', 'Failed')) AS Owed
FROM Feed AS f
LEFT JOIN "Load" AS c ON c.LoadId = (SELECT MAX(z.LoadId) FROM "Load" AS z WHERE z.Feed = f.Name AND (z.Status = 'Complete' OR (f.Shape = 'visit' AND z.Status = 'Partial' AND COALESCE(z."Rows", 0) > 0)))
LEFT JOIN Publish AS p ON p.LoadId = c.LoadId;

-- Kept results (docs\reports.md): the views of a report pack that are kept as tables. One row per kept view. Written by the report installer
-- and by Update-MggKeptResults; added to older databases on open (Update-MggSchema).
--   Landing, SetupKeys  what the table depends on: lower-case landing table names and Meta keys SetupTableUtc:<Name>, comma separated
--   Indexes             the indexes of kept.txt, '(ColA, ColB); (ColC)'
--   BuiltUtc            when the last build STARTED (yyyy-MM-ddTHH:mm:ss.fffZ); NULL = never built
--   AfterLoadId         every load with a higher id than this is newer than the table (loads still running at the start count as newer)
CREATE TABLE IF NOT EXISTS KeptResult (
    Name        TEXT    NOT NULL PRIMARY KEY,
    Report      TEXT    NOT NULL,
    Position    INTEGER NOT NULL,
    Landing     TEXT    NOT NULL DEFAULT '',
    SetupKeys   TEXT    NOT NULL DEFAULT '',
    Indexes     TEXT    NOT NULL DEFAULT '',
    BuiltUtc    TEXT,
    "Rows"      INTEGER,
    Seconds     REAL,
    AfterLoadId INTEGER,
    Error       TEXT,
    ErrorUtc    TEXT
);

-- What a figure rests on (docs\reports.md, "What a figure rests on"). Three small tables the report installer fills; none is ever filled by a load.
--   Mgg_PackFeed   the feeds a pack reads, known WITHOUT any load: one row per pack, feed and landing table, from the collector headers (collectors\*.ps1, tables:) and the pack's landing-tables.txt.
--                  Role: main (the pack's main feed, reports\<pack>\basis.txt), evidence (every table of the feed in this pack is marked "# evidence-only") or other. A feed that never ran has no Feed row
--                  and no Load row, but it is here: it is the reason "never attempted" is not read as "nothing to report".
--   Mgg_ViewFeed   the feeds a report view rests on, derived at install from the landing tables its definition reads, through the views and kept tables it reads (evidence-only tables do not count).
--                  IsMain 1 = the main feed of the view (derived, or declared in reports\<pack>\basis.txt), 2 = a feed the view uses only through an evidence-only table of the pack (used where it can: it never makes the view 'not collected'); Feed '' = the view reads no feed.
--   Mgg_FeedWord   a feed in words: Title (a few words, as a sentence says it) and MissingSentence (what a page says when the feed was not read; empty = the generic sentence), from reports\engine\feed-words.txt.
CREATE TABLE IF NOT EXISTS Mgg_PackFeed (
    Pack       TEXT NOT NULL,
    Feed       TEXT NOT NULL,
    TableName  TEXT NOT NULL,
    Role       TEXT NOT NULL,
    PRIMARY KEY (Pack, Feed, TableName)
);
CREATE TABLE IF NOT EXISTS Mgg_ViewFeed (
    Pack       TEXT NOT NULL,
    ViewName   TEXT NOT NULL,
    Feed       TEXT NOT NULL DEFAULT '',
    IsMain     INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (Pack, ViewName, Feed)
);
--   Mgg_RuleFeed   the feeds a rule judges from (reports\<pack>\rule-feeds.txt, 'RULE: feed, feed|feed'): a comma is AND, a bar is OR (Clause numbers the AND parts: a clause is met when any feed in it has a completed load, for a fact two sources can tell).
--                  A rule with an unmet clause is not evaluated: it gives no finding (a not-read input never satisfies a rule) and Mgg_RuleState says so.
--                  Soft 1 (written "~feed" in the file): a feed the rule uses only to leave some objects out (shared mailboxes, say). A clause made of soft feeds only that has no completed load makes the rule Partial (findings still given), never Not collected.
CREATE TABLE IF NOT EXISTS Mgg_RuleFeed (
    Pack       TEXT NOT NULL,
    Rule       TEXT NOT NULL,
    Clause     INTEGER NOT NULL DEFAULT 0,
    Feed       TEXT NOT NULL,
    Soft       INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (Pack, Rule, Clause, Feed)
);
CREATE TABLE IF NOT EXISTS Mgg_FeedWord (
    Feed            TEXT NOT NULL PRIMARY KEY,
    Title           TEXT NOT NULL,
    MissingSentence TEXT
);

-- Stale = 1 when the table was never built, a feed that writes one of its landing tables finished a load after it (a delta load only when it
-- carried rows, a partial load only when it carried rows), or a setup table it reads was imported after it.
-- A table that depends on EVERYTHING (Landing '*', SetupKeys '*': the home page's copies of the engine's contract views, which read every pack) is stale after any complete load that carried
-- rows and after any setup import; it is built after every other kept table (Get-MggKeptResult).
DROP VIEW IF EXISTS Mgg_KeptResult;
CREATE VIEW Mgg_KeptResult AS
SELECT
    k.Report                                           AS Report,
    k.Name                                             AS Name,
    k.BuiltUtc                                         AS BuiltUtc,
    k."Rows"                                           AS "Rows",
    k.Seconds                                          AS Seconds,
    CASE
        WHEN k.BuiltUtc IS NULL OR k.AfterLoadId IS NULL THEN 1
        WHEN EXISTS (
            SELECT 1 FROM "Load" AS l
            INNER JOIN Feed AS f ON f.Name = l.Feed
            INNER JOIN FeedTable AS t ON t.Feed = l.Feed
            WHERE l.LoadId > k.AfterLoadId
              AND (k.Landing = '*' OR instr(',' || k.Landing || ',', ',' || lower(t.TableName) || ',') > 0)
              AND ((l.Status = 'Complete' AND (f.Shape <> 'delta' OR COALESCE(l."Rows", 0) > 0))
                   OR (l.Status = 'Partial' AND COALESCE(l."Rows", 0) > 0))
        ) THEN 1
        -- the status tables (pack status, status and verdict of every pack, the basis of the report views, the kept copy of the freshness) also read what a load that did NOT complete says:
        -- a feed that failed, was abandoned or is held after the build changes "never completed" and "failing"
        WHEN (k.Name LIKE '%\_PackStatus' ESCAPE '\' OR k.Name LIKE '%\_Status' ESCAPE '\' OR k.Name LIKE '%\_Verdict' ESCAPE '\' OR k.Name IN ('Mgg_ViewBasis', 'Mgg_ViewFeedState', 'Mgg_PackFreshnessKept', 'Mgg_RuleStateKept')) AND EXISTS (
            SELECT 1 FROM "Load" AS l2
            WHERE l2.LoadId > k.AfterLoadId AND l2.Status IN ('Failed', 'Abandoned', 'Held')
              AND (k.Landing = '*' OR EXISTS (SELECT 1 FROM Mgg_PackFeed AS pf WHERE pf.Pack = k.Report AND pf.Feed = l2.Feed))
        ) THEN 1
        WHEN EXISTS (SELECT 1 FROM Meta AS m WHERE m."Value" > k.BuiltUtc AND (instr(',' || k.SetupKeys || ',', ',' || lower(m."Key") || ',') > 0 OR (k.SetupKeys = '*' AND m."Key" LIKE 'setuptableutc:%'))) THEN 1
        ELSE 0
    END                                                AS Stale,
    k.Error                                            AS Error
FROM KeptResult AS k;

-- Which feeds a report pack reads, and are they fresh: one row per pack and feed. The pack's landing tables are the ones its kept results depend on
-- (KeptResult.Landing, from landing-tables.txt); the feed behind a table is the one that owns it (FeedTable) or declares it (Feed.Tables).
--   Pack            the report pack (KeptResult.Report); only packs with a kept.txt appear
--   Feed            the feed; NULL when no registered feed writes the table (State 'No feed'): the pack reads a table nobody fills
--   Tables          the landing tables of the pack that this feed fills (lower case, comma separated)
--   State           as Home_Freshness: Off, Failing, Never, Late, Fresh; or 'No feed'
--   LastCompleteUtc, AgeMinutes, CadenceMinutes, LastLoadStatus   from Feed_Freshness
--   Completeness (list, loop or rolling: what the feed is; a list is the kind whose newest load, when it Failed or is Held, makes the finding history of the pack wait: HeldFeed)
--   IsHeld (1 = the newest load of the feed is held: it shrank below the share of the previous Complete load, see Note), StaleItems and OldestStaleAsOfUtc (visit feeds: items whose last good
--   read is older than StaleItemDays, Meta VisitStaleDays, default 14; their rows are kept), Note (one sentence for those two cases, NULL otherwise)   from Feed_Freshness
--   Evidence        1 when every table of the pack that this feed fills is marked "# evidence-only" in the pack's landing-tables.txt (Meta 'EvidenceTables:<pack>'): the feed is evidence the pack uses
--                   where it can, not what its main figures stand on. Such a feed never makes the pack stale and never sets its data date (Mgg_FindingPackAsOf).
--   Attempted, Collected, Role   appended: see the comment in the view. A feed the pack declares (Mgg_PackFeed) but that never ran is a row with State 'Never', Attempted 0, Collected 'none'.
--   Pages read Mgg_PackFreshnessKept (the same columns, a kept table rebuilt with the other kept tables, reports\home); this view is its live source.
DROP VIEW IF EXISTS Mgg_PackFreshness;
CREATE VIEW Mgg_PackFreshness AS
WITH RECURSIVE sp(Report, Rest, Tbl) AS (
        SELECT DISTINCT Report, replace(Landing, ' ', '') || ',', '' FROM KeptResult
        UNION ALL
        SELECT Report, substr(Rest, instr(Rest, ',') + 1), substr(Rest, 1, instr(Rest, ',') - 1) FROM sp WHERE Rest <> ''),
     pt AS (SELECT DISTINCT Report, Tbl FROM sp WHERE Tbl <> '' AND Tbl <> '*'),
     ev AS (SELECT substr("Key", 16) AS Report, ',' || COALESCE("Value", '') || ',' AS L FROM Meta WHERE "Key" LIKE 'EvidenceTables:%'),
     pf AS (SELECT Pack, lower(TableName) AS Tbl, MIN(Feed) AS Feed FROM Mgg_PackFeed GROUP BY Pack, lower(TableName)),
     rl AS (SELECT Pack, Feed, MIN(CASE Role WHEN 'main' THEN 1 WHEN 'other' THEN 2 ELSE 3 END) AS Rk FROM Mgg_PackFeed GROUP BY Pack, Feed),
     m AS (SELECT pt.Report AS Report, pt.Tbl AS Tbl,
                  COALESCE(pf.Feed,
                  (SELECT x.Feed FROM (SELECT t.Feed AS Feed FROM FeedTable AS t WHERE lower(t.TableName) = pt.Tbl
                                       UNION SELECT f2.Name FROM Feed AS f2 WHERE instr(',' || lower(replace(f2.Tables, ' ', '')) || ',', ',' || pt.Tbl || ',') > 0) AS x LIMIT 1)) AS Feed
           FROM pt LEFT JOIN pf ON pf.Pack = pt.Report AND pf.Tbl = pt.Tbl)
SELECT m.Report AS Pack, m.Feed AS Feed, group_concat(m.Tbl, ',') AS Tables,
       CASE WHEN m.Feed IS NULL THEN 'No feed' WHEN f.Feed IS NULL THEN 'Never' WHEN f.Enabled = 0 THEN 'Off' WHEN f.LastLoadStatus = 'Failed' THEN 'Failing' WHEN f.LastCompleteLoadId IS NULL THEN 'Never'
            WHEN f.IsStale = 1 THEN 'Late' ELSE 'Fresh' END AS State,
       f.LastCompleteStartedUtc AS LastCompleteUtc, f.AgeMinutes AS AgeMinutes, f.CadenceMinutes AS CadenceMinutes, f.LastLoadStatus AS LastLoadStatus,
       MIN(CASE WHEN instr(COALESCE((SELECT ev.L FROM ev WHERE ev.Report = m.Report COLLATE NOCASE), ''), ',' || m.Tbl || ',') > 0 THEN 1 ELSE 0 END) AS Evidence,
       f.IsHeld AS IsHeld, f.StaleItems AS StaleItems, f.OldestStaleAsOfUtc AS OldestStaleAsOfUtc, f.StaleItemDays AS StaleItemDays, f.Note AS Note, f.Completeness AS Completeness,
       -- Attempted: 1 when the feed has a Feed row (the runner registered it), 0 when it is only declared (Mgg_PackFeed): it never ran, there is no Load row and no landing row.
       -- Collected: complete (a Complete load exists: the figures rest on it), partial (no Complete load, a Partial load with rows: collected in part), none (never attempted, failed, abandoned or only running).
       -- A feed with Collected none is "not collected": a figure that rests on it is never 0 and never "all clear". Role: main, other or evidence (Mgg_PackFeed); NULL for a table with no feed.
       CASE WHEN m.Feed IS NULL THEN NULL WHEN f.Feed IS NULL THEN 0 ELSE 1 END AS Attempted,
       CASE WHEN m.Feed IS NULL THEN NULL WHEN f.LastCompleteLoadId IS NOT NULL THEN 'complete' WHEN EXISTS (SELECT 1 FROM "Load" AS lp WHERE lp.Feed = m.Feed AND lp.Status = 'Partial' AND COALESCE(lp."Rows", 0) > 0) THEN 'partial' ELSE 'none' END AS Collected,
       (SELECT CASE rl.Rk WHEN 1 THEN 'main' WHEN 2 THEN 'other' WHEN 3 THEN 'evidence' END FROM rl WHERE rl.Pack = m.Report AND rl.Feed = m.Feed) AS Role
FROM m LEFT JOIN Feed_DataFreshness AS f ON f.Feed = m.Feed
WHERE m.Feed IS NOT NULL OR instr(COALESCE((SELECT ev.L FROM ev WHERE ev.Report = m.Report COLLATE NOCASE), ''), ',' || m.Tbl || ',') = 0
GROUP BY m.Report, m.Feed;
-- The state of every rule that names the feeds it judges from (Mgg_RuleFeed): Evaluated (every feed has a completed load), Partial (a feed was read in part only, or a soft "~feed" has no completed load) or Not collected (a feed was never
-- attempted, failed, or never completed). A rule that is Not collected gives no finding in the pack's ActionAll: the pack's rule CTE leaves it out. Missing names the feeds in words (Mgg_FeedWord).
-- A rule that no line of rule-feeds.txt names has no row here: it rests on the main list of the pack only, which every status topic already tests.
DROP VIEW IF EXISTS Mgg_RuleState;
CREATE VIEW Mgg_RuleState AS
WITH pf AS MATERIALIZED (SELECT Pack, Feed, Collected FROM Mgg_PackFreshness WHERE Feed IS NOT NULL),
     cl AS MATERIALIZED (SELECT rf.Pack AS Pack, rf.Rule AS Rule, rf.Clause AS Clause,
                                MIN(rf.Soft) AS Sf,
                                CASE WHEN SUM(COALESCE(pf.Collected, 'none') = 'complete') > 0 THEN 'complete' WHEN SUM(COALESCE(pf.Collected, 'none') = 'partial') > 0 THEN 'partial' ELSE 'none' END AS S,
                                group_concat(CASE WHEN COALESCE(pf.Collected, 'none') <> 'complete' THEN lower(substr(COALESCE(w.Title, rf.Feed), 1, 1)) || substr(COALESCE(w.Title, rf.Feed), 2) END, ' or ') AS Names
                         FROM Mgg_RuleFeed AS rf LEFT JOIN pf ON pf.Pack = rf.Pack AND pf.Feed = rf.Feed LEFT JOIN Mgg_FeedWord AS w ON w.Feed = rf.Feed
                         GROUP BY rf.Pack, rf.Rule, rf.Clause)
SELECT Pack AS Pack, Rule AS Rule,
       CASE WHEN SUM(S = 'none' AND Sf = 0) > 0 THEN 'Not collected' WHEN SUM(S = 'partial') > 0 OR SUM(S <> 'complete' AND Sf = 1) > 0 THEN 'Partial' ELSE 'Evaluated' END AS State,
       COALESCE(group_concat(CASE WHEN S <> 'complete' THEN Names END, '; '), '') AS Missing
FROM cl GROUP BY Pack, Rule;
-- Contract views (docs\reports.md, "Joining the home page"): the engine joins the <Prefix>_Action and <Prefix>_Ownership views of the installed report packs
-- (Update-MggContractViews, run by Install-MggReport.ps1). A store with no pack has them empty. IF NOT EXISTS: opening a store never replaces what the
-- installer built. The empty text is the same as Get-MggContractViewSql gives for no pack (tests\Test-HomeReport.ps1, check B2, compares them).
CREATE VIEW IF NOT EXISTS "Mgg_Action" AS SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "Rule", CAST(NULL AS INTEGER) AS "Priority", CAST(NULL AS TEXT) AS "ObjectType", CAST(NULL AS TEXT) AS "ObjectKey", CAST(NULL AS TEXT) AS "ObjectName", CAST(NULL AS TEXT) AS "Detail", CAST(NULL AS TEXT) AS "WhatToDo" WHERE 0;
CREATE VIEW IF NOT EXISTS "Mgg_Ownership" AS SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "ObjectType", CAST(NULL AS TEXT) AS "ObjectKey", CAST(NULL AS TEXT) AS "ObjectName", CAST(NULL AS TEXT) AS "PersonKey", CAST(NULL AS TEXT) AS "PersonName", CAST(NULL AS TEXT) AS "PersonState", CAST(NULL AS INTEGER) AS "OwnerCount", CAST(NULL AS INTEGER) AS "IsSoleOwner" WHERE 0;
CREATE VIEW IF NOT EXISTS "Mgg_ObjectEntity" AS SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "ObjectType", CAST(NULL AS TEXT) AS "ObjectKey", CAST(NULL AS TEXT) AS "ObjectName", CAST(NULL AS TEXT) AS "Entity", CAST(NULL AS TEXT) AS "EntityGroup", CAST(NULL AS TEXT) AS "Confidence", CAST(NULL AS TEXT) AS "Source", CAST(NULL AS TEXT) AS "Detail" WHERE 0;
-- Which pack views the engine looked at, and whether it took them (Included 0 = skipped, Reason says why).
CREATE VIEW IF NOT EXISTS "Mgg_Contract" AS SELECT CAST(NULL AS TEXT) AS "Contract", CAST(NULL AS TEXT) AS "ViewName", CAST(NULL AS INTEGER) AS "Included", CAST(NULL AS TEXT) AS "Reason" WHERE 0;
-- Display titles of the rules in Mgg_Action: one row per (Pack, Rule), made by Update-MggContractViews from the packs' own <Prefix>_Rule views (Rule + Title, or Meaning). The rule KEY stays the contract value.
CREATE VIEW IF NOT EXISTS "Mgg_RuleTitle" AS SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "Rule", CAST(NULL AS TEXT) AS "Title" WHERE 0;

-- ====================================================================================================================================================
-- THE FINDINGS LOOP (schema version 3). One block; docs\reports.md, "The findings loop". Everything here is engine, for every pack.
--   Finding        the memory: one row per pack, rule, object type and object key, kept while the finding is open and after it closed. Written only by
--                  Update-MggFindingHistory (the store seam), from the findings of the pack's <Prefix>_ActionAll (or <Prefix>_Action) view, never by a click.
--   FindingPack    one row per pack: the data time of the last applied update, and whether the next update is held (stale data, mass-change guard).
--   FindingRun     one row per pack, rule and applied update: opened, closed, reopened, open at end (the trend).
--   FindingStage, FindingOff   scratch of one update, empty between updates.
-- Keys compare without regard to case (COLLATE NOCASE on the key columns, as the landing tables are joined).
-- ====================================================================================================================================================
CREATE TABLE IF NOT EXISTS Finding (
    Pack           TEXT    NOT NULL COLLATE NOCASE,
    Rule           TEXT    NOT NULL COLLATE NOCASE,
    ObjectType     TEXT    NOT NULL COLLATE NOCASE,
    ObjectKey      TEXT    NOT NULL COLLATE NOCASE,
    ObjectName     TEXT,
    Priority       INTEGER,
    Detail         TEXT,
    WhatToDo       TEXT,
    FirstSeenUtc   TEXT    NOT NULL,                -- the data time (as-of) of the update that first saw it; never changes
    LastSeenUtc    TEXT    NOT NULL,                -- the data time of the newest update that saw it
    ClosedUtc      TEXT,                            -- the data time of the update whose fresh data no longer showed it; NULL = not closed
    TimesSeen      INTEGER NOT NULL DEFAULT 1,      -- updates (data states) that saw it
    ReopenedCount  INTEGER NOT NULL DEFAULT 0,
    ReopenedUtc    TEXT,                            -- the data time of the last reopening
    IsUnknown      INTEGER NOT NULL DEFAULT 0,      -- the pack says this cannot be judged (<Prefix>_ActionUnknown)
    AcceptedReason TEXT,                            -- the pack's own accepted list (<Prefix>_Accepted, for example Setup_AppExpected); NULL = not accepted by the pack
    AcceptedBy     TEXT,
    PRIMARY KEY (Pack, Rule, ObjectType, ObjectKey)
);
CREATE INDEX IF NOT EXISTS IX_Finding_Open ON Finding (Pack, ClosedUtc);
CREATE INDEX IF NOT EXISTS IX_Finding_Key ON Finding (Pack, ObjectKey);

CREATE TABLE IF NOT EXISTS FindingStage (
    Pack           TEXT    NOT NULL COLLATE NOCASE,
    Rule           TEXT    NOT NULL COLLATE NOCASE,
    ObjectType     TEXT    NOT NULL COLLATE NOCASE,
    ObjectKey      TEXT    NOT NULL COLLATE NOCASE,
    ObjectName     TEXT,
    Priority       INTEGER,
    Detail         TEXT,
    WhatToDo       TEXT,
    IsUnknown      INTEGER NOT NULL DEFAULT 0,
    AcceptedReason TEXT,
    AcceptedBy     TEXT,
    PRIMARY KEY (Pack, Rule, ObjectType, ObjectKey)
);

CREATE TABLE IF NOT EXISTS FindingOff (
    Pack TEXT NOT NULL COLLATE NOCASE,
    Rule TEXT NOT NULL COLLATE NOCASE,
    PRIMARY KEY (Pack, Rule)
);

-- Status: Applied | HeldStale (the data of the pack is stale: nothing was closed, reopened or advanced) | HeldFeed (a list the pack reads has a newest load that Failed or is Held today: the
-- history waits for a good load of it; nothing is closed, reopened or advanced) | HeldGuard (the mass-change guard: waits for
-- Invoke-Mgg.ps1 -ReleaseFindings <pack>, or for an update that is within the limits).
CREATE TABLE IF NOT EXISTS FindingPack (
    Pack          TEXT    NOT NULL COLLATE NOCASE PRIMARY KEY,
    AsOfUtc       TEXT,                             -- the data time of the last applied update
    AppliedUtc    TEXT,                             -- wall clock of the last applied update
    Status        TEXT    NOT NULL DEFAULT 'Applied',
    HoldReason    TEXT,
    HoldSinceUtc  TEXT,
    PreviousCount INTEGER,
    CurrentCount  INTEGER,
    CheckedUtc    TEXT                              -- wall clock of the last update attempt, applied or held
);

CREATE TABLE IF NOT EXISTS FindingRun (
    Pack      TEXT    NOT NULL COLLATE NOCASE,
    Rule      TEXT    NOT NULL COLLATE NOCASE,
    AsOfUtc   TEXT    NOT NULL,
    Opened    INTEGER NOT NULL DEFAULT 0,
    Closed    INTEGER NOT NULL DEFAULT 0,
    Reopened  INTEGER NOT NULL DEFAULT 0,
    OpenAtEnd INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (Pack, Rule, AsOfUtc)
);

-- Engine setup tables (docs\setup-tables.md), made here so that the views below are readable on a store with no pack; a loaded file replaces them.
CREATE TABLE IF NOT EXISTS Setup_FindingSetting ("Setting" TEXT, "Value" TEXT);
CREATE TABLE IF NOT EXISTS Setup_Exception ("Pack" TEXT, "Rule" TEXT, "Kind" TEXT, "ObjectKey" TEXT, "Reason" TEXT, "ApprovedBy" TEXT, "DecidedOn" TEXT, "EndsOn" TEXT, "Cost" TEXT, "Currency" TEXT, "Note" TEXT);

-- The settings of the loop, one row, with defaults (Setup_FindingSetting: Setting, Value; the file FindingSetting.csv).
--   StaleAfterCadences       a feed whose last complete load is older than this many of its cadences (or never completed) makes the data of the packs that read it stale; 0 = never stale (2)
--   GuardRisePercent         the mass-change guard holds an update when the open findings of a pack would rise by more than this percent ... (50)
--   GuardMinChange           ... AND by more than this many findings, or fall to zero from more than this many (100)
--   ExceptionMayBeOpenEnded  1 = an exception may have no end date (0)
--   FixTimeWindowDays        Mgg_FindingFixTime counts the findings closed within this many days (180)
--   ClosedKeepDays           closed findings are forgotten after this many days (730); the trend rows follow
DROP VIEW IF EXISTS Mgg_FindingSetting;
CREATE VIEW Mgg_FindingSetting AS
SELECT
    COALESCE((SELECT CAST(trim(Value) AS REAL)    FROM Setup_FindingSetting WHERE lower(trim(Setting)) = 'staleaftercadences' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 2)   AS StaleAfterCadences,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_FindingSetting WHERE lower(trim(Setting)) = 'guardrisepercent'    AND trim(Value) GLOB '[0-9]*' LIMIT 1), 50)  AS GuardRisePercent,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_FindingSetting WHERE lower(trim(Setting)) = 'guardminchange'      AND trim(Value) GLOB '[0-9]*' LIMIT 1), 100) AS GuardMinChange,
    COALESCE((SELECT CASE WHEN lower(trim(Value)) IN ('1', 'yes', 'true', 'on') THEN 1 ELSE 0 END FROM Setup_FindingSetting WHERE lower(trim(Setting)) = 'exceptionmaybeopenended' LIMIT 1), 0) AS ExceptionMayBeOpenEnded,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_FindingSetting WHERE lower(trim(Setting)) = 'fixtimewindowdays'   AND trim(Value) GLOB '[0-9]*' LIMIT 1), 180) AS FixTimeWindowDays,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_FindingSetting WHERE lower(trim(Setting)) = 'closedkeepdays'      AND trim(Value) GLOB '[0-9]*' LIMIT 1), 730) AS ClosedKeepDays;

-- Where the findings come from: made by Update-MggFindingViews (run by Update-MggContractViews) from the packs' <Prefix>_ActionAll views (every evaluated finding, observed and
-- accepted ones included), else their <Prefix>_Action. IF NOT EXISTS: opening a store never replaces what the installer built. The empty text is the same as Set-MggFindingSourceView
-- gives for no pack. IsUnknown and the Accepted columns come from the optional <Prefix>_ActionUnknown and <Prefix>_Accepted views of the pack.
CREATE VIEW IF NOT EXISTS "Mgg_FindingSource" AS SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "Rule", CAST(NULL AS INTEGER) AS "Priority", CAST(NULL AS TEXT) AS "ObjectType", CAST(NULL AS TEXT) AS "ObjectKey", CAST(NULL AS TEXT) AS "ObjectName", CAST(NULL AS TEXT) AS "Detail", CAST(NULL AS TEXT) AS "WhatToDo", CAST(NULL AS INTEGER) AS "IsUnknown", CAST(NULL AS TEXT) AS "AcceptedReason", CAST(NULL AS TEXT) AS "AcceptedBy" WHERE 0;
-- The packs the loop follows and the view each is read from.
CREATE VIEW IF NOT EXISTS "Mgg_FindingSourcePack" AS SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "ViewName" WHERE 0;
-- The mode of every rule: On, Observe (evaluated and recorded, not in the open list) or Off. Made from the packs' <Prefix>_Rule views (the Mode column; else Enabled).
CREATE VIEW IF NOT EXISTS "Mgg_RuleMode" AS SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "Rule", CAST(NULL AS TEXT) AS "Mode" WHERE 0;

-- The data time and the staleness of each pack, from Mgg_PackFreshness (only packs with a kept.txt appear there).
--   DataAsOfUtc   the oldest last-complete load start among the REQUIRED feeds of the pack that ever completed (an evidence-only feed does not count: Mgg_PackFreshness.Evidence)
--   DataIsStale   1 when a required feed of the pack that the runner registered never completed or is older than StaleAfterCadences of its cadences (a feed that was never attempted at all, Mgg_PackFreshness.Attempted 0, is in Mgg_PackStatus and in the status of the pack, not a reason to hold the findings loop)
--   NotCollected  the evidence-only feeds that have no complete load (the pack says "not checked" where it would have used them); StaleFeeds names only required feeds
--   BadFeedCount, BadFeeds   the feeds of the pack that are LISTS (Feed.Completeness list: what exists, must be whole) and are enabled, whose NEWEST load is Failed or Held, e.g. 'graph-user-licenses (Failed), graph-users (Held)'.
--                            A result must not be built on a list whose newest load failed or is held today, even when the load before it is recent (the old complete load stays visible, so it is not stale yet).
--                            Loops and rolling feeds are not looked at here: they arrive item by item, and a failed round does not make what was read before untrue.
DROP VIEW IF EXISTS Mgg_FindingPackAsOf;
CREATE VIEW Mgg_FindingPackAsOf AS
WITH s AS MATERIALIZED (SELECT StaleAfterCadences AS K FROM Mgg_FindingSetting),
     -- the one place a pack's staleness is counted against the clock, on purpose: the loop holds its update when collection stopped (Feed_Freshness); no report view reads this view
     p AS MATERIALIZED (SELECT x.Pack AS Pack, x.Feed AS Feed, x.LastCompleteUtc AS LastCompleteUtc, x.LastLoadStatus AS LastLoadStatus, x.Evidence AS Evidence,
                               CASE WHEN x.Feed IS NOT NULL AND x.Evidence = 0 AND x.State <> 'Off' AND x.Completeness = 'list' AND (x.LastLoadStatus = 'Failed' OR x.IsHeld = 1) THEN 1 ELSE 0 END AS Bad,
                               CASE WHEN x.Feed IS NOT NULL AND x.Attempted = 1 AND x.Evidence = 0 AND (x.LastCompleteUtc IS NULL OR ff.AgeMinutes > (SELECT K FROM s) * x.CadenceMinutes) THEN 1 ELSE 0 END AS Late
                        FROM Mgg_PackFreshness AS x LEFT JOIN Feed_Freshness AS ff ON ff.Feed = x.Feed)
SELECT Pack AS Pack, MIN(CASE WHEN Evidence = 0 THEN LastCompleteUtc END) AS DataAsOfUtc,
       CASE WHEN (SELECT K FROM s) <= 0 THEN 0 WHEN SUM(Late) > 0 THEN 1 ELSE 0 END AS DataIsStale,
       group_concat(CASE WHEN Late = 1 THEN Feed END, ', ') AS StaleFeeds,
       group_concat(CASE WHEN Evidence = 1 AND Feed IS NOT NULL AND LastCompleteUtc IS NULL THEN Feed END, ', ') AS NotCollected,
       SUM(Bad) AS BadFeedCount,
       group_concat(CASE WHEN Bad = 1 THEN Feed || ' (' || LastLoadStatus || ')' END, ', ') AS BadFeeds
FROM p GROUP BY Pack;

-- The rows of Setup_Exception, normalised. Problem says why a row does not count (NULL = complete); Ended = 1 when EndsOn is before the data date of the pack (as of the data's date, never the clock): the data time of the pack's last applied update of the findings loop (FindingPack.AsOfUtc, a table, so that the open list stays light), else the newest of any pack; an exception holds through its EndsOn day.
--   Kind     ObjectKey (the finding's object key, case ignored) or NamePattern (the object's name; * is any text, case ignored). Empty = ObjectKey.
--   Rule     the rule code or * for any rule.
DROP VIEW IF EXISTS Mgg_ExceptionRow;
CREATE VIEW Mgg_ExceptionRow AS
WITH s AS MATERIALIZED (SELECT ExceptionMayBeOpenEnded AS Open FROM Mgg_FindingSetting),
     fa AS MATERIALIZED (SELECT Pack AS Pack, substr(AsOfUtc, 1, 10) AS D FROM FindingPack WHERE AsOfUtc IS NOT NULL),
     x AS (SELECT rowid AS ExceptionId, trim(COALESCE(Pack, '')) AS Pack,
                  CASE WHEN trim(COALESCE(Rule, '')) = '' THEN '*' ELSE trim(Rule) END AS Rule,
                  CASE WHEN lower(trim(COALESCE(Kind, ''))) IN ('namepattern', 'pattern', 'name') THEN 'NamePattern' ELSE 'ObjectKey' END AS Kind,
                  trim(COALESCE(ObjectKey, '')) AS Value, trim(COALESCE(Reason, '')) AS Reason, trim(COALESCE(ApprovedBy, '')) AS ApprovedBy,
                  NULLIF(trim(DecidedOn), '') AS DecidedOn, NULLIF(trim(EndsOn), '') AS EndsOnText, CAST(NULLIF(trim(Cost), '') AS REAL) AS Cost,
                  NULLIF(upper(trim(Currency)), '') AS Currency, Note AS Note
           FROM Setup_Exception)
SELECT x.ExceptionId AS ExceptionId, x.Pack AS Pack, x.Rule AS Rule, x.Kind AS Kind, x.Value AS Value, x.Reason AS Reason, x.ApprovedBy AS ApprovedBy, x.DecidedOn AS DecidedOn,
       date(x.EndsOnText) AS EndsOn, x.Cost AS Cost, x.Currency AS Currency, x.Note AS Note,
       CASE WHEN x.Pack = '' THEN 'Pack is empty'
            WHEN x.Value = '' THEN 'ObjectKey is empty'
            WHEN x.Reason = '' THEN 'Reason is missing'
            WHEN x.ApprovedBy = '' THEN 'ApprovedBy is missing'
            WHEN x.EndsOnText IS NULL AND (SELECT Open FROM s) = 0 THEN 'EndsOn is missing (an exception needs an end date unless ExceptionMayBeOpenEnded is on)'
            WHEN x.EndsOnText IS NOT NULL AND date(x.EndsOnText) IS NULL THEN 'EndsOn is not a date (yyyy-mm-dd)' END AS Problem,
       CASE WHEN date(x.EndsOnText) < COALESCE((SELECT fa.D FROM fa WHERE fa.Pack = x.Pack COLLATE NOCASE), (SELECT MAX(fa.D) FROM fa)) THEN 1 ELSE 0 END AS Ended,
       CASE x.Kind WHEN 'NamePattern' THEN replace(replace(replace(replace(x.Value, '\', '\\'), '%', '\%'), '_', '\_'), '*', '%') END AS LikePattern
FROM x;

-- The exceptions that count now: complete and not ended. Mgg_Action leaves out the findings they match.
DROP VIEW IF EXISTS Mgg_ExceptionActive;
CREATE VIEW Mgg_ExceptionActive AS
SELECT ExceptionId, Pack, Rule, Kind, Value, LikePattern FROM Mgg_ExceptionRow WHERE Problem IS NULL AND Ended = 0;

-- Which open (not closed) finding each complete exception matches, ended ones too (an ended one makes the finding Open again, with the text).
DROP VIEW IF EXISTS Mgg_ExceptionMatch;
CREATE VIEW Mgg_ExceptionMatch AS
SELECT f.rowid AS FindingId, e.ExceptionId AS ExceptionId, e.Ended AS Ended, e.EndsOn AS EndsOn, e.Reason AS Reason, e.ApprovedBy AS ApprovedBy,
       CASE WHEN e.Rule = '*' THEN 0 ELSE 2 END + CASE WHEN e.Kind = 'ObjectKey' THEN 1 ELSE 0 END AS Specific
FROM Mgg_ExceptionRow e
JOIN Finding f ON f.Pack = e.Pack COLLATE NOCASE AND (e.Rule = '*' OR f.Rule = e.Rule COLLATE NOCASE)
              AND ((e.Kind = 'ObjectKey' AND f.ObjectKey = e.Value COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND f.ObjectName LIKE e.LikePattern ESCAPE '\'))
WHERE e.Problem IS NULL AND f.ClosedUtc IS NULL;

-- One row per exception row of Setup_Exception.
--   Complete        1 when it has a reason, an approver and (unless ExceptionMayBeOpenEnded) an end date; Problem says what is missing
--   MatchedFindings findings, not closed, that it matches now (an ended exception still counts: those findings are Open again)
--   Unused          1 when it is complete, has not ended and matches no finding: the object no longer has the finding
--   Cost, Currency, CostSource  the cost the customer typed (Setup_Exception): a figure in its own currency ('(no currency)' when a row got in without one; a file without one is refused at load) and where it comes from. Never added to engine-computed money.
DROP VIEW IF EXISTS Mgg_ExceptionState;
CREATE VIEW Mgg_ExceptionState AS
WITH m AS MATERIALIZED (SELECT ExceptionId, COUNT(*) AS N FROM Mgg_ExceptionMatch GROUP BY ExceptionId)
SELECT e.ExceptionId AS ExceptionId, e.Pack AS Pack, e.Rule AS Rule, e.Kind AS Kind, e.Value AS ObjectKey, e.Reason AS Reason, e.ApprovedBy AS ApprovedBy, e.DecidedOn AS DecidedOn,
       e.EndsOn AS EndsOn, e.Ended AS Ended, CASE WHEN e.Problem IS NULL THEN 1 ELSE 0 END AS Complete, e.Problem AS Problem,
       COALESCE(m.N, 0) AS MatchedFindings,
       CASE WHEN e.Problem IS NULL AND e.Ended = 0 AND COALESCE(m.N, 0) = 0 THEN 1 ELSE 0 END AS Unused,
       e.Cost AS Cost, CASE WHEN e.Cost IS NULL THEN NULL ELSE COALESCE(e.Currency, '(no currency)') END AS Currency, e.Note AS Note,
       CASE WHEN e.Cost IS NULL THEN NULL ELSE 'Customer figure (Setup_Exception)' END AS CostSource
FROM Mgg_ExceptionRow e LEFT JOIN m ON m.ExceptionId = e.ExceptionId;

-- THE VIEW OTHER TOOLS READ (the column list is fixed): one row per finding the loop knows, with its state.
--   State  Open | Observed (the rule is in observe mode) | Accepted (an exception holds, or the pack's own accepted list) | Closed | Unknown (the pack could not judge it).
--          Closed first, then Unknown, Observed, Accepted, Open. A finding of a rule that is Off is not listed.
--   DaysOpen  whole days from FirstSeenUtc to the data date of the pack (Mgg_FindingPackAsOf; the last time the finding was seen when the pack has no feed information), to ClosedUtc for a closed one. Never the clock.
--   ExceptionReason, ExceptionApprovedBy, ExceptionEndsOn  the exception (or the pack's accepted list) that holds, or the one that ended.
--   DataAsOfUtc, DataIsStale  Mgg_FindingPackAsOf; empty and 0 for a pack with no feed information.
DROP VIEW IF EXISTS Mgg_FindingState;
CREATE VIEW Mgg_FindingState AS
WITH rm AS MATERIALIZED (SELECT Pack, Rule, MAX(CASE Mode WHEN 'Off' THEN 3 WHEN 'Observe' THEN 2 ELSE 1 END) AS M FROM Mgg_RuleMode GROUP BY Pack, Rule),
     bm AS MATERIALIZED (SELECT FindingId, EndsOn, Ended, Reason, ApprovedBy,
                                ROW_NUMBER() OVER (PARTITION BY FindingId ORDER BY Ended, Specific DESC, EndsOn DESC, ExceptionId) AS Rn
                         FROM Mgg_ExceptionMatch),
     fa AS MATERIALIZED (SELECT Pack, DataAsOfUtc, DataIsStale FROM Mgg_FindingPackAsOf)
SELECT f.Pack AS Pack, f.Rule AS Rule, f.ObjectType AS ObjectType, f.ObjectKey AS ObjectKey, f.ObjectName AS ObjectName, f.Priority AS Priority,
       CASE WHEN f.ClosedUtc IS NULL AND b.Ended = 1 THEN COALESCE(f.Detail, '') || ' (exception ended on ' || b.EndsOn || ', as of the data''s date)' ELSE f.Detail END AS Detail,
       f.WhatToDo AS WhatToDo,
       CASE WHEN f.ClosedUtc IS NOT NULL THEN 'Closed'
            WHEN f.IsUnknown = 1 THEN 'Unknown'
            WHEN rm.M = 2 THEN 'Observed'
            WHEN b.Ended = 0 OR f.AcceptedReason IS NOT NULL THEN 'Accepted'
            ELSE 'Open' END AS State,
       f.FirstSeenUtc AS FirstSeenUtc, f.LastSeenUtc AS LastSeenUtc, f.ClosedUtc AS ClosedUtc,
       MAX(0, CAST(ROUND((julianday(COALESCE(f.ClosedUtc, fa.DataAsOfUtc, f.LastSeenUtc)) - julianday(f.FirstSeenUtc)) * 86400) AS INTEGER) / 86400) AS DaysOpen,
       COALESCE(b.Reason, f.AcceptedReason) AS ExceptionReason, COALESCE(b.ApprovedBy, f.AcceptedBy) AS ExceptionApprovedBy, b.EndsOn AS ExceptionEndsOn,
       fa.DataAsOfUtc AS DataAsOfUtc, COALESCE(fa.DataIsStale, 0) AS DataIsStale
FROM Finding f
LEFT JOIN rm ON rm.Pack = f.Pack COLLATE NOCASE AND rm.Rule = f.Rule COLLATE NOCASE
LEFT JOIN bm b ON b.FindingId = f.rowid AND b.Rn = 1
LEFT JOIN fa ON fa.Pack = f.Pack COLLATE NOCASE
WHERE COALESCE(rm.M, 1) <> 3;

-- One row per pack the loop follows: is its update held, why, and the open counts compared. Held = 1 for stale data (the update waits for fresh data), for a list whose newest load
-- failed or is held (HeldFeed) and for the mass-change guard (the update waits for an operator or for an update within the limits); Reason starts with 'Stale data', 'A list this pack reads' or 'Mass change'.
DROP VIEW IF EXISTS Mgg_FindingGuard;
CREATE VIEW Mgg_FindingGuard AS
SELECT Pack AS Pack, CASE WHEN Status IN ('HeldStale', 'HeldFeed', 'HeldGuard') THEN 1 ELSE 0 END AS Held,
       CASE WHEN Status IN ('HeldStale', 'HeldFeed', 'HeldGuard') THEN HoldReason END AS Reason, PreviousCount AS PreviousCount, CurrentCount AS CurrentCount
FROM FindingPack;

-- Per pack, rule and day (the data time of the update): findings opened, closed, reopened, and open at the end of the day's last update.
DROP VIEW IF EXISTS Mgg_FindingTrend;
CREATE VIEW Mgg_FindingTrend AS
WITH d AS (SELECT Pack, Rule, substr(AsOfUtc, 1, 10) AS Day, Opened, Closed, Reopened, OpenAtEnd,
                  ROW_NUMBER() OVER (PARTITION BY Pack, Rule, substr(AsOfUtc, 1, 10) ORDER BY AsOfUtc DESC) AS Rn FROM FindingRun)
SELECT Pack AS Pack, Rule AS Rule, Day AS Day, SUM(Opened) AS Opened, SUM(Closed) AS Closed, SUM(Reopened) AS Reopened, SUM(CASE WHEN Rn = 1 THEN OpenAtEnd ELSE 0 END) AS OpenAtEnd
FROM d GROUP BY Pack, Rule, Day;

-- Per pack and rule: how many findings closed within FixTimeWindowDays, and the median and 90th percentile of the days from first seen to closed.
-- Median: the middle value (the mean of the two middle ones for an even count). 90th percentile: nearest rank, the ceil(0.9 * n)-th smallest.
DROP VIEW IF EXISTS Mgg_FindingFixTime;
CREATE VIEW Mgg_FindingFixTime AS
WITH s AS MATERIALIZED (SELECT FixTimeWindowDays AS W FROM Mgg_FindingSetting),
     ref AS MATERIALIZED (SELECT f.Pack AS Pack, COALESCE(MAX(fp.AsOfUtc), MAX(f.LastSeenUtc)) AS D FROM Finding f LEFT JOIN FindingPack fp ON fp.Pack = f.Pack COLLATE NOCASE GROUP BY f.Pack),
     c AS MATERIALIZED (SELECT f.Pack AS Pack, f.Rule AS Rule, julianday(f.ClosedUtc) - julianday(f.FirstSeenUtc) AS D
                        FROM Finding f JOIN ref ON ref.Pack = f.Pack WHERE f.ClosedUtc IS NOT NULL AND julianday(f.ClosedUtc) >= julianday(ref.D) - (SELECT W FROM s)),
     r AS (SELECT Pack, Rule, D, ROW_NUMBER() OVER (PARTITION BY Pack, Rule ORDER BY D) AS Rn, COUNT(*) OVER (PARTITION BY Pack, Rule) AS N FROM c)
SELECT Pack AS Pack, Rule AS Rule, MAX(N) AS ClosedCount,
       ROUND(AVG(CASE WHEN Rn IN ((N + 1) / 2, (N + 2) / 2) THEN D END), 1) AS MedianDaysToFix,
       ROUND(MAX(CASE WHEN Rn = (9 * N + 9) / 10 THEN D END), 1) AS P90DaysToFix,
       (SELECT W FROM s) AS WindowDays
FROM r GROUP BY Pack, Rule;
-- ====================================================================================================================================================
-- THE NOTIFICATION TABLES (schema version 4; the branch that added them called it 3). One block; docs\notifications.md.
-- ====================================================================================================================================================
-- Notifications (docs\notifications.md). The only tables the notification command writes, and only when mails are really built to the outbox or sent; a preview and -WhatIf write nothing.
-- The notice ledger: one row per definition, audience (all | scope | owner), recipient and finding (pack, rule, object key): when the recipient was first and last told, how often, and
-- when the finding stepped up to the next audience. The life of the FINDING itself (first seen, closed, accepted) is not here: it is the engine's, Mgg_FindingState.
CREATE TABLE IF NOT EXISTS NotifyLedger (
    Definition       TEXT    NOT NULL,
    Audience         TEXT    NOT NULL,
    Recipient        TEXT    NOT NULL,
    Pack             TEXT    NOT NULL,
    Rule             TEXT    NOT NULL,
    ObjectKey        TEXT    NOT NULL,
    FirstNotifiedUtc TEXT    NOT NULL,
    LastNotifiedUtc  TEXT    NOT NULL,
    TimesNotified    INTEGER NOT NULL DEFAULT 1,
    SteppedUpUtc     TEXT,
    PRIMARY KEY (Definition, Audience, Recipient, Pack, Rule, ObjectKey)
);-- One row per real run of a definition (a build to the outbox or a delivery).
CREATE TABLE IF NOT EXISTS NotifyRun (
    Definition TEXT    NOT NULL,
    RunUtc     TEXT    NOT NULL,
    Mode       TEXT    NOT NULL,                  -- new | open
    Sender     TEXT    NOT NULL,                  -- outbox | graph | smtp
    Mails      INTEGER NOT NULL,
    PRIMARY KEY (Definition, RunUtc)
);
-- The sent-log of an optional sender: what was handed to a mail system, to whom, in which mode. The body is never kept, only its hash.
CREATE TABLE IF NOT EXISTS NotifySent (
    Definition  TEXT NOT NULL,
    Recipient   TEXT NOT NULL,
    ContentHash TEXT NOT NULL,
    SentUtc     TEXT NOT NULL,
    Mode        TEXT NOT NULL,                    -- test | live
    Sender      TEXT NOT NULL,
    Result      TEXT NOT NULL,                    -- sent | failed
    PRIMARY KEY (Definition, Recipient, SentUtc)
);
