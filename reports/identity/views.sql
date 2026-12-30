-- Identity report views (how well sign-ins are protected, who has no protection, which privileged accounts are weak, guests, accounts that hold a paid licence while the usage reports show no recent use, what changed).
-- A PERSON'S LAST SIGN-IN DATE (Entra_UserSignInActivity) IS READ BY ONE VIEW ONLY: Identity_Person, the look-up and export view, where it is a plain selected column, a fact. No count, state, band, colour, sort,
-- finding or day count reads it (the owner's rule of 24 December 2026; tests\Test-SignInGuard.ps1 checks every pack). Activity is what the usage reports record (Identity_Activity), measured against the report's own refresh date.
-- NO VIEW OF THIS PACK USES THE CLOCK: every age counts from Identity_Setting.DataDate, the date the newest complete load of graph-users ended (tests\Test-NoClock.ps1).
-- Reads (their _Current views): Entra_User, Entra_UserAuthMethod(+Visit), Entra_UserSignInActivity, Entra_DirectoryRoleAssignment, Entra_DirectoryRoleDefinition,
--   Entra_UserLicense, Entra_License, Entra_GroupMember (role-holding groups), and the setup tables Setup_IdentitySetting, Setup_IdentityRule,
--   Setup_IdentityMethodTier, Setup_IdentityExemption, Setup_IdentityApprovedDomain. Entra_User, Entra_UserAuthMethod and Entra_UserAuthMethodVisit are
--   read again by load for the change views.
-- Feeds: graph-users, graph-user-auth-methods, graph-user-signin-activity, graph-directory-role-assignments, graph-user-licenses, graph-licenses, graph-groups.
-- Every landing table and column read here is declared in landing-tables.txt (next to this file), so every view is readable on a store where no, some or all
-- feeds have run (docs\reports.md). Only graph-users is needed for a first page; every other feed adds columns and rows.
--
-- PRIVACY. The authentication-methods feed lands phone numbers, e-mail addresses used as a method, device names and the whole method object. No view in
-- this report reads those columns: the only columns read from Entra_UserAuthMethod are UserId, MethodType and CreatedDateTime (the date), from the
-- visit table UserId and State. tests\Test-IdentityReport.ps1 checks both the SQL text and the values every view returns. Whether a method is the user's
-- default is NOT landed by the collector (it is in the sign-in preferences, a different call), so no view claims to know it.
--
-- Ids are compared as landed (Graph sends object ids in lower case). User principal names are compared in lower case (UserKey, made once per row).
-- Anti-joins are NOT IN (SELECT ...). Only the setup table IdentityExemption is matched by pattern, and only against the accounts on the no-protection
-- worklist (see Identity_User); it is small, a few dozen rows.
-- The four tiers, strongest first, and their rank (used on every page):  1 Phishing-resistant, 2 Strong app, 3 Phone, 4 None. Rank 5 is "Not read":
-- the account's methods were not read (a guest, a disabled account, an account the feed has not reached yet); it is not a fifth tier and is never counted as None.

-- Thresholds, one row, from the setup table Setup_IdentitySetting (columns Setting, Value). An empty or missing row means the default.
--   InactiveDays      (the setting's name is kept: it is the window of the usage-report state) an account whose newest recorded use of the services is longer ago than this, measured to the refresh date of the usage report, has 'No recent use'. Default 90. Read from Setup_ActivitySetting (the one definition,
--                     Identity_Activity); a row in Setup_IdentitySetting is still read when Setup_ActivitySetting has none. The last sign-in date is never used for this.
--   RecentActivityDays (setting of the shared activity block; the no-protection worklist no longer reads it: whether an account was used does not sharpen or soften the finding). Default 30.
--   PendingInviteDays a guest invitation not accepted for longer than this (counted to DataDate), and an accepted guest that a usage report lists with no use recorded although older than this, is a finding. Default 30.
--   DataDate          the date (yyyy-mm-dd) the newest complete load of graph-users ended: the day every age and every date limit of this pack counts to. Never today's date.
DROP VIEW IF EXISTS Identity_Setting;
CREATE VIEW Identity_Setting AS
SELECT
    (SELECT InactiveDays FROM Identity_ActivitySetting) AS InactiveDays,
    (SELECT RecentActivityDays FROM Identity_ActivitySetting) AS RecentActivityDays,
    (SELECT substr(MAX(EndedUtc), 1, 10) FROM Load WHERE Feed = 'graph-users' AND Status = 'Complete') AS DataDate,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_IdentitySetting WHERE lower(trim(Setting)) = 'pendinginvitedays' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 30) AS PendingInviteDays;

-- The rules of Identity_Action, one row each, with the switch and the priority after the setup table Setup_IdentityRule (Rule, Enabled, Priority). Enabled observe: evaluated and recorded, not in Identity_Action (Mode). No row for a
-- rule means its default. Enabled: 1, yes, true, on, or 0, no, false, off (anything else keeps the default). Priority: 1 high, 2 medium, 3 low (anything else keeps the default).
-- The default of WEAK-PHONE and PHONE-BESIDE-STRONG is off: the first would list most of the tenant, the second is a stand-in (the default method is not landed).
--   PRIV-WEAK            a privileged account (holds a directory role) whose methods were read and whose strongest method is below Phishing-resistant. An account whose methods were not read (Tier 'Not read') is NOT weak: unknown never satisfies a rule; the topic privileged counts them.
--   NOPROT               an enabled account whose methods were read and that has no method that counts, with no exemption that covers it. From the methods feed alone: neither a licence nor use nor a sign-in sharpens or softens it. Accounts that are Not applicable (shared, room and equipment mailboxes, service accounts of the operator's list) are not on the worklist.
--   NOPROT-EXPIRED       the same, but an exemption covered it and has ended: it shows again.
--   WEAK-PHONE           an enabled account whose strongest method is a phone.
--   PHONE-BESIDE-STRONG  an enabled account with a strong method that still has a phone registered (the default cannot be told, see the privacy note).
--   GUEST-UNAPPROVED     a guest from a domain that is not in the setup table IdentityApprovedDomain (only when that table has rows).
--   GUEST-PENDING        a guest invitation not accepted for longer than PendingInviteDays.
--   GUEST-NO-USE-RECORDED  a guest who accepted (the invitation is not pending) and that a collected usage report LISTS with no use recorded, older than PendingInviteDays.
--                        (Acceptance is one fact, use of the services another: a guest the reports do not list is Not known and is not judged. The last sign-in date is not used.)
--   GUEST-NO-RECENT-USE  a guest whose newest recorded use of the services is more than InactiveDays before the refresh date of the usage report (the state 'No recent use').--   GUEST-DISABLED       a guest account that is disabled but still present.
--   NOUSE-LICENSED       an enabled member that holds a paid licence and whose state in Identity_Activity is 'No recent use'. Check first: signals, not proof. Not known, No use recorded and Not applicable accounts are never findings (they are counted apart).
DROP VIEW IF EXISTS Identity_Rule;
CREATE VIEW Identity_Rule AS 
WITH mt(Rule, Meaning, Topic) AS (VALUES ('PRIV-WEAK', 'An account that holds a privileged directory role has a sign-in method weaker than the strongest tier, or none.', 'Sign-in protection'), ('NOPROT', 'An account has no registered sign-in method that counts as protection, and no exemption explains it.', 'Sign-in protection'), ('NOPROT-EXPIRED', 'An account has no sign-in protection and the exemption listed for it has passed its end date.', 'Sign-in protection'), ('WEAK-PHONE', 'The strongest method an account has registered is a phone.', 'Sign-in protection'), ('PHONE-BESIDE-STRONG', 'An account has a phone registered next to a strong method.', 'Sign-in protection'), ('GUEST-UNAPPROVED', 'A guest account comes from a mail domain that is not on the approved list.', 'Guests'), ('GUEST-PENDING', 'A guest was invited and has not accepted the invitation.', 'Guests'), ('GUEST-NO-USE-RECORDED', 'A guest who accepted is listed in the usage reports with no use recorded.', 'Guests'), ('GUEST-NO-RECENT-USE', 'A guest has no use in the usage reports within the recent-use limit.', 'Guests'), ('GUEST-DISABLED', 'A guest account is disabled but still in the directory.', 'Guests'), ('NOUSE-LICENSED', 'An account holds a paid licence and the usage reports show no recent use.', 'Licences'))
SELECT y.*, mt.Meaning AS Meaning, mt.Topic AS Topic
FROM (
WITH d(Rule, Title, DefaultPriority, DefaultEnabled) AS (VALUES
        ('PRIV-WEAK',           'Privileged account below the strongest tier',        1, 1),
        ('NOPROT',              'No sign-in protection, not explained',               2, 1),
        ('NOPROT-EXPIRED',      'No sign-in protection, exemption ended',             2, 1),
        ('WEAK-PHONE',          'Strongest method is a phone',                        3, 0),
        ('PHONE-BESIDE-STRONG', 'Phone still registered beside a strong method',      3, 0),
        ('GUEST-UNAPPROVED',    'Guest from a domain that is not approved',           2, 1),
        ('GUEST-PENDING',       'Guest invitation not accepted',                      3, 1),
        ('GUEST-NO-USE-RECORDED', 'Accepted guest, listed in the usage reports with no use recorded', 3, 1),
        ('GUEST-NO-RECENT-USE',   'Guest with no recent use in the usage reports',     3, 1),
        ('GUEST-DISABLED',      'Guest disabled but still present',                   3, 1),
        ('NOUSE-LICENSED',     'Holds a paid licence and the usage reports show no recent use', 2, 1)),
     b AS (SELECT d.Rule, d.Title, d.DefaultEnabled,
       COALESCE((SELECT CASE WHEN trim(s.Priority) IN ('1', '2', '3') THEN CAST(trim(s.Priority) AS INTEGER) END FROM Setup_IdentityRule s WHERE upper(trim(s.Rule)) = d.Rule LIMIT 1), d.DefaultPriority) AS Priority,
       COALESCE((SELECT CASE WHEN lower(trim(s.Enabled)) IN ('1', 'yes', 'true', 'on', 'observe') THEN 1 WHEN lower(trim(s.Enabled)) IN ('0', 'no', 'false', 'off') THEN 0 END FROM Setup_IdentityRule s WHERE upper(trim(s.Rule)) = d.Rule LIMIT 1), d.DefaultEnabled) AS Enabled,
       CASE WHEN EXISTS (SELECT 1 FROM Setup_IdentityRule s WHERE upper(trim(s.Rule)) = d.Rule) THEN 'Setup' ELSE 'Default' END AS Source,
       (SELECT lower(trim(s.Enabled)) FROM Setup_IdentityRule s WHERE upper(trim(s.Rule)) = d.Rule LIMIT 1) AS Sv
       FROM d)
SELECT Rule, Title, Priority, Enabled, Source,
       CASE WHEN Enabled = 0 THEN 'Off' WHEN Sv = 'observe' THEN 'Observe' WHEN Sv IN ('1', 'yes', 'true', 'on') THEN 'On' WHEN Rule IN () THEN 'Observe' ELSE 'On' END AS Mode      -- On, Observe or Off. Rules that start in observe when the setup table has no row: list them in IN ()
FROM b
) y LEFT JOIN mt ON mt.Rule = y.Rule;

-- Method type -> tier, one row per method type, after the setup table Setup_IdentityMethodTier (MethodType, Tier). A row there replaces the default of that type;
-- MethodType may be written with or without the ending AuthenticationMethod, case ignored. Tier: Phishing-resistant, Strong app, Phone or None (case ignored; any other text is ignored).
-- A type the landed data has and this table does not know counts as None (it is a method that is not a sign-in factor), see Identity_Method.
--   MethodKey  the type in lower case without the ending AuthenticationMethod: the join key.   Source  Default or Setup.
-- Defaults: fido2, windowsHelloForBusiness, platformCredential -> Phishing-resistant; microsoftAuthenticator, softwareOath, hardwareOath, qrCodePin -> Strong app;
-- phone -> Phone; password, email (a recovery address, not a sign-in factor), temporaryAccessPass (valid for hours) -> None.
DROP VIEW IF EXISTS Identity_MethodTier;
CREATE VIEW Identity_MethodTier AS
WITH d(MethodType, Tier) AS (VALUES
        ('fido2AuthenticationMethod', 'Phishing-resistant'), ('windowsHelloForBusinessAuthenticationMethod', 'Phishing-resistant'), ('platformCredentialAuthenticationMethod', 'Phishing-resistant'),
        ('microsoftAuthenticatorAuthenticationMethod', 'Strong app'), ('softwareOathAuthenticationMethod', 'Strong app'), ('hardwareOathAuthenticationMethod', 'Strong app'), ('qrCodePinAuthenticationMethod', 'Strong app'),
        ('phoneAuthenticationMethod', 'Phone'),
        ('passwordAuthenticationMethod', 'None'), ('emailAuthenticationMethod', 'None'), ('temporaryAccessPassAuthenticationMethod', 'None')),
     s AS (SELECT replace(lower(trim(MethodType)), 'authenticationmethod', '') AS K, trim(MethodType) AS MethodType,
                  CASE replace(replace(lower(trim(Tier)), ' ', ''), '-', '') WHEN 'phishingresistant' THEN 'Phishing-resistant' WHEN 'strongapp' THEN 'Strong app' WHEN 'strong' THEN 'Strong app'
                       WHEN 'phone' THEN 'Phone' WHEN 'none' THEN 'None' END AS Tier
           FROM Setup_IdentityMethodTier WHERE NULLIF(trim(MethodType), '') IS NOT NULL),
     u AS (SELECT K, MethodType, Tier, 'Setup' AS Source FROM s WHERE Tier IS NOT NULL
           UNION ALL SELECT replace(lower(MethodType), 'authenticationmethod', ''), MethodType, Tier, 'Default' FROM d
                     WHERE replace(lower(MethodType), 'authenticationmethod', '') NOT IN (SELECT K FROM s WHERE Tier IS NOT NULL))
SELECT K AS MethodKey, MethodType, Tier,
       CASE Tier WHEN 'Phishing-resistant' THEN 1 WHEN 'Strong app' THEN 2 WHEN 'Phone' THEN 3 ELSE 4 END AS TierRank, Source,
       -- MethodName (last column): the method type in plain words: 'Security key (FIDO2)', 'Windows Hello for Business', 'Platform credential', 'Microsoft Authenticator', 'Authenticator app code (OATH)', 'Hardware token (OATH)', 'QR code and PIN', 'Phone (SMS or voice)', 'Password', 'Email', 'Temporary access pass'; a type this list does not know is shown as landed.
       CASE K WHEN 'fido2' THEN 'Security key (FIDO2)' WHEN 'windowshelloforbusiness' THEN 'Windows Hello for Business' WHEN 'platformcredential' THEN 'Platform credential' WHEN 'microsoftauthenticator' THEN 'Microsoft Authenticator' WHEN 'softwareoath' THEN 'Authenticator app code (OATH)' WHEN 'hardwareoath' THEN 'Hardware token (OATH)' WHEN 'qrcodepin' THEN 'QR code and PIN' WHEN 'phone' THEN 'Phone (SMS or voice)' WHEN 'password' THEN 'Password' WHEN 'email' THEN 'Email' WHEN 'temporaryaccesspass' THEN 'Temporary access pass' ELSE MethodType END AS MethodName
FROM u;

-- One row per registered method of a user (Entra_UserAuthMethod_Current): its type, tier and the date it was registered. NOTHING else of the method is read
-- (no phone number, no address, no display name, no device name, no method object, no id): see the privacy note at the top.
--   CountsAsMethod  1 when the tier is not None (a password, a recovery address or a temporary access pass is not a protection).
DROP VIEW IF EXISTS Identity_Method;
CREATE VIEW Identity_Method AS
SELECT m.UserId, replace(lower(m.MethodType), 'authenticationmethod', '') AS MethodKey, COALESCE(t.MethodType, m.MethodType) AS MethodType,
       COALESCE(t.Tier, 'None') AS Tier, COALESCE(t.TierRank, 4) AS TierRank, CASE WHEN COALESCE(t.TierRank, 4) < 4 THEN 1 ELSE 0 END AS CountsAsMethod,
       substr(m.CreatedDateTime, 1, 10) AS RegisteredDate,
       -- MethodName (the method type in words, as Identity_MethodTier.MethodName; the type as landed when no row of that list matches) and CountsAsMethodLabel ('Yes' (1), 'No' (0), 'Not known' (empty)).
       COALESCE(t.MethodName, m.MethodType) AS MethodName,
       CASE WHEN COALESCE(t.TierRank, 4) < 4 THEN 'Yes' ELSE 'No' END AS CountsAsMethodLabel
FROM Entra_UserAuthMethod_Current m
LEFT JOIN Identity_MethodTier t ON t.MethodKey = replace(lower(m.MethodType), 'authenticationmethod', '');

-- One row per user whose methods the feed read (visit state Active): the strongest tier and what sits beside it. A user read with no method that counts has TierRank 4 (None).
--   TierRank 1..4, Methods (methods that count), StrongMethods (tier 1 or 2), HasPhone (a method of tier Phone is registered).
DROP VIEW IF EXISTS Identity_Tier;
CREATE VIEW Identity_Tier AS
WITH mt AS MATERIALIZED (SELECT MethodKey, TierRank FROM Identity_MethodTier),
     g AS MATERIALIZED (SELECT m.UserId, MIN(COALESCE(mt.TierRank, 4)) AS BestRank,
                               SUM(CASE WHEN COALESCE(mt.TierRank, 4) < 4 THEN 1 ELSE 0 END) AS Methods,
                               SUM(CASE WHEN COALESCE(mt.TierRank, 4) <= 2 THEN 1 ELSE 0 END) AS StrongMethods,
                               MAX(CASE WHEN COALESCE(mt.TierRank, 4) = 3 THEN 1 ELSE 0 END) AS HasPhone
                        FROM Entra_UserAuthMethod_Current m LEFT JOIN mt ON mt.MethodKey = replace(lower(m.MethodType), 'authenticationmethod', '') GROUP BY m.UserId)
SELECT v.UserId, COALESCE(g.BestRank, 4) AS TierRank, COALESCE(g.Methods, 0) AS Methods, COALESCE(g.StrongMethods, 0) AS StrongMethods, COALESCE(g.HasPhone, 0) AS HasPhone
FROM Entra_UserAuthMethodVisit_Current v LEFT JOIN g ON g.UserId = v.UserId
WHERE v.State = 'Active';

-- One row per user and directory role held (active assignments; eligible ones are not collected), directly or through a group that holds the role (users that are
-- direct members of the group; groups inside the group are not expanded). A user who holds the same role both ways has both rows.
--   Via 'Direct' or 'Group'.  Scope 'Tenant' (directory scope /) or 'Scoped' (an administrative unit or an app).  IsPrivileged: the role definition's own flag;
--   when the flag is not landed (empty) the role counts as privileged, so that nothing is missed.
DROP VIEW IF EXISTS Identity_Role;
CREATE VIEW Identity_Role AS 
SELECT y.*, -- GroupName (the group a role came through; empty for a direct role), UserPrincipalName and DisplayName (the holder, empty when the account is not in the users list), ViaName ('Assigned to the person' for Direct, 'Through a group' for Group) and IsPrivilegedLabel ('Yes' / 'No' / 'Not known').
  u.UserPrincipalName AS UserPrincipalName, u.DisplayName AS DisplayName, CASE WHEN NULLIF(y.Via, '') IS NULL THEN 'Not known' WHEN y.Via = 'Direct' THEN 'Assigned to the person' WHEN y.Via = 'Group' THEN 'Through a group' ELSE y.Via END AS ViaName, CASE WHEN y.IsPrivileged IN (1, '1', 'true', 'True') THEN 'Yes' WHEN y.IsPrivileged IN (0, '0', 'false', 'False') THEN 'No' ELSE 'Not known' END AS IsPrivilegedLabel
FROM (
WITH ra AS MATERIALIZED (SELECT a.PrincipalId, lower(COALESCE(a.PrincipalType, '')) AS PrincipalType,
                                CASE WHEN a.DirectoryScopeId IS NULL OR trim(a.DirectoryScopeId) IN ('', '/') THEN 'Tenant' ELSE 'Scoped' END AS Scope,
                                COALESCE(d.DisplayName, 'Unknown role') AS RoleName,
                                CASE WHEN d.IsPrivileged IS NULL OR lower(CAST(d.IsPrivileged AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS IsPrivileged
                         FROM Entra_DirectoryRoleAssignment_Current a LEFT JOIN Entra_DirectoryRoleDefinition_Current d ON d.Id = a.RoleDefinitionId COLLATE NOCASE)
SELECT PrincipalId AS UserId, RoleName, IsPrivileged, Scope, 'Direct' AS Via, NULL AS GroupName FROM ra WHERE PrincipalType = 'user'
UNION ALL
SELECT gm.memberId, ra.RoleName, ra.IsPrivileged, ra.Scope, 'Group', gn.displayName
FROM ra JOIN Entra_GroupMember_Current gm ON gm.groupId = ra.PrincipalId AND lower(COALESCE(gm.ODataType, '')) LIKE '%user'
LEFT JOIN Entra_Group_Current gn ON gn.id = ra.PrincipalId COLLATE NOCASE
WHERE ra.PrincipalType = 'group'
) y LEFT JOIN Entra_User_Current u ON u.Id = y.UserId COLLATE NOCASE;

-- One row per directory user (Entra_User_Current: members and guests, enabled or not): the account, its sign-in protection, licences, roles, guest facts, the use of the licensed services as the usage
-- reports record it, and every finding as a separate 0/1 flag (Flag...) plus FlagCount, so every reason is a filter and accounts with several reasons rank first.
-- THIS VIEW CARRIES NO SIGN-IN DATE. A person's last sign-in is a fact shown by Identity_Person (the look-up and export view) and read by nothing else.
--   Enabled  1 when the account is enabled.   UserKey  the user principal name in lower case.   AgeDays  days from creation to Identity_Setting.DataDate (never to today).
--   NoRecentUse  1 when the account's ActivityState (Identity_Activity: the usage reports, measured against the report's refresh date) is 'No recent use'. Never for 'No use recorded', 'Not known' or 'Not applicable':
--               an account the reports do not list, or list without a use, is not called unused.
--   MethodsRead  1 when the methods feed read the user (state Active).  Tier / TierRank: 1 Phishing-resistant, 2 Strong app, 3 Phone, 4 None, 5 'Not read'.
--   MethodCount (methods that count), StrongMethods, HasPhone: see Identity_Tier.
--   Licences  distinct licences held (directly or by a group).  PaidLicences  those that are not free: a licence is free when its part number contains FREE, VIRAL, TRIAL,
--   EXPLORATORY, DEVELOPER, PREVIEW or PRIVPREV; a licence whose part number is unknown counts as paid.
--   RoleCount (distinct roles), PrivRoleCount (of those, privileged), RoleNames ('; ' separated), IsPrivileged (PrivRoleCount > 0).
--   ExemptionStatus: 'Active' or 'Expired' when a row of the setup table IdentityExemption matches the user principal name (a name, or a pattern with * as wildcard, case ignored;
--   ValidUntil empty = no end; an end date is compared with DataDate), else empty. Matching is done only for accounts on the worklist. Several matches: an active one wins.
--   ExemptReason, ExemptValidUntil: of the winning row.
--   InvitationState (ExternalUserState: PendingAcceptance, Accepted), InvitationChanged, SourceDomain (the domain of the guest's own address, else of the guest's user principal name),
--   DomainApproved (1/0 by the setup table IdentityApprovedDomain; empty when that table has no rows).
--   FlagNoProtection  an enabled account whose methods were read and with no method that counts: the worklist. Decided by the methods feed alone.
--                     (An account whose ActivityState is Not applicable - a shared, room or equipment mailbox, a service account - is left off; Identity_Counter counts it as NoMethodRoutine.)
--   LastActivityUtc, LastActivityService, DaysSinceActivity (counted to ActivityAsOfUtc, the refresh date of the report that supplied the activity, never to today), ActivityState, ActivityAsOfUtc, ActivityReason, ListedInReports, ActivitySource, and the dates ExchangeLastActivity ... SharePointLastActivity: see Identity_Activity.
--   FlagUnexplained   on the worklist and no active exemption.   FlagExemptExpired  of those, an exemption covered it and has ended.
--   FlagPrivWeak, FlagWeakPhone, FlagPhoneBesideStrong, FlagNoUseLicensed, FlagGuestUnapproved, FlagGuestPending, FlagGuestNoUseRecorded, FlagGuestNoRecentUse, FlagGuestDisabled: see Identity_Rule.
--   FlagCount  the number of the flags FlagPrivWeak ... FlagGuestDisabled that are 1 for rules that are switched on (the worklist flag and FlagExemptExpired are not added again:
--   FlagUnexplained is the flag of rules NOPROT and NOPROT-EXPIRED together).
DROP VIEW IF EXISTS Identity_User;
CREATE VIEW Identity_User AS 
SELECT y.*, CASE WHEN y.Enabled IN (1, '1', 'true', 'True') THEN 'Enabled' WHEN y.Enabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Not known' END AS EnabledLabel, CASE WHEN y.MethodsRead = 0 THEN 'Not known' WHEN y.HasPhone IN (1, '1') THEN 'Yes' WHEN y.HasPhone IN (0, '0') THEN 'No' ELSE 'Not known' END AS HasPhoneLabel, CASE WHEN NULLIF(trim(y.ExemptReason), '') IS NOT NULL THEN 1 ELSE 0 END AS HasExemptReason, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel, CASE WHEN NULLIF(trim(y.ExemptReason), '') IS NOT NULL THEN 'Yes' ELSE 'No' END AS HasExemptReasonLabel
FROM (
WITH st AS MATERIALIZED (SELECT InactiveDays, RecentActivityDays, PendingInviteDays, DataDate,
                                strftime('%Y-%m-%dT%H:%M:%S', DataDate, '-' || PendingInviteDays || ' days') AS PendingCut FROM Identity_Setting),
     rl AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN Rule = 'PRIV-WEAK' THEN Enabled END), 1) AS RPriv, COALESCE(MAX(CASE WHEN Rule = 'NOPROT' THEN Enabled END), 1) AS RNo,
                                COALESCE(MAX(CASE WHEN Rule = 'NOPROT-EXPIRED' THEN Enabled END), 1) AS RExp, COALESCE(MAX(CASE WHEN Rule = 'WEAK-PHONE' THEN Enabled END), 0) AS RWeak,
                                COALESCE(MAX(CASE WHEN Rule = 'PHONE-BESIDE-STRONG' THEN Enabled END), 0) AS RBeside, COALESCE(MAX(CASE WHEN Rule = 'GUEST-UNAPPROVED' THEN Enabled END), 1) AS RUnap,
                                COALESCE(MAX(CASE WHEN Rule = 'GUEST-PENDING' THEN Enabled END), 1) AS RPend, COALESCE(MAX(CASE WHEN Rule = 'GUEST-NO-USE-RECORDED' THEN Enabled END), 1) AS RNoUseRec,
                                COALESCE(MAX(CASE WHEN Rule = 'GUEST-NO-RECENT-USE' THEN Enabled END), 1) AS RGNoRecent, COALESCE(MAX(CASE WHEN Rule = 'GUEST-DISABLED' THEN Enabled END), 1) AS RGDis,
                                COALESCE(MAX(CASE WHEN Rule = 'NOUSE-LICENSED' THEN Enabled END), 1) AS RNoUse FROM Identity_Rule),
     ad AS MATERIALIZED (SELECT lower(trim(Domain)) AS D FROM Setup_IdentityApprovedDomain WHERE NULLIF(trim(Domain), '') IS NOT NULL),
     adn AS MATERIALIZED (SELECT COUNT(*) AS N FROM ad),
     ex AS MATERIALIZED (SELECT lower(trim(UserPrincipalName)) AS Pat, COALESCE(NULLIF(trim(Reason), ''), '(no reason given)') AS Reason, NULLIF(substr(trim(ValidUntil), 1, 10), '') AS ValidUntil,
                                CASE WHEN NULLIF(trim(ValidUntil), '') IS NULL OR (trim(ValidUntil) GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' AND substr(trim(ValidUntil), 1, 10) >= COALESCE((SELECT DataDate FROM st), '0000-00-00')) THEN 1 ELSE 0 END AS IsActive
                         FROM Setup_IdentityExemption WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL),
     tr AS MATERIALIZED (SELECT UserId, TierRank, Methods, StrongMethods, HasPhone FROM Identity_Tier),
     ac AS MATERIALIZED (SELECT DirectoryId, ActivityAsOfUtc, ActivityState, LastActivityUtc, LastActivityService, DaysSinceActivity, ActivityReason, ListedInReports, ActivitySource, ExchangeLastActivity, TeamsLastActivity, OneDriveLastActivity,
                                SharePointLastActivity FROM Identity_Activity),
     sk AS MATERIALIZED (SELECT skuId, CASE WHEN instr(upper(skuPartNumber), 'FREE') > 0 OR instr(upper(skuPartNumber), 'VIRAL') > 0 OR instr(upper(skuPartNumber), 'TRIAL') > 0
                                 OR instr(upper(skuPartNumber), 'EXPLORATORY') > 0 OR instr(upper(skuPartNumber), 'DEVELOPER') > 0 OR instr(upper(skuPartNumber), 'PREVIEW') > 0
                                 OR instr(upper(skuPartNumber), 'PRIVPREV') > 0 THEN 1 ELSE 0 END AS IsFree FROM Entra_License_Current),
     lc AS MATERIALIZED (SELECT l.UserId, COUNT(DISTINCT l.SkuId) AS Licences,
                                COUNT(DISTINCT CASE WHEN COALESCE((SELECT sk.IsFree FROM sk WHERE sk.skuId = l.SkuId), 0) = 0 THEN l.SkuId END) AS PaidLicences
                         FROM Entra_UserLicense_Current l GROUP BY l.UserId),
     rr AS MATERIALIZED (SELECT UserId, COUNT(*) AS RoleCount, SUM(IsPrivileged) AS PrivRoleCount, group_concat(RoleName, '; ') AS RoleNames
                         FROM (SELECT UserId, RoleName, MAX(IsPrivileged) AS IsPrivileged FROM Identity_Role GROUP BY UserId, RoleName ORDER BY RoleName) GROUP BY UserId),
     a AS (SELECT u.Id AS UserId, lower(trim(u.UserPrincipalName)) AS UserKey, u.UserPrincipalName, u.DisplayName, COALESCE(NULLIF(trim(u.UserType), ''), 'Member') AS UserType,
                  CASE WHEN lower(CAST(u.AccountEnabled AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS Enabled,
                  u.Department, u.CompanyName, substr(u.CreatedDateTime, 1, 19) AS Created,
                  CASE WHEN u.CreatedDateTime IS NULL THEN NULL ELSE MAX(0, CAST(julianday(st.DataDate) - julianday(substr(u.CreatedDateTime, 1, 19)) AS INTEGER)) END AS AgeDays,
                  CASE WHEN ac.ActivityState = 'No recent use' THEN 1 ELSE 0 END AS NoRecentUse,
                  ac.LastActivityUtc, ac.LastActivityService, ac.DaysSinceActivity, ac.ActivityState AS ActivityState, ac.ActivityAsOfUtc, ac.ActivityReason, ac.ListedInReports, ac.ActivitySource,
                  ac.ExchangeLastActivity, ac.TeamsLastActivity, ac.OneDriveLastActivity, ac.SharePointLastActivity,
                  CASE WHEN tr.UserId IS NULL THEN 0 ELSE 1 END AS MethodsRead, COALESCE(tr.TierRank, 5) AS TierRank,
                  CASE COALESCE(tr.TierRank, 5) WHEN 1 THEN 'Phishing-resistant' WHEN 2 THEN 'Strong app' WHEN 3 THEN 'Phone' WHEN 4 THEN 'None' ELSE 'Not read' END AS Tier,
                  COALESCE(tr.Methods, 0) AS MethodCount, COALESCE(tr.StrongMethods, 0) AS StrongMethods, COALESCE(tr.HasPhone, 0) AS HasPhone,
                  COALESCE(lc.Licences, 0) AS Licences, COALESCE(lc.PaidLicences, 0) AS PaidLicences,
                  COALESCE(rr.RoleCount, 0) AS RoleCount, COALESCE(rr.PrivRoleCount, 0) AS PrivRoleCount, rr.RoleNames,
                  u.ExternalUserState AS InvitationState, substr(u.ExternalUserStateChangeDateTime, 1, 19) AS InvitationChanged,
                  CASE WHEN COALESCE(NULLIF(trim(u.UserType), ''), 'Member') <> 'Guest' THEN NULL
                       WHEN u.Mail LIKE '%@%' THEN lower(trim(substr(u.Mail, instr(u.Mail, '@') + 1)))
                       WHEN instr(u.UserPrincipalName, '#EXT#') > 1 AND instr(substr(u.UserPrincipalName, 1, instr(u.UserPrincipalName, '#EXT#') - 1), '_') > 0
                            THEN lower(substr(substr(u.UserPrincipalName, 1, instr(u.UserPrincipalName, '#EXT#') - 1), length(rtrim(substr(u.UserPrincipalName, 1, instr(u.UserPrincipalName, '#EXT#') - 1), replace(substr(u.UserPrincipalName, 1, instr(u.UserPrincipalName, '#EXT#') - 1), '_', ''))) + 1)) END AS SourceDomain,
                  (SELECT N FROM adn) AS ApprovedCount, st.PendingCut
           FROM Entra_User_Current u CROSS JOIN st
           LEFT JOIN tr ON tr.UserId = u.Id LEFT JOIN ac ON ac.DirectoryId = u.Id LEFT JOIN lc ON lc.UserId = u.Id LEFT JOIN rr ON rr.UserId = u.Id),
     b AS (SELECT a.*,
                  CASE WHEN a.Enabled = 1 AND a.MethodsRead = 1 AND a.TierRank = 4 AND COALESCE(a.ActivityState, '') <> 'Not applicable' THEN 1 ELSE 0 END AS Worklist,
                  CASE WHEN a.SourceDomain IS NULL THEN NULL WHEN a.ApprovedCount = 0 THEN NULL WHEN a.SourceDomain IN (SELECT D FROM ad) THEN 1 ELSE 0 END AS DomainApproved
           FROM a),
     c AS (SELECT b.*,
                  CASE WHEN b.Worklist = 1 THEN (SELECT x.Reason FROM ex x WHERE x.IsActive = 1 AND b.UserKey GLOB x.Pat ORDER BY (x.ValidUntil IS NULL) DESC, x.ValidUntil DESC LIMIT 1) END AS ActiveReason,
                  CASE WHEN b.Worklist = 1 THEN (SELECT x.ValidUntil FROM ex x WHERE x.IsActive = 1 AND b.UserKey GLOB x.Pat ORDER BY (x.ValidUntil IS NULL) DESC, x.ValidUntil DESC LIMIT 1) END AS ActiveUntil,
                  CASE WHEN b.Worklist = 1 THEN (SELECT x.Reason FROM ex x WHERE x.IsActive = 0 AND b.UserKey GLOB x.Pat ORDER BY x.ValidUntil DESC LIMIT 1) END AS ExpiredReason,
                  CASE WHEN b.Worklist = 1 THEN (SELECT x.ValidUntil FROM ex x WHERE x.IsActive = 0 AND b.UserKey GLOB x.Pat ORDER BY x.ValidUntil DESC LIMIT 1) END AS ExpiredUntil
           FROM b)
SELECT c.UserId, c.UserKey, c.UserPrincipalName, c.DisplayName, c.UserType, c.Enabled, c.Department, c.CompanyName, c.Created AS CreatedDateTime, c.AgeDays,
       c.NoRecentUse,
       c.MethodsRead, c.Tier, c.TierRank, c.MethodCount, c.StrongMethods, c.HasPhone, c.Licences, c.PaidLicences,
       c.RoleCount, c.PrivRoleCount, c.RoleNames, CASE WHEN c.PrivRoleCount > 0 THEN 1 ELSE 0 END AS IsPrivileged,
       CASE WHEN c.ActiveReason IS NOT NULL THEN 'Active' WHEN c.ExpiredReason IS NOT NULL THEN 'Expired' END AS ExemptionStatus,
       COALESCE(c.ActiveReason, c.ExpiredReason) AS ExemptReason, COALESCE(c.ActiveUntil, c.ExpiredUntil) AS ExemptValidUntil,
       c.InvitationState, c.InvitationChanged, c.SourceDomain, c.DomainApproved,
       c.Worklist AS FlagNoProtection,
       CASE WHEN c.Worklist = 1 AND c.ActiveReason IS NULL THEN 1 ELSE 0 END AS FlagUnexplained,
       CASE WHEN c.Worklist = 1 AND c.ActiveReason IS NULL AND c.ExpiredReason IS NOT NULL THEN 1 ELSE 0 END AS FlagExemptExpired,
       CASE WHEN c.Enabled = 1 AND c.PrivRoleCount > 0 AND c.MethodsRead = 1 AND c.TierRank > 1 THEN 1 ELSE 0 END AS FlagPrivWeak,
       CASE WHEN c.Enabled = 1 AND c.MethodsRead = 1 AND c.TierRank = 3 THEN 1 ELSE 0 END AS FlagWeakPhone,
       CASE WHEN c.Enabled = 1 AND c.MethodsRead = 1 AND c.TierRank <= 2 AND c.HasPhone = 1 THEN 1 ELSE 0 END AS FlagPhoneBesideStrong,
       CASE WHEN c.Enabled = 1 AND c.UserType = 'Member' AND c.NoRecentUse = 1 AND c.PaidLicences > 0 THEN 1 ELSE 0 END AS FlagNoUseLicensed,
       CASE WHEN c.UserType = 'Guest' AND c.DomainApproved = 0 THEN 1 ELSE 0 END AS FlagGuestUnapproved,
       CASE WHEN c.UserType = 'Guest' AND c.InvitationState = 'PendingAcceptance' AND COALESCE(c.InvitationChanged, c.Created) < c.PendingCut THEN 1 ELSE 0 END AS FlagGuestPending,
       CASE WHEN c.UserType = 'Guest' AND c.ActivityState = 'No use recorded' AND c.ListedInReports = 1 AND COALESCE(c.InvitationState, '') <> 'PendingAcceptance' AND c.Created < c.PendingCut THEN 1 ELSE 0 END AS FlagGuestNoUseRecorded,
       CASE WHEN c.UserType = 'Guest' AND c.ActivityState = 'No recent use' THEN 1 ELSE 0 END AS FlagGuestNoRecentUse,
       CASE WHEN c.UserType = 'Guest' AND c.Enabled = 0 THEN 1 ELSE 0 END AS FlagGuestDisabled,
       (CASE WHEN c.Enabled = 1 AND c.PrivRoleCount > 0 AND c.MethodsRead = 1 AND c.TierRank > 1 THEN rl.RPriv ELSE 0 END)
       + (CASE WHEN c.Worklist = 1 AND c.ActiveReason IS NULL THEN CASE WHEN c.ExpiredReason IS NOT NULL THEN rl.RExp ELSE rl.RNo END ELSE 0 END)
       + (CASE WHEN c.Enabled = 1 AND c.MethodsRead = 1 AND c.TierRank = 3 THEN rl.RWeak ELSE 0 END)
       + (CASE WHEN c.Enabled = 1 AND c.MethodsRead = 1 AND c.TierRank <= 2 AND c.HasPhone = 1 THEN rl.RBeside ELSE 0 END)
       + (CASE WHEN c.Enabled = 1 AND c.UserType = 'Member' AND c.NoRecentUse = 1 AND c.PaidLicences > 0 THEN rl.RNoUse ELSE 0 END)
       + (CASE WHEN c.UserType = 'Guest' AND c.DomainApproved = 0 THEN rl.RUnap ELSE 0 END)
       + (CASE WHEN c.UserType = 'Guest' AND c.InvitationState = 'PendingAcceptance' AND COALESCE(c.InvitationChanged, c.Created) < c.PendingCut THEN rl.RPend ELSE 0 END)
       + (CASE WHEN c.UserType = 'Guest' AND c.ActivityState = 'No use recorded' AND c.ListedInReports = 1 AND COALESCE(c.InvitationState, '') <> 'PendingAcceptance' AND c.Created < c.PendingCut THEN rl.RNoUseRec ELSE 0 END)
       + (CASE WHEN c.UserType = 'Guest' AND c.ActivityState = 'No recent use' THEN rl.RGNoRecent ELSE 0 END)
       + (CASE WHEN c.UserType = 'Guest' AND c.Enabled = 0 THEN rl.RGDis ELSE 0 END) AS FlagCount,
       c.LastActivityUtc, c.LastActivityService, c.DaysSinceActivity, c.ActivityState, c.ActivityReason, c.ListedInReports, c.ActivitySource,
       c.ActivityAsOfUtc, c.ExchangeLastActivity, c.TeamsLastActivity, c.OneDriveLastActivity, c.SharePointLastActivity
FROM c CROSS JOIN rl
) y LEFT JOIN Identity_ObjectEntity me ON me.ObjectKey = lower(y.UserId);

-- Enabled accounts whose methods were read, by tier, user type and department: the numbers behind every strength chart. Department is the directory attribute as it is
-- ('(no department)' when empty). Disabled accounts and accounts that were not read are not in it (Identity_Counter counts the second group as NotRead).
DROP VIEW IF EXISTS Identity_TierCount;
CREATE VIEW Identity_TierCount AS
SELECT Tier, TierRank, UserType, COALESCE(NULLIF(trim(Department), ''), '(no department)') AS Department, COUNT(*) AS Users,
       SUM(IsPrivileged) AS Privileged, SUM(HasPhone) AS WithPhone
FROM Identity_User WHERE MethodsRead = 1 AND Enabled = 1
GROUP BY Tier, TierRank, UserType, COALESCE(NULLIF(trim(Department), ''), '(no department)');

-- The no-protection worklist: enabled accounts whose methods were read and that have no method that counts (the methods feed alone decides; Not applicable accounts are left off).
-- One row per account, explained and unexplained together: Status is 'Unexplained', 'Exemption ended' (an exemption covered the account and has ended: it shows again as
-- unexplained) or 'Explained' (an exemption that is still valid, with its reason). Enabled accounts with no method that are Not applicable are routine and left off.
-- Rows are ordered by the caller (FlagCount first, then Status).
DROP VIEW IF EXISTS Identity_NoProtection;
CREATE VIEW Identity_NoProtection AS 
SELECT y.*, CASE WHEN NULLIF(trim(y.ExemptReason), '') IS NOT NULL THEN 1 ELSE 0 END AS HasExemptReason, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel, CASE WHEN NULLIF(trim(y.ExemptReason), '') IS NOT NULL THEN 'Yes' ELSE 'No' END AS HasExemptReasonLabel
FROM (
SELECT UserId, UserKey, UserPrincipalName, DisplayName, UserType, Department, CreatedDateTime, AgeDays, Licences, PaidLicences,
       IsPrivileged, RoleNames,
       CASE WHEN FlagUnexplained = 0 THEN 'Explained' WHEN FlagExemptExpired = 1 THEN 'Exemption ended' ELSE 'Unexplained' END AS Status,
       FlagUnexplained, FlagExemptExpired, ExemptReason, ExemptValidUntil, FlagCount, LastActivityUtc, LastActivityService, DaysSinceActivity, ActivityState, ActivityAsOfUtc
FROM Identity_User WHERE FlagNoProtection = 1
) y LEFT JOIN Identity_ObjectEntity me ON me.ObjectKey = lower(y.UserId);

-- The rows of the setup table IdentityExemption as the report reads them, with how many worklist accounts each matches (so a pattern that matches nobody shows).
--   Status 'Active', 'Expired' or 'Date not understood' (a ValidUntil that is not yyyy-mm-dd is treated as ended, so that the accounts show again).
--   Matches  worklist accounts (Identity_NoProtection) whose user principal name matches the pattern.
DROP VIEW IF EXISTS Identity_Exemption;
CREATE VIEW Identity_Exemption AS 
SELECT y.*, CASE WHEN NULLIF(trim(y.Reason), '') IS NOT NULL THEN 1 ELSE 0 END AS HasReason, CASE WHEN NULLIF(trim(y.Reason), '') IS NOT NULL THEN 'Yes' ELSE 'No' END AS HasReasonLabel
FROM (
WITH ex AS (SELECT lower(trim(UserPrincipalName)) AS Pattern, COALESCE(NULLIF(trim(Reason), ''), '(no reason given)') AS Reason, NULLIF(trim(ValidUntil), '') AS ValidUntil
            FROM Setup_IdentityExemption WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL),
     w AS MATERIALIZED (SELECT UserKey FROM Identity_NoProtection)
SELECT Pattern, Reason, ValidUntil,
       CASE WHEN ValidUntil IS NULL THEN 'Active' WHEN ValidUntil NOT GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' THEN 'Date not understood'
            WHEN substr(ValidUntil, 1, 10) >= COALESCE((SELECT DataDate FROM Identity_Setting), '0000-00-00') THEN 'Active' ELSE 'Expired' END AS Status,
       (SELECT COUNT(*) FROM w WHERE w.UserKey GLOB ex.Pattern) AS Matches
FROM ex
) y ;

-- Holders of directory roles (users, with the roles of Identity_Role), one row per user with their tier. IsPrivileged = at least one of the roles is privileged.
-- Priority1 = 1 for an enabled privileged account below the top tier (the rule PRIV-WEAK). Disabled holders are listed (Enabled = 0) and never priority 1.
DROP VIEW IF EXISTS Identity_Privileged;
CREATE VIEW Identity_Privileged AS 
SELECT y.*, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel
FROM (
SELECT UserId, UserKey, UserPrincipalName, DisplayName, UserType, Enabled, Department, RoleCount, PrivRoleCount, RoleNames, IsPrivileged, Tier, TierRank, MethodCount, HasPhone,
       FlagPrivWeak AS Priority1, FlagCount, LastActivityUtc, LastActivityService, DaysSinceActivity, ActivityState, ActivityAsOfUtc
FROM Identity_User WHERE RoleCount > 0
) y LEFT JOIN Identity_ObjectEntity me ON me.ObjectKey = lower(y.UserId);

-- Enabled accounts with a strong method (tier 1 or 2) that still have a phone method registered. A stand-in for "strong method but the default is still a phone":
-- the default is not landed (it is in the sign-in preferences, one more call per user), so this lists the people who could still be asked for a phone.
DROP VIEW IF EXISTS Identity_PhoneBesideStrong;
CREATE VIEW Identity_PhoneBesideStrong AS
SELECT UserId, UserKey, UserPrincipalName, DisplayName, UserType, Department, Tier, TierRank, MethodCount, StrongMethods, FlagCount
FROM Identity_User WHERE FlagPhoneBesideStrong = 1;

-- One row per guest (UserType Guest), with where it comes from, invitation state (the acceptance: one fact), the state of use of the licensed services (another: ActivityState from Identity_Activity, as the usage reports record it; a guest no
-- report lists is 'Not known') and its findings (the Flag columns of Identity_User; FlagCount adds the switched-on ones). What this pack can no longer say about a guest: whether the guest signs in. Nothing here reads the sign-in date.
--   SourceDomain: see Identity_User.  InvitationState is empty when the directory does not say.  DomainApproved is empty when IdentityApprovedDomain has no rows.
DROP VIEW IF EXISTS Identity_Guest;
CREATE VIEW Identity_Guest AS 
SELECT y.*, CASE WHEN NULLIF(y.InvitationState, '') IS NULL THEN 'Not known' WHEN y.InvitationState = 'PendingAcceptance' THEN 'Invitation pending' WHEN y.InvitationState = 'Accepted' THEN 'Invitation accepted' ELSE y.InvitationState END AS InvitationStateName, CASE WHEN y.DomainApproved IN (1, '1', 'true', 'True') THEN 'Yes' WHEN y.DomainApproved IN (0, '0', 'false', 'False') THEN 'No' ELSE 'Not known' END AS DomainApprovedLabel, COALESCE(me.EntityLabel, '7 Unknown') AS EntityLabel, COALESCE(me.EntityGroupLabel, '7 Unknown') AS EntityGroupLabel
FROM (
SELECT UserId, UserKey, UserPrincipalName, DisplayName, Enabled, SourceDomain, InvitationState, InvitationChanged, CreatedDateTime, AgeDays,
       DomainApproved, FlagGuestUnapproved, FlagGuestPending, FlagGuestNoUseRecorded, FlagGuestNoRecentUse, FlagGuestDisabled, FlagCount, LastActivityUtc, LastActivityService, DaysSinceActivity, ActivityState, ActivityAsOfUtc, ListedInReports
FROM Identity_User WHERE UserType = 'Guest'
) y LEFT JOIN Identity_ObjectEntity me ON me.ObjectKey = lower(y.UserId);

-- Guests by source domain: how many, how many by state of use (Used, No recent use, No use recorded, Not known, Not applicable), pending, disabled, and whether the domain is approved (empty without the approved list).
--   Used, NoRecentUse, NoUseRecorded, NotKnown (no usage report lists the guest, or none is collected), NotApplicable: the guests by ActivityState.
DROP VIEW IF EXISTS Identity_GuestDomain;
CREATE VIEW Identity_GuestDomain AS
SELECT COALESCE(SourceDomain, '(unknown)') AS SourceDomain, COUNT(*) AS Guests,
       SUM(CASE WHEN ActivityState = 'Used' THEN 1 ELSE 0 END) AS Used, SUM(CASE WHEN ActivityState = 'No recent use' THEN 1 ELSE 0 END) AS NoRecentUse,
       SUM(CASE WHEN ActivityState = 'No use recorded' THEN 1 ELSE 0 END) AS NoUseRecorded, SUM(CASE WHEN ActivityState = 'Not known' THEN 1 ELSE 0 END) AS NotKnown,
       SUM(CASE WHEN ActivityState = 'Not applicable' THEN 1 ELSE 0 END) AS NotApplicable,
       SUM(CASE WHEN InvitationState = 'PendingAcceptance' THEN 1 ELSE 0 END) AS Pending, SUM(CASE WHEN Enabled = 0 THEN 1 ELSE 0 END) AS Disabled,
       MIN(DomainApproved) AS Approved, SUM(FlagCount) AS Findings, CASE MIN(DomainApproved) WHEN 1 THEN 'Yes' WHEN 0 THEN 'No' ELSE 'Not known' END AS ApprovedLabel
FROM Identity_Guest GROUP BY COALESCE(SourceDomain, '(unknown)');

-- Enabled members whose state of use is 'No recent use' (the newest recorded use of Exchange, Teams, SharePoint or OneDrive is more than InactiveDays before the refresh date of the usage report), with what they hold. HoldsPaid = 1 when a paid
-- licence is held (the rule NOUSE-LICENSED). Never a 'Not applicable' account (shared, room and equipment mailboxes, service accounts), never 'Not known' or 'No use recorded'; empty when no usage report is collected.
-- Check first: signals, not proof. The sign-in date plays no part in it.
DROP VIEW IF EXISTS Identity_NoUse;
CREATE VIEW Identity_NoUse AS
SELECT UserId, UserKey, UserPrincipalName, DisplayName, Department, CompanyName, CreatedDateTime, AgeDays, Licences, PaidLicences,
       CASE WHEN PaidLicences > 0 THEN 1 ELSE 0 END AS HoldsPaid, IsPrivileged, Tier, FlagCount, LastActivityUtc, LastActivityService, DaysSinceActivity, ActivityState, ActivityAsOfUtc, ActivityReason,
       ExchangeLastActivity, TeamsLastActivity, OneDriveLastActivity, SharePointLastActivity
FROM Identity_User WHERE Enabled = 1 AND UserType = 'Member' AND NoRecentUse = 1;

-- The use of the licensed services by service, as the usage reports record it: one row per service (Exchange, Teams, OneDrive, SharePoint) for the enabled members the services are expected to be used by.
-- AsOfUtc is the refresh date of the report that supplies the service (Exchange: the newest of the user-activity and the mailbox report; OneDrive and SharePoint: the user-activity report; Teams: the newest of the user-activity and the Teams report);
-- every date is measured against it, never against today. Members = enabled members that are not 'Not applicable'. Used = a use of this service within InactiveDays of AsOfUtc; NoRecentUse = the newest use is older; NoUseRecorded = a report lists the
-- member and shows no use of this service; NotKnown = no usage report lists the member at all (never counted as unused).
DROP VIEW IF EXISTS Identity_UseByService;
CREATE VIEW Identity_UseByService AS
WITH st AS MATERIALIZED (SELECT InactiveDays FROM Identity_Setting),
     sx AS MATERIALIZED (SELECT ActiveUsersAsOfUtc AS Au, ExchangeReportAsOfUtc AS Mu, TeamsReportAsOfUtc AS Tu FROM Identity_ActivityStatus),
     m AS MATERIALIZED (SELECT UserId, ActivityState, ListedInReports, ExchangeLastActivity AS Ex, TeamsLastActivity AS Te, OneDriveLastActivity AS Od, SharePointLastActivity AS Sp
                        FROM Identity_User WHERE Enabled = 1 AND UserType = 'Member' AND COALESCE(ActivityState, '') <> 'Not applicable'),
     s(Sort, Service, AsOf) AS (SELECT 1, 'Exchange', NULLIF(MAX(COALESCE(Au, ''), COALESCE(Mu, '')), '') FROM sx UNION ALL SELECT 2, 'Teams', NULLIF(MAX(COALESCE(Au, ''), COALESCE(Tu, '')), '') FROM sx
                                UNION ALL SELECT 3, 'OneDrive', NULLIF(COALESCE(Au, ''), '') FROM sx UNION ALL SELECT 4, 'SharePoint', NULLIF(COALESCE(Au, ''), '') FROM sx),
     d AS (SELECT s.Sort, s.Service, s.AsOf, m.UserId, m.ActivityState,
                  CASE s.Service WHEN 'Exchange' THEN m.Ex WHEN 'Teams' THEN m.Te WHEN 'OneDrive' THEN m.Od ELSE m.Sp END AS LastUse
           FROM s CROSS JOIN m)
SELECT Sort, Service, AsOf AS AsOfUtc, COUNT(*) AS Members,
       SUM(CASE WHEN ActivityState = 'Not known' THEN 1 ELSE 0 END) AS NotKnown,
       SUM(CASE WHEN ActivityState = 'Not known' THEN 0 WHEN LastUse IS NOT NULL AND AsOf IS NOT NULL AND julianday(AsOf) - julianday(LastUse) <= (SELECT InactiveDays FROM st) THEN 1 ELSE 0 END) AS Used,
       SUM(CASE WHEN ActivityState = 'Not known' THEN 0 WHEN LastUse IS NOT NULL AND AsOf IS NOT NULL AND julianday(AsOf) - julianday(LastUse) > (SELECT InactiveDays FROM st) THEN 1 ELSE 0 END) AS NoRecentUse,
       SUM(CASE WHEN ActivityState = 'Not known' THEN 0 WHEN LastUse IS NULL THEN 1 ELSE 0 END) AS NoUseRecorded
FROM d GROUP BY Sort, Service, AsOf;

-- One row per directory account: the FACTS a look-up or an export shows about the person, among them the last sign-in times as Microsoft's directory states them. THE LAST SIGN-IN IS A FACT, NOT A SIGN OF ACTIVITY: with device
-- sign-in and long-lived tokens people work for weeks without the date moving, a restart or a password log-in does not count, and work done through an application shows on the application. So these columns are plain columns:
-- no view, count, band, colour, sort or rule reads them (tests\Test-SignInGuard.ps1), and this view's name ends in Person, the marker of a look-up and export view.
--   LastSignInInteractive, LastSignInNonInteractive, LastSignInSuccessful  the three times of the directory (text, UTC), each as landed; empty when the feed has no row or no value. They are NOT combined: the newest of them would be a derived date.
--   SignInDataCollected  1 when the sign-in feed has landed anything (an empty date then says nothing: it is not 'never signed in').
--   ActivityState, LastActivityUtc, LastActivityService, ActivityAsOfUtc  the state of use of the services, as in Identity_Activity: the thing that says whether the services are used.
DROP VIEW IF EXISTS Identity_Person;
CREATE VIEW Identity_Person AS
WITH sf AS MATERIALIZED (SELECT CASE WHEN EXISTS (SELECT 1 FROM Entra_UserSignInActivity_Current) THEN 1 ELSE 0 END AS Collected),
     sg AS MATERIALIZED (SELECT UserId, LastSignInInteractive, LastSignInNonInteractive, LastSignInSuccessful
                         FROM (SELECT UserId, substr(LastSignInDateTime, 1, 19) AS LastSignInInteractive, substr(LastNonInteractiveSignInDateTime, 1, 19) AS LastSignInNonInteractive,
                                      substr(LastSuccessfulSignInDateTime, 1, 19) AS LastSignInSuccessful, ROW_NUMBER() OVER (PARTITION BY UserId) AS Rn
                               FROM Entra_UserSignInActivity_Current) WHERE Rn = 1)
SELECT u.UserId, u.UserKey, u.UserPrincipalName, u.DisplayName, u.UserType, u.Enabled, u.Department, u.CompanyName, u.CreatedDateTime,
       sg.LastSignInInteractive, sg.LastSignInNonInteractive, sg.LastSignInSuccessful, sf.Collected AS SignInDataCollected,
       u.ActivityState, u.LastActivityUtc, u.LastActivityService, u.ActivityAsOfUtc
FROM Identity_User u CROSS JOIN sf LEFT JOIN sg ON sg.UserId = u.UserId;

-- Every finding, one row per account and rule: the view the Overview's Needs attention table reads. Pack is 'identity'; Rule is the code of Identity_Rule;
-- Priority 1 high, 2 medium, 3 low (from Identity_Rule, so the setup table IdentityRule changes it); a switched-off rule gives no rows.
-- ObjectType is User or Guest, ObjectKey the object id in lower case (the key Identity_ObjectEntity and the engine's contract views use; the user principal name is in Identity_User, joined on UserId), ObjectName the display name; Detail says what was found, WhatToDo is one sentence for an administrator.
DROP VIEW IF EXISTS Identity_ActionAll;
CREATE VIEW Identity_ActionAll AS
WITH f AS MATERIALIZED (SELECT UserId, UserType, lower(UserId), DisplayName, Tier, RoleNames, Licences, PaidLicences, LastActivityUtc, LastActivityService, DaysSinceActivity, ActivityAsOfUtc, SourceDomain, InvitationState, InvitationChanged, CreatedDateTime,
                               FlagPrivWeak, FlagUnexplained, FlagExemptExpired, FlagWeakPhone, FlagPhoneBesideStrong, FlagGuestUnapproved, FlagGuestPending, FlagGuestNoUseRecorded, FlagGuestNoRecentUse,
                               FlagGuestDisabled, FlagNoUseLicensed, ExemptReason, ExemptValidUntil
                        FROM Identity_User
                        WHERE FlagPrivWeak = 1 OR FlagUnexplained = 1 OR FlagWeakPhone = 1 OR FlagPhoneBesideStrong = 1 OR FlagGuestUnapproved = 1 OR FlagGuestPending = 1 OR FlagGuestNoUseRecorded = 1
                           OR FlagGuestNoRecentUse = 1 OR FlagGuestDisabled = 1 OR FlagNoUseLicensed = 1),
     k AS (SELECT 'PRIV-WEAK' AS Rule, 'User' AS ObjectType, lower(UserId) AS ObjectKey, DisplayName AS ObjectName,
                  'Holds ' || COALESCE(RoleNames, 'a directory role') || '; sign-in protection: ' || Tier AS Detail,
                  'Register a phishing-resistant method (a security key or Windows Hello) for this administrator, or take the role away.' AS WhatToDo
           FROM f WHERE FlagPrivWeak = 1
           UNION ALL SELECT 'NOPROT', UserType, lower(UserId), DisplayName,
                  'No sign-in method registered' || CASE WHEN Licences > 0 THEN '; holds ' || Licences || ' licence(s)' ELSE '' END
                  ,
                  'Ask the person to register a sign-in method, or add an exemption with a reason if the account is meant to have none.'
           FROM f WHERE FlagUnexplained = 1 AND FlagExemptExpired = 0
           UNION ALL SELECT 'NOPROT-EXPIRED', UserType, lower(UserId), DisplayName,
                  'No sign-in method; the exemption "' || COALESCE(ExemptReason, '') || '" ended ' || COALESCE(ExemptValidUntil, 'earlier'),
                  'Renew the exemption with a new date if it still applies, otherwise ask the person to register a sign-in method.'
           FROM f WHERE FlagExemptExpired = 1
           UNION ALL SELECT 'WEAK-PHONE', UserType, lower(UserId), DisplayName, 'The strongest method is a phone',
                  'Ask the person to register the authenticator app or a security key.'
           FROM f WHERE FlagWeakPhone = 1
           UNION ALL SELECT 'PHONE-BESIDE-STRONG', UserType, lower(UserId), DisplayName, 'Strongest method ' || Tier || '; a phone method is still registered',
                  'Check that the default sign-in method is the strong one and remove the phone method if it is not needed.'
           FROM f WHERE FlagPhoneBesideStrong = 1
           UNION ALL SELECT 'GUEST-UNAPPROVED', 'Guest', lower(UserId), DisplayName, 'Guest from ' || COALESCE(SourceDomain, 'an unknown domain') || ', which is not an approved domain',
                  'Check first: ask the inviter whether this organisation may have guests, and what the guest owns or has access to (groups, teams, sites, files). Then approve the domain, or decide about the guest.'
           FROM f WHERE FlagGuestUnapproved = 1
           UNION ALL SELECT 'GUEST-PENDING', 'Guest', lower(UserId), DisplayName, 'Invitation not accepted since ' || substr(COALESCE(InvitationChanged, CreatedDateTime), 1, 10),
                  'Check first: ask the inviter whether the guest is still wanted. If so, resend the invitation; if not, check what the guest owns or has access to before any deletion.'
           FROM f WHERE FlagGuestPending = 1
           UNION ALL SELECT 'GUEST-NO-USE-RECORDED', 'Guest', lower(UserId), DisplayName, 'Accepted; no use of Exchange, Teams, SharePoint or OneDrive recorded in Microsoft''s usage report as of ' || COALESCE(ActivityAsOfUtc, 'an unknown date') || '; created ' || substr(CreatedDateTime, 1, 10),
                  'Check first: ask the person who invited this guest whether the access is still needed (the usage reports list guests only in part: signals, not proof), and what the guest owns or has access to, before any removal.'
           FROM f WHERE FlagGuestNoUseRecorded = 1
           UNION ALL SELECT 'GUEST-NO-RECENT-USE', 'Guest', lower(UserId), DisplayName, 'Last recorded use ' || substr(LastActivityUtc, 1, 10) || ' (' || COALESCE(LastActivityService, 'a service') || ') in Microsoft''s usage report as of ' || COALESCE(ActivityAsOfUtc, 'an unknown date') || '; ' || COALESCE(DaysSinceActivity, 0) || ' days before that date',
                  'Check first: ask the person who invited this guest whether the access is still needed (use of the services is not the only way a guest works: signals, not proof), and what the guest owns or has access to, before any removal.'
           FROM f WHERE FlagGuestNoRecentUse = 1
           UNION ALL SELECT 'GUEST-DISABLED', 'Guest', lower(UserId), DisplayName, 'The guest account is disabled but still in the directory',
                  'Check first: who disabled the account and why, and what the guest owns or has access to (groups, teams, sites, files). Then enable it if it was disabled by mistake, or decide about its removal.'
           FROM f WHERE FlagGuestDisabled = 1
           UNION ALL SELECT 'NOUSE-LICENSED', 'User', lower(UserId), DisplayName,
                  CASE WHEN LastActivityUtc IS NULL THEN 'No use of Exchange, Teams, SharePoint or OneDrive recorded in Microsoft''s usage report as of ' || COALESCE(ActivityAsOfUtc, 'an unknown date') ELSE 'No use since ' || substr(LastActivityUtc, 1, 10) || ' (last recorded: ' || COALESCE(LastActivityService, 'a service') || ') in Microsoft''s usage report as of ' || COALESCE(ActivityAsOfUtc, 'an unknown date') END || '; holds ' || PaidLicences || ' paid licence(s)',
                  'Check first: ask the person or the manager whether the paid licence is still needed, then take it away or disable the account if the person has left. Signals, not proof: the usage reports show use of Exchange, Teams, SharePoint and OneDrive only.'
           FROM f WHERE FlagNoUseLicensed = 1)
SELECT 'identity' AS Pack, r.Rule, r.Priority, k.ObjectType, k.ObjectKey, k.ObjectName, k.Detail, k.WhatToDo
FROM k JOIN Identity_Rule r ON r.Rule = k.Rule AND r.Enabled = 1
WHERE r.Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'identity' AND State = 'Not collected');

-- What changed between the two newest complete loads of the methods feed, for the users read in both loads: one row per user with the tier before and after (changed or not).
-- (No names here: Identity_TierChange adds them for the users that moved, so that the matrix does not read the directory.)
-- With one complete load there is no earlier one and the view has no rows. Move: 'Upgrade' (a stronger tier), 'Downgrade', 'Same'. A visit feed reads a part of the users per load;
-- only users whose methods were read in both loads are compared. A user read in the newest load with no method that counts has tier None.
DROP VIEW IF EXISTS Identity_TierPair;
CREATE VIEW Identity_TierPair AS
WITH l AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'graph-user-auth-methods' AND Status = 'Complete') WHERE NewBase = 0),
     c AS MATERIALIZED (SELECT (SELECT LoadId FROM l WHERE Rn = 1) AS N, (SELECT EndedUtc FROM l WHERE Rn = 1) AS NE, (SELECT LoadId FROM l WHERE Rn = 2) AS P, (SELECT EndedUtc FROM l WHERE Rn = 2) AS PE),
     mt AS MATERIALIZED (SELECT MethodKey, TierRank FROM Identity_MethodTier),
     both AS MATERIALIZED (SELECT UserId FROM Entra_UserAuthMethodVisit WHERE State = 'Active' AND _LoadId IN ((SELECT N FROM c), (SELECT P FROM c)) AND (SELECT P FROM c) IS NOT NULL
                           GROUP BY UserId HAVING COUNT(DISTINCT _LoadId) = 2),
     g AS MATERIALIZED (SELECT m._LoadId AS L, m.UserId, MIN(COALESCE(mt.TierRank, 4)) AS R FROM Entra_UserAuthMethod m LEFT JOIN mt ON mt.MethodKey = replace(lower(m.MethodType), 'authenticationmethod', '')
                        WHERE m._LoadId IN ((SELECT N FROM c), (SELECT P FROM c)) GROUP BY m._LoadId, m.UserId),
     t AS (SELECT b.UserId, COALESCE(gp.R, 4) AS FromRank, COALESCE(gn.R, 4) AS ToRank FROM both b LEFT JOIN g gn ON gn.UserId = b.UserId AND gn.L = (SELECT N FROM c) LEFT JOIN g gp ON gp.UserId = b.UserId AND gp.L = (SELECT P FROM c))
SELECT (SELECT N FROM c) AS LoadId, (SELECT NE FROM c) AS LoadedUtc, (SELECT P FROM c) AS PreviousLoadId, (SELECT PE FROM c) AS PreviousLoadedUtc,
       t.UserId, t.FromRank, CASE t.FromRank WHEN 1 THEN 'Phishing-resistant' WHEN 2 THEN 'Strong app' WHEN 3 THEN 'Phone' ELSE 'None' END AS FromTier,
       t.ToRank, CASE t.ToRank WHEN 1 THEN 'Phishing-resistant' WHEN 2 THEN 'Strong app' WHEN 3 THEN 'Phone' ELSE 'None' END AS ToTier,
       CASE WHEN t.ToRank < t.FromRank THEN 'Upgrade' WHEN t.ToRank > t.FromRank THEN 'Downgrade' ELSE 'Same' END AS Move
FROM t;

-- The users whose tier changed between the two newest complete loads of the methods feed (Identity_TierPair without the unchanged ones), with their names.
DROP VIEW IF EXISTS Identity_TierChange;
CREATE VIEW Identity_TierChange AS
WITH p AS MATERIALIZED (SELECT * FROM Identity_TierPair WHERE Move <> 'Same'),
     us AS MATERIALIZED (SELECT Id, UserPrincipalName, DisplayName, Department, UserType FROM Entra_User_Current WHERE Id IN (SELECT UserId FROM p))
SELECT p.LoadId, p.LoadedUtc, p.PreviousLoadId, p.PreviousLoadedUtc, p.UserId, lower(trim(us.UserPrincipalName)) AS UserKey, us.UserPrincipalName, us.DisplayName, us.Department,
       COALESCE(NULLIF(trim(us.UserType), ''), 'Member') AS UserType, p.FromRank, p.FromTier, p.ToRank, p.ToTier, p.Move
FROM p LEFT JOIN us ON us.Id = p.UserId;

-- The from/to matrix of the tier moves: one row per tier before and tier after (the diagonal is the users who stayed). Only combinations that occur have a row.
DROP VIEW IF EXISTS Identity_TierMatrix;
CREATE VIEW Identity_TierMatrix AS
SELECT FromRank, FromTier, ToRank, ToTier, COUNT(*) AS Users FROM Identity_TierPair GROUP BY FromRank, FromTier, ToRank, ToTier;

-- Users added and removed between the two newest complete loads of graph-users: in the newest load and not in the one before ('Added'), the other way ('Removed').
-- UserType Guest or Member, so guests added and removed are the rows of that type. With one complete load there is no earlier one and the view has no rows.
-- A removed user is shown with the data of the earlier load.
DROP VIEW IF EXISTS Identity_UserChange;
CREATE VIEW Identity_UserChange AS
WITH l AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'graph-users' AND Status = 'Complete') WHERE NewBase = 0),
     c AS MATERIALIZED (SELECT (SELECT LoadId FROM l WHERE Rn = 1) AS N, (SELECT EndedUtc FROM l WHERE Rn = 1) AS NE, (SELECT LoadId FROM l WHERE Rn = 2) AS P, (SELECT EndedUtc FROM l WHERE Rn = 2) AS PE),
     un AS MATERIALIZED (SELECT Id FROM Entra_User WHERE _LoadId = (SELECT N FROM c) AND (SELECT P FROM c) IS NOT NULL),
     up AS MATERIALIZED (SELECT Id FROM Entra_User WHERE _LoadId = (SELECT P FROM c))
SELECT (SELECT N FROM c) AS LoadId, (SELECT NE FROM c) AS LoadedUtc, (SELECT P FROM c) AS PreviousLoadId, (SELECT PE FROM c) AS PreviousLoadedUtc, 'Added' AS Change, u.Id AS UserId, u.UserPrincipalName, u.DisplayName,
       COALESCE(NULLIF(trim(u.UserType), ''), 'Member') AS UserType, u.Department, substr(u.CreatedDateTime, 1, 10) AS CreatedDate,
       CASE WHEN lower(CAST(u.AccountEnabled AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS Enabled
FROM Entra_User u WHERE u._LoadId = (SELECT N FROM c) AND (SELECT P FROM c) IS NOT NULL AND u.Id NOT IN (SELECT Id FROM up)
UNION ALL
SELECT (SELECT N FROM c), (SELECT NE FROM c), (SELECT P FROM c), (SELECT PE FROM c), 'Removed', u.Id, u.UserPrincipalName, u.DisplayName, COALESCE(NULLIF(trim(u.UserType), ''), 'Member'), u.Department, substr(u.CreatedDateTime, 1, 10),
       CASE WHEN lower(CAST(u.AccountEnabled AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END
FROM Entra_User u WHERE u._LoadId = (SELECT P FROM c) AND (SELECT N FROM c) IS NOT NULL AND u.Id NOT IN (SELECT Id FROM un);

-- The headline numbers of the data as it is now: one row. Each is the count of the view named in brackets (tests\Test-IdentityReport.ps1 checks that).
--   Users, Members, Guests, EnabledMembers (Identity_User).  MembersRead = enabled accounts the methods feed read (Identity_TierCount).  NotRead = enabled members it has not read.
--   TierPhishingResistant, TierStrongApp, TierPhone, TierNone (Identity_TierCount, by tier).
--   NoProtection (Identity_NoProtection), Unexplained (its Status Unexplained or Exemption ended), ExemptionEnded (Exemption ended), Explained, NoMethodRoutine (enabled, read, no method, Not applicable: left off the worklist).
--   Privileged (Identity_Privileged where IsPrivileged and Enabled), PrivilegedBelowTop (Priority1: methods read and below the top tier), PrivilegedDisabled; PrivilegedNotRead (appended, last column): enabled privileged accounts whose methods were not read, which no rule judges.
--   GuestPending, GuestNoUseRecorded, GuestNoRecentUse, GuestDisabled, GuestUnapproved (Identity_Guest flags).  GuestDomains (Identity_GuestDomain).
--   NoRecentUse (Identity_NoUse), NoUseLicensed (its HoldsPaid), PhoneBesideStrong (Identity_PhoneBesideStrong).  No column of this view reads or counts a sign-in date.
--   MembersUsed, MembersNoRecentUse, MembersNoUseRecorded, MembersNotKnown, MembersNotApplicable: the ENABLED MEMBERS by ActivityState; Not known and Not applicable are counted apart and are never findings.
--   At the end: ActivityUsed ('Used'), ActivityNoRecentUse ('No recent use'), ActivityNoUseRecorded ('No use recorded'), ActivityNotCollected ('Not known' because no usage report is collected), ActivityNotApplicable, ActivityNotKnown (every 'Not known') and ActivityNotListed (of those, no report lists the account) = accounts (every user, members and guests) by Identity_User.ActivityState; Used + NoRecentUse + NoUseRecorded + NotKnown + NotApplicable = Users unless the reports hide the names.  ApprovedDomains, Exemptions (rows of the setup tables).
-- Not collected is not zero (round 15): a column that counts what a feed read is NULL while that feed has no completed load (never attempted, failed, only running), never 0. 39 of the 42 columns rest on a feed that way; the feeds each column rests on were found by making each feed of the pack never attempted in turn (tests\Test-NeverAttempted.ps1).
DROP VIEW IF EXISTS Identity_Counter;
CREATE VIEW Identity_Counter AS
WITH cm AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN Feed = 'graph-directory-role-assignments' THEN Collected = 'none' END), 1) AS F1, COALESCE(MAX(CASE WHEN Feed = 'graph-groups' THEN Collected = 'none' END), 1) AS F2, COALESCE(MAX(CASE WHEN Feed = 'graph-report-active-users' THEN Collected = 'none' END), 1) AS F3, COALESCE(MAX(CASE WHEN Feed = 'graph-user-auth-methods' THEN Collected = 'none' END), 1) AS F4, COALESCE(MAX(CASE WHEN Feed = 'graph-user-licenses' THEN Collected = 'none' END), 1) AS F5, COALESCE(MAX(CASE WHEN Feed = 'graph-users' THEN Collected = 'none' END), 1) AS F6 FROM Mgg_PackFreshness WHERE Pack = 'identity' AND Feed IS NOT NULL),
     cb AS MATERIALIZED (
WITH u AS MATERIALIZED (SELECT UserType, Enabled, MethodsRead, TierRank, FlagNoProtection, FlagUnexplained, FlagExemptExpired, IsPrivileged, FlagPrivWeak, RoleCount, NoRecentUse, PaidLicences, FlagPhoneBesideStrong,
                               FlagGuestPending, FlagGuestNoUseRecorded, FlagGuestNoRecentUse, FlagGuestDisabled, FlagGuestUnapproved, SourceDomain, ActivityState, ActivityReason FROM Identity_User)
SELECT COUNT(*) AS Users,
       COALESCE(SUM(UserType <> 'Guest'), 0) AS Members, COALESCE(SUM(UserType = 'Guest'), 0) AS Guests,
       COALESCE(SUM(UserType <> 'Guest' AND Enabled = 1), 0) AS EnabledMembers,
       COALESCE(SUM(MethodsRead = 1 AND Enabled = 1), 0) AS MembersRead,
       COALESCE(SUM(UserType <> 'Guest' AND Enabled = 1 AND MethodsRead = 0), 0) AS NotRead,
       COALESCE(SUM(MethodsRead = 1 AND Enabled = 1 AND TierRank = 1), 0) AS TierPhishingResistant,
       COALESCE(SUM(MethodsRead = 1 AND Enabled = 1 AND TierRank = 2), 0) AS TierStrongApp,
       COALESCE(SUM(MethodsRead = 1 AND Enabled = 1 AND TierRank = 3), 0) AS TierPhone,
       COALESCE(SUM(MethodsRead = 1 AND Enabled = 1 AND TierRank = 4), 0) AS TierNone,
       COALESCE(SUM(FlagNoProtection), 0) AS NoProtection, COALESCE(SUM(FlagUnexplained), 0) AS Unexplained, COALESCE(SUM(FlagExemptExpired), 0) AS ExemptionEnded,
       COALESCE(SUM(FlagNoProtection = 1 AND FlagUnexplained = 0), 0) AS Explained,
       COALESCE(SUM(MethodsRead = 1 AND Enabled = 1 AND TierRank = 4 AND FlagNoProtection = 0), 0) AS NoMethodRoutine,
       COALESCE(SUM(IsPrivileged = 1 AND Enabled = 1), 0) AS Privileged, COALESCE(SUM(FlagPrivWeak), 0) AS PrivilegedBelowTop, COALESCE(SUM(RoleCount > 0 AND Enabled = 0), 0) AS PrivilegedDisabled,
       COALESCE(SUM(FlagGuestPending), 0) AS GuestPending, COALESCE(SUM(FlagGuestNoUseRecorded), 0) AS GuestNoUseRecorded, COALESCE(SUM(FlagGuestNoRecentUse), 0) AS GuestNoRecentUse,
       COALESCE(SUM(FlagGuestDisabled), 0) AS GuestDisabled, COALESCE(SUM(FlagGuestUnapproved), 0) AS GuestUnapproved,
       COUNT(DISTINCT CASE WHEN UserType = 'Guest' THEN COALESCE(SourceDomain, '(unknown)') END) AS GuestDomains,
       COALESCE(SUM(Enabled = 1 AND UserType = 'Member' AND NoRecentUse = 1), 0) AS NoRecentUse,
       COALESCE(SUM(Enabled = 1 AND UserType = 'Member' AND NoRecentUse = 1 AND PaidLicences > 0), 0) AS NoUseLicensed,
       COALESCE(SUM(Enabled = 1 AND UserType = 'Member' AND ActivityState = 'Used'), 0) AS MembersUsed, COALESCE(SUM(Enabled = 1 AND UserType = 'Member' AND ActivityState = 'No recent use'), 0) AS MembersNoRecentUse,
       COALESCE(SUM(Enabled = 1 AND UserType = 'Member' AND ActivityState = 'No use recorded'), 0) AS MembersNoUseRecorded, COALESCE(SUM(Enabled = 1 AND UserType = 'Member' AND ActivityState = 'Not known'), 0) AS MembersNotKnown,
       COALESCE(SUM(Enabled = 1 AND UserType = 'Member' AND ActivityState = 'Not applicable'), 0) AS MembersNotApplicable,
       COALESCE(SUM(FlagPhoneBesideStrong), 0) AS PhoneBesideStrong,
       (SELECT COUNT(*) FROM Setup_IdentityApprovedDomain WHERE NULLIF(trim(Domain), '') IS NOT NULL) AS ApprovedDomains,
       (SELECT COUNT(*) FROM Setup_IdentityExemption WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL) AS Exemptions,
       COALESCE(SUM(ActivityState = 'Used'), 0) AS ActivityUsed, COALESCE(SUM(ActivityState = 'No recent use'), 0) AS ActivityNoRecentUse, COALESCE(SUM(ActivityState = 'No use recorded'), 0) AS ActivityNoUseRecorded,
       COALESCE(SUM(ActivityState = 'Not known' AND ActivityReason LIKE 'usage reports not collected%'), 0) AS ActivityNotCollected, COALESCE(SUM(ActivityState = 'Not applicable'), 0) AS ActivityNotApplicable,
       COALESCE(SUM(ActivityState = 'Not known'), 0) AS ActivityNotKnown, COALESCE(SUM(ActivityState = 'Not known' AND ActivityReason LIKE 'not listed%'), 0) AS ActivityNotListed,
       COALESCE(SUM(IsPrivileged = 1 AND Enabled = 1 AND MethodsRead = 0), 0) AS PrivilegedNotRead
FROM u
)
SELECT CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."Users" END AS "Users",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."Members" END AS "Members",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."Guests" END AS "Guests",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."EnabledMembers" END AS "EnabledMembers",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."MembersRead" END AS "MembersRead",
       cb."NotRead" AS "NotRead",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."TierPhishingResistant" END AS "TierPhishingResistant",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."TierStrongApp" END AS "TierStrongApp",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."TierPhone" END AS "TierPhone",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."TierNone" END AS "TierNone",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."NoProtection" END AS "NoProtection",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."Unexplained" END AS "Unexplained",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."ExemptionEnded" END AS "ExemptionEnded",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."Explained" END AS "Explained",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."NoMethodRoutine" END AS "NoMethodRoutine",
       CASE WHEN cm.F1 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."Privileged" END AS "Privileged",
       CASE WHEN cm.F1 = 1 OR cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."PrivilegedBelowTop" END AS "PrivilegedBelowTop",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."PrivilegedDisabled" END AS "PrivilegedDisabled",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."GuestPending" END AS "GuestPending",
       CASE WHEN cm.F3 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."GuestNoUseRecorded" END AS "GuestNoUseRecorded",
       CASE WHEN cm.F3 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."GuestNoRecentUse" END AS "GuestNoRecentUse",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."GuestDisabled" END AS "GuestDisabled",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."GuestUnapproved" END AS "GuestUnapproved",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."GuestDomains" END AS "GuestDomains",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."NoRecentUse" END AS "NoRecentUse",
       CASE WHEN cm.F5 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."NoUseLicensed" END AS "NoUseLicensed",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."MembersUsed" END AS "MembersUsed",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."MembersNoRecentUse" END AS "MembersNoRecentUse",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."MembersNoUseRecorded" END AS "MembersNoUseRecorded",
       cb."MembersNotKnown" AS "MembersNotKnown",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."MembersNotApplicable" END AS "MembersNotApplicable",
       CASE WHEN cm.F4 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."PhoneBesideStrong" END AS "PhoneBesideStrong",
       cb."ApprovedDomains" AS "ApprovedDomains",
       cb."Exemptions" AS "Exemptions",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."ActivityUsed" END AS "ActivityUsed",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."ActivityNoRecentUse" END AS "ActivityNoRecentUse",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."ActivityNoUseRecorded" END AS "ActivityNoUseRecorded",
       cb."ActivityNotCollected" AS "ActivityNotCollected",
       CASE WHEN cm.F6 = 1 THEN NULL ELSE cb."ActivityNotApplicable" END AS "ActivityNotApplicable",
       cb."ActivityNotKnown" AS "ActivityNotKnown",
       cb."ActivityNotListed" AS "ActivityNotListed",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."PrivilegedNotRead" END AS "PrivilegedNotRead"
FROM cb CROSS JOIN cm;

-- The headline numbers per complete load, to chart history. Long form: one row per load, subject and metric.
--   Subject 'Users'     load of graph-users: Count (rows of the load), Guests, Enabled members.
--   Subject 'Strength'  load of graph-user-auth-methods: Phishing-resistant, Strong app, Phone, None = users read in that load by their strongest tier (a visit feed reads a part of the users
--                       per load, so these are the users that load read, not the tenant), Users read.
-- Only the newest 12 loads of each feed are counted.
DROP VIEW IF EXISTS Identity_CounterHistory;
CREATE VIEW Identity_CounterHistory AS
WITH lu AS MATERIALIZED (SELECT LoadId, EndedUtc FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn FROM Load WHERE Feed = 'graph-users' AND Status = 'Complete') WHERE Rn <= 12),
     la AS MATERIALIZED (SELECT LoadId, EndedUtc FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn FROM Load WHERE Feed = 'graph-user-auth-methods' AND Status = 'Complete') WHERE Rn <= 12),
     ux AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N, SUM(CASE WHEN UserType = 'Guest' THEN 1 ELSE 0 END) AS Guests,
                                SUM(CASE WHEN COALESCE(UserType, 'Member') <> 'Guest' AND lower(CAST(AccountEnabled AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END) AS EnabledMembers
                         FROM Entra_User WHERE _LoadId IN (SELECT LoadId FROM lu) GROUP BY _LoadId),
     mt AS MATERIALIZED (SELECT MethodKey, TierRank FROM Identity_MethodTier),
     vx AS MATERIALIZED (SELECT _LoadId AS LoadId, UserId FROM Entra_UserAuthMethodVisit WHERE State = 'Active' AND _LoadId IN (SELECT LoadId FROM la)),
     gx AS MATERIALIZED (SELECT m._LoadId AS LoadId, m.UserId, MIN(COALESCE(mt.TierRank, 4)) AS R FROM Entra_UserAuthMethod m LEFT JOIN mt ON mt.MethodKey = replace(lower(m.MethodType), 'authenticationmethod', '')
                         WHERE m._LoadId IN (SELECT LoadId FROM la) GROUP BY m._LoadId, m.UserId),
     tx AS MATERIALIZED (SELECT v.LoadId, COALESCE(g.R, 4) AS R, COUNT(*) AS N FROM vx v LEFT JOIN gx g ON g.LoadId = v.LoadId AND g.UserId = v.UserId GROUP BY v.LoadId, COALESCE(g.R, 4))
SELECT lu.LoadId, lu.EndedUtc AS LoadedUtc, 'Users' AS Subject, 'Count' AS Metric, COALESCE(ux.N, 0) AS Value FROM lu LEFT JOIN ux ON ux.LoadId = lu.LoadId
UNION ALL SELECT lu.LoadId, lu.EndedUtc, 'Users', 'Guests', COALESCE(ux.Guests, 0) FROM lu LEFT JOIN ux ON ux.LoadId = lu.LoadId
UNION ALL SELECT lu.LoadId, lu.EndedUtc, 'Users', 'Enabled members', COALESCE(ux.EnabledMembers, 0) FROM lu LEFT JOIN ux ON ux.LoadId = lu.LoadId
UNION ALL SELECT la.LoadId, la.EndedUtc, 'Strength', 'Phishing-resistant', COALESCE((SELECT N FROM tx WHERE tx.LoadId = la.LoadId AND tx.R = 1), 0) FROM la
UNION ALL SELECT la.LoadId, la.EndedUtc, 'Strength', 'Strong app', COALESCE((SELECT N FROM tx WHERE tx.LoadId = la.LoadId AND tx.R = 2), 0) FROM la
UNION ALL SELECT la.LoadId, la.EndedUtc, 'Strength', 'Phone', COALESCE((SELECT N FROM tx WHERE tx.LoadId = la.LoadId AND tx.R = 3), 0) FROM la
UNION ALL SELECT la.LoadId, la.EndedUtc, 'Strength', 'None', COALESCE((SELECT N FROM tx WHERE tx.LoadId = la.LoadId AND tx.R = 4), 0) FROM la
UNION ALL SELECT la.LoadId, la.EndedUtc, 'Strength', 'Users read', COALESCE((SELECT SUM(N) FROM tx WHERE tx.LoadId = la.LoadId), 0) FROM la;

-- The settings of the entity dimension (docs\entity-dimension.md) as this pack reads them, one row, from the setup table Setup_EntitySetting (Name, Value).
-- An empty, missing or not understood value means the default. Names and values are not case sensitive; if a name is in the table twice the first row counts.
--   UserEntityAttribute  the user attribute that names a person's entity: Department, CompanyName, JobTitle, OfficeLocation, City, Country, UsageLocation, EmployeeType, ExtensionAttribute1, ExtensionAttribute2, ExtensionAttribute3, ExtensionAttribute4, ExtensionAttribute5, ExtensionAttribute6, ExtensionAttribute7, ExtensionAttribute8, ExtensionAttribute9, ExtensionAttribute10, ExtensionAttribute11, ExtensionAttribute12, ExtensionAttribute13, ExtensionAttribute14, ExtensionAttribute15. Default Department.
--                        Any other text is ignored (UserEntityAttributeValid = 0) and the default is used.
--   UserEntityByDomain   1 = a person with no mapped attribute value is looked up by the domain of the mail address (Setup_EntityMap, Kind Domain). Default 0.
DROP VIEW IF EXISTS Identity_EntitySetting;
CREATE VIEW Identity_EntitySetting AS
SELECT
    COALESCE(CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentityattribute' ORDER BY rowid LIMIT 1)) WHEN 'department' THEN 'Department' WHEN 'companyname' THEN 'CompanyName' WHEN 'jobtitle' THEN 'JobTitle' WHEN 'officelocation' THEN 'OfficeLocation' WHEN 'city' THEN 'City' WHEN 'country' THEN 'Country' WHEN 'usagelocation' THEN 'UsageLocation' WHEN 'employeetype' THEN 'EmployeeType' WHEN 'extensionattribute1' THEN 'ExtensionAttribute1' WHEN 'extensionattribute2' THEN 'ExtensionAttribute2' WHEN 'extensionattribute3' THEN 'ExtensionAttribute3' WHEN 'extensionattribute4' THEN 'ExtensionAttribute4' WHEN 'extensionattribute5' THEN 'ExtensionAttribute5' WHEN 'extensionattribute6' THEN 'ExtensionAttribute6' WHEN 'extensionattribute7' THEN 'ExtensionAttribute7' WHEN 'extensionattribute8' THEN 'ExtensionAttribute8' WHEN 'extensionattribute9' THEN 'ExtensionAttribute9' WHEN 'extensionattribute10' THEN 'ExtensionAttribute10' WHEN 'extensionattribute11' THEN 'ExtensionAttribute11' WHEN 'extensionattribute12' THEN 'ExtensionAttribute12' WHEN 'extensionattribute13' THEN 'ExtensionAttribute13' WHEN 'extensionattribute14' THEN 'ExtensionAttribute14' WHEN 'extensionattribute15' THEN 'ExtensionAttribute15' END, 'Department') AS UserEntityAttribute,
    CASE WHEN COALESCE((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentityattribute' ORDER BY rowid LIMIT 1), '') = '' OR CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentityattribute' ORDER BY rowid LIMIT 1)) WHEN 'department' THEN 'Department' WHEN 'companyname' THEN 'CompanyName' WHEN 'jobtitle' THEN 'JobTitle' WHEN 'officelocation' THEN 'OfficeLocation' WHEN 'city' THEN 'City' WHEN 'country' THEN 'Country' WHEN 'usagelocation' THEN 'UsageLocation' WHEN 'employeetype' THEN 'EmployeeType' WHEN 'extensionattribute1' THEN 'ExtensionAttribute1' WHEN 'extensionattribute2' THEN 'ExtensionAttribute2' WHEN 'extensionattribute3' THEN 'ExtensionAttribute3' WHEN 'extensionattribute4' THEN 'ExtensionAttribute4' WHEN 'extensionattribute5' THEN 'ExtensionAttribute5' WHEN 'extensionattribute6' THEN 'ExtensionAttribute6' WHEN 'extensionattribute7' THEN 'ExtensionAttribute7' WHEN 'extensionattribute8' THEN 'ExtensionAttribute8' WHEN 'extensionattribute9' THEN 'ExtensionAttribute9' WHEN 'extensionattribute10' THEN 'ExtensionAttribute10' WHEN 'extensionattribute11' THEN 'ExtensionAttribute11' WHEN 'extensionattribute12' THEN 'ExtensionAttribute12' WHEN 'extensionattribute13' THEN 'ExtensionAttribute13' WHEN 'extensionattribute14' THEN 'ExtensionAttribute14' WHEN 'extensionattribute15' THEN 'ExtensionAttribute15' END IS NOT NULL THEN 1 ELSE 0 END AS UserEntityAttributeValid,
    CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentitybydomain' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 0 END AS UserEntityByDomain;

-- Which entity (organisational unit) each person belongs to, and how we know (docs\entity-dimension.md). One row per directory user. Read by Mgg_ObjectEntity.
--   ObjectKey    the user's object id in lower case (the PersonKey of the ownership contract). An exception (Setup_EntityException, ObjectType User) names the person by
--                this id or by the user principal name.
--   Entity       NULL when it could not be told (Confidence 6 or 7). EntityGroup comes from Setup_Entity (NULL when the entity is not listed there).
--   EntityGroupLabel (last column, beyond the contract's nine) never NULL: the group; '(no group)' for an entity not listed in Setup_Entity or with no group; else the Confidence words ('6 Unmapped', '7 Unknown') (docs\entity-dimension.md, 'Words for no entity').
--   Confidence   '1 Set explicitly'  an exception row. It always wins, for as long as the row is there (the latest DecidedOn counts when there are several).
--                '2 Own attribute'   a member: the attribute named by the setting UserEntityAttribute, looked up in Setup_EntityMap (Kind UserAttribute); with UserEntityByDomain = 1
--                                    a member with no mapped value is looked up by the domain of the mail address (Kind Domain, the user principal name when there is no mail).
--                                    A guest: only the domain of the mail address (Kind Domain), never the attribute, whatever UserEntityByDomain says.
--                '6 Unmapped'        a source value exists and Setup_EntityMap does not know it. Detail IS the value (the attribute value, else the domain): group by it to
--                                    see what to add to the map.
--                '7 Unknown'         no source value at all (empty attribute, no mail address). A different problem with a different person to fix it: the directory, not the map.
--   Source       what decided it: Setup_EntityException, User attribute <name>, Mail domain, or what was looked at when nothing decided.
DROP VIEW IF EXISTS Identity_ObjectEntity;
CREATE VIEW Identity_ObjectEntity AS
WITH st AS MATERIALIZED (SELECT UserEntityAttribute AS Attr, UserEntityByDomain AS ByDomain FROM Identity_EntitySetting),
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
SELECT 'identity' AS Pack, 'User' AS ObjectType, r.K AS ObjectKey, r.DisplayName AS ObjectName,
       CASE WHEN r.Rank <= 2 THEN COALESCE(se.Entity, r.Raw) END AS Entity,
       CASE WHEN r.Rank <= 2 THEN se.EntityGroup END AS EntityGroup,
       CASE r.Rank WHEN 1 THEN '1 Set explicitly' WHEN 2 THEN '2 Own attribute' WHEN 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS Confidence,
       CASE WHEN r.Rank = 1 THEN 'Setup_EntityException'
            WHEN r.Rank = 2 AND r.AttrEntity IS NOT NULL THEN 'User attribute ' || r.Attr
            WHEN r.Rank = 2 THEN 'Mail domain'
            WHEN r.AttrUsed IS NOT NULL THEN 'User attribute ' || r.Attr
            WHEN r.DomUsed IS NOT NULL THEN 'Mail domain'
            WHEN r.IsGuest = 1 THEN 'Mail domain' ELSE 'User attribute ' || r.Attr END AS Source,
       CASE WHEN r.Rank = 1 THEN 'decided' || COALESCE(' by ' || r.ExBy, '') || COALESCE(' on ' || r.ExOn, '') || COALESCE(': ' || r.ExNote, '')
            WHEN r.Rank = 2 AND r.AttrEntity IS NOT NULL THEN r.Attr || ' = ' || r.AttrUsed
            WHEN r.Rank = 2 THEN 'mail domain ' || r.DomUsed
            WHEN r.Rank = 6 THEN COALESCE(r.AttrUsed, r.DomUsed)
            WHEN r.IsGuest = 1 THEN 'guest with no mail address'
            WHEN r.ByDomain = 1 THEN 'no ' || r.Attr || ' value and no mail address' ELSE 'no ' || r.Attr || ' value' END AS Detail,
       CASE WHEN r.Rank <= 2 THEN COALESCE(se.EntityGroup, '(no group)') WHEN r.Rank = 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS EntityGroupLabel,
       CASE WHEN r.Rank <= 2 THEN COALESCE(se.Entity, r.Raw) WHEN r.Rank = 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS EntityLabel
FROM r LEFT JOIN se ON se.K = lower(trim(r.Raw));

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
DROP VIEW IF EXISTS Identity_ActivitySetting;
CREATE VIEW Identity_ActivitySetting AS
SELECT
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_ActivitySetting WHERE lower(trim(Setting)) = 'inactivedays' AND trim(Value) GLOB '[0-9]*' LIMIT 1), (SELECT CAST(trim(Value) AS INTEGER) FROM Setup_IdentitySetting WHERE lower(trim(Setting)) = 'inactivedays' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 90) AS InactiveDays,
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
--                                                and Identity_ActivityStatus says so in one sentence. Nothing else is done for that case.
--   ActivityAsOfUtc      the refresh date of the report that supplied LastActivityUtc (an account with no activity: the newest refresh date of the reports) - the date to show as "data as of"
--   ActivityReason       why 'Not applicable' or 'Not known'; empty for the others
--   ActivityNote         one sentence a screen can show beside the state, naming the source and its date, for example: No use of Exchange, Teams, SharePoint or OneDrive recorded in Microsoft's usage report as of 2026-12-18.
--   ListedInReports      1 when a feed with matched rows has a row for the account (a guest or an unlicensed account is mostly not listed: then 'Not known', not 'No use recorded')
--   ActivitySource       the feeds that contributed with their data as of date (the report's own refresh date), one text for all rows
--   InactiveDays         the setting in force
DROP VIEW IF EXISTS Identity_Activity;
CREATE VIEW Identity_Activity AS
WITH st AS MATERIALIZED (SELECT InactiveDays, BuiltInServiceAccountPatterns AS Builtin FROM Identity_ActivitySetting),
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
--          it says so and names the setting to switch off; every column of recorded use in Identity_Activity is then NULL.
DROP VIEW IF EXISTS Identity_ActivityStatus;
CREATE VIEW Identity_ActivityStatus AS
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
       (SELECT COUNT(*) FROM Identity_Activity WHERE ActivityState = 'Not known' AND ActivityReason LIKE 'not listed%') AS AccountsNotListed,
       CASE WHEN ReportRows > 0 AND ReportRowsMatched = 0
            THEN 'The usage reports hide the user names, so activity cannot be matched to accounts: switch off "Display concealed user, group, and site names in all reports" in the Microsoft 365 admin center (Settings, Org settings, Services, Reports).' END AS Note
FROM y;
-- ===== The open list and the findings loop (docs\reports.md, "The findings loop") =====
-- Identity_Action is the contract view: the findings that need doing now. Identity_ActionAll (above) is every finding of the rules that are evaluated, a rule in observe mode
-- included (Mode 'Observe' in Identity_Rule: the value observe in the Enabled column of Setup_IdentityRule). This view leaves the observed rules out; the engine reads
-- Identity_ActionAll for the history of findings, Mgg_FindingState. The eight columns are the contract's and do not change.
DROP VIEW IF EXISTS Identity_Action;
CREATE VIEW Identity_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo,
       -- The last two columns: RuleTitle (Identity_Rule.Title) and ObjectTypeName (the object type in words: 'Member account', 'Guest account', 'User account'; another value as landed).
       rt.Title AS RuleTitle,
       CASE WHEN NULLIF(a.ObjectType, '') IS NULL THEN 'Not known' WHEN a.ObjectType = 'Member' THEN 'Member account' WHEN a.ObjectType = 'Guest' THEN 'Guest account' WHEN a.ObjectType = 'User' THEN 'User account' ELSE a.ObjectType END AS ObjectTypeName
FROM Identity_ActionAll AS a
LEFT JOIN Identity_Rule AS rt ON rt.Rule = a.Rule
WHERE COALESCE(rt.Mode, '') <> 'Observe'
  -- an active exception (Setup_Exception) accepts the finding: not one to do, as in the engine's open list (Mgg_Action); it stays in <Prefix>_ActionAll and in the exception lists (round 16, ask 49); written as a count, not as an anti-join (the rule of this pack's test)
  AND 0 = (SELECT COUNT(*) FROM Mgg_ExceptionActive AS e WHERE e.Pack = a.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = a.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = a.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND a.ObjectName LIKE e.LikePattern ESCAPE '\')));

-- ===== Status, verdict and pack status (the trio every pack carries: docs\reports.md, "Status and verdict views") =====

-- One row: how current the data behind the identity pack is and whether the customer setup it reads is filled, in the shape of Licence_PackStatus (no money). From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness: the time that counts for "data as of" is the END of the newest complete load (Feed_DataFreshness.LastCompleteEndedUtc).
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc, FeedCount, FeedsNotFresh, FeedsNeverCompleted, DataAsOfSentence   as in Licence_PackStatus (a feed that never completed is counted, named, and never read as fresh)
--   SetupCount, SetupFilled, HasSetup, SetupNote   the customer setup tables this pack reads that the customer is expected to fill: how many, how many hold a row, 1 when at least one does, and the sentence ('Not set up: ...' names the empty ones; 'No customer setup is needed for this pack.' without any)
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS Identity_PackStatus;
CREATE VIEW Identity_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'identity' AND p.Feed IS NOT NULL),
     a AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN State <> 'Fresh' THEN 1 ELSE 0 END), 0) AS K, MIN(E) AS O, MAX(E) AS W, COUNT(E) AS Done, COALESCE(SUM(CASE WHEN E IS NULL AND C = 'partial' THEN 1 ELSE 0 END), 0) AS Part FROM f),
     o AS MATERIALIZED (SELECT MIN(Feed) AS Feed FROM f WHERE E = (SELECT O FROM a)),
     nv AS MATERIALIZED (SELECT group_concat(Feed, ', ' ORDER BY Feed) AS Names FROM (SELECT Feed FROM f WHERE E IS NULL AND C <> 'partial' ORDER BY Feed LIMIT 3)),
     st AS MATERIALIZED (SELECT 'IdentityApprovedDomain' AS Name, (SELECT COUNT(*) FROM Setup_IdentityApprovedDomain WHERE NULLIF(trim(Domain), '') IS NOT NULL) > 0 AS Filled
                         UNION ALL SELECT 'IdentityExemption' AS Name, (SELECT COUNT(*) FROM Setup_IdentityExemption WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL) > 0 AS Filled),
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
-- One row per topic of the identity pack in the house shape of Licence_Status: Pack, Topic, Title, Sentence (ready to show), State ('good', 'warn', 'crit' or 'neutral'), Figure (the number the sentence is about; NULL when none), Unit, Ord, Note.
-- Every topic tests the feed or feeds ITS figure comes from, in this order: collected? then set up? then judge. A topic that cannot be judged (not collected, not set up, not comparable yet) is 'neutral' with Figure and Unit both NULL and the reason in the Sentence: never 0, never 'good'.
-- A topic that is only partly collected may keep its Figure when its Sentence says what the figure covers and what is missing; its Note is then 'partial' and its State is never 'good'. Unit is NULL whenever Figure is NULL.
-- Topics, in Ord order: overview, actions, strength, methods, no-protection, privileged, guests, guest-domains, use, changes, data-age, setup.
-- Counts come from the kept counter and action views of the pack; the data age and the setup sentence from Identity_PackStatus (read once). Whole-tenant figures; no filter context exists in a view.
-- A signal is a thing to look at, not proof; no topic names the person who did something.
DROP VIEW IF EXISTS Identity_Status;
CREATE VIEW Identity_Status AS
WITH c AS MATERIALIZED (SELECT * FROM Identity_Counter),
     ac AS MATERIALIZED (SELECT COUNT(*) AS AcN, COALESCE(SUM(CASE WHEN Priority = 1 THEN 1 ELSE 0 END), 0) AS AcP FROM Identity_Action),
     ps AS MATERIALIZED (SELECT FeedCount AS PsN, FeedsNotFresh AS PsK, OldestCompleteUtc AS PsO, FeedsNeverCompleted AS PsV, SetupCount AS PsSc, SetupFilled AS PsSf, SetupNote AS PsSn FROM Identity_PackStatus),
     pk AS MATERIALIZED (SELECT Feed, Tables, Collected FROM Mgg_PackFreshness WHERE Pack = 'identity' AND Feed IS NOT NULL),
     cl AS MATERIALIZED (SELECT ',' || COALESCE(group_concat(Tables, ','), '') || ',' AS L FROM (SELECT p.Tables AS Tables FROM pk p WHERE p.Collected = 'complete')),
     fl AS MATERIALIZED (SELECT (instr(L, ',entra_user,') > 0) AS HasUser, (instr(L, ',entra_userauthmethod,') > 0) AS HasAuth, (instr(L, ',entra_directoryroleassignment,') > 0) AS HasRole, (instr(L, ',report_activeuserdetail,') > 0 OR instr(L, ',report_mailboxusagedetail,') > 0 OR instr(L, ',report_teamsuseractivitydetail,') > 0) AS HasAct FROM cl),
     lb AS MATERIALIZED (SELECT d.Feed AS Feed, d.N AS N, l.IsBaseline AS B FROM (SELECT Feed, COUNT(*) AS N, MAX(LoadId) AS Mx FROM "Load" WHERE Status = 'Complete' AND Feed IN ('graph-users', 'graph-user-auth-methods') GROUP BY Feed) d JOIN "Load" l ON l.LoadId = d.Mx),
     ch AS MATERIALIZED (SELECT COALESCE(SUM(Feed = 'graph-users' AND N >= 2 AND B = 0), 0) AS CmU, COALESCE(SUM(Feed = 'graph-user-auth-methods' AND N >= 2 AND B = 0), 0) AS CmA FROM lb),
     uc AS MATERIALIZED (SELECT COALESCE(SUM("Change" = 'Added'), 0) AS UcAdd, COALESCE(SUM("Change" = 'Removed'), 0) AS UcRem FROM Identity_UserChange),
     tc AS MATERIALIZED (SELECT COALESCE(SUM(Move = 'Upgrade'), 0) AS TcUp, COALESCE(SUM(Move = 'Downgrade'), 0) AS TcDown FROM Identity_TierChange),
     mt AS MATERIALIZED (SELECT COUNT(*) AS MtN, COALESCE(SUM(Tier = 'Phishing-resistant'), 0) AS MtP, COALESCE(SUM(Tier = 'Strong app'), 0) AS MtS, COALESCE(SUM(Tier = 'Phone'), 0) AS MtH, COALESCE(SUM(Tier = 'None'), 0) AS MtX FROM Identity_Method),
     rn AS MATERIALIZED (SELECT COUNT(*) AS RnN FROM Mgg_RuleState WHERE Pack = 'identity' AND State <> 'Evaluated'),
     x AS MATERIALIZED (SELECT * FROM c CROSS JOIN ac CROSS JOIN ps CROSS JOIN fl CROSS JOIN ch CROSS JOIN uc CROSS JOIN tc CROSS JOIN mt CROSS JOIN rn),
     o AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12)),
     s AS MATERIALIZED (SELECT 'identity' AS Pack,
       CASE o.column1
         WHEN 1 THEN 'overview'
         WHEN 2 THEN 'actions'
         WHEN 3 THEN 'strength'
         WHEN 4 THEN 'methods'
         WHEN 5 THEN 'no-protection'
         WHEN 6 THEN 'privileged'
         WHEN 7 THEN 'guests'
         WHEN 8 THEN 'guest-domains'
         WHEN 9 THEN 'use'
         WHEN 10 THEN 'changes'
         WHEN 11 THEN 'data-age'
         WHEN 12 THEN 'setup'
       END AS Topic,
       CASE o.column1
         WHEN 1 THEN 'Accounts'
         WHEN 2 THEN 'Open findings'
         WHEN 3 THEN 'Sign-in strength'
         WHEN 4 THEN 'Sign-in methods'
         WHEN 5 THEN 'No sign-in method'
         WHEN 6 THEN 'Privileged accounts'
         WHEN 7 THEN 'Guests'
         WHEN 8 THEN 'Guests by domain'
         WHEN 9 THEN 'Use of the services'
         WHEN 10 THEN 'Account changes'
         WHEN 11 THEN 'Data age'
         WHEN 12 THEN 'Customer setup'
       END AS Title,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasUser THEN printf('%,d', Users) || CASE WHEN Users = 1 THEN ' account' ELSE ' accounts' END || ': ' || printf('%,d', Members) || ' members, ' || printf('%,d', Guests) || ' guests; ' || printf('%,d', EnabledMembers) || ' enabled members' ELSE 'Accounts not collected' END
         WHEN 2 THEN CASE WHEN HasUser THEN printf('%,d', AcN) || CASE WHEN AcN = 1 THEN ' open finding' ELSE ' open findings' END || ', ' || printf('%,d', AcP) || ' priority 1' || CASE WHEN RnN > 0 THEN '; the count is not complete: ' || RnN || CASE WHEN RnN = 1 THEN ' rule is' ELSE ' rules are' END || ' not collected in full' ELSE '' END ELSE 'Open findings not collected (the user list is not collected)' END
         WHEN 3 THEN CASE WHEN HasUser AND HasAuth AND MembersRead > 0 THEN printf('%,d', MembersRead) || ' enabled accounts read: ' || printf('%,d', TierPhishingResistant) || ' phishing-resistant, ' || printf('%,d', TierStrongApp) || ' strong app, ' || printf('%,d', TierPhone) || ' phone, ' || printf('%,d', TierNone) || ' none; ' || printf('%,d', NotRead) || ' enabled members not read yet' ELSE CASE WHEN NOT HasUser THEN 'Sign-in strength not collected (the user list is not collected)' ELSE 'Sign-in strength not collected (no account has had its methods read)' END END
         WHEN 4 THEN CASE WHEN HasUser AND HasAuth THEN printf('%,d', MtN) || CASE WHEN MtN = 1 THEN ' method' ELSE ' methods' END || ' registered by the accounts read: ' || printf('%,d', MtP) || ' phishing-resistant, ' || printf('%,d', MtS) || ' strong app, ' || printf('%,d', MtH) || ' phone, ' || printf('%,d', MtX) || ' that do not count as a sign-in factor (password, recovery address, temporary pass); ' || printf('%,d', PhoneBesideStrong) || CASE WHEN PhoneBesideStrong = 1 THEN ' account keeps' ELSE ' accounts keep' END || ' a phone beside a stronger method' || CASE WHEN NotRead > 0 THEN '; ' || printf('%,d', NotRead) || ' enabled members not read yet' ELSE '' END ELSE CASE WHEN NOT HasUser THEN 'Sign-in methods not collected (the user list is not collected)' ELSE 'Sign-in methods not collected (the methods of the accounts are not collected)' END END
         WHEN 5 THEN CASE WHEN HasUser AND HasAuth AND MembersRead > 0 THEN printf('%,d', Unexplained) || CASE WHEN Unexplained = 1 THEN ' enabled account has' ELSE ' enabled accounts have' END || ' no method that counts and no exemption' || CASE WHEN ExemptionEnded > 0 THEN ', ' || printf('%,d', ExemptionEnded) || ' of them with an exemption that has ended' ELSE '' END || '; ' || printf('%,d', Explained) || ' explained by an exemption' || CASE WHEN NotRead > 0 THEN '; ' || printf('%,d', NotRead) || ' enabled members not read yet, so not judged' ELSE '' END ELSE CASE WHEN NOT HasUser THEN 'Accounts with no sign-in method not collected (the user list is not collected)' ELSE 'Accounts with no sign-in method not collected (no account has had its methods read)' END END
         WHEN 6 THEN CASE WHEN HasUser AND HasRole AND HasAuth AND MembersRead > 0 THEN printf('%,d', Privileged) || CASE WHEN Privileged = 1 THEN ' enabled account holds' ELSE ' enabled accounts hold' END || ' a privileged role, ' || printf('%,d', PrivilegedBelowTop) || ' below the strongest tier; ' || printf('%,d', PrivilegedDisabled) || CASE WHEN PrivilegedDisabled = 1 THEN ' disabled account still holds' ELSE ' disabled accounts still hold' END || ' a role' || CASE WHEN PrivilegedNotRead > 0 THEN '; ' || printf('%,d', PrivilegedNotRead) || CASE WHEN PrivilegedNotRead = 1 THEN ' privileged account has' ELSE ' privileged accounts have' END || ' not had the sign-in methods read, so not judged' ELSE '' END ELSE 'Privileged accounts not collected (needs the user list, the directory role assignments and the sign-in methods)' END
         WHEN 7 THEN CASE WHEN HasUser THEN printf('%,d', Guests) || CASE WHEN Guests = 1 THEN ' guest' ELSE ' guests' END || ': ' || printf('%,d', GuestPending) || ' invitations not accepted, ' || printf('%,d', GuestDisabled) || ' disabled' ELSE 'Guests not collected' END
         WHEN 8 THEN CASE WHEN HasUser AND ApprovedDomains > 0 THEN printf('%,d', GuestUnapproved) || CASE WHEN GuestUnapproved = 1 THEN ' guest comes' ELSE ' guests come' END || ' from a domain that is not approved, ' || printf('%,d', GuestDomains) || ' guest domains in all' ELSE CASE WHEN NOT HasUser THEN 'Guest domains not collected (the user list is not collected)' ELSE 'Guest domains not set up: no approved domain is listed (setup table IdentityApprovedDomain)' END END
         WHEN 9 THEN CASE WHEN HasAct AND HasUser AND NoUseLicensed IS NULL THEN 'Licensed accounts with no recent use not counted (the licences held by users were not collected)' WHEN HasAct AND HasUser THEN printf('%,d', NoUseLicensed) || CASE WHEN NoUseLicensed = 1 THEN ' licensed account shows' ELSE ' licensed accounts show' END || ' no recent use in the usage reports; ' || printf('%,d', MembersNoRecentUse) || ' members have no recent use in all, ' || printf('%,d', MembersNotKnown) || ' are not known' || CASE WHEN MembersNotKnown > 0 THEN ' and not judged' ELSE '' END ELSE 'Use of the services not collected (no usage report or no user list is collected)' END
         WHEN 10 THEN CASE WHEN CmU + CmA > 0 THEN printf('%,d', UcAdd + UcRem + TcUp + TcDown) || CASE WHEN UcAdd + UcRem + TcUp + TcDown = 1 THEN ' account change' ELSE ' account changes' END || ' since the previous load: ' || CASE WHEN CmU > 0 THEN printf('%,d', UcAdd) || ' added, ' || printf('%,d', UcRem) || ' removed' ELSE 'added and removed not compared yet' END || '; ' || CASE WHEN CmA > 0 THEN printf('%,d', TcUp) || ' moved to a stronger sign-in tier, ' || printf('%,d', TcDown) || ' to a weaker one' ELSE 'tier moves not compared yet' END ELSE 'Account changes cannot be compared yet: they need two loads of the user list or of the sign-in methods, and the newest must not be a full reload' END
         WHEN 11 THEN CASE WHEN PsN = 0 THEN 'No source is registered' WHEN PsO IS NULL THEN 'Nothing has been collected yet' WHEN PsK = 0 THEN CASE WHEN PsN = 1 THEN 'The only source is fresh' ELSE 'All ' || PsN || ' sources fresh' END ELSE PsK || ' of ' || PsN || CASE WHEN PsN = 1 THEN ' source' ELSE ' sources' END || ' not fresh' || CASE WHEN PsV > 0 THEN '; ' || PsV || ' never loaded' ELSE '' END END
         WHEN 12 THEN PsSn
       END AS Sentence,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasUser THEN 'neutral' ELSE 'neutral' END
         WHEN 2 THEN CASE WHEN HasUser THEN CASE WHEN AcP > 0 THEN 'crit' WHEN AcN > 0 THEN 'warn' WHEN RnN > 0 THEN 'neutral' ELSE 'good' END ELSE 'neutral' END
         WHEN 3 THEN CASE WHEN HasUser AND HasAuth AND MembersRead > 0 THEN 'neutral' ELSE 'neutral' END
         WHEN 4 THEN CASE WHEN HasUser AND HasAuth THEN 'neutral' ELSE 'neutral' END
         WHEN 5 THEN CASE WHEN HasUser AND HasAuth AND MembersRead > 0 THEN CASE WHEN (CASE WHEN NotRead > 0 THEN 'partial' END) = 'partial' AND (CASE WHEN Unexplained > 0 THEN 'warn' ELSE 'good' END) = 'good' THEN 'neutral' ELSE CASE WHEN Unexplained > 0 THEN 'warn' ELSE 'good' END END ELSE 'neutral' END
         WHEN 6 THEN CASE WHEN HasUser AND HasRole AND HasAuth AND MembersRead > 0 THEN CASE WHEN PrivilegedBelowTop > 0 THEN 'crit' WHEN PrivilegedDisabled > 0 THEN 'warn' WHEN PrivilegedNotRead > 0 THEN 'neutral' ELSE 'good' END ELSE 'neutral' END
         WHEN 7 THEN CASE WHEN HasUser THEN CASE WHEN GuestPending + GuestDisabled > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 8 THEN CASE WHEN HasUser AND ApprovedDomains > 0 THEN CASE WHEN GuestUnapproved > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 9 THEN CASE WHEN HasAct AND HasUser AND NoUseLicensed IS NULL THEN 'neutral' WHEN HasAct AND HasUser THEN CASE WHEN (CASE WHEN MembersNotKnown > 0 THEN 'partial' ELSE 'Signals, not proof.' END) = 'partial' AND (CASE WHEN NoUseLicensed > 0 THEN 'warn' ELSE 'good' END) = 'good' THEN 'neutral' ELSE CASE WHEN NoUseLicensed > 0 THEN 'warn' ELSE 'good' END END ELSE 'neutral' END
         WHEN 10 THEN CASE WHEN CmU + CmA > 0 THEN 'neutral' ELSE 'neutral' END
         WHEN 11 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN 'neutral' WHEN PsK > 0 OR PsV > 0 THEN 'warn' ELSE 'good' END
         WHEN 12 THEN 'neutral'
       END AS State,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasUser THEN Users END
         WHEN 2 THEN CASE WHEN HasUser THEN AcN END
         WHEN 3 THEN CASE WHEN HasUser AND HasAuth AND MembersRead > 0 THEN MembersRead END
         WHEN 4 THEN CASE WHEN HasUser AND HasAuth THEN MtN END
         WHEN 5 THEN CASE WHEN HasUser AND HasAuth AND MembersRead > 0 THEN Unexplained END
         WHEN 6 THEN CASE WHEN HasUser AND HasRole AND HasAuth AND MembersRead > 0 THEN PrivilegedBelowTop END
         WHEN 7 THEN CASE WHEN HasUser THEN Guests END
         WHEN 8 THEN CASE WHEN HasUser AND ApprovedDomains > 0 THEN GuestUnapproved END
         WHEN 9 THEN CASE WHEN HasAct AND HasUser THEN NoUseLicensed END
         WHEN 10 THEN CASE WHEN CmU + CmA > 0 THEN UcAdd + UcRem + TcUp + TcDown END
         WHEN 11 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END
         WHEN 12 THEN CASE WHEN PsSf = 0 THEN NULL ELSE PsSf END
       END AS Figure,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasUser THEN CASE WHEN (Users) IS NOT NULL THEN 'accounts' END END
         WHEN 2 THEN CASE WHEN HasUser THEN CASE WHEN (AcN) IS NOT NULL THEN 'findings' END END
         WHEN 3 THEN CASE WHEN HasUser AND HasAuth AND MembersRead > 0 THEN CASE WHEN (MembersRead) IS NOT NULL THEN 'accounts' END END
         WHEN 4 THEN CASE WHEN HasUser AND HasAuth THEN CASE WHEN (MtN) IS NOT NULL THEN 'methods' END END
         WHEN 5 THEN CASE WHEN HasUser AND HasAuth AND MembersRead > 0 THEN CASE WHEN (Unexplained) IS NOT NULL THEN 'accounts' END END
         WHEN 6 THEN CASE WHEN HasUser AND HasRole AND HasAuth AND MembersRead > 0 THEN CASE WHEN (PrivilegedBelowTop) IS NOT NULL THEN 'accounts' END END
         WHEN 7 THEN CASE WHEN HasUser THEN CASE WHEN (Guests) IS NOT NULL THEN 'guests' END END
         WHEN 8 THEN CASE WHEN HasUser AND ApprovedDomains > 0 THEN CASE WHEN (GuestUnapproved) IS NOT NULL THEN 'guests' END END
         WHEN 9 THEN CASE WHEN HasAct AND HasUser THEN CASE WHEN (NoUseLicensed) IS NOT NULL THEN 'accounts' END END
         WHEN 10 THEN CASE WHEN CmU + CmA > 0 THEN CASE WHEN (UcAdd + UcRem + TcUp + TcDown) IS NOT NULL THEN 'changes' END END
         WHEN 11 THEN CASE WHEN (CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END) IS NOT NULL THEN 'sources' END
         WHEN 12 THEN CASE WHEN (CASE WHEN PsSf = 0 THEN NULL ELSE PsSf END) IS NOT NULL THEN 'setup tables' END
       END AS Unit,
       o.column1 AS Ord,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasUser THEN NULL END
         WHEN 2 THEN CASE WHEN HasUser THEN CASE WHEN RnN > 0 THEN 'partial' ELSE 'Signals, not proof.' END END
         WHEN 3 THEN CASE WHEN HasUser AND HasAuth AND MembersRead > 0 THEN CASE WHEN NotRead > 0 THEN 'partial' END END
         WHEN 4 THEN CASE WHEN HasUser AND HasAuth THEN CASE WHEN NotRead > 0 THEN 'partial' END END
         WHEN 5 THEN CASE WHEN HasUser AND HasAuth AND MembersRead > 0 THEN CASE WHEN NotRead > 0 THEN 'partial' END END
         WHEN 6 THEN CASE WHEN HasUser AND HasRole AND HasAuth AND MembersRead > 0 THEN CASE WHEN PrivilegedNotRead > 0 THEN 'partial' END END
         WHEN 7 THEN CASE WHEN HasUser THEN NULL END
         WHEN 8 THEN CASE WHEN HasUser AND ApprovedDomains > 0 THEN NULL END
         WHEN 9 THEN CASE WHEN HasAct AND HasUser THEN CASE WHEN MembersNotKnown > 0 OR NoUseLicensed IS NULL THEN 'partial' ELSE 'Signals, not proof.' END END
         WHEN 10 THEN CASE WHEN CmU + CmA > 0 THEN CASE WHEN CmU > 0 AND CmA > 0 THEN NULL ELSE 'partial' END END
         WHEN 11 THEN NULL
         WHEN 12 THEN NULL
       END AS Note
FROM x CROSS JOIN o),
     tf(Topic, Feed, IsMain) AS (VALUES ('actions', 'graph-directory-role-assignments', 0), ('actions', 'graph-groups', 0), ('actions', 'graph-report-active-users', 0), ('actions', 'graph-report-mailbox-usage', 0), ('actions', 'graph-user-auth-methods', 0), ('actions', 'graph-user-licenses', 0), ('privileged', 'graph-groups', 0)),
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
-- The one-sentence verdict of the identity pack: the first-look row. It names the most urgent topic of Identity_Status with its figure (crit first, in the order actions, privileged; then warn, in the order actions, privileged, no-protection, guest-domains, guests, use, data-age); among topics of equal State the open findings (actions) come first; with neither, 'Nothing needs attention first.' (good);
-- when no topic could be judged (nothing collected) it says so (neutral). A topic that rests on data that is not collected or not set up is counted in a closing sentence, never read as fine.
-- Columns: Pack, Verdict ('first-look'), Sentence, State, Ord, Topic (the status topic it comes from), Figure, Unit. Always exactly one row.
DROP VIEW IF EXISTS Identity_Verdict;
CREATE VIEW Identity_Verdict AS
WITH s AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit,
                               CASE WHEN State = 'crit' AND Topic = 'actions' THEN 1 WHEN State = 'crit' AND Topic = 'privileged' THEN 2 WHEN State = 'crit' THEN 50 WHEN State = 'warn' AND Topic = 'actions' THEN 101 WHEN State = 'warn' AND Topic = 'privileged' THEN 102 WHEN State = 'warn' AND Topic = 'no-protection' THEN 103 WHEN State = 'warn' AND Topic = 'guest-domains' THEN 104 WHEN State = 'warn' AND Topic = 'guests' THEN 105 WHEN State = 'warn' AND Topic = 'use' THEN 106 WHEN State = 'warn' AND Topic = 'data-age' THEN 107 WHEN State = 'warn' THEN 150 END AS Rk,
                               CASE WHEN Topic <> 'setup' AND (Sentence LIKE '%not collected%' OR Sentence LIKE '%not set up%') THEN 1 ELSE 0 END AS Nc
                        FROM Identity_Status),
     b AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit FROM s WHERE Rk IS NOT NULL ORDER BY Rk LIMIT 1),
     k AS MATERIALIZED (SELECT COALESCE(SUM(Nc), 0) AS Nc, COALESCE(SUM(CASE WHEN State = 'good' THEN 1 ELSE 0 END), 0) AS G FROM s)
SELECT 'identity' AS Pack, 'first-look' AS Verdict,
       CASE WHEN b.Topic IS NOT NULL THEN CASE b.State WHEN 'crit' THEN 'Most urgent: ' ELSE 'Next to look at: ' END || b.Sentence 
            WHEN k.G > 0 THEN 'Nothing needs attention first.'
            ELSE 'Nothing can be judged yet.' END
       || CASE WHEN k.Nc > 0 THEN ' ' || k.Nc || CASE WHEN k.Nc = 1 THEN ' topic rests' ELSE ' topics rest' END || ' on data that is not collected or not set up.' ELSE '' END AS Sentence,
       CASE WHEN b.Topic IS NOT NULL THEN b.State WHEN k.G > 0 THEN 'good' ELSE 'neutral' END AS State, 1 AS Ord,
       b.Topic AS Topic, b.Figure AS Figure, b.Unit AS Unit
FROM k LEFT JOIN b ON 1;
