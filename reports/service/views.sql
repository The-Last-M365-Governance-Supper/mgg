-- Service report views (how each Microsoft 365 service is doing now, which incidents and advisories are open and for how long, the timeline of one issue,
-- how many incidents each service had, and the Message Center posts as a plain list).
-- Reads (their _Current views): Svc_HealthOverview, Svc_Issue, Svc_IssuePost, Svc_Message, and the setup tables Setup_ServiceSetting and Setup_ServiceRule.
--   Svc_Issue is read once more as the landing table, across every complete load, for the history view (Svc_IssueHistory); Load says which loads are complete.
-- Feeds: graph-service-health, graph-service-issues, graph-service-messages. Each feed is independent: the health page needs the first, the issue pages the
--   second, the Message Center page the third.
-- Every landing table and column read here is declared in landing-tables.txt (next to this file): the installer makes each one that no feed has landed yet
-- as an empty table, so every view is readable on a store where no, some or all feeds have run (docs\reports.md).
-- This pack gives Svc_Action (the contract of docs\reports.md) and NO Svc_Ownership: a service, an issue or a Message Center post has no owner in the
-- tenant, so there is nobody to name and nothing for the home page to join per person.
-- Naming: State is Operational, Degraded, Interrupted or Unknown, made from the status of the health overview (see Svc_Service). Kind of an issue is
-- Incident (something is broken) or Advisory (something may be, or a limitation is known). Nothing the collectors landed is dropped without a column that
-- says so: the views add words and ages, they leave nothing out. A text that Microsoft wrote (title, post) is shown as it came.

-- The data date of the pack, one row: the oldest, over the feeds the pack reads, of the start of each feed's newest complete load (the engine's rule, Mgg_FindingPackAsOf;
-- tests\Test-NoClock.ps1 compares the two). "Today" in this pack is this day: every open-for-days, days-to-action and window counts from it, never from the clock. DataDateUtc is the
-- moment, DataDate the day (yyyy-mm-dd); both are empty when no feed ever completed.
DROP VIEW IF EXISTS Svc_DataDate;
CREATE VIEW Svc_DataDate AS
SELECT MIN(L) AS DataDateUtc, substr(MIN(L), 1, 10) AS DataDate
FROM (SELECT MAX(StartedUtc) AS L FROM Load WHERE Status = 'Complete' AND Feed IN ('graph-service-health', 'graph-service-issues', 'graph-service-messages') GROUP BY Feed);

-- Thresholds, one row, from the setup table Setup_ServiceSetting (columns Setting, Value). An empty or missing row means the default.
--   ActionDays    a Message Center post whose action-required date is within this many days (today included) is a finding (MSG-ACTION). Default 14.
--   LongOpenDays  an incident open for this many days or more is a finding (ISSUE-LONG). Default 3.
--   HistoryDays   how far back the incident counts of the Overview look (by the start of the issue). Default 90.
DROP VIEW IF EXISTS Svc_Setting;
CREATE VIEW Svc_Setting AS
SELECT
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_ServiceSetting WHERE lower(trim(Setting)) = 'actiondays'   AND trim(Value) GLOB '[0-9]*' LIMIT 1), 14) AS ActionDays,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_ServiceSetting WHERE lower(trim(Setting)) = 'longopendays' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 3)  AS LongOpenDays,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_ServiceSetting WHERE lower(trim(Setting)) = 'historydays'  AND trim(Value) GLOB '[0-9]*' LIMIT 1), 90) AS HistoryDays;

-- The rules of Svc_Action with their effective state: one row per rule. Setup_ServiceRule (Rule, Enabled, Priority) switches a rule off (Enabled 0, false,
-- no, off) or changes its priority (1 high, 2 medium, 3 low); no row, an empty cell or an unknown value means the default shown here.
DROP VIEW IF EXISTS Svc_Rule;
CREATE VIEW Svc_Rule AS
WITH d(Rule, DefaultPriority, Title) AS (VALUES
         ('SVC-INTERRUPTED', 1, 'A service is interrupted now'),
         ('SVC-DEGRADED',    2, 'A service is degraded now'),
         ('ISSUE-LONG',      2, 'An incident has been open for days'),
         ('MSG-ACTION',      2, 'A message needs action soon'),
         ('MSG-MAJOR',       3, 'A major change is announced')),
     s AS (SELECT upper(trim(Rule)) AS R, MIN(lower(trim(COALESCE(Enabled, '')))) AS En, MIN(trim(COALESCE(Priority, ''))) AS Pr
           FROM Setup_ServiceRule WHERE Rule IS NOT NULL AND trim(Rule) <> '' GROUP BY upper(trim(Rule)))
SELECT d.Rule, d.Title, d.DefaultPriority,
       CASE WHEN s.En IN ('0', 'false', 'no', 'off', 'n') THEN 0 ELSE 1 END AS Enabled,
       CASE WHEN s.Pr IN ('1', '2', '3') THEN CAST(s.Pr AS INTEGER) ELSE d.DefaultPriority END AS Priority,
       CASE WHEN s.R IS NULL THEN 0 ELSE 1 END AS HasSetupRow,
       CASE WHEN s.En IN ('0', 'false', 'no', 'off', 'n') THEN 'Off' WHEN s.En = 'observe' THEN 'Observe' WHEN s.En IN ('1', 'true', 'yes', 'on', 'y') THEN 'On'
            WHEN d.Rule IN () THEN 'Observe' ELSE 'On' END AS Mode      -- Mode: On, Observe or Off. Rules that start in observe when the setup table has no row: list them in IN () above
FROM d LEFT JOIN s ON s.R = d.Rule;

-- One row per issue (incident or advisory) of the newest complete load of graph-service-issues.
--   Kind       Incident, Advisory, or the word the service gave.
--   IsOpen     1 unless the issue is marked resolved or has an end time.
--   OpenDays   days from the start to the data date (Svc_DataDate) for an open issue, from the start to the end for a closed one (one decimal); empty when there is no start.
--   Posts      how many posts the timeline has (graph-service-issues lands them in Svc_IssuePost); LastPost the time of the newest.
DROP VIEW IF EXISTS Svc_Incident;
CREATE VIEW Svc_Incident AS
WITH p AS MATERIALIZED (SELECT issueId, COUNT(*) AS Posts, MAX(createdDateTime) AS LastPost FROM Svc_IssuePost_Current GROUP BY issueId),
     x AS (
         SELECT i.id AS IssueId, i.title AS Title, i.service AS Service, i.feature AS Feature, i.featureGroup AS FeatureGroup,
                CASE lower(COALESCE(i.classification, '')) WHEN 'incident' THEN 'Incident' WHEN 'advisory' THEN 'Advisory' WHEN '' THEN 'Not given' ELSE i.classification END AS Kind,
                i.status AS Status, i.origin AS Origin, i.impactDescription AS Impact,
                CASE WHEN lower(CAST(i.isResolved AS TEXT)) IN ('1', 'true') OR i.endDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN 0 ELSE 1 END AS IsOpen,
                CASE WHEN i.startDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN i.startDateTime END AS Started,
                CASE WHEN i.endDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN i.endDateTime END AS Ended,
                i.lastModifiedDateTime AS LastModified
         FROM Svc_Issue_Current i
         WHERE i.id IS NOT NULL)
SELECT x.IssueId, x.Title, x.Service, x.Feature, x.FeatureGroup, x.Kind, x.Status, x.Origin, x.Impact, x.IsOpen, x.Started, x.Ended, x.LastModified,
       CASE WHEN x.Started IS NOT NULL THEN ROUND(julianday(CASE WHEN x.IsOpen = 1 THEN (SELECT DataDateUtc FROM Svc_DataDate) ELSE COALESCE(x.Ended, x.LastModified, (SELECT DataDateUtc FROM Svc_DataDate)) END) - julianday(x.Started), 1) END AS OpenDays,
       COALESCE(p.Posts, 0) AS Posts, p.LastPost,
       CASE WHEN x.Status IS NULL OR trim(x.Status) = '' THEN 'Not known' WHEN x.Status = 'serviceDegradation' THEN 'Service degradation' WHEN x.Status = 'serviceInterruption' THEN 'Service interruption' WHEN x.Status = 'extendedRecovery' THEN 'Extended recovery' WHEN x.Status = 'serviceRestored' THEN 'Restored' WHEN x.Status = 'investigating' THEN 'Investigating' WHEN x.Status = 'restoringService' THEN 'Restoring the service' WHEN x.Status = 'verifyingService' THEN 'Verifying the service' WHEN x.Status IN ('resolved', 'resolvedExternal') THEN 'Resolved' WHEN x.Status IN ('mitigated', 'mitigatedExternal') THEN 'Mitigated' WHEN x.Status = 'falsePositive' THEN 'False alarm' WHEN x.Status = 'postIncidentReviewPublished' THEN 'Review published' ELSE x.Status END AS StatusLabel,
       CASE WHEN x.Origin IS NULL OR trim(x.Origin) = '' THEN 'Not known' WHEN lower(x.Origin) = 'microsoft' THEN 'Microsoft' WHEN lower(x.Origin) = 'thirdparty' THEN 'Third party' WHEN lower(x.Origin) = 'customer' THEN 'Customer' ELSE x.Origin END AS OriginLabel
FROM x LEFT JOIN p ON p.issueId = x.IssueId;

-- The timeline: one row per post of an issue, with the issue's title and service. PostNo counts from 1 in the order the service gave the posts.
-- Text is the post as it came (a service often writes HTML; ContentType says which).
DROP VIEW IF EXISTS Svc_Post;
CREATE VIEW Svc_Post AS
SELECT p.issueId AS IssueId, i.Title AS Title, i.Service AS Service, i.Kind AS Kind, p.PostNo AS PostNo, p.createdDateTime AS Posted, p.postType AS PostType,
       p.contentType AS ContentType, p.content AS Text,
       CASE WHEN p.postType IS NULL OR trim(p.postType) = '' THEN 'Not known' WHEN lower(p.postType) = 'regular' THEN 'Regular post' WHEN lower(p.postType) = 'quick' THEN 'Quick post' WHEN lower(p.postType) = 'strategic' THEN 'Strategic post' ELSE p.postType END AS PostTypeLabel
FROM Svc_IssuePost_Current p LEFT JOIN Svc_Incident i ON i.IssueId = p.issueId
WHERE p.issueId IS NOT NULL;

-- One row per service of the newest complete load of graph-service-health, with the state now and its open issues.
--   State  Operational: serviceOperational, serviceRestored, postIncidentReviewPublished, falsePositive, resolved, resolvedExternal.
--          Interrupted: serviceInterruption. Unknown: no status. Degraded: every other status (serviceDegradation, investigating, restoringService,
--          verifyingService, extendedRecovery, investigationSuspended, mitigated, mitigatedExternal, confirmed, reported and any value not yet known),
--          so that a new status of the service is never read as good.
--   An issue belongs to a service by the service name (the same text in both feeds, compared without case).
DROP VIEW IF EXISTS Svc_Service;
CREATE VIEW Svc_Service AS
WITH inc AS MATERIALIZED (
         SELECT Service, SUM(IsOpen = 1) AS OpenIssues, SUM(IsOpen = 1 AND Kind = 'Incident') AS OpenIncidents, SUM(IsOpen = 1 AND Kind = 'Advisory') AS OpenAdvisories,
                MAX(CASE WHEN IsOpen = 1 THEN OpenDays END) AS LongestOpenDays
         FROM Svc_Incident GROUP BY Service)
SELECT h.id AS ServiceId, h.service AS Service, h.status AS Status,
       CASE WHEN h.status IS NULL OR trim(h.status) = '' THEN 'Unknown'
            WHEN h.status IN ('serviceOperational', 'serviceRestored', 'postIncidentReviewPublished', 'falsePositive', 'resolved', 'resolvedExternal') THEN 'Operational'
            WHEN h.status = 'serviceInterruption' THEN 'Interrupted'
            ELSE 'Degraded' END AS State,
       COALESCE(inc.OpenIssues, 0) AS OpenIssues, COALESCE(inc.OpenIncidents, 0) AS OpenIncidents, COALESCE(inc.OpenAdvisories, 0) AS OpenAdvisories, inc.LongestOpenDays AS LongestOpenDays,
       CASE WHEN h.status IS NULL OR trim(h.status) = '' THEN 'Not known' WHEN h.status = 'serviceOperational' THEN 'Operating normally' WHEN h.status = 'serviceRestored' THEN 'Restored' WHEN h.status = 'postIncidentReviewPublished' THEN 'Review published' WHEN h.status = 'falsePositive' THEN 'False alarm' WHEN h.status IN ('resolved', 'resolvedExternal') THEN 'Resolved' WHEN h.status = 'serviceInterruption' THEN 'Service interruption' WHEN h.status = 'serviceDegradation' THEN 'Service degradation' WHEN h.status = 'investigating' THEN 'Investigating' WHEN h.status = 'restoringService' THEN 'Restoring the service' WHEN h.status = 'verifyingService' THEN 'Verifying the service' WHEN h.status = 'extendedRecovery' THEN 'Extended recovery' WHEN h.status IN ('mitigated', 'mitigatedExternal') THEN 'Mitigated' ELSE h.status END AS StatusLabel,
       CASE CASE WHEN h.status IS NULL OR trim(h.status) = '' THEN 'Unknown' WHEN h.status IN ('serviceOperational', 'serviceRestored', 'postIncidentReviewPublished', 'falsePositive', 'resolved', 'resolvedExternal') THEN 'Operational' WHEN h.status = 'serviceInterruption' THEN 'Interrupted' ELSE 'Degraded' END WHEN 'Interrupted' THEN 1 WHEN 'Degraded' THEN 2 WHEN 'Unknown' THEN 3 ELSE 4 END AS StateRank
FROM Svc_HealthOverview_Current h LEFT JOIN inc ON inc.Service = h.service COLLATE NOCASE
WHERE h.service IS NOT NULL;

-- Every issue the feed has ever shown, once (the newest row of each id in a complete load), also those that left the service's list since: for counting
-- incidents over time. StartDay is the day of the start (yyyy-mm-dd). An issue the service no longer lists is kept as it was last seen.
DROP VIEW IF EXISTS Svc_IssueHistory;
CREATE VIEW Svc_IssueHistory AS
WITH ids AS MATERIALIZED (
         SELECT MAX(_RowId) AS R FROM Svc_Issue
         WHERE id IS NOT NULL AND _LoadId IN (SELECT LoadId FROM Load WHERE Feed = 'graph-service-issues' AND Status = 'Complete')
         GROUP BY id)
SELECT i.id AS IssueId, i.title AS Title, i.service AS Service,
       CASE lower(COALESCE(i.classification, '')) WHEN 'incident' THEN 'Incident' WHEN 'advisory' THEN 'Advisory' WHEN '' THEN 'Not given' ELSE i.classification END AS Kind,
       i.startDateTime AS Started, substr(i.startDateTime, 1, 10) AS StartDay,
       CAST(julianday((SELECT DataDateUtc FROM Svc_DataDate)) - julianday(i.startDateTime) AS INTEGER) AS AgeDays
FROM Svc_Issue i
WHERE i._RowId IN (SELECT R FROM ids) AND i.startDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*';

-- One row per Message Center post of the newest complete load of graph-service-messages. Plain list, no judgement.
--   Category     Prevent or fix issue, Plan for change, Stay informed (the service's categories in words), else the text as given.
--   Severity     Normal, High, Critical, else as given.
--   ActionInDays whole days from the data date (today of this pack, Svc_DataDate) to the action-required date (negative: the date has passed); empty when there is no date.
--   ActionBand   No action date, Past, Due soon (today up to ActionDays days), Later. SortBand puts them in that order of urgency (Due soon, Past, Later, none).
--   IsCurrent    0 when the post has an end time before the data date.
--   Services, Tags  the lists as one text separated by commas; ServicesJson and TagsJson are the lists as landed (always valid JSON; [] when missing).
DROP VIEW IF EXISTS Svc_MessageList;
CREATE VIEW Svc_MessageList AS
WITH m AS (
         SELECT m.id AS MessageId, m.title AS Title,
                CASE m.category WHEN 'preventOrFixIssue' THEN 'Prevent or fix issue' WHEN 'planForChange' THEN 'Plan for change' WHEN 'stayInformed' THEN 'Stay informed'
                     ELSE COALESCE(NULLIF(m.category, ''), 'Not given') END AS Category,
                CASE lower(COALESCE(m.severity, '')) WHEN 'normal' THEN 'Normal' WHEN 'high' THEN 'High' WHEN 'critical' THEN 'Critical' WHEN '' THEN 'Not given' ELSE m.severity END AS Severity,
                CASE WHEN lower(CAST(m.isMajorChange AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS IsMajorChange,
                CASE WHEN m.actionRequiredByDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN m.actionRequiredByDateTime END AS ActionRequiredBy,
                CASE WHEN m.startDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN m.startDateTime END AS Started,
                CASE WHEN m.endDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN m.endDateTime END AS Ended,
                m.lastModifiedDateTime AS LastModified,
                CASE WHEN json_valid(m.services) THEN m.services ELSE '[]' END AS ServicesJson,
                CASE WHEN json_valid(m.tags) THEN m.tags ELSE '[]' END AS TagsJson
         FROM Svc_Message_Current m
         WHERE m.id IS NOT NULL),
     a AS (
         SELECT m.*, CASE WHEN m.ActionRequiredBy IS NOT NULL THEN CAST(julianday(substr(m.ActionRequiredBy, 1, 10)) - julianday((SELECT DataDate FROM Svc_DataDate)) AS INTEGER) END AS ActionInDays
         FROM m)
SELECT a.MessageId, a.Title, a.Category, a.Severity, a.IsMajorChange, a.ActionRequiredBy, a.ActionInDays,
       CASE WHEN a.ActionInDays IS NULL THEN 'No action date' WHEN a.ActionInDays < 0 THEN 'Past'
            WHEN a.ActionInDays <= (SELECT ActionDays FROM Svc_Setting) THEN 'Due soon' ELSE 'Later' END AS ActionBand,
       CASE WHEN a.ActionInDays IS NULL THEN 4 WHEN a.ActionInDays < 0 THEN 2 WHEN a.ActionInDays <= (SELECT ActionDays FROM Svc_Setting) THEN 1 ELSE 3 END AS SortBand,
       a.Started, a.Ended, a.LastModified,
       CASE WHEN a.Ended IS NOT NULL AND julianday(a.Ended) < julianday((SELECT DataDateUtc FROM Svc_DataDate)) THEN 0 ELSE 1 END AS IsCurrent,
       (SELECT group_concat(value, ', ') FROM json_each(a.ServicesJson)) AS Services, json_array_length(a.ServicesJson) AS ServiceCount,
       (SELECT group_concat(value, ', ') FROM json_each(a.TagsJson)) AS Tags,
       a.ServicesJson, a.TagsJson,
       CASE a.IsMajorChange WHEN 1 THEN 'Yes' WHEN 0 THEN 'No' ELSE 'Not known' END AS IsMajorChangeLabel
FROM a;

-- One row per message and service it names (a message naming three services has three rows; one naming none has one row with the service "No service named"):
-- the view to count and to filter messages by service with.
DROP VIEW IF EXISTS Svc_MessageService;
CREATE VIEW Svc_MessageService AS
SELECT l.MessageId, l.Title, l.Category, l.Severity, l.IsMajorChange, l.ActionRequiredBy, l.ActionInDays, l.ActionBand, l.SortBand, l.Started, l.LastModified, l.IsCurrent, l.Tags,
       CAST(j.value AS TEXT) AS Service
FROM Svc_MessageList l, json_each(l.ServicesJson) j
UNION ALL
SELECT l.MessageId, l.Title, l.Category, l.Severity, l.IsMajorChange, l.ActionRequiredBy, l.ActionInDays, l.ActionBand, l.SortBand, l.Started, l.LastModified, l.IsCurrent, l.Tags,
       'No service named'
FROM Svc_MessageList l WHERE l.ServiceCount = 0;

-- The findings (the contract of docs\reports.md): one row per finding, only for the rules that are switched on in Svc_Rule.
--   SVC-INTERRUPTED  a service is Interrupted now.            SVC-DEGRADED  a service is Degraded now (any status that is not good, see Svc_Service).
--   ISSUE-LONG       an incident that is open and has been for LongOpenDays days or more (an advisory is not counted).
--   MSG-ACTION       a message whose action-required date is today or within the next ActionDays days (a date that has passed is not a finding: Past band).
--   MSG-MAJOR        a message marked as a major change that has not ended.
DROP VIEW IF EXISTS Svc_ActionAll;
CREATE VIEW Svc_ActionAll AS
WITH rl AS MATERIALIZED (SELECT Rule, Priority FROM Svc_Rule WHERE Enabled = 1 AND Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'service' AND State = 'Not collected')),
     c AS (
         SELECT 'SVC-INTERRUPTED' AS Rule, 'Service' AS ObjectType, Service AS ObjectKey, Service AS ObjectName,
                'Status now: ' || COALESCE(Status, 'unknown') || '. Open issues: ' || OpenIssues || '.' AS Detail
         FROM Svc_Service WHERE State = 'Interrupted'
         UNION ALL
         SELECT 'SVC-DEGRADED', 'Service', Service, Service, 'Status now: ' || COALESCE(Status, 'unknown') || '. Open issues: ' || OpenIssues || '.'
         FROM Svc_Service WHERE State = 'Degraded'
         UNION ALL
         SELECT 'ISSUE-LONG', 'Issue', i.IssueId, i.Title, i.Service || ': open for ' || CAST(CAST(i.OpenDays AS INTEGER) AS TEXT) || ' days, status ' || COALESCE(i.Status, 'unknown') || '.'
         FROM Svc_Incident i WHERE i.Kind = 'Incident' AND i.IsOpen = 1 AND i.OpenDays >= (SELECT LongOpenDays FROM Svc_Setting)
         UNION ALL
         SELECT 'MSG-ACTION', 'Message', l.MessageId, l.Title,
                CASE WHEN l.ActionInDays = 0 THEN 'Action is required today.'
                     ELSE 'Action is required in ' || l.ActionInDays || CASE WHEN l.ActionInDays = 1 THEN ' day (' ELSE ' days (' END || substr(l.ActionRequiredBy, 1, 10) || ').' END
         FROM Svc_MessageList l WHERE l.IsCurrent = 1 AND l.ActionInDays IS NOT NULL AND l.ActionInDays >= 0 AND l.ActionInDays <= (SELECT ActionDays FROM Svc_Setting)
         UNION ALL
         SELECT 'MSG-MAJOR', 'Message', l.MessageId, l.Title,
                'Major change' || CASE WHEN l.Services IS NULL THEN '' ELSE ' for ' || l.Services END || CASE WHEN l.Started IS NULL THEN '.' ELSE ', from ' || substr(l.Started, 1, 10) || '.' END
         FROM Svc_MessageList l WHERE l.IsMajorChange = 1 AND l.IsCurrent = 1)
SELECT 'service' AS Pack, c.Rule AS Rule, rl.Priority AS Priority, c.ObjectType AS ObjectType, c.ObjectKey AS ObjectKey, c.ObjectName AS ObjectName, c.Detail AS Detail,
       CASE c.Rule
            WHEN 'SVC-INTERRUPTED' THEN 'Open service health in the Microsoft 365 admin centre for this service, tell the people it affects, and follow the issue until it is resolved.'
            WHEN 'SVC-DEGRADED' THEN 'Read the open issues of this service (Incident look-up) and tell the people it affects if it is more than a minor slow-down.'
            WHEN 'ISSUE-LONG' THEN 'Read the issue (Incident look-up), check whether a workaround exists, and tell the people it affects how long it may last.'
            WHEN 'MSG-ACTION' THEN 'Read the message and do what it asks before its date, or plan who does it.'
            ELSE 'Read the message, decide who is affected and plan the change; set a date for the answer.' END AS WhatToDo
FROM c JOIN rl ON rl.Rule = c.Rule;

-- ===== The open list and the findings loop (docs\reports.md, "The findings loop") =====
-- Svc_Action is the contract view: the findings that need doing now. Svc_ActionAll (above) is every finding of the rules that are evaluated, a rule in observe mode
-- included (Mode 'Observe' in Svc_Rule: the value observe in the Enabled column of Setup_ServiceRule). This view leaves the observed rules out; the engine reads
-- Svc_ActionAll for the history of findings, Mgg_FindingState. The eight columns are the contract's and do not change.
DROP VIEW IF EXISTS Svc_Action;
CREATE VIEW Svc_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo, rt.Title AS RuleTitle
FROM Svc_ActionAll AS a
LEFT JOIN Svc_Rule AS rt ON rt.Rule = a.Rule
WHERE COALESCE(rt.Mode, '') <> 'Observe'
  -- an active exception (Setup_Exception) accepts the finding: not one to do, as in the engine's open list (Mgg_Action); it stays in <Prefix>_ActionAll and in the exception lists (round 16, ask 49)
  AND NOT EXISTS (SELECT 1 FROM Mgg_ExceptionActive AS e WHERE e.Pack = a.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = a.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = a.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND a.ObjectName LIKE e.LikePattern ESCAPE '\')));

-- ===== Status, verdict and pack status (the trio every pack carries: docs\reports.md, "Status and verdict views") =====

-- One row: how current the data behind the service pack is and whether the customer setup it reads is filled, in the shape of Licence_PackStatus (no money). From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness: the time that counts for "data as of" is the END of the newest complete load (Feed_DataFreshness.LastCompleteEndedUtc).
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc, FeedCount, FeedsNotFresh, FeedsNeverCompleted, DataAsOfSentence   as in Licence_PackStatus (a feed that never completed is counted, named, and never read as fresh)
--   SetupCount, SetupFilled, HasSetup, SetupNote   the customer setup tables this pack reads that the customer is expected to fill: how many, how many hold a row, 1 when at least one does, and the sentence ('Not set up: ...' names the empty ones; 'No customer setup is needed for this pack.' without any)
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS Svc_PackStatus;
CREATE VIEW Svc_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'service' AND p.Feed IS NOT NULL),
     a AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN State <> 'Fresh' THEN 1 ELSE 0 END), 0) AS K, MIN(E) AS O, MAX(E) AS W, COUNT(E) AS Done, COALESCE(SUM(CASE WHEN E IS NULL AND C = 'partial' THEN 1 ELSE 0 END), 0) AS Part FROM f),
     o AS MATERIALIZED (SELECT MIN(Feed) AS Feed FROM f WHERE E = (SELECT O FROM a)),
     nv AS MATERIALIZED (SELECT group_concat(Feed, ', ' ORDER BY Feed) AS Names FROM (SELECT Feed FROM f WHERE E IS NULL AND C <> 'partial' ORDER BY Feed LIMIT 3)),
     su AS MATERIALIZED (SELECT 0 AS N, 0 AS F, NULL AS Empty, NULL AS Done)
SELECT a.O AS OldestCompleteUtc, o.Feed AS OldestFeed, a.W AS NewestCompleteUtc, a.N AS FeedCount, a.K AS FeedsNotFresh, a.N - a.Done - a.Part AS FeedsNeverCompleted,
       CASE WHEN a.N = 0 THEN 'No source is registered for this pack, so nothing has been collected.'
            WHEN a.Done = 0 AND a.Part > 0 THEN 'Nothing has been collected completely yet: ' || a.Part || CASE WHEN a.Part = 1 THEN ' source has' ELSE ' sources have' END || ' been loaded in part only' || CASE WHEN a.N > a.Part THEN ', ' || (a.N - a.Part) || ' never loaded' ELSE '' END || '.'
            WHEN a.Done = 0 THEN 'Nothing has been collected yet: ' || CASE WHEN a.N = 1 THEN 'the only source has' ELSE 'none of the ' || a.N || ' sources has' END || ' completed a load.'
            ELSE CASE WHEN a.N - a.Done - a.Part > 0 THEN (a.N - a.Done - a.Part) || CASE WHEN a.N - a.Done - a.Part = 1 THEN ' source' ELSE ' sources' END || ' never loaded: ' || nv.Names || CASE WHEN a.N - a.Done - a.Part > 3 THEN ' and ' || (a.N - a.Done - a.Part - 3) || ' more' ELSE '' END || '. ' ELSE '' END || CASE WHEN a.Part > 0 THEN a.Part || CASE WHEN a.Part = 1 THEN ' source' ELSE ' sources' END || ' loaded in part only. ' ELSE '' END || CASE WHEN a.N > a.Done THEN 'Oldest loaded source: ' ELSE 'Oldest source: ' END || o.Feed || ', ' || substr(replace(a.O, 'T', ' '), 1, 16) || ' UTC. '
                 || CASE WHEN a.K = 0 THEN CASE WHEN a.N = 1 THEN 'The only source is fresh.' ELSE 'All ' || a.N || ' sources are fresh.' END
                         ELSE a.K || ' of ' || a.N || CASE WHEN a.N = 1 THEN ' source' ELSE ' sources' END || CASE WHEN a.K = 1 THEN ' is' ELSE ' are' END || ' not fresh.' END END AS DataAsOfSentence,
       su.N AS SetupCount, su.F AS SetupFilled, CASE WHEN su.F > 0 THEN 1 ELSE 0 END AS HasSetup,
       CASE WHEN su.N = 0 THEN 'No customer setup is needed for this pack.'
            WHEN su.F = 0 THEN 'Not set up: ' || su.Empty || '.'
            WHEN su.F = su.N THEN 'Set up: ' || su.Done || '.'
            ELSE 'Set up: ' || su.Done || '. Not set up: ' || su.Empty || '.' END AS SetupNote,
       a.Part AS FeedsPartial
FROM a CROSS JOIN o CROSS JOIN nv CROSS JOIN su;
-- One row per topic of the service pack in the house shape of Licence_Status: Pack, Topic, Title, Sentence (ready to show), State ('good', 'warn', 'crit' or 'neutral'), Figure (the number the sentence is about; NULL when none), Unit, Ord, Note.
-- Every topic tests the feed or feeds ITS figure comes from, in this order: collected? then set up? then judge. A topic that cannot be judged (not collected, not set up, not comparable yet) is 'neutral' with Figure and Unit both NULL and the reason in the Sentence: never 0, never 'good'.
-- A topic that is only partly collected may keep its Figure when its Sentence says what the figure covers and what is missing; its Note is then 'partial' and its State is never 'good'. Unit is NULL whenever Figure is NULL.
-- Topics, in Ord order: services, actions, incidents, advisories, messages-due, major-changes, history, data-age.
-- Counts come from the kept counter and action views of the pack; the data age and the setup sentence from Svc_PackStatus (read once). Whole-tenant figures; no filter context exists in a view.
-- A signal is a thing to look at, not proof; no topic names the person who did something.
DROP VIEW IF EXISTS Svc_Status;
CREATE VIEW Svc_Status AS
WITH ac AS MATERIALIZED (SELECT COUNT(*) AS AcN, COALESCE(SUM(CASE WHEN Priority = 1 THEN 1 ELSE 0 END), 0) AS AcP FROM Svc_Action),
     ps AS MATERIALIZED (SELECT FeedCount AS PsN, FeedsNotFresh AS PsK, OldestCompleteUtc AS PsO, FeedsNeverCompleted AS PsV, SetupCount AS PsSc, SetupFilled AS PsSf, SetupNote AS PsSn FROM Svc_PackStatus),
     cl AS MATERIALIZED (SELECT ',' || COALESCE(group_concat(Tables, ','), '') || ',' AS L FROM (SELECT p.Tables AS Tables FROM Mgg_PackFreshness p JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'service' AND p.Feed IS NOT NULL AND ff.LastCompleteEndedUtc IS NOT NULL)),
     fl AS MATERIALIZED (SELECT (instr(L, ',svc_healthoverview,') > 0) AS HasHealth, (instr(L, ',svc_issue,') > 0) AS HasIssue, (instr(L, ',svc_message,') > 0) AS HasMsg FROM cl),
     sv AS MATERIALIZED (SELECT COUNT(*) AS SvN, COALESCE(SUM(CASE WHEN State = 'Interrupted' THEN 1 ELSE 0 END), 0) AS SvI, COALESCE(SUM(CASE WHEN State = 'Degraded' THEN 1 ELSE 0 END), 0) AS SvD FROM Svc_Service),
     ss AS MATERIALIZED (SELECT LongOpenDays AS SsLong FROM Svc_Setting),
     si AS MATERIALIZED (SELECT COALESCE(SUM(CASE WHEN Kind = 'Incident' AND IsOpen = 1 THEN 1 ELSE 0 END), 0) AS IncOpen, COALESCE(SUM(CASE WHEN Kind = 'Advisory' AND IsOpen = 1 THEN 1 ELSE 0 END), 0) AS AdvOpen, COALESCE(SUM(CASE WHEN Kind = 'Incident' AND IsOpen = 1 AND OpenDays >= (SELECT SsLong FROM ss) THEN 1 ELSE 0 END), 0) AS IncLong FROM Svc_Incident),
     sm AS MATERIALIZED (SELECT COALESCE(SUM(CASE WHEN IsCurrent = 1 AND ActionBand = 'Due soon' THEN 1 ELSE 0 END), 0) AS MsgDue, COALESCE(SUM(CASE WHEN IsCurrent = 1 AND ActionBand = 'Past' THEN 1 ELSE 0 END), 0) AS MsgPast, COALESCE(SUM(CASE WHEN IsCurrent = 1 AND IsMajorChange = 1 THEN 1 ELSE 0 END), 0) AS MsgMajor FROM Svc_MessageList),
     sh AS MATERIALIZED (SELECT COUNT(*) AS HistN, (SELECT COUNT(*) FROM Load WHERE Feed = 'graph-service-issues' AND Status = 'Complete') AS HistLoads FROM Svc_IssueHistory),
     x AS MATERIALIZED (SELECT * FROM ac CROSS JOIN ps CROSS JOIN fl CROSS JOIN sv CROSS JOIN ss CROSS JOIN si CROSS JOIN sm CROSS JOIN sh),
     o AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8))
SELECT 'service' AS Pack,
       CASE o.column1
         WHEN 1 THEN 'services'
         WHEN 2 THEN 'actions'
         WHEN 3 THEN 'incidents'
         WHEN 4 THEN 'advisories'
         WHEN 5 THEN 'messages-due'
         WHEN 6 THEN 'major-changes'
         WHEN 7 THEN 'history'
         WHEN 8 THEN 'data-age'
       END AS Topic,
       CASE o.column1
         WHEN 1 THEN 'Services now'
         WHEN 2 THEN 'Open findings'
         WHEN 3 THEN 'Open incidents'
         WHEN 4 THEN 'Open advisories'
         WHEN 5 THEN 'Messages that need action'
         WHEN 6 THEN 'Major changes'
         WHEN 7 THEN 'Incident history'
         WHEN 8 THEN 'Data age'
       END AS Title,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasHealth THEN printf('%,d', SvN) || CASE WHEN SvN = 1 THEN ' service' ELSE ' services' END || ': ' || printf('%,d', SvI) || ' interrupted, ' || printf('%,d', SvD) || ' degraded, ' || printf('%,d', SvN - SvI - SvD) || ' with no problem reported' ELSE 'Service health not collected' END
         WHEN 2 THEN CASE WHEN HasHealth THEN printf('%,d', AcN) || CASE WHEN AcN = 1 THEN ' open finding' ELSE ' open findings' END || ', ' || printf('%,d', AcP) || ' priority 1' || CASE WHEN HasIssue AND HasMsg THEN '' ELSE ' (partial: ' || CASE WHEN NOT HasIssue AND NOT HasMsg THEN 'the issues and the messages are' WHEN NOT HasIssue THEN 'the issues are' ELSE 'the messages are' END || ' not collected, so their findings are not counted)' END ELSE CASE WHEN HasIssue OR HasMsg THEN 'Open findings not collected (the service health is not collected; only the findings of ' || CASE WHEN HasIssue AND HasMsg THEN 'the issues and the messages' WHEN HasIssue THEN 'the issues' ELSE 'the messages' END || ' can be counted, and they are not shown here)' ELSE 'Open findings not collected (the service health is not collected)' END END
         WHEN 3 THEN CASE WHEN HasIssue THEN printf('%,d', IncOpen) || CASE WHEN IncOpen = 1 THEN ' open incident' ELSE ' open incidents' END || ', ' || printf('%,d', IncLong) || ' of them open for ' || printf('%,d', SsLong) || ' days or more' ELSE 'Incidents not collected' END
         WHEN 4 THEN CASE WHEN HasIssue THEN printf('%,d', AdvOpen) || CASE WHEN AdvOpen = 1 THEN ' open advisory' ELSE ' open advisories' END ELSE 'Advisories not collected' END
         WHEN 5 THEN CASE WHEN HasMsg THEN printf('%,d', MsgDue) || CASE WHEN MsgDue = 1 THEN ' message needs' ELSE ' messages need' END || ' action soon; ' || printf('%,d', MsgPast) || ' more ' || CASE WHEN MsgPast = 1 THEN 'has' ELSE 'have' END || ' an action date that has passed' ELSE 'Message Center not collected' END
         WHEN 6 THEN CASE WHEN HasMsg THEN printf('%,d', MsgMajor) || CASE WHEN MsgMajor = 1 THEN ' major change is' ELSE ' major changes are' END || ' announced' ELSE 'Message Center not collected' END
         WHEN 7 THEN CASE WHEN HasIssue THEN CASE WHEN HistLoads < 2 THEN 'Only one load is stored, so no history can be told yet' ELSE printf('%,d', HistN) || CASE WHEN HistN = 1 THEN ' issue has' ELSE ' issues have' END || ' been seen in all stored loads' END ELSE 'Incident history not collected' END
         WHEN 8 THEN CASE WHEN PsN = 0 THEN 'No source is registered' WHEN PsO IS NULL THEN 'Nothing has been collected yet' WHEN PsK = 0 THEN CASE WHEN PsN = 1 THEN 'The only source is fresh' ELSE 'All ' || PsN || ' sources fresh' END ELSE PsK || ' of ' || PsN || CASE WHEN PsN = 1 THEN ' source' ELSE ' sources' END || ' not fresh' || CASE WHEN PsV > 0 THEN '; ' || PsV || ' never loaded' ELSE '' END END
       END AS Sentence,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasHealth THEN CASE WHEN SvI > 0 THEN 'crit' WHEN SvD > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 2 THEN CASE WHEN HasHealth THEN CASE WHEN AcP > 0 THEN 'crit' WHEN AcN > 0 THEN 'warn' WHEN HasIssue AND HasMsg THEN 'good' ELSE 'neutral' END ELSE 'neutral' END
         WHEN 3 THEN CASE WHEN HasIssue THEN CASE WHEN IncOpen > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 4 THEN CASE WHEN HasIssue THEN 'neutral' ELSE 'neutral' END
         WHEN 5 THEN CASE WHEN HasMsg THEN CASE WHEN MsgDue > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 6 THEN CASE WHEN HasMsg THEN 'neutral' ELSE 'neutral' END
         WHEN 7 THEN CASE WHEN HasIssue THEN 'neutral' ELSE 'neutral' END
         WHEN 8 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN 'neutral' WHEN PsK > 0 OR PsV > 0 THEN 'warn' ELSE 'good' END
       END AS State,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasHealth THEN SvI + SvD END
         WHEN 2 THEN CASE WHEN HasHealth THEN AcN END
         WHEN 3 THEN CASE WHEN HasIssue THEN IncOpen END
         WHEN 4 THEN CASE WHEN HasIssue THEN AdvOpen END
         WHEN 5 THEN CASE WHEN HasMsg THEN MsgDue END
         WHEN 6 THEN CASE WHEN HasMsg THEN MsgMajor END
         WHEN 7 THEN CASE WHEN HasIssue AND HistLoads >= 2 THEN HistN END
         WHEN 8 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END
       END AS Figure,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasHealth THEN CASE WHEN (SvI + SvD) IS NOT NULL THEN 'services' END END
         WHEN 2 THEN CASE WHEN HasHealth THEN CASE WHEN (AcN) IS NOT NULL THEN 'findings' END END
         WHEN 3 THEN CASE WHEN HasIssue THEN CASE WHEN (IncOpen) IS NOT NULL THEN 'incidents' END END
         WHEN 4 THEN CASE WHEN HasIssue THEN CASE WHEN (AdvOpen) IS NOT NULL THEN 'advisories' END END
         WHEN 5 THEN CASE WHEN HasMsg THEN CASE WHEN (MsgDue) IS NOT NULL THEN 'messages' END END
         WHEN 6 THEN CASE WHEN HasMsg THEN CASE WHEN (MsgMajor) IS NOT NULL THEN 'messages' END END
         WHEN 7 THEN CASE WHEN HasIssue AND HistLoads >= 2 THEN 'issues' END
         WHEN 8 THEN CASE WHEN (CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END) IS NOT NULL THEN 'sources' END
       END AS Unit,
       o.column1 AS Ord,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasHealth THEN NULL END
         WHEN 2 THEN CASE WHEN HasHealth THEN CASE WHEN HasIssue AND HasMsg THEN 'Signals, not proof.' ELSE 'partial' END END
         WHEN 3 THEN CASE WHEN HasIssue THEN NULL END
         WHEN 4 THEN CASE WHEN HasIssue THEN NULL END
         WHEN 5 THEN CASE WHEN HasMsg THEN NULL END
         WHEN 6 THEN CASE WHEN HasMsg THEN NULL END
         WHEN 7 THEN CASE WHEN HasIssue THEN NULL END
         WHEN 8 THEN NULL
       END AS Note
FROM x CROSS JOIN o;
-- The one-sentence verdict of the service pack: the first-look row. It names the most urgent topic of Svc_Status with its figure (crit first, in the order actions, services; then warn, in the order actions, services, incidents, messages-due, data-age); among topics of equal State the open findings (actions) come first; with neither, 'Nothing needs attention first.' (good);
-- when no topic could be judged (nothing collected) it says so (neutral). A topic that rests on data that is not collected or not set up is counted in a closing sentence, never read as fine.
-- Columns: Pack, Verdict ('first-look'), Sentence, State, Ord, Topic (the status topic it comes from), Figure, Unit. Always exactly one row.
DROP VIEW IF EXISTS Svc_Verdict;
CREATE VIEW Svc_Verdict AS
WITH s AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit,
                               CASE WHEN State = 'crit' AND Topic = 'actions' THEN 1 WHEN State = 'crit' AND Topic = 'services' THEN 2 WHEN State = 'crit' THEN 50 WHEN State = 'warn' AND Topic = 'actions' THEN 101 WHEN State = 'warn' AND Topic = 'services' THEN 102 WHEN State = 'warn' AND Topic = 'incidents' THEN 103 WHEN State = 'warn' AND Topic = 'messages-due' THEN 104 WHEN State = 'warn' AND Topic = 'data-age' THEN 105 WHEN State = 'warn' THEN 150 END AS Rk,
                               CASE WHEN Topic <> 'setup' AND (Sentence LIKE '%not collected%' OR Sentence LIKE '%not set up%') THEN 1 ELSE 0 END AS Nc
                        FROM Svc_Status),
     b AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit FROM s WHERE Rk IS NOT NULL ORDER BY Rk LIMIT 1),
     k AS MATERIALIZED (SELECT COALESCE(SUM(Nc), 0) AS Nc, COALESCE(SUM(CASE WHEN State = 'good' THEN 1 ELSE 0 END), 0) AS G FROM s)
SELECT 'service' AS Pack, 'first-look' AS Verdict,
       CASE WHEN b.Topic IS NOT NULL THEN CASE b.State WHEN 'crit' THEN 'Most urgent: ' ELSE 'Next to look at: ' END || b.Sentence 
            WHEN k.G > 0 THEN 'Nothing needs attention first.'
            ELSE 'Nothing can be judged yet.' END
       || CASE WHEN k.Nc > 0 THEN ' ' || k.Nc || CASE WHEN k.Nc = 1 THEN ' topic rests' ELSE ' topics rest' END || ' on data that is not collected or not set up.' ELSE '' END AS Sentence,
       CASE WHEN b.Topic IS NOT NULL THEN b.State WHEN k.G > 0 THEN 'good' ELSE 'neutral' END AS State, 1 AS Ord,
       b.Topic AS Topic, b.Figure AS Figure, b.Unit AS Unit
FROM k LEFT JOIN b ON 1;
