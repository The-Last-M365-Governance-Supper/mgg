-- Licence report views (per-user licences and group-based licensing).
-- Reads: Entra_License, Entra_UserLicense, Entra_LicensingGroup, Entra_LicensingGroupLicense, Entra_LicensingGroupMember, Entra_User (their _Current views),
--        Exo_Mailbox, Exo_MailboxStatistics, Report_MailboxUsageDetail, Entra_UserSignInActivity (their _Current views), Mgg_ObjectEntity (the entity dimension, empty when not installed),
--        and your setup tables Setup_LicenceBaseline, Setup_LicenceClass, Setup_LicenceProduct, Setup_LicencePrice, Setup_LicenceFamily, Setup_LicenceRule, Setup_LicenceSetting, Setup_LicenceKeep and the engine's Setup_DoNotDelete.
-- Feeds:  graph-licenses, graph-user-licenses, graph-licensing-groups, graph-users.
-- Which groups are licensing groups is not decided here: it is the list the graph-licensing-groups feed was given.
-- Every view is dropped and created again, so the file can be applied as often as needed.
-- Rules that are a choice (what counts as an error, what counts as a person) are stated at the view that makes them.

-- The data date of the pack, one row: the oldest, over the feeds the pack reads, of the start of each feed's newest complete load (the engine's rule, Mgg_FindingPackAsOf;
-- tests\Test-NoClock.ps1 compares the two). Every age, days-since, window and "past a date" test of the pack counts from it, never from the clock: the page of a store whose collection
-- stopped says what was true when it stopped. DataDateUtc is the moment, DataDate the day (yyyy-mm-dd); both are empty when no required feed ever completed. NotCollected names the evidence-only feeds (landing-tables.txt, "# evidence-only") that have no complete load; EvidenceText says of EACH evidence feed "<what> as of <its own date>", "(old)" when it is older than EvidenceOldCadences cadences (setup setting, default 2) before the data date, or "<what> not collected"; OldEvidence names the old ones. Evidence never moves the data date and never makes the pack stale.
DROP VIEW IF EXISTS Licence_DataDate;
CREATE VIEW Licence_DataDate AS
-- Every input is read ONCE: the newest load of each evidence feed from one grouped read of Load joined to Feed, the data date (r) once inside s, and s once, packed into one JSON array (not collected, text, old) that the three
-- evidence columns unpack. SQLite 3.54.1 expands a common table expression again at every mention and refuses the views that stand on this one ("VIEWs and/or subqueries nested too deep"); a Grafana
-- data source brings its own SQLite. The two date columns stay apart from the pack, so a view that reads only the date (nearly every reader) drops the pack when it is read: no cost in the final plan.
WITH ev(Ord, Feed, What) AS (VALUES (1, 'exo-mailboxes', 'mailbox data'), (2, 'exo-mailbox-statistics', 'mailbox statistics'), (3, 'graph-report-mailbox-usage', 'mailbox usage report'), (4, 'graph-user-signin-activity', 'sign-in data'), (5, 'graph-report-active-users', 'usage report of the services'), (6, 'graph-report-teams-user-activity', 'Teams usage report'), (7, 'graph-subscriptions', 'subscription data')),
     r AS MATERIALIZED (SELECT MIN(L) AS D FROM (SELECT MAX(StartedUtc) AS L FROM Load WHERE Status = 'Complete' AND Feed IN ('graph-licenses', 'graph-user-licenses', 'graph-licensing-groups', 'graph-users') GROUP BY Feed)),
     s AS MATERIALIZED (
         SELECT x.Ord AS Ord, x.Feed AS Feed, x.What AS What, x.L AS L,
                CASE WHEN x.L IS NULL THEN 'Not collected'
                     WHEN r.D IS NOT NULL AND julianday(r.D) - julianday(x.L) > COALESCE((SELECT CAST(trim(Value) AS REAL) FROM Setup_LicenceSetting WHERE lower(trim(Setting)) = 'evidenceoldcadences' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 2) * x.C / 1440.0 THEN 'Old' ELSE 'Current' END AS State
         FROM (SELECT ev.Ord AS Ord, ev.Feed AS Feed, ev.What AS What, l.L AS L, COALESCE(COALESCE(f.CadenceOverride, f.CadenceMinutes), 1440) AS C
               FROM ev LEFT JOIN (SELECT Feed, MAX(StartedUtc) AS L FROM Load WHERE Status = 'Complete' GROUP BY Feed) AS l ON l.Feed = ev.Feed LEFT JOIN Feed AS f ON f.Name = ev.Feed) AS x CROSS JOIN r)
SELECT (SELECT D FROM r) AS DataDateUtc, substr((SELECT D FROM r), 1, 10) AS DataDate,
       json_extract(z.p, '$[0]') AS NotCollected, json_extract(z.p, '$[1]') AS EvidenceText, json_extract(z.p, '$[2]') AS OldEvidence
FROM (SELECT (SELECT json_array(group_concat(CASE WHEN q.State = 'Not collected' THEN q.Feed END, ', '),
                                             group_concat(q.Txt, '; '),
                                             group_concat(CASE WHEN q.State = 'Old' THEN q.What END, ', '))
                           FROM (SELECT s.Feed AS Feed, s.What AS What, s.State AS State,
                                        s.What || CASE s.State WHEN 'Not collected' THEN ' not collected' WHEN 'Old' THEN ' as of ' || substr(s.L, 1, 10) || ' (old)' ELSE ' as of ' || substr(s.L, 1, 10) END AS Txt
                                 FROM s ORDER BY s.Ord) AS q) AS p) AS z;

-- One row per evidence-only feed of the pack (landing-tables.txt, "# evidence-only"): the date of ITS OWN newest complete load, and State: Current, Old (older than Setup_LicenceSetting's EvidenceOldCadences cadences of the feed,
-- default 2, before the data date of the pack) or Not collected (no complete load). Text is what a page says: "<what> as of <date>", with "(old)", or "<what> not collected". Evidence is never undated:
-- a result that rests on it says so. It never makes the pack stale and never holds the finding history; it may support a finding, but its age or absence never makes one certain.
DROP VIEW IF EXISTS Licence_EvidenceState;
CREATE VIEW Licence_EvidenceState AS
WITH ev(Ord, Feed, What) AS (VALUES (1, 'exo-mailboxes', 'mailbox data'), (2, 'exo-mailbox-statistics', 'mailbox statistics'), (3, 'graph-report-mailbox-usage', 'mailbox usage report'), (4, 'graph-user-signin-activity', 'sign-in data'), (5, 'graph-report-active-users', 'usage report of the services'), (6, 'graph-report-teams-user-activity', 'Teams usage report'), (7, 'graph-subscriptions', 'subscription data')),
     s AS MATERIALIZED (
         SELECT x.Ord AS Ord, x.Feed AS Feed, x.What AS What, x.L AS L,
                CASE WHEN x.L IS NULL THEN 'Not collected'
                     WHEN (SELECT DataDateUtc FROM Licence_DataDate) IS NOT NULL AND julianday((SELECT DataDateUtc FROM Licence_DataDate)) - julianday(x.L) > COALESCE((SELECT CAST(trim(Value) AS REAL) FROM Setup_LicenceSetting WHERE lower(trim(Setting)) = 'evidenceoldcadences' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 2) * x.C / 1440.0 THEN 'Old' ELSE 'Current' END AS State
         FROM (SELECT ev.Ord AS Ord, ev.Feed AS Feed, ev.What AS What, (SELECT MAX(StartedUtc) FROM Load WHERE Feed = ev.Feed AND Status = 'Complete') AS L,
                      COALESCE((SELECT COALESCE(CadenceOverride, CadenceMinutes) FROM Feed WHERE Name = ev.Feed), 1440) AS C FROM ev) AS x)
SELECT s.Feed AS Feed, s.What AS What, s.L AS LastCompleteUtc, substr(s.L, 1, 10) AS DataDate, s.State AS State, s.What || CASE s.State WHEN 'Not collected' THEN ' not collected' WHEN 'Old' THEN ' as of ' || substr(s.L, 1, 10) || ' (old)' ELSE ' as of ' || substr(s.L, 1, 10) END AS Text FROM s ORDER BY s.Ord;

-- One row per licence the tenant has: the pool. Available = enabled - consumed, the only figure Microsoft's numbers support
-- without a definition of your own. Enabled (prepaidUnits.enabled) does not include units in warning, suspended or locked-out state: Microsoft lists them as separate counts, so suspended units are already
-- OUTSIDE EnabledUnits and AvailableUnits, and every figure built on EnabledUnits (utilisation, runway, units to buy) leaves them out; they are shown beside it (SuspendedUnits, WarningUnits, LockedOutUnits).
--   UsableUnits (last columns)  units that can be assigned today: enabled - consumed, never below 0
--   UnitsNote                   NULL, or '{s} units are suspended and cannot be assigned; {w} are in a grace period' (singular forms; only the part that applies)
DROP VIEW IF EXISTS Licence_Pool;
CREATE VIEW Licence_Pool AS
SELECT
    l.skuId                                                        AS SkuId,
    l.skuPartNumber                                                AS SkuPartNumber,
    l.capabilityStatus                                             AS CapabilityStatus,
    l.appliesTo                                                    AS AppliesTo,
    CAST(json_extract(l.prepaidUnits, '$.enabled')   AS INTEGER)   AS EnabledUnits,
    CAST(json_extract(l.prepaidUnits, '$.warning')   AS INTEGER)   AS WarningUnits,
    CAST(json_extract(l.prepaidUnits, '$.suspended') AS INTEGER)   AS SuspendedUnits,
    CAST(json_extract(l.prepaidUnits, '$.lockedOut') AS INTEGER)   AS LockedOutUnits,
    CAST(l.consumedUnits AS INTEGER)                               AS ConsumedUnits,
    CAST(json_extract(l.prepaidUnits, '$.enabled') AS INTEGER) - CAST(l.consumedUnits AS INTEGER) AS AvailableUnits,
    COALESCE(pm.ProductName, l.skuPartNumber, l.skuId)             AS ProductName,
    MAX(COALESCE(CAST(json_extract(l.prepaidUnits, '$.enabled') AS INTEGER), 0) - COALESCE(CAST(l.consumedUnits AS INTEGER), 0), 0) AS UsableUnits,
    CASE WHEN COALESCE(CAST(json_extract(l.prepaidUnits, '$.suspended') AS INTEGER), 0) > 0 OR COALESCE(CAST(json_extract(l.prepaidUnits, '$.warning') AS INTEGER), 0) > 0
         THEN CASE WHEN COALESCE(CAST(json_extract(l.prepaidUnits, '$.suspended') AS INTEGER), 0) > 0 THEN printf('%,d', COALESCE(CAST(json_extract(l.prepaidUnits, '$.suspended') AS INTEGER), 0)) || CASE WHEN COALESCE(CAST(json_extract(l.prepaidUnits, '$.suspended') AS INTEGER), 0) = 1 THEN ' unit is' ELSE ' units are' END || ' suspended and cannot be assigned' ELSE '' END
              || CASE WHEN COALESCE(CAST(json_extract(l.prepaidUnits, '$.suspended') AS INTEGER), 0) > 0 AND COALESCE(CAST(json_extract(l.prepaidUnits, '$.warning') AS INTEGER), 0) > 0 THEN '; ' ELSE '' END
              || CASE WHEN COALESCE(CAST(json_extract(l.prepaidUnits, '$.warning') AS INTEGER), 0) > 0 THEN printf('%,d', COALESCE(CAST(json_extract(l.prepaidUnits, '$.warning') AS INTEGER), 0)) || CASE WHEN COALESCE(CAST(json_extract(l.prepaidUnits, '$.suspended') AS INTEGER), 0) > 0 THEN CASE WHEN COALESCE(CAST(json_extract(l.prepaidUnits, '$.warning') AS INTEGER), 0) = 1 THEN ' is' ELSE ' are' END ELSE CASE WHEN COALESCE(CAST(json_extract(l.prepaidUnits, '$.warning') AS INTEGER), 0) = 1 THEN ' unit is' ELSE ' units are' END END || ' in a grace period' ELSE '' END END AS UnitsNote
FROM Entra_License_Current l
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(l.skuPartNumber));

-- The one rule for "counted in the pool": a licence with fewer purchased units than UnlimitedUnits (setting, default 1,000,000) is counted; a licence with that many or more
-- (free offers with a nominal million) is not a pool that can run out and is left out of the totals. One row, the threshold; the views that carry CountedInPool
-- (Licence_PoolHistory, Licence_PoolChange, Licence_Cost) and the overview sentence of Licence_Status read it here and compare COALESCE(purchased units, 0) < UnlimitedUnits.
DROP VIEW IF EXISTS Licence_PoolRule;
CREATE VIEW Licence_PoolRule AS
SELECT Value AS UnlimitedUnits FROM Licence_Setting WHERE Setting = 'UnlimitedUnits';

-- One row per licence and complete load of the graph-licenses feed: the pool as it was at each load that is still kept.
-- How far back it reaches is what the store keeps (runner.keepDays). LoadedUtc is the end of the load.
--   CountedInPool (before Class, which stays last)  1 when the licence had fewer purchased units than UnlimitedUnits at that load, 0 when it had that many or more (Licence_PoolRule): sum the units over CountedInPool = 1 to get the pool the overview sentence counts
DROP VIEW IF EXISTS Licence_PoolHistory;
CREATE VIEW Licence_PoolHistory AS
SELECT
    ld.LoadId                                                      AS LoadId,
    ld.EndedUtc                                                    AS LoadedUtc,
    l.skuId                                                        AS SkuId,
    l.skuPartNumber                                                AS SkuPartNumber,
    CAST(json_extract(l.prepaidUnits, '$.enabled') AS INTEGER)     AS EnabledUnits,
    CAST(l.consumedUnits AS INTEGER)                               AS ConsumedUnits,
    CAST(json_extract(l.prepaidUnits, '$.enabled') AS INTEGER) - CAST(l.consumedUnits AS INTEGER) AS AvailableUnits,
    COALESCE(pm.ProductName, l.skuPartNumber, l.skuId)             AS ProductName,
    CASE WHEN COALESCE(CAST(json_extract(l.prepaidUnits, '$.enabled') AS INTEGER), 0) < (SELECT UnlimitedUnits FROM Licence_PoolRule) THEN 1 ELSE 0 END AS CountedInPool,
    COALESCE(cl.Class, 'Unknown')                                  AS Class
FROM Load ld
JOIN Entra_License l ON l._LoadId = ld.LoadId
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(l.skuPartNumber))
LEFT JOIN (SELECT lower(SkuId) AS K, COALESCE(Class, 'Unknown') AS Class FROM Licence_Class) cl ON cl.K = lower(l.skuId)
WHERE ld.Feed = 'graph-licenses' AND ld.Status = 'Complete';

-- One row per licence and service plan it contains.
DROP VIEW IF EXISTS Licence_ServicePlan;
CREATE VIEW Licence_ServicePlan AS
SELECT
    l.skuId                                    AS SkuId,
    l.skuPartNumber                            AS SkuPartNumber,
    json_extract(p.value, '$.servicePlanId')   AS ServicePlanId,
    json_extract(p.value, '$.servicePlanName') AS ServicePlanName,
    json_extract(p.value, '$.appliesTo')       AS AppliesTo,
    json_extract(p.value, '$.provisioningStatus') AS ProvisioningStatus,
    COALESCE(pm.ProductName, l.skuPartNumber, l.skuId) AS ProductName
FROM Entra_License_Current l
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(l.skuPartNumber)), json_each(l.servicePlans) p;

-- One row per user, licence and way it was assigned. AssignmentPath is 'Direct' when no group assigned it, else 'Group'.
-- A user who has the same licence directly and through a group has two rows, as Microsoft reports it.
DROP VIEW IF EXISTS Licence_Assignment;
CREATE VIEW Licence_Assignment AS
WITH ul AS MATERIALIZED (SELECT UserId, UserPrincipalName, SkuId, AssignedByGroup, State, Error, LastUpdatedDateTime, DisabledPlans FROM Entra_UserLicense_Current),
     sk AS MATERIALIZED (SELECT skuId, skuPartNumber FROM Entra_License_Current),
     gr AS MATERIALIZED (SELECT GroupId AS id, DisplayName AS displayName FROM Entra_LicensingGroup_Current)
SELECT
    ul.UserId, ul.UserPrincipalName, us.DisplayName, us.Department, us.UserType,
    CASE WHEN us.AccountEnabled IN (0, '0', 'false', 'False') THEN 1 WHEN us.Id IS NULL THEN NULL ELSE 0 END AS AccountDisabled,
    ul.SkuId, sk.skuPartNumber AS SkuPartNumber,
    CASE WHEN ul.AssignedByGroup IS NULL OR ul.AssignedByGroup = '' THEN 'Direct' ELSE 'Group' END AS AssignmentPath,
    ul.AssignedByGroup AS AssignedByGroupId,
    gr.displayName     AS AssignedByGroupName,                          -- empty for a group that is not on the list of licensing groups
    CASE WHEN ul.AssignedByGroup IS NULL OR ul.AssignedByGroup = '' THEN NULL WHEN gr.id IS NULL THEN 0 ELSE 1 END AS AssignedByListedGroup,
    ul.State, ul.Error, ul.LastUpdatedDateTime, ul.DisabledPlans,
    COALESCE(pm.ProductName, sk.skuPartNumber, ul.SkuId) AS ProductName
FROM ul
LEFT JOIN sk ON sk.skuId = ul.SkuId COLLATE NOCASE
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(sk.skuPartNumber))
LEFT JOIN gr ON gr.id = ul.AssignedByGroup COLLATE NOCASE
LEFT JOIN Entra_User_Current us ON us.Id = ul.UserId COLLATE NOCASE;   -- joined directly: the feed's index on Id serves it

-- Assignments that did not work. Rule: Error is set and is not 'None'. The usual value when a group has more members than
-- the pool has units is CountViolation.
DROP VIEW IF EXISTS Licence_AssignmentError;
CREATE VIEW Licence_AssignmentError AS
-- The last columns, in words: AssignmentPathName ('Assigned directly', 'Given by a group'), StateName (the state of the assignment: 'Active', 'Active, with an error', 'Disabled', 'Error'; another value as landed), ErrorName (the error code in words), ErrorTitle and ErrorFix (the plain cause and what to do, Licence_ErrorHelp; empty for an error code that list does not describe).
SELECT a.*, CASE WHEN NULLIF(a.AssignmentPath, '') IS NULL THEN 'Not known' WHEN a.AssignmentPath = 'Direct' THEN 'Assigned directly' WHEN a.AssignmentPath = 'Group' THEN 'Given by a group' ELSE a.AssignmentPath END AS AssignmentPathName,
       CASE WHEN NULLIF(a.State, '') IS NULL THEN 'Not known' WHEN a.State = 'ActiveWithError' THEN 'Active, with an error' WHEN a.State = 'ProcessingComplete' THEN 'Processing complete' ELSE a.State END AS StateName,
       CASE WHEN NULLIF(a.Error, '') IS NULL THEN 'Not known' WHEN a.Error = 'CountViolation' THEN 'Not enough licences (count violation)' WHEN a.Error = 'MutuallyExclusiveViolation' THEN 'Licences that exclude each other' WHEN a.Error = 'DependencyViolation' THEN 'A required licence is missing' WHEN a.Error = 'ProhibitedInUsageLocationViolation' THEN 'Not allowed in the usage location' WHEN a.Error = 'UniquenessViolation' THEN 'Duplicate assignment (uniqueness violation)' WHEN a.Error = 'Other' THEN 'Other error' ELSE a.Error END AS ErrorName, h.Title AS ErrorTitle, h.Fix AS ErrorFix
FROM Licence_Assignment a LEFT JOIN Licence_ErrorHelp h ON h.Error = a.Error WHERE a.Error IS NOT NULL AND a.Error <> '' AND a.Error <> 'None';

-- One row per licensing group and licence (one row with no licence for a listed group that assigns none): what the group is set to give, how many people are in it, and how that worked out.
-- Members = DIRECT members that are users: distinct member ids whose landed type is #microsoft.graph.user, counted once each. It counts people of every kind: enabled and
-- disabled accounts, members and guests. It does NOT count nested groups, devices, service principals or contacts (they are in the columns at the end), and it does not look
-- inside a nested group: the collector (graph-licensing-groups) reads /groups/{id}/members, the direct members only, so who is inside a nested group is not landed. That matches
-- Entra ID: group-based licensing licenses the user members of the group and does not follow nested groups, so a person who is only in a nested group is not licensed by it.
-- GivesLicence = 0 for a listed group that assigns no licence: its row keeps the group visible, with an empty SkuId and ProductName 'No licence assigned by this group'; it is not a licence, so filter
-- per-licence tables on GivesLicence = 1 (Licence_Reconcile, Licence_Projection and Licence_Product have no such row).
-- MemberUsers = Members (the same figure under its clear name). MemberUsersEnabled = of those, the users the users feed does not list as disabled (a user the users feed does not know counts as enabled:
-- not known to be disabled). MemberOther = direct members that are neither a user nor a group (device, service principal, contact, or a row with no type). NestedGroups = direct members that are
-- groups: their own members are NOT counted anywhere and are not licensed through this group.
-- Licensed = members whose assignment through this group is Active (no error), so it never exceeds Members.
-- LicensedNotMember = users who hold the assignment through this group without being a member of it now. The member list and the user
-- licences are loaded at different times and Microsoft removes an assignment some time after a user leaves the group, so a few of
-- these are normal; a lasting surplus means the loads are far apart or the group changed.
-- MembersWithoutLicence = members that do not have it yet (not assigned, or assigned with an error): Members - Licensed, never below 0.
-- InError = users whose assignment through the group has an error (members or not).
DROP VIEW IF EXISTS Licence_Group;
CREATE VIEW Licence_Group AS 
SELECT y.*, CASE WHEN NULLIF(y.Criteria, '') IS NULL THEN 'Not known' WHEN y.Criteria = 'has a licence' THEN 'Found because it holds a licence' WHEN y.Criteria = 'id' THEN 'Listed by its id in the setting' WHEN y.Criteria LIKE 'filter: startswith(displayName,''%'')' THEN 'Found because its name starts with ' || substr(y.Criteria, instr(y.Criteria, '''') + 1, length(y.Criteria) - instr(y.Criteria, '''') - 2) WHEN y.Criteria LIKE 'filter: %' AND y.Criteria NOT LIKE '%;%' THEN 'Found by a filter on the group list' ELSE y.Criteria END AS CriteriaName
FROM (
WITH lg AS MATERIALIZED (SELECT GroupId, DisplayName, Criteria, LicenseProcessingState, GroupTypes, MembershipRule, OnPremisesSyncEnabled FROM Entra_LicensingGroup_Current),
     gl AS MATERIALIZED (SELECT GroupId, SkuId, DisabledPlans FROM Entra_LicensingGroupLicense_Current),
     sk AS MATERIALIZED (SELECT skuId, skuPartNumber FROM Entra_License_Current),
     lm AS MATERIALIZED (SELECT DISTINCT lower(GroupId) AS g, lower(MemberId) AS u FROM Entra_LicensingGroupMember_Current WHERE ODataType = '#microsoft.graph.user'),
     mc AS MATERIALIZED (SELECT g, COUNT(*) AS Members, SUM(CASE WHEN NOT EXISTS (SELECT 1 FROM Entra_User_Current us WHERE us.Id = lm.u COLLATE NOCASE AND us.AccountEnabled IN (0, '0', 'false', 'False')) THEN 1 ELSE 0 END) AS MembersEnabled FROM lm GROUP BY g),
     mo AS MATERIALIZED (SELECT lower(GroupId) AS g,
                                COUNT(DISTINCT CASE WHEN ODataType = '#microsoft.graph.group' THEN lower(MemberId) END) AS NestedGroups,
                                COUNT(DISTINCT CASE WHEN COALESCE(ODataType, '') NOT IN ('#microsoft.graph.user', '#microsoft.graph.group') THEN lower(MemberId) END) AS MemberOther
                         FROM Entra_LicensingGroupMember_Current GROUP BY lower(GroupId)),
     hl AS MATERIALIZED (SELECT lower(AssignedByGroup) AS g, lower(SkuId) AS k, lower(UserId) AS u,
                                CASE WHEN Error IS NULL OR Error = '' OR Error = 'None' THEN 1 ELSE 0 END AS Ok
                         FROM Entra_UserLicense_Current WHERE AssignedByGroup IS NOT NULL AND AssignedByGroup <> ''),
     ua AS MATERIALIZED (SELECT hl.g, hl.k,
                                SUM(CASE WHEN hl.Ok = 1 AND lm.u IS NOT NULL THEN 1 ELSE 0 END) AS Licensed,
                                SUM(CASE WHEN hl.Ok = 1 AND lm.u IS NULL THEN 1 ELSE 0 END)     AS LicensedNotMember,
                                SUM(1 - hl.Ok)                                                  AS InError
                         FROM hl LEFT JOIN lm ON lm.g = hl.g AND lm.u = hl.u GROUP BY hl.g, hl.k)
SELECT
    lg.GroupId, lg.DisplayName AS GroupName, lg.Criteria,
    CASE WHEN lg.GroupTypes LIKE '%DynamicMembership%' THEN 'Dynamic' ELSE 'Assigned' END AS MembershipType,
    lg.MembershipRule, lg.OnPremisesSyncEnabled, lg.LicenseProcessingState,
    gl.SkuId, sk.skuPartNumber AS SkuPartNumber, gl.DisabledPlans,          -- empty for a listed group that assigns no licence
    COALESCE(mc.Members, 0)           AS Members,
    COALESCE(ua.Licensed, 0)          AS Licensed,
    COALESCE(ua.LicensedNotMember, 0) AS LicensedNotMember,
    CASE WHEN gl.SkuId IS NULL THEN 0 ELSE MAX(COALESCE(mc.Members, 0) - COALESCE(ua.Licensed, 0), 0) END AS MembersWithoutLicence,
    COALESCE(ua.InError, 0)           AS InError,
    CASE WHEN gl.SkuId IS NULL THEN 'No licence assigned by this group' ELSE COALESCE(pm.ProductName, sk.skuPartNumber, gl.SkuId) END AS ProductName,
    COALESCE(mc.Members, 0)           AS MemberUsers,
    COALESCE(mc.MembersEnabled, 0)    AS MemberUsersEnabled,
    COALESCE(mo.MemberOther, 0)       AS MemberOther,
    COALESCE(mo.NestedGroups, 0)      AS NestedGroups,
    CASE WHEN gl.SkuId IS NULL THEN 0 ELSE 1 END AS GivesLicence
FROM lg
LEFT JOIN gl ON gl.GroupId = lg.GroupId COLLATE NOCASE
LEFT JOIN sk ON sk.skuId = gl.SkuId COLLATE NOCASE
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(sk.skuPartNumber))
LEFT JOIN mc ON mc.g = lower(lg.GroupId)
LEFT JOIN mo ON mo.g = lower(lg.GroupId)
LEFT JOIN ua ON ua.g = lower(lg.GroupId) AND ua.k = lower(gl.SkuId)
) y ;

-- One row per licence: what the groups ask for against what the tenant has.
-- GroupDemand   = distinct users who are a direct member of at least one listed group that assigns the licence.
-- DirectOnly    = users who hold it directly and are in no such group.
-- UnlistedGroup = users who hold it only through a group that is not on the list of licensing groups.
-- Demand        = GroupDemand + DirectOnly + UnlistedGroup. Shortfall = Demand - EnabledUnits when that is above zero:
-- more people are meant to have the licence than there are units, whatever the consumed figure says.
DROP VIEW IF EXISTS Licence_Demand;
CREATE VIEW Licence_Demand AS
WITH gl AS MATERIALIZED (SELECT GroupId, SkuId FROM Entra_LicensingGroupLicense_Current),
     gm AS MATERIALIZED (SELECT GroupId AS groupId, MemberId AS memberId FROM Entra_LicensingGroupMember_Current WHERE ODataType = '#microsoft.graph.user'),
     want AS MATERIALIZED (SELECT DISTINCT lower(gl.SkuId) AS SkuId, lower(gm.memberId) AS UserId FROM gl JOIN gm ON gm.groupId = gl.GroupId COLLATE NOCASE),
     held AS MATERIALIZED (SELECT lower(SkuId) AS SkuId, lower(UserId) AS UserId,
                                  MAX(CASE WHEN AssignedByGroup IS NULL OR AssignedByGroup = '' THEN 1 ELSE 0 END) AS IsDirect
                           FROM Entra_UserLicense_Current GROUP BY lower(SkuId), lower(UserId)),
     gd AS MATERIALIZED (SELECT SkuId, COUNT(*) AS GroupDemand FROM want GROUP BY SkuId),
     od AS MATERIALIZED (SELECT h.SkuId, SUM(h.IsDirect) AS DirectOnly, SUM(1 - h.IsDirect) AS UnlistedGroup
                         FROM held h LEFT JOIN want w ON w.SkuId = h.SkuId AND w.UserId = h.UserId WHERE w.UserId IS NULL GROUP BY h.SkuId),
     er AS MATERIALIZED (SELECT lower(SkuId) AS SkuId, COUNT(DISTINCT lower(UserId)) AS UsersInError FROM Entra_UserLicense_Current WHERE Error IS NOT NULL AND Error <> '' AND Error <> 'None' GROUP BY lower(SkuId))
SELECT
    p.SkuId, p.SkuPartNumber, p.EnabledUnits, p.WarningUnits, p.ConsumedUnits, p.AvailableUnits,
    COALESCE(gd.GroupDemand, 0)   AS GroupDemand,
    COALESCE(od.DirectOnly, 0)    AS DirectOnly,
    COALESCE(od.UnlistedGroup, 0) AS UnlistedGroup,
    COALESCE(gd.GroupDemand, 0) + COALESCE(od.DirectOnly, 0) + COALESCE(od.UnlistedGroup, 0) AS Demand,
    MAX(COALESCE(gd.GroupDemand, 0) + COALESCE(od.DirectOnly, 0) + COALESCE(od.UnlistedGroup, 0) - COALESCE(p.EnabledUnits, 0), 0) AS Shortfall,
    COALESCE(er.UsersInError, 0) AS UsersInError,
    p.ProductName AS ProductName,
    COALESCE(cl.Class, 'Unknown') AS Class
FROM Licence_Pool p
LEFT JOIN (SELECT lower(SkuId) AS K, COALESCE(Class, 'Unknown') AS Class FROM Licence_Class) cl ON cl.K = lower(p.SkuId)
LEFT JOIN gd ON gd.SkuId = lower(p.SkuId)
LEFT JOIN od ON od.SkuId = lower(p.SkuId)
LEFT JOIN er ON er.SkuId = lower(p.SkuId);

-- One row per licence in the pool: does the licence add up? The owner's rule: when a licence is given only through licensing groups, the people who hold it equal the units consumed,
-- and every gap is the finding. This view counts DISTINCT PEOPLE (a user who holds the licence twice is one unit, as Microsoft counts it) into buckets that do not overlap, and says what is left.
-- A person HOLDS the licence when at least one of their assignments of it uses a unit: state Error uses none; state ActiveWithError uses one (setting ActiveWithErrorHoldsSeat, default 1;
-- with 0 any assignment with an error uses none, the rule of Licence_Group). The holders are split by route, in this order:
--   DirectAndGroup     holders with a direct assignment AND an assignment through any group (the duplicate route; removing the direct one frees nothing)
--   DirectOnly         holders with a direct assignment and no group
--   UsersViaGroup      holders (no direct assignment) through a group on the list of licensing groups (the feed graph-licensing-groups was given)
--   ViaUnlistedGroup   holders (no direct assignment, no listed group) through a group that is not on that list: the licence is given by a group nobody monitors
--   Explained = DirectAndGroup + DirectOnly + UsersViaGroup + ViaUnlistedGroup = all holders.   Unexplained = ConsumedUnits - Explained, SIGNED and never hidden: positive = Microsoft counts units the
--   assignments in the store do not show (a user missing from the feed, units not yet reconciled, a load that is older than the pool's); negative = more holders than consumed units.
-- Beside the buckets (they are counts of people on the group side, not part of the sum):
--   GroupsAssigning, GroupMembers   listed groups that give the licence, and the distinct user members of them (direct members only: group-based licensing does not follow nested groups, Licence_Group)
--   MembersWithoutLicence           members of those groups who hold NO unit of the licence by any route. MembersInError = of them, those that have an assignment of it that failed (state Error);
--                                   MembersNoAssignment = those with no assignment row at all (the group has not been processed for them yet, or the feed is older). MemberErrorTop = the commonest error among them
--                                   (CountViolation = the pool had no free unit).
--   LicensedNotMember               holders through a listed group of whom the group's member list does not have them now (they left or the lists were loaded at different times: Microsoft removes the
--                                   assignment some time after a user leaves the group). A subset of the holders, not another bucket.
--   InErrorNotMember                people who have a failed assignment of the licence and are not holders: not in any sum
-- AssignmentModel: 'Group only' (listed groups give the licence and at most GroupOnlyDirectPercent percent, default 5, of the holders also have it directly; with no direct holder at all it is plain 'Group only'),
--   'Mixed' (more than that), 'Direct only' (no group gives it and nobody holds it through a group), 'Not assigned' (nobody holds it and no group gives it).
-- Finding says in words what is wrong, FindingCount how many separate things: for a 'Group only' licence a direct assignment, a member without the licence, a holder who is not a member, a holder through an unlisted
-- group and an Unexplained beyond ReconcileTolerance (default 0) are each a finding; for the other models the member, not-member and Unexplained findings stand. 'No finding' is written out when there is none.
-- One fact the text keeps right: when a pool is empty (PoolEmpty = 1) Entra ID does not remove the licence from anyone; the people who hold it keep it, new group members get none and their assignment sits in an error state.
-- AppearedInLatestLoad = 1 when the licence is in the newest complete load of graph-licenses and not in the load before (a new SKU in the tenant); never with one load. Needs the user licences, the
-- licensing groups and their members; a feed that has not landed gives zeros and the Finding says what is not collected.
DROP VIEW IF EXISTS Licence_Reconcile;
CREATE VIEW Licence_Reconcile AS 
SELECT y.SkuId, y.SkuPartNumber, y.ProductName, y.EnabledUnits, y.ConsumedUnits, y.AvailableUnits, y.GroupsAssigning, y.GroupMembers, y.UsersViaGroup, y.MembersWithoutLicence, y.MembersInError, y.MembersNoAssignment, y.MemberErrorTop, y.LicensedNotMember, y.DirectOnly, y.DirectAndGroup, y.ViaUnlistedGroup, y.Explained, y.Unexplained, y.AssignmentModel, y.Finding, y.FindingCount, y.PoolEmpty, y.AppearedInLatestLoad, y.InErrorNotMember, CASE WHEN NULLIF(y.MemberErrorTop, '') IS NULL THEN CASE WHEN COALESCE(y.MembersInError, 0) = 0 THEN 'No member error' ELSE 'Not known' END WHEN y.MemberErrorTop = 'CountViolation' THEN 'Not enough licences (count violation)' WHEN y.MemberErrorTop = 'MutuallyExclusiveViolation' THEN 'Licences that exclude each other' WHEN y.MemberErrorTop = 'DependencyViolation' THEN 'A required licence is missing' WHEN y.MemberErrorTop = 'ProhibitedInUsageLocationViolation' THEN 'Not allowed in the usage location' WHEN y.MemberErrorTop = 'UniquenessViolation' THEN 'Duplicate assignment (uniqueness violation)' WHEN y.MemberErrorTop = 'Other' THEN 'Other error' ELSE y.MemberErrorTop END AS MemberErrorTopName, y.Class
FROM (
WITH cfg AS MATERIALIZED (SELECT (SELECT Value FROM Licence_Setting WHERE Setting = 'GroupOnlyDirectPercent')   AS DirPct,
                                 (SELECT Value FROM Licence_Setting WHERE Setting = 'ReconcileTolerance')        AS Tol,
                                 (SELECT Value FROM Licence_Setting WHERE Setting = 'ActiveWithErrorHoldsSeat')  AS AweSeat),
     lg AS MATERIALIZED (SELECT DISTINCT lower(GroupId) AS g FROM Entra_LicensingGroup_Current),
     gl AS MATERIALIZED (SELECT DISTINCT lower(GroupId) AS g, lower(SkuId) AS k FROM Entra_LicensingGroupLicense_Current),
     lm AS MATERIALIZED (SELECT DISTINCT lower(GroupId) AS g, lower(MemberId) AS u FROM Entra_LicensingGroupMember_Current WHERE ODataType = '#microsoft.graph.user'),
     ul AS MATERIALIZED (SELECT lower(x.UserId) AS u, lower(x.SkuId) AS k, lower(COALESCE(x.AssignedByGroup, '')) AS g,
                                COALESCE(NULLIF(NULLIF(x.Error, ''), 'None'), 'Error state') AS Err,
                                CASE WHEN x.State = 'Error' THEN 0
                                     WHEN x.Error IS NULL OR x.Error = '' OR x.Error = 'None' THEN 1
                                     WHEN x.State = 'ActiveWithError' AND cfg.AweSeat = 1 THEN 1 ELSE 0 END AS Seat
                         FROM Entra_UserLicense_Current x CROSS JOIN cfg),
     uk AS MATERIALIZED (SELECT ul.u AS u, ul.k AS k, MAX(ul.Seat) AS Hold,
                                MAX(CASE WHEN ul.Seat = 1 AND ul.g = '' THEN 1 ELSE 0 END) AS Dir,
                                MAX(CASE WHEN ul.Seat = 1 AND ul.g <> '' AND lg.g IS NOT NULL THEN 1 ELSE 0 END) AS Lst,
                                MAX(CASE WHEN ul.Seat = 1 AND ul.g <> '' AND lg.g IS NULL THEN 1 ELSE 0 END) AS Unl,
                                MAX(CASE WHEN ul.Seat = 1 AND ul.g <> '' AND lg.g IS NOT NULL AND lm.u IS NULL THEN 1 ELSE 0 END) AS Stale,
                                MAX(1 - ul.Seat) AS ErrRow
                         FROM ul LEFT JOIN lg ON lg.g = ul.g LEFT JOIN lm ON lm.g = ul.g AND lm.u = ul.u
                         GROUP BY ul.u, ul.k),
     want AS MATERIALIZED (SELECT DISTINCT gl.k AS k, lm.u AS u FROM gl JOIN lm ON lm.g = gl.g),
     miss AS MATERIALIZED (SELECT w.k AS k, w.u AS u, COALESCE(uk.ErrRow, 0) AS ErrRow FROM want w LEFT JOIN uk ON uk.u = w.u AND uk.k = w.k WHERE COALESCE(uk.Hold, 0) = 0),
     me AS MATERIALIZED (SELECT miss.k AS k, ul.Err AS Err, COUNT(DISTINCT miss.u) AS N FROM miss JOIN ul ON ul.u = miss.u AND ul.k = miss.k AND ul.Seat = 0 GROUP BY miss.k, ul.Err),
     te AS MATERIALIZED (SELECT k, Err, ROW_NUMBER() OVER (PARTITION BY k ORDER BY N DESC, Err) AS Rn FROM me),
     hs AS MATERIALIZED (SELECT k,
                                SUM(CASE WHEN Hold = 1 AND Dir = 0 AND Lst = 1 THEN 1 ELSE 0 END)               AS ViaGroup,
                                SUM(CASE WHEN Hold = 1 AND Dir = 1 AND (Lst = 1 OR Unl = 1) THEN 1 ELSE 0 END)  AS DirAndGroup,
                                SUM(CASE WHEN Hold = 1 AND Dir = 1 AND Lst = 0 AND Unl = 0 THEN 1 ELSE 0 END)   AS DirOnly,
                                SUM(CASE WHEN Hold = 1 AND Dir = 0 AND Lst = 0 AND Unl = 1 THEN 1 ELSE 0 END)   AS Unlisted,
                                SUM(Stale)                                                                      AS NotMember,
                                SUM(CASE WHEN Hold = 0 AND ErrRow = 1 THEN 1 ELSE 0 END)                        AS ErrNotMember
                         FROM uk GROUP BY k),
     ms AS MATERIALIZED (SELECT k, COUNT(*) AS Missing, SUM(ErrRow) AS InErr, SUM(1 - ErrRow) AS NoRow FROM miss GROUP BY k),
     wg AS MATERIALIZED (SELECT k, COUNT(DISTINCT g) AS Groups FROM gl GROUP BY k),
     wm AS MATERIALIZED (SELECT k, COUNT(*) AS Members FROM want GROUP BY k),
     r AS MATERIALIZED (
        SELECT p.SkuId AS SkuId, p.SkuPartNumber AS SkuPartNumber, p.ProductName AS ProductName, p.EnabledUnits AS EnabledUnits, p.ConsumedUnits AS ConsumedUnits, p.AvailableUnits AS AvailableUnits,
               COALESCE(wg.Groups, 0) AS GroupsAssigning, COALESCE(wm.Members, 0) AS GroupMembers,
               COALESCE(hs.ViaGroup, 0) AS UsersViaGroup, COALESCE(ms.Missing, 0) AS MembersWithoutLicence, COALESCE(ms.InErr, 0) AS MembersInError, COALESCE(ms.NoRow, 0) AS MembersNoAssignment,
               te.Err AS MemberErrorTop, COALESCE(hs.NotMember, 0) AS LicensedNotMember, COALESCE(hs.DirOnly, 0) AS DirectOnly, COALESCE(hs.DirAndGroup, 0) AS DirectAndGroup,
               COALESCE(hs.Unlisted, 0) AS ViaUnlistedGroup, COALESCE(hs.ErrNotMember, 0) - COALESCE(ms.InErr, 0) AS InErrorNotMember,
               COALESCE(hs.ViaGroup, 0) + COALESCE(hs.DirOnly, 0) + COALESCE(hs.DirAndGroup, 0) + COALESCE(hs.Unlisted, 0) AS Explained,
               COALESCE(p.ConsumedUnits, 0) - (COALESCE(hs.ViaGroup, 0) + COALESCE(hs.DirOnly, 0) + COALESCE(hs.DirAndGroup, 0) + COALESCE(hs.Unlisted, 0)) AS Unexplained,
               CASE WHEN COALESCE(p.EnabledUnits, 0) > 0 AND COALESCE(p.AvailableUnits, 0) <= 0 THEN 1 ELSE 0 END AS PoolEmpty,
               CASE WHEN fs.FirstLoadId = (SELECT MAX(LoadId) FROM Licence_PoolHistory) AND fs.InOldestLoad = 0 THEN 1 ELSE 0 END AS AppearedInLatestLoad,
               cfg.DirPct AS DirPct, cfg.Tol AS Tol
        FROM Licence_Pool p CROSS JOIN cfg
        LEFT JOIN hs ON hs.k = lower(p.SkuId) LEFT JOIN ms ON ms.k = lower(p.SkuId) LEFT JOIN te ON te.k = lower(p.SkuId) AND te.Rn = 1
        LEFT JOIN wg ON wg.k = lower(p.SkuId) LEFT JOIN wm ON wm.k = lower(p.SkuId) LEFT JOIN Licence_FirstSeen fs ON lower(fs.SkuId) = lower(p.SkuId)),
     m AS MATERIALIZED (
        SELECT r.*,
               CASE WHEN r.Explained = 0 AND r.GroupsAssigning = 0 THEN 'Not assigned'
                    WHEN r.DirectOnly + r.DirectAndGroup = 0 THEN 'Group only'
                    WHEN r.GroupsAssigning = 0 AND r.UsersViaGroup + r.ViaUnlistedGroup + r.DirectAndGroup = 0 THEN 'Direct only'
                    WHEN (r.DirectOnly + r.DirectAndGroup) * 100.0 <= r.DirPct * r.Explained THEN 'Group only'
                    ELSE 'Mixed' END AS Model
        FROM r),
     f AS MATERIALIZED (
        SELECT m.*,
               CASE WHEN m.Model = 'Group only' AND m.DirectOnly + m.DirectAndGroup > 0
                    THEN printf('%,d', (m.DirectOnly + m.DirectAndGroup)) || CASE WHEN (m.DirectOnly + m.DirectAndGroup) = 1 THEN ' direct assignment' ELSE ' direct assignments' END || ' on a licence that groups give (' || printf('%,d', m.DirectAndGroup) || ' of them also through a group, so they free no unit when removed); ' END AS F1,
               CASE WHEN m.MembersWithoutLicence > 0
                    THEN printf('%,d', m.MembersWithoutLicence) || CASE WHEN m.MembersWithoutLicence = 1 THEN ' member of the licensing groups holds' ELSE ' members of the licensing groups hold' END || ' no unit (' || printf('%,d', m.MembersInError) || ' with a failed assignment' || COALESCE(', mostly ' || m.MemberErrorTop, '') || ', ' || printf('%,d', m.MembersNoAssignment) || ' with no assignment yet)'
                         || CASE WHEN m.PoolEmpty = 1 THEN '; the pool is empty (' || printf('%,d', COALESCE(m.AvailableUnits, 0)) || ' free): Entra ID removes the licence from no one, the people who hold it keep it, new group members get none and their assignment sits in an error state' ELSE '' END || '; ' END AS F2,
               CASE WHEN m.LicensedNotMember > m.Tol
                    THEN printf('%,d', m.LicensedNotMember) || CASE WHEN m.LicensedNotMember = 1 THEN ' holder gets' ELSE ' holders get' END || ' it through a licensing group they are not a member of now; ' END AS F3,
               CASE WHEN m.Model = 'Group only' AND m.ViaUnlistedGroup > 0
                    THEN printf('%,d', m.ViaUnlistedGroup) || CASE WHEN m.ViaUnlistedGroup = 1 THEN ' holder gets' ELSE ' holders get' END || ' it through a group that is not on the list of licensing groups; ' END AS F4,
               CASE WHEN ABS(m.Unexplained) > m.Tol
                    THEN 'Unexplained ' || CASE WHEN m.Unexplained > 0 THEN '+' ELSE '' END || printf('%,d', m.Unexplained) || ': ' || printf('%,d', COALESCE(m.ConsumedUnits, 0)) || ' consumed, ' || printf('%,d', m.Explained) || CASE WHEN m.Explained = 1 THEN ' holder found' ELSE ' holders found' END
                         || CASE WHEN m.Unexplained > 0 THEN ' (units counted that no assignment in the store shows)' ELSE ' (more holders than units counted)' END || '; ' END AS F5
        FROM m)
SELECT
    f.SkuId AS SkuId, f.SkuPartNumber AS SkuPartNumber, f.ProductName AS ProductName,
    f.EnabledUnits AS EnabledUnits, f.ConsumedUnits AS ConsumedUnits, f.AvailableUnits AS AvailableUnits,
    f.GroupsAssigning AS GroupsAssigning, f.GroupMembers AS GroupMembers,
    f.UsersViaGroup AS UsersViaGroup, f.MembersWithoutLicence AS MembersWithoutLicence, f.MembersInError AS MembersInError, f.MembersNoAssignment AS MembersNoAssignment, f.MemberErrorTop AS MemberErrorTop,
    f.LicensedNotMember AS LicensedNotMember, f.DirectOnly AS DirectOnly, f.DirectAndGroup AS DirectAndGroup, f.ViaUnlistedGroup AS ViaUnlistedGroup,
    f.Explained AS Explained, f.Unexplained AS Unexplained, f.Model AS AssignmentModel,
    CASE WHEN f.F1 IS NULL AND f.F2 IS NULL AND f.F3 IS NULL AND f.F4 IS NULL AND f.F5 IS NULL
         THEN CASE f.Model WHEN 'Not assigned' THEN 'No finding: nobody holds it and no licensing group gives it'
                           WHEN 'Group only' THEN 'No finding: given through groups only, the holders equal the units consumed'
                           WHEN 'Direct only' THEN 'No finding: assigned directly, no group gives it'
                           ELSE 'No finding: given directly and through groups, the holders equal the units consumed' END
         ELSE substr(COALESCE(f.F1, '') || COALESCE(f.F2, '') || COALESCE(f.F3, '') || COALESCE(f.F4, '') || COALESCE(f.F5, ''), 1,
                     length(COALESCE(f.F1, '') || COALESCE(f.F2, '') || COALESCE(f.F3, '') || COALESCE(f.F4, '') || COALESCE(f.F5, '')) - 2) END AS Finding,
    (f.F1 IS NOT NULL) + (f.F2 IS NOT NULL) + (f.F3 IS NOT NULL) + (f.F4 IS NOT NULL) + (f.F5 IS NOT NULL) AS FindingCount,
    f.PoolEmpty AS PoolEmpty, f.AppearedInLatestLoad AS AppearedInLatestLoad, f.InErrorNotMember AS InErrorNotMember,
    COALESCE(cl.Class, 'Unknown') AS Class
FROM f LEFT JOIN (SELECT lower(SkuId) AS K, COALESCE(Class, 'Unknown') AS Class FROM Licence_Class) cl ON cl.K = lower(f.SkuId)
) y ;

-- One row per licensing group, licence and complete load of the licensing-groups feed (graph-licensing-groups) that is still kept: the group as it was at each load, so that a trend can be drawn on the group.
--   LoadId, LoadedUtc            the group load (its end)
--   UserLoadId, UserLoadedUtc, LoadGapHours   the load of graph-user-licenses that is paired with it: the complete one that ended nearest in time. Who holds what comes from that load; the member list
--                                from the group load. The gap is shown because the two feeds are not loaded at one moment. No user-licenses load at all: Licensed, LicensedNotMember, InError and MembersWithoutLicence are NULL.
--   Members                      distinct direct user members at that load (the rule of Licence_Group.Members)
--   Licensed                     members who held the licence through the group without an error at the paired user load; LicensedNotMember holders through the group who were not members; InError assignments through the
--                                group with an error; MembersWithoutLicence = Members - Licensed, never below 0 (the same rules as Licence_Group)
-- How far back it goes: as far as the store keeps loads (the setting runner.keepDays purges older loads): one row per kept complete load, nothing before. A group that was added later has rows from the load it first appeared
-- in; a licence a group stopped giving has none after. A group with no licence has no row (the trend is per licence).
DROP VIEW IF EXISTS Licence_GroupHistory;
CREATE VIEW Licence_GroupHistory AS 
SELECT y.*, CASE WHEN NULLIF(g.Criteria, '') IS NULL THEN 'Not known' WHEN g.Criteria = 'has a licence' THEN 'Found because it holds a licence' WHEN g.Criteria = 'id' THEN 'Listed by its id in the setting' WHEN g.Criteria LIKE 'filter: startswith(displayName,''%'')' THEN 'Found because its name starts with ' || substr(g.Criteria, instr(g.Criteria, '''') + 1, length(g.Criteria) - instr(g.Criteria, '''') - 2) WHEN g.Criteria LIKE 'filter: %' AND g.Criteria NOT LIKE '%;%' THEN 'Found by a filter on the group list' ELSE g.Criteria END AS CriteriaName
FROM (
WITH gld AS MATERIALIZED (SELECT LoadId AS GroupLoadId, EndedUtc AS LoadedUtc FROM Load WHERE Feed = 'graph-licensing-groups' AND Status = 'Complete'),
     uld AS MATERIALIZED (SELECT LoadId AS UserLoadId, EndedUtc AS UserLoadedUtc FROM Load WHERE Feed = 'graph-user-licenses' AND Status = 'Complete'),
     pr AS MATERIALIZED (SELECT g.GroupLoadId AS GroupLoadId, g.LoadedUtc AS LoadedUtc, u.UserLoadId AS UserLoadId, u.UserLoadedUtc AS UserLoadedUtc,
                                ROW_NUMBER() OVER (PARTITION BY g.GroupLoadId ORDER BY ABS(julianday(u.UserLoadedUtc) - julianday(g.LoadedUtc)), u.UserLoadId DESC) AS Rn
                         FROM gld g LEFT JOIN uld u),
     pair AS MATERIALIZED (SELECT GroupLoadId, LoadedUtc, UserLoadId, UserLoadedUtc FROM pr WHERE Rn = 1),
     lm AS MATERIALIZED (SELECT DISTINCT m._LoadId AS L, lower(m.GroupId) AS g, lower(m.MemberId) AS u
                         FROM Entra_LicensingGroupMember m WHERE m.ODataType = '#microsoft.graph.user' AND m._LoadId IN (SELECT GroupLoadId FROM pair)),
     mc AS MATERIALIZED (SELECT L, g, COUNT(*) AS Members FROM lm GROUP BY L, g),
     hl AS MATERIALIZED (SELECT p.GroupLoadId AS L, lower(x.AssignedByGroup) AS g, lower(x.SkuId) AS k, lower(x.UserId) AS u,
                                CASE WHEN x.Error IS NULL OR x.Error = '' OR x.Error = 'None' THEN 1 ELSE 0 END AS Ok
                         FROM pair p JOIN Entra_UserLicense x ON x._LoadId = p.UserLoadId WHERE x.AssignedByGroup IS NOT NULL AND x.AssignedByGroup <> ''),
     ua AS MATERIALIZED (SELECT hl.L AS L, hl.g AS g, hl.k AS k,
                                SUM(CASE WHEN hl.Ok = 1 AND lm.u IS NOT NULL THEN 1 ELSE 0 END) AS Licensed,
                                SUM(CASE WHEN hl.Ok = 1 AND lm.u IS NULL THEN 1 ELSE 0 END)     AS LicensedNotMember,
                                SUM(1 - hl.Ok)                                                  AS InError
                         FROM hl LEFT JOIN lm ON lm.L = hl.L AND lm.g = hl.g AND lm.u = hl.u GROUP BY hl.L, hl.g, hl.k),
     sk AS MATERIALIZED (SELECT lower(skuId) AS K, skuPartNumber AS Part FROM Entra_License_Current)
SELECT
    pair.GroupLoadId AS LoadId, pair.LoadedUtc AS LoadedUtc, pair.UserLoadId AS UserLoadId, pair.UserLoadedUtc AS UserLoadedUtc,
    CASE WHEN pair.UserLoadId IS NULL THEN NULL ELSE ROUND(ABS(julianday(pair.UserLoadedUtc) - julianday(pair.LoadedUtc)) * 24, 1) END AS LoadGapHours,
    g.GroupId AS GroupId, g.DisplayName AS GroupName, gl.SkuId AS SkuId, sk.Part AS SkuPartNumber,
    COALESCE(mc.Members, 0) AS Members,
    CASE WHEN pair.UserLoadId IS NULL THEN NULL ELSE COALESCE(ua.Licensed, 0) END AS Licensed,
    CASE WHEN pair.UserLoadId IS NULL THEN NULL ELSE COALESCE(ua.LicensedNotMember, 0) END AS LicensedNotMember,
    CASE WHEN pair.UserLoadId IS NULL THEN NULL ELSE COALESCE(ua.InError, 0) END AS InError,
    CASE WHEN pair.UserLoadId IS NULL THEN NULL ELSE MAX(COALESCE(mc.Members, 0) - COALESCE(ua.Licensed, 0), 0) END AS MembersWithoutLicence,
    COALESCE(pm.ProductName, sk.Part, gl.SkuId) AS ProductName
FROM Entra_LicensingGroupLicense gl
JOIN pair ON pair.GroupLoadId = gl._LoadId
JOIN Entra_LicensingGroup g ON g._LoadId = gl._LoadId AND g.GroupId = gl.GroupId COLLATE NOCASE
LEFT JOIN sk ON sk.K = lower(gl.SkuId)
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(sk.Part))
LEFT JOIN mc ON mc.L = gl._LoadId AND mc.g = lower(gl.GroupId)
LEFT JOIN ua ON ua.L = gl._LoadId AND ua.g = lower(gl.GroupId) AND ua.k = lower(gl.SkuId)
) y LEFT JOIN (SELECT lower(GroupId) AS K, MIN(Criteria) AS Criteria FROM Licence_Group GROUP BY lower(GroupId)) g ON g.K = lower(y.GroupId);

-- Licences that could be taken back, one row per user, licence and reason. The Reason is a numbered label so that the order is stable. Every row also has a
-- Decision, the three groups a reader acts on (read the Decision first; the number says why):
--   Decision '1 Certain'      the only rows counted as a saving (the headline): the account is disabled and Exchange has NO mailbox for it (and no size, item or usage row
--                             says that data exists). Nothing can be lost by removing the licence.
--   Decision '2 Check first'  a disabled account that has a mailbox with data, or where data cannot be ruled out. Possible, after checking: never added to the headline.
--                             WhatBreaks says in a sentence what happens to the mailbox if the licence goes, CheckBefore says what to verify, RetentionCaveat says what
--                             is not collected. Removing the licence of an account with a mailbox can destroy the data: an unlicensed user mailbox is removed after the
--                             retention period, an unlicensed shared mailbox over the size limit or with an archive stops working properly.
--   Decision '3 Attention'    a room or equipment (resource) account that holds a licence, enabled or disabled. Resource accounts are normally disabled, and a Teams Rooms
--                             account may be disabled once set up and still needs its licence, so 'disabled' says nothing here. Never a candidate, never in a saving.
--   Decision 'Kept'           states 4, 5 and 9; 'Tidy-up' state 7 (not a decision about a mailbox).
-- The numbered states (1 to 7 as before; 8 and 9 are new, nothing was renumbered; the texts of 2 and 3 now say 'Check first' instead of 'Candidate'):
--   '1 Candidate: disabled, no mailbox'                       Decision Certain. Frees a seat.
--   '2 Check first: disabled, ordinary mailbox'               a mailbox that is not a shared mailbox (user). Was '2 Candidate: ...'.
--   '3 Check first: shared mailbox under the limit'           shared mailbox, no archive, not on litigation hold, size at or under the limit. It still has data. Was '3 Candidate: ...'.
--   '4 Kept: shared mailbox needs the licence'                Microsoft requires a licence on a shared mailbox over the limit, with an archive, or on litigation
--                                                             hold (docs\grafana-licences.md quotes the page). StateDetail says which. Frees nothing.
--   '5 Kept by policy'                                        a row of setup-tables\LicenceKeep.csv matches the licence (and AppliesTo). Frees nothing.
--   '6 Not checked against mailboxes'                         Decision Check first. The Exchange side cannot answer: the mailbox feed has landed no mailboxes at all (a silent
--                                                             source is a warning, not a zero), the account has no mailbox row but a size, item or usage row exists, or it is a shared mailbox with no
--                                                             size on record or whose archive and hold columns are not landed. Never in the headline. StateDetail says why.
--   '7 Tidy-up: direct and group'                             the user holds the licence directly and also through a group, so the direct assignment adds nothing.
--                                                             Removing it frees no seat (the group keeps the user licensed): housekeeping, not reclaim.
--   '8 Attention: room or equipment account holds a licence'  Decision Attention. Mailbox type RoomMailbox or EquipmentMailbox (Exo_Mailbox.RecipientTypeDetails). Enabled accounts are
--                                                             listed too (the other states list disabled accounts only). If the mailbox feed has landed nothing the type is unknown and a disabled account is state 6.
--   '9 Kept: on the do-not-delete list'                       the account matches a row of Setup_DoNotDelete whose Scope is 'Licence' or '*' (or the setting ProtectNamePatterns): see Licence_Protect. Wins over every other state. StateDetail
--                                                             gives the reason, reference, requesting entity, who decided and when, and says when the review date has passed (the protection still holds).
-- OnDoNotDeleteList, DoNotDeleteReason: 1 and the row's detail when the account matches a row of the do-not-delete list of ANY scope (Scope 'Inactive' only shows it, it does not
-- change the licence decision; state 9 needs Scope 'Licence' or '*').
-- Order of the checks: do-not-delete with Scope 'Licence' or '*' (9) first; an enabled account is then state 8; for disabled accounts: policy (5), Exchange feed silent (6), resource mailbox (8),
-- no mailbox row (1, or 6 when a size/usage row exists), not shared (2), needs the licence (4), not enough evidence (6), else (3). A disabled account is also listed under 7 when it holds a direct duplicate.
-- Exchange columns read: Exo_Mailbox (RecipientTypeDetails, ArchiveStatus, LitigationHoldEnabled, PrimarySmtpAddress, DisplayName, Alias), Exo_MailboxStatistics (primary
-- TotalItemSizeBytes, ItemCount, LastUserActionTime, LastInteractionTime, and LastLogonTime for display only; Archive = 1 rows prove an archive), Report_MailboxUsageDetail (Storage_Used__Byte_, Item_Count, Last_Activity_Date, the second source when there is no statistics row).
-- NOT landed, so never judged: Purview retention policies and retention-policy holds, in-place holds (InPlaceHolds), eDiscovery holds (ComplianceTagHoldApplied). Only LitigationHoldEnabled is landed.
-- RetentionHoldEnabled is not used: it only suspends retention-policy processing and Microsoft names no licence for it. RetentionCaveat says so on every Check-first row.
-- The size limit is the setting SharedMailboxGB (Licence_Setting, default 50).
-- NameHint: the words of the text setting NameHintWords (Licence_TextSetting) found in the display name, user name, alias or address of a Certain or Check-first row. A hint only; it changes nothing.
-- Money columns (from Licence_Price; empty when the licence has no price, never 0):
--   YearlyPrice, Currency   the price in force of one seat of this licence.
--   FreesSeat               1 for state 1 (Certain) only. Was 1 for states 1 to 3.
--   YearlyValue             the saving of this row: YearlyPrice on state 1, on ONE row per user and licence (a user holding the licence directly and through a
--                           group has two rows and one seat; the Direct row carries the value), NULL otherwise and NULL when there is no price.
--                           SUM(YearlyValue) is what Licence_ReclaimCost.ReclaimPerYear says; a report sums this column, no arithmetic of its own.
--   CheckValue              the same for Check-first rows (states 2, 3 and 6): "possible, after checking". Never added to YearlyValue.
--   MailboxType ('mailbox data not collected' on a row without a mailbox while the mailbox feed exo-mailboxes has no complete load and no mailbox is landed: such a row is state 6, never '1 Certain'), MailboxSizeGB, SizeSource ('Statistics' or 'Usage report'), StateDetail   what the Exchange side said (empty when it said nothing). Size is now given for every mailbox type.
--   MailboxItems, MailboxLastActivity, MailboxStatsLastActivity   item count; the date of the last activity in the USAGE REPORT (MailboxLastActivity); the mailbox's own date from the mailbox statistics, the later of its last user action and its last interaction (MailboxStatsLastActivity), a different kind of date that is shown beside it and never taken as the later of the two. Neither decides the class.
--                           The mailbox's logon time is NOT used: background processing and other people opening the mailbox move it, so it is no evidence that the holder used it.
--   MailboxLastLogon (last column)  LastLogonTime of the mailbox as a plain fact. No state, condition, sort or finding reads it (tests\Test-LicenceVerdict.ps1 scans for it).
DROP VIEW IF EXISTS Licence_Reclaim;
CREATE VIEW Licence_Reclaim AS 
SELECT y.*, CASE WHEN NULLIF(y.AssignmentPath, '') IS NULL THEN 'Not known' WHEN y.AssignmentPath = 'Direct' THEN 'Assigned directly' WHEN y.AssignmentPath = 'Group' THEN 'Given by a group' ELSE y.AssignmentPath END AS AssignmentPathName, CASE WHEN NULLIF(y.MailboxType, '') IS NULL THEN 'Not known' WHEN y.MailboxType = 'UserMailbox' THEN 'User mailbox' WHEN y.MailboxType = 'SharedMailbox' THEN 'Shared mailbox' WHEN y.MailboxType = 'RoomMailbox' THEN 'Room mailbox' WHEN y.MailboxType = 'EquipmentMailbox' THEN 'Equipment mailbox' WHEN y.MailboxType = 'SchedulingMailbox' THEN 'Scheduling mailbox' ELSE y.MailboxType END AS MailboxTypeName
FROM (
-- dg is worked out once, whatever a panel filters on afterwards (a filter on the licence name otherwise makes SQLite test the 'also through a group' condition for every licence in turn).
WITH dg AS MATERIALIZED (SELECT ul.UserId, ul.UserPrincipalName, ul.SkuId FROM Entra_UserLicense_Current ul
                         WHERE (ul.AssignedByGroup IS NULL OR ul.AssignedByGroup = '')
                           AND EXISTS (SELECT 1 FROM Entra_UserLicense_Current g
                                       WHERE g.UserId = ul.UserId COLLATE NOCASE AND g.SkuId = ul.SkuId COLLATE NOCASE
                                         AND g.AssignedByGroup IS NOT NULL AND g.AssignedByGroup <> '')),
     cfg AS MATERIALIZED (SELECT (SELECT Value FROM Licence_Setting WHERE Setting = 'SharedMailboxGB') AS LimitGB),
     exn AS MATERIALIZED (SELECT COUNT(*) AS N FROM Exo_Mailbox_Current),
     -- 1 when the mailbox feed has never completed a load and no mailbox row exists: the mailbox type then says so (MailboxType), and no row is judged on the strength of a missing mailbox (state 6 below, never 1)
     ncl AS MATERIALIZED (SELECT CASE WHEN (SELECT N FROM exn) = 0 AND NOT EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'exo-mailboxes' AND Status = 'Complete') THEN 1 ELSE 0 END AS V),
     -- the mailbox evidence (Licence_EvidenceState): old = a mailbox feed older than EvidenceOldCadences before the data date; missing = the mailbox list was never collected.
     -- A decision may not be Certain on old or missing evidence: "no mailbox on record" said by data that is old, or by no data, is not a fact about today.
     mev AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN State = 'Old' THEN 1 ELSE 0 END), 0) AS Old, MIN(CASE WHEN State = 'Old' THEN DataDate END) AS OldDate,
                                 COALESCE(MAX(CASE WHEN Feed = 'exo-mailboxes' AND State = 'Not collected' THEN 1 ELSE 0 END), 0) AS Missing
                          FROM Licence_EvidenceState WHERE Feed IN ('exo-mailboxes', 'exo-mailbox-statistics', 'graph-report-mailbox-usage')),
     nh AS MATERIALIZED (SELECT DISTINCT lower(trim(j.value)) AS W
                         FROM Licence_TextSetting t, json_each('["' || replace(replace(replace(replace(t.Value, '\', ''), '"', ''), ',', ';'), ';', '","') || '"]') j
                         WHERE t.Setting = 'NameHintWords' AND trim(j.value) <> ''),
     pt AS MATERIALIZED (SELECT * FROM Licence_Protect),
     kp AS MATERIALIZED (SELECT rowid AS Rid, lower(trim(SkuPartNumber)) AS SkuKey,
                                CASE WHEN lower(replace(trim(COALESCE(AppliesTo, '')), ' ', '')) IN ('', 'any') THEN 'any'
                                     WHEN lower(replace(trim(AppliesTo), ' ', '')) = 'disabled' THEN 'disabled'
                                     WHEN lower(replace(trim(AppliesTo), ' ', '')) = 'sharedmailbox' THEN 'shared' END AS Applies,
                                COALESCE(NULLIF(trim(Reason), ''), '(no reason given)') AS Reason
                         FROM Setup_LicenceKeep WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> ''),
     ub AS MATERIALIZED (SELECT lower(trim(User_Principal_Name)) AS U, MAX(CAST(Storage_Used__Byte_ AS REAL)) AS B,
                                MAX(CAST(Item_Count AS REAL)) AS I, MAX(NULLIF(trim(Last_Activity_Date), '')) AS L
                         FROM Report_MailboxUsageDetail_Current WHERE User_Principal_Name IS NOT NULL GROUP BY lower(trim(User_Principal_Name))),
     -- the accounts that are looked at: every disabled account, and every enabled account whose mailbox is a room or equipment mailbox
     acct AS MATERIALIZED (
        SELECT us.Id AS Id, us.UserPrincipalName AS Upn, us.DisplayName AS DisplayName, us.Department AS Department, 1 AS IsDisabled
        FROM Entra_User_Current us WHERE us.AccountEnabled IN (0, '0', 'false', 'False')
        UNION ALL
        SELECT us.Id, us.UserPrincipalName, us.DisplayName, us.Department, 0
        FROM Exo_Mailbox_Current mb JOIN Entra_User_Current us ON us.Id = mb.ExternalDirectoryObjectId COLLATE NOCASE
        WHERE lower(COALESCE(mb.RecipientTypeDetails, '')) IN ('roommailbox', 'equipmentmailbox')
          AND (us.AccountEnabled IS NULL OR us.AccountEnabled NOT IN (0, '0', 'false', 'False'))),
     d0 AS MATERIALIZED (
        SELECT ul.UserId AS UserId, ul.UserPrincipalName AS UserPrincipalName, us.DisplayName AS DisplayName, us.Department AS Department, ul.SkuId AS SkuId,
               us.IsDisabled AS IsDisabled, sk.skuPartNumber AS SkuPartNumber,
               CASE WHEN ul.AssignedByGroup IS NULL OR ul.AssignedByGroup = '' THEN 'Direct' ELSE 'Group' END AS AssignmentPath,
               gr.DisplayName AS AssignedByGroupName, pr.YearlyPrice AS YearlyPrice, pr.Currency AS Currency,
               mb.ExternalDirectoryObjectId AS MbId, mb.RecipientTypeDetails AS MbType,
               CASE WHEN lower(COALESCE(mb.RecipientTypeDetails, '')) = 'sharedmailbox' THEN 1 ELSE 0 END AS IsShared,
               CASE WHEN lower(COALESCE(mb.RecipientTypeDetails, '')) IN ('roommailbox', 'equipmentmailbox') THEN 1 ELSE 0 END AS IsResource,
               CASE WHEN lower(COALESCE(mb.ArchiveStatus, '')) = 'active'
                      OR EXISTS (SELECT 1 FROM Exo_MailboxStatistics_Current x WHERE x.Mailbox = mb.UserPrincipalName COLLATE NOCASE AND x.Archive IN (1, '1')) THEN 1 ELSE 0 END AS HasArchive,
               CASE WHEN mb.ArchiveStatus IS NOT NULL THEN 1 ELSE 0 END AS ArchiveKnown,
               CASE WHEN lower(CAST(mb.LitigationHoldEnabled AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS OnHold,
               CASE WHEN mb.LitigationHoldEnabled IS NOT NULL THEN 1 ELSE 0 END AS HoldKnown,
               (SELECT x.TotalItemSizeBytes FROM Exo_MailboxStatistics_Current x WHERE x.Mailbox = mb.UserPrincipalName COLLATE NOCASE AND x.Archive IN (0, '0') AND x.TotalItemSizeBytes IS NOT NULL LIMIT 1) AS StatBytes,
               (SELECT x.ItemCount FROM Exo_MailboxStatistics_Current x WHERE x.Mailbox = mb.UserPrincipalName COLLATE NOCASE AND x.Archive IN (0, '0') AND x.ItemCount IS NOT NULL LIMIT 1) AS StatItems,
               (SELECT NULLIF(max(COALESCE(x.LastUserActionTime, ''), COALESCE(x.LastInteractionTime, '')), '') FROM Exo_MailboxStatistics_Current x WHERE x.Mailbox = mb.UserPrincipalName COLLATE NOCASE AND x.Archive IN (0, '0') LIMIT 1) AS StatLast,
               (SELECT NULLIF(x.LastLogonTime, '') FROM Exo_MailboxStatistics_Current x WHERE x.Mailbox = mb.UserPrincipalName COLLATE NOCASE AND x.Archive IN (0, '0') LIMIT 1) AS LogonLast,   -- shown as a plain fact (MailboxLastLogon), read by nothing
               ub.B AS UsageBytes, ub.I AS UsageItems, ub.L AS UsageLast,
               -- an account with no mailbox row: does any other landed source say that data exists for its user name?
               CASE WHEN mb.ExternalDirectoryObjectId IS NULL AND (ub2.U IS NOT NULL
                         OR EXISTS (SELECT 1 FROM Exo_MailboxStatistics_Current x WHERE x.Mailbox = ul.UserPrincipalName COLLATE NOCASE)) THEN 1 ELSE 0 END AS OtherData,
               (SELECT k.Reason FROM kp k WHERE k.SkuKey = lower(trim(sk.skuPartNumber))
                   AND (k.Applies IN ('any', 'disabled') OR (k.Applies = 'shared' AND lower(COALESCE(mb.RecipientTypeDetails, '')) = 'sharedmailbox')) ORDER BY k.Rid LIMIT 1) AS Policy,
               (SELECT p.Rid FROM pt p
                WHERE ( (p.Kind = 'upn' AND (p.Key = lower(ul.UserPrincipalName) OR p.Key = lower(COALESCE(mb.UserPrincipalName, '')) OR p.Key = lower(COALESCE(mb.PrimarySmtpAddress, ''))))
                   OR (p.Kind = 'id' AND p.Key = lower(ul.UserId))
                   OR (p.Kind = 'pat' AND (lower(COALESCE(us.DisplayName, '')) LIKE p.Pattern ESCAPE '\' OR lower(COALESCE(ul.UserPrincipalName, '')) LIKE p.Pattern ESCAPE '\'
                                           OR lower(COALESCE(mb.Alias, '')) LIKE p.Pattern ESCAPE '\' OR lower(COALESCE(mb.DisplayName, '')) LIKE p.Pattern ESCAPE '\')))
                ORDER BY CASE WHEN p.Scope IN ('licence', '*') THEN 0 ELSE 1 END, p.Rid LIMIT 1) AS MatchRid,
               lower(COALESCE(us.DisplayName, '') || ' ' || COALESCE(ul.UserPrincipalName, '') || ' ' || COALESCE(mb.Alias, '') || ' ' || COALESCE(mb.PrimarySmtpAddress, '')) AS NameText,
               COALESCE(pm.ProductName, sk.skuPartNumber, ul.SkuId) AS ProductName
        FROM acct us                                                            -- starts from the accounts looked at, then their licences
        JOIN Entra_UserLicense_Current ul ON ul.UserId = us.Id COLLATE NOCASE
        LEFT JOIN Entra_License_Current sk ON sk.skuId = ul.SkuId COLLATE NOCASE
        LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(sk.skuPartNumber))
        LEFT JOIN Licence_Price pr ON pr.SkuId = sk.skuId
        LEFT JOIN Entra_LicensingGroup_Current gr ON gr.GroupId = ul.AssignedByGroup COLLATE NOCASE
        LEFT JOIN Exo_Mailbox_Current mb ON mb.ExternalDirectoryObjectId = us.Id COLLATE NOCASE
        LEFT JOIN ub ON ub.U = lower(mb.UserPrincipalName)
        LEFT JOIN ub ub2 ON ub2.U = lower(ul.UserPrincipalName)),
     d1 AS MATERIALIZED (
        SELECT d0.*, COALESCE(d0.StatBytes, d0.UsageBytes) AS SizeBytes,
               CASE WHEN d0.StatBytes IS NOT NULL THEN 'Statistics' WHEN d0.UsageBytes IS NOT NULL THEN 'Usage report' END AS SizeSource,
               CAST(COALESCE(d0.StatItems, d0.UsageItems) AS INTEGER) AS Items,
               substr(d0.UsageLast, 1, 10) AS LastAct, substr(d0.StatLast, 1, 10) AS StatLastAct,
               CASE WHEN pm.Scope IN ('licence', '*') THEN 1 ELSE 0 END AS ProtScoped, CASE WHEN pm.Rid IS NOT NULL THEN 1 ELSE 0 END AS OnList, pm.Detail AS ProtDetail,
               ROW_NUMBER() OVER (PARTITION BY lower(d0.UserId), lower(d0.SkuId) ORDER BY CASE WHEN d0.AssignmentPath = 'Direct' THEN 0 ELSE 1 END, d0.AssignedByGroupName) AS Rn
        FROM d0 LEFT JOIN pt pm ON pm.Rid = d0.MatchRid),
     d2 AS MATERIALIZED (
        SELECT d1.*, cfg.LimitGB AS LimitGB, exn.N AS ExN, mev.Old AS EvOld, mev.OldDate AS EvOldDate, mev.Missing AS EvMissing, ncl.V AS NoMbData,
               CASE WHEN d1.ProtScoped = 1 THEN 9
                    WHEN d1.IsDisabled = 0 THEN 8
                    WHEN d1.Policy IS NOT NULL THEN 5
                    WHEN exn.N = 0 THEN 6
                    WHEN d1.IsResource = 1 THEN 8
                    WHEN d1.MbId IS NULL THEN CASE WHEN d1.OtherData = 1 OR mev.Old = 1 OR mev.Missing = 1 THEN 6 ELSE 1 END
                    WHEN d1.IsShared = 0 THEN 2
                    WHEN d1.HasArchive = 1 OR d1.OnHold = 1 OR d1.SizeBytes > cfg.LimitGB * 1073741824.0 THEN 4
                    WHEN d1.SizeBytes IS NULL OR d1.ArchiveKnown = 0 OR d1.HoldKnown = 0 THEN 6
                    ELSE 3 END AS StateNo,
               CASE WHEN d1.MbId IS NULL THEN ''
                    ELSE ' The mailbox holds ' || COALESCE(printf('%g', ROUND(d1.SizeBytes / 1073741824.0, 2)) || ' GB', 'an unknown amount of data') || ', '
                         || COALESCE(printf('%,d', d1.Items) || CASE WHEN d1.Items = 1 THEN ' item' ELSE ' items' END, 'item count not landed') || ', last activity in the usage report ' || COALESCE(d1.LastAct, 'not landed') || ' (the mailbox itself: last user action or interaction ' || COALESCE(d1.StatLastAct, 'not landed') || ').' END AS Facts,
               (SELECT group_concat(n.W, ', ') FROM nh n WHERE instr(d1.NameText, n.W) > 0) AS Hint
        FROM d1 CROSS JOIN cfg CROSS JOIN exn CROSS JOIN ncl CROSS JOIN mev)
SELECT d2.UserId AS UserId, d2.UserPrincipalName AS UserPrincipalName, d2.DisplayName AS DisplayName, d2.Department AS Department, d2.SkuId AS SkuId,
       d2.SkuPartNumber AS SkuPartNumber,
       CASE d2.StateNo WHEN 1 THEN '1 Candidate: disabled, no mailbox' WHEN 2 THEN '2 Check first: disabled, ordinary mailbox'
                       WHEN 3 THEN '3 Check first: shared mailbox under the limit' WHEN 4 THEN '4 Kept: shared mailbox needs the licence'
                       WHEN 5 THEN '5 Kept by policy' WHEN 8 THEN '8 Attention: room or equipment account holds a licence'
                       WHEN 9 THEN '9 Kept: on the do-not-delete list' ELSE '6 Not checked against mailboxes' END AS Reason,
       d2.AssignmentPath AS AssignmentPath, d2.AssignedByGroupName AS AssignedByGroupName,
       d2.YearlyPrice AS YearlyPrice, d2.Currency AS Currency, CASE WHEN d2.StateNo = 1 THEN 1 ELSE 0 END AS FreesSeat,
       CASE WHEN d2.StateNo = 1 AND d2.Rn = 1 THEN d2.YearlyPrice END AS YearlyValue,
       CASE WHEN d2.MbId IS NULL AND d2.NoMbData = 1 THEN 'mailbox data not collected' ELSE d2.MbType END AS MailboxType,
       CASE WHEN d2.MbId IS NOT NULL AND d2.SizeBytes IS NOT NULL THEN ROUND(d2.SizeBytes / 1073741824.0, 2) END AS MailboxSizeGB,
       CASE WHEN d2.MbId IS NOT NULL THEN d2.SizeSource END AS SizeSource,
       CASE d2.StateNo
            WHEN 1 THEN 'The Exchange mailbox feed has run and lists no mailbox for this account, and no size, item or usage row exists for it'
            WHEN 2 THEN 'Mailbox type ' || COALESCE(d2.MbType, '')
            WHEN 3 THEN 'Shared mailbox, ' || ROUND(d2.SizeBytes / 1073741824.0, 2) || ' GB (' || d2.SizeSource || '), limit ' || d2.LimitGB || ' GB, no archive, no litigation hold'
            WHEN 4 THEN 'Shared mailbox needs the licence: ' ||
                        substr(CASE WHEN d2.SizeBytes > d2.LimitGB * 1073741824.0 THEN '; over the size limit (' || ROUND(d2.SizeBytes / 1073741824.0, 2) || ' GB, limit ' || d2.LimitGB || ' GB)' ELSE '' END
                               || CASE WHEN d2.HasArchive = 1 THEN '; has an archive' ELSE '' END
                               || CASE WHEN d2.OnHold = 1 THEN '; on litigation hold' ELSE '' END, 3)
            WHEN 5 THEN d2.Policy
            WHEN 8 THEN 'Resource account (' || d2.MbType || ', ' || CASE WHEN d2.IsDisabled = 1 THEN 'disabled' ELSE 'enabled' END || ') holds ' || COALESCE(d2.SkuPartNumber, 'a licence')
                        || '. Resource accounts are normally disabled, so the account state says nothing about whether the licence is needed.'
            WHEN 9 THEN d2.ProtDetail
            ELSE (SELECT CASE WHEN exn.N = 0 OR d2.EvMissing = 1 THEN 'Mailbox data not collected: the Exchange mailbox feed (exo-mailboxes) has landed no mailboxes: nothing is known about this account'
                              WHEN d2.MbId IS NULL AND d2.OtherData = 0 AND d2.EvOld = 1 THEN 'Mailbox data is old (as of ' || d2.EvOldDate || '): no mailbox was on record then, so it is not known whether this account has one now'
                              WHEN d2.MbId IS NULL THEN 'No mailbox row for this account, but a size, item or usage row exists for its user name: data may exist'
                              WHEN d2.SizeBytes IS NULL THEN 'Shared mailbox with no size on record (no exo-mailbox-statistics row, no usage report row)'
                              ELSE 'Shared mailbox whose archive or litigation hold columns are not landed' END FROM exn) END
            || CASE WHEN d2.EvOld = 1 AND d2.MbId IS NOT NULL THEN '; mailbox data is old (as of ' || d2.EvOldDate || ')' ELSE '' END AS StateDetail,
       CASE WHEN d2.StateNo = 1 THEN '1 Certain' WHEN d2.StateNo IN (2, 3, 6) THEN '2 Check first' WHEN d2.StateNo = 8 THEN '3 Attention' ELSE 'Kept' END AS Decision,
       CASE d2.StateNo
            WHEN 1 THEN 'Nothing: no mailbox is on record for this account.'
            WHEN 2 THEN 'Without the licence Exchange Online removes this user mailbox and its data after the retention period.' || d2.Facts
                        || CASE WHEN d2.HasArchive = 1 THEN ' It has an archive.' ELSE '' END || CASE WHEN d2.OnHold = 1 THEN ' It is on litigation hold.' ELSE '' END
            WHEN 3 THEN 'The shared mailbox keeps working without a licence only while it stays under ' || d2.LimitGB || ' GB with no archive and no litigation hold; it holds data, and if the data is a record it is at risk.' || d2.Facts
            WHEN 6 THEN CASE WHEN d2.ExN = 0 OR d2.EvMissing = 1 THEN 'Not known: mailboxes are not collected (mailbox data not collected), so it is not known whether this account has a mailbox with data.'
                             WHEN d2.MbId IS NULL AND d2.OtherData = 0 AND d2.EvOld = 1 THEN 'Not known: mailbox data is old (as of ' || d2.EvOldDate || '), so it is not known whether this account has a mailbox with data now.'
                             WHEN d2.MbId IS NULL THEN 'Not known: no mailbox row, but other feeds hold a size, item or usage row for this user name, so data may exist.'
                             ELSE 'Not known: the size, archive or hold of the shared mailbox is not landed, so it is not known whether it needs the licence.' || d2.Facts END
            WHEN 8 THEN 'A meeting-room or equipment device may sign in with this licence; removing it can stop the device.' END AS WhatBreaks,
       CASE d2.StateNo
            WHEN 2 THEN 'Ask the owner; if the data is needed convert the mailbox to a shared mailbox (under the limit, no archive, no hold) or export it first; check holds and retention policies in Purview.'
            WHEN 3 THEN 'Confirm what the mailbox is for (an archive of records?), who owns it, that no retention policy or in-place hold applies, and that it will stay under the limit.'
            WHEN 6 THEN CASE WHEN d2.ExN = 0 OR d2.EvMissing = 1 THEN 'Run the exo-mailboxes feed and look again before any decision.'
                             WHEN d2.MbId IS NULL AND d2.OtherData = 0 AND d2.EvOld = 1 THEN 'Run the Exchange feeds again so that the mailbox data is current, then look again before any decision.' ELSE 'Look the account up in Exchange: mailbox, size, archive and holds; then decide.' END END AS CheckBefore,
       CASE WHEN d2.StateNo IN (2, 3, 6) THEN 'Retention policy holds are not collected (only litigation hold is landed): a Purview retention policy, in-place hold or eDiscovery hold on this mailbox cannot be seen here.' END AS RetentionCaveat,
       CASE WHEN d2.StateNo IN (1, 2, 3, 6) THEN d2.Hint END AS NameHint,
       CASE WHEN d2.MbId IS NOT NULL THEN d2.Items END AS MailboxItems,
       CASE WHEN d2.MbId IS NOT NULL THEN d2.LastAct END AS MailboxLastActivity, CASE WHEN d2.MbId IS NOT NULL THEN d2.StatLastAct END AS MailboxStatsLastActivity,
       CASE WHEN d2.StateNo IN (2, 3, 6) AND d2.Rn = 1 THEN d2.YearlyPrice END AS CheckValue,
       CASE WHEN d2.IsDisabled = 1 THEN 'Disabled' ELSE 'Enabled' END AS AccountState,
       d2.OnList AS OnDoNotDeleteList, CASE WHEN d2.OnList = 1 THEN d2.ProtDetail END AS DoNotDeleteReason,
       d2.ProductName AS ProductName,
       CASE WHEN d2.MbId IS NOT NULL THEN substr(d2.LogonLast, 1, 10) END AS MailboxLastLogon
FROM d2
UNION ALL
SELECT ul.UserId, ul.UserPrincipalName, us.DisplayName, us.Department, ul.SkuId, sk.skuPartNumber AS SkuPartNumber,
       '7 Tidy-up: direct and group' AS Reason, 'Direct' AS AssignmentPath, NULL AS AssignedByGroupName,
       pr.YearlyPrice AS YearlyPrice, pr.Currency AS Currency, 0 AS FreesSeat, NULL AS YearlyValue,
       NULL AS MailboxType, NULL AS MailboxSizeGB, NULL AS SizeSource,
       'A group already gives this licence; removing the direct assignment frees no seat' AS StateDetail,
       'Tidy-up' AS Decision, NULL AS WhatBreaks, NULL AS CheckBefore, NULL AS RetentionCaveat, NULL AS NameHint, NULL AS MailboxItems, NULL AS MailboxLastActivity, NULL AS MailboxStatsLastActivity, NULL AS CheckValue,
       CASE WHEN us.AccountEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' WHEN us.Id IS NULL THEN NULL ELSE 'Enabled' END AS AccountState,
       0 AS OnDoNotDeleteList, NULL AS DoNotDeleteReason,
       COALESCE(pm.ProductName, sk.skuPartNumber, ul.SkuId) AS ProductName,
       NULL AS MailboxLastLogon
FROM dg ul                                                              -- starts from the direct assignments that a group repeats
LEFT JOIN Entra_License_Current sk ON sk.skuId = ul.SkuId COLLATE NOCASE
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(sk.skuPartNumber))
LEFT JOIN Licence_Price pr ON pr.SkuId = sk.skuId
LEFT JOIN Entra_User_Current us ON us.Id = ul.UserId COLLATE NOCASE
) y ;
-- One row per department. KeptOnDisabledAccounts (last column) = the part of OnDisabledAccounts (assignments, counted the same way) whose seat is kept on purpose (Licence_Reclaim Decision 'Kept': a shared
-- mailbox that needs the licence, a keep rule, the do-not-delete list), so that "disabled accounts that still hold a licence" and "of which kept" come from one place.
-- Department is the user's department attribute exactly as the directory has it; users without
-- one, and licence holders that are not in the users feed, are under '(none)'. Any other grouping is a mapping of your own.
DROP VIEW IF EXISTS Licence_Department;
CREATE VIEW Licence_Department AS
SELECT
    COALESCE(NULLIF(us.Department, ''), '(none)')                                              AS Department,
    COUNT(DISTINCT ul.UserId)                                                                  AS LicensedUsers,
    COUNT(*)                                                                                   AS Assignments,
    SUM(CASE WHEN ul.AssignedByGroup IS NULL OR ul.AssignedByGroup = '' THEN 1 ELSE 0 END)     AS DirectAssignments,
    SUM(CASE WHEN us.AccountEnabled IN (0, '0', 'false', 'False') THEN 1 ELSE 0 END)           AS OnDisabledAccounts,
    SUM(CASE WHEN ul.Error IS NOT NULL AND ul.Error <> '' AND ul.Error <> 'None' THEN 1 ELSE 0 END) AS Errors,
    SUM(CASE WHEN us.AccountEnabled IN (0, '0', 'false', 'False') AND kp.K IS NOT NULL THEN 1 ELSE 0 END) AS KeptOnDisabledAccounts
FROM Entra_UserLicense_Current ul
LEFT JOIN Entra_User_Current us ON us.Id = ul.UserId COLLATE NOCASE
LEFT JOIN (SELECT DISTINCT lower(UserId) AS U, lower(SkuId) AS S, 1 AS K FROM Licence_Reclaim WHERE Decision = 'Kept') kp ON kp.U = lower(ul.UserId) AND kp.S = lower(ul.SkuId)
GROUP BY COALESCE(NULLIF(us.Department, ''), '(none)');

-- One row per licensing group, licence and service plan the group switches off. A group and licence with nothing switched
-- off has no row. ServicePlanName is empty when the licence no longer lists the plan.
DROP VIEW IF EXISTS Licence_GroupPlan;
CREATE VIEW Licence_GroupPlan AS 
SELECT y.*, CASE WHEN NULLIF(g.Criteria, '') IS NULL THEN 'Not known' WHEN g.Criteria = 'has a licence' THEN 'Found because it holds a licence' WHEN g.Criteria = 'id' THEN 'Listed by its id in the setting' WHEN g.Criteria LIKE 'filter: startswith(displayName,''%'')' THEN 'Found because its name starts with ' || substr(g.Criteria, instr(g.Criteria, '''') + 1, length(g.Criteria) - instr(g.Criteria, '''') - 2) WHEN g.Criteria LIKE 'filter: %' AND g.Criteria NOT LIKE '%;%' THEN 'Found by a filter on the group list' ELSE g.Criteria END AS CriteriaName
FROM (
SELECT
    g.GroupId, g.GroupName, g.SkuId, g.SkuPartNumber,
    p.value              AS ServicePlanId,
    sp.ServicePlanName   AS ServicePlanName,
    g.ProductName        AS ProductName
FROM Licence_Group g,
     json_each('["' || replace(g.DisabledPlans, ';', '","') || '"]') p
LEFT JOIN Licence_ServicePlan sp ON sp.SkuId = g.SkuId COLLATE NOCASE AND sp.ServicePlanId = p.value COLLATE NOCASE
WHERE g.DisabledPlans IS NOT NULL AND g.DisabledPlans <> ''
) y LEFT JOIN (SELECT lower(GroupId) AS K, MIN(Criteria) AS Criteria FROM Licence_Group GROUP BY lower(GroupId)) g ON g.K = lower(y.GroupId);

-- One row per licence: how its assignments were made. Reads the user licences only, so it is cheap; use it where the
-- user's attributes are not needed. Direct + ListedGroup + UnlistedGroup = Assignments.
DROP VIEW IF EXISTS Licence_PathSummary;
CREATE VIEW Licence_PathSummary AS
SELECT
    x.SkuId                                                                              AS SkuId,
    sk.skuPartNumber                                                                     AS SkuPartNumber,
    SUM(CASE WHEN x.GroupId = '' THEN x.N ELSE 0 END)                                    AS Direct,
    SUM(CASE WHEN x.GroupId <> '' AND gr.GroupId IS NOT NULL THEN x.N ELSE 0 END)        AS ListedGroup,
    SUM(CASE WHEN x.GroupId <> '' AND gr.GroupId IS NULL THEN x.N ELSE 0 END)            AS UnlistedGroup,
    SUM(x.N)                                                                             AS Assignments,
    COALESCE(pm.ProductName, sk.skuPartNumber, x.SkuId)                                  AS ProductName
FROM (SELECT SkuId, COALESCE(AssignedByGroup, '') AS GroupId, COUNT(*) AS N             -- counted first, named afterwards
      FROM Entra_UserLicense_Current GROUP BY SkuId, COALESCE(AssignedByGroup, '')) x
LEFT JOIN Entra_License_Current sk ON sk.skuId = x.SkuId COLLATE NOCASE
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(sk.skuPartNumber))
LEFT JOIN Entra_LicensingGroup_Current gr ON gr.GroupId = x.GroupId COLLATE NOCASE
GROUP BY x.SkuId, sk.skuPartNumber, pm.ProductName;
-- One row: tenant totals that cannot be added up from the per-licence rows, because a user holds several licences.
-- The Reclaim* columns count rows of Licence_Reclaim (assignments), one per state of its numbered Reason:
--   ReclaimNoMailbox (1)                          Decision Certain: the only candidates, they free a seat and make the headline
--   ReclaimOrdinary (2), ReclaimSharedFree (3)    Decision Check first: a mailbox with data; possible after checking, never in the headline (the names are kept from before)
--   KeptSharedNeeds (4), KeptByPolicy (5)         kept: not savings
--   NotChecked (6)                                Decision Check first: the Exchange side could not answer; never in the headline
--   TidyUps (7)                                   direct duplicates of a group licence: free nothing
--   ExchangeMailboxRows, ExchangeStatisticsRows   rows the Exchange feeds have landed; 0 means a silent source, see ReclaimWarning
--   ReclaimWarning                                empty, or the sentence that says the reclaim figures rest on a source that has not run
--   CertainRows, CheckFirstRows, AttentionRows    rows per Decision (Certain, Check first, Attention: room and equipment accounts that hold a licence, 8)
--   ProtectedRows                                 state 9: kept because the account is on the do-not-delete list (Scope Licence or *)
--   OnDoNotDeleteRows                             rows of any state whose account is on the list in any scope
--   NameHintRows                                  Certain and Check-first rows whose name contains a word of NameHintWords
DROP VIEW IF EXISTS Licence_Totals;
CREATE VIEW Licence_Totals AS
SELECT
    COUNT(*)                                                                                           AS Assignments,
    COUNT(DISTINCT UserId)                                                                             AS LicensedUsers,
    COUNT(DISTINCT CASE WHEN AssignedByGroup IS NULL OR AssignedByGroup = '' THEN UserId END)          AS DirectUsers,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Reason LIKE '1 %')                                     AS ReclaimNoMailbox,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Reason LIKE '2 %')                                     AS ReclaimOrdinary,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Reason LIKE '3 %')                                     AS ReclaimSharedFree,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Reason LIKE '4 %')                                     AS KeptSharedNeeds,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Reason LIKE '5 %')                                     AS KeptByPolicy,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Reason LIKE '6 %')                                     AS NotChecked,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Reason LIKE '7 %')                                     AS TidyUps,
    (SELECT COUNT(*) FROM Exo_Mailbox_Current)                                                         AS ExchangeMailboxRows,
    (SELECT COUNT(*) FROM Exo_MailboxStatistics_Current)                                               AS ExchangeStatisticsRows,
    CASE WHEN (SELECT COUNT(*) FROM Exo_Mailbox_Current) = 0
         THEN 'Mailboxes are not collected (the Exchange mailbox feed, exo-mailboxes, has landed no mailboxes): every disabled account is "check first" (not checked against mailboxes) and none is counted in the saving.'
         WHEN (SELECT COUNT(*) FROM Exo_MailboxStatistics_Current) = 0 AND (SELECT COUNT(*) FROM Report_MailboxUsageDetail_Current) = 0
         THEN 'Neither exo-mailbox-statistics nor the mailbox usage report has landed: shared mailboxes have no size, so they are "not checked".'
         ELSE '' END                                                                                   AS ReclaimWarning,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Decision = '1 Certain')                                AS CertainRows,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Decision = '2 Check first')                            AS CheckFirstRows,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Decision = '3 Attention')                              AS AttentionRows,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE Reason LIKE '9 %')                                     AS ProtectedRows,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE OnDoNotDeleteList = 1)                                 AS OnDoNotDeleteRows,
    (SELECT COUNT(*) FROM Licence_Reclaim WHERE NameHint IS NOT NULL)                                  AS NameHintRows
FROM Entra_UserLicense_Current;

-- One row per licence and pair of consecutive complete loads of the graph-licenses feed: the pool at the earlier and the later load,
-- and the difference (later - earlier) in enabled and consumed units. Rows with no change are kept; filter on EnabledChange or
-- ConsumedChange for the ones that moved. A licence that is missing from a load is compared with the last load it was in; the
-- first load a licence appears in has no earlier one, so it gives no row. One load kept: no rows.
--   CountedInPool (last)  as in Licence_PoolHistory, for the later load of the pair (the row's own EnabledUnits)
DROP VIEW IF EXISTS Licence_PoolChange;
CREATE VIEW Licence_PoolChange AS
SELECT
    LoadId, LoadedUtc, PreviousLoadId, PreviousLoadedUtc, SkuId, SkuPartNumber,
    PreviousEnabledUnits,  EnabledUnits,  EnabledUnits  - PreviousEnabledUnits  AS EnabledChange,
    PreviousConsumedUnits, ConsumedUnits, ConsumedUnits - PreviousConsumedUnits AS ConsumedChange, ProductName, CountedInPool
FROM (SELECT LoadId, LoadedUtc, SkuId, SkuPartNumber, ProductName, EnabledUnits, ConsumedUnits, CountedInPool,
             LAG(LoadId)        OVER w AS PreviousLoadId,
             LAG(LoadedUtc)     OVER w AS PreviousLoadedUtc,
             LAG(EnabledUnits)  OVER w AS PreviousEnabledUnits,
             LAG(ConsumedUnits) OVER w AS PreviousConsumedUnits
      FROM Licence_PoolHistory
      WINDOW w AS (PARTITION BY SkuId ORDER BY LoadId))
WHERE PreviousLoadId IS NOT NULL;

-- The counted pools only, so that a page needs no condition of its own: the rows of Licence_PoolChange with CountedInPool = 1 (the rule of Licence_PoolRule), the same columns in the same order.
DROP VIEW IF EXISTS Licence_PoolChangeCounted;
CREATE VIEW Licence_PoolChangeCounted AS
SELECT * FROM Licence_PoolChange WHERE CountedInPool = 1;

-- The same for the pool at each load: the rows of Licence_PoolHistory with CountedInPool = 1, the same columns in the same order.
DROP VIEW IF EXISTS Licence_PoolHistoryCounted;
CREATE VIEW Licence_PoolHistoryCounted AS
SELECT * FROM Licence_PoolHistory WHERE CountedInPool = 1;

-- Who gained or lost a licence between the two newest complete loads of the graph-user-licenses feed. One row per user and licence.
-- Rule: a user holds a licence when the load has at least one assignment of it, however it was assigned, so a change from direct to
-- group is no change. Change is 'Gained' (in the newest load, not in the one before) or 'Lost' (the other way round).
-- AssignmentPath is 'Direct', 'Group' or 'Direct and group' as of the load where the user held it. Name and department are the
-- users feed's current values (empty for a user who is no longer in it). One complete load kept: no rows.
DROP VIEW IF EXISTS Licence_UserChange;
CREATE VIEW Licence_UserChange AS 
SELECT y.LoadId, y.LoadedUtc, y.PreviousLoadId, y.PreviousLoadedUtc, y.Change, y.UserId, y.UserPrincipalName, y.DisplayName, y.Department, y.SkuId, y.SkuPartNumber, y.AssignmentPath, y.ProductName, CASE WHEN NULLIF(y.AssignmentPath, '') IS NULL THEN 'Not known' WHEN y.AssignmentPath = 'Direct' THEN 'Assigned directly' WHEN y.AssignmentPath = 'Group' THEN 'Given by a group' ELSE y.AssignmentPath END AS AssignmentPathName, y.Class
FROM (
WITH ld AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'graph-user-licenses' AND Status = 'Complete') WHERE NewBase = 0),
     cur AS MATERIALIZED (SELECT LoadId, EndedUtc FROM ld WHERE Rn = 1),
     prv AS MATERIALIZED (SELECT LoadId, EndedUtc FROM ld WHERE Rn = 2),
     nw AS MATERIALIZED (SELECT lower(UserId) AS UserKey, lower(SkuId) AS SkuKey, MIN(UserId) AS UserId, MIN(UserPrincipalName) AS UserPrincipalName, MIN(SkuId) AS SkuId,
                                MAX(CASE WHEN AssignedByGroup IS NULL OR AssignedByGroup = '' THEN 1 ELSE 0 END) AS IsDirect,
                                MAX(CASE WHEN AssignedByGroup IS NULL OR AssignedByGroup = '' THEN 0 ELSE 1 END) AS IsGroup
                         FROM Entra_UserLicense WHERE _LoadId = (SELECT LoadId FROM cur) AND EXISTS (SELECT 1 FROM prv) GROUP BY lower(UserId), lower(SkuId)),
     pv AS MATERIALIZED (SELECT lower(UserId) AS UserKey, lower(SkuId) AS SkuKey, MIN(UserId) AS UserId, MIN(UserPrincipalName) AS UserPrincipalName, MIN(SkuId) AS SkuId,
                                MAX(CASE WHEN AssignedByGroup IS NULL OR AssignedByGroup = '' THEN 1 ELSE 0 END) AS IsDirect,
                                MAX(CASE WHEN AssignedByGroup IS NULL OR AssignedByGroup = '' THEN 0 ELSE 1 END) AS IsGroup
                         FROM Entra_UserLicense WHERE _LoadId = (SELECT LoadId FROM prv) AND EXISTS (SELECT 1 FROM cur) GROUP BY lower(UserId), lower(SkuId)),
     x AS MATERIALIZED (SELECT 'Gained' AS Change, n.UserId, n.UserPrincipalName, n.SkuId, n.IsDirect, n.IsGroup
                        FROM nw n LEFT JOIN pv p ON p.UserKey = n.UserKey AND p.SkuKey = n.SkuKey WHERE p.UserKey IS NULL
                        UNION ALL
                        SELECT 'Lost', p.UserId, p.UserPrincipalName, p.SkuId, p.IsDirect, p.IsGroup
                        FROM pv p LEFT JOIN nw n ON n.UserKey = p.UserKey AND n.SkuKey = p.SkuKey WHERE n.UserKey IS NULL)
SELECT
    cur.LoadId AS LoadId, cur.EndedUtc AS LoadedUtc, prv.LoadId AS PreviousLoadId, prv.EndedUtc AS PreviousLoadedUtc,
    x.Change, x.UserId, x.UserPrincipalName, us.DisplayName, us.Department, x.SkuId, sk.skuPartNumber AS SkuPartNumber,
    CASE WHEN x.IsDirect = 1 AND x.IsGroup = 1 THEN 'Direct and group' WHEN x.IsDirect = 1 THEN 'Direct' ELSE 'Group' END AS AssignmentPath,
    COALESCE(pm.ProductName, sk.skuPartNumber, x.SkuId) AS ProductName,
    COALESCE(cl.Class, 'Unknown') AS Class
FROM x
CROSS JOIN cur CROSS JOIN prv                                       -- with fewer than two complete loads one of them is empty: no rows
LEFT JOIN Entra_License_Current sk ON sk.skuId = x.SkuId COLLATE NOCASE
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(sk.skuPartNumber))
LEFT JOIN Entra_User_Current us ON us.Id = x.UserId COLLATE NOCASE
LEFT JOIN (SELECT lower(SkuId) AS K, COALESCE(Class, 'Unknown') AS Class FROM Licence_Class) cl ON cl.K = lower(x.SkuId)
) y ;

-- Users whose licences differ from a baseline you keep. The baseline is a file of your own, setup-tables\LicenceBaseline.csv
-- (docs\setup-tables.md), table Setup_LicenceBaseline, one row per rule with three columns:
--   Attribute      which user attribute the rule looks at: Department or UserType (case ignored)
--   Value          the value it must have (case ignored); for Department, '(none)' stands for users without one
--   SkuPartNumber  the licence a user with that value is expected to hold
-- A user is matched by every rule whose attribute has the value, and is expected to hold the licences of all of them. Users matched
-- by no rule are not drift. A rule whose Attribute is not one of the two names matches nobody (more attributes: one more WHEN below).
-- Kind: 'Missing' = expected and not held; 'Extra' = held and not expected, for matched users only. Disabled accounts are left
-- out (Licence_Reclaim has them). A licence is compared by part number, however it was assigned. An empty baseline gives no rows;
-- the installer creates the table empty when no file has been loaded (setup-tables.txt next to this file), so a fresh install shows no drift.
-- ProductClass, IsNoise (last two columns): the class of the licence by the pack's own classification (Licence_Class: your LicenceClass.csv, else Free by the part number's words, else Paid; 'Unknown' for a licence that is not in the pool).
-- IsNoise = 1 for class Free or Trial: free and trial offers are held by nearly everyone and make drift unreadable. NO row is removed from this view: the drift rule of Licence_ActionAll (and every counter built on the rule) leaves IsNoise rows out
-- unless the setting DriftIncludeFree is 1 (default 0); a report that wants every row reads this view and filters on IsNoise itself.
DROP VIEW IF EXISTS Licence_Drift;
CREATE VIEW Licence_Drift AS 
WITH en AS MATERIALIZED (SELECT ObjectKey AS K, MIN(Entity) AS Entity, MIN(EntityGroup) AS EntityGroup, MIN(Confidence) AS Confidence FROM Mgg_ObjectEntity WHERE ObjectType = 'User' GROUP BY ObjectKey)
SELECT y.*, COALESCE(en.Entity, en.Confidence, '7 Unknown') AS EntityLabel, COALESCE(en.EntityGroup, CASE WHEN en.Entity IS NOT NULL THEN '(no group)' ELSE COALESCE(en.Confidence, '7 Unknown') END) AS EntityGroupLabel
FROM (
-- Fast at large size: every key a join uses is a plain lower-cased column (UserKey, Sku, ValueKey), never an expression, so SQLite can
-- index the inner side of each join; the rules are split by attribute, so each part is an equality join that starts from the (few) rules;
-- the users are read once for the match and again, by their indexed Id, only for the rows that are drift.
WITH bl AS MATERIALIZED (SELECT lower(trim(Attribute)) AS Attribute, trim(Attribute) || ' = ' || trim(Value) AS Rule, lower(trim(Value)) AS ValueKey,
                                lower(trim(SkuPartNumber)) AS Sku, trim(SkuPartNumber) AS SkuPartNumber
                         FROM Setup_LicenceBaseline WHERE Attribute IS NOT NULL AND Value IS NOT NULL AND SkuPartNumber IS NOT NULL),
     bd AS MATERIALIZED (SELECT ValueKey, Sku, SkuPartNumber, Rule FROM bl WHERE Attribute = 'department'),
     bt AS MATERIALIZED (SELECT ValueKey, Sku, SkuPartNumber, Rule FROM bl WHERE Attribute = 'usertype'),
     hit AS MATERIALIZED (SELECT lower(u.Id) AS UserKey, bd.Sku, bd.SkuPartNumber, bd.Rule
                          FROM Entra_User_Current u CROSS JOIN bd ON bd.ValueKey = lower(COALESCE(NULLIF(u.Department, ''), '(none)'))
                          WHERE EXISTS (SELECT 1 FROM bd) AND (u.AccountEnabled IS NULL OR u.AccountEnabled NOT IN (0, '0', 'false', 'False'))
                          UNION ALL
                          SELECT lower(u.Id), bt.Sku, bt.SkuPartNumber, bt.Rule
                          FROM Entra_User_Current u CROSS JOIN bt ON bt.ValueKey = lower(u.UserType)
                          WHERE EXISTS (SELECT 1 FROM bt) AND (u.AccountEnabled IS NULL OR u.AccountEnabled NOT IN (0, '0', 'false', 'False'))),
     want AS MATERIALIZED (SELECT UserKey, Sku, MIN(SkuPartNumber) AS SkuPartNumber, MIN(Rule) AS Rule FROM hit GROUP BY UserKey, Sku),
     matched AS MATERIALIZED (SELECT DISTINCT UserKey FROM want),
     held AS MATERIALIZED (SELECT DISTINCT m.UserKey, lower(COALESCE(sk.skuPartNumber, ul.SkuId)) AS Sku, COALESCE(sk.skuPartNumber, ul.SkuId) AS SkuPartNumber
                           FROM Entra_UserLicense_Current ul
                           JOIN matched m ON m.UserKey = lower(ul.UserId)
                           LEFT JOIN Entra_License_Current sk ON sk.skuId = ul.SkuId COLLATE NOCASE),
     diff AS MATERIALIZED (SELECT w.UserKey, w.SkuPartNumber, 'Missing' AS Kind, w.Rule AS Reason
                           FROM want w LEFT JOIN held h ON h.UserKey = w.UserKey AND h.Sku = w.Sku WHERE h.UserKey IS NULL
                           UNION ALL
                           SELECT h.UserKey, h.SkuPartNumber, 'Extra', NULL
                           FROM held h LEFT JOIN want w ON w.UserKey = h.UserKey AND w.Sku = h.Sku WHERE w.UserKey IS NULL)
SELECT us.Id AS UserId, us.UserPrincipalName, us.DisplayName, us.Department, us.UserType, d.SkuPartNumber, d.Kind, d.Reason,
       COALESCE(pm.ProductName, d.SkuPartNumber) AS ProductName,
       COALESCE(c.Class, 'Unknown') AS ProductClass,
       CASE WHEN lower(COALESCE(c.Class, '')) IN ('free', 'trial') THEN 1 ELSE 0 END AS IsNoise
FROM diff d
JOIN Entra_User_Current us ON us.Id = d.UserKey COLLATE NOCASE
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(d.SkuPartNumber))
LEFT JOIN (SELECT lower(SkuPartNumber) AS K, MIN(Class) AS Class FROM Licence_Class WHERE SkuPartNumber IS NOT NULL GROUP BY lower(SkuPartNumber)) c ON c.K = lower(trim(d.SkuPartNumber))
) y LEFT JOIN en ON en.K = lower(y.UserId);      -- joined directly: the feed's index on Id serves it

-- One row per licence with its class, for filtering the report into free and paid. Class is free text. Two sources, shown in Source:
--   'Mapping'  the licence has a row in your file setup-tables\LicenceClass.csv (table Setup_LicenceClass, columns SkuPartNumber and Class;
--              part number case ignored). The file wins over the default and may use any class names, for example 'Add-on' or 'Trial'.
--   'Default'  no row: 'Free' when the part number says the offer is free, viral, trial, preview or exploratory, else 'Paid'.
-- The default rule is a guess from Microsoft's public product-name list, not a licence statement; the mapping is the way to correct it.
-- A part number is 'Free' when its upper-case form contains FREE, VIRAL, TRIAL, EXPLORATORY, DEVELOPER, PREVIEW or PRIVPREV, ends in _IW
-- (the self-service and information-worker offers), or is one of: POWER_BI_STANDARD, STREAM, MICROSOFT_BUSINESS_CENTER, WINDOWS_STORE,
-- RIGHTSMANAGEMENT_ADHOC, AAD_BASIC, POWERAPPS_DEV. An empty mapping file gives only defaults.
DROP VIEW IF EXISTS Licence_Class;
CREATE VIEW Licence_Class AS
WITH m AS MATERIALIZED (SELECT lower(trim(SkuPartNumber)) AS SkuKey, MIN(trim(Class)) AS Class
                        FROM Setup_LicenceClass
                        WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND Class IS NOT NULL AND trim(Class) <> ''
                        GROUP BY lower(trim(SkuPartNumber))),
     p AS MATERIALIZED (SELECT SkuId, SkuPartNumber, upper(SkuPartNumber) AS U, ProductName FROM Licence_Pool)
SELECT
    p.SkuId, p.SkuPartNumber,
    COALESCE(m.Class,
             CASE WHEN instr(p.U, 'FREE') > 0 OR instr(p.U, 'VIRAL') > 0 OR instr(p.U, 'TRIAL') > 0 OR instr(p.U, 'EXPLORATORY') > 0
                    OR instr(p.U, 'DEVELOPER') > 0 OR instr(p.U, 'PREVIEW') > 0 OR instr(p.U, 'PRIVPREV') > 0 OR p.U LIKE '%\_IW' ESCAPE '\'
                    OR p.U IN ('POWER_BI_STANDARD', 'STREAM', 'MICROSOFT_BUSINESS_CENTER', 'WINDOWS_STORE', 'RIGHTSMANAGEMENT_ADHOC', 'AAD_BASIC', 'POWERAPPS_DEV')
                  THEN 'Free' ELSE 'Paid' END) AS Class,
    CASE WHEN m.Class IS NULL THEN 'Default' ELSE 'Mapping' END AS Source,
    p.ProductName AS ProductName
FROM p
LEFT JOIN m ON m.SkuKey = lower(p.SkuPartNumber);

-- The display names of licences you give, one row per part number: your file setup-tables\LicenceProduct.csv (table Setup_LicenceProduct, columns SkuPartNumber and ProductName; part number case
-- and spaces ignored; a row with an empty cell is ignored; a part number listed twice: the first name in alphabetical order). Microsoft's subscribedSkus call, which graph-licenses reads, has no display name, only
-- the part number (SPE_E3), so a name is a mapping of your own. Read by every view that shows a ProductName; no file = no names = the part number is shown.
DROP VIEW IF EXISTS Licence_ProductMapping;
CREATE VIEW Licence_ProductMapping AS
SELECT lower(trim(SkuPartNumber)) AS PartKey, MIN(trim(ProductName)) AS ProductName
FROM Setup_LicenceProduct
WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND ProductName IS NOT NULL AND trim(ProductName) <> ''
GROUP BY lower(trim(SkuPartNumber));

-- The dimension of licences: one row per licence (SKU) the store knows, the same ids every per-licence view carries (join on SkuId, or on SkuPartNumber). A report that wants the name, the class or
-- whether the licence is priced reads it here once instead of joining five views. The rows: every licence in the pool now, every licence that was in a kept load of graph-licenses and is gone, and
-- every licence a licensing group gives or a user holds that is in neither (InPool = 0: the licence is not in the tenant's pool now). Exactly one row per SkuId (compared without regard to case), and every SkuId of any
-- other licences view is here; the only row with no SkuId anywhere is a group that gives no licence (Licence_Group.GivesLicence = 0), which is not a licence.
--   ProductName, ProductNameSource  the name in force and where it came from: 'Mapping' (a row of LicenceProduct.csv) or 'Part number' (no name known: the part number, else the SkuId, is shown). Never empty.
--   Class, ClassSource              as Licence_Class (empty-store safe: 'Unknown' / 'None' for a licence that is not in the pool now)
--   Priced ('Yes' / 'No'), YearlyPrice, Currency   as Licence_Price: 'No' when no price row is in force (the money columns are then NULL, never 0)
--   Family                          the family of LicenceFamily.csv, empty when the licence is in none
--   KeepRows                        rows of LicenceKeep.csv that name the licence (the licence is kept on shared mailboxes by policy when above 0)
--   DeviceLicence                   1 when the part number contains a word of the setting DeviceLicenceWords (a meeting-room device licence)
--   AppliesTo, CapabilityStatus, EnabledUnits, ConsumedUnits   as in Licence_Pool; empty when the licence is not in the pool
--   GroupsAssigning                 licensing groups of the list that give this licence
--   FirstSeenUtc, IsNew             as Licence_FirstSeen
--   FamilyLabel (last column)       the family, else 'No family'; never empty
DROP VIEW IF EXISTS Licence_Product;
CREATE VIEW Licence_Product AS
WITH u AS MATERIALIZED (SELECT lower(SkuId) AS K, MIN(SkuId) AS SkuId, MIN(SkuPartNumber) AS SkuPartNumber, MAX(InPool) AS InPool
                        FROM (SELECT SkuId, SkuPartNumber, 1 AS InPool FROM Licence_Pool
                              UNION ALL SELECT SkuId, SkuPartNumber, 0 FROM Licence_PoolHistory
                              UNION ALL SELECT SkuId, NULL, 0 FROM Entra_LicensingGroupLicense_Current WHERE SkuId IS NOT NULL AND SkuId <> ''
                              UNION ALL SELECT DISTINCT SkuId, NULL, 0 FROM Entra_UserLicense_Current WHERE SkuId IS NOT NULL AND SkuId <> '')
                        GROUP BY lower(SkuId)),
     fm AS MATERIALIZED (SELECT lower(trim(SkuPartNumber)) AS K, MIN(trim(Family)) AS Family FROM Setup_LicenceFamily
                         WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND Family IS NOT NULL AND trim(Family) <> '' GROUP BY lower(trim(SkuPartNumber))),
     kp AS MATERIALIZED (SELECT lower(trim(SkuPartNumber)) AS K, COUNT(*) AS N FROM Setup_LicenceKeep WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' GROUP BY lower(trim(SkuPartNumber))),
     dw AS MATERIALIZED (SELECT DISTINCT lower(trim(j.value)) AS W
                         FROM Licence_TextSetting t, json_each('["' || replace(replace(replace(replace(t.Value, '\', ''), '"', ''), ',', ';'), ';', '","') || '"]') j
                         WHERE t.Setting = 'DeviceLicenceWords' AND trim(j.value) <> ''),
     ga AS MATERIALIZED (SELECT lower(SkuId) AS K, COUNT(DISTINCT lower(GroupId)) AS N FROM Entra_LicensingGroupLicense_Current GROUP BY lower(SkuId))
SELECT
    u.SkuId AS SkuId, u.SkuPartNumber AS SkuPartNumber,
    COALESCE(pm.ProductName, u.SkuPartNumber, u.SkuId) AS ProductName,
    CASE WHEN pm.ProductName IS NOT NULL THEN 'Mapping' ELSE 'Part number' END AS ProductNameSource,
    COALESCE(c.Class, 'Unknown') AS Class, COALESCE(c.Source, 'None') AS ClassSource,
    CASE WHEN pr.YearlyPrice IS NULL THEN 'No' ELSE 'Yes' END AS Priced, pr.YearlyPrice AS YearlyPrice, pr.Currency AS Currency,
    fm.Family AS Family, COALESCE(kp.N, 0) AS KeepRows,
    CASE WHEN u.SkuPartNumber IS NOT NULL AND EXISTS (SELECT 1 FROM dw WHERE instr(lower(u.SkuPartNumber), dw.W) > 0) THEN 1 ELSE 0 END AS DeviceLicence,
    p.AppliesTo AS AppliesTo, p.CapabilityStatus AS CapabilityStatus, p.EnabledUnits AS EnabledUnits, p.ConsumedUnits AS ConsumedUnits,
    u.InPool AS InPool, COALESCE(ga.N, 0) AS GroupsAssigning, fs.FirstSeenUtc AS FirstSeenUtc, fs.IsNew AS IsNew,
    COALESCE(fm.Family, 'No family') AS FamilyLabel
FROM u
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(u.SkuPartNumber))
LEFT JOIN Licence_Pool p ON lower(p.SkuId) = u.K
LEFT JOIN Licence_Class c ON lower(c.SkuId) = u.K
LEFT JOIN Licence_Price pr ON lower(pr.SkuId) = u.K
LEFT JOIN fm ON fm.K = lower(trim(u.SkuPartNumber))
LEFT JOIN kp ON kp.K = lower(trim(u.SkuPartNumber))
LEFT JOIN ga ON ga.K = u.K
LEFT JOIN Licence_FirstSeen fs ON lower(fs.SkuId) = u.K;

-- One row per assignment state and licence: how many assignments are in each state, and how many of those carry an error.
-- Microsoft documents the states Active, ActiveWithError, Disabled and Error; a value outside that list (for example Suspended) is shown as reported.
-- Assignments with no state reported (a user whose assignment states are missing) are left out. NoError = Assignments - WithError: the
-- ones whose Error is empty or None, so a state other than Active with NoError above 0 is a licence that is not working and no error says why.
DROP VIEW IF EXISTS Licence_AssignmentState;
CREATE VIEW Licence_AssignmentState AS
SELECT
    x.State AS State, x.SkuId AS SkuId, sk.skuPartNumber AS SkuPartNumber,
    x.Assignments AS Assignments, x.WithError AS WithError, x.Assignments - x.WithError AS NoError,
    COALESCE(pm.ProductName, sk.skuPartNumber, x.SkuId) AS ProductName
FROM (SELECT State, SkuId, COUNT(*) AS Assignments,
             SUM(CASE WHEN Error IS NOT NULL AND Error <> '' AND Error <> 'None' THEN 1 ELSE 0 END) AS WithError
      FROM Entra_UserLicense_Current WHERE State IS NOT NULL AND State <> '' GROUP BY State, SkuId) x
LEFT JOIN Entra_License_Current sk ON sk.skuId = x.SkuId COLLATE NOCASE
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(sk.skuPartNumber));

-- The baseline rules as they are loaded (the rows of setup-tables\LicenceBaseline.csv), so a panel can tell "no baseline" from "no drift".
DROP VIEW IF EXISTS Licence_BaselineRule;
CREATE VIEW Licence_BaselineRule AS
-- ProductName (last column): the product name beside the part number (the mapping of Licence_ProductMapping); the part number when no name is mapped.
SELECT b.Attribute, b.Value, b.SkuPartNumber, COALESCE(pm.ProductName, b.SkuPartNumber) AS ProductName FROM Setup_LicenceBaseline b LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(b.SkuPartNumber));

-- ====================================================================================================================================
-- Settings, rules, money, runway, first seen, families, error help and the action list.
-- Everything below is a mapping you fill in or a plain reading of the data; nothing is specific to one organisation.
-- ====================================================================================================================================

-- The numbers the views below use, one row per setting: the value in force and where it came from. A row in your file
-- setup-tables\LicenceSetting.csv (Setting, Value; setting name case ignored) replaces the default when its Value is a plain number;
-- a Value that is not a number is ignored. The last row of the file wins when a setting is listed twice.
--   RunwayMinDays      14  fewer days of pool history than this and Licence_Runway gives no figure
--   RunwayWarnWeeks     8  a licence that runs out within this many weeks is a finding (rule 'runway')
--   NewDays            30  a licence first seen within this many days (and not in the oldest load) is New (Licence_FirstSeen)
--   ReclaimAlertCount  10  a licence with more 'Direct and group' duplicates than this is a finding (rule 'reclaim')
--   SharedMailboxGB    50  the size at or under which a shared mailbox needs no licence (Microsoft: 50 GB; Licence_Reclaim)
--   ListStaleDays     365  days a do-not-delete row may stand without a review date, or an exempt account may be inactive, before it is a finding (Licence_DoNotDelete)
--   ProjectionMinLoads  4  fewer complete loads of graph-licenses than this in the window and Licence_Projection says 'History too short' (a straight line through 2 or 3 points is not a trend)
--   ProjectionMinDays  14  a window shorter than this many days says 'History too short' as well
--   ProjectionWindowDays 90  the loads that count for the growth: those of the last N days before the newest load of the licence (so an old purchase wave does not set the slope for ever)
--   UnlimitedUnits 1000000  a licence with this many purchased units or more is not a pool that can run out (free and 'unlimited' offers): Licence_Projection says 'Unlimited or not counted'
--   GroupOnlyDirectPercent 5  a licence that licensing groups give is called 'Group only' when at most this percent of its holders have it directly as well (the stray direct assignments are then a finding, Licence_Reconcile); above it it is 'Mixed'
--   ReconcileTolerance  0  units: Unexplained, and holders who are not members, are a finding only when they exceed this (0 = every unit; the member lists and the user licences are loaded at different times, a few can be loading noise)
--   ActiveWithErrorHoldsSeat 1  1 = an assignment in state ActiveWithError still uses a unit (Microsoft counts it as consumed), only state Error uses none; 0 = any assignment with an error uses none (the older rule of Licence_Group)
--   RunwayCriticalWeeks 4  a licence that runs out within fewer weeks than this (or is full) is Critical (RunwayState of Licence_Projection, Licence_Verdict, Licence_Status)
--   RunwayWatchWeeks   13  fewer weeks than this (and not critical) is Watch
--   RunwayFullPercent 100  a licence whose utilisation is at or above this percent is Critical whatever its run-out
--   DriftIncludeFree 0  1 = free and trial licences count in the drift rule; 0 = they are noise and left out of the rule (Licence_Drift.IsNoise)
--   SubscriptionEndedDays 30  days after its end (Deleted, or a passed next lifecycle date) during which a subscription is crit 'Ended'; older: neutral 'Ended earlier'
--   SubscriptionCriticalDays 30, SubscriptionWatchDays 90  days to the next lifecycle date under which a subscription is critical / a watch (Licence_Subscription)
--   ActionsUrgentPriority 1  open actions of this priority or a more urgent one (a smaller number) are the urgent ones in Licence_Status
-- The settings that are words (ProtectNamePatterns, NameHintWords, DeviceLicenceWords) are in Licence_TextSetting.
DROP VIEW IF EXISTS Licence_Setting;
CREATE VIEW Licence_Setting AS
WITH d(Setting, DefaultValue, Meaning) AS (VALUES
        ('RunwayMinDays',     14, 'Days of pool history needed before a runway is given'),
        ('RunwayWarnWeeks',    8, 'Weeks of runway under which a licence is reported'),
        ('NewDays',           30, 'Days since first seen that a licence counts as new'),
        ('ReclaimAlertCount', 10, 'Duplicate direct assignments per licence above which they are reported'),
        ('SharedMailboxGB',   50, 'Size in GB above which a shared mailbox needs a licence'),
        ('ListStaleDays',    365, 'Days on the do-not-delete list without a review date, or of inactivity, after which a row is a finding'),
        ('ProjectionMinLoads',  4, 'Complete loads of the licence list needed in the window before a projection is given'),
        ('ProjectionMinDays',  14, 'Days the loads in the window must cover before a projection is given'),
        ('ProjectionWindowDays', 90, 'Days before the newest load whose loads set the growth'),
        ('UnlimitedUnits',  1000000, 'Purchased units from which a licence is treated as unlimited (no runway)'),
        ('GroupOnlyDirectPercent', 5, 'Percent of holders with a direct assignment up to which a group-given licence is still Group only'),
        ('ReconcileTolerance',  0, 'Units of difference in the reconciliation below which it is not a finding'),
        ('ActiveWithErrorHoldsSeat', 1, 'Whether an assignment that is active but has an error uses a unit (1) or not (0)'),
        ('DriftIncludeFree', 0, 'Whether free and trial licences count in the drift rule (1) or are left out as noise (0)'),
        ('SubscriptionCriticalDays', 30, 'Days to the next lifecycle date of a subscription under which it is critical'),
        ('SubscriptionWatchDays', 90, 'Days to the next lifecycle date of a subscription under which it is a watch'),
        ('SubscriptionEndedDays', 30, 'Days after the end of a subscription during which Ended is critical; later it is Ended earlier'),
        ('RunwayCriticalWeeks', 4, 'Weeks of runway under which a licence is Critical'),
        ('RunwayWatchWeeks', 13, 'Weeks of runway under which a licence is Watch'),
        ('RunwayFullPercent', 100, 'Utilisation percent from which a licence is Critical'),
        ('ActionsUrgentPriority', 1, 'Open actions of this priority or lower number count as urgent')),
     v AS MATERIALIZED (SELECT lower(trim(Setting)) AS K, CAST(trim(Value) AS REAL) AS Val, MAX(rowid) AS Last
                        FROM Setup_LicenceSetting
                        WHERE Setting IS NOT NULL AND Value IS NOT NULL AND trim(Value) <> ''
                          AND trim(Value) NOT GLOB '*[^0-9.]*' AND trim(Value) GLOB '*[0-9]*'
                        GROUP BY lower(trim(Setting)))
SELECT d.Setting AS Setting, COALESCE(v.Val, d.DefaultValue) AS Value, d.DefaultValue AS DefaultValue,
       CASE WHEN v.Val IS NULL THEN 'Default' ELSE 'Setup table' END AS Source, d.Meaning AS Meaning
FROM d LEFT JOIN v ON v.K = lower(d.Setting);

-- The text settings of the licences pack, one row per setting: the value in force and where it came from. Licence_Setting holds the numbers; these are lists of words, written in the
-- same file setup-tables\LicenceSetting.csv (Setting, Value), separated by semicolons (a comma works too). A row in the file replaces the default, even when its Value is empty (empty = none).
--   ProtectNamePatterns  (default: empty)  name patterns, * as wildcard, that keep an account out of licence reclaim ("Kept: on the do-not-delete list"). Empty on purpose: nothing is protected by name unless you say so.
--   NameHintWords        (default: archive;legal;audit;finance;donor;records)  words that make Licence_Reclaim.NameHint flag a candidate whose name contains one. A hint only.
--   DeviceLicenceWords   (default: room;mtr)  words in a licence part number that mark a meeting-room device licence (Teams Rooms), which is expected on a room account (Licence_Action, rule resource-licence).
DROP VIEW IF EXISTS Licence_TextSetting;
CREATE VIEW Licence_TextSetting AS
WITH d(Setting, DefaultValue, Meaning) AS (VALUES
        ('ProtectNamePatterns', '', 'Name patterns (* wildcard) that keep an account out of licence reclaim'),
        ('NameHintWords', 'archive;legal;audit;finance;donor;records', 'Words in a name that make a reclaim row carry a NameHint'),
        ('DeviceLicenceWords', 'room;mtr', 'Words in a licence part number that mark a meeting-room device licence')),
     v AS MATERIALIZED (SELECT lower(trim(Setting)) AS K, trim(COALESCE(Value, '')) AS V, MAX(rowid) AS Last
                        FROM Setup_LicenceSetting WHERE Setting IS NOT NULL GROUP BY lower(trim(Setting)))
SELECT d.Setting AS Setting, COALESCE(v.V, d.DefaultValue) AS Value, d.DefaultValue AS DefaultValue,
       CASE WHEN v.K IS NULL THEN 'Default' ELSE 'Setup table' END AS Source, d.Meaning AS Meaning
FROM d LEFT JOIN v ON v.K = lower(d.Setting);

-- The do-not-delete list as the licences pack reads it: the rows of Setup_DoNotDelete (an engine setup table, reports\engine\setup-tables\DoNotDelete.example.csv) and the
-- patterns of the setting ProtectNamePatterns (Source says which), normalised. It is an EXEMPTION from a clean-up rule, not a general protection. Columns of the table:
--   Kind               UserPrincipalName, ObjectId or NamePattern (case, spaces, - and _ ignored; also upn, id, pattern). Any other Kind: the row is ignored.
--   Value              the user name, the object id or the pattern (* is the wildcard; it is matched against display name, user name, mailbox alias; case ignored)
--   Scope              which clean-up it exempts from: 'Inactive' (the inactive-account clean-up), 'Licence' (licence reclaim), '*' (both). Empty = 'Inactive'.
--                      Any other text counts as '*': a typo must never make an exemption weaker.
--   RequestedByEntity  free text, the unit that asked (may differ from the account's current entity)
--   Reason, Reference  free text (shared device, service account, admin account, keep after separation; a ticket or request number)
--   DecidedBy, DecidedOn, ReviewOn   who decided, when, and the optional date (YYYY-MM-DD) the exemption is to be decided again. A date in the past does NOT stop the exemption;
--                      it raises an action (Licence_Action, rule protection-review). A ReviewOn that is not a date counts as none.
-- Rid is the row id of the table (negative for the setting's patterns). Key = lower-case Value; Pattern = Value as a LIKE pattern (ESCAPE '\'). Detail = the sentence that Licence_Reclaim shows.
DROP VIEW IF EXISTS Licence_Protect;
CREATE VIEW Licence_Protect AS
WITH t AS (SELECT rowid AS Rid, replace(replace(replace(lower(trim(COALESCE(Kind, ''))), ' ', ''), '_', ''), '-', '') AS K, trim(Value) AS Value,
                  lower(replace(trim(COALESCE(Scope, '')), ' ', '')) AS Sc, trim(COALESCE(RequestedByEntity, '')) AS RequestedByEntity, trim(COALESCE(Reason, '')) AS Reason,
                  trim(COALESCE(Reference, '')) AS Reference, trim(COALESCE(DecidedBy, '')) AS DecidedBy, trim(COALESCE(DecidedOn, '')) AS DecidedOn, date(trim(ReviewOn)) AS ReviewOn
           FROM Setup_DoNotDelete WHERE Value IS NOT NULL AND trim(Value) <> ''),
     u AS (SELECT Rid, CASE K WHEN 'userprincipalname' THEN 'upn' WHEN 'upn' THEN 'upn' WHEN 'objectid' THEN 'id' WHEN 'id' THEN 'id' WHEN 'namepattern' THEN 'pat' WHEN 'pattern' THEN 'pat' END AS Kind,
                  Value, CASE WHEN Sc IN ('', 'inactive') THEN 'inactive' WHEN Sc IN ('licence', 'license', 'licences') THEN 'licence' ELSE '*' END AS Scope,
                  RequestedByEntity, Reason, Reference, DecidedBy, DecidedOn, ReviewOn, 'Setup_DoNotDelete' AS Source FROM t
           UNION ALL
           SELECT -(j.key + 1), 'pat', trim(j.value), '*', '', 'Setting ProtectNamePatterns', '', '', '', NULL, 'Setting ProtectNamePatterns'
           FROM Licence_TextSetting s, json_each('["' || replace(replace(replace(replace(s.Value, '\', ''), '"', ''), ',', ';'), ';', '","') || '"]') j
           WHERE s.Setting = 'ProtectNamePatterns' AND trim(j.value) <> '')
SELECT Rid, Kind, Value, lower(Value) AS Key, replace(replace(replace(replace(lower(Value), '\', '\\'), '%', '\%'), '_', '\_'), '*', '%') AS Pattern,
       Scope, RequestedByEntity, Reason, Reference, DecidedBy, DecidedOn, ReviewOn,
       CASE WHEN ReviewOn IS NOT NULL AND ReviewOn < (SELECT DataDate FROM Licence_DataDate) THEN 1 ELSE 0 END AS Expired, Source,
       COALESCE(NULLIF(Reason, ''), '(no reason given)')
         || CASE WHEN Reference <> '' THEN '; reference ' || Reference ELSE '' END
         || CASE WHEN RequestedByEntity <> '' THEN '; requested by ' || RequestedByEntity ELSE '' END
         || CASE WHEN DecidedBy <> '' OR DecidedOn <> '' THEN '; decided by ' || DecidedBy || CASE WHEN DecidedOn <> '' THEN ' on ' || DecidedOn ELSE '' END ELSE '' END
         || '; exempt from ' || CASE Scope WHEN 'inactive' THEN 'the inactive-account clean-up' WHEN 'licence' THEN 'licence reclaim' ELSE 'the inactive-account clean-up and licence reclaim' END
         || CASE WHEN ReviewOn IS NOT NULL AND ReviewOn < (SELECT DataDate FROM Licence_DataDate) THEN '; the review date ' || ReviewOn || ' has passed as of the data''s date, the exemption still holds until it is decided again' ELSE '' END AS Detail
FROM u WHERE Kind IS NOT NULL;

-- One row per row of Setup_DoNotDelete (the list), with what the directory says about it, so the list can be kept honest. Columns:
--   Kind, Value, Scope ('Inactive', 'Licence' or '*')   as in Licence_Protect
--   Matches, MatchedUserPrincipalName, MatchedName       how many directory users the row matches (a pattern can match many) and, of the first, its name
--   Status             'Exists' (at least one user matches) or 'Not found' (nobody matches any more: the row is stale)
--   RequestedByEntity, CurrentEntity, EntityChanged
--                      CurrentEntity = the entity of the matched account(s) in Mgg_ObjectEntity (the entity dimension); empty when it is not installed, not known, 'Unmapped'/'Unknown', or
--                      the matched accounts differ. EntityChanged = 1 when it differs from RequestedByEntity (trimmed, case ignored), 0 when it is the same, NULL when either is empty or unknown.
--   Expired, ReviewOn, HasReviewDate, HasReference, Reason, Reference, DecidedBy, DecidedOn
--   DaysOnList         days since DecidedOn (empty when it is not a date)
--   LastActivity, DaysInactive   the newest SERVICE activity (Licence_Activity.LastActivityUtc: usage reports and mailbox statistics, never a sign-in) of the matched accounts; empty when none is landed. DaysInactive is empty when every matched account is
--                      Not applicable (a shared, room or equipment mailbox, a service account): those are never inactive
--   MatchedId, EntityLabel, EntityGroupLabel   EntityGroupLabel is the entity's group when the matched accounts agree on one, '(no group)' for an entity with none, else the same words as EntityLabel; never empty. EntityLabel is CurrentEntity, else the dimension's label for no entity ('6 Unmapped' or '7 Unknown', when all matched accounts agree), else '7 Unknown': never empty
--   Signal             the first that is true: 'Account not found', 'Past review date', 'Entity changed since request', 'No review date', 'No reference',
--                      'No recent use for longer than <ListStaleDays> days' (setting ListStaleDays, default 365; counted from the refresh date of the usage report), else 'OK'. When the activity data (the usage reports) is old
--                      (Licence_EvidenceState) the inactivity is not judged: 'Activity data is old: inactivity not judged'. Old or missing evidence never makes a signal certain.
-- The list tends to become a parking place; the Signal is how to see it.
DROP VIEW IF EXISTS Licence_DoNotDelete;
CREATE VIEW Licence_DoNotDelete AS 
SELECT y.Kind, y.Value, y.Scope, y.Matches, y.MatchedUserPrincipalName, y.MatchedName, y.Status, y.RequestedByEntity, y.CurrentEntity, y.EntityChanged, y.Expired, y.ReviewOn, y.HasReviewDate, y.HasReference, y.Reason, y.Reference, y.DecidedBy, y.DecidedOn, y.DaysOnList, y.LastActivity, y.DaysInactive, y.Signal, y.MatchedId, y.EntityLabel, CASE WHEN NULLIF(y.Kind, '') IS NULL THEN 'Not known' WHEN y.Kind = 'UserPrincipalName' THEN 'Sign-in name (user principal name)' WHEN y.Kind = 'ObjectId' THEN 'Object id' WHEN y.Kind = 'NamePattern' THEN 'Name pattern' ELSE y.Kind END AS KindName, y.EntityGroupLabel
FROM (
WITH p AS MATERIALIZED (SELECT * FROM Licence_Protect WHERE Source = 'Setup_DoNotDelete'),
     mu AS MATERIALIZED (SELECT p.Rid AS Rid, u.Id AS Id, u.UserPrincipalName AS Upn, u.DisplayName AS DisplayName
                         FROM p JOIN Entra_User_Current u ON u.UserPrincipalName = p.Key COLLATE NOCASE WHERE p.Kind = 'upn'          -- one arm per Kind, each on a plain column the NOCASE index serves
                         UNION ALL
                         SELECT p.Rid, u.Id, u.UserPrincipalName, u.DisplayName
                         FROM p JOIN Entra_User_Current u ON u.Id = p.Key COLLATE NOCASE WHERE p.Kind = 'id'
                         UNION ALL
                         SELECT p.Rid, u.Id, u.UserPrincipalName, u.DisplayName
                         FROM p JOIN Entra_User_Current u ON (lower(COALESCE(u.DisplayName, '')) LIKE p.Pattern ESCAPE '\' OR lower(COALESCE(u.UserPrincipalName, '')) LIKE p.Pattern ESCAPE '\') WHERE p.Kind = 'pat'),
     ma AS MATERIALIZED (SELECT mu.Rid AS Rid, mu.Id AS Id, mu.Upn AS Upn, mu.DisplayName AS DisplayName,
                                (SELECT NULLIF(trim(o.Entity), '') FROM Mgg_ObjectEntity o WHERE o.ObjectType = 'User' AND o.ObjectKey = lower(mu.Id) AND lower(COALESCE(o.Entity, '')) NOT IN ('unmapped', 'unknown') LIMIT 1) AS Entity,
                                (SELECT o.Confidence FROM Mgg_ObjectEntity o WHERE o.ObjectType = 'User' AND o.ObjectKey = lower(mu.Id) LIMIT 1) AS Conf,
                                (SELECT NULLIF(trim(o.EntityGroup), '') FROM Mgg_ObjectEntity o WHERE o.ObjectType = 'User' AND o.ObjectKey = lower(mu.Id) AND lower(COALESCE(o.Entity, '')) NOT IN ('unmapped', 'unknown') LIMIT 1) AS Grp,
                                (SELECT MAX(a.LastActivityUtc) FROM Licence_Activity a WHERE a.ObjectKey = lower(mu.Id)) AS La,
                                (SELECT COALESCE(MAX(a.ActivityState = 'Not applicable'), 0) FROM Licence_Activity a WHERE a.ObjectKey = lower(mu.Id)) AS Na
                         FROM mu),
     ag AS MATERIALIZED (SELECT Rid, COUNT(*) AS N, MIN(Upn) AS Upn, MIN(DisplayName) AS DisplayName, MIN(Id) AS Id,
                                CASE WHEN COUNT(Entity) = COUNT(*) AND MIN(Entity) = MAX(Entity) THEN MIN(Entity) END AS Entity, MAX(La) AS La, MIN(Na) AS AllNa,
                                CASE WHEN COUNT(Conf) = COUNT(*) AND MIN(Conf) = MAX(Conf) THEN MIN(Conf) END AS Conf,
                                CASE WHEN COUNT(Entity) = COUNT(*) AND MIN(Entity) = MAX(Entity) AND COUNT(Grp) = COUNT(*) AND MIN(Grp) = MAX(Grp) THEN MIN(Grp) END AS Grp
                         FROM ma GROUP BY Rid),
     cfg AS MATERIALIZED (SELECT (SELECT Value FROM Licence_Setting WHERE Setting = 'ListStaleDays') AS StaleDays),
     x AS MATERIALIZED (
        SELECT p.Rid AS Rid, CASE p.Kind WHEN 'upn' THEN 'UserPrincipalName' WHEN 'id' THEN 'ObjectId' ELSE 'NamePattern' END AS Kind, p.Value AS Value,
               CASE p.Scope WHEN 'inactive' THEN 'Inactive' WHEN 'licence' THEN 'Licence' ELSE '*' END AS Scope,
               COALESCE(ag.N, 0) AS Matches, ag.Upn AS MatchedUserPrincipalName, ag.DisplayName AS MatchedName, ag.Id AS MatchedId,
               CASE WHEN COALESCE(ag.N, 0) > 0 THEN 'Exists' ELSE 'Not found' END AS Status,
               NULLIF(p.RequestedByEntity, '') AS RequestedByEntity, ag.Entity AS CurrentEntity,
               CASE WHEN ag.Entity IS NULL OR lower(trim(p.RequestedByEntity)) IN ('', 'unmapped', 'unknown') THEN NULL
                    WHEN lower(trim(p.RequestedByEntity)) = lower(trim(ag.Entity)) THEN 0 ELSE 1 END AS EntityChanged,
               p.Expired AS Expired, p.ReviewOn AS ReviewOn, CASE WHEN p.ReviewOn IS NULL THEN 0 ELSE 1 END AS HasReviewDate, CASE WHEN p.Reference = '' THEN 0 ELSE 1 END AS HasReference,
               NULLIF(p.Reason, '') AS Reason, NULLIF(p.Reference, '') AS Reference, NULLIF(p.DecidedBy, '') AS DecidedBy, NULLIF(p.DecidedOn, '') AS DecidedOn,
               CASE WHEN date(p.DecidedOn) IS NOT NULL THEN CAST(julianday((SELECT DataDateUtc FROM Licence_DataDate)) - julianday(date(p.DecidedOn)) AS INTEGER) END AS DaysOnList,
               ag.La AS LastActivity, ag.Conf AS EntityConf, ag.Grp AS EntityGrp,
               CASE WHEN date(substr(ag.La, 1, 10)) IS NOT NULL AND COALESCE(ag.AllNa, 0) = 0 THEN CAST(julianday((SELECT DataDateUtc FROM Licence_DataDate)) - julianday(date(substr(ag.La, 1, 10))) AS INTEGER) END AS DaysInactive
        FROM p LEFT JOIN ag ON ag.Rid = p.Rid)
SELECT x.Kind AS Kind, x.Value AS Value, x.Scope AS Scope, x.Matches AS Matches, x.MatchedUserPrincipalName AS MatchedUserPrincipalName, x.MatchedName AS MatchedName,
       x.Status AS Status, x.RequestedByEntity AS RequestedByEntity, x.CurrentEntity AS CurrentEntity, x.EntityChanged AS EntityChanged,
       x.Expired AS Expired, x.ReviewOn AS ReviewOn, x.HasReviewDate AS HasReviewDate, x.HasReference AS HasReference,
       x.Reason AS Reason, x.Reference AS Reference, x.DecidedBy AS DecidedBy, x.DecidedOn AS DecidedOn, x.DaysOnList AS DaysOnList,
       x.LastActivity AS LastActivity, x.DaysInactive AS DaysInactive,
       CASE WHEN x.Matches = 0 THEN 'Account not found'
            WHEN x.Expired = 1 THEN 'Past review date'
            WHEN x.EntityChanged = 1 THEN 'Entity changed since request'
            WHEN x.HasReviewDate = 0 THEN 'No review date'
            WHEN x.HasReference = 0 THEN 'No reference'
            WHEN x.DaysInactive > cfg.StaleDays AND EXISTS (SELECT 1 FROM Licence_EvidenceState WHERE State = 'Old' AND Feed IN ('graph-report-active-users', 'graph-report-teams-user-activity', 'graph-report-mailbox-usage'))
                 THEN 'Activity data is old: inactivity not judged'
            WHEN x.DaysInactive > cfg.StaleDays THEN 'No recent use for longer than ' || CAST(cfg.StaleDays AS INTEGER) || ' days'
            ELSE 'OK' END AS Signal,
       x.MatchedId AS MatchedId,
       COALESCE(x.CurrentEntity, x.EntityConf, '7 Unknown') AS EntityLabel,
       COALESCE(x.EntityGrp, CASE WHEN x.CurrentEntity IS NOT NULL THEN '(no group)' ELSE COALESCE(x.EntityConf, '7 Unknown') END) AS EntityGroupLabel
FROM x CROSS JOIN cfg
) y ;

-- The list in numbers: one row per value of a dimension. Dimension 'RequestedByEntity' (empty = '(none)'), 'CurrentEntity' (empty = '(unknown)') or 'Signal'; Entries = rows of the list.
DROP VIEW IF EXISTS Licence_DoNotDeleteSummary;
CREATE VIEW Licence_DoNotDeleteSummary AS
-- The list is read ONCE and counted three ways (k): SQLite 3.54.1 expands a view again at every mention and refuses a statement that reads this heavy one three times ("VIEWs and/or subqueries nested too deep").
WITH k(Ord, Dimension) AS (VALUES (1, 'RequestedByEntity'), (2, 'CurrentEntity'), (3, 'Signal'))
SELECT k.Dimension AS Dimension,
       CASE k.Ord WHEN 1 THEN COALESCE(d.RequestedByEntity, '(none)') WHEN 2 THEN COALESCE(d.CurrentEntity, '(unknown)') ELSE d.Signal END AS Value,
       COUNT(*) AS Entries
FROM Licence_DoNotDelete d CROSS JOIN k
GROUP BY k.Ord, 2
ORDER BY k.Ord, 2;

-- The findings Licence_Action can make, one row per rule: whether it is on and its priority (1 high, 2 medium, 3 low).
-- A row in setup-tables\LicenceRule.csv (Rule, Enabled, Priority; rule name case ignored) changes the default: Enabled 0, no, false or off
-- switches the rule off, observe evaluates and records it without listing it in Licence_Action (Mode; empty or anything else leaves it on); Priority 1, 2 or 3 replaces the default (anything else is ignored).
-- No row = the default. The last row of the file wins when a rule is listed twice.
DROP VIEW IF EXISTS Licence_Rule;
CREATE VIEW Licence_Rule AS
WITH d(Rule, DefaultPriority, Meaning) AS (VALUES
        ('shortfall',         1, 'More people are meant to hold a licence than there are units'),
        ('runway',            2, 'The pool runs out within the weeks set as the warning limit'),
        ('nearly-full',       3, '95 % or more of the purchased units are consumed'),
        ('assignment-errors', 2, 'Assignments with a licensing error'),
        ('disabled-paid',     2, 'Disabled accounts with no mailbox at all that still hold a paid licence: no mailbox is seen, so the data shows nothing that would be lost when the licence is taken back'),
        ('disabled-check',    3, 'Disabled accounts that hold a paid licence and have a mailbox with data, or could not be checked (check first, not a saving)'),
        ('resource-licence',  3, 'Room or equipment accounts that hold a licence (attention: never a reclaim)'),
        ('protection-review', 3, 'Do-not-delete rows past their review date (the exemption still holds)'),
        ('protection-not-found', 3, 'Do-not-delete rows whose account is no longer in the directory (tidy up the list)'),
        ('protection-entity', 2, 'Do-not-delete rows whose account now belongs to another entity than the one that asked'),
        ('protection-parked', 3, 'Do-not-delete rows without a review date that have stood longer than the stale limit of the settings'),
        ('reclaim',           3, 'More direct assignments than the alert count that a group already gives'),
        ('drift',             3, 'Users whose licences differ from the baseline'),
        ('family-overlap',    3, 'Users who hold two licences of one family'),
        ('group-errors',      2, 'Licensing groups with members whose assignment failed'),
        ('new-licence',       2, 'A licence that was not in the previous complete load of the licence list'),
        ('new-licence-no-group', 2, 'A licence first seen within the days that count as new, that no licensing group assigns'),
        ('group-direct',      3, 'A group-given licence that some people also have as a direct assignment'),
        ('group-members-unlicensed', 2, 'Members of licensing groups that do not hold the licence the group gives (an empty pool is the usual cause)'),
        ('group-not-member',  3, 'People who hold a licence through a licensing group they are not a member of now'),
        ('unexplained',       2, 'Consumed units that the assignments in the store do not explain (or the other way round)'),
        ('group-plans-differ', 3, 'Licensing groups that give the same licence with different service plans switched off'),
        ('group-plans-disabled', 3, 'A licensing group that switches service plans off'),
        ('group-gives-nothing', 3, 'A listed licensing group that assigns no licence')),
     v AS MATERIALIZED (SELECT lower(trim(Rule)) AS K,
                               CASE WHEN lower(trim(COALESCE(Enabled, ''))) IN ('0', 'no', 'false', 'off') THEN 0 ELSE 1 END AS En,
                               CASE WHEN trim(Priority) IN ('1', '2', '3') THEN CAST(trim(Priority) AS INTEGER) END AS Pr, lower(trim(COALESCE(Enabled, ''))) AS Raw, MAX(rowid) AS Last
                        FROM Setup_LicenceRule WHERE Rule IS NOT NULL AND trim(Rule) <> '' GROUP BY lower(trim(Rule)))
SELECT d.Rule AS Rule, COALESCE(v.En, 1) AS Enabled, COALESCE(v.Pr, d.DefaultPriority) AS Priority, d.DefaultPriority AS DefaultPriority,
       CASE WHEN v.K IS NULL THEN 'Default' ELSE 'Setup table' END AS Source, d.Meaning AS Meaning, t.Title AS Title,
       CASE WHEN COALESCE(v.En, 1) = 0 THEN 'Off' WHEN v.Raw = 'observe' THEN 'Observe' WHEN v.Raw IN ('1', 'yes', 'true', 'on') THEN 'On' WHEN d.Rule IN () THEN 'Observe' ELSE 'On' END AS Mode      -- On, Observe or Off. Rules that start in observe when the setup table has no row: list them in IN ()
FROM d LEFT JOIN v ON v.K = d.Rule
LEFT JOIN (SELECT column1 AS Rule, column2 AS Title FROM (VALUES
        ('shortfall', 'More people need the licence than there are units'), ('runway', 'The pool runs out soon'), ('nearly-full', 'The pool is nearly full'),
        ('assignment-errors', 'Licence assignments that failed'), ('disabled-paid', 'Disabled accounts that still hold a paid licence, as the data shows now'),
        ('disabled-check', 'Disabled accounts that hold a paid licence (check first)'), ('resource-licence', 'Room or equipment accounts that hold a licence'),
        ('protection-review', 'Do-not-delete rows past their review date'), ('protection-not-found', 'Do-not-delete rows whose account is gone'),
        ('protection-entity', 'Do-not-delete rows whose account moved to another entity'), ('protection-parked', 'Do-not-delete rows with no review date for too long'),
        ('reclaim', 'Direct assignments that a group already gives'), ('drift', 'Users whose licences differ from the baseline'),
        ('family-overlap', 'Users who hold two licences of one family'), ('group-errors', 'Licensing groups with failed member assignments'),
        ('new-licence', 'A new licence appeared in the tenant'), ('new-licence-no-group', 'A new licence that no licensing group gives'),
        ('group-direct', 'Direct assignments on a licence that groups give'), ('group-members-unlicensed', 'Group members who hold no licence'),
        ('group-not-member', 'Licence holders who are no longer group members'), ('unexplained', 'Consumed units the assignments do not explain'),
        ('group-plans-differ', 'Groups give one licence with different service plans'), ('group-plans-disabled', 'A group switches service plans off'),
        ('group-gives-nothing', 'A licensing group that gives no licence'))) t ON t.Rule = d.Rule;

-- The price in force per licence, one row per licence in the pool. Your file setup-tables\LicencePrice.csv (table Setup_LicencePrice):
--   SkuPartNumber  the licence (case and spaces ignored)
--   YearlyPrice    the price of one seat for one year: digits with a decimal point, no thousands sign (anything else makes the row ignored)
--   Currency       free text, kept as typed in upper case (EUR, USD). A price is a figure in a currency: a row whose Currency is empty is NOT USED, the licence counts as not priced exactly as if it had no row
--                  (Licence_PackStatus.PriceRowsNoCurrency counts the rows left out and says so; '(no currency)' is never a currency and never a unit)
--   ValidFrom      optional date YYYY-MM-DD from when the price holds (an empty cell = from the beginning); the header column must be there
-- The price in force is the row with the newest ValidFrom that is not in the future. A licence with no usable row, or only rows from
-- the future, has no price: YearlyPrice, Currency and ValidFrom are empty (NULL), never 0. A price of 0 is a price when it is typed.
-- Source: 'Price table' or 'No price'. Prices of different currencies are never added up by a view; see Licence_Cost.
DROP VIEW IF EXISTS Licence_Price;
CREATE VIEW Licence_Price AS
WITH pr AS MATERIALIZED (
        SELECT lower(trim(SkuPartNumber)) AS SkuKey, CAST(trim(YearlyPrice) AS REAL) AS YearlyPrice,
               upper(trim(Currency)) AS Currency, VK AS ValidFrom,
               ROW_NUMBER() OVER (PARTITION BY lower(trim(SkuPartNumber)) ORDER BY VK DESC, Rid DESC) AS Rn
        FROM (SELECT *, rowid AS Rid, CASE WHEN ValidFrom IS NULL OR trim(ValidFrom) = '' THEN '0000-00-00' ELSE date(trim(ValidFrom)) END AS VK FROM Setup_LicencePrice)
        WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND YearlyPrice IS NOT NULL
          AND trim(YearlyPrice) GLOB '*[0-9]*' AND trim(YearlyPrice) NOT GLOB '*[^0-9.]*'
          AND length(trim(YearlyPrice)) - length(replace(trim(YearlyPrice), '.', '')) <= 1
          AND NULLIF(upper(trim(Currency)), '') IS NOT NULL
          AND VK IS NOT NULL AND VK <= (SELECT DataDate FROM Licence_DataDate))
SELECT p.SkuId AS SkuId, p.SkuPartNumber AS SkuPartNumber, pr.YearlyPrice AS YearlyPrice, pr.Currency AS Currency,
       CASE WHEN pr.ValidFrom = '0000-00-00' THEN NULL ELSE pr.ValidFrom END AS ValidFrom,
       CASE WHEN pr.SkuKey IS NULL THEN 'No price' ELSE 'Price table' END AS Source,
       p.ProductName AS ProductName
FROM Licence_Pool p
LEFT JOIN pr ON pr.SkuKey = lower(trim(p.SkuPartNumber)) AND pr.Rn = 1;

-- One row per licence whose price in force is a usable price (a row of the price table with a number and a currency): Licence_Price without the licences that have no price.
-- It has rows only when at least one usable price exists, so a page need (docs\page-definition.md, Needs) can point at it: 'no price list loaded' holds while it is empty.
-- Columns as Licence_Price (Source is always 'Price table').
DROP VIEW IF EXISTS Licence_PriceRow;
CREATE VIEW Licence_PriceRow AS
SELECT SkuId, SkuPartNumber, YearlyPrice, Currency, ValidFrom, Source, ProductName FROM Licence_Price WHERE Source = 'Price table';

-- One row per licence: purchased, consumed and unused seats, and each in money per year. UnusedUnits = purchased - consumed, never below 0.
-- Money is empty (NULL) when the licence has no price. One row has one currency; to total, group by Currency, never add across it.
-- The columns after Class compare the units Microsoft counts as consumed with the seat rows of Licence_Seat (one row per user and licence), so that "consumed cost" (ConsumedPerYear) and "seat cost" (SUM(Licence_Seat.YearlyValue)) differ by a stated gap:
-- (the columns below come before Class, which stays last)
--   SeatRows                   seat rows of the licence in Licence_Seat (0 when none)
--   UnitsWithoutSeat           MAX(ConsumedUnits - SeatRows, 0): consumed units that no seat row shows (a user missing from the feed, units not yet reconciled)
--   SeatsAboveConsumed         MAX(SeatRows - ConsumedUnits, 0): seat rows beyond the consumed units (a seat whose assignment failed holds no unit, loads taken at different times)
--   CountedInPool (before Class, which stays last)  1 when the licence has fewer purchased units than UnlimitedUnits, else 0: the rule of Licence_PoolRule, the one the overview sentence of Licence_Status uses
--   SeatPerYear                SeatRows * YearlyPrice, NULL without a price
--   UnitsWithoutSeatPerYear, SeatsAboveConsumedPerYear   the two gaps in money per year (units * YearlyPrice, NULL without a price, never 0): ConsumedPerYear - SeatPerYear = UnitsWithoutSeatPerYear - SeatsAboveConsumedPerYear
-- The two gaps are kept apart per licence so that a plus and a minus never cancel into "no gap"; Licence_Status says them under the topic 'unexplained'.
DROP VIEW IF EXISTS Licence_Cost;
CREATE VIEW Licence_Cost AS
WITH sr AS MATERIALIZED (SELECT lower(SkuId) AS K, COUNT(*) AS N FROM Licence_Seat GROUP BY lower(SkuId))
SELECT
    p.SkuId AS SkuId, p.SkuPartNumber AS SkuPartNumber, pr.Currency AS Currency, pr.YearlyPrice AS YearlyPrice,
    p.EnabledUnits AS PurchasedUnits, p.ConsumedUnits AS ConsumedUnits,
    MAX(COALESCE(p.EnabledUnits, 0) - COALESCE(p.ConsumedUnits, 0), 0) AS UnusedUnits,
    p.EnabledUnits * pr.YearlyPrice AS PurchasedPerYear,
    p.ConsumedUnits * pr.YearlyPrice AS ConsumedPerYear,
    MAX(COALESCE(p.EnabledUnits, 0) - COALESCE(p.ConsumedUnits, 0), 0) * pr.YearlyPrice AS UnusedPerYear,
    p.ProductName AS ProductName,
    COALESCE(sr.N, 0) AS SeatRows,
    MAX(COALESCE(p.ConsumedUnits, 0) - COALESCE(sr.N, 0), 0) AS UnitsWithoutSeat,
    MAX(COALESCE(sr.N, 0) - COALESCE(p.ConsumedUnits, 0), 0) AS SeatsAboveConsumed,
    COALESCE(sr.N, 0) * pr.YearlyPrice AS SeatPerYear,
    MAX(COALESCE(p.ConsumedUnits, 0) - COALESCE(sr.N, 0), 0) * pr.YearlyPrice AS UnitsWithoutSeatPerYear,
    MAX(COALESCE(sr.N, 0) - COALESCE(p.ConsumedUnits, 0), 0) * pr.YearlyPrice AS SeatsAboveConsumedPerYear,
    CASE WHEN COALESCE(p.EnabledUnits, 0) < (SELECT UnlimitedUnits FROM Licence_PoolRule) THEN 1 ELSE 0 END AS CountedInPool,
    COALESCE(cl.Class, 'Unknown') AS Class
FROM Licence_Pool p
LEFT JOIN Licence_Price pr ON pr.SkuId = p.SkuId
LEFT JOIN (SELECT lower(SkuId) AS K, COALESCE(Class, 'Unknown') AS Class FROM Licence_Class) cl ON cl.K = lower(p.SkuId)
LEFT JOIN sr ON sr.K = lower(p.SkuId);

-- One row per licence with at least one row in Licence_Reclaim, counted once per user (a user holding the licence twice is one seat).
--   Candidates, SeatsFreed  users in state 1 (Decision Certain, FreesSeat = 1): the seats that taking the licence back frees. The same number; Candidates is kept for old readers.
--   ReclaimPerYear          SUM(Licence_Reclaim.YearlyValue): the price of the Certain seats, THE headline; empty (NULL) when none is priced. Group by Currency to total.
--   NotPriced               Certain seats of this licence with no price (countable, never counted as 0); only for a licence of class Paid or Add-on: seats of a free or trial licence need no price and are 0 here
--   KeptSeats               users in states 4, 5 and 9 (shared mailbox needs the licence, kept by policy, on the do-not-delete list): not savings
--   KeptPerYear (before Class)  KeptSeats * YearlyPrice: the money per year of the seats kept on purpose; NULL when the licence has no price, never 0. Beside ReclaimPerYear, never added to it
--   NotChecked              users in state 6: the Exchange side could not answer; never in the headline
--   TidyUps                 users in state 7 ('Direct and group'): frees nothing
--   CheckSeats, CheckPerYear, CheckNotPriced   users of Decision Check first (states 2, 3, 6), their SUM(CheckValue) and those with no price (class Paid or Add-on only): "possible, after checking", never added to ReclaimPerYear
--   AttentionSeats          users of Decision Attention (room and equipment accounts holding a licence): no money, not a candidate
--   NameHints               Certain and Check-first users whose name contains a word of NameHintWords
DROP VIEW IF EXISTS Licence_ReclaimCost;
CREATE VIEW Licence_ReclaimCost AS
SELECT
    MIN(SkuId) AS SkuId, MIN(SkuPartNumber) AS SkuPartNumber, MIN(Currency) AS Currency, MIN(YearlyPrice) AS YearlyPrice,
    COUNT(DISTINCT CASE WHEN FreesSeat = 1 THEN lower(UserId) END) AS Candidates,
    COUNT(DISTINCT CASE WHEN FreesSeat = 1 THEN lower(UserId) END) AS SeatsFreed,
    SUM(YearlyValue) AS ReclaimPerYear,
    COUNT(DISTINCT CASE WHEN FreesSeat = 1 AND YearlyPrice IS NULL AND lower(trim(COALESCE(cl.Class, ''))) IN ('paid', 'add-on') THEN lower(UserId) END) AS NotPriced,
    COUNT(DISTINCT CASE WHEN Reason LIKE '4 %' OR Reason LIKE '5 %' OR Reason LIKE '9 %' THEN lower(UserId) END) AS KeptSeats,
    COUNT(DISTINCT CASE WHEN Reason LIKE '6 %' THEN lower(UserId) END) AS NotChecked,
    COUNT(DISTINCT CASE WHEN Reason LIKE '7 %' THEN lower(UserId) END) AS TidyUps,
    COUNT(DISTINCT CASE WHEN Decision = '2 Check first' THEN lower(UserId) END) AS CheckSeats,
    SUM(CheckValue) AS CheckPerYear,
    COUNT(DISTINCT CASE WHEN Decision = '2 Check first' AND YearlyPrice IS NULL AND lower(trim(COALESCE(cl.Class, ''))) IN ('paid', 'add-on') THEN lower(UserId) END) AS CheckNotPriced,
    COUNT(DISTINCT CASE WHEN Decision = '3 Attention' THEN lower(UserId) END) AS AttentionSeats,
    COUNT(DISTINCT CASE WHEN NameHint IS NOT NULL THEN lower(UserId) END) AS NameHints,
    MIN(ProductName) AS ProductName,
    COUNT(DISTINCT CASE WHEN Reason LIKE '4 %' OR Reason LIKE '5 %' OR Reason LIKE '9 %' THEN lower(UserId) END) * MIN(YearlyPrice) AS KeptPerYear,
    MIN(COALESCE(cl.Class, 'Unknown')) AS Class
FROM Licence_Reclaim r
LEFT JOIN (SELECT lower(SkuId) AS K, COALESCE(Class, 'Unknown') AS Class FROM Licence_Class) cl ON cl.K = lower(r.SkuId)
GROUP BY lower(r.SkuId);

-- One row per user and licence product (a seat), however many assignment paths lead to it: Licence_Assignment has one row per path, so summing it counts a
-- seat twice when it is held directly and through a group (or through two groups). For Power BI and anything that adds up money.
--   Paths, HasDirectPath, GroupPaths, PathsInError   how the seat is held; PathsInError counts paths whose Error is set (the pool does not count a seat that failed to assign)
--   AccountState  'Enabled', 'Disabled' or NULL (the user is not in the users feed)
--   ReclaimState  the numbered Reason of Licence_Reclaim for this user and licence ('1 ...' to '9 ...'); NULL when the seat is not a reclaim row
--   ReclaimDecision  the Decision of that row ('1 Certain', '2 Check first', '3 Attention', 'Kept', 'Tidy-up'), at the end
--   YearlyValue   the price in force of the licence (Licence_Price), once per seat; NULL when the licence has no price. Currency beside it: never add across currencies.
-- ProductName is the display name from your file setup-tables\LicenceProduct.csv (Licence_ProductMapping) when the licence has a row there, else the part number: the feed
-- (Graph subscribedSkus) lands no display name for a product (Licence_Product says which one each is: ProductNameSource).
-- Entity, EntityGroup, EntityConfidence = the user's row in Mgg_ObjectEntity (the entity dimension, docs\entity-dimension.md); empty when the dimension is not installed or does not know the user.
-- EntityLabel never is: the entity, else the dimension's own label for no entity ('6 Unmapped': a source value exists that the map does not know; '7 Unknown': no source value), else '7 Unknown'
-- (the user is not in the dimension at all). Chart on EntityLabel. EntityGroupLabel (at the end) is the entity's group; '(no group)' for an entity that has none, else the same words as EntityLabel; never empty (docs\entity-dimension.md). SUM(YearlyValue) equals Licence_Cost.ConsumedPerYear when the pool's consumed
-- units equal the seats held (Microsoft's consumed count is its own figure); it does not contain the seats bought and not given to anyone
-- (Licence_Cost.UnusedPerYear), nor units in warning or suspended state.
-- Licence_Seat also ends with ReclaimStateLabel and ReclaimDecisionLabel (the state and decision, else 'Not a reclaim row') and AccountStateLabel (Enabled, Disabled, else 'User record not found'): never empty, for a filter or a chart.
DROP VIEW IF EXISTS Licence_Seat;
CREATE VIEW Licence_Seat AS
WITH s AS MATERIALIZED (
        SELECT MIN(a.UserId) AS UserId, MIN(a.UserPrincipalName) AS UserPrincipalName, MIN(a.DisplayName) AS DisplayName, MIN(a.Department) AS Department,
               MIN(a.UserType) AS UserType, MIN(a.AccountDisabled) AS AccountDisabled, MIN(a.SkuId) AS SkuId, MIN(a.SkuPartNumber) AS SkuPartNumber,
               COUNT(*) AS Paths, MAX(CASE WHEN a.AssignmentPath = 'Direct' THEN 1 ELSE 0 END) AS HasDirectPath,
               SUM(CASE WHEN a.AssignmentPath = 'Group' THEN 1 ELSE 0 END) AS GroupPaths,
               SUM(CASE WHEN a.Error IS NOT NULL AND a.Error <> '' AND a.Error <> 'None' THEN 1 ELSE 0 END) AS PathsInError
        FROM Licence_Assignment a GROUP BY lower(a.UserId), lower(a.SkuId)),
     rc AS MATERIALIZED (SELECT lower(UserId) AS U, lower(SkuId) AS S, MIN(Reason) AS Reason, MIN(Decision) AS Decision FROM Licence_Reclaim GROUP BY lower(UserId), lower(SkuId)),
     en AS MATERIALIZED (SELECT ObjectKey AS K, MIN(Entity) AS Entity, MIN(EntityGroup) AS EntityGroup, MIN(Confidence) AS Confidence FROM Mgg_ObjectEntity WHERE ObjectType = 'User' GROUP BY ObjectKey)
SELECT s.UserId, s.UserPrincipalName, s.DisplayName, s.Department, s.UserType,
       CASE s.AccountDisabled WHEN 1 THEN 'Disabled' WHEN 0 THEN 'Enabled' END AS AccountState,
       s.SkuId, s.SkuPartNumber, COALESCE(pm.ProductName, s.SkuPartNumber, s.SkuId) AS ProductName,
       s.Paths, s.HasDirectPath, s.GroupPaths, s.PathsInError,
       rc.Reason AS ReclaimState,
       pr.Currency AS Currency, pr.YearlyPrice AS YearlyValue,
       rc.Decision AS ReclaimDecision,
       en.Entity AS Entity, en.EntityGroup AS EntityGroup, en.Confidence AS EntityConfidence,
       COALESCE(en.Entity, en.Confidence, '7 Unknown') AS EntityLabel,
       COALESCE(en.EntityGroup, CASE WHEN en.Entity IS NOT NULL THEN '(no group)' ELSE COALESCE(en.Confidence, '7 Unknown') END) AS EntityGroupLabel,
       COALESCE(rc.Reason, 'Not a reclaim row') AS ReclaimStateLabel, COALESCE(rc.Decision, 'Not a reclaim row') AS ReclaimDecisionLabel,
       COALESCE(CASE s.AccountDisabled WHEN 1 THEN 'Disabled' WHEN 0 THEN 'Enabled' END, 'User record not found') AS AccountStateLabel
FROM s
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(s.SkuPartNumber))
LEFT JOIN rc ON rc.U = lower(s.UserId) AND rc.S = lower(s.SkuId)
LEFT JOIN Licence_Price pr ON lower(pr.SkuId) = lower(s.SkuId)
LEFT JOIN en ON en.K = lower(s.UserId);

-- One row per licence: where its pool is heading, from the pool at every complete load of graph-licenses that is kept (Licence_PoolHistory).
--   Loads, HistoryDays   what the figures rest on: the number of loads the licence is in and the days from its first to its last
--   ConsumedPerWeek      net change of consumed units per week: (consumed at the last load - consumed at the first) / days * 7
--   FreeUnits            purchased - consumed now (Licence_Pool); negative when more are consumed than bought
--   WeeksOfRunway        FreeUnits / ConsumedPerWeek; 0 when no seat is free; RunOutDate = date of the last load + that many days
-- WeeksOfRunway, ConsumedPerWeek and RunOutDate are empty (NULL) when there is no honest figure, and Note says why: history shorter than
-- RunwayMinDays (Licence_Setting, default 14 days), no purchased units, consumption flat or falling, or a run-out more than ten years away.
-- Note is never empty: with a figure it says what the figure rests on. Two points on a line, not a forecast of purchases or leavers.
DROP VIEW IF EXISTS Licence_Runway;
CREATE VIEW Licence_Runway AS
WITH h AS MATERIALIZED (SELECT SkuId, LoadedUtc, ConsumedUnits,
                               ROW_NUMBER() OVER (PARTITION BY SkuId ORDER BY LoadedUtc, LoadId)           AS A,
                               ROW_NUMBER() OVER (PARTITION BY SkuId ORDER BY LoadedUtc DESC, LoadId DESC) AS Z
                        FROM Licence_PoolHistory),
     s AS MATERIALIZED (SELECT SkuId, COUNT(*) AS Loads, MAX(LoadedUtc) AS LastUtc,
                               julianday(MAX(LoadedUtc)) - julianday(MIN(LoadedUtc)) AS Days,
                               MAX(CASE WHEN Z = 1 THEN ConsumedUnits END) - MAX(CASE WHEN A = 1 THEN ConsumedUnits END) AS Change
                        FROM h GROUP BY SkuId),
     cfg AS MATERIALIZED (SELECT (SELECT Value FROM Licence_Setting WHERE Setting = 'RunwayMinDays') AS MinDays),
     x AS MATERIALIZED (SELECT p.SkuId, p.SkuPartNumber, p.EnabledUnits, p.ConsumedUnits, p.AvailableUnits AS FreeUnits,
                               COALESCE(s.Loads, 0) AS Loads, ROUND(COALESCE(s.Days, 0), 1) AS HistoryDays, s.LastUtc,
                               CASE WHEN s.Days >= cfg.MinDays AND s.Days > 0 THEN s.Change * 7.0 / s.Days END AS PerWeek, cfg.MinDays
                        FROM Licence_Pool p CROSS JOIN cfg LEFT JOIN s ON s.SkuId = p.SkuId)
SELECT
    SkuId, SkuPartNumber, EnabledUnits, ConsumedUnits, FreeUnits, Loads, HistoryDays,
    PerWeek AS ConsumedPerWeek,
    CASE WHEN PerWeek IS NULL OR COALESCE(EnabledUnits, 0) <= 0 THEN NULL
         WHEN FreeUnits <= 0 THEN 0.0
         WHEN PerWeek <= 0 THEN NULL
         WHEN FreeUnits / PerWeek > 520 THEN NULL
         ELSE FreeUnits / PerWeek END AS WeeksOfRunway,
    CASE WHEN PerWeek IS NULL OR COALESCE(EnabledUnits, 0) <= 0 THEN NULL
         WHEN FreeUnits <= 0 THEN date(LastUtc)
         WHEN PerWeek <= 0 OR FreeUnits / PerWeek > 520 THEN NULL
         ELSE date(LastUtc, '+' || CAST(ROUND(FreeUnits / PerWeek * 7) AS INTEGER) || ' days') END AS RunOutDate,
    CASE WHEN Loads = 0 THEN 'The licence is in no kept load of graph-licenses'
         WHEN PerWeek IS NULL THEN 'History covers ' || HistoryDays || ' days in ' || printf('%,d', Loads) || CASE WHEN Loads = 1 THEN ' load' ELSE ' loads' END || '; at least ' || CAST(MinDays AS INTEGER) || ' days are needed'
         WHEN COALESCE(EnabledUnits, 0) <= 0 THEN 'No units are purchased'
         WHEN FreeUnits <= 0 THEN 'No seat is free now; rests on ' || printf('%,d', Loads) || CASE WHEN Loads = 1 THEN ' load' ELSE ' loads' END || ' over ' || HistoryDays || ' days'
         WHEN PerWeek <= 0 THEN 'Consumption is flat or falling; rests on ' || printf('%,d', Loads) || CASE WHEN Loads = 1 THEN ' load' ELSE ' loads' END || ' over ' || HistoryDays || ' days'
         WHEN FreeUnits / PerWeek > 520 THEN 'Run-out is more than ten years away'
         ELSE 'Rests on ' || printf('%,d', Loads) || CASE WHEN Loads = 1 THEN ' load' ELSE ' loads' END || ' over ' || HistoryDays || ' days' END AS Note,
    COALESCE(pm.ProductName, SkuPartNumber, SkuId) AS ProductName
FROM x LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(x.SkuPartNumber));

-- One row per licence in the pool: where the pool is heading, how much of it is used, and what to do about it. Built on the same history as Licence_Runway (Licence_PoolHistory, one point per complete
-- load of graph-licenses that is kept) and keeps Licence_Runway's two-point answer beside its own (RunwayRunOutDate, RunwayNote) so the two can be compared: Licence_Runway is the cheap line through the first and
-- the last load and is what the 'runway' rule reads; this view is the one a report shows.
--   PurchasedUnits, ConsumedUnits, FreeUnits   from Licence_Pool (FreeUnits = purchased - consumed, negative when more are consumed than bought)
--   UtilisationPercent    100 * consumed / purchased, one decimal, ROUNDED DOWN: 99.96 is shown as 99.9, never as 100 (100.0 means every unit is used). NULL without purchased units.
--   Loads, HistoryDays    the complete loads of the licence in the window (the last ProjectionWindowDays days, default 90, before its newest load) and the days from the first to the last of them
--   ConsumedPerWeek       the growth: the least-squares slope of consumed units against time over those loads, times 7 (a straight line through all of them, not just the ends: one odd load moves it little).
--                         NULL when the state is 'History too short' or 'Unlimited or not counted'
--   ProjectionState       'OK'                        growth is measured and positive: the projected columns are filled
--                         'History too short'         fewer than ProjectionMinLoads loads (default 4) or fewer than ProjectionMinDays days (default 14) in the window
--                         'Not growing'               the slope is zero, or so small that the pool lasts more than ten years
--                         'Shrinking'                 the slope is negative
--                         'Unlimited or not counted'  no purchased units, or UnlimitedUnits (default 1000000) or more: a pool that cannot run out
--                         every projected column below is NULL unless the state is 'OK'; StateDetail says why in a sentence
--   RunOutDate            the date of the newest load plus FreeUnits / ConsumedPerWeek weeks; the date of the newest load when no unit is free
--   WeeksToRunOut         the same in weeks, one decimal
--   CertainSeats          the seats that reclaim of the CERTAIN rows would free: Licence_ReclaimCost.SeatsFreed (Licence_Reclaim Decision '1 Certain': disabled account, no mailbox). Check-first rows are never counted.
--   RunOutDateAfterReclaim, DaysGainedByReclaim   the run-out date if those seats were freed now (FreeUnits + CertainSeats at the same growth) and the days it moves
--   UnitsToBuy3M / 6M / 12M   units missing at 13, 26 and 52 weeks after the newest load at the same growth: consumed + growth * weeks - purchased, rounded up, never below 0
--   Cost3M / 6M / 12M     UnitsToBuy3M / 6M / 12M * YearlyPrice: the YEARLY price of the units needed to last 3, 6 or 12 months (what those units cost per year of ownership), NOT the money spent over 3, 6 or 12 months.
--                         YearlyPrice is the price in force of one seat for one year (Licence_Price); Currency beside it. NULL, with NotPricedReason, when the licence has no price: never 0.
--   UnitsToBuy3M / 6M / 12M  units, not money. Cost3M / 6M / 12M  money per year of those units. Every text that shows them says 'per year'.
--   RunwayRunOutDate, RunwayNote   Licence_Runway's answer (first and last load, RunwayMinDays), for comparison
-- The growth is a line through the past; it does not know about a planned purchase, a wave of leavers or a reclaim you have not done. The reclaim columns say what reclaim would change, not that it has been done.
DROP VIEW IF EXISTS Licence_Projection;
CREATE VIEW Licence_Projection AS
WITH cfg AS MATERIALIZED (SELECT (SELECT Value FROM Licence_Setting WHERE Setting = 'ProjectionMinLoads')   AS MinLoads,
                                 (SELECT Value FROM Licence_Setting WHERE Setting = 'ProjectionMinDays')    AS MinDays,
                                 (SELECT Value FROM Licence_Setting WHERE Setting = 'ProjectionWindowDays') AS WinDays,
                                 (SELECT UnlimitedUnits FROM Licence_PoolRule)                              AS Unl),
     nl AS MATERIALIZED (SELECT lower(SkuId) AS K, MAX(LoadedUtc) AS LastUtc FROM Licence_PoolHistory GROUP BY lower(SkuId)),
     w AS MATERIALIZED (SELECT lower(h.SkuId) AS K, julianday(h.LoadedUtc) AS J, h.ConsumedUnits AS C
                        FROM Licence_PoolHistory h JOIN nl ON nl.K = lower(h.SkuId) CROSS JOIN cfg
                        WHERE h.ConsumedUnits IS NOT NULL AND julianday(h.LoadedUtc) >= julianday(nl.LastUtc) - cfg.WinDays),
     w0 AS MATERIALIZED (SELECT K, J - MIN(J) OVER (PARTITION BY K) AS X, C FROM w),
     ls AS MATERIALIZED (SELECT K, COUNT(*) AS N, MAX(X) AS Span, SUM(X) AS Sx, SUM(C) AS Sy, SUM(X * X) AS Sxx, SUM(X * C) AS Sxy FROM w0 GROUP BY K),
     b AS MATERIALIZED (
        SELECT p.SkuId AS SkuId, p.SkuPartNumber AS SkuPartNumber, p.ProductName AS ProductName, p.EnabledUnits AS Enabled, COALESCE(p.ConsumedUnits, 0) AS Consumed,
               COALESCE(p.EnabledUnits, 0) - COALESCE(p.ConsumedUnits, 0) AS Free,
               COALESCE(ls.N, 0) AS N, COALESCE(ls.Span, 0) AS Span, nl.LastUtc AS LastUtc,
               CASE WHEN ls.N >= 2 AND ls.N * ls.Sxx - ls.Sx * ls.Sx > 0 THEN 7.0 * (ls.N * ls.Sxy - ls.Sx * ls.Sy) / (ls.N * ls.Sxx - ls.Sx * ls.Sx) END AS PerWeek,
               COALESCE(rc.SeatsFreed, 0) AS Certain, pr.YearlyPrice AS YearlyPrice, pr.Currency AS Currency,
               cfg.MinLoads AS MinLoads, cfg.MinDays AS MinDays, cfg.WinDays AS WinDays, cfg.Unl AS Unl,
               rw.RunOutDate AS RwDate, rw.Note AS RwNote, dm.Demand AS DemandU
        FROM Licence_Pool p CROSS JOIN cfg
        LEFT JOIN ls ON ls.K = lower(p.SkuId) LEFT JOIN nl ON nl.K = lower(p.SkuId)
        LEFT JOIN Licence_ReclaimCost rc ON lower(rc.SkuId) = lower(p.SkuId)
        LEFT JOIN Licence_Price pr ON pr.SkuId = p.SkuId
        LEFT JOIN Licence_Runway rw ON rw.SkuId = p.SkuId
        LEFT JOIN Licence_Demand dm ON lower(dm.SkuId) = lower(p.SkuId)),
     s AS MATERIALIZED (
        SELECT b.*,
               CASE WHEN COALESCE(b.Enabled, 0) <= 0 OR b.Enabled >= b.Unl THEN 'Unlimited or not counted'
                    WHEN b.N < b.MinLoads OR b.Span < b.MinDays OR b.PerWeek IS NULL THEN 'History too short'
                    WHEN ROUND(b.PerWeek, 3) < 0 THEN 'Shrinking'
                    WHEN ROUND(b.PerWeek, 3) = 0 OR (b.Free > 0 AND b.Free / b.PerWeek > 520) THEN 'Not growing'
                    ELSE 'OK' END AS St
        FROM b),
     o AS MATERIALIZED (
        SELECT s.*,
               CASE WHEN s.St = 'OK' THEN CASE WHEN s.Free <= 0 THEN 0.0 ELSE s.Free * 7.0 / s.PerWeek END END AS Days0,
               CASE WHEN s.St = 'OK' THEN CASE WHEN s.Free + s.Certain <= 0 THEN 0.0 ELSE (s.Free + s.Certain) * 7.0 / s.PerWeek END END AS Days1,
               CASE WHEN s.St = 'OK' THEN s.Consumed + s.PerWeek * 13 - s.Enabled END AS N3,
               CASE WHEN s.St = 'OK' THEN s.Consumed + s.PerWeek * 26 - s.Enabled END AS N6,
               CASE WHEN s.St = 'OK' THEN s.Consumed + s.PerWeek * 52 - s.Enabled END AS N12
        FROM s),
     u AS MATERIALIZED (
        SELECT o.*,
               CASE WHEN o.N3 IS NULL THEN NULL WHEN o.N3 <= 0 THEN 0 ELSE CAST(o.N3 AS INTEGER) + (o.N3 > CAST(o.N3 AS INTEGER)) END AS U3,
               CASE WHEN o.N6 IS NULL THEN NULL WHEN o.N6 <= 0 THEN 0 ELSE CAST(o.N6 AS INTEGER) + (o.N6 > CAST(o.N6 AS INTEGER)) END AS U6,
               CASE WHEN o.N12 IS NULL THEN NULL WHEN o.N12 <= 0 THEN 0 ELSE CAST(o.N12 AS INTEGER) + (o.N12 > CAST(o.N12 AS INTEGER)) END AS U12
        FROM o),
     th AS MATERIALIZED (SELECT (SELECT Value FROM Licence_Setting WHERE Setting = 'RunwayCriticalWeeks') AS Crit,
                                (SELECT Value FROM Licence_Setting WHERE Setting = 'RunwayWatchWeeks')    AS Watch,
                                (SELECT Value FROM Licence_Setting WHERE Setting = 'RunwayFullPercent')   AS FullPct),
     -- the run-out figures once, so that the state and the sentence read the same numbers as the columns
     v AS MATERIALIZED (
        SELECT u.*, th.Crit AS Crit, th.Watch AS Watch, th.FullPct AS FullPct,
               CASE WHEN COALESCE(u.Enabled, 0) > 0 THEN CAST(1000.0 * u.Consumed / u.Enabled AS INTEGER) / 10.0 END AS Ut,
               CASE WHEN u.Days0 IS NOT NULL THEN ROUND(u.Days0 / 7.0, 1) END AS Wk,
               CASE WHEN u.Days0 IS NOT NULL THEN date(u.LastUtc, '+' || CAST(ROUND(u.Days0) AS INTEGER) || ' days') END AS Rd
        FROM u CROSS JOIN th),
     k AS MATERIALIZED (
        SELECT v.*,
               CASE WHEN v.Ut IS NULL THEN 'neutral'
                    WHEN v.Ut >= v.FullPct OR (v.Wk IS NOT NULL AND v.Wk < v.Crit) THEN 'crit'
                    WHEN v.Wk IS NOT NULL AND v.Wk < v.Watch THEN 'warn'
                    WHEN v.Wk IS NULL THEN 'neutral'
                    ELSE 'good' END AS Sk,
               -- the date in words (weekday, day, month name, year), English names from the strftime numbers: independent of the machine's language
               CASE WHEN v.Rd IS NULL THEN NULL ELSE
                    CASE strftime('%w', v.Rd) WHEN '0' THEN 'Sunday' WHEN '1' THEN 'Monday' WHEN '2' THEN 'Tuesday' WHEN '3' THEN 'Wednesday' WHEN '4' THEN 'Thursday' WHEN '5' THEN 'Friday' ELSE 'Saturday' END
                    || ' ' || CAST(strftime('%d', v.Rd) AS INTEGER) || ' '
                    || CASE strftime('%m', v.Rd) WHEN '01' THEN 'January' WHEN '02' THEN 'February' WHEN '03' THEN 'March' WHEN '04' THEN 'April' WHEN '05' THEN 'May' WHEN '06' THEN 'June'
                                                 WHEN '07' THEN 'July' WHEN '08' THEN 'August' WHEN '09' THEN 'September' WHEN '10' THEN 'October' WHEN '11' THEN 'November' ELSE 'December' END
                    || ' ' || strftime('%Y', v.Rd) END AS Dt
        FROM v),
     f AS MATERIALIZED (
SELECT
    u.SkuId AS SkuId, u.SkuPartNumber AS SkuPartNumber, u.ProductName AS ProductName,
    u.Enabled AS PurchasedUnits, u.Consumed AS ConsumedUnits, u.Free AS FreeUnits,
    CASE WHEN COALESCE(u.Enabled, 0) > 0 THEN CAST(1000.0 * u.Consumed / u.Enabled AS INTEGER) / 10.0 END AS UtilisationPercent,
    u.N AS Loads, ROUND(u.Span, 1) AS HistoryDays, u.WinDays AS WindowDays,
    CASE WHEN u.St IN ('OK', 'Not growing', 'Shrinking') THEN ROUND(u.PerWeek, 3) END AS ConsumedPerWeek,
    u.St AS ProjectionState,
    CASE u.St WHEN 'OK' THEN 'Growth ' || printf('%.2f', u.PerWeek) || ' units a week, a least-squares line through ' || printf('%,d', u.N) || CASE WHEN u.N = 1 THEN ' load' ELSE ' loads' END || ' over ' || ROUND(u.Span, 1) || ' days'
              WHEN 'History too short' THEN printf('%,d', u.N) || CASE WHEN u.N = 1 THEN ' complete load' ELSE ' complete loads' END || ' over ' || ROUND(u.Span, 1) || ' days in the last ' || CAST(u.WinDays AS INTEGER) || ' days; at least ' || printf('%,d', CAST(u.MinLoads AS INTEGER)) || CASE WHEN CAST(u.MinLoads AS INTEGER) = 1 THEN ' load' ELSE ' loads' END || ' over ' || CAST(u.MinDays AS INTEGER) || ' days are needed'
              WHEN 'Not growing' THEN 'Consumption is flat or grows so slowly that the pool lasts more than ten years (' || printf('%,d', u.N) || CASE WHEN u.N = 1 THEN ' load' ELSE ' loads' END || ' over ' || ROUND(u.Span, 1) || ' days)'
              WHEN 'Shrinking' THEN 'Consumption is falling (' || printf('%.2f', u.PerWeek) || ' units a week over ' || printf('%,d', u.N) || CASE WHEN u.N = 1 THEN ' load' ELSE ' loads' END || ', ' || ROUND(u.Span, 1) || ' days)'
              ELSE CASE WHEN COALESCE(u.Enabled, 0) <= 0 THEN 'No units are purchased' ELSE 'The licence has ' || printf('%,d', u.Enabled) || CASE WHEN u.Enabled = 1 THEN ' purchased unit' ELSE ' purchased units' END || ', at or above UnlimitedUnits (' || printf('%,d', CAST(u.Unl AS INTEGER)) || '): not a pool that runs out' END END AS StateDetail,
    u.LastUtc AS LastLoadedUtc,
    CASE WHEN u.Days0 IS NOT NULL THEN date(u.LastUtc, '+' || CAST(ROUND(u.Days0) AS INTEGER) || ' days') END AS RunOutDate,
    CASE WHEN u.Days0 IS NOT NULL THEN ROUND(u.Days0 / 7.0, 1) END AS WeeksToRunOut,
    CASE WHEN u.St = 'OK' THEN u.Certain END AS CertainSeats,
    CASE WHEN u.Days1 IS NOT NULL THEN date(u.LastUtc, '+' || CAST(ROUND(u.Days1) AS INTEGER) || ' days') END AS RunOutDateAfterReclaim,
    CASE WHEN u.Days1 IS NOT NULL THEN CAST(ROUND(u.Days1) AS INTEGER) - CAST(ROUND(u.Days0) AS INTEGER) END AS DaysGainedByReclaim,
    u.U3 AS UnitsToBuy3M, u.U6 AS UnitsToBuy6M, u.U12 AS UnitsToBuy12M,
    CASE WHEN u.YearlyPrice IS NOT NULL THEN u.U3 * u.YearlyPrice END AS Cost3M,
    CASE WHEN u.YearlyPrice IS NOT NULL THEN u.U6 * u.YearlyPrice END AS Cost6M,
    CASE WHEN u.YearlyPrice IS NOT NULL THEN u.U12 * u.YearlyPrice END AS Cost12M,
    CASE WHEN u.St = 'OK' THEN u.Currency END AS Currency,
    CASE WHEN u.St = 'OK' THEN u.YearlyPrice END AS YearlyPrice,
    CASE WHEN u.St = 'OK' AND u.YearlyPrice IS NULL THEN 'No price for this licence in the price table (setup-tables\LicencePrice.csv)' END AS NotPricedReason,
    u.RwDate AS RunwayRunOutDate, u.RwNote AS RunwayNote,
    u.Ut AS Ut, u.Wk AS Wk, u.Sk AS Sk, u.Dt AS Dt, u.DemandU AS DemandU, u.FullPct AS FullPct
FROM k AS u)
-- The columns below are the verdict of the licence in words (docs\field-guide\report-licences.md, "Status and verdict"); thresholds are settings (RunwayCriticalWeeks 4, RunwayWatchWeeks 13, RunwayFullPercent 100):
--   RunwayStateKey  'crit' when UtilisationPercent is at or above RunwayFullPercent or WeeksToRunOut is under RunwayCriticalWeeks; 'warn' when under RunwayWatchWeeks; 'neutral' without utilisation
--                   (no purchased units) or without a run-out date; else 'good'. A front end maps the keyword to its own colour and never recomputes it.
--   RunwayState     the word: Critical, Watch, No date, Healthy; NULL without utilisation (no purchased units)
--   RunwaySentence  one sentence for the licence, the same template as the tenant's runway verdict (Licence_Verdict). The horizon words ('three more months') come from the 3M columns (13 weeks) they quote.
--   DemandUnits, IsFull (last two columns)  Licence_Demand.Demand (the people the groups and direct holders ask a unit for) and 1 when UtilisationPercent is at or above RunwayFullPercent. A full licence is the most urgent case whatever its dates:
--                   its sentence is '{p} is full now: {consumed} of {purchased} units consumed[, and groups ask for {demand}].' (no claim about a run-out date: the projection's own state is not repeated for a pool that is full today),
--                   followed by the buy and reclaim part when the 3M figures exist
--   Cost3MText      Cost3M with a thousands separator, its currency and 'per year' ('9,504 EUR per year': the yearly price of the units needed for three months), 'no price' when units are to be bought and the licence has no price, else NULL
SELECT
    f.SkuId, f.SkuPartNumber, f.ProductName, f.PurchasedUnits, f.ConsumedUnits, f.FreeUnits, f.UtilisationPercent, f.Loads, f.HistoryDays, f.WindowDays, f.ConsumedPerWeek, f.ProjectionState, f.StateDetail,
    f.LastLoadedUtc, f.RunOutDate, f.WeeksToRunOut, f.CertainSeats, f.RunOutDateAfterReclaim, f.DaysGainedByReclaim, f.UnitsToBuy3M, f.UnitsToBuy6M, f.UnitsToBuy12M, f.Cost3M, f.Cost6M, f.Cost12M,
    f.Currency, f.YearlyPrice, f.NotPricedReason, f.RunwayRunOutDate, f.RunwayNote,
    CASE f.Sk WHEN 'crit' THEN 'Critical' WHEN 'warn' THEN 'Watch' WHEN 'good' THEN 'Healthy' WHEN 'neutral' THEN CASE WHEN f.Ut IS NOT NULL THEN 'No date' END END AS RunwayState,
    f.Sk AS RunwayStateKey,
    CASE WHEN f.Ut >= f.FullPct
              THEN f.ProductName || CASE WHEN f.ConsumedUnits >= f.PurchasedUnits THEN ' is full now: ' ELSE ' is at ' || printf('%.1f', f.Ut) || '% of its units: ' END
                   || printf('%,d', f.ConsumedUnits) || ' of ' || printf('%,d', f.PurchasedUnits) || CASE WHEN f.PurchasedUnits = 1 THEN ' unit consumed' ELSE ' units consumed' END
                   || CASE WHEN f.DemandU > f.PurchasedUnits THEN ', and groups ask for ' || printf('%,d', f.DemandU) ELSE '' END || '.'
         WHEN f.RunOutDate IS NULL
              THEN 'No run-out date for this licence. ' || f.ProjectionState || ': ' || f.StateDetail || '.'
         ELSE f.ProductName || ' runs out: ' || f.Dt || ', ' || printf('%.1f', f.Wk) || ' weeks away at the current growth.' END
    || CASE WHEN f.UnitsToBuy3M IS NOT NULL
            THEN ' To last three more months: buy '
              || CASE WHEN f.UnitsToBuy3M = 1 THEN '1 unit' ELSE printf('%,d', f.UnitsToBuy3M) || ' units' END
              || CASE WHEN f.Cost3M IS NULL THEN ' (no price, so no cost)' ELSE ', which cost ' || printf('%,d', CAST(ROUND(f.Cost3M) AS INTEGER)) || ' ' || f.Currency || ' per year' END || '.'
              || CASE WHEN COALESCE(f.CertainSeats, 0) > 0
                      THEN ' Taking back the ' || printf('%,d', f.CertainSeats) || ' certain seat' || CASE WHEN f.CertainSeats = 1 THEN '' ELSE 's' END
                           || ' first gains ' || printf('%,d', COALESCE(f.DaysGainedByReclaim, 0)) || ' day' || CASE WHEN COALESCE(f.DaysGainedByReclaim, 0) = 1 THEN '' ELSE 's' END || '.'
                      ELSE ' No certain seat to take back on this licence.' END
            ELSE '' END AS RunwaySentence,
    CASE WHEN f.Cost3M IS NOT NULL THEN printf('%,d', CAST(ROUND(f.Cost3M) AS INTEGER)) || ' ' || f.Currency || ' per year' WHEN COALESCE(f.UnitsToBuy3M, 0) > 0 THEN 'no price' END AS Cost3MText,
    f.DemandU AS DemandUnits, CASE WHEN f.Ut >= f.FullPct THEN 1 ELSE 0 END AS IsFull,
    COALESCE(cl.Class, 'Unknown') AS Class
FROM f LEFT JOIN (SELECT lower(SkuId) AS K, COALESCE(Class, 'Unknown') AS Class FROM Licence_Class) cl ON cl.K = lower(f.SkuId);

-- One row per licence type seen in the kept complete loads of graph-licenses: the first load it appeared in and whether it is new.
-- IsNew = 1 when it first appeared within the last NewDays days (Licence_Setting, default 30) and not in the oldest kept load (a licence
-- that is in the oldest load may have been there for years, so it is not called new). With one load kept nothing is new.
DROP VIEW IF EXISTS Licence_FirstSeen;
CREATE VIEW Licence_FirstSeen AS 
SELECT y.*, gg.GroupNames AS GroupNames
FROM (
WITH h AS MATERIALIZED (SELECT SkuId, SkuPartNumber, LoadId FROM Licence_PoolHistory),
     f AS MATERIALIZED (SELECT SkuId, MIN(SkuPartNumber) AS SkuPartNumber, MIN(LoadId) AS FirstLoadId, MAX(LoadId) AS LastLoadId, COUNT(*) AS Loads FROM h GROUP BY SkuId),
     o AS MATERIALIZED (SELECT MIN(LoadId) AS OldestLoadId FROM h)
SELECT
    f.SkuId AS SkuId, f.SkuPartNumber AS SkuPartNumber, f.FirstLoadId AS FirstLoadId, ld.EndedUtc AS FirstSeenUtc,
    CAST(julianday((SELECT DataDateUtc FROM Licence_DataDate)) - julianday(ld.EndedUtc) AS INTEGER) AS DaysSinceFirstSeen, f.Loads AS Loads,
    CASE WHEN f.FirstLoadId = o.OldestLoadId THEN 1 ELSE 0 END AS InOldestLoad,
    CASE WHEN p.SkuId IS NULL THEN 0 ELSE 1 END AS InPoolNow,
    CASE WHEN f.FirstLoadId > o.OldestLoadId AND julianday((SELECT DataDateUtc FROM Licence_DataDate)) - julianday(ld.EndedUtc) <= (SELECT Value FROM Licence_Setting WHERE Setting = 'NewDays') THEN 1 ELSE 0 END AS IsNew,
    COALESCE(pm.ProductName, f.SkuPartNumber, f.SkuId) AS ProductName
FROM f CROSS JOIN o
JOIN Load ld ON ld.LoadId = f.FirstLoadId
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(f.SkuPartNumber))
LEFT JOIN Licence_Pool p ON p.SkuId = f.SkuId
) y LEFT JOIN (SELECT lower(SkuId) AS K, group_concat(GroupName, '; ') AS GroupNames FROM (SELECT DISTINCT SkuId, GroupName FROM Licence_Group WHERE GivesLicence = 1 ORDER BY GroupName) GROUP BY lower(SkuId)) gg ON gg.K = lower(y.SkuId);

-- Users who hold two or more licences of one family, with the seat that is the duplicate. The families are your file
-- setup-tables\LicenceFamily.csv (Setup_LicenceFamily: SkuPartNumber, Family; part number case and spaces ignored; free text for the family,
-- for example 'Suite' on every suite licence). Nothing is guessed: with no file there are no rows.
-- One row per user, family and duplicate seat (SkuPartNumber): the seat to take back. KeepSkuPartNumber is the licence to keep: the one with
-- the highest yearly price, ties and unpriced ones by part number. Basis says 'By price' when every licence of the user in the family has a
-- price in one currency, else 'Not all priced in one currency: check which to keep'. YearlyPrice and Currency are those of the duplicate seat (empty
-- when it has no price). A seat held both directly and through a group counts once. Disabled accounts are included.
DROP VIEW IF EXISTS Licence_FamilyOverlap;
CREATE VIEW Licence_FamilyOverlap AS 
WITH en AS MATERIALIZED (SELECT ObjectKey AS K, MIN(Entity) AS Entity, MIN(EntityGroup) AS EntityGroup, MIN(Confidence) AS Confidence FROM Mgg_ObjectEntity WHERE ObjectType = 'User' GROUP BY ObjectKey)
SELECT y.*, COALESCE(kp.PN, y.KeepSkuPartNumber) AS KeepProductName, COALESCE(en.Entity, en.Confidence, '7 Unknown') AS EntityLabel, COALESCE(en.EntityGroup, CASE WHEN en.Entity IS NOT NULL THEN '(no group)' ELSE COALESCE(en.Confidence, '7 Unknown') END) AS EntityGroupLabel
FROM (
WITH fm AS MATERIALIZED (SELECT lower(trim(SkuPartNumber)) AS SkuKey, MIN(trim(Family)) AS Family
                         FROM Setup_LicenceFamily
                         WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND Family IS NOT NULL AND trim(Family) <> ''
                         GROUP BY lower(trim(SkuPartNumber))),
     sm AS MATERIALIZED (SELECT lower(trim(Mailbox)) AS K, NULLIF(MAX(MAX(CASE WHEN LastUserActionTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(LastUserActionTime, 1, 10) ELSE '' END,
                                                          CASE WHEN LastInteractionTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(LastInteractionTime, 1, 10) ELSE '' END)), '') AS D
                         FROM Exo_MailboxStatistics_Current WHERE Archive IN (0, '0') AND lower(trim(Mailbox)) IN (SELECT K FROM uk) GROUP BY lower(trim(Mailbox))),
     fs AS MATERIALIZED (SELECT lower(p.SkuId) AS SkuKey, p.SkuId, p.SkuPartNumber, fm.Family, pr.YearlyPrice, pr.Currency
                         FROM Licence_Pool p JOIN fm ON fm.SkuKey = lower(trim(p.SkuPartNumber)) LEFT JOIN Licence_Price pr ON pr.SkuId = p.SkuId),
     held AS MATERIALIZED (SELECT lower(ul.UserId) AS UserKey, MIN(ul.UserId) AS UserId, MIN(ul.UserPrincipalName) AS UserPrincipalName,
                                  fs.Family, fs.SkuId, fs.SkuPartNumber, fs.YearlyPrice, fs.Currency
                           FROM Entra_UserLicense_Current ul JOIN fs ON fs.SkuKey = lower(ul.SkuId)
                           GROUP BY lower(ul.UserId), fs.Family, fs.SkuId),
     two AS MATERIALIZED (SELECT UserKey AS TU, Family AS TF FROM held GROUP BY UserKey, Family HAVING COUNT(*) >= 2),     -- the few users with two or more; the windows below see only them
     r AS MATERIALIZED (SELECT held.*,
                               ROW_NUMBER() OVER (PARTITION BY UserKey, Family ORDER BY COALESCE(YearlyPrice, -1) DESC, SkuPartNumber) AS Rn,
                               COUNT(*) OVER (PARTITION BY UserKey, Family) AS N,
                               FIRST_VALUE(SkuPartNumber) OVER (PARTITION BY UserKey, Family ORDER BY COALESCE(YearlyPrice, -1) DESC, SkuPartNumber) AS KeepSku,
                               MIN(YearlyPrice IS NOT NULL) OVER (PARTITION BY UserKey, Family) AS AllPriced,
                               MIN(Currency) OVER (PARTITION BY UserKey, Family) AS MinCur, MAX(Currency) OVER (PARTITION BY UserKey, Family) AS MaxCur
                        FROM held JOIN two ON two.TU = held.UserKey AND two.TF = held.Family)
SELECT r.UserId AS UserId, r.UserPrincipalName AS UserPrincipalName, us.DisplayName AS DisplayName, us.Department AS Department,
       r.Family AS Family, r.N AS LicencesInFamily, r.KeepSku AS KeepSkuPartNumber,
       r.SkuId AS SkuId, r.SkuPartNumber AS SkuPartNumber, r.YearlyPrice AS YearlyPrice, r.Currency AS Currency,
       CASE WHEN r.AllPriced = 1 AND r.MinCur = r.MaxCur THEN 'By price' ELSE 'Not all priced in one currency: check which to keep' END AS Basis,
       COALESCE(pm.ProductName, r.SkuPartNumber, r.SkuId) AS ProductName
FROM r
LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(r.SkuPartNumber))
LEFT JOIN Entra_User_Current us ON us.Id = r.UserId COLLATE NOCASE
WHERE r.N >= 2 AND r.Rn > 1
) y LEFT JOIN (SELECT SkuPartNumber AS K, MIN(ProductName) AS PN FROM Licence_Product GROUP BY SkuPartNumber) kp ON kp.K = y.KeepSkuPartNumber
LEFT JOIN en ON en.K = lower(y.UserId);

-- The family mapping as it is loaded (the rows of setup-tables\LicenceFamily.csv), so a panel can tell "no mapping" from "no overlap".
DROP VIEW IF EXISTS Licence_FamilyRule;
CREATE VIEW Licence_FamilyRule AS
-- ProductName and SkuId (last columns): the product name beside the part number and the sku id of the licence in the pool; the sku id is empty when the licence is not in the pool.
SELECT f.SkuPartNumber, f.Family, COALESCE(pm.ProductName, f.SkuPartNumber) AS ProductName, sk.skuId AS SkuId FROM Setup_LicenceFamily f LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(f.SkuPartNumber)) LEFT JOIN Entra_License_Current sk ON lower(sk.skuPartNumber) = lower(trim(f.SkuPartNumber));

-- What each licensing error means and what to do about it. The codes are the documented values of the error property of Microsoft
-- Graph's licenseAssignmentState (Learn: licenseAssignmentState resource type), the plain titles are those of "Identify and resolve
-- license assignment problems for a group" (Learn, Microsoft Entra, checked December 2026). 'Other' is Microsoft's catch-all.
-- Neither page says which Learn row belongs to which code; that pairing is written from memory (UniquenessViolation = duplicate proxy address is the
-- one to check first). Error text outside this list is not here; panels show it as reported.
DROP VIEW IF EXISTS Licence_ErrorHelp;
CREATE VIEW Licence_ErrorHelp AS
WITH t(Error, Title, Meaning, Fix) AS (VALUES
    ('CountViolation', 'Not enough licences',
     'The pool has fewer free units than the group has members who need the licence.',
     'Buy more units, take the licence from people who do not need it, or reduce the group. Then reprocess the group.'),
    ('MutuallyExclusiveViolation', 'Conflicting service plans',
     'A service plan in this licence conflicts with one the user already has through another licence (for example two Exchange Online plans).',
     'Check which of the two licences the person needs, then switch off one of the conflicting service plans in the group licence, or remove the redundant licence. Then reprocess the user.'),
    ('DependencyViolation', 'Another product depends on this licence',
     'A licence or service plan cannot be removed or applied because another licence the user holds depends on it.',
     'Remove or reassign the dependent product first, or keep the service plan it needs. Then reprocess the user.'),
    ('ProhibitedInUsageLocationViolation', 'Usage location is not allowed',
     'The user has no usage location, or one where the service is not sold.',
     'Set a supported usage location on the user, or take the user out of the licensed group. Then reprocess the user.'),
    ('UniquenessViolation', 'Duplicate proxy address',
     'Exchange Online needs the user''s mail or proxy address to be unique, and another object already has it.',
     'Correct the duplicate address on one of the two objects. Then reprocess the user.'),
    ('Other', 'Other problem',
     'Microsoft names no specific cause.',
     'Open the user in the admin centre, read the error detail there, fix it and reprocess the user.'))
SELECT Error, Title, Meaning, Fix FROM t;

-- One row per finding, the shape every report pack gives to a shared action list. Columns exactly:
--   Pack        'licences'
--   Rule        short code of the rule that made the finding (see Licence_Rule)
--   Priority    1 high, 2 medium, 3 low (the rule's default, or your file setup-tables\LicenceRule.csv)
--   ObjectType  'Licence', 'Group' or 'Family'
--   ObjectKey   the licence part number, the group id or the family name
--   ObjectName  the same in words for a person; for a licence the product name with the part number in brackets when they differ ('Microsoft Teams Phone Standard (MCOEV)'), the part number alone when no name is known (Licence_ProductMapping)
--   Detail      what was found, with the figures
--   WhatToDo    one plain sentence
-- Rules (all on by default; Licence_Rule): shortfall, runway (within RunwayWarnWeeks), nearly-full (95 % or more consumed),
-- assignment-errors, disabled-paid (Decision Certain of Licence_Reclaim: disabled, no mailbox, a paid licence: remove it), disabled-check (Decision Check first, paid licence, lower priority; WhatToDo starts with the check), resource-licence
-- (Decision Attention: room and equipment accounts, any licence), protection-review, protection-not-found, protection-entity, protection-parked (rows of the do-not-delete list, Licence_DoNotDelete; ObjectType 'DoNotDelete', or 'User' for the entity rule), reclaim (more than ReclaimAlertCount
-- 'Direct and group' duplicates; disabled accounts are their own rule), drift, family-overlap, group-errors. A rule with no finding gives no row.
-- Group-based licensing rules (all read Licence_Reconcile, Licence_FirstSeen and the licensing-group tables; ObjectType 'Licence', or 'Group' for group-plans-disabled):
--   new-licence               a licence in the newest complete load of graph-licenses that was not in the one before (Licence_Reconcile.AppearedInLatestLoad)
--   new-licence-no-group      a licence first seen within NewDays that no licensing group gives (left out when new-licence is on and already reports it)
--   group-direct              a licence that groups give (AssignmentModel 'Group only') that some people also hold as a direct assignment
--   group-members-unlicensed  members of a licensing group who hold no unit of what the group gives; with an empty pool the text says what Entra ID does (it removes nothing, new members wait in an error state)
--   group-not-member          people who hold the licence through a group they are not a member of now, more than ReconcileTolerance
--   unexplained               consumed units minus the holders found, in either direction, beyond ReconcileTolerance
--   group-plans-differ        two or more groups give the same licence with different service plans switched off (Entra_LicensingGroupLicense.DisabledPlans, landed per group assignment)
--   group-plans-disabled      a group that switches service plans off (one finding per group and licence)
--   group-gives-nothing       a listed licensing group that assigns no licence (ObjectType 'Group')
-- Not filtered by licence class: a panel filters on ObjectType = 'Licence' and ObjectKey.
DROP VIEW IF EXISTS Licence_ActionAll;
CREATE VIEW Licence_ActionAll AS
WITH cfg AS MATERIALIZED (SELECT (SELECT Value FROM Licence_Setting WHERE Setting = 'RunwayWarnWeeks')    AS WarnWeeks,
                                 (SELECT Value FROM Licence_Setting WHERE Setting = 'ReclaimAlertCount')  AS ReclaimCount,
                                 (SELECT Value FROM Licence_Setting WHERE Setting = 'ListStaleDays')      AS StaleDays,
                                 (SELECT Value FROM Licence_Setting WHERE Setting = 'ReconcileTolerance') AS Tol),
     rl AS MATERIALIZED (SELECT Rule, Priority FROM Licence_Rule WHERE Enabled = 1 AND Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'licences' AND State = 'Not collected')),
     pm AS MATERIALIZED (SELECT PartKey, ProductName FROM Licence_ProductMapping),
     er AS MATERIALIZED (SELECT lower(ul.SkuId) AS SkuKey, ul.Error AS Error, COUNT(*) AS N
                         FROM Entra_UserLicense_Current ul WHERE ul.Error IS NOT NULL AND ul.Error <> '' AND ul.Error <> 'None' GROUP BY lower(ul.SkuId), ul.Error),
     et AS MATERIALIZED (SELECT SkuKey, SUM(N) AS Total FROM er GROUP BY SkuKey),
     rc AS MATERIALIZED (SELECT SkuId, SkuPartNumber,
                                CASE WHEN Decision = '1 Certain' THEN 'Disabled account' WHEN Decision = '2 Check first' THEN 'Check first'
                                     WHEN Decision = '3 Attention' THEN 'Attention' ELSE 'Direct and group' END AS Reason,
                                COUNT(DISTINCT lower(UserId)) AS N, COUNT(DISTINCT CASE WHEN AccountState = 'Enabled' THEN lower(UserId) END) AS EnabledN,
                                SUM(CheckValue) AS CheckMoney, MIN(Currency) AS Currency
                         FROM Licence_Reclaim WHERE Decision IN ('1 Certain', '2 Check first', '3 Attention') OR Reason LIKE '7 %'
                         GROUP BY SkuId, SkuPartNumber, CASE WHEN Decision = '1 Certain' THEN 1 WHEN Decision = '2 Check first' THEN 2 WHEN Decision = '3 Attention' THEN 3 ELSE 0 END),   -- Certain, Check first, Attention and tidy-ups; kept rows are no action
     dw AS MATERIALIZED (SELECT DISTINCT lower(trim(j.value)) AS W
                         FROM Licence_TextSetting t, json_each('["' || replace(replace(replace(replace(t.Value, '\', ''), '"', ''), ',', ';'), ';', '","') || '"]') j
                         WHERE t.Setting = 'DeviceLicenceWords' AND trim(j.value) <> ''),
     ge AS MATERIALIZED (SELECT lower(AssignedByGroup) AS GroupKey, COUNT(*) AS N      -- read from the user licences: cheaper than Licence_Group, same count
                         FROM Entra_UserLicense_Current
                         WHERE Error IS NOT NULL AND Error <> '' AND Error <> 'None' AND AssignedByGroup IS NOT NULL AND AssignedByGroup <> '' GROUP BY lower(AssignedByGroup)),
     dr AS MATERIALIZED (SELECT SkuPartNumber, SUM(CASE WHEN Kind = 'Missing' THEN 1 ELSE 0 END) AS Missing, SUM(CASE WHEN Kind = 'Extra' THEN 1 ELSE 0 END) AS Extra
                         FROM Licence_Drift WHERE EXISTS (SELECT 1 FROM Setup_LicenceBaseline) AND (IsNoise = 0 OR (SELECT Value FROM Licence_Setting WHERE Setting = 'DriftIncludeFree') = 1) GROUP BY SkuPartNumber),
     dn AS MATERIALIZED (SELECT * FROM Licence_DoNotDelete),
     fo AS MATERIALIZED (SELECT Family, COUNT(DISTINCT lower(UserId)) AS Users, COUNT(*) AS Seats FROM Licence_FamilyOverlap GROUP BY Family),
     fc AS MATERIALIZED (SELECT Family, group_concat(Money, ', ') AS Money
                         FROM (SELECT Family, printf('%,d', CAST(ROUND(SUM(YearlyPrice)) AS INTEGER)) || ' ' || Currency AS Money FROM Licence_FamilyOverlap WHERE YearlyPrice IS NOT NULL GROUP BY Family, Currency ORDER BY Currency)
                         GROUP BY Family),
     rcn AS MATERIALIZED (SELECT r.*, COALESCE(fs.IsNew, 0) AS IsNew FROM Licence_Reconcile r LEFT JOIN Licence_FirstSeen fs ON lower(fs.SkuId) = lower(r.SkuId)),
     gp AS MATERIALIZED (SELECT lower(x.SkuId) AS K, lower(x.GroupId) AS G, g.DisplayName AS GroupName,
                                COALESCE((SELECT group_concat(v, ';') FROM (SELECT lower(trim(j.value)) AS v FROM json_each('["' || replace(COALESCE(x.DisabledPlans, ''), ';', '","') || '"]') j WHERE trim(j.value) <> '' ORDER BY 1)), '') AS Dp,
                                (SELECT COUNT(*) FROM json_each('["' || replace(COALESCE(x.DisabledPlans, ''), ';', '","') || '"]') j WHERE trim(j.value) <> '') AS NOff
                         FROM Entra_LicensingGroupLicense_Current x LEFT JOIN Entra_LicensingGroup_Current g ON g.GroupId = x.GroupId COLLATE NOCASE),
     pd AS MATERIALIZED (SELECT K, COUNT(DISTINCT G) AS Groups, COUNT(DISTINCT Dp) AS Variants,
                                group_concat(COALESCE(GroupName, G) || ' (' || CASE WHEN NOff = 0 THEN 'all plans on' WHEN NOff = 1 THEN '1 plan off' ELSE NOff || ' plans off' END || ')', '; ') AS Who
                         FROM gp GROUP BY K HAVING COUNT(DISTINCT Dp) > 1),
     gd AS MATERIALIZED (SELECT p.GroupId AS GroupId, p.GroupName AS GroupName, p.SkuId AS SkuId, p.SkuPartNumber AS SkuPartNumber, COUNT(*) AS N,
                                group_concat(COALESCE(p.ServicePlanName, p.ServicePlanId), ', ') AS Plans
                         FROM Licence_GroupPlan p GROUP BY p.GroupId, p.SkuId, p.GroupName, p.SkuPartNumber)
SELECT 'licences' AS Pack, 'shortfall' AS Rule, rl.Priority AS Priority, 'Licence' AS ObjectType, d.SkuPartNumber AS ObjectKey, COALESCE((SELECT CASE WHEN pm.ProductName <> d.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || d.SkuPartNumber || ')' ELSE d.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(d.SkuPartNumber))), d.SkuPartNumber) AS ObjectName,
       'Demand ' || printf('%,d', d.Demand) || ' against ' || printf('%,d', COALESCE(d.EnabledUnits, 0)) || CASE WHEN COALESCE(d.EnabledUnits, 0) = 1 THEN ' purchased unit' ELSE ' purchased units' END || ': ' || printf('%,d', d.Shortfall) || ' short' AS Detail,
       'Buy ' || printf('%,d', d.Shortfall) || CASE WHEN d.Shortfall = 1 THEN ' more unit' ELSE ' more units' END || ' or take the licence from people who do not need it.' AS WhatToDo
FROM Licence_Demand d JOIN rl ON rl.Rule = 'shortfall' WHERE d.Shortfall > 0
UNION ALL
SELECT 'licences', 'runway', rl.Priority, 'Licence', w.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> w.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || w.SkuPartNumber || ')' ELSE w.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(w.SkuPartNumber))), w.SkuPartNumber),
       CASE WHEN w.WeeksOfRunway = 0 THEN 'No seat is free now' ELSE printf('%.1f', w.WeeksOfRunway) || ' weeks of runway, out around ' || w.RunOutDate END
         || '; ' || printf('%.1f', w.ConsumedPerWeek) || ' more seats consumed per week (' || printf('%,d', w.Loads) || CASE WHEN w.Loads = 1 THEN ' load' ELSE ' loads' END || ' over ' || w.HistoryDays || ' days)',
       CASE WHEN w.WeeksOfRunway = 0 THEN 'Plan the purchase now: the pool is used up and consumption is rising.'
            ELSE 'Plan the purchase before ' || w.RunOutDate || '.' END
FROM Licence_Runway w CROSS JOIN cfg JOIN rl ON rl.Rule = 'runway'
WHERE w.WeeksOfRunway IS NOT NULL AND w.WeeksOfRunway <= cfg.WarnWeeks
UNION ALL
SELECT 'licences', 'nearly-full', rl.Priority, 'Licence', p.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> p.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || p.SkuPartNumber || ')' ELSE p.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(p.SkuPartNumber))), p.SkuPartNumber),
       printf('%,d', p.ConsumedUnits) || ' of ' || printf('%,d', p.EnabledUnits) || ' units consumed, ' || printf('%,d', p.AvailableUnits) || ' left',
       'Check whether the remaining units cover what is coming, and buy more if not.'
FROM Licence_Pool p JOIN rl ON rl.Rule = 'nearly-full'
WHERE p.EnabledUnits > 0 AND p.ConsumedUnits < p.EnabledUnits AND 100.0 * p.ConsumedUnits >= 95.0 * p.EnabledUnits
UNION ALL
SELECT 'licences', 'assignment-errors', rl.Priority, 'Licence', COALESCE(p.SkuPartNumber, et.SkuKey), COALESCE((SELECT CASE WHEN pm.ProductName <> COALESCE(p.SkuPartNumber, et.SkuKey) COLLATE NOCASE THEN pm.ProductName || ' (' || COALESCE(p.SkuPartNumber, et.SkuKey) || ')' ELSE COALESCE(p.SkuPartNumber, et.SkuKey) END FROM pm WHERE pm.PartKey = lower(trim(COALESCE(p.SkuPartNumber, et.SkuKey)))), COALESCE(p.SkuPartNumber, et.SkuKey)),
       printf('%,d', et.Total) || CASE WHEN et.Total = 1 THEN ' assignment' ELSE ' assignments' END || ' in error, mostly ' || (SELECT e.Error FROM er e WHERE e.SkuKey = et.SkuKey ORDER BY e.N DESC, e.Error LIMIT 1),
       COALESCE((SELECT h.Fix FROM Licence_ErrorHelp h WHERE h.Error = (SELECT e.Error FROM er e WHERE e.SkuKey = et.SkuKey ORDER BY e.N DESC, e.Error LIMIT 1)),
                'Read the assignment error against each user.')
FROM et JOIN rl ON rl.Rule = 'assignment-errors' LEFT JOIN Licence_Pool p ON lower(p.SkuId) = et.SkuKey
UNION ALL
SELECT 'licences', 'disabled-paid', rl.Priority, 'Licence', rc.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> rc.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || rc.SkuPartNumber || ')' ELSE rc.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(rc.SkuPartNumber))), rc.SkuPartNumber),
       printf('%,d', rc.N) || CASE WHEN rc.N = 1 THEN ' disabled account with no mailbox on record still holds' ELSE ' disabled accounts with no mailbox on record still hold' END || ' this paid licence',
       'Checked in the data: the Exchange mailbox list has no mailbox for the account, so nothing is lost. Remove the licence, or remove the account from the group that gives it.'
FROM rc JOIN rl ON rl.Rule = 'disabled-paid' JOIN Licence_Class c ON lower(c.SkuId) = lower(rc.SkuId) AND c.Class = 'Paid'
WHERE rc.Reason = 'Disabled account' AND rc.SkuPartNumber IS NOT NULL
UNION ALL
SELECT 'licences', 'disabled-check', rl.Priority, 'Licence', rc.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> rc.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || rc.SkuPartNumber || ')' ELSE rc.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(rc.SkuPartNumber))), rc.SkuPartNumber),
       printf('%,d', rc.N) || CASE WHEN rc.N = 1 THEN ' disabled account holds' ELSE ' disabled accounts hold' END || ' this paid licence and have a mailbox with data, or could not be checked'
         || COALESCE('; possible ' || printf('%,d', CAST(ROUND(rc.CheckMoney) AS INTEGER)) || ' ' || rc.Currency || ' per year after checking, not counted as saved', ''),
       'Check first, then decide: read what breaks and what to check before in the reclaim list. Removing the licence can destroy the mailbox or stop a shared mailbox.'
FROM rc JOIN rl ON rl.Rule = 'disabled-check' JOIN Licence_Class c ON lower(c.SkuId) = lower(rc.SkuId) AND c.Class = 'Paid'
WHERE rc.Reason = 'Check first' AND rc.SkuPartNumber IS NOT NULL
UNION ALL
SELECT 'licences', 'resource-licence', rl.Priority, 'Licence', rc.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> rc.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || rc.SkuPartNumber || ')' ELSE rc.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(rc.SkuPartNumber))), rc.SkuPartNumber),
       printf('%,d', rc.N) || CASE WHEN rc.N = 1 THEN ' room or equipment account holds' ELSE ' room or equipment accounts hold' END || ' this licence (' || printf('%,d', rc.EnabledN) || ' enabled, ' || printf('%,d', rc.N - rc.EnabledN) || ' disabled). Resource accounts are normally disabled, so disabled says nothing here; this is not a reclaim.',
       CASE WHEN EXISTS (SELECT 1 FROM dw WHERE instr(lower(rc.SkuPartNumber), dw.W) > 0)
            THEN 'Confirm the meeting-room devices still need this licence: a meeting-room device licence is expected on a room account.'
            ELSE 'Confirm the room or equipment needs this licence: a plain room mailbox needs none, so a full user licence here is worth a look. Never reclaim on the disabled state alone.' END
FROM rc JOIN rl ON rl.Rule = 'resource-licence'
WHERE rc.Reason = 'Attention' AND rc.SkuPartNumber IS NOT NULL
UNION ALL
SELECT 'licences', 'protection-review', rl.Priority, 'DoNotDelete', dn.Kind || ':' || dn.Value, dn.Value,
       'Do-not-delete row for ' || dn.Value || ' (scope ' || dn.Scope || ') is past its review date ' || dn.ReviewOn || ' as of the data''s date; it still protects',
       'Protection is past its review date: decide again, then set a new review date or remove the row.'
FROM dn JOIN rl ON rl.Rule = 'protection-review' WHERE dn.Expired = 1
UNION ALL
SELECT 'licences', 'protection-not-found', rl.Priority, 'DoNotDelete', dn.Kind || ':' || dn.Value, dn.Value,
       'Do-not-delete row for ' || dn.Value || ' matches no account in the directory',
       'Check first that the account is really gone (the users list is collected and the value is spelled as the directory has it), then remove this row from the list.'
FROM dn JOIN rl ON rl.Rule = 'protection-not-found' WHERE dn.Status = 'Not found'
UNION ALL
SELECT 'licences', 'protection-entity', rl.Priority, CASE WHEN dn.Matches = 1 THEN 'User' ELSE 'DoNotDelete' END,
       CASE WHEN dn.Matches = 1 THEN lower((SELECT u.Id FROM Entra_User_Current u WHERE u.UserPrincipalName = dn.MatchedUserPrincipalName COLLATE NOCASE LIMIT 1)) ELSE dn.Kind || ':' || dn.Value END,
       COALESCE(dn.MatchedName, dn.Value),
       'Exemption was requested by ' || dn.RequestedByEntity || ', the account now belongs to ' || dn.CurrentEntity,
       dn.CurrentEntity || ' should confirm the exemption; if it does not, the row should be removed.'
FROM dn JOIN rl ON rl.Rule = 'protection-entity' WHERE dn.EntityChanged = 1
UNION ALL
SELECT 'licences', 'protection-parked', rl.Priority, 'DoNotDelete', dn.Kind || ':' || dn.Value, dn.Value,
       'Do-not-delete row for ' || dn.Value || ' has stood ' || dn.DaysOnList || ' days with no review date',
       'Give the exemption a review date, or remove it if it is no longer needed.'
FROM dn CROSS JOIN cfg JOIN rl ON rl.Rule = 'protection-parked' WHERE dn.HasReviewDate = 0 AND dn.DaysOnList > cfg.StaleDays
UNION ALL
SELECT 'licences', 'reclaim', rl.Priority, 'Licence', rc.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> rc.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || rc.SkuPartNumber || ')' ELSE rc.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(rc.SkuPartNumber))), rc.SkuPartNumber),
       printf('%,d', rc.N) || CASE WHEN rc.N = 1 THEN ' user holds' ELSE ' users hold' END || ' this licence directly and through a group',
       'Remove the direct assignments: the group already gives the licence.'
FROM rc CROSS JOIN cfg JOIN rl ON rl.Rule = 'reclaim'
WHERE rc.Reason = 'Direct and group' AND rc.SkuPartNumber IS NOT NULL AND rc.N > cfg.ReclaimCount
UNION ALL
SELECT 'licences', 'drift', rl.Priority, 'Licence', dr.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> dr.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || dr.SkuPartNumber || ')' ELSE dr.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(dr.SkuPartNumber))), dr.SkuPartNumber),
       printf('%,d', dr.Missing) || CASE WHEN dr.Missing = 1 THEN ' user misses' ELSE ' users miss' END || ' it and ' || printf('%,d', dr.Extra) || CASE WHEN dr.Extra = 1 THEN ' user holds' ELSE ' users hold' END || ' it although the baseline does not expect it',
       'Compare with the baseline and check each difference with the person''s manager or the owner of the licence, then assign the missing licences and remove the extra ones, or correct the baseline.'
FROM dr JOIN rl ON rl.Rule = 'drift'
UNION ALL
SELECT 'licences', 'family-overlap', rl.Priority, 'Family', fo.Family, fo.Family,
       printf('%,d', fo.Users) || CASE WHEN fo.Users = 1 THEN ' user holds' ELSE ' users hold' END || ' more than one licence of this family, ' || printf('%,d', fo.Seats) || CASE WHEN fo.Seats = 1 THEN ' duplicate seat' ELSE ' duplicate seats' END
         || COALESCE(', ' || fc.Money || ' per year', ''),
       'Take back the duplicate seat and keep the licence that covers the other.'
FROM fo JOIN rl ON rl.Rule = 'family-overlap' LEFT JOIN fc ON fc.Family = fo.Family
UNION ALL
SELECT 'licences', 'group-errors', rl.Priority, 'Group', g.GroupId, g.DisplayName,
       printf('%,d', ge.N) || CASE WHEN ge.N = 1 THEN ' member assignment' ELSE ' member assignments' END || ' in error, processing state ' || COALESCE(g.LicenseProcessingState, 'unknown'),
       'Open the group in the admin centre, fix the cause named in the assignment errors and reprocess it.'
FROM ge JOIN rl ON rl.Rule = 'group-errors' JOIN Entra_LicensingGroup_Current g ON lower(g.GroupId) = ge.GroupKey
UNION ALL
SELECT 'licences', 'new-licence', rl.Priority, 'Licence', r.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> r.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || r.SkuPartNumber || ')' ELSE r.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(r.SkuPartNumber))), r.SkuPartNumber),
       'New in the newest load of graph-licenses: ' || printf('%,d', COALESCE(r.EnabledUnits, 0)) || ' purchased, ' || printf('%,d', COALESCE(r.ConsumedUnits, 0)) || ' consumed; '
         || CASE WHEN r.GroupsAssigning = 0 THEN 'no licensing group gives it' ELSE printf('%,d', r.GroupsAssigning) || CASE WHEN r.GroupsAssigning = 1 THEN ' licensing group gives' ELSE ' licensing groups give' END || ' it' END,
       CASE WHEN r.GroupsAssigning = 0 THEN 'Decide how it is to be given: create a licensing group for it, or record that it is assigned directly.'
            ELSE 'Check that the groups that give it are the ones you meant.' END
FROM rcn r JOIN rl ON rl.Rule = 'new-licence' WHERE r.AppearedInLatestLoad = 1 AND r.SkuPartNumber IS NOT NULL
UNION ALL
SELECT 'licences', 'new-licence-no-group', rl.Priority, 'Licence', r.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> r.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || r.SkuPartNumber || ')' ELSE r.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(r.SkuPartNumber))), r.SkuPartNumber),
       'First seen within the last ' || CAST((SELECT Value FROM Licence_Setting WHERE Setting = 'NewDays') AS INTEGER) || ' days and no licensing group gives it; ' || printf('%,d', COALESCE(r.ConsumedUnits, 0)) || ' of ' || printf('%,d', COALESCE(r.EnabledUnits, 0)) || ' units consumed',
       'Decide how it is to be given: create a licensing group for it, or record that it is assigned directly.'
FROM rcn r JOIN rl ON rl.Rule = 'new-licence-no-group'
WHERE r.IsNew = 1 AND r.GroupsAssigning = 0 AND r.SkuPartNumber IS NOT NULL
  AND NOT (r.AppearedInLatestLoad = 1 AND EXISTS (SELECT 1 FROM rl x WHERE x.Rule = 'new-licence'))
UNION ALL
SELECT 'licences', 'group-direct', rl.Priority, 'Licence', r.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> r.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || r.SkuPartNumber || ')' ELSE r.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(r.SkuPartNumber))), r.SkuPartNumber),
       printf('%,d', (r.DirectOnly + r.DirectAndGroup)) || CASE WHEN (r.DirectOnly + r.DirectAndGroup) = 1 THEN ' direct assignment' ELSE ' direct assignments' END || ' on a licence that licensing groups give (' || printf('%,d', r.DirectAndGroup) || ' of them also through a group); ' || printf('%,d', r.UsersViaGroup) || ' through a group only',
       'Remove the direct assignments: the ones that also come through a group free no unit, the others need the person added to the licensing group first.'
FROM rcn r JOIN rl ON rl.Rule = 'group-direct' WHERE r.AssignmentModel = 'Group only' AND r.DirectOnly + r.DirectAndGroup > 0 AND r.SkuPartNumber IS NOT NULL
UNION ALL
SELECT 'licences', 'group-members-unlicensed', rl.Priority, 'Licence', r.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> r.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || r.SkuPartNumber || ')' ELSE r.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(r.SkuPartNumber))), r.SkuPartNumber),
       printf('%,d', r.MembersWithoutLicence) || CASE WHEN r.MembersWithoutLicence = 1 THEN ' member of the licensing groups holds' ELSE ' members of the licensing groups hold' END || ' no unit (' || printf('%,d', r.MembersInError) || ' with a failed assignment' || COALESCE(', mostly ' || r.MemberErrorTop, '') || ', ' || printf('%,d', r.MembersNoAssignment) || ' with no assignment yet); '
         || printf('%,d', r.ConsumedUnits) || ' of ' || printf('%,d', COALESCE(r.EnabledUnits, 0)) || ' units consumed'
         || CASE WHEN r.PoolEmpty = 1 THEN '. The pool is empty: Entra ID removes the licence from no one, the people who hold it keep it, new group members get none and their assignment sits in an error state' ELSE '' END,
       CASE WHEN r.PoolEmpty = 1 THEN 'Buy units or take the licence from people who do not need it (the reclaim list), then reprocess the group; until then the new members wait and nobody else loses a licence.'
            ELSE 'Open the group in the admin centre, read the cause in the assignment errors and reprocess it.' END
FROM rcn r JOIN rl ON rl.Rule = 'group-members-unlicensed' WHERE r.MembersWithoutLicence > 0 AND r.SkuPartNumber IS NOT NULL
UNION ALL
SELECT 'licences', 'group-not-member', rl.Priority, 'Licence', r.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> r.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || r.SkuPartNumber || ')' ELSE r.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(r.SkuPartNumber))), r.SkuPartNumber),
       printf('%,d', r.LicensedNotMember) || CASE WHEN r.LicensedNotMember = 1 THEN ' holder gets' ELSE ' holders get' END || ' this licence through a licensing group they are not a member of now',
       'Microsoft removes the assignment some time after a user leaves the group: look again after the next load; if it stays, reprocess the group or check that the member list and the user licences are loaded close together.'
FROM rcn r CROSS JOIN cfg JOIN rl ON rl.Rule = 'group-not-member' WHERE r.LicensedNotMember > cfg.Tol AND r.SkuPartNumber IS NOT NULL
UNION ALL
SELECT 'licences', 'unexplained', rl.Priority, 'Licence', r.SkuPartNumber, COALESCE((SELECT CASE WHEN pm.ProductName <> r.SkuPartNumber COLLATE NOCASE THEN pm.ProductName || ' (' || r.SkuPartNumber || ')' ELSE r.SkuPartNumber END FROM pm WHERE pm.PartKey = lower(trim(r.SkuPartNumber))), r.SkuPartNumber),
       'Unexplained ' || CASE WHEN r.Unexplained > 0 THEN '+' ELSE '' END || printf('%,d', r.Unexplained) || ': ' || printf('%,d', COALESCE(r.ConsumedUnits, 0)) || ' units consumed, ' || printf('%,d', r.Explained) || CASE WHEN r.Explained = 1 THEN ' holder' ELSE ' holders' END || ' found in the assignments',
       CASE WHEN r.Unexplained > 0 THEN 'Find the units that no assignment shows: users missing from the feed, or loads taken at different times; run graph-user-licenses and graph-licenses again.'
            ELSE 'More people hold the licence than units are counted: the loads were taken at different times, or assignments were added since the pool was read.' END
FROM rcn r CROSS JOIN cfg JOIN rl ON rl.Rule = 'unexplained' WHERE ABS(r.Unexplained) > cfg.Tol AND r.SkuPartNumber IS NOT NULL
UNION ALL
SELECT 'licences', 'group-plans-differ', rl.Priority, 'Licence', COALESCE(p.skuPartNumber, pd.K), COALESCE((SELECT CASE WHEN pm.ProductName <> COALESCE(p.skuPartNumber, pd.K) COLLATE NOCASE THEN pm.ProductName || ' (' || COALESCE(p.skuPartNumber, pd.K) || ')' ELSE COALESCE(p.skuPartNumber, pd.K) END FROM pm WHERE pm.PartKey = lower(trim(COALESCE(p.skuPartNumber, pd.K)))), COALESCE(p.skuPartNumber, pd.K)),
       printf('%,d', pd.Groups) || ' licensing groups give this licence with ' || printf('%,d', pd.Variants) || ' different sets of service plans switched off: ' || pd.Who,
       'Check that the difference is meant: people in the group with more plans off get less than the others who hold the same licence.'
FROM pd JOIN rl ON rl.Rule = 'group-plans-differ' LEFT JOIN Licence_Pool p ON lower(p.SkuId) = pd.K
UNION ALL
SELECT 'licences', 'group-plans-disabled', rl.Priority, 'Group', gd.GroupId, gd.GroupName,
       'Gives ' || COALESCE((SELECT CASE WHEN pm.ProductName <> COALESCE(gd.SkuPartNumber, gd.SkuId) COLLATE NOCASE THEN pm.ProductName || ' (' || COALESCE(gd.SkuPartNumber, gd.SkuId) || ')' ELSE COALESCE(gd.SkuPartNumber, gd.SkuId) END FROM pm WHERE pm.PartKey = lower(trim(COALESCE(gd.SkuPartNumber, gd.SkuId)))), COALESCE(gd.SkuPartNumber, gd.SkuId)) || ' with ' || printf('%,d', gd.N) || CASE WHEN gd.N = 1 THEN ' service plan' ELSE ' service plans' END || ' switched off: ' || gd.Plans,
       'Confirm that switching these plans off is meant; the members hold the licence without them.'
FROM gd JOIN rl ON rl.Rule = 'group-plans-disabled'
UNION ALL
SELECT 'licences', 'group-gives-nothing', rl.Priority, 'Group', g.GroupId, g.DisplayName,
       'Listed as a licensing group but assigns no licence; ' || (SELECT printf('%,d', COUNT(DISTINCT lower(MemberId))) || CASE WHEN COUNT(DISTINCT lower(MemberId)) = 1 THEN ' user member' ELSE ' user members' END FROM Entra_LicensingGroupMember_Current m WHERE m.GroupId = g.GroupId COLLATE NOCASE AND m.ODataType = '#microsoft.graph.user'),
       'Assign the licence to the group, or take the group off the list of licensing groups.'
FROM Entra_LicensingGroup_Current g JOIN rl ON rl.Rule = 'group-gives-nothing'
WHERE NOT EXISTS (SELECT 1 FROM Entra_LicensingGroupLicense_Current x WHERE lower(x.GroupId) = lower(g.GroupId));

-- Licence_Action with the entity of what the finding is about, so that a report can slice the list by entity without joining the dimension itself. The rows are exactly those of Licence_Action
-- (every column of it first, in its order), then:
--   EntityScope       'Account' when the finding is about one account (ObjectType 'User'), else 'Tenant-wide (a licence, group or list entry)': a licence, a group, a family or a do-not-delete row belongs to
--                     the tenant, not to one entity, and is never given an entity by guessing
--   Entity            for an account: its entity in Mgg_ObjectEntity (the entity dimension, docs\entity-dimension.md), else the dimension's label for no entity ('6 Unmapped' or '7 Unknown', and '7 Unknown' when the
--                     account is not in the dimension or it is not installed); for a tenant-wide row the fixed label 'Tenant-wide'. Never NULL.
--   EntityGroup       the entity's group from Setup_Entity for an account ('(no group)' when it has none), 'Tenant-wide' for the others. Never NULL.
--   RuleTitle         the plain-words title of the rule (Licence_Rule.Title); the code when a rule has none
--   EntityConfidence  the dimension's Confidence ('1 Set explicitly' .. '7 Unknown') for an account, 'Not applicable' for the others. Never NULL.
--   EntityGroupLabel  (last column) the entity's group for an account; '(no group)' for an entity with none; for an account with no entity the same words as Entity ('6 Unmapped', '7 Unknown'); 'Tenant-wide' for the others. Never NULL.
DROP VIEW IF EXISTS Licence_ActionEntity;
CREATE VIEW Licence_ActionEntity AS
SELECT a.Pack AS Pack, a.Rule AS Rule, a.Priority AS Priority, a.ObjectType AS ObjectType, a.ObjectKey AS ObjectKey, a.ObjectName AS ObjectName, a.Detail AS Detail, a.WhatToDo AS WhatToDo,
       CASE WHEN a.ObjectType = 'User' THEN COALESCE(en.Entity, en.Confidence, '7 Unknown') ELSE 'Tenant-wide' END AS Entity,
       CASE WHEN a.ObjectType = 'User' THEN COALESCE(en.EntityGroup, '(no group)') ELSE 'Tenant-wide' END AS EntityGroup,
       CASE WHEN a.ObjectType = 'User' THEN COALESCE(en.Confidence, '7 Unknown') ELSE 'Not applicable' END AS EntityConfidence,
       CASE WHEN a.ObjectType = 'User' THEN 'Account' ELSE 'Tenant-wide (a licence, group or list entry)' END AS EntityScope,
       COALESCE((SELECT t.Title FROM Licence_Rule t WHERE t.Rule = a.Rule), a.Rule) AS RuleTitle,
       CASE WHEN a.ObjectType = 'User' THEN COALESCE(en.EntityGroup, CASE WHEN en.Entity IS NOT NULL THEN '(no group)' ELSE COALESCE(en.Confidence, '7 Unknown') END) ELSE 'Tenant-wide' END AS EntityGroupLabel, a.ObjectTypeName AS ObjectTypeName
FROM Licence_Action a
LEFT JOIN Mgg_ObjectEntity en ON a.ObjectType = 'User' AND en.ObjectType = 'User' AND en.ObjectKey = lower(a.ObjectKey);

-- One row per person (exactly one per UserId) who appears in any licences view: every user that holds a licence (Entra_UserLicense, so every holder, error, reclaim row and seat), held one in the previous load
-- (Licence_UserChange), is a direct user member of a listed licensing group, is matched by a do-not-delete row or shows in the baseline drift (Licence_Drift), even when the users feed does not have the user. Display names are not unique in a tenant, so a report that lists people uses this row, not the name:
--   UserId           the lower-cased object id, the key the other licences views and Mgg_ObjectEntity use (join on lower(UserId))
--   DisplayName, UserPrincipalName, UserType   from the users feed; the user name falls back to the one on the assignment; empty when the user record is not found
--   PersonLabel      DisplayName and the user name in brackets, unique and readable ('Alex Example (alex@contoso.com)'); the user name alone when there is no display name; the id when the user record is not found and no user name is known
--   AccountState     'Enabled', 'Disabled' or 'User record not found' (the users feed has no such id: deleted, or the feed has not run)
--   Entity, EntityGroup, EntityConfidence   from Mgg_ObjectEntity (the entity dimension) when it is installed and knows the user; EntityLabel never empty: the entity, else '6 Unmapped' or '7 Unknown' as the dimension says, else '7 Unknown'; EntityGroupLabel likewise for the group: the group, '(no group)', else the same words as EntityLabel
--   At the end (a flat export of people shows the sign-in as a FACT and the activity as the DECISION basis; the sign-in date decides nothing, and this view's name ends in Person, the marker of a look-up and export view, tests\Test-SignInGuard.ps1):
--   LastSignInInteractive, LastSignInNonInteractive, LastSignInSuccessful  the three sign-in times of the directory (text, UTC), each as landed and NOT combined; empty when the feed has no row or no value. A FACT, not a sign of activity.
--   SignInDataCollected  1 when the sign-in feed has landed anything (the empty dates then say nothing: it is NOT never signed in)
--   LastActivityUtc, LastActivityService, ActivityState   from Licence_Activity (service activity: reports and mailbox statistics, never a sign-in). NULL for a user record that is not found, and when the usage reports hide the names (Licence_ActivityStatus.Note says so).
DROP VIEW IF EXISTS Licence_Person;
CREATE VIEW Licence_Person AS
WITH ids AS MATERIALIZED (SELECT lower(UserId) AS K FROM Entra_UserLicense_Current WHERE UserId IS NOT NULL AND UserId <> ''
                          UNION SELECT lower(MemberId) FROM Entra_LicensingGroupMember_Current WHERE ODataType = '#microsoft.graph.user' AND MemberId IS NOT NULL AND MemberId <> ''
                          UNION SELECT lower(MatchedId) FROM Licence_DoNotDelete WHERE MatchedId IS NOT NULL
                          UNION SELECT lower(UserId) FROM Licence_UserChange WHERE UserId IS NOT NULL
                          UNION SELECT lower(UserId) FROM Licence_Drift WHERE UserId IS NOT NULL),
     up AS MATERIALIZED (SELECT lower(UserId) AS K, MIN(UserPrincipalName) AS Upn FROM Entra_UserLicense_Current GROUP BY lower(UserId)),
     en AS MATERIALIZED (SELECT ObjectKey AS K, MIN(Entity) AS Entity, MIN(EntityGroup) AS EntityGroup, MIN(Confidence) AS Confidence FROM Mgg_ObjectEntity WHERE ObjectType = 'User' GROUP BY ObjectKey),
     sg AS MATERIALIZED (SELECT K, LastSignInInteractive, LastSignInNonInteractive, LastSignInSuccessful
                         FROM (SELECT lower(UserId) AS K, substr(LastSignInDateTime, 1, 19) AS LastSignInInteractive, substr(LastNonInteractiveSignInDateTime, 1, 19) AS LastSignInNonInteractive,
                                      substr(LastSuccessfulSignInDateTime, 1, 19) AS LastSignInSuccessful, ROW_NUMBER() OVER (PARTITION BY lower(UserId)) AS Rn
                               FROM Entra_UserSignInActivity_Current) WHERE Rn = 1),
     sf AS MATERIALIZED (SELECT CASE WHEN EXISTS (SELECT 1 FROM Entra_UserSignInActivity_Current) THEN 1 ELSE 0 END AS HasFeed),
     ac AS MATERIALIZED (SELECT ObjectKey, LastActivityUtc, LastActivityService, ActivityState FROM Licence_Activity)
SELECT
    ids.K AS UserId, us.DisplayName AS DisplayName, COALESCE(us.UserPrincipalName, up.Upn) AS UserPrincipalName,
    CASE WHEN NULLIF(us.DisplayName, '') IS NOT NULL AND COALESCE(us.UserPrincipalName, up.Upn) IS NOT NULL THEN us.DisplayName || ' (' || COALESCE(us.UserPrincipalName, up.Upn) || ')'
         WHEN NULLIF(us.DisplayName, '') IS NOT NULL THEN us.DisplayName
         ELSE COALESCE(us.UserPrincipalName, up.Upn, ids.K) END AS PersonLabel,
    CASE WHEN us.Id IS NULL THEN 'User record not found' WHEN us.AccountEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Enabled' END AS AccountState,
    us.UserType AS UserType,
    en.Entity AS Entity, en.EntityGroup AS EntityGroup, COALESCE(en.Entity, en.Confidence, '7 Unknown') AS EntityLabel, en.Confidence AS EntityConfidence,
    COALESCE(en.EntityGroup, CASE WHEN en.Entity IS NOT NULL THEN '(no group)' ELSE COALESCE(en.Confidence, '7 Unknown') END) AS EntityGroupLabel,
    sg.LastSignInInteractive, sg.LastSignInNonInteractive, sg.LastSignInSuccessful, sf.HasFeed AS SignInDataCollected,
    ac.LastActivityUtc AS LastActivityUtc, ac.LastActivityService AS LastActivityService, ac.ActivityState AS ActivityState
FROM ids
LEFT JOIN Entra_User_Current us ON us.Id = ids.K COLLATE NOCASE
LEFT JOIN up ON up.K = ids.K
LEFT JOIN en ON en.K = ids.K
LEFT JOIN sg ON sg.K = ids.K
LEFT JOIN ac ON ac.ObjectKey = ids.K
CROSS JOIN sf;

-- The findings of Licence_ActionAll that cannot be judged (State Unknown in Mgg_FindingState): disabled-check for a licence whose every disabled holder is state 6, 'Not checked against
-- mailboxes' (the mailbox feed has landed nothing for them, or the size, archive or hold is not landed). Licence_Action leaves them out; they are not an action until the data is there.
-- Kept (kept.txt) so that Licence_Action does not read Licence_Reclaim again.
DROP VIEW IF EXISTS Licence_ActionUnknown;
CREATE VIEW Licence_ActionUnknown AS
SELECT 'disabled-check' AS Rule, 'Licence' AS ObjectType, SkuPartNumber AS ObjectKey
FROM Licence_Reclaim
WHERE Decision = '2 Check first' AND SkuPartNumber IS NOT NULL
GROUP BY SkuId, SkuPartNumber
HAVING SUM(CASE WHEN Reason LIKE '6 %' THEN 0 ELSE 1 END) = 0;
-- ===== Status and verdict (docs\reports.md, "Status and verdict views"; docs\field-guide\report-licences.md) =====
-- The sentences a front end shows, said once here so that a report, a dashboard, a notification and an assistant say the same thing word for word. A front end maps State to its own colour and
-- shows the Sentence as it is; it never composes or recomputes one. Every threshold is a setting with a default (Licence_Setting). State is one of the keywords good, warn, crit, neutral.
-- Whole-tenant figures: no filter context exists in a view, so these views do not follow a dashboard filter. Plural pattern used throughout: CASE WHEN n = 1 THEN 'one' ELSE 'many' END; thousands separator printf('%,d').

-- One row per verdict of the pack. Columns: Pack, Verdict (stable key), Sentence, State, Ord, then the figures the sentence was composed from (NULL for the verdicts they do not belong to):
--   runway            A licence that is FULL now (IsFull of Licence_Projection) is the most urgent case whatever its dates, so the full ones lead: one: '{p} is full now: 50 of 50 units consumed, and groups ask for 63.'; several: '{n} licences are full now: A, B and C.'
--                     (the three most over-demanded, demand minus purchased, then name; 'and {k} more' beyond three). Then, when a licence that is not full has a run-out date, a second sentence: 'Next: {p} runs out {weekday day month year}, {w} weeks away at
--                     the current growth. To last three more months: buy {units} units, which cost {cost} {currency} per year. Taking back the {s} certain seats first gains {g} days.' (the licence's own RunwaySentence). Without a full licence the verdict is that sentence
--                     with 'first': '{p} runs out first: ...'. The earliest RunOutDate decides (the product first in alphabetical order when several share it). The words 'three more months' belong to the 3M columns (13 weeks).
--                     No full licence and no run-out date: 'No licence has a run-out date. The per-licence list says why.' (neutral). State: crit when any licence is full, else that licence's RunwayStateKey.
--                     Figures: Product, RunOutDate, WeeksToRunOut, UnitsToBuy3M (units), Cost3M (the YEARLY price of those units, Licence_Projection.Cost3M: money per year, not the money of three months), Currency, CertainSeats, DaysGainedByReclaim of the licence named after 'runs out' (NULL when none), FullLicences = how many are full now.
--   group-licensing   MembersWithoutLicence, LicensedNotMember, Unexplained (sums over Licence_Reconcile) and LicencesWithRemainder (licences whose Unexplained is not 0: a plus and a minus never cancel into 'all fine').
--                     The two first are PAIRS (a person and a licence), summed per licence: a person missing two licences counts twice, and the sentence says what they are. Distinct people would need the member rows of every licence
--                     (the heavy part of Licence_Reconcile), so they are not offered. 'No mismatch found between group membership and licences.' (good) when all four are 0 (direct-only holders are not part of the check, so it does not say 'equals'),
--                     else warn 'Group membership and licences do not match: {a} group memberships without the licence the group gives, {b} licences held through a group the holder is not in, {x} units unexplained.'
DROP VIEW IF EXISTS Licence_Verdict;
CREATE VIEW Licence_Verdict AS
WITH fl AS MATERIALIZED (SELECT ProductName, RunwaySentence, COALESCE(DemandUnits, 0) - COALESCE(PurchasedUnits, 0) AS Over,
                                ROW_NUMBER() OVER (ORDER BY COALESCE(DemandUnits, 0) - COALESCE(PurchasedUnits, 0) DESC, ProductName, SkuPartNumber) AS Rn, COUNT(*) OVER () AS N
                         FROM Licence_Projection WHERE IsFull = 1),
     fs AS MATERIALIZED (SELECT MAX(N) AS N, MAX(CASE WHEN Rn = 1 THEN ProductName END) AS P1, MAX(CASE WHEN Rn = 2 THEN ProductName END) AS P2, MAX(CASE WHEN Rn = 3 THEN ProductName END) AS P3,
                                MAX(CASE WHEN Rn = 1 THEN RunwaySentence END) AS S1 FROM fl),
     ru AS MATERIALIZED (SELECT * FROM Licence_Projection WHERE RunOutDate IS NOT NULL AND IsFull = 0 ORDER BY RunOutDate, ProductName, SkuPartNumber LIMIT 1),
     gr AS MATERIALIZED (SELECT COALESCE(SUM(MembersWithoutLicence), 0) AS A, COALESCE(SUM(LicensedNotMember), 0) AS B, COALESCE(SUM(Unexplained), 0) AS X,
                                COALESCE(SUM(CASE WHEN Unexplained <> 0 THEN 1 ELSE 0 END), 0) AS N FROM Licence_Reconcile),
     -- round 17: a verdict that rests on a feed with no completed load says so and has no figure (L the licence list, G the licensing groups, U the seats of the users)
     fm AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN p.Feed = 'graph-licenses' THEN p.Collected = 'none' END), 1) AS L, COALESCE(MAX(CASE WHEN p.Feed = 'graph-licensing-groups' THEN p.Collected = 'none' END), 1) AS G, COALESCE(MAX(CASE WHEN p.Feed = 'graph-user-licenses' THEN p.Collected = 'none' END), 1) AS U,
                                MAX(CASE WHEN p.Feed = 'graph-licenses' THEN COALESCE(w.Title, p.Feed) END) AS TL,
                                group_concat(CASE WHEN p.Collected = 'none' AND p.Feed IN ('graph-licenses', 'graph-licensing-groups', 'graph-user-licenses') THEN COALESCE(w.Title, p.Feed) END, '; ') AS Names
                         FROM Mgg_PackFreshness p LEFT JOIN Mgg_FeedWord w ON w.Feed = p.Feed WHERE p.Pack = 'licences' AND p.Feed IS NOT NULL)
SELECT 'licences' AS Pack, 'runway' AS Verdict,
       CASE WHEN fm.L = 1 THEN 'Run-out not collected (' || fm.TL || ' not read)'
            WHEN COALESCE(fs.N, 0) = 0 THEN
                 CASE WHEN ru.SkuId IS NULL THEN 'No licence has a run-out date. The per-licence list says why.'
                      ELSE ru.ProductName || ' runs out first:' || substr(ru.RunwaySentence, length(ru.ProductName || ' runs out:') + 1) END
            ELSE CASE WHEN fs.N = 1 THEN fs.S1
                      ELSE printf('%,d', fs.N) || ' licences are full now: '
                           || CASE WHEN fs.N = 2 THEN fs.P1 || ' and ' || fs.P2
                                   WHEN fs.N = 3 THEN fs.P1 || ', ' || fs.P2 || ' and ' || fs.P3
                                   ELSE fs.P1 || ', ' || fs.P2 || ', ' || fs.P3 || ' and ' || printf('%,d', fs.N - 3) || ' more' END || '.' END
                 || CASE WHEN ru.SkuId IS NOT NULL THEN ' Next: ' || ru.ProductName || ' runs out' || substr(ru.RunwaySentence, length(ru.ProductName || ' runs out:') + 1) ELSE '' END END AS Sentence,
       CASE WHEN COALESCE(fs.N, 0) > 0 THEN 'crit' ELSE COALESCE(ru.RunwayStateKey, 'neutral') END AS State, 1 AS Ord,
       ru.ProductName AS Product, ru.RunOutDate AS RunOutDate, ru.WeeksToRunOut AS WeeksToRunOut, ru.UnitsToBuy3M AS UnitsToBuy3M, ru.Cost3M AS Cost3M, ru.Currency AS Currency,
       ru.CertainSeats AS CertainSeats, ru.DaysGainedByReclaim AS DaysGainedByReclaim,
       NULL AS MembersWithoutLicence, NULL AS LicensedNotMember, NULL AS Unexplained, NULL AS LicencesWithRemainder, CASE WHEN fm.L = 1 THEN NULL ELSE COALESCE(fs.N, 0) END AS FullLicences
FROM (SELECT 1 AS One) AS o LEFT JOIN ru ON 1 LEFT JOIN fs ON 1 CROSS JOIN fm
UNION ALL
SELECT 'licences', 'group-licensing',
       CASE WHEN fm.L = 1 OR fm.G = 1 OR fm.U = 1 THEN 'Group membership and licences not compared (' || fm.Names || ' not read).'
            WHEN gr.A = 0 AND gr.B = 0 AND gr.N = 0 THEN 'No mismatch found between group membership and licences.'
            ELSE 'Group membership and licences do not match: '
                 || printf('%,d', gr.A) || CASE WHEN gr.A = 1 THEN ' group membership' ELSE ' group memberships' END || ' without the licence the group gives, '
                 || printf('%,d', gr.B) || CASE WHEN gr.B = 1 THEN ' licence' ELSE ' licences' END || ' held through a group the holder is not in, '
                 || CASE WHEN gr.X = 0 AND gr.N > 0
                         THEN printf('%,d', gr.N) || CASE WHEN gr.N = 1 THEN ' licence has' ELSE ' licences have' END || ' an unexplained remainder that cancels out in total'
                         ELSE printf('%,d', gr.X) || CASE WHEN ABS(gr.X) = 1 THEN ' unit' ELSE ' units' END || ' unexplained' END
                 || '.' END,
       CASE WHEN fm.L = 1 OR fm.G = 1 OR fm.U = 1 THEN 'neutral' WHEN gr.A = 0 AND gr.B = 0 AND gr.N = 0 THEN 'good' ELSE 'warn' END, 2,
       NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL,
       CASE WHEN fm.L = 1 OR fm.G = 1 OR fm.U = 1 THEN NULL ELSE gr.A END, CASE WHEN fm.L = 1 OR fm.G = 1 OR fm.U = 1 THEN NULL ELSE gr.B END, CASE WHEN fm.L = 1 OR fm.G = 1 OR fm.U = 1 THEN NULL ELSE gr.X END, CASE WHEN fm.L = 1 OR fm.G = 1 OR fm.U = 1 THEN NULL ELSE gr.N END, NULL
FROM gr CROSS JOIN fm;

-- One row per topic of the pack, the list a first page and a navigation read. Columns: Pack, Topic (stable key), Title, Sentence, State, Figure (the number behind the sentence, NULL when none), Unit (a word
-- or the currency, NULL when none), Ord, and the columns that belong to one topic only:
--   Note            runway: 'red inside {RunwayCriticalWeeks} weeks or full, amber inside {RunwayWatchWeeks}' (the numbers are the settings, never typed into a report); reclaim: 'Signals, not proof.' and the reclaim caveat (retention policy holds cannot be seen), so that no front end types them
--                  runway sentence 'Not enough history to project a run-out: {n} licence(s) have fewer than {L} complete loads or less than {D} days of pool history (the most loads of any is {m})' (neutral, no figure) when no pool is full, no licence has a run-out date and every licence that could be projected is 'History too short' (Licence_Projection; L and D are the settings ProjectionMinLoads and ProjectionMinDays)
--                  reclaim sentence adds '; mailbox data not collected, so no seat is counted as certain' while the mailbox feed has no complete load and no mailbox is landed (Licence_Reclaim.MailboxType says 'mailbox data not collected' on those rows, which are never '1 Certain')
--   UnmappedSeats, UnknownSeats   seats-without-entity: the two kinds of seat whose entity is not determined (Licence_Seat.EntityLabel '6 ...' and '7 ...'); the sentence and Figure use their sum
--   NeedDecision    do-not-delete: entries whose Signal is not 'OK'
--   RemainderLicences  unexplained: licences whose Unexplained is not 0
--   RunwayWeeks     runway: the weeks of the earliest run-out among the pools that are not full (Figure is the number of pools full now when any pool is full, and the sentence says '{n} pool(s) full now')
--   NotPriced       unused: unused units of licences of class Paid or Add-on (fewer than UnlimitedUnits purchased) that have no price (not in the money); reclaim: certain seats with no price (not in the money; seats of free and trial licences, or of any class other than Paid and Add-on, need no price and are not counted); the sentence says so: '...; {k} seat(s) without a price not counted'
--   unexplained    the sentence says the units the assignments do not explain and then the gap between consumed units and seat rows (Licence_Cost): '{x} units unexplained; {u} consumed units have no seat row ({money} per year[, {k} units without a price not in the money]),
--                  {e} seat rows are above the consumed units ({money} per year)', or '; the seat rows match the consumed units' when both are 0. The gap is a fact beside the remainder: it never changes State. Columns (the unexplained topic only):
--                  UnitsWithoutSeat, SeatsAboveConsumed (sums over licences of MAX(consumed - seat rows, 0) and MAX(seat rows - consumed, 0): a plus and a minus never cancel), UnitsWithoutSeatPerYear, SeatsAboveConsumedPerYear (their money per year;
--                  NULL when none is priced or the amounts are in more than one currency: the sentence lists one amount each), GapCurrency (the currencies of those amounts), UnpricedUnitsWithoutSeat, UnpricedSeatsAboveConsumed (the units of
--                  licences of class Paid or Add-on with no price: counted in the units, not in the money; free and trial licences are not 'unpriced')
--   KeptSeats, KeptPerYear, KeptCurrency   seats-without-entity, guests-free-trial, direct-or-group: the part of the seats counted that is kept on purpose (Licence_Seat.ReclaimDecision 'Kept': shared mailbox that needs the licence, keep rule, do-not-delete list), its money per year
--                  (NULL when none is priced or more than one currency) and the currency; the sentence names it ('..., {k} of them kept on purpose') when k > 0. The kept seats are inside the total, never beside it.
--   baseline       '{n} people are missing a licence their baseline expects' (distinct people with a Missing row in Licence_Drift; 'Nobody is missing a baseline licence'; 'No baseline is set' (neutral, no figure) when Setup_LicenceBaseline is empty); warn above 0; Figure n;
--                  column ExtraPaidPeople = people who hold a licence the baseline does not expect, free and trial classes left out (Licence_Drift.IsNoise = 0)
-- Topics (Ord): briefing 1, overview 2, actions 3, unused 4, runway 5, subscriptions 6, unexplained 7, assignment-errors 8, reclaim 9, overlap 10, seats-without-entity 11, guests-free-trial 12, direct-or-group 13, baseline 14, changes 15,
--   do-not-delete 16, rules-and-settings 17, data-age 18, people 19.
--   subscriptions  from the state words of Licence_Subscription: '{n} subscription(s) suspended or ended' (crit), else '{n} subscription(s) are in a grace period' (warn), else '{n} trial(s) end within {d} days' (warn, d = SubscriptionWatchDays),
--                  else '{n} subscription(s) have their next lifecycle date within {d} days' (neutral: a healthy subscription renews by itself), else 'No subscription has a lifecycle date within {d} days' (neutral);
--                  'Subscription dates not collected' (neutral, no figure) while graph-subscriptions has no complete load
--   assignment-errors  '{n} assignment error(s) on {p} people': rows of Licence_AssignmentError and its distinct people; warn above 0
--   overlap        '{n} people hold two licences of one family, {amount} {currency} per year': distinct people of Licence_FamilyOverlap, the value is the sum of its YearlyPrice per currency; warn above 0
--   guests-free-trial  '{g} guest seats, {t} trial seats': seats of Licence_Seat with UserType Guest; seats of licences with a trial subscription (Licence_Subscription.IsTrial) or class Trial (your LicenceClass.csv); neutral; Figure g, column TrialSeats = t
--   direct-or-group    '{d} of {s} seats assigned directly ({p}%)': seats with HasDirectPath = 1 of all seats of Licence_Seat, p rounded down; neutral
--   changes        '{n} seat changes since the previous load': rows of Licence_UserChange (the two newest complete loads of graph-user-licenses); 'Seat changes need two loads' without a figure when fewer than two complete loads exist
--   briefing  counts the states of ALL OTHER topics (never itself): '{c} topic(s) need action today, {w} to watch' (c = crit, w = warn; neutral and good do not count); state crit, else warn, else good; Figure c.
--   overview  '{consumed} of {purchased} units consumed ({p}%)' over the licences of Licence_Pool with fewer purchased units than the setting UnlimitedUnits (default 1,000,000: free offers with a nominal million are left out of both numbers);
--             when any was left out the sentence adds '; {k} free offer(s) with unlimited units not counted'; p is rounded down to one decimal; neutral; Figure = consumed; column UnlimitedLicences = k (NULL on the other topics)
--   rules-and-settings  '{n} of {m} rules on, {k} setting(s) changed from default' (Licence_Rule Enabled = 1; k = rows of Licence_Setting and Licence_TextSetting whose Source is not 'Default'); neutral; Figure n; column SettingsChanged = k
--   data-age  from Licence_PackStatus: '{k} of {n} sources not fresh' / 'All {n} sources fresh'; neutral when nothing was collected; Figure k
--   No 'indicators' topic: the licences pack has no input-coverage notion (nothing like App_Coverage), and none is invented.
-- Money is never added across currencies: with two currencies the sentence lists one amount each and Figure is NULL (one currency: Figure is the amount, Unit the currency).
-- unused = Licence_Cost.UnusedPerYear, reclaim = Licence_ReclaimCost.ReclaimPerYear (the Certain decision only: the check-first value is never added), both rounded to whole currency units.
DROP VIEW IF EXISTS Licence_Status;
CREATE VIEW Licence_Status AS
WITH cfg AS MATERIALIZED (SELECT CAST((SELECT Value FROM Licence_Setting WHERE Setting = 'ActionsUrgentPriority') AS INTEGER) AS Urgent,
                                 printf('%g', (SELECT Value FROM Licence_Setting WHERE Setting = 'RunwayCriticalWeeks')) AS Crit,
                                 printf('%g', (SELECT Value FROM Licence_Setting WHERE Setting = 'RunwayWatchWeeks')) AS Watch),
     ac AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN Priority <= (SELECT Urgent FROM cfg) THEN 1 ELSE 0 END), 0) AS P FROM Licence_ActionEntity),
     pc AS MATERIALIZED (SELECT group_concat(C, ', ' ORDER BY C) AS Cur FROM (SELECT DISTINCT Currency AS C FROM Licence_Price WHERE Currency IS NOT NULL AND trim(Currency) <> '')),
     ua AS MATERIALIZED (SELECT Currency AS C, ROUND(SUM(UnusedPerYear)) AS Amt FROM Licence_Cost WHERE Currency IS NOT NULL AND UnusedPerYear IS NOT NULL GROUP BY Currency),
     us AS MATERIALIZED (SELECT COUNT(*) AS Nc, SUM(Amt) AS Tot, COALESCE(SUM(CASE WHEN Amt > 0 THEN 1 ELSE 0 END), 0) AS Pos,
                                group_concat(printf('%,d', CAST(Amt AS INTEGER)) || ' ' || C, ', ' ORDER BY C) AS Txt, group_concat(C, ', ' ORDER BY C) AS Cur FROM ua),
     ra AS MATERIALIZED (SELECT Currency AS C, ROUND(SUM(ReclaimPerYear)) AS Amt FROM Licence_ReclaimCost WHERE Currency IS NOT NULL AND ReclaimPerYear IS NOT NULL GROUP BY Currency),
     rs AS MATERIALIZED (SELECT COUNT(*) AS Nc, SUM(Amt) AS Tot, COALESCE(SUM(CASE WHEN Amt > 0 THEN 1 ELSE 0 END), 0) AS Pos,
                                group_concat(printf('%,d', CAST(Amt AS INTEGER)) || ' ' || C, ', ' ORDER BY C) AS Txt, group_concat(C, ', ' ORDER BY C) AS Cur FROM ra),
     rw AS MATERIALIZED (SELECT Sentence, State, WeeksToRunOut AS W, FullLicences AS F FROM Licence_Verdict WHERE Verdict = 'runway'),
     np AS MATERIALIZED (SELECT (SELECT COALESCE(SUM(UnusedUnits), 0) FROM Licence_Cost WHERE YearlyPrice IS NULL AND UnusedUnits > 0 AND COALESCE(PurchasedUnits, 0) < (SELECT UnlimitedUnits FROM Licence_PoolRule)
                                  AND lower(COALESCE(SkuPartNumber, '')) IN (SELECT lower(SkuPartNumber) FROM Licence_Class WHERE lower(trim(Class)) IN ('paid', 'add-on'))) AS U, (SELECT COALESCE(SUM(NotPriced), 0) FROM Licence_ReclaimCost WHERE lower(COALESCE(SkuPartNumber, '')) IN (SELECT lower(SkuPartNumber) FROM Licence_Class WHERE lower(trim(Class)) IN ('paid', 'add-on'))) AS R),
     -- the runway needs a history: licences whose projection state is 'History too short' (fewer complete loads or days than ProjectionMinLoads / ProjectionMinDays), and whether any licence has a state that rests on enough history
     hs AS MATERIALIZED (SELECT (SELECT COUNT(*) FROM Licence_Projection WHERE ProjectionState = 'History too short') AS Short,
                                (SELECT COUNT(*) FROM Licence_Projection WHERE ProjectionState NOT IN ('History too short', 'Unlimited or not counted')) AS Other,
                                (SELECT MAX(Loads) FROM Licence_Projection WHERE ProjectionState = 'History too short') AS MaxLoads,
                                printf('%g', (SELECT Value FROM Licence_Setting WHERE Setting = 'ProjectionMinLoads')) AS MinL, printf('%g', (SELECT Value FROM Licence_Setting WHERE Setting = 'ProjectionMinDays')) AS MinD),
     -- 1 when the mailbox feed has no complete load and no mailbox is landed: the reclaim topic says so (the same condition as Licence_Reclaim.MailboxType 'mailbox data not collected')
     mx AS MATERIALIZED (SELECT CASE WHEN NOT EXISTS (SELECT 1 FROM Exo_Mailbox_Current) AND NOT EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'exo-mailboxes' AND Status = 'Complete') THEN 1 ELSE 0 END AS V),
     gl AS MATERIALIZED (SELECT Unexplained AS X, LicencesWithRemainder AS N FROM Licence_Verdict WHERE Verdict = 'group-licensing'),
     se AS MATERIALIZED (SELECT COALESCE(SUM(CASE WHEN Entity IS NULL AND EntityLabel LIKE '6 %' THEN 1 ELSE 0 END), 0) AS Un,
                                COALESCE(SUM(CASE WHEN Entity IS NULL AND EntityLabel NOT LIKE '6 %' THEN 1 ELSE 0 END), 0) AS Uk,
                                COALESCE(SUM(CASE WHEN Entity IS NULL AND ReclaimDecision = 'Kept' THEN 1 ELSE 0 END), 0) AS K FROM Licence_Seat),
     dn AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN Signal <> 'OK' THEN 1 ELSE 0 END), 0) AS M FROM Licence_DoNotDelete),
     pe AS MATERIALIZED (SELECT COUNT(*) AS N FROM Licence_Person),
     ov AS MATERIALIZED (SELECT SUM(CASE WHEN COALESCE(EnabledUnits, 0) < u.V THEN EnabledUnits END) AS P, SUM(CASE WHEN COALESCE(EnabledUnits, 0) < u.V THEN ConsumedUnits END) AS C,
                                COALESCE(SUM(CASE WHEN COALESCE(EnabledUnits, 0) >= u.V THEN 1 ELSE 0 END), 0) AS K
                         FROM Licence_Pool CROSS JOIN (SELECT UnlimitedUnits AS V FROM Licence_PoolRule) u),
     sb AS MATERIALIZED (SELECT (SELECT COUNT(*) FROM Feed_DataFreshness WHERE Feed = 'graph-subscriptions' AND LastCompleteEndedUtc IS NOT NULL) AS Done,
                                (SELECT COUNT(*) FROM Licence_Subscription WHERE LifecycleStateKey = 'crit') AS C,
                                (SELECT COUNT(*) FROM Licence_Subscription WHERE LifecycleState = 'In grace period') AS G,
                                (SELECT COUNT(*) FROM Licence_Subscription WHERE LifecycleState LIKE 'Trial ends within%') AS T,
                                (SELECT COUNT(*) FROM Licence_Subscription WHERE LifecycleState LIKE 'Next step within%') AS X,
                                CAST((SELECT Value FROM Licence_Setting WHERE Setting = 'SubscriptionWatchDays') AS INTEGER) AS WD),
     ae AS MATERIALIZED (SELECT COUNT(*) AS N, COUNT(DISTINCT lower(UserId)) AS P FROM Licence_AssignmentError),
     fo AS MATERIALIZED (SELECT COUNT(DISTINCT lower(UserId)) AS N FROM Licence_FamilyOverlap),
     oa AS MATERIALIZED (SELECT Currency AS C, ROUND(SUM(YearlyPrice)) AS Amt FROM Licence_FamilyOverlap WHERE Currency IS NOT NULL AND YearlyPrice IS NOT NULL GROUP BY Currency),
     os AS MATERIALIZED (SELECT COUNT(*) AS Nc, SUM(Amt) AS Tot, group_concat(printf('%,d', CAST(Amt AS INTEGER)) || ' ' || C, ', ' ORDER BY C) AS Txt, group_concat(C, ', ' ORDER BY C) AS Cur FROM oa),
     gt AS MATERIALIZED (SELECT COALESCE(SUM(CASE WHEN lower(UserType) = 'guest' THEN 1 ELSE 0 END), 0) AS G,
                                COALESCE(SUM(CASE WHEN lower(SkuId) IN (SELECT lower(SkuId) FROM Licence_Subscription WHERE IsTrial = 1) OR lower(SkuId) IN (SELECT lower(SkuId) FROM Licence_Class WHERE lower(Class) = 'trial') THEN 1 ELSE 0 END), 0) AS T,
                                COALESCE(SUM(CASE WHEN ReclaimDecision = 'Kept' AND (lower(UserType) = 'guest' OR lower(SkuId) IN (SELECT lower(SkuId) FROM Licence_Subscription WHERE IsTrial = 1) OR lower(SkuId) IN (SELECT lower(SkuId) FROM Licence_Class WHERE lower(Class) = 'trial')) THEN 1 ELSE 0 END), 0) AS K FROM Licence_Seat),
     bl AS MATERIALIZED (SELECT (SELECT COUNT(*) FROM Licence_BaselineRule) AS R, (SELECT COUNT(DISTINCT lower(UserId)) FROM Licence_Drift WHERE Kind = 'Missing') AS N,
                                (SELECT COUNT(DISTINCT lower(UserId)) FROM Licence_Drift WHERE Kind = 'Extra' AND IsNoise = 0) AS E),
     ds AS MATERIALIZED (SELECT COUNT(*) AS S, COALESCE(SUM(CASE WHEN HasDirectPath = 1 THEN 1 ELSE 0 END), 0) AS D, COALESCE(SUM(CASE WHEN ReclaimDecision = 'Kept' THEN 1 ELSE 0 END), 0) AS K FROM Licence_Seat),
     -- the money of the seats kept on purpose, per topic and currency; a seat of a product with no price has no money (NULL), so it is in the seats and not in the amount
     ks AS MATERIALIZED (SELECT T, COUNT(*) AS Nc, SUM(A) AS Tot, group_concat(C, ', ' ORDER BY C) AS Cur
                         FROM (SELECT 'seats-without-entity' AS T, Currency AS C, SUM(YearlyValue) AS A FROM Licence_Seat WHERE ReclaimDecision = 'Kept' AND Entity IS NULL AND Currency IS NOT NULL AND YearlyValue IS NOT NULL GROUP BY Currency
                               UNION ALL SELECT 'guests-free-trial', Currency, SUM(YearlyValue) FROM Licence_Seat WHERE ReclaimDecision = 'Kept' AND Currency IS NOT NULL AND YearlyValue IS NOT NULL AND (lower(UserType) = 'guest' OR lower(SkuId) IN (SELECT lower(SkuId) FROM Licence_Subscription WHERE IsTrial = 1) OR lower(SkuId) IN (SELECT lower(SkuId) FROM Licence_Class WHERE lower(Class) = 'trial')) GROUP BY Currency
                               UNION ALL SELECT 'direct-or-group', Currency, SUM(YearlyValue) FROM Licence_Seat WHERE ReclaimDecision = 'Kept' AND Currency IS NOT NULL AND YearlyValue IS NOT NULL GROUP BY Currency)
                         GROUP BY T),
     -- the gap between the units Microsoft counts as consumed and the seat rows (Licence_Cost), kept apart per licence: units without a seat row, and seat rows above the consumed units
     gs AS MATERIALIZED (SELECT COALESCE(SUM(UnitsWithoutSeat), 0) AS U, COALESCE(SUM(SeatsAboveConsumed), 0) AS E,
                                COALESCE(SUM(CASE WHEN YearlyPrice IS NULL AND lower(trim(COALESCE(Class, ''))) IN ('paid', 'add-on') THEN UnitsWithoutSeat END), 0) AS NU,
                                COALESCE(SUM(CASE WHEN YearlyPrice IS NULL AND lower(trim(COALESCE(Class, ''))) IN ('paid', 'add-on') THEN SeatsAboveConsumed END), 0) AS NE FROM Licence_Cost),
     gm AS MATERIALIZED (SELECT Currency AS C, ROUND(SUM(UnitsWithoutSeatPerYear)) AS AU, ROUND(SUM(SeatsAboveConsumedPerYear)) AS AE FROM Licence_Cost WHERE Currency IS NOT NULL AND YearlyPrice IS NOT NULL GROUP BY Currency),
     gx AS MATERIALIZED (SELECT COALESCE(SUM(CASE WHEN AU > 0 THEN 1 ELSE 0 END), 0) AS NcU, SUM(CASE WHEN AU > 0 THEN AU END) AS TU,
                                group_concat(CASE WHEN AU > 0 THEN printf('%,d', CAST(AU AS INTEGER)) || ' ' || C END, ', ' ORDER BY C) AS TxtU, group_concat(CASE WHEN AU > 0 THEN C END, ', ' ORDER BY C) AS CurU,
                                COALESCE(SUM(CASE WHEN AE > 0 THEN 1 ELSE 0 END), 0) AS NcE, SUM(CASE WHEN AE > 0 THEN AE END) AS TE,
                                group_concat(CASE WHEN AE > 0 THEN printf('%,d', CAST(AE AS INTEGER)) || ' ' || C END, ', ' ORDER BY C) AS TxtE, group_concat(CASE WHEN AE > 0 THEN C END, ', ' ORDER BY C) AS CurE FROM gm),
     ch AS MATERIALIZED (SELECT (SELECT COUNT(*) FROM "Load" WHERE Feed = 'graph-user-licenses' AND Status = 'Complete') AS Loads, (SELECT COUNT(*) FROM Licence_UserChange) AS N),
     rl AS MATERIALIZED (SELECT (SELECT COUNT(*) FROM Licence_Rule WHERE Enabled = 1) AS N, (SELECT COUNT(*) FROM Licence_Rule) AS M,
                                (SELECT COUNT(*) FROM Licence_Setting WHERE Source <> 'Default') + (SELECT COUNT(*) FROM Licence_TextSetting WHERE Source <> 'Default') AS K),
     ps AS MATERIALIZED (SELECT FeedCount AS N, FeedsNotFresh AS K, OldestCompleteUtc AS O, FeedsNeverCompleted AS V FROM Licence_PackStatus),
     t0 AS MATERIALIZED (
SELECT 'licences' AS Pack, 'actions' AS Topic, 'Open actions' AS Title,
       printf('%,d', ac.N) || CASE WHEN ac.N = 1 THEN ' open action' ELSE ' open actions' END
         || CASE WHEN ac.P > 0 THEN ', ' || printf('%,d', ac.P) || ' priority ' || cfg.Urgent ELSE '' END AS Sentence,
       CASE WHEN ac.P > 0 THEN 'crit' WHEN ac.N > 0 THEN 'warn' ELSE 'good' END AS State, ac.N AS Figure, NULL AS Unit, 3 AS Ord,
       NULL AS Note, NULL AS UnmappedSeats, NULL AS UnknownSeats, NULL AS NeedDecision, NULL AS RemainderLicences
FROM ac CROSS JOIN cfg
UNION ALL
SELECT 'licences', 'unused', 'Unused licences',
       CASE WHEN us.Nc = 0 THEN 'No unused cost' ELSE us.Txt || ' unused per year' END
         || CASE WHEN np.U > 0 THEN '; ' || printf('%,d', np.U) || CASE WHEN np.U = 1 THEN ' unit' ELSE ' units' END || ' without a price not counted' ELSE '' END,
       CASE WHEN us.Pos > 0 THEN 'warn' ELSE 'good' END, CASE WHEN us.Nc = 1 THEN us.Tot END, us.Cur, 4, NULL, NULL, NULL, NULL, NULL
FROM us CROSS JOIN np
UNION ALL
SELECT 'licences', 'runway', 'Runway',
       CASE WHEN rw.F > 0 THEN printf('%,d', rw.F) || CASE WHEN rw.F = 1 THEN ' pool full now' ELSE ' pools full now' END
            WHEN rw.W IS NULL AND hs.Short > 0 AND hs.Other = 0 THEN 'Not enough history to project a run-out: ' || printf('%,d', hs.Short) || CASE WHEN hs.Short = 1 THEN ' licence has' ELSE ' licences have' END || ' fewer than ' || hs.MinL || ' complete loads or less than ' || hs.MinD || ' days of pool history (the most loads of any is ' || COALESCE(hs.MaxLoads, 0) || ')'
            WHEN rw.W IS NULL THEN 'No run-out date' ELSE printf('%.1f', rw.W) || ' weeks to run-out' END,
       rw.State, CASE WHEN rw.F > 0 THEN rw.F ELSE rw.W END, CASE WHEN rw.F > 0 THEN 'pools' WHEN rw.W IS NOT NULL THEN 'weeks' END, 5,
       'red inside ' || cfg.Crit || ' weeks or full, amber inside ' || cfg.Watch, NULL, NULL, NULL, NULL
FROM rw CROSS JOIN cfg CROSS JOIN hs
UNION ALL
SELECT 'licences', 'unexplained', 'Unexplained units',
       CASE WHEN gl.X IS NULL THEN 'Units unexplained by group licensing not counted'
            WHEN gl.X = 0 AND gl.N > 0 THEN printf('%,d', gl.N) || CASE WHEN gl.N = 1 THEN ' licence with a remainder that cancels out' ELSE ' licences with a remainder that cancels out' END
            ELSE printf('%,d', gl.X) || CASE WHEN ABS(gl.X) = 1 THEN ' unit unexplained' ELSE ' units unexplained' END END
         || CASE WHEN gs.U = 0 AND gs.E = 0 THEN '; the seat rows match the consumed units'
                 ELSE '; ' || CASE WHEN gs.U > 0 THEN printf('%,d', gs.U) || CASE WHEN gs.U = 1 THEN ' consumed unit has' ELSE ' consumed units have' END || ' no seat row'
                                        || CASE WHEN gx.TxtU IS NOT NULL OR gs.NU > 0 THEN ' (' || COALESCE(gx.TxtU || ' per year', '') || CASE WHEN gs.NU > 0 THEN CASE WHEN gx.TxtU IS NOT NULL THEN ', ' ELSE '' END || printf('%,d', gs.NU) || CASE WHEN gs.NU = 1 THEN ' unit' ELSE ' units' END || ' without a price not in the money' ELSE '' END || ')' ELSE '' END
                                        ELSE '' END
                      || CASE WHEN gs.U > 0 AND gs.E > 0 THEN ', ' ELSE '' END
                      || CASE WHEN gs.E > 0 THEN printf('%,d', gs.E) || CASE WHEN gs.E = 1 THEN ' seat row is' ELSE ' seat rows are' END || ' above the consumed units'
                                        || CASE WHEN gx.TxtE IS NOT NULL OR gs.NE > 0 THEN ' (' || COALESCE(gx.TxtE || ' per year', '') || CASE WHEN gs.NE > 0 THEN CASE WHEN gx.TxtE IS NOT NULL THEN ', ' ELSE '' END || printf('%,d', gs.NE) || CASE WHEN gs.NE = 1 THEN ' unit' ELSE ' units' END || ' without a price not in the money' ELSE '' END || ')' ELSE '' END
                                        ELSE '' END END,
       CASE WHEN gl.X IS NULL THEN 'neutral' WHEN gl.X <> 0 OR gl.N > 0 THEN 'warn' ELSE 'good' END, gl.X, 'units', 7, NULL, NULL, NULL, NULL, gl.N
FROM gl CROSS JOIN gs CROSS JOIN gx
UNION ALL
SELECT 'licences', 'reclaim', 'Reclaim',
       CASE WHEN mx.V = 1 THEN 'Certain amount per year not counted' WHEN rs.Nc = 0 THEN '0' || COALESCE(' ' || pc.Cur, '') || ' certain per year' ELSE rs.Txt || ' certain per year' END
         || CASE WHEN mx.V = 1 THEN '; mailbox data not collected, so no seat is counted as certain' ELSE '' END
         || CASE WHEN np.R > 0 THEN '; ' || printf('%,d', np.R) || CASE WHEN np.R = 1 THEN ' seat' ELSE ' seats' END || ' without a price not counted' ELSE '' END,
       CASE WHEN mx.V = 0 AND rs.Pos > 0 THEN 'good' ELSE 'neutral' END, CASE WHEN mx.V = 1 THEN NULL WHEN rs.Nc = 0 THEN 0 WHEN rs.Nc = 1 THEN rs.Tot END, CASE WHEN mx.V = 1 THEN NULL WHEN rs.Nc = 0 THEN pc.Cur ELSE rs.Cur END, 9,
       'Signals, not proof. Retention policy holds are not collected (only litigation hold is landed): a Purview retention policy, in-place hold or eDiscovery hold on a mailbox cannot be seen here.', NULL, NULL, NULL, NULL
FROM rs CROSS JOIN pc CROSS JOIN np CROSS JOIN mx
UNION ALL
SELECT 'licences', 'seats-without-entity', 'Seats without an entity',
       printf('%,d', se.Un + se.Uk) || CASE WHEN se.Un + se.Uk = 1 THEN ' seat' ELSE ' seats' END || ' without an entity' || CASE WHEN se.K > 0 THEN ', ' || printf('%,d', se.K) || ' of them kept on purpose' ELSE '' END,
       CASE WHEN se.Un + se.Uk > 0 THEN 'warn' ELSE 'good' END, se.Un + se.Uk, NULL, 11, NULL, se.Un, se.Uk, NULL, NULL
FROM se
UNION ALL
SELECT 'licences', 'do-not-delete', 'Do-not-delete list',
       printf('%,d', dn.N) || CASE WHEN dn.N = 1 THEN ' entry' ELSE ' entries' END
         || CASE WHEN dn.M > 0 THEN ', ' || printf('%,d', dn.M) || CASE WHEN dn.M = 1 THEN ' needs' ELSE ' need' END || ' a decision' ELSE '' END,
       CASE WHEN dn.M > 0 THEN 'warn' ELSE 'neutral' END, dn.N, NULL, 16, NULL, NULL, NULL, dn.M, NULL
FROM dn
UNION ALL
SELECT 'licences', 'people', 'People',
       printf('%,d', pe.N) || CASE WHEN pe.N = 1 THEN ' person' ELSE ' people' END || ', one row each',
       'neutral', pe.N, NULL, 19, NULL, NULL, NULL, NULL, NULL
FROM pe
UNION ALL
SELECT 'licences', 'overview', 'Overview',
       CASE WHEN COALESCE(ov.P, 0) <= 0 THEN 'No purchased units on record'
            ELSE printf('%,d', ov.C) || ' of ' || printf('%,d', ov.P) || CASE WHEN ov.P = 1 THEN ' unit' ELSE ' units' END || ' consumed (' || printf('%.1f', CAST(1000.0 * COALESCE(ov.C, 0) / ov.P AS INTEGER) / 10.0) || '%)' END
         || CASE WHEN ov.K > 0 THEN '; ' || ov.K || CASE WHEN ov.K = 1 THEN ' free offer' ELSE ' free offers' END || ' with unlimited units not counted' ELSE '' END,
       'neutral', ov.C, 'units', 2, NULL, NULL, NULL, NULL, NULL
FROM ov
UNION ALL
SELECT 'licences', 'data-age', 'Data age',
       CASE WHEN ps.N = 0 THEN 'No source is registered'
            WHEN ps.O IS NULL THEN 'Nothing has been collected yet'
            WHEN ps.K = 0 THEN CASE WHEN ps.N = 1 THEN 'The only source is fresh' ELSE 'All ' || ps.N || ' sources fresh' END
            ELSE ps.K || ' of ' || ps.N || CASE WHEN ps.N = 1 THEN ' source' ELSE ' sources' END || ' not fresh' || CASE WHEN ps.V > 0 THEN '; ' || ps.V || ' never loaded' ELSE '' END END,
       CASE WHEN ps.N = 0 OR ps.O IS NULL THEN 'neutral' WHEN ps.K > 0 OR ps.V > 0 THEN 'warn' ELSE 'good' END, ps.K, 'sources', 18, NULL, NULL, NULL, NULL, NULL
FROM ps
UNION ALL
SELECT 'licences', 'rules-and-settings', 'Rules and settings',
       rl.N || ' of ' || rl.M || ' rules on, ' || CASE WHEN rl.K = 0 THEN 'no setting' WHEN rl.K = 1 THEN '1 setting' ELSE rl.K || ' settings' END || ' changed from default',
       'neutral', rl.N, 'rules', 17, NULL, NULL, NULL, NULL, NULL
FROM rl
UNION ALL
SELECT 'licences', 'subscriptions', 'Subscriptions',
       CASE WHEN sb.Done = 0 THEN 'Subscription dates not collected'
            WHEN sb.C > 0 THEN sb.C || CASE WHEN sb.C = 1 THEN ' subscription' ELSE ' subscriptions' END || ' suspended or ended'
            WHEN sb.G > 0 THEN sb.G || CASE WHEN sb.G = 1 THEN ' subscription is' ELSE ' subscriptions are' END || ' in a grace period'
            WHEN sb.T > 0 THEN sb.T || CASE WHEN sb.T = 1 THEN ' trial ends' ELSE ' trials end' END || ' within ' || sb.WD || ' days'
            WHEN sb.X > 0 THEN sb.X || CASE WHEN sb.X = 1 THEN ' subscription has its' ELSE ' subscriptions have their' END || ' next lifecycle date within ' || sb.WD || ' days'
            ELSE 'No subscription has a lifecycle date within ' || sb.WD || ' days' END,
       CASE WHEN sb.Done = 0 THEN 'neutral' WHEN sb.C > 0 THEN 'crit' WHEN sb.G > 0 OR sb.T > 0 THEN 'warn' ELSE 'neutral' END,
       CASE WHEN sb.Done = 0 THEN NULL WHEN sb.C > 0 THEN sb.C WHEN sb.G > 0 THEN sb.G WHEN sb.T > 0 THEN sb.T ELSE sb.X END, 'subscriptions', 6, 'The next lifecycle date is a renewal or an end; the data does not say which', NULL, NULL, NULL, NULL
FROM sb
UNION ALL
SELECT 'licences', 'assignment-errors', 'Assignment errors',
       printf('%,d', ae.N) || CASE WHEN ae.N = 1 THEN ' assignment error on ' ELSE ' assignment errors on ' END || printf('%,d', ae.P) || CASE WHEN ae.P = 1 THEN ' person' ELSE ' people' END,
       CASE WHEN ae.N > 0 THEN 'warn' ELSE 'good' END, ae.N, 'assignments', 8, NULL, NULL, NULL, NULL, NULL
FROM ae
UNION ALL
SELECT 'licences', 'overlap', 'Overlapping licences',
       printf('%,d', fo.N) || CASE WHEN fo.N = 1 THEN ' person holds' ELSE ' people hold' END || ' two licences of one family' || CASE WHEN os.Nc > 0 THEN ', ' || os.Txt || ' per year' ELSE '' END,
       CASE WHEN fo.N > 0 THEN 'warn' ELSE 'good' END, fo.N, os.Cur, 10, NULL, NULL, NULL, NULL, NULL
FROM fo CROSS JOIN os
UNION ALL
SELECT 'licences', 'guests-free-trial', 'Guest and trial seats',
       printf('%,d', gt.G) || CASE WHEN gt.G = 1 THEN ' guest seat, ' ELSE ' guest seats, ' END || printf('%,d', gt.T) || CASE WHEN gt.T = 1 THEN ' trial seat' ELSE ' trial seats' END || CASE WHEN gt.K > 0 THEN '; ' || printf('%,d', gt.K) || ' of these seats kept on purpose' ELSE '' END,
       'neutral', gt.G, 'seats', 12, NULL, NULL, NULL, NULL, NULL
FROM gt
UNION ALL
SELECT 'licences', 'direct-or-group', 'Direct or through a group',
       CASE WHEN ds.S = 0 THEN 'No seats on record'
            ELSE printf('%,d', ds.D) || ' of ' || printf('%,d', ds.S) || CASE WHEN ds.S = 1 THEN ' seat' ELSE ' seats' END || ' assigned directly (' || printf('%.1f', CAST(1000.0 * ds.D / ds.S AS INTEGER) / 10.0) || '%)' || CASE WHEN ds.K > 0 THEN '; ' || printf('%,d', ds.K) || ' of the ' || printf('%,d', ds.S) || ' seats kept on purpose' ELSE '' END END,
       'neutral', ds.D, 'seats', 13, NULL, NULL, NULL, NULL, NULL
FROM ds
UNION ALL
SELECT 'licences', 'baseline', 'Baseline',
       CASE WHEN bl.R = 0 THEN 'No baseline is set'
            WHEN bl.N = 0 THEN 'Nobody is missing a baseline licence'
            ELSE printf('%,d', bl.N) || CASE WHEN bl.N = 1 THEN ' person is' ELSE ' people are' END || ' missing a licence their baseline expects' END,
       CASE WHEN bl.R > 0 AND bl.N > 0 THEN 'warn' WHEN bl.R > 0 THEN 'good' ELSE 'neutral' END, CASE WHEN bl.R = 0 THEN NULL ELSE bl.N END, CASE WHEN bl.R > 0 THEN 'people' END, 14, NULL, NULL, NULL, NULL, NULL
FROM bl
UNION ALL
SELECT 'licences', 'changes', 'Seat changes',
       CASE WHEN ch.Loads < 2 THEN 'Seat changes need two loads'
            ELSE printf('%,d', ch.N) || CASE WHEN ch.N = 1 THEN ' seat change' ELSE ' seat changes' END || ' since the previous load' END,
       'neutral', CASE WHEN ch.Loads < 2 THEN NULL ELSE ch.N END, CASE WHEN ch.Loads >= 2 THEN 'seats' END, 15, NULL, NULL, NULL, NULL, NULL
FROM ch),
     pk AS MATERIALIZED (SELECT Feed, Tables, Collected FROM Mgg_PackFreshness WHERE Pack = 'licences' AND Feed IS NOT NULL),
     tf(Topic, Feed, IsMain) AS (VALUES ('actions', 'graph-licenses', 0), ('actions', 'graph-licensing-groups', 0), ('actions', 'graph-user-licenses', 0), ('actions', 'graph-users', 0), ('assignment-errors', 'graph-user-licenses', 1), ('baseline', 'graph-user-licenses', 1), ('baseline', 'graph-users', 1), ('baseline', 'graph-licenses', 0), ('changes', 'graph-user-licenses', 1), ('direct-or-group', 'graph-user-licenses', 1), ('direct-or-group', 'graph-licenses', 0), ('direct-or-group', 'graph-users', 0), ('guests-free-trial', 'graph-user-licenses', 1), ('guests-free-trial', 'graph-users', 1), ('overlap', 'graph-licenses', 1), ('overlap', 'graph-user-licenses', 1), ('overview', 'graph-licenses', 1), ('people', 'graph-user-licenses', 1), ('people', 'graph-users', 0), ('reclaim', 'graph-user-licenses', 1), ('reclaim', 'graph-users', 1), ('reclaim', 'graph-licenses', 0), ('reclaim', 'exo-mailboxes', 0), ('runway', 'graph-licenses', 1), ('seats-without-entity', 'graph-user-licenses', 1), ('seats-without-entity', 'graph-users', 0), ('seats-without-entity', 'exo-mailboxes', 0), ('unexplained', 'graph-user-licenses', 1), ('unexplained', 'graph-licensing-groups', 0), ('unexplained', 'graph-licenses', 1), ('unused', 'graph-licenses', 1)),
     tm AS MATERIALIZED (SELECT tf.Topic AS Topic,
                                CASE WHEN COALESCE(SUM(tf.IsMain = 1 AND COALESCE(pk.Collected, 'none') = 'none'), 0) > 0 OR COALESCE(SUM(COALESCE(pk.Collected, 'none') = 'none'), 0) = COUNT(*) THEN 1 ELSE 0 END AS MainNone,
                                COALESCE(SUM(COALESCE(pk.Collected, 'none') <> 'complete'), 0) AS Part,
                                group_concat(CASE WHEN COALESCE(pk.Collected, 'none') <> 'complete' THEN lower(substr(COALESCE(w.Title, tf.Feed), 1, 1)) || substr(COALESCE(w.Title, tf.Feed), 2) END, '; ') AS Names
                         FROM tf LEFT JOIN pk ON pk.Feed = tf.Feed LEFT JOIN Mgg_FeedWord AS w ON w.Feed = tf.Feed GROUP BY tf.Topic),
     t AS MATERIALIZED (SELECT s.Pack AS Pack, s.Topic AS Topic, s.Title AS Title,
       CASE WHEN tm.MainNone > 0 THEN s.Title || ' not collected (' || tm.Names || ' not read)'
            WHEN (s.Figure = 0 OR s.Sentence IS NULL) AND tm.Part > 0 THEN s.Title || ' not counted in full (' || tm.Names || ' not read)'
            WHEN s.Figure IS NOT NULL AND tm.Part > 0 THEN s.Sentence || ' (not collected: ' || tm.Names || ')'
            ELSE s.Sentence END AS Sentence,
       CASE WHEN tm.MainNone > 0 THEN 'neutral' WHEN tm.Part > 0 AND (s.State = 'good' OR s.State IS NULL OR s.Figure = 0 OR s.Sentence IS NULL) THEN 'neutral' ELSE s.State END AS State,
       CASE WHEN tm.MainNone > 0 OR (s.Figure = 0 AND tm.Part > 0) THEN NULL ELSE s.Figure END AS Figure, CASE WHEN tm.MainNone > 0 OR (s.Figure = 0 AND tm.Part > 0) THEN NULL ELSE s.Unit END AS Unit, s.Ord AS Ord,
       CASE WHEN tm.MainNone > 0 THEN NULL WHEN tm.Part > 0 AND (s.Figure IS NOT NULL OR s.State = 'good' OR s.Sentence IS NULL) THEN 'partial' ELSE s.Note END AS Note,
       CASE WHEN tm.MainNone > 0 OR (tm.Part > 0 AND s.UnmappedSeats = 0) THEN NULL ELSE s.UnmappedSeats END AS UnmappedSeats, CASE WHEN tm.MainNone > 0 OR (tm.Part > 0 AND s.UnknownSeats = 0) THEN NULL ELSE s.UnknownSeats END AS UnknownSeats, CASE WHEN tm.MainNone > 0 THEN NULL ELSE s.NeedDecision END AS NeedDecision, CASE WHEN tm.MainNone > 0 OR (tm.Part > 0 AND s.RemainderLicences = 0) THEN NULL ELSE s.RemainderLicences END AS RemainderLicences
FROM t0 s LEFT JOIN tm ON tm.Topic = s.Topic),
     br AS MATERIALIZED (SELECT COALESCE(SUM(CASE WHEN State = 'crit' THEN 1 ELSE 0 END), 0) AS C, COALESCE(SUM(CASE WHEN State = 'warn' THEN 1 ELSE 0 END), 0) AS W, COALESCE(SUM(CASE WHEN State = 'good' THEN 1 ELSE 0 END), 0) AS G, (SELECT COUNT(*) FROM tm WHERE MainNone > 0) AS Nc, COALESCE(SUM(CASE WHEN Note = 'partial' THEN 1 ELSE 0 END), 0) AS Pn FROM t)
SELECT t.*, CASE WHEN t.Topic = 'overview' THEN (SELECT CASE WHEN z.MainNone > 0 THEN NULL ELSE (K) END FROM ov, tm AS z WHERE z.Topic = 'overview') END AS UnlimitedLicences, CASE WHEN t.Topic = 'rules-and-settings' THEN (SELECT K FROM rl) END AS SettingsChanged, CASE WHEN t.Topic = 'runway' THEN (SELECT CASE WHEN z.MainNone > 0 THEN NULL ELSE (W) END FROM rw, tm AS z WHERE z.Topic = 'runway') END AS RunwayWeeks,
       CASE WHEN t.Topic IN ('unused', 'reclaim') THEN (SELECT CASE WHEN z.MainNone > 0 OR (z.Part > 0 AND (CASE z.Topic WHEN 'unused' THEN np.U ELSE np.R END) = 0) THEN NULL ELSE (CASE z.Topic WHEN 'unused' THEN np.U ELSE np.R END) END FROM np, tm AS z WHERE z.Topic = t.Topic) END AS NotPriced,
       CASE WHEN t.Topic = 'guests-free-trial' THEN (SELECT CASE WHEN z.MainNone > 0 OR (z.Part > 0 AND (gt.T) = 0) THEN NULL ELSE (gt.T) END FROM gt, tm AS z WHERE z.Topic = 'guests-free-trial') END AS TrialSeats,
       CASE WHEN t.Topic = 'baseline' THEN (SELECT CASE WHEN z.MainNone > 0 OR (z.Part > 0 AND (bl.E) = 0) THEN NULL ELSE (bl.E) END FROM bl, tm AS z WHERE z.Topic = 'baseline') END AS ExtraPaidPeople,
       CASE WHEN t.Topic = 'unexplained' THEN (SELECT CASE WHEN z.MainNone > 0 OR (z.Part > 0 AND (gs.U) = 0) THEN NULL ELSE (gs.U) END FROM gs, tm AS z WHERE z.Topic = 'unexplained') END AS UnitsWithoutSeat,
       CASE WHEN t.Topic = 'unexplained' THEN (SELECT CASE WHEN z.MainNone > 0 OR (z.Part > 0 AND (gs.E) = 0) THEN NULL ELSE (gs.E) END FROM gs, tm AS z WHERE z.Topic = 'unexplained') END AS SeatsAboveConsumed,
       CASE WHEN t.Topic = 'unexplained' THEN (SELECT CASE WHEN z.MainNone > 0 THEN NULL ELSE (CASE WHEN NcU = 1 THEN TU END) END FROM gx, tm AS z WHERE z.Topic = 'unexplained') END AS UnitsWithoutSeatPerYear,
       CASE WHEN t.Topic = 'unexplained' THEN (SELECT CASE WHEN z.MainNone > 0 THEN NULL ELSE (CASE WHEN NcE = 1 THEN TE END) END FROM gx, tm AS z WHERE z.Topic = 'unexplained') END AS SeatsAboveConsumedPerYear,
       CASE WHEN t.Topic = 'unexplained' AND (SELECT MainNone FROM tm WHERE Topic = 'unexplained') = 0 THEN (SELECT group_concat(C, ', ' ORDER BY C) FROM gm WHERE AU > 0 OR AE > 0) END AS GapCurrency,
       CASE WHEN t.Topic = 'unexplained' THEN (SELECT CASE WHEN z.MainNone > 0 OR (z.Part > 0 AND (gs.NU) = 0) THEN NULL ELSE (gs.NU) END FROM gs, tm AS z WHERE z.Topic = 'unexplained') END AS UnpricedUnitsWithoutSeat,
       CASE WHEN t.Topic = 'unexplained' THEN (SELECT CASE WHEN z.MainNone > 0 OR (z.Part > 0 AND (gs.NE) = 0) THEN NULL ELSE (gs.NE) END FROM gs, tm AS z WHERE z.Topic = 'unexplained') END AS UnpricedSeatsAboveConsumed,
       CASE WHEN t.Topic IN ('seats-without-entity', 'guests-free-trial', 'direct-or-group') THEN (SELECT CASE WHEN z.MainNone > 0 OR (z.Part > 0 AND (CASE z.Topic WHEN 'seats-without-entity' THEN (SELECT K FROM se) WHEN 'guests-free-trial' THEN (SELECT K FROM gt) ELSE (SELECT K FROM ds) END) = 0) THEN NULL ELSE (CASE z.Topic WHEN 'seats-without-entity' THEN (SELECT K FROM se) WHEN 'guests-free-trial' THEN (SELECT K FROM gt) ELSE (SELECT K FROM ds) END) END FROM tm AS z WHERE z.Topic = t.Topic) END AS KeptSeats,
       (SELECT CASE WHEN Nc = 1 AND (SELECT MainNone FROM tm WHERE tm.Topic = t.Topic) = 0 THEN Tot END FROM ks WHERE ks.T = t.Topic) AS KeptPerYear,
       (SELECT CASE WHEN (SELECT MainNone FROM tm WHERE tm.Topic = t.Topic) = 0 THEN Cur END FROM ks WHERE ks.T = t.Topic) AS KeptCurrency FROM t
UNION ALL
SELECT 'licences', 'briefing', 'Briefing',
       CASE WHEN br.C = 0 AND br.W = 0 AND br.G = 0 THEN 'Nothing can be judged yet: no topic rests on collected data'
            WHEN br.C = 0 AND br.W = 0 AND (br.Nc + br.Pn) > 0 THEN 'Nothing needs action among the topics that could be judged; ' || (br.Nc + br.Pn) || CASE WHEN br.Nc + br.Pn = 1 THEN ' topic is' ELSE ' topics are' END || ' not collected in full'
            WHEN br.C = 0 AND br.W = 0 THEN 'Nothing needs action'
            WHEN br.W = 0 THEN br.C || CASE WHEN br.C = 1 THEN ' topic needs' ELSE ' topics need' END || ' action today'
            WHEN br.C = 0 THEN br.W || CASE WHEN br.W = 1 THEN ' topic' ELSE ' topics' END || ' to watch'
            ELSE br.C || CASE WHEN br.C = 1 THEN ' topic needs' ELSE ' topics need' END || ' action today, ' || br.W || ' to watch' END
         || CASE WHEN (br.C > 0 OR br.W > 0) AND (br.Nc + br.Pn) > 0 THEN '; ' || (br.Nc + br.Pn) || CASE WHEN br.Nc + br.Pn = 1 THEN ' topic is' ELSE ' topics are' END || ' not collected in full' ELSE '' END,
       CASE WHEN br.C > 0 THEN 'crit' WHEN br.W > 0 THEN 'warn' WHEN br.G = 0 OR (br.Nc + br.Pn) > 0 THEN 'neutral' ELSE 'good' END,
       CASE WHEN br.C = 0 AND (br.W = 0 AND br.G = 0 OR (br.Nc + br.Pn) > 0) THEN NULL ELSE br.C END, CASE WHEN br.C = 0 AND (br.W = 0 AND br.G = 0 OR (br.Nc + br.Pn) > 0) THEN NULL ELSE 'topics' END, 1, CASE WHEN (br.Nc + br.Pn) > 0 THEN 'partial' END, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
FROM br;

-- One row: how current the data behind the pack is. From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness, because Mgg_PackFreshness shows only the START of the newest complete load
-- (LastCompleteUtc) and the time that counts for "data as of" is the END (Feed_DataFreshness.LastCompleteEndedUtc), which is the one used here.
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc   the oldest and newest end time of the newest complete load per feed, and the feed that sets the oldest (NULL when nothing has completed)
--   FeedsNeverCompleted (after FeedsNotFresh)  feeds of the pack that have no complete load at all; the sentence names up to three ('2 sources never loaded: a, b. Oldest loaded source: ...'); they are counted in FeedsNotFresh too
--   FeedCount, FeedsNotFresh   feeds of the pack (landing tables no feed fills are not sources), and those whose State in Mgg_PackFreshness is not 'Fresh' (Late, Failing, Never, Off)
--   DataAsOfSentence   'Oldest source: {feed}, {time}. {k} of {n} sources are not fresh.', 'All {n} sources are fresh.', or an honest sentence when nothing has been collected
--   Currencies         the distinct currencies of the usable price rows (Licence_Price; a row with no currency is not used), joined with ', '; NULL without a usable price
--   MoneyNote          'Money in {currencies} at price table prices'; without a usable price a sentence saying that no money is shown; when price rows were left out for having no currency the sentence adds '. {n} price row(s) without a currency left out, not used'
--   PriceRowsNoCurrency (after MoneyNote)  rows of the price table that have a licence and a number but no currency, so they are not used (0 when none); the licence of such a row counts as not priced
--   PriceRowsNote       '{n} price row(s) without a currency left out, not used'; empty text when n is 0
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS Licence_PackStatus;
CREATE VIEW Licence_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'licences' AND p.Feed IS NOT NULL),
     a AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN State <> 'Fresh' THEN 1 ELSE 0 END), 0) AS K, MIN(E) AS O, MAX(E) AS W, COUNT(E) AS Done, COALESCE(SUM(CASE WHEN E IS NULL AND C = 'partial' THEN 1 ELSE 0 END), 0) AS Part FROM f),
     o AS MATERIALIZED (SELECT MIN(Feed) AS Feed FROM f WHERE E = (SELECT O FROM a)),
     nv AS MATERIALIZED (SELECT group_concat(Feed, ', ' ORDER BY Feed) AS Names FROM (SELECT Feed FROM f WHERE E IS NULL AND C <> 'partial' ORDER BY Feed LIMIT 3)),
     cu AS MATERIALIZED (SELECT group_concat(C, ', ' ORDER BY C) AS Cur FROM (SELECT DISTINCT Currency AS C FROM Licence_Price WHERE Currency IS NOT NULL AND trim(Currency) <> '')),
     -- the same row test as Licence_Price (a licence, a number), and no currency: kept in step with it
     nc AS MATERIALIZED (SELECT COUNT(*) AS N FROM Setup_LicencePrice
                         WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND YearlyPrice IS NOT NULL
                           AND trim(YearlyPrice) GLOB '*[0-9]*' AND trim(YearlyPrice) NOT GLOB '*[^0-9.]*'
                           AND length(trim(YearlyPrice)) - length(replace(trim(YearlyPrice), '.', '')) <= 1
                           AND NULLIF(upper(trim(Currency)), '') IS NULL),
     -- round 17: price rows that are usable (a licence, a number, a currency) and whether the licence list was read: Licence_Price starts from the licence list, so without it no price is shown although the table is loaded
     pn AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE((SELECT Collected = 'none' FROM Mgg_PackFreshness WHERE Pack = 'licences' AND Feed = 'graph-licenses'), 1) AS NoList FROM Setup_LicencePrice
                         WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND YearlyPrice IS NOT NULL
                           AND trim(YearlyPrice) GLOB '*[0-9]*' AND trim(YearlyPrice) NOT GLOB '*[^0-9.]*'
                           AND length(trim(YearlyPrice)) - length(replace(trim(YearlyPrice), '.', '')) <= 1
                           AND NULLIF(upper(trim(Currency)), '') IS NOT NULL)
SELECT a.O AS OldestCompleteUtc, o.Feed AS OldestFeed, a.W AS NewestCompleteUtc, a.N AS FeedCount, a.K AS FeedsNotFresh, a.N - a.Done - a.Part AS FeedsNeverCompleted,
       CASE WHEN a.N = 0 THEN 'No source is registered for this pack, so nothing has been collected.'
            WHEN a.Done = 0 AND a.Part > 0 THEN 'Nothing has been collected completely yet: ' || a.Part || CASE WHEN a.Part = 1 THEN ' source has' ELSE ' sources have' END || ' been loaded in part only' || CASE WHEN a.N > a.Part THEN ', ' || (a.N - a.Part) || ' never loaded' ELSE '' END || '.'
            WHEN a.Done = 0 THEN 'Nothing has been collected yet: ' || CASE WHEN a.N = 1 THEN 'the only source has' ELSE 'none of the ' || a.N || ' sources has' END || ' completed a load.'
            ELSE CASE WHEN a.N - a.Done - a.Part > 0 THEN (a.N - a.Done - a.Part) || CASE WHEN a.N - a.Done - a.Part = 1 THEN ' source' ELSE ' sources' END || ' never loaded: ' || nv.Names || CASE WHEN a.N - a.Done - a.Part > 3 THEN ' and ' || (a.N - a.Done - a.Part - 3) || ' more' ELSE '' END || '. ' ELSE '' END || CASE WHEN a.Part > 0 THEN a.Part || CASE WHEN a.Part = 1 THEN ' source' ELSE ' sources' END || ' loaded in part only. ' ELSE '' END || CASE WHEN a.N > a.Done THEN 'Oldest loaded source: ' ELSE 'Oldest source: ' END || o.Feed || ', ' || substr(replace(a.O, 'T', ' '), 1, 16) || ' UTC. '
                 || CASE WHEN a.K = 0 THEN CASE WHEN a.N = 1 THEN 'The only source is fresh.' ELSE 'All ' || a.N || ' sources are fresh.' END
                         ELSE a.K || ' of ' || a.N || CASE WHEN a.N = 1 THEN ' source' ELSE ' sources' END || CASE WHEN a.K = 1 THEN ' is' ELSE ' are' END || ' not fresh.' END END AS DataAsOfSentence,
       cu.Cur AS Currencies,
       CASE WHEN cu.Cur IS NULL AND pn.N > 0 AND pn.NoList = 1 THEN 'Money not shown: the licence list was not collected (' || pn.N || CASE WHEN pn.N = 1 THEN ' price row is' ELSE ' price rows are' END || ' loaded)'
            WHEN cu.Cur IS NULL THEN 'No prices are loaded (setup-tables\LicencePrice.csv), so no money is shown'
            ELSE 'Money in ' || cu.Cur || ' at price table prices' END
       || CASE WHEN nc.N > 0 THEN '. ' || nc.N || CASE WHEN nc.N = 1 THEN ' price row' ELSE ' price rows' END || ' without a currency left out, not used' ELSE '' END AS MoneyNote,
       nc.N AS PriceRowsNoCurrency,
       CASE WHEN nc.N > 0 THEN nc.N || CASE WHEN nc.N = 1 THEN ' price row' ELSE ' price rows' END || ' without a currency left out, not used' ELSE '' END AS PriceRowsNote,
       a.Part AS FeedsPartial
FROM a CROSS JOIN o CROSS JOIN nv CROSS JOIN cu CROSS JOIN nc CROSS JOIN pn;

-- One row per commercial subscription (feed graph-subscriptions, GET /directory/subscriptions, resource companySubscription): what the tenant bought and when it moves to its next state.
-- The feed is built and tested offline; it has not run against a tenant. A store without it gives no rows, and Licence_Status says "Subscription dates not collected".
--   SubscriptionId, CommerceSubscriptionId, SkuId, SkuPartNumber, ProductName (the pack's own product naming), Status (Enabled, Deleted, Suspended, Warning, LockedOut), IsTrial (0/1), Units (totalLicenses)
--   StartDate               the date part of createdDateTime
--   NextLifecycleDate       the date part of nextLifecycleDateTime: when the subscription moves to the next state given by Status if it is not renewed. It may be a renewal date or the end: the data does not always say which,
--                           so a sentence says "next lifecycle date", and "ended" only when Status says Deleted
--   DataAsOf                the date the feed's newest complete load ended (Feed_DataFreshness): the day the days are counted to, shown with them; NULL when the feed has never completed
--   DaysToNextLifecycle     NextLifecycleDate minus DataAsOf in days (negative: the date has passed)
--   LifecycleStateKey, LifecycleState   the state comes from what Microsoft says about the subscription (Status: Enabled, Deleted, Suspended, Warning, LockedOut), the date is information:
--                           Deleted 'crit' Ended while the end lies within SubscriptionEndedDays (default 30) before the data (the end is read from nextLifecycleDateTime: the resource has no other date for it; a Deleted subscription with no date is treated as ended earlier), older: 'neutral' Ended earlier; Suspended 'crit' Suspended; LockedOut 'crit' Locked out; Warning 'warn' In grace period (Microsoft's grace state);
--                           Enabled: a passed date 'crit' Ended; a TRIAL (IsTrial) with a next lifecycle date within SubscriptionWatchDays 'warn' Trial ends within {d} days (a trial does end);
--                           otherwise 'neutral' whatever the date, because a healthy subscription renews by itself and its date comes round every month or year: Next step within {SubscriptionCriticalDays} days,
--                           Next step within {SubscriptionWatchDays} days, Later, No date. Any other Status value is 'neutral' and the word is the raw value. The word never says 'Ends' for a healthy subscription.
--   LifecycleSentence       '{product}: next lifecycle date {date}, {n} days after the data of {as-of}'; 'no next lifecycle date' without one
--   PoolEnabledUnits, UnitsOfSku, UnitsDifference   the purchased units of the licence in the pool now (Licence_Pool.EnabledUnits), the units of ALL subscriptions of the licence with Status Enabled, and UnitsOfSku - PoolEnabledUnits; a subscription whose licence
--                           does not add up to the pool is shown with the difference on its row, never hidden (0 = they match)
--   YearlyPrice, Currency, YearlyValue   the price in force of one seat (Licence_Price) and Units * YearlyPrice; NULL without a price, never 0
DROP VIEW IF EXISTS Licence_Subscription;
CREATE VIEW Licence_Subscription AS
WITH cfg AS MATERIALIZED (SELECT (SELECT Value FROM Licence_Setting WHERE Setting = 'SubscriptionCriticalDays') AS Crit, (SELECT Value FROM Licence_Setting WHERE Setting = 'SubscriptionWatchDays') AS Watch,
                                 (SELECT Value FROM Licence_Setting WHERE Setting = 'SubscriptionEndedDays') AS Ended),
     ao AS MATERIALIZED (SELECT date(LastCompleteEndedUtc) AS D FROM Feed_DataFreshness WHERE Feed = 'graph-subscriptions' AND LastCompleteEndedUtc IS NOT NULL),
     su AS MATERIALIZED (SELECT lower(skuId) AS K, SUM(CASE WHEN status = 'Enabled' THEN CAST(totalLicenses AS INTEGER) ELSE 0 END) AS U FROM Entra_Subscription_Current GROUP BY lower(skuId)),
     b AS MATERIALIZED (
        SELECT s.id AS SubscriptionId, s.commerceSubscriptionId AS CommerceSubscriptionId, s.skuId AS SkuId, s.skuPartNumber AS SkuPartNumber,
               COALESCE(pm.ProductName, s.skuPartNumber, s.skuId) AS ProductName, s.status AS Status,
               CASE WHEN s.isTrial IN (1, '1', 'true', 'True') THEN 1 ELSE 0 END AS IsTrial, CAST(s.totalLicenses AS INTEGER) AS Units,
               date(s.createdDateTime) AS StartDate, date(s.nextLifecycleDateTime) AS NextLifecycleDate, (SELECT D FROM ao) AS DataAsOf,
               CASE WHEN date(s.nextLifecycleDateTime) IS NOT NULL AND (SELECT D FROM ao) IS NOT NULL THEN CAST(julianday(date(s.nextLifecycleDateTime)) - julianday((SELECT D FROM ao)) AS INTEGER) END AS Days,
               p.EnabledUnits AS PoolEnabledUnits, su.U AS UnitsOfSku, pr.YearlyPrice AS YearlyPrice, pr.Currency AS Currency
        FROM Entra_Subscription_Current s
        LEFT JOIN Licence_ProductMapping pm ON pm.PartKey = lower(trim(s.skuPartNumber))
        LEFT JOIN Licence_Pool p ON lower(p.SkuId) = lower(s.skuId)
        LEFT JOIN su ON su.K = lower(s.skuId)
        LEFT JOIN Licence_Price pr ON lower(pr.SkuId) = lower(s.skuId)),
     k AS MATERIALIZED (
        SELECT b.*,
               CASE b.Status WHEN 'Deleted' THEN CASE WHEN b.Days IS NOT NULL AND b.Days >= -cfg.Ended THEN 'crit' ELSE 'neutral' END WHEN 'Suspended' THEN 'crit' WHEN 'LockedOut' THEN 'crit' WHEN 'Warning' THEN 'warn'
                    WHEN 'Enabled' THEN CASE WHEN b.Days IS NOT NULL AND b.Days < 0 THEN CASE WHEN b.Days >= -cfg.Ended THEN 'crit' ELSE 'neutral' END
                                             WHEN b.IsTrial = 1 AND b.Days IS NOT NULL AND b.Days <= cfg.Watch THEN 'warn' ELSE 'neutral' END
                    ELSE 'neutral' END AS Sk,
               CASE b.Status WHEN 'Deleted' THEN CASE WHEN b.Days IS NOT NULL AND b.Days >= -cfg.Ended THEN 'Ended' ELSE 'Ended earlier' END WHEN 'Suspended' THEN 'Suspended' WHEN 'LockedOut' THEN 'Locked out' WHEN 'Warning' THEN 'In grace period'
                    WHEN 'Enabled' THEN CASE WHEN b.Days IS NOT NULL AND b.Days < 0 THEN CASE WHEN b.Days >= -cfg.Ended THEN 'Ended' ELSE 'Ended earlier' END
                                             WHEN b.IsTrial = 1 AND b.Days IS NOT NULL AND b.Days <= cfg.Watch THEN 'Trial ends within ' || CAST(cfg.Watch AS INTEGER) || ' days'
                                             WHEN b.Days IS NULL THEN 'No date'
                                             WHEN b.Days <= cfg.Crit THEN 'Next step within ' || CAST(cfg.Crit AS INTEGER) || ' days'
                                             WHEN b.Days <= cfg.Watch THEN 'Next step within ' || CAST(cfg.Watch AS INTEGER) || ' days' ELSE 'Later' END
                    ELSE COALESCE(b.Status, '(no status)') END AS Sw
        FROM b CROSS JOIN cfg)
SELECT k.SubscriptionId AS SubscriptionId, k.CommerceSubscriptionId AS CommerceSubscriptionId, k.SkuId AS SkuId, k.SkuPartNumber AS SkuPartNumber, k.ProductName AS ProductName,
       k.Status AS Status, k.IsTrial AS IsTrial, k.Units AS Units, k.StartDate AS StartDate, k.NextLifecycleDate AS NextLifecycleDate, k.DataAsOf AS DataAsOf, k.Days AS DaysToNextLifecycle,
       k.Sk AS LifecycleStateKey, k.Sw AS LifecycleState,
       CASE WHEN k.NextLifecycleDate IS NULL THEN k.ProductName || ': no next lifecycle date'
            ELSE k.ProductName || ': next lifecycle date ' || k.NextLifecycleDate || CASE WHEN k.Days IS NOT NULL THEN ', ' || k.Days || ' days after the data of ' || k.DataAsOf ELSE '' END END AS LifecycleSentence,
       k.PoolEnabledUnits AS PoolEnabledUnits, k.UnitsOfSku AS UnitsOfSku, k.UnitsOfSku - k.PoolEnabledUnits AS UnitsDifference,
       k.YearlyPrice AS YearlyPrice, k.Currency AS Currency, CASE WHEN k.YearlyPrice IS NOT NULL THEN k.Units * k.YearlyPrice END AS YearlyValue
FROM k;

-- Per licence product and month: the units whose subscription reaches its next lifecycle date in that month, for the 12 months from the month of the data (Licence_Subscription.DataAsOf). One row per product and month, zeros included,
-- so a chart has no gaps; products without any subscription have no rows. Subscriptions with Status Deleted and those with no date or a passed date are not in a month.
--   ProductName, SkuPartNumber, Month ('YYYY-MM'), MonthStart (date), UnitsEnding, Subscriptions, YearlyValueEnding (NULL without a price), Currency
-- Units "ending" are the units of the next lifecycle date, which can be a renewal: the sentence says so wherever it is shown.
DROP VIEW IF EXISTS Licence_SubscriptionMonth;
CREATE VIEW Licence_SubscriptionMonth AS
WITH m(N) AS (SELECT 0 UNION ALL SELECT N + 1 FROM m WHERE N < 11),
     a AS MATERIALIZED (SELECT DISTINCT DataAsOf AS D FROM Licence_Subscription WHERE DataAsOf IS NOT NULL),
     mo AS MATERIALIZED (SELECT m.N AS N, date(a.D, 'start of month', '+' || m.N || ' months') AS S, date(a.D, 'start of month', '+' || (m.N + 1) || ' months') AS E FROM m CROSS JOIN a),
     pr AS MATERIALIZED (SELECT DISTINCT ProductName, SkuPartNumber, YearlyPrice, Currency FROM Licence_Subscription),
     ps AS MATERIALIZED (SELECT ProductName, MIN(SkuPartNumber) AS SkuPartNumber, MIN(YearlyPrice) AS YearlyPrice, MIN(Currency) AS Currency FROM pr GROUP BY ProductName)
SELECT ps.ProductName AS ProductName, ps.SkuPartNumber AS SkuPartNumber, substr(mo.S, 1, 7) AS Month, mo.S AS MonthStart,
       COALESCE(SUM(CASE WHEN x.Units IS NOT NULL THEN x.Units END), 0) AS UnitsEnding, COUNT(x.SubscriptionId) AS Subscriptions,
       CASE WHEN ps.YearlyPrice IS NOT NULL THEN COALESCE(SUM(x.Units), 0) * ps.YearlyPrice END AS YearlyValueEnding, ps.Currency AS Currency
FROM ps CROSS JOIN mo
LEFT JOIN Licence_Subscription x ON x.ProductName = ps.ProductName AND x.Status <> 'Deleted' AND x.NextLifecycleDate >= mo.S AND x.NextLifecycleDate < mo.E
GROUP BY ps.ProductName, ps.SkuPartNumber, mo.S, ps.YearlyPrice, ps.Currency;

-- A pre-aggregated table for a reduced "what if" in a front end that cannot recalculate per ticked account: one row per entity label, product, per-person reclaim decision class and currency.
--   EntityLabel, ProductName, Currency   as in Licence_Seat (Currency NULL for a product with no price)
--   DecisionClass   the person's most certain decision over ALL their reclaim rows (Licence_Reclaim), in the order '1 Certain', '2 Check first', '3 Attention', 'Kept', 'Tidy-up'; 'No reclaim signal' for a person with none.
--                   It is the PERSON's class, repeated on each of their seats: a seat of a person who is Certain on another licence is in class '1 Certain' too.
--   Accounts (distinct people), Seats (rows of Licence_Seat), YearlyCost (SUM of the seats' yearly value, NULL when none is priced)
--   KeptSeats, KeptYearlyCost (last columns)  the part of Seats and of YearlyCost that is kept on purpose: seats whose own reclaim row has Decision 'Kept' (a shared mailbox that needs the licence, a keep rule, the do-not-delete list). They are INSIDE
--                   Seats and YearlyCost, not beside them: '200 seats, of which 37 kept on purpose'. KeptSeats is 0 and KeptYearlyCost NULL (no priced kept seat) when none; every row carries them, whatever its DecisionClass.
-- "Before" is the sum over all classes; "removed" is the sum over the class chosen. Never add the classes of different decision kinds as one "saving": only '1 Certain' is a saving, and then only for the seats
-- whose own row is Certain (Licence_Reclaim, Licence_ReclaimCost); '2 Check first' is possible after checking, 'Attention', 'Kept' and 'Tidy-up' free nothing.
DROP VIEW IF EXISTS Licence_WhatIf;
CREATE VIEW Licence_WhatIf AS
WITH pc AS MATERIALIZED (SELECT lower(UserId) AS U, MIN(CASE Decision WHEN '1 Certain' THEN 1 WHEN '2 Check first' THEN 2 WHEN '3 Attention' THEN 3 WHEN 'Kept' THEN 4 ELSE 5 END) AS R
                         FROM Licence_Reclaim WHERE Decision IN ('1 Certain', '2 Check first', '3 Attention', 'Kept', 'Tidy-up') GROUP BY lower(UserId))
SELECT s.EntityLabel AS EntityLabel, s.ProductName AS ProductName,
       CASE pc.R WHEN 1 THEN '1 Certain' WHEN 2 THEN '2 Check first' WHEN 3 THEN '3 Attention' WHEN 4 THEN 'Kept' WHEN 5 THEN 'Tidy-up' ELSE 'No reclaim signal' END AS DecisionClass,
       COUNT(DISTINCT lower(s.UserId)) AS Accounts, COUNT(*) AS Seats, SUM(s.YearlyValue) AS YearlyCost, MIN(s.EntityGroupLabel) AS EntityGroupLabel, s.Currency AS Currency,
       COALESCE(SUM(CASE WHEN s.ReclaimDecision = 'Kept' THEN 1 ELSE 0 END), 0) AS KeptSeats,
       SUM(CASE WHEN s.ReclaimDecision = 'Kept' THEN s.YearlyValue END) AS KeptYearlyCost
FROM Licence_Seat s LEFT JOIN pc ON pc.U = lower(s.UserId)
GROUP BY s.EntityLabel, s.ProductName, pc.R, s.Currency;

-- ===== Recorded use of the licensed services (the one definition, docs\field-guide\report-identity.md): the same views in the identity and licences packs =====
-- THE LAST SIGN-IN DATE IS NOT USED HERE, nor in any other calculation of use. It is collected and shown as a fact only in the look-up and export view of the pack (its name ends in Person); it never decides
-- whether a licence or a service is used: an account can be used for a long time without a fresh interactive sign-in; accounts that are legitimately never signed
-- in to (shared, room and equipment mailboxes, service accounts) are not unused; and a sign-in says nothing about whether a particular service that is paid for is used.
-- MGG reports whether the licensed services are USED; it does not track what people do. A person may be fully at work in ways Microsoft 365 never sees. So every state word below
-- describes the use of the services as Microsoft's usage reports record it (Used, No recent use, No use recorded, Not known), never the person.
-- The use recorded is what the usage reports say: the Microsoft 365 usage report with one row per user (Exchange, OneDrive, SharePoint, Teams), the mailbox usage report and the Teams usage report. Only a date per service
-- is read: never a count of messages, mails, meetings or files. The mailbox statistics (last user action, last interaction) are a date read from the MAILBOX ITSELF, a different kind of date: they are shown beside the state
-- (ExchangeStatsLastActivity) and never decide it, never extend it and are never compared with the report's date (the later of the two is not computed).
-- REFERENCE DATE. The usage reports are 2 to 8 days behind, by Microsoft's definition, so an age is NEVER counted to today: each activity date is measured against the Report Refresh Date of the
-- report row it came from, and the state uses the refresh date of the service that supplied LastActivityUtc. Use recorded
-- 3 days before a refresh date that is 6 days old is Used, not "9 days without use". ActivityAsOfUtc shows that date.
-- This block is copied, with the prefix changed, into each pack that needs it (a pack never reads another pack's views); tests\Test-ActivityDefinition.ps1 checks that the copies are the same.
-- Setup tables: Setup_ActivitySetting (Setting, Value) and Setup_ActivityExempt (Kind, Value, Note), declared by each pack that has this block.
--   InactiveDays          (the name is kept) no recorded use for longer than this many days before the refresh date is 'No recent use'. Default 90.
--   RecentActivityDays    (the name is kept) use recorded within this many days is recent (the no-protection worklist of the identity pack). Default 30.
--   BuiltInServiceAccountPatterns  0 = (the default) the engine does not guess from a name what an account is: Not applicable comes only from facts (the recipient type of the mailbox: shared, room, equipment,
--                         scheduling) and from the rows the operator adds to Setup_ActivityExempt; 1 = the built-in name patterns below also count as service accounts. Default 0.
--   Built-in patterns, used only when the setting is 1 (user name before the @ or display name): svc*, service*, sa-*, sa_*, noreply*, no-reply*, donotreply*.
--   Setup_ActivityExempt Kind: UserPrincipalName (exact), NamePattern (* wildcard, against the user name before the @ and the display name), Department (exact). These accounts are Not applicable.
DROP VIEW IF EXISTS Licence_ActivitySetting;
CREATE VIEW Licence_ActivitySetting AS
SELECT
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_ActivitySetting WHERE lower(trim(Setting)) = 'inactivedays' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 90) AS InactiveDays,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_ActivitySetting WHERE lower(trim(Setting)) = 'recentactivitydays' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 30) AS RecentActivityDays,
    COALESCE((SELECT CASE WHEN lower(trim(Value)) IN ('1', 'yes', 'true', 'on') THEN 1 ELSE 0 END FROM Setup_ActivitySetting WHERE lower(trim(Setting)) = 'builtinserviceaccountpatterns' LIMIT 1), 0) AS BuiltInServiceAccountPatterns;

-- One row per directory account (Entra_User_Current): the newest recorded USE of the services and its state. (Shown headings: LastActivityUtc = "Last recorded use", LastActivityService = "Service"; the column names are kept.) Columns:
--   DirectoryId (the object id as landed), ObjectKey (lower case), UserPrincipalName, UserType, ExchangeRecipientType (RecipientTypeDetails of its mailbox, empty without one)
--   ExchangeLastActivity, TeamsLastActivity, OneDriveLastActivity, SharePointLastActivity   the newest date (yyyy-mm-dd) each service reported, empty when none
--   ExchangeStatsLastActivity  the newest of the mailbox statistics' last user action and last interaction (yyyy-mm-dd), a date read from the mailbox itself: shown, never used for the state, the day count or LastActivityUtc.
--   LastActivityUtc      the newest of them ("Last recorded use"); LastActivityService  which one ("Service") (Exchange, Teams, OneDrive, SharePoint; the first of these when two share the date). Dates only: the reports give days.
--   DaysSinceActivity    whole days from LastActivityUtc to ActivityAsOfUtc (never to today)
--   ActivityState        'Not applicable'        an account for which use of the services is not expected: a shared, room, equipment or scheduling mailbox, a service account (Setup_ActivityExempt
--                                                or the built-in name patterns). Never 'No recent use', whatever its dates are.
--                        'Not known'             nobody looked: no feed that records use has any row (ActivityReason: usage reports not collected), or the account is listed in no report (ActivityReason:
--                                                not listed in Microsoft's usage reports). An unknown is never treated as unused: it is never a finding.
--                        'No use recorded'       a collected report or the statistics LIST the account and show no use of the services for it (Microsoft looked and found nothing)
--                        'Used'                  use recorded within InactiveDays of ActivityAsOfUtc        'No recent use'  the newest recorded use is more than InactiveDays before it
--                        NULL                    the feeds have rows but none can be matched to any account (the tenant conceals user names in the reports): every column of recorded use is NULL
--                                                and Licence_ActivityStatus says so in one sentence. Nothing else is done for that case.
--   ActivityAsOfUtc      the refresh date of the report that supplied LastActivityUtc (an account with no activity: the newest refresh date of the reports) - the date to show as "data as of"
--   ActivityReason       why 'Not applicable' or 'Not known'; empty for the others
--   ActivityNote         one sentence a screen can show beside the state, naming the source and its date, for example: No use of Exchange, Teams, SharePoint or OneDrive recorded in Microsoft's usage report as of 2026-12-18.
--   ListedInReports      1 when a feed with matched rows has a row for the account (a guest or an unlicensed account is mostly not listed: then 'Not known', not 'No use recorded')
--   ActivitySource       the feeds that contributed with their data as of date (the report's own refresh date), one text for all rows
--   InactiveDays         the setting in force
DROP VIEW IF EXISTS Licence_Activity;
CREATE VIEW Licence_Activity AS
WITH st AS MATERIALIZED (SELECT InactiveDays, BuiltInServiceAccountPatterns AS Builtin FROM Licence_ActivitySetting),
     uk AS MATERIALIZED (SELECT lower(trim(UserPrincipalName)) AS K FROM Entra_User_Current WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL
                         UNION SELECT lower(trim(UserPrincipalName)) FROM Exo_Mailbox_Current WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL),
     ra AS MATERIALIZED (SELECT MAX(substr(Report_Refresh_Date, 1, 10)) AS D FROM Report_ActiveUserDetail_Current),
     rm AS MATERIALIZED (SELECT MAX(substr(Report_Refresh_Date, 1, 10)) AS D FROM Report_MailboxUsageDetail_Current),
     rt AS MATERIALIZED (SELECT MAX(substr(Report_Refresh_Date, 1, 10)) AS D FROM Report_TeamsUserActivityDetail_Current),
     ev AS MATERIALIZED (
         SELECT K, MAX(Mail) AS Mail, MAX(Teams) AS Teams, MAX(OneDrive) AS OneDrive, MAX(SharePoint) AS SharePoint, COUNT(*) AS Rows_
         FROM (SELECT lower(trim(User_Principal_Name)) AS K,
                      CASE WHEN Exchange_Last_Activity_Date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(Exchange_Last_Activity_Date, 1, 10) || '~' || COALESCE(substr(NULLIF(Report_Refresh_Date, ''), 1, 10), (SELECT D FROM ra), substr(Exchange_Last_Activity_Date, 1, 10)) END AS Mail,
                      CASE WHEN Teams_Last_Activity_Date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(Teams_Last_Activity_Date, 1, 10) || '~' || COALESCE(substr(NULLIF(Report_Refresh_Date, ''), 1, 10), (SELECT D FROM ra), substr(Teams_Last_Activity_Date, 1, 10)) END AS Teams,
                      CASE WHEN OneDrive_Last_Activity_Date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(OneDrive_Last_Activity_Date, 1, 10) || '~' || COALESCE(substr(NULLIF(Report_Refresh_Date, ''), 1, 10), (SELECT D FROM ra), substr(OneDrive_Last_Activity_Date, 1, 10)) END AS OneDrive,
                      CASE WHEN SharePoint_Last_Activity_Date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(SharePoint_Last_Activity_Date, 1, 10) || '~' || COALESCE(substr(NULLIF(Report_Refresh_Date, ''), 1, 10), (SELECT D FROM ra), substr(SharePoint_Last_Activity_Date, 1, 10)) END AS SharePoint
               FROM Report_ActiveUserDetail_Current WHERE lower(trim(User_Principal_Name)) IN (SELECT K FROM uk) AND lower(COALESCE(Is_Deleted, '')) <> 'true'
               UNION ALL
               SELECT lower(trim(User_Principal_Name)),
                      CASE WHEN Last_Activity_Date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(Last_Activity_Date, 1, 10) || '~' || COALESCE(substr(NULLIF(Report_Refresh_Date, ''), 1, 10), (SELECT D FROM rm), substr(Last_Activity_Date, 1, 10)) END, NULL, NULL, NULL
               FROM Report_MailboxUsageDetail_Current WHERE lower(trim(User_Principal_Name)) IN (SELECT K FROM uk)
               UNION ALL
               SELECT lower(trim(User_Principal_Name)), NULL,
                      CASE WHEN Last_Activity_Date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(Last_Activity_Date, 1, 10) || '~' || COALESCE(substr(NULLIF(Report_Refresh_Date, ''), 1, 10), (SELECT D FROM rt), substr(Last_Activity_Date, 1, 10)) END, NULL, NULL
               FROM Report_TeamsUserActivityDetail_Current WHERE lower(trim(User_Principal_Name)) IN (SELECT K FROM uk) AND lower(COALESCE(Is_Deleted, '')) <> 'true'
)
         GROUP BY K),
     sm AS MATERIALIZED (SELECT lower(trim(Mailbox)) AS K, NULLIF(MAX(MAX(CASE WHEN LastUserActionTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(LastUserActionTime, 1, 10) ELSE '' END,
                                                          CASE WHEN LastInteractionTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(LastInteractionTime, 1, 10) ELSE '' END)), '') AS D
                         FROM Exo_MailboxStatistics_Current WHERE Archive IN (0, '0') AND lower(trim(Mailbox)) IN (SELECT K FROM uk) GROUP BY lower(trim(Mailbox))),
     fs AS MATERIALIZED (
         SELECT (SELECT COUNT(*) FROM Report_ActiveUserDetail_Current) AS AuRows,      (SELECT COUNT(*) FROM Report_ActiveUserDetail_Current WHERE lower(trim(User_Principal_Name)) IN (SELECT K FROM uk)) AS AuKeyed,
                (SELECT D FROM ra) AS AuAsOf,
                (SELECT COUNT(*) FROM Report_MailboxUsageDetail_Current) AS MuRows,    (SELECT COUNT(*) FROM Report_MailboxUsageDetail_Current WHERE lower(trim(User_Principal_Name)) IN (SELECT K FROM uk)) AS MuKeyed,
                (SELECT D FROM rm) AS MuAsOf,
                (SELECT COUNT(*) FROM Report_TeamsUserActivityDetail_Current) AS TuRows, (SELECT COUNT(*) FROM Report_TeamsUserActivityDetail_Current WHERE lower(trim(User_Principal_Name)) IN (SELECT K FROM uk)) AS TuKeyed,
                (SELECT D FROM rt) AS TuAsOf),
     fx AS MATERIALIZED (
         SELECT AuRows + MuRows + TuRows AS AnyRows, AuKeyed + MuKeyed + TuKeyed AS AnyKeyed,
                MAX(COALESCE(AuAsOf, ''), COALESCE(MuAsOf, ''), COALESCE(TuAsOf, '')) AS AsOf,
                NULLIF(rtrim(CASE WHEN AuKeyed > 0 THEN 'Microsoft 365 usage report, one row per user (data as of ' || COALESCE(AuAsOf, 'unknown') || '); ' ELSE '' END
                          || CASE WHEN MuKeyed > 0 THEN 'Mailbox usage report (data as of ' || COALESCE(MuAsOf, 'unknown') || '); ' ELSE '' END
                          || CASE WHEN TuKeyed > 0 THEN 'Teams user activity report (data as of ' || COALESCE(TuAsOf, 'unknown') || '); ' ELSE '' END, '; '), '') AS Source
         FROM fs),
     ax AS MATERIALIZED (
         SELECT 'upn' AS Kind, lower(trim(Value)) AS V, NULL AS P, COALESCE(NULLIF(trim(Note), ''), 'listed in Setup_ActivityExempt') AS Why
         FROM Setup_ActivityExempt WHERE lower(trim(Kind)) IN ('userprincipalname', 'upn') AND NULLIF(trim(Value), '') IS NOT NULL
         UNION ALL
         SELECT 'dept', lower(trim(Value)), NULL, COALESCE(NULLIF(trim(Note), ''), 'department ' || trim(Value) || ' in Setup_ActivityExempt')
         FROM Setup_ActivityExempt WHERE lower(trim(Kind)) = 'department' AND NULLIF(trim(Value), '') IS NOT NULL
         UNION ALL
         SELECT 'pat', NULL, replace(replace(replace(replace(lower(trim(Value)), '\', '\\'), '%', '\%'), '_', '\_'), '*', '%'), COALESCE(NULLIF(trim(Note), ''), 'name pattern ' || trim(Value) || ' in Setup_ActivityExempt')
         FROM Setup_ActivityExempt WHERE lower(trim(Kind)) IN ('namepattern', 'pattern') AND NULLIF(trim(Value), '') IS NOT NULL
         UNION ALL
         SELECT 'pat', NULL, p, 'service account name (built-in pattern ' || replace(replace(p, '\', ''), '%', '*') || ')'
         FROM (SELECT 'svc%' AS p UNION ALL SELECT 'service%' UNION ALL SELECT 'sa-%' UNION ALL SELECT 'sa\_%' UNION ALL SELECT 'noreply%' UNION ALL SELECT 'no-reply%' UNION ALL SELECT 'donotreply%')
         WHERE (SELECT Builtin FROM st) = 1),
     mi AS MATERIALIZED (SELECT lower(ExternalDirectoryObjectId) AS K, lower(trim(UserPrincipalName)) AS Upn, RecipientTypeDetails AS T FROM Exo_Mailbox_Current WHERE NULLIF(ExternalDirectoryObjectId, '') IS NOT NULL),
     mu AS MATERIALIZED (SELECT lower(trim(UserPrincipalName)) AS K, MIN(RecipientTypeDetails) AS T FROM Exo_Mailbox_Current WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL GROUP BY lower(trim(UserPrincipalName))),
     a AS (SELECT u.Id AS UserId, lower(u.Id) AS ObjectKey, u.UserPrincipalName AS Upn, COALESCE(NULLIF(trim(u.UserType), ''), 'Member') AS UserType,
                  lower(trim(u.UserPrincipalName)) AS K1, COALESCE(mi.Upn, lower(trim(u.UserPrincipalName))) AS K2, COALESCE(mi.T, mu.T) AS MbType,
                  lower(COALESCE(u.DisplayName, '')) AS Dn, lower(COALESCE(u.Department, '')) AS Dp,
                  lower(substr(COALESCE(u.UserPrincipalName, '') || '@', 1, instr(COALESCE(u.UserPrincipalName, '') || '@', '@') - 1)) AS Local
           FROM Entra_User_Current u LEFT JOIN mi ON mi.K = lower(u.Id) LEFT JOIN mu ON mi.K IS NULL AND mu.K = lower(trim(u.UserPrincipalName)) WHERE u.Id IS NOT NULL),
     b AS (SELECT a.*,
                  NULLIF(MAX(COALESCE(e1.Mail, ''), COALESCE(e2.Mail, '')), '') AS Mail, NULLIF(MAX(COALESCE(e1.Teams, ''), COALESCE(e2.Teams, '')), '') AS Teams,
                  NULLIF(MAX(COALESCE(e1.OneDrive, ''), COALESCE(e2.OneDrive, '')), '') AS OneDrive, NULLIF(MAX(COALESCE(e1.SharePoint, ''), COALESCE(e2.SharePoint, '')), '') AS SharePoint,
                  NULLIF(MAX(COALESCE(s1.D, ''), COALESCE(s2.D, '')), '') AS StatsDate,
                  CASE WHEN e1.K IS NOT NULL OR e2.K IS NOT NULL THEN 1 ELSE 0 END AS Listed,
                  CASE WHEN lower(COALESCE(a.MbType, '')) IN ('sharedmailbox', 'roommailbox', 'equipmentmailbox', 'schedulingmailbox') THEN 'a ' || a.MbType
                       ELSE (SELECT x.Why FROM ax x WHERE (x.Kind = 'upn' AND x.V = a.K1) OR (x.Kind = 'dept' AND x.V = a.Dp AND a.Dp <> '')
                                                       OR (x.Kind = 'pat' AND (a.Local LIKE x.P ESCAPE '\' OR a.Dn LIKE x.P ESCAPE '\')) LIMIT 1) END AS NaWhy
           FROM a LEFT JOIN ev e1 ON e1.K = a.K1 LEFT JOIN ev e2 ON e2.K = a.K2 AND a.K2 <> a.K1 LEFT JOIN sm s1 ON s1.K = a.K1 LEFT JOIN sm s2 ON s2.K = a.K2 AND a.K2 <> a.K1),
     c AS (SELECT b.*, NULLIF(MAX(COALESCE(Mail, ''), COALESCE(Teams, ''), COALESCE(OneDrive, ''), COALESCE(SharePoint, '')), '') AS LastKey FROM b),
     d AS (SELECT c.*, substr(LastKey, 1, 10) AS Last, substr(LastKey, 12, 10) AS AsOf FROM c)
SELECT d.UserId AS DirectoryId, d.ObjectKey AS ObjectKey, d.Upn AS UserPrincipalName, d.UserType AS UserType, d.MbType AS ExchangeRecipientType,
       substr(d.Mail, 1, 10) AS ExchangeLastActivity, substr(d.Teams, 1, 10) AS TeamsLastActivity, substr(d.OneDrive, 1, 10) AS OneDriveLastActivity,
       substr(d.SharePoint, 1, 10) AS SharePointLastActivity, d.StatsDate AS ExchangeStatsLastActivity,
       d.Last AS LastActivityUtc,
       CASE WHEN d.LastKey IS NULL THEN NULL WHEN d.Mail = d.LastKey THEN 'Exchange' WHEN d.Teams = d.LastKey THEN 'Teams' WHEN d.OneDrive = d.LastKey THEN 'OneDrive'
            ELSE 'SharePoint' END AS LastActivityService,
       CASE WHEN d.LastKey IS NULL THEN NULL ELSE CAST(julianday(d.AsOf) - julianday(d.Last) AS INTEGER) END AS DaysSinceActivity,
       CASE WHEN d.NaWhy IS NOT NULL THEN 'Not applicable'
            WHEN fx.AnyRows = 0 THEN 'Not known'
            WHEN fx.AnyKeyed = 0 THEN NULL
            WHEN d.LastKey IS NULL AND d.Listed = 0 THEN 'Not known'
            WHEN d.LastKey IS NULL THEN 'No use recorded'
            WHEN julianday(d.AsOf) - julianday(d.Last) > st.InactiveDays THEN 'No recent use' ELSE 'Used' END AS ActivityState,
       CASE WHEN d.NaWhy IS NOT NULL THEN 'Use of the services by a person is not expected: ' || d.NaWhy
            WHEN fx.AnyRows = 0 THEN 'usage reports not collected'
            WHEN fx.AnyKeyed > 0 AND d.LastKey IS NULL AND d.Listed = 0 THEN 'not listed in Microsoft''s usage reports' END AS ActivityReason,
       CASE WHEN d.NaWhy IS NOT NULL OR fx.AnyRows = 0 OR fx.AnyKeyed = 0 THEN NULL
            WHEN d.LastKey IS NULL AND d.Listed = 0 THEN 'Not listed in Microsoft''s usage reports as of ' || COALESCE(NULLIF(fx.AsOf, ''), 'an unknown date') || ': not known'
            WHEN d.LastKey IS NULL THEN 'No use of Exchange, Teams, SharePoint or OneDrive recorded in Microsoft''s usage report as of ' || COALESCE(NULLIF(fx.AsOf, ''), 'an unknown date')
            ELSE 'Last recorded use of ' || CASE WHEN d.Mail = d.LastKey THEN 'Exchange' WHEN d.Teams = d.LastKey THEN 'Teams' WHEN d.OneDrive = d.LastKey THEN 'OneDrive' ELSE 'SharePoint' END
                 || ' on ' || d.Last || ' in Microsoft''s usage report as of ' || d.AsOf END AS ActivityNote,
       d.Listed AS ListedInReports, fx.Source AS ActivitySource, st.InactiveDays AS InactiveDays,
       CASE WHEN fx.AnyKeyed = 0 THEN NULL ELSE COALESCE(d.AsOf, NULLIF(fx.AsOf, '')) END AS ActivityAsOfUtc
FROM d CROSS JOIN st CROSS JOIN fx;

-- The status of the feeds that record use, one row: how many rows they carry, how many of those match an account, the newest refresh date, and one sentence when the reports hide the names.
--   AccountsNotListed   accounts that are 'Not known' because no report lists them (guests and unlicensed accounts mostly).
--   ActiveUsersAsOfUtc, ExchangeReportAsOfUtc, TeamsReportAsOfUtc   the refresh date of each usage report (the date its data is as of).  ReportsAsOfUtc  the newest of them.
--   ReportsLoadedUtc   the date the newest complete load of the three report feeds ended (graph-report-active-users, graph-report-mailbox-usage, graph-report-teams-user-activity).
--   ReportsLagDays     whole days between ReportsAsOfUtc and ReportsLoadedUtc: how far behind the data was when it was collected (Microsoft: 2 to 8 days). Shown beside every figure of use, so that no age is read as if it counted to the day of the load.
--   Note   empty normally. When the feeds have rows and none of them matches any account (the user principal names are not addresses, or belong to nobody: the tenant conceals user names in the reports)
--          it says so and names the setting to switch off; every column of recorded use in Licence_Activity is then NULL.
DROP VIEW IF EXISTS Licence_ActivityStatus;
CREATE VIEW Licence_ActivityStatus AS
WITH uk AS MATERIALIZED (SELECT lower(trim(UserPrincipalName)) AS K FROM Entra_User_Current WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL
                         UNION SELECT lower(trim(UserPrincipalName)) FROM Exo_Mailbox_Current WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL),
     x AS MATERIALIZED (SELECT (SELECT COUNT(*) FROM Report_ActiveUserDetail_Current) + (SELECT COUNT(*) FROM Report_MailboxUsageDetail_Current) + (SELECT COUNT(*) FROM Report_TeamsUserActivityDetail_Current) AS ReportRows,
                               (SELECT COUNT(*) FROM Report_ActiveUserDetail_Current WHERE lower(trim(User_Principal_Name)) IN (SELECT K FROM uk))
                             + (SELECT COUNT(*) FROM Report_MailboxUsageDetail_Current WHERE lower(trim(User_Principal_Name)) IN (SELECT K FROM uk))
                             + (SELECT COUNT(*) FROM Report_TeamsUserActivityDetail_Current WHERE lower(trim(User_Principal_Name)) IN (SELECT K FROM uk)) AS ReportRowsMatched,
                               (SELECT MAX(substr(Report_Refresh_Date, 1, 10)) FROM Report_ActiveUserDetail_Current) AS Au, (SELECT MAX(substr(Report_Refresh_Date, 1, 10)) FROM Report_MailboxUsageDetail_Current) AS Mu,
                               (SELECT MAX(substr(Report_Refresh_Date, 1, 10)) FROM Report_TeamsUserActivityDetail_Current) AS Tu,
                               (SELECT substr(MAX(EndedUtc), 1, 10) FROM Load WHERE Feed IN ('graph-report-active-users', 'graph-report-mailbox-usage', 'graph-report-teams-user-activity') AND Status = 'Complete') AS LoadedOn),
     y AS MATERIALIZED (SELECT x.*, NULLIF(MAX(COALESCE(Au, ''), COALESCE(Mu, ''), COALESCE(Tu, '')), '') AS AsOf FROM x)
SELECT ReportRows AS ReportRows, ReportRowsMatched AS ReportRowsMatched, AsOf AS ReportsAsOfUtc,
       Au AS ActiveUsersAsOfUtc, Mu AS ExchangeReportAsOfUtc, Tu AS TeamsReportAsOfUtc, LoadedOn AS ReportsLoadedUtc,
       CASE WHEN AsOf IS NULL OR LoadedOn IS NULL THEN NULL ELSE CAST(julianday(LoadedOn) - julianday(AsOf) AS INTEGER) END AS ReportsLagDays,
       (SELECT COUNT(*) FROM Licence_Activity WHERE ActivityState = 'Not known' AND ActivityReason LIKE 'not listed%') AS AccountsNotListed,
       CASE WHEN ReportRows > 0 AND ReportRowsMatched = 0
            THEN 'The usage reports hide the user names, so activity cannot be matched to accounts: switch off "Display concealed user, group, and site names in all reports" in the Microsoft 365 admin center (Settings, Org settings, Services, Reports).' END AS Note
FROM y;
-- ===== The open list and the findings loop (docs\reports.md, "The findings loop") =====
-- Licence_Action is the contract view: the findings that need doing now. Licence_ActionAll (above) is every finding of the rules that are evaluated, a rule in observe mode
-- included (Mode 'Observe' in Licence_Rule: the value observe in the Enabled column of Setup_LicenceRule). This view leaves the observed rules out, and the findings the pack could not judge (Licence_ActionUnknown); the engine reads
-- Licence_ActionAll for the history of findings, Mgg_FindingState. The eight columns are the contract's and do not change.
DROP VIEW IF EXISTS Licence_Action;
CREATE VIEW Licence_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo,
       -- The last two columns: RuleTitle (the title of the rule, Licence_Rule.Title) and ObjectTypeName (the object type in words: 'Licence', 'User account', 'Licensing group', 'Licence family', 'Do-not-delete entry'; another value as landed).
       rt.Title AS RuleTitle,
       CASE WHEN NULLIF(a.ObjectType, '') IS NULL THEN 'Not known' WHEN a.ObjectType = 'Licence' THEN 'Licence' WHEN a.ObjectType = 'User' THEN 'User account' WHEN a.ObjectType = 'Group' THEN 'Licensing group' WHEN a.ObjectType = 'Family' THEN 'Licence family' WHEN a.ObjectType = 'DoNotDelete' THEN 'Do-not-delete entry' ELSE a.ObjectType END AS ObjectTypeName
FROM Licence_ActionAll AS a
LEFT JOIN Licence_Rule AS rt ON rt.Rule = a.Rule
WHERE COALESCE(rt.Mode, '') <> 'Observe'
  AND (a.Rule, a.ObjectType, a.ObjectKey) NOT IN (SELECT Rule, ObjectType, ObjectKey FROM Licence_ActionUnknown)
  -- an active exception (Setup_Exception) accepts the finding: not one to do, as in the engine's open list (Mgg_Action); it stays in <Prefix>_ActionAll and in the exception lists (round 16, ask 49)
  AND NOT EXISTS (SELECT 1 FROM Mgg_ExceptionActive AS e WHERE e.Pack = a.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = a.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = a.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND a.ObjectName LIKE e.LikePattern ESCAPE '\')));
