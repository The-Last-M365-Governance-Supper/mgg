-- Mailbox access report views (who can open, send as, send on behalf of and see folders of which mailboxes; which shared mailboxes nobody
-- uses; which mailboxes are unused or nearly full; what changed).
-- Reads (their _Current views): Exo_Mailbox, Exo_MailboxStatistics, Exo_MailboxPermission(+Visit), Exo_RecipientPermission, Exo_FolderPermission(+Visit),
--   Report_MailboxUsageDetail, Entra_User (owner and department lookup, trustee lookup), and the setup tables Setup_MailboxSetting and
--   Setup_MailboxTrusteeClass. Exo_Mailbox, Exo_MailboxPermission, Exo_RecipientPermission, Exo_FolderPermission and Exo_MailboxStatistics are read
--   again by load for the change views.
-- Feeds: exo-mailboxes, exo-mailbox-statistics, exo-mailbox-permissions, exo-recipient-permissions, exo-mailbox-folder-permissions,
--   graph-report-mailbox-usage, graph-users.
-- Every landing table and column read here is declared in landing-tables.txt (next to this file): the installer makes each one that no feed has
-- landed yet as an empty table, so every view is readable on a store where no, some or all feeds have run (docs\reports.md). Only
-- exo-mailboxes and exo-recipient-permissions are needed for a first page; every other feed adds columns and rows.
-- Every key a join uses is a plain column (a lower-cased copy made once inside a CTE) or an indexed column joined with COLLATE NOCASE.
-- Rules that are a choice are stated at the view that makes them. Nothing the collectors landed is dropped without a column that says so:
-- entries of the mailbox's own account and system accounts are marked (IsSelf, IsSystem), not removed; the one thing the views leave out is
-- a folder entry that grants nothing (permission "None"), see Mailbox_FolderShare.
-- Naming: Path is Mailbox (a mailbox permission: Full Access and the rights next to it), SendAs, SendOnBehalf or Folder (a folder permission).

-- Thresholds, one row, from the setup table Setup_MailboxSetting (columns Setting, Value). An empty or missing row means the default.
--   UnusedDays          a mailbox whose usage report shows no activity for longer than this before the report's refresh date, or none on record although the report lists it, is unused. Default 90.
--   DataDate            the date (yyyy-mm-dd) the newest complete load of any mailbox feed (exo-*, graph-report-mailbox-usage) ended: every age of the pack counts to it or to the usage report's refresh date, never to today (tests\Test-NoClock.ps1).
--   LargeDelegateCount  a mailbox with at least this many delegates (people with access, any path) has many delegates. Default 25.
--   LargeTrusteeCount   a trustee who can read at least this many mailboxes can read many mailboxes. Default 25.
--   QuotaWarnPercent    a mailbox that has used at least this percentage of its send quota is near its quota. Default 90.
DROP VIEW IF EXISTS Mailbox_Setting;
CREATE VIEW Mailbox_Setting AS
SELECT
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_MailboxSetting WHERE lower(trim(Setting)) = 'unuseddays'         AND trim(Value) GLOB '[0-9]*' LIMIT 1), 90) AS UnusedDays,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_MailboxSetting WHERE lower(trim(Setting)) = 'largedelegatecount' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 25) AS LargeDelegateCount,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_MailboxSetting WHERE lower(trim(Setting)) = 'largetrusteecount'  AND trim(Value) GLOB '[0-9]*' LIMIT 1), 25) AS LargeTrusteeCount,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_MailboxSetting WHERE lower(trim(Setting)) = 'quotawarnpercent'   AND trim(Value) GLOB '[0-9]*' LIMIT 1), 90) AS QuotaWarnPercent,
    (SELECT substr(MAX(EndedUtc), 1, 10) FROM Load WHERE Status = 'Complete' AND (Feed LIKE 'exo-%' OR Feed = 'graph-report-mailbox-usage')) AS DataDate;

-- One row per mailbox (Exo_Mailbox, every type), with size, quota, last activity and the owner's department.
--   MailboxKey   the user principal name in lower case: the key every other Mailbox_ view uses. ObjectId (the directory object id in lower case, empty when Exchange gave none) is the key the engine's contract views use.
--   AccountDisabled  1 or 0 as Exchange says; NULL when it did not say (never 0 for 'not known'), AccountState the same in words: Disabled, Enabled, Not known.
--   Kind         User, Shared, Room, Equipment, Scheduling, Other (from RecipientTypeDetails).
--   Size         BytesUsed and ItemCount come from the mailbox statistics (primary mailbox) when that feed has a row for the mailbox, else from the
--                usage report; SizeSource says which. QuotaBytes is the prohibit-send quota: the bytes in brackets of the Exchange text
--                ("99 GB (106,300,440,576 bytes)", never a cast of the text), else the usage report's quota; empty for Unlimited.
--                PercentOfQuota = BytesUsed / QuotaBytes, one decimal. QuotaStatus: 'Near or over quota' from QuotaWarnPercent (default 90), 'OK',
--                'No size or quota data'.
--   Last activity TWO KINDS OF DATE, kept in two columns and never combined: ReportLastActivity is the usage report's last activity date (the report's own record of use; ReportAsOfUtc is its Report Refresh Date, the day its data is as of, and
--                ReportLagDays how many days that was behind the end of the newest complete load of the report feed); StatsLastActivity is the latest of the mailbox statistics' last user action and last interaction, dates read from the mailbox itself
--                (the statistics' last logon is not used: delegates and background processes can set it, VERIFY ON TENANT for shared mailboxes). The later of the two is NOT taken as the activity.
--                VERIFY ON TENANT: that Last_Activity_Date is filled for a mailbox active within the last months although the collector asks for the
--                report period D7, that shared, room and equipment mailboxes appear in the report, and that the report does not hide names.
--                ActivityData says which sources had a value ('Usage report', 'Statistics only', 'Usage report and statistics', 'None'). DaysSinceActivity = whole days from ReportLastActivity to ReportAsOfUtc (never to today).
--                ActivityStatus comes from the usage report alone: 'No data' (the report does not list the mailbox, or has no refresh date), 'Active', 'Unused'
--                (the report's last activity is older than UnusedDays before its refresh date, or the report lists the mailbox with no activity on record and the mailbox is older than UnusedDays (counted to DataDate) or of unknown age),
--                'New' (listed with no activity on record, created within UnusedDays).--   Department   the department of the directory user with the same object id, else the same user principal name (empty for a mailbox with no user).
DROP VIEW IF EXISTS Mailbox_Inventory;
CREATE VIEW Mailbox_Inventory AS 
SELECT y.*, CASE WHEN y.HasArchive IN (1, '1', 'true', 'True') THEN 'Yes' WHEN y.HasArchive IN (0, '0', 'false', 'False') THEN 'No' ELSE 'Not known' END AS HasArchiveLabel, ROUND(y.BytesUsed / 1073741824.0, 2) AS SizeGB, ROUND(y.QuotaBytes / 1073741824.0, 2) AS QuotaGB, ROUND(y.ArchiveBytes / 1073741824.0, 2) AS ArchiveGB
FROM (
WITH ru AS MATERIALIZED (
         SELECT lower(trim(User_Principal_Name)) AS K,
                MAX(CASE WHEN Last_Activity_Date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(Last_Activity_Date, 1, 10) END) AS LastActivity,
                COALESCE(MAX(CASE WHEN Report_Refresh_Date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN substr(Report_Refresh_Date, 1, 10) END), (SELECT MAX(substr(Report_Refresh_Date, 1, 10)) FROM Report_MailboxUsageDetail_Current)) AS AsOf,
                MAX(CAST(NULLIF(trim(Storage_Used__Byte_), '') AS INTEGER)) AS Bytes,
                MAX(CAST(NULLIF(trim(Item_Count), '') AS INTEGER)) AS Items,
                MAX(CAST(NULLIF(trim(Prohibit_Send_Quota__Byte_), '') AS INTEGER)) AS QuotaBytes
         FROM Report_MailboxUsageDetail_Current WHERE User_Principal_Name IS NOT NULL GROUP BY lower(trim(User_Principal_Name))),
     rl AS MATERIALIZED (SELECT substr(MAX(EndedUtc), 1, 10) AS D FROM Load WHERE Feed = 'graph-report-mailbox-usage' AND Status = 'Complete'),
     b AS (
         SELECT m.ExternalDirectoryObjectId, m.UserPrincipalName, m.PrimarySmtpAddress, m.DisplayName, m.RecipientTypeDetails, m.WhenCreated, m.AccountDisabled,
                m.ArchiveStatus, m.LitigationHoldEnabled, m.ForwardingSmtpAddress,
                COALESCE(u1.Department, u2.Department) AS Department, COALESCE(u1.CompanyName, u2.CompanyName) AS CompanyName,
                COALESCE(u1.UserType, u2.UserType) AS UserType,
                s.ItemCount AS StatItems, s.TotalItemSizeBytes AS StatBytes, a.TotalItemSizeBytes AS ArchiveBytes,
                s.Mailbox AS StatMailbox, s.LastUserActionTime, s.LastInteractionTime,
                ru.K AS ReportMailbox, ru.LastActivity AS ReportLastActivity, ru.AsOf AS ReportAsOf, ru.Bytes AS ReportBytes, ru.Items AS ReportItems, ru.QuotaBytes AS ReportQuota,
                CASE WHEN m.ProhibitSendQuota LIKE '%(%bytes)%'
                     THEN CAST(replace(replace(replace(substr(m.ProhibitSendQuota, instr(m.ProhibitSendQuota, '(') + 1, instr(m.ProhibitSendQuota, ' bytes)') - instr(m.ProhibitSendQuota, '(') - 1), ',', ''), '.', ''), ' ', '') AS INTEGER) END AS TextQuota
         FROM Exo_Mailbox_Current m
         LEFT JOIN Entra_User_Current u1 ON u1.Id = m.ExternalDirectoryObjectId COLLATE NOCASE
         LEFT JOIN Entra_User_Current u2 ON u1.Id IS NULL AND u2.UserPrincipalName = m.UserPrincipalName COLLATE NOCASE
         LEFT JOIN Exo_MailboxStatistics_Current s ON s.Mailbox = m.UserPrincipalName COLLATE NOCASE AND s.Archive = 0
         LEFT JOIN Exo_MailboxStatistics_Current a ON a.Mailbox = m.UserPrincipalName COLLATE NOCASE AND a.Archive = 1
         LEFT JOIN ru ON ru.K = lower(m.UserPrincipalName)
         WHERE m.UserPrincipalName IS NOT NULL AND trim(m.UserPrincipalName) <> ''),
     c AS (
         SELECT b.*,
                COALESCE(b.StatBytes, b.ReportBytes) AS BytesUsed,
                COALESCE(b.StatItems, b.ReportItems) AS ItemCount,
                CASE WHEN b.StatBytes IS NOT NULL THEN 'Mailbox statistics' WHEN b.ReportBytes IS NOT NULL THEN 'Usage report' END AS SizeSource,
                CASE WHEN COALESCE(b.TextQuota, b.ReportQuota) > 0 THEN COALESCE(b.TextQuota, b.ReportQuota) END AS QuotaBytes,
                NULLIF(MAX(COALESCE(substr(b.LastUserActionTime, 1, 10), ''), COALESCE(substr(b.LastInteractionTime, 1, 10), '')), '') AS StatsLastActivity,
                CASE WHEN b.StatMailbox IS NOT NULL AND b.ReportMailbox IS NOT NULL THEN 'Usage report and statistics'
                     WHEN b.ReportMailbox IS NOT NULL THEN 'Usage report' WHEN b.StatMailbox IS NOT NULL THEN 'Statistics only' ELSE 'None' END AS ActivityData,
                CASE WHEN b.WhenCreated GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN MAX(0, CAST(julianday((SELECT DataDate FROM Mailbox_Setting)) - julianday(b.WhenCreated) AS INTEGER)) END AS AgeDays
         FROM b)
SELECT
    lower(c.UserPrincipalName) AS MailboxKey, c.UserPrincipalName, c.PrimarySmtpAddress, c.DisplayName, lower(c.ExternalDirectoryObjectId) AS ObjectId,
    c.RecipientTypeDetails AS MailboxType,
    CASE c.RecipientTypeDetails WHEN 'UserMailbox' THEN 'User' WHEN 'SharedMailbox' THEN 'Shared' WHEN 'RoomMailbox' THEN 'Room'
                                WHEN 'EquipmentMailbox' THEN 'Equipment' WHEN 'SchedulingMailbox' THEN 'Scheduling' ELSE 'Other' END AS Kind,
    c.WhenCreated AS Created, c.AgeDays,
    CASE WHEN lower(CAST(c.AccountDisabled AS TEXT)) IN ('1', 'true') THEN 1 WHEN lower(CAST(c.AccountDisabled AS TEXT)) IN ('0', 'false') THEN 0 END AS AccountDisabled,
    CASE WHEN lower(CAST(c.AccountDisabled AS TEXT)) IN ('1', 'true') THEN 'Disabled' WHEN lower(CAST(c.AccountDisabled AS TEXT)) IN ('0', 'false') THEN 'Enabled' ELSE 'Not known' END AS AccountState,
    CASE WHEN c.ArchiveStatus IS NOT NULL AND lower(c.ArchiveStatus) = 'active' THEN 1 ELSE 0 END AS HasArchive,
    c.Department, c.CompanyName, c.UserType,
    c.BytesUsed, c.ItemCount, c.SizeSource, c.ArchiveBytes, c.QuotaBytes,
    CASE WHEN c.BytesUsed IS NOT NULL AND c.QuotaBytes IS NOT NULL THEN ROUND(100.0 * c.BytesUsed / c.QuotaBytes, 1) END AS PercentOfQuota,
    CASE WHEN c.BytesUsed IS NULL OR c.QuotaBytes IS NULL THEN 'No size or quota data'
         WHEN 100.0 * c.BytesUsed / c.QuotaBytes >= st.QuotaWarnPercent THEN 'Near or over quota' ELSE 'OK' END AS QuotaStatus,
    c.ReportLastActivity, c.ReportAsOf AS ReportAsOfUtc,
    CASE WHEN c.ReportAsOf IS NULL OR (SELECT D FROM rl) IS NULL THEN NULL ELSE CAST(julianday((SELECT D FROM rl)) - julianday(c.ReportAsOf) AS INTEGER) END AS ReportLagDays,
    c.StatsLastActivity, c.ActivityData,
    CASE WHEN c.ReportLastActivity IS NOT NULL AND c.ReportAsOf IS NOT NULL THEN CAST(julianday(c.ReportAsOf) - julianday(c.ReportLastActivity) AS INTEGER) END AS DaysSinceActivity,
    CASE WHEN c.ReportMailbox IS NULL OR c.ReportAsOf IS NULL THEN 'No data'
         WHEN c.ReportLastActivity IS NOT NULL AND julianday(c.ReportAsOf) - julianday(c.ReportLastActivity) > st.UnusedDays THEN 'Unused'
         WHEN c.ReportLastActivity IS NOT NULL THEN 'Active'
         WHEN c.AgeDays IS NOT NULL AND c.AgeDays <= st.UnusedDays THEN 'New'
         ELSE 'Unused' END AS ActivityStatus,    st.UnusedDays AS UnusedDays, st.QuotaWarnPercent AS QuotaWarnPercent
FROM c CROSS JOIN Mailbox_Setting st
) y ;

-- The folder permissions that grant something: one row per folder and user, with the level in plain words. A permission "None" (and an empty
-- one) grants nothing and is left out: it is the default entry of nearly every folder, and keeping it would multiply the rows by the number of folders.
--   TrusteeKey   'default' for the entry that stands for everyone in the organisation, 'anonymous' for anyone, else the lower-cased address, else the name.
--   LevelRank / Level   the highest level in the entry's rights: 6 Owner, 5 Edit (Editor, Author, edit or delete rights), 4 Read (Reviewer, read rights),
--                3 Create only (Contributor), 2 Limited details (free/busy with subject and place), 1 Free/busy. Roles and single rights are both
--                recognised by their names; the first name that fits wins in that order. Roles = the rights as Exchange returned them.
--                VERIFY ON TENANT: the names Get-EXOMailboxFolderPermission returns for a role and for single rights, and what it returns for Default and Anonymous.
DROP VIEW IF EXISTS Mailbox_FolderShare;
CREATE VIEW Mailbox_FolderShare AS
WITH f AS (
         SELECT Mailbox, FolderId, FolderPath, FolderType, "User" AS UserText, UserType, UserSmtpAddress, AccessRights AS Ar, lower(AccessRights) AS A, SharingPermissionFlags
         FROM Exo_FolderPermission_Current
         WHERE AccessRights IS NOT NULL AND AccessRights NOT IN ('["None"]', '[]', '', 'None') AND "User" IS NOT NULL),
     r AS (
         SELECT f.*,
                CASE WHEN instr(A, 'owner') > 0 THEN 6
                     WHEN instr(A, 'editor') > 0 OR instr(A, 'author') > 0 OR instr(A, 'editallitems') > 0 OR instr(A, 'deleteallitems') > 0 OR instr(A, 'editowneditems') > 0 THEN 5
                     WHEN instr(A, 'reviewer') > 0 OR instr(A, 'readitems') > 0 THEN 4
                     WHEN instr(A, 'contributor') > 0 OR instr(A, 'createitems') > 0 THEN 3
                     WHEN instr(A, 'limiteddetails') > 0 THEN 2
                     WHEN instr(A, 'availabilityonly') > 0 THEN 1 ELSE 0 END AS LevelRank
         FROM f)
SELECT
    lower(trim(r.Mailbox)) AS MailboxKey, r.Mailbox, r.FolderId, r.FolderPath, r.FolderType,
    r.UserText AS TrusteeText, r.UserType, r.UserSmtpAddress,
    CASE WHEN lower(COALESCE(r.UserType, '')) = 'default' OR lower(trim(r.UserText)) = 'default' THEN 'default'
         WHEN lower(COALESCE(r.UserType, '')) = 'anonymous' OR lower(trim(r.UserText)) = 'anonymous' THEN 'anonymous'
         ELSE lower(trim(COALESCE(NULLIF(trim(r.UserSmtpAddress), ''), r.UserText))) END AS TrusteeKey,
    r.LevelRank,
    CASE r.LevelRank WHEN 6 THEN 'Owner' WHEN 5 THEN 'Edit' WHEN 4 THEN 'Read' WHEN 3 THEN 'Create only' WHEN 2 THEN 'Limited details' ELSE 'Free/busy' END AS Level,
    replace(replace(replace(replace(r.Ar, '["', ''), '"]', ''), '","', ', '), '[]', '') AS Roles,
    r.SharingPermissionFlags
FROM r WHERE r.LevelRank > 0;

-- One row per distinct trustee text (and per distinct mailbox identity of a Send As entry) found anywhere in the permission feeds, resolved once.
-- The texts: the User of a mailbox permission, the Trustee and Identity of a Send As entry, every entry of GrantSendOnBehalfTo, and the user of a
-- folder entry. A text has no fixed form (a user principal name, DOMAIN\name, a display name, an object id, an SID, a distinguished name), so
-- it is resolved in a fixed order and the first step that finds exactly one object wins (docs\field-guide\patterns.md, section 1):
--   Cls      first a class by the text alone: self (NT AUTHORITY\SELF), system (other NT AUTHORITY, NT SERVICE, BUILTIN and well-known SIDs), everyone
--            (Default, the folder entry for the whole organisation), anonymous, orphan (any other SID: the account no longer exists), else name.
--   Lk       the text to look up: the part after the backslash of DOMAIN\name, the first CN= of a distinguished name, else the text.
--   steps    1 an object id (Entra_User.Id, Exo_Mailbox.ExternalDirectoryObjectId); 2 an address containing @ (user principal name, mail, mailbox
--            address); 3 an account name (on-premises account name of a directory user, mailbox alias); 4 a display name or name (mailboxes only: a
--            person without a mailbox is not found by display name; give a person an address or an account name).
--   Objects  steps 3 and 4 only run for a text without @. One object (its lower-cased user principal name) at the winning step: resolved.
--            More than one: Kind 'Ambiguous', never the first. None: 'Not matched' (a group, a contact or a removed account: groups are not
--            expanded here). Kind: Mailbox itself, System account, Everyone, Anonymous, Deleted account, User, Guest user, Mailbox (a shared, room or
--            equipment mailbox), Ambiguous, Not matched.
--   VERIFY ON TENANT: the forms in which Exchange returns Trustee, Identity, the User of a mailbox permission and the entries of GrantSendOnBehalfTo.
--   ObjKey   the resolved object's lower-cased user principal name; ObjName its display name; Department, UserType, AccountEnabled of its directory user
--            (looked up by user principal name, so a user found through its mailbox has them too).
DROP VIEW IF EXISTS Mailbox_Name;
CREATE VIEW Mailbox_Name AS
WITH raw AS MATERIALIZED (
         SELECT lower(trim("User")) AS k, trim("User") AS Raw FROM Exo_MailboxPermission_Current WHERE "User" IS NOT NULL
         UNION ALL SELECT lower(trim(Trustee)), trim(Trustee) FROM Exo_RecipientPermission_Current WHERE Trustee IS NOT NULL
         UNION ALL SELECT lower(trim("Identity")), trim("Identity") FROM Exo_RecipientPermission_Current WHERE "Identity" IS NOT NULL
         UNION ALL SELECT lower(trim(j.value)), trim(j.value)
                   FROM Exo_Mailbox_Current m, json_each(CASE WHEN json_valid(m.GrantSendOnBehalfTo) THEN m.GrantSendOnBehalfTo ELSE '[]' END) j
                   WHERE m.GrantSendOnBehalfTo LIKE '%"%' AND j.type = 'text'
         UNION ALL SELECT TrusteeKey, TrusteeText FROM Mailbox_FolderShare),
     s AS MATERIALIZED (SELECT k, MIN(Raw) AS Raw FROM raw WHERE k <> '' GROUP BY k),
     c AS MATERIALIZED (
         SELECT k, Raw,
                CASE WHEN k IN ('nt authority\self', 's-1-5-10', 'self') THEN 'self'
                     WHEN k LIKE 'nt authority\%' OR k LIKE 'nt service\%' OR k LIKE 'builtin\%' OR k = 'system' OR k GLOB 's-1-5-[0-9]' OR k GLOB 's-1-5-[0-9][0-9]' THEN 'system'
                     WHEN k IN ('default', 'everyone', 's-1-1-0') THEN 'everyone'
                     WHEN k = 'anonymous' THEN 'anonymous'
                     WHEN k GLOB 's-1-[0-9]*' THEN 'orphan'
                     ELSE 'name' END AS Cls,
                CASE WHEN k LIKE '%\%' THEN substr(k, instr(k, '\') + 1)
                     WHEN k LIKE 'cn=%' THEN CASE WHEN instr(k, ',') > 0 THEN substr(k, 4, instr(k, ',') - 4) ELSE substr(k, 4) END
                     ELSE k END AS Lk
         FROM s),
     n AS MATERIALIZED (SELECT DISTINCT Lk FROM c WHERE Cls = 'name' AND Lk <> ''),
     na AS MATERIALIZED (SELECT Lk FROM n WHERE Lk LIKE '%@%'),
     nb AS MATERIALIZED (SELECT Lk FROM n WHERE Lk NOT LIKE '%@%'),
     uu AS MATERIALIZED (
         SELECT lower(u.Id) AS Id, lower(u.UserPrincipalName) AS Upn, lower(u.Mail) AS Mail, lower(u.OnPremisesSamAccountName) AS Sam
         FROM na JOIN Entra_User_Current u ON u.UserPrincipalName = na.Lk COLLATE NOCASE
         UNION ALL
         SELECT lower(u.Id), lower(u.UserPrincipalName), lower(u.Mail), lower(u.OnPremisesSamAccountName)
         FROM nb JOIN Entra_User_Current u ON u.Id = nb.Lk COLLATE NOCASE
         UNION ALL
         SELECT lower(Id), lower(UserPrincipalName), lower(Mail), lower(OnPremisesSamAccountName) FROM Entra_User_Current
         WHERE lower(Mail) IN (SELECT Lk FROM na) OR lower(OnPremisesSamAccountName) IN (SELECT Lk FROM nb)),
     mm AS MATERIALIZED (
         SELECT lower(ExternalDirectoryObjectId) AS Id, lower(UserPrincipalName) AS Upn, lower(PrimarySmtpAddress) AS Smtp, lower(Alias) AS Alias, lower(Name) AS Nm, lower(DisplayName) AS Dn
         FROM Exo_Mailbox_Current
         WHERE lower(UserPrincipalName) IN (SELECT Lk FROM n) OR lower(ExternalDirectoryObjectId) IN (SELECT Lk FROM n) OR lower(PrimarySmtpAddress) IN (SELECT Lk FROM n)
            OR lower(Alias) IN (SELECT Lk FROM n) OR lower(Name) IN (SELECT Lk FROM n) OR lower(DisplayName) IN (SELECT Lk FROM n)),
     uk AS MATERIALIZED (SELECT * FROM (
         SELECT Id AS K, 1 AS Step, 'Object id' AS Via, Upn AS Obj FROM uu
         UNION ALL SELECT Upn, 2, 'Address', Upn FROM uu UNION ALL SELECT Mail, 2, 'Address', Upn FROM uu
         UNION ALL SELECT Sam, 3, 'Account name', Upn FROM uu
         UNION ALL SELECT Id, 1, 'Object id', Upn FROM mm
         UNION ALL SELECT Upn, 2, 'Address', Upn FROM mm UNION ALL SELECT Smtp, 2, 'Address', Upn FROM mm
         UNION ALL SELECT Alias, 3, 'Account name', Upn FROM mm
         UNION ALL SELECT Dn, 4, 'Display name', Upn FROM mm UNION ALL SELECT Nm, 4, 'Display name', Upn FROM mm) WHERE K IN (SELECT Lk FROM n)),
     cand AS MATERIALIZED (
         SELECT c.k, uk.Step, uk.Via, uk.Obj FROM c JOIN uk ON uk.K = c.Lk
         WHERE c.Cls = 'name' AND uk.K <> '' AND uk.Obj IS NOT NULL AND (uk.Step = 1 OR (c.Lk LIKE '%@%') = (uk.Step = 2))),
     best AS MATERIALIZED (SELECT k, MIN(Step) AS Step FROM cand GROUP BY k),
     pick AS MATERIALIZED (
         SELECT x.k, COUNT(DISTINCT x.Obj) AS Objs, MIN(x.Obj) AS Obj, MIN(x.Via) AS Via
         FROM cand x JOIN best ON best.k = x.k AND best.Step = x.Step GROUP BY x.k)
SELECT
    c.k, c.Raw, c.Cls,
    CASE c.Cls WHEN 'self' THEN 'Mailbox itself' WHEN 'system' THEN 'System account' WHEN 'everyone' THEN 'Everyone' WHEN 'anonymous' THEN 'Anonymous' WHEN 'orphan' THEN 'Deleted account'
         ELSE CASE WHEN p.k IS NULL THEN 'Not matched' WHEN p.Objs > 1 THEN 'Ambiguous'
                   WHEN mb.RecipientTypeDetails IS NOT NULL AND mb.RecipientTypeDetails <> 'UserMailbox' THEN 'Mailbox'
                   WHEN lower(COALESCE(eu.UserType, '')) = 'guest' OR p.Obj LIKE '%#ext#%' THEN 'Guest user'
                   ELSE 'User' END END AS Kind,
    CASE WHEN p.Objs = 1 THEN p.Via END AS ResolvedVia,
    CASE WHEN p.Objs = 1 THEN p.Obj END AS ObjKey,
    CASE WHEN p.Objs = 1 THEN COALESCE(eu.DisplayName, mb.DisplayName) END AS ObjName,
    CASE WHEN p.Objs = 1 THEN eu.Department END AS Department,
    CASE WHEN p.Objs = 1 THEN eu.UserType END AS UserType,
    CASE WHEN p.Objs = 1 THEN eu.AccountEnabled END AS AccountEnabled
FROM c LEFT JOIN pick p ON p.k = c.k
LEFT JOIN Entra_User_Current eu ON p.Objs = 1 AND eu.UserPrincipalName = p.Obj COLLATE NOCASE
LEFT JOIN Exo_Mailbox_Current mb ON p.Objs = 1 AND mb.UserPrincipalName = p.Obj COLLATE NOCASE;

-- One row per mailbox, trustee and right: everything that gives somebody access to a mailbox, from four paths.
--   Path Mailbox       a mailbox permission (Exo_MailboxPermission): one row per right in its list (FullAccess, ChangePermission, ...).
--        SendAs        a Send As entry (Exo_RecipientPermission); the mailbox is the entry's Identity resolved to a mailbox (MailboxFound = 0 when
--                      none or more than one mailbox has that name).
--        SendOnBehalf  an entry of the mailbox's GrantSendOnBehalfTo list (Exo_Mailbox).
--        Folder        a folder permission that grants something (Mailbox_FolderShare); AccessRight is the level (Read, Edit, ...), FolderType and
--                      FolderPath say which folder, Detail the rights as returned.
--   PathLabel          the path in plain words, used as the series name on every dashboard: Mailbox permission, Send As, Send on Behalf, Folder sharing.
--   Trustee            TrusteeText is what Exchange returned; TrusteeId is the resolved user principal name (lower case) or, when nothing resolved, the
--                      lower-cased text; TrusteeName the display name or the text; TrusteeKind and ResolvedVia as in Mailbox_Name.
--   IsSelf, IsSystem   1 for the mailbox's own account (NT AUTHORITY\SELF, or a trustee that resolves to the mailbox itself) and for system accounts.
--   IsInherited        1 when Exchange says the entry is inherited from the organisation or the database (administrators and the like).
--   IsRoutine          1 when IsSelf, IsSystem or IsInherited: the entries nobody reviews. Every dashboard filters them out by default; they stay here.
--   IsDeny             1 for a Deny entry (it removes access; it is never counted as access).
--   IsAccess           1 when the entry gives real access: a mailbox permission FullAccess, ChangePermission or ChangeOwner (the others, such as
--                      ReadPermission and DeleteItem, are listed but do not count as access); every Send As and Send on Behalf entry; a folder
--                      entry of level Limited details or above (Free/busy alone does not count).
--   TrusteeClass       from the setup table Setup_MailboxTrusteeClass (matched on the written text or the resolved user principal name), else 'Unclassified'.
--   Mailbox columns    MailboxKey (lower case user principal name), UserPrincipalName, MailboxName, MailboxType, MailboxFound.
DROP VIEW IF EXISTS Mailbox_Access;
CREATE VIEW Mailbox_Access AS 
SELECT y.*, CASE WHEN y.TrusteeEnabled IN (1, '1', 'true', 'True') THEN 'Enabled' WHEN y.TrusteeEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Not known' END AS TrusteeEnabledLabel, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel,
       CASE WHEN y.TrusteeKind = 'Deleted account' THEN 'Deleted account' ELSE y.TrusteeName END AS TrusteeNameShown, CASE WHEN y.Detail IS NULL THEN NULL ELSE trim(replace(replace(replace(replace(replace(replace(y.Detail, '[', ''), ']', ''), '"', ''), ', ', ','), ',', ', '), '  ', ' ')) END AS RightsWords
FROM (
WITH nm AS MATERIALIZED (SELECT k, Cls, Kind, ResolvedVia, ObjKey, ObjName, Department, UserType, AccountEnabled FROM Mailbox_Name),
     cl AS MATERIALIZED (SELECT lower(trim(Trustee)) AS K, MIN(trim(Class)) AS Class FROM Setup_MailboxTrusteeClass
                         WHERE Trustee IS NOT NULL AND trim(Trustee) <> '' AND Class IS NOT NULL AND trim(Class) <> '' GROUP BY lower(trim(Trustee))),
     x AS (
         SELECT 'Mailbox' AS Path, lower(trim(p.Mailbox)) AS MailboxKey, trim(p."User") AS TrusteeText, lower(trim(p."User")) AS TrusteeKey, r.value AS AccessRight,
                NULL AS LevelRank, NULL AS FolderType, NULL AS FolderPath, NULL AS UserType, p.AccessRights AS Detail,
                CASE WHEN lower(CAST(p.Deny AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS IsDeny,
                CASE WHEN lower(CAST(p.IsInherited AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS IsInherited,
                CASE WHEN r.value IN ('FullAccess', 'ChangePermission', 'ChangeOwner') THEN 1 ELSE 0 END AS IsAccess
         FROM Exo_MailboxPermission_Current p, json_each(CASE WHEN json_valid(p.AccessRights) THEN p.AccessRights ELSE json_array(p.AccessRights) END) r
         WHERE p.Mailbox IS NOT NULL AND p."User" IS NOT NULL AND trim(p."User") <> ''
         UNION ALL
         SELECT 'SendAs', lower(trim("Identity")), trim(Trustee), lower(trim(Trustee)), 'SendAs', NULL, NULL, NULL, NULL, AccessRights,
                CASE WHEN lower(COALESCE(AccessControlType, '')) = 'deny' THEN 1 ELSE 0 END,
                CASE WHEN lower(CAST(IsInherited AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END, 1
         FROM Exo_RecipientPermission_Current
         WHERE "Identity" IS NOT NULL AND Trustee IS NOT NULL AND trim(Trustee) <> '' AND (AccessRights IS NULL OR instr(lower(AccessRights), 'sendas') > 0)
         UNION ALL
         SELECT 'SendOnBehalf', lower(trim(m.UserPrincipalName)), trim(j.value), lower(trim(j.value)), 'SendOnBehalf', NULL, NULL, NULL, NULL, NULL, 0, 0, 1
         FROM Exo_Mailbox_Current m, json_each(CASE WHEN json_valid(m.GrantSendOnBehalfTo) THEN m.GrantSendOnBehalfTo ELSE '[]' END) j
         WHERE m.GrantSendOnBehalfTo LIKE '%"%' AND j.type = 'text' AND trim(j.value) <> '' AND m.UserPrincipalName IS NOT NULL
         UNION ALL
         SELECT 'Folder', MailboxKey, TrusteeText, TrusteeKey, Level, LevelRank, FolderType, FolderPath, UserType, Roles, 0, 0, CASE WHEN LevelRank >= 2 THEN 1 ELSE 0 END
         FROM Mailbox_FolderShare),
     y AS (
         SELECT x.*, mi.ObjKey AS IdentityKey FROM x LEFT JOIN nm mi ON x.Path = 'SendAs' AND mi.k = x.MailboxKey)
SELECT
    y.Path,
    CASE y.Path WHEN 'Mailbox' THEN 'Mailbox permission' WHEN 'SendAs' THEN 'Send As' WHEN 'SendOnBehalf' THEN 'Send on Behalf' ELSE 'Folder sharing' END AS PathLabel,
    CASE WHEN y.Path = 'SendAs' THEN COALESCE(y.IdentityKey, y.MailboxKey) ELSE y.MailboxKey END AS MailboxKey,
    COALESCE(mb.UserPrincipalName, CASE WHEN y.Path = 'SendAs' THEN COALESCE(y.IdentityKey, y.MailboxKey) ELSE y.MailboxKey END) AS UserPrincipalName,
    COALESCE(mb.DisplayName, mb.UserPrincipalName, y.MailboxKey) AS MailboxName,
    mb.RecipientTypeDetails AS MailboxType,
    CASE WHEN mb.UserPrincipalName IS NULL THEN 0 ELSE 1 END AS MailboxFound,
    y.TrusteeText,
    COALESCE(t.ObjKey, y.TrusteeKey) AS TrusteeId,
    COALESCE(t.ObjName, y.TrusteeText) AS TrusteeName,
    COALESCE(t.Kind, 'Not matched') AS TrusteeKind,
    t.ResolvedVia, t.Department AS TrusteeDepartment, t.UserType AS TrusteeUserType, t.AccountEnabled AS TrusteeEnabled,
    COALESCE(c1.Class, c2.Class, 'Unclassified') AS TrusteeClass,
    y.AccessRight, y.LevelRank, y.FolderType, y.FolderPath, y.UserType AS FolderUserType, y.Detail,
    y.IsDeny, y.IsInherited,
    CASE WHEN COALESCE(t.Cls, '') = 'self' OR (t.ObjKey IS NOT NULL AND t.ObjKey = lower(mb.UserPrincipalName)) THEN 1 ELSE 0 END AS IsSelf,
    CASE WHEN COALESCE(t.Cls, '') = 'system' THEN 1 ELSE 0 END AS IsSystem,
    CASE WHEN COALESCE(t.Cls, '') IN ('self', 'system') OR y.IsInherited = 1 OR (t.ObjKey IS NOT NULL AND t.ObjKey = lower(mb.UserPrincipalName)) THEN 1 ELSE 0 END AS IsRoutine,
    y.IsAccess
FROM y
LEFT JOIN Exo_Mailbox_Current mb ON mb.UserPrincipalName = (CASE WHEN y.Path = 'SendAs' THEN COALESCE(y.IdentityKey, y.MailboxKey) ELSE y.MailboxKey END) COLLATE NOCASE
LEFT JOIN nm t ON t.k = y.TrusteeKey
LEFT JOIN cl c1 ON c1.K = y.TrusteeKey
LEFT JOIN cl c2 ON t.ObjKey IS NOT NULL AND c2.K = t.ObjKey
) y LEFT JOIN Mailbox_Entity me ON me.MailboxKey = y.MailboxKey;

-- The four paths to a mailbox and whether each was read (round 16, ask 53): one row per path. A need that says "this figure rests on Full Access" tests the row of that path.
--   Path        Mailbox (Full Access and the other mailbox rights), SendAs, SendOnBehalf, Folder (folder sharing): the values of Mailbox_Access.Path
--   PathLabel   the path in words; Feed the feed that reads it (Send on Behalf is read with the mailbox list)
--   Collected   complete (the feed has a complete load), partial (no complete load, a partial one with rows) or none (never attempted, failed, abandoned or only running)
--   Read        1 when Collected is complete, else 0. A visit feed that has a complete load may still have visited only some mailboxes: Mailbox_AccessSummary.PathsRead says it per mailbox.
DROP VIEW IF EXISTS Mailbox_PathState;
CREATE VIEW Mailbox_PathState AS
WITH p(Ord, Path, PathLabel, Feed) AS (VALUES (1, 'Mailbox', 'Full Access', 'exo-mailbox-permissions'), (2, 'SendAs', 'Send As', 'exo-recipient-permissions'), (3, 'SendOnBehalf', 'Send on Behalf', 'exo-mailboxes'), (4, 'Folder', 'folder permissions', 'exo-mailbox-folder-permissions'))
SELECT p.Ord AS Ord, p.Path AS Path, p.PathLabel AS PathLabel, p.Feed AS Feed,
       CASE WHEN EXISTS (SELECT 1 FROM "Load" AS l WHERE l.Feed = p.Feed AND l.Status = 'Complete') THEN 'complete'
            WHEN EXISTS (SELECT 1 FROM "Load" AS l WHERE l.Feed = p.Feed AND l.Status = 'Partial' AND COALESCE(l."Rows", 0) > 0) THEN 'partial' ELSE 'none' END AS Collected,
       CASE WHEN EXISTS (SELECT 1 FROM "Load" AS l WHERE l.Feed = p.Feed AND l.Status = 'Complete') THEN 1 ELSE 0 END AS "Read"
FROM p;

-- One row per mailbox with how many people can reach it, per path. People = distinct resolved trustees (TrusteeId); routine entries (the mailbox's
-- own account, system accounts, inherited entries), Deny entries and entries that are not access (IsAccess = 0) are not counted. Everyone and
-- Anonymous folder entries are not people: they are counted apart (EveryoneShares).
--   FullAccess, SendAs, SendOnBehalf, FolderShares   people per path; Delegates = distinct people over all paths whose account is enabled or not known; DisabledDelegates = the people with a disabled account, counted apart (they are not delegates who can use the mailbox).
--   FullAccessRead   1 when the mailbox is of a type the Full Access feed reads (shared, room, equipment, scheduling) and that feed has read it
--                    (Exo_MailboxPermissionVisit State Active). A user mailbox has FullAccess 0 because it is not read, not because nobody has it.
--   FolderRead       1 when the folder feed has read the mailbox.
--   AccessStatus     'Has delegates', 'No delegates' (every path read, nobody on any path), 'Only disabled delegates' (everybody who has access has a disabled account), 'Not read yet' (a mailbox of a type that is read, no row yet),
--                    'Full Access not collected' (a user mailbox with no delegate on the paths that are collected: Full Access is not collected for user mailboxes, so Send As, Send on Behalf and folder shares are all that is known; it does NOT say nobody has Full Access).
--   ManyDelegates    1 when Delegates reaches LargeDelegateCount (default 25).
--   Round 16 (asks 53, 54): a mailbox whose paths were only partly read has no settled status. AccessStatus is 'Partly read' when fewer of the paths that can be read for this mailbox were read than there are
--                    (PathsRead < PathsPossible); the delegates found are still counted (Delegates, FullAccess, SendAs ...). 'Not read yet' stays for a mailbox of a type that Full Access reads that has none of it and no delegate.
--   PathsRead        how many of the four paths were read for this mailbox: Full Access (the mailbox was visited: types it reads only), Send As (the feed has a complete load), Send on Behalf (the mailbox list has a complete
--                    load), folder permissions (the mailbox was visited). PathsPossible 4 for a shared, room, equipment or scheduling mailbox, 3 for the others (Full Access is not collected for them). PathsNotRead names the paths not read.
DROP VIEW IF EXISTS Mailbox_AccessSummary;
CREATE VIEW Mailbox_AccessSummary AS 
SELECT y.*, CASE WHEN y.FolderRead IN (1, '1', 'true', 'True') THEN 'Yes' WHEN y.FolderRead IN (0, '0', 'false', 'False') THEN 'No' ELSE 'Not known' END AS FolderReadLabel, ROUND(y.BytesUsed / 1073741824.0, 2) AS SizeGB, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel,
       y.FullAccessRead + y.FolderRead + CASE WHEN EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'exo-recipient-permissions' AND Status = 'Complete') THEN 1 ELSE 0 END + CASE WHEN EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'exo-mailboxes' AND Status = 'Complete') THEN 1 ELSE 0 END AS PathsRead,
       CASE WHEN y.MailboxType IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') THEN 4 ELSE 3 END AS PathsPossible,
       substr(CASE WHEN y.MailboxType IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') AND y.FullAccessRead = 0 THEN ', Full Access' ELSE '' END || CASE WHEN NOT EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'exo-recipient-permissions' AND Status = 'Complete') THEN ', Send As' ELSE '' END
              || CASE WHEN NOT EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'exo-mailboxes' AND Status = 'Complete') THEN ', Send on Behalf' ELSE '' END || CASE WHEN y.FolderRead = 0 THEN ', folder permissions' ELSE '' END, 3) AS PathsNotRead
FROM (
WITH a AS MATERIALIZED (
         SELECT MailboxKey,
                COUNT(DISTINCT CASE WHEN Path = 'Mailbox' AND AccessRight = 'FullAccess' THEN TrusteeId END) AS FullAccess,
                COUNT(DISTINCT CASE WHEN Path = 'SendAs' THEN TrusteeId END) AS SendAs,
                COUNT(DISTINCT CASE WHEN Path = 'SendOnBehalf' THEN TrusteeId END) AS SendOnBehalf,
                COUNT(DISTINCT CASE WHEN Path = 'Folder' AND TrusteeKind NOT IN ('Everyone', 'Anonymous') THEN TrusteeId END) AS FolderShares,
                COUNT(DISTINCT CASE WHEN TrusteeKind NOT IN ('Everyone', 'Anonymous') AND NOT COALESCE(TrusteeEnabled IN (0, '0', 'false', 'False'), 0) THEN TrusteeId END) AS Delegates,
                COUNT(DISTINCT CASE WHEN TrusteeKind NOT IN ('Everyone', 'Anonymous') AND COALESCE(TrusteeEnabled IN (0, '0', 'false', 'False'), 0) THEN TrusteeId END) AS DisabledDelegates,
                SUM(CASE WHEN Path = 'Folder' AND TrusteeKind IN ('Everyone', 'Anonymous') THEN 1 ELSE 0 END) AS EveryoneShares
         FROM Mailbox_Access
         WHERE IsRoutine = 0 AND IsDeny = 0 AND IsAccess = 1
         GROUP BY MailboxKey)
SELECT
    i.MailboxKey, i.UserPrincipalName, i.DisplayName, i.MailboxType, i.Kind, i.Department,
    COALESCE(a.FullAccess, 0) AS FullAccess, COALESCE(a.SendAs, 0) AS SendAs, COALESCE(a.SendOnBehalf, 0) AS SendOnBehalf, COALESCE(a.FolderShares, 0) AS FolderShares,
    COALESCE(a.Delegates, 0) AS Delegates, COALESCE(a.DisabledDelegates, 0) AS DisabledDelegates, COALESCE(a.EveryoneShares, 0) AS EveryoneShares,
    CASE WHEN i.MailboxType IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') AND v.State = 'Active' THEN 1 ELSE 0 END AS FullAccessRead,
    CASE WHEN fv.State = 'Active' THEN 1 ELSE 0 END AS FolderRead,
    CASE WHEN (CASE WHEN i.MailboxType IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') AND v.State = 'Active' THEN 1 ELSE 0 END + CASE WHEN fv.State = 'Active' THEN 1 ELSE 0 END + CASE WHEN EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'exo-recipient-permissions' AND Status = 'Complete') THEN 1 ELSE 0 END + CASE WHEN EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'exo-mailboxes' AND Status = 'Complete') THEN 1 ELSE 0 END) < (CASE WHEN i.MailboxType IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') THEN 4 ELSE 3 END) THEN CASE WHEN i.MailboxType IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') AND COALESCE(v.State, '') <> 'Active' AND COALESCE(a.Delegates, 0) = 0 THEN 'Not read yet' ELSE 'Partly read' END
         WHEN COALESCE(a.Delegates, 0) > 0 THEN 'Has delegates'
         WHEN i.MailboxType NOT IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') THEN 'Full Access not collected'
         WHEN COALESCE(a.DisabledDelegates, 0) > 0 THEN 'Only disabled delegates'
         ELSE 'No delegates' END AS AccessStatus,
    CASE WHEN COALESCE(a.Delegates, 0) >= st.LargeDelegateCount THEN 1 ELSE 0 END AS ManyDelegates,
    i.BytesUsed, i.ReportLastActivity, i.ReportAsOfUtc, i.StatsLastActivity, i.DaysSinceActivity, i.ActivityStatus, i.Created, i.AgeDays
FROM Mailbox_Inventory i
CROSS JOIN Mailbox_Setting st
LEFT JOIN a ON a.MailboxKey = i.MailboxKey
LEFT JOIN Exo_MailboxPermissionVisit_Current v ON v.Mailbox = i.UserPrincipalName COLLATE NOCASE
LEFT JOIN Exo_FolderPermissionVisit_Current fv ON fv.Mailbox = i.UserPrincipalName COLLATE NOCASE
) y LEFT JOIN Mailbox_Entity me ON me.MailboxKey = y.MailboxKey;

-- One row per trustee (resolved person, or the written text when nothing resolved): how many mailboxes the trustee can reach. PathsRead (0 to 4) and PathsNotRead (in words) say how many of the four paths were read at all (Mailbox_PathState): the counts are of the paths that were read. Counts are
-- distinct mailboxes and cover access entries only (not routine, not Deny, IsAccess = 1); Everyone, Anonymous, the mailbox itself and system accounts
-- are not trustees here.
--   FullAccessMailboxes, SendAsMailboxes, SendOnBehalfMailboxes, FolderMailboxes   per path.
--   CanReadMailboxes   mailboxes the trustee can read: Full Access, or a folder entry of level Read or above (Edit, Owner). The headline of "who can read the most mailboxes".
--   Mailboxes          distinct mailboxes over all paths; SharedMailboxes and UserMailboxes the same split by the mailbox's type.
--   ManyMailboxes      1 when CanReadMailboxes reaches LargeTrusteeCount (default 25).
--   Only mailboxes the mailbox feed knows are counted in SharedMailboxes / UserMailboxes; Full Access is collected for shared, room, equipment and
--   scheduling mailboxes only, so a trustee's reach into user mailboxes is Send As, Send on Behalf and folder sharing.
DROP VIEW IF EXISTS Mailbox_Trustee;
CREATE VIEW Mailbox_Trustee AS 
SELECT y.*, CASE WHEN y.AccountEnabled IN (1, '1', 'true', 'True') THEN 'Enabled' WHEN y.AccountEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Not known' END AS AccountEnabledLabel,
       CASE WHEN y.TrusteeKind = 'Deleted account' THEN 'Deleted account' ELSE y.TrusteeName END AS TrusteeNameShown,
       (SELECT SUM("Read") FROM Mailbox_PathState) AS PathsRead, (SELECT group_concat(PathLabel, ', ') FROM (SELECT PathLabel FROM Mailbox_PathState WHERE "Read" = 0 ORDER BY Ord)) AS PathsNotRead
FROM (
SELECT
    a.TrusteeId, MIN(a.TrusteeName) AS TrusteeName, MIN(a.TrusteeKind) AS TrusteeKind, MIN(a.TrusteeDepartment) AS Department, MIN(a.TrusteeClass) AS TrusteeClass,
    MIN(a.TrusteeEnabled) AS AccountEnabled,
    COUNT(DISTINCT CASE WHEN a.Path = 'Mailbox' AND a.AccessRight = 'FullAccess' THEN a.MailboxKey END) AS FullAccessMailboxes,
    COUNT(DISTINCT CASE WHEN a.Path = 'SendAs' THEN a.MailboxKey END) AS SendAsMailboxes,
    COUNT(DISTINCT CASE WHEN a.Path = 'SendOnBehalf' THEN a.MailboxKey END) AS SendOnBehalfMailboxes,
    COUNT(DISTINCT CASE WHEN a.Path = 'Folder' THEN a.MailboxKey END) AS FolderMailboxes,
    COUNT(DISTINCT CASE WHEN (a.Path = 'Mailbox' AND a.AccessRight = 'FullAccess') OR (a.Path = 'Folder' AND a.LevelRank >= 4) THEN a.MailboxKey END) AS CanReadMailboxes,
    COUNT(DISTINCT a.MailboxKey) AS Mailboxes,
    COUNT(DISTINCT CASE WHEN a.MailboxType = 'SharedMailbox' THEN a.MailboxKey END) AS SharedMailboxes,
    COUNT(DISTINCT CASE WHEN a.MailboxType = 'UserMailbox' THEN a.MailboxKey END) AS UserMailboxes,
    CASE WHEN COUNT(DISTINCT CASE WHEN (a.Path = 'Mailbox' AND a.AccessRight = 'FullAccess') OR (a.Path = 'Folder' AND a.LevelRank >= 4) THEN a.MailboxKey END) >= (SELECT LargeTrusteeCount FROM Mailbox_Setting) THEN 1 ELSE 0 END AS ManyMailboxes
FROM Mailbox_Access a
WHERE a.IsRoutine = 0 AND a.IsDeny = 0 AND a.IsAccess = 1 AND a.TrusteeKind NOT IN ('Everyone', 'Anonymous')
GROUP BY a.TrusteeId
) y ;

-- Shared mailboxes nobody has access to: AccessStatus 'No delegates' (Full Access read, no person on Full Access, Send As, Send on Behalf or
-- folder sharing) among mailboxes of Kind Shared. A shared mailbox the Full Access feed has not read yet is not listed (it says 'Not read yet' in
-- Mailbox_AccessSummary). Since round 16 a mailbox is 'No delegates' only when every path was read (Full Access, Send As, Send on Behalf and the folder permissions of this mailbox): a mailbox whose folders were not read yet says 'Partly read' and is not listed. The Send As feed counts as one of the paths: a shared mailbox is 'No delegates' only when that feed has a complete load too (without it "nobody" would be an empty list, not a fact); until then it says 'Not read yet'.
DROP VIEW IF EXISTS Mailbox_SharedNoDelegate;
CREATE VIEW Mailbox_SharedNoDelegate AS 
SELECT y.*, CASE WHEN y.FolderRead IN (1, '1', 'true', 'True') THEN 'Yes' WHEN y.FolderRead IN (0, '0', 'false', 'False') THEN 'No' ELSE 'Not known' END AS FolderReadLabel, ROUND(y.BytesUsed / 1073741824.0, 2) AS SizeGB
FROM (
SELECT MailboxKey, UserPrincipalName, DisplayName, Department, Created, AgeDays, BytesUsed, ReportLastActivity, ReportAsOfUtc, StatsLastActivity, DaysSinceActivity, ActivityStatus, FolderRead, EveryoneShares
FROM Mailbox_AccessSummary
WHERE Kind = 'Shared' AND AccessStatus = 'No delegates'
) y ;

-- Mailboxes with no activity for UnusedDays (default 90) or none on record (Mailbox_Inventory.ActivityStatus = 'Unused'). A mailbox no source has
-- data for says 'No data' and is not listed. It reads Mailbox_Inventory only (no access data), so it stays cheap; who can still reach an unused
-- mailbox is in Mailbox_AccessSummary (join on MailboxKey).
DROP VIEW IF EXISTS Mailbox_Unused;
CREATE VIEW Mailbox_Unused AS
SELECT MailboxKey, UserPrincipalName, DisplayName, MailboxType, Kind, Department, Created, AgeDays, BytesUsed, ReportLastActivity, ReportAsOfUtc, ReportLagDays, StatsLastActivity, DaysSinceActivity, UnusedDays
FROM Mailbox_Inventory
WHERE ActivityStatus = 'Unused';

-- Mailboxes that have used at least QuotaWarnPercent (default 90) of their prohibit-send quota (Mailbox_Inventory.QuotaStatus).
DROP VIEW IF EXISTS Mailbox_NearQuota;
CREATE VIEW Mailbox_NearQuota AS 
SELECT y.*, ROUND(y.BytesUsed / 1073741824.0, 2) AS SizeGB, ROUND(y.QuotaBytes / 1073741824.0, 2) AS QuotaGB
FROM (
SELECT MailboxKey, UserPrincipalName, DisplayName, MailboxType, Kind, Department, BytesUsed, QuotaBytes, PercentOfQuota, ItemCount, SizeSource, HasArchive, ReportLastActivity, ReportAsOfUtc, ActivityStatus, QuotaWarnPercent
FROM Mailbox_Inventory WHERE QuotaStatus = 'Near or over quota'
) y ;

-- Trustees that point at something that is not a working account: one row per access entry (not routine, not Deny, IsAccess = 1) whose trustee is
--   'Deleted account'      an SID: the account was deleted and its entry stayed;
--   'Disabled account'     resolved to a directory user whose account is disabled;
--   'Name not found'       no user or mailbox has this name (a group, a contact or a removed account: groups are not expanded here);
--   'Ambiguous name'       more than one object has this name.
DROP VIEW IF EXISTS Mailbox_OrphanTrustee;
CREATE VIEW Mailbox_OrphanTrustee AS 
SELECT y.*, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel,
       CASE WHEN y.Reason = 'Deleted account' THEN 'Deleted account' ELSE y.TrusteeName END AS TrusteeNameShown
FROM (
SELECT
    CASE WHEN TrusteeKind = 'Deleted account' THEN 'Deleted account'
         WHEN TrusteeKind = 'Not matched' THEN 'Name not found'
         WHEN TrusteeKind = 'Ambiguous' THEN 'Ambiguous name'
         ELSE 'Disabled account' END AS Reason,
    PathLabel, MailboxKey, UserPrincipalName, MailboxName, MailboxType, TrusteeText, TrusteeId, TrusteeName, AccessRight
FROM Mailbox_Access
WHERE IsRoutine = 0 AND IsDeny = 0 AND IsAccess = 1
  AND (TrusteeKind IN ('Deleted account', 'Not matched', 'Ambiguous') OR (TrusteeEnabled IN (0, '0', 'false', 'False') AND TrusteeKind IN ('User', 'Guest user')))
) y LEFT JOIN Mailbox_Entity me ON me.MailboxKey = y.MailboxKey;

-- Trustees outside the organisation: one row per access entry (not routine, not Deny, IsAccess = 1) where the trustee
--   'Guest account'          is a directory guest (user type Guest, or #EXT# in the user principal name);
--   'External folder user'   is marked External in the folder entry (UserType from Get-EXOMailboxFolderPermission; VERIFY ON TENANT);
--   'Foreign address'        was written (or, for a folder entry, has the address) as an address whose domain is not the domain of any mailbox of the tenant (a heuristic: a second accepted
--                            domain that no mailbox uses shows up here too).
DROP VIEW IF EXISTS Mailbox_ExternalTrustee;
CREATE VIEW Mailbox_ExternalTrustee AS 
SELECT y.*, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel
FROM (
WITH d AS MATERIALIZED (SELECT DISTINCT lower(substr(PrimarySmtpAddress, instr(PrimarySmtpAddress, '@') + 1)) AS Domain FROM Exo_Mailbox_Current WHERE PrimarySmtpAddress LIKE '%@%')
SELECT
    CASE WHEN a.TrusteeKind = 'Guest user' THEN 'Guest account' WHEN lower(COALESCE(a.FolderUserType, '')) = 'external' THEN 'External folder user' ELSE 'Foreign address' END AS Reason,
    a.PathLabel, a.MailboxKey, a.UserPrincipalName, a.MailboxName, a.MailboxType, a.TrusteeText, a.TrusteeId, a.TrusteeName, a.AccessRight
FROM Mailbox_Access a
WHERE a.IsRoutine = 0 AND a.IsDeny = 0 AND a.IsAccess = 1
  AND (a.TrusteeKind = 'Guest user' OR lower(COALESCE(a.FolderUserType, '')) = 'external'
       OR (a.TrusteeKind = 'Not matched' AND a.TrusteeId LIKE '%@%' AND lower(substr(a.TrusteeId, instr(a.TrusteeId, '@') + 1)) NOT IN (SELECT Domain FROM d)))
) y LEFT JOIN Mailbox_Entity me ON me.MailboxKey = y.MailboxKey;

-- Folders shared with everyone in the organisation (Default) at Limited details or above, or with anyone (Anonymous) at Free/busy or above.
-- One row per mailbox, folder and entry. Exposure: 'Content can be read or changed' (Create only, Read, Edit, Owner), 'Subject and place visible'
-- (Limited details), 'Free/busy only' (Anonymous only). An entry of an ordinary person is not here: see Mailbox_Access, Path Folder.
DROP VIEW IF EXISTS Mailbox_FolderAnonymous;
CREATE VIEW Mailbox_FolderAnonymous AS 
SELECT y.*, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel
FROM (
SELECT
    s.MailboxKey, s.Mailbox AS UserPrincipalName, COALESCE(mb.DisplayName, s.Mailbox) AS MailboxName, mb.RecipientTypeDetails AS MailboxType,
    s.FolderType, s.FolderPath,
    CASE WHEN s.TrusteeKey = 'anonymous' THEN 'Anonymous' ELSE 'Everyone in the organisation' END AS SharedWith,
    s.Level, s.LevelRank, s.Roles,
    CASE WHEN s.LevelRank >= 3 THEN 'Content can be read or changed' WHEN s.LevelRank = 2 THEN 'Subject and place visible' ELSE 'Free/busy only' END AS Exposure
FROM Mailbox_FolderShare s
LEFT JOIN Exo_Mailbox_Current mb ON mb.UserPrincipalName = s.Mailbox COLLATE NOCASE
WHERE (s.TrusteeKey = 'default' AND s.LevelRank >= 2) OR (s.TrusteeKey = 'anonymous' AND s.LevelRank >= 1)
) y LEFT JOIN Mailbox_Entity me ON me.MailboxKey = y.MailboxKey;

-- What changed between the two newest complete loads of each feed: access gained and lost. One row per entry; Path says which feed.
-- Each path uses the two newest complete loads of its own feed (LoadedUtc and PreviousLoadedUtc are those loads' ends). With one complete load there
-- is no earlier one and the view has no rows. Change is 'Gained' (in the newest load, not in the one before) or 'Lost' (the other way).
--   Mailbox      by mailbox, user and right (FullAccess, ChangePermission, ChangeOwner); a visit feed: compared only for mailboxes read in both loads.
--   SendAs       by mailbox identity and trustee (the identity is matched to a mailbox by user principal name or primary address, else shown as written).
--   SendOnBehalf by mailbox and listed trustee (exo-mailboxes loads).
--   Folder       by mailbox, folder, user and rights; a visit feed: compared only for mailboxes read in both loads.
-- Entries of the mailbox's own account and system accounts, inherited entries and Deny entries are left out; trustees are as written (not resolved).
-- PathsRead (0 to 4) and PathsNotRead (in words, NULL when all four were read): how many of the four paths have a complete load at all (Mailbox_PathState), the same on every row.
DROP VIEW IF EXISTS Mailbox_AccessChange;
CREATE VIEW Mailbox_AccessChange AS
WITH lm AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'exo-mailboxes' AND Status = 'Complete') WHERE NewBase = 0),
     lr AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'exo-recipient-permissions' AND Status = 'Complete') WHERE NewBase = 0),
     lp AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'exo-mailbox-permissions' AND Status = 'Complete') WHERE NewBase = 0),
     lf AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'exo-mailbox-folder-permissions' AND Status = 'Complete') WHERE NewBase = 0),
     mc AS MATERIALIZED (SELECT (SELECT LoadId FROM lm WHERE Rn = 1) AS N, (SELECT EndedUtc FROM lm WHERE Rn = 1) AS NE, (SELECT LoadId FROM lm WHERE Rn = 2) AS P, (SELECT EndedUtc FROM lm WHERE Rn = 2) AS PE),
     rc AS MATERIALIZED (SELECT (SELECT LoadId FROM lr WHERE Rn = 1) AS N, (SELECT EndedUtc FROM lr WHERE Rn = 1) AS NE, (SELECT LoadId FROM lr WHERE Rn = 2) AS P, (SELECT EndedUtc FROM lr WHERE Rn = 2) AS PE),
     pc AS MATERIALIZED (SELECT (SELECT LoadId FROM lp WHERE Rn = 1) AS N, (SELECT EndedUtc FROM lp WHERE Rn = 1) AS NE, (SELECT LoadId FROM lp WHERE Rn = 2) AS P, (SELECT EndedUtc FROM lp WHERE Rn = 2) AS PE),
     fc AS MATERIALIZED (SELECT (SELECT LoadId FROM lf WHERE Rn = 1) AS N, (SELECT EndedUtc FROM lf WHERE Rn = 1) AS NE, (SELECT LoadId FROM lf WHERE Rn = 2) AS P, (SELECT EndedUtc FROM lf WHERE Rn = 2) AS PE),
     -- mailbox permissions
     pv AS MATERIALIZED (SELECT lower(trim(n.Mailbox)) AS k FROM Exo_MailboxPermissionVisit n JOIN Exo_MailboxPermissionVisit o ON o.Mailbox = n.Mailbox COLLATE NOCASE
                         WHERE n._LoadId = (SELECT N FROM pc) AND o._LoadId = (SELECT P FROM pc) AND n.State = 'Active' AND o.State = 'Active'),
     pn AS MATERIALIZED (SELECT lower(trim(p.Mailbox)) || '|' || lower(trim(p."User")) || '|' || lower(r.value) AS k, p.Mailbox AS Mailbox, trim(p."User") AS Trustee, r.value AS AccessRight
                         FROM Exo_MailboxPermission p, json_each(CASE WHEN json_valid(p.AccessRights) THEN p.AccessRights ELSE json_array(p.AccessRights) END) r
                         WHERE p._LoadId = (SELECT N FROM pc) AND (SELECT P FROM pc) IS NOT NULL AND lower(trim(p.Mailbox)) IN (SELECT k FROM pv)
                           AND r.value IN ('FullAccess', 'ChangePermission', 'ChangeOwner') AND lower(CAST(p.IsInherited AS TEXT)) NOT IN ('1', 'true') AND lower(CAST(p.Deny AS TEXT)) NOT IN ('1', 'true')
                           AND lower(trim(p."User")) NOT LIKE 'nt authority\%' AND lower(trim(p."User")) NOT LIKE 'nt service\%' AND lower(trim(p."User")) NOT LIKE 'builtin\%' AND lower(trim(p."User")) <> 'self'),
     pp AS MATERIALIZED (SELECT lower(trim(p.Mailbox)) || '|' || lower(trim(p."User")) || '|' || lower(r.value) AS k, p.Mailbox AS Mailbox, trim(p."User") AS Trustee, r.value AS AccessRight
                         FROM Exo_MailboxPermission p, json_each(CASE WHEN json_valid(p.AccessRights) THEN p.AccessRights ELSE json_array(p.AccessRights) END) r
                         WHERE p._LoadId = (SELECT P FROM pc) AND lower(trim(p.Mailbox)) IN (SELECT k FROM pv)
                           AND r.value IN ('FullAccess', 'ChangePermission', 'ChangeOwner') AND lower(CAST(p.IsInherited AS TEXT)) NOT IN ('1', 'true') AND lower(CAST(p.Deny AS TEXT)) NOT IN ('1', 'true')
                           AND lower(trim(p."User")) NOT LIKE 'nt authority\%' AND lower(trim(p."User")) NOT LIKE 'nt service\%' AND lower(trim(p."User")) NOT LIKE 'builtin\%' AND lower(trim(p."User")) <> 'self'),
     -- Send As
     sn AS MATERIALIZED (SELECT lower(trim("Identity")) || '|' || lower(trim(Trustee)) AS k, "Identity" AS Mailbox, trim(Trustee) AS Trustee
                         FROM Exo_RecipientPermission WHERE _LoadId = (SELECT N FROM rc) AND (SELECT P FROM rc) IS NOT NULL AND "Identity" IS NOT NULL AND Trustee IS NOT NULL
                           AND lower(COALESCE(AccessControlType, '')) <> 'deny' AND lower(CAST(IsInherited AS TEXT)) NOT IN ('1', 'true') AND (AccessRights IS NULL OR instr(lower(AccessRights), 'sendas') > 0)
                           AND lower(trim(Trustee)) NOT LIKE 'nt authority\%' AND lower(trim(Trustee)) NOT LIKE 'nt service\%' AND lower(trim(Trustee)) NOT LIKE 'builtin\%' AND lower(trim(Trustee)) <> 'self'),
     sp AS MATERIALIZED (SELECT lower(trim("Identity")) || '|' || lower(trim(Trustee)) AS k, "Identity" AS Mailbox, trim(Trustee) AS Trustee
                         FROM Exo_RecipientPermission WHERE _LoadId = (SELECT P FROM rc) AND "Identity" IS NOT NULL AND Trustee IS NOT NULL
                           AND lower(COALESCE(AccessControlType, '')) <> 'deny' AND lower(CAST(IsInherited AS TEXT)) NOT IN ('1', 'true') AND (AccessRights IS NULL OR instr(lower(AccessRights), 'sendas') > 0)
                           AND lower(trim(Trustee)) NOT LIKE 'nt authority\%' AND lower(trim(Trustee)) NOT LIKE 'nt service\%' AND lower(trim(Trustee)) NOT LIKE 'builtin\%' AND lower(trim(Trustee)) <> 'self'),
     -- Send on Behalf
     bn AS MATERIALIZED (SELECT lower(trim(m.UserPrincipalName)) || '|' || lower(trim(j.value)) AS k, m.UserPrincipalName AS Mailbox, trim(j.value) AS Trustee
                         FROM Exo_Mailbox m, json_each(CASE WHEN json_valid(m.GrantSendOnBehalfTo) THEN m.GrantSendOnBehalfTo ELSE '[]' END) j
                         WHERE m._LoadId = (SELECT N FROM mc) AND (SELECT P FROM mc) IS NOT NULL AND m.GrantSendOnBehalfTo LIKE '%"%' AND j.type = 'text' AND trim(j.value) <> ''),
     bp AS MATERIALIZED (SELECT lower(trim(m.UserPrincipalName)) || '|' || lower(trim(j.value)) AS k, m.UserPrincipalName AS Mailbox, trim(j.value) AS Trustee
                         FROM Exo_Mailbox m, json_each(CASE WHEN json_valid(m.GrantSendOnBehalfTo) THEN m.GrantSendOnBehalfTo ELSE '[]' END) j
                         WHERE m._LoadId = (SELECT P FROM mc) AND m.GrantSendOnBehalfTo LIKE '%"%' AND j.type = 'text' AND trim(j.value) <> ''),
     -- folder sharing
     fv AS MATERIALIZED (SELECT lower(trim(n.Mailbox)) AS k FROM Exo_FolderPermissionVisit n JOIN Exo_FolderPermissionVisit o ON o.Mailbox = n.Mailbox COLLATE NOCASE
                         WHERE n._LoadId = (SELECT N FROM fc) AND o._LoadId = (SELECT P FROM fc) AND n.State = 'Active' AND o.State = 'Active'),
     fn AS MATERIALIZED (SELECT lower(trim(Mailbox)) || '|' || lower(COALESCE(FolderId, FolderPath, '')) || '|' || lower(trim("User")) || '|' || lower(AccessRights) AS k, Mailbox AS Mailbox, trim("User") AS Trustee,
                                COALESCE(FolderType, '') || ' ' || COALESCE(FolderPath, '') || ': ' || replace(replace(replace(replace(AccessRights, '["', ''), '"]', ''), '","', ', '), '[]', '') AS Detail
                         FROM Exo_FolderPermission WHERE _LoadId = (SELECT N FROM fc) AND (SELECT P FROM fc) IS NOT NULL AND AccessRights IS NOT NULL AND AccessRights NOT IN ('["None"]', '[]', '', 'None')
                           AND "User" IS NOT NULL AND lower(trim(Mailbox)) IN (SELECT k FROM fv)),
     fp AS MATERIALIZED (SELECT lower(trim(Mailbox)) || '|' || lower(COALESCE(FolderId, FolderPath, '')) || '|' || lower(trim("User")) || '|' || lower(AccessRights) AS k, Mailbox AS Mailbox, trim("User") AS Trustee,
                                COALESCE(FolderType, '') || ' ' || COALESCE(FolderPath, '') || ': ' || replace(replace(replace(replace(AccessRights, '["', ''), '"]', ''), '","', ', '), '[]', '') AS Detail
                         FROM Exo_FolderPermission WHERE _LoadId = (SELECT P FROM fc) AND AccessRights IS NOT NULL AND AccessRights NOT IN ('["None"]', '[]', '', 'None')
                           AND "User" IS NOT NULL AND lower(trim(Mailbox)) IN (SELECT k FROM fv)),
     d AS (
         SELECT pc.N AS LoadId, pc.NE AS LoadedUtc, pc.P AS PreviousLoadId, pc.PE AS PreviousLoadedUtc, 'Gained' AS Change, 'Mailbox' AS Path, pn.Mailbox AS Mailbox, pn.Trustee AS Trustee, pn.AccessRight AS AccessRight, NULL AS Detail
         FROM pc CROSS JOIN pn WHERE pn.k NOT IN (SELECT k FROM pp)
         UNION ALL SELECT pc.N, pc.NE, pc.P, pc.PE, 'Lost', 'Mailbox', pp.Mailbox, pp.Trustee, pp.AccessRight, NULL
         FROM pc CROSS JOIN pp WHERE pp.k NOT IN (SELECT k FROM pn) AND pc.N IS NOT NULL AND pc.P IS NOT NULL
         UNION ALL SELECT rc.N, rc.NE, rc.P, rc.PE, 'Gained', 'SendAs', sn.Mailbox, sn.Trustee, 'SendAs', NULL
         FROM rc CROSS JOIN sn WHERE sn.k NOT IN (SELECT k FROM sp)
         UNION ALL SELECT rc.N, rc.NE, rc.P, rc.PE, 'Lost', 'SendAs', sp.Mailbox, sp.Trustee, 'SendAs', NULL
         FROM rc CROSS JOIN sp WHERE sp.k NOT IN (SELECT k FROM sn) AND rc.N IS NOT NULL AND rc.P IS NOT NULL
         UNION ALL SELECT mc.N, mc.NE, mc.P, mc.PE, 'Gained', 'SendOnBehalf', bn.Mailbox, bn.Trustee, 'SendOnBehalf', NULL
         FROM mc CROSS JOIN bn WHERE bn.k NOT IN (SELECT k FROM bp)
         UNION ALL SELECT mc.N, mc.NE, mc.P, mc.PE, 'Lost', 'SendOnBehalf', bp.Mailbox, bp.Trustee, 'SendOnBehalf', NULL
         FROM mc CROSS JOIN bp WHERE bp.k NOT IN (SELECT k FROM bn) AND mc.N IS NOT NULL AND mc.P IS NOT NULL
         UNION ALL SELECT fc.N, fc.NE, fc.P, fc.PE, 'Gained', 'Folder', fn.Mailbox, fn.Trustee, 'Folder', fn.Detail
         FROM fc CROSS JOIN fn WHERE fn.k NOT IN (SELECT k FROM fp)
         UNION ALL SELECT fc.N, fc.NE, fc.P, fc.PE, 'Lost', 'Folder', fp.Mailbox, fp.Trustee, 'Folder', fp.Detail
         FROM fc CROSS JOIN fp WHERE fp.k NOT IN (SELECT k FROM fn) AND fc.N IS NOT NULL AND fc.P IS NOT NULL)
SELECT d.LoadId, d.LoadedUtc, d.PreviousLoadId, d.PreviousLoadedUtc, d.Change, d.Path,
       CASE d.Path WHEN 'Mailbox' THEN 'Mailbox permission' WHEN 'SendAs' THEN 'Send As' WHEN 'SendOnBehalf' THEN 'Send on Behalf' ELSE 'Folder sharing' END AS PathLabel,
       lower(trim(COALESCE(mb.UserPrincipalName, mb2.UserPrincipalName, d.Mailbox))) AS MailboxKey, COALESCE(mb.UserPrincipalName, mb2.UserPrincipalName, d.Mailbox) AS UserPrincipalName, COALESCE(mb.DisplayName, mb2.DisplayName, d.Mailbox) AS MailboxName, d.Trustee, d.AccessRight, d.Detail,
       (SELECT SUM("Read") FROM Mailbox_PathState) AS PathsRead, (SELECT group_concat(PathLabel, ', ') FROM (SELECT PathLabel FROM Mailbox_PathState WHERE "Read" = 0 ORDER BY Ord)) AS PathsNotRead
FROM d LEFT JOIN Exo_Mailbox_Current mb ON mb.UserPrincipalName = d.Mailbox COLLATE NOCASE
LEFT JOIN Exo_Mailbox_Current mb2 ON mb.UserPrincipalName IS NULL AND mb2.PrimarySmtpAddress = d.Mailbox COLLATE NOCASE;

-- The headline numbers of the data as it is now: one row.
--   Mailboxes and by Kind: UserMailboxes, SharedMailboxes, RoomMailboxes, EquipmentMailboxes.
--   Access counts are mailbox-and-person pairs over access entries (not routine, not Deny, IsAccess = 1), distinct per path: FullAccessPairs,
--   SendAsPairs, SendOnBehalfPairs, FolderPairs; Trustees = distinct people (Mailbox_Trustee); MaxCanRead = the most mailboxes one trustee can read;
--   ManyMailboxTrustees = trustees at LargeTrusteeCount or more.
--   SharedNoDelegate, SharedNotRead (shared mailboxes whose access paths were not all read: status Not read yet or Partly read), Unused, NearQuota, ManyDelegateMailboxes (Delegates >= LargeDelegateCount),
--   OrphanEntries (rows of Mailbox_OrphanTrustee), ExternalEntries (rows of Mailbox_ExternalTrustee), OpenFolders (rows of Mailbox_FolderAnonymous).
-- The numbers are the counts of the views of the same names; this view reads Mailbox_Access once, so it repeats their rules instead of reading them
-- (tests\Test-MailboxReport.ps1 checks that each number equals the count of its view).
-- Not collected is not zero (round 15): a column that counts what a feed read is NULL while that feed has no completed load (never attempted, failed, only running), never 0. 18 of the 20 columns rest on a feed that way; the feeds each column rests on were found by making each feed of the pack never attempted in turn (tests\Test-NeverAttempted.ps1).
DROP VIEW IF EXISTS Mailbox_Counter;
CREATE VIEW Mailbox_Counter AS
WITH cm AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN Feed = 'exo-mailbox-folder-permissions' THEN Collected = 'none' END), 1) AS F1, COALESCE(MAX(CASE WHEN Feed = 'exo-mailbox-permissions' THEN Collected = 'none' END), 1) AS F2, COALESCE(MAX(CASE WHEN Feed = 'exo-mailboxes' THEN Collected = 'none' END), 1) AS F3, COALESCE(MAX(CASE WHEN Feed = 'exo-recipient-permissions' THEN Collected = 'none' END), 1) AS F4, COALESCE(MAX(CASE WHEN Feed = 'graph-report-mailbox-usage' THEN Collected = 'none' END), 1) AS F5 FROM Mgg_PackFreshness WHERE Pack = 'mailboxes' AND Feed IS NOT NULL),
     cb AS MATERIALIZED (
WITH st AS MATERIALIZED (SELECT * FROM Mailbox_Setting),
     i AS MATERIALIZED (SELECT MailboxKey, UserPrincipalName, MailboxType, Kind, ActivityStatus, QuotaStatus FROM Mailbox_Inventory),
     d AS MATERIALIZED (SELECT DISTINCT lower(substr(PrimarySmtpAddress, instr(PrimarySmtpAddress, '@') + 1)) AS Domain FROM Exo_Mailbox_Current WHERE PrimarySmtpAddress LIKE '%@%'),
     a AS MATERIALIZED (SELECT Path, AccessRight, LevelRank, MailboxKey, TrusteeId, TrusteeText, TrusteeKind, TrusteeEnabled, FolderUserType
                        FROM Mailbox_Access WHERE IsRoutine = 0 AND IsDeny = 0 AND IsAccess = 1),
     g AS MATERIALIZED (SELECT Path, MailboxKey, TrusteeId, TrusteeKind, TrusteeText, TrusteeEnabled, FolderUserType,
                               MAX(CASE WHEN (Path = 'Mailbox' AND AccessRight = 'FullAccess') OR (Path = 'Folder' AND LevelRank >= 4) THEN 1 ELSE 0 END) AS Reads
                        FROM a GROUP BY Path, MailboxKey, TrusteeId, TrusteeKind, TrusteeText, TrusteeEnabled, FolderUserType),
     ia AS MATERIALIZED (SELECT COUNT(*) AS Mailboxes, COALESCE(SUM(Kind = 'User'), 0) AS Users, COALESCE(SUM(Kind = 'Shared'), 0) AS Shared, COALESCE(SUM(Kind = 'Room'), 0) AS Rooms,
                                COALESCE(SUM(Kind = 'Equipment'), 0) AS Equipment, COALESCE(SUM(ActivityStatus = 'Unused'), 0) AS Unused, COALESCE(SUM(QuotaStatus = 'Near or over quota'), 0) AS NearQuota FROM i),
     pa AS MATERIALIZED (SELECT COUNT(DISTINCT CASE WHEN Path = 'Mailbox' THEN MailboxKey || '|' || TrusteeId END) AS FullAccess, COUNT(DISTINCT CASE WHEN Path = 'SendAs' THEN MailboxKey || '|' || TrusteeId END) AS SendAs,
                                COUNT(DISTINCT CASE WHEN Path = 'SendOnBehalf' THEN MailboxKey || '|' || TrusteeId END) AS SendOnBehalf, COUNT(DISTINCT CASE WHEN Path = 'Folder' THEN MailboxKey || '|' || TrusteeId END) AS Folders,
                                COALESCE(SUM(CASE WHEN TrusteeKind IN ('Deleted account', 'Not matched', 'Ambiguous') OR (TrusteeEnabled IN (0, '0', 'false', 'False') AND TrusteeKind IN ('User', 'Guest user')) THEN 1 ELSE 0 END), 0) AS Orphans,
                                COALESCE(SUM(CASE WHEN TrusteeKind = 'Guest user' OR lower(COALESCE(FolderUserType, '')) = 'external'
                                                       OR (TrusteeKind = 'Not matched' AND TrusteeId LIKE '%@%' AND lower(substr(TrusteeId, instr(TrusteeId, '@') + 1)) NOT IN (SELECT Domain FROM d)) THEN 1 ELSE 0 END), 0) AS Externals
                         FROM a WHERE TrusteeKind NOT IN ('Everyone', 'Anonymous')),
     ta AS MATERIALIZED (SELECT COUNT(*) AS Trustees, COALESCE(MAX(Can), 0) AS MaxCan, COALESCE(SUM(CASE WHEN Can >= (SELECT LargeTrusteeCount FROM st) THEN 1 ELSE 0 END), 0) AS Many
                         FROM (SELECT TrusteeId, SUM(Reads) AS Can FROM (SELECT TrusteeId, MailboxKey, MAX(Reads) AS Reads FROM g WHERE TrusteeKind NOT IN ('Everyone', 'Anonymous') GROUP BY TrusteeId, MailboxKey) GROUP BY TrusteeId)),
     sa AS MATERIALIZED (SELECT COALESCE(SUM(CASE WHEN x.Kind = 'Shared' AND x.Status = 'No delegates' THEN 1 ELSE 0 END), 0) AS NoDelegate, COALESCE(SUM(CASE WHEN x.Kind = 'Shared' AND x.Status IN ('Not read yet', 'Partly read') THEN 1 ELSE 0 END), 0) AS NotRead,
                                COALESCE(SUM(CASE WHEN x.Delegates >= (SELECT LargeDelegateCount FROM st) THEN 1 ELSE 0 END), 0) AS Many
                         FROM (SELECT i.Kind, COALESCE(m.Delegates, 0) - COALESCE(m.Dis, 0) AS Delegates,
                                      CASE WHEN (CASE WHEN i.MailboxType IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') AND v.State = 'Active' THEN 1 ELSE 0 END + CASE WHEN fv.State = 'Active' THEN 1 ELSE 0 END + CASE WHEN EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'exo-recipient-permissions' AND Status = 'Complete') THEN 1 ELSE 0 END + CASE WHEN EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'exo-mailboxes' AND Status = 'Complete') THEN 1 ELSE 0 END) < (CASE WHEN i.MailboxType IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') THEN 4 ELSE 3 END) THEN CASE WHEN i.MailboxType IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') AND COALESCE(v.State, '') <> 'Active' AND COALESCE(m.Delegates, 0) - COALESCE(m.Dis, 0) = 0 THEN 'Not read yet' ELSE 'Partly read' END
                                           WHEN COALESCE(m.Delegates, 0) - COALESCE(m.Dis, 0) > 0 THEN 'Has delegates'
                                           WHEN i.MailboxType NOT IN ('SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox') THEN 'Full Access not collected'
                                           WHEN COALESCE(m.Dis, 0) > 0 THEN 'Only disabled delegates'
                                           ELSE 'No delegates' END AS Status
                               FROM i LEFT JOIN (SELECT MailboxKey, COUNT(DISTINCT TrusteeId) AS Delegates, COUNT(DISTINCT CASE WHEN COALESCE(TrusteeEnabled IN (0, '0', 'false', 'False'), 0) THEN TrusteeId END) AS Dis FROM g WHERE TrusteeKind NOT IN ('Everyone', 'Anonymous') GROUP BY MailboxKey) m ON m.MailboxKey = i.MailboxKey
                               LEFT JOIN Exo_MailboxPermissionVisit_Current v ON v.Mailbox = i.UserPrincipalName COLLATE NOCASE
                               LEFT JOIN Exo_FolderPermissionVisit_Current fv ON fv.Mailbox = i.UserPrincipalName COLLATE NOCASE) x)
SELECT ia.Mailboxes, ia.Users AS UserMailboxes, ia.Shared AS SharedMailboxes, ia.Rooms AS RoomMailboxes, ia.Equipment AS EquipmentMailboxes,
       pa.FullAccess AS FullAccessPairs, pa.SendAs AS SendAsPairs, pa.SendOnBehalf AS SendOnBehalfPairs, pa.Folders AS FolderPairs,
       ta.Trustees, ta.MaxCan AS MaxCanRead, ta.Many AS ManyMailboxTrustees,
       sa.NoDelegate AS SharedNoDelegate, sa.NotRead AS SharedNotRead, ia.Unused, ia.NearQuota, sa.Many AS ManyDelegateMailboxes,
       pa.Orphans AS OrphanEntries, pa.Externals AS ExternalEntries,
       (SELECT COUNT(*) FROM Mailbox_FolderAnonymous) AS OpenFolders
FROM ia CROSS JOIN pa CROSS JOIN ta CROSS JOIN sa
)
SELECT CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."Mailboxes" END AS "Mailboxes",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."UserMailboxes" END AS "UserMailboxes",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."SharedMailboxes" END AS "SharedMailboxes",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."RoomMailboxes" END AS "RoomMailboxes",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."EquipmentMailboxes" END AS "EquipmentMailboxes",
       CASE WHEN cm.F2 = 1 THEN NULL ELSE cb."FullAccessPairs" END AS "FullAccessPairs",
       CASE WHEN cm.F4 = 1 THEN NULL ELSE cb."SendAsPairs" END AS "SendAsPairs",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."SendOnBehalfPairs" END AS "SendOnBehalfPairs",
       CASE WHEN cm.F1 = 1 THEN NULL ELSE cb."FolderPairs" END AS "FolderPairs",
       cb."Trustees" AS "Trustees",
       cb."MaxCanRead" AS "MaxCanRead",
       cb."ManyMailboxTrustees" AS "ManyMailboxTrustees",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 OR cm.F3 = 1 OR cm.F4 = 1 THEN NULL ELSE cb."SharedNoDelegate" END AS "SharedNoDelegate",
       cb."SharedNotRead" AS "SharedNotRead",
       CASE WHEN cm.F3 = 1 OR cm.F5 = 1 THEN NULL ELSE cb."Unused" END AS "Unused",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."NearQuota" END AS "NearQuota",
       CASE WHEN cm.F2 = 1 OR cm.F3 = 1 THEN NULL ELSE cb."ManyDelegateMailboxes" END AS "ManyDelegateMailboxes",
       cb."OrphanEntries" AS "OrphanEntries",
       cb."ExternalEntries" AS "ExternalEntries",
       CASE WHEN cm.F1 = 1 THEN NULL ELSE cb."OpenFolders" END AS "OpenFolders"
FROM cb CROSS JOIN cm;

-- The headline numbers per complete load, to chart history. Long form: one row per load, subject and metric. The numbers are those that one load
-- of one feed can give on its own; trustees are as written, not resolved, and routine entries (NT AUTHORITY, SELF, inherited) are left out.
-- Numbers that need several feeds at one moment (people, orphans, unused) are not rebuilt per load: see Mailbox_Counter for the latest values.
--   Subject 'Mailboxes'      load of exo-mailboxes: Count, Shared mailboxes
--   Subject 'Send As'        load of exo-recipient-permissions: Entries
--   Subject 'Full Access'    load of exo-mailbox-permissions (a visit): Entries, Mailboxes read (the entries are those of the mailboxes that load read)
--   Subject 'Folder sharing' load of exo-mailbox-folder-permissions (a visit): Entries (levels above None), Mailboxes read
--   Subject 'Usage report'   load of graph-report-mailbox-usage: Mailboxes in the report, No activity for UnusedDays (days counted to the report's own refresh date, never to the end of the load)
DROP VIEW IF EXISTS Mailbox_CounterHistory;
CREATE VIEW Mailbox_CounterHistory AS
WITH lm AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'exo-mailboxes' AND Status = 'Complete'),
     lr AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'exo-recipient-permissions' AND Status = 'Complete'),
     lp AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'exo-mailbox-permissions' AND Status = 'Complete'),
     lf AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'exo-mailbox-folder-permissions' AND Status = 'Complete'),
     lu AS MATERIALIZED (SELECT LoadId, EndedUtc, (SELECT MAX(substr(Report_Refresh_Date, 1, 10)) FROM Report_MailboxUsageDetail WHERE _LoadId = Load.LoadId) AS AsOf FROM Load WHERE Feed = 'graph-report-mailbox-usage' AND Status = 'Complete'),
     mx AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N, SUM(CASE WHEN RecipientTypeDetails = 'SharedMailbox' THEN 1 ELSE 0 END) AS Shared FROM Exo_Mailbox GROUP BY _LoadId),
     rx AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N FROM Exo_RecipientPermission
                         WHERE lower(COALESCE(AccessControlType, '')) <> 'deny' AND lower(CAST(IsInherited AS TEXT)) NOT IN ('1', 'true') AND lower(trim(Trustee)) NOT LIKE 'nt authority\%' AND lower(trim(Trustee)) <> 'self' GROUP BY _LoadId),
     px AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N FROM Exo_MailboxPermission
                         WHERE instr(AccessRights, 'FullAccess') > 0 AND lower(CAST(Deny AS TEXT)) NOT IN ('1', 'true') AND lower(CAST(IsInherited AS TEXT)) NOT IN ('1', 'true')
                           AND lower(trim("User")) NOT LIKE 'nt authority\%' AND lower(trim("User")) <> 'self' GROUP BY _LoadId),
     pv AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N FROM Exo_MailboxPermissionVisit WHERE State = 'Active' GROUP BY _LoadId),
     fx AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N FROM Exo_FolderPermission WHERE AccessRights IS NOT NULL AND AccessRights NOT IN ('["None"]', '[]', '', 'None') GROUP BY _LoadId),
     fv AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N FROM Exo_FolderPermissionVisit WHERE State = 'Active' GROUP BY _LoadId),
     ux AS MATERIALIZED (SELECT r._LoadId AS LoadId, COUNT(*) AS N,
                                SUM(CASE WHEN r.Last_Activity_Date IS NULL OR trim(r.Last_Activity_Date) = '' OR julianday(COALESCE(NULLIF(substr(r.Report_Refresh_Date, 1, 10), ''), l.AsOf)) - julianday(substr(r.Last_Activity_Date, 1, 10)) > (SELECT UnusedDays FROM Mailbox_Setting) THEN 1 ELSE 0 END) AS Inactive
                         FROM Report_MailboxUsageDetail r JOIN lu l ON l.LoadId = r._LoadId GROUP BY r._LoadId)
SELECT lm.LoadId, lm.EndedUtc AS LoadedUtc, 'Mailboxes' AS Subject, 'Count' AS Metric, COALESCE(mx.N, 0) AS Value FROM lm LEFT JOIN mx ON mx.LoadId = lm.LoadId
UNION ALL SELECT lm.LoadId, lm.EndedUtc, 'Mailboxes', 'Shared mailboxes', COALESCE(mx.Shared, 0) FROM lm LEFT JOIN mx ON mx.LoadId = lm.LoadId
UNION ALL SELECT lr.LoadId, lr.EndedUtc, 'Send As', 'Entries', COALESCE(rx.N, 0) FROM lr LEFT JOIN rx ON rx.LoadId = lr.LoadId
UNION ALL SELECT lp.LoadId, lp.EndedUtc, 'Full Access', 'Entries', COALESCE(px.N, 0) FROM lp LEFT JOIN px ON px.LoadId = lp.LoadId
UNION ALL SELECT lp.LoadId, lp.EndedUtc, 'Full Access', 'Mailboxes read', COALESCE(pv.N, 0) FROM lp LEFT JOIN pv ON pv.LoadId = lp.LoadId
UNION ALL SELECT lf.LoadId, lf.EndedUtc, 'Folder sharing', 'Entries', COALESCE(fx.N, 0) FROM lf LEFT JOIN fx ON fx.LoadId = lf.LoadId
UNION ALL SELECT lf.LoadId, lf.EndedUtc, 'Folder sharing', 'Mailboxes read', COALESCE(fv.N, 0) FROM lf LEFT JOIN fv ON fv.LoadId = lf.LoadId
UNION ALL SELECT lu.LoadId, lu.EndedUtc, 'Usage report', 'Mailboxes in the report', COALESCE(ux.N, 0) FROM lu LEFT JOIN ux ON ux.LoadId = lu.LoadId
UNION ALL SELECT lu.LoadId, lu.EndedUtc, 'Usage report', 'No activity for the unused limit', COALESCE(ux.Inactive, 0) FROM lu LEFT JOIN ux ON ux.LoadId = lu.LoadId;

-- ================================================================ the contract views (docs\reports.md, "The findings loop", "The ownership contract", docs\entity-dimension.md)
-- The rules of Mailbox_Action, one row each, with the switch and the priority after the setup table Setup_MailboxRule (Rule, Enabled, Priority; Enabled observe: evaluated and recorded, not in Mailbox_Action).
--   SHARED-NO-DELEGATE   a shared mailbox whose Full Access was read and that nobody can reach on any path (Mailbox_SharedNoDelegate).
--   ORPHAN-TRUSTEE       a mailbox with an access entry for a deleted or disabled account, or a name that matches nobody (Mailbox_OrphanTrustee).
--   EXTERNAL-TRUSTEE     a mailbox with an access entry for a guest, an external folder user or a foreign address (Mailbox_ExternalTrustee).
--   FOLDER-ANONYMOUS     a mailbox with a folder whose content anyone in the organisation, or anyone at all, can read or change (Mailbox_FolderAnonymous, Exposure 'Content can be read or changed').
--   UNUSED               a mailbox whose usage report shows no use for UnusedDays before its refresh date (Mailbox_Unused). Check first: signals, not proof.
--   NEAR-QUOTA           a mailbox that used QuotaWarnPercent of its send quota (Mailbox_NearQuota).
-- WHO OWNS A MAILBOX is not collected: the delegates (people with access) are not owners, and a shared mailbox may have nobody who answers for it, which is itself a state (SHARED-NO-DELEGATE says
-- that nobody can reach it; whether anyone is responsible is not in the data). So this pack offers findings and entities, and no Mailbox_Ownership view.
DROP VIEW IF EXISTS Mailbox_Rule;
CREATE VIEW Mailbox_Rule AS 
SELECT y.*, CASE WHEN y.Enabled IN (1, '1', 'true', 'True') THEN 'Yes' WHEN y.Enabled IN (0, '0', 'false', 'False') THEN 'No' ELSE 'Not known' END AS EnabledLabel
FROM (
WITH d(Rule, Title, DefaultPriority, DefaultEnabled) AS (VALUES
        ('FOLDER-ANONYMOUS',   'A folder is open to everyone in the organisation, or to anyone without signing in',             1, 1),
        ('SHARED-NO-DELEGATE', 'Shared mailbox nobody can access',                      2, 1),
        ('ORPHAN-TRUSTEE',     'Access for a deleted, disabled or unknown account',     2, 1),
        ('EXTERNAL-TRUSTEE',   'Access for a guest or an external address',             2, 1),
        ('UNUSED',             'No use in the usage report',                            3, 1),
        ('NEAR-QUOTA',         'Near its send quota',                                   3, 1)),
     s AS MATERIALIZED (SELECT upper(trim(Rule)) AS R, lower(trim(CAST(Enabled AS TEXT))) AS Sv, CASE WHEN trim(CAST(Priority AS TEXT)) IN ('1', '2', '3') THEN CAST(trim(Priority) AS INTEGER) END AS P FROM Setup_MailboxRule),
     b AS (SELECT d.Rule, d.Title,
                  COALESCE(s.P, d.DefaultPriority) AS Priority,
                  COALESCE(CASE WHEN s.Sv IN ('1', 'yes', 'true', 'on', 'observe') THEN 1 WHEN s.Sv IN ('0', 'no', 'false', 'off') THEN 0 END, d.DefaultEnabled) AS Enabled,
                  CASE WHEN s.R IS NOT NULL THEN 'Setup' ELSE 'Default' END AS Source, s.Sv AS Sv
           FROM d LEFT JOIN (SELECT R, MIN(Sv) AS Sv, MIN(P) AS P FROM s GROUP BY R) s ON s.R = d.Rule)
SELECT Rule, Title, Priority, Enabled, Source,
       CASE WHEN Enabled = 0 THEN 'Off' WHEN Sv = 'observe' THEN 'Observe' WHEN Sv IN ('1', 'yes', 'true', 'on') THEN 'On' WHEN Rule IN () THEN 'Observe' ELSE 'On' END AS Mode
FROM b
) y ;

-- Every finding, one row per mailbox and rule (the contract columns). ObjectKey is the OBJECT ID of the mailbox's directory object in lower case (the key Mailbox_ObjectEntity and the engine's
-- entity view use), the mailbox key (its address in lower case) when Exchange gave no object id; ObjectName is the display name, the address is in Detail. A rule that has several entries
-- for one mailbox (several trustees, several folders) gives one finding that counts them.
DROP VIEW IF EXISTS Mailbox_ActionAll;
CREATE VIEW Mailbox_ActionAll AS
WITH inv AS MATERIALIZED (SELECT MailboxKey, UserPrincipalName, COALESCE(NULLIF(DisplayName, ''), UserPrincipalName) AS Name, COALESCE(NULLIF(ObjectId, ''), MailboxKey) AS K,
                                 ReportLastActivity, ReportAsOfUtc, DaysSinceActivity, PercentOfQuota
                          FROM Mailbox_Inventory),
     k AS (
        SELECT 'SHARED-NO-DELEGATE' AS Rule, i.K AS ObjectKey, i.Name AS ObjectName,
               'Shared mailbox ' || i.UserPrincipalName || ': Full Access was read and nobody has access on any path.' AS Detail,
               'Check first: find out whether the mail in it is still needed or held, and who answers for it. Then give it a responsible person and delegates, or decide about it. Signals, not proof.' AS WhatToDo
        FROM Mailbox_SharedNoDelegate s JOIN inv i ON i.MailboxKey = s.MailboxKey
        UNION ALL SELECT 'ORPHAN-TRUSTEE', i.K, i.Name,
               i.UserPrincipalName || ': ' || COUNT(*) || ' access entr' || CASE WHEN COUNT(*) = 1 THEN 'y' ELSE 'ies' END || ' for accounts that are deleted, disabled or match nobody (' || group_concat(DISTINCT t.Reason) || ').',
               'Check first whether the entry is still needed by a process or a person, then remove the access of the accounts that are gone.'
        FROM Mailbox_OrphanTrustee t JOIN inv i ON i.MailboxKey = t.MailboxKey GROUP BY i.K, i.Name, i.UserPrincipalName
        UNION ALL SELECT 'EXTERNAL-TRUSTEE', i.K, i.Name,
               i.UserPrincipalName || ': ' || COUNT(*) || ' access entr' || CASE WHEN COUNT(*) = 1 THEN 'y' ELSE 'ies' END || ' for a guest or an address outside the organisation (' || group_concat(DISTINCT t.Reason) || ').',
               'Check first with the mailbox owner or the person who asked for it that the external access is still wanted; remove it if not.'
        FROM Mailbox_ExternalTrustee t JOIN inv i ON i.MailboxKey = t.MailboxKey GROUP BY i.K, i.Name, i.UserPrincipalName
        UNION ALL SELECT 'FOLDER-ANONYMOUS', i.K, i.Name,
               i.UserPrincipalName || ': ' || COUNT(*) || ' folder' || CASE WHEN COUNT(*) = 1 THEN '' ELSE 's' END || ' whose content can be read or changed by ' || group_concat(DISTINCT lower(f.SharedWith)) || '.',
               'Check first why the folder was opened (a calendar shared on purpose is common). Remove the entry if it is not intended.'
        FROM Mailbox_FolderAnonymous f JOIN inv i ON i.MailboxKey = f.MailboxKey WHERE f.Exposure = 'Content can be read or changed' GROUP BY i.K, i.Name, i.UserPrincipalName
        UNION ALL SELECT 'UNUSED', i.K, i.Name,
               i.UserPrincipalName || ': ' || CASE WHEN u.ReportLastActivity IS NULL THEN 'the usage report lists it with no activity' ELSE 'no use since ' || u.ReportLastActivity || ' (' || COALESCE(u.DaysSinceActivity, 0) || ' days before the report of ' || COALESCE(u.ReportAsOfUtc, 'an unknown date') || ')' END || '.',
               'Check first: ask who uses it and whether it is held or shared. Signals, not proof: use of a mailbox by a process or a forwarder may not show in the report.'
        FROM Mailbox_Unused u JOIN inv i ON i.MailboxKey = u.MailboxKey
        UNION ALL SELECT 'NEAR-QUOTA', i.K, i.Name,
               i.UserPrincipalName || ': ' || ROUND(q.PercentOfQuota, 1) || ' percent of the send quota is used.',
               'Ask the user to clean the mailbox, or raise the quota or add an archive.'
        FROM Mailbox_NearQuota q JOIN inv i ON i.MailboxKey = q.MailboxKey)
SELECT 'mailboxes' AS Pack, r.Rule, r.Priority, 'Mailbox' AS ObjectType, k.ObjectKey, k.ObjectName, k.Detail, k.WhatToDo, r.Title AS RuleTitle
FROM k JOIN Mailbox_Rule r ON r.Rule = k.Rule AND r.Enabled = 1
WHERE r.Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'mailboxes' AND State = 'Not collected');

-- The open list: the findings of the rules that are on (not observed). The eight columns are the contract's.
DROP VIEW IF EXISTS Mailbox_Action;
CREATE VIEW Mailbox_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo,
       -- The last three columns: RuleTitle (Mailbox_Rule.Title), and EntityLabel and EntityGroupLabel of the mailbox (Mailbox_ObjectEntity; '7 Unknown' when it has none).
       a.RuleTitle AS RuleTitle, COALESCE(e.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(e.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel
FROM Mailbox_ActionAll AS a
LEFT JOIN Mailbox_Rule AS rt ON rt.Rule = a.Rule
LEFT JOIN Mailbox_ObjectEntity AS e ON e.ObjectKey = a.ObjectKey
WHERE COALESCE(rt.Mode, '') <> 'Observe'
  -- an active exception (Setup_Exception) accepts the finding: not one to do, as in the engine's open list (Mgg_Action); it stays in <Prefix>_ActionAll and in the exception lists (round 16, ask 49)
  AND NOT EXISTS (SELECT 1 FROM Mgg_ExceptionActive AS e WHERE e.Pack = a.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = a.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = a.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND a.ObjectName LIKE e.LikePattern ESCAPE '\')));

-- Which entity (organisational unit) each mailbox belongs to (docs\entity-dimension.md). One row per mailbox, keyed like Mailbox_ActionAll (the object id).
--   1 an exception (Setup_EntityException, ObjectType Mailbox, ObjectKey the object id)                      Confidence '1 Set explicitly'
--   2 the Department of the account behind the mailbox, when Setup_EntityMap (Kind UserAttribute) maps it    '2 Own attribute'
--   6 the account has a department and the map does not know it                                              '6 Unmapped'
--   7 nothing answers: a shared, room or equipment mailbox has no account of its own, or the account has no department   '7 Unknown'
-- Only the Department attribute is read here (the identity pack reads the attribute that the entity setting names); set an exception for a mailbox that has to follow another rule.
DROP VIEW IF EXISTS Mailbox_ObjectEntity;
CREATE VIEW Mailbox_ObjectEntity AS
WITH se AS MATERIALIZED (SELECT lower(trim(Entity)) AS K, MIN(trim(Entity)) AS Entity, MIN(NULLIF(trim(EntityGroup), '')) AS EntityGroup FROM Setup_Entity
                         WHERE NULLIF(trim(Entity), '') IS NOT NULL GROUP BY lower(trim(Entity))),
     am AS MATERIALIZED (SELECT lower(trim(Value)) AS K, MIN(trim(Entity)) AS Entity FROM Setup_EntityMap
                         WHERE lower(trim(Kind)) = 'userattribute' AND NULLIF(trim(Value), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL GROUP BY lower(trim(Value))),
     ex AS MATERIALIZED (SELECT K, Entity, DecidedBy, DecidedOn, Note FROM
                           (SELECT lower(trim(ObjectKey)) AS K, trim(Entity) AS Entity, NULLIF(trim(DecidedBy), '') AS DecidedBy, NULLIF(trim(DecidedOn), '') AS DecidedOn, NULLIF(trim(Note), '') AS Note,
                                   ROW_NUMBER() OVER (PARTITION BY lower(trim(ObjectKey)) ORDER BY COALESCE(trim(DecidedOn), '') DESC, rowid DESC) AS rn
                            FROM Setup_EntityException
                            WHERE lower(trim(ObjectType)) = 'mailbox' AND NULLIF(trim(ObjectKey), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL) WHERE rn = 1),
     m AS (SELECT COALESCE(NULLIF(ObjectId, ''), MailboxKey) AS K, COALESCE(NULLIF(DisplayName, ''), UserPrincipalName) AS Name, NULLIF(trim(Department), '') AS Dept FROM Mailbox_Inventory),
     a AS (SELECT m.*, x.Entity AS ExE, x.DecidedBy, x.DecidedOn, x.Note, am.Entity AS AtE FROM m LEFT JOIN ex x ON x.K = m.K LEFT JOIN am ON am.K = lower(m.Dept)),
     r AS (SELECT a.*, COALESCE(a.ExE, a.AtE) AS Raw, CASE WHEN a.ExE IS NOT NULL THEN 1 WHEN a.AtE IS NOT NULL THEN 2 WHEN a.Dept IS NOT NULL THEN 6 ELSE 7 END AS Rank FROM a)
SELECT 'mailboxes' AS Pack, 'Mailbox' AS ObjectType, r.K AS ObjectKey, r.Name AS ObjectName,
       CASE WHEN r.Rank <= 2 THEN COALESCE(se.Entity, r.Raw) END AS Entity,
       CASE WHEN r.Rank <= 2 THEN se.EntityGroup END AS EntityGroup,
       CASE r.Rank WHEN 1 THEN '1 Set explicitly' WHEN 2 THEN '2 Own attribute' WHEN 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS Confidence,
       CASE WHEN r.Rank = 1 THEN 'Setup_EntityException' ELSE 'Department of the account' END AS Source,
       CASE WHEN r.Rank = 1 THEN 'decided' || COALESCE(' by ' || r.DecidedBy, '') || COALESCE(' on ' || r.DecidedOn, '') || COALESCE(': ' || r.Note, '')
            WHEN r.Rank = 2 THEN 'Department = ' || r.Dept
            WHEN r.Rank = 6 THEN r.Dept
            ELSE 'no account with a department behind this mailbox' END AS Detail,
       CASE WHEN r.Rank <= 2 THEN COALESCE(se.EntityGroup, '(no group)') WHEN r.Rank = 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS EntityGroupLabel,
       CASE WHEN r.Rank <= 2 THEN COALESCE(se.Entity, r.Raw) WHEN r.Rank = 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS EntityLabel
FROM r LEFT JOIN se ON se.K = lower(trim(r.Raw));

-- The entity of each mailbox by its mailbox key (the address in lower case), the join key of the access views (Mailbox_ObjectEntity is keyed by the object id). One row per mailbox of Mailbox_Inventory.
--   EntityLabel, EntityGroupLabel   as in Mailbox_ObjectEntity; '7 Unknown' when the entity dimension has no row for the mailbox. Kept right after Mailbox_ObjectEntity, before the views that carry the two labels.
DROP VIEW IF EXISTS Mailbox_Entity;
CREATE VIEW Mailbox_Entity AS
SELECT i.MailboxKey AS MailboxKey, COALESCE(e.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(e.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel
FROM Mailbox_Inventory i LEFT JOIN Mailbox_ObjectEntity e ON e.ObjectKey = COALESCE(NULLIF(i.ObjectId, ''), i.MailboxKey);

-- ===== Status, verdict and pack status (the trio every pack carries: docs\reports.md, "Status and verdict views") =====

-- One row: how current the data behind the mailboxes pack is and whether the customer setup it reads is filled, in the shape of Licence_PackStatus (no money). From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness: the time that counts for "data as of" is the END of the newest complete load (Feed_DataFreshness.LastCompleteEndedUtc).
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc, FeedCount, FeedsNotFresh, FeedsNeverCompleted, DataAsOfSentence   as in Licence_PackStatus (a feed that never completed is counted, named, and never read as fresh)
--   SetupCount, SetupFilled, HasSetup, SetupNote   the customer setup tables this pack reads that the customer is expected to fill: how many, how many hold a row, 1 when at least one does, and the sentence ('Not set up: ...' names the empty ones; 'No customer setup is needed for this pack.' without any)
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS Mailbox_PackStatus;
CREATE VIEW Mailbox_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'mailboxes' AND p.Feed IS NOT NULL),
     a AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN State <> 'Fresh' THEN 1 ELSE 0 END), 0) AS K, MIN(E) AS O, MAX(E) AS W, COUNT(E) AS Done, COALESCE(SUM(CASE WHEN E IS NULL AND C = 'partial' THEN 1 ELSE 0 END), 0) AS Part FROM f),
     o AS MATERIALIZED (SELECT MIN(Feed) AS Feed FROM f WHERE E = (SELECT O FROM a)),
     nv AS MATERIALIZED (SELECT group_concat(Feed, ', ' ORDER BY Feed) AS Names FROM (SELECT Feed FROM f WHERE E IS NULL AND C <> 'partial' ORDER BY Feed LIMIT 3)),
     st AS MATERIALIZED (SELECT 'MailboxTrusteeClass' AS Name, (SELECT COUNT(*) FROM Setup_MailboxTrusteeClass WHERE NULLIF(trim(Trustee), '') IS NOT NULL) > 0 AS Filled),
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
-- One row per topic of the mailboxes pack in the house shape of Licence_Status: Pack, Topic, Title, Sentence (ready to show), State ('good', 'warn', 'crit' or 'neutral'), Figure (the number the sentence is about; NULL when none), Unit, Ord, Note.
-- Every topic tests the feed or feeds ITS figure comes from, in this order: collected? then set up? then judge. A topic that cannot be judged (not collected, not set up, not comparable yet) is 'neutral' with Figure and Unit both NULL and the reason in the Sentence: never 0, never 'good'.
-- A topic that is only partly collected may keep its Figure when its Sentence says what the figure covers and what is missing; its Note is then 'partial' and its State is never 'good'. Unit is NULL whenever Figure is NULL.
-- Topics, in Ord order: overview, actions, access, shared-no-delegate, orphan-access, outside, open-folders, reach, unused, quota, changes, data-age, setup.
-- Counts come from the kept counter and action views of the pack; the data age and the setup sentence from Mailbox_PackStatus (read once). Whole-tenant figures; no filter context exists in a view.
-- A signal is a thing to look at, not proof; no topic names the person who did something.
DROP VIEW IF EXISTS Mailbox_Status;
CREATE VIEW Mailbox_Status AS
WITH c AS MATERIALIZED (SELECT * FROM Mailbox_Counter),
     ac AS MATERIALIZED (SELECT COUNT(*) AS AcN, COALESCE(SUM(CASE WHEN Priority = 1 THEN 1 ELSE 0 END), 0) AS AcP FROM Mailbox_Action),
     ps AS MATERIALIZED (SELECT FeedCount AS PsN, FeedsNotFresh AS PsK, OldestCompleteUtc AS PsO, FeedsNeverCompleted AS PsV, SetupCount AS PsSc, SetupFilled AS PsSf, SetupNote AS PsSn FROM Mailbox_PackStatus),
     pk AS MATERIALIZED (SELECT Feed, Tables, Collected FROM Mgg_PackFreshness WHERE Pack = 'mailboxes' AND Feed IS NOT NULL),
     cl AS MATERIALIZED (SELECT ',' || COALESCE(group_concat(Tables, ','), '') || ',' AS L FROM (SELECT p.Tables AS Tables FROM pk p WHERE p.Collected = 'complete')),
     fl AS MATERIALIZED (SELECT (instr(L, ',exo_mailbox,') > 0) AS HasMb, (instr(L, ',exo_mailboxpermission,') > 0 OR instr(L, ',exo_recipientpermission,') > 0 OR instr(L, ',exo_folderpermission,') > 0) AS HasAcc, (instr(L, ',exo_mailboxpermission,') > 0) AS HasFull, (instr(L, ',exo_recipientpermission,') > 0) AS HasSend, (instr(L, ',exo_folderpermission,') > 0) AS HasFolder, (instr(L, ',report_mailboxusagedetail,') > 0) AS HasUse, (instr(L, ',exo_mailboxstatistics,') > 0 OR instr(L, ',report_mailboxusagedetail,') > 0) AS HasQuota, (instr(L, ',entra_user,') > 0) AS HasUser FROM cl),
     lb AS MATERIALIZED (SELECT d.Feed AS Feed, d.N AS N, l.IsBaseline AS B FROM (SELECT Feed, COUNT(*) AS N, MAX(LoadId) AS Mx FROM "Load" WHERE Status = 'Complete' AND Feed IN ('exo-mailboxes', 'exo-recipient-permissions', 'exo-mailbox-permissions', 'exo-mailbox-folder-permissions') GROUP BY Feed) d JOIN "Load" l ON l.LoadId = d.Mx),
     ch AS MATERIALIZED (SELECT COALESCE(SUM(Feed = 'exo-mailboxes' AND N >= 2 AND B = 0), 0) AS CmB, COALESCE(SUM(Feed = 'exo-recipient-permissions' AND N >= 2 AND B = 0), 0) AS CmS, COALESCE(SUM(Feed = 'exo-mailbox-permissions' AND N >= 2 AND B = 0), 0) AS CmF, COALESCE(SUM(Feed = 'exo-mailbox-folder-permissions' AND N >= 2 AND B = 0), 0) AS CmO, (SELECT COUNT(*) FROM Mailbox_AccessChange) AS ChN FROM lb),
     x AS MATERIALIZED (SELECT * FROM c CROSS JOIN ac CROSS JOIN ps CROSS JOIN fl CROSS JOIN ch),
     o AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12), (13)),
     s AS MATERIALIZED (SELECT 'mailboxes' AS Pack,
       CASE o.column1
         WHEN 1 THEN 'overview'
         WHEN 2 THEN 'actions'
         WHEN 3 THEN 'access'
         WHEN 4 THEN 'shared-no-delegate'
         WHEN 5 THEN 'orphan-access'
         WHEN 6 THEN 'outside'
         WHEN 7 THEN 'open-folders'
         WHEN 8 THEN 'reach'
         WHEN 9 THEN 'unused'
         WHEN 10 THEN 'quota'
         WHEN 11 THEN 'changes'
         WHEN 12 THEN 'data-age'
         WHEN 13 THEN 'setup'
       END AS Topic,
       CASE o.column1
         WHEN 1 THEN 'Mailboxes'
         WHEN 2 THEN 'Open findings'
         WHEN 3 THEN 'Who can open'
         WHEN 4 THEN 'Shared, nobody can open'
         WHEN 5 THEN 'Access to clean up'
         WHEN 6 THEN 'Outside access'
         WHEN 7 THEN 'Folders open to everyone'
         WHEN 8 THEN 'Wide reach'
         WHEN 9 THEN 'Mailboxes without use'
         WHEN 10 THEN 'Size and send limit'
         WHEN 11 THEN 'Access changes'
         WHEN 12 THEN 'Data age'
         WHEN 13 THEN 'Customer setup'
       END AS Title,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasMb THEN printf('%,d', Mailboxes) || CASE WHEN Mailboxes = 1 THEN ' mailbox' ELSE ' mailboxes' END || ': ' || printf('%,d', UserMailboxes) || ' user, ' || printf('%,d', SharedMailboxes) || ' shared, ' || printf('%,d', RoomMailboxes) || ' room, ' || printf('%,d', EquipmentMailboxes) || ' equipment' || CASE WHEN Mailboxes - UserMailboxes - SharedMailboxes - RoomMailboxes - EquipmentMailboxes > 0 THEN ', ' || printf('%,d', Mailboxes - UserMailboxes - SharedMailboxes - RoomMailboxes - EquipmentMailboxes) || ' other' ELSE '' END ELSE 'Mailboxes not collected' END
         WHEN 2 THEN CASE WHEN HasMb THEN printf('%,d', AcN) || CASE WHEN AcN = 1 THEN ' open finding' ELSE ' open findings' END || ', ' || printf('%,d', AcP) || ' priority 1' ELSE 'Open findings not collected (the mailbox list is not collected)' END
         WHEN 3 THEN CASE WHEN HasAcc THEN printf('%,d', Trustees) || CASE WHEN Trustees = 1 THEN ' holder' ELSE ' holders' END || ': ' || printf('%,d', FullAccessPairs) || ' full access, ' || printf('%,d', SendAsPairs) || ' send as, ' || printf('%,d', SendOnBehalfPairs) || ' send on behalf, ' || printf('%,d', FolderPairs) || ' folder' || CASE WHEN HasFull AND HasSend AND HasFolder AND HasMb THEN '' ELSE '; counted from what is collected, not collected: ' || substr(CASE WHEN HasFull THEN '' ELSE ', full access' END || CASE WHEN HasSend THEN '' ELSE ', send as' END || CASE WHEN HasMb THEN '' ELSE ', send on behalf' END || CASE WHEN HasFolder THEN '' ELSE ', folder access' END, 3) END ELSE 'Who can open not collected' END
         WHEN 4 THEN CASE WHEN HasFull AND HasSend AND HasFolder AND HasMb THEN printf('%,d', SharedNoDelegate) || CASE WHEN SharedNoDelegate = 1 THEN ' shared mailbox' ELSE ' shared mailboxes' END || ' nobody can open' || CASE WHEN SharedNotRead > 0 THEN '; ' || printf('%,d', SharedNotRead) || ' not read yet, so not judged' ELSE '' END ELSE CASE WHEN NOT HasMb THEN 'Shared mailboxes with no delegate not collected (the mailbox list is not collected)' WHEN NOT HasFull THEN 'Shared mailboxes with no delegate not collected (full access is not collected)' WHEN NOT HasSend THEN 'Shared mailboxes with no delegate not collected (send as is not collected)' ELSE 'Shared mailboxes with no delegate not collected (folder permissions are not collected)' END END
         WHEN 5 THEN CASE WHEN HasAcc AND HasUser THEN printf('%,d', OrphanEntries) || CASE WHEN OrphanEntries = 1 THEN ' access entry' ELSE ' access entries' END || ' for an account that is gone, disabled or unknown' ELSE 'Access to clean up not collected (the access lists or the user list are not collected)' END
         WHEN 6 THEN CASE WHEN HasAcc AND HasUser THEN printf('%,d', ExternalEntries) || CASE WHEN ExternalEntries = 1 THEN ' access entry' ELSE ' access entries' END || ' for a guest or an outside address' ELSE 'Outside access not collected (the access lists or the user list are not collected)' END
         WHEN 7 THEN CASE WHEN HasFolder THEN printf('%,d', OpenFolders) || CASE WHEN OpenFolders = 1 THEN ' folder is' ELSE ' folders are' END || ' open to everyone or to anyone' ELSE 'Folders open to everyone not collected (folder access is not collected)' END
         WHEN 8 THEN CASE WHEN HasAcc THEN printf('%,d', ManyMailboxTrustees) || CASE WHEN ManyMailboxTrustees = 1 THEN ' holder reaches' ELSE ' holders reach' END || ' many mailboxes; the most is ' || printf('%,d', MaxCanRead) ELSE 'Wide reach not collected' END
         WHEN 9 THEN CASE WHEN HasMb AND HasUse THEN printf('%,d', Unused) || CASE WHEN Unused = 1 THEN ' mailbox shows' ELSE ' mailboxes show' END || ' no use in the usage report' ELSE CASE WHEN NOT HasMb THEN 'Use of mailboxes not collected (the mailbox list is not collected)' ELSE 'Use of mailboxes not collected (the usage report is not collected)' END END
         WHEN 10 THEN CASE WHEN HasMb AND HasQuota THEN printf('%,d', NearQuota) || CASE WHEN NearQuota = 1 THEN ' mailbox is' ELSE ' mailboxes are' END || ' near the send limit' ELSE CASE WHEN NOT HasMb THEN 'Mailbox sizes not collected (the mailbox list is not collected)' ELSE 'Mailbox sizes not collected' END END
         WHEN 11 THEN CASE WHEN CmB + CmS + CmF + CmO > 0 THEN printf('%,d', ChN) || CASE WHEN ChN = 1 THEN ' access change' ELSE ' access changes' END || ' since the previous load' || CASE WHEN CmB > 0 AND CmS > 0 AND CmF > 0 AND CmO > 0 THEN '' ELSE ', in ' || substr(CASE WHEN CmF > 0 THEN ', full access' ELSE '' END || CASE WHEN CmS > 0 THEN ', send as' ELSE '' END || CASE WHEN CmB > 0 THEN ', send on behalf' ELSE '' END || CASE WHEN CmO > 0 THEN ', folder access' ELSE '' END, 3) || '; cannot be compared yet: ' || substr(CASE WHEN CmF > 0 THEN '' ELSE ', full access' END || CASE WHEN CmS > 0 THEN '' ELSE ', send as' END || CASE WHEN CmB > 0 THEN '' ELSE ', send on behalf' END || CASE WHEN CmO > 0 THEN '' ELSE ', folder access' END, 3) END ELSE 'Access changes cannot be compared yet: they need two loads of an access list, and the newest must not be a full reload' END
         WHEN 12 THEN CASE WHEN PsN = 0 THEN 'No source is registered' WHEN PsO IS NULL THEN 'Nothing has been collected yet' WHEN PsK = 0 THEN CASE WHEN PsN = 1 THEN 'The only source is fresh' ELSE 'All ' || PsN || ' sources fresh' END ELSE PsK || ' of ' || PsN || CASE WHEN PsN = 1 THEN ' source' ELSE ' sources' END || ' not fresh' || CASE WHEN PsV > 0 THEN '; ' || PsV || ' never loaded' ELSE '' END END
         WHEN 13 THEN PsSn
       END AS Sentence,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasMb THEN 'neutral' ELSE 'neutral' END
         WHEN 2 THEN CASE WHEN HasMb THEN CASE WHEN AcP > 0 THEN 'crit' WHEN AcN > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 3 THEN CASE WHEN HasAcc THEN 'neutral' ELSE 'neutral' END
         WHEN 4 THEN CASE WHEN HasFull AND HasSend AND HasFolder AND HasMb THEN CASE WHEN (CASE WHEN SharedNotRead > 0 THEN 'partial' END) = 'partial' AND (CASE WHEN SharedNoDelegate > 0 THEN 'warn' ELSE 'good' END) = 'good' THEN 'neutral' ELSE CASE WHEN SharedNoDelegate > 0 THEN 'warn' ELSE 'good' END END ELSE 'neutral' END
         WHEN 5 THEN CASE WHEN HasAcc AND HasUser THEN CASE WHEN OrphanEntries > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 6 THEN CASE WHEN HasAcc AND HasUser THEN CASE WHEN ExternalEntries > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 7 THEN CASE WHEN HasFolder THEN CASE WHEN OpenFolders > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 8 THEN CASE WHEN HasAcc THEN CASE WHEN ManyMailboxTrustees > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 9 THEN CASE WHEN HasMb AND HasUse THEN CASE WHEN Unused > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 10 THEN CASE WHEN HasMb AND HasQuota THEN CASE WHEN NearQuota > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 11 THEN CASE WHEN CmB + CmS + CmF + CmO > 0 THEN 'neutral' ELSE 'neutral' END
         WHEN 12 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN 'neutral' WHEN PsK > 0 OR PsV > 0 THEN 'warn' ELSE 'good' END
         WHEN 13 THEN 'neutral'
       END AS State,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasMb THEN Mailboxes END
         WHEN 2 THEN CASE WHEN HasMb THEN AcN END
         WHEN 3 THEN CASE WHEN HasAcc THEN Trustees END
         WHEN 4 THEN CASE WHEN HasFull AND HasSend AND HasFolder AND HasMb THEN SharedNoDelegate END
         WHEN 5 THEN CASE WHEN HasAcc AND HasUser THEN OrphanEntries END
         WHEN 6 THEN CASE WHEN HasAcc AND HasUser THEN ExternalEntries END
         WHEN 7 THEN CASE WHEN HasFolder THEN OpenFolders END
         WHEN 8 THEN CASE WHEN HasAcc THEN ManyMailboxTrustees END
         WHEN 9 THEN CASE WHEN HasMb AND HasUse THEN Unused END
         WHEN 10 THEN CASE WHEN HasMb AND HasQuota THEN NearQuota END
         WHEN 11 THEN CASE WHEN CmB + CmS + CmF + CmO > 0 THEN ChN END
         WHEN 12 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END
         WHEN 13 THEN CASE WHEN PsSf = 0 THEN NULL ELSE PsSf END
       END AS Figure,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasMb THEN CASE WHEN (Mailboxes) IS NOT NULL THEN 'mailboxes' END END
         WHEN 2 THEN CASE WHEN HasMb THEN CASE WHEN (AcN) IS NOT NULL THEN 'findings' END END
         WHEN 3 THEN CASE WHEN HasAcc THEN CASE WHEN (Trustees) IS NOT NULL THEN 'holders' END END
         WHEN 4 THEN CASE WHEN HasFull AND HasSend AND HasFolder AND HasMb THEN CASE WHEN (SharedNoDelegate) IS NOT NULL THEN 'mailboxes' END END
         WHEN 5 THEN CASE WHEN HasAcc AND HasUser THEN CASE WHEN (OrphanEntries) IS NOT NULL THEN 'entries' END END
         WHEN 6 THEN CASE WHEN HasAcc AND HasUser THEN CASE WHEN (ExternalEntries) IS NOT NULL THEN 'entries' END END
         WHEN 7 THEN CASE WHEN HasFolder THEN CASE WHEN (OpenFolders) IS NOT NULL THEN 'folders' END END
         WHEN 8 THEN CASE WHEN HasAcc THEN CASE WHEN (ManyMailboxTrustees) IS NOT NULL THEN 'holders' END END
         WHEN 9 THEN CASE WHEN HasMb AND HasUse THEN CASE WHEN (Unused) IS NOT NULL THEN 'mailboxes' END END
         WHEN 10 THEN CASE WHEN HasMb AND HasQuota THEN CASE WHEN (NearQuota) IS NOT NULL THEN 'mailboxes' END END
         WHEN 11 THEN CASE WHEN CmB + CmS + CmF + CmO > 0 THEN CASE WHEN (ChN) IS NOT NULL THEN 'changes' END END
         WHEN 12 THEN CASE WHEN (CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END) IS NOT NULL THEN 'sources' END
         WHEN 13 THEN CASE WHEN (CASE WHEN PsSf = 0 THEN NULL ELSE PsSf END) IS NOT NULL THEN 'setup tables' END
       END AS Unit,
       o.column1 AS Ord,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasMb THEN NULL END
         WHEN 2 THEN CASE WHEN HasMb THEN 'Signals, not proof.' END
         WHEN 3 THEN CASE WHEN HasAcc THEN CASE WHEN HasFull AND HasSend AND HasFolder AND HasMb THEN NULL ELSE 'partial' END END
         WHEN 4 THEN CASE WHEN HasFull AND HasSend AND HasFolder AND HasMb THEN CASE WHEN SharedNotRead > 0 THEN 'partial' END END
         WHEN 5 THEN CASE WHEN HasAcc AND HasUser THEN 'Signals, not proof.' END
         WHEN 6 THEN CASE WHEN HasAcc AND HasUser THEN NULL END
         WHEN 7 THEN CASE WHEN HasFolder THEN NULL END
         WHEN 8 THEN CASE WHEN HasAcc THEN NULL END
         WHEN 9 THEN CASE WHEN HasMb AND HasUse THEN 'Signals, not proof.' END
         WHEN 10 THEN CASE WHEN HasMb AND HasQuota THEN NULL END
         WHEN 11 THEN CASE WHEN CmB + CmS + CmF + CmO > 0 THEN CASE WHEN CmB > 0 AND CmS > 0 AND CmF > 0 AND CmO > 0 THEN NULL ELSE 'partial' END END
         WHEN 12 THEN NULL
         WHEN 13 THEN NULL
       END AS Note
FROM x CROSS JOIN o),
     tf(Topic, Feed, IsMain) AS (VALUES ('actions', 'exo-mailbox-folder-permissions', 0), ('actions', 'exo-mailbox-permissions', 0), ('actions', 'exo-recipient-permissions', 0), ('actions', 'graph-report-mailbox-usage', 0), ('actions', 'graph-users', 0), ('orphan-access', 'exo-mailboxes', 1), ('orphan-access', 'exo-mailbox-folder-permissions', 0), ('orphan-access', 'exo-mailbox-permissions', 0), ('orphan-access', 'exo-recipient-permissions', 0), ('outside', 'exo-mailbox-folder-permissions', 0), ('outside', 'exo-mailbox-permissions', 0), ('outside', 'exo-recipient-permissions', 0), ('quota', 'graph-report-mailbox-usage', 0), ('reach', 'exo-mailbox-permissions', 1), ('reach', 'exo-mailboxes', 0), ('shared-no-delegate', 'exo-mailbox-permissions', 1), ('shared-no-delegate', 'exo-recipient-permissions', 0)),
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
-- The one-sentence verdict of the mailboxes pack: the first-look row. It names the most urgent topic of Mailbox_Status with its figure (crit first, in the order actions; then warn, in the order actions, shared-no-delegate, outside, open-folders, orphan-access, reach, unused, quota, data-age); among topics of equal State the open findings (actions) come first; with neither, 'Nothing needs attention first.' (good);
-- when no topic could be judged (nothing collected) it says so (neutral). A topic that rests on data that is not collected or not set up is counted in a closing sentence, never read as fine.
-- Columns: Pack, Verdict ('first-look'), Sentence, State, Ord, Topic (the status topic it comes from), Figure, Unit. Always exactly one row.
DROP VIEW IF EXISTS Mailbox_Verdict;
CREATE VIEW Mailbox_Verdict AS
WITH s AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit,
                               CASE WHEN State = 'crit' AND Topic = 'actions' THEN 1 WHEN State = 'crit' THEN 50 WHEN State = 'warn' AND Topic = 'actions' THEN 101 WHEN State = 'warn' AND Topic = 'shared-no-delegate' THEN 102 WHEN State = 'warn' AND Topic = 'outside' THEN 103 WHEN State = 'warn' AND Topic = 'open-folders' THEN 104 WHEN State = 'warn' AND Topic = 'orphan-access' THEN 105 WHEN State = 'warn' AND Topic = 'reach' THEN 106 WHEN State = 'warn' AND Topic = 'unused' THEN 107 WHEN State = 'warn' AND Topic = 'quota' THEN 108 WHEN State = 'warn' AND Topic = 'data-age' THEN 109 WHEN State = 'warn' THEN 150 END AS Rk,
                               CASE WHEN Topic <> 'setup' AND (Sentence LIKE '%not collected%' OR Sentence LIKE '%not set up%') THEN 1 ELSE 0 END AS Nc
                        FROM Mailbox_Status),
     b AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit FROM s WHERE Rk IS NOT NULL ORDER BY Rk LIMIT 1),
     k AS MATERIALIZED (SELECT COALESCE(SUM(Nc), 0) AS Nc, COALESCE(SUM(CASE WHEN State = 'good' THEN 1 ELSE 0 END), 0) AS G FROM s)
SELECT 'mailboxes' AS Pack, 'first-look' AS Verdict,
       CASE WHEN b.Topic IS NOT NULL THEN CASE b.State WHEN 'crit' THEN 'Most urgent: ' ELSE 'Next to look at: ' END || b.Sentence 
            WHEN k.G > 0 THEN 'Nothing needs attention first.'
            ELSE 'Nothing can be judged yet.' END
       || CASE WHEN k.Nc > 0 THEN ' ' || k.Nc || CASE WHEN k.Nc = 1 THEN ' topic rests' ELSE ' topics rest' END || ' on data that is not collected or not set up.' ELSE '' END AS Sentence,
       CASE WHEN b.Topic IS NOT NULL THEN b.State WHEN k.G > 0 THEN 'good' ELSE 'neutral' END AS State, 1 AS Ord,
       b.Topic AS Topic, b.Figure AS Figure, b.Unit AS Unit
FROM k LEFT JOIN b ON 1;
