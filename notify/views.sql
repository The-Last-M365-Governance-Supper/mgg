-- Views the two shipped notification examples read (docs\notifications.md). They are ordinary report views: install them with
--   pwsh -NoProfile -File src\Install-MggReport.ps1 -File notify\views.sql
-- after the apps, groups and home packs. They only select from the packs' own views; nothing in a pack is changed.
-- The thresholds live here (and in the packs' setting tables), never in the notification code.

-- Credentials that need a decision: expired (Critical) or ending within 30 days (Warning). App_Credential holds no secret value.
DROP VIEW IF EXISTS Notify_AppCredential;
CREATE VIEW Notify_AppCredential AS
SELECT Name, HolderKind, CredentialType, EndDateTime, DaysToExpiry,
       CASE WHEN Expired = 1 THEN 'Critical' ELSE 'Warning' END AS Status
FROM App_Credential
WHERE Expired = 1 OR ExpiresIn30 = 1;

-- One row: the tiles of the credential mail.
DROP VIEW IF EXISTS Notify_AppCredentialSummary;
CREATE VIEW Notify_AppCredentialSummary AS
SELECT COUNT(*) AS Total,
       COALESCE(SUM(Expired), 0) AS Expired,
       COALESCE(SUM(ExpiresIn30), 0) AS Expiring,
       COUNT(*) - COALESCE(SUM(Expired), 0) - COALESCE(SUM(ExpiresIn30), 0) AS Healthy,
       (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM App_Credential;

-- Group findings with the active owner's mail address, name and department. A group with no owner (or only disabled owners) keeps one row with empty owner columns.
DROP VIEW IF EXISTS Notify_GroupAction;
CREATE VIEW Notify_GroupAction AS
SELECT a.Rule, a.Priority, a.ObjectName AS GroupName, a.Detail, a.WhatToDo,
       p.DisplayName AS OwnerName, p.Mail AS OwnerMail, p.Department AS Department
FROM Mgg_Action a
LEFT JOIN Mgg_Ownership o ON o.Pack = a.Pack AND o.ObjectType = a.ObjectType AND o.ObjectKey = a.ObjectKey AND o.PersonState = 'Active'
LEFT JOIN Group_Person p ON p.PersonKey = o.PersonKey
WHERE a.Pack = 'groups';

-- ====================================================================================================================================================
-- Views of the notification definitions (docs\notifications.md). All are read-only selects over the packs' own views and the engine contracts
-- (Mgg_Action, Mgg_Ownership, Mgg_ObjectEntity). Thresholds are the packs' own settings (Licence_Setting ...); nothing here is a number of this file's own.
-- Every view that feeds a mail has an AsOf column: the date of the newest complete load, the date the data was true.
-- ====================================================================================================================================================

-- One row: the date of the newest complete load of any feed (the data's "as of"); today when nothing has loaded.
DROP VIEW IF EXISTS Notify_AsOf;
CREATE VIEW Notify_AsOf AS
SELECT COALESCE((SELECT substr(MAX(LastCompleteUtc), 1, 10) FROM Mgg_PackFreshness), date('now')) AS AsOf;

-- A person by the key the ownership contract uses (lower case: Group_Person's PersonKey is lower(Id) already; a plain column keeps the index of the kept table usable in a join): mail address (else sign-in name), name, department.
DROP VIEW IF EXISTS Notify_Person;
CREATE VIEW Notify_Person AS
SELECT PersonKey,
       COALESCE(NULLIF(trim(Mail), ''), NULLIF(trim(UserPrincipalName), '')) AS OwnerMail,
       DisplayName AS OwnerName, Department
FROM Group_Person;

-- The entity of an object, one row per pack and object (the contract can hold two rows for an app and its service principal; the first name wins).
DROP VIEW IF EXISTS Notify_EntityOf;
CREATE VIEW Notify_EntityOf AS
SELECT Pack, lower(ObjectKey) AS ObjectKey, MIN(Entity) AS Entity
FROM Mgg_ObjectEntity WHERE Entity IS NOT NULL AND trim(Entity) <> ''
GROUP BY Pack, lower(ObjectKey);

-- Every finding of a pack whose objects have owners (Mgg_Ownership has rows for the pack), once per ACTIVE owner with an address. A finding with no such owner
-- keeps one row with Resolved = 'No' and empty owner columns: it goes to the governance team, never silently away. Identity, licence, room, service and retention
-- findings are about people or tenant-wide things, not owned objects: they are in Notify_EntityFinding.
DROP VIEW IF EXISTS Notify_OwnedFinding;
CREATE VIEW Notify_OwnedFinding AS
SELECT a.Pack, a.Rule, a.Priority,
       CASE a.Priority WHEN 1 THEN '1 Act now' WHEN 2 THEN '2 Act soon' ELSE '3 When you can' END AS PriorityLabel,
       a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo,
       COALESCE((SELECT MIN(rt.Title) FROM Mgg_RuleTitle rt WHERE rt.Pack = a.Pack AND rt.Rule = a.Rule), a.Rule) AS RuleTitle,
       ow.OwnerMail, ow.OwnerName, e.Entity,
       CASE WHEN ow.OwnerMail IS NULL THEN 'No' ELSE 'Yes' END AS Resolved,
       CASE WHEN ow.OwnerMail IS NOT NULL THEN '' WHEN oc.Owners IS NULL
            THEN 'No owner on record' ELSE 'Every owner is disabled, gone, a guest or has no address' END AS WhyUnresolved,
       (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM Mgg_Action a
LEFT JOIN (SELECT o.Pack, lower(o.ObjectKey) AS ObjectKey, p.OwnerMail, p.OwnerName
           FROM Mgg_Ownership o JOIN Notify_Person p ON p.PersonKey = lower(o.PersonKey)
           WHERE o.PersonState = 'Active' AND p.OwnerMail IS NOT NULL) ow ON ow.Pack = a.Pack AND ow.ObjectKey = lower(a.ObjectKey)
LEFT JOIN Notify_EntityOf e ON e.Pack = a.Pack AND e.ObjectKey = lower(a.ObjectKey)
LEFT JOIN (SELECT Pack, lower(ObjectKey) AS ObjectKey, COUNT(*) AS Owners FROM Mgg_Ownership GROUP BY Pack, lower(ObjectKey)) oc ON oc.Pack = a.Pack AND oc.ObjectKey = lower(a.ObjectKey)
WHERE a.Pack IN (SELECT DISTINCT Pack FROM Mgg_Ownership);

-- One row per pack: how many findings are open, by priority (for the governance team's overview).
DROP VIEW IF EXISTS Notify_PackCount;
CREATE VIEW Notify_PackCount AS
SELECT Pack, COUNT(*) AS Findings, SUM(Priority = 1) AS Priority1, SUM(Priority = 2) AS Priority2, SUM(Priority = 3) AS Priority3, (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM Mgg_Action GROUP BY Pack;

-- Every finding with the entity of its object. Entity is empty for a tenant-wide finding (a licence pool, a service, a room) and for an object the
-- entity dimension could not place; Scoped says which. Licence findings use the pack's own entity answer (Licence_ActionEntity).
DROP VIEW IF EXISTS Notify_EntityFinding;
CREATE VIEW Notify_EntityFinding AS
SELECT a.Pack, a.Rule, a.Priority,
       CASE a.Priority WHEN 1 THEN '1 Act now' WHEN 2 THEN '2 Act soon' ELSE '3 When you can' END AS PriorityLabel,
       a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo,
       COALESCE((SELECT MIN(rt.Title) FROM Mgg_RuleTitle rt WHERE rt.Pack = a.Pack AND rt.Rule = a.Rule), a.Rule) AS RuleTitle,
       COALESCE(e.Entity, CASE WHEN a.Pack = 'licences' AND le.Entity IS NOT NULL AND le.Entity NOT IN ('Tenant-wide', '') THEN le.Entity END) AS Entity,
       CASE WHEN COALESCE(e.Entity, CASE WHEN a.Pack = 'licences' AND le.Entity IS NOT NULL AND le.Entity NOT IN ('Tenant-wide', '') THEN le.Entity END) IS NULL THEN 'No' ELSE 'Yes' END AS Scoped,
       (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM Mgg_Action a
LEFT JOIN Notify_EntityOf e ON e.Pack = a.Pack AND e.ObjectKey = lower(a.ObjectKey)
LEFT JOIN Licence_ActionEntity le ON a.Pack = 'licences' AND le.Rule = a.Rule AND le.ObjectKey = a.ObjectKey;

-- Findings per entity and pack, with the worst priority.
DROP VIEW IF EXISTS Notify_EntityPack;
CREATE VIEW Notify_EntityPack AS
SELECT Entity, Pack, COUNT(*) AS Findings, MIN(Priority) AS WorstPriority, SUM(Priority = 1) AS Priority1, (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM Notify_EntityFinding WHERE Scoped = 'Yes'
GROUP BY Entity, Pack;

-- Licence reclaim seats of the three states that ask for a person: Certain (remove), Check first (what breaks, what to check) and Attention. One row per seat,
-- under the seat's entity (its label when the entity is not known, so the row still has a scope the governance team sees as a scope without recipients).
-- Kept, tidy-up and not-a-candidate rows are not here. The two kinds of value are never added: YearlyValue is Certain only, CheckValue Check first only.
DROP VIEW IF EXISTS Notify_LicenceReclaim;
CREATE VIEW Notify_LicenceReclaim AS
SELECT COALESCE(p.EntityLabel, '7 Unknown') AS Entity, r.Decision, r.UserPrincipalName AS Account, r.DisplayName AS Name,
       COALESCE(r.ProductName, r.SkuPartNumber) AS Licence, r.Reason, r.AccountState,
       r.StateDetail AS Detail, r.WhatBreaks, r.CheckBefore, r.RetentionCaveat,
       r.YearlyValue AS RemoveValue, r.CheckValue, r.Currency,
       CASE WHEN r.Decision LIKE '%Certain' THEN 'Remove the licence.'
            WHEN r.Decision LIKE '%Check first' THEN 'Check first: ' || COALESCE(NULLIF(r.CheckBefore, ''), 'what depends on the account') || ' Then remove the licence or keep it.'
            ELSE 'Confirm that the room or device needs this licence; remove it if not.' END AS WhatToDo,
       (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM Licence_Reclaim r
LEFT JOIN Licence_Person p ON p.UserId = lower(r.UserId)
WHERE r.Decision LIKE '%Certain' OR r.Decision LIKE '%Check first' OR r.Decision LIKE '%Attention';

-- Do-not-delete entries that need a decision, once for the requesting entity and once for the current entity (one row when they are the same).
-- The signals are Licence_DoNotDelete's own; "no review date" counts only after ListStaleDays days on the list (the pack's setting).
DROP VIEW IF EXISTS Notify_DoNotDeleteReview;
CREATE VIEW Notify_DoNotDeleteReview AS
WITH d AS (
  SELECT Value, Kind, Scope, Signal, Status, RequestedByEntity, CurrentEntity, ReviewOn, DaysOnList, Reason, Reference, MatchedName, DecidedBy
  FROM Licence_DoNotDelete
  WHERE Signal IN ('Account not found', 'Past review date', 'Entity changed since request')
     OR (Signal = 'No review date' AND DaysOnList > (SELECT CAST(Value AS INTEGER) FROM Licence_Setting WHERE Setting = 'ListStaleDays'))),
 k(N) AS (VALUES (1), (2)),
 -- d is read ONCE and used for both parts (SQLite 3.54.1 expands a common table expression again at every mention: "VIEWs and/or subqueries nested too deep")
 x AS (
  SELECT d.*, CASE k.N WHEN 1 THEN COALESCE(NULLIF(trim(RequestedByEntity), ''), 'No requesting entity') ELSE trim(CurrentEntity) END AS ForEntity,
         CASE k.N WHEN 1 THEN 'You requested it' ELSE 'The account is now yours' END AS YourPart
  FROM k CROSS JOIN d
  WHERE k.N = 1 OR (trim(COALESCE(CurrentEntity, '')) <> '' AND lower(trim(CurrentEntity)) <> lower(trim(COALESCE(RequestedByEntity, '')))))
SELECT ForEntity AS Entity, YourPart, Value AS Account, MatchedName AS Name, Signal, Reason, Reference, ReviewOn, DaysOnList,
       RequestedByEntity, CurrentEntity,
       CASE Signal WHEN 'Past review date' THEN 'Decide again: keep it on the list with a new review date, or take it off.'
                   WHEN 'Entity changed since request' THEN 'The new entity confirms the exemption, or it is taken off the list.'
                   WHEN 'Account not found' THEN 'The account no longer exists: take the entry off the list.'
                   ELSE 'Set a review date, or take the entry off the list.' END AS WhatToDo,
       (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM x;

-- Licences that run out inside the pack's own window (RunwayWarnWeeks), from the projection; the date, the date after the Certain reclaim, units and cost to buy.
DROP VIEW IF EXISTS Notify_LicenceRunway;
CREATE VIEW Notify_LicenceRunway AS
SELECT ProductName AS Licence, PurchasedUnits, ConsumedUnits, FreeUnits, WeeksToRunOut, RunOutDate, RunOutDateAfterReclaim, CertainSeats,
       UnitsToBuy3M, Cost3M, Currency,
       CASE WHEN UnitsToBuy3M > 0 THEN 'Buy ' || UnitsToBuy3M || ' unit(s) or reclaim seats before ' || RunOutDate || '.' ELSE 'Plan the purchase or reclaim seats before ' || RunOutDate || '.' END AS WhatToDo,
       (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM Licence_Projection
WHERE ProjectionState = 'OK' AND WeeksToRunOut IS NOT NULL
  AND WeeksToRunOut <= (SELECT Value FROM Licence_Setting WHERE Setting = 'RunwayWarnWeeks');

-- Pools with no projection, said in words (the state and its detail). Not an alarm: a reason why no date is given.
DROP VIEW IF EXISTS Notify_LicenceNoProjection;
CREATE VIEW Notify_LicenceNoProjection AS
SELECT ProductName AS Licence, PurchasedUnits, FreeUnits, ProjectionState AS State, StateDetail AS Detail,
       CASE ProjectionState WHEN 'History too short' THEN 'Wait for more loads; until then there is no run-out date.' ELSE 'Nothing to do.' END AS WhatToDo,
       (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM Licence_Projection
WHERE ProjectionState <> 'OK';

-- Application findings that combine a powerful app with a weakness, with the app's tier and what it allows. Owner columns as in Notify_OwnedFinding; an app with
-- no active owner keeps one row with Resolved = 'No' (it goes to the governance team: HIGHNOOWNER always).
DROP VIEW IF EXISTS Notify_AppHighRisk;
CREATE VIEW Notify_AppHighRisk AS
SELECT d.Pack, d.Rule, d.RuleTitle, d.Priority, d.ObjectKey, d.ObjectName AS App, d.TierLabel AS Tier, d.Detail, d.WhatToDo,
       ow.OwnerMail, ow.OwnerName,
       CASE WHEN ow.OwnerMail IS NULL THEN 'No' ELSE 'Yes' END AS Resolved,
       (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM App_ActionDetail d
LEFT JOIN (SELECT lower(o.ObjectKey) AS ObjectKey, p.OwnerMail, p.OwnerName
           FROM Mgg_Ownership o JOIN Notify_Person p ON p.PersonKey = lower(o.PersonKey)
           WHERE o.Pack = 'apps' AND o.PersonState = 'Active' AND p.OwnerMail IS NOT NULL) ow ON ow.ObjectKey = lower(d.ObjectKey)
WHERE d.Rule IN ('HIGHNOOWNER', 'SOLEOWNERHIGH', 'UNUSEDLIVECRED', 'SECRETONHIGH', 'HIGHUNUSED', 'HIGHPRIV', 'THIRDPARTYHIGH');

-- Exposure findings on sites, once per active site owner with an address. A site with no such owner keeps one row with Resolved = 'No' (the governance team).
-- When the sites owner feeds are not collected, every row is unresolved and says so.
DROP VIEW IF EXISTS Notify_SiteFinding;
CREATE VIEW Notify_SiteFinding AS
SELECT Pack, Rule, RuleTitle, Priority, ObjectKey, ObjectName AS Site, Detail, WhatToDo, OwnerMail, OwnerName, Resolved, WhyUnresolved, AsOf
FROM Notify_OwnedFinding
WHERE Pack = 'sites' AND Rule IN ('EVERYONE', 'EVERYONEOPENSEARCH', 'OpenToEveryone', 'EVERYONEPRIVATEGROUP', 'OpenerThanTenant', 'GroupGone', 'Inactive', 'InactiveLarge');

-- Do-not-delete entries whose review date has passed: accepted exceptions the governance team should look at again (the entry keeps protecting the account meanwhile).
-- The apps pack's accepted list (Setup_AppExpected) has no review date, so it has no row here.
DROP VIEW IF EXISTS Notify_AcceptedReview;
CREATE VIEW Notify_AcceptedReview AS
SELECT Value, RequestedByEntity, ReviewOn, DaysOnList, (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM Licence_DoNotDelete WHERE Expired = 1;

-- How long findings have been open and how many notices went out: one row per definition, audience, pack and rule. Reads the engine's finding state when it exists;
-- the notice ledger alone is enough for the counts (NotifyLedger: docs\notifications.md).
DROP VIEW IF EXISTS Notify_FindingAge;
CREATE VIEW Notify_FindingAge AS
SELECT Definition, Audience, Pack, Rule, COUNT(*) AS Findings, SUM(TimesNotified) AS Notices, MAX(TimesNotified) AS MostNotices,
       MIN(FirstNotifiedUtc) AS OldestNoticeUtc, MAX(LastNotifiedUtc) AS LastNoticeUtc,
       CAST(MAX(julianday('now') - julianday(FirstNotifiedUtc)) AS INTEGER) AS DaysSinceFirstNotice,
       SUM(SteppedUpUtc IS NOT NULL) AS SteppedUp
FROM NotifyLedger GROUP BY Definition, Audience, Pack, Rule;

-- The licence reconciliation findings for the licensing team: a direct assignment where the licence is given by group, assignment errors, group members without the licence, a new licence that no group gives.
-- A pool-level finding (tenant-wide), so it has no owner: it goes to one team.
DROP VIEW IF EXISTS Notify_LicenceGovernance;
CREATE VIEW Notify_LicenceGovernance AS
SELECT a.Pack, a.Rule, a.Priority, CASE a.Priority WHEN 1 THEN '1 Act now' WHEN 2 THEN '2 Act soon' ELSE '3 When you can' END AS PriorityLabel,
       a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo, COALESCE((SELECT MIN(rt.Title) FROM Mgg_RuleTitle rt WHERE rt.Pack = a.Pack AND rt.Rule = a.Rule), a.Rule) AS RuleTitle, (SELECT AsOf FROM Notify_AsOf) AS AsOf
FROM Mgg_Action a
WHERE a.Pack = 'licences' AND a.Rule IN ('group-direct', 'assignment-errors', 'group-members-unlicensed', 'new-licence');
