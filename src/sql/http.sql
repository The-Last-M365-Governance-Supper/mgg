-- The HTTP record (docs\throttling.md): what the engine's calls did, counted per minute. Written by Write-MggHttpMinute, read by the Http_* views below.
-- Applied by Initialize-MggSchema after schema.sql; every statement can run again. Times are ISO 8601 UTC text with Z.
-- Nothing here identifies an item: no URL, no query, no item key, no user, no site, no token. Only the connector, the host name of the API, the feed and the load.

CREATE TABLE IF NOT EXISTS HttpMinute (
    MinuteUtc TEXT NOT NULL,                      -- the start of the minute, yyyy-MM-ddTHH:mm:00Z
    Connector TEXT NOT NULL,                      -- graph | spo | powerbi
    ApiHost TEXT NOT NULL,                        -- the host name of the API, e.g. graph.microsoft.com
    Feed TEXT NOT NULL,                           -- the feed that was running; '' = none
    LoadId INTEGER NOT NULL DEFAULT 0,            -- its load; 0 = none
    Requests INTEGER NOT NULL DEFAULT 0,          -- every call counted: the sum of the answer classes below
    Ok2xx INTEGER NOT NULL DEFAULT 0,
    Denied INTEGER NOT NULL DEFAULT 0,            -- 401 and 403
    NotFound INTEGER NOT NULL DEFAULT 0,          -- 404
    Status429 INTEGER NOT NULL DEFAULT 0,
    Status503504 INTEGER NOT NULL DEFAULT 0,
    Other5xx INTEGER NOT NULL DEFAULT 0,
    OtherStatus INTEGER NOT NULL DEFAULT 0,       -- any other answer (3xx, other 4xx)
    NetErrors INTEGER NOT NULL DEFAULT 0,         -- no answer at all (transport error, timeout)
    Throttled INTEGER NOT NULL DEFAULT 0,         -- answers the engine treated as a throttle: 429, or 503 with Retry-After
    ToldWaitSec REAL NOT NULL DEFAULT 0,          -- seconds the service asked us to wait (Retry-After), whether or not we waited
    WaitCooldownSec REAL NOT NULL DEFAULT 0,      -- seconds really waited for a Retry-After or a cooldown
    WaitBackoffSec REAL NOT NULL DEFAULT 0,       -- seconds really waited between retries after errors
    WaitPacingSec REAL NOT NULL DEFAULT 0,        -- seconds really waited for the interval between two calls
    BytesIn INTEGER NOT NULL DEFAULT 0,           -- characters of the answers
    LatencySumMs INTEGER NOT NULL DEFAULT 0,
    LatencyMaxMs INTEGER NOT NULL DEFAULT 0,
    LatB1 INTEGER NOT NULL DEFAULT 0,             -- calls by time to answer: up to 50 ms
    LatB2 INTEGER NOT NULL DEFAULT 0,             -- up to 100
    LatB3 INTEGER NOT NULL DEFAULT 0,             -- 200
    LatB4 INTEGER NOT NULL DEFAULT 0,             -- 400
    LatB5 INTEGER NOT NULL DEFAULT 0,             -- 800
    LatB6 INTEGER NOT NULL DEFAULT 0,             -- 1600
    LatB7 INTEGER NOT NULL DEFAULT 0,             -- 3200
    LatB8 INTEGER NOT NULL DEFAULT 0,             -- slower than 3200 ms
    MaxLimitPct REAL,                             -- highest x-ms-throttle-limit-percentage seen (1.0 = at the limit); NULL = none was sent
    MinRemaining INTEGER,                         -- lowest RateLimit-Remaining seen; NULL = none was sent
    RemainingLimit INTEGER,                       -- the RateLimit-Limit that went with it
    Warnings INTEGER NOT NULL DEFAULT 0,          -- answers that carried a warning signal (limit percentage at or above 0.8, or remaining below a tenth of the limit)
    ThrottleScope TEXT,                           -- the scope of the last throttle, trimmed to words such as 'Tenant_Application/ReadWrite ResourceUnitLimitExceeded'
    PRIMARY KEY (MinuteUtc, Connector, ApiHost, Feed, LoadId)
);

-- One row per connector and minute: the hosts and feeds added together. MinuteNo counts minutes since 1970 (a number, so a window can reach 9 minutes back).
DROP VIEW IF EXISTS Http_ConnectorMinute;
CREATE VIEW Http_ConnectorMinute AS
SELECT Connector, MinuteUtc, CAST(strftime('%s', MinuteUtc) / 60 AS INTEGER) AS MinuteNo,
       SUM(Requests) AS Calls, SUM(Throttled) AS Throttled, SUM(Warnings) AS Warnings,
       SUM(ToldWaitSec) AS ToldWaitSec, SUM(WaitCooldownSec) AS WaitCooldownSec, SUM(WaitBackoffSec) AS WaitBackoffSec, SUM(WaitPacingSec) AS WaitPacingSec,
       SUM(LatencySumMs) AS LatencySumMs, MAX(LatencyMaxMs) AS LatencyMaxMs, SUM(BytesIn) AS BytesIn,
       SUM(LatB1) AS LatB1, SUM(LatB2) AS LatB2, SUM(LatB3) AS LatB3, SUM(LatB4) AS LatB4, SUM(LatB5) AS LatB5, SUM(LatB6) AS LatB6, SUM(LatB7) AS LatB7, SUM(LatB8) AS LatB8,
       MAX(MaxLimitPct) AS MaxLimitPct, MIN(MinRemaining) AS MinRemaining, MAX(ThrottleScope) AS ThrottleScope
FROM HttpMinute
GROUP BY Connector, MinuteUtc;

-- Per connector and hour (UTC): calls, pace, share throttled, seconds waited by cause, p95 latency (the upper edge of the time band that holds the 95th
-- percentile, so "at most"), the highest limit percentage. WaitShareOfHour = seconds waited / 3600; WaitShareOfBusy = waited / (waited + time in calls).
DROP VIEW IF EXISTS Http_ConnectorHour;
CREATE VIEW Http_ConnectorHour AS
SELECT Connector, substr(MinuteUtc, 1, 13) || ':00:00Z' AS HourUtc,
       SUM(Calls) AS Calls, COUNT(*) AS ActiveMinutes,
       ROUND(1.0 * SUM(Calls) / COUNT(*), 1) AS CallsPerMinuteAvg, MAX(Calls) AS CallsPerMinutePeak,
       SUM(Throttled) AS Throttled, ROUND(1.0 * SUM(Throttled) / NULLIF(SUM(Calls), 0), 4) AS ThrottledShare,
       SUM(ToldWaitSec) AS ToldWaitSec, SUM(WaitCooldownSec) AS WaitCooldownSec, SUM(WaitBackoffSec) AS WaitBackoffSec, SUM(WaitPacingSec) AS WaitPacingSec,
       SUM(WaitCooldownSec + WaitBackoffSec + WaitPacingSec) AS WaitedSec,
       ROUND(SUM(WaitCooldownSec + WaitBackoffSec + WaitPacingSec) / 3600.0, 4) AS WaitShareOfHour,
       ROUND(SUM(WaitCooldownSec + WaitBackoffSec + WaitPacingSec) / NULLIF(SUM(WaitCooldownSec + WaitBackoffSec + WaitPacingSec) + SUM(LatencySumMs) / 1000.0, 0), 4) AS WaitShareOfBusy,
       CASE WHEN SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) = 0 THEN NULL
         WHEN SUM(LatB1) >= 0.50 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 50
         WHEN SUM(LatB1 + LatB2) >= 0.50 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 100
         WHEN SUM(LatB1 + LatB2 + LatB3) >= 0.50 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 200
         WHEN SUM(LatB1 + LatB2 + LatB3 + LatB4) >= 0.50 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 400
         WHEN SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5) >= 0.50 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 800
         WHEN SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6) >= 0.50 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 1600
         WHEN SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7) >= 0.50 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 3200
         ELSE MAX(LatencyMaxMs) END AS P50LatencyMs,
       CASE WHEN SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) = 0 THEN NULL
         WHEN SUM(LatB1) >= 0.95 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 50
         WHEN SUM(LatB1 + LatB2) >= 0.95 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 100
         WHEN SUM(LatB1 + LatB2 + LatB3) >= 0.95 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 200
         WHEN SUM(LatB1 + LatB2 + LatB3 + LatB4) >= 0.95 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 400
         WHEN SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5) >= 0.95 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 800
         WHEN SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6) >= 0.95 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 1600
         WHEN SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7) >= 0.95 * SUM(LatB1 + LatB2 + LatB3 + LatB4 + LatB5 + LatB6 + LatB7 + LatB8) THEN 3200
         ELSE MAX(LatencyMaxMs) END AS P95LatencyMs,
       MAX(MaxLimitPct) AS MaxLimitPct, SUM(Warnings) AS Warnings
FROM Http_ConnectorMinute
GROUP BY Connector, substr(MinuteUtc, 1, 13);

-- Per feed and load: the same, and what the load would have taken without waiting. Items per hour: the items a visit load finished, over the
-- wall-clock time of the load (needs the load to have ended). WithoutWaitingSec = wall-clock time minus seconds waited.
DROP VIEW IF EXISTS Http_FeedLoad;
CREATE VIEW Http_FeedLoad AS
SELECT h.Feed AS Feed, h.LoadId AS LoadId, f.Shape AS Shape, MIN(h.Connector) AS Connector, l.StartedUtc AS StartedUtc, l.EndedUtc AS EndedUtc,
       SUM(h.Requests) AS Calls, SUM(h.Throttled) AS Throttled, ROUND(1.0 * SUM(h.Throttled) / NULLIF(SUM(h.Requests), 0), 4) AS ThrottledShare,
       SUM(h.ToldWaitSec) AS ToldWaitSec, SUM(h.WaitCooldownSec) AS WaitCooldownSec, SUM(h.WaitBackoffSec) AS WaitBackoffSec, SUM(h.WaitPacingSec) AS WaitPacingSec,
       SUM(h.WaitCooldownSec + h.WaitBackoffSec + h.WaitPacingSec) AS WaitedSec,
       ROUND((julianday(l.EndedUtc) - julianday(l.StartedUtc)) * 86400.0, 0) AS WallSec,
       MAX(0, ROUND((julianday(l.EndedUtc) - julianday(l.StartedUtc)) * 86400.0 - SUM(h.WaitCooldownSec + h.WaitBackoffSec + h.WaitPacingSec), 0)) AS WithoutWaitingSec,
       l.ItemsDone AS Items,
       CASE WHEN f.Shape = 'visit' AND l.ItemsDone > 0 AND l.EndedUtc IS NOT NULL AND julianday(l.EndedUtc) > julianday(l.StartedUtc)
            THEN ROUND(l.ItemsDone * 3600.0 / ((julianday(l.EndedUtc) - julianday(l.StartedUtc)) * 86400.0), 1) END AS ItemsPerHour,
       CASE WHEN f.Shape = 'visit' AND l.ItemsDone > 0 AND l.EndedUtc IS NOT NULL
                 AND (julianday(l.EndedUtc) - julianday(l.StartedUtc)) * 86400.0 - SUM(h.WaitCooldownSec + h.WaitBackoffSec + h.WaitPacingSec) >= 1
            THEN ROUND(l.ItemsDone * 3600.0 / ((julianday(l.EndedUtc) - julianday(l.StartedUtc)) * 86400.0 - SUM(h.WaitCooldownSec + h.WaitBackoffSec + h.WaitPacingSec)), 1) END AS ItemsPerHourWithoutWaiting
FROM HttpMinute AS h
LEFT JOIN "Load" AS l ON l.LoadId = h.LoadId
LEFT JOIN Feed AS f ON f.Name = h.Feed
WHERE h.LoadId > 0
GROUP BY h.Feed, h.LoadId;

-- When does this tenant throttle least: by connector, weekday (0 = Sunday, UTC) and hour of day (UTC). The dashboard shifts both by the offset the viewer chooses.
DROP VIEW IF EXISTS Http_HourOfWeek;
CREATE VIEW Http_HourOfWeek AS
SELECT Connector, CAST(strftime('%w', MinuteUtc) AS INTEGER) AS Weekday, CAST(substr(MinuteUtc, 12, 2) AS INTEGER) AS HourOfDay,
       SUM(Calls) AS Calls, SUM(Throttled) AS Throttled, ROUND(1.0 * SUM(Throttled) / NULLIF(SUM(Calls), 0), 4) AS ThrottledShare,
       COUNT(*) AS ActiveMinutes, SUM(CASE WHEN Throttled > 0 THEN 1 ELSE 0 END) AS MinutesWithRefusal,
       SUM(WaitCooldownSec + WaitBackoffSec + WaitPacingSec) AS WaitedSec, COUNT(DISTINCT substr(MinuteUtc, 1, 10)) AS Days
FROM Http_ConnectorMinute
GROUP BY Connector, CAST(strftime('%w', MinuteUtc) AS INTEGER), CAST(substr(MinuteUtc, 12, 2) AS INTEGER);

-- Each minute with at least one refusal, per feed: the pace of the connector in the minute before (calls), what the service asked us to wait, the trimmed scope.
DROP VIEW IF EXISTS Http_ThrottleEvent;
CREATE VIEW Http_ThrottleEvent AS
SELECT h.MinuteUtc AS MinuteUtc, h.Connector AS Connector, h.Feed AS Feed, h.LoadId AS LoadId, h.ApiHost AS ApiHost,
       h.Throttled AS Refusals, h.Requests AS CallsInMinute, COALESCE(p.Calls, 0) AS CallsMinuteBefore,
       h.ToldWaitSec AS ToldWaitSec, h.WaitCooldownSec AS WaitedSec, h.ThrottleScope AS ThrottleScope, h.MaxLimitPct AS MaxLimitPct
FROM HttpMinute AS h
LEFT JOIN Http_ConnectorMinute AS p ON p.Connector = h.Connector AND p.MinuteNo = CAST(strftime('%s', h.MinuteUtc) / 60 AS INTEGER) - 1
WHERE h.Throttled > 0;

-- Headroom, per connector. Pace = calls per minute, averaged over the minutes of a 10-minute window in which the engine was working on the connector
-- (a minute spent waiting counts; a minute in which the engine was not running does not). A window needs at least 5 such minutes to count.
--   SafeCallsPerMinute         the highest pace of a 10-minute window that had no refusal and no warning signal (the engine can sustain this)
--   RefusedAtCallsPerMinute    the lowest pace over the 10 minutes before a minute that had a refusal (a refusal was seen at this pace)
-- NULL = never seen. Where the first is above the second, the tenant refused at a pace it had sustained at another time: it throttles by load, not by pace alone.
DROP VIEW IF EXISTS Http_Headroom;
CREATE VIEW Http_Headroom AS
WITH w AS (
    SELECT Connector, MinuteNo, Calls, Throttled,
           SUM(Calls) OVER win AS Calls10, COUNT(*) OVER win AS Active10, SUM(Throttled) OVER win AS Refusals10, SUM(Warnings) OVER win AS Warnings10,
           SUM(Calls) OVER pre AS Before10, COUNT(*) OVER pre AS ActiveBefore
    FROM Http_ConnectorMinute
    WINDOW win AS (PARTITION BY Connector ORDER BY MinuteNo RANGE BETWEEN 9 PRECEDING AND CURRENT ROW),
           pre AS (PARTITION BY Connector ORDER BY MinuteNo RANGE BETWEEN 10 PRECEDING AND 1 PRECEDING)
)
SELECT Connector,
       MAX(CASE WHEN Active10 >= 5 AND Refusals10 = 0 AND Warnings10 = 0 THEN Calls10 * 1.0 / Active10 END) AS SafeCallsPerMinute,
       MIN(CASE WHEN Throttled > 0 AND ActiveBefore >= 5 THEN Before10 * 1.0 / ActiveBefore END) AS RefusedAtCallsPerMinute,
       SUM(CASE WHEN Active10 >= 5 AND Refusals10 = 0 AND Warnings10 = 0 THEN 1 ELSE 0 END) AS SafeWindows,
       SUM(CASE WHEN Throttled > 0 THEN 1 ELSE 0 END) AS MinutesWithRefusal,
       SUM(Calls) AS Calls
FROM w
GROUP BY Connector;