-- The old (release line 8fde983) Identity_User and Identity_Inactive, verbatim: the definitions of the rule INACTIVE-LICENSED, ActivityBand, IsInactive, SignedInRecently, DaysSinceSignIn, FlagGuestNever and FlagGuestInactive.
-- tests\Test-SignInGuard.ps1 must FAIL on this text (a negative control). Not installed by anything.
DROP VIEW IF EXISTS Identity_User;
CREATE VIEW Identity_User AS
WITH st AS MATERIALIZED (SELECT InactiveDays, RecentSignInDays, PendingInviteDays,
                                strftime('%Y-%m-%dT%H:%M:%S', 'now', '-' || InactiveDays || ' days') AS InactiveCut,
                                strftime('%Y-%m-%dT%H:%M:%S', 'now', '-' || RecentSignInDays || ' days') AS RecentCut,
                                strftime('%Y-%m-%dT%H:%M:%S', 'now', '-' || PendingInviteDays || ' days') AS PendingCut FROM Identity_Setting),
     rl AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN Rule = 'PRIV-WEAK' THEN Enabled END), 1) AS RPriv, COALESCE(MAX(CASE WHEN Rule = 'NOPROT' THEN Enabled END), 1) AS RNo,
                                COALESCE(MAX(CASE WHEN Rule = 'NOPROT-EXPIRED' THEN Enabled END), 1) AS RExp, COALESCE(MAX(CASE WHEN Rule = 'WEAK-PHONE' THEN Enabled END), 0) AS RWeak,
                                COALESCE(MAX(CASE WHEN Rule = 'PHONE-BESIDE-STRONG' THEN Enabled END), 0) AS RBeside, COALESCE(MAX(CASE WHEN Rule = 'GUEST-UNAPPROVED' THEN Enabled END), 1) AS RUnap,
                                COALESCE(MAX(CASE WHEN Rule = 'GUEST-PENDING' THEN Enabled END), 1) AS RPend, COALESCE(MAX(CASE WHEN Rule = 'GUEST-NEVER' THEN Enabled END), 1) AS RNever,
                                COALESCE(MAX(CASE WHEN Rule = 'GUEST-INACTIVE' THEN Enabled END), 1) AS RGInact, COALESCE(MAX(CASE WHEN Rule = 'GUEST-DISABLED' THEN Enabled END), 1) AS RGDis,
                                COALESCE(MAX(CASE WHEN Rule = 'INACTIVE-LICENSED' THEN Enabled END), 1) AS RInact FROM Identity_Rule),
     sf AS MATERIALIZED (SELECT CASE WHEN EXISTS (SELECT 1 FROM Entra_UserSignInActivity_Current) THEN 1 ELSE 0 END AS HasFeed),
     ad AS MATERIALIZED (SELECT lower(trim(Domain)) AS D FROM Setup_IdentityApprovedDomain WHERE NULLIF(trim(Domain), '') IS NOT NULL),
     adn AS MATERIALIZED (SELECT COUNT(*) AS N FROM ad),
     ex AS MATERIALIZED (SELECT lower(trim(UserPrincipalName)) AS Pat, COALESCE(NULLIF(trim(Reason), ''), '(no reason given)') AS Reason, NULLIF(substr(trim(ValidUntil), 1, 10), '') AS ValidUntil,
                                CASE WHEN NULLIF(trim(ValidUntil), '') IS NULL OR (trim(ValidUntil) GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' AND substr(trim(ValidUntil), 1, 10) >= date('now')) THEN 1 ELSE 0 END AS IsActive
                         FROM Setup_IdentityExemption WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL),
     tr AS MATERIALIZED (SELECT UserId, TierRank, Methods, StrongMethods, HasPhone FROM Identity_Tier),
     si AS MATERIALIZED (SELECT UserId, NULLIF(max(COALESCE(substr(LastSignInDateTime, 1, 19), ''), COALESCE(substr(LastNonInteractiveSignInDateTime, 1, 19), ''), COALESCE(substr(LastSuccessfulSignInDateTime, 1, 19), '')), '') AS LastSignIn
                         FROM Entra_UserSignInActivity_Current),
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
                  CASE WHEN u.CreatedDateTime IS NULL THEN NULL ELSE CAST(julianday('now') - julianday(substr(u.CreatedDateTime, 1, 19)) AS INTEGER) END AS AgeDays,
                  si.LastSignIn, CASE WHEN si.LastSignIn IS NULL THEN NULL ELSE CAST(julianday('now') - julianday(si.LastSignIn) AS INTEGER) END AS DaysSinceSignIn, sf.HasFeed AS SignInFeed,
                  CASE WHEN sf.HasFeed = 0 THEN 'No sign-in data' WHEN si.LastSignIn IS NULL THEN 'Never signed in' WHEN si.LastSignIn < st.InactiveCut THEN 'Inactive' ELSE 'Active' END AS ActivityBand,
                  CASE WHEN sf.HasFeed = 1 AND ((si.LastSignIn IS NOT NULL AND si.LastSignIn < st.InactiveCut) OR (si.LastSignIn IS NULL AND (u.CreatedDateTime IS NULL OR substr(u.CreatedDateTime, 1, 19) < st.InactiveCut))) THEN 1 ELSE 0 END AS IsInactive,
                  CASE WHEN si.LastSignIn IS NOT NULL AND si.LastSignIn >= st.RecentCut THEN 1 ELSE 0 END AS SignedInRecently,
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
                  (SELECT N FROM adn) AS ApprovedCount, st.InactiveCut, st.PendingCut
           FROM Entra_User_Current u CROSS JOIN st CROSS JOIN sf
           LEFT JOIN tr ON tr.UserId = u.Id LEFT JOIN si ON si.UserId = u.Id LEFT JOIN lc ON lc.UserId = u.Id LEFT JOIN rr ON rr.UserId = u.Id),
     b AS (SELECT a.*,
                  CASE WHEN a.Enabled = 1 AND a.MethodsRead = 1 AND a.TierRank = 4 AND (a.Licences > 0 OR a.SignedInRecently = 1) THEN 1 ELSE 0 END AS Worklist,
                  CASE WHEN a.SourceDomain IS NULL THEN NULL WHEN a.ApprovedCount = 0 THEN NULL WHEN a.SourceDomain IN (SELECT D FROM ad) THEN 1 ELSE 0 END AS DomainApproved
           FROM a),
     c AS (SELECT b.*,
                  CASE WHEN b.Worklist = 1 THEN (SELECT x.Reason FROM ex x WHERE x.IsActive = 1 AND b.UserKey GLOB x.Pat ORDER BY (x.ValidUntil IS NULL) DESC, x.ValidUntil DESC LIMIT 1) END AS ActiveReason,
                  CASE WHEN b.Worklist = 1 THEN (SELECT x.ValidUntil FROM ex x WHERE x.IsActive = 1 AND b.UserKey GLOB x.Pat ORDER BY (x.ValidUntil IS NULL) DESC, x.ValidUntil DESC LIMIT 1) END AS ActiveUntil,
                  CASE WHEN b.Worklist = 1 THEN (SELECT x.Reason FROM ex x WHERE x.IsActive = 0 AND b.UserKey GLOB x.Pat ORDER BY x.ValidUntil DESC LIMIT 1) END AS ExpiredReason,
                  CASE WHEN b.Worklist = 1 THEN (SELECT x.ValidUntil FROM ex x WHERE x.IsActive = 0 AND b.UserKey GLOB x.Pat ORDER BY x.ValidUntil DESC LIMIT 1) END AS ExpiredUntil
           FROM b)
SELECT c.UserId, c.UserKey, c.UserPrincipalName, c.DisplayName, c.UserType, c.Enabled, c.Department, c.CompanyName, c.Created AS CreatedDateTime, c.AgeDays,
       c.LastSignIn, c.DaysSinceSignIn, c.SignInFeed, c.ActivityBand, c.IsInactive,
       c.MethodsRead, c.Tier, c.TierRank, c.MethodCount, c.StrongMethods, c.HasPhone, c.Licences, c.PaidLicences,
       c.RoleCount, c.PrivRoleCount, c.RoleNames, CASE WHEN c.PrivRoleCount > 0 THEN 1 ELSE 0 END AS IsPrivileged,
       CASE WHEN c.ActiveReason IS NOT NULL THEN 'Active' WHEN c.ExpiredReason IS NOT NULL THEN 'Expired' END AS ExemptionStatus,
       COALESCE(c.ActiveReason, c.ExpiredReason) AS ExemptReason, COALESCE(c.ActiveUntil, c.ExpiredUntil) AS ExemptValidUntil,
       c.InvitationState, c.InvitationChanged, c.SourceDomain, c.DomainApproved,
       c.Worklist AS FlagNoProtection,
       CASE WHEN c.Worklist = 1 AND c.ActiveReason IS NULL THEN 1 ELSE 0 END AS FlagUnexplained,
       CASE WHEN c.Worklist = 1 AND c.ActiveReason IS NULL AND c.ExpiredReason IS NOT NULL THEN 1 ELSE 0 END AS FlagExemptExpired,
       CASE WHEN c.Enabled = 1 AND c.PrivRoleCount > 0 AND c.TierRank > 1 THEN 1 ELSE 0 END AS FlagPrivWeak,
       CASE WHEN c.Enabled = 1 AND c.MethodsRead = 1 AND c.TierRank = 3 THEN 1 ELSE 0 END AS FlagWeakPhone,
       CASE WHEN c.Enabled = 1 AND c.MethodsRead = 1 AND c.TierRank <= 2 AND c.HasPhone = 1 THEN 1 ELSE 0 END AS FlagPhoneBesideStrong,
       CASE WHEN c.Enabled = 1 AND c.UserType = 'Member' AND c.IsInactive = 1 AND c.PaidLicences > 0 THEN 1 ELSE 0 END AS FlagInactiveLicensed,
       CASE WHEN c.UserType = 'Guest' AND c.DomainApproved = 0 THEN 1 ELSE 0 END AS FlagGuestUnapproved,
       CASE WHEN c.UserType = 'Guest' AND c.InvitationState = 'PendingAcceptance' AND COALESCE(c.InvitationChanged, c.Created) < c.PendingCut THEN 1 ELSE 0 END AS FlagGuestPending,
       CASE WHEN c.UserType = 'Guest' AND c.SignInFeed = 1 AND c.LastSignIn IS NULL AND COALESCE(c.InvitationState, '') <> 'PendingAcceptance' AND c.Created < c.PendingCut THEN 1 ELSE 0 END AS FlagGuestNever,
       CASE WHEN c.UserType = 'Guest' AND c.LastSignIn IS NOT NULL AND c.LastSignIn < c.InactiveCut THEN 1 ELSE 0 END AS FlagGuestInactive,
       CASE WHEN c.UserType = 'Guest' AND c.Enabled = 0 THEN 1 ELSE 0 END AS FlagGuestDisabled,
       (CASE WHEN c.Enabled = 1 AND c.PrivRoleCount > 0 AND c.TierRank > 1 THEN rl.RPriv ELSE 0 END)
       + (CASE WHEN c.Worklist = 1 AND c.ActiveReason IS NULL THEN CASE WHEN c.ExpiredReason IS NOT NULL THEN rl.RExp ELSE rl.RNo END ELSE 0 END)
       + (CASE WHEN c.Enabled = 1 AND c.MethodsRead = 1 AND c.TierRank = 3 THEN rl.RWeak ELSE 0 END)
       + (CASE WHEN c.Enabled = 1 AND c.MethodsRead = 1 AND c.TierRank <= 2 AND c.HasPhone = 1 THEN rl.RBeside ELSE 0 END)
       + (CASE WHEN c.Enabled = 1 AND c.UserType = 'Member' AND c.IsInactive = 1 AND c.PaidLicences > 0 THEN rl.RInact ELSE 0 END)
       + (CASE WHEN c.UserType = 'Guest' AND c.DomainApproved = 0 THEN rl.RUnap ELSE 0 END)
       + (CASE WHEN c.UserType = 'Guest' AND c.InvitationState = 'PendingAcceptance' AND COALESCE(c.InvitationChanged, c.Created) < c.PendingCut THEN rl.RPend ELSE 0 END)
       + (CASE WHEN c.UserType = 'Guest' AND c.SignInFeed = 1 AND c.LastSignIn IS NULL AND COALESCE(c.InvitationState, '') <> 'PendingAcceptance' AND c.Created < c.PendingCut THEN rl.RNever ELSE 0 END)
       + (CASE WHEN c.UserType = 'Guest' AND c.LastSignIn IS NOT NULL AND c.LastSignIn < c.InactiveCut THEN rl.RGInact ELSE 0 END)
       + (CASE WHEN c.UserType = 'Guest' AND c.Enabled = 0 THEN rl.RGDis ELSE 0 END) AS FlagCount
FROM c CROSS JOIN rl;
DROP VIEW IF EXISTS Identity_Inactive;
CREATE VIEW Identity_Inactive AS
SELECT UserId, UserKey, UserPrincipalName, DisplayName, Department, CompanyName, CreatedDateTime, AgeDays, LastSignIn, DaysSinceSignIn, ActivityBand, Licences, PaidLicences,
       CASE WHEN PaidLicences > 0 THEN 1 ELSE 0 END AS HoldsPaid, IsPrivileged, Tier, FlagCount
FROM Identity_User WHERE Enabled = 1 AND UserType = 'Member' AND IsInactive = 1;
