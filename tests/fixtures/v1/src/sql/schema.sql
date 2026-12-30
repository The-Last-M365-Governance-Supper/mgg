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
    Shape           TEXT    NOT NULL,              -- sweep | visit
    Connector       TEXT    NOT NULL,
    CadenceMinutes  INTEGER NOT NULL,              -- from the collector header
    CadenceOverride INTEGER,                       -- operator; NULL = use CadenceMinutes
    MaxAttempts     INTEGER NOT NULL DEFAULT 3,
    Tables          TEXT    NOT NULL DEFAULT '',   -- declared tables, comma separated
    KeysSql         TEXT,
    Description     TEXT,
    Enabled         INTEGER NOT NULL DEFAULT 1,    -- operator
    RegisteredUtc   TEXT    NOT NULL,
    UpdatedUtc      TEXT    NOT NULL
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
    Status      TEXT    NOT NULL,                  -- Running | Complete | Partial | Failed | Abandoned
    StartedUtc  TEXT    NOT NULL,
    EndedUtc    TEXT,
    "Rows"      INTEGER,
    ItemsTotal  INTEGER,
    ItemsDone   INTEGER,
    ItemsFailed INTEGER,
    Error       TEXT
);

CREATE INDEX IF NOT EXISTS IX_Load_Feed ON "Load" (Feed, Status, LoadId);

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
    l.Error                                            AS LastLoadError
FROM Feed AS f
LEFT JOIN "Load" AS c ON c.LoadId = (SELECT MAX(x.LoadId) FROM "Load" AS x WHERE x.Feed = f.Name AND x.Status = 'Complete')
LEFT JOIN "Load" AS l ON l.LoadId = (SELECT MAX(y.LoadId) FROM "Load" AS y WHERE y.Feed = f.Name);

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
