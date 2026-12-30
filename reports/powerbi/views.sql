-- Power BI report views: what is shared beyond its workspace and who stands behind it. Two kinds of exposure, never mixed:
--   Internet      the item is PUBLISHED TO THE WEB: anyone on the internet can open it, no sign-in.
--   Organisation  a LINK SHARED WITH THE WHOLE ORGANISATION: an internal link, reached with an account of the tenant.
-- Reads (their _Current views): PowerBi_PublishedToWeb (feed powerbi-published-to-web), PowerBi_SharedToOrg (feed powerbi-shared-to-org), PowerBi_ScanWorkspace,
--   PowerBi_ScanReport, PowerBi_ScanDataset, PowerBi_ScanWorkspaceUser (feed powerbi-scan), PowerBi_Capacity (feed powerbi-capacities), Entra_User (feed graph-users, to tell
--   the state of the person who owns a link or a workspace), the setup table Setup_PowerBiRule, and the engine table Load (the first date an item was seen).
-- Every landing table and column read here is declared in landing-tables.txt, so every view is readable on a store where no feed has run.
--
-- THE LINK OWNER. The sharer of a published item or a shared link is the owner of the LINK (an object the product may name). It is not "who did something": nothing here says who
--   opened what, and no view uses a last-opened or a usage date of a person. The sharer is read identifier first (the identifier is always there; the mail can be absent for a guest,
--   a deleted account or a service principal), then the directory id (graphId), then the display name and the mail.
--   OwnerState (people only; a group or an application that owns a link has no state):
--     Disabled  the account is disabled in the directory     Gone     the directory users are loaded and do not hold the person
--     Guest     a guest account (UserType Guest)            Active   an enabled member account        NULL  cannot be told (the directory users are not loaded)
--   The person is found by the directory id, else by the identifier read as a user principal name.
--
-- THE SCAN CANNOT ALWAYS PLACE AN ITEM. An item that is shared is placed in a workspace by its id among the scanned reports (the id of the report, else the original report of an
--   app copy), the scanned datasets and the scanned workspaces. An item the scan did not return (a dashboard, a dataflow, a workspace the scan has not reached yet, a scan that never
--   completed) is PlacedState 'Workspace not scanned': the workspace is empty, never guessed from the name.
-- Only complete loads show: the scan tables are the _Current views of the newest Complete load, and a partial scan (a load that ended Failed) leaves the previous complete one in place.

-- Link owners of the items published to the web, one row per item and sharer. FirstSeenUtc: the start of the oldest Complete load of the feed that held the item (the loads the store still keeps).
DROP VIEW IF EXISTS PowerBi_WebLink;
CREATE VIEW PowerBi_WebLink AS
WITH l AS MATERIALIZED (SELECT * FROM PowerBi_PublishedToWeb_Current),
     k AS MATERIALIZED (SELECT CASE WHEN EXISTS (SELECT 1 FROM Entra_User_Current) THEN 1 ELSE 0 END AS Loaded),
     fs AS MATERIALIZED (SELECT lower(trim(h.ArtifactId)) AS K, MIN(ld.StartedUtc) AS FirstSeenUtc
                         FROM PowerBi_PublishedToWeb h JOIN "Load" ld ON ld.LoadId = h._LoadId AND ld.Status = 'Complete' GROUP BY lower(trim(h.ArtifactId)))
SELECT 'Internet' AS Exposure, lower(trim(l.ArtifactId)) AS ArtifactKey, l.ArtifactId AS ArtifactId, l.ArtifactName AS ArtifactName, l.ArtifactType AS ArtifactType,
       l.AccessRight AS AccessRight, l.ShareType AS ShareType,
       l.SharerIdentifier AS OwnerIdentifier, l.SharerGraphId AS OwnerGraphId, l.SharerDisplayName AS OwnerName, l.SharerMail AS OwnerMail, l.SharerPrincipalType AS OwnerPrincipalType,
       CASE WHEN lower(COALESCE(l.SharerPrincipalType, '')) = 'user' THEN 1 ELSE 0 END AS OwnerIsPerson,
       COALESCE(lower(l.SharerGraphId), lower(COALESCE(u1.Id, u2.Id)), lower(l.SharerIdentifier)) AS OwnerKey,
       CASE WHEN lower(COALESCE(l.SharerPrincipalType, '')) <> 'user' THEN NULL
            WHEN COALESCE(u1.Id, u2.Id) IS NOT NULL THEN
                 CASE WHEN COALESCE(u1.AccountEnabled, u2.AccountEnabled) IN (0, '0', 'false', 'False') THEN 'Disabled'
                      WHEN lower(COALESCE(u1.UserType, u2.UserType, '')) = 'guest' THEN 'Guest' ELSE 'Active' END
            WHEN (SELECT Loaded FROM k) = 1 THEN 'Gone' END AS OwnerState,
       fs.FirstSeenUtc AS FirstSeenUtc
FROM l
LEFT JOIN Entra_User_Current u1 ON u1.Id = l.SharerGraphId COLLATE NOCASE
LEFT JOIN Entra_User_Current u2 ON u2.UserPrincipalName = l.SharerIdentifier COLLATE NOCASE AND u1.Id IS NULL
LEFT JOIN fs ON fs.K = lower(trim(l.ArtifactId));

-- Link owners of the items shared by a link with the whole organisation, one row per item and sharer. The same columns as PowerBi_WebLink; Exposure 'Organisation'.
DROP VIEW IF EXISTS PowerBi_OrgLink;
CREATE VIEW PowerBi_OrgLink AS
WITH l AS MATERIALIZED (SELECT * FROM PowerBi_SharedToOrg_Current),
     k AS MATERIALIZED (SELECT CASE WHEN EXISTS (SELECT 1 FROM Entra_User_Current) THEN 1 ELSE 0 END AS Loaded),
     fs AS MATERIALIZED (SELECT lower(trim(h.ArtifactId)) AS K, MIN(ld.StartedUtc) AS FirstSeenUtc
                         FROM PowerBi_SharedToOrg h JOIN "Load" ld ON ld.LoadId = h._LoadId AND ld.Status = 'Complete' GROUP BY lower(trim(h.ArtifactId)))
SELECT 'Organisation' AS Exposure, lower(trim(l.ArtifactId)) AS ArtifactKey, l.ArtifactId AS ArtifactId, l.ArtifactName AS ArtifactName, l.ArtifactType AS ArtifactType,
       l.AccessRight AS AccessRight, l.ShareType AS ShareType,
       l.SharerIdentifier AS OwnerIdentifier, l.SharerGraphId AS OwnerGraphId, l.SharerDisplayName AS OwnerName, l.SharerMail AS OwnerMail, l.SharerPrincipalType AS OwnerPrincipalType,
       CASE WHEN lower(COALESCE(l.SharerPrincipalType, '')) = 'user' THEN 1 ELSE 0 END AS OwnerIsPerson,
       COALESCE(lower(l.SharerGraphId), lower(COALESCE(u1.Id, u2.Id)), lower(l.SharerIdentifier)) AS OwnerKey,
       CASE WHEN lower(COALESCE(l.SharerPrincipalType, '')) <> 'user' THEN NULL
            WHEN COALESCE(u1.Id, u2.Id) IS NOT NULL THEN
                 CASE WHEN COALESCE(u1.AccountEnabled, u2.AccountEnabled) IN (0, '0', 'false', 'False') THEN 'Disabled'
                      WHEN lower(COALESCE(u1.UserType, u2.UserType, '')) = 'guest' THEN 'Guest' ELSE 'Active' END
            WHEN (SELECT Loaded FROM k) = 1 THEN 'Gone' END AS OwnerState,
       fs.FirstSeenUtc AS FirstSeenUtc
FROM l
LEFT JOIN Entra_User_Current u1 ON u1.Id = l.SharerGraphId COLLATE NOCASE
LEFT JOIN Entra_User_Current u2 ON u2.UserPrincipalName = l.SharerIdentifier COLLATE NOCASE AND u1.Id IS NULL
LEFT JOIN fs ON fs.K = lower(trim(l.ArtifactId));

-- The people with a right on a scanned workspace, one row per workspace and principal. AccessRight as the scan gives it (Admin, Member, Contributor, Viewer);
-- IsOwner = 1 for Admin. PersonState as for the link owner (a group or an application has no state). Only what the scan returned: the rights a person holds on a single report are not collected.
DROP VIEW IF EXISTS PowerBi_WorkspaceUser;
CREATE VIEW PowerBi_WorkspaceUser AS
WITH w AS MATERIALIZED (SELECT * FROM PowerBi_ScanWorkspaceUser_Current),
     k AS MATERIALIZED (SELECT CASE WHEN EXISTS (SELECT 1 FROM Entra_User_Current) THEN 1 ELSE 0 END AS Loaded)
SELECT lower(trim(w.WorkspaceId)) AS WorkspaceKey, w.WorkspaceId AS WorkspaceId, w.Identifier AS Identifier, w.GraphId AS GraphId, w.DisplayName AS DisplayName, w.Mail AS Mail,
       w.PrincipalType AS PrincipalType, w.UserType AS UserType, w.AccessRight AS AccessRight,
       CASE WHEN lower(COALESCE(w.AccessRight, '')) = 'admin' THEN 1 ELSE 0 END AS IsOwner,
       CASE WHEN lower(COALESCE(w.PrincipalType, '')) = 'user' THEN 1 ELSE 0 END AS IsPerson,
       COALESCE(lower(w.GraphId), lower(COALESCE(u1.Id, u2.Id)), lower(w.Identifier)) AS PersonKey,
       CASE WHEN lower(COALESCE(w.PrincipalType, '')) <> 'user' THEN NULL
            WHEN COALESCE(u1.Id, u2.Id) IS NOT NULL THEN
                 CASE WHEN COALESCE(u1.AccountEnabled, u2.AccountEnabled) IN (0, '0', 'false', 'False') THEN 'Disabled'
                      WHEN lower(COALESCE(u1.UserType, u2.UserType, w.UserType, '')) = 'guest' THEN 'Guest' ELSE 'Active' END
            WHEN (SELECT Loaded FROM k) = 1 THEN 'Gone' END AS PersonState
FROM w
LEFT JOIN Entra_User_Current u1 ON u1.Id = w.GraphId COLLATE NOCASE
LEFT JOIN Entra_User_Current u2 ON u2.UserPrincipalName = w.Identifier COLLATE NOCASE AND u1.Id IS NULL;

-- One row per scanned workspace with its capacity and its owners. Kind: Shared, Personal (the personal workspace of a person) or Other, as the scan type says.
--   Owners = rows with the right Admin. OwnersOk = owners that are not known to be disabled or gone (a group or an application, a guest, an active person, or a person whose state cannot be told).
--   UsersCollected = 1 when the scan returned workspace users at all in this load (without them "no owner" cannot be said).
DROP VIEW IF EXISTS PowerBi_WorkspaceDetail;
CREATE VIEW PowerBi_WorkspaceDetail AS
WITH o AS MATERIALIZED (SELECT WorkspaceKey, COUNT(*) AS Owners,
                               SUM(CASE WHEN IsPerson = 1 AND PersonState IN ('Disabled', 'Gone') THEN 0 ELSE 1 END) AS OwnersOk,
                               SUM(CASE WHEN IsPerson = 1 AND PersonState IN ('Disabled', 'Gone') THEN 1 ELSE 0 END) AS OwnersLost
                        FROM PowerBi_WorkspaceUser WHERE IsOwner = 1 GROUP BY WorkspaceKey),
     k AS MATERIALIZED (SELECT CASE WHEN EXISTS (SELECT 1 FROM PowerBi_ScanWorkspaceUser_Current) THEN 1 ELSE 0 END AS Collected)
SELECT lower(trim(w.WorkspaceId)) AS WorkspaceKey, w.WorkspaceId AS WorkspaceId, w.Name AS WorkspaceName, w.Type AS Type, w.Kind AS Kind, w.State AS State,
       w.CapacityId AS CapacityId, c.DisplayName AS CapacityName, c.Sku AS CapacitySku, c.Region AS CapacityRegion, c.State AS CapacityState,
       w.IsOnDedicatedCapacity AS IsOnDedicatedCapacity, w.IsReadOnly AS IsReadOnly,
       w.ReportCount AS ReportCount, w.DatasetCount AS DatasetCount, w.UserCount AS UserCount,
       COALESCE(o.Owners, 0) AS Owners, COALESCE(o.OwnersOk, 0) AS OwnersOk, COALESCE(o.OwnersLost, 0) AS OwnersLost, (SELECT Collected FROM k) AS UsersCollected,
       CASE WHEN w.IsOnDedicatedCapacity IN (1, '1', 'true', 'True') THEN 'Yes' WHEN w.IsOnDedicatedCapacity IN (0, '0', 'false', 'False') THEN 'No' ELSE 'Not known' END AS IsOnDedicatedCapacityLabel,
       COALESCE(c.DisplayName, CASE WHEN w.IsOnDedicatedCapacity IN (1, '1', 'true', 'True') THEN 'Capacity not known' ELSE 'No dedicated capacity' END) AS CapacityLabel
FROM PowerBi_ScanWorkspace_Current w
LEFT JOIN PowerBi_Capacity_Current c ON c.CapacityId = w.CapacityId COLLATE NOCASE
LEFT JOIN o ON o.WorkspaceKey = lower(trim(w.WorkspaceId));

-- One row per scanned report with its workspace. SensitivityLabelId is the label id as the scan gives it (the name is not read). DatasetWorkspaceId only when the dataset is in another workspace.
DROP VIEW IF EXISTS PowerBi_ReportDetail;
CREATE VIEW PowerBi_ReportDetail AS
SELECT lower(trim(r.ReportId)) AS ReportKey, r.ReportId AS ReportId, r.Name AS ReportName, r.ReportType AS ReportType, r.Format AS Format,
       r.DatasetId AS DatasetId, r.DatasetWorkspaceId AS DatasetWorkspaceId, r.SensitivityLabelId AS SensitivityLabelId, r.OriginalReportId AS OriginalReportId, r.AppId AS AppId,
       lower(trim(r.WorkspaceId)) AS WorkspaceKey, w.WorkspaceName AS WorkspaceName, w.Kind AS WorkspaceKind, w.CapacityId AS CapacityId, w.CapacityName AS CapacityName
FROM PowerBi_ScanReport_Current r
LEFT JOIN (SELECT * FROM PowerBi_WorkspaceDetail) w ON w.WorkspaceKey = lower(trim(r.WorkspaceId));

-- THE EXPOSURE: every shared item and link owner, the two kinds side by side (Exposure says which), placed in its workspace and capacity by the item id.
--   PlacedState  'Placed' (the scan returned the item) or 'Workspace not scanned' (it did not: nothing is guessed).
--   FirstSeenUtc the start of the oldest Complete load that held the item, of the feed of its own kind.
DROP VIEW IF EXISTS PowerBi_Exposure;
CREATE VIEW PowerBi_Exposure AS
WITH x AS MATERIALIZED (
         SELECT Exposure, ArtifactKey, ArtifactId, ArtifactName, ArtifactType, AccessRight, ShareType, OwnerIdentifier, OwnerGraphId, OwnerName, OwnerMail, OwnerPrincipalType,
                OwnerIsPerson, OwnerKey, OwnerState, FirstSeenUtc FROM PowerBi_WebLink
         UNION ALL
         SELECT Exposure, ArtifactKey, ArtifactId, ArtifactName, ArtifactType, AccessRight, ShareType, OwnerIdentifier, OwnerGraphId, OwnerName, OwnerMail, OwnerPrincipalType,
                OwnerIsPerson, OwnerKey, OwnerState, FirstSeenUtc FROM PowerBi_OrgLink),
     c AS MATERIALIZED (
         SELECT lower(trim(ReportId)) AS K, lower(trim(WorkspaceId)) AS W, 1 AS Pri FROM PowerBi_ScanReport_Current
         UNION ALL SELECT lower(trim(OriginalReportId)), lower(trim(WorkspaceId)), 2 FROM PowerBi_ScanReport_Current WHERE OriginalReportId IS NOT NULL AND trim(OriginalReportId) <> ''
         UNION ALL SELECT lower(trim(DatasetId)), lower(trim(WorkspaceId)), 3 FROM PowerBi_ScanDataset_Current
         UNION ALL SELECT lower(trim(WorkspaceId)), lower(trim(WorkspaceId)), 4 FROM PowerBi_ScanWorkspace_Current),
     p AS MATERIALIZED (SELECT K, W FROM (SELECT K, W, ROW_NUMBER() OVER (PARTITION BY K ORDER BY Pri, W) AS Rn FROM c) WHERE Rn = 1),
     wd AS MATERIALIZED (SELECT * FROM PowerBi_WorkspaceDetail)
SELECT x.Exposure AS Exposure, x.ArtifactKey AS ArtifactKey, x.ArtifactId AS ArtifactId, x.ArtifactName AS ArtifactName, x.ArtifactType AS ArtifactType,
       x.AccessRight AS AccessRight, x.ShareType AS ShareType,
       x.OwnerIdentifier AS OwnerIdentifier, x.OwnerName AS OwnerName, x.OwnerMail AS OwnerMail, x.OwnerPrincipalType AS OwnerPrincipalType, x.OwnerKey AS OwnerKey, x.OwnerState AS OwnerState,
       CASE WHEN w.WorkspaceKey IS NULL THEN 'Workspace not scanned' ELSE 'Placed' END AS PlacedState,
       w.WorkspaceKey AS WorkspaceKey, w.WorkspaceName AS WorkspaceName, w.Kind AS WorkspaceKind, w.CapacityId AS CapacityId, w.CapacityName AS CapacityName, w.CapacitySku AS CapacitySku,
       w.IsOnDedicatedCapacity AS IsOnDedicatedCapacity, x.FirstSeenUtc AS FirstSeenUtc,
       COALESCE(NULLIF(trim(x.OwnerState), ''), CASE WHEN x.OwnerKey IS NULL THEN 'Application or group' ELSE 'Not known' END) AS OwnerStateLabel,
       COALESCE(w.WorkspaceName, 'Not scanned') AS WorkspaceLabel
FROM x
LEFT JOIN p ON p.K = x.ArtifactKey
LEFT JOIN wd w ON w.WorkspaceKey = p.W;

-- A few numbers for a page header, one row.
-- Not collected is not zero (round 15): a column that counts what a feed read is NULL while that feed has no completed load (never attempted, failed, only running), never 0. 8 of the 8 columns rest on a feed that way; the feeds each column rests on were found by making each feed of the pack never attempted in turn (tests\Test-NeverAttempted.ps1).
DROP VIEW IF EXISTS PowerBi_Counter;
CREATE VIEW PowerBi_Counter AS
WITH cm AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN Feed = 'powerbi-capacities' THEN Collected = 'none' END), 1) AS F1, COALESCE(MAX(CASE WHEN Feed = 'powerbi-published-to-web' THEN Collected = 'none' END), 1) AS F2, COALESCE(MAX(CASE WHEN Feed = 'powerbi-scan' THEN Collected = 'none' END), 1) AS F3, COALESCE(MAX(CASE WHEN Feed = 'powerbi-shared-to-org' THEN Collected = 'none' END), 1) AS F4 FROM Mgg_PackFreshness WHERE Pack = 'powerbi' AND Feed IS NOT NULL),
     cb AS MATERIALIZED (
SELECT (SELECT COUNT(DISTINCT ArtifactKey) FROM PowerBi_WebLink) AS PublishedToWeb,
       (SELECT COUNT(DISTINCT ArtifactKey) FROM PowerBi_OrgLink) AS SharedToOrganisation,
       (SELECT COUNT(DISTINCT Exposure || ArtifactKey) FROM PowerBi_Exposure WHERE PlacedState <> 'Placed') AS NotPlaced,
       (SELECT COUNT(*) FROM PowerBi_ScanWorkspace_Current) AS WorkspacesScanned,
       (SELECT COUNT(*) FROM PowerBi_ScanWorkspace_Current WHERE Kind = 'Personal') AS PersonalWorkspaces,
       (SELECT COUNT(*) FROM PowerBi_ScanReport_Current) AS ReportsScanned,
       (SELECT COUNT(*) FROM PowerBi_Capacity_Current) AS Capacities,
       (SELECT COUNT(DISTINCT Feed) FROM Load WHERE Status = 'Complete' AND Feed IN ('powerbi-published-to-web', 'powerbi-shared-to-org')) AS SharingListsCollected
)
SELECT CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."PublishedToWeb" END AS "PublishedToWeb",
       CASE WHEN cm.F4 = 1 THEN NULL ELSE cb."SharedToOrganisation" END AS "SharedToOrganisation",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."NotPlaced" END AS "NotPlaced",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."WorkspacesScanned" END AS "WorkspacesScanned",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."PersonalWorkspaces" END AS "PersonalWorkspaces",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."ReportsScanned" END AS "ReportsScanned",
       CASE WHEN cm.F1 = 1 THEN NULL ELSE cb."Capacities" END AS "Capacities",
       cb."SharingListsCollected" AS "SharingListsCollected"
FROM cb CROSS JOIN cm;

-- ===== Ownership (docs\reports.md, "The ownership contract") =====
-- One row per object and person who owns it. Objects: a LINK (the owner of a published or shared link is the person who made it; ObjectType 'Web link' or 'Organisation link', key web:<item id> or
-- org:<item id>) and a WORKSPACE (the owners are the people with the right Admin on it, where the scan collected them). Only people get a row (a group or an application that owns something is
-- not a person) and OwnerCount counts every owner of the object, people or not. PersonKey is the directory object id in lower case (the identifier when the sharer has no directory id).
-- PersonState as in the views above. Read by Mgg_Ownership.
DROP VIEW IF EXISTS PowerBi_Ownership;
CREATE VIEW PowerBi_Ownership AS
WITH l AS MATERIALIZED (
         SELECT 'Web link' AS ObjectType, 'web:' || ArtifactKey AS ObjectKey, COALESCE(ArtifactName, ArtifactId) || ' (published to the web)' AS ObjectName,
                OwnerKey, OwnerName, OwnerIdentifier, OwnerIsPerson, OwnerState FROM PowerBi_WebLink
         UNION ALL
         SELECT 'Organisation link', 'org:' || ArtifactKey, COALESCE(ArtifactName, ArtifactId) || ' (link shared with the whole organisation)',
                OwnerKey, OwnerName, OwnerIdentifier, OwnerIsPerson, OwnerState FROM PowerBi_OrgLink),
     ln AS MATERIALIZED (SELECT ObjectKey, COUNT(*) AS N FROM l GROUP BY ObjectKey),
     wu AS MATERIALIZED (SELECT WorkspaceKey, COUNT(*) AS N FROM PowerBi_WorkspaceUser WHERE IsOwner = 1 GROUP BY WorkspaceKey),
     wd AS MATERIALIZED (SELECT lower(trim(WorkspaceId)) AS WorkspaceKey, WorkspaceId, Name AS WorkspaceName, Kind FROM PowerBi_ScanWorkspace_Current),
     uo AS MATERIALIZED (SELECT * FROM PowerBi_WorkspaceUser WHERE IsOwner = 1 AND IsPerson = 1 AND PersonKey IS NOT NULL)
SELECT 'powerbi' AS Pack, l.ObjectType AS ObjectType, l.ObjectKey AS ObjectKey, l.ObjectName AS ObjectName, l.OwnerKey AS PersonKey,
       COALESCE(l.OwnerName, l.OwnerIdentifier) AS PersonName, l.OwnerState AS PersonState, ln.N AS OwnerCount, CASE WHEN ln.N = 1 THEN 1 ELSE 0 END AS IsSoleOwner
FROM l JOIN ln ON ln.ObjectKey = l.ObjectKey
WHERE l.OwnerIsPerson = 1 AND l.OwnerKey IS NOT NULL
UNION ALL
SELECT 'powerbi', CASE WHEN w.Kind = 'Personal' THEN 'Personal workspace' ELSE 'Workspace' END, w.WorkspaceKey, COALESCE(w.WorkspaceName, w.WorkspaceId),
       u.PersonKey, COALESCE(u.DisplayName, u.Identifier), u.PersonState, wu.N, CASE WHEN wu.N = 1 THEN 1 ELSE 0 END
FROM uo u
JOIN wd w ON w.WorkspaceKey = u.WorkspaceKey
JOIN wu ON wu.WorkspaceKey = u.WorkspaceKey;

-- ===== The findings =====
-- The findings PowerBi_Action can make, one row per rule: whether it is on and its priority (1 high, 2 medium, 3 low).
-- A row in setup-tables\PowerBiRule.csv (Rule, Enabled, Priority; rule name case ignored) changes the default: Enabled 0, no, false or off switches the rule off, observe evaluates it
-- and records it without listing it; Priority 1, 2 or 3 replaces the default. No row = the default. The last row of the file wins when a rule is listed twice.
DROP VIEW IF EXISTS PowerBi_Rule;
CREATE VIEW PowerBi_Rule AS
WITH d(Rule, DefaultPriority, Meaning) AS (VALUES
        ('published-to-web',   1, 'An item is published to the web: anyone on the internet can open it without signing in'),
        ('web-link-owner',     1, 'An item published to the web whose link owner is disabled, no longer in the directory or a guest'),
        ('shared-to-org',      3, 'An item is shared by a link with the whole organisation'),
        ('org-link-owner',     2, 'An item shared with the whole organisation whose link owner is disabled, no longer in the directory or a guest'),
        ('workspace-no-owner', 2, 'A workspace with no active owner (no Admin, or every Admin is disabled or no longer in the directory)')),
     v AS MATERIALIZED (SELECT lower(trim(Rule)) AS K,
                               CASE WHEN lower(trim(COALESCE(Enabled, ''))) IN ('0', 'no', 'false', 'off') THEN 0 ELSE 1 END AS En,
                               CASE WHEN trim(Priority) IN ('1', '2', '3') THEN CAST(trim(Priority) AS INTEGER) END AS Pr, lower(trim(COALESCE(Enabled, ''))) AS Raw, MAX(rowid) AS Last
                        FROM Setup_PowerBiRule WHERE Rule IS NOT NULL AND trim(Rule) <> '' GROUP BY lower(trim(Rule)))
SELECT d.Rule AS Rule, COALESCE(v.En, 1) AS Enabled, COALESCE(v.Pr, d.DefaultPriority) AS Priority, d.DefaultPriority AS DefaultPriority,
       CASE WHEN v.K IS NULL THEN 'Default' ELSE 'Setup table' END AS Source, d.Meaning AS Meaning,
       CASE WHEN COALESCE(v.En, 1) = 0 THEN 'Off' WHEN v.Raw = 'observe' THEN 'Observe' WHEN v.Raw IN ('1', 'yes', 'true', 'on') THEN 'On' WHEN d.Rule IN () THEN 'Observe' ELSE 'On' END AS Mode      -- On, Observe or Off. Rules that start in observe when the setup table has no row: list them in IN ()
FROM d LEFT JOIN v ON v.K = d.Rule;

-- The findings, in the shape every report's action view has: Pack, Rule, Priority (1 high, 2 medium, 3 low), ObjectType, ObjectKey, ObjectName, Detail, WhatToDo.
-- One situation is reported once: an item with several link owners is ONE finding of the rule, naming them all (the owners of the link are objects the product may name).
-- published-to-web    an item published to the web (ObjectType = the kind of item, key = item id in lower case)
-- shared-to-org       an item shared by a link with the whole organisation
-- web-link-owner      an item published to the web whose link owner is Disabled, Gone (not in the directory) or a Guest; the directory users must be loaded to tell Gone
-- org-link-owner      the same for the organisation link
-- workspace-no-owner  a scanned, Active workspace (shared or personal) with no Admin, or whose every Admin is a disabled or gone person; judged only when the scan returned workspace users
--                     at all (a scan asked without users says nothing about owners); a group or an application as Admin counts as an owner; a classic workspace\n--                     (type Group) is left out: the scan documentation says its users are not returned (they are in the directory graph, not in this answer)
DROP VIEW IF EXISTS PowerBi_ActionAll;
CREATE VIEW PowerBi_ActionAll AS
WITH rl AS MATERIALIZED (SELECT Rule, Priority FROM PowerBi_Rule WHERE Enabled = 1 AND Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'powerbi' AND State = 'Not collected')),
     lab AS MATERIALIZED (SELECT DISTINCT Exposure, ArtifactKey, COALESCE(OwnerName, OwnerMail, OwnerIdentifier, 'unknown') || CASE WHEN OwnerState IS NULL THEN '' ELSE ' (' || CASE OwnerState WHEN 'Gone' THEN 'no longer in the directory' ELSE lower(OwnerState) END || ')' END AS Label FROM PowerBi_Exposure),
     labs AS MATERIALIZED (SELECT Exposure, ArtifactKey, group_concat(Label, ', ') AS Owners FROM lab GROUP BY Exposure, ArtifactKey),
     bad AS MATERIALIZED (SELECT DISTINCT Exposure, ArtifactKey, COALESCE(OwnerName, OwnerMail, OwnerIdentifier, 'unknown') || ' (' || CASE OwnerState WHEN 'Gone' THEN 'no longer in the directory' ELSE lower(OwnerState) END || ')' AS Label
                          FROM PowerBi_Exposure WHERE OwnerState IN ('Disabled', 'Gone', 'Guest')),
     bads AS MATERIALIZED (SELECT Exposure, ArtifactKey, group_concat(Label, ', ') AS Owners FROM bad GROUP BY Exposure, ArtifactKey),
     it AS MATERIALIZED (SELECT Exposure, ArtifactKey, MIN(COALESCE(ArtifactType, 'Item')) AS ArtifactType, MIN(COALESCE(ArtifactName, ArtifactId)) AS ArtifactName,
                                MIN(PlacedState) AS PlacedState, MIN(WorkspaceName) AS WorkspaceName, MIN(FirstSeenUtc) AS FirstSeenUtc
                         FROM PowerBi_Exposure GROUP BY Exposure, ArtifactKey)
SELECT 'powerbi' AS Pack, 'published-to-web' AS Rule, rl.Priority AS Priority, it.ArtifactType AS ObjectType, it.ArtifactKey AS ObjectKey, it.ArtifactName AS ObjectName,
       'Published to the web: anyone on the internet can open it without signing in. Link owner: ' || COALESCE(labs.Owners, 'unknown') || '. '
       || CASE WHEN it.PlacedState = 'Placed' THEN 'Workspace: ' || COALESCE(it.WorkspaceName, 'unnamed') ELSE 'Workspace not scanned' END
       || CASE WHEN it.FirstSeenUtc IS NULL THEN '' ELSE '. First seen ' || substr(it.FirstSeenUtc, 1, 10) END || '.' AS Detail,
       'Ask the link owner whether the item must be public. If not, remove the Publish to web link in the Power BI admin portal (Embed codes) or ask the owner to. If it must stay, record an exception with the reason.' AS WhatToDo
FROM it JOIN labs ON labs.Exposure = it.Exposure AND labs.ArtifactKey = it.ArtifactKey JOIN rl ON rl.Rule = 'published-to-web' WHERE it.Exposure = 'Internet'
UNION ALL
SELECT 'powerbi', 'shared-to-org', rl.Priority, it.ArtifactType, it.ArtifactKey, it.ArtifactName,
       'Shared by a link with the whole organisation: anyone in the tenant who has the link can open it. Link owner: ' || COALESCE(labs.Owners, 'unknown') || '. '
       || CASE WHEN it.PlacedState = 'Placed' THEN 'Workspace: ' || COALESCE(it.WorkspaceName, 'unnamed') ELSE 'Workspace not scanned' END
       || CASE WHEN it.FirstSeenUtc IS NULL THEN '' ELSE '. First seen ' || substr(it.FirstSeenUtc, 1, 10) END || '.',
       'Ask the link owner whether the whole organisation should reach it. If a smaller group should, share with that group and remove the organisation link.'
FROM it JOIN labs ON labs.Exposure = it.Exposure AND labs.ArtifactKey = it.ArtifactKey JOIN rl ON rl.Rule = 'shared-to-org' WHERE it.Exposure = 'Organisation'
UNION ALL
SELECT 'powerbi', 'web-link-owner', rl.Priority, it.ArtifactType, it.ArtifactKey, it.ArtifactName,
       'Published to the web, and the link owner is not an active member: ' || bads.Owners || '. ' || CASE WHEN it.PlacedState = 'Placed' THEN 'Workspace: ' || COALESCE(it.WorkspaceName, 'unnamed') ELSE 'Workspace not scanned' END || '.',
       'Nobody in the organisation may stand behind this public link. Find the real owner of the content and ask whether the link is still needed; then take over or remove the Publish to web link.'
FROM it JOIN bads ON bads.Exposure = it.Exposure AND bads.ArtifactKey = it.ArtifactKey JOIN rl ON rl.Rule = 'web-link-owner' WHERE it.Exposure = 'Internet'
UNION ALL
SELECT 'powerbi', 'org-link-owner', rl.Priority, it.ArtifactType, it.ArtifactKey, it.ArtifactName,
       'Shared with the whole organisation, and the link owner is not an active member: ' || bads.Owners || '. ' || CASE WHEN it.PlacedState = 'Placed' THEN 'Workspace: ' || COALESCE(it.WorkspaceName, 'unnamed') ELSE 'Workspace not scanned' END || '.',
       'Find the real owner of the content and decide whether the organisation link stays.'
FROM it JOIN bads ON bads.Exposure = it.Exposure AND bads.ArtifactKey = it.ArtifactKey JOIN rl ON rl.Rule = 'org-link-owner' WHERE it.Exposure = 'Organisation'
UNION ALL
SELECT 'powerbi', 'workspace-no-owner', rl.Priority, CASE WHEN w.Kind = 'Personal' THEN 'Personal workspace' ELSE 'Workspace' END, w.WorkspaceKey, COALESCE(w.WorkspaceName, w.WorkspaceId),
       CASE WHEN w.Owners = 0 THEN 'The workspace has no Admin.' ELSE 'Every Admin of the workspace (' || w.Owners || ') is disabled or no longer in the directory.' END
       || ' It holds ' || w.ReportCount || ' report(s) and ' || w.DatasetCount || ' dataset(s)' || CASE WHEN w.CapacityName IS NULL THEN '.' ELSE ' on capacity ' || w.CapacityName || '.' END,
       'Give the workspace an active Admin, or, if the content is no longer needed, ask the former owner or a Power BI administrator to remove it.'
FROM PowerBi_WorkspaceDetail w JOIN rl ON rl.Rule = 'workspace-no-owner'
WHERE w.UsersCollected = 1 AND w.State = 'Active' AND w.Kind IN ('Shared', 'Personal') AND lower(COALESCE(w.Type, '')) <> 'group' AND w.OwnersOk = 0;

-- ===== The open list and the findings loop (docs\reports.md, "The findings loop") =====
-- PowerBi_Action is the contract view: the findings that need doing now. PowerBi_ActionAll (above) is every finding of the rules that are evaluated, a rule in observe mode included
-- (Mode 'Observe' in PowerBi_Rule: the value observe in the Enabled column of Setup_PowerBiRule). This view leaves the observed rules out; the engine reads PowerBi_ActionAll for the history of findings.
DROP VIEW IF EXISTS PowerBi_Action;
CREATE VIEW PowerBi_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo, rt.Meaning AS RuleTitle
FROM PowerBi_ActionAll AS a
LEFT JOIN PowerBi_Rule AS rt ON rt.Rule = a.Rule
WHERE NOT EXISTS (SELECT 1 FROM Setup_PowerBiRule s WHERE lower(trim(s.Rule)) = a.Rule AND lower(trim(COALESCE(s.Enabled, ''))) = 'observe'
                   AND s.rowid = (SELECT MAX(s2.rowid) FROM Setup_PowerBiRule s2 WHERE lower(trim(s2.Rule)) = lower(trim(s.Rule))))      -- the same as Mode = 'Observe' in PowerBi_Rule (the last row of a rule wins), read from the setup table directly: fewer cursors in the views that read the whole open list
  -- an active exception (Setup_Exception) accepts the finding: not one to do, as in the engine's open list (Mgg_Action); it stays in PowerBi_ActionAll and in the exception lists (round 16, ask 49)
  AND NOT EXISTS (SELECT 1 FROM Mgg_ExceptionActive AS e WHERE e.Pack = a.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = a.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = a.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND a.ObjectName LIKE e.LikePattern ESCAPE '\')));

-- ===== Status, verdict and pack status (the trio every pack carries: docs\reports.md, "Status and verdict views") =====

-- One row: how current the data behind the powerbi pack is and whether the customer setup it reads is filled, in the shape of Licence_PackStatus (no money). From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness: the time that counts for "data as of" is the END of the newest complete load (Feed_DataFreshness.LastCompleteEndedUtc).
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc, FeedCount, FeedsNotFresh, FeedsNeverCompleted, DataAsOfSentence   as in Licence_PackStatus (a feed that never completed is counted, named, and never read as fresh)
--   SetupCount, SetupFilled, HasSetup, SetupNote   the customer setup tables this pack reads that the customer is expected to fill: how many, how many hold a row, 1 when at least one does, and the sentence ('Not set up: ...' names the empty ones; 'No customer setup is needed for this pack.' without any)
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS PowerBi_PackStatus;
CREATE VIEW PowerBi_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'powerbi' AND p.Feed IS NOT NULL),
     a AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN State <> 'Fresh' THEN 1 ELSE 0 END), 0) AS K, MIN(E) AS O, MAX(E) AS W, COUNT(E) AS Done, COALESCE(SUM(CASE WHEN E IS NULL AND C = 'partial' THEN 1 ELSE 0 END), 0) AS Part FROM f),
     o AS MATERIALIZED (SELECT MIN(Feed) AS Feed FROM f WHERE E = (SELECT O FROM a)),
     nv AS MATERIALIZED (SELECT group_concat(Feed, ', ' ORDER BY Feed) AS Names FROM (SELECT Feed FROM f WHERE E IS NULL AND C <> 'partial' ORDER BY Feed LIMIT 3)),
     st AS MATERIALIZED (SELECT 'none' AS Name, 0 AS Filled WHERE 0),    -- the customer setup tables of this pack that the customer is expected to fill: none (Setup_PowerBiRule holds rules, which have defaults and are not counted); one line per table here, as in the other packs
     su AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(Filled), 0) AS F, group_concat(CASE WHEN Filled = 0 THEN Name END, ', ' ORDER BY Name) AS Empty, group_concat(CASE WHEN Filled = 1 THEN Name END, ', ' ORDER BY Name) AS Done FROM st)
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
-- One row per topic of the powerbi pack in the house shape of Licence_Status: Pack, Topic, Title, Sentence (ready to show), State ('good', 'warn', 'crit' or 'neutral'), Figure (the number the sentence is about; NULL when none), Unit, Ord, Note.
-- Every topic tests the feed or feeds ITS figure comes from, in this order: collected? then set up? then judge. A topic that cannot be judged (not collected, not set up, not comparable yet) is 'neutral' with Figure and Unit both NULL and the reason in the Sentence: never 0, never 'good'.
-- A topic that is only partly collected may keep its Figure when its Sentence says what the figure covers and what is missing; its Note is then 'partial' and its State is never 'good'. Unit is NULL whenever Figure is NULL.
-- Topics, in Ord order: overview, published-to-web, shared-to-org, actions, workspaces, not-placed, capacities, data-age.
-- Counts come from the kept counter and action views of the pack; the data age and the setup sentence from PowerBi_PackStatus (read once). Whole-tenant figures; no filter context exists in a view.
-- A signal is a thing to look at, not proof; no topic names the person who did something.
DROP VIEW IF EXISTS PowerBi_Status;
CREATE VIEW PowerBi_Status AS
WITH c AS MATERIALIZED (SELECT * FROM PowerBi_Counter),
     ac AS MATERIALIZED (SELECT COUNT(*) AS AcN, COALESCE(SUM(CASE WHEN Priority = 1 THEN 1 ELSE 0 END), 0) AS AcP FROM PowerBi_Action),
     ps AS MATERIALIZED (SELECT FeedCount AS PsN, FeedsNotFresh AS PsK, OldestCompleteUtc AS PsO, FeedsNeverCompleted AS PsV, SetupCount AS PsSc, SetupFilled AS PsSf, SetupNote AS PsSn FROM PowerBi_PackStatus),
     cl AS MATERIALIZED (SELECT ',' || COALESCE(group_concat(Tables, ','), '') || ',' AS L FROM (SELECT p.Tables AS Tables FROM Mgg_PackFreshness p JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'powerbi' AND p.Feed IS NOT NULL AND ff.LastCompleteEndedUtc IS NOT NULL)),
     fl AS MATERIALIZED (SELECT (instr(L, ',powerbi_publishedtoweb,') > 0) AS HasWeb, (instr(L, ',powerbi_sharedtoorg,') > 0) AS HasOrg, (instr(L, ',powerbi_scanworkspace,') > 0) AS HasScan, (instr(L, ',powerbi_capacity,') > 0) AS HasCap, EXISTS (SELECT 1 FROM Entra_User_Current) AS HasUser FROM cl),
     x AS MATERIALIZED (SELECT * FROM c CROSS JOIN ac CROSS JOIN ps CROSS JOIN fl),
     o AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8))
SELECT 'powerbi' AS Pack,
       CASE o.column1
         WHEN 1 THEN 'overview'
         WHEN 2 THEN 'published-to-web'
         WHEN 3 THEN 'shared-to-org'
         WHEN 4 THEN 'actions'
         WHEN 5 THEN 'workspaces'
         WHEN 6 THEN 'not-placed'
         WHEN 7 THEN 'capacities'
         WHEN 8 THEN 'data-age'
       END AS Topic,
       CASE o.column1
         WHEN 1 THEN 'Power BI estate'
         WHEN 2 THEN 'Published to the web'
         WHEN 3 THEN 'Shared with the organisation'
         WHEN 4 THEN 'Open findings'
         WHEN 5 THEN 'Workspaces'
         WHEN 6 THEN 'Shared items without a known workspace'
         WHEN 7 THEN 'Capacities'
         WHEN 8 THEN 'Data age'
       END AS Title,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasScan THEN printf('%,d', WorkspacesScanned) || CASE WHEN WorkspacesScanned = 1 THEN ' workspace' ELSE ' workspaces' END || ' scanned: ' || printf('%,d', PersonalWorkspaces) || ' personal, ' || printf('%,d', WorkspacesScanned - PersonalWorkspaces) || ' other; ' || printf('%,d', ReportsScanned) || CASE WHEN ReportsScanned = 1 THEN ' report' ELSE ' reports' END ELSE 'Power BI estate not collected (the workspace scan is not collected)' END
         WHEN 2 THEN CASE WHEN HasWeb THEN printf('%,d', PublishedToWeb) || CASE WHEN PublishedToWeb = 1 THEN ' item is' ELSE ' items are' END || ' published to the web' ELSE 'Items published to the web not collected' END
         WHEN 3 THEN CASE WHEN HasOrg THEN printf('%,d', SharedToOrganisation) || CASE WHEN SharedToOrganisation = 1 THEN ' item is' ELSE ' items are' END || ' shared by a link with the whole organisation' ELSE 'Items shared with the organisation not collected' END
         WHEN 4 THEN CASE WHEN HasWeb AND HasOrg AND HasScan THEN printf('%,d', AcN) || CASE WHEN AcN = 1 THEN ' open finding' ELSE ' open findings' END || ', ' || printf('%,d', AcP) || ' priority 1' || CASE WHEN HasUser THEN '' ELSE ' (partial: the directory users are not collected, so the findings that need them are not counted)' END ELSE 'Open findings not collected (they need the published-to-web list, the shared-to-organisation list and the workspace scan)' END
         WHEN 5 THEN CASE WHEN HasScan THEN printf('%,d', WorkspacesScanned) || CASE WHEN WorkspacesScanned = 1 THEN ' workspace' ELSE ' workspaces' END || ' scanned, ' || printf('%,d', PersonalWorkspaces) || ' personal; ' || printf('%,d', ReportsScanned) || CASE WHEN ReportsScanned = 1 THEN ' report' ELSE ' reports' END ELSE 'Workspaces not collected (the workspace scan is not collected)' END
         WHEN 6 THEN CASE WHEN NotPlaced IS NULL THEN 'Shared items without a known workspace not counted (a list they are read from was not collected)' WHEN HasScan AND (HasWeb OR HasOrg) THEN CASE WHEN NOT (HasWeb AND HasOrg) AND NotPlaced = 0 THEN 'None found, but only one sharing list is collected, so this is not proof: ' ELSE '' END || printf('%,d', NotPlaced) || CASE WHEN NotPlaced = 1 THEN ' shared item has' ELSE ' shared items have' END || ' no known workspace' || CASE WHEN HasWeb AND HasOrg THEN '' WHEN HasWeb THEN ', counted from the published-to-web list only; the shared-to-organisation list is not collected' ELSE ', counted from the shared-to-organisation list only; the published-to-web list is not collected' END ELSE 'Shared items without a known workspace not collected (needs the workspace scan and a sharing feed)' END
         WHEN 7 THEN CASE WHEN HasCap THEN printf('%,d', Capacities) || CASE WHEN Capacities = 1 THEN ' capacity' ELSE ' capacities' END ELSE 'Capacities not collected' END
         WHEN 8 THEN CASE WHEN PsN = 0 THEN 'No source is registered' WHEN PsO IS NULL THEN 'Nothing has been collected yet' WHEN PsK = 0 THEN CASE WHEN PsN = 1 THEN 'The only source is fresh' ELSE 'All ' || PsN || ' sources fresh' END ELSE PsK || ' of ' || PsN || CASE WHEN PsN = 1 THEN ' source' ELSE ' sources' END || ' not fresh' || CASE WHEN PsV > 0 THEN '; ' || PsV || ' never loaded' ELSE '' END END
       END AS Sentence,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasScan THEN 'neutral' ELSE 'neutral' END
         WHEN 2 THEN CASE WHEN HasWeb THEN CASE WHEN PublishedToWeb > 0 THEN 'crit' ELSE 'good' END ELSE 'neutral' END
         WHEN 3 THEN CASE WHEN HasOrg THEN CASE WHEN SharedToOrganisation > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 4 THEN CASE WHEN HasWeb AND HasOrg AND HasScan THEN CASE WHEN AcP > 0 THEN 'crit' WHEN AcN > 0 THEN 'warn' WHEN HasUser THEN 'good' ELSE 'neutral' END ELSE 'neutral' END
         WHEN 5 THEN CASE WHEN HasScan THEN 'neutral' ELSE 'neutral' END
         WHEN 6 THEN CASE WHEN NotPlaced IS NULL THEN 'neutral' WHEN HasScan AND (HasWeb OR HasOrg) THEN CASE WHEN (CASE WHEN HasWeb AND HasOrg THEN NULL ELSE 'partial' END) = 'partial' AND (CASE WHEN NotPlaced > 0 THEN 'warn' ELSE 'good' END) = 'good' THEN 'neutral' ELSE CASE WHEN NotPlaced > 0 THEN 'warn' ELSE 'good' END END ELSE 'neutral' END
         WHEN 7 THEN CASE WHEN HasCap THEN 'neutral' ELSE 'neutral' END
         WHEN 8 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN 'neutral' WHEN PsK > 0 OR PsV > 0 THEN 'warn' ELSE 'good' END
       END AS State,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasScan THEN WorkspacesScanned END
         WHEN 2 THEN CASE WHEN HasWeb THEN PublishedToWeb END
         WHEN 3 THEN CASE WHEN HasOrg THEN SharedToOrganisation END
         WHEN 4 THEN CASE WHEN HasWeb AND HasOrg AND HasScan THEN AcN END
         WHEN 5 THEN CASE WHEN HasScan THEN WorkspacesScanned END
         WHEN 6 THEN CASE WHEN HasScan AND ((HasWeb AND HasOrg) OR (HasWeb OR HasOrg) AND NotPlaced > 0) THEN NotPlaced END
         WHEN 7 THEN CASE WHEN HasCap THEN Capacities END
         WHEN 8 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END
       END AS Figure,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasScan THEN CASE WHEN (WorkspacesScanned) IS NOT NULL THEN 'workspaces' END END
         WHEN 2 THEN CASE WHEN HasWeb THEN CASE WHEN (PublishedToWeb) IS NOT NULL THEN 'items' END END
         WHEN 3 THEN CASE WHEN HasOrg THEN CASE WHEN (SharedToOrganisation) IS NOT NULL THEN 'items' END END
         WHEN 4 THEN CASE WHEN HasWeb AND HasOrg AND HasScan THEN CASE WHEN (AcN) IS NOT NULL THEN 'findings' END END
         WHEN 5 THEN CASE WHEN HasScan THEN CASE WHEN (WorkspacesScanned) IS NOT NULL THEN 'workspaces' END END
         WHEN 6 THEN CASE WHEN HasScan AND ((HasWeb AND HasOrg) OR (HasWeb OR HasOrg) AND NotPlaced > 0) THEN 'items' END
         WHEN 7 THEN CASE WHEN HasCap THEN CASE WHEN (Capacities) IS NOT NULL THEN 'capacities' END END
         WHEN 8 THEN CASE WHEN (CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END) IS NOT NULL THEN 'sources' END
       END AS Unit,
       o.column1 AS Ord,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasScan THEN NULL END
         WHEN 2 THEN CASE WHEN HasWeb THEN NULL END
         WHEN 3 THEN CASE WHEN HasOrg THEN NULL END
         WHEN 4 THEN CASE WHEN HasWeb AND HasOrg AND HasScan THEN CASE WHEN HasUser THEN 'Signals, not proof.' ELSE 'partial' END END
         WHEN 5 THEN CASE WHEN HasScan THEN NULL END
         WHEN 6 THEN CASE WHEN HasScan AND (HasWeb OR HasOrg) THEN CASE WHEN HasWeb AND HasOrg THEN NULL ELSE 'partial' END END
         WHEN 7 THEN CASE WHEN HasCap THEN NULL END
         WHEN 8 THEN NULL
       END AS Note
FROM x CROSS JOIN o;
-- The one-sentence verdict of the powerbi pack: the first-look row. It names the most urgent topic of PowerBi_Status with its figure (crit first, in the order actions, published-to-web; then warn, in the order actions, not-placed, shared-to-org, data-age); among topics of equal State the open findings (actions) come first; with neither, 'Nothing needs attention first.' (good);
-- when no topic could be judged (nothing collected) it says so (neutral). A topic that rests on data that is not collected or not set up is counted in a closing sentence, never read as fine.
-- Columns: Pack, Verdict ('first-look'), Sentence, State, Ord, Topic (the status topic it comes from), Figure, Unit. Always exactly one row.
DROP VIEW IF EXISTS PowerBi_Verdict;
CREATE VIEW PowerBi_Verdict AS
WITH s AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit,
                               CASE WHEN State = 'crit' AND Topic = 'actions' THEN 1 WHEN State = 'crit' AND Topic = 'published-to-web' THEN 2 WHEN State = 'crit' THEN 50 WHEN State = 'warn' AND Topic = 'actions' THEN 101 WHEN State = 'warn' AND Topic = 'not-placed' THEN 102 WHEN State = 'warn' AND Topic = 'shared-to-org' THEN 103 WHEN State = 'warn' AND Topic = 'data-age' THEN 104 WHEN State = 'warn' THEN 150 END AS Rk,
                               CASE WHEN Topic <> 'setup' AND (Sentence LIKE '%not collected%' OR Sentence LIKE '%not set up%') THEN 1 ELSE 0 END AS Nc
                        FROM PowerBi_Status),
     b AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit FROM s WHERE Rk IS NOT NULL ORDER BY Rk LIMIT 1),
     k AS MATERIALIZED (SELECT COALESCE(SUM(Nc), 0) AS Nc, COALESCE(SUM(CASE WHEN State = 'good' THEN 1 ELSE 0 END), 0) AS G FROM s)
SELECT 'powerbi' AS Pack, 'first-look' AS Verdict,
       CASE WHEN b.Topic IS NOT NULL THEN CASE b.State WHEN 'crit' THEN 'Most urgent: ' ELSE 'Next to look at: ' END || b.Sentence 
            WHEN k.G > 0 THEN 'Nothing needs attention first.'
            ELSE 'Nothing can be judged yet.' END
       || CASE WHEN k.Nc > 0 THEN ' ' || k.Nc || CASE WHEN k.Nc = 1 THEN ' topic rests' ELSE ' topics rest' END || ' on data that is not collected or not set up.' ELSE '' END AS Sentence,
       CASE WHEN b.Topic IS NOT NULL THEN b.State WHEN k.G > 0 THEN 'good' ELSE 'neutral' END AS State, 1 AS Ord,
       b.Topic AS Topic, b.Figure AS Figure, b.Unit AS Unit
FROM k LEFT JOIN b ON 1;
