-- SharePoint site report views (which sites exist, who owns them, how big they are, which are unused, how open they are, what changed).
-- Usage report rows are matched to sites by site id when the report has it, else by URL (trailing slash and case ignored).
-- Reads (their _Current views): Spo_Site, Spo_SiteOwner(+Visit), Spo_SiteWeb, Spo_SitePropertyBag(+Visit), Entra_Group, Entra_User, and the optional
--   Report_SharePointSiteUsageDetail and Spo_TenantSite; the engine view Visit_Freshness; and the setup tables Setup_SiteSetting, Setup_SiteRule,
--   Setup_SitePropertyMap, Setup_SiteStorageEntitlement and Setup_SiteExpectRestricted. Spo_Site, Spo_SiteOwnerVisit, Report_SharePointSiteUsageDetail (all columns) and Spo_SiteOwner
--   are read again by load for the change views. The exposure views also read Spo_SiteAdmin(+Visit), Spo_SiteRoleAssignment, Spo_SiteGroupMember and Spo_SiteAccessVisit
--   (feeds spo-site-admin and spo-site-access), and, to expand a Microsoft 365 group claim, Entra_GroupMember.
-- Feeds: spo-sites, spo-site-owners, spo-site-web, spo-site-propertybag, spo-site-admin, spo-site-access, graph-groups, graph-users. Two facts are NOT collected by any feed yet
--   and arrive through landing tables the installer makes empty: Report_SharePointSiteUsageDetail (storage, quota, template, last activity, file counts;
--   the Graph report getSharePointSiteUsageDetail) and Spo_TenantSite (sharing setting, lock and archive state, label, group id, Teams connection;
--   the tenant administration properties of a site). Without them the views still read: size, quota, template, sharing and lock state are empty and
--   the pages say so. Only spo-sites is needed for a first page (the list of sites); every other feed adds columns and rows. The feed spo-site-admin lands the same
--   tenant properties (sharing setting, lock, archive state, label, group id, Teams connection) plus the search restriction (RestrictContentOrgWideSearch) and fills
--   those columns where it has read a site; Spo_TenantSite stays the place for a sweep that has all sites in one list, and wins only for a site the admin feed has not read.
-- Every landing table and column read here is declared in landing-tables.txt (next to this file).
-- Keys: SiteKey is the site URL in lower case without a trailing slash, made once inside a CTE; every join is on that plain column or on an indexed
--   id, and every "not in" is NOT IN (SELECT ...). Rules that are a choice are stated at the view that makes them. Nothing is hidden except where a
--   view says so (Site_Action leaves out nothing but a rule the setup table switches off).
-- Naming: Kind is Personal (a OneDrive), Group-connected, Communication, Channel, Team site (no group) or Other.

-- Thresholds and two choices, one row, from the setup table Setup_SiteSetting (columns Setting, Value). An empty or missing row means the default.
--   InactiveDays        a site whose newest use in the usage report is older than this many days before the report's refresh date is inactive. Default 180.
--   DataDate            the date (yyyy-mm-dd) the newest complete load of any feed of THIS pack (the feeds Mgg_PackFreshness lists for the pack, evidence-only feeds left out; a feed of another pack, such as the preservation-hold feed of the retention pack, never counts) ended: every age of the pack counts to it or to the usage report's refresh date, never to today (tests\Test-NoClock.ps1).
--   LargeSiteGB         an inactive site this large (gigabytes used) or larger is inactive and large. Default 10.
--   QuotaWarnPercent    a site that has used at least this percentage of its storage limit is near its limit. Default 90.
--   StorageJumpPercent  a site whose storage changed by at least this percentage between the two newest loads of the usage report is a storage jump. Default 50.
--   StorageJumpMinGB    ... and by at least this many gigabytes. Default 1.
--   GroupGoneMinGB      a site whose group is gone and that holds at least this many gigabytes is a high finding (priority 1), else medium (2), unless SiteRule sets a priority. Default 1.
--   TenantSharing       the tenant's default external sharing setting, one of Disabled, ExistingExternalUserSharingOnly, ExternalUserSharingOnly,
--                       ExternalUserAndGuestSharing. Empty: the most common setting among the sites stands in for it (a stand-in, not the real tenant setting).
--   ClassificationLabel the Label (in Setup_SitePropertyMap) that holds the site's classification. Empty: no classification is read and the rule NoClassification never fires.
DROP VIEW IF EXISTS Site_Setting;
CREATE VIEW Site_Setting AS
SELECT
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_SiteSetting WHERE lower(trim(Setting)) = 'inactivedays'        AND trim(Value) GLOB '[0-9]*' LIMIT 1), 180) AS InactiveDays,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_SiteSetting WHERE lower(trim(Setting)) = 'largesitegb'         AND trim(Value) GLOB '[0-9]*' LIMIT 1), 10)  AS LargeSiteGB,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_SiteSetting WHERE lower(trim(Setting)) = 'quotawarnpercent'    AND trim(Value) GLOB '[0-9]*' LIMIT 1), 90)  AS QuotaWarnPercent,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_SiteSetting WHERE lower(trim(Setting)) = 'storagejumppercent'  AND trim(Value) GLOB '[0-9]*' LIMIT 1), 50)  AS StorageJumpPercent,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_SiteSetting WHERE lower(trim(Setting)) = 'storagejumpmingb'    AND trim(Value) GLOB '[0-9]*' LIMIT 1), 1)   AS StorageJumpMinGB,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_SiteSetting WHERE lower(trim(Setting)) = 'groupgonemingb'     AND trim(Value) GLOB '[0-9]*' LIMIT 1), 1)   AS GroupGoneMinGB,
    (SELECT NULLIF(trim(Value), '') FROM Setup_SiteSetting WHERE lower(trim(Setting)) = 'tenantsharing' LIMIT 1)       AS TenantSharing,
    (SELECT NULLIF(trim(Value), '') FROM Setup_SiteSetting WHERE lower(trim(Setting)) = 'classificationlabel' LIMIT 1) AS ClassificationLabel,
    (SELECT substr(MAX(l.EndedUtc), 1, 10) FROM Load l WHERE l.Status = 'Complete' AND l.Feed IN (SELECT pf.Feed FROM Mgg_PackFreshness pf WHERE pf.Pack = 'sites' AND pf.Feed IS NOT NULL AND pf.Evidence = 0)) AS DataDate;

-- The rules, one row each, with the default priority and what the setup table SiteRule (Rule, Enabled, Priority) says. No row there means the default:
-- enabled, default priority. Enabled is 0 for 0, false, no or off; Priority is 1 (high), 2 (medium) or 3 (low), anything else is the default.
-- GroupGone has no fixed priority unless the setup row gives one (PrioritySet = 1): 1 when the site holds at least GroupGoneMinGB gigabytes, else 2.
-- A switched-off rule leaves Site_Action; the 0/1 flags of Site_Flag and every counter built on the flags are not affected (they state facts).
-- Four rules come from the exposure views (Site_SearchExposure) and are written in capitals: SEARCHOPEN (a site that Setup_SiteExpectRestricted says should be restricted from
-- search and that is not; DEFAULT SWITCHED OFF: a row in Setup_SiteRule with Enabled 1 turns it on), EVERYONE (Everyone or Everyone except external users holds a role on the
-- root web, and the grant is not expected by design and not a privacy mismatch; priority 1 when the role allows editing, else 2, unless Setup_SiteRule sets one), EVERYONEPRIVATEGROUP (such a grant on a site whose
-- linked Microsoft 365 group is Private: the group says members only and the site says everyone; priority 1) and EVERYONEOPENSEARCH (such a grant that is not expected by design, on a site that is not restricted from search; priority 1).
-- Expected by design is not a rule and not an action: Everyone except external users, held only through a site group, on the site of a Public group (Site_EveryoneGrant.ExpectedByDesign, Site_SearchExposure.ExpectedByDesign).
-- The reverse (a Public group whose site has no everyone grant) is not an action either: Site_SearchExposure.PublicGroupNoGrant says so, an organisation may have removed the grant on purpose.
DROP VIEW IF EXISTS Site_Rule;
CREATE VIEW Site_Rule AS
WITH d(Rule, DefaultPriority, Title, DefaultEnabled) AS (VALUES
    ('NoOwner', 1, 'No owner', 1), ('OwnerGone', 1, 'All owners disabled or gone', 1), ('OpenToEveryone', 1, 'Everyone is an owner or administrator', 1),
    ('GroupGone', 2, 'Group deleted, site remains', 1), ('ExternalOwner', 2, 'A guest is an owner', 1), ('InactiveLarge', 2, 'Inactive and large', 1),
    ('NearQuota', 2, 'Near its storage limit', 1), ('OpenerThanTenant', 2, 'More open than the tenant default', 1),
    ('SingleOwner', 3, 'One owner only', 1), ('PublicGroup', 3, 'Connected group is public', 1), ('Inactive', 3, 'The site shows no activity for longer than the inactive limit', 1),
    ('Locked', 3, 'Locked, read-only or archived', 1), ('SiteGone', 3, 'Site no longer answers', 1), ('NoClassification', 3, 'No classification', 1),
    ('SEARCHOPEN', 2, 'Expected to be restricted from search, but open', 0), ('EVERYONE', 2, 'Everyone holds a role on the site', 1), ('EVERYONEPRIVATEGROUP', 1, 'Private group, but everyone holds a role on its site', 1), ('EVERYONEOPENSEARCH', 1, 'Open to everyone and not restricted from search', 1))
SELECT d.Rule, d.Title, d.DefaultPriority,
       COALESCE((SELECT CASE WHEN lower(trim(CAST(Enabled AS TEXT))) IN ('0', 'false', 'no', 'off') THEN 0 ELSE 1 END FROM Setup_SiteRule WHERE lower(trim(Rule)) = lower(d.Rule) LIMIT 1), d.DefaultEnabled) AS Enabled,
       COALESCE((SELECT CAST(trim(Priority) AS INTEGER) FROM Setup_SiteRule WHERE lower(trim(Rule)) = lower(d.Rule) AND trim(CAST(Priority AS TEXT)) IN ('1', '2', '3') LIMIT 1), d.DefaultPriority) AS Priority,
       CASE WHEN EXISTS (SELECT 1 FROM Setup_SiteRule WHERE lower(trim(Rule)) = lower(d.Rule) AND trim(CAST(Priority AS TEXT)) IN ('1', '2', '3')) THEN 1 ELSE 0 END AS PrioritySet,
       CASE WHEN COALESCE((SELECT CASE WHEN lower(trim(CAST(Enabled AS TEXT))) IN ('0', 'false', 'no', 'off') THEN 0 ELSE 1 END FROM Setup_SiteRule WHERE lower(trim(Rule)) = lower(d.Rule) LIMIT 1), d.DefaultEnabled) = 0 THEN 'Off' WHEN (SELECT lower(trim(CAST(Enabled AS TEXT))) FROM Setup_SiteRule WHERE lower(trim(Rule)) = lower(d.Rule) LIMIT 1) = 'observe' THEN 'Observe' WHEN (SELECT lower(trim(CAST(Enabled AS TEXT))) FROM Setup_SiteRule WHERE lower(trim(Rule)) = lower(d.Rule) LIMIT 1) IN ('1', 'yes', 'true', 'on') THEN 'On' WHEN d.Rule IN () THEN 'Observe' ELSE 'On' END AS Mode      -- On, Observe or Off. Rules that start in observe when the setup table has no row: list them in IN ()
FROM d;

-- The property-bag values that the setup table SitePropertyMap (PropertyKey, Label) names: one row per site and key, with the label you gave the key.
-- Any key of the bag becomes a label by one row in the file, no code. Keys are matched without regard to case. A key with two labels uses the first.
DROP VIEW IF EXISTS Site_Property;
CREATE VIEW Site_Property AS
WITH m AS MATERIALIZED (
         SELECT lower(trim(PropertyKey)) AS PK, MIN(trim(Label)) AS Label FROM Setup_SitePropertyMap
         WHERE PropertyKey IS NOT NULL AND trim(PropertyKey) <> '' AND Label IS NOT NULL AND trim(Label) <> '' GROUP BY lower(trim(PropertyKey)))
SELECT lower(rtrim(trim(p.SiteUrl), '/')) AS SiteKey, rtrim(trim(p.SiteUrl), '/') AS SiteUrl, m.Label, p.PropertyKey, NULLIF(trim(p.PropertyValue), '') AS Value
FROM Spo_SitePropertyBag_Current p JOIN m ON m.PK = lower(trim(p.PropertyKey))
WHERE p.SiteUrl IS NOT NULL;

-- One row per site collection (Spo_Site, personal sites included), with owners, group, size, activity, state and classification.
--   SiteKey         the site URL in lower case without a trailing slash: the key every other Site_ view uses.
--   Kind            Personal (flagged personal by the site list, or a OneDrive template), Group-connected (a group id is known, or a Group template),
--                   Communication, Channel, Team site (a classic team site template without a group), else Other. Template = the tenant property, else the usage report's.
--   Created         the site list's created time, else the root web's.
--   OwnerState      what the owners are, in the words of the other packs: 'Owned by people', 'Owned through a group' (the owners are an owning group, Microsoft 365 or security: nobody is listed as a person, which is not 'no owner'), 'Owned by people and through a group', 'No owner' (scanned, nobody and no group), 'Not known' (personal site, or the owner scan has not read the site). DirectOwners counts people and OwnerGroups counts groups, apart.
--   OwnerStatus     Scanned (the owner visit read the site), Not scanned (no owner visit has run for it), Not collected (personal sites are not visited),
--                   Site gone (the visit got 404), Locked (the visit got 423). Owner counts and the owner rules only apply to Scanned sites.
--   DirectOwners    distinct people (users and guests) among the site collection administrators and the members of the associated owners group.
--   OwnerGroups     distinct groups among them: a Microsoft 365 group's owners and security groups. Who is in such a group is not collected here
--                   (graph-groups lands members, not owners), so a site owned through its group counts as owned and is never called a one-owner site.
--   DeadOwners      direct owners whose account is disabled, or that no longer exist in the directory (only when users are loaded).
--   GuestOwners     direct owners that are guests; EveryonePrincipals: "everyone" or "everyone except external users" listed as owner or administrator.
--   GroupName, GroupVisibility   from Entra_Group (Public, Private); empty when the group is not in the store. GroupLoaded says the group table has rows.
--   GroupStatus     No group (no group id), Not loaded (the site has a group id but no groups were loaded: privacy unknown), Gone (loaded groups, this one is not among them), Public, Private, Other (any other visibility).
--   Size            BytesUsed, QuotaBytes, FileCount, ActiveFileCount come from the newest usage report load; PercentOfQuota = used / quota, one decimal.
--   ReportLastActivity  the usage report's last activity date (yyyy-mm-dd), empty when the report has no row or no date for the site. ReportAsOfUtc  the report's Report Refresh Date (the date its data is as of; a row without one takes the newest
--                   refresh date of the report). ReportLagDays  whole days between that date and the end of the newest complete load of the report feed: how far behind the data was when it was collected.
--   ObjectLastModified  the latest of the dates read from the SITE ITSELF: the tenant property's last content change, the root web's last item change and the site list's last modified time. A different kind of date from the report's (the site list's
--                   modified time is not user activity), so it is shown beside it and NEVER taken as the later of the two; nothing below reads it.
--   ActivityData    'Usage report' (the report has a date for the site), 'Site data only' (only ObjectLastModified), 'None'.
--   DaysSinceActivity  whole days from ReportLastActivity to ReportAsOfUtc (never to today). ActivityStatus: Active, Inactive (older than InactiveDays), No data. A site is only Inactive or Active when the usage report has a row and a date for it (InUsageReport 1):
--                   a usage report that is empty or silent about the site is a warning, not a zero. No report row, or no date: No data (and no Inactive finding).--   LifecycleStatus Gone, Archived, No access, Read-only, Locked (visit says locked, reason unknown), Open.
--   SharingSetting  the tenant property in words; SharingRank 0 to 3 (Disabled .. ExternalUserAndGuestSharing); TenantRank the tenant default's rank (setting, else the most common).
--   Classification  the value of the property mapped to ClassificationLabel.
DROP VIEW IF EXISTS Site_Inventory;
CREATE VIEW Site_Inventory AS
WITH st AS MATERIALIZED (SELECT * FROM Site_Setting),
     s AS MATERIALIZED (
         SELECT lower(rtrim(trim(WebUrl), '/')) AS K, lower(SiteId) AS SiteId, rtrim(trim(WebUrl), '/') AS SiteUrl, DisplayName, CreatedDateTime, LastModifiedDateTime,
                CASE WHEN lower(CAST(IsPersonalSite AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS IsPersonal
         FROM Spo_Site_Current WHERE WebUrl IS NOT NULL AND trim(WebUrl) <> ''),
     ov AS MATERIALIZED (SELECT lower(rtrim(trim(SiteUrl), '/')) AS K, State, lower(NULLIF(trim(GroupId), '')) AS GroupId FROM Spo_SiteOwnerVisit_Current WHERE SiteUrl IS NOT NULL),
     wb AS MATERIALIZED (SELECT lower(rtrim(trim(SiteUrl), '/')) AS K, State, lower(NULLIF(trim(GroupId), '')) AS GroupId, NULLIF(trim(Title), '') AS Title, Created, LastItemModifiedDate
                         FROM Spo_SiteWeb_Current WHERE SiteUrl IS NOT NULL),
     bv AS MATERIALIZED (SELECT lower(rtrim(trim(SiteUrl), '/')) AS K, State FROM Spo_SitePropertyBagVisit_Current WHERE SiteUrl IS NOT NULL),
     dir AS MATERIALIZED (SELECT EXISTS (SELECT 1 FROM Entra_User_Current) AS HasUsers, EXISTS (SELECT 1 FROM Entra_Group_Current) AS HasGroups),
     p AS MATERIALIZED (
         SELECT SiteUrl AS U, CASE WHEN PrincipalType IN ('user', 'guest') THEN 1 WHEN PrincipalType IN ('m365group-owners', 'securitygroup') THEN 2 ELSE 3 END AS Cls,
                CASE WHEN PrincipalType = 'guest' THEN 1 ELSE 0 END AS IsGuest, COALESCE(ObjectId, GroupId, Login) AS PK, ObjectId AS Oid,
                COALESCE(NULLIF(DisplayName, ''), NULLIF(Upn, ''), NULLIF(Email, '')) AS Nm
         FROM Spo_SiteOwner_Current WHERE SiteUrl IS NOT NULL AND PrincipalType IN ('user', 'guest', 'm365group-owners', 'securitygroup', 'everyone', 'everyone-except-external')),
     g AS MATERIALIZED (SELECT U, Cls, PK, MAX(IsGuest) AS IsGuest, MAX(Oid) AS Oid, MAX(Nm) AS Nm FROM p GROUP BY U, Cls, PK),
     pid AS MATERIALIZED (SELECT DISTINCT Oid FROM g WHERE Cls = 1 AND Oid IS NOT NULL),
     pu AS MATERIALIZED (
         SELECT pid.Oid AS Oid, CASE WHEN u.Id IS NULL THEN (SELECT HasUsers FROM dir) WHEN lower(CAST(u.AccountEnabled AS TEXT)) IN ('0', 'false') THEN 1 ELSE 0 END AS Dead,
                CASE WHEN u.UserType = 'Guest' THEN 1 ELSE 0 END AS UGuest
         FROM pid LEFT JOIN Entra_User_Current u ON u.Id = pid.Oid COLLATE NOCASE),
     ow AS MATERIALIZED (
         SELECT lower(rtrim(trim(g.U), '/')) AS K, SUM(g.Cls = 1) AS DirectOwners, SUM(g.Cls = 2) AS OwnerGroups,
                SUM(g.Cls = 1 AND COALESCE(pu.Dead, CASE WHEN g.Oid IS NULL THEN (SELECT HasUsers FROM dir) ELSE 0 END) = 1) AS DeadOwners,
                SUM(g.Cls = 1 AND (g.IsGuest = 1 OR COALESCE(pu.UGuest, 0) = 1)) AS GuestOwners, SUM(g.Cls = 3) AS EveryonePrincipals,
                MIN(CASE WHEN g.Cls = 1 THEN g.Nm END) AS FirstOwner
         FROM g LEFT JOIN pu ON pu.Oid = g.Oid GROUP BY g.U),
     gr AS MATERIALIZED (
         SELECT id AS GroupId, displayName AS GroupName, visibility AS GroupVisibility FROM Entra_Group_Current
         WHERE id IN (SELECT GroupId FROM ov WHERE GroupId IS NOT NULL UNION SELECT GroupId FROM wb WHERE GroupId IS NOT NULL UNION SELECT lower(NULLIF(trim(GroupId), '')) FROM Spo_TenantSite_Current WHERE GroupId IS NOT NULL
                       UNION SELECT lower(NULLIF(trim(GroupId), '')) FROM Spo_SiteAdmin_Current WHERE GroupId IS NOT NULL)),
     gl AS MATERIALIZED (
         SELECT g.id AS GroupId, MAX(l.EndedUtc) AS LastSeen FROM Entra_Group g JOIN Load l ON l.LoadId = g._LoadId
         WHERE g.id IN (SELECT COALESCE(ov.GroupId, wb.GroupId) FROM ov LEFT JOIN wb ON wb.K = ov.K WHERE COALESCE(ov.GroupId, wb.GroupId) IS NOT NULL) AND g.id NOT IN (SELECT GroupId FROM gr)
         GROUP BY g.id),
     rp AS MATERIALIZED (
         SELECT COALESCE(NULLIF(lower(trim(Site_Id)), ''), lower(rtrim(trim(Site_URL), '/'))) AS JK, lower(rtrim(trim(Site_URL), '/')) AS K,
                CASE WHEN Last_Activity_Date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(Last_Activity_Date, 1, 10) END AS LastActivity,
                COALESCE(CASE WHEN Report_Refresh_Date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(Report_Refresh_Date, 1, 10) END, (SELECT MAX(substr(Report_Refresh_Date, 1, 10)) FROM Report_SharePointSiteUsageDetail_Current)) AS AsOf,
                CAST(NULLIF(trim(Storage_Used__Byte_), '') AS INTEGER) AS Bytes, CAST(NULLIF(trim(Storage_Allocated__Byte_), '') AS INTEGER) AS QuotaBytes,
                CAST(NULLIF(trim(File_Count), '') AS INTEGER) AS Files, CAST(NULLIF(trim(Active_File_Count), '') AS INTEGER) AS ActiveFiles,
                NULLIF(trim(Root_Web_Template), '') AS Template, NULLIF(trim(Owner_Display_Name), '') AS OwnerName
         FROM Report_SharePointSiteUsageDetail_Current WHERE (NULLIF(trim(Site_Id), '') IS NOT NULL OR NULLIF(trim(Site_URL), '') IS NOT NULL) AND lower(COALESCE(Is_Deleted, '')) NOT IN ('true', '1')),
     ta AS MATERIALIZED (
         SELECT lower(rtrim(trim(SiteUrl), '/')) AS K, lower(NULLIF(trim(GroupId), '')) AS GroupId, NULLIF(trim(Template), '') AS Template, NULLIF(trim(LockState), '') AS LockState,
                CASE trim(CAST(SharingCapability AS TEXT)) WHEN '0' THEN 'Disabled' WHEN '1' THEN 'ExternalUserSharingOnly' WHEN '2' THEN 'ExternalUserAndGuestSharing' WHEN '3' THEN 'ExistingExternalUserSharingOnly'
                     WHEN '' THEN NULL ELSE trim(CAST(SharingCapability AS TEXT)) END AS SharingCapability,
                NULLIF(trim(SensitivityLabel), '') AS SensitivityLabel, NULLIF(trim(ArchiveStatus), '') AS ArchiveStatus,
                CASE WHEN lower(CAST(IsTeamsConnected AS TEXT)) IN ('1', 'true') THEN 1 WHEN lower(CAST(IsTeamsConnected AS TEXT)) IN ('0', 'false') THEN 0 END AS IsTeamsConnected,
                CASE WHEN LastContentModifiedDate GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(LastContentModifiedDate, 1, 10) END AS LastContent
         FROM Spo_SiteAdmin_Current WHERE SiteUrl IS NOT NULL),
     tt AS MATERIALIZED (
         SELECT lower(rtrim(trim(Url), '/')) AS K, lower(NULLIF(trim(GroupId), '')) AS GroupId, NULLIF(trim(Template), '') AS Template, NULLIF(trim(LockState), '') AS LockState,
                NULLIF(trim(SharingCapability), '') AS SharingCapability, NULLIF(trim(SensitivityLabel), '') AS SensitivityLabel, NULLIF(trim(ArchiveStatus), '') AS ArchiveStatus,
                CASE WHEN lower(CAST(IsTeamsConnected AS TEXT)) IN ('1', 'true') THEN 1 WHEN lower(CAST(IsTeamsConnected AS TEXT)) IN ('0', 'false') THEN 0 END AS IsTeamsConnected,
                CASE WHEN LastContentModifiedDate GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(LastContentModifiedDate, 1, 10) END AS LastContent
         FROM Spo_TenantSite_Current WHERE Url IS NOT NULL),
     rl AS MATERIALIZED (SELECT substr(MAX(EndedUtc), 1, 10) AS D FROM Load WHERE Feed = 'graph-report-sharepoint-site-usage' AND Status = 'Complete'),
     tp AS MATERIALIZED (SELECT * FROM ta UNION ALL SELECT * FROM tt WHERE K NOT IN (SELECT K FROM ta)),
     tr AS MATERIALIZED (
         SELECT COALESCE((SELECT CASE lower(TenantSharing) WHEN 'disabled' THEN 0 WHEN 'existingexternalusersharingonly' THEN 1 WHEN 'externalusersharingonly' THEN 2 WHEN 'externaluserandguestsharing' THEN 3 END FROM st),
                         (SELECT r FROM (SELECT CASE lower(SharingCapability) WHEN 'disabled' THEN 0 WHEN 'existingexternalusersharingonly' THEN 1 WHEN 'externalusersharingonly' THEN 2 WHEN 'externaluserandguestsharing' THEN 3 END AS r, COUNT(*) AS n
                                         FROM tp WHERE SharingCapability IS NOT NULL GROUP BY 1) WHERE r IS NOT NULL ORDER BY n DESC, r LIMIT 1)) AS TenantRank),
     cl AS MATERIALIZED (SELECT SiteKey AS K, MIN(Value) AS Classification FROM Site_Property WHERE Label = (SELECT ClassificationLabel FROM st) AND Value IS NOT NULL GROUP BY SiteKey),
     tm AS MATERIALIZED (SELECT lower(id) AS K, MIN(displayName) AS TeamName FROM Teams_Team_Current WHERE id IS NOT NULL GROUP BY lower(id)),
     b AS (
         SELECT s.K, s.SiteId, s.SiteUrl, s.IsPersonal, s.DisplayName, wb.Title AS WebTitle, COALESCE(tp.Template, rp.Template, rq.Template) AS Template,
                COALESCE(s.CreatedDateTime, wb.Created) AS Created,
                COALESCE(ov.GroupId, wb.GroupId, tp.GroupId) AS GroupId,
                ov.K AS OvK, ov.State AS OvState, wb.State AS WbState, bv.State AS BvState,
                ow.DirectOwners, ow.OwnerGroups, ow.DeadOwners, ow.GuestOwners, ow.EveryonePrincipals, ow.FirstOwner, COALESCE(rp.OwnerName, rq.OwnerName) AS ReportOwner,
                gr.GroupName, gr.GroupVisibility, (SELECT HasGroups FROM dir) AS HasGroups, gl.LastSeen AS GroupLastSeen,
                COALESCE(rp.Bytes, rq.Bytes) AS Bytes, COALESCE(rp.QuotaBytes, rq.QuotaBytes) AS QuotaBytes, COALESCE(rp.Files, rq.Files) AS Files, COALESCE(rp.ActiveFiles, rq.ActiveFiles) AS ActiveFiles, COALESCE(rp.JK, rq.JK) AS RpK,
                COALESCE(rp.LastActivity, rq.LastActivity) AS ReportLastActivity, COALESCE(rp.AsOf, rq.AsOf) AS ReportAsOf,
                NULLIF(MAX(COALESCE(tp.LastContent, ''),
                           COALESCE(CASE WHEN wb.LastItemModifiedDate GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(wb.LastItemModifiedDate, 1, 10) END, ''),
                           COALESCE(CASE WHEN s.LastModifiedDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(s.LastModifiedDateTime, 1, 10) END, '')), '') AS ObjectLastModified,                tp.LockState, tp.SharingCapability, tp.SensitivityLabel, tp.ArchiveStatus, tp.IsTeamsConnected, tp.K AS TpK,
                cl.Classification, tm.TeamName AS TeamName
         FROM s
         LEFT JOIN ov ON ov.K = s.K LEFT JOIN wb ON wb.K = s.K LEFT JOIN bv ON bv.K = s.K LEFT JOIN ow ON ow.K = s.K
         LEFT JOIN rp ON rp.JK = s.SiteId LEFT JOIN rp rq ON rp.JK IS NULL AND rq.JK = s.K LEFT JOIN tp ON tp.K = s.K LEFT JOIN cl ON cl.K = s.K LEFT JOIN tm ON tm.K = COALESCE(ov.GroupId, wb.GroupId, tp.GroupId)
         LEFT JOIN gr ON gr.GroupId = COALESCE(ov.GroupId, wb.GroupId, tp.GroupId)
         LEFT JOIN gl ON gl.GroupId = COALESCE(ov.GroupId, wb.GroupId, tp.GroupId))
SELECT
    b.K AS SiteKey, b.SiteId, b.SiteUrl, COALESCE(b.WebTitle, NULLIF(trim(b.DisplayName), ''), b.SiteUrl) AS Title,
    CASE WHEN b.IsPersonal = 1 OR lower(COALESCE(b.Template, '')) LIKE 'onedrive%' OR lower(COALESCE(b.Template, '')) LIKE 'spspers%' THEN 'Personal'
         WHEN b.GroupId IS NOT NULL OR lower(COALESCE(b.Template, '')) LIKE '%group%' THEN 'Group-connected'
         WHEN lower(COALESCE(b.Template, '')) LIKE '%channel%' THEN 'Channel'
         WHEN lower(COALESCE(b.Template, '')) LIKE '%communication%' OR lower(COALESCE(b.Template, '')) LIKE 'sitepagepublishing%' THEN 'Communication'
         WHEN lower(COALESCE(b.Template, '')) LIKE 'sts%' OR lower(COALESCE(b.Template, '')) LIKE '%team site%' THEN 'Team site'
         ELSE 'Other' END AS Kind,
    b.Template, b.IsPersonal, b.Created,
    CASE WHEN b.Created GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN MAX(0, CAST(julianday(st.DataDate) - julianday(b.Created) AS INTEGER)) END AS AgeDays,
    b.GroupId, b.GroupName, b.GroupVisibility, CASE WHEN b.HasGroups = 1 THEN 1 ELSE 0 END AS GroupLoaded, b.GroupLastSeen,
    CASE WHEN b.GroupId IS NULL THEN 0 WHEN b.HasGroups = 0 THEN NULL WHEN b.GroupName IS NULL AND b.GroupVisibility IS NULL THEN 1 ELSE 0 END AS GroupGone,
    CASE WHEN b.GroupId IS NULL THEN 'No group' WHEN b.HasGroups = 0 THEN 'Not loaded' WHEN b.GroupName IS NULL AND b.GroupVisibility IS NULL THEN 'Gone' WHEN lower(COALESCE(b.GroupVisibility, '')) = 'public' THEN 'Public'
         WHEN lower(COALESCE(b.GroupVisibility, '')) = 'private' THEN 'Private' ELSE 'Other' END AS GroupStatus,
    CASE WHEN b.IsPersonal = 1 THEN 'Not collected' WHEN b.OvK IS NULL THEN 'Not scanned' WHEN b.OvState = 'Active' THEN 'Scanned'
         WHEN b.OvState = 'Deleted' THEN 'Site gone' WHEN b.OvState = 'Locked' THEN 'Locked' ELSE 'Not scanned' END AS OwnerStatus,
    CASE WHEN b.IsPersonal = 1 OR b.OvK IS NULL OR b.OvState NOT IN ('Active') THEN 'Not known'
         WHEN COALESCE(b.DirectOwners, 0) > 0 AND COALESCE(b.OwnerGroups, 0) > 0 THEN 'Owned by people and through a group'
         WHEN COALESCE(b.DirectOwners, 0) > 0 THEN 'Owned by people'
         WHEN COALESCE(b.OwnerGroups, 0) > 0 THEN 'Owned through a group'
         ELSE 'No owner' END AS OwnerState,
    CASE WHEN 'Deleted' IN (COALESCE(b.OvState, ''), COALESCE(b.WbState, ''), COALESCE(b.BvState, '')) THEN 1 ELSE 0 END AS SiteGone,
    COALESCE(b.DirectOwners, 0) AS DirectOwners, COALESCE(b.OwnerGroups, 0) AS OwnerGroups, COALESCE(b.DeadOwners, 0) AS DeadOwners, COALESCE(b.GuestOwners, 0) AS GuestOwners,
    COALESCE(b.EveryonePrincipals, 0) AS EveryonePrincipals, COALESCE(b.ReportOwner, b.FirstOwner) AS OwnerName,
    b.Bytes AS BytesUsed, b.QuotaBytes, b.Files AS FileCount, b.ActiveFiles AS ActiveFileCount,
    CASE WHEN b.Bytes IS NOT NULL AND b.QuotaBytes > 0 THEN ROUND(100.0 * b.Bytes / b.QuotaBytes, 1) END AS PercentOfQuota,
    b.ReportLastActivity, b.ReportAsOf AS ReportAsOfUtc,
    CASE WHEN b.ReportAsOf IS NULL OR (SELECT D FROM rl) IS NULL THEN NULL ELSE CAST(julianday((SELECT D FROM rl)) - julianday(b.ReportAsOf) AS INTEGER) END AS ReportLagDays,
    b.ObjectLastModified,
    CASE WHEN b.ReportLastActivity IS NOT NULL THEN 'Usage report' WHEN b.ObjectLastModified IS NOT NULL THEN 'Site data only' ELSE 'None' END AS ActivityData,
    CASE WHEN b.ReportLastActivity IS NOT NULL AND b.ReportAsOf IS NOT NULL THEN CAST(julianday(b.ReportAsOf) - julianday(b.ReportLastActivity) AS INTEGER) END AS DaysSinceActivity,
    CASE WHEN b.ReportLastActivity IS NULL OR b.RpK IS NULL OR b.ReportAsOf IS NULL THEN 'No data' WHEN julianday(b.ReportAsOf) - julianday(b.ReportLastActivity) > st.InactiveDays THEN 'Inactive' ELSE 'Active' END AS ActivityStatus,    CASE WHEN 'Deleted' IN (COALESCE(b.OvState, ''), COALESCE(b.WbState, ''), COALESCE(b.BvState, '')) THEN 'Gone'
         WHEN lower(COALESCE(b.ArchiveStatus, '')) IN ('recentlyarchived', 'fullyarchived') THEN 'Archived'
         WHEN lower(COALESCE(b.LockState, '')) = 'noaccess' THEN 'No access' WHEN lower(COALESCE(b.LockState, '')) = 'readonly' THEN 'Read-only'
         WHEN 'Locked' IN (COALESCE(b.OvState, ''), COALESCE(b.WbState, ''), COALESCE(b.BvState, '')) THEN 'Locked' ELSE 'Open' END AS LifecycleStatus,
    b.SharingCapability,
    CASE lower(COALESCE(b.SharingCapability, '')) WHEN 'disabled' THEN 'Organisation only' WHEN 'existingexternalusersharingonly' THEN 'Existing guests'
         WHEN 'externalusersharingonly' THEN 'New and existing guests' WHEN 'externaluserandguestsharing' THEN 'Anyone' ELSE 'Not collected' END AS SharingSetting,
    CASE lower(COALESCE(b.SharingCapability, '')) WHEN 'disabled' THEN 0 WHEN 'existingexternalusersharingonly' THEN 1 WHEN 'externalusersharingonly' THEN 2 WHEN 'externaluserandguestsharing' THEN 3 END AS SharingRank,
    (SELECT TenantRank FROM tr) AS TenantRank,
    b.SensitivityLabel, b.ArchiveStatus, b.IsTeamsConnected, b.Classification,
    CASE WHEN b.RpK IS NOT NULL THEN 1 ELSE 0 END AS InUsageReport, CASE WHEN b.TpK IS NOT NULL THEN 1 ELSE 0 END AS InTenantProperties,
    st.InactiveDays AS InactiveDays, st.LargeSiteGB AS LargeSiteGB, st.QuotaWarnPercent AS QuotaWarnPercent, st.ClassificationLabel AS ClassificationLabel, st.GroupGoneMinGB AS GroupGoneMinGB,
    -- Words and sizes (the last columns, added beside the raw ones). TemplateName: the template in words ('Microsoft 365 group site', 'Team site (no group)', 'Team site (classic)', 'Communication site', 'Teams channel site', 'Teams private channel site', 'OneDrive', 'Other template'; 'Not known' when no template is landed).
    -- GroupVisibilityName: 'Public', 'Private', 'Hidden membership', 'No group' (the site carries no group id), 'Not known' (a group id, but no visibility landed). TeamName: the name of the connected team (the Teams list, by group id); empty when no team is landed for the group. UsedGB, LimitGB: BytesUsed and QuotaBytes in gigabytes (1 GB = 1,073,741,824 bytes), 2 decimals, empty when the usage report has no figure.
    CASE WHEN b.Template IS NULL THEN 'Not known' ELSE CASE upper(b.Template) WHEN 'GROUP#0' THEN 'Microsoft 365 group site' WHEN 'GROUP' THEN 'Microsoft 365 group site' WHEN 'STS#3' THEN 'Team site (no group)' WHEN 'TEAM SITE' THEN 'Team site (no group)' WHEN 'STS#0' THEN 'Team site (classic)'
         WHEN 'SITEPAGEPUBLISHING#0' THEN 'Communication site' WHEN 'COMMUNICATION SITE' THEN 'Communication site' WHEN 'TEAMCHANNEL#0' THEN 'Teams channel site' WHEN 'TEAMCHANNEL#1' THEN 'Teams private channel site' WHEN 'ONEDRIVE' THEN 'OneDrive'
         ELSE CASE WHEN upper(b.Template) LIKE 'SPSPERS%' THEN 'OneDrive' ELSE 'Other template' END END END AS TemplateName,
    CASE WHEN b.GroupId IS NULL THEN 'No group' WHEN b.GroupVisibility IS NULL THEN 'Not known' WHEN b.GroupVisibility = 'HiddenMembership' THEN 'Hidden membership' ELSE b.GroupVisibility END AS GroupVisibilityName,
    b.TeamName AS TeamName, ROUND(b.Bytes / 1073741824.0, 2) AS UsedGB, ROUND(b.QuotaBytes / 1073741824.0, 2) AS LimitGB
FROM b CROSS JOIN st;

-- The clean-up reasons of every site as separate 0/1 flags, and how many a site has (FlagCount; sites with several reasons come first when sorted by it).
-- The flags state facts and do not depend on the switches of Site_Rule. A site is never hidden: personal sites are in (Kind says so).
--   NoOwner          scanned, not personal, and no person and no owning group among its owners and administrators.
--   OwnerGone        scanned, owned by people only, and every one of them is disabled or no longer in the directory (needs users loaded).
--   SingleOwner      scanned, exactly one person and no owning group.
--   ExternalOwner    a guest is an owner or administrator.
--   OpenToEveryone   "everyone" or "everyone except external users" is an owner or administrator.
--   GroupGone     the site carries a group id and the group is not in the newest groups load (GroupGoneRaw is NULL when no groups load exists, GroupLastSeen the end of the last load that had the group). GroupGoneBig: ... and it holds at least GroupGoneMinGB gigabytes.
--   PublicGroup      the connected group is public (Entra_Group visibility).
--   Inactive         ActivityStatus is Inactive; InactiveLarge: ... and at least LargeSiteGB gigabytes used (needs the usage report for the size).
--   NearQuota        used at least QuotaWarnPercent of the storage limit.
--   Locked           Lifecycle is Locked, No access, Read-only or Archived.
--   SiteGone         a visit got 404 for the site: it is in the site list but no longer answers.
--   OpenerThanTenant the site's sharing setting is more open than the tenant default (SharingRank above TenantRank; needs the tenant properties).
--   NoClassification the setting ClassificationLabel is set, the site is not personal and the mapped property is empty or absent.
DROP VIEW IF EXISTS Site_Flag;
CREATE VIEW Site_Flag AS
WITH f AS (
    SELECT i.SiteKey, i.SiteUrl, i.Title, i.Kind, i.Template, i.OwnerName, i.Created, i.BytesUsed, i.QuotaBytes, i.PercentOfQuota, i.ReportLastActivity, i.ReportAsOfUtc, i.DaysSinceActivity, i.ActivityStatus,
           i.LifecycleStatus, i.OwnerStatus, i.DirectOwners, i.OwnerGroups, i.SharingSetting, i.Classification, i.GroupName, i.GroupVisibility, i.GroupId, i.GroupLastSeen, i.GroupGone AS GroupGoneRaw,
           CASE WHEN i.OwnerStatus = 'Scanned' AND i.IsPersonal = 0 AND i.DirectOwners = 0 AND i.OwnerGroups = 0 THEN 1 ELSE 0 END AS NoOwner,
           CASE WHEN i.OwnerStatus = 'Scanned' AND i.DirectOwners > 0 AND i.OwnerGroups = 0 AND i.DeadOwners = i.DirectOwners THEN 1 ELSE 0 END AS OwnerGone,
           CASE WHEN i.OwnerStatus = 'Scanned' AND i.DirectOwners = 1 AND i.OwnerGroups = 0 THEN 1 ELSE 0 END AS SingleOwner,
           CASE WHEN i.GuestOwners > 0 THEN 1 ELSE 0 END AS ExternalOwner,
           CASE WHEN i.EveryonePrincipals > 0 THEN 1 ELSE 0 END AS OpenToEveryone,
           COALESCE(i.GroupGone, 0) AS GroupGone,
           CASE WHEN i.GroupGone = 1 AND COALESCE(i.BytesUsed, 0) >= i.GroupGoneMinGB * 1073741824.0 THEN 1 ELSE 0 END AS GroupGoneBig,
           CASE WHEN lower(COALESCE(i.GroupVisibility, '')) = 'public' THEN 1 ELSE 0 END AS PublicGroup,
           CASE WHEN i.ActivityStatus = 'Inactive' THEN 1 ELSE 0 END AS Inactive,
           CASE WHEN i.ActivityStatus = 'Inactive' AND i.BytesUsed >= i.LargeSiteGB * 1073741824.0 THEN 1 ELSE 0 END AS InactiveLarge,
           CASE WHEN i.PercentOfQuota >= i.QuotaWarnPercent THEN 1 ELSE 0 END AS NearQuota,
           CASE WHEN i.LifecycleStatus IN ('Locked', 'No access', 'Read-only', 'Archived') THEN 1 ELSE 0 END AS Locked,
           i.SiteGone,
           CASE WHEN i.SharingRank IS NOT NULL AND i.TenantRank IS NOT NULL AND i.SharingRank > i.TenantRank THEN 1 ELSE 0 END AS OpenerThanTenant,
           CASE WHEN i.ClassificationLabel IS NOT NULL AND i.IsPersonal = 0 AND i.Classification IS NULL THEN 1 ELSE 0 END AS NoClassification
    FROM Site_Inventory i)
SELECT f.*,
       f.NoOwner + f.OwnerGone + f.SingleOwner + f.ExternalOwner + f.OpenToEveryone + f.GroupGone + f.PublicGroup + f.Inactive + f.InactiveLarge + f.NearQuota + f.Locked + f.SiteGone + f.OpenerThanTenant + f.NoClassification AS FlagCount,
       trim(CASE WHEN f.NoOwner = 1 THEN 'NoOwner ' ELSE '' END || CASE WHEN f.OwnerGone = 1 THEN 'OwnerGone ' ELSE '' END || CASE WHEN f.SingleOwner = 1 THEN 'SingleOwner ' ELSE '' END ||
            CASE WHEN f.ExternalOwner = 1 THEN 'ExternalOwner ' ELSE '' END || CASE WHEN f.OpenToEveryone = 1 THEN 'OpenToEveryone ' ELSE '' END || CASE WHEN f.GroupGone = 1 THEN 'GroupGone ' ELSE '' END ||
            CASE WHEN f.PublicGroup = 1 THEN 'PublicGroup ' ELSE '' END || CASE WHEN f.Inactive = 1 THEN 'Inactive ' ELSE '' END || CASE WHEN f.InactiveLarge = 1 THEN 'InactiveLarge ' ELSE '' END ||
            CASE WHEN f.NearQuota = 1 THEN 'NearQuota ' ELSE '' END || CASE WHEN f.Locked = 1 THEN 'Locked ' ELSE '' END || CASE WHEN f.SiteGone = 1 THEN 'SiteGone ' ELSE '' END ||
            CASE WHEN f.OpenerThanTenant = 1 THEN 'OpenerThanTenant ' ELSE '' END || CASE WHEN f.NoClassification = 1 THEN 'NoClassification ' ELSE '' END) AS FlagList
FROM f;

-- One row per finding, the same columns in every pack: Pack, Rule, Priority (1 high, 2 medium, 3 low), ObjectType, ObjectKey, ObjectName, Detail, WhatToDo.
-- One finding per site and rule for every rule that Site_Rule has enabled; the priority is the rule's (Setup_SiteRule or the default). A site that is
-- inactive and large gets InactiveLarge only (the more specific rule), not Inactive as well. ObjectKey is the SiteKey (the key of the Look-up).
-- The second SELECT adds the exposure rules SEARCHOPEN, EVERYONE, EVERYONEPRIVATEGROUP and EVERYONEOPENSEARCH from Site_SearchExposure (kept before this view). A grant that is expected by design is in none of them.
DROP VIEW IF EXISTS Site_ActionAll;
CREATE VIEW Site_ActionAll AS
WITH f AS MATERIALIZED (SELECT * FROM Site_Flag WHERE FlagCount > 0),
     r AS MATERIALIZED (SELECT Rule, Priority, PrioritySet FROM Site_Rule WHERE Enabled = 1 AND Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'sites' AND State = 'Not collected'))
SELECT 'sites' AS Pack, r.Rule AS Rule, CASE WHEN r.Rule = 'GroupGone' AND r.PrioritySet = 0 THEN CASE WHEN f.GroupGoneBig = 1 THEN 1 ELSE 2 END ELSE r.Priority END AS Priority, 'Site' AS ObjectType, f.SiteKey AS ObjectKey, f.Title AS ObjectName,
       CASE r.Rule
            WHEN 'NoOwner' THEN f.Kind || ' site created ' || COALESCE(substr(f.Created, 1, 10), 'on an unknown date') || ' with no owner or owner group on record.'
            WHEN 'OwnerGone' THEN 'All ' || f.DirectOwners || ' owner(s) are disabled or no longer in the directory.'
            WHEN 'OpenToEveryone' THEN 'Everyone (or everyone except external users) is listed as an owner or administrator.'
            WHEN 'GroupGone' THEN 'The connected group was deleted' || COALESCE(' (last seen ' || substr(f.GroupLastSeen, 1, 10) || ')', '') || '; the site remains and holds ' || ROUND(COALESCE(f.BytesUsed, 0) / 1073741824.0, 1) || ' GB.'
            WHEN 'ExternalOwner' THEN 'At least one owner or administrator is a guest account.'
            WHEN 'InactiveLarge' THEN 'No use recorded for ' || COALESCE(f.DaysSinceActivity, 0) || ' days before the usage report of ' || COALESCE(f.ReportAsOfUtc, 'an unknown date') || '; ' || ROUND(COALESCE(f.BytesUsed, 0) / 1073741824.0, 1) || ' GB used.'
            WHEN 'NearQuota' THEN ROUND(f.PercentOfQuota, 1) || ' percent of the storage limit is used.'
            WHEN 'OpenerThanTenant' THEN 'External sharing is set to ' || f.SharingSetting || ', more open than the tenant default.'
            WHEN 'SingleOwner' THEN 'Only one person owns the site' || COALESCE(' (' || f.OwnerName || ')', '') || '.'
            WHEN 'PublicGroup' THEN 'The connected group ' || COALESCE(f.GroupName, '') || ' is public: any member of the organisation can join it.'
            WHEN 'Inactive' THEN 'No use recorded for ' || COALESCE(f.DaysSinceActivity, 0) || ' days before the usage report of ' || COALESCE(f.ReportAsOfUtc, 'an unknown date') || ' (last on ' || COALESCE(f.ReportLastActivity, 'unknown') || ').'
            WHEN 'Locked' THEN 'The site is ' || lower(f.LifecycleStatus) || '.'
            WHEN 'SiteGone' THEN 'The site is in the site list but did not answer the last visit (deleted).'
            WHEN 'NoClassification' THEN 'The classification property is empty or missing.' END AS Detail,
       CASE r.Rule
            WHEN 'NoOwner' THEN 'Check first who is responsible for the site and what it holds, then make a responsible person an owner; retire the site only after that check (retention, holds, links to it).'
            WHEN 'OwnerGone' THEN 'Replace the disabled or deleted owners with a current person.'
            WHEN 'OpenToEveryone' THEN 'Check first who relies on this access, then remove everyone from the owners and administrators of the site.'
            WHEN 'GroupGone' THEN 'The group behind this site was deleted but the site remains, usually because retention holds it. Review the retention policy or hold; former owners cannot remove it.'
            WHEN 'ExternalOwner' THEN 'Confirm that the guest should own this site, or replace the guest with a member of the organisation.'
            WHEN 'InactiveLarge' THEN 'Check first: ask the owner whether the site is still needed, and check retention, holds and what links to the site; only then archive or delete it to release storage.'
            WHEN 'NearQuota' THEN 'Raise the storage limit of the site or clean out content before it fills up.'
            WHEN 'OpenerThanTenant' THEN 'Check whether the site needs sharing this open and lower the setting if it does not.'
            WHEN 'SingleOwner' THEN 'Add a second owner so the site is not left without one.'
            WHEN 'PublicGroup' THEN 'Confirm that the group should be public, or make it private.'
            WHEN 'Inactive' THEN 'Check first: ask the owner whether the site is still needed, and check retention, holds and what links to the site; only then archive or delete it.'
            WHEN 'Locked' THEN 'Check that the lock, read-only state or archive is still wanted.'
            WHEN 'SiteGone' THEN 'Confirm that the site was deleted; the next site list drops it.'
            WHEN 'NoClassification' THEN 'Set the classification property on the site.' END AS WhatToDo
FROM f JOIN r ON CASE r.Rule
        WHEN 'NoOwner' THEN f.NoOwner WHEN 'OwnerGone' THEN f.OwnerGone WHEN 'OpenToEveryone' THEN f.OpenToEveryone WHEN 'GroupGone' THEN f.GroupGone
        WHEN 'ExternalOwner' THEN f.ExternalOwner WHEN 'InactiveLarge' THEN f.InactiveLarge WHEN 'NearQuota' THEN f.NearQuota WHEN 'OpenerThanTenant' THEN f.OpenerThanTenant
        WHEN 'SingleOwner' THEN f.SingleOwner WHEN 'PublicGroup' THEN f.PublicGroup WHEN 'Inactive' THEN CASE WHEN f.Inactive = 1 AND f.InactiveLarge = 0 THEN 1 ELSE 0 END
        WHEN 'Locked' THEN f.Locked WHEN 'SiteGone' THEN f.SiteGone WHEN 'NoClassification' THEN f.NoClassification ELSE 0 END = 1
UNION ALL
SELECT 'sites', r.Rule, CASE WHEN r.Rule = 'EVERYONE' AND r.PrioritySet = 0 THEN CASE WHEN e.EveryoneEdit = 1 THEN 1 ELSE 2 END ELSE r.Priority END, 'Site', e.SiteKey, e.Title,
       CASE r.Rule
            WHEN 'SEARCHOPEN' THEN 'The site is expected to be restricted from search (' || COALESCE(e.ExpectWhy, 'setup table') || ') but it is not restricted from organisation-wide search and Copilot.'
            WHEN 'EVERYONE' THEN (CASE e.EveryoneGrant WHEN 'Both' THEN 'Everyone and Everyone except external users have' ELSE e.EveryoneGrant || ' has' END) || ' the role ' || COALESCE(e.EveryoneRole, 'unknown') || ' on the site' || CASE WHEN e.EveryoneEdit = 1 THEN ' (it allows editing).' ELSE '.' END
            WHEN 'EVERYONEPRIVATEGROUP' THEN 'The connected group ' || COALESCE(e.GroupName, '') || ' is private (members only) but ' || (CASE e.EveryoneGrant WHEN 'Both' THEN 'Everyone and Everyone except external users have' ELSE e.EveryoneGrant || ' has' END) || ' the role ' || COALESCE(e.EveryoneRole, 'unknown') || ' on the site: the privacy of the group and the permissions of the site do not match' || CASE WHEN e.EveryoneEdit = 1 THEN ' (the role allows editing).' ELSE '.' END
            WHEN 'EVERYONEOPENSEARCH' THEN (CASE e.EveryoneGrant WHEN 'Both' THEN 'Everyone and Everyone except external users have' ELSE e.EveryoneGrant || ' has' END) || ' the role ' || COALESCE(e.EveryoneRole, 'unknown') || ' and the site is not restricted from organisation-wide search: anyone in the organisation can find its content, also through Copilot.' END,
       CASE r.Rule
            WHEN 'SEARCHOPEN' THEN 'Restrict the site from organisation-wide search and Copilot, or confirm that it should be searchable and remove it from the expect-restricted setup table.'
            WHEN 'EVERYONE' THEN 'Check whether the whole organisation should reach this site; if not, remove the everyone entry from the site permissions or from the site group that holds it.'
            WHEN 'EVERYONEPRIVATEGROUP' THEN 'Check first who relies on the everyone entry, then remove it from the site permissions or from the site group that holds it, or make the group public if the whole organisation should reach the site.'
            WHEN 'EVERYONEOPENSEARCH' THEN 'Check first who relies on the everyone entry, then remove it from the site, or restrict the site from organisation-wide search until its permissions are reviewed.' END
FROM Site_SearchExposure e JOIN r ON CASE r.Rule WHEN 'SEARCHOPEN' THEN e.SearchOpenExpected WHEN 'EVERYONE' THEN e.EveryoneFinding WHEN 'EVERYONEPRIVATEGROUP' THEN e.EveryonePrivateGroup WHEN 'EVERYONEOPENSEARCH' THEN e.EveryoneOpenSearchFinding ELSE 0 END = 1;

-- The principals that own or administer a site, one row per site, role and principal, with what each turned out to be (for the Look-up).
--   Role            SiteAdmin (site collection administrator) or OwnersGroup (member of the associated owners group).
--   PrincipalLabel  Person, Guest, Microsoft 365 group (owners), Microsoft 365 group (members), Security group, SharePoint group, App, Everyone,
--                   Everyone except external users, Unknown.
--   AccountStatus   for people: Enabled, Disabled, Not in directory (users are loaded and this one is not there), Directory not loaded; else Not a person.
DROP VIEW IF EXISTS Site_Owner;
CREATE VIEW Site_Owner AS
WITH d AS MATERIALIZED (SELECT EXISTS (SELECT 1 FROM Entra_User_Current) AS HasUsers),
     pid AS MATERIALIZED (SELECT DISTINCT ObjectId AS Oid FROM Spo_SiteOwner_Current WHERE PrincipalType IN ('user', 'guest') AND ObjectId IS NOT NULL),
     pu AS MATERIALIZED (SELECT pid.Oid AS Oid, u.Id AS UId, u.DisplayName AS UName, u.UserPrincipalName AS Upn, u.Department AS Department, u.UserType AS UserType, u.AccountEnabled AS AccountEnabled
                         FROM pid LEFT JOIN Entra_User_Current u ON u.Id = pid.Oid COLLATE NOCASE)
SELECT lower(rtrim(trim(o.SiteUrl), '/')) AS SiteKey, rtrim(trim(o.SiteUrl), '/') AS SiteUrl, o.Role, o.PrincipalType,
       CASE o.PrincipalType WHEN 'user' THEN 'Person' WHEN 'guest' THEN 'Guest' WHEN 'm365group-owners' THEN 'Microsoft 365 group (owners)' WHEN 'm365group-members' THEN 'Microsoft 365 group (members)'
            WHEN 'securitygroup' THEN 'Security group' WHEN 'spgroup' THEN 'SharePoint group' WHEN 'app' THEN 'App' WHEN 'everyone' THEN 'Everyone'
            WHEN 'everyone-except-external' THEN 'Everyone except external users' ELSE 'Unknown' END AS PrincipalLabel,
       COALESCE(NULLIF(o.DisplayName, ''), NULLIF(u.UName, ''), o.Login) AS Name, COALESCE(NULLIF(o.Upn, ''), NULLIF(u.Upn, ''), NULLIF(o.Email, '')) AS Account,
       COALESCE(o.ObjectId, o.GroupId) AS ObjectId, u.Department AS Department, u.UserType AS UserType,
       CASE WHEN o.PrincipalType NOT IN ('user', 'guest') THEN 'Not a person'
            WHEN u.UId IS NOT NULL AND lower(CAST(u.AccountEnabled AS TEXT)) IN ('0', 'false') THEN 'Disabled'
            WHEN u.UId IS NOT NULL THEN 'Enabled'
            WHEN (SELECT HasUsers FROM d) = 1 THEN 'Not in directory' ELSE 'Directory not loaded' END AS AccountStatus,
       -- RoleName (last column): the role in words: 'Site administrator' (SiteAdmin), 'Site owners group' (OwnersGroup, the word the pages use), else the role as landed; 'Not known' when none is landed.
       CASE WHEN NULLIF(o.Role, '') IS NULL THEN 'Not known' WHEN o.Role = 'SiteAdmin' THEN 'Site administrator' WHEN o.Role = 'OwnersGroup' THEN 'Site owners group' ELSE o.Role END AS RoleName
FROM Spo_SiteOwner_Current o LEFT JOIN pu u ON u.Oid = o.ObjectId AND o.PrincipalType IN ('user', 'guest')
WHERE o.SiteUrl IS NOT NULL;

-- Ownership in the shape every pack offers the home page (docs\reports.md, "The ownership contract"): one row per site and person who owns or administers it.
--   Only people (a user or a guest with an object id in the directory) get a row, once per site even if the person is both site administrator and a
--   member of the owners group. OwnerCount counts the PEOPLE who own the site (the same meaning as in the other packs); owning groups are counted apart (Site_Inventory.OwnerGroups) and
--   a site owned only through a group has no row here: Site_Inventory.OwnerState says 'Owned through a group' for it, which is not 'No owner'. IsSoleOwner = 1 when one person owns it and no owning group does.
--   PersonState  Disabled (the account is disabled), Gone (the users are loaded and do not hold the person), Guest (a guest account),
--                Active (an enabled member account); NULL when it cannot be told (the directory users are not loaded).
-- Read by Mgg_Ownership. Only sites the owner visit has read have rows.
DROP VIEW IF EXISTS Site_Ownership;
CREATE VIEW Site_Ownership AS
WITH o AS MATERIALIZED (SELECT SiteKey, PrincipalType, Name, ObjectId, UserType, AccountStatus FROM Site_Owner),
     n AS MATERIALIZED (SELECT SiteKey, COUNT(DISTINCT CASE WHEN PrincipalType IN ('user', 'guest') THEN COALESCE(lower(ObjectId), PrincipalType || ':' || COALESCE(Name, '')) END) AS N,
                               SUM(CASE WHEN PrincipalType IN ('m365group-owners', 'securitygroup') THEN 1 ELSE 0 END) AS G FROM o GROUP BY SiteKey),
     p AS MATERIALIZED (SELECT SiteKey, lower(ObjectId) AS PersonKey, MIN(Name) AS Name, MAX(CASE WHEN PrincipalType = 'guest' OR lower(COALESCE(UserType, '')) = 'guest' THEN 1 ELSE 0 END) AS IsGuest,
                               MIN(AccountStatus) AS AccountStatus
                        FROM o WHERE PrincipalType IN ('user', 'guest') AND ObjectId IS NOT NULL GROUP BY SiteKey, lower(ObjectId)),
     nm AS MATERIALIZED (SELECT lower(rtrim(trim(WebUrl), '/')) AS K, DisplayName FROM Spo_Site_Current WHERE WebUrl IS NOT NULL)
SELECT 'sites' AS Pack, 'Site' AS ObjectType, p.SiteKey AS ObjectKey, COALESCE(nm.DisplayName, p.SiteKey) AS ObjectName, p.PersonKey AS PersonKey, p.Name AS PersonName,
       CASE WHEN p.AccountStatus = 'Disabled' THEN 'Disabled'
            WHEN p.AccountStatus = 'Not in directory' THEN 'Gone'
            WHEN p.IsGuest = 1 THEN 'Guest'
            WHEN p.AccountStatus = 'Enabled' THEN 'Active' END AS PersonState,
       n.N AS OwnerCount, CASE WHEN n.N = 1 AND n.G = 0 THEN 1 ELSE 0 END AS IsSoleOwner
FROM p
JOIN n ON n.SiteKey = p.SiteKey
LEFT JOIN nm ON nm.K = p.SiteKey;
-- Two kinds of owner, kept apart. A group-connected site has the owners of its Microsoft 365 group (the group side) and the site collection administrators
-- and owners-group members of the SharePoint site (the site side); the two lists are managed in different places and often disagree. One row per
-- group-connected site that the owner visit has read.
--   SiteOwners      distinct people (users and guests) listed individually on the site side. GroupOwners the people who own the group (Entra_GroupOwner); NULL
--                   with every other group-side column when no group owners are landed (landed by the feed graph-group-owners, GET /groups/{id}/owners; NULL until that feed has run).
--   GroupClaimOnSite 1 when the site lists the group's owners as one claim (m365group-owners): then the group's owners already own the site and OnlyOnGroup is 0.
--   OnlyOnGroup     group owners that the site does not list (and no group claim covers). OnlyOnSite people listed on the site who do not own the group.
--   Differ          1 when OnlyOnGroup or OnlyOnSite is above 0, 0 when the two agree, NULL when the group side is not landed.
DROP VIEW IF EXISTS Site_OwnerMismatch;
CREATE VIEW Site_OwnerMismatch AS
WITH sg AS MATERIALIZED (SELECT lower(rtrim(trim(v.SiteUrl), '/')) AS K, lower(v.GroupId) AS GroupId FROM Spo_SiteOwnerVisit_Current v WHERE v.State = 'Active' AND v.GroupId IS NOT NULL AND trim(v.GroupId) <> ''),
     sg2 AS MATERIALIZED (SELECT DISTINCT GroupId AS G FROM sg),
     so AS MATERIALIZED (SELECT DISTINCT lower(rtrim(trim(SiteUrl), '/')) AS K, ObjectId AS P FROM Spo_SiteOwner_Current WHERE PrincipalType IN ('user', 'guest') AND ObjectId IS NOT NULL),
     cl AS MATERIALIZED (SELECT DISTINCT lower(rtrim(trim(SiteUrl), '/')) AS K FROM Spo_SiteOwner_Current WHERE PrincipalType = 'm365group-owners'),
     hv AS MATERIALIZED (SELECT EXISTS (SELECT 1 FROM Entra_GroupOwner_Current) AS Has),
     go AS MATERIALIZED (SELECT DISTINCT lower(GroupId) AS G, lower(OwnerId) AS P FROM Entra_GroupOwner_Current WHERE GroupId IS NOT NULL AND OwnerId IS NOT NULL),
     sp AS MATERIALIZED (SELECT sg.K AS K, sg.GroupId AS G, so.P AS P FROM sg JOIN so ON so.K = sg.K),
     gp AS MATERIALIZED (SELECT sg.K AS K, sg.GroupId AS G, go.P AS P FROM sg JOIN go ON go.G = sg.GroupId),
     c AS (SELECT sg.K AS K, sg.GroupId AS G, (SELECT COUNT(*) FROM so WHERE so.K = sg.K) AS SiteOwners,
                  CASE WHEN (SELECT Has FROM hv) = 1 THEN (SELECT COUNT(*) FROM go WHERE go.G = sg.GroupId) END AS GroupOwners,
                  CASE WHEN sg.K IN (SELECT K FROM cl) THEN 1 ELSE 0 END AS Claim,
                  CASE WHEN (SELECT Has FROM hv) = 1 THEN (SELECT COUNT(*) FROM gp WHERE gp.K = sg.K AND gp.P NOT IN (SELECT P FROM sp WHERE sp.K = sg.K)) END AS GroupOnly,
                  CASE WHEN (SELECT Has FROM hv) = 1 THEN (SELECT COUNT(*) FROM sp WHERE sp.K = sg.K AND sp.P NOT IN (SELECT P FROM gp WHERE gp.K = sg.K)) END AS SiteOnly
           FROM sg)
SELECT c.K AS SiteKey, s.SiteUrl AS SiteUrl, COALESCE(s.Title, s.SiteUrl) AS Title, c.G AS GroupId, gn.GroupName AS GroupName, c.SiteOwners, c.GroupOwners, c.Claim AS GroupClaimOnSite,
       CASE WHEN c.GroupOnly IS NULL THEN NULL WHEN c.Claim = 1 THEN 0 ELSE c.GroupOnly END AS OnlyOnGroup, c.SiteOnly AS OnlyOnSite,
       CASE WHEN c.GroupOnly IS NULL THEN NULL WHEN (CASE WHEN c.Claim = 1 THEN 0 ELSE c.GroupOnly END) > 0 OR c.SiteOnly > 0 THEN 1 ELSE 0 END AS Differ
FROM c JOIN (SELECT lower(rtrim(trim(WebUrl), '/')) AS K, rtrim(trim(WebUrl), '/') AS SiteUrl, NULLIF(trim(DisplayName), '') AS Title FROM Spo_Site_Current WHERE WebUrl IS NOT NULL) s ON s.K = c.K
LEFT JOIN (SELECT id AS GroupId, displayName AS GroupName FROM Entra_Group_Current WHERE id IN (SELECT G FROM sg2)) gn ON gn.GroupId = c.G;

-- Access through the group, one row per group-connected site that the owner visit has read (the visit is where the group id comes from): the group, its visibility, and how many members it has (Entra_GroupMember, direct members only;
-- nested groups are one member each) and how many of them are guests. This is the "through the team or group" kind of access; what is granted directly on the site is
-- Site_Owner (owners and administrators only: site members and visitors, and site groups, are not collected).
DROP VIEW IF EXISTS Site_GroupAccess;
CREATE VIEW Site_GroupAccess AS
WITH sg AS MATERIALIZED (SELECT lower(rtrim(trim(SiteUrl), '/')) AS K, lower(GroupId) AS GroupId FROM Spo_SiteOwnerVisit_Current WHERE State = 'Active' AND GroupId IS NOT NULL AND trim(GroupId) <> ''),
     gg AS MATERIALIZED (SELECT DISTINCT GroupId FROM sg),
     gu AS MATERIALIZED (SELECT Id FROM Entra_User_Current WHERE UserType = 'Guest'),
     m AS MATERIALIZED (SELECT groupId AS GroupId, COUNT(*) AS Members, SUM(CASE WHEN memberId IN (SELECT Id FROM gu) THEN 1 ELSE 0 END) AS GuestMembers
                        FROM Entra_GroupMember_Current WHERE groupId IN (SELECT GroupId FROM gg) GROUP BY groupId),
     gn AS MATERIALIZED (SELECT id AS GroupId, displayName AS GroupName, visibility AS GroupVisibility FROM Entra_Group_Current WHERE id IN (SELECT GroupId FROM gg))
SELECT sg.K AS SiteKey, s.SiteUrl AS SiteUrl, COALESCE(s.Title, s.SiteUrl) AS Title, sg.GroupId AS GroupId, gn.GroupName AS GroupName, gn.GroupVisibility AS GroupVisibility,
       m.Members AS Members, COALESCE(m.GuestMembers, 0) AS GuestMembers, CASE WHEN m.GroupId IS NULL THEN 'No member data' ELSE 'Members read' END AS MemberStatus,
       -- GroupVisibilityName (last column): 'Public', 'Private', 'Hidden membership'; 'Not known' when the group is not in the directory list.
       CASE WHEN gn.GroupVisibility IS NULL THEN 'Not known' WHEN gn.GroupVisibility = 'HiddenMembership' THEN 'Hidden membership' ELSE gn.GroupVisibility END AS GroupVisibilityName
FROM sg JOIN (SELECT lower(rtrim(trim(WebUrl), '/')) AS K, rtrim(trim(WebUrl), '/') AS SiteUrl, NULLIF(trim(DisplayName), '') AS Title FROM Spo_Site_Current WHERE WebUrl IS NOT NULL) s ON s.K = sg.K
LEFT JOIN m ON m.GroupId = sg.GroupId LEFT JOIN gn ON gn.GroupId = sg.GroupId;

-- Sites created per month, by Kind, with the running total per Kind (for a cumulative chart). MonthStart is an ISO time so a chart can use it as time.
-- Sites with no created date are not in a month: they are counted in Site_Counter.NoCreatedDate.
DROP VIEW IF EXISTS Site_CreatedMonth;
CREATE VIEW Site_CreatedMonth AS
WITH i AS MATERIALIZED (SELECT Created, Kind FROM Site_Inventory),
     m AS (SELECT substr(Created, 1, 7) AS Month, Kind, COUNT(*) AS Sites FROM i
           WHERE Created GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-*' GROUP BY substr(Created, 1, 7), Kind)
SELECT Month || '-01T00:00:00Z' AS MonthStart, Month, Kind, Sites, SUM(Sites) OVER (PARTITION BY Kind ORDER BY Month) AS CumulativeSites,
       SUM(Sites) OVER (ORDER BY Month) AS CumulativeAll
FROM m;

-- Storage against what the tenant is entitled to, one row. The setup table SiteStorageEntitlement (Kind, Label, Gigabytes) holds the entitled storage
-- (Kind Entitled) and the purchased storage (Kind Purchased), one row per source; a gigabyte here is 1,073,741,824 bytes (1 TB = 1024 GB).
--   UsedBytes the sum of the storage used of every site in the newest usage report load (deleted sites left out). Without the usage report: no row values (NULL).
--   PercentUsed = used / (entitled + purchased); Status: 'No entitlement entered', 'No usage data', 'Within entitlement', 'Over entitlement'.
DROP VIEW IF EXISTS Site_StorageEntitlement;
CREATE VIEW Site_StorageEntitlement AS
WITH e AS (SELECT COALESCE(SUM(CASE WHEN lower(trim(Kind)) = 'entitled' THEN CAST(trim(Gigabytes) AS REAL) END), 0) * 1073741824 AS Entitled,
                  COALESCE(SUM(CASE WHEN lower(trim(Kind)) = 'purchased' THEN CAST(trim(Gigabytes) AS REAL) END), 0) * 1073741824 AS Purchased
           FROM Setup_SiteStorageEntitlement WHERE trim(COALESCE(Gigabytes, '')) GLOB '[0-9]*'),
     u AS (SELECT SUM(CAST(NULLIF(trim(Storage_Used__Byte_), '') AS INTEGER)) AS Used, COUNT(*) AS Sites
           FROM Report_SharePointSiteUsageDetail_Current WHERE lower(COALESCE(Is_Deleted, '')) NOT IN ('true', '1'))
SELECT CAST(e.Entitled AS INTEGER) AS EntitledBytes, CAST(e.Purchased AS INTEGER) AS PurchasedBytes, CAST(e.Entitled + e.Purchased AS INTEGER) AS TotalBytes, u.Used AS UsedBytes, u.Sites AS SitesInReport,
       CASE WHEN u.Used IS NOT NULL AND e.Entitled + e.Purchased > 0 THEN ROUND(100.0 * u.Used / (e.Entitled + e.Purchased), 1) END AS PercentUsed,
       CASE WHEN e.Entitled + e.Purchased = 0 THEN 'No entitlement entered' WHEN u.Used IS NULL THEN 'No usage data'
            WHEN u.Used > e.Entitled + e.Purchased THEN 'Over entitlement' ELSE 'Within entitlement' END AS Status
FROM e CROSS JOIN u;

-- The storage the customer typed in, one row, and nothing else (round 16, ask 61): what Site_StorageEntitlement says before the usage report is read. It reads the setup table only, so it is there
-- whether or not the usage report was collected (Site_StorageEntitlement rests on the usage report for UsedBytes and PercentUsed, and so has no figure without it).
--   EntitledBytes, PurchasedBytes, TotalBytes   as in Site_StorageEntitlement; Status 'No entitlement entered' or 'Entered'. NULL bytes and Status 'No entitlement entered' when the setup table has no row.
DROP VIEW IF EXISTS Site_StorageSetting;
CREATE VIEW Site_StorageSetting AS
WITH e AS (SELECT SUM(CASE WHEN lower(trim(Kind)) = 'entitled' THEN CAST(trim(Gigabytes) AS REAL) END) AS Entitled,
                  SUM(CASE WHEN lower(trim(Kind)) = 'purchased' THEN CAST(trim(Gigabytes) AS REAL) END) AS Purchased
           FROM Setup_SiteStorageEntitlement WHERE trim(COALESCE(Gigabytes, '')) GLOB '[0-9]*')
SELECT CAST(e.Entitled * 1073741824 AS INTEGER) AS EntitledBytes, CAST(e.Purchased * 1073741824 AS INTEGER) AS PurchasedBytes,
       CAST((COALESCE(e.Entitled, 0) + COALESCE(e.Purchased, 0)) * 1073741824 AS INTEGER) AS TotalBytes,
       CASE WHEN COALESCE(e.Entitled, 0) + COALESCE(e.Purchased, 0) > 0 THEN 'Entered' ELSE 'No entitlement entered' END AS Status
FROM e;

-- Scan health, one row per visit feed of the report (always three rows): how many sites each feed is meant to visit, how many it has visited, how many wait
-- and how many failed. The numbers are the engine's visit ledger (Visit_Freshness): only sites the feed's keys query still returns are counted.
--   Visited = status Done; NotYetVisited = Queued; Failed = Failed or Parked; Running = the rest. SitesInScope = Visited + NotYetVisited + Failed + Running.
--   Registered says whether the feed is known to the store; a feed that never ran shows zeros and Registered 0.
DROP VIEW IF EXISTS Site_ScanHealth;
CREATE VIEW Site_ScanHealth AS
WITH l(Feed, Label, Sort) AS (VALUES ('spo-site-owners', 'Owners and administrators', 1), ('spo-site-web', 'Root web', 2), ('spo-site-propertybag', 'Property bag', 3))
SELECT l.Feed, l.Label, l.Sort, CASE WHEN v.Feed IS NULL THEN 0 ELSE 1 END AS Registered,
       COALESCE(v.ItemsPresent, 0) AS SitesInScope, COALESCE(v.ItemsDone, 0) AS Visited, COALESCE(v.ItemsQueued, 0) AS NotYetVisited,
       COALESCE(v.ItemsFailed, 0) + COALESCE(v.ItemsParked, 0) AS Failed,
       COALESCE(v.ItemsPresent, 0) - COALESCE(v.ItemsDone, 0) - COALESCE(v.ItemsQueued, 0) - COALESCE(v.ItemsFailed, 0) - COALESCE(v.ItemsParked, 0) AS Running,
       COALESCE(v.ItemsNeverSucceeded, 0) AS NeverSucceeded, v.OldestSuccessUtc AS OldestSuccessUtc
FROM l LEFT JOIN Visit_Freshness v ON v.Feed = l.Feed;

-- What changed between the two newest complete loads of each feed. One row per change; Change says which kind. With one complete load there is no
-- earlier one and that part has no rows. LoadedUtc and PreviousLoadedUtc are those loads' ends.
--   Created, Deleted        sites in the newest load of spo-sites and not in the one before, and the other way (by site id).
--   OwnerAdded, OwnerRemoved a principal that became (or stopped being) an owner or administrator; spo-site-owners is a visit feed, so only sites whose owner
--                            visit was Active in both loads are compared. Application principals are left out. Detail names the role and the kind of principal.
--   StorageGrew, StorageShrank sites in both newest loads of the usage report whose storage used moved by at least StorageJumpPercent percent and at least
--                            StorageJumpMinGB gigabytes (a site that was empty counts the gigabytes only). OldValue and NewValue are bytes, DeltaBytes the difference.
DROP VIEW IF EXISTS Site_Change;
CREATE VIEW Site_Change AS
WITH st AS MATERIALIZED (SELECT * FROM Site_Setting),
     ls AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'spo-sites' AND Status = 'Complete') WHERE NewBase = 0),
     lo AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'spo-site-owners' AND Status = 'Complete') WHERE NewBase = 0),
     lu AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'graph-report-sharepoint-site-usage' AND Status = 'Complete') WHERE NewBase = 0),
     sc AS MATERIALIZED (SELECT (SELECT LoadId FROM ls WHERE Rn = 1) AS N, (SELECT EndedUtc FROM ls WHERE Rn = 1) AS NE, (SELECT LoadId FROM ls WHERE Rn = 2) AS P, (SELECT EndedUtc FROM ls WHERE Rn = 2) AS PE),
     oc AS MATERIALIZED (SELECT (SELECT LoadId FROM lo WHERE Rn = 1) AS N, (SELECT EndedUtc FROM lo WHERE Rn = 1) AS NE, (SELECT LoadId FROM lo WHERE Rn = 2) AS P, (SELECT EndedUtc FROM lo WHERE Rn = 2) AS PE),
     uc AS MATERIALIZED (SELECT (SELECT LoadId FROM lu WHERE Rn = 1) AS N, (SELECT EndedUtc FROM lu WHERE Rn = 1) AS NE, (SELECT LoadId FROM lu WHERE Rn = 2) AS P, (SELECT EndedUtc FROM lu WHERE Rn = 2) AS PE),
     sn AS MATERIALIZED (SELECT lower(SiteId) AS SiteId, lower(rtrim(trim(WebUrl), '/')) AS K, rtrim(trim(WebUrl), '/') AS Url, NULLIF(trim(DisplayName), '') AS Name, CreatedDateTime
                         FROM Spo_Site WHERE _LoadId = (SELECT N FROM sc) AND (SELECT P FROM sc) IS NOT NULL AND SiteId IS NOT NULL AND WebUrl IS NOT NULL),
     sp AS MATERIALIZED (SELECT lower(SiteId) AS SiteId, lower(rtrim(trim(WebUrl), '/')) AS K, rtrim(trim(WebUrl), '/') AS Url, NULLIF(trim(DisplayName), '') AS Name, CreatedDateTime
                         FROM Spo_Site WHERE _LoadId = (SELECT P FROM sc) AND SiteId IS NOT NULL AND WebUrl IS NOT NULL),
     vn AS MATERIALIZED (SELECT SiteUrl FROM Spo_SiteOwnerVisit WHERE _LoadId = (SELECT N FROM oc) AND (SELECT P FROM oc) IS NOT NULL AND State = 'Active' AND SiteUrl IS NOT NULL),
     vp AS MATERIALIZED (SELECT SiteUrl FROM Spo_SiteOwnerVisit WHERE _LoadId = (SELECT P FROM oc) AND State = 'Active' AND SiteUrl IS NOT NULL),
     ob AS MATERIALIZED (SELECT lower(rtrim(trim(SiteUrl), '/')) AS K FROM vn WHERE SiteUrl IN (SELECT SiteUrl FROM vp)),
     onw AS MATERIALIZED (SELECT lower(rtrim(trim(SiteUrl), '/')) || '|' || Role || '|' || PrincipalType || '|' || COALESCE(ObjectId, lower(Login)) AS PKey, lower(rtrim(trim(SiteUrl), '/')) AS K,
                                 rtrim(trim(SiteUrl), '/') AS Url, Role, PrincipalType, COALESCE(NULLIF(DisplayName, ''), NULLIF(Upn, ''), Login) AS Who
                          FROM Spo_SiteOwner WHERE _LoadId = (SELECT N FROM oc) AND (SELECT P FROM oc) IS NOT NULL AND PrincipalType <> 'app' AND lower(rtrim(trim(SiteUrl), '/')) IN (SELECT K FROM ob)),
     opv AS MATERIALIZED (SELECT lower(rtrim(trim(SiteUrl), '/')) || '|' || Role || '|' || PrincipalType || '|' || COALESCE(ObjectId, lower(Login)) AS PKey, lower(rtrim(trim(SiteUrl), '/')) AS K,
                                 rtrim(trim(SiteUrl), '/') AS Url, Role, PrincipalType, COALESCE(NULLIF(DisplayName, ''), NULLIF(Upn, ''), Login) AS Who
                          FROM Spo_SiteOwner WHERE _LoadId = (SELECT P FROM oc) AND PrincipalType <> 'app' AND lower(rtrim(trim(SiteUrl), '/')) IN (SELECT K FROM ob)),
     un AS MATERIALIZED (SELECT COALESCE(NULLIF(lower(trim(Site_Id)), ''), lower(rtrim(trim(Site_URL), '/'))) AS K, MAX(CAST(NULLIF(trim(Storage_Used__Byte_), '') AS INTEGER)) AS Bytes
                         FROM Report_SharePointSiteUsageDetail WHERE _LoadId = (SELECT N FROM uc) AND (SELECT P FROM uc) IS NOT NULL AND (NULLIF(trim(Site_Id), '') IS NOT NULL OR NULLIF(trim(Site_URL), '') IS NOT NULL) GROUP BY 1),
     up AS MATERIALIZED (SELECT COALESCE(NULLIF(lower(trim(Site_Id)), ''), lower(rtrim(trim(Site_URL), '/'))) AS K, MAX(CAST(NULLIF(trim(Storage_Used__Byte_), '') AS INTEGER)) AS Bytes
                         FROM Report_SharePointSiteUsageDetail WHERE _LoadId = (SELECT P FROM uc) AND (NULLIF(trim(Site_Id), '') IS NOT NULL OR NULLIF(trim(Site_URL), '') IS NOT NULL) GROUP BY 1),
     si AS MATERIALIZED (SELECT lower(SiteId) AS SiteId, lower(rtrim(trim(WebUrl), '/')) AS K, rtrim(trim(WebUrl), '/') AS Url FROM Spo_Site_Current WHERE WebUrl IS NOT NULL),
     sj AS MATERIALIZED (SELECT COALESCE(a.K, b2.K, un.K) AS K, COALESCE(a.Url, b2.Url, un.K) AS Url, up.Bytes AS OldBytes, un.Bytes AS NewBytes, un.Bytes - up.Bytes AS Delta
                         FROM un JOIN up ON up.K = un.K LEFT JOIN si a ON a.SiteId = un.K LEFT JOIN si b2 ON a.K IS NULL AND b2.K = un.K, st
                         WHERE un.Bytes IS NOT NULL AND up.Bytes IS NOT NULL AND ABS(un.Bytes - up.Bytes) >= st.StorageJumpMinGB * 1073741824.0
                           AND (up.Bytes = 0 OR 100.0 * ABS(un.Bytes - up.Bytes) / up.Bytes >= st.StorageJumpPercent)),
     d AS (
         SELECT sc.N AS LoadId, sc.NE AS LoadedUtc, sc.P AS PreviousLoadId, sc.PE AS PreviousLoadedUtc, 'Created' AS Change, sn.K AS SiteKey, sn.Url AS SiteUrl, sn.Name AS SiteName,
                'Created ' || COALESCE(substr(sn.CreatedDateTime, 1, 10), 'on an unknown date') AS Detail, NULL AS OldValue, NULL AS NewValue, NULL AS DeltaBytes
         FROM sc CROSS JOIN sn WHERE sn.SiteId NOT IN (SELECT SiteId FROM sp)
         UNION ALL
         SELECT sc.N, sc.NE, sc.P, sc.PE, 'Deleted', sp.K, sp.Url, sp.Name, 'In the site list of the load before, not in the newest', NULL, NULL, NULL
         FROM sc CROSS JOIN sp WHERE sc.N IS NOT NULL AND sc.P IS NOT NULL AND sp.SiteId NOT IN (SELECT SiteId FROM sn)
         UNION ALL
         SELECT oc.N, oc.NE, oc.P, oc.PE, 'OwnerAdded', onw.K, onw.Url, NULL, onw.Role || ': ' || COALESCE(onw.Who, '') || ' (' || onw.PrincipalType || ')', NULL, NULL, NULL
         FROM oc CROSS JOIN onw WHERE onw.PKey NOT IN (SELECT PKey FROM opv)
         UNION ALL
         SELECT oc.N, oc.NE, oc.P, oc.PE, 'OwnerRemoved', opv.K, opv.Url, NULL, opv.Role || ': ' || COALESCE(opv.Who, '') || ' (' || opv.PrincipalType || ')', NULL, NULL, NULL
         FROM oc CROSS JOIN opv WHERE oc.N IS NOT NULL AND oc.P IS NOT NULL AND opv.PKey NOT IN (SELECT PKey FROM onw)
         UNION ALL
         SELECT uc.N, uc.NE, uc.P, uc.PE, CASE WHEN sj.Delta > 0 THEN 'StorageGrew' ELSE 'StorageShrank' END, sj.K, sj.Url, NULL,
                'Storage used went from ' || ROUND(sj.OldBytes / 1073741824.0, 2) || ' GB to ' || ROUND(sj.NewBytes / 1073741824.0, 2) || ' GB', sj.OldBytes, sj.NewBytes, sj.Delta
         FROM uc CROSS JOIN sj WHERE uc.N IS NOT NULL AND uc.P IS NOT NULL)
SELECT d.LoadId, d.LoadedUtc, d.PreviousLoadId, d.PreviousLoadedUtc, d.Change,
       CASE d.Change WHEN 'Created' THEN 'Site created' WHEN 'Deleted' THEN 'Site deleted' WHEN 'OwnerAdded' THEN 'Owner added' WHEN 'OwnerRemoved' THEN 'Owner removed'
                     WHEN 'StorageGrew' THEN 'Storage grew' ELSE 'Storage shrank' END AS ChangeLabel,
       d.SiteKey, d.SiteUrl, COALESCE(d.SiteName, d.SiteUrl) AS SiteName, d.Detail, d.OldValue, d.NewValue, d.DeltaBytes
FROM d;

-- The headline numbers of the data as it is now: one row. Each number is the count of a list view (tests\Test-SiteReport.ps1 checks it):
--   Sites, PersonalSites, GroupSites (Site_Inventory by Kind), ScannedSites (OwnerStatus Scanned), NoCreatedDate, BytesUsed (sum over sites in the usage report),
--   the thirteen flag counts (rows of Site_Flag with that flag), FlaggedSites (FlagCount above 0), and ActionHigh, ActionMedium, ActionLow = rows of Site_Action
--   with Priority 1, 2, 3. The action counts apply Site_Rule: they are the sum, over the enabled rules, of the sites that have the rule's flag, plus the rows of the
--   exposure rules (SEARCHOPEN, EVERYONE, EVERYONEPRIVATEGROUP, EVERYONEOPENSEARCH) in Site_Action. Last: SearchRestricted, SearchNotRestricted, SearchUnknown (sites that are not personal, by what
--   Site_SearchExposure says), SearchNotRead (unknown because the feed has not read the site), EveryoneSites, EveryoneOpenSearchSites, GuestSites (sites with a guest holding a role),
--   ExpectedByDesignSites (everyone grant expected by design: counted, not an action), PublicNoGrantSites (Public group, site without an everyone grant: a flag, not an action) and NoActivityDataSites (ActivityStatus No data).
-- Not collected is not zero (round 15): a column that counts what a feed read is NULL while that feed has no completed load (never attempted, failed, only running), never 0. 32 of the 37 columns rest on a feed that way; the feeds each column rests on were found by making each feed of the pack never attempted in turn (tests\Test-NeverAttempted.ps1).
DROP VIEW IF EXISTS Site_Counter;
CREATE VIEW Site_Counter AS
WITH cm AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN Feed = 'graph-groups' THEN Collected = 'none' END), 1) AS F1, COALESCE(MAX(CASE WHEN Feed = 'graph-report-sharepoint-site-usage' THEN Collected = 'none' END), 1) AS F2, COALESCE(MAX(CASE WHEN Feed = 'graph-users' THEN Collected = 'none' END), 1) AS F3, COALESCE(MAX(CASE WHEN Feed = 'spo-site-access' THEN Collected = 'none' END), 1) AS F4, COALESCE(MAX(CASE WHEN Feed = 'spo-site-admin' THEN Collected = 'none' END), 1) AS F5, COALESCE(MAX(CASE WHEN Feed = 'spo-site-owners' THEN Collected = 'none' END), 1) AS F6, COALESCE(MAX(CASE WHEN Feed = 'spo-sites' THEN Collected = 'none' END), 1) AS F7, COALESCE(MAX(CASE WHEN Feed = 'spo-tenant-sites' THEN Collected = 'none' END), 1) AS F8 FROM Mgg_PackFreshness WHERE Pack = 'sites' AND Feed IS NOT NULL),
     cb AS MATERIALIZED (
WITH f AS MATERIALIZED (SELECT Kind, OwnerStatus, Created, BytesUsed, FlagCount, NoOwner, OwnerGone, SingleOwner, ExternalOwner, OpenToEveryone, GroupGone, PublicGroup, Inactive, InactiveLarge,
                               NearQuota, Locked, SiteGone, OpenerThanTenant, NoClassification, GroupGoneBig, ActivityStatus FROM Site_Flag),
     t AS MATERIALIZED (SELECT COUNT(*) AS Sites, COALESCE(SUM(Kind = 'Personal'), 0) AS PersonalSites, COALESCE(SUM(Kind = 'Group-connected'), 0) AS GroupSites,
                               COALESCE(SUM(OwnerStatus = 'Scanned'), 0) AS ScannedSites,
                               COALESCE(SUM(CASE WHEN Created IS NULL OR NOT Created GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-*' THEN 1 ELSE 0 END), 0) AS NoCreatedDate,
                               COALESCE(SUM(BytesUsed), 0) AS BytesUsed, COALESCE(SUM(FlagCount > 0), 0) AS FlaggedSites,
                               COALESCE(SUM(NoOwner), 0) AS NoOwner, COALESCE(SUM(OwnerGone), 0) AS OwnerGone, COALESCE(SUM(SingleOwner), 0) AS SingleOwner, COALESCE(SUM(ExternalOwner), 0) AS ExternalOwner,
                               COALESCE(SUM(OpenToEveryone), 0) AS OpenToEveryone, COALESCE(SUM(GroupGone), 0) AS GroupGone, COALESCE(SUM(PublicGroup), 0) AS PublicGroup,
                               COALESCE(SUM(Inactive), 0) AS Inactive, COALESCE(SUM(InactiveLarge), 0) AS InactiveLarge, COALESCE(SUM(NearQuota), 0) AS NearQuota, COALESCE(SUM(Locked), 0) AS Locked,
                               COALESCE(SUM(SiteGone), 0) AS SiteGone, COALESCE(SUM(OpenerThanTenant), 0) AS OpenerThanTenant, COALESCE(SUM(NoClassification), 0) AS NoClassification, COALESCE(SUM(GroupGoneBig), 0) AS GroupGoneBig, COALESCE(SUM(CASE WHEN GroupGone = 1 THEN BytesUsed END), 0) AS GroupGoneBytes,
                               COALESCE(SUM(CASE WHEN Inactive = 1 AND InactiveLarge = 0 THEN 1 ELSE 0 END), 0) AS InactiveSmall, COALESCE(SUM(ActivityStatus = 'No data'), 0) AS NoActivityDataSites
                        FROM f),
     a AS MATERIALIZED (SELECT r.Priority AS Priority,
                               SUM(CASE r.Rule WHEN 'NoOwner' THEN t.NoOwner WHEN 'OwnerGone' THEN t.OwnerGone WHEN 'OpenToEveryone' THEN t.OpenToEveryone WHEN 'GroupGone' THEN CASE WHEN r.PrioritySet = 1 THEN t.GroupGone ELSE 0 END
                                               WHEN 'ExternalOwner' THEN t.ExternalOwner WHEN 'InactiveLarge' THEN t.InactiveLarge WHEN 'NearQuota' THEN t.NearQuota WHEN 'OpenerThanTenant' THEN t.OpenerThanTenant
                                               WHEN 'SingleOwner' THEN t.SingleOwner WHEN 'PublicGroup' THEN t.PublicGroup WHEN 'Inactive' THEN t.InactiveSmall WHEN 'Locked' THEN t.Locked
                                               WHEN 'SiteGone' THEN t.SiteGone WHEN 'NoClassification' THEN t.NoClassification ELSE 0 END) AS N
                        FROM Site_Rule r CROSS JOIN t WHERE r.Mode = 'On' GROUP BY r.Priority),
  -- ActionHigh, ActionMedium, ActionLow are the rows of Site_Action by priority (the same list as the open list of the engine: a finding an active exception accepts is not one to do, round 16)
  sa AS MATERIALIZED (SELECT Priority AS Priority, COUNT(*) AS N FROM Site_Action GROUP BY Priority),
     x AS MATERIALIZED (SELECT COALESCE(SUM(SearchRestriction = 'Restricted'), 0) AS SearchRestricted, COALESCE(SUM(SearchRestriction = 'Not restricted'), 0) AS SearchNotRestricted,
                               COALESCE(SUM(SearchRestriction = 'Unknown'), 0) AS SearchUnknown, COALESCE(SUM(SearchRestriction = 'Unknown' AND ReadStatus <> 'Read'), 0) AS SearchNotRead,
                               COALESCE(SUM(HasEveryoneGrant = 1), 0) AS EveryoneSites, COALESCE(SUM(EveryoneOpenSearch = 1), 0) AS EveryoneOpenSearchSites, COALESCE(SUM(Guests > 0), 0) AS GuestSites,
                               COALESCE(SUM(ExpectedByDesign = 1), 0) AS ExpectedByDesignSites, COALESCE(SUM(PublicGroupNoGrant = 1), 0) AS PublicNoGrantSites
                        FROM Site_SearchExposure)
SELECT t.Sites, t.PersonalSites, t.GroupSites, t.ScannedSites, t.NoCreatedDate, t.BytesUsed, t.FlaggedSites,
       t.NoOwner, t.OwnerGone, t.SingleOwner, t.ExternalOwner, t.OpenToEveryone, t.GroupGone, t.PublicGroup, t.Inactive, t.InactiveLarge, t.NearQuota, t.Locked, t.SiteGone, t.OpenerThanTenant, t.NoClassification, t.GroupGoneBytes, EXISTS (SELECT 1 FROM Entra_Group_Current) AS GroupsLoaded,
       COALESCE((SELECT N FROM sa WHERE Priority = 1), 0) AS ActionHigh,
       COALESCE((SELECT N FROM sa WHERE Priority = 2), 0) AS ActionMedium, COALESCE((SELECT N FROM sa WHERE Priority = 3), 0) AS ActionLow,
       x.SearchRestricted, x.SearchNotRestricted, x.SearchUnknown, x.SearchNotRead, x.EveryoneSites, x.EveryoneOpenSearchSites, x.GuestSites, x.ExpectedByDesignSites, x.PublicNoGrantSites, t.NoActivityDataSites,
       -- UsedGB (last column): BytesUsed in gigabytes (1 GB = 1,073,741,824 bytes), 2 decimals.
       ROUND(t.BytesUsed / 1073741824.0, 2) AS UsedGB
FROM t CROSS JOIN x
)
SELECT CASE WHEN cm.F7 = 1 THEN NULL ELSE cb."Sites" END AS "Sites",
       CASE WHEN cm.F7 = 1 THEN NULL ELSE cb."PersonalSites" END AS "PersonalSites",
       CASE WHEN cm.F7 = 1 THEN NULL ELSE cb."GroupSites" END AS "GroupSites",
       CASE WHEN cm.F6 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."ScannedSites" END AS "ScannedSites",
       cb."NoCreatedDate" AS "NoCreatedDate",
       CASE WHEN cm.F2 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."BytesUsed" END AS "BytesUsed",
       CASE WHEN cm.F7 = 1 THEN NULL ELSE cb."FlaggedSites" END AS "FlaggedSites",
       CASE WHEN cm.F6 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."NoOwner" END AS "NoOwner",
       CASE WHEN cm.F3 = 1 OR cm.F6 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."OwnerGone" END AS "OwnerGone",
       CASE WHEN cm.F6 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."SingleOwner" END AS "SingleOwner",
       CASE WHEN cm.F6 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."ExternalOwner" END AS "ExternalOwner",
       CASE WHEN cm.F6 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."OpenToEveryone" END AS "OpenToEveryone",
       CASE WHEN cm.F1 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."GroupGone" END AS "GroupGone",
       CASE WHEN cm.F1 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."PublicGroup" END AS "PublicGroup",
       CASE WHEN cm.F2 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."Inactive" END AS "Inactive",
       CASE WHEN cm.F2 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."InactiveLarge" END AS "InactiveLarge",
       CASE WHEN cm.F2 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."NearQuota" END AS "NearQuota",
       CASE WHEN cm.F7 = 1 OR (cm.F5 = 1 AND cm.F8 = 1) THEN NULL ELSE cb."Locked" END AS "Locked",
       CASE WHEN cm.F7 = 1 THEN NULL ELSE cb."SiteGone" END AS "SiteGone",
       CASE WHEN cm.F7 = 1 OR (cm.F5 = 1 AND cm.F8 = 1) THEN NULL ELSE cb."OpenerThanTenant" END AS "OpenerThanTenant",
       CASE WHEN cm.F7 = 1 THEN NULL ELSE cb."NoClassification" END AS "NoClassification",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."GroupGoneBytes" END AS "GroupGoneBytes",
       cb."GroupsLoaded" AS "GroupsLoaded",
       cb."ActionHigh" AS "ActionHigh",
       cb."ActionMedium" AS "ActionMedium",
       cb."ActionLow" AS "ActionLow",
       CASE WHEN cm.F5 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."SearchRestricted" END AS "SearchRestricted",
       CASE WHEN cm.F5 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."SearchNotRestricted" END AS "SearchNotRestricted",
       cb."SearchUnknown" AS "SearchUnknown",
       cb."SearchNotRead" AS "SearchNotRead",
       CASE WHEN cm.F4 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."EveryoneSites" END AS "EveryoneSites",
       CASE WHEN cm.F4 = 1 OR cm.F5 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."EveryoneOpenSearchSites" END AS "EveryoneOpenSearchSites",
       CASE WHEN cm.F4 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."GuestSites" END AS "GuestSites",
       cb."ExpectedByDesignSites" AS "ExpectedByDesignSites",
       CASE WHEN cm.F1 = 1 OR cm.F4 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."PublicNoGrantSites" END AS "PublicNoGrantSites",
       cb."NoActivityDataSites" AS "NoActivityDataSites",
       CASE WHEN cm.F2 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."UsedGB" END AS "UsedGB"
FROM cb CROSS JOIN cm;

-- The headline numbers per complete load, to chart history. Long form: one row per load, subject and metric.
--   Subject 'Site list'     load of spo-sites: Sites, Personal sites (by the site list's own flag)
--   Subject 'Usage report'  load of graph-report-sharepoint-site-usage: Sites in the report, Storage used (GB), Inactive for the inactive limit (days counted to the report's own refresh date, never to the end of the load)
DROP VIEW IF EXISTS Site_CounterHistory;
CREATE VIEW Site_CounterHistory AS
WITH ls AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'spo-sites' AND Status = 'Complete'),
     lu AS MATERIALIZED (SELECT LoadId, EndedUtc, (SELECT MAX(substr(Report_Refresh_Date, 1, 10)) FROM Report_SharePointSiteUsageDetail WHERE _LoadId = Load.LoadId) AS AsOf FROM Load WHERE Feed = 'graph-report-sharepoint-site-usage' AND Status = 'Complete'),
     sx AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N, SUM(CASE WHEN lower(CAST(IsPersonalSite AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END) AS Personal FROM Spo_Site GROUP BY _LoadId),
     ux AS MATERIALIZED (SELECT r._LoadId AS LoadId, COUNT(*) AS N, SUM(CAST(NULLIF(trim(r.Storage_Used__Byte_), '') AS INTEGER)) AS Bytes,
                                SUM(CASE WHEN r.Last_Activity_Date IS NULL OR trim(r.Last_Activity_Date) = '' OR julianday(COALESCE(NULLIF(substr(r.Report_Refresh_Date, 1, 10), ''), l.AsOf)) - julianday(substr(r.Last_Activity_Date, 1, 10)) > (SELECT InactiveDays FROM Site_Setting) THEN 1 ELSE 0 END) AS Inactive
                         FROM Report_SharePointSiteUsageDetail r JOIN lu l ON l.LoadId = r._LoadId WHERE lower(COALESCE(r.Is_Deleted, '')) NOT IN ('true', '1') GROUP BY r._LoadId)
SELECT ls.LoadId, ls.EndedUtc AS LoadedUtc, 'Site list' AS Subject, 'Sites' AS Metric, COALESCE(sx.N, 0) AS Value FROM ls LEFT JOIN sx ON sx.LoadId = ls.LoadId
UNION ALL SELECT ls.LoadId, ls.EndedUtc, 'Site list', 'Personal sites', COALESCE(sx.Personal, 0) FROM ls LEFT JOIN sx ON sx.LoadId = ls.LoadId
UNION ALL SELECT lu.LoadId, lu.EndedUtc, 'Usage report', 'Sites in the report', COALESCE(ux.N, 0) FROM lu LEFT JOIN ux ON ux.LoadId = lu.LoadId
UNION ALL SELECT lu.LoadId, lu.EndedUtc, 'Usage report', 'Storage used (GB)', ROUND(COALESCE(ux.Bytes, 0) / 1073741824.0, 1) FROM lu LEFT JOIN ux ON ux.LoadId = lu.LoadId
UNION ALL SELECT lu.LoadId, lu.EndedUtc, 'Usage report', 'Inactive for the inactive limit', COALESCE(ux.Inactive, 0) FROM lu LEFT JOIN ux ON ux.LoadId = lu.LoadId;

-- ================================================================ exposure: what the tenant admin properties and the root-web permissions say
-- Feeds: spo-site-admin (Spo_SiteAdmin, Spo_SiteAdminVisit) and spo-site-access (Spo_SiteRoleAssignment, Spo_SiteGroupMember, Spo_SiteAccessVisit). Both visit the sites that are not personal.
-- Not covered, on purpose: unique permissions below the root web (subsites, lists, folders, files) and sharing links; a site that looks closed here can have an open folder.
-- Microsoft 365 group and security group claims are one principal each; their members are not expanded in the views. The Exposure page follows a Microsoft 365 group claim to its members
-- when Entra_GroupMember is loaded (reading Site_AccessBase), and says so; Entra security groups are not expanded.

-- The tenant admin properties of each site, one row per site (personal sites included, they are marked Not collected). The properties are shown as the feed landed them, with the
-- words added for the numeric ones. Nothing is hidden: a site the feed has not read has the state in ReadStatus and empty properties.
--   ReadStatus        Read (the admin call answered), Not read yet (no visit has landed), Site gone, Locked, Not found (the admin site did not know the id), Not allowed (the admin call answered 403),
--                     Not collected (personal site).
--   SearchRestriction Restricted (RestrictContentOrgWideSearch true), Not restricted (false), Unknown (not read, or read but the property was not in the answer), Not applicable (personal site:
--                     Restricted Content Discovery is not supported for OneDrive). UnknownReason says why for Unknown.
--   SharingCapability the stored value in words (a number 0 to 3 is turned into the name: 0 Disabled, 1 ExternalUserSharingOnly, 2 ExternalUserAndGuestSharing, 3 ExistingExternalUserSharingOnly).
--   ConditionalAccess, DenyAddAndCustomizePages: the number in words, VERIFY ON TENANT (0 AllowFullAccess, 1 LimitedAccess, 2 BlockAccess, 3 AuthenticationContext; 1 Disabled, 2 Enabled).
--   RestrictedAccessControlGroups the list as landed (JSON text); RestrictedGroupCount its length.
DROP VIEW IF EXISTS Site_AdminSetting;
CREATE VIEW Site_AdminSetting AS
WITH a AS MATERIALIZED (
         SELECT lower(rtrim(trim(SiteUrl), '/')) AS K, SiteId, _CollectedUtc AS ReadUtc, Template, LockState, SensitivityLabel, ArchiveStatus, RestrictedAccessControlGroups,
                CASE WHEN lower(CAST(RestrictContentOrgWideSearch AS TEXT)) IN ('1', 'true') THEN 1 WHEN lower(CAST(RestrictContentOrgWideSearch AS TEXT)) IN ('0', 'false') THEN 0 END AS Rcd,
                CASE trim(CAST(SharingCapability AS TEXT)) WHEN '0' THEN 'Disabled' WHEN '1' THEN 'ExternalUserSharingOnly' WHEN '2' THEN 'ExternalUserAndGuestSharing' WHEN '3' THEN 'ExistingExternalUserSharingOnly'
                     WHEN '' THEN NULL ELSE trim(CAST(SharingCapability AS TEXT)) END AS SharingCapability,
                CASE WHEN lower(CAST(RestrictedAccessControl AS TEXT)) IN ('1', 'true') THEN 1 WHEN lower(CAST(RestrictedAccessControl AS TEXT)) IN ('0', 'false') THEN 0 END AS RestrictedAccessControl,
                CASE trim(CAST(DenyAddAndCustomizePages AS TEXT)) WHEN '1' THEN 'Disabled' WHEN '2' THEN 'Enabled' WHEN '0' THEN 'Unknown' WHEN '' THEN NULL ELSE trim(CAST(DenyAddAndCustomizePages AS TEXT)) END AS DenyAddAndCustomizePages,
                CASE trim(CAST(ConditionalAccessPolicy AS TEXT)) WHEN '0' THEN 'AllowFullAccess' WHEN '1' THEN 'LimitedAccess' WHEN '2' THEN 'BlockAccess' WHEN '3' THEN 'AuthenticationContext' WHEN '' THEN NULL ELSE trim(CAST(ConditionalAccessPolicy AS TEXT)) END AS ConditionalAccess,
                CASE WHEN lower(CAST(BlockDownloadPolicy AS TEXT)) IN ('1', 'true') THEN 1 WHEN lower(CAST(BlockDownloadPolicy AS TEXT)) IN ('0', 'false') THEN 0 END AS BlockDownloadPolicy,
                CASE WHEN lower(CAST(IsTeamsConnected AS TEXT)) IN ('1', 'true') THEN 1 WHEN lower(CAST(IsTeamsConnected AS TEXT)) IN ('0', 'false') THEN 0 END AS IsTeamsConnected
         FROM Spo_SiteAdmin_Current WHERE SiteUrl IS NOT NULL),
     v AS MATERIALIZED (SELECT lower(rtrim(trim(SiteUrl), '/')) AS K, State, HttpStatus, _CollectedUtc AS VisitUtc FROM Spo_SiteAdminVisit_Current WHERE SiteUrl IS NOT NULL)
SELECT i.SiteKey, i.SiteUrl, i.SiteId, i.Title, i.Kind, i.IsPersonal, COALESCE(NULLIF(trim(a.Template), ''), i.Template) AS Template,
       CASE WHEN i.IsPersonal = 1 THEN 'Not collected' WHEN v.K IS NULL THEN 'Not read yet' WHEN v.State = 'Active' THEN 'Read' WHEN v.State = 'Deleted' THEN 'Site gone'
            WHEN v.State = 'Locked' THEN 'Locked' WHEN v.State = 'NotFound' THEN 'Not found' WHEN v.State = 'Denied' THEN 'Not allowed' ELSE 'Not read yet' END AS ReadStatus,
       COALESCE(a.ReadUtc, v.VisitUtc) AS ReadUtc,
       CASE WHEN i.IsPersonal = 1 THEN 'Not applicable' WHEN a.Rcd = 1 THEN 'Restricted' WHEN a.Rcd = 0 THEN 'Not restricted' ELSE 'Unknown' END AS SearchRestriction,
       CASE WHEN i.IsPersonal = 1 THEN 'Personal site' WHEN a.Rcd IS NOT NULL THEN NULL WHEN v.K IS NULL THEN 'The spo-site-admin feed has not read this site yet'
            WHEN v.State = 'Active' THEN 'Not returned by the tenant' WHEN v.State = 'Denied' THEN 'The app is not allowed to read the admin properties' WHEN v.State = 'NotFound' THEN 'The admin site does not know this site'
            WHEN v.State = 'Deleted' THEN 'The site is gone' ELSE 'The site is locked' END AS UnknownReason,
       a.Rcd AS RestrictContentOrgWideSearch, a.SharingCapability, a.LockState, a.SensitivityLabel, a.RestrictedAccessControl, a.RestrictedAccessControlGroups,
       CASE WHEN json_valid(a.RestrictedAccessControlGroups) THEN json_array_length(a.RestrictedAccessControlGroups) END AS RestrictedGroupCount,
       a.DenyAddAndCustomizePages, a.ConditionalAccess, a.BlockDownloadPolicy, a.ArchiveStatus, a.IsTeamsConnected
FROM Site_Inventory i LEFT JOIN a ON a.K = i.SiteKey LEFT JOIN v ON v.K = i.SiteKey;

-- Sites that should be restricted from search, one row per site, from the setup table SiteExpectRestricted (Kind, Name, Value). Data mapping only, no rule is built in:
--   Kind SensitivityLabel  Value = the label id as SharePoint returns it for the site (Site_AdminSetting.SensitivityLabel), matched without regard to case.
--   Kind Property          Name = a Label of the setup table SitePropertyMap, Value = the property value to match (without regard to case), or * for any value.
-- Why says which row matched (the first one, alphabetically, when several do).
DROP VIEW IF EXISTS Site_ExpectRestricted;
CREATE VIEW Site_ExpectRestricted AS
WITH e AS MATERIALIZED (SELECT lower(trim(Kind)) AS Kind, trim(COALESCE(Name, '')) AS Name, lower(trim(COALESCE(Name, ''))) AS NameL, trim(COALESCE(Value, '')) AS Value, lower(trim(COALESCE(Value, ''))) AS ValueL
                        FROM Setup_SiteExpectRestricted WHERE Kind IS NOT NULL AND trim(COALESCE(Value, '')) <> ''),
     m AS (
         SELECT a.SiteKey AS SiteKey, 'sensitivity label ' || e.Value AS Why FROM Site_AdminSetting a JOIN e ON e.Kind = 'sensitivitylabel' AND lower(trim(a.SensitivityLabel)) = e.ValueL
         UNION ALL
         SELECT p.SiteKey, 'property ' || p.Label || COALESCE(' = ' || p.Value, '') FROM Site_Property p JOIN e ON e.Kind = 'property' AND e.NameL = lower(p.Label) AND (e.Value = '*' OR lower(p.Value) = e.ValueL)
         WHERE p.Value IS NOT NULL)
SELECT SiteKey, MIN(Why) AS Why FROM m GROUP BY SiteKey;

-- The root-web permissions as one row per site, principal and way in, before they are put together. Two sources: a role assigned straight to a principal (Via Direct), and the members of a
-- SharePoint site group that holds a role (Via Site group; ViaGroup = the group). A SharePoint group itself is not a row: its members are. The two limited roles are left out, in both
-- ways in: Limited Access (kind 1, RoleType Guest) and Web-Only Limited Access (kind 9, RoleType RestrictedGuest); they are only the doorway to a single shared item, not access to the site
-- (Site_AccessSummary counts the principals that hold nothing else as LimitedOnly). Rank says how much a role gives: 6 Full Control, 5 Design, 4 Edit, 3 Contribute, 1 Read or another role with rights, 0 none;
-- a custom role (kind 0) ranks 3 when its base permissions include EditListItems. Role kinds are the values of the SharePoint RoleType enumeration: 0 None, 1 Guest (Limited Access), 2 Reader,
-- 3 Contributor, 4 WebDesigner, 5 Administrator, 6 Editor, 7 Reviewer, 8 RestrictedReader, 9 RestrictedGuest (Web-Only Limited Access), 255 System. Confirmed against
-- https://learn.microsoft.com/en-us/dotnet/api/microsoft.sharepoint.client.roletype?view=sharepoint-csom (values 0 to 8 and 255; that page does not list 9 and gives no descriptions) and, for
-- 9 RestrictedGuest, https://github.com/sharepoint/sp-dev-docs/issues/10428 (member list of Microsoft.SharePoint.Client 16.1.0.0) and https://pnp.github.io/pnpcore/api/PnP.Core.Model.SharePoint.RoleType.html.
-- Kind 9 named "Web-Only Limited Access" is the name SharePoint shows; Microsoft's reference gives no description of it. Kind 7 and 8 keep their base permissions (rank 1 when they hold rights).
-- PrincipalKind from the login name: User, Guest (#ext#), Security group (c:0t.c|tenant|<id>), Microsoft 365 group (c:0o.c|federateddirectoryclaimprovider|<id>, _o = its owners), Everyone (c:0(.s|true),
-- Everyone except external users (c:0-.f|rolemanager|spo-grid-all-users/<tenant id>), App, System, SharePoint group, Other claim. VERIFY ON TENANT: the two everyone claims (the claim strings are not in the RoleType documentation).
DROP VIEW IF EXISTS Site_AccessBase;
CREATE VIEW Site_AccessBase AS
SELECT x.SiteUrl AS SiteUrl, x.SiteId AS SiteId, x.LoginName AS LoginName, x.Title AS Title, x.Email AS Email, x.Via AS Via, x.ViaGroup AS ViaGroup, x.RoleName AS RoleName, x.Rank AS Rank,
       CASE WHEN lower(x.LoginName) LIKE 'c:0(.s|true%' THEN 'Everyone'
            WHEN lower(x.LoginName) LIKE '%spo-grid-all-users%' THEN 'Everyone except external users'
            WHEN lower(x.LoginName) LIKE 'c:0o.c|federateddirectoryclaimprovider|%' THEN 'Microsoft 365 group'
            WHEN lower(x.LoginName) LIKE 'c:0t.c|tenant|%' THEN 'Security group'
            WHEN lower(x.LoginName) LIKE 'i:0#.f|membership|%' THEN CASE WHEN lower(x.LoginName) LIKE '%#ext#%' THEN 'Guest' ELSE 'User' END
            WHEN lower(x.LoginName) LIKE 'i:0i.t|%' THEN 'App'
            WHEN lower(x.LoginName) = 'sharepoint\system' THEN 'System'
            WHEN x.PType = 8 THEN 'SharePoint group'
            ELSE 'Other claim' END AS PrincipalKind
FROM (
    SELECT ra.SiteUrl AS SiteUrl, ra.SiteId AS SiteId, ra.LoginName AS LoginName, ra.Title AS Title, ra.Email AS Email, 'Direct' AS Via, NULL AS ViaGroup, ra.RoleName AS RoleName, CAST(ra.PrincipalType AS INTEGER) AS PType,
           CASE CAST(ra.RoleTypeKind AS INTEGER) WHEN 5 THEN 6 WHEN 4 THEN 5 WHEN 6 THEN 4 WHEN 3 THEN 3 WHEN 2 THEN 1 WHEN 1 THEN 0 WHEN 9 THEN 0
                ELSE CASE WHEN (CAST(ra.BasePermissionsLow AS INTEGER) & 4) <> 0 THEN 3 WHEN CAST(ra.BasePermissionsLow AS INTEGER) > 0 THEN 1 ELSE 0 END END AS Rank
    FROM Spo_SiteRoleAssignment_Current ra WHERE CAST(ra.PrincipalType AS INTEGER) <> 8
    UNION ALL
    SELECT gm.SiteUrl, gm.SiteId, gm.LoginName, gm.Title, gm.Email, 'Site group', ga.Title, ga.RoleName, CAST(gm.PrincipalType AS INTEGER),
           CASE CAST(ga.RoleTypeKind AS INTEGER) WHEN 5 THEN 6 WHEN 4 THEN 5 WHEN 6 THEN 4 WHEN 3 THEN 3 WHEN 2 THEN 1 WHEN 1 THEN 0 WHEN 9 THEN 0
                ELSE CASE WHEN (CAST(ga.BasePermissionsLow AS INTEGER) & 4) <> 0 THEN 3 WHEN CAST(ga.BasePermissionsLow AS INTEGER) > 0 THEN 1 ELSE 0 END END
    FROM Spo_SiteGroupMember_Current gm JOIN Spo_SiteRoleAssignment_Current ga ON ga.SiteUrl = gm.SiteUrl COLLATE NOCASE AND CAST(ga.PrincipalId AS INTEGER) = CAST(gm.GroupId AS INTEGER) AND CAST(ga.PrincipalType AS INTEGER) = 8
) x
WHERE x.Rank > 0 AND x.LoginName IS NOT NULL AND x.LoginName <> '';

-- Who has access to the sites: one row per site and principal, with the highest role, how it is granted and what kind of principal it is. Not kept (it is the size of the whole
-- tenant's permissions) and not for one site: the grouping is not pushed down to the permission tables, so a filter on SiteUrl reads them all (slow at large size: it reads every one of the permission
-- rows). The kept views below are built from it; the Exposure page reads one site by grouping Site_AccessBase with the site address in the WHERE (milliseconds).
--   HighestRole, RoleRank  the best role of all the ways in (see Site_AccessBase); CanEdit 1 when the rank is Contribute or above.
--   HowGranted             Direct, Via site group, Direct and via site group, or Via Microsoft 365 group claim (any way in for a Microsoft 365 group claim: the group's members get the access).
--   ViaGroups              the SharePoint site groups that carry the principal (comma separated).
DROP VIEW IF EXISTS Site_Access;
CREATE VIEW Site_Access AS
SELECT lower(rtrim(trim(b.SiteUrl), '/')) AS SiteKey, b.SiteUrl AS SiteUrl, lower(b.LoginName) AS PrincipalKey, MIN(b.LoginName) AS LoginName, MIN(b.Title) AS Name, MIN(NULLIF(b.Email, '')) AS Email,
       b.PrincipalKind AS PrincipalKind, substr(MAX(printf('%d|%s', b.Rank, b.RoleName)), 3) AS HighestRole, MAX(b.Rank) AS RoleRank, CASE WHEN MAX(b.Rank) >= 3 THEN 1 ELSE 0 END AS CanEdit,
       CASE WHEN b.PrincipalKind = 'Microsoft 365 group' THEN 'Via Microsoft 365 group claim'
            WHEN SUM(b.Via = 'Direct') > 0 AND SUM(b.Via = 'Site group') > 0 THEN 'Direct and via site group' WHEN SUM(b.Via = 'Direct') > 0 THEN 'Direct' ELSE 'Via site group' END AS HowGranted,
       group_concat(DISTINCT b.ViaGroup) AS ViaGroups
FROM Site_AccessBase b GROUP BY b.SiteUrl, lower(b.LoginName), b.PrincipalKind;

-- Per site, how many principals have access and whether everyone does. Kept as a table (indexed on SiteKey). One row for each site that the access visit has landed.
--   AccessStatus   Read, Partly read (the site hit the row cap or a site group did not answer: the numbers are a lower bound), Site gone, Locked.
--   People         distinct users (not guests) with a role, direct and through site groups counted once; Guests distinct guests; Groups distinct security groups and Microsoft 365 group claims
--                  (their members are not counted); Principals every distinct principal.
--   HasEveryone, HasEEEU   Everyone / Everyone except external users holds a role. EveryoneRole the best role either holds (EveryoneRank 0 to 6); EveryoneEdit 1 when it allows editing.
--   FullControl    distinct principals that hold Full Control.
--   LimitedOnly    distinct principals whose only roles on the root web are the two limited ones (Limited Access, Web-Only Limited Access; direct or through a site group). They are not in Principals:
--                  a report can say "N permissions, M limited access only". Counted from the permission tables, not from Site_Access (which leaves them out).
--   EveryoneDirect 1 when Everyone or Everyone except external users holds a role directly on the root web (also when it holds one through a site group as well), 0 when only through a site group.
DROP VIEW IF EXISTS Site_AccessSummary;
CREATE VIEW Site_AccessSummary AS
WITH v AS MATERIALIZED (SELECT lower(rtrim(trim(SiteUrl), '/')) AS K, rtrim(trim(SiteUrl), '/') AS SiteUrl, State, CAST(COALESCE(Truncated, 0) AS INTEGER) AS Truncated, TruncatedReason, CAST(COALESCE(GroupsNotRead, 0) AS INTEGER) AS GroupsNotRead
                        FROM Spo_SiteAccessVisit_Current WHERE SiteUrl IS NOT NULL),
     ac AS MATERIALIZED (SELECT * FROM Site_Access),
     a AS MATERIALIZED (SELECT SiteKey AS K, COUNT(*) AS Principals, SUM(PrincipalKind = 'User') AS People, SUM(PrincipalKind = 'Guest') AS Guests, SUM(PrincipalKind IN ('Security group', 'Microsoft 365 group')) AS Groups,
                               MAX(PrincipalKind = 'Everyone') AS HasEveryone, MAX(PrincipalKind = 'Everyone except external users') AS HasEEEU, SUM(RoleRank = 6) AS FullControl,
                               MAX(CASE WHEN PrincipalKind IN ('Everyone', 'Everyone except external users') THEN RoleRank END) AS EveryoneRank,
                               substr(MAX(CASE WHEN PrincipalKind IN ('Everyone', 'Everyone except external users') THEN printf('%d|%s', RoleRank, HighestRole) END), 3) AS EveryoneRole,
                               MAX(PrincipalKind IN ('Everyone', 'Everyone except external users') AND HowGranted IN ('Direct', 'Direct and via site group')) AS EveryoneDirect
                        FROM ac GROUP BY SiteKey),
     lim AS MATERIALIZED (
         SELECT DISTINCT K, L FROM (
             SELECT lower(rtrim(trim(ra.SiteUrl), '/')) AS K, lower(ra.LoginName) AS L FROM Spo_SiteRoleAssignment_Current ra
             WHERE CAST(ra.PrincipalType AS INTEGER) <> 8 AND CAST(ra.RoleTypeKind AS INTEGER) IN (1, 9) AND ra.LoginName IS NOT NULL AND ra.LoginName <> ''
             UNION ALL
             SELECT lower(rtrim(trim(gm.SiteUrl), '/')), lower(gm.LoginName) FROM Spo_SiteGroupMember_Current gm JOIN Spo_SiteRoleAssignment_Current ga
                    ON ga.SiteUrl = gm.SiteUrl COLLATE NOCASE AND CAST(ga.PrincipalId AS INTEGER) = CAST(gm.GroupId AS INTEGER) AND CAST(ga.PrincipalType AS INTEGER) = 8
             WHERE CAST(ga.RoleTypeKind AS INTEGER) IN (1, 9) AND gm.LoginName IS NOT NULL AND gm.LoginName <> '')),
     lo AS MATERIALIZED (SELECT l.K AS K, COUNT(*) AS LimitedOnly FROM lim l WHERE l.K || char(9) || l.L NOT IN (SELECT SiteKey || char(9) || PrincipalKey FROM ac) GROUP BY l.K)
SELECT v.K AS SiteKey, v.SiteUrl AS SiteUrl,
       CASE WHEN v.State = 'Deleted' THEN 'Site gone' WHEN v.State = 'Locked' THEN 'Locked' WHEN v.Truncated = 1 OR v.GroupsNotRead > 0 THEN 'Partly read' ELSE 'Read' END AS AccessStatus,
       v.Truncated AS Truncated, v.TruncatedReason AS TruncatedReason, v.GroupsNotRead AS GroupsNotRead,
       COALESCE(a.Principals, 0) AS Principals, COALESCE(a.People, 0) AS People, COALESCE(a.Guests, 0) AS Guests, COALESCE(a.Groups, 0) AS Groups, COALESCE(a.FullControl, 0) AS FullControl,
       COALESCE(a.HasEveryone, 0) AS HasEveryone, COALESCE(a.HasEEEU, 0) AS HasEEEU, a.EveryoneRank AS EveryoneRank, a.EveryoneRole AS EveryoneRole,
       CASE WHEN a.EveryoneRank >= 3 THEN 1 WHEN a.EveryoneRank IS NOT NULL THEN 0 END AS EveryoneEdit,
       COALESCE(lo.LimitedOnly, 0) AS LimitedOnly, COALESCE(a.EveryoneDirect, 0) AS EveryoneDirect
FROM v LEFT JOIN a ON a.K = v.K LEFT JOIN lo ON lo.K = v.K;

-- Access given below the top level, as far as the root web shows it: one row per site the access visit has landed (Kept as a table). Nothing below the site is read; this is only what SharePoint leaves on the root web.
--   SharingLinkGroups     distinct hidden SharePoint groups whose title or login name starts with SharingLinks.: SharePoint makes one for each sharing link on an item of the site.
--   AnyoneLinkGroups, OrganisationLinkGroups   of those, the groups whose name carries AnonymousView or AnonymousEdit (an Anyone link), resp. OrganizationView or OrganizationEdit (a link for the whole organisation).
--                         The other link kinds (people-specific links and the like) are not told apart: the name does not give them reliably, so they are only in the total. VERIFY ON TENANT: the kind words in the group name.
--   LimitedAccessPrincipals  distinct principals (not the sharing-link groups and not the system group of limited access) that hold the role Limited Access (RoleTypeKind 1) on the root web: SharePoint gives it
--                         when a principal has access to something BELOW the top level of the site. A person, a group or an app.
--   HasSignal / HasSignalLabel   1 / Yes when either count is above 0; 0 / No when none is and the site was read in full; empty / Not known when the site was not read, is gone or locked, or was read in part
--                         and shows none (a site with no signal is not proven clean: items can have their own permissions and leave nothing on the root web).
-- No person is named, and no link is described beyond its kind word.
DROP VIEW IF EXISTS Site_BelowTopSignal;
CREATE VIEW Site_BelowTopSignal AS
WITH g AS MATERIALIZED (
         SELECT lower(rtrim(trim(SiteUrl), '/')) AS K,
                COUNT(DISTINCT CASE WHEN COALESCE(Title, '') LIKE 'SharingLinks.%' OR COALESCE(LoginName, '') LIKE 'SharingLinks.%' THEN lower(COALESCE(NULLIF(LoginName, ''), Title)) END) AS Links,
                COUNT(DISTINCT CASE WHEN (COALESCE(Title, '') LIKE 'SharingLinks.%' OR COALESCE(LoginName, '') LIKE 'SharingLinks.%') AND (COALESCE(Title, '') LIKE '%.Anonymous%' OR COALESCE(LoginName, '') LIKE '%.Anonymous%') THEN lower(COALESCE(NULLIF(LoginName, ''), Title)) END) AS Anyone,
                COUNT(DISTINCT CASE WHEN (COALESCE(Title, '') LIKE 'SharingLinks.%' OR COALESCE(LoginName, '') LIKE 'SharingLinks.%') AND (COALESCE(Title, '') LIKE '%.Organization%' OR COALESCE(LoginName, '') LIKE '%.Organization%') THEN lower(COALESCE(NULLIF(LoginName, ''), Title)) END) AS Org,
                COUNT(DISTINCT CASE WHEN CAST(RoleTypeKind AS INTEGER) = 1 AND COALESCE(Title, '') NOT LIKE 'SharingLinks.%' AND COALESCE(LoginName, '') NOT LIKE 'SharingLinks.%'
                                      AND COALESCE(Title, '') NOT LIKE 'Limited Access System Group%' AND LoginName IS NOT NULL AND LoginName <> '' THEN lower(LoginName) END) AS Lim
         FROM Spo_SiteRoleAssignment_Current WHERE SiteUrl IS NOT NULL GROUP BY lower(rtrim(trim(SiteUrl), '/')))
SELECT s.SiteKey AS SiteKey, s.SiteUrl AS SiteUrl, s.AccessStatus AS AccessStatus,
       COALESCE(g.Links, 0) AS SharingLinkGroups, COALESCE(g.Anyone, 0) AS AnyoneLinkGroups, COALESCE(g.Org, 0) AS OrganisationLinkGroups, COALESCE(g.Links, 0) - COALESCE(g.Anyone, 0) - COALESCE(g.Org, 0) AS OtherLinkGroups,
       COALESCE(g.Lim, 0) AS LimitedAccessPrincipals,
       CASE WHEN s.AccessStatus IN ('Site gone', 'Locked') THEN NULL WHEN COALESCE(g.Links, 0) + COALESCE(g.Lim, 0) > 0 THEN 1 WHEN s.AccessStatus = 'Read' THEN 0 END AS HasSignal,
       CASE WHEN s.AccessStatus IN ('Site gone', 'Locked') THEN 'Not known' WHEN COALESCE(g.Links, 0) + COALESCE(g.Lim, 0) > 0 THEN 'Yes' WHEN s.AccessStatus = 'Read' THEN 'No' ELSE 'Not known' END AS HasSignalLabel
FROM Site_AccessSummary s LEFT JOIN g ON g.K = s.SiteKey;

-- The sites where Everyone or Everyone except external users holds a role on the root web, one row per site and claim, with the role and how it is granted (Direct, or Via site group
-- with the group's name in ViaGroups). Kept as a table. Detail of a site: Site_Access filtered on the site.
--   GroupStatus, GroupName, GroupVisibility   the site's linked Microsoft 365 group (Site_Inventory): No group, Not loaded, Gone, Public, Private or Other.
--   ExpectedByDesign     1 when the claim is Everyone except external users, it is held only through a site group (HowGranted Via site group) and the site's group is Public: Microsoft 365 puts that claim into the
--                        members group of a public group's site on purpose. Not an action. Everyone (with external users) and every direct grant are never by design, whatever the group's privacy.
--   PrivateGroupMismatch 1 when the site's group is Private: the group says members only, the site says everyone (the high-priority finding, rule EVERYONEPRIVATEGROUP).
DROP VIEW IF EXISTS Site_EveryoneGrant;
CREATE VIEW Site_EveryoneGrant AS
SELECT a.SiteKey AS SiteKey, a.SiteUrl AS SiteUrl, COALESCE(i.Title, a.SiteUrl) AS Title, i.Kind AS Kind, a.PrincipalKind AS Who, a.HighestRole AS Role, a.RoleRank AS RoleRank, a.CanEdit AS CanEdit,
       a.HowGranted AS HowGranted, a.ViaGroups AS ViaGroups, i.GroupId AS GroupId, i.GroupName AS GroupName, i.GroupVisibility AS GroupVisibility, COALESCE(i.GroupStatus, 'No group') AS GroupStatus,
       CASE WHEN a.PrincipalKind = 'Everyone except external users' AND a.HowGranted = 'Via site group' AND i.GroupStatus = 'Public' THEN 1 ELSE 0 END AS ExpectedByDesign,
       CASE WHEN i.GroupStatus = 'Private' THEN 1 ELSE 0 END AS PrivateGroupMismatch
FROM Site_Access a LEFT JOIN Site_Inventory i ON i.SiteKey = a.SiteKey
WHERE a.PrincipalKind IN ('Everyone', 'Everyone except external users');

-- Search restriction and access put together, one row per site that is not personal (kept as a table, indexed on SiteKey). It joins what the pack already knows: storage, owners,
-- group, external sharing, label and classification.
--   SearchRestriction, UnknownReason, ReadStatus  from Site_AdminSetting. OpenToSearch = 1 when the site is Not restricted.
--   EveryoneGrant   None, Everyone, Everyone except external users or Both; NULL when the access visit has not read the site (AccessStatus Not read yet). HasEveryoneGrant 1/0/NULL; EveryoneRole, EveryoneEdit.
--   EveryoneOpenSearch  1 when an everyone claim holds a role and the site is Not restricted: anyone in the organisation can find the content, also through Copilot (a fact; the rule uses EveryoneOpenSearchFinding).
--   GroupStatus, GroupName, GroupVisibility  the linked Microsoft 365 group (Site_Inventory): No group, Not loaded, Gone, Public, Private, Other. EveryoneDirect 1 when an everyone claim holds a role directly.
--   ExpectedByDesign    1 when the only everyone claim is Everyone except external users, held only through a site group, on the site of a Public group (Microsoft 365 does that on purpose); 0 for any other grant or none;
--                       NULL when the access visit has not read the site. Counted, never an action. Everyone (with external users) and every direct grant are never by design.
--   EveryonePrivateGroup 1 when an everyone claim holds a role on the site of a Private group (the high-priority mismatch, rule EVERYONEPRIVATEGROUP). A grant on a site with no group, a group that is not loaded or
--                       gone, or any other group is neither by design nor a mismatch: it is EveryoneFinding (rule EVERYONE).
--   EveryoneFinding, EveryoneOpenSearchFinding  the grant (resp. grant on a site open to search) that is not by design; EveryoneFinding also leaves out the private-group mismatch. These drive the rules.
--   PublicGroupNoGrant  1 when the group is Public and the site has no everyone grant (an organisation may have removed it on purpose): a flag only, no action. LimitedOnly: principals with limited access only (Site_AccessSummary).
--   ExpectRestricted    1 when the site matches a row of Setup_SiteExpectRestricted (ExpectWhy says which); SearchOpenExpected = 1 when that site is Not restricted.
--   Signals             data-driven reasons to look at an open site, no judgment: Label (has a sensitivity label), ExternalSharing (sharing above Organisation only), OwnersGone (every owner disabled or gone),
--                       GroupGone (the connected group was deleted). SignalList names them, LooksSensitive = 1 when there is at least one; OpenAndSensitive = open to search and LooksSensitive.
DROP VIEW IF EXISTS Site_SearchExposure;
CREATE VIEW Site_SearchExposure AS
WITH a AS MATERIALIZED (SELECT * FROM Site_AdminSetting WHERE IsPersonal = 0),
     x AS MATERIALIZED (SELECT * FROM Site_ExpectRestricted),
     b AS (
         SELECT a.SiteKey, a.SiteUrl, a.Title, a.Kind, a.Template, i.LifecycleStatus, a.ReadStatus, a.ReadUtc, a.SearchRestriction, a.UnknownReason, i.SharingSetting, i.SharingRank,
                a.SensitivityLabel, CASE WHEN a.SensitivityLabel IS NOT NULL THEN 1 ELSE 0 END AS HasLabel, i.BytesUsed, i.OwnerStatus, i.DirectOwners, i.OwnerGroups, i.GuestOwners, i.Classification,
                f.OwnerGone, f.NoOwner, COALESCE(f.GroupGone, 0) AS GroupGone, i.GroupStatus, i.GroupName, i.GroupVisibility, s.EveryoneDirect, s.LimitedOnly,
                COALESCE(s.AccessStatus, 'Not read yet') AS AccessStatus, s.Truncated AS AccessTruncated, s.Principals, s.People, s.Guests, s.Groups, s.FullControl, s.HasEveryone, s.HasEEEU, s.EveryoneRole, s.EveryoneEdit,
                CASE WHEN s.SiteKey IS NULL OR s.AccessStatus IN ('Site gone', 'Locked') THEN NULL WHEN s.HasEveryone = 1 AND s.HasEEEU = 1 THEN 'Both' WHEN s.HasEveryone = 1 THEN 'Everyone'
                     WHEN s.HasEEEU = 1 THEN 'Everyone except external users' ELSE 'None' END AS EveryoneGrant,
                CASE WHEN x.SiteKey IS NOT NULL THEN 1 ELSE 0 END AS ExpectRestricted, x.Why AS ExpectWhy
         FROM a JOIN Site_Inventory i ON i.SiteKey = a.SiteKey JOIN Site_Flag f ON f.SiteKey = a.SiteKey LEFT JOIN Site_AccessSummary s ON s.SiteKey = a.SiteKey LEFT JOIN x ON x.SiteKey = a.SiteKey)
SELECT b.SiteKey, b.SiteUrl, b.Title, b.Kind, b.Template, b.LifecycleStatus, b.ReadStatus, b.ReadUtc, b.SearchRestriction, b.UnknownReason, b.SharingSetting, b.SharingRank, b.SensitivityLabel, b.HasLabel,
       b.BytesUsed, b.OwnerStatus, b.DirectOwners, b.OwnerGroups, b.GuestOwners, b.Classification, b.OwnerGone, b.NoOwner, b.GroupGone,
       b.AccessStatus, b.AccessTruncated, b.Principals, b.People, b.Guests, b.Groups, b.FullControl, b.HasEveryone, b.HasEEEU, b.EveryoneGrant, b.EveryoneRole, b.EveryoneEdit,
       b.GroupStatus, b.GroupName, b.GroupVisibility, b.EveryoneDirect, b.LimitedOnly,
       CASE WHEN b.EveryoneGrant IS NULL THEN NULL WHEN b.EveryoneGrant = 'Everyone except external users' AND b.EveryoneDirect = 0 AND b.GroupStatus = 'Public' THEN 1 ELSE 0 END AS ExpectedByDesign,
       CASE WHEN b.EveryoneGrant IS NULL THEN NULL WHEN b.EveryoneGrant <> 'None' AND b.GroupStatus = 'Private' THEN 1 ELSE 0 END AS EveryonePrivateGroup,
       CASE WHEN b.EveryoneGrant IS NULL THEN NULL WHEN b.EveryoneGrant <> 'None' AND b.GroupStatus <> 'Private' AND NOT (b.EveryoneGrant = 'Everyone except external users' AND b.EveryoneDirect = 0 AND b.GroupStatus = 'Public') THEN 1 ELSE 0 END AS EveryoneFinding,
       CASE WHEN b.SearchRestriction = 'Not restricted' AND b.EveryoneGrant IS NOT NULL AND b.EveryoneGrant <> 'None' AND NOT (b.EveryoneGrant = 'Everyone except external users' AND b.EveryoneDirect = 0 AND b.GroupStatus = 'Public') THEN 1 ELSE 0 END AS EveryoneOpenSearchFinding,
       CASE WHEN b.EveryoneGrant IS NULL THEN NULL WHEN b.EveryoneGrant = 'None' AND b.GroupStatus = 'Public' THEN 1 ELSE 0 END AS PublicGroupNoGrant,
       CASE WHEN b.EveryoneGrant IS NULL THEN NULL WHEN b.EveryoneGrant = 'None' THEN 0 ELSE 1 END AS HasEveryoneGrant,
       CASE WHEN b.SearchRestriction = 'Not restricted' THEN 1 ELSE 0 END AS OpenToSearch,
       CASE WHEN b.SearchRestriction = 'Not restricted' AND b.EveryoneGrant IS NOT NULL AND b.EveryoneGrant <> 'None' THEN 1 ELSE 0 END AS EveryoneOpenSearch,
       b.ExpectRestricted, b.ExpectWhy, CASE WHEN b.ExpectRestricted = 1 AND b.SearchRestriction = 'Not restricted' THEN 1 ELSE 0 END AS SearchOpenExpected,
       b.HasLabel + CASE WHEN b.SharingRank >= 1 THEN 1 ELSE 0 END + CASE WHEN b.OwnerGone = 1 THEN 1 ELSE 0 END + CASE WHEN b.GroupGone = 1 THEN 1 ELSE 0 END AS Signals,
       trim(CASE WHEN b.HasLabel = 1 THEN 'Label ' ELSE '' END || CASE WHEN b.SharingRank >= 1 THEN 'ExternalSharing ' ELSE '' END || CASE WHEN b.OwnerGone = 1 THEN 'OwnersGone ' ELSE '' END ||
            CASE WHEN b.GroupGone = 1 THEN 'GroupGone ' ELSE '' END) AS SignalList,
       CASE WHEN b.HasLabel + CASE WHEN b.SharingRank >= 1 THEN 1 ELSE 0 END + CASE WHEN b.OwnerGone = 1 THEN 1 ELSE 0 END + CASE WHEN b.GroupGone = 1 THEN 1 ELSE 0 END > 0 THEN 1 ELSE 0 END AS LooksSensitive,
       CASE WHEN b.SearchRestriction = 'Not restricted' AND b.HasLabel + CASE WHEN b.SharingRank >= 1 THEN 1 ELSE 0 END + CASE WHEN b.OwnerGone = 1 THEN 1 ELSE 0 END + CASE WHEN b.GroupGone = 1 THEN 1 ELSE 0 END > 0 THEN 1 ELSE 0 END AS OpenAndSensitive
FROM b;

-- Scan health of the two exposure feeds, two rows: how many sites each is meant to visit, how many it has visited, how many wait and how many failed (the engine's visit ledger,
-- Visit_Freshness). The same columns as Site_ScanHealth, which keeps its three rows.
DROP VIEW IF EXISTS Site_ExposureScanHealth;
CREATE VIEW Site_ExposureScanHealth AS
WITH l(Feed, Label, Sort) AS (VALUES ('spo-site-admin', 'Admin properties (search restriction)', 1), ('spo-site-access', 'Root-web permissions (who has access)', 2))
SELECT l.Feed, l.Label, l.Sort, CASE WHEN v.Feed IS NULL THEN 0 ELSE 1 END AS Registered,
       COALESCE(v.ItemsPresent, 0) AS SitesInScope, COALESCE(v.ItemsDone, 0) AS Visited, COALESCE(v.ItemsQueued, 0) AS NotYetVisited,
       COALESCE(v.ItemsFailed, 0) + COALESCE(v.ItemsParked, 0) AS Failed,
       COALESCE(v.ItemsPresent, 0) - COALESCE(v.ItemsDone, 0) - COALESCE(v.ItemsQueued, 0) - COALESCE(v.ItemsFailed, 0) - COALESCE(v.ItemsParked, 0) AS Running,
       COALESCE(v.ItemsNeverSucceeded, 0) AS NeverSucceeded, v.OldestSuccessUtc AS OldestSuccessUtc
FROM l LEFT JOIN Visit_Freshness v ON v.Feed = l.Feed;

-- Which Microsoft 365 groups a person belongs to, one row per person and group (direct members of Entra_GroupMember, groups from Entra_Group): the bridge the Exposure page uses to follow a
-- Microsoft 365 group claim on a site to its members. ClaimLogin is the login name SharePoint gives the group's members claim. Empty when the groups and users are not loaded; nested groups
-- are not expanded and the owners claim (the group's owners) is not followed. Not kept: the page filters it by a typed name.
DROP VIEW IF EXISTS Site_PersonGroup;
CREATE VIEW Site_PersonGroup AS
SELECT u.Id AS UserId, u.UserPrincipalName AS Upn, u.DisplayName AS UserName, m.groupId AS GroupId, g.displayName AS GroupName,
       'c:0o.c|federateddirectoryclaimprovider|' || lower(m.groupId) AS ClaimLogin
FROM Entra_GroupMember_Current m JOIN Entra_User_Current u ON u.Id = m.memberId COLLATE NOCASE JOIN Entra_Group_Current g ON g.id = m.groupId COLLATE NOCASE;

-- ===== The open list and the findings loop (docs\reports.md, "The findings loop") =====
-- Site_Action is the contract view: the findings that need doing now. Site_ActionAll (above) is every finding of the rules that are evaluated, a rule in observe mode
-- included (Mode 'Observe' in Site_Rule: the value observe in the Enabled column of Setup_SiteRule). This view leaves the observed rules out; the engine reads
-- Site_ActionAll for the history of findings, Mgg_FindingState. The eight columns are the contract's and do not change.
DROP VIEW IF EXISTS Site_Action;
CREATE VIEW Site_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo, rt.Title AS RuleTitle
FROM Site_ActionAll AS a
LEFT JOIN Site_Rule AS rt ON rt.Rule = a.Rule
WHERE COALESCE(rt.Mode, '') <> 'Observe'
  -- an active exception (Setup_Exception) accepts the finding: not one to do, as in the engine's open list (Mgg_Action); it stays in <Prefix>_ActionAll and in the exception lists (round 16, ask 49); written as a count, not as an anti-join (the rule of this pack's test)
  AND 0 = (SELECT COUNT(*) FROM Mgg_ExceptionActive AS e WHERE e.Pack = a.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = a.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = a.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND a.ObjectName LIKE e.LikePattern ESCAPE '\')));

-- ===== Status, verdict and pack status (the trio every pack carries: docs\reports.md, "Status and verdict views") =====

-- One row: how current the data behind the sites pack is and whether the customer setup it reads is filled, in the shape of Licence_PackStatus (no money). From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness: the time that counts for "data as of" is the END of the newest complete load (Feed_DataFreshness.LastCompleteEndedUtc).
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc, FeedCount, FeedsNotFresh, FeedsNeverCompleted, DataAsOfSentence   as in Licence_PackStatus (a feed that never completed is counted, named, and never read as fresh)
--   SetupCount, SetupFilled, HasSetup, SetupNote   the customer setup tables this pack reads that the customer is expected to fill: how many, how many hold a row, 1 when at least one does, and the sentence ('Not set up: ...' names the empty ones; 'No customer setup is needed for this pack.' without any)
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS Site_PackStatus;
CREATE VIEW Site_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'sites' AND p.Feed IS NOT NULL),
     a AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN State <> 'Fresh' THEN 1 ELSE 0 END), 0) AS K, MIN(E) AS O, MAX(E) AS W, COUNT(E) AS Done, COALESCE(SUM(CASE WHEN E IS NULL AND C = 'partial' THEN 1 ELSE 0 END), 0) AS Part FROM f),
     o AS MATERIALIZED (SELECT MIN(Feed) AS Feed FROM f WHERE E = (SELECT O FROM a)),
     nv AS MATERIALIZED (SELECT group_concat(Feed, ', ' ORDER BY Feed) AS Names FROM (SELECT Feed FROM f WHERE E IS NULL AND C <> 'partial' ORDER BY Feed LIMIT 3)),
     st AS MATERIALIZED (SELECT 'SitePropertyMap' AS Name, (SELECT COUNT(*) FROM Setup_SitePropertyMap WHERE NULLIF(trim(PropertyKey), '') IS NOT NULL) > 0 AS Filled
                         UNION ALL SELECT 'SiteStorageEntitlement' AS Name, (SELECT COUNT(*) FROM Setup_SiteStorageEntitlement WHERE NULLIF(trim(Kind), '') IS NOT NULL) > 0 AS Filled
                         UNION ALL SELECT 'SiteExpectRestricted' AS Name, (SELECT COUNT(*) FROM Setup_SiteExpectRestricted WHERE NULLIF(trim(Kind), '') IS NOT NULL) > 0 AS Filled),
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
-- One row per topic of the sites pack in the house shape of Licence_Status: Pack, Topic, Title, Sentence (ready to show), State ('good', 'warn', 'crit' or 'neutral'), Figure (the number the sentence is about; NULL when none), Unit, Ord, Note.
-- Every topic tests the feed or feeds ITS figure comes from, in this order: collected? then set up? then judge. A topic that cannot be judged (not collected, not set up, not comparable yet) is 'neutral' with Figure and Unit both NULL and the reason in the Sentence: never 0, never 'good'.
-- A topic that is only partly collected may keep its Figure when its Sentence says what the figure covers and what is missing; its Note is then 'partial' and its State is never 'good'. Unit is NULL whenever Figure is NULL.
-- Topics, in Ord order: overview, actions, ownership, everyone, search, inactive, storage, lifecycle, classification, changes, data-age, setup.
-- Counts come from the kept counter and action views of the pack; the data age and the setup sentence from Site_PackStatus (read once). Whole-tenant figures; no filter context exists in a view.
-- A signal is a thing to look at, not proof; no topic names the person who did something.
DROP VIEW IF EXISTS Site_Status;
CREATE VIEW Site_Status AS
WITH c AS MATERIALIZED (SELECT * FROM Site_Counter),
     ac AS MATERIALIZED (SELECT COUNT(*) AS AcN, COALESCE(SUM(CASE WHEN Priority = 1 THEN 1 ELSE 0 END), 0) AS AcP FROM Site_Action),
     ps AS MATERIALIZED (SELECT FeedCount AS PsN, FeedsNotFresh AS PsK, OldestCompleteUtc AS PsO, FeedsNeverCompleted AS PsV, SetupCount AS PsSc, SetupFilled AS PsSf, SetupNote AS PsSn FROM Site_PackStatus),
     pk AS MATERIALIZED (SELECT Feed, Tables, Collected FROM Mgg_PackFreshness WHERE Pack = 'sites' AND Feed IS NOT NULL),
     cl AS MATERIALIZED (SELECT ',' || COALESCE(group_concat(Tables, ','), '') || ',' AS L FROM (SELECT p.Tables AS Tables FROM pk p WHERE p.Collected = 'complete')),
     fl AS MATERIALIZED (SELECT (instr(L, ',spo_site,') > 0) AS HasSite, (instr(L, ',spo_siteowner,') > 0) AS HasOwner, (instr(L, ',report_sharepointsiteusagedetail,') > 0) AS HasUsage, (instr(L, ',spo_siteadmin,') > 0) AS HasAdmin, (instr(L, ',spo_siteroleassignment,') > 0 OR instr(L, ',spo_sitegroupmember,') > 0 OR instr(L, ',spo_siteaccessvisit,') > 0) AS HasAccess, (instr(L, ',spo_siteweb,') > 0) AS HasWeb, (instr(L, ',entra_user,') > 0) AS HasUser FROM cl),
     lb AS MATERIALIZED (SELECT d.Feed AS Feed, d.N AS N, l.IsBaseline AS B FROM (SELECT Feed, COUNT(*) AS N, MAX(LoadId) AS Mx FROM "Load" WHERE Status = 'Complete' AND Feed IN ('spo-sites', 'spo-site-owners', 'graph-report-sharepoint-site-usage') GROUP BY Feed) d JOIN "Load" l ON l.LoadId = d.Mx),
     ch AS MATERIALIZED (SELECT COALESCE(SUM(Feed = 'spo-sites' AND N >= 2 AND B = 0), 0) AS CmS, COALESCE(SUM(Feed = 'spo-site-owners' AND N >= 2 AND B = 0), 0) AS CmO, COALESCE(SUM(Feed = 'graph-report-sharepoint-site-usage' AND N >= 2 AND B = 0), 0) AS CmU, (SELECT COUNT(*) FROM Site_Change) AS ChN FROM lb),
     bt AS MATERIALIZED (SELECT COALESCE(SUM(HasSignal = 1), 0) AS BtN, COUNT(*) AS BtT FROM Site_BelowTopSignal),
     x AS MATERIALIZED (SELECT * FROM c CROSS JOIN ac CROSS JOIN ps CROSS JOIN fl CROSS JOIN ch CROSS JOIN bt),
     o AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12), (13)),
     s AS MATERIALIZED (SELECT 'sites' AS Pack,
       CASE o.column1
         WHEN 1 THEN 'overview'
         WHEN 2 THEN 'actions'
         WHEN 3 THEN 'ownership'
         WHEN 4 THEN 'everyone'
         WHEN 5 THEN 'search'
         WHEN 6 THEN 'inactive'
         WHEN 7 THEN 'storage'
         WHEN 8 THEN 'lifecycle'
         WHEN 9 THEN 'classification'
         WHEN 10 THEN 'changes'
         WHEN 11 THEN 'data-age'
         WHEN 12 THEN 'setup'
          WHEN 13 THEN 'below-top'
       END AS Topic,
       CASE o.column1
         WHEN 1 THEN 'Sites'
         WHEN 2 THEN 'Open findings'
         WHEN 3 THEN 'Ownership'
         WHEN 4 THEN 'Open to everyone'
         WHEN 5 THEN 'Search exposure'
         WHEN 6 THEN 'Inactive sites'
         WHEN 7 THEN 'Storage limit'
         WHEN 8 THEN 'Lifecycle'
         WHEN 9 THEN 'Classification'
         WHEN 10 THEN 'Changes'
         WHEN 11 THEN 'Data age'
         WHEN 12 THEN 'Customer setup'
          WHEN 13 THEN 'Access below the top level'
       END AS Title,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasSite THEN printf('%,d', Sites) || CASE WHEN Sites = 1 THEN ' site' ELSE ' sites' END || ': ' || printf('%,d', PersonalSites) || ' personal, ' || printf('%,d', GroupSites) || ' connected to a group' || CASE WHEN Sites - PersonalSites - GroupSites > 0 THEN ', ' || printf('%,d', Sites - PersonalSites - GroupSites) || ' other' ELSE '' END ELSE 'Sites not collected' END
         WHEN 2 THEN CASE WHEN HasSite THEN printf('%,d', AcN) || CASE WHEN AcN = 1 THEN ' open finding' ELSE ' open findings' END || ', ' || printf('%,d', AcP) || ' priority 1' ELSE 'Open findings not collected (the site list is not collected)' END
         WHEN 3 THEN CASE WHEN HasSite AND HasOwner AND HasUser THEN printf('%,d', NoOwner) || CASE WHEN NoOwner = 1 THEN ' site has' ELSE ' sites have' END || ' no owner, ' || printf('%,d', OwnerGone) || ' have every owner gone or disabled, ' || printf('%,d', SingleOwner) || ' have one owner only' ELSE CASE WHEN NOT HasSite THEN 'Ownership of sites not collected (the site list is not collected)' WHEN NOT HasOwner THEN 'Ownership of sites not collected (the site owners are not collected)' ELSE 'Ownership of sites not collected (the user list is not collected)' END END
         WHEN 4 THEN CASE WHEN HasSite AND HasAccess THEN printf('%,d', EveryoneSites) || CASE WHEN EveryoneSites = 1 THEN ' site gives' ELSE ' sites give' END || ' a role to everyone, ' || printf('%,d', EveryoneOpenSearchSites) || ' of them not restricted from search' ELSE CASE WHEN NOT HasSite THEN 'Who holds a role on the sites not collected (the site list is not collected)' ELSE 'Who holds a role on the sites not collected (the site access is not collected)' END END
         WHEN 5 THEN CASE WHEN HasSite AND HasAdmin THEN printf('%,d', SearchNotRestricted) || CASE WHEN SearchNotRestricted = 1 THEN ' site is' ELSE ' sites are' END || ' not restricted from search, ' || printf('%,d', SearchRestricted) || ' restricted, ' || printf('%,d', SearchUnknown) || ' not known' ELSE CASE WHEN NOT HasSite THEN 'Search exposure not collected (the site list is not collected)' ELSE 'Search exposure not collected (the site settings are not collected)' END END
         WHEN 6 THEN CASE WHEN HasSite AND HasUsage THEN printf('%,d', Inactive) || CASE WHEN Inactive = 1 THEN ' site is' ELSE ' sites are' END || ' inactive, ' || printf('%,d', InactiveLarge) || ' of them large' ELSE CASE WHEN NOT HasSite THEN 'Inactive sites not collected (the site list is not collected)' ELSE 'Inactive sites not collected (the usage report is not collected)' END END
         WHEN 7 THEN CASE WHEN HasSite AND HasUsage THEN printf('%,d', NearQuota) || CASE WHEN NearQuota = 1 THEN ' site is' ELSE ' sites are' END || ' near the storage limit' ELSE CASE WHEN NOT HasSite THEN 'Storage not collected (the site list is not collected)' ELSE 'Storage not collected (the usage report is not collected)' END END
         WHEN 8 THEN CASE WHEN HasSite AND HasWeb AND HasAdmin THEN CASE WHEN GroupGone IS NULL THEN 'sites with a group that is gone not counted (the groups were not read)' ELSE printf('%,d', GroupGone) || CASE WHEN GroupGone = 1 THEN ' site has' ELSE ' sites have' END || ' a group that is gone' END || ', ' || printf('%,d', Locked) || ' locked or archived, ' || printf('%,d', SiteGone) || ' no longer answering' WHEN HasSite AND (GroupGone IS NOT NULL OR Locked IS NOT NULL OR SiteGone IS NOT NULL) THEN substr(CASE WHEN GroupGone IS NOT NULL THEN ', ' || printf('%,d', GroupGone) || CASE WHEN GroupGone = 1 THEN ' site has' ELSE ' sites have' END || ' a group that is gone' ELSE '' END || CASE WHEN Locked IS NOT NULL THEN ', ' || printf('%,d', Locked) || ' locked or archived' ELSE '' END || CASE WHEN SiteGone IS NOT NULL THEN ', ' || printf('%,d', SiteGone) || ' no longer answering' ELSE '' END, 3) ELSE 'Lifecycle of sites not collected (the site list, the site pages and the site settings are not all collected)' END
         WHEN 9 THEN CASE WHEN HasSite AND HasAdmin THEN printf('%,d', NoClassification) || CASE WHEN NoClassification = 1 THEN ' site has' ELSE ' sites have' END || ' no classification' ELSE CASE WHEN NOT HasSite THEN 'Classification not collected (the site list is not collected)' ELSE 'Classification not collected (the site settings are not collected)' END END
         WHEN 10 THEN CASE WHEN CmS + CmO + CmU > 0 THEN printf('%,d', ChN) || CASE WHEN ChN = 1 THEN ' change' ELSE ' changes' END || ' since the previous load' || CASE WHEN CmS > 0 AND CmO > 0 AND CmU > 0 THEN '' ELSE ', in ' || substr(CASE WHEN CmS > 0 THEN ', created and deleted sites' ELSE '' END || CASE WHEN CmO > 0 THEN ', owners' ELSE '' END || CASE WHEN CmU > 0 THEN ', storage' ELSE '' END, 3) || '; cannot be compared yet: ' || substr(CASE WHEN CmS > 0 THEN '' ELSE ', created and deleted sites' END || CASE WHEN CmO > 0 THEN '' ELSE ', owners' END || CASE WHEN CmU > 0 THEN '' ELSE ', storage' END, 3) END ELSE 'Changes cannot be compared yet: they need two loads of the site list, the site owners or the usage report, and the newest must not be a full reload' END
         WHEN 11 THEN CASE WHEN PsN = 0 THEN 'No source is registered' WHEN PsO IS NULL THEN 'Nothing has been collected yet' WHEN PsK = 0 THEN CASE WHEN PsN = 1 THEN 'The only source is fresh' ELSE 'All ' || PsN || ' sources fresh' END ELSE PsK || ' of ' || PsN || CASE WHEN PsN = 1 THEN ' source' ELSE ' sources' END || ' not fresh' || CASE WHEN PsV > 0 THEN '; ' || PsV || ' never loaded' ELSE '' END END
         WHEN 12 THEN PsSn
          WHEN 13 THEN CASE WHEN HasAccess THEN printf('%,d', BtN) || CASE WHEN BtN = 1 THEN ' site shows' ELSE ' sites show' END || ' access given below the top level (' || printf('%,d', BtT) || ' read); a site with no signal is not proven clean' ELSE 'Access given below the top level not collected (the site permissions are not collected)' END
       END AS Sentence,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasSite THEN 'neutral' ELSE 'neutral' END
         WHEN 2 THEN CASE WHEN HasSite THEN CASE WHEN AcP > 0 THEN 'crit' WHEN AcN > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 3 THEN CASE WHEN HasSite AND HasOwner AND HasUser THEN CASE WHEN NoOwner + OwnerGone > 0 THEN 'crit' WHEN SingleOwner > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 4 THEN CASE WHEN HasSite AND HasAccess THEN CASE WHEN EveryoneOpenSearchSites > 0 THEN 'crit' WHEN EveryoneSites > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 5 THEN CASE WHEN HasSite AND HasAdmin THEN 'neutral' ELSE 'neutral' END
         WHEN 6 THEN CASE WHEN HasSite AND HasUsage THEN CASE WHEN Inactive > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 7 THEN CASE WHEN HasSite AND HasUsage THEN CASE WHEN NearQuota > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 8 THEN CASE WHEN HasSite AND HasWeb AND HasAdmin THEN CASE WHEN GroupGone + SiteGone > 0 THEN 'warn' ELSE 'good' END WHEN HasSite AND COALESCE(GroupGone, 0) + COALESCE(SiteGone, 0) > 0 THEN 'warn' ELSE 'neutral' END
         WHEN 9 THEN CASE WHEN HasSite AND HasAdmin THEN CASE WHEN NoClassification > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 10 THEN CASE WHEN CmS + CmO + CmU > 0 THEN 'neutral' ELSE 'neutral' END
         WHEN 11 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN 'neutral' WHEN PsK > 0 OR PsV > 0 THEN 'warn' ELSE 'good' END
         WHEN 12 THEN 'neutral'
          WHEN 13 THEN 'neutral'
       END AS State,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasSite THEN Sites END
         WHEN 2 THEN CASE WHEN HasSite THEN AcN END
         WHEN 3 THEN CASE WHEN HasSite AND HasOwner AND HasUser THEN NoOwner + OwnerGone END
         WHEN 4 THEN CASE WHEN HasSite AND HasAccess THEN EveryoneSites END
         WHEN 5 THEN CASE WHEN HasSite AND HasAdmin THEN SearchNotRestricted END
         WHEN 6 THEN CASE WHEN HasSite AND HasUsage THEN Inactive END
         WHEN 7 THEN CASE WHEN HasSite AND HasUsage THEN NearQuota END
         WHEN 8 THEN CASE WHEN HasSite AND (GroupGone IS NOT NULL OR SiteGone IS NOT NULL) THEN COALESCE(GroupGone, 0) + COALESCE(SiteGone, 0) END
         WHEN 9 THEN CASE WHEN HasSite AND HasAdmin THEN NoClassification END
         WHEN 10 THEN CASE WHEN CmS + CmO + CmU > 0 THEN ChN END
         WHEN 11 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END
         WHEN 12 THEN CASE WHEN PsSf = 0 THEN NULL ELSE PsSf END
          WHEN 13 THEN CASE WHEN HasAccess THEN BtN END
       END AS Figure,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasSite THEN CASE WHEN (Sites) IS NOT NULL THEN 'sites' END END
         WHEN 2 THEN CASE WHEN HasSite THEN CASE WHEN (AcN) IS NOT NULL THEN 'findings' END END
         WHEN 3 THEN CASE WHEN HasSite AND HasOwner AND HasUser THEN CASE WHEN (NoOwner + OwnerGone) IS NOT NULL THEN 'sites' END END
         WHEN 4 THEN CASE WHEN HasSite AND HasAccess THEN CASE WHEN (EveryoneSites) IS NOT NULL THEN 'sites' END END
         WHEN 5 THEN CASE WHEN HasSite AND HasAdmin THEN CASE WHEN (SearchNotRestricted) IS NOT NULL THEN 'sites' END END
         WHEN 6 THEN CASE WHEN HasSite AND HasUsage THEN CASE WHEN (Inactive) IS NOT NULL THEN 'sites' END END
         WHEN 7 THEN CASE WHEN HasSite AND HasUsage THEN CASE WHEN (NearQuota) IS NOT NULL THEN 'sites' END END
         WHEN 8 THEN CASE WHEN HasSite AND (GroupGone IS NOT NULL OR SiteGone IS NOT NULL) THEN 'sites' END
         WHEN 9 THEN CASE WHEN HasSite AND HasAdmin THEN CASE WHEN (NoClassification) IS NOT NULL THEN 'sites' END END
         WHEN 10 THEN CASE WHEN CmS + CmO + CmU > 0 THEN CASE WHEN (ChN) IS NOT NULL THEN 'changes' END END
         WHEN 11 THEN CASE WHEN (CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END) IS NOT NULL THEN 'sources' END
         WHEN 12 THEN CASE WHEN (CASE WHEN PsSf = 0 THEN NULL ELSE PsSf END) IS NOT NULL THEN 'setup tables' END
          WHEN 13 THEN CASE WHEN HasAccess THEN 'sites' END
       END AS Unit,
       o.column1 AS Ord,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasSite THEN NULL END
         WHEN 2 THEN CASE WHEN HasSite THEN 'Signals, not proof.' END
         WHEN 3 THEN CASE WHEN HasSite AND HasOwner AND HasUser THEN NULL END
         WHEN 4 THEN CASE WHEN HasSite AND HasAccess THEN NULL END
         WHEN 5 THEN CASE WHEN HasSite AND HasAdmin THEN NULL END
         WHEN 6 THEN CASE WHEN HasSite AND HasUsage THEN NULL END
         WHEN 7 THEN CASE WHEN HasSite AND HasUsage THEN NULL END
         WHEN 8 THEN NULL
         WHEN 9 THEN CASE WHEN HasSite AND HasAdmin THEN NULL END
         WHEN 10 THEN CASE WHEN CmS + CmO + CmU > 0 THEN CASE WHEN CmS > 0 AND CmO > 0 AND CmU > 0 THEN NULL ELSE 'partial' END END
         WHEN 11 THEN NULL
         WHEN 12 THEN NULL
          WHEN 13 THEN CASE WHEN HasAccess THEN 'partial' END
       END AS Note
FROM x CROSS JOIN o),
     tf(Topic, Feed, IsMain) AS (VALUES ('actions', 'graph-groups', 0), ('actions', 'graph-report-sharepoint-site-usage', 0), ('actions', 'graph-users', 0), ('actions', 'spo-site-access', 0), ('actions', 'spo-site-admin', 0), ('actions', 'spo-site-owners', 0), ('actions', 'spo-site-propertybag', 0), ('classification', 'spo-site-propertybag', 1), ('everyone', 'spo-site-admin', 0), ('lifecycle', 'graph-groups', 0), ('lifecycle', 'spo-site-admin', 0), ('lifecycle', 'spo-site-web', 0), ('lifecycle', 'spo-sites', 1), ('overview', 'graph-report-sharepoint-site-usage', 0)),
     tm AS MATERIALIZED (SELECT tf.Topic AS Topic,
                                CASE WHEN COALESCE(SUM(tf.IsMain = 1 AND COALESCE(pk.Collected, 'none') = 'none'), 0) > 0 OR COALESCE(SUM(COALESCE(pk.Collected, 'none') = 'none'), 0) = COUNT(*) THEN 1 ELSE 0 END AS MainNone,
                                COALESCE(SUM(COALESCE(pk.Collected, 'none') <> 'complete'), 0) AS Part,
                                group_concat(CASE WHEN COALESCE(pk.Collected, 'none') <> 'complete' THEN lower(substr(COALESCE(w.Title, tf.Feed), 1, 1)) || substr(COALESCE(w.Title, tf.Feed), 2) END, '; ') AS Names
                         FROM tf LEFT JOIN pk ON pk.Feed = tf.Feed LEFT JOIN Mgg_FeedWord AS w ON w.Feed = tf.Feed GROUP BY tf.Topic)
SELECT s.Pack AS Pack, s.Topic AS Topic, s.Title AS Title,
       CASE WHEN tm.MainNone > 0 THEN s.Title || ' not collected (' || tm.Names || ' not read)'
            WHEN s.Sentence IS NULL AND tm.Part > 0 THEN s.Title || ' not counted in full (' || tm.Names || ' not read)'
            WHEN s.Figure IS NOT NULL AND tm.Part > 0 THEN s.Sentence || ' (not collected: ' || tm.Names || ')'
            ELSE s.Sentence END AS Sentence,
       CASE WHEN tm.MainNone > 0 THEN 'neutral' WHEN tm.Part > 0 AND (s.State = 'good' OR s.State IS NULL OR s.Sentence IS NULL) THEN 'neutral' ELSE s.State END AS State,
       CASE WHEN tm.MainNone > 0 THEN NULL ELSE s.Figure END AS Figure, CASE WHEN tm.MainNone > 0 THEN NULL ELSE s.Unit END AS Unit, s.Ord AS Ord,
       CASE WHEN tm.MainNone > 0 THEN NULL WHEN tm.Part > 0 AND (s.Figure IS NOT NULL OR s.State = 'good' OR s.Sentence IS NULL) THEN 'partial' ELSE s.Note END AS Note
FROM s LEFT JOIN tm ON tm.Topic = s.Topic;
-- The one-sentence verdict of the sites pack: the first-look row. It names the most urgent topic of Site_Status with its figure (crit first, in the order actions, ownership, everyone; then warn, in the order actions, ownership, everyone, lifecycle, inactive, storage, classification, data-age); among topics of equal State the open findings (actions) come first; with neither, 'Nothing needs attention first.' (good);
-- when no topic could be judged (nothing collected) it says so (neutral). A topic that rests on data that is not collected or not set up is counted in a closing sentence, never read as fine.
-- Columns: Pack, Verdict ('first-look'), Sentence, State, Ord, Topic (the status topic it comes from), Figure, Unit. Always exactly one row.
DROP VIEW IF EXISTS Site_Verdict;
CREATE VIEW Site_Verdict AS
WITH s AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit,
                               CASE WHEN State = 'crit' AND Topic = 'actions' THEN 1 WHEN State = 'crit' AND Topic = 'ownership' THEN 2 WHEN State = 'crit' AND Topic = 'everyone' THEN 3 WHEN State = 'crit' THEN 50 WHEN State = 'warn' AND Topic = 'actions' THEN 101 WHEN State = 'warn' AND Topic = 'ownership' THEN 102 WHEN State = 'warn' AND Topic = 'everyone' THEN 103 WHEN State = 'warn' AND Topic = 'lifecycle' THEN 104 WHEN State = 'warn' AND Topic = 'inactive' THEN 105 WHEN State = 'warn' AND Topic = 'storage' THEN 106 WHEN State = 'warn' AND Topic = 'classification' THEN 107 WHEN State = 'warn' AND Topic = 'data-age' THEN 108 WHEN State = 'warn' THEN 150 END AS Rk,
                               CASE WHEN Topic <> 'setup' AND (Sentence LIKE '%not collected%' OR Sentence LIKE '%not set up%') THEN 1 ELSE 0 END AS Nc
                        FROM Site_Status),
     b AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit FROM s WHERE Rk IS NOT NULL ORDER BY Rk LIMIT 1),
     k AS MATERIALIZED (SELECT COALESCE(SUM(Nc), 0) AS Nc, COALESCE(SUM(CASE WHEN State = 'good' THEN 1 ELSE 0 END), 0) AS G FROM s)
SELECT 'sites' AS Pack, 'first-look' AS Verdict,
       CASE WHEN b.Topic IS NOT NULL THEN CASE b.State WHEN 'crit' THEN 'Most urgent: ' ELSE 'Next to look at: ' END || b.Sentence 
            WHEN k.G > 0 THEN 'Nothing needs attention first.'
            ELSE 'Nothing can be judged yet.' END
       || CASE WHEN k.Nc > 0 THEN ' ' || k.Nc || CASE WHEN k.Nc = 1 THEN ' topic rests' ELSE ' topics rest' END || ' on data that is not collected or not set up.' ELSE '' END AS Sentence,
       CASE WHEN b.Topic IS NOT NULL THEN b.State WHEN k.G > 0 THEN 'good' ELSE 'neutral' END AS State, 1 AS Ord,
       b.Topic AS Topic, b.Figure AS Figure, b.Unit AS Unit
FROM k LEFT JOIN b ON 1;
