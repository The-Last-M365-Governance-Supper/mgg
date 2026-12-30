-- Groups report views (which groups exist, who owns and who is in them, why a person is in a group, which groups are empty, ownerless, shared with
-- guests or nested too deep, how the groups grew, and what changed since the previous load).
-- Reads (their _Current views): Entra_Group, Entra_GroupMember (direct members, a nested group is a member of type group), Entra_GroupOwner(+Visit),
--   Entra_User (names, user type, state, department), and the setup tables Setup_GroupSetting and Setup_GroupRule. Entra_Group and Entra_GroupMember are
--   read again by load, and the Load table, for the change view.
-- Feeds: graph-groups (delta), graph-group-owners (visit over graph-groups), graph-users.
-- Every landing table and column read here is declared in landing-tables.txt (next to this file): the installer makes each one that no feed has
-- landed yet as an empty table, so every view is readable on a store where no, some or all feeds have run (docs\reports.md). Only graph-groups is needed
-- for a first page; graph-group-owners adds the owners (until it has run, "no owner" is not claimed: OwnersRead says so), graph-users the people.
-- Every key a join uses is a plain column (a lower-cased copy made once inside a CTE) or an indexed column joined with COLLATE NOCASE; the identity of a
-- delta row (group id, member id) is compared as written.
-- Membership is DIRECT: a nested group is one member of type Group. What a group "really" contains (members of nested groups) is followed by the pages,
-- for the group or person they show, with a recursive query over Group_Link (depth at most 10, a group met twice on one path ends the path).
-- Naming: Kind is Microsoft 365, Security, Mail-enabled security, Distribution or Other. Source is Cloud or On-premises (synced). Nothing the collectors
-- landed is dropped without a column that says so: new groups are marked (IsNew), not left out; the actions leave out only what each rule says.

-- The data date of the pack, one row: the oldest, over the feeds the pack reads, of the start of each feed's newest complete load (the engine's rule, Mgg_FindingPackAsOf;
-- tests\Test-NoClock.ps1 compares the two). Every age and window of the pack counts from it, never from the clock. DataDateUtc is the moment, DataDate the day (yyyy-mm-dd);
-- both are empty when no required feed ever completed. NotCollected names the evidence-only feeds (landing-tables.txt, "# evidence-only") that have no complete load; EvidenceText says of EACH evidence feed "<what> as of <its own date>", "(old)" when it is older than EvidenceOldCadences cadences (setup setting, default 2) before the data date, or "<what> not collected"; OldEvidence names the old ones. Evidence never moves the data date and never makes the pack stale.
DROP VIEW IF EXISTS Group_DataDate;
CREATE VIEW Group_DataDate AS
WITH ev(Ord, Feed, What) AS (VALUES (1, 'graph-licensing-groups', 'licence assignment data'), (2, 'spo-site-web', 'site data'), (3, 'graph-teams', 'team data'), (4, 'graph-directory-role-assignments', 'directory role data')),
     r AS MATERIALIZED (SELECT MIN(L) AS D FROM (SELECT MAX(StartedUtc) AS L FROM Load WHERE Status = 'Complete' AND Feed IN ('graph-groups', 'graph-group-owners', 'graph-users') GROUP BY Feed)),
     s AS MATERIALIZED (
         SELECT x.Ord AS Ord, x.Feed AS Feed, x.What AS What, x.L AS L,
                CASE WHEN x.L IS NULL THEN 'Not collected'
                     WHEN (SELECT D FROM r) IS NOT NULL AND julianday((SELECT D FROM r)) - julianday(x.L) > COALESCE((SELECT CAST(trim(Value) AS REAL) FROM Setup_GroupSetting WHERE lower(trim(Setting)) = 'evidenceoldcadences' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 2) * x.C / 1440.0 THEN 'Old' ELSE 'Current' END AS State
         FROM (SELECT ev.Ord AS Ord, ev.Feed AS Feed, ev.What AS What, (SELECT MAX(StartedUtc) FROM Load WHERE Feed = ev.Feed AND Status = 'Complete') AS L,
                      COALESCE((SELECT COALESCE(CadenceOverride, CadenceMinutes) FROM Feed WHERE Name = ev.Feed), 1440) AS C FROM ev) AS x)
SELECT (SELECT D FROM r) AS DataDateUtc, substr((SELECT D FROM r), 1, 10) AS DataDate,
       (SELECT group_concat(Feed, ', ') FROM s WHERE State = 'Not collected') AS NotCollected,
       (SELECT group_concat(Txt, '; ') FROM (SELECT s.What || CASE s.State WHEN 'Not collected' THEN ' not collected' WHEN 'Old' THEN ' as of ' || substr(s.L, 1, 10) || ' (old)' ELSE ' as of ' || substr(s.L, 1, 10) END AS Txt FROM s ORDER BY s.Ord)) AS EvidenceText,
       (SELECT group_concat(What, ', ') FROM s WHERE State = 'Old') AS OldEvidence;

-- One row per evidence-only feed of the pack (landing-tables.txt, "# evidence-only"): the date of ITS OWN newest complete load, and State: Current, Old (older than Setup_GroupSetting's EvidenceOldCadences cadences of the feed,
-- default 2, before the data date of the pack) or Not collected (no complete load). Text is what a page says: "<what> as of <date>", with "(old)", or "<what> not collected". Evidence is never undated:
-- a result that rests on it says so. It never makes the pack stale and never holds the finding history; it may support a finding, but its age or absence never makes one certain.
DROP VIEW IF EXISTS Group_EvidenceState;
CREATE VIEW Group_EvidenceState AS
WITH ev(Ord, Feed, What) AS (VALUES (1, 'graph-licensing-groups', 'licence assignment data'), (2, 'spo-site-web', 'site data'), (3, 'graph-teams', 'team data'), (4, 'graph-directory-role-assignments', 'directory role data')),
     s AS MATERIALIZED (
         SELECT x.Ord AS Ord, x.Feed AS Feed, x.What AS What, x.L AS L,
                CASE WHEN x.L IS NULL THEN 'Not collected'
                     WHEN (SELECT DataDateUtc FROM Group_DataDate) IS NOT NULL AND julianday((SELECT DataDateUtc FROM Group_DataDate)) - julianday(x.L) > COALESCE((SELECT CAST(trim(Value) AS REAL) FROM Setup_GroupSetting WHERE lower(trim(Setting)) = 'evidenceoldcadences' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 2) * x.C / 1440.0 THEN 'Old' ELSE 'Current' END AS State
         FROM (SELECT ev.Ord AS Ord, ev.Feed AS Feed, ev.What AS What, (SELECT MAX(StartedUtc) FROM Load WHERE Feed = ev.Feed AND Status = 'Complete') AS L,
                      COALESCE((SELECT COALESCE(CadenceOverride, CadenceMinutes) FROM Feed WHERE Name = ev.Feed), 1440) AS C FROM ev) AS x)
SELECT s.Feed AS Feed, s.What AS What, s.L AS LastCompleteUtc, substr(s.L, 1, 10) AS DataDate, s.State AS State, s.What || CASE s.State WHEN 'Not collected' THEN ' not collected' WHEN 'Old' THEN ' as of ' || substr(s.L, 1, 10) || ' (old)' ELSE ' as of ' || substr(s.L, 1, 10) END AS Text FROM s ORDER BY s.Ord;

-- Thresholds, one row, from the setup table Setup_GroupSetting (columns Setting, Value). An empty or missing row means the default.
--   NewGroupDays      a group created within this many days is new: an empty new group is not yet a finding (EMPTY and ABANDONED skip it). Default 14.
--                     Set 0 to report every empty group.
--   DeepNestingDepth  a group with nested groups this many levels below it, or deeper, is nested deeply (DEEPNEST). Default 4.
DROP VIEW IF EXISTS Group_Setting;
CREATE VIEW Group_Setting AS
SELECT
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_GroupSetting WHERE lower(trim(Setting)) = 'newgroupdays'     AND trim(Value) GLOB '[0-9]*' LIMIT 1), 14) AS NewGroupDays,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_GroupSetting WHERE lower(trim(Setting)) = 'deepnestingdepth' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 4)  AS DeepNestingDepth;

-- The rules of Group_Action with their effective state: one row per rule. Mode is On, Observe (Enabled observe: evaluated and recorded, not in Group_Action) or Off. Setup_GroupRule (Rule, Enabled, Priority) switches a rule off (Enabled 0, false,
-- no, off) or changes its priority (1 high, 2 medium, 3 low); no row, an empty cell or an unknown value means the default shown here.
DROP VIEW IF EXISTS Group_Rule;
CREATE VIEW Group_Rule AS 
WITH mt(Rule, Meaning, Topic) AS (VALUES ('GUESTPUBLIC', 'A public Microsoft 365 group has guests among its members, so anyone in the organisation can reach what the guests can.', 'Guests'), ('OWNERSDISABLED', 'Every owner of the group is a disabled account.', 'Ownership'), ('NOOWNER', 'The group has no owner.', 'Ownership'), ('ABANDONED', 'The group has no members and no owner.', 'Ownership'), ('UNRESOLVED', 'The group has members that the directory does not know (deleted or not readable).', 'Membership'), ('CIRCULAR', 'Two or more groups contain each other, so the nesting never ends.', 'Nesting'), ('EMPTY', 'The group has no members.', 'Membership'), ('ONEOWNER', 'The group has a single owner.', 'Ownership'), ('GUESTS', 'The group has guests among its members.', 'Guests'), ('HIDDEN', 'The membership of the group is hidden from its members.', 'Membership'), ('DEEPNEST', 'Groups are nested more levels deep than the setting allows.', 'Nesting'))
SELECT y.*, mt.Meaning AS Meaning, mt.Topic AS Topic
FROM (
WITH d(Rule, DefaultPriority, Title) AS (VALUES
         ('GUESTPUBLIC',    1, 'Guests in a public Microsoft 365 group'),
         ('OWNERSDISABLED', 2, 'Every owner is a disabled account'),
         ('NOOWNER',        2, 'Group without an owner'),
         ('ABANDONED',      2, 'Empty group without an owner'),
         ('UNRESOLVED',     2, 'Members the directory does not know'),
         ('CIRCULAR',       2, 'Groups that contain each other'),
         ('EMPTY',          3, 'Group without members'),
         ('ONEOWNER',       3, 'Group with a single owner'),
         ('GUESTS',         3, 'Guests inside the group'),
         ('HIDDEN',         3, 'Group with hidden membership'),
         ('DEEPNEST',       3, 'Nested groups many levels deep')),
     s AS (SELECT upper(trim(Rule)) AS R, MIN(lower(trim(COALESCE(Enabled, '')))) AS En, MIN(trim(COALESCE(Priority, ''))) AS Pr
           FROM Setup_GroupRule WHERE Rule IS NOT NULL AND trim(Rule) <> '' GROUP BY upper(trim(Rule)))
SELECT d.Rule, d.Title, d.DefaultPriority,
       CASE WHEN s.En IN ('0', 'false', 'no', 'off', 'n') THEN 0 ELSE 1 END AS Enabled,
       CASE WHEN s.Pr IN ('1', '2', '3') THEN CAST(s.Pr AS INTEGER) ELSE d.DefaultPriority END AS Priority,
       CASE WHEN s.R IS NULL THEN 0 ELSE 1 END AS HasSetupRow,
       CASE WHEN s.En IN ('0', 'false', 'no', 'off', 'n') THEN 'Off' WHEN s.En = 'observe' THEN 'Observe' WHEN s.En IN ('1', 'true', 'yes', 'on', 'y') THEN 'On'
            WHEN d.Rule IN () THEN 'Observe' ELSE 'On' END AS Mode      -- Mode: On, Observe or Off. Rules that start in observe when the setup table has no row: list them in IN () above
FROM d LEFT JOIN s ON s.R = d.Rule
) y LEFT JOIN mt ON mt.Rule = y.Rule;

-- One row per group, attributes only (light: no counting), the view to search and to join names to.
--   GroupKey   the object id in lower case: the key every other Group_ view uses. GroupId is the id as landed (use it with COLLATE NOCASE against the index).
--   Kind       Microsoft 365 (groupTypes holds Unified), else Mail-enabled security (mail and security), Distribution (mail only), Security, Other.
--   IsDynamic  1 when the membership is a rule (a membership rule is set, or groupTypes holds DynamicMembership).
--   Visibility Public, Private, HiddenMembership; Not set where the directory gives none (only Microsoft 365 groups have it).
--   Source     On-premises for a group synced from a local directory (its owners and members are managed there), else Cloud.
--   Created, CreatedMonth (yyyy-mm), AgeDays: from the creation time; empty when the directory gave none.
DROP VIEW IF EXISTS Group_Directory;
CREATE VIEW Group_Directory AS
SELECT
    lower(g.id) AS GroupKey, g.id AS GroupId, g.displayName AS DisplayName, g.mail AS Mail, g.mailNickname AS MailNickname,
    CASE WHEN instr(COALESCE(g.groupTypes, ''), 'Unified') > 0 THEN 'Microsoft 365'
         WHEN lower(CAST(g.mailEnabled AS TEXT)) IN ('1', 'true') AND lower(CAST(g.securityEnabled AS TEXT)) IN ('1', 'true') THEN 'Mail-enabled security'
         WHEN lower(CAST(g.mailEnabled AS TEXT)) IN ('1', 'true') THEN 'Distribution'
         WHEN lower(CAST(g.securityEnabled AS TEXT)) IN ('1', 'true') THEN 'Security'
         ELSE 'Other' END AS Kind,
    CASE WHEN (g.membershipRule IS NOT NULL AND trim(g.membershipRule) <> '') OR instr(COALESCE(g.groupTypes, ''), 'DynamicMembership') > 0 THEN 1 ELSE 0 END AS IsDynamic,
    COALESCE(NULLIF(trim(g.visibility), ''), 'Not set') AS Visibility,
    CASE WHEN lower(CAST(g.onPremisesSyncEnabled AS TEXT)) IN ('1', 'true') THEN 'On-premises' ELSE 'Cloud' END AS Source,
    CASE WHEN g.createdDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN g.createdDateTime END AS Created,
    CASE WHEN g.createdDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(g.createdDateTime, 1, 7) END AS CreatedMonth,
    CASE WHEN g.createdDateTime GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN CAST(julianday((SELECT DataDateUtc FROM Group_DataDate)) - julianday(g.createdDateTime) AS INTEGER) END AS AgeDays,
    g.membershipRule AS MembershipRule, g.description AS Description,
    -- HasDescription and HasMembershipRule (last columns): 1 when the description / the dynamic membership rule is filled, 0 when it is empty. The text of a description is customer free text and is not interpreted; the membership rule is a setting of the group and is shown verbatim in MembershipRule, never translated.
    CASE WHEN NULLIF(trim(g.description), '') IS NOT NULL THEN 1 ELSE 0 END AS HasDescription, CASE WHEN NULLIF(trim(g.membershipRule), '') IS NOT NULL THEN 1 ELSE 0 END AS HasMembershipRule, CASE WHEN NULLIF(trim(g.description), '') IS NOT NULL THEN 'Yes' ELSE 'No' END AS HasDescriptionLabel, CASE WHEN NULLIF(trim(g.membershipRule), '') IS NOT NULL THEN 'Yes' ELSE 'No' END AS HasMembershipRuleLabel, CASE WHEN (g.membershipRule IS NOT NULL AND trim(g.membershipRule) <> '') OR instr(COALESCE(g.groupTypes, ''), 'DynamicMembership') > 0 THEN 'Yes' ELSE 'No' END AS IsDynamicLabel
FROM Entra_Group_Current g
WHERE g.id IS NOT NULL;

-- One row per person (directory user), attributes only: the view to search people with and to join names to. Department is the directory attribute as it is.
DROP VIEW IF EXISTS Group_Person;
CREATE VIEW Group_Person AS 
SELECT y.*, CASE WHEN y.AccountEnabled IN (1, '1', 'true', 'True') THEN 'Enabled' WHEN y.AccountEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Not known' END AS AccountEnabledLabel, CASE WHEN NULLIF(y.ExternalUserState, '') IS NULL THEN 'Not known' WHEN y.ExternalUserState = 'PendingAcceptance' THEN 'Invitation pending' WHEN y.ExternalUserState = 'Accepted' THEN 'Invitation accepted' ELSE y.ExternalUserState END AS ExternalUserStateName
FROM (
SELECT
    lower(u.Id) AS PersonKey, u.Id AS PersonId, u.UserPrincipalName, u.DisplayName, u.Mail, COALESCE(NULLIF(u.UserType, ''), 'Member') AS UserType,
    CASE WHEN lower(CAST(u.AccountEnabled AS TEXT)) IN ('0', 'false') THEN 0 ELSE 1 END AS AccountEnabled,
    u.Department, u.CompanyName, u.JobTitle, u.ExternalUserState
FROM Entra_User_Current u
WHERE u.Id IS NOT NULL
) y ;

-- Every direct membership as a link between two ids, no names: the view to look ONE group's members or ONE person's groups up with (and to follow nesting with
-- a recursive query): a plain filter over the engine's current view, so a lookup by GroupId or MemberId (= ... COLLATE NOCASE) uses the key indexes and reads only
-- what it asks for. To count over every group use Group_LinkScan (same rows, one pass).
--   MemberType  User, Group (a nested group), Device, Service principal, Contact, Other; from the type the directory gave.
DROP VIEW IF EXISTS Group_Link;
CREATE VIEW Group_Link AS 
SELECT y.*, gn.N AS GroupName
FROM (
SELECT
    lower(m.groupId) AS GroupKey, m.groupId AS GroupId, lower(m.memberId) AS MemberKey, m.memberId AS MemberId,
    CASE WHEN m.ODataType LIKE '%user' THEN 'User'
         WHEN m.ODataType LIKE '%group' THEN 'Group'
         WHEN m.ODataType LIKE '%device' THEN 'Device'
         WHEN m.ODataType LIKE '%serviceprincipal' THEN 'Service principal'
         WHEN m.ODataType LIKE '%contact' THEN 'Contact'
         ELSE 'Other' END AS MemberType
FROM Entra_GroupMember_Current m
WHERE m.groupId IS NOT NULL AND m.memberId IS NOT NULL
) y LEFT JOIN (SELECT lower(id) AS K, displayName AS N FROM Entra_Group_Current WHERE id IS NOT NULL) gn ON gn.K = y.GroupKey;

-- Every direct membership, for counting over ALL groups (Group_Inventory, Group_Guest): the same rows and columns as Group_Link, built for scale. the same rows as Entra_GroupMember_Current (tests\Test-GroupReport.ps1 compares them), without its per-row lookup (that view
-- looks up the newest row of every identity: very slow with many members, and slower for a group with very many members). The members of the newest
-- full (baseline) load of graph-groups are read in one pass, leaving out the pairs and the groups that a later load wrote a row for; the pairs a later
-- load wrote (few, not all) are looked up one by one in the engine's current view, which says whether each is still a member.
-- VERIFY ON TENANT: a member appears once per group in a full load (the engine view would collapse a repeat, this one would count it twice).
DROP VIEW IF EXISTS Group_LinkScan;
CREATE VIEW Group_LinkScan AS
WITH d AS MATERIALIZED (
         SELECT groupId, memberId, ODataType FROM Entra_GroupMember
         WHERE groupId IS NOT NULL AND _LoadId IN (SELECT LoadId FROM Load WHERE Feed = 'graph-groups' AND Status = 'Complete'
                                                   AND LoadId > (SELECT MAX(LoadId) FROM Load WHERE Feed = 'graph-groups' AND Status = 'Complete' AND IsBaseline = 1))),
     dk AS MATERIALIZED (SELECT groupId || '|' || memberId AS K FROM d WHERE memberId IS NOT NULL),
     dg AS MATERIALIZED (SELECT groupId FROM d WHERE memberId IS NULL),
     l AS (
         SELECT m.groupId AS groupId, m.memberId AS memberId, m.ODataType AS ODataType FROM Entra_GroupMember m
         WHERE m._LoadId = (SELECT MAX(LoadId) FROM Load WHERE Feed = 'graph-groups' AND Status = 'Complete' AND IsBaseline = 1)
           AND m.groupId IS NOT NULL AND m.memberId IS NOT NULL
           AND (m.groupId || '|' || m.memberId) NOT IN (SELECT K FROM dk) AND m.groupId NOT IN (SELECT groupId FROM dg)
         UNION ALL
         SELECT DISTINCT x.groupId, x.memberId, x.ODataType FROM d x
         WHERE x.memberId IS NOT NULL AND EXISTS (SELECT 1 FROM Entra_GroupMember_Current c WHERE c.groupId = x.groupId AND c.memberId = x.memberId))
SELECT
    lower(l.groupId) AS GroupKey, l.groupId AS GroupId, lower(l.memberId) AS MemberKey, l.memberId AS MemberId,
    CASE WHEN l.ODataType LIKE '%user' THEN 'User'
         WHEN l.ODataType LIKE '%group' THEN 'Group'
         WHEN l.ODataType LIKE '%device' THEN 'Device'
         WHEN l.ODataType LIKE '%serviceprincipal' THEN 'Service principal'
         WHEN l.ODataType LIKE '%contact' THEN 'Contact'
         ELSE 'Other' END AS MemberType
FROM l;

-- The nesting links only: a group (Child) that is a member of a group (Parent).
DROP VIEW IF EXISTS Group_Edge;
CREATE VIEW Group_Edge AS 
WITH gn AS MATERIALIZED (SELECT lower(id) AS K, displayName AS N FROM Entra_Group_Current WHERE id IS NOT NULL)
SELECT y.*, pn.N AS ParentName, cn.N AS ChildName
FROM (
SELECT lower(m.groupId) AS ParentKey, m.groupId AS ParentId, lower(m.memberId) AS ChildKey, m.memberId AS ChildId
FROM Entra_GroupMember_Current m
WHERE m.ODataType LIKE '%group' AND m.groupId IS NOT NULL AND m.memberId IS NOT NULL
) y LEFT JOIN gn pn ON pn.K = y.ParentKey LEFT JOIN gn cn ON cn.K = y.ChildKey;

-- How deep the nesting goes below each group that has nested groups, and whether a group ends up inside itself.
--   MaxDepth    1 = the group has a nested group, 2 = that one has one, and so on (at most 12 are followed).
--   IsCircular  1 when following the nested groups leads back to the group itself.
-- A group without nested groups has no row (MaxDepth 0, not circular).
DROP VIEW IF EXISTS Group_NestDepth;
CREATE VIEW Group_NestDepth AS
WITH RECURSIVE e AS MATERIALIZED (SELECT ParentKey, ChildKey FROM Group_Edge),
     r(Root, Node, Depth, Path, Cyc) AS (
         SELECT ParentKey, ChildKey, 1, '|' || ParentKey || '|' || ChildKey || '|', CASE WHEN ParentKey = ChildKey THEN 1 ELSE 0 END FROM e
         UNION ALL
         SELECT r.Root, e.ChildKey, r.Depth + 1, r.Path || e.ChildKey || '|', CASE WHEN e.ChildKey = r.Root THEN 1 ELSE 0 END
         FROM r JOIN e ON e.ParentKey = r.Node
         WHERE r.Cyc = 0 AND r.Depth < 12 AND (e.ChildKey = r.Root OR instr(r.Path, '|' || e.ChildKey || '|') = 0))
SELECT Root AS GroupKey, MAX(CASE WHEN Cyc = 0 THEN Depth ELSE 0 END) AS MaxDepth, MAX(Cyc) AS IsCircular
FROM r GROUP BY Root;

-- One row per group with its direct counts: members by kind, guests, disabled and unknown members, owners, nesting.
--   Members       direct members, any type; UserMembers, NestedGroups (members of type Group), OtherMembers (devices, service principals, contacts).
--   GuestMembers  user members whose directory user is a guest; DisabledMembers user members with a disabled account.
--   UnresolvedMembers  user members the directory users do not hold (0 while graph-users has not run: nobody is called unknown then).
--   ParentGroups  how many groups this group is a member of.
--   PeopleOwners, OtherOwners  the owners that are people (directory users) and the owners that are not (applications), counted apart (docs\reports.md, "What an owner count means"). Owners is every owner of any kind.
--   Owners        owners found by graph-group-owners; EnabledOwners those that are not a disabled account (an owner the directory does not show
--                 as disabled counts as enabled); DisabledOwners = Owners - EnabledOwners. OwnersRead = 1 when graph-group-owners has read the group,
--                 OwnerState says No owner / One owner / Several owners / Not read yet.
--   SizeBand/SizeSort  0, 1, 2-10, 11-100, 101-1000, over 1000 direct members.
--   NestDepth, IsCircular  from Group_NestDepth.
DROP VIEW IF EXISTS Group_Inventory;
CREATE VIEW Group_Inventory AS 
SELECT y.*, CASE WHEN NULLIF(y.Visibility, '') IS NULL THEN 'Not known' WHEN y.Visibility = 'HiddenMembership' THEN 'Hidden membership' ELSE y.Visibility END AS VisibilityName, CASE WHEN y.IsDynamic IN (1, '1', 'true', 'True') THEN 'Yes' WHEN y.IsDynamic IN (0, '0', 'false', 'False') THEN 'No' ELSE 'Not known' END AS IsDynamicLabel, CASE WHEN NULLIF(trim(y.MembershipRule), '') IS NOT NULL THEN 1 ELSE 0 END AS HasMembershipRule, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel, CASE WHEN NULLIF(trim(y.MembershipRule), '') IS NOT NULL THEN 'Yes' ELSE 'No' END AS HasMembershipRuleLabel
FROM (
WITH u AS MATERIALIZED (
         SELECT lower(Id) AS K, lower(COALESCE(UserType, '')) AS UT, CASE WHEN lower(CAST(AccountEnabled AS TEXT)) IN ('0', 'false') THEN 0 ELSE 1 END AS En
         FROM Entra_User_Current WHERE Id IS NOT NULL),
     known AS (SELECT CASE WHEN EXISTS (SELECT 1 FROM Entra_User_Current) THEN 1 ELSE 0 END AS Users),
     mc AS MATERIALIZED (
         SELECT gm.GroupKey AS G, COUNT(*) AS Members, SUM(gm.MemberType = 'User') AS UserMembers, SUM(gm.MemberType = 'Group') AS NestedGroups,
                SUM(gm.MemberType NOT IN ('User', 'Group')) AS OtherMembers,
                SUM(gm.MemberType = 'User' AND u.UT = 'guest') AS GuestMembers, SUM(gm.MemberType = 'User' AND u.En = 0) AS DisabledMembers,
                SUM(gm.MemberType = 'User' AND u.K IS NULL AND (SELECT Users FROM known) = 1) AS UnresolvedMembers
         FROM Group_LinkScan gm LEFT JOIN u ON u.K = gm.MemberKey GROUP BY gm.GroupKey),
     pc AS MATERIALIZED (SELECT ChildKey AS G, COUNT(*) AS Parents FROM Group_Edge GROUP BY ChildKey),
     o AS MATERIALIZED (
         SELECT lower(GroupId) AS G, lower(OwnerId) AS O, CASE WHEN lower(COALESCE(NULLIF(OwnerType, ''), 'user')) = 'user' THEN 1 ELSE 0 END AS IsPerson,
                CASE WHEN lower(CAST(AccountEnabled AS TEXT)) IN ('0', 'false') THEN 0 ELSE 1 END AS LandedEn
         FROM Entra_GroupOwner_Current WHERE GroupId IS NOT NULL),
     oc AS MATERIALIZED (
         SELECT o.G AS G, COUNT(*) AS Owners, SUM(CASE WHEN COALESCE(u.En, o.LandedEn) = 0 THEN 0 ELSE 1 END) AS EnabledOwners, SUM(CASE WHEN o.IsPerson = 1 THEN 1 ELSE 0 END) AS PeopleOwners
         FROM o LEFT JOIN u ON u.K = o.O GROUP BY o.G),
     ov AS MATERIALIZED (SELECT lower(GroupId) AS G, MAX(CASE WHEN State = 'Active' THEN 1 ELSE 0 END) AS Read FROM Entra_GroupOwnerVisit_Current WHERE GroupId IS NOT NULL GROUP BY lower(GroupId))
SELECT
    d.GroupKey, d.GroupId, d.DisplayName, d.Mail, d.MailNickname, d.Kind, d.IsDynamic, d.Visibility, d.Source, d.Created, d.CreatedMonth, d.AgeDays, d.MembershipRule,
    COALESCE(mc.Members, 0) AS Members, COALESCE(mc.UserMembers, 0) AS UserMembers, COALESCE(mc.NestedGroups, 0) AS NestedGroups, COALESCE(mc.OtherMembers, 0) AS OtherMembers,
    COALESCE(mc.GuestMembers, 0) AS GuestMembers, COALESCE(mc.DisabledMembers, 0) AS DisabledMembers, COALESCE(mc.UnresolvedMembers, 0) AS UnresolvedMembers,
    COALESCE(pc.Parents, 0) AS ParentGroups,
    COALESCE(oc.Owners, 0) AS Owners, COALESCE(oc.EnabledOwners, 0) AS EnabledOwners, COALESCE(oc.Owners, 0) - COALESCE(oc.EnabledOwners, 0) AS DisabledOwners,
    COALESCE(ov.Read, 0) AS OwnersRead,
    CASE WHEN COALESCE(ov.Read, 0) = 0 AND COALESCE(oc.Owners, 0) = 0 THEN 'Not read yet' WHEN COALESCE(oc.Owners, 0) = 0 THEN 'No owner'
         WHEN COALESCE(oc.PeopleOwners, 0) = 0 THEN 'Owned by applications only'
         WHEN oc.Owners = 1 THEN 'One owner' ELSE 'Several owners' END AS OwnerState,
    CASE WHEN COALESCE(mc.Members, 0) = 0 THEN '0' WHEN mc.Members = 1 THEN '1' WHEN mc.Members <= 10 THEN '2-10' WHEN mc.Members <= 100 THEN '11-100'
         WHEN mc.Members <= 1000 THEN '101-1000' ELSE 'Over 1000' END AS SizeBand,
    CASE WHEN COALESCE(mc.Members, 0) = 0 THEN 0 WHEN mc.Members = 1 THEN 1 WHEN mc.Members <= 10 THEN 2 WHEN mc.Members <= 100 THEN 3 WHEN mc.Members <= 1000 THEN 4 ELSE 5 END AS SizeSort,
    COALESCE(nd.MaxDepth, 0) AS NestDepth, COALESCE(nd.IsCircular, 0) AS IsCircular,
    COALESCE(oc.PeopleOwners, 0) AS PeopleOwners, COALESCE(oc.Owners, 0) - COALESCE(oc.PeopleOwners, 0) AS OtherOwners
FROM Group_Directory d
LEFT JOIN mc ON mc.G = d.GroupKey
LEFT JOIN pc ON pc.G = d.GroupKey
LEFT JOIN oc ON oc.G = d.GroupKey
LEFT JOIN ov ON ov.G = d.GroupKey
LEFT JOIN Group_NestDepth nd ON nd.GroupKey = d.GroupKey
) y LEFT JOIN Group_ObjectEntity me ON me.ObjectKey = y.GroupKey;

-- One row per group with the clean-up reasons as separate 0/1 flags and FlagCount, so every reason is a filter and groups with several reasons rank first.
-- Nothing is left out; IsNew marks the routine ones (created within NewGroupDays). The reasons (counted in FlagCount):
--   Empty          no direct members.
--   Ownerless      graph-group-owners has read the group and found no owner, and the group is not synced from a local directory (there the owners are kept).
--   SingleOwner    exactly one owner (read).
--   OwnersDisabled it has owners and every one is a disabled account.
--   GuestsInside   at least one guest user is a direct member.
--   Unresolved     at least one user member is not in the directory users.
--   Hidden         the membership is hidden (Visibility HiddenMembership).
--   DeepNesting    nested groups reach DeepNestingDepth levels or more.
--   Circular       a group is, through nested groups, a member of itself.
-- Derived, not counted again in FlagCount: Abandoned (Empty and Ownerless and not new), PublicWithGuests (a public Microsoft 365 group with guests).
-- Reasons is the reasons in words.
DROP VIEW IF EXISTS Group_Flag;
CREATE VIEW Group_Flag AS 
SELECT y.*, CASE WHEN NULLIF(y.Visibility, '') IS NULL THEN 'Not known' WHEN y.Visibility = 'HiddenMembership' THEN 'Hidden membership' ELSE y.Visibility END AS VisibilityName, CASE WHEN y.IsDynamic IN (1, '1', 'true', 'True') THEN 'Yes' WHEN y.IsDynamic IN (0, '0', 'false', 'False') THEN 'No' ELSE 'Not known' END AS IsDynamicLabel, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel
FROM (
WITH f AS (
    SELECT i.GroupKey, i.GroupId, i.DisplayName, i.Mail, i.Kind, i.IsDynamic, i.Visibility, i.Source, i.Created, i.AgeDays, i.Members, i.Owners, i.OwnerState, i.GuestMembers,
           i.UnresolvedMembers, i.DisabledOwners, i.NestDepth,
           CASE WHEN i.AgeDays IS NOT NULL AND i.AgeDays <= st.NewGroupDays THEN 1 ELSE 0 END AS IsNew,
           CASE WHEN i.Members = 0 THEN 1 ELSE 0 END AS Empty,
           CASE WHEN i.OwnersRead = 1 AND i.Owners = 0 AND i.Source = 'Cloud' THEN 1 ELSE 0 END AS Ownerless,
           CASE WHEN i.OwnersRead = 1 AND i.Owners = 1 THEN 1 ELSE 0 END AS SingleOwner,
           CASE WHEN i.Owners > 0 AND i.EnabledOwners = 0 THEN 1 ELSE 0 END AS OwnersDisabled,
           CASE WHEN i.GuestMembers > 0 THEN 1 ELSE 0 END AS GuestsInside,
           CASE WHEN i.UnresolvedMembers > 0 THEN 1 ELSE 0 END AS Unresolved,
           CASE WHEN i.Visibility = 'HiddenMembership' THEN 1 ELSE 0 END AS Hidden,
           CASE WHEN i.NestDepth >= st.DeepNestingDepth THEN 1 ELSE 0 END AS DeepNesting,
           i.IsCircular AS Circular,
           CASE WHEN i.GuestMembers > 0 AND i.Kind = 'Microsoft 365' AND i.Visibility = 'Public' THEN 1 ELSE 0 END AS PublicWithGuests
    FROM Group_Inventory i CROSS JOIN Group_Setting st),
    g AS (SELECT f.*, CASE WHEN f.Empty = 1 AND f.Ownerless = 1 AND f.IsNew = 0 THEN 1 ELSE 0 END AS Abandoned FROM f)
SELECT g.*,
       g.Empty + g.Ownerless + g.SingleOwner + g.OwnersDisabled + g.GuestsInside + g.Unresolved + g.Hidden + g.DeepNesting + g.Circular AS FlagCount,
       substr(CASE WHEN g.Empty = 1 THEN ', empty' ELSE '' END || CASE WHEN g.Ownerless = 1 THEN ', no owner' ELSE '' END || CASE WHEN g.SingleOwner = 1 THEN ', one owner' ELSE '' END
           || CASE WHEN g.OwnersDisabled = 1 THEN ', owners disabled' ELSE '' END || CASE WHEN g.GuestsInside = 1 THEN ', guests inside' ELSE '' END
           || CASE WHEN g.Unresolved = 1 THEN ', unknown members' ELSE '' END || CASE WHEN g.Hidden = 1 THEN ', hidden membership' ELSE '' END
           || CASE WHEN g.DeepNesting = 1 THEN ', deep nesting' ELSE '' END || CASE WHEN g.Circular = 1 THEN ', circular nesting' ELSE '' END, 3) AS Reasons
FROM g
) y LEFT JOIN Group_ObjectEntity me ON me.ObjectKey = y.GroupKey;

-- One row per finding, the same columns in every report pack: Pack, Rule, Priority (1 high, 2 medium, 3 low), ObjectType, ObjectKey, ObjectName, Detail, WhatToDo.
-- The rules are listed in Group_Rule (name, default priority, on/off, priority from the setup table GroupRule). A group can appear under several rules,
-- but one situation is reported once: an empty group without an owner is ABANDONED (not also EMPTY and NOOWNER); a public group with guests is GUESTPUBLIC
-- (not also GUESTS); a group whose owners are all disabled is OWNERSDISABLED (not also ONEOWNER); a circular group is CIRCULAR (not also DEEPNEST).
-- EMPTY and ABANDONED skip a new group (created within NewGroupDays; set it to 0 to see them); no other rule leaves anything out.
-- A rule never says "delete" as if it knew: ABANDONED and EMPTY say what uses the group (Group_UsedFor) or, when nothing was found, "no use found in what is collected" and name what was NOT checked
-- (Group_UsedForNote); every other rule that ends in a removal says "check first" and what to check.
DROP VIEW IF EXISTS Group_ActionAll;
CREATE VIEW Group_ActionAll AS
WITH r AS MATERIALIZED (SELECT Rule, Priority FROM Group_Rule WHERE Enabled = 1 AND Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'groups' AND State = 'Not collected')),
     f AS MATERIALIZED (SELECT * FROM Group_Flag WHERE FlagCount > 0 OR PublicWithGuests = 1),
     nt AS MATERIALIZED (SELECT Checked, NotChecked, CASE WHEN Old IS NULL THEN '' ELSE '; the evidence is old, so it may have changed since: ' || Old END AS OldNote FROM Group_UsedForNote),
     uf AS MATERIALIZED (SELECT GroupKey AS K, 1 AS Used, '; it is used: ' || group_concat(Detail, '; ') || (SELECT OldNote FROM nt) AS Text FROM Group_UsedFor GROUP BY GroupKey
                         UNION ALL
                         SELECT d.GroupKey, 0, '; no use found in what is collected (checked: ' || (SELECT Checked FROM nt) || '; NOT checked: ' || (SELECT NotChecked FROM nt) || ')' || (SELECT OldNote FROM nt)
                         FROM Group_Directory d WHERE d.GroupKey NOT IN (SELECT GroupKey FROM Group_UsedFor)),
     x AS (
         SELECT 'GUESTPUBLIC' AS Rule, GroupKey AS K, GuestMembers || ' guest member(s) in a public group' AS Detail, 'Check with the owner or the members which guests still need to see the group, then make it private or remove the guests that do not.' AS WhatToDo FROM f WHERE PublicWithGuests = 1
         UNION ALL SELECT 'OWNERSDISABLED', GroupKey, 'all ' || Owners || ' owner(s) are disabled accounts', 'Name an active owner for the group. If nobody can say what it is for, look at what uses it first (Group_UsedFor: a licence, a site, a team, a role, mail or a parent group) before anyone retires it.' FROM f WHERE OwnersDisabled = 1
         UNION ALL SELECT 'NOOWNER', GroupKey, 'no owner, ' || Members || ' member(s)', 'Name an owner for the group. If nobody can say what it is for, look at what uses it first (Group_UsedFor: a licence, a site, a team, a role, mail or a parent group) before anyone retires it.' FROM f WHERE Ownerless = 1 AND Abandoned = 0
         UNION ALL SELECT 'ABANDONED', GroupKey, 'no members and no owner' || CASE WHEN AgeDays IS NOT NULL THEN ', created ' || AgeDays || ' day(s) ago' ELSE '' END || (SELECT Text FROM uf WHERE uf.K = f.GroupKey),
                          CASE WHEN EXISTS (SELECT 1 FROM uf WHERE uf.K = f.GroupKey AND uf.Used = 1)
                               THEN 'Do not delete it: it is used (see the detail). Decide what the use needs: an owner and members for the group, or end the use first.'
                               ELSE 'Check first, then decide: ask the people of the department it was made for, and look in the admin centre at what this report did not check (the detail names it). Delete it only when nothing uses it; otherwise give it an owner and members.' END
         FROM f WHERE Abandoned = 1
         UNION ALL SELECT 'UNRESOLVED', GroupKey, UnresolvedMembers || ' member(s) are not in the directory users', 'Check first what the unknown members are (a user deleted since, or an object the users feed does not list: the users feed may be incomplete); remove them from the group only when the directory confirms they are gone.' FROM f WHERE Unresolved = 1
         UNION ALL SELECT 'CIRCULAR', GroupKey, 'a group contains itself through nested groups', 'Check which nesting is meant (the nesting path of the group shows the links), then remove the link that is not, so that the groups no longer contain each other.' FROM f WHERE Circular = 1
         UNION ALL SELECT 'EMPTY', GroupKey, 'no members' || CASE WHEN AgeDays IS NOT NULL THEN ', created ' || AgeDays || ' day(s) ago' ELSE '' END || (SELECT Text FROM uf WHERE uf.K = f.GroupKey),
                          CASE WHEN EXISTS (SELECT 1 FROM uf WHERE uf.K = f.GroupKey AND uf.Used = 1)
                               THEN 'Do not delete it: it is used (see the detail). Add the members the use needs, or end the use first.'
                               ELSE 'Add the members the group is for. If nobody can say what it is for, check first what uses it (the detail names what was and what was not checked) before anyone deletes it.' END
         FROM f WHERE Empty = 1 AND IsNew = 0 AND Abandoned = 0
         UNION ALL SELECT 'ONEOWNER', GroupKey, 'a single owner, ' || Members || ' member(s)', 'Add a second owner so the group stays managed when the owner leaves.' FROM f WHERE SingleOwner = 1 AND OwnersDisabled = 0
         UNION ALL SELECT 'GUESTS', GroupKey, GuestMembers || ' guest member(s)', 'Check that the guests still need access, and remove those that do not.' FROM f WHERE GuestsInside = 1 AND PublicWithGuests = 0
         UNION ALL SELECT 'HIDDEN', GroupKey, 'the membership is hidden, ' || Members || ' member(s)', 'Check that hiding the membership is intended, or make it visible.' FROM f WHERE Hidden = 1
         UNION ALL SELECT 'DEEPNEST', GroupKey, 'nested groups ' || NestDepth || ' level(s) deep', 'Flatten the nesting so that it is clear why a person has access.' FROM f WHERE DeepNesting = 1 AND Circular = 0)
SELECT 'groups' AS Pack, r.Rule AS Rule, r.Priority AS Priority, 'Group' AS ObjectType, f.GroupKey AS ObjectKey, COALESCE(f.DisplayName, f.GroupKey) AS ObjectName,
       f.Kind || ' group, ' || x.Detail AS Detail, x.WhatToDo AS WhatToDo
FROM x JOIN r ON r.Rule = x.Rule JOIN f ON f.GroupKey = x.K;

-- What a group is used for, as far as the data goes: one row per group and use. A group with no row here has no use in what is collected, which is NOT the same as no use (Group_UsedForCheck says what was
-- collected and what was not). Source is the landing table. The uses:
--   Licence         a licence is assigned to the group (Entra_LicensingGroupLicense: the licensing feed reads the groups it was given, or every group that has a licence)
--   Site            a SharePoint site is built on the group (Spo_SiteWeb.GroupId)
--   Team            a Microsoft Teams team is built on the group (Teams_Team: the team id is the group id)
--   Directory role  the group holds a directory role (Entra_DirectoryRoleAssignment)
--   Mail            the group is a mail address people send to: a distribution group or a mail-enabled security group
--   Nested          the group is a member of another group (it is part of what that group gives)
DROP VIEW IF EXISTS Group_UsedFor;
CREATE VIEW Group_UsedFor AS 
SELECT y.*, gi.DisplayName AS GroupName, gi.Kind AS GroupKind
FROM (
WITH g AS MATERIALIZED (SELECT GroupKey, GroupId, Kind, Mail FROM Group_Directory),
     u AS (
         SELECT lower(l.GroupId) AS K, 'Licence' AS Use, COUNT(*) || ' licence(s) assigned' AS Detail, 'Entra_LicensingGroupLicense' AS Source FROM Entra_LicensingGroupLicense_Current l WHERE NULLIF(trim(l.GroupId), '') IS NOT NULL GROUP BY lower(l.GroupId)
         UNION ALL
         SELECT lower(w.GroupId), 'Site', 'a site is built on it (' || MIN(w.SiteUrl) || CASE WHEN COUNT(*) > 1 THEN ' and ' || (COUNT(*) - 1) || ' more' ELSE '' END || ')', 'Spo_SiteWeb' FROM Spo_SiteWeb_Current w WHERE NULLIF(trim(w.GroupId), '') IS NOT NULL GROUP BY lower(w.GroupId)
         UNION ALL
         SELECT lower(t.id), 'Team', 'a team is built on it (' || COALESCE(MIN(t.displayName), '') || ')', 'Teams_Team' FROM Teams_Team_Current t WHERE NULLIF(trim(t.id), '') IS NOT NULL GROUP BY lower(t.id)
         UNION ALL
         SELECT lower(a.PrincipalId), 'Directory role', 'it holds the directory role ' || group_concat(DISTINCT COALESCE(rd.DisplayName, a.RoleDefinitionId)), 'Entra_DirectoryRoleAssignment'
         FROM Entra_DirectoryRoleAssignment_Current a LEFT JOIN Entra_DirectoryRoleDefinition_Current rd ON rd.Id = a.RoleDefinitionId WHERE NULLIF(trim(a.PrincipalId), '') IS NOT NULL GROUP BY lower(a.PrincipalId)
         UNION ALL
         SELECT GroupKey, 'Mail', 'it is a mail address people send to (' || COALESCE(NULLIF(Mail, ''), Kind) || ')', 'Entra_Group' FROM g WHERE Kind IN ('Distribution', 'Mail-enabled security')
         UNION ALL
         SELECT ChildKey, 'Nested', 'it is a member of ' || COUNT(*) || ' other group(s)', 'Entra_GroupMember' FROM Group_Edge GROUP BY ChildKey)
SELECT g.GroupKey AS GroupKey, g.GroupId AS GroupId, u.Use AS Use, u.Detail AS Detail, u.Source AS Source
FROM u JOIN g ON g.GroupKey = u.K
) y LEFT JOIN Group_Inventory gi ON gi.GroupKey = y.GroupKey;

-- What the use check could look at, source by source: Checked = 1 when the source has landed rows (a licence assignment, a site, a team, a role: the feed has run and found something), 0 when it has not.
-- The last rows are never checked: no feed collects them, so no rule can claim that a group is unused without saying so. Reason says why a row is not checked.
DROP VIEW IF EXISTS Group_UsedForCheck;
CREATE VIEW Group_UsedForCheck AS
SELECT 1 AS Ord, 'licence' AS Use, 'Entra_LicensingGroupLicense' AS Source, CASE WHEN EXISTS (SELECT 1 FROM Entra_LicensingGroupLicense_Current) THEN 1 ELSE 0 END AS Checked, 'no licence assignment of a group collected' AS Reason
UNION ALL SELECT 2, 'site', 'Spo_SiteWeb', CASE WHEN EXISTS (SELECT 1 FROM Spo_SiteWeb_Current WHERE NULLIF(trim(GroupId), '') IS NOT NULL) THEN 1 ELSE 0 END, 'no site of a group collected'
UNION ALL SELECT 3, 'team', 'Teams_Team', CASE WHEN EXISTS (SELECT 1 FROM Teams_Team_Current) THEN 1 ELSE 0 END, 'no team collected'
UNION ALL SELECT 4, 'directory role', 'Entra_DirectoryRoleAssignment', CASE WHEN EXISTS (SELECT 1 FROM Entra_DirectoryRoleAssignment_Current) THEN 1 ELSE 0 END, 'no directory role assignment collected'
UNION ALL SELECT 5, 'mail', 'Entra_Group', 1, 'the group list itself'
UNION ALL SELECT 6, 'nesting', 'Entra_GroupMember', 1, 'the group list itself'
UNION ALL SELECT 7, 'application assignment', NULL, 0, 'no feed collects the applications a group is assigned to'
UNION ALL SELECT 8, 'conditional access', NULL, 0, 'conditional access policies are not collected'
UNION ALL SELECT 9, 'device or Intune assignment', NULL, 0, 'Intune assignments are not collected'
UNION ALL SELECT 10, 'permission on a site, a library or a mailbox', NULL, 0, 'the rights of a group on content are not collected by this pack';

-- One row: the sentences the rules use. Checked: the sources that were looked at; NotChecked: the ones that were not (a source that landed nothing); Old: the evidence feeds that are old, each with the date of its own data (Group_EvidenceState). Old or missing evidence never makes a rule certain: ABANDONED and EMPTY say "check first" in every case.
DROP VIEW IF EXISTS Group_UsedForNote;
CREATE VIEW Group_UsedForNote AS
SELECT (SELECT group_concat(Use, ', ') FROM (SELECT Use FROM Group_UsedForCheck WHERE Checked = 1 ORDER BY Ord)) AS Checked,
       (SELECT group_concat(Use, ', ') FROM (SELECT Use FROM Group_UsedForCheck WHERE Checked = 0 ORDER BY Ord)) AS NotChecked,
       (SELECT group_concat(Text, '; ') FROM Group_EvidenceState WHERE State = 'Old') AS Old;

-- Direct members with names: one row per group and member. GroupId and MemberId are the ids as landed (filter with = ... COLLATE NOCASE to use the index).
--   MemberName / UserPrincipalName / Mail / UserType / Department / CompanyName / JobTitle come from the directory user (or the nested group's name); a member
--   the directory does not hold keeps its id and an empty name. Enabled 0 = disabled account. Role is Member (owners are in Group_Owner).
DROP VIEW IF EXISTS Group_Member;
CREATE VIEW Group_Member AS 
SELECT y.*, CASE WHEN NULLIF(y.MemberType, '') IS NULL THEN 'Not known' WHEN y.MemberType = 'Group' THEN 'Nested group' WHEN y.MemberType = 'User' THEN 'User' WHEN y.MemberType = 'Other' THEN 'Other (device, service principal or contact)' ELSE y.MemberType END AS MemberTypeName, CASE WHEN y.MemberType <> 'User' AND y.Enabled IS NULL THEN 'Not applicable' WHEN y.Enabled IN (1, '1', 'true', 'True') THEN 'Enabled' WHEN y.Enabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Not known' END AS EnabledLabel, gn.N AS GroupName
FROM (
SELECT
    l.GroupKey, l.GroupId, l.MemberKey, l.MemberId, l.MemberType, 'Member' AS Role,
    COALESCE(u.DisplayName, g.DisplayName) AS MemberName, u.UserPrincipalName, u.Mail, u.UserType,
    CASE WHEN u.PersonKey IS NULL THEN NULL ELSE u.AccountEnabled END AS Enabled, u.Department, u.CompanyName, u.JobTitle,
    CASE WHEN l.MemberType = 'User' AND u.PersonKey IS NULL THEN 1 ELSE 0 END AS IsUnresolved
FROM Group_Link l
LEFT JOIN Group_Person u ON l.MemberType = 'User' AND u.PersonId = l.MemberId COLLATE NOCASE
LEFT JOIN Group_Directory g ON l.MemberType = 'Group' AND g.GroupId = l.MemberId COLLATE NOCASE
) y LEFT JOIN (SELECT lower(id) AS K, displayName AS N FROM Entra_Group_Current WHERE id IS NOT NULL) gn ON gn.K = y.GroupKey;

-- Owners with names: one row per group and owner. The name and state come from the directory user when there is one, else from what graph-group-owners landed.
--   Enabled 0 = disabled account (an owner that is not a user, or not known, is 1).
DROP VIEW IF EXISTS Group_Owner;
CREATE VIEW Group_Owner AS 
SELECT y.*, CASE WHEN y.Enabled IN (1, '1', 'true', 'True') THEN 'Enabled' WHEN y.Enabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Not known' END AS EnabledLabel
FROM (
SELECT
    lower(o.GroupId) AS GroupKey, o.GroupId, lower(o.OwnerId) AS OwnerKey, o.OwnerId, COALESCE(NULLIF(o.OwnerType, ''), 'user') AS OwnerType,
    COALESCE(u.DisplayName, o.DisplayName) AS OwnerName, COALESCE(u.UserPrincipalName, o.UserPrincipalName) AS UserPrincipalName, u.Mail, u.UserType, u.Department,
    CASE WHEN u.PersonKey IS NOT NULL THEN u.AccountEnabled WHEN lower(CAST(o.AccountEnabled AS TEXT)) IN ('0', 'false') THEN 0 ELSE 1 END AS Enabled
FROM Entra_GroupOwner_Current o
LEFT JOIN Group_Person u ON u.PersonId = o.OwnerId COLLATE NOCASE
WHERE o.GroupId IS NOT NULL AND o.OwnerId IS NOT NULL
) y ;

-- Every owner as a link between two ids, no names (light, for looking one group's owners or one person's owned groups up).
DROP VIEW IF EXISTS Group_OwnerLink;
CREATE VIEW Group_OwnerLink AS
SELECT lower(o.GroupId) AS GroupKey, o.GroupId, lower(o.OwnerId) AS OwnerKey, o.OwnerId
FROM Entra_GroupOwner_Current o
WHERE o.GroupId IS NOT NULL AND o.OwnerId IS NOT NULL;

-- One row per owner: how many groups the person owns and how many of them only they own (owner concentration).
DROP VIEW IF EXISTS Group_OwnerSummary;
CREATE VIEW Group_OwnerSummary AS
WITH o AS MATERIALIZED (SELECT GroupKey, OwnerKey, OwnerId, OwnerType, OwnerName, UserPrincipalName, UserType, Department, Enabled FROM Group_Owner),
     n AS MATERIALIZED (SELECT GroupKey, COUNT(*) AS N FROM o GROUP BY GroupKey)
SELECT o.OwnerKey, MIN(o.OwnerId) AS OwnerId, MIN(o.OwnerType) AS OwnerType, MIN(o.OwnerName) AS OwnerName, MIN(o.UserPrincipalName) AS UserPrincipalName,
       MIN(o.UserType) AS UserType, MIN(o.Department) AS Department, MIN(o.Enabled) AS Enabled,
       COUNT(*) AS GroupsOwned, SUM(CASE WHEN n.N = 1 THEN 1 ELSE 0 END) AS SoleOwnerOf
FROM o JOIN n ON n.GroupKey = o.GroupKey
GROUP BY o.OwnerKey;

-- Ownership in the shape every pack offers the home page (docs\reports.md, "The ownership contract"): one row per group and person who owns it.
--   Only people (OwnerType user) get a row. OwnerCount counts the PEOPLE who own the group (docs\reports.md, "What an owner count means"); the applications that own it are counted apart
--   (Group_Inventory.OtherOwners). IsSoleOwner = 1 when this person is the only owner of any kind. A group owned only by applications is Owned by applications only (OwnerState), not ownerless.
--   PersonState  Disabled (the account is disabled), Gone (the directory users are loaded and do not hold the person), Guest (a guest account),
--                Active (an enabled member account); NULL when it cannot be told (the users are not loaded and the owner feed did not say Disabled).
-- Read by Mgg_Ownership. A group nobody was read for has no row (OwnersRead in Group_Inventory says whether owners were read). The group's name comes from Group_Inventory (indexed\n-- on GroupKey, kept): joining the directory view here made the build run for more than ten minutes at large size.
DROP VIEW IF EXISTS Group_Ownership;
CREATE VIEW Group_Ownership AS
WITH o AS MATERIALIZED (SELECT GroupKey, OwnerKey, OwnerType, OwnerName, UserType, Enabled FROM Group_Owner),
     n AS MATERIALIZED (SELECT GroupKey, SUM(CASE WHEN lower(OwnerType) = 'user' THEN 1 ELSE 0 END) AS N, SUM(CASE WHEN lower(OwnerType) = 'user' THEN 0 ELSE 1 END) AS Others FROM o GROUP BY GroupKey),
     k AS (SELECT CASE WHEN EXISTS (SELECT 1 FROM Entra_User_Current) THEN 1 ELSE 0 END AS Users)
SELECT 'groups' AS Pack, 'Group' AS ObjectType, o.GroupKey AS ObjectKey, COALESCE(d.DisplayName, o.GroupKey) AS ObjectName,
       o.OwnerKey AS PersonKey, o.OwnerName AS PersonName,
       CASE WHEN o.Enabled = 0 THEN 'Disabled'
            WHEN o.UserType IS NULL AND (SELECT Users FROM k) = 1 THEN 'Gone'
            WHEN lower(o.UserType) = 'guest' THEN 'Guest'
            WHEN o.UserType IS NOT NULL THEN 'Active' END AS PersonState,
       n.N AS OwnerCount, CASE WHEN n.N = 1 AND n.Others = 0 THEN 1 ELSE 0 END AS IsSoleOwner
FROM o
JOIN n ON n.GroupKey = o.GroupKey
LEFT JOIN Group_Inventory d ON d.GroupKey = o.GroupKey
WHERE lower(o.OwnerType) = 'user';
-- Guest memberships: one row per group and guest user who is a direct member. A guest is a directory user of type Guest (or whose name carries #EXT#).
--   Domain       the part after @ of the guest's mail address, lower case (empty when the guest has no mail address): where the guest comes from.
--   ExternalUserState  as the directory gives it (for example PendingAcceptance).
DROP VIEW IF EXISTS Group_Guest;
CREATE VIEW Group_Guest AS 
SELECT y.*, CASE WHEN NULLIF(y.Visibility, '') IS NULL THEN 'Not known' WHEN y.Visibility = 'HiddenMembership' THEN 'Hidden membership' ELSE y.Visibility END AS VisibilityName, CASE WHEN NULLIF(y.ExternalUserState, '') IS NULL THEN 'Not known' WHEN y.ExternalUserState = 'PendingAcceptance' THEN 'Invitation pending' WHEN y.ExternalUserState = 'Accepted' THEN 'Invitation accepted' ELSE y.ExternalUserState END AS ExternalUserStateName, CASE WHEN y.GuestEnabled IN (1, '1', 'true', 'True') THEN 'Enabled' WHEN y.GuestEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Not known' END AS GuestEnabledLabel
FROM (
WITH gu AS MATERIALIZED (
         SELECT PersonKey, PersonId, UserPrincipalName, DisplayName, Mail, ExternalUserState, AccountEnabled,
                CASE WHEN Mail LIKE '%_@_%' THEN lower(substr(Mail, instr(Mail, '@') + 1)) END AS Domain
         FROM Group_Person WHERE lower(UserType) = 'guest' OR UserPrincipalName LIKE '%#EXT#%'),
     dd AS MATERIALIZED (SELECT GroupKey, DisplayName, Kind, Visibility, Source FROM Group_Directory)
SELECT m.GroupKey AS GroupKey, m.GroupId AS GroupId, dd.DisplayName AS GroupName, dd.Kind, dd.Visibility, dd.Source,
       gu.PersonKey AS GuestKey, gu.PersonId AS GuestId, gu.DisplayName AS GuestName, gu.UserPrincipalName AS GuestUserPrincipalName, gu.Mail AS GuestMail,
       gu.Domain, gu.ExternalUserState, gu.AccountEnabled AS GuestEnabled
FROM Group_LinkScan m
JOIN gu ON gu.PersonKey = m.MemberKey
JOIN dd ON dd.GroupKey = m.GroupKey
) y ;

-- One row per guest user: in how many groups, and in how many public Microsoft 365 groups.
DROP VIEW IF EXISTS Group_GuestSummary;
CREATE VIEW Group_GuestSummary AS 
SELECT y.*, CASE WHEN NULLIF(y.ExternalUserState, '') IS NULL THEN 'Not known' WHEN y.ExternalUserState = 'PendingAcceptance' THEN 'Invitation pending' WHEN y.ExternalUserState = 'Accepted' THEN 'Invitation accepted' ELSE y.ExternalUserState END AS ExternalUserStateName, CASE WHEN y.GuestEnabled IN (1, '1', 'true', 'True') THEN 'Enabled' WHEN y.GuestEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Not known' END AS GuestEnabledLabel
FROM (
SELECT GuestKey, MIN(GuestId) AS GuestId, MIN(GuestName) AS GuestName, MIN(GuestUserPrincipalName) AS GuestUserPrincipalName, MIN(GuestMail) AS GuestMail,
       MIN(Domain) AS Domain, MIN(ExternalUserState) AS ExternalUserState, MIN(GuestEnabled) AS GuestEnabled,
       COUNT(*) AS Groups, SUM(CASE WHEN Kind = 'Microsoft 365' AND Visibility = 'Public' THEN 1 ELSE 0 END) AS PublicGroups
FROM Group_Guest GROUP BY GuestKey
) y ;

-- Groups created per month and kind, with the running total per kind. Only groups that exist now (a deleted group is not in the directory any more).
--   MonthStart  the first of the month as a time (for charts).
DROP VIEW IF EXISTS Group_Growth;
CREATE VIEW Group_Growth AS
WITH c AS (SELECT CreatedMonth AS Month, Kind, COUNT(*) AS Created FROM Group_Directory WHERE CreatedMonth IS NOT NULL GROUP BY CreatedMonth, Kind)
SELECT Month, Month || '-01T00:00:00Z' AS MonthStart, Kind, Created, SUM(Created) OVER (PARTITION BY Kind ORDER BY Month) AS Cumulative FROM c;

-- What changed in the newest complete load of graph-groups, against the one before it. One row per change; Subject says Member or Group.
-- A delta feed lands only changes, so the newest load IS the difference: member added (Gained) or removed (Lost), group created (Created) or deleted (Deleted).
-- Without two complete loads, or when the newest load is a full (baseline) load, the view has no rows: a full load says nothing about what changed.
--   Member       a row of Entra_GroupMember written by the newest load: Gained when the pair is still a member now, Lost when it is not. Removal of all the
--                members of a deleted group is not listed per member (the group is listed as Deleted).
--   Group        a row of Entra_Group written by the newest load: Created when the group has no earlier row and still exists, Deleted when it no longer exists
--                (its name is the last one landed).
-- VERIFY ON TENANT: that a delta load writes a member row only for a change (not again for members that stay).
DROP VIEW IF EXISTS Group_Change;
CREATE VIEW Group_Change AS 
SELECT y.*, CASE WHEN NULLIF(y.Subject, '') IS NULL THEN 'Not known' WHEN y.Subject = 'Member' THEN 'Membership of a group' WHEN y.Subject = 'Group' THEN 'The group itself' ELSE y.Subject END AS SubjectName, CASE WHEN NULLIF(y.MemberType, '') IS NULL THEN 'Not known' WHEN y.MemberType = 'Group' THEN 'Nested group' WHEN y.MemberType = 'User' THEN 'User' WHEN y.MemberType = 'Other' THEN 'Other (device, service principal or contact)' ELSE y.MemberType END AS MemberTypeName
FROM (
WITH lg AS MATERIALIZED (SELECT LoadId, EndedUtc, IsBaseline, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn FROM Load WHERE Feed = 'graph-groups' AND Status = 'Complete'),
     c AS MATERIALIZED (SELECT n.LoadId AS N, n.EndedUtc AS NE, p.LoadId AS P, p.EndedUtc AS PE
                        FROM lg n JOIN lg p ON p.Rn = 2 WHERE n.Rn = 1 AND n.IsBaseline = 0),
     mn AS MATERIALIZED (SELECT groupId, memberId, ODataType FROM Entra_GroupMember WHERE _LoadId = (SELECT N FROM c) AND groupId IS NOT NULL AND memberId IS NOT NULL),
     gn AS MATERIALIZED (SELECT id, MAX(_RowId) AS R FROM Entra_Group WHERE _LoadId = (SELECT N FROM c) AND id IS NOT NULL GROUP BY id),
     gnow AS MATERIALIZED (SELECT id FROM Entra_Group_Current WHERE id IN (SELECT id FROM gn)),
     gold AS MATERIALIZED (SELECT id FROM Entra_Group WHERE _LoadId <> (SELECT N FROM c) AND id IN (SELECT id FROM gn)),
     d AS (
         SELECT 'Member' AS Subject, CASE WHEN EXISTS (SELECT 1 FROM Entra_GroupMember_Current c WHERE c.groupId = mn.groupId AND c.memberId = mn.memberId) THEN 'Gained' ELSE 'Lost' END AS Change,
                mn.groupId AS GroupId, mn.memberId AS MemberId, mn.ODataType AS ODataType
         FROM mn
         UNION ALL
         SELECT 'Group', CASE WHEN gn.id NOT IN (SELECT id FROM gnow) THEN 'Deleted' ELSE 'Created' END, gn.id, NULL, NULL
         FROM gn WHERE gn.id NOT IN (SELECT id FROM gnow) OR gn.id NOT IN (SELECT id FROM gold))
SELECT c.N AS LoadId, c.NE AS LoadedUtc, c.P AS PreviousLoadId, c.PE AS PreviousLoadedUtc, d.Subject, d.Change,
       lower(d.GroupId) AS GroupKey, d.GroupId,
       COALESCE(g.displayName, (SELECT g2.displayName FROM Entra_Group g2 WHERE g2.id = d.GroupId AND g2.displayName IS NOT NULL ORDER BY g2._RowId DESC LIMIT 1), d.GroupId) AS GroupName,
       lower(d.MemberId) AS MemberKey, d.MemberId,
       CASE WHEN d.Subject = 'Group' THEN NULL WHEN lower(COALESCE(d.ODataType, '')) LIKE '%group' THEN 'Group' WHEN lower(COALESCE(d.ODataType, '')) LIKE '%user' THEN 'User'
            WHEN lower(COALESCE(d.ODataType, '')) LIKE '%device' THEN 'Device' WHEN lower(COALESCE(d.ODataType, '')) LIKE '%serviceprincipal' THEN 'Service principal' ELSE 'Other' END AS MemberType,
       COALESCE(u.DisplayName, ng.displayName) AS MemberName, u.UserPrincipalName AS MemberUserPrincipalName, u.Department AS MemberDepartment
FROM d CROSS JOIN c
LEFT JOIN Entra_Group_Current g ON g.id = d.GroupId
LEFT JOIN Entra_User_Current u ON d.MemberId IS NOT NULL AND u.Id = d.MemberId COLLATE NOCASE
LEFT JOIN Entra_Group_Current ng ON d.MemberId IS NOT NULL AND ng.id = d.MemberId COLLATE NOCASE
) y ;

-- The rows each complete load of graph-groups wrote, to chart activity: one row per load. A full (baseline) load writes every group and member, a later
-- load only what changed. MemberRows counts rows written (additions and removals), not people.
DROP VIEW IF EXISTS Group_LoadHistory;
CREATE VIEW Group_LoadHistory AS
WITH lg AS MATERIALIZED (SELECT LoadId, EndedUtc, IsBaseline FROM Load WHERE Feed = 'graph-groups' AND Status = 'Complete'),
     gx AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N FROM Entra_Group GROUP BY _LoadId),
     mx AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N FROM Entra_GroupMember GROUP BY _LoadId)
SELECT lg.LoadId, lg.EndedUtc AS LoadedUtc, lg.IsBaseline, COALESCE(gx.N, 0) AS GroupRows, COALESCE(mx.N, 0) AS MemberRows
FROM lg LEFT JOIN gx ON gx.LoadId = lg.LoadId LEFT JOIN mx ON mx.LoadId = lg.LoadId;

-- The headline numbers of the data as it is now: one row. Each number equals the count of the view named in tests\Test-GroupReport.ps1:
--   Groups = rows of Group_Inventory; Microsoft365, Security, MailSecurity, Distribution, Dynamic by kind; Memberships = direct member rows;
--   Empty, Ownerless, SingleOwner, OwnersDisabled, GuestsInside, Unresolved, Hidden, DeepNesting, Circular, Abandoned, PublicWithGuests, New = groups with that flag;
--   GuestMemberships = rows of Group_Guest, Guests = rows of Group_GuestSummary; Owners = rows of Group_OwnerSummary;
--   ActionsHigh, ActionsMedium, ActionsLow = rows of Group_Action by priority.
-- Not collected is not zero (round 15): a column that counts what a feed read is NULL while that feed has no completed load (never attempted, failed, only running), never 0. 23 of the 28 columns rest on a feed that way; the feeds each column rests on were found by making each feed of the pack never attempted in turn (tests\Test-NeverAttempted.ps1).
DROP VIEW IF EXISTS Group_Counter;
CREATE VIEW Group_Counter AS
WITH cm AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN Feed = 'graph-group-owners' THEN Collected = 'none' END), 1) AS F1, COALESCE(MAX(CASE WHEN Feed = 'graph-groups' THEN Collected = 'none' END), 1) AS F2, COALESCE(MAX(CASE WHEN Feed = 'graph-users' THEN Collected = 'none' END), 1) AS F3 FROM Mgg_PackFreshness WHERE Pack = 'groups' AND Feed IS NOT NULL),
     cb AS MATERIALIZED (
WITH f AS MATERIALIZED (SELECT * FROM Group_Flag),
     a AS MATERIALIZED (SELECT Priority FROM Group_Action),
     o AS MATERIALIZED (SELECT x.Priority FROM Group_ActionAll x WHERE x.Rule IN (SELECT Rule FROM Group_Rule WHERE Mode = 'Observe')),
     fs AS MATERIALIZED (
         SELECT COUNT(*) AS Groups, COALESCE(SUM(Kind = 'Microsoft 365'), 0) AS M365, COALESCE(SUM(Kind = 'Security'), 0) AS Sec, COALESCE(SUM(Kind = 'Mail-enabled security'), 0) AS MailSec,
                COALESCE(SUM(Kind = 'Distribution'), 0) AS Dist, COALESCE(SUM(IsDynamic), 0) AS Dyn, COALESCE(SUM(Members), 0) AS Memberships,
                COALESCE(SUM(Empty), 0) AS Empty, COALESCE(SUM(Ownerless), 0) AS Ownerless, COALESCE(SUM(SingleOwner), 0) AS SingleOwner, COALESCE(SUM(OwnersDisabled), 0) AS OwnersDisabled,
                COALESCE(SUM(GuestsInside), 0) AS GuestsInside, COALESCE(SUM(Unresolved), 0) AS Unresolved, COALESCE(SUM(Hidden), 0) AS Hidden, COALESCE(SUM(DeepNesting), 0) AS DeepNesting,
                COALESCE(SUM(Circular), 0) AS Circular, COALESCE(SUM(Abandoned), 0) AS Abandoned, COALESCE(SUM(PublicWithGuests), 0) AS PublicWithGuests, COALESCE(SUM(IsNew), 0) AS New
         FROM f)
SELECT fs.Groups, fs.M365 AS Microsoft365, fs.Sec AS Security, fs.MailSec AS MailSecurity, fs.Dist AS Distribution, fs.Dyn AS Dynamic, fs.Memberships,
       fs.Empty, fs.Ownerless, fs.SingleOwner, fs.OwnersDisabled, fs.GuestsInside, fs.Unresolved, fs.Hidden, fs.DeepNesting, fs.Circular, fs.Abandoned, fs.PublicWithGuests, fs.New,
       (SELECT COUNT(*) FROM Group_Guest) AS GuestMemberships, (SELECT COUNT(*) FROM Group_GuestSummary) AS Guests, (SELECT COUNT(*) FROM Group_OwnerSummary) AS Owners,
       COALESCE((SELECT SUM(Priority = 1) FROM a), 0) AS ActionsHigh, COALESCE((SELECT SUM(Priority = 2) FROM a), 0) AS ActionsMedium, COALESCE((SELECT SUM(Priority = 3) FROM a), 0) AS ActionsLow,
       COALESCE((SELECT SUM(Priority = 1) FROM o), 0) AS ObservedHigh, COALESCE((SELECT SUM(Priority = 2) FROM o), 0) AS ObservedMedium, COALESCE((SELECT SUM(Priority = 3) FROM o), 0) AS ObservedLow
FROM fs
)
SELECT CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."Groups" END AS "Groups",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."Microsoft365" END AS "Microsoft365",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."Security" END AS "Security",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."MailSecurity" END AS "MailSecurity",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."Distribution" END AS "Distribution",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."Dynamic" END AS "Dynamic",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."Memberships" END AS "Memberships",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."Empty" END AS "Empty",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 THEN NULL ELSE cb."Ownerless" END AS "Ownerless",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 THEN NULL ELSE cb."SingleOwner" END AS "SingleOwner",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 THEN NULL ELSE cb."OwnersDisabled" END AS "OwnersDisabled",
       CASE WHEN cm.F2 = 1 OR cm.F3 = 1 THEN NULL ELSE cb."GuestsInside" END AS "GuestsInside",
       CASE WHEN cm.F2 = 1 OR cm.F3 = 1 THEN NULL ELSE cb."Unresolved" END AS "Unresolved",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."Hidden" END AS "Hidden",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."DeepNesting" END AS "DeepNesting",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."Circular" END AS "Circular",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 THEN NULL ELSE cb."Abandoned" END AS "Abandoned",
       CASE WHEN cm.F2 = 1 OR cm.F3 = 1 THEN NULL ELSE cb."PublicWithGuests" END AS "PublicWithGuests",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."New" END AS "New",
       CASE WHEN cm.F2 = 1 OR cm.F3 = 1 THEN NULL ELSE cb."GuestMemberships" END AS "GuestMemberships",
       CASE WHEN cm.F2 = 1 OR cm.F3 = 1 THEN NULL ELSE cb."Guests" END AS "Guests",
       CASE WHEN cm.F1 = 1 THEN NULL ELSE cb."Owners" END AS "Owners",
       cb."ActionsHigh" AS "ActionsHigh",
       cb."ActionsMedium" AS "ActionsMedium",
       cb."ActionsLow" AS "ActionsLow",
       CASE WHEN cm.F2 = 1 OR cm.F3 = 1 THEN NULL ELSE cb."ObservedHigh" END AS "ObservedHigh",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 THEN NULL ELSE cb."ObservedMedium" END AS "ObservedMedium",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 THEN NULL ELSE cb."ObservedLow" END AS "ObservedLow"
FROM cb CROSS JOIN cm;

-- The settings of the entity dimension (docs\entity-dimension.md) as this pack reads them, one row, from the setup table Setup_EntitySetting (Name, Value).
-- An empty, missing or not understood value means the default. Names and values are not case sensitive; if a name is in the table twice the first row counts.
--   UserEntityAttribute  the user attribute that names a person's entity: Department, CompanyName, JobTitle, OfficeLocation, City, Country, UsageLocation, EmployeeType, ExtensionAttribute1, ExtensionAttribute2, ExtensionAttribute3, ExtensionAttribute4, ExtensionAttribute5, ExtensionAttribute6, ExtensionAttribute7, ExtensionAttribute8, ExtensionAttribute9, ExtensionAttribute10, ExtensionAttribute11, ExtensionAttribute12, ExtensionAttribute13, ExtensionAttribute14, ExtensionAttribute15. Default Department.
--                        Any other text is ignored (UserEntityAttributeValid = 0) and the default is used.
--   UserEntityByDomain   1 = a person with no mapped attribute value is looked up by the domain of the mail address (Setup_EntityMap, Kind Domain). Default 0.
--   GroupEntityAttribute the group attribute that names a group's own entity (Setup_EntityMap, Kind GroupAttribute): Description, Visibility, Mail or MailNickname, the
--                        columns the groups feed lands. Default empty: the step is skipped. Any other text is ignored (GroupEntityAttributeValid = 0).
--   MajorityMode         Majority (the winner needs MORE than MajorityMinShare percent of the counted members) or Plurality (the highest count wins when it reaches
--                        MajorityMinShare percent). Default Majority.
--   MajorityMinShare     percent, 0 to 100. Default 50 for Majority, 0 for Plurality.
--   MajorityMinMembers   below this many counted people the majority rule does not apply. Default 3.
--   OwnerWeight          what an owner counts for (a whole number, owners that are also members included). 0 = owners are ignored. Default 1.
--   CountGuests          1 = guests vote (by their mail domain). Default 0.   CountDisabled  1 = people with a disabled account vote. Default 1.
--   CountNestedGroupMembers  1 = the users in nested groups vote too (weight 1). Default 0: only direct user members.
--   NameWins             1 = a NamePrefix match beats the majority. Default 0: the name is used only when the majority gives no answer.
DROP VIEW IF EXISTS Group_EntitySetting;
CREATE VIEW Group_EntitySetting AS
WITH r AS (SELECT (SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'groupentityattribute' ORDER BY rowid LIMIT 1) AS GAttr, (SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'majoritymode' ORDER BY rowid LIMIT 1) AS ModeRaw, (SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'majorityminshare' ORDER BY rowid LIMIT 1) AS ShareRaw, (SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'majorityminmembers' ORDER BY rowid LIMIT 1) AS MinMRaw, (SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'ownerweight' ORDER BY rowid LIMIT 1) AS OwRaw),
     m AS (SELECT r.*, CASE lower(ModeRaw) WHEN 'plurality' THEN 'Plurality' ELSE 'Majority' END AS Mode FROM r)
SELECT
    COALESCE(CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentityattribute' ORDER BY rowid LIMIT 1)) WHEN 'department' THEN 'Department' WHEN 'companyname' THEN 'CompanyName' WHEN 'jobtitle' THEN 'JobTitle' WHEN 'officelocation' THEN 'OfficeLocation' WHEN 'city' THEN 'City' WHEN 'country' THEN 'Country' WHEN 'usagelocation' THEN 'UsageLocation' WHEN 'employeetype' THEN 'EmployeeType' WHEN 'extensionattribute1' THEN 'ExtensionAttribute1' WHEN 'extensionattribute2' THEN 'ExtensionAttribute2' WHEN 'extensionattribute3' THEN 'ExtensionAttribute3' WHEN 'extensionattribute4' THEN 'ExtensionAttribute4' WHEN 'extensionattribute5' THEN 'ExtensionAttribute5' WHEN 'extensionattribute6' THEN 'ExtensionAttribute6' WHEN 'extensionattribute7' THEN 'ExtensionAttribute7' WHEN 'extensionattribute8' THEN 'ExtensionAttribute8' WHEN 'extensionattribute9' THEN 'ExtensionAttribute9' WHEN 'extensionattribute10' THEN 'ExtensionAttribute10' WHEN 'extensionattribute11' THEN 'ExtensionAttribute11' WHEN 'extensionattribute12' THEN 'ExtensionAttribute12' WHEN 'extensionattribute13' THEN 'ExtensionAttribute13' WHEN 'extensionattribute14' THEN 'ExtensionAttribute14' WHEN 'extensionattribute15' THEN 'ExtensionAttribute15' END, 'Department') AS UserEntityAttribute,
    CASE WHEN COALESCE((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentityattribute' ORDER BY rowid LIMIT 1), '') = '' OR CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentityattribute' ORDER BY rowid LIMIT 1)) WHEN 'department' THEN 'Department' WHEN 'companyname' THEN 'CompanyName' WHEN 'jobtitle' THEN 'JobTitle' WHEN 'officelocation' THEN 'OfficeLocation' WHEN 'city' THEN 'City' WHEN 'country' THEN 'Country' WHEN 'usagelocation' THEN 'UsageLocation' WHEN 'employeetype' THEN 'EmployeeType' WHEN 'extensionattribute1' THEN 'ExtensionAttribute1' WHEN 'extensionattribute2' THEN 'ExtensionAttribute2' WHEN 'extensionattribute3' THEN 'ExtensionAttribute3' WHEN 'extensionattribute4' THEN 'ExtensionAttribute4' WHEN 'extensionattribute5' THEN 'ExtensionAttribute5' WHEN 'extensionattribute6' THEN 'ExtensionAttribute6' WHEN 'extensionattribute7' THEN 'ExtensionAttribute7' WHEN 'extensionattribute8' THEN 'ExtensionAttribute8' WHEN 'extensionattribute9' THEN 'ExtensionAttribute9' WHEN 'extensionattribute10' THEN 'ExtensionAttribute10' WHEN 'extensionattribute11' THEN 'ExtensionAttribute11' WHEN 'extensionattribute12' THEN 'ExtensionAttribute12' WHEN 'extensionattribute13' THEN 'ExtensionAttribute13' WHEN 'extensionattribute14' THEN 'ExtensionAttribute14' WHEN 'extensionattribute15' THEN 'ExtensionAttribute15' END IS NOT NULL THEN 1 ELSE 0 END AS UserEntityAttributeValid,
    CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentitybydomain' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 0 END AS UserEntityByDomain,
    CASE lower(GAttr) WHEN 'description' THEN 'Description' WHEN 'visibility' THEN 'Visibility' WHEN 'mail' THEN 'Mail' WHEN 'mailnickname' THEN 'MailNickname' END AS GroupEntityAttribute,
    CASE WHEN COALESCE(GAttr, '') = '' OR CASE lower(GAttr) WHEN 'description' THEN 'Description' WHEN 'visibility' THEN 'Visibility' WHEN 'mail' THEN 'Mail' WHEN 'mailnickname' THEN 'MailNickname' END IS NOT NULL THEN 1 ELSE 0 END AS GroupEntityAttributeValid,
    Mode AS MajorityMode,
    CASE WHEN ShareRaw GLOB '[0-9]*' AND ShareRaw NOT GLOB '*[^0-9.]*' AND length(ShareRaw) - length(replace(ShareRaw, '.', '')) <= 1 THEN MIN(100.0, CAST(ShareRaw AS REAL))
         WHEN Mode = 'Plurality' THEN 0.0 ELSE 50.0 END AS MajorityMinShare,
    CASE WHEN MinMRaw GLOB '[0-9]*' AND MinMRaw NOT GLOB '*[^0-9]*' AND length(MinMRaw) < 9 THEN CAST(MinMRaw AS INTEGER) ELSE 3 END AS MajorityMinMembers,
    CASE WHEN OwRaw GLOB '[0-9]*' AND OwRaw NOT GLOB '*[^0-9]*' AND length(OwRaw) < 6 THEN CAST(OwRaw AS INTEGER) ELSE 1 END AS OwnerWeight,
    CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'countguests' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 0 END AS CountGuests, CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'countdisabled' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 1 END AS CountDisabled, CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'countnestedgroupmembers' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 0 END AS CountNestedGroupMembers, CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'namewins' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 0 END AS NameWins
FROM m;

-- The entity of every directory user, as the people view of the identity pack works it out (Identity_ObjectEntity, same rules, same settings; tests\Test-Entity.ps1
-- compares the two): the groups pack carries its own copy so that it works when the identity pack is not installed. Resolved users only vote (Rank 1 or 2).
DROP VIEW IF EXISTS Group_UserEntity;
CREATE VIEW Group_UserEntity AS
WITH st AS MATERIALIZED (SELECT UserEntityAttribute AS Attr, UserEntityByDomain AS ByDomain FROM Group_EntitySetting),
     se AS MATERIALIZED (SELECT lower(trim(Entity)) AS K, MIN(trim(Entity)) AS Entity, MIN(NULLIF(trim(EntityGroup), '')) AS EntityGroup FROM Setup_Entity
                         WHERE NULLIF(trim(Entity), '') IS NOT NULL GROUP BY lower(trim(Entity))),
     am AS MATERIALIZED (SELECT lower(trim(Value)) AS K, MIN(trim(Entity)) AS Entity FROM Setup_EntityMap
                         WHERE lower(trim(Kind)) = 'userattribute' AND NULLIF(trim(Value), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL GROUP BY lower(trim(Value))),
     dm AS MATERIALIZED (SELECT lower(trim(Value)) AS K, MIN(trim(Entity)) AS Entity FROM Setup_EntityMap
                         WHERE lower(trim(Kind)) = 'domain' AND NULLIF(trim(Value), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL GROUP BY lower(trim(Value))),
     ex AS MATERIALIZED (SELECT K, Entity, DecidedBy, DecidedOn, Note FROM
                           (SELECT lower(trim(ObjectKey)) AS K, trim(Entity) AS Entity, NULLIF(trim(DecidedBy), '') AS DecidedBy, NULLIF(trim(DecidedOn), '') AS DecidedOn, NULLIF(trim(Note), '') AS Note,
                                   ROW_NUMBER() OVER (PARTITION BY lower(trim(ObjectKey)) ORDER BY COALESCE(trim(DecidedOn), '') DESC, rowid DESC) AS rn
                            FROM Setup_EntityException
                            WHERE lower(trim(ObjectType)) = 'user' AND NULLIF(trim(ObjectKey), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL) WHERE rn = 1),
     u AS (SELECT lower(u.Id) AS K, lower(trim(u.UserPrincipalName)) AS Upn, u.DisplayName,
                  CASE WHEN lower(COALESCE(trim(u.UserType), '')) = 'guest' THEN 1 ELSE 0 END AS IsGuest,
                  CASE WHEN lower(CAST(u.AccountEnabled AS TEXT)) IN ('0', 'false') THEN 0 ELSE 1 END AS Enabled,
                  NULLIF(trim(CASE st.Attr WHEN 'Department' THEN u.Department WHEN 'CompanyName' THEN u.CompanyName WHEN 'JobTitle' THEN u.JobTitle WHEN 'OfficeLocation' THEN u.OfficeLocation WHEN 'City' THEN u.City WHEN 'Country' THEN u.Country WHEN 'UsageLocation' THEN u.UsageLocation WHEN 'EmployeeType' THEN u.EmployeeType WHEN 'ExtensionAttribute1' THEN u.ExtensionAttribute1 WHEN 'ExtensionAttribute2' THEN u.ExtensionAttribute2 WHEN 'ExtensionAttribute3' THEN u.ExtensionAttribute3 WHEN 'ExtensionAttribute4' THEN u.ExtensionAttribute4 WHEN 'ExtensionAttribute5' THEN u.ExtensionAttribute5 WHEN 'ExtensionAttribute6' THEN u.ExtensionAttribute6 WHEN 'ExtensionAttribute7' THEN u.ExtensionAttribute7 WHEN 'ExtensionAttribute8' THEN u.ExtensionAttribute8 WHEN 'ExtensionAttribute9' THEN u.ExtensionAttribute9 WHEN 'ExtensionAttribute10' THEN u.ExtensionAttribute10 WHEN 'ExtensionAttribute11' THEN u.ExtensionAttribute11 WHEN 'ExtensionAttribute12' THEN u.ExtensionAttribute12 WHEN 'ExtensionAttribute13' THEN u.ExtensionAttribute13 WHEN 'ExtensionAttribute14' THEN u.ExtensionAttribute14 WHEN 'ExtensionAttribute15' THEN u.ExtensionAttribute15 END), '') AS AttrValue,
                  NULLIF(lower(trim(CASE WHEN instr(COALESCE(NULLIF(trim(u.Mail), ''), CASE WHEN lower(COALESCE(trim(u.UserType), '')) = 'guest' THEN '' ELSE u.UserPrincipalName END), '@') > 0
                                         THEN substr(COALESCE(NULLIF(trim(u.Mail), ''), u.UserPrincipalName), instr(COALESCE(NULLIF(trim(u.Mail), ''), u.UserPrincipalName), '@') + 1) END)), '') AS Dom,
                  st.Attr, st.ByDomain
           FROM Entra_User_Current u CROSS JOIN st WHERE u.Id IS NOT NULL),
     a AS (SELECT u.*, COALESCE(x1.K, x2.K) AS ExK, COALESCE(x1.Entity, x2.Entity) AS ExEntity, COALESCE(x1.DecidedBy, x2.DecidedBy) AS ExBy, COALESCE(x1.DecidedOn, x2.DecidedOn) AS ExOn,
                  COALESCE(x1.Note, x2.Note) AS ExNote,
                  CASE WHEN u.IsGuest = 0 THEN am.Entity END AS AttrEntity,
                  CASE WHEN u.IsGuest = 1 OR u.ByDomain = 1 THEN dm.Entity END AS DomEntity,
                  CASE WHEN u.IsGuest = 0 THEN u.AttrValue END AS AttrUsed,
                  CASE WHEN u.IsGuest = 1 OR u.ByDomain = 1 THEN u.Dom END AS DomUsed
           FROM u
           LEFT JOIN ex x1 ON x1.K = u.K
           LEFT JOIN ex x2 ON x2.K = u.Upn AND x1.K IS NULL
           LEFT JOIN am ON am.K = lower(u.AttrValue)
           LEFT JOIN dm ON dm.K = u.Dom),
     r AS (SELECT a.*, COALESCE(a.ExEntity, a.AttrEntity, a.DomEntity) AS Raw,
                  CASE WHEN a.ExEntity IS NOT NULL THEN 1 WHEN a.AttrEntity IS NOT NULL OR a.DomEntity IS NOT NULL THEN 2 WHEN a.AttrUsed IS NOT NULL OR a.DomUsed IS NOT NULL THEN 6 ELSE 7 END AS Rank
           FROM a)
SELECT r.K AS UserKey, r.IsGuest, r.Enabled, CASE WHEN r.Rank <= 2 THEN COALESCE(se.Entity, r.Raw) END AS Entity, r.Rank
FROM r LEFT JOIN se ON se.K = lower(trim(r.Raw));

-- Which entity (organisational unit) each group belongs to, and how we know (docs\entity-dimension.md). One row per group. Read by Mgg_ObjectEntity.
-- The order of the steps (the first that answers wins; NameWins = 1 moves the name step in front of the members):
--   1 an exception (Setup_EntityException, ObjectType Group, ObjectKey the group id)                    Confidence '1 Set explicitly'
--   2 the group's own attribute (setting GroupEntityAttribute, Setup_EntityMap Kind GroupAttribute)       '2 Own attribute'   (skipped when the setting is empty)
--   4 the members: the entities of the direct user members (and owners, see OwnerWeight)                  '4 By majority'
--   5 the name: the longest NamePrefix (Setup_EntityMap) that the display name or the alias starts with   '5 By name'
--   6 a source value exists (the own attribute) and the map does not know it; Detail is the value          '6 Unmapped'
--   7 nothing answers; Detail says why (a tie, too few members, nobody with an entity)                    '7 Unknown'
-- Who votes: direct user members, plus the owners (a person who is both counts once, with OwnerWeight; 0 = ignored), plus the users of nested groups when
-- CountNestedGroupMembers = 1; guests only when CountGuests = 1, disabled accounts unless CountDisabled = 0. A person whose own entity is Unmapped or Unknown, or who is
-- not in the directory users, does not vote; how many there are is in Detail ('2 not counted'). People left out by a setting are not in that number.
-- Detail of a majority: 'Finance 7 of 10 counted (70%), 2 not counted'. With OwnerWeight other than 1 the numbers are weighted. An exact tie at the top is never
-- decided by the members: Detail says 'tie between X and Y' and the next step is tried. MajorityMinMembers counts people, not weight.
DROP VIEW IF EXISTS Group_ObjectEntity;
CREATE VIEW Group_ObjectEntity AS
WITH RECURSIVE st AS MATERIALIZED (SELECT * FROM Group_EntitySetting),
     se AS MATERIALIZED (SELECT lower(trim(Entity)) AS K, MIN(trim(Entity)) AS Entity, MIN(NULLIF(trim(EntityGroup), '')) AS EntityGroup FROM Setup_Entity
                         WHERE NULLIF(trim(Entity), '') IS NOT NULL GROUP BY lower(trim(Entity))),
     gm AS MATERIALIZED (SELECT lower(trim(Value)) AS K, MIN(trim(Entity)) AS Entity FROM Setup_EntityMap
                         WHERE lower(trim(Kind)) = 'groupattribute' AND NULLIF(trim(Value), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL GROUP BY lower(trim(Value))),
     pm AS MATERIALIZED (SELECT lower(trim(Value)) AS P, MIN(trim(Entity)) AS Entity FROM Setup_EntityMap
                         WHERE lower(trim(Kind)) = 'nameprefix' AND NULLIF(trim(Value), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL GROUP BY lower(trim(Value))),
     ex AS MATERIALIZED (SELECT K, Entity, DecidedBy, DecidedOn, Note FROM
                           (SELECT lower(trim(ObjectKey)) AS K, trim(Entity) AS Entity, NULLIF(trim(DecidedBy), '') AS DecidedBy, NULLIF(trim(DecidedOn), '') AS DecidedOn, NULLIF(trim(Note), '') AS Note,
                                   ROW_NUMBER() OVER (PARTITION BY lower(trim(ObjectKey)) ORDER BY COALESCE(trim(DecidedOn), '') DESC, rowid DESC) AS rn
                            FROM Setup_EntityException
                            WHERE lower(trim(ObjectType)) = 'group' AND NULLIF(trim(ObjectKey), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL) WHERE rn = 1),
     g AS (SELECT lower(g.id) AS K, g.displayName AS Name, lower(g.displayName) AS LName, lower(g.mailNickname) AS LAlias,
                  NULLIF(trim(CASE st.GroupEntityAttribute WHEN 'Description' THEN g.Description WHEN 'Visibility' THEN g.Visibility WHEN 'Mail' THEN g.Mail WHEN 'MailNickname' THEN g.MailNickname END), '') AS AttrValue
           FROM Entra_Group_Current g CROSS JOIN st WHERE g.id IS NOT NULL),
     nm AS MATERIALIZED (SELECT K, Prefix, Entity FROM
                           (SELECT c.K, c.Prefix, c.Entity, ROW_NUMBER() OVER (PARTITION BY c.K ORDER BY length(c.Prefix) DESC, lower(c.Entity)) AS rn
                            FROM (SELECT g.K, pm.P AS Prefix, pm.Entity FROM g JOIN pm ON substr(g.LName, 1, length(pm.P)) = pm.P
                                  UNION SELECT g.K, pm.P, pm.Entity FROM g JOIN pm ON substr(g.LAlias, 1, length(pm.P)) = pm.P) c) WHERE rn = 1),
     ue AS MATERIALIZED (SELECT UserKey, IsGuest, Enabled, Entity FROM Group_UserEntity),
     ls AS MATERIALIZED (SELECT GroupKey, MemberKey, MemberType FROM Group_LinkScan WHERE MemberType IN ('User', 'Group')),
     reach(Root, Node) AS (SELECT GroupKey, MemberKey FROM ls WHERE MemberType = 'Group' AND (SELECT CountNestedGroupMembers FROM st) = 1
                           UNION SELECT reach.Root, ls.MemberKey FROM reach JOIN ls ON ls.GroupKey = reach.Node AND ls.MemberType = 'Group'),
     ow AS MATERIALIZED (SELECT DISTINCT lower(GroupId) AS G, lower(OwnerId) AS P FROM Entra_GroupOwner_Current
                         WHERE GroupId IS NOT NULL AND OwnerId IS NOT NULL AND lower(OwnerType) = 'user'),
     pp AS MATERIALIZED (SELECT GroupKey AS G, MemberKey AS P FROM ls WHERE MemberType = 'User'
                         UNION SELECT reach.Root, ls.MemberKey FROM reach JOIN ls ON ls.GroupKey = reach.Node AND ls.MemberType = 'User'
                         UNION SELECT G, P FROM ow),
     pw AS MATERIALIZED (SELECT pp.G, pp.P, CASE WHEN ow.P IS NOT NULL THEN (SELECT OwnerWeight FROM st) ELSE 1 END AS W FROM pp LEFT JOIN ow ON ow.G = pp.G AND ow.P = pp.P),
     v AS MATERIALIZED (SELECT pw.G, pw.W, ue.Entity AS Entity, ue.UserKey AS Known
                        FROM pw LEFT JOIN ue ON ue.UserKey = pw.P
                        WHERE pw.W > 0 AND (ue.UserKey IS NULL
                              OR ((ue.IsGuest = 0 OR (SELECT CountGuests FROM st) = 1) AND (ue.Enabled = 1 OR (SELECT CountDisabled FROM st) = 1)))),
     vt AS MATERIALIZED (SELECT G, MIN(Entity) AS E, SUM(W) AS Wt, COUNT(*) AS Persons FROM v WHERE Entity IS NOT NULL GROUP BY G, lower(Entity)),
     nc AS MATERIALIZED (SELECT G, COUNT(*) AS N FROM v WHERE Entity IS NULL GROUP BY G),
     rk AS MATERIALIZED (SELECT G, E, Wt, Persons, ROW_NUMBER() OVER (PARTITION BY G ORDER BY Wt DESC, lower(E)) AS rn, MAX(Wt) OVER (PARTITION BY G) AS Mx FROM vt),
     tp AS MATERIALIZED (SELECT a.G, a.E AS E1, a.Wt AS Wt1, b.E AS E2,
                                (SELECT SUM(Wt) FROM vt WHERE vt.G = a.G) AS W, (SELECT SUM(Persons) FROM vt WHERE vt.G = a.G) AS P,
                                (SELECT COUNT(*) FROM rk x WHERE x.G = a.G AND x.Wt = x.Mx) AS NTop
                         FROM rk a LEFT JOIN rk b ON b.G = a.G AND b.rn = 2 WHERE a.rn = 1),
     mj AS (SELECT t.G, COALESCE(n.N, 0) AS NC, t.P, t.W, t.E1, t.Wt1, t.NTop,
                   CASE WHEN t.P < (SELECT MajorityMinMembers FROM st) THEN 'only ' || t.P || ' counted, minimum ' || (SELECT MajorityMinMembers FROM st)
                        WHEN t.NTop > 1 THEN 'tie between ' || t.E1 || ' and ' || t.E2 || CASE WHEN t.NTop > 2 THEN ' and ' || (t.NTop - 2) || ' more' ELSE '' END
                        WHEN (SELECT MajorityMode FROM st) = 'Majority' AND 100.0 * t.Wt1 / t.W > (SELECT MajorityMinShare FROM st) THEN NULL
                        WHEN (SELECT MajorityMode FROM st) = 'Plurality' AND 100.0 * t.Wt1 / t.W >= (SELECT MajorityMinShare FROM st) THEN NULL
                        ELSE 'no ' || lower((SELECT MajorityMode FROM st)) || ': ' || t.E1 || ' ' || t.Wt1 || ' of ' || t.W || ' counted (' || CAST(ROUND(100.0 * t.Wt1 / t.W) AS INTEGER) || '%)' END AS Why
            FROM tp t LEFT JOIN nc n ON n.G = t.G),
     r AS (SELECT g.K, g.Name, g.AttrValue, ex.Entity AS ExE, ex.DecidedBy, ex.DecidedOn, ex.Note, gm.Entity AS AtE, nm.Entity AS NmE, nm.Prefix,
                  CASE WHEN mj.Why IS NULL THEN mj.E1 END AS MjE, mj.Why, mj.E1, mj.Wt1, mj.W, mj.NC,
                  COALESCE(nc2.N, 0) AS NcOnly, st.GroupEntityAttribute AS Attr, st.NameWins
           FROM g CROSS JOIN st
           LEFT JOIN ex ON ex.K = g.K
           LEFT JOIN gm ON gm.K = lower(g.AttrValue)
           LEFT JOIN nm ON nm.K = g.K
           LEFT JOIN mj ON mj.G = g.K
           LEFT JOIN nc nc2 ON nc2.G = g.K),
     f AS (SELECT r.*, COALESCE(r.ExE, r.AtE, CASE WHEN r.NameWins = 1 THEN COALESCE(r.NmE, r.MjE) ELSE COALESCE(r.MjE, r.NmE) END) AS Raw,
                  CASE WHEN r.ExE IS NOT NULL THEN 1 WHEN r.AtE IS NOT NULL THEN 2
                       WHEN r.NameWins = 1 AND r.NmE IS NOT NULL THEN 5 WHEN r.MjE IS NOT NULL THEN 4 WHEN r.NmE IS NOT NULL THEN 5
                       WHEN r.AttrValue IS NOT NULL THEN 6 ELSE 7 END AS Rank
           FROM r)
SELECT 'groups' AS Pack, 'Group' AS ObjectType, f.K AS ObjectKey, f.Name AS ObjectName,
       CASE WHEN f.Rank <= 5 THEN COALESCE(se.Entity, f.Raw) END AS Entity,
       CASE WHEN f.Rank <= 5 THEN se.EntityGroup END AS EntityGroup,
       CASE f.Rank WHEN 1 THEN '1 Set explicitly' WHEN 2 THEN '2 Own attribute' WHEN 4 THEN '4 By majority' WHEN 5 THEN '5 By name' WHEN 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS Confidence,
       CASE f.Rank WHEN 1 THEN 'Setup_EntityException' WHEN 2 THEN 'Group attribute ' || f.Attr WHEN 4 THEN 'Members' WHEN 5 THEN 'Name prefix'
                   WHEN 6 THEN 'Group attribute ' || f.Attr ELSE 'No source value' END AS Source,
       CASE f.Rank
            WHEN 1 THEN 'decided' || COALESCE(' by ' || f.DecidedBy, '') || COALESCE(' on ' || f.DecidedOn, '') || COALESCE(': ' || f.Note, '')
            WHEN 2 THEN f.Attr || ' = ' || f.AttrValue
            WHEN 4 THEN f.E1 || ' ' || f.Wt1 || ' of ' || f.W || ' counted (' || CAST(ROUND(100.0 * f.Wt1 / f.W) AS INTEGER) || '%)' || CASE WHEN f.NC > 0 THEN ', ' || f.NC || ' not counted' ELSE '' END
            WHEN 5 THEN 'name starts with ' || f.Prefix || CASE WHEN f.Why IS NOT NULL THEN '; members: ' || f.Why || CASE WHEN f.NC > 0 THEN ', ' || f.NC || ' not counted' ELSE '' END ELSE '' END
            WHEN 6 THEN f.AttrValue
            ELSE COALESCE(f.Why || CASE WHEN f.NC > 0 THEN ', ' || f.NC || ' not counted' ELSE '' END,
                          CASE WHEN f.NcOnly > 0 THEN 'no member with an entity, ' || f.NcOnly || ' not counted' ELSE 'no members to count and no name match' END) END AS Detail,
       CASE WHEN f.Rank <= 5 THEN COALESCE(se.EntityGroup, '(no group)') WHEN f.Rank = 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS EntityGroupLabel,
       CASE WHEN f.Rank <= 5 THEN COALESCE(se.Entity, f.Raw) WHEN f.Rank = 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS EntityLabel
FROM f LEFT JOIN se ON se.K = lower(trim(f.Raw));

-- ===== The open list and the findings loop (docs\reports.md, "The findings loop") =====
-- Group_Action is the contract view: the findings that need doing now. Group_ActionAll (above) is every finding of the rules that are evaluated, a rule in observe mode
-- included (Mode 'Observe' in Group_Rule: the value observe in the Enabled column of Setup_GroupRule). This view leaves the observed rules out; the engine reads
-- Group_ActionAll for the history of findings, Mgg_FindingState. The eight columns are the contract's and do not change.
-- It also leaves out the findings an active exception accepts (the same test as the engine's Mgg_Action): Group_Status, Group_Counter and the home page count what this view lists.
DROP VIEW IF EXISTS Group_Action;
CREATE VIEW Group_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo, rt.Title AS RuleTitle
FROM Group_ActionAll AS a
LEFT JOIN Group_Rule AS rt ON rt.Rule = a.Rule
WHERE COALESCE(rt.Mode, '') <> 'Observe'
  -- a finding that an active exception accepts (Setup_Exception, docs\reports.md) is not a finding to do: the list, the count of the pack and the open list of the engine (Mgg_Action, the home page) say the same (round 16, asks 49 and 66)
  AND NOT EXISTS (SELECT 1 FROM Mgg_ExceptionActive AS e WHERE e.Pack = a.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = a.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = a.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND a.ObjectName LIKE e.LikePattern ESCAPE '\')));

-- ===== Status, verdict and pack status (the trio every pack carries: docs\reports.md, "Status and verdict views") =====

-- One row: how current the data behind the groups pack is and whether the customer setup it reads is filled, in the shape of Licence_PackStatus (no money). From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness: the time that counts for "data as of" is the END of the newest complete load (Feed_DataFreshness.LastCompleteEndedUtc).
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc, FeedCount, FeedsNotFresh, FeedsNeverCompleted, DataAsOfSentence   as in Licence_PackStatus (a feed that never completed is counted, named, and never read as fresh)
--   SetupCount, SetupFilled, HasSetup, SetupNote   the customer setup tables this pack reads that the customer is expected to fill: how many, how many hold a row, 1 when at least one does, and the sentence ('Not set up: ...' names the empty ones; 'No customer setup is needed for this pack.' without any)
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS Group_PackStatus;
CREATE VIEW Group_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'groups' AND p.Feed IS NOT NULL),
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
-- One row per topic of the groups pack in the house shape of Licence_Status: Pack, Topic, Title, Sentence (ready to show), State ('good', 'warn', 'crit' or 'neutral'), Figure (the number the sentence is about; NULL when none), Unit, Ord, Note.
-- Every topic tests the feed or feeds ITS figure comes from, in this order: collected? then set up? then judge. A topic that cannot be judged (not collected, not set up, not comparable yet) is 'neutral' with Figure and Unit both NULL and the reason in the Sentence: never 0, never 'good'.
-- A topic that is only partly collected may keep its Figure when its Sentence says what the figure covers and what is missing; its Note is then 'partial' and its State is never 'good'. Unit is NULL whenever Figure is NULL.
-- Topics, in Ord order: overview, actions, ownership, membership, guests, nesting, unresolved, use, lifecycle, entities, changes, indicators, data-age.
-- Counts come from the kept counter and action views of the pack; the data age and the setup sentence from Group_PackStatus (read once). Whole-tenant figures; no filter context exists in a view.
-- A signal is a thing to look at, not proof; no topic names the person who did something.
DROP VIEW IF EXISTS Group_Status;
CREATE VIEW Group_Status AS
WITH c AS MATERIALIZED (SELECT * FROM Group_Counter),
     ac AS MATERIALIZED (SELECT COUNT(*) AS AcN, COALESCE(SUM(CASE WHEN Priority = 1 THEN 1 ELSE 0 END), 0) AS AcP FROM Group_Action),
     ps AS MATERIALIZED (SELECT FeedCount AS PsN, FeedsNotFresh AS PsK, OldestCompleteUtc AS PsO, FeedsNeverCompleted AS PsV, SetupCount AS PsSc, SetupFilled AS PsSf, SetupNote AS PsSn FROM Group_PackStatus),
     pk AS MATERIALIZED (SELECT Feed, Tables, Collected FROM Mgg_PackFreshness WHERE Pack = 'groups' AND Feed IS NOT NULL),
     cl AS MATERIALIZED (SELECT ',' || COALESCE(group_concat(Tables, ','), '') || ',' AS L FROM (SELECT p.Tables AS Tables FROM pk p WHERE p.Collected = 'complete')),
     fl AS MATERIALIZED (SELECT (instr(L, ',entra_group,') > 0) AS HasGrp, (instr(L, ',entra_groupmember,') > 0) AS HasMem, (instr(L, ',entra_groupowner,') > 0) AS HasOwn, (instr(L, ',entra_user,') > 0) AS HasUser FROM cl),
     lb AS MATERIALIZED (SELECT d.Feed AS Feed, d.N AS N, l.IsBaseline AS B FROM (SELECT Feed, COUNT(*) AS N, MAX(LoadId) AS Mx FROM "Load" WHERE Status = 'Complete' AND Feed = 'graph-groups' GROUP BY Feed) d JOIN "Load" l ON l.LoadId = d.Mx),
     ch AS MATERIALIZED (SELECT COALESCE(SUM(Feed = 'graph-groups' AND N >= 2 AND B = 0), 0) AS ChOk, (SELECT COUNT(*) FROM Group_Change) AS ChN FROM lb),
     gg AS MATERIALIZED (SELECT COUNT(*) AS GgN FROM Group_GuestSummary),
     gn AS MATERIALIZED (SELECT COUNT(*) AS GnN FROM Group_NestDepth),
     gu AS MATERIALIZED (SELECT COUNT(DISTINCT GroupKey) AS GuN FROM Group_UsedFor),
     un AS MATERIALIZED (SELECT COALESCE(group_concat(CASE WHEN Checked = 1 THEN Use END, ', ' ORDER BY Ord), 'none') AS UnC, COALESCE(group_concat(CASE WHEN Checked = 0 THEN Use END, ', ' ORDER BY Ord), 'none') AS UnN FROM Group_UsedForCheck),
     gl AS MATERIALIZED (SELECT COALESCE(SUM(Mode = 'On'), 0) AS GlOn, COALESCE(SUM(Mode = 'Observe'), 0) AS GlObs, COALESCE(SUM(Mode = 'Off'), 0) AS GlOff, COUNT(*) AS GlN FROM Group_Rule),
     en AS MATERIALIZED (SELECT COUNT(*) AS EnN, COALESCE(SUM(Entity IS NOT NULL), 0) AS EnP FROM Group_ObjectEntity),
     es AS MATERIALIZED (SELECT (SELECT COUNT(*) FROM Setup_Entity WHERE NULLIF(trim(Entity), '') IS NOT NULL) + (SELECT COUNT(*) FROM Setup_EntityMap WHERE NULLIF(trim(Entity), '') IS NOT NULL) + (SELECT COUNT(*) FROM Setup_EntityException WHERE NULLIF(trim(Entity), '') IS NOT NULL) AS EsN),
     x AS MATERIALIZED (SELECT * FROM c CROSS JOIN ac CROSS JOIN ps CROSS JOIN fl CROSS JOIN ch CROSS JOIN gg CROSS JOIN gn CROSS JOIN gu CROSS JOIN un CROSS JOIN gl CROSS JOIN en CROSS JOIN es),
     o AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12), (13)),
     s AS MATERIALIZED (SELECT 'groups' AS Pack,
       CASE o.column1
         WHEN 1 THEN 'overview'
         WHEN 2 THEN 'actions'
         WHEN 3 THEN 'ownership'
         WHEN 4 THEN 'membership'
         WHEN 5 THEN 'guests'
         WHEN 6 THEN 'nesting'
         WHEN 7 THEN 'unresolved'
         WHEN 8 THEN 'use'
         WHEN 9 THEN 'lifecycle'
         WHEN 10 THEN 'entities'
         WHEN 11 THEN 'changes'
         WHEN 12 THEN 'indicators'
         WHEN 13 THEN 'data-age'
       END AS Topic,
       CASE o.column1
         WHEN 1 THEN 'Groups'
         WHEN 2 THEN 'Open findings'
         WHEN 3 THEN 'Ownership'
         WHEN 4 THEN 'Membership'
         WHEN 5 THEN 'Guests in groups'
         WHEN 6 THEN 'Nested groups'
         WHEN 7 THEN 'Unknown members'
         WHEN 8 THEN 'Use of groups'
         WHEN 9 THEN 'New groups'
         WHEN 10 THEN 'Entities of groups'
         WHEN 11 THEN 'Changes'
         WHEN 12 THEN 'Rules'
         WHEN 13 THEN 'Data age'
       END AS Title,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasGrp THEN printf('%,d', Groups) || CASE WHEN Groups = 1 THEN ' group' ELSE ' groups' END || ': ' || printf('%,d', Microsoft365) || ' Microsoft 365, ' || printf('%,d', Security) || ' security, ' || printf('%,d', MailSecurity) || ' mail-enabled security, ' || printf('%,d', Distribution) || ' distribution' || CASE WHEN Groups - Microsoft365 - Security - MailSecurity - Distribution > 0 THEN ', ' || printf('%,d', Groups - Microsoft365 - Security - MailSecurity - Distribution) || ' other' ELSE '' END ELSE 'Groups not collected' END
         WHEN 2 THEN CASE WHEN HasGrp THEN printf('%,d', AcN) || CASE WHEN AcN = 1 THEN ' open finding' ELSE ' open findings' END || ', ' || printf('%,d', AcP) || ' priority 1' ELSE 'Open findings not collected (the group list is not collected)' END
         WHEN 3 THEN CASE WHEN HasGrp AND HasOwn THEN printf('%,d', Ownerless) || CASE WHEN Ownerless = 1 THEN ' group has' ELSE ' groups have' END || ' no owner, ' || printf('%,d', SingleOwner) || ' a single owner; ' || printf('%,d', OwnersDisabled) || ' with every owner disabled' ELSE 'Ownership of groups not collected (the group owners are not collected)' END
         WHEN 4 THEN CASE WHEN HasGrp AND HasMem THEN printf('%,d', Empty) || CASE WHEN Empty = 1 THEN ' group has' ELSE ' groups have' END || ' no members' ELSE 'Membership not collected (the memberships are not collected)' END
         WHEN 5 THEN CASE WHEN HasGrp AND HasMem AND HasUser THEN printf('%,d', GgN) || CASE WHEN GgN = 1 THEN ' guest is' ELSE ' guests are' END || ' a member of a group; ' || printf('%,d', PublicWithGuests) || CASE WHEN PublicWithGuests = 1 THEN ' public Microsoft 365 group has' ELSE ' public Microsoft 365 groups have' END || ' guests' ELSE 'Guests in groups not collected (the memberships or the user list are not collected)' END
         WHEN 6 THEN CASE WHEN HasGrp AND HasMem THEN printf('%,d', GnN) || CASE WHEN GnN = 1 THEN ' group is' ELSE ' groups are' END || ' nested in another; ' || printf('%,d', Circular) || CASE WHEN Circular = 1 THEN ' group contains' ELSE ' groups contain' END || ' each other' ELSE 'Nested groups not collected (the memberships are not collected)' END
         WHEN 7 THEN CASE WHEN HasGrp AND HasMem AND HasUser THEN printf('%,d', Unresolved) || CASE WHEN Unresolved = 1 THEN ' group has' ELSE ' groups have' END || ' members the directory does not know' ELSE 'Unknown members not collected (the memberships or the user list are not collected)' END
         WHEN 8 THEN CASE WHEN HasGrp AND HasMem THEN printf('%,d', Groups - GuN) || CASE WHEN Groups - GuN = 1 THEN ' group has' ELSE ' groups have' END || ' no recorded use in the sources read (' || UnC || '); not read: ' || UnN ELSE 'Use of groups not collected (the memberships are not collected)' END
         WHEN 9 THEN CASE WHEN HasGrp THEN printf('%,d', New) || CASE WHEN New = 1 THEN ' group is' ELSE ' groups are' END || ' new' ELSE 'New groups not collected' END
         WHEN 10 THEN CASE WHEN HasGrp AND EsN > 0 THEN printf('%,d', EnP) || ' of ' || printf('%,d', EnN) || CASE WHEN EnN = 1 THEN ' group is' ELSE ' groups are' END || ' placed in an entity, ' || printf('%,d', EnN - EnP) || ' not placed' || CASE WHEN HasMem AND HasUser THEN '' ELSE '; placement by members is left out because the memberships or the user list are not collected' END ELSE CASE WHEN NOT HasGrp THEN 'Entities of groups not collected (the group list is not collected)' ELSE 'Entities of groups not set up: no entity is listed (setup tables Entity, EntityMap, EntityException)' END END
         WHEN 11 THEN CASE WHEN ChOk > 0 THEN printf('%,d', ChN) || CASE WHEN ChN = 1 THEN ' change' ELSE ' changes' END || ' since the previous load' ELSE 'Changes cannot be compared yet: they need two loads of the group list, and the newest must not be a full reload' END
         WHEN 12 THEN CASE WHEN HasGrp THEN printf('%,d', GlN) || ' rules: ' || printf('%,d', GlOn) || ' switched on' || CASE WHEN GlObs > 0 THEN ', ' || printf('%,d', GlObs) || ' observed only' ELSE '' END || CASE WHEN GlOff > 0 THEN ', ' || printf('%,d', GlOff) || ' off' ELSE '' END ELSE 'Rules not collected (the group list is not collected)' END
         WHEN 13 THEN CASE WHEN PsN = 0 THEN 'No source is registered' WHEN PsO IS NULL THEN 'Nothing has been collected yet' WHEN PsK = 0 THEN CASE WHEN PsN = 1 THEN 'The only source is fresh' ELSE 'All ' || PsN || ' sources fresh' END ELSE PsK || ' of ' || PsN || CASE WHEN PsN = 1 THEN ' source' ELSE ' sources' END || ' not fresh' || CASE WHEN PsV > 0 THEN '; ' || PsV || ' never loaded' ELSE '' END END
       END AS Sentence,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasGrp THEN 'neutral' ELSE 'neutral' END
         WHEN 2 THEN CASE WHEN HasGrp THEN CASE WHEN AcP > 0 THEN 'crit' WHEN AcN > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 3 THEN CASE WHEN HasGrp AND HasOwn THEN CASE WHEN Ownerless > 0 OR OwnersDisabled > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 4 THEN CASE WHEN HasGrp AND HasMem THEN CASE WHEN Empty > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 5 THEN CASE WHEN HasGrp AND HasMem AND HasUser THEN CASE WHEN PublicWithGuests > 0 THEN 'crit' WHEN GuestsInside > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 6 THEN CASE WHEN HasGrp AND HasMem THEN CASE WHEN Circular + DeepNesting > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 7 THEN CASE WHEN HasGrp AND HasMem AND HasUser THEN CASE WHEN Unresolved > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 8 THEN CASE WHEN HasGrp AND HasMem THEN 'neutral' ELSE 'neutral' END
         WHEN 9 THEN CASE WHEN HasGrp THEN 'neutral' ELSE 'neutral' END
         WHEN 10 THEN CASE WHEN HasGrp AND EsN > 0 THEN 'neutral' ELSE 'neutral' END
         WHEN 11 THEN CASE WHEN ChOk > 0 THEN 'neutral' ELSE 'neutral' END
         WHEN 12 THEN CASE WHEN HasGrp THEN 'neutral' ELSE 'neutral' END
         WHEN 13 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN 'neutral' WHEN PsK > 0 OR PsV > 0 THEN 'warn' ELSE 'good' END
       END AS State,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasGrp THEN Groups END
         WHEN 2 THEN CASE WHEN HasGrp THEN AcN END
         WHEN 3 THEN CASE WHEN HasGrp AND HasOwn THEN Ownerless END
         WHEN 4 THEN CASE WHEN HasGrp AND HasMem THEN Empty END
         WHEN 5 THEN CASE WHEN HasGrp AND HasMem AND HasUser THEN GgN END
         WHEN 6 THEN CASE WHEN HasGrp AND HasMem THEN GnN END
         WHEN 7 THEN CASE WHEN HasGrp AND HasMem AND HasUser THEN Unresolved END
         WHEN 8 THEN CASE WHEN HasGrp AND HasMem THEN Groups - GuN END
         WHEN 9 THEN CASE WHEN HasGrp THEN New END
         WHEN 10 THEN CASE WHEN HasGrp AND EsN > 0 THEN EnN - EnP END
         WHEN 11 THEN CASE WHEN ChOk > 0 THEN ChN END
         WHEN 12 THEN CASE WHEN HasGrp THEN GlOn END
         WHEN 13 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END
       END AS Figure,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasGrp THEN CASE WHEN (Groups) IS NOT NULL THEN 'groups' END END
         WHEN 2 THEN CASE WHEN HasGrp THEN CASE WHEN (AcN) IS NOT NULL THEN 'findings' END END
         WHEN 3 THEN CASE WHEN HasGrp AND HasOwn THEN CASE WHEN (Ownerless) IS NOT NULL THEN 'groups' END END
         WHEN 4 THEN CASE WHEN HasGrp AND HasMem THEN CASE WHEN (Empty) IS NOT NULL THEN 'groups' END END
         WHEN 5 THEN CASE WHEN HasGrp AND HasMem AND HasUser THEN CASE WHEN (GgN) IS NOT NULL THEN 'guests' END END
         WHEN 6 THEN CASE WHEN HasGrp AND HasMem THEN CASE WHEN (GnN) IS NOT NULL THEN 'groups' END END
         WHEN 7 THEN CASE WHEN HasGrp AND HasMem AND HasUser THEN CASE WHEN (Unresolved) IS NOT NULL THEN 'groups' END END
         WHEN 8 THEN CASE WHEN HasGrp AND HasMem THEN CASE WHEN (Groups - GuN) IS NOT NULL THEN 'groups' END END
         WHEN 9 THEN CASE WHEN HasGrp THEN CASE WHEN (New) IS NOT NULL THEN 'groups' END END
         WHEN 10 THEN CASE WHEN HasGrp AND EsN > 0 THEN CASE WHEN (EnN - EnP) IS NOT NULL THEN 'groups' END END
         WHEN 11 THEN CASE WHEN ChOk > 0 THEN CASE WHEN (ChN) IS NOT NULL THEN 'changes' END END
         WHEN 12 THEN CASE WHEN HasGrp THEN CASE WHEN (GlOn) IS NOT NULL THEN 'rules' END END
         WHEN 13 THEN CASE WHEN (CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END) IS NOT NULL THEN 'sources' END
       END AS Unit,
       o.column1 AS Ord,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasGrp THEN NULL END
         WHEN 2 THEN CASE WHEN HasGrp THEN 'Signals, not proof.' END
         WHEN 3 THEN CASE WHEN HasGrp AND HasOwn THEN NULL END
         WHEN 4 THEN CASE WHEN HasGrp AND HasMem THEN NULL END
         WHEN 5 THEN CASE WHEN HasGrp AND HasMem AND HasUser THEN NULL END
         WHEN 6 THEN CASE WHEN HasGrp AND HasMem THEN NULL END
         WHEN 7 THEN CASE WHEN HasGrp AND HasMem AND HasUser THEN NULL END
         WHEN 8 THEN CASE WHEN HasGrp AND HasMem THEN 'partial' END
         WHEN 9 THEN CASE WHEN HasGrp THEN NULL END
         WHEN 10 THEN CASE WHEN HasGrp AND EsN > 0 THEN CASE WHEN HasMem AND HasUser THEN NULL ELSE 'partial' END END
         WHEN 11 THEN CASE WHEN ChOk > 0 THEN NULL END
         WHEN 12 THEN CASE WHEN HasGrp THEN NULL END
         WHEN 13 THEN NULL
       END AS Note
FROM x CROSS JOIN o),
     tf(Topic, Feed, IsMain) AS (VALUES ('actions', 'graph-group-owners', 0), ('actions', 'graph-users', 0), ('entities', 'graph-group-owners', 0)),
     tm AS MATERIALIZED (SELECT tf.Topic AS Topic,
                                CASE WHEN COALESCE(SUM(tf.IsMain = 1 AND COALESCE(pk.Collected, 'none') = 'none'), 0) > 0 OR COALESCE(SUM(COALESCE(pk.Collected, 'none') = 'none'), 0) = COUNT(*) THEN 1 ELSE 0 END AS MainNone,
                                COALESCE(SUM(COALESCE(pk.Collected, 'none') <> 'complete'), 0) AS Part,
                                group_concat(CASE WHEN COALESCE(pk.Collected, 'none') <> 'complete' THEN lower(substr(COALESCE(w.Title, tf.Feed), 1, 1)) || substr(COALESCE(w.Title, tf.Feed), 2) END, '; ') AS Names
                         FROM tf LEFT JOIN pk ON pk.Feed = tf.Feed LEFT JOIN Mgg_FeedWord AS w ON w.Feed = tf.Feed GROUP BY tf.Topic)
SELECT s.Pack AS Pack, s.Topic AS Topic, s.Title AS Title,
       CASE WHEN tm.MainNone > 0 THEN s.Title || ' not collected (' || tm.Names || ' not read)'
            WHEN (s.Figure = 0 OR s.Sentence IS NULL) AND tm.Part > 0 THEN s.Title || ' not counted in full (' || tm.Names || ' not read)'
            WHEN s.Figure IS NOT NULL AND tm.Part > 0 THEN s.Sentence || ' (not collected: ' || tm.Names || ')'
            ELSE s.Sentence END AS Sentence,
       CASE WHEN tm.MainNone > 0 THEN 'neutral' WHEN tm.Part > 0 AND (s.State = 'good' OR s.State IS NULL OR s.Figure = 0 OR s.Sentence IS NULL) THEN 'neutral' ELSE s.State END AS State,
       CASE WHEN tm.MainNone > 0 OR (s.Figure = 0 AND tm.Part > 0) THEN NULL ELSE s.Figure END AS Figure, CASE WHEN tm.MainNone > 0 OR (s.Figure = 0 AND tm.Part > 0) THEN NULL ELSE s.Unit END AS Unit, s.Ord AS Ord,
       CASE WHEN tm.MainNone > 0 THEN NULL WHEN tm.Part > 0 AND (s.Figure IS NOT NULL OR s.State = 'good' OR s.Sentence IS NULL) THEN 'partial' ELSE s.Note END AS Note
FROM s LEFT JOIN tm ON tm.Topic = s.Topic;
-- The one-sentence verdict of the groups pack: the first-look row. It names the most urgent topic of Group_Status with its figure (crit first, in the order actions, guests; then warn, in the order actions, ownership, guests, membership, nesting, unresolved, data-age); among topics of equal State the open findings (actions) come first; with neither, 'Nothing needs attention first.' (good);
-- when no topic could be judged (nothing collected) it says so (neutral). A topic that rests on data that is not collected or not set up is counted in a closing sentence, never read as fine.
-- Columns: Pack, Verdict ('first-look'), Sentence, State, Ord, Topic (the status topic it comes from), Figure, Unit. Always exactly one row.
DROP VIEW IF EXISTS Group_Verdict;
CREATE VIEW Group_Verdict AS
WITH s AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit,
                               CASE WHEN State = 'crit' AND Topic = 'actions' THEN 1 WHEN State = 'crit' AND Topic = 'guests' THEN 2 WHEN State = 'crit' THEN 50 WHEN State = 'warn' AND Topic = 'actions' THEN 101 WHEN State = 'warn' AND Topic = 'ownership' THEN 102 WHEN State = 'warn' AND Topic = 'guests' THEN 103 WHEN State = 'warn' AND Topic = 'membership' THEN 104 WHEN State = 'warn' AND Topic = 'nesting' THEN 105 WHEN State = 'warn' AND Topic = 'unresolved' THEN 106 WHEN State = 'warn' AND Topic = 'data-age' THEN 107 WHEN State = 'warn' THEN 150 END AS Rk,
                               CASE WHEN Topic <> 'setup' AND (Sentence LIKE '%not collected%' OR Sentence LIKE '%not set up%') THEN 1 ELSE 0 END AS Nc
                        FROM Group_Status),
     b AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit FROM s WHERE Rk IS NOT NULL ORDER BY Rk LIMIT 1),
     k AS MATERIALIZED (SELECT COALESCE(SUM(Nc), 0) AS Nc, COALESCE(SUM(CASE WHEN State = 'good' THEN 1 ELSE 0 END), 0) AS G FROM s)
SELECT 'groups' AS Pack, 'first-look' AS Verdict,
       CASE WHEN b.Topic IS NOT NULL THEN CASE b.State WHEN 'crit' THEN 'Most urgent: ' ELSE 'Next to look at: ' END || b.Sentence 
            WHEN k.G > 0 THEN 'Nothing needs attention first.'
            ELSE 'Nothing can be judged yet.' END
       || CASE WHEN k.Nc > 0 THEN ' ' || k.Nc || CASE WHEN k.Nc = 1 THEN ' topic rests' ELSE ' topics rest' END || ' on data that is not collected or not set up.' ELSE '' END AS Sentence,
       CASE WHEN b.Topic IS NOT NULL THEN b.State WHEN k.G > 0 THEN 'good' ELSE 'neutral' END AS State, 1 AS Ord,
       b.Topic AS Topic, b.Figure AS Figure, b.Unit AS Unit
FROM k LEFT JOIN b ON 1;
