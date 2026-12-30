-- App registration and service principal report views (who the applications are, who owns them, what they can do, when their
-- credentials end, whether anyone still uses them).
-- Reads (their _Current views): Entra_Application, Entra_ApplicationPassword, Entra_ApplicationKey, Entra_ApplicationPermission,
--   Entra_ApplicationRedirectUri, Entra_ApplicationOwner(+Visit), Entra_ServicePrincipal, Entra_ServicePrincipalPassword,
--   Entra_ServicePrincipalKey, Entra_ServicePrincipalAppRole, Entra_ServicePrincipalScope, Entra_ServicePrincipalOwner(+Visit),
--   Entra_AppRoleAssignment(+Visit), Entra_OAuth2Grant, Entra_DirectoryRoleAssignment, Entra_DirectoryRoleDefinition,
--   Entra_AppSignInActivity (optional, beta), the setup tables Setup_AppSetting, Setup_MicrosoftTenant, Setup_PermissionClass, Setup_AppRule,
--   Setup_AppExpected, and the engine view Mgg_PackFreshness (App_Coverage only).
-- Feeds: graph-applications, graph-application-owners, graph-service-principals, graph-service-principal-owners,
--   graph-app-role-assignments, graph-oauth2-grants, graph-directory-role-assignments, graph-app-signin-activity.
-- Every landing table and column read here is declared in landing-tables.txt (next to this file): the installer makes each one that no feed has
-- landed yet as an empty table, so every view is readable on a store where no, some or all feeds have run (docs\reports.md).
-- Only the sign-in activity feed can stay absent for good (it is a beta report that needs a licence): only the two views App_Unused and
-- App_UnusedCounter read it, and no other view depends on it; with no rows they say "No data". No view reads the users feed: owners carry their own enabled state.
-- Every key a join uses is a plain column (a lower-cased copy made once inside a CTE), never an expression on the indexed side.
-- Rules that are a choice are stated at the view that makes them.

-- The data date of the pack, one row: the oldest, over the feeds the pack reads, of the start of each feed's newest complete load (the engine's rule, Mgg_FindingPackAsOf;
-- tests\Test-NoClock.ps1 compares the two). Every age, days-to and window of the pack counts from it, never from the clock: the page of a store whose collection stopped
-- says what was true when it stopped. DataDateUtc is the moment, DataDate the day (yyyy-mm-dd); both are empty when no required feed ever completed. NotCollected names the evidence-only feeds (landing-tables.txt, "# evidence-only") that have no complete load; EvidenceText says of EACH evidence feed "<what> as of <its own date>", "(old)" when it is older than EvidenceOldCadences cadences (setup setting, default 2) before the data date, or "<what> not collected"; OldEvidence names the old ones. Evidence never moves the data date and never makes the pack stale.
DROP VIEW IF EXISTS App_DataDate;
CREATE VIEW App_DataDate AS
WITH ev(Ord, Feed, What) AS (VALUES (1, 'graph-app-signin-activity', 'app sign-in data'), (2, 'graph-groups', 'group data'), (3, 'graph-app-audit-entries', 'application audit data')),
     r AS MATERIALIZED (SELECT MIN(L) AS D FROM (SELECT MAX(StartedUtc) AS L FROM Load WHERE Status = 'Complete' AND Feed IN ('graph-applications', 'graph-application-owners', 'graph-service-principals', 'graph-service-principal-owners', 'graph-app-role-assignments', 'graph-oauth2-grants', 'graph-directory-role-assignments', 'graph-users') GROUP BY Feed)),
     s AS MATERIALIZED (
         SELECT x.Ord AS Ord, x.Feed AS Feed, x.What AS What, x.L AS L,
                CASE WHEN x.L IS NULL THEN 'Not collected'
                     WHEN (SELECT D FROM r) IS NOT NULL AND julianday((SELECT D FROM r)) - julianday(x.L) > COALESCE((SELECT CAST(trim(Value) AS REAL) FROM Setup_AppSetting WHERE lower(trim(Setting)) = 'evidenceoldcadences' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 2) * x.C / 1440.0 THEN 'Old' ELSE 'Current' END AS State
         FROM (SELECT ev.Ord AS Ord, ev.Feed AS Feed, ev.What AS What, (SELECT MAX(StartedUtc) FROM Load WHERE Feed = ev.Feed AND Status = 'Complete') AS L,
                      COALESCE((SELECT COALESCE(CadenceOverride, CadenceMinutes) FROM Feed WHERE Name = ev.Feed), 1440) AS C FROM ev) AS x)
SELECT (SELECT D FROM r) AS DataDateUtc, substr((SELECT D FROM r), 1, 10) AS DataDate,
       (SELECT group_concat(Feed, ', ') FROM s WHERE State = 'Not collected') AS NotCollected,
       (SELECT group_concat(Txt, '; ') FROM (SELECT s.What || CASE s.State WHEN 'Not collected' THEN ' not collected' WHEN 'Old' THEN ' as of ' || substr(s.L, 1, 10) || ' (old)' ELSE ' as of ' || substr(s.L, 1, 10) END AS Txt FROM s ORDER BY s.Ord)) AS EvidenceText,
       (SELECT group_concat(What, ', ') FROM s WHERE State = 'Old') AS OldEvidence;

-- One row per evidence-only feed of the pack (landing-tables.txt, "# evidence-only"): the date of ITS OWN newest complete load, and State: Current, Old (older than Setup_AppSetting's EvidenceOldCadences cadences of the feed,
-- default 2, before the data date of the pack) or Not collected (no complete load). Text is what a page says: "<what> as of <date>", with "(old)", or "<what> not collected". Evidence is never undated:
-- a result that rests on it says so. It never makes the pack stale and never holds the finding history; it may support a finding, but its age or absence never makes one certain.
DROP VIEW IF EXISTS App_EvidenceState;
CREATE VIEW App_EvidenceState AS
WITH ev(Ord, Feed, What) AS (VALUES (1, 'graph-app-signin-activity', 'app sign-in data'), (2, 'graph-groups', 'group data'), (3, 'graph-app-audit-entries', 'application audit data')),
     s AS MATERIALIZED (
         SELECT x.Ord AS Ord, x.Feed AS Feed, x.What AS What, x.L AS L,
                CASE WHEN x.L IS NULL THEN 'Not collected'
                     WHEN (SELECT DataDateUtc FROM App_DataDate) IS NOT NULL AND julianday((SELECT DataDateUtc FROM App_DataDate)) - julianday(x.L) > COALESCE((SELECT CAST(trim(Value) AS REAL) FROM Setup_AppSetting WHERE lower(trim(Setting)) = 'evidenceoldcadences' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 2) * x.C / 1440.0 THEN 'Old' ELSE 'Current' END AS State
         FROM (SELECT ev.Ord AS Ord, ev.Feed AS Feed, ev.What AS What, (SELECT MAX(StartedUtc) FROM Load WHERE Feed = ev.Feed AND Status = 'Complete') AS L,
                      COALESCE((SELECT COALESCE(CadenceOverride, CadenceMinutes) FROM Feed WHERE Name = ev.Feed), 1440) AS C FROM ev) AS x)
SELECT s.Feed AS Feed, s.What AS What, s.L AS LastCompleteUtc, substr(s.L, 1, 10) AS DataDate, s.State AS State, s.What || CASE s.State WHEN 'Not collected' THEN ' not collected' WHEN 'Old' THEN ' as of ' || substr(s.L, 1, 10) || ' (old)' ELSE ' as of ' || substr(s.L, 1, 10) END AS Text FROM s ORDER BY s.Ord;

-- Thresholds and the tenant id, one row, from the setup table Setup_AppSetting (columns Setting, Value). An empty or missing row means the default.
--   LongLivedDays  a credential whose lifetime (end minus start) is longer than this is long-lived. Default 365.
--   UnusedDays     an application with no sign-in for longer than this, or none on record, is unused. Default 90.
--   TenantId       this tenant's id; only needed when the rule in App_Inventory cannot find it by itself. Default: the owner tenant that most
--                  of the service principals of your own applications have.
--   FarFutureYears a credential with no end date, or an end date further away than this many years, is reported by CREDNOEND. Default 10.
--   GrantNotRequestedDelegated  which delegated permissions GRANTNOTREQUESTED also looks at: 'none' (default: application permissions only), 'admin' (also the ones
--                  consented for everyone) or 'all' (also single-user consents). Apps often ask for delegated permissions while signing in, not in the registration,
--                  so the rule fires much more with 'admin' or 'all'.
DROP VIEW IF EXISTS App_Setting;
CREATE VIEW App_Setting AS
WITH s AS MATERIALIZED (SELECT lower(trim(Setting)) AS K, trim(Value) AS V FROM Setup_AppSetting)
SELECT
    COALESCE(MAX(CASE WHEN K = 'longliveddays' AND V GLOB '[0-9]*' THEN CAST(V AS INTEGER) END), 365) AS LongLivedDays,
    COALESCE(MAX(CASE WHEN K = 'unuseddays'    AND V GLOB '[0-9]*' THEN CAST(V AS INTEGER) END), 90)  AS UnusedDays,
    MAX(CASE WHEN K = 'tenantid' AND V <> '' THEN lower(V) END)                                   AS TenantId,
    COALESCE(MAX(CASE WHEN K = 'farfutureyears' AND V GLOB '[0-9]*' AND CAST(V AS INTEGER) > 0 THEN CAST(V AS INTEGER) END), 10) AS FarFutureYears,
    COALESCE(MAX(CASE WHEN K = 'grantnotrequesteddelegated' AND lower(V) IN ('none', 'admin', 'all') THEN lower(V) END), 'none') AS GrantNotRequestedDelegated,
    -- Added by the report asks. AgeBoundary1..4: the days that separate the five age classes of App_InventoryBase (under 1, 1 to 2, 2 to 3, 3 to 4, over 4); they must rise, else the defaults 30, 90, 365, 1095 are used for all four.
    COALESCE(MAX(CASE WHEN K = 'ageboundary1' AND V GLOB '[0-9]*' THEN CAST(V AS INTEGER) END), 30)   AS AgeBoundary1,
    COALESCE(MAX(CASE WHEN K = 'ageboundary2' AND V GLOB '[0-9]*' THEN CAST(V AS INTEGER) END), 90)   AS AgeBoundary2,
    COALESCE(MAX(CASE WHEN K = 'ageboundary3' AND V GLOB '[0-9]*' THEN CAST(V AS INTEGER) END), 365)  AS AgeBoundary3,
    COALESCE(MAX(CASE WHEN K = 'ageboundary4' AND V GLOB '[0-9]*' THEN CAST(V AS INTEGER) END), 1095) AS AgeBoundary4,
    -- UsageRecentDays: the first usage class ("Token issued within N days"), default 30. SignInMemoryDays: how far back the activity report remembers; Microsoft does not document it, so it is empty by default (not applied).
    -- When set, an app with no date on record is "Not known" instead of "None on record" if the unused limit reaches further back than the report remembers.
    COALESCE(MAX(CASE WHEN K = 'usagerecentdays' AND V GLOB '[0-9]*' AND CAST(V AS INTEGER) > 0 THEN CAST(V AS INTEGER) END), 30) AS UsageRecentDays,
    MAX(CASE WHEN K = 'signinmemorydays' AND V GLOB '[0-9]*' AND CAST(V AS INTEGER) > 0 THEN CAST(V AS INTEGER) END) AS SignInMemoryDays,
    -- WideOwnershipPeople: the rule WIDEOWNERSHIP fires when more people than this can change an object (default 20). OwnerExpandDepth: how many steps of group, owner and service-principal nesting are followed (default 5, at most 10).
    COALESCE(MAX(CASE WHEN K = 'wideownershippeople' AND V GLOB '[0-9]*' THEN CAST(V AS INTEGER) END), 20) AS WideOwnershipPeople,
    COALESCE(MAX(CASE WHEN K = 'ownerexpanddepth' AND V GLOB '[0-9]*' AND CAST(V AS INTEGER) > 0 THEN MIN(10, CAST(V AS INTEGER)) END), 5) AS OwnerExpandDepth,
    -- ExpiryWindowDays (item 20): the window of the rule CREDEXPIRING and of App_ExpiringReachable, in days (default 30). The columns ExpiresIn30/14/7 of App_Credential stay as they are.
    COALESCE(MAX(CASE WHEN K = 'expirywindowdays' AND V GLOB '[0-9]*' AND CAST(V AS INTEGER) > 0 THEN CAST(V AS INTEGER) END), 30) AS ExpiryWindowDays,
    -- NoBusinessOwnerMode (item 13): 'off' (default), 'observe' or 'on'; the rule NOBUSINESSOWNER is off unless this says otherwise.
    COALESCE(MAX(CASE WHEN K = 'nobusinessownermode' AND lower(V) IN ('off', 'observe', 'on') THEN lower(V) END), 'off') AS NoBusinessOwnerMode,
    -- NotesMaxChars (item 13): the notes text of App_Notes is cut at this many characters (default 2000).
    COALESCE(MAX(CASE WHEN K = 'notesmaxchars' AND V GLOB '[0-9]*' AND CAST(V AS INTEGER) > 0 THEN CAST(V AS INTEGER) END), 2000) AS NotesMaxChars,
    -- ShowNotesText (item 13): 1 = App_Notes may show the notes text (cut, with secrets masked); default 0 (off). TenantChangerRoles: the roles that can change every application, comma separated (App_TenantChanger).
    COALESCE(MAX(CASE WHEN K = 'shownotestext' AND lower(V) IN ('1', 'yes', 'true', 'on') THEN 1 END), 0) AS ShowNotesText,
    COALESCE(MAX(CASE WHEN K = 'tenantchangerroles' AND V <> '' THEN V END), 'Application Administrator,Cloud Application Administrator,Global Administrator') AS TenantChangerRoles
FROM s;

-- One row per application and/or service principal.
--   Kind    'Application and service principal' (an app registered here that has its service principal here), 'Application only' (registered
--           here, no service principal yet) or 'Service principal only' (an enterprise app of another tenant, a Microsoft app, a managed identity).
--   The application and its service principal are matched on AppId (case ignored).
-- Origin rule (first rule that fits wins), in plain words:
--   1. the application is registered in this tenant (there is a row in Entra_Application)                       -> 'This tenant'
--   2. the app owner tenant id of the service principal is this tenant's id (see App_Setting.TenantId)           -> 'This tenant'
--   3. the app owner tenant id is in Setup_MicrosoftTenant (the tenants of Microsoft's own apps)                -> 'Microsoft first-party'
--   4. the service principal is a managed identity, a legacy or an agent identity (created and usable only here) -> 'This tenant'
--   5. any other app owner tenant id                                                                             -> 'Other tenant'
--   6. no app owner tenant id and none of the above                                                              -> 'Unknown'
-- Microsoft documents only two tenant ids for first-party apps and no complete list, so the list is yours: Setup_MicrosoftTenant
-- (example: reports\apps\setup-tables\MicrosoftTenant.example.csv). OriginRule says which rule applied.
-- AppType (last column) says what kind of object it is, from landed values only (first rule that fits wins):
--   'Managed identity'              ServicePrincipalType is ManagedIdentity.
--   'Application'                   registered here, or the app owner tenant is this tenant (a service principal of an app of ours).
--   'Microsoft app'                 the app owner tenant is on your Microsoft list (Setup_MicrosoftTenant).
--   'Legacy', 'Social identity provider'   ServicePrincipalType Legacy (or ServiceIdentity), SocialIdp, as reported.
--   'Enterprise app (other tenant)' any other app owner tenant id.        'Unknown'  none of the above (no owner tenant id).
-- 'Agent' is deliberately NOT a value: nothing the collectors land says reliably that a service principal is an agent identity (the collector
-- selects servicePrincipalType and tags, and the type string for agents is not among the values this pack knows), so no guess is made.
DROP VIEW IF EXISTS App_InventoryBase;
CREATE VIEW App_InventoryBase AS
WITH own AS MATERIALIZED (
         SELECT COALESCE((SELECT TenantId FROM App_Setting),
                         (SELECT lower(s.AppOwnerOrganizationId)
                          FROM Entra_Application_Current a JOIN Entra_ServicePrincipal_Current s ON s.AppId = a.AppId COLLATE NOCASE
                          WHERE s.AppOwnerOrganizationId IS NOT NULL AND s.AppOwnerOrganizationId <> ''
                          GROUP BY lower(s.AppOwnerOrganizationId) ORDER BY COUNT(*) DESC LIMIT 1)) AS TenantId),
     ms AS MATERIALIZED (SELECT lower(trim(TenantId)) AS TenantKey, MIN(Name) AS Name FROM Setup_MicrosoftTenant WHERE TenantId IS NOT NULL AND trim(TenantId) <> '' GROUP BY lower(trim(TenantId))),
     u AS MATERIALIZED (
         SELECT a.Id AS ApplicationId, s.Id AS ServicePrincipalId, a.AppId AS AppId,
                COALESCE(a.DisplayName, s.DisplayName) AS DisplayName,
                CASE WHEN s.Id IS NULL THEN 'Application only' ELSE 'Application and service principal' END AS Kind,
                s.ServicePrincipalType, s.AccountEnabled, s.AppOwnerOrganizationId, lower(s.AppOwnerOrganizationId) AS OwnerKey,
                a.SignInAudience AS ApplicationSignInAudience, s.SignInAudience AS ServicePrincipalSignInAudience,
                a.PublisherDomain, COALESCE(a.VerifiedPublisherName, s.VerifiedPublisherName) AS VerifiedPublisher,
                a.CreatedDateTime, s.AppRoleAssignmentRequired, s.Tags AS ServicePrincipalTags, a.Tags AS ApplicationTags,
                COALESCE(a.PasswordCount, 0) + COALESCE(s.PasswordCount, 0) AS PasswordCount,
                COALESCE(a.KeyCount, 0) + COALESCE(s.KeyCount, 0)           AS KeyCount,
                a.PermissionCount AS RequestedPermissionCount, s.AppRoleCount AS ExposedRoleCount, s.ScopeCount AS ExposedScopeCount,
                s.PreferredSingleSignOnMode, s.DisabledByMicrosoftStatus,
                a.IsFallbackPublicClient AS AppIsPublic, a.ImplicitGrantAccessToken AS AppImplicitAccess, a.ImplicitGrantIdToken AS AppImplicitId, a.ODataType AS AppODataType, s.ODataType AS SpODataType,
                a.SpLockEnabled AS AppLockEnabled, a.SpLockAllProperties AS AppLockAll
         FROM Entra_Application_Current a
         LEFT JOIN Entra_ServicePrincipal_Current s ON s.AppId = a.AppId COLLATE NOCASE
         UNION ALL
         SELECT NULL, s.Id, s.AppId, s.DisplayName, 'Service principal only',
                s.ServicePrincipalType, s.AccountEnabled, s.AppOwnerOrganizationId, lower(s.AppOwnerOrganizationId),
                NULL, s.SignInAudience, NULL, s.VerifiedPublisherName, NULL, s.AppRoleAssignmentRequired, s.Tags, NULL,
                COALESCE(s.PasswordCount, 0), COALESCE(s.KeyCount, 0), NULL, s.AppRoleCount, s.ScopeCount,
                s.PreferredSingleSignOnMode, s.DisabledByMicrosoftStatus,
                NULL, NULL, NULL, NULL, s.ODataType, NULL, NULL
         FROM Entra_ServicePrincipal_Current s
         LEFT JOIN Entra_Application_Current a ON a.AppId = s.AppId COLLATE NOCASE
         WHERE a.Id IS NULL),
     ua AS MATERIALIZED (SELECT u.*, CASE WHEN NULLIF(u.CreatedDateTime, '') IS NULL THEN NULL ELSE CAST(julianday((SELECT DataDateUtc FROM App_DataDate)) - julianday(u.CreatedDateTime) AS INTEGER) END AS AgeDays FROM u),
     rd AS MATERIALIZED (
         SELECT lower(ApplicationId) AS K, COUNT(*) AS N,
                SUM(CASE WHEN instr(RedirectUri, '*') > 0 THEN 1 ELSE 0 END) AS Wild,
                SUM(CASE WHEN lower(RedirectUri) LIKE 'http://%' AND lower(RedirectUri) NOT LIKE '%://localhost%' AND lower(RedirectUri) NOT LIKE '%://127.0.0.1%' AND lower(RedirectUri) NOT LIKE '%://[::1]%' THEN 1 ELSE 0 END) AS Http,
                SUM(CASE WHEN lower(RedirectUri) LIKE '%://localhost%' OR lower(RedirectUri) LIKE '%://127.0.0.1%' OR lower(RedirectUri) LIKE '%://[::1]%' THEN 1 ELSE 0 END) AS Local
         FROM Entra_ApplicationRedirectUri_Current WHERE ApplicationId IS NOT NULL GROUP BY lower(ApplicationId))
SELECT
    u.ApplicationId, u.ServicePrincipalId, u.AppId, u.DisplayName, u.Kind, u.ServicePrincipalType,
    CASE WHEN u.AccountEnabled IN (0, '0', 'false', 'False') THEN 0 WHEN u.AccountEnabled IS NULL THEN NULL ELSE 1 END AS AccountEnabled,
    CASE
        WHEN u.ApplicationId IS NOT NULL                                                       THEN 'This tenant'
        WHEN own.TenantId IS NOT NULL AND u.OwnerKey = own.TenantId                            THEN 'This tenant'
        WHEN ms.TenantKey IS NOT NULL                                                          THEN 'Microsoft first-party'
        WHEN lower(COALESCE(u.ServicePrincipalType, '')) IN ('managedidentity', 'legacy', 'serviceidentity') THEN 'This tenant'
        WHEN u.OwnerKey IS NOT NULL AND u.OwnerKey <> ''                                       THEN 'Other tenant'
        ELSE 'Unknown' END AS Origin,
    CASE
        WHEN u.ApplicationId IS NOT NULL                                                       THEN '1 registered here'
        WHEN own.TenantId IS NOT NULL AND u.OwnerKey = own.TenantId                            THEN '2 owner tenant is this tenant'
        WHEN ms.TenantKey IS NOT NULL                                                          THEN '3 owner tenant is on the Microsoft list'
        WHEN lower(COALESCE(u.ServicePrincipalType, '')) IN ('managedidentity', 'legacy', 'serviceidentity') THEN '4 type exists only in this tenant'
        WHEN u.OwnerKey IS NOT NULL AND u.OwnerKey <> ''                                       THEN '5 another owner tenant'
        ELSE '6 no owner tenant' END AS OriginRule,
    u.AppOwnerOrganizationId, ms.Name AS MicrosoftTenantName,
    COALESCE(u.ApplicationSignInAudience, u.ServicePrincipalSignInAudience) AS SignInAudience,
    CASE WHEN u.ApplicationSignInAudience IS NOT NULL AND u.ApplicationSignInAudience <> 'AzureADMyOrg' THEN 1 WHEN u.ApplicationSignInAudience IS NULL THEN NULL ELSE 0 END AS IsMultiTenant,
    u.PublisherDomain, u.VerifiedPublisher, u.CreatedDateTime, u.AppRoleAssignmentRequired,
    u.PasswordCount, u.KeyCount, u.RequestedPermissionCount, u.ExposedRoleCount, u.ExposedScopeCount,
    u.PreferredSingleSignOnMode, u.DisabledByMicrosoftStatus, u.ApplicationTags, u.ServicePrincipalTags,
    CASE
        WHEN lower(COALESCE(u.ServicePrincipalType, '')) = 'managedidentity'                                  THEN 'Managed identity'
        WHEN lower(COALESCE(u.ServicePrincipalType, '')) = 'serviceidentity'                                   THEN 'Agent identity'
        WHEN u.ApplicationId IS NOT NULL                                                                       THEN 'Application'
        WHEN own.TenantId IS NOT NULL AND u.OwnerKey = own.TenantId                                            THEN 'Application'
        WHEN ms.TenantKey IS NOT NULL                                                                          THEN 'Microsoft app'
        WHEN lower(COALESCE(u.ServicePrincipalType, '')) = 'legacy'                                            THEN 'Legacy'
        WHEN lower(COALESCE(u.ServicePrincipalType, '')) = 'socialidp'                                         THEN 'Social identity provider'
        WHEN u.OwnerKey IS NOT NULL AND u.OwnerKey <> ''                                                       THEN 'Enterprise app (other tenant)'
        ELSE 'Unknown' END AS AppType,
    CASE WHEN NULLIF(trim(u.DisplayName), '') IS NULL THEN u.Kind || ' (' || lower(substr(COALESCE(u.AppId, u.ApplicationId, u.ServicePrincipalId), 1, 8)) || ')'
         WHEN COUNT(*) OVER (PARTITION BY lower(trim(u.DisplayName))) > 1 THEN trim(u.DisplayName) || ' (' || lower(substr(COALESCE(u.AppId, u.ApplicationId, u.ServicePrincipalId), 1, 8)) || ')'
         ELSE trim(u.DisplayName) END AS AppLabel,
    COALESCE(lower(u.AppId), 'sp:' || lower(u.ServicePrincipalId), 'app:' || lower(u.ApplicationId)) AS AppKey,
    -- Added by the report asks (last columns). IdentityType: what kind of object it is, from landed values only (first rule that fits wins):
    --   'Agent identity blueprint'  the object's @odata.type names an agent identity blueprint (or its principal).  'Agent identity'  servicePrincipalType ServiceIdentity (Microsoft documents it for ALL agent
    --   identities) or @odata.type agentIdentity.  'Managed identity'  servicePrincipalType ManagedIdentity.  'Application'  registered in this tenant (with or without a service principal here).
    --   'Service principal (enterprise application)'  any other service principal.  A Copilot agent is not told apart: nothing landed marks it (docs\field-guide\report-apps.md says what would be needed).
    CASE WHEN lower(COALESCE(u.AppODataType, '') || ' ' || COALESCE(u.SpODataType, '')) LIKE '%agentidentityblueprint%' THEN 'Agent identity blueprint'
         WHEN lower(COALESCE(u.SpODataType, '')) LIKE '%agentidentity%' OR lower(COALESCE(u.ServicePrincipalType, '')) = 'serviceidentity' THEN 'Agent identity'
         WHEN lower(COALESCE(u.ServicePrincipalType, '')) = 'managedidentity' THEN 'Managed identity'
         WHEN u.ApplicationId IS NOT NULL THEN 'Application'
         ELSE 'Service principal (enterprise application)' END AS IdentityType,
    -- Redirect and client flags (the application object only; NULL for a service principal with no registration here). IsPublicClient: the "allow public client flows" switch (isFallbackPublicClient).
    -- ImplicitAccessToken / ImplicitIdToken: implicit grant for access tokens / ID tokens. RedirectCount: URIs of all platforms. RedirectWildcard: URIs containing *. RedirectHttp: http (not https) URIs that are not localhost.
    -- RedirectLocalhost: URIs on localhost, 127.0.0.1 or [::1]. Per URI: App_Redirect.
    -- A flag is 1 (on), 0 (off) or NULL: NULL when the application has no registration here and also when the registration is landed with the setting empty (absent): an empty setting is not known and never reads as off ('Not known' in App_Inventory and App_SignInSetting).
    CASE WHEN u.ApplicationId IS NULL THEN NULL WHEN u.AppIsPublic IN (1, '1', 'true', 'True') THEN 1 WHEN u.AppIsPublic IN (0, '0', 'false', 'False') THEN 0 ELSE NULL END AS IsPublicClient,
    CASE WHEN u.ApplicationId IS NULL THEN NULL WHEN u.AppImplicitAccess IN (1, '1', 'true', 'True') THEN 1 WHEN u.AppImplicitAccess IN (0, '0', 'false', 'False') THEN 0 ELSE NULL END AS ImplicitAccessToken,
    CASE WHEN u.ApplicationId IS NULL THEN NULL WHEN u.AppImplicitId IN (1, '1', 'true', 'True') THEN 1 WHEN u.AppImplicitId IN (0, '0', 'false', 'False') THEN 0 ELSE NULL END AS ImplicitIdToken,
    CASE WHEN u.ApplicationId IS NULL THEN NULL ELSE COALESCE(rd.N, 0) END AS RedirectCount,
    CASE WHEN u.ApplicationId IS NULL THEN NULL ELSE COALESCE(rd.Wild, 0) END AS RedirectWildcard,
    CASE WHEN u.ApplicationId IS NULL THEN NULL ELSE COALESCE(rd.Http, 0) END AS RedirectHttp,
    CASE WHEN u.ApplicationId IS NULL THEN NULL ELSE COALESCE(rd.Local, 0) END AS RedirectLocalhost,
    -- Age: CreatedMonth 'yyyy-mm' of the creation date; AgeDays whole days since it; AgeBucket one of five ordered classes whose edges are the settings AgeBoundary1..4 (defaults 30, 90, 365, 1095 days):
    --   'under 30 days', '30 to 90 days', '90 days to 1 year', '1 to 3 years', 'over 3 years' (AgeBucketOrd 1 to 5; the words follow the settings). 'Not known' (AgeBucketOrd 6) when no creation date is landed (a service principal has none).
    --   A boundary day belongs to the older class (exactly 30 days old is in '30 to 90 days').
    CASE WHEN NULLIF(u.CreatedDateTime, '') IS NULL THEN NULL ELSE strftime('%Y-%m', u.CreatedDateTime) END AS CreatedMonth,
    -- LockState: the lock on the credentials of the service principals of the application (servicePrincipalLockConfiguration of the registration): 'All locked' (enabled, all sensitive properties), 'Partly' (enabled, some), 'Off', 'Not collected' (the property was not landed for this application: an older load); NULL for a service principal with no registration here.
    CASE WHEN u.ApplicationId IS NULL THEN NULL WHEN u.AppLockEnabled IS NULL THEN 'Not collected' WHEN u.AppLockEnabled IN (0, '0', 'false', 'False') THEN 'Off' WHEN u.AppLockAll IN (1, '1', 'true', 'True') THEN 'All locked' ELSE 'Partly' END AS LockState
FROM ua AS u
CROSS JOIN own
LEFT JOIN ms ON ms.TenantKey = u.OwnerKey
LEFT JOIN rd ON rd.K = lower(u.ApplicationId);
-- App_Inventory = App_InventoryBase (kept) plus the age of the application counted when the view is read (the last columns): AgeDays whole days since creation (empty when no creation date is landed); AgeBucket one of five ordered classes
-- whose edges are the settings AgeBoundary1..4 (defaults 30, 90, 365, 1095 days): 'under 30 days', '30 to 90 days', '90 days to 1 year', '1 to 3 years', 'over 3 years' (AgeBucketOrd 1 to 5; the words follow the settings), 'Not known'
-- (AgeBucketOrd 6) when no creation date is landed (a service principal has none). A boundary day belongs to the older class (exactly 30 days old is in '30 to 90 days'). The pack's own views read App_InventoryBase, which does not read
-- the settings, so that a plan of the views that read the inventory stays small.
DROP VIEW IF EXISTS App_Inventory;
CREATE VIEW App_Inventory AS
WITH bd AS MATERIALIZED (
         SELECT b.B1 AS B1, b.B2 AS B2, b.B3 AS B3, b.B4 AS B4,
                'under ' || b.F1 AS L1,
                CASE WHEN b.B1 >= 365 AND b.B1 % 365 = 0 AND b.B2 >= 365 AND b.B2 % 365 = 0 THEN (b.B1 / 365) || ' to ' || b.F2
                     WHEN (b.B1 < 365 OR b.B1 % 365 <> 0) AND (b.B2 < 365 OR b.B2 % 365 <> 0) THEN b.B1 || ' to ' || b.B2 || ' days' ELSE b.F1 || ' to ' || b.F2 END AS L2,
                CASE WHEN b.B2 >= 365 AND b.B2 % 365 = 0 AND b.B3 >= 365 AND b.B3 % 365 = 0 THEN (b.B2 / 365) || ' to ' || b.F3
                     WHEN (b.B2 < 365 OR b.B2 % 365 <> 0) AND (b.B3 < 365 OR b.B3 % 365 <> 0) THEN b.B2 || ' to ' || b.B3 || ' days' ELSE b.F2 || ' to ' || b.F3 END AS L3,
                CASE WHEN b.B3 >= 365 AND b.B3 % 365 = 0 AND b.B4 >= 365 AND b.B4 % 365 = 0 THEN (b.B3 / 365) || ' to ' || b.F4
                     WHEN (b.B3 < 365 OR b.B3 % 365 <> 0) AND (b.B4 < 365 OR b.B4 % 365 <> 0) THEN b.B3 || ' to ' || b.B4 || ' days' ELSE b.F3 || ' to ' || b.F4 END AS L4,
                'over ' || b.F4 AS L5
         FROM (SELECT x.B1, x.B2, x.B3, x.B4,
                      CASE WHEN x.B1 >= 365 AND x.B1 % 365 = 0 THEN (x.B1 / 365) || CASE WHEN x.B1 / 365 = 1 THEN ' year' ELSE ' years' END ELSE x.B1 || ' days' END AS F1,
                      CASE WHEN x.B2 >= 365 AND x.B2 % 365 = 0 THEN (x.B2 / 365) || CASE WHEN x.B2 / 365 = 1 THEN ' year' ELSE ' years' END ELSE x.B2 || ' days' END AS F2,
                      CASE WHEN x.B3 >= 365 AND x.B3 % 365 = 0 THEN (x.B3 / 365) || CASE WHEN x.B3 / 365 = 1 THEN ' year' ELSE ' years' END ELSE x.B3 || ' days' END AS F3,
                      CASE WHEN x.B4 >= 365 AND x.B4 % 365 = 0 THEN (x.B4 / 365) || CASE WHEN x.B4 / 365 = 1 THEN ' year' ELSE ' years' END ELSE x.B4 || ' days' END AS F4
               FROM (SELECT CASE WHEN AgeBoundary1 > 0 AND AgeBoundary1 < AgeBoundary2 AND AgeBoundary2 < AgeBoundary3 AND AgeBoundary3 < AgeBoundary4 THEN AgeBoundary1 ELSE 30 END AS B1,
                            CASE WHEN AgeBoundary1 > 0 AND AgeBoundary1 < AgeBoundary2 AND AgeBoundary2 < AgeBoundary3 AND AgeBoundary3 < AgeBoundary4 THEN AgeBoundary2 ELSE 90 END AS B2,
                            CASE WHEN AgeBoundary1 > 0 AND AgeBoundary1 < AgeBoundary2 AND AgeBoundary2 < AgeBoundary3 AND AgeBoundary3 < AgeBoundary4 THEN AgeBoundary3 ELSE 365 END AS B3,
                            CASE WHEN AgeBoundary1 > 0 AND AgeBoundary1 < AgeBoundary2 AND AgeBoundary2 < AgeBoundary3 AND AgeBoundary3 < AgeBoundary4 THEN AgeBoundary4 ELSE 1095 END AS B4
                     FROM App_Setting) x) b)
SELECT b.*,
       CASE WHEN b.AgeDays IS NULL THEN 'Not known' WHEN b.AgeDays < bd.B1 THEN bd.L1 WHEN b.AgeDays < bd.B2 THEN bd.L2 WHEN b.AgeDays < bd.B3 THEN bd.L3 WHEN b.AgeDays < bd.B4 THEN bd.L4 ELSE bd.L5 END AS AgeBucket,
       CASE WHEN b.AgeDays IS NULL THEN 6 WHEN b.AgeDays < bd.B1 THEN 1 WHEN b.AgeDays < bd.B2 THEN 2 WHEN b.AgeDays < bd.B3 THEN 3 WHEN b.AgeDays < bd.B4 THEN 4 ELSE 5 END AS AgeBucketOrd,
       -- The three sign-in settings in words (the last columns): 'Allowed' (the flag is 1), 'Not allowed' (0) or 'Not known' (NULL: the application has no registration in this tenant, so the setting cannot be read, or the registration is landed with the setting empty). A setting that is not known never reads as 'no'.
       CASE b.ImplicitAccessToken WHEN 1 THEN 'Allowed' WHEN 0 THEN 'Not allowed' ELSE 'Not known' END AS ImplicitAccessTokenLabel,
       CASE b.ImplicitIdToken WHEN 1 THEN 'Allowed' WHEN 0 THEN 'Not allowed' ELSE 'Not known' END AS ImplicitIdTokenLabel,
       CASE b.IsPublicClient WHEN 1 THEN 'Allowed' WHEN 0 THEN 'Not allowed' ELSE 'Not known' END AS IsPublicClientLabel,
       -- SignInAudienceName (last column): the sign-in audience in words, the same words as App_Change: 'This organisation only' (AzureADMyOrg), 'Any organisation' (AzureADMultipleOrgs), 'Any organisation and personal Microsoft accounts', 'Personal Microsoft accounts only'; a code the pack does not know is shown as landed; 'Not known' when none is landed.
       CASE WHEN NULLIF(b.SignInAudience, '') IS NULL THEN 'Not known' WHEN b.SignInAudience = 'AzureADMyOrg' THEN 'This organisation only' WHEN b.SignInAudience = 'AzureADMultipleOrgs' THEN 'Any organisation' WHEN b.SignInAudience = 'AzureADandPersonalMicrosoftAccount' THEN 'Any organisation and personal Microsoft accounts' WHEN b.SignInAudience = 'PersonalMicrosoftAccount' THEN 'Personal Microsoft accounts only' ELSE b.SignInAudience END AS SignInAudienceName
FROM (SELECT x.*, CASE WHEN NULLIF(x.CreatedDateTime, '') IS NULL THEN NULL ELSE CAST(julianday((SELECT DataDateUtc FROM App_DataDate)) - julianday(x.CreatedDateTime) AS INTEGER) END AS AgeDays FROM App_InventoryBase x) b
CROSS JOIN bd;

-- The three sign-in settings of the inventory counted by their words, one row per setting AND per kind of app and origin, so that a page can show 'Not known' as a figure beside 'Allowed' and 'Not allowed' and filter by kind and origin. Reads the inventory base (kept), every row of it (an application of another tenant has no registration here, so its setting is not known; so is a registration landed with the setting empty).
--   Flag (ImplicitAccessToken, ImplicitIdToken, IsPublicClient: the columns of App_Inventory), Title (the setting in words), Allowed, NotAllowed, NotKnown (the rows whose flag is 1, 0 or NULL; the same three words as the columns <Flag>Label of App_Inventory), Total (their sum), Ord (1 to 3),
--   AppType and Origin (last: the columns of App_Inventory with those names; one row per flag and per combination of the two that occurs in the inventory). The whole-tenant figure of a flag is the SUM of the rows of that flag.
DROP VIEW IF EXISTS App_SignInSetting;
CREATE VIEW App_SignInSetting AS
WITH i AS MATERIALIZED (SELECT AppType, Origin, COUNT(*) AS Total,
                               COALESCE(SUM(CASE WHEN ImplicitAccessToken = 1 THEN 1 ELSE 0 END), 0) AS AtA, COALESCE(SUM(CASE WHEN ImplicitAccessToken = 0 THEN 1 ELSE 0 END), 0) AS AtN,
                               COALESCE(SUM(CASE WHEN ImplicitIdToken = 1 THEN 1 ELSE 0 END), 0) AS IdA, COALESCE(SUM(CASE WHEN ImplicitIdToken = 0 THEN 1 ELSE 0 END), 0) AS IdN,
                               COALESCE(SUM(CASE WHEN IsPublicClient = 1 THEN 1 ELSE 0 END), 0) AS PcA, COALESCE(SUM(CASE WHEN IsPublicClient = 0 THEN 1 ELSE 0 END), 0) AS PcN
                        FROM App_InventoryBase GROUP BY AppType, Origin),
     r(RowNo) AS (VALUES (1), (2), (3))
SELECT CASE r.RowNo WHEN 1 THEN 'ImplicitAccessToken' WHEN 2 THEN 'ImplicitIdToken' ELSE 'IsPublicClient' END AS Flag,
       CASE r.RowNo WHEN 1 THEN 'Implicit grant of access tokens' WHEN 2 THEN 'Implicit grant of ID tokens' ELSE 'Public client flows' END AS Title,
       CASE r.RowNo WHEN 1 THEN i.AtA WHEN 2 THEN i.IdA ELSE i.PcA END AS Allowed,
       CASE r.RowNo WHEN 1 THEN i.AtN WHEN 2 THEN i.IdN ELSE i.PcN END AS NotAllowed,
       i.Total - CASE r.RowNo WHEN 1 THEN i.AtA + i.AtN WHEN 2 THEN i.IdA + i.IdN ELSE i.PcA + i.PcN END AS NotKnown,
       i.Total AS Total, r.RowNo AS Ord, i.AppType AS AppType, i.Origin AS Origin
FROM i CROSS JOIN r;

-- One row per credential of an application or a service principal: a secret (password credential) or a certificate/key (key credential).
-- Never any secret or key value. Name and Origin come from App_Inventory.
--   DaysToExpiry   whole days from the data date (App_DataDate) to the end date (negative = ended that many days ago); empty when the credential has no end date.
--   Expired        1 when the end date is in the past.
--   ExpiresIn30/14/7   1 when the credential has not ended yet and ends within 30, 14 or 7 days. The three are cumulative (a credential
--                  ending in 5 days is in all three); Tier says the narrowest: 'Expired', '7 days', '14 days', '30 days', 'Later', 'No end date'.
--   LifetimeDays   end minus start in whole days. LongLived = 1 when it is above App_Setting.LongLivedDays (default 365).
--   CredentialType 'Secret' for a password credential; for a key credential 'Certificate' when its type says X509, else the type as reported.
--   NoEnd 1 = no end date at all. NoEndOrFarFuture 1 = no end date, or an end date more than App_Setting.FarFutureYears (default 10) from the data date.
--   HolderValidCredentials  how many credentials of the same holder (the application, or the service principal) have not expired (no end date counts as valid).
--   OtherValidCredential    1 when the holder has a valid credential besides this one: an Expired credential with OtherValidCredential 1 is tidy-up (the
--                  application has a working one), with 0 it can be an outage.
DROP VIEW IF EXISTS App_Credential;
CREATE VIEW App_Credential AS
WITH iv AS MATERIALIZED (SELECT ApplicationId, ServicePrincipalId, DisplayName, Origin, PreferredSingleSignOnMode FROM App_InventoryBase),
     ia AS MATERIALIZED (SELECT lower(ApplicationId) AS K, ServicePrincipalId, DisplayName, Origin FROM iv WHERE ApplicationId IS NOT NULL),
     isp AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS K, DisplayName, Origin, lower(COALESCE(PreferredSingleSignOnMode, '')) AS Sso FROM iv WHERE ServicePrincipalId IS NOT NULL),
     c AS MATERIALIZED (
         SELECT 'Application' AS HolderKind, ApplicationId AS HolderId, lower(ApplicationId) AS HolderKey, AppId, 'Secret' AS CredentialType, KeyId, DisplayName AS CredentialName, Hint, NULL AS Usage, StartDateTime, EndDateTime
         FROM Entra_ApplicationPassword_Current
         UNION ALL
         SELECT 'Application', ApplicationId, lower(ApplicationId), AppId, CASE WHEN lower(COALESCE(Type, '')) LIKE '%x509%' THEN 'Certificate' ELSE COALESCE(Type, 'Key') END, KeyId, DisplayName, NULL, Usage, StartDateTime, EndDateTime
         FROM Entra_ApplicationKey_Current
         UNION ALL
         SELECT 'Service principal', ServicePrincipalId, lower(ServicePrincipalId), AppId, 'Secret', KeyId, DisplayName, Hint, NULL, StartDateTime, EndDateTime
         FROM Entra_ServicePrincipalPassword_Current
         UNION ALL
         SELECT 'Service principal', ServicePrincipalId, lower(ServicePrincipalId), AppId, CASE WHEN lower(COALESCE(Type, '')) LIKE '%x509%' THEN 'Certificate' ELSE COALESCE(Type, 'Key') END, KeyId, DisplayName, NULL, Usage, StartDateTime, EndDateTime
         FROM Entra_ServicePrincipalKey_Current),
     d AS MATERIALIZED (
         SELECT c.*,
                CASE WHEN c.EndDateTime IS NULL OR c.EndDateTime = '' THEN NULL ELSE julianday(c.EndDateTime) - julianday((SELECT DataDateUtc FROM App_DataDate)) END AS Rest,
                CASE WHEN c.EndDateTime IS NULL OR c.StartDateTime IS NULL OR c.EndDateTime = '' OR c.StartDateTime = '' THEN NULL ELSE CAST(ROUND(julianday(c.EndDateTime) - julianday(c.StartDateTime)) AS INTEGER) END AS LifetimeDays,
                MAX(CASE WHEN c.CredentialType <> 'Secret' AND lower(COALESCE(c.Usage, '')) = 'sign' THEN 1 ELSE 0 END) OVER (PARTITION BY c.HolderKey) AS HolderHasSign
         FROM c),
     v AS MATERIALIZED (SELECT HolderKey, SUM(CASE WHEN Rest IS NULL OR Rest >= 0 THEN 1 ELSE 0 END) AS Valid FROM d GROUP BY HolderKey)
SELECT
    d.HolderKind, d.HolderId, d.AppId,
    CASE WHEN d.HolderKind = 'Application' THEN d.HolderId END AS ApplicationId,
    CASE WHEN d.HolderKind = 'Application' THEN ia.ServicePrincipalId ELSE d.HolderId END AS ServicePrincipalId,
    COALESCE(ia.DisplayName, isp.DisplayName) AS Name, COALESCE(ia.Origin, isp.Origin, 'Unknown') AS Origin,
    d.CredentialType, d.KeyId, d.CredentialName, d.Hint, d.Usage, d.StartDateTime, d.EndDateTime,
    CASE WHEN d.Rest IS NULL THEN NULL ELSE CAST(d.Rest AS INTEGER) - (d.Rest < CAST(d.Rest AS INTEGER)) END AS DaysToExpiry,
    CASE WHEN d.Rest IS NOT NULL AND d.Rest < 0 THEN 1 ELSE 0 END AS Expired,
    CASE WHEN d.Rest IS NOT NULL AND d.Rest >= 0 AND d.Rest <= 30 THEN 1 ELSE 0 END AS ExpiresIn30,
    CASE WHEN d.Rest IS NOT NULL AND d.Rest >= 0 AND d.Rest <= 14 THEN 1 ELSE 0 END AS ExpiresIn14,
    CASE WHEN d.Rest IS NOT NULL AND d.Rest >= 0 AND d.Rest <= 7  THEN 1 ELSE 0 END AS ExpiresIn7,
    CASE WHEN d.Rest IS NULL THEN 'No end date' WHEN d.Rest < 0 THEN 'Expired' WHEN d.Rest <= 7 THEN '7 days' WHEN d.Rest <= 14 THEN '14 days' WHEN d.Rest <= 30 THEN '30 days' ELSE 'Later' END AS Tier,
    d.LifetimeDays,
    CASE WHEN d.LifetimeDays IS NOT NULL AND d.LifetimeDays > st.LongLivedDays THEN 1 ELSE 0 END AS LongLived,
    CASE WHEN d.Rest IS NULL THEN 1 ELSE 0 END AS NoEnd,
    CASE WHEN d.Rest IS NULL OR d.Rest > st.FarFutureYears * 365.25 THEN 1 ELSE 0 END AS NoEndOrFarFuture,
    v.Valid AS HolderValidCredentials,
    CASE WHEN v.Valid - CASE WHEN d.Rest IS NULL OR d.Rest >= 0 THEN 1 ELSE 0 END > 0 THEN 1 ELSE 0 END AS OtherValidCredential,
    COALESCE(lower(d.AppId), CASE WHEN d.HolderKind = 'Application' THEN 'app:' ELSE 'sp:' END || lower(d.HolderId)) AS AppKey,
    -- Where the credential sits (last columns). CredentialOnServicePrincipal 1 = held on the service principal, not on the registration (the usual place is the registration; a credential on a service principal, above all of an app of another tenant or
    -- of Microsoft, lets its holder sign in as that app in this tenant: a known back-door technique). HomeTenantKind says whose application it is: 'This tenant' (registered here, or its owner tenant is this tenant), 'Another tenant', 'Microsoft' (its owner tenant is
    -- on the Microsoft list, Setup_MicrosoftTenant), 'Not known'. CredentialAllowsSignIn 1 = a secret, or a certificate whose usage is Verify (a certificate with usage Sign is a SAML signing certificate and does not let anyone sign in).
    CASE WHEN d.HolderKind = 'Service principal' THEN 1 ELSE 0 END AS CredentialOnServicePrincipal,
    CASE COALESCE(ia.Origin, isp.Origin, 'Unknown') WHEN 'This tenant' THEN 'This tenant' WHEN 'Other tenant' THEN 'Another tenant' WHEN 'Microsoft first-party' THEN 'Microsoft' ELSE 'Not known' END AS HomeTenantKind,
    CASE WHEN d.CredentialType = 'Secret' AND NOT (d.HolderKind = 'Service principal' AND d.HolderHasSign = 1 AND isp.Sso = 'saml') THEN 1 WHEN d.CredentialType <> 'Secret' AND lower(COALESCE(d.Usage, 'verify')) = 'verify' THEN 1 ELSE 0 END AS CredentialAllowsSignIn,
    -- Item 17. CredentialKind: 'Secret', 'Certificate', 'SAML signing certificate' (a key credential whose usage is Sign) or 'SAML signing secret' (the password credential that Microsoft keeps next to the signing certificate of a service principal in SAML mode).
    -- Both SAML kinds are the means by which the application signs the assertions it sends, not a way to authenticate as it: CredentialAllowsSignIn is 0 for them, so CREDONSP does not fire on them.
    CASE WHEN d.CredentialType <> 'Secret' AND lower(COALESCE(d.Usage, '')) = 'sign' THEN 'SAML signing certificate' WHEN d.CredentialType = 'Secret' AND d.HolderKind = 'Service principal' AND d.HolderHasSign = 1 AND isp.Sso = 'saml' THEN 'SAML signing secret' WHEN d.CredentialType = 'Secret' THEN 'Secret' WHEN d.CredentialType = 'Certificate' THEN 'Certificate' ELSE d.CredentialType END AS CredentialKind,
    -- Item 20. ExpiresInWindow 1 when the credential has not ended and ends within App_Setting.ExpiryWindowDays (default 30).
    CASE WHEN d.Rest IS NOT NULL AND d.Rest >= 0 AND d.Rest <= st.ExpiryWindowDays THEN 1 ELSE 0 END AS ExpiresInWindow,
    -- StateShown (last column): the state of the credential in words: 'Expired', 'Ends within 7 days', 'Ends within 14 days', 'Ends within 30 days', 'Valid' (ends later), 'No end date' (no end date landed: not 'valid').
    CASE WHEN d.Rest IS NULL THEN 'No end date' WHEN d.Rest < 0 THEN 'Expired' WHEN d.Rest <= 7 THEN 'Ends within 7 days' WHEN d.Rest <= 14 THEN 'Ends within 14 days' WHEN d.Rest <= 30 THEN 'Ends within 30 days' ELSE 'Valid' END AS StateShown
FROM d
CROSS JOIN App_Setting st
JOIN v ON v.HolderKey = d.HolderKey
LEFT JOIN ia  ON d.HolderKind = 'Application' AND ia.K = d.HolderKey
LEFT JOIN isp ON d.HolderKind = 'Service principal' AND isp.K = d.HolderKey;

-- One row per application and per service principal: how many owners it has and what state they are in. HolderKind says which.
--   OwnerStatus  'Not collected'        the owners feed has not visited this object yet (no visit row)
--                'Not found'            the object was deleted between the list and the owner call
--                'No owner'             the call worked and returned no owner (an owner that was deleted is no longer listed, so it counts here too)
--                'All owners disabled'  every owner is a user or service principal whose account is disabled
--                'Has owner'            at least one owner that is enabled, or whose state Graph did not say (see OwnerStateKnown)
--   Owners         owners of every kind; PeopleOwners (= UserOwners) the people among them, ServicePrincipalOwners the applications, counted apart (docs\reports.md, "What an owner count means").
--   OwnedThrough   None, People, People and applications, or Applications only: an object owned only by an application is OWNED (a state), it is not "No owner" and not a count of 0 people.
--   OwnerStateKnown  1 when every owner row carries an enabled/disabled value. With the permission Application.Read.All alone, Graph returns
--                a user owner as an id only, so the state is unknown and the status can only be 'Has owner'; add User.Read.All or Directory.Read.All
--                to the app of the collector to get it. Disabled accounts are not found any other way: this report does not read the users feed.
DROP VIEW IF EXISTS App_OwnerStatus;
CREATE VIEW App_OwnerStatus AS
WITH ivn AS MATERIALIZED (SELECT ApplicationId, ServicePrincipalId, AppId, DisplayName, Origin FROM App_InventoryBase),
     ao AS MATERIALIZED (SELECT lower(ApplicationId) AS k, COUNT(*) AS Owners,
                                SUM(CASE WHEN OwnerType = 'user' THEN 1 ELSE 0 END) AS UserOwners,
                                SUM(CASE WHEN OwnerType = 'servicePrincipal' THEN 1 ELSE 0 END) AS ServicePrincipalOwners,
                                SUM(CASE WHEN AccountEnabled IN (0, '0', 'false', 'False') THEN 1 ELSE 0 END) AS DisabledOwners,
                                SUM(CASE WHEN AccountEnabled IS NULL THEN 1 ELSE 0 END) AS UnknownOwners
                         FROM Entra_ApplicationOwner_Current GROUP BY lower(ApplicationId)),
     av AS MATERIALIZED (SELECT lower(ApplicationId) AS k, MAX(State) AS State FROM Entra_ApplicationOwnerVisit_Current GROUP BY lower(ApplicationId)),
     so AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS k, COUNT(*) AS Owners,
                                SUM(CASE WHEN OwnerType = 'user' THEN 1 ELSE 0 END) AS UserOwners,
                                SUM(CASE WHEN OwnerType = 'servicePrincipal' THEN 1 ELSE 0 END) AS ServicePrincipalOwners,
                                SUM(CASE WHEN AccountEnabled IN (0, '0', 'false', 'False') THEN 1 ELSE 0 END) AS DisabledOwners,
                                SUM(CASE WHEN AccountEnabled IS NULL THEN 1 ELSE 0 END) AS UnknownOwners
                         FROM Entra_ServicePrincipalOwner_Current GROUP BY lower(ServicePrincipalId)),
     sv AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS k, MAX(State) AS State FROM Entra_ServicePrincipalOwnerVisit_Current GROUP BY lower(ServicePrincipalId)),
     x AS MATERIALIZED (
         SELECT 'Application' AS HolderKind, i.ApplicationId AS ObjectId, i.ApplicationId, i.ServicePrincipalId, i.AppId, i.DisplayName, i.Origin,
                av.State AS VisitState, COALESCE(ao.Owners, 0) AS Owners, COALESCE(ao.UserOwners, 0) AS UserOwners, COALESCE(ao.ServicePrincipalOwners, 0) AS ServicePrincipalOwners,
                COALESCE(ao.DisabledOwners, 0) AS DisabledOwners, COALESCE(ao.UnknownOwners, 0) AS UnknownOwners
         FROM ivn i LEFT JOIN av ON av.k = lower(i.ApplicationId) LEFT JOIN ao ON ao.k = lower(i.ApplicationId)
         WHERE i.ApplicationId IS NOT NULL
         UNION ALL
         SELECT 'Service principal', i.ServicePrincipalId, i.ApplicationId, i.ServicePrincipalId, i.AppId, i.DisplayName, i.Origin,
                sv.State, COALESCE(so.Owners, 0), COALESCE(so.UserOwners, 0), COALESCE(so.ServicePrincipalOwners, 0), COALESCE(so.DisabledOwners, 0), COALESCE(so.UnknownOwners, 0)
         FROM ivn i LEFT JOIN sv ON sv.k = lower(i.ServicePrincipalId) LEFT JOIN so ON so.k = lower(i.ServicePrincipalId)
         WHERE i.ServicePrincipalId IS NOT NULL)
SELECT
    HolderKind, ObjectId, ApplicationId, ServicePrincipalId, AppId, DisplayName AS Name, Origin,
    Owners, UserOwners, ServicePrincipalOwners, DisabledOwners, UnknownOwners,
    CASE WHEN Owners = 0 THEN NULL WHEN UnknownOwners = 0 THEN 1 ELSE 0 END AS OwnerStateKnown,
    CASE WHEN VisitState IS NULL THEN 'Not collected'
         WHEN VisitState = 'NotFound' THEN 'Not found'
         WHEN Owners = 0 THEN 'No owner'
         WHEN DisabledOwners = Owners THEN 'All owners disabled'
         ELSE 'Has owner' END AS OwnerStatus,
    COALESCE(lower(AppId), CASE WHEN HolderKind = 'Application' THEN 'app:' ELSE 'sp:' END || lower(ObjectId)) AS AppKey,
    UserOwners AS PeopleOwners,
    CASE WHEN Owners = 0 THEN 'None' WHEN UserOwners > 0 AND ServicePrincipalOwners > 0 THEN 'People and applications' WHEN UserOwners > 0 THEN 'People' ELSE 'Applications only' END AS OwnedThrough
FROM x;

-- One row per permission an API exposes (the lookup that turns permission ids into names): application permissions (app roles) and
-- delegated permissions (scopes), from the exposed roles and scopes of every service principal. PermissionType is 'Role' or 'Scope'.
DROP VIEW IF EXISTS App_PermissionDef;
CREATE VIEW App_PermissionDef AS
SELECT 'Role' AS PermissionType, r.ServicePrincipalId AS ResourceServicePrincipalId, r.AppId AS ResourceAppId, s.DisplayName AS ResourceName,
       r.RoleId AS PermissionId, r.Value AS Permission, r.DisplayName AS PermissionDisplayName, r.IsEnabled, NULL AS ScopeType
FROM Entra_ServicePrincipalAppRole_Current r
LEFT JOIN Entra_ServicePrincipal_Current s ON s.Id = r.ServicePrincipalId COLLATE NOCASE
UNION ALL
SELECT 'Scope', c.ServicePrincipalId, c.AppId, s.DisplayName, c.ScopeId, c.Value, c.AdminConsentDisplayName, c.IsEnabled, c.Type
FROM Entra_ServicePrincipalScope_Current c
LEFT JOIN Entra_ServicePrincipal_Current s ON s.Id = c.ServicePrincipalId COLLATE NOCASE;

-- One row per permission an application or service principal holds on an API, with names, before the risk class is added.
--   GrantKind 'Application' = an application permission (app role) granted to the client service principal (Entra_AppRoleAssignment);
--             'Delegated'   = a delegated permission (scope) in an oauth2 grant (Entra_OAuth2Grant), one row per scope of its space-separated list.
--   ConsentType for Delegated: 'AllPrincipals' (admin consent for everyone) or 'Principal' (one user consented, PrincipalId says who); empty for Application.
--   Permission is the name (for example Mail.Read) found through App_PermissionDef; empty when the resource's roles or scopes are not in the data
--   (then the id is in PermissionId). An application permission with the id 00000000-0000-0000-0000-000000000000 is "default access".
DROP VIEW IF EXISTS App_PermissionGrant;
CREATE VIEW App_PermissionGrant AS
WITH inv AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS SpKey, AppId, DisplayName, Origin, ServicePrincipalId FROM App_InventoryBase WHERE ServicePrincipalId IS NOT NULL),
     def AS MATERIALIZED (SELECT lower(ResourceServicePrincipalId) AS ResKey, PermissionType, lower(PermissionId) AS IdKey, lower(Permission) AS ValKey, Permission, PermissionDisplayName, ScopeType FROM App_PermissionDef),
     ra AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS ClientKey, lower(ResourceId) AS ResKey, lower(AppRoleId) AS IdKey, ServicePrincipalId AS ClientId, ResourceId, AppRoleId,
                                ResourceDisplayName, CreatedDateTime
                         FROM Entra_AppRoleAssignment_Current WHERE PrincipalType IS NULL OR PrincipalType = 'ServicePrincipal'),
     og AS MATERIALIZED (SELECT lower(g.clientId) AS ClientKey, lower(g.resourceId) AS ResKey, g.clientId AS ClientId, g.resourceId AS ResourceId, g.consentType AS ConsentType, g.principalId AS PrincipalId,
                                lower(trim(p.value)) AS ValKey, trim(p.value) AS Scope
                         FROM Entra_OAuth2Grant_Current g, json_each('["' || replace(replace(trim(COALESCE(g.scope, '')), '"', ''), ' ', '","') || '"]') p
                         WHERE trim(p.value) <> '')
SELECT 'Application' AS GrantKind, ra.ClientId AS ClientServicePrincipalId, ci.AppId AS ClientAppId, ci.DisplayName AS ClientName, COALESCE(ci.Origin, 'Unknown') AS ClientOrigin,
       ra.ResourceId AS ResourceServicePrincipalId, ri.AppId AS ResourceAppId, COALESCE(ri.DisplayName, ra.ResourceDisplayName) AS ResourceName,
       ra.AppRoleId AS PermissionId, d.Permission AS Permission, d.PermissionDisplayName, 'Role' AS PermissionType,
       NULL AS ConsentType, NULL AS PrincipalId, ra.CreatedDateTime, CASE WHEN ci.SpKey IS NULL THEN 0 ELSE 1 END AS ClientKnown
FROM ra
LEFT JOIN inv ci ON ci.SpKey = ra.ClientKey
LEFT JOIN inv ri ON ri.SpKey = ra.ResKey
LEFT JOIN def d ON d.ResKey = ra.ResKey AND d.IdKey = ra.IdKey AND d.PermissionType = 'Role'
UNION ALL
SELECT 'Delegated', og.ClientId, ci.AppId, ci.DisplayName, COALESCE(ci.Origin, 'Unknown'),
       og.ResourceId, ri.AppId, ri.DisplayName,
       d.IdKey, og.Scope, d.PermissionDisplayName, 'Scope',
       og.ConsentType, og.PrincipalId, NULL, CASE WHEN ci.SpKey IS NULL THEN 0 ELSE 1 END
FROM og
LEFT JOIN inv ci ON ci.SpKey = og.ClientKey
LEFT JOIN inv ri ON ri.SpKey = og.ResKey
LEFT JOIN def d ON d.ResKey = og.ResKey AND d.ValKey = og.ValKey AND d.PermissionType = 'Scope';

-- One row per granted permission with its risk class and its tier: App_PermissionGrant plus Class, ClassSource, Tier, TierSource and WhatItAllows.
-- Class is free text. Two sources:
--   'Mapping'  a row in your file setup-tables\PermissionClass.csv (table Setup_PermissionClass, columns Resource, Permission, Class, and the optional Tier,
--              WhatItAllows, Kind). Resource is the resource's application id (Microsoft Graph is 00000003-0000-0000-c000-000000000000) or its display name;
--              Permission is the permission name (Mail.Read); both case ignored. A row for the application id wins over a row for the name. The file wins over the default.
--   'Default'  no row: 'High' when the permission name ends in ReadWrite.All, FullControl.All or ReadWrite.Directory; 'Unresolved' when the name is not known
--              (the resource's permissions are not in the data); else 'Standard'. A pattern of the names Microsoft uses, not a security assessment.
-- Tier says how much the permission lets the holder do (the column to judge by; Class is kept as it was):
--   'Tier 0'     can take over the tenant, or read and write everything it covers.
--   'Tier 1'     broad read (or write) of content or of the directory as an application permission; a high delegated permission with admin consent for everyone.
--   'Tier 2'     everything else.   'Unresolved'  the permission name is not known, so nothing can be said.
-- TierSource says how the tier is known: 'Mapping' = a row of your file with a Tier (Kind says which grants it applies to: empty or Application = application
-- permissions only, Delegated, or Both); the Class column has no effect on the tier; 'Default' = a pattern of the permission
-- names, NOT a security assessment: Tier 0 for application permissions named RoleManagement.ReadWrite.*, PrivilegedAccess.ReadWrite.*, *.FullControl.All,
-- AppRoleAssignment.ReadWrite.All, Application.ReadWrite.All, Directory.ReadWrite.All, Mail.ReadWrite, Files.ReadWrite.All, Sites.ReadWrite.All,
-- Exchange.ManageAsApp, full_access_as_app; Tier 1 for the other *.ReadWrite.All, for the application permissions of the mail, calendar, contact, file, site,
-- note, chat and meeting families (except *.Selected), and for Directory.Read.All, User.Read.All, Group.Read.All, Application.Read.All, AuditLog.Read.All;
-- for delegated permissions Tier 1 only with admin consent for everyone and a *.ReadWrite.All, *.FullControl.All or Directory.AccessAsUser.All name; Tier 2 else.
-- WhatItAllows is the plain sentence of your mapping row, empty without one.
DROP VIEW IF EXISTS App_Permission;
CREATE VIEW App_Permission AS
WITH cm AS MATERIALIZED (SELECT lower(trim(Resource)) AS ResKey, lower(trim(Permission)) AS PermKey, MIN(trim(Class)) AS Class
                         FROM Setup_PermissionClass
                         WHERE Resource IS NOT NULL AND trim(Resource) <> '' AND Permission IS NOT NULL AND trim(Permission) <> '' AND Class IS NOT NULL AND trim(Class) <> ''
                         GROUP BY lower(trim(Resource)), lower(trim(Permission))),
     tm AS MATERIALIZED (SELECT lower(trim(Resource)) AS ResKey, lower(trim(Permission)) AS PermKey, k.GK AS GK,
                                MIN(CASE WHEN lower(replace(trim(Tier), ' ', '')) IN ('0', 'tier0') THEN 'Tier 0' WHEN lower(replace(trim(Tier), ' ', '')) IN ('1', 'tier1') THEN 'Tier 1'
                                         WHEN lower(replace(trim(Tier), ' ', '')) IN ('2', 'tier2') THEN 'Tier 2' END) AS Tier,
                                MIN(NULLIF(trim(WhatItAllows), '')) AS What
                         FROM Setup_PermissionClass
                         JOIN (SELECT 'application' AS KindKey, 'Application' AS GK UNION ALL SELECT '', 'Application' UNION ALL SELECT 'delegated', 'Delegated'
                               UNION ALL SELECT 'both', 'Application' UNION ALL SELECT 'both', 'Delegated') k ON k.KindKey = lower(trim(COALESCE(Kind, '')))
                         WHERE Resource IS NOT NULL AND trim(Resource) <> '' AND Permission IS NOT NULL AND trim(Permission) <> '' AND Tier IS NOT NULL AND trim(Tier) <> ''
                         GROUP BY lower(trim(Resource)), lower(trim(Permission)), k.GK),
     g AS MATERIALIZED (SELECT *, lower(ResourceAppId) AS ResAppKey, lower(ResourceName) AS ResNameKey, lower(Permission) AS PermKey FROM App_PermissionGrant),
     p AS MATERIALIZED (
         SELECT g.*,
                COALESCE(m1.Class, m2.Class,
                         CASE WHEN g.Permission IS NULL THEN 'Unresolved'
                              WHEN g.PermKey LIKE '%readwrite.all' OR g.PermKey LIKE '%fullcontrol.all' OR g.PermKey LIKE '%readwrite.directory' THEN 'High'
                              ELSE 'Standard' END) AS Class,
                CASE WHEN m1.Class IS NOT NULL OR m2.Class IS NOT NULL THEN 'Mapping' ELSE 'Default' END AS ClassSource,
                COALESCE(t1.Tier, t2.Tier) AS MappedTier, COALESCE(t1.What, t2.What) AS What,
                CASE WHEN g.Permission IS NULL THEN 'Unresolved'
                     WHEN g.GrantKind = 'Application' THEN
                          CASE WHEN g.PermKey LIKE 'rolemanagement.readwrite.%' OR g.PermKey LIKE 'privilegedaccess.readwrite.%' OR g.PermKey LIKE '%.fullcontrol.all'
                                    OR g.PermKey IN ('approleassignment.readwrite.all', 'application.readwrite.all', 'directory.readwrite.all', 'mail.readwrite', 'files.readwrite.all',
                                                     'sites.readwrite.all', 'exchange.manageasapp', 'full_access_as_app') THEN 'Tier 0'
                               WHEN g.PermKey LIKE '%.readwrite.all' THEN 'Tier 1'
                               WHEN g.PermKey IN ('directory.read.all', 'user.read.all', 'group.read.all', 'application.read.all', 'auditlog.read.all') THEN 'Tier 1'
                               WHEN g.PermKey NOT LIKE '%.selected'
                                    AND (g.PermKey LIKE 'mail.%' OR g.PermKey LIKE 'mailboxsettings.%' OR g.PermKey LIKE 'calendars.%' OR g.PermKey LIKE 'contacts.%' OR g.PermKey LIKE 'files.%'
                                         OR g.PermKey LIKE 'sites.%' OR g.PermKey LIKE 'notes.%' OR g.PermKey LIKE 'chat.%' OR g.PermKey LIKE 'chatmessage.%' OR g.PermKey LIKE 'channelmessage.%'
                                         OR g.PermKey LIKE 'onlinemeetings.%') THEN 'Tier 1'
                               ELSE 'Tier 2' END
                     WHEN g.ConsentType = 'AllPrincipals' AND (g.PermKey LIKE '%.readwrite.all' OR g.PermKey LIKE '%.fullcontrol.all' OR g.PermKey = 'directory.accessasuser.all') THEN 'Tier 1'
                     ELSE 'Tier 2' END AS DefaultTier
         FROM g
         LEFT JOIN cm m1 ON m1.ResKey = g.ResAppKey  AND m1.PermKey = g.PermKey
         LEFT JOIN cm m2 ON m2.ResKey = g.ResNameKey AND m2.PermKey = g.PermKey
         LEFT JOIN tm t1 ON t1.ResKey = g.ResAppKey  AND t1.PermKey = g.PermKey AND t1.GK = g.GrantKind
         LEFT JOIN tm t2 ON t2.ResKey = g.ResNameKey AND t2.PermKey = g.PermKey AND t2.GK = g.GrantKind)
SELECT
    p.GrantKind, p.ClientServicePrincipalId, p.ClientAppId, p.ClientName, p.ClientOrigin,
    p.ResourceServicePrincipalId, p.ResourceAppId, p.ResourceName, p.PermissionType, p.PermissionId, p.Permission, p.PermissionDisplayName,
    p.ConsentType, p.PrincipalId, p.CreatedDateTime,
    p.Class, p.ClassSource,
    CASE WHEN p.MappedTier IS NOT NULL THEN p.MappedTier
         ELSE p.DefaultTier END AS Tier,
    CASE WHEN p.MappedTier IS NOT NULL THEN 'Mapping' ELSE 'Default' END AS TierSource,
    p.What AS WhatItAllows,
    p.ClientKnown,
    CASE WHEN p.ClientKnown = 1 THEN COALESCE(NULLIF(p.ClientName, ''), p.ClientAppId, 'Unnamed service principal ' || COALESCE(substr(lower(p.ClientServicePrincipalId), 1, 8), ''))
         ELSE 'Not in the inventory (deleted or not readable) ' || COALESCE(substr(lower(p.ClientServicePrincipalId), 1, 8), '') END AS ClientLabel,
    COALESCE(lower(p.ClientAppId), 'sp:' || lower(p.ClientServicePrincipalId)) AS AppKey,
    -- ConsentKind (last column, the words of App_Consent.ConsentKind): 'Admin consent for the whole organisation' (AllPrincipals), 'Consent by one user' (Principal), 'Not applicable (application permission)' for an application permission, 'Not known' for a delegated grant with no consent type; another code as landed.
    CASE WHEN p.ConsentType = 'AllPrincipals' THEN 'Admin consent for the whole organisation' WHEN p.ConsentType = 'Principal' THEN 'Consent by one user' WHEN NULLIF(p.ConsentType, '') IS NOT NULL THEN p.ConsentType WHEN p.GrantKind = 'Application' THEN 'Not applicable (application permission)' ELSE 'Not known' END AS ConsentKind
FROM p;

-- One row per permission an application registration asks for (its requested permissions, Entra_ApplicationPermission), with the resource and
-- permission names, the risk class, and whether it has been granted.
--   Granted: 1 = the application's service principal in this tenant holds it (an application permission as a role assignment; a delegated permission
--   as a scope in any oauth2 grant, whoever consented). 0 = not granted. GrantStatus is 'Granted', 'Not granted', or 'No service principal here'
--   (the application has no service principal in this tenant, so nothing can be granted). Class follows the same rule as App_Permission.
DROP VIEW IF EXISTS App_PermissionRequested;
CREATE VIEW App_PermissionRequested AS
WITH ia AS MATERIALIZED (SELECT lower(ApplicationId) AS K, DisplayName, ServicePrincipalId FROM App_InventoryBase WHERE ApplicationId IS NOT NULL),
     def AS MATERIALIZED (SELECT lower(ResourceAppId) AS ResAppKey, PermissionType, lower(PermissionId) AS IdKey, MIN(Permission) AS Permission, MIN(ResourceName) AS ResourceName
                          FROM App_PermissionDef GROUP BY lower(ResourceAppId), PermissionType, lower(PermissionId)),
     gk AS MATERIALIZED (SELECT DISTINCT lower(ClientAppId) AS CApp, lower(ResourceAppId) AS RApp, PermissionType AS PType,
                                CASE WHEN PermissionType = 'Role' THEN lower(PermissionId) ELSE lower(Permission) END AS K
                         FROM App_PermissionGrant),
     cm AS MATERIALIZED (SELECT lower(trim(Resource)) AS ResKey, lower(trim(Permission)) AS PermKey, MIN(trim(Class)) AS Class
                         FROM Setup_PermissionClass
                         WHERE Resource IS NOT NULL AND trim(Resource) <> '' AND Permission IS NOT NULL AND trim(Permission) <> '' AND Class IS NOT NULL AND trim(Class) <> ''
                         GROUP BY lower(trim(Resource)), lower(trim(Permission))),
     r AS MATERIALIZED (SELECT p.ApplicationId, p.AppId, p.ResourceAppId, p.PermissionId, p.PermissionType,
                               lower(p.AppId) AS CApp, lower(p.ResourceAppId) AS RApp, lower(p.PermissionId) AS IdKey,
                               d.Permission, d.ResourceName, lower(d.Permission) AS PermKey, lower(d.ResourceName) AS ResNameKey,
                               i.DisplayName AS ApplicationName, i.ServicePrincipalId
                        FROM Entra_ApplicationPermission_Current p
                        LEFT JOIN def d ON d.ResAppKey = lower(p.ResourceAppId) AND d.IdKey = lower(p.PermissionId) AND d.PermissionType = p.PermissionType
                        LEFT JOIN ia i ON i.K = lower(p.ApplicationId))
SELECT
    r.ApplicationId, r.AppId, r.ApplicationName, r.ResourceAppId, r.ResourceName, r.PermissionType,
    CASE r.PermissionType WHEN 'Role' THEN 'Application' WHEN 'Scope' THEN 'Delegated' ELSE r.PermissionType END AS PermissionKind,
    r.PermissionId, r.Permission,
    COALESCE(m1.Class, m2.Class,
             CASE WHEN r.Permission IS NULL THEN 'Unresolved'
                  WHEN r.PermKey LIKE '%readwrite.all' OR r.PermKey LIKE '%fullcontrol.all' OR r.PermKey LIKE '%readwrite.directory' THEN 'High'
                  ELSE 'Standard' END) AS Class,
    CASE WHEN r.ServicePrincipalId IS NULL THEN NULL WHEN gk.K IS NULL THEN 0 ELSE 1 END AS Granted,
    CASE WHEN r.ServicePrincipalId IS NULL THEN 'No service principal here' WHEN gk.K IS NULL THEN 'Not granted' ELSE 'Granted' END AS GrantStatus
FROM r
LEFT JOIN gk ON gk.CApp = r.CApp AND gk.RApp = r.RApp AND gk.PType = r.PermissionType AND gk.K = CASE WHEN r.PermissionType = 'Role' THEN r.IdKey ELSE r.PermKey END
LEFT JOIN cm m1 ON m1.ResKey = r.RApp AND m1.PermKey = r.PermKey
LEFT JOIN cm m2 ON m2.ResKey = r.ResNameKey AND m2.PermKey = r.PermKey;

-- One row per directory role (Entra admin role) assignment whose principal is a service principal. The principal is a service principal when the
-- assignment says so (PrincipalType) or its id is a service principal id in the data. Active assignments only (eligible PIM assignments are not read).
--   Class: 'High' when the role is marked privileged by Microsoft (IsPrivileged = 1), unless Setup_PermissionClass has a row with Resource
--   'Directory role' and the role name as Permission, which wins (so a Class of your own can be given to a role). Else 'Standard'.
--   DirectoryScopeId '/' means the whole directory; anything else is a narrower scope.
--   Tier (last columns): TierSource is 'Mapping' when that row has a Tier (and WhatItAllows; the Class has no effect on the tier), else 'Default': a role marked privileged at the scope '/' is Tier 0, a privileged role at a narrower scope is Tier 1, any other role Tier 2; 'Unresolved' when the
--   role definition is not in the data. The default is the privileged flag Microsoft puts on the role, not a security assessment.
DROP VIEW IF EXISTS App_DirectoryRole;
CREATE VIEW App_DirectoryRole AS
WITH inv AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS SpKey, ServicePrincipalId, AppId, DisplayName, Origin FROM App_InventoryBase WHERE ServicePrincipalId IS NOT NULL),
     rd AS MATERIALIZED (SELECT lower(Id) AS IdKey, DisplayName, IsBuiltIn, IsPrivileged FROM Entra_DirectoryRoleDefinition_Current),
     cm AS MATERIALIZED (SELECT lower(trim(Permission)) AS RoleKey, MIN(trim(Class)) AS Class FROM Setup_PermissionClass
                         WHERE lower(trim(Resource)) = 'directory role' AND Permission IS NOT NULL AND trim(Permission) <> '' AND Class IS NOT NULL AND trim(Class) <> '' GROUP BY lower(trim(Permission))),
     tm AS MATERIALIZED (SELECT lower(trim(Permission)) AS RoleKey,
                                MIN(CASE WHEN lower(replace(trim(Tier), ' ', '')) IN ('0', 'tier0') THEN 'Tier 0' WHEN lower(replace(trim(Tier), ' ', '')) IN ('1', 'tier1') THEN 'Tier 1'
                                         WHEN lower(replace(trim(Tier), ' ', '')) IN ('2', 'tier2') THEN 'Tier 2' END) AS Tier,
                                MIN(NULLIF(trim(WhatItAllows), '')) AS What
                         FROM Setup_PermissionClass
                         WHERE lower(trim(Resource)) = 'directory role' AND Permission IS NOT NULL AND trim(Permission) <> '' AND Tier IS NOT NULL AND trim(Tier) <> '' GROUP BY lower(trim(Permission))),
     a AS MATERIALIZED (SELECT Id, lower(PrincipalId) AS PrincipalKey, PrincipalId, lower(RoleDefinitionId) AS RoleKey, RoleDefinitionId, DirectoryScopeId, PrincipalType, PrincipalDisplayName
                        FROM Entra_DirectoryRoleAssignment_Current),
     r AS MATERIALIZED (
         SELECT i.ServicePrincipalId AS ServicePrincipalId, i.AppId AS AppId, COALESCE(i.DisplayName, a.PrincipalDisplayName) AS Name, COALESCE(i.Origin, 'Unknown') AS Origin,
                a.PrincipalId AS PrincipalId, CASE WHEN i.SpKey IS NULL THEN 0 ELSE 1 END AS ClientKnown,
                a.RoleDefinitionId AS RoleDefinitionId, rd.DisplayName AS RoleName, rd.IsBuiltIn AS IsBuiltIn, rd.IsPrivileged AS IsPrivileged, a.DirectoryScopeId AS DirectoryScopeId,
                COALESCE(cm.Class, CASE WHEN rd.IsPrivileged IN (1, '1', 'true', 'True') THEN 'High' ELSE 'Standard' END) AS Class,
                CASE WHEN cm.Class IS NOT NULL THEN 'Mapping' ELSE 'Default' END AS ClassSource,
                tm.Tier AS MappedTier, tm.What AS What,
                CASE WHEN rd.IdKey IS NULL THEN 'Unresolved'
                     WHEN rd.IsPrivileged IN (1, '1', 'true', 'True') AND a.DirectoryScopeId = '/' THEN 'Tier 0'
                     WHEN rd.IsPrivileged IN (1, '1', 'true', 'True') THEN 'Tier 1'
                     ELSE 'Tier 2' END AS DefaultTier
         FROM a
         LEFT JOIN inv i ON i.SpKey = a.PrincipalKey
         LEFT JOIN rd ON rd.IdKey = a.RoleKey
         LEFT JOIN cm ON cm.RoleKey = lower(rd.DisplayName)
         LEFT JOIN tm ON tm.RoleKey = lower(rd.DisplayName)
         WHERE i.SpKey IS NOT NULL OR lower(COALESCE(a.PrincipalType, '')) = 'serviceprincipal')
SELECT r.ServicePrincipalId, r.AppId, r.Name, r.Origin, r.RoleDefinitionId, r.RoleName, r.IsBuiltIn, r.IsPrivileged, r.DirectoryScopeId, r.Class, r.ClassSource,
       CASE WHEN r.MappedTier IS NOT NULL THEN r.MappedTier
            ELSE r.DefaultTier END AS Tier,
       CASE WHEN r.MappedTier IS NOT NULL THEN 'Mapping' ELSE 'Default' END AS TierSource,
       r.What AS WhatItAllows,
       r.ClientKnown AS ClientKnown,
       CASE WHEN r.ClientKnown = 1 THEN COALESCE(NULLIF(r.Name, ''), r.AppId, 'Unnamed service principal ' || COALESCE(substr(lower(r.PrincipalId), 1, 8), ''))
            ELSE 'Not in the inventory (deleted or not readable) ' || COALESCE(substr(lower(r.PrincipalId), 1, 8), '') END AS ClientLabel,
       r.PrincipalId AS PrincipalId,
       COALESCE(lower(r.AppId), 'sp:' || lower(r.PrincipalId)) AS AppKey
FROM r;

-- One row per application or service principal that holds anything of high class: the number of high application permissions, high
-- delegated permissions and high directory roles it holds. "High" is the Class of App_Permission and App_DirectoryRole (your mapping, else the default).
-- Only rows with at least one are listed.
DROP VIEW IF EXISTS App_HighPrivilege;
CREATE VIEW App_HighPrivilege AS
WITH h AS MATERIALIZED (
         SELECT ClientServicePrincipalId AS ServicePrincipalId, 1 AS App, 0 AS Del, 0 AS Rol, 0 AS Adm FROM App_Permission WHERE Class = 'High' AND GrantKind = 'Application'
         UNION ALL
         SELECT ClientServicePrincipalId, 0, 1, 0, CASE WHEN ConsentType = 'AllPrincipals' THEN 1 ELSE 0 END FROM App_Permission WHERE Class = 'High' AND GrantKind = 'Delegated'
         UNION ALL
         SELECT ServicePrincipalId, 0, 0, 1, 0 FROM App_DirectoryRole WHERE Class = 'High'),
     t AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS SpKey, SUM(App) AS HighApplicationPermissions, SUM(Del) AS HighDelegatedPermissions, SUM(Rol) AS HighDirectoryRoles, SUM(Adm) AS HighDelegatedAdminConsent
                        FROM h WHERE ServicePrincipalId IS NOT NULL GROUP BY lower(ServicePrincipalId))
SELECT i.ServicePrincipalId, i.ApplicationId, i.AppId, i.DisplayName AS Name, i.Origin,
       t.HighApplicationPermissions, t.HighDelegatedPermissions, t.HighDirectoryRoles,
       t.HighApplicationPermissions + t.HighDelegatedPermissions + t.HighDirectoryRoles AS HighTotal,
       i.AppKey AS AppKey, t.HighDelegatedAdminConsent AS HighDelegatedAdminConsent
FROM t
JOIN App_InventoryBase i ON i.ServicePrincipalId = t.SpKey COLLATE NOCASE;

-- One row per service principal of this tenant or of another tenant (Origin 'This tenant' or 'Other tenant'; Microsoft's own apps and Unknown are not rated here):
-- the highest tier of everything it holds, how many items it holds per tier, and what its worst item lets it do. The tier of each item is in App_Permission
-- (granted permissions) and App_DirectoryRole (directory roles); where it comes from (your file or a name pattern) is their TierSource.
--   Tier           'Tier 0', 'Tier 1', 'Tier 2' (the highest of its items), 'Unresolved' (it holds only permissions whose name is not known), 'None' (it holds nothing).
--   TierRank       0, 1, 2, 3 and 4 for the five above, to sort and compare.
--   Tier0Count, Tier1Count, Tier2Count, UnresolvedCount   items per tier (permissions, delegated ones one per scope and consent, and directory roles).
--   ApplicationTier0/1, DelegatedTier0/1, DirectoryRoleTier0/1   the same for Tier 0 and Tier 1, split by application permission, delegated permission and directory role.
--   WorstItem      the item with the lowest tier, a directory role before an application permission before a delegated one, then by name (for example
--                  'Application permission Mail.ReadWrite on Microsoft Graph'). WorstWhatItAllows is the sentence of your mapping row for it, empty without one.
--                  WorstApplicationItem and WorstApplicationWhatItAllows are the same among the application permissions only.
--   SpKey          the service principal id in lower case (a plain key column for joins).
--   TierLabel      (last column) never NULL: the tier when it holds anything; for 'None' the reason: 'Not rated: holds no permission or role' (its permissions were read: graph-app-role-assignments visited it)
--                  or 'Not rated: permissions not collected' (that visit has not read it, so nothing is known).
DROP VIEW IF EXISTS App_Tier;
CREATE VIEW App_Tier AS
WITH inv AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS SpKey, ServicePrincipalId, ApplicationId, AppId, DisplayName, Origin, AppType, VerifiedPublisher
                          FROM App_InventoryBase WHERE ServicePrincipalId IS NOT NULL AND Origin IN ('This tenant', 'Other tenant')),
     it AS MATERIALIZED (
         SELECT lower(ClientServicePrincipalId) AS SpKey, GrantKind AS Source, Tier,
                CASE GrantKind WHEN 'Application' THEN 'Application permission ' ELSE 'Delegated permission ' END || COALESCE(Permission, '(name not known)') || COALESCE(' on ' || ResourceName, '') AS Item,
                WhatItAllows AS What, TierSource
         FROM App_Permission WHERE ClientServicePrincipalId IS NOT NULL
         UNION ALL
         SELECT lower(ServicePrincipalId), 'Directory role', Tier, 'Directory role ' || COALESCE(RoleName, '(name not known)') || CASE WHEN DirectoryScopeId IS NULL OR DirectoryScopeId = '/' THEN '' ELSE ' at scope ' || DirectoryScopeId END,
                WhatItAllows, TierSource
         FROM App_DirectoryRole WHERE ServicePrincipalId IS NOT NULL),
     agg AS MATERIALIZED (
         SELECT SpKey,
                SUM(CASE WHEN Tier = 'Tier 0' THEN 1 ELSE 0 END) AS T0, SUM(CASE WHEN Tier = 'Tier 1' THEN 1 ELSE 0 END) AS T1,
                SUM(CASE WHEN Tier = 'Tier 2' THEN 1 ELSE 0 END) AS T2, SUM(CASE WHEN Tier NOT IN ('Tier 0', 'Tier 1', 'Tier 2') THEN 1 ELSE 0 END) AS TU,
                SUM(CASE WHEN Tier = 'Tier 0' AND Source = 'Application' THEN 1 ELSE 0 END) AS A0, SUM(CASE WHEN Tier = 'Tier 1' AND Source = 'Application' THEN 1 ELSE 0 END) AS A1,
                SUM(CASE WHEN Tier = 'Tier 0' AND Source = 'Delegated' THEN 1 ELSE 0 END) AS D0, SUM(CASE WHEN Tier = 'Tier 1' AND Source = 'Delegated' THEN 1 ELSE 0 END) AS D1,
                SUM(CASE WHEN Tier = 'Tier 0' AND Source = 'Directory role' THEN 1 ELSE 0 END) AS R0, SUM(CASE WHEN Tier = 'Tier 1' AND Source = 'Directory role' THEN 1 ELSE 0 END) AS R1,
                MIN(CASE Tier WHEN 'Tier 0' THEN '0' WHEN 'Tier 1' THEN '1' WHEN 'Tier 2' THEN '2' ELSE '3' END || CASE Source WHEN 'Directory role' THEN '0' WHEN 'Application' THEN '1' ELSE '2' END
                    || Item || char(31) || COALESCE(What, '') || char(31) || TierSource) AS Worst,
                MIN(CASE WHEN Source = 'Application' THEN CASE Tier WHEN 'Tier 0' THEN '0' WHEN 'Tier 1' THEN '1' WHEN 'Tier 2' THEN '2' ELSE '3' END || '1' || Item || char(31) || COALESCE(What, '') END) AS WorstApp
         FROM it GROUP BY SpKey),
     vis AS MATERIALIZED (SELECT DISTINCT lower(ServicePrincipalId) AS SpKey FROM Entra_AppRoleAssignmentVisit_Current WHERE ServicePrincipalId IS NOT NULL)
SELECT inv.ServicePrincipalId, inv.ApplicationId, inv.AppId, inv.DisplayName AS Name, inv.Origin, inv.AppType, inv.VerifiedPublisher,
       CASE WHEN agg.SpKey IS NULL THEN 'None' WHEN agg.T0 > 0 THEN 'Tier 0' WHEN agg.T1 > 0 THEN 'Tier 1' WHEN agg.T2 > 0 THEN 'Tier 2' ELSE 'Unresolved' END AS Tier,
       CASE WHEN agg.SpKey IS NULL THEN 4 WHEN agg.T0 > 0 THEN 0 WHEN agg.T1 > 0 THEN 1 WHEN agg.T2 > 0 THEN 2 ELSE 3 END AS TierRank,
       COALESCE(agg.T0, 0) AS Tier0Count, COALESCE(agg.T1, 0) AS Tier1Count, COALESCE(agg.T2, 0) AS Tier2Count, COALESCE(agg.TU, 0) AS UnresolvedCount,
       COALESCE(agg.A0, 0) AS ApplicationTier0, COALESCE(agg.A1, 0) AS ApplicationTier1, COALESCE(agg.D0, 0) AS DelegatedTier0, COALESCE(agg.D1, 0) AS DelegatedTier1,
       COALESCE(agg.R0, 0) AS DirectoryRoleTier0, COALESCE(agg.R1, 0) AS DirectoryRoleTier1,
       CASE WHEN agg.Worst IS NULL THEN NULL ELSE substr(agg.Worst, 3, instr(agg.Worst, char(31)) - 3) END AS WorstItem,
       CASE WHEN agg.Worst IS NULL THEN NULL ELSE NULLIF(substr(agg.Worst, instr(agg.Worst, char(31)) + 1, instr(substr(agg.Worst, instr(agg.Worst, char(31)) + 1), char(31)) - 1), '') END AS WorstWhatItAllows,
       CASE WHEN agg.Worst IS NULL THEN NULL ELSE substr(agg.Worst, instr(agg.Worst, char(31)) + instr(substr(agg.Worst, instr(agg.Worst, char(31)) + 1), char(31)) + 1) END AS WorstTierSource,
       CASE WHEN agg.WorstApp IS NULL THEN NULL ELSE substr(agg.WorstApp, 3, instr(agg.WorstApp, char(31)) - 3) END AS WorstApplicationItem,
       CASE WHEN agg.WorstApp IS NULL THEN NULL ELSE NULLIF(substr(agg.WorstApp, instr(agg.WorstApp, char(31)) + 1), '') END AS WorstApplicationWhatItAllows,
       inv.SpKey AS SpKey,
       COALESCE(lower(inv.AppId), 'sp:' || inv.SpKey) AS AppKey,
       CASE WHEN agg.SpKey IS NOT NULL THEN CASE WHEN agg.T0 > 0 THEN 'Tier 0' WHEN agg.T1 > 0 THEN 'Tier 1' WHEN agg.T2 > 0 THEN 'Tier 2' ELSE 'Unresolved' END
            WHEN vis.SpKey IS NULL THEN 'Not rated: permissions not collected'
            ELSE 'Not rated: holds no permission or role' END AS TierLabel
FROM inv LEFT JOIN agg ON agg.SpKey = inv.SpKey LEFT JOIN vis ON vis.SpKey = inv.SpKey;

-- One row per application or service principal with its last sign-in and whether it counts as unused. READS THE OPTIONAL SIGN-IN FEED.
--   LastSignIn   the newest of the five last-activity dates of Entra_AppSignInActivity (any kind of sign-in, delegated or app-only), by AppId.
--                The report is a beta report: a timestamp can include partial sign-ins and is an activity date, not proof of a successful sign-in.
--   Status       'No data'   the feed has no rows at all (the report was not collected, or returned nothing): nobody is called unused then
--                'No service principal' an application registration with no service principal here: it cannot sign in
--                'Active'    last sign-in within the last UnusedDays days (App_Setting, default 90)
--                'Unused'    (UsageStatus says 'Shows no use': the same test, the words of the pack's vocabulary) last sign-in longer ago than that, or none on record and the application is older than that (or its age is not known)
--                'New'       no sign-in on record, but the application was created within that time
--   An application that never appears in the report has no row there: that is "none on record", which is what unused means here.
--   SignInEvidence (last column) says of the sign-in data "app sign-in data as of <its own date>" (App_EvidenceState). When that data is OLD (older than EvidenceOldCadences cadences before the data
--   date of the pack) or not collected, Status is 'No data' like an empty feed: age or absence of evidence never makes an application unused.
DROP VIEW IF EXISTS App_Unused;
CREATE VIEW App_Unused AS
WITH sg AS MATERIALIZED (SELECT lower(AppId) AS AppKey,
                                NULLIF(MAX(COALESCE(LastSignInDateTime, ''), COALESCE(DelegatedClientLastSignIn, ''), COALESCE(DelegatedResourceLastSignIn, ''),
                                           COALESCE(AppAuthClientLastSignIn, ''), COALESCE(AppAuthResourceLastSignIn, '')), '') AS LastSignIn
                         FROM Entra_AppSignInActivity_Current GROUP BY lower(AppId)),
     feed AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE((SELECT State FROM App_EvidenceState WHERE Feed = 'graph-app-signin-activity'), 'Not collected') AS S,
                                  (SELECT Text FROM App_EvidenceState WHERE Feed = 'graph-app-signin-activity') AS T FROM Entra_AppSignInActivity_Current),
     i AS MATERIALIZED (SELECT *, lower(AppId) AS AppKey FROM App_InventoryBase),
     x AS MATERIALIZED (SELECT i.ApplicationId, i.ServicePrincipalId, i.AppId, i.DisplayName, i.Kind, i.Origin, i.AccountEnabled, i.CreatedDateTime, sg.LastSignIn,
                               CASE WHEN sg.LastSignIn IS NULL THEN NULL ELSE CAST(julianday((SELECT DataDateUtc FROM App_DataDate)) - julianday(sg.LastSignIn) AS INTEGER) END AS DaysSinceSignIn,
                               CASE WHEN i.CreatedDateTime IS NULL OR i.CreatedDateTime = '' THEN NULL ELSE CAST(julianday((SELECT DataDateUtc FROM App_DataDate)) - julianday(i.CreatedDateTime) AS INTEGER) END AS AgeDays
                        FROM i LEFT JOIN sg ON sg.AppKey = i.AppKey)
SELECT
    x.ApplicationId, x.ServicePrincipalId, x.AppId, x.DisplayName AS Name, x.Kind, x.Origin, x.AccountEnabled, x.CreatedDateTime, x.LastSignIn, x.DaysSinceSignIn,
    CASE WHEN feed.N = 0 OR feed.S <> 'Current' THEN 'No data'          -- old or missing sign-in data never makes an application "unused": nobody is called unused on data that may have changed since
         WHEN x.ServicePrincipalId IS NULL THEN 'No service principal'
         WHEN x.LastSignIn IS NULL AND x.AgeDays IS NOT NULL AND x.AgeDays <= st.UnusedDays THEN 'New'
         WHEN x.LastSignIn IS NULL THEN 'Unused'
         WHEN x.DaysSinceSignIn > st.UnusedDays THEN 'Unused'
         ELSE 'Active' END AS Status,
    st.UnusedDays AS UnusedDays,
    COALESCE(lower(x.AppId), 'sp:' || lower(x.ServicePrincipalId), 'app:' || lower(x.ApplicationId)) AS AppKey,
    feed.T AS SignInEvidence,
    -- The same two facts in the words of the usage views (a token is issued for an application, it does not sign in): LastTokenIssuedUtc is LastSignIn; DaysSinceTokenIssued is counted to the activity feed's own as-of (the end of its newest complete load), never to
    -- today (LastSignIn and DaysSinceSignIn stay for the dashboards that read them: apps-lookup, apps-unused).
    x.LastSignIn AS LastTokenIssuedUtc,
    CASE WHEN x.LastSignIn IS NULL THEN NULL ELSE CAST(julianday(COALESCE((SELECT MAX(EndedUtc) FROM Load WHERE Feed = 'graph-app-signin-activity' AND Status = 'Complete'), (SELECT DataDateUtc FROM App_DataDate))) - julianday(x.LastSignIn) AS INTEGER) END AS DaysSinceTokenIssued,
    -- UsageStatus: the Status in the words of the pack's vocabulary (Status keeps its values for the dashboards that read them): 'Shows no use' where Status says 'Unused'; the other values are the same. 'Shows no use' means no token issued within the limit by Microsoft's record, a thing to check first, never a certainty.
    CASE WHEN feed.N = 0 THEN 'No data' WHEN x.ServicePrincipalId IS NULL THEN 'No service principal' WHEN x.LastSignIn IS NULL AND x.AgeDays IS NOT NULL AND x.AgeDays <= st.UnusedDays THEN 'New' WHEN x.LastSignIn IS NULL OR x.DaysSinceSignIn > st.UnusedDays THEN 'Shows no use' ELSE 'Active' END AS UsageStatus
FROM x CROSS JOIN feed CROSS JOIN App_Setting st;

-- Ownership in the shape every pack offers the home page (docs\reports.md, "The ownership contract"): one row per application or service principal and the person who owns it.
--   Only people (OwnerType user) get a row. OwnerCount counts the PEOPLE who own the object (docs\reports.md, "What an owner count means"); the applications that own it are counted apart (App_OwnerStatus).
--   IsSoleOwner = 1 when this person is the only owner of any kind (no application owns it too).
--   PersonState  Disabled or Active as the owner call said (AccountEnabled); NULL when it did not. With the permission Application.Read.All alone Graph gives a user
--                owner as an id only, so the state is NULL then (App_OwnerStatus.OwnerStateKnown says so). This report does not read the users feed, so it never says
--                Gone or Guest.
-- Read by Mgg_Ownership. An object the owner visit has not read has no row; App_OwnerStatus says which those are.
DROP VIEW IF EXISTS App_Ownership;
CREATE VIEW App_Ownership AS
WITH o AS MATERIALIZED (
         SELECT 'Application' AS ObjectType, lower(ApplicationId) AS ObjectKey, lower(OwnerId) AS PersonKey, OwnerType, DisplayName, UserPrincipalName, AccountEnabled
         FROM Entra_ApplicationOwner_Current WHERE ApplicationId IS NOT NULL AND OwnerId IS NOT NULL
         UNION ALL
         SELECT 'Service principal', lower(ServicePrincipalId), lower(OwnerId), OwnerType, DisplayName, UserPrincipalName, AccountEnabled
         FROM Entra_ServicePrincipalOwner_Current WHERE ServicePrincipalId IS NOT NULL AND OwnerId IS NOT NULL),
     n AS MATERIALIZED (SELECT ObjectType, ObjectKey, SUM(CASE WHEN lower(OwnerType) = 'user' THEN 1 ELSE 0 END) AS N, SUM(CASE WHEN lower(OwnerType) = 'user' THEN 0 ELSE 1 END) AS Others FROM o GROUP BY ObjectType, ObjectKey),
     nm AS MATERIALIZED (
         SELECT 'Application' AS ObjectType, lower(ApplicationId) AS ObjectKey, DisplayName FROM App_InventoryBase WHERE ApplicationId IS NOT NULL
         UNION ALL
         SELECT 'Service principal', lower(ServicePrincipalId), DisplayName FROM App_InventoryBase WHERE ServicePrincipalId IS NOT NULL)
SELECT 'apps' AS Pack, o.ObjectType AS ObjectType, o.ObjectKey AS ObjectKey, COALESCE(nm.DisplayName, o.ObjectKey) AS ObjectName, o.PersonKey AS PersonKey,
       COALESCE(o.DisplayName, o.UserPrincipalName) AS PersonName,
       CASE WHEN o.AccountEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' WHEN o.AccountEnabled IN (1, '1', 'true', 'True') THEN 'Active' END AS PersonState,
       n.N AS OwnerCount, CASE WHEN n.N = 1 AND n.Others = 0 THEN 1 ELSE 0 END AS IsSoleOwner
FROM o
JOIN n ON n.ObjectType = o.ObjectType AND n.ObjectKey = o.ObjectKey
LEFT JOIN nm ON nm.ObjectType = o.ObjectType AND nm.ObjectKey = o.ObjectKey
WHERE lower(o.OwnerType) = 'user';

-- The rules of App_Action with their effective state: one row per rule. Setup_AppRule (Rule, Enabled, Priority) switches a rule off (Enabled 0, false,
-- no, off) or changes its priority (1 high, 2 medium, 3 low); no row, an empty cell or an unknown value means the default shown here.
--   Kind   'Plain' = one situation of one object; 'Combined' = several situations together (the ones that matter most): an object reported by a combined
--          rule is not also reported by the weaker plain rule it contains (see App_Finding for which).
--   Scope  whose objects the rule looks at: 'This tenant' (applications and service principals of this tenant, the rule of the pack) or 'Other tenant'
--          (THIRDPARTYHIGH only: it is the one rule outside "this tenant only", because a third party that holds Tier 0 or Tier 1 application permissions in
--          your tenant is your decision to make even though the app is not yours).
--   PriorityFromSetup  1 when Setup_AppRule gave a valid priority (SECRETONHIGH is priority 1 for Tier 0 and 2 for Tier 1 until it does).
--   Category (added by the report asks)  a closed list: 'ownership', 'credentials', 'permissions', 'usage', 'publisher', 'hygiene'.
--   DueMeaning  one sentence: what the due or age figure of this rule's findings counts from (the days the finding shows in its Detail, and the days it has been open).
--   DecisionClass  'Fact' (a date or a flag that is simply so: a credential has ended) or 'Check first' (the finding rests on a judgement about use, ownership or access, so a person checks before acting).
--                  Every action built on usage ("token issued") is 'Check first'. App_Rule adds DataState (below) and is the view to read; App_RuleBase is the same without DataState, for the pack's own views.
DROP VIEW IF EXISTS App_RuleBase;
CREATE VIEW App_RuleBase AS
WITH d(Rule, DefaultPriority, Title, Kind, Scope, Category, DueMeaning, DecisionClass) AS (VALUES
         ('CREDEXPIRED',      1, 'Every credential has expired',                                                   'Plain',    'This tenant', 'credentials', 'Counts from the day the newest credential ended; days open count from the load that first saw the finding.', 'Fact'),
         ('CREDEXPIRING',     2, 'A credential ends within the expiry window (default 30 days)',                                               'Plain',    'This tenant', 'credentials', 'Counts down to the end date of the first credential that ends; days open count from the load that first saw the finding.', 'Fact'),
         ('NOOWNER',          2, 'Application without an owner',                                                   'Plain',    'This tenant', 'ownership', 'Counts from the load that first saw the application with no owner entry; the owner list has no date of its own.', 'Check first'),
         ('OWNERSDISABLED',   2, 'Every owner is a disabled account',                                              'Plain',    'This tenant', 'ownership', 'Counts from the load that first saw every owner disabled; the date an account was disabled is not collected.', 'Check first'),
         ('HIGHPRIV',         2, 'Holds Tier 0 or Tier 1 permissions or roles',                                    'Plain',    'This tenant', 'permissions', 'Counts from the load that first saw the permission or role; the day it was granted is not in the finding.', 'Check first'),
         ('LONGLIVED',        3, 'Credential with a very long life',                                               'Plain',    'This tenant', 'credentials', 'Counts from the load that first saw the finding; the lifetime in days is in the Detail.', 'Fact'),
         ('UNUSED',           3, 'No token issued for a long time',                                                'Plain',    'This tenant', 'usage', 'Counts from the load that first saw the finding; the days since the last token issued are in the Detail, according to Microsoft''s record.', 'Check first'),
         ('CREDNOEND',        2, 'Credential with no end date, or an end far in the future',                       'Plain',    'This tenant', 'credentials', 'Counts from the load that first saw the finding; a credential with no end date has nothing to count down to.', 'Fact'),
         ('CREDEXPIREDTIDY',  3, 'Expired credentials remain next to a valid one',                                 'Plain',    'This tenant', 'hygiene', 'Counts from the load that first saw the expired credential next to a valid one.', 'Fact'),
         ('SECRETONHIGH',     2, 'A Tier 0 or Tier 1 app authenticates with a secret, not a certificate',               'Combined', 'This tenant', 'credentials', 'Counts from the load that first saw a valid secret on an app with Tier 0 or Tier 1 access.', 'Check first'),
         ('HIGHNOOWNER',      1, 'Tier 0 or Tier 1 and nobody owns it',                                            'Combined', 'This tenant', 'ownership', 'Counts from the load that first saw Tier 0 or Tier 1 access with no active owner.', 'Check first'),
         ('HIGHUNUSED',       1, 'Tier 0 or Tier 1 and shows no use',                           'Combined', 'This tenant', 'usage', 'Counts from the load that first saw Tier 0 or Tier 1 access with no token issued within the limit, according to Microsoft''s record.', 'Check first'),
         ('UNUSEDLIVECRED',   2, 'Shows no use, yet it still has a valid credential',           'Combined', 'This tenant', 'usage', 'Counts from the load that first saw a valid credential on an app with no token issued within the limit, according to Microsoft''s record.', 'Check first'),
         ('SOLEOWNERHIGH',    2, 'Tier 0 or Tier 1 with a single owner',                                           'Combined', 'This tenant', 'ownership', 'Counts from the load that first saw a single owner on an app with Tier 0 or Tier 1 access.', 'Check first'),
         ('THIRDPARTYHIGH',   1, 'An app of another tenant holds Tier 0 or Tier 1 application permissions',        'Combined', 'Other tenant', 'publisher', 'Counts from the load that first saw the third-party app holding Tier 0 or Tier 1 application permissions.', 'Check first'),
         ('GRANTNOTREQUESTED', 3, 'A permission is granted that the registration no longer requests',             'Combined', 'This tenant', 'permissions', 'Counts from the load that first saw a grant the registration no longer requests.', 'Check first'),
         ('UNKNOWNCLIENT',    3, 'A permission or directory role is held by a principal that is not in the inventory', 'Plain',  'This tenant', 'hygiene', 'Counts from the load that first saw the grant or role held by a principal that is not in the inventory.', 'Check first'),
         ('CREDONSP',       2, 'A credential is held on the service principal, not on the registration',       'Plain',    'Any tenant', 'credentials', 'Counts from the load that first saw the credential on the service principal.', 'Check first'),
         ('NOSPLOCK',       3, 'A multi-tenant application does not lock the credentials of its service principals', 'Plain', 'This tenant', 'hygiene', 'Counts from the load that first saw the lock off on a multi-tenant application.', 'Fact'),
         ('WIDEOWNERSHIP',    2, 'Too many people can change this application',                                    'Plain',    'This tenant', 'ownership', 'Counts from the load that first saw more people able to change the object than the limit; the people are counted at that load.', 'Check first'),
         ('NOBUSINESSOWNER',  3, 'No business owner recorded',                                                     'Plain',    'This tenant', 'hygiene', 'Counts from the load that first saw no business owner recorded in the notes of the object; the notes have no date of their own.', 'Check first'),
         ('BUSINESSOWNERGONE', 2, 'The business owner is no longer in the directory or is disabled',               'Plain',    'This tenant', 'ownership', 'Counts from the load that first saw a business owner named in the notes who is not found or is disabled.', 'Check first'),
         ('DISABLEDSPGRANTS', 3, 'A disabled service principal still holds permissions',                       'Plain',    'Any tenant', 'hygiene', 'Counts from the load that first saw the disabled service principal holding application permissions or grants for everyone.', 'Fact'),
         ('NOTIFYGONE',       2, 'No contact is set to be told when a signing certificate is about to end',          'Plain',    'Any tenant', 'credentials', 'Counts from the load that first saw the signing certificate ending within the window with no notification address that is read.', 'Fact')),
     s AS (SELECT upper(trim(Rule)) AS R, MIN(lower(trim(COALESCE(Enabled, '')))) AS En, MIN(trim(COALESCE(Priority, ''))) AS Pr
           FROM Setup_AppRule WHERE Rule IS NOT NULL AND trim(Rule) <> '' GROUP BY upper(trim(Rule))),
     nb AS (SELECT NoBusinessOwnerMode AS M FROM App_Setting)
SELECT d.Rule, d.Title, d.DefaultPriority,
       CASE WHEN s.En IN ('0', 'false', 'no', 'off', 'n') THEN 0
            WHEN s.En IN ('1', 'true', 'yes', 'on', 'y', 'observe') THEN 1
            WHEN d.Rule = 'NOBUSINESSOWNER' AND (SELECT M FROM nb) = 'off' THEN 0 WHEN d.Rule = 'NOSPLOCK' THEN 0 ELSE 1 END AS Enabled,
       CASE WHEN s.Pr IN ('1', '2', '3') THEN CAST(s.Pr AS INTEGER) ELSE d.DefaultPriority END AS Priority,
       CASE WHEN s.R IS NULL THEN 0 ELSE 1 END AS HasSetupRow,
       d.Kind, d.Scope,
       CASE WHEN s.Pr IN ('1', '2', '3') THEN 1 ELSE 0 END AS PriorityFromSetup,
       CASE WHEN s.En IN ('0', 'false', 'no', 'off', 'n') THEN 'Off' WHEN s.En = 'observe' THEN 'Observe' WHEN s.En IN ('1', 'true', 'yes', 'on', 'y') THEN 'On'
            WHEN d.Rule = 'NOBUSINESSOWNER' THEN CASE (SELECT M FROM nb) WHEN 'on' THEN 'On' WHEN 'observe' THEN 'Observe' ELSE 'Off' END WHEN d.Rule = 'NOSPLOCK' THEN 'Off'
            ELSE 'On' END AS Mode,      -- Mode: On, Observe or Off. NOBUSINESSOWNER follows the setting NoBusinessOwnerMode (default off) until Setup_AppRule has a row for it.
       d.Category, d.DueMeaning, d.DecisionClass,
       CASE d.Scope WHEN 'This tenant' THEN 'This tenant' WHEN 'Other tenant' THEN 'Another tenant' ELSE 'Any origin' END AS AppliesToOrigin
FROM d LEFT JOIN s ON s.R = d.Rule;

-- App_RuleBase with DataState (the last column): can the rule be judged on the data collected? 'Collected', 'Partly' or 'Not collected', from App_Coverage through App_CoverageRule: the inputs the rule
-- needs beyond the application and service principal lists (those two alone for a rule that needs nothing more). All of them Collected is 'Collected'; none Collected is 'Not collected'; else 'Partly'.
DROP VIEW IF EXISTS App_DataState;
CREATE VIEW App_DataState AS
-- App_Coverage is read ONCE (SQLite 3.54.1 expands a view again at every mention): the rules and the measures are one list of (subject, name, input) joined to it, then grouped; a measure has one input, so its group is its input's state.
WITH cr AS MATERIALIZED (SELECT Rule, Input, CASE WHEN Ord >= 3 THEN 1 ELSE 0 END AS Spec FROM App_CoverageRule),
     ms(M, Input) AS (VALUES ('NoActiveOwner', 'Owners of applications'), ('UnusedWithOwner', 'Token activity'), ('UnusedNoOwner', 'Token activity'), ('NoAppOnlyToken30', 'Token activity'),
                             ('NoAppOnlyToken90', 'Token activity'), ('CredentialExpired', 'Applications'), ('CredentialEnding30', 'Applications'), ('ExpiredButUsed', 'Token activity')),
     lst AS (SELECT 'Rule' AS Subject, m.Rule AS Name, m.Input AS Input, m.Spec AS Spec FROM cr m WHERE m.Spec = 1 OR NOT EXISTS (SELECT 1 FROM cr x WHERE x.Rule = m.Rule AND x.Spec = 1)
             UNION ALL SELECT 'Measure', ms.M, ms.Input, 0 FROM ms)
SELECT lst.Subject AS Subject, lst.Name AS Name,
       CASE WHEN lst.Subject = 'Measure' THEN MAX(cv.State)
            WHEN SUM(CASE WHEN cv.State = 'Collected' THEN 1 ELSE 0 END) = COUNT(*) THEN 'Collected'
            WHEN SUM(CASE WHEN cv.State = 'Collected' THEN 1 ELSE 0 END) = 0 AND SUM(CASE WHEN cv.State = 'Partly' THEN 1 ELSE 0 END) = 0 THEN 'Not collected' ELSE 'Partly' END AS DataState
FROM lst JOIN (SELECT Input, State FROM App_Coverage) cv ON cv.Input = lst.Input
GROUP BY lst.Subject, lst.Name, lst.Spec
ORDER BY CASE lst.Subject WHEN 'Rule' THEN 0 ELSE 1 END, lst.Name;

-- App_RuleBase with DataState (the last column): can the rule be judged on the data collected? 'Collected', 'Partly' or 'Not collected', from App_DataState (which reads App_Coverage through App_CoverageRule): the inputs the rule needs beyond
-- the application and service principal lists (those two alone for a rule that needs nothing more). All of them Collected is 'Collected'; none Collected or Partly is 'Not collected'; else 'Partly'. App_DataState also gives the same for the measures of App_Control.
DROP VIEW IF EXISTS App_Rule;
CREATE VIEW App_Rule AS
-- StateName (last column): the state of the rule in words: 'Switched off' (Mode Off), 'Not collected' (the data it needs was not collected), 'Needs setup', 'Partly collected', 'Observing only (no action is made)' (Mode Observe), else 'On'. The first one that holds wins.
SELECT y.*, CASE WHEN y.Mode = 'Off' THEN 'Switched off' WHEN y.DataState = 'Not collected' THEN 'Not collected' WHEN y.DataState = 'Needs setup' THEN 'Needs setup' WHEN y.DataState = 'Partly' THEN 'Partly collected' WHEN y.Mode = 'Observe' THEN 'Observing only (no action is made)' ELSE 'On' END AS StateName FROM (
SELECT b.*, CASE WHEN b.Rule IN ('NOBUSINESSOWNER', 'BUSINESSOWNERGONE') AND NOT EXISTS (SELECT 1 FROM App_NotesRule WHERE ValueKind NOT IN ('Reference', 'Text')) THEN 'Needs setup' ELSE COALESCE(ds.DataState, 'Collected') END AS DataState
FROM App_RuleBase b LEFT JOIN App_DataState ds ON ds.Subject = 'Rule' AND ds.Name = b.Rule) y;


-- Every finding of the pack, accepted ones included: the eight contract columns of App_Action plus AppId, Accepted (1 = listed in Setup_AppExpected, or accepted by an active exception of Setup_Exception),
-- Reason, DecidedBy and DecidedOn (of the expected-list row, empty when not accepted). App_Action is this view without the accepted rows, App_Accepted the accepted rows.
-- Reads App_Tier and the other views; kept as a table (kept.txt) because it joins all of them.
-- One finding per object and rule; ObjectKey is the object id in lower case: the application id for an application, the service principal id for a service principal.
-- Plain rules (the objects are applications and service principals of this tenant, Origin 'This tenant'):
--   CREDEXPIRED    the object has credentials and every one has expired (App_Credential.Expired). One expired and one valid is not this rule (see CREDEXPIREDTIDY).
--   DISABLEDSPGRANTS (item 21)  a service principal that is disabled still holds application permissions or delegated grants for everyone: clean-up, the grants take effect again if it is enabled (decision class Fact).
--   NOTIFYGONE (item 22)  a signing certificate ends within ExpiryWindowDays and every notification address of the application is a disabled account or not found in the directory (App_NotifyApp).
--   CREDEXPIRING   a credential ends within App_Setting.ExpiryWindowDays, default 30 (App_Credential.ExpiresInWindow).
--   LONGLIVED      a credential lives longer than LongLivedDays (App_Setting, default 365).
--   CREDNOEND      a credential has no end date, or ends more than FarFutureYears (App_Setting, default 10) from now (App_Credential.NoEndOrFarFuture). Replaces LONGLIVED on the object.
--   CREDEXPIREDTIDY  expired credentials remain next to a valid one (App_Credential.OtherValidCredential): tidy-up, not an outage.
--   NOOWNER, OWNERSDISABLED  an application whose owner status is No owner, or All owners disabled (App_OwnerStatus; only applications, as App_Counter counts them).
--                  Not claimed for an application the owner visit has not read.
--   HIGHPRIV       the service principal holds Tier 0 or Tier 1 items (App_Tier; the tiers come from your file Setup_PermissionClass, else a name pattern: App_Permission).
--                  Detail gives the tier, the worst item and what it allows when your file says.
--   UNUSED         the service principal has no sign-in within UnusedDays (App_Unused; says nothing while the optional sign-in feed has no data).
-- Combined rules (one finding on the service principal, or on the application when it has none; they are the ones that matter):
--   SECRETONHIGH   Tier 0 or Tier 1 and it has a valid secret (of the application or of its service principal). Priority 1 for Tier 0, 2 for Tier 1, unless Setup_AppRule sets it.
--   HIGHNOOWNER    Tier 0 or Tier 1, and the owner status is No owner or All owners disabled (not claimed while the owner visit has not read it).
--   HIGHUNUSED     Tier 0 or Tier 1 and App_Unused says Unused (never while the sign-in feed has no data). Detail says how many valid credentials it still has.
--   UNUSEDLIVECRED Unused and it still has a valid credential (priority 2).
--   SOLEOWNERHIGH  Tier 0 or Tier 1 with exactly one owner (a person or a service principal; owner state known to be active or not known).
--   THIRDPARTYHIGH a service principal of ANOTHER tenant (Origin 'Other tenant', the one rule that looks at them) holds Tier 0 or Tier 1 application permissions;
--                  Detail says whether Microsoft has verified its publisher.
--   GRANTNOTREQUESTED  (priority 3) a permission is granted to the service principal that the application registration no longer asks for. Application permissions;
--                  delegated ones too when App_Setting.GrantNotRequestedDelegated is 'admin' (consented for everyone) or 'all' (default 'none'). Only compared where the resource's
--                  permission names are known, and only for applications registered in this tenant.
-- Suppression, so one situation is reported once: an object reported by an enabled combined rule is not also reported by the weaker rule it contains:
--   HIGHNOOWNER replaces NOOWNER, OWNERSDISABLED, HIGHPRIV;  HIGHUNUSED replaces HIGHPRIV, UNUSED, UNUSEDLIVECRED;  UNUSEDLIVECRED replaces UNUSED;
--   SOLEOWNERHIGH replaces HIGHPRIV;  CREDNOEND replaces LONGLIVED.  A rule switched off in Setup_AppRule replaces nothing. An accepted finding (Setup_AppExpected)
--   still replaces the weaker ones: the situation is known, only its listing is dropped.
-- Expected list: a row of Setup_AppExpected (AppId or ObjectId, Rule or '*', Reason, DecidedBy, DecidedOn) matches a finding when its AppId is the application id of the
-- finding's object, or its ObjectId is the object id of the application or of the service principal; the Rule is the finding's rule or '*' (every rule).
DROP VIEW IF EXISTS App_Finding;
CREATE VIEW App_Finding AS
WITH r AS MATERIALIZED (SELECT Rule, Priority, PriorityFromSetup FROM App_RuleBase WHERE Enabled = 1 AND Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'apps' AND State = 'Not collected')),
     st AS MATERIALIZED (SELECT * FROM App_Setting),
     crd AS MATERIALIZED (SELECT * FROM App_Credential),
     apm AS MATERIALIZED (SELECT * FROM App_Permission),
     inv AS MATERIALIZED (SELECT lower(ApplicationId) AS AppObjKey, lower(ServicePrincipalId) AS SpKey, lower(AppId) AS AppKey, DisplayName, Origin, VerifiedPublisher, AppKey AS InvKey, IsMultiTenant, LockState, AccountEnabled
                          FROM App_InventoryBase),
     dg AS MATERIALIZED (SELECT lower(p.ClientServicePrincipalId) AS K, MIN(p.ClientName) AS Name, SUM(CASE WHEN p.GrantKind = 'Application' THEN 1 ELSE 0 END) AS A, SUM(CASE WHEN p.GrantKind = 'Delegated' THEN 1 ELSE 0 END) AS D
                         FROM apm p WHERE p.ClientServicePrincipalId IS NOT NULL AND (p.GrantKind = 'Application' OR (p.GrantKind = 'Delegated' AND p.ConsentType = 'AllPrincipals'))
                           AND lower(p.ClientServicePrincipalId) IN (SELECT SpKey FROM inv WHERE AccountEnabled = 0) GROUP BY lower(p.ClientServicePrincipalId)),
     nfa AS MATERIALIZED (SELECT ServicePrincipalId, Name, Addresses, SigningEndingInWindow, NotifyState FROM App_NotifyApp WHERE SigningEndingInWindow > 0 AND NotifyState = 'Every address is disabled or not found'),
     oe AS MATERIALIZED (SELECT ObjectType, ObjectKey, AppKey, EffectiveOwners, EffectiveState, EffectiveStateReason, TopViaLabel, TopViaType, TopViaStartKind, TopViaRole FROM App_OwnerEffective),
     bo AS MATERIALIZED (SELECT AppKey, Origin, NoBusinessOwner, BusinessOwnerGone FROM App_BusinessOwner),
     ak AS MATERIALIZED (SELECT K, MIN(Grp) AS Grp, MIN(AppKey) AS AppKey, MIN(OtherKey) AS OtherKey
                         FROM (SELECT AppObjKey AS K, COALESCE(SpKey, AppObjKey) AS Grp, AppKey, SpKey AS OtherKey FROM inv WHERE AppObjKey IS NOT NULL
                               UNION ALL SELECT SpKey, SpKey, AppKey, AppObjKey FROM inv WHERE SpKey IS NOT NULL) GROUP BY K),
     cr AS MATERIALIZED (
         SELECT HolderKind, lower(HolderId) AS K, MIN(Name) AS Name, COUNT(*) AS Creds, SUM(Expired) AS Expired, SUM(ExpiresInWindow) AS Soon,
                MIN(CASE WHEN ExpiresInWindow = 1 THEN DaysToExpiry END) AS NextDays, SUM(CASE WHEN ExpiresInWindow = 1 AND CredentialKind LIKE 'SAML signing%' THEN 1 ELSE 0 END) AS SoonSaml, SUM(LongLived) AS LongLived, MAX(LifetimeDays) AS MaxLife,
                SUM(NoEndOrFarFuture) AS NoEnd, SUM(CASE WHEN Expired = 1 AND OtherValidCredential = 1 THEN 1 ELSE 0 END) AS Tidy
         FROM crd WHERE Origin = 'This tenant' AND HolderId IS NOT NULL GROUP BY HolderKind, lower(HolderId)),
     vc AS MATERIALIZED (
         SELECT lower(ServicePrincipalId) AS SpKey,
                SUM(CASE WHEN CredentialType = 'Secret' AND Expired = 0 THEN 1 ELSE 0 END) AS ValidSecrets,
                SUM(CASE WHEN CredentialType <> 'Secret' AND Expired = 0 THEN 1 ELSE 0 END) AS ValidCerts,
                SUM(CASE WHEN Expired = 0 THEN 1 ELSE 0 END) AS ValidAny,
                SUM(CASE WHEN CredentialOnServicePrincipal = 1 AND CredentialAllowsSignIn = 1 AND Expired = 0 AND CredentialType = 'Secret' THEN 1 ELSE 0 END) AS SpSec,
                SUM(CASE WHEN CredentialOnServicePrincipal = 1 AND CredentialAllowsSignIn = 1 AND Expired = 0 AND CredentialType <> 'Secret' THEN 1 ELSE 0 END) AS SpCert,
                MIN(HomeTenantKind) AS Home, MIN(Name) AS Nm
         FROM crd WHERE ServicePrincipalId IS NOT NULL GROUP BY lower(ServicePrincipalId)),
     hi AS MATERIALIZED (SELECT * FROM App_Tier WHERE TierRank <= 1),
     os AS MATERIALIZED (SELECT lower(ObjectId) AS K, OwnerStatus, Owners FROM App_OwnerStatus),
     un AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS SpKey, Status, DaysSinceSignIn FROM App_Unused WHERE ServicePrincipalId IS NOT NULL),
     rq AS MATERIALIZED (SELECT DISTINCT lower(AppId) || '|' || lower(ResourceAppId) || '|' || PermissionType || '|' || CASE WHEN PermissionType = 'Role' THEN lower(PermissionId) ELSE lower(Permission) END AS K
                         FROM App_PermissionRequested WHERE ResourceAppId IS NOT NULL AND (PermissionType = 'Role' OR Permission IS NOT NULL)),
     reg AS MATERIALIZED (SELECT DISTINCT AppKey FROM inv WHERE AppObjKey IS NOT NULL),
     -- the inventory once per kind of object, with the key of that kind: WIDEOWNERSHIP joins an owned object to it by equality (an OR between the two keys would read the whole inventory for every object: slow on a large store)
     ik AS MATERIALIZED (SELECT 'Application' AS OT, AppObjKey AS K, Origin, DisplayName FROM inv WHERE AppObjKey IS NOT NULL UNION ALL SELECT 'Service principal', SpKey, Origin, DisplayName FROM inv WHERE SpKey IS NOT NULL),
     gp AS MATERIALIZED (
         SELECT lower(p.ClientServicePrincipalId) AS SpKey, lower(p.ClientAppId) AS CApp, p.ClientName AS Name, p.Permission AS Permission, p.ResourceName AS ResourceName,
                lower(p.ClientAppId) || '|' || lower(p.ResourceAppId) || '|' || p.PermissionType || '|' || CASE WHEN p.PermissionType = 'Role' THEN lower(p.PermissionId) ELSE lower(p.Permission) END AS K,
                p.PermissionType || '|' || p.ResourceAppId || '|' || p.Permission AS Uniq
         FROM apm p CROSS JOIN st
         WHERE p.ClientOrigin = 'This tenant' AND p.ResourceAppId IS NOT NULL AND p.Permission IS NOT NULL AND p.ClientServicePrincipalId IS NOT NULL
           AND (p.GrantKind = 'Application' OR st.GrantNotRequestedDelegated = 'all' OR (st.GrantNotRequestedDelegated = 'admin' AND p.ConsentType = 'AllPrincipals'))
           AND (p.GrantKind = 'Application' OR p.PermissionId IS NOT NULL)),
     gn AS MATERIALIZED (
         SELECT gp.SpKey AS SpKey, MIN(gp.Name) AS Name, COUNT(DISTINCT gp.Uniq) AS N, MIN(gp.Permission || ' on ' || COALESCE(gp.ResourceName, '(unknown resource)')) AS Example
         FROM gp
         JOIN reg ON reg.AppKey = gp.CApp
         LEFT JOIN rq ON rq.K = gp.K
         WHERE rq.K IS NULL
         GROUP BY gp.SpKey),
     uc AS MATERIALIZED (SELECT lower(Cid) AS K, MIN(Label) AS Label, SUM(P) AS Perms, SUM(R) AS Roles, MIN(Ex) AS Example FROM (
                         SELECT ClientServicePrincipalId AS Cid, ClientLabel AS Label, 1 AS P, 0 AS R, COALESCE(Permission, '(name not known)') || COALESCE(' on ' || ResourceName, '') AS Ex FROM apm WHERE ClientKnown = 0 AND ClientServicePrincipalId IS NOT NULL
                         UNION ALL SELECT PrincipalId, ClientLabel, 0, 1, 'directory role ' || COALESCE(RoleName, '(name not known)') FROM App_DirectoryRole WHERE ClientKnown = 0 AND PrincipalId IS NOT NULL) GROUP BY lower(Cid)),
     subj AS MATERIALIZED (
         SELECT hi.SpKey, hi.ServicePrincipalId, hi.Name, hi.Origin, hi.Tier, hi.TierRank, hi.Tier0Count, hi.Tier1Count, hi.WorstItem, hi.WorstWhatItAllows,
                COALESCE(oa.OwnerStatus, osp.OwnerStatus) AS OwnerStatus, COALESCE(oa.Owners, osp.Owners) AS Owners
         FROM hi
         LEFT JOIN inv ON inv.SpKey = hi.SpKey
         LEFT JOIN os oa ON oa.K = inv.AppObjKey
         LEFT JOIN os osp ON osp.K = hi.SpKey
         WHERE hi.Origin = 'This tenant'),
     x AS MATERIALIZED (
         SELECT 'CREDEXPIRED' AS Rule, HolderKind AS OT, K, Name, Creds || ' credential' || CASE WHEN Creds = 1 THEN '' ELSE 's' END || ', every one has expired' AS Detail,
                'Check first whether the application is still used (tokens issued to it, its owner, the permissions it holds); add a new secret or certificate if it is, and retire the application only when the owner confirms it is not needed.' AS WhatToDo, NULL AS Hint
         FROM cr WHERE Creds > 0 AND Expired = Creds
         UNION ALL SELECT 'CREDEXPIRING', HolderKind, K, Name, Soon || ' credential' || CASE WHEN Soon = 1 THEN '' ELSE 's' END || ' end within ' || (SELECT ExpiryWindowDays FROM st) || ' days, the first in ' || NextDays || ' day' || CASE WHEN NextDays = 1 THEN '' ELSE 's' END || CASE WHEN SoonSaml > 0 THEN ' (' || SoonSaml || ' of them SAML signing: the certificate with which the application signs its assertions, not a way to authenticate as it)' ELSE '' END, 'Renew the credential before it ends, and tell whoever uses it.', NULL FROM cr WHERE Soon > 0
         UNION ALL SELECT 'LONGLIVED', HolderKind, K, Name, LongLived || ' credential' || CASE WHEN LongLived = 1 THEN '' ELSE 's' END || ' live longer than the limit, the longest ' || MaxLife || ' days', 'Replace it with a credential that has a shorter life.', NULL FROM cr WHERE LongLived > 0
         UNION ALL SELECT 'CREDNOEND', HolderKind, K, Name, NoEnd || ' credential' || CASE WHEN NoEnd = 1 THEN '' ELSE 's' END || ' have no end date or end more than ' || (SELECT FarFutureYears FROM st) || ' years from now', 'Replace it with a credential that ends within a few years, and keep it on a renewal calendar.', NULL FROM cr WHERE NoEnd > 0
         UNION ALL SELECT 'CREDEXPIREDTIDY', HolderKind, K, Name, Tidy || ' expired credential' || CASE WHEN Tidy = 1 THEN '' ELSE 's' END || ' remain next to a valid one', 'Check that the working credential is the one in use (the application still gets tokens), then delete the expired credentials: the application has a valid one, so this is tidy-up.', NULL FROM cr WHERE Tidy > 0
         UNION ALL SELECT CASE o.OwnerStatus WHEN 'No owner' THEN 'NOOWNER' ELSE 'OWNERSDISABLED' END, 'Application', lower(o.ApplicationId), o.Name,
                CASE o.OwnerStatus WHEN 'No owner' THEN 'the application has no owner' ELSE 'every owner is a disabled account' END,
                'Name a current person as the owner of the application. Check first whether it is used (tokens issued to it, permissions held) before anyone retires it.', NULL
         FROM App_OwnerStatus o WHERE o.HolderKind = 'Application' AND o.Origin = 'This tenant' AND o.OwnerStatus IN ('No owner', 'All owners disabled')
         UNION ALL SELECT 'HIGHPRIV', 'Service principal', s.SpKey, s.Name,
                s.Tier || ': ' || s.WorstItem || COALESCE(' (' || s.WorstWhatItAllows || ')', '') || '; ' || s.Tier0Count || ' Tier 0 and ' || s.Tier1Count || ' Tier 1 item' || CASE WHEN s.Tier1Count = 1 THEN '' ELSE 's' END || ' in all',
                'Check that the application needs this much access, and remove what it does not need.', NULL
         FROM subj s
         UNION ALL SELECT 'UNUSED', 'Service principal', lower(u.ServicePrincipalId), u.Name,
                CASE WHEN u.DaysSinceSignIn IS NULL THEN 'no token issued on record' ELSE 'last token issued ' || u.DaysSinceSignIn || ' days ago' END,
                'Ask the owner whether the application is still needed, and disable or delete it if not.', NULL
         FROM App_Unused u WHERE u.Origin = 'This tenant' AND u.ServicePrincipalId IS NOT NULL AND u.Status = 'Unused'
         UNION ALL SELECT 'SECRETONHIGH', 'Service principal', s.SpKey, s.Name,
                s.Tier || ' (' || s.WorstItem || ') and it authenticates with ' || vc.ValidSecrets || ' valid secret' || CASE WHEN vc.ValidSecrets = 1 THEN '' ELSE 's' END || CASE WHEN vc.ValidCerts > 0 THEN ' next to ' || vc.ValidCerts || ' certificate' || CASE WHEN vc.ValidCerts = 1 THEN '' ELSE 's' END ELSE ', no certificate' END,
                'Replace the secret with a certificate (or a managed identity) and check that the application gets its tokens with it, then delete the secret.', s.Tier
         FROM subj s JOIN vc ON vc.SpKey = s.SpKey WHERE vc.ValidSecrets > 0
         UNION ALL SELECT 'HIGHNOOWNER', 'Service principal', s.SpKey, s.Name,
                s.Tier || ' (' || s.WorstItem || ') and ' || CASE s.OwnerStatus WHEN 'No owner' THEN 'it has no owner' ELSE 'every owner is a disabled account' END,
                'Name a current person as the owner today, then check that the access is needed; if nobody can say, disable the application (it can be enabled again) and watch for who complains before deciding to delete it.', NULL
         FROM subj s WHERE s.OwnerStatus IN ('No owner', 'All owners disabled')
         UNION ALL SELECT 'HIGHUNUSED', 'Service principal', s.SpKey, s.Name,
                s.Tier || ' (' || s.WorstItem || ') and ' || CASE WHEN u.DaysSinceSignIn IS NULL THEN 'no token issued on record' ELSE 'no token issued for ' || u.DaysSinceSignIn || ' days' END
                    || '; ' || CASE WHEN COALESCE(vc.ValidAny, 0) = 1 THEN '1 valid credential remains' ELSE COALESCE(vc.ValidAny, 0) || ' valid credentials remain' END,
                'Check first with the owner whether the application is still needed (no token has been issued to it for the days stated); if not, disable it, and remove its access and delete its credentials only after a quiet period.', NULL
         FROM subj s JOIN un u ON u.SpKey = s.SpKey LEFT JOIN vc ON vc.SpKey = s.SpKey WHERE u.Status = 'Unused'
         UNION ALL SELECT 'UNUSEDLIVECRED', 'Service principal', lower(u.ServicePrincipalId), u.Name,
                CASE WHEN u.DaysSinceSignIn IS NULL THEN 'no token issued on record' ELSE 'last token issued ' || u.DaysSinceSignIn || ' days ago' END || ', and it has ' || vc.ValidAny || ' valid credential' || CASE WHEN vc.ValidAny = 1 THEN '' ELSE 's' END,
                'Check with the owner that the application shows no use (the last token issued is stated), then disable the application or delete its credentials, so that nothing can authenticate as it.', NULL
         FROM App_Unused u JOIN vc ON vc.SpKey = lower(u.ServicePrincipalId) WHERE u.Origin = 'This tenant' AND u.ServicePrincipalId IS NOT NULL AND u.Status = 'Unused' AND vc.ValidAny > 0
         UNION ALL SELECT 'SOLEOWNERHIGH', 'Service principal', s.SpKey, s.Name,
                s.Tier || ' (' || s.WorstItem || ') and one owner only',
                'Name a second owner, so that the access is not lost when one person leaves.', NULL
         FROM subj s WHERE s.OwnerStatus = 'Has owner' AND s.Owners = 1
         UNION ALL SELECT 'THIRDPARTYHIGH', 'Service principal', t.SpKey, t.Name,
                'an app of another tenant holds ' || t.ApplicationTier0 || ' Tier 0 and ' || t.ApplicationTier1 || ' Tier 1 application permission' || CASE WHEN t.ApplicationTier1 = 1 THEN '' ELSE 's' END || ', the worst ' || t.WorstApplicationItem
                    || COALESCE(' (' || t.WorstApplicationWhatItAllows || ')', '') || '; ' || CASE WHEN t.VerifiedPublisher IS NULL OR t.VerifiedPublisher = '' THEN 'its publisher is not verified' ELSE 'its publisher is verified: ' || t.VerifiedPublisher END,
                'Check with the business owner that this vendor needs it; remove the permission or the enterprise app if not.', NULL
         FROM App_Tier t WHERE t.Origin = 'Other tenant' AND t.ApplicationTier0 + t.ApplicationTier1 > 0
         UNION ALL SELECT 'GRANTNOTREQUESTED', 'Service principal', gn.SpKey, gn.Name,
                gn.N || ' granted permission' || CASE WHEN gn.N = 1 THEN '' ELSE 's' END || ' are no longer requested by the application registration, for example ' || gn.Example,
                'Check first that the application no longer needs each grant (App_PermissionRequested says what it asks for now; a grant it does not ask for can still end up in a token it is issued), then remove the grants it does not.', NULL
         FROM gn
         UNION ALL SELECT 'UNKNOWNCLIENT', 'Service principal', uc.K, uc.Label,
                uc.Perms || ' permission' || CASE WHEN uc.Perms = 1 THEN '' ELSE 's' END || ' and ' || uc.Roles || ' directory role' || CASE WHEN uc.Roles = 1 THEN '' ELSE 's' END || ' are held by a principal that is not in the inventory (deleted since, or not readable), for example ' || uc.Example,
                'It may be a leftover grant of a deleted application: review it and remove the permission or the role assignment if nobody needs it.', NULL
         FROM uc
         UNION ALL SELECT 'CREDONSP', 'Service principal', cs.K, cs.Name,
                CASE cs.Home WHEN 'This tenant' THEN 'a service principal of an application of this tenant' WHEN 'Microsoft' THEN 'a service principal of a Microsoft application' WHEN 'Another tenant' THEN 'a service principal of an application of another tenant' ELSE 'a service principal' END
                    || ' holds ' || CASE WHEN cs.Sec > 0 THEN cs.Sec || ' secret' || CASE WHEN cs.Sec = 1 THEN '' ELSE 's' END ELSE '' END || CASE WHEN cs.Sec > 0 AND cs.Cert > 0 THEN ' and ' ELSE '' END
                    || CASE WHEN cs.Cert > 0 THEN cs.Cert || ' certificate' || CASE WHEN cs.Cert = 1 THEN '' ELSE 's' END ELSE '' END || ' of its own that can be used to authenticate, on the service principal and not on the registration',
                'Check who added the credential and why; delete it unless it is known and needed. Whoever holds it can authenticate as this application in your tenant.', cs.Home
         FROM (SELECT SpKey AS K, Nm AS Name, Home, SpSec AS Sec, SpCert AS Cert FROM vc WHERE SpSec + SpCert > 0) cs
         UNION ALL SELECT 'DISABLEDSPGRANTS', 'Service principal', g.K, g.Name,
                'the service principal is disabled and still holds ' || CASE WHEN g.A > 0 THEN g.A || ' application permission' || CASE WHEN g.A = 1 THEN '' ELSE 's' END ELSE '' END || CASE WHEN g.A > 0 AND g.D > 0 THEN ' and ' ELSE '' END || CASE WHEN g.D > 0 THEN g.D || ' delegated grant' || CASE WHEN g.D = 1 THEN '' ELSE 's' END || ' for everyone' ELSE '' END
                    || '; the grants remain and take effect again if it is enabled',
                'Check that the application is not coming back, then remove the grants or the service principal. This is clean-up, not an outage: nothing breaks today.', NULL
         FROM dg g
         UNION ALL SELECT 'NOTIFYGONE', 'Service principal', lower(n.ServicePrincipalId), n.Name,
                'a signing certificate ends within ' || (SELECT ExpiryWindowDays FROM st) || ' days and none of the ' || n.Addresses || ' notification address(es) is an enabled account or a group mail: they are disabled accounts or not found in the directory',
                'Put an address that is read into the notification list of the application, before the certificate ends.', NULL
         FROM nfa n
         UNION ALL SELECT 'NOSPLOCK', 'Application', l.AppObjKey, l.DisplayName,
                'the application accepts accounts from other tenants and nothing locks the credentials of its service principals (the lock configuration is off)',
                'Turn on servicePrincipalLockConfiguration for the application, so that nobody can add a credential to its service principals.', NULL
         FROM inv l WHERE l.Origin = 'This tenant' AND l.AppObjKey IS NOT NULL AND l.IsMultiTenant = 1 AND l.LockState = 'Off'
         UNION ALL SELECT 'NOBUSINESSOWNER', CASE WHEN i.AppObjKey IS NOT NULL THEN 'Application' ELSE 'Service principal' END, COALESCE(i.AppObjKey, i.SpKey), i.DisplayName,
                'no business owner is recorded in the notes of the object (as the notes rules of the setup read them)', 'Ask who is responsible for the application, and record that person where the notes rules read it; or accept the finding.', hi3.Tier
         FROM bo b JOIN inv i ON i.InvKey = b.AppKey LEFT JOIN hi hi3 ON hi3.AppKey = b.AppKey WHERE b.Origin = 'This tenant' AND b.NoBusinessOwner = 1
         UNION ALL SELECT 'BUSINESSOWNERGONE', CASE WHEN i.AppObjKey IS NOT NULL THEN 'Application' ELSE 'Service principal' END, COALESCE(i.AppObjKey, i.SpKey), i.DisplayName,
                'a business owner named in the notes of the object was not found in the directory or is disabled', 'Find out who answers for the application now and update the notes; if nobody does, treat the application as ownerless.', NULL
         FROM bo b JOIN inv i ON i.InvKey = b.AppKey WHERE b.Origin = 'This tenant' AND b.BusinessOwnerGone = 1
         UNION ALL SELECT 'WIDEOWNERSHIP', e.ObjectType, e.ObjectKey, io.DisplayName,
                CASE WHEN e.EffectiveState = 'Not collected' THEN 'At least this many people can change it, the expansion is not complete (' || COALESCE(e.EffectiveStateReason, '') || '): ' ELSE '' END ||
                CASE WHEN e.TopViaLabel IS NULL THEN CASE WHEN e.EffectiveOwners < 1000 THEN CAST(e.EffectiveOwners AS TEXT) WHEN e.EffectiveOwners < 1000000 THEN (e.EffectiveOwners / 1000) || ',' || printf('%03d', e.EffectiveOwners % 1000) WHEN e.EffectiveOwners < 1000000000 THEN (e.EffectiveOwners / 1000000) || ',' || printf('%03d', (e.EffectiveOwners / 1000) % 1000) || ',' || printf('%03d', e.EffectiveOwners % 1000) ELSE CAST(e.EffectiveOwners AS TEXT) END || ' people can change this ' || CASE e.ObjectType WHEN 'Application' THEN 'application' ELSE 'service principal' END || ' as direct owners'
                     WHEN e.TopViaStartKind = 'Owner' THEN 'Owned through ' || CASE e.TopViaType WHEN 'servicePrincipal' THEN 'service principal ' ELSE 'group ' END || e.TopViaLabel || ': ' || CASE WHEN e.EffectiveOwners < 1000 THEN CAST(e.EffectiveOwners AS TEXT) WHEN e.EffectiveOwners < 1000000 THEN (e.EffectiveOwners / 1000) || ',' || printf('%03d', e.EffectiveOwners % 1000) WHEN e.EffectiveOwners < 1000000000 THEN (e.EffectiveOwners / 1000000) || ',' || printf('%03d', (e.EffectiveOwners / 1000) % 1000) || ',' || printf('%03d', e.EffectiveOwners % 1000) ELSE CAST(e.EffectiveOwners AS TEXT) END || ' people can change this ' || CASE e.ObjectType WHEN 'Application' THEN 'application' ELSE 'service principal' END
                     ELSE 'The role ' || COALESCE(e.TopViaRole, '(unknown)') || ' scoped to it is held through ' || CASE e.TopViaType WHEN 'servicePrincipal' THEN 'service principal ' ELSE 'group ' END || e.TopViaLabel || ': ' || CASE WHEN e.EffectiveOwners < 1000 THEN CAST(e.EffectiveOwners AS TEXT) WHEN e.EffectiveOwners < 1000000 THEN (e.EffectiveOwners / 1000) || ',' || printf('%03d', e.EffectiveOwners % 1000) WHEN e.EffectiveOwners < 1000000000 THEN (e.EffectiveOwners / 1000000) || ',' || printf('%03d', (e.EffectiveOwners / 1000) % 1000) || ',' || printf('%03d', e.EffectiveOwners % 1000) ELSE CAST(e.EffectiveOwners AS TEXT) END || ' people can change this ' || CASE e.ObjectType WHEN 'Application' THEN 'application' ELSE 'service principal' END END,
                'Replace the group or the broad role assignment with a short list of named people; ask the owners first, then remove the ones that are no longer needed.', hi2.Tier
         FROM oe e JOIN ik io ON io.OT = e.ObjectType AND io.K = e.ObjectKey LEFT JOIN hi hi2 ON hi2.AppKey = e.AppKey
         WHERE io.Origin = 'This tenant' AND e.EffectiveOwners > (SELECT WideOwnershipPeople FROM st)
           AND NOT (e.ObjectType = 'Service principal' AND EXISTS (SELECT 1 FROM oe a2 WHERE a2.AppKey = e.AppKey AND a2.ObjectType = 'Application' AND a2.EffectiveOwners > (SELECT WideOwnershipPeople FROM st)))),
     x2 AS MATERIALIZED (
         SELECT x.Rule, CASE WHEN x.Rule = 'SECRETONHIGH' AND x.Hint = 'Tier 0' AND r.PriorityFromSetup = 0 THEN 1 WHEN x.Rule = 'CREDONSP' AND x.Hint <> 'This tenant' AND r.PriorityFromSetup = 0 THEN 1 WHEN x.Rule IN ('WIDEOWNERSHIP', 'NOBUSINESSOWNER') AND x.Hint IN ('Tier 0', 'Tier 1') AND r.PriorityFromSetup = 0 THEN MAX(1, r.Priority - 1) ELSE r.Priority END AS Priority, x.OT, x.K, x.Name, x.Detail, x.WhatToDo,
                COALESCE(ak.Grp, x.K) AS Grp, ak.AppKey AS AppKey, ak.OtherKey AS OtherKey
         FROM x JOIN r ON r.Rule = x.Rule LEFT JOIN ak ON ak.K = x.K),
     sup(Strong, Weak, SameType) AS (VALUES ('HIGHNOOWNER', 'NOOWNER', 0), ('HIGHNOOWNER', 'OWNERSDISABLED', 0), ('HIGHNOOWNER', 'HIGHPRIV', 0),
                                  ('HIGHUNUSED', 'HIGHPRIV', 0), ('HIGHUNUSED', 'UNUSED', 0), ('HIGHUNUSED', 'UNUSEDLIVECRED', 0),
                                  ('UNUSEDLIVECRED', 'UNUSED', 0), ('SOLEOWNERHIGH', 'HIGHPRIV', 0), ('CREDNOEND', 'LONGLIVED', 1)),
     cut AS MATERIALIZED (SELECT DISTINCT x2.Grp AS Grp, sup.Weak AS Weak, CASE WHEN sup.SameType = 1 THEN x2.OT ELSE '*' END AS OT FROM x2 JOIN sup ON sup.Strong = x2.Rule),
     f AS MATERIALIZED (SELECT x2.* FROM x2 WHERE NOT EXISTS (SELECT 1 FROM cut WHERE cut.Grp = x2.Grp AND cut.Weak = x2.Rule AND (cut.OT = '*' OR cut.OT = x2.OT))),
     ex AS MATERIALIZED (SELECT K, R, Reason, DecidedBy, DecidedOn
                         FROM (SELECT lower(trim(AppId)) AS K, CASE WHEN Rule IS NULL OR trim(Rule) IN ('', '*') THEN '*' ELSE upper(trim(Rule)) END AS R, Reason, DecidedBy, DecidedOn FROM Setup_AppExpected WHERE AppId IS NOT NULL AND trim(AppId) <> ''
                               UNION ALL SELECT lower(trim(ObjectId)), CASE WHEN Rule IS NULL OR trim(Rule) IN ('', '*') THEN '*' ELSE upper(trim(Rule)) END, Reason, DecidedBy, DecidedOn FROM Setup_AppExpected WHERE ObjectId IS NOT NULL AND trim(ObjectId) <> '')),
     m AS MATERIALIZED (
         SELECT f.Rule AS Rule, f.K AS K, e.Reason AS Reason, e.DecidedBy AS DecidedBy, e.DecidedOn AS DecidedOn, CASE WHEN e.R = '*' THEN 1 ELSE 0 END AS Wild
         FROM f JOIN ex e ON e.K = f.K AND (e.R = '*' OR e.R = f.Rule)
         UNION ALL SELECT f.Rule, f.K, e.Reason, e.DecidedBy, e.DecidedOn, CASE WHEN e.R = '*' THEN 1 ELSE 0 END FROM f JOIN ex e ON e.K = f.AppKey AND (e.R = '*' OR e.R = f.Rule)
         UNION ALL SELECT f.Rule, f.K, e.Reason, e.DecidedBy, e.DecidedOn, CASE WHEN e.R = '*' THEN 1 ELSE 0 END FROM f JOIN ex e ON e.K = f.OtherKey AND (e.R = '*' OR e.R = f.Rule)),
     mm AS MATERIALIZED (SELECT Rule, K, Reason, DecidedBy, DecidedOn, ROW_NUMBER() OVER (PARTITION BY Rule, K ORDER BY Wild, DecidedOn, Reason) AS Rn FROM m),
  -- an active exception of the engine (Setup_Exception, Mgg_ExceptionRow: complete and not ended) accepts the finding too, as the engine's open list (Mgg_Action) takes it out: it is Accepted here, listed in App_Accepted with the reason and the approver of the exception, and in no count of what is to do (round 16, ask 49)
  xm AS MATERIALIZED (SELECT f.Rule AS Rule, f.K AS K, MIN(e.Reason) AS Reason, MIN(e.ApprovedBy) AS ApprovedBy, MIN(e.DecidedOn) AS DecidedOn
  FROM f JOIN Mgg_ExceptionRow e ON e.Pack = 'apps' COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = f.Rule COLLATE NOCASE)
  AND ((e.Kind = 'ObjectKey' AND e.Value = f.K COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND COALESCE(f.Name, f.K) LIKE e.LikePattern ESCAPE '\'))
  WHERE e.Problem IS NULL AND e.Ended = 0 GROUP BY f.Rule, f.K)
SELECT 'apps' AS Pack, f.Rule AS Rule, f.Priority AS Priority, f.OT AS ObjectType, f.K AS ObjectKey, COALESCE(f.Name, f.K) AS ObjectName, f.Detail AS Detail, f.WhatToDo AS WhatToDo,
       f.AppKey AS AppId, CASE WHEN mm.Rn IS NULL AND xm.K IS NULL THEN 0 ELSE 1 END AS Accepted, COALESCE(mm.Reason, xm.Reason) AS Reason, COALESCE(mm.DecidedBy, xm.ApprovedBy) AS DecidedBy, COALESCE(mm.DecidedOn, xm.DecidedOn) AS DecidedOn,
       COALESCE(f.AppKey, CASE f.OT WHEN 'Application' THEN 'app:' ELSE 'sp:' END || f.K) AS AppKey
FROM f LEFT JOIN mm ON mm.Rule = f.Rule AND mm.K = f.K AND mm.Rn = 1 LEFT JOIN xm ON xm.Rule = f.Rule AND xm.K = f.K;

-- ===== The open list and the findings loop (docs\reports.md, "The findings loop") =====
-- App_ActionAll: every finding of the evaluated rules, for the engine's history (Mgg_FindingState): the rows of App_Finding (accepted ones included: App_Accepted lists them and the engine shows
-- State Accepted) and the findings that could not be judged because the owners are not collected (App_ActionUnknown, State Unknown). A rule in observe mode (Mode 'Observe' in App_Rule: the value
-- observe in the Enabled column of Setup_AppRule) is in it; App_Action leaves it out.
DROP VIEW IF EXISTS App_ActionUnknown;
CREATE VIEW App_ActionUnknown AS
SELECT 'NOOWNER' AS Rule, 'Application' AS ObjectType, lower(o.ApplicationId) AS ObjectKey
FROM App_OwnerStatus o
WHERE o.HolderKind = 'Application' AND o.Origin = 'This tenant' AND o.OwnerStatus = 'Not collected' AND o.ApplicationId IS NOT NULL
  AND EXISTS (SELECT 1 FROM App_RuleBase WHERE Rule = 'NOOWNER' AND Enabled = 1);
-- Every finding the engine's history follows: App_Finding plus the findings of App_ActionUnknown, as the eight contract columns.
DROP VIEW IF EXISTS App_ActionAll;
CREATE VIEW App_ActionAll AS
SELECT Pack, Rule, Priority, ObjectType, ObjectKey, ObjectName, Detail, WhatToDo FROM App_Finding
UNION ALL
SELECT 'apps' AS Pack, 'NOOWNER', r.Priority, 'Application', lower(o.ApplicationId), COALESCE(o.Name, lower(o.ApplicationId)),
       'Owners not collected: the owner visit has not read this application, so it is not known whether it has an owner.',
       'Wait for the owner visit to reach it, then look again.'
FROM App_OwnerStatus o JOIN App_RuleBase r ON r.Rule = 'NOOWNER' AND r.Enabled = 1
WHERE o.HolderKind = 'Application' AND o.OwnerStatus = 'Not collected' AND o.Origin = 'This tenant' AND o.ApplicationId IS NOT NULL AND r.Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'apps' AND State = 'Not collected');

-- One row per finding, the same columns in every report pack: Pack, Rule, Priority (1 high, 2 medium, 3 low), ObjectType, ObjectKey, ObjectName, Detail, WhatToDo.
-- The open findings of App_Finding: the ones nobody has put on the expected list (App_Accepted) and that no rule in observe mode made. The rules are described at App_Finding.
DROP VIEW IF EXISTS App_Action;
CREATE VIEW App_Action AS
SELECT f.Pack, f.Rule, f.Priority, f.ObjectType, f.ObjectKey, f.ObjectName, f.Detail, f.WhatToDo, rt.Title AS RuleTitle FROM App_Finding f
LEFT JOIN App_RuleBase rt ON rt.Rule = f.Rule
WHERE f.Accepted = 0 AND COALESCE(rt.Mode, '') <> 'Observe'
  -- an active exception (Setup_Exception) accepts the finding: not one to do, as in the engine's open list (Mgg_Action); it stays in <Prefix>_ActionAll and in the exception lists (round 16, ask 49)
  AND NOT EXISTS (SELECT 1 FROM Mgg_ExceptionActive AS e WHERE e.Pack = f.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = f.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = f.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND f.ObjectName LIKE e.LikePattern ESCAPE '\')));

-- The findings that match a row of Setup_AppExpected (an app that is expected to be like that): not in App_Action, listed here with who decided and when.
-- Columns: Pack, Rule, Priority, ObjectType, ObjectKey, ObjectName, Detail, AppId, Reason, DecidedBy, DecidedOn (as written in your file, text).
DROP VIEW IF EXISTS App_Accepted;
CREATE VIEW App_Accepted AS
SELECT f.Pack, f.Rule, f.Priority, f.ObjectType, f.ObjectKey, f.ObjectName, f.Detail, f.AppId, f.Reason, f.DecidedBy, f.DecidedOn, f.AppKey, rt.Title AS RuleTitle FROM App_Finding f LEFT JOIN App_RuleBase rt ON rt.Rule = f.Rule WHERE f.Accepted = 1;

-- What changed between the two newest complete loads of each feed. One row per object and change; Subject says what kind.
-- Each subject uses the two newest complete loads of its own feed (LoadedUtc and PreviousLoadedUtc are those loads' ends). With one complete load
-- there is no earlier one and the view has no rows. Change is 'Added' (in the newest load, not in the one before) or 'Removed' (the other way).
--   Application / Service principal   by object id.                         Credential   by holder and key id (secrets and certificates, of both).
--   Delegated permission              by client, resource, consent type, user and scope name (one row per scope).
--   Application permission            by client service principal, resource and role id, compared only for the service principals that were
--                                     visited in both loads (the feed is a visit: a load that ran out of time has not seen every principal).
--   Removed objects are named from the earlier load. Names of permissions and clients come from the current data and are empty when unknown.
DROP VIEW IF EXISTS App_ChangeBase;
CREATE VIEW App_ChangeBase AS
-- Each input is read ONCE (SQLite 3.54.1 expands a view or a common table expression again at every mention): the newest two complete loads of the four feeds are one row (ld), and each subject is ONE read of its table(s) over both loads,
-- with the count of the same key in the newer and in the earlier load by a window (NNew, NOld); an object is 'Added' when it is in the newer load only and 'Removed' when it is in the earlier load only. A row whose key is empty is never matched.
WITH ld AS MATERIALIZED (
         SELECT MAX(CASE WHEN Feed = 'graph-applications' AND Rn = 1 THEN LoadId END) AS aN, MAX(CASE WHEN Feed = 'graph-applications' AND Rn = 1 THEN EndedUtc END) AS aNE, MAX(CASE WHEN Feed = 'graph-applications' AND Rn = 2 THEN LoadId END) AS aP, MAX(CASE WHEN Feed = 'graph-applications' AND Rn = 2 THEN EndedUtc END) AS aPE,
                MAX(CASE WHEN Feed = 'graph-service-principals' AND Rn = 1 THEN LoadId END) AS sN, MAX(CASE WHEN Feed = 'graph-service-principals' AND Rn = 1 THEN EndedUtc END) AS sNE, MAX(CASE WHEN Feed = 'graph-service-principals' AND Rn = 2 THEN LoadId END) AS sP, MAX(CASE WHEN Feed = 'graph-service-principals' AND Rn = 2 THEN EndedUtc END) AS sPE,
                MAX(CASE WHEN Feed = 'graph-oauth2-grants' AND Rn = 1 THEN LoadId END) AS gN, MAX(CASE WHEN Feed = 'graph-oauth2-grants' AND Rn = 1 THEN EndedUtc END) AS gNE, MAX(CASE WHEN Feed = 'graph-oauth2-grants' AND Rn = 2 THEN LoadId END) AS gP, MAX(CASE WHEN Feed = 'graph-oauth2-grants' AND Rn = 2 THEN EndedUtc END) AS gPE,
                MAX(CASE WHEN Feed = 'graph-app-role-assignments' AND Rn = 1 THEN LoadId END) AS rN, MAX(CASE WHEN Feed = 'graph-app-role-assignments' AND Rn = 1 THEN EndedUtc END) AS rNE, MAX(CASE WHEN Feed = 'graph-app-role-assignments' AND Rn = 2 THEN LoadId END) AS rP, MAX(CASE WHEN Feed = 'graph-app-role-assignments' AND Rn = 2 THEN EndedUtc END) AS rPE
         FROM (SELECT Feed, LoadId, EndedUtc, Rn FROM (SELECT Feed, LoadId, EndedUtc, ROW_NUMBER() OVER (PARTITION BY Feed ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (PARTITION BY Feed ORDER BY LoadId DESC) AS NewBase FROM Load
               WHERE Status = 'Complete' AND Feed IN ('graph-applications', 'graph-service-principals', 'graph-oauth2-grants', 'graph-app-role-assignments')) WHERE NewBase = 0)),
     -- applications
     ap AS MATERIALIZED (
         SELECT x.*, CASE WHEN x.k IS NULL THEN 0 ELSE SUM(x.IsNew) OVER (PARTITION BY x.k) END AS NNew, CASE WHEN x.k IS NULL THEN 0 ELSE SUM(1 - x.IsNew) OVER (PARTITION BY x.k) END AS NOld
         FROM (SELECT ld.aN AS LN, ld.aNE AS LNE, ld.aP AS LP, ld.aPE AS LPE, lower(e.Id) AS k, e.Id AS Id, e.AppId AS AppId, e.DisplayName AS DisplayName, CASE WHEN e._LoadId = ld.aN THEN 1 ELSE 0 END AS IsNew
               FROM ld JOIN Entra_Application e ON e._LoadId IN (ld.aN, ld.aP) WHERE ld.aP IS NOT NULL) x),
     -- service principals
     sp AS MATERIALIZED (
         SELECT x.*, CASE WHEN x.k IS NULL THEN 0 ELSE SUM(x.IsNew) OVER (PARTITION BY x.k) END AS NNew, CASE WHEN x.k IS NULL THEN 0 ELSE SUM(1 - x.IsNew) OVER (PARTITION BY x.k) END AS NOld
         FROM (SELECT ld.sN AS LN, ld.sNE AS LNE, ld.sP AS LP, ld.sPE AS LPE, lower(e.Id) AS k, e.Id AS Id, e.AppId AS AppId, e.DisplayName AS DisplayName, CASE WHEN e._LoadId = ld.sN THEN 1 ELSE 0 END AS IsNew
               FROM ld JOIN Entra_ServicePrincipal e ON e._LoadId IN (ld.sN, ld.sP) WHERE ld.sP IS NOT NULL) x),
     -- credentials (applications from the applications feed, service principals from the service principal feed); the key does not include the type, as before
     cu AS MATERIALIZED (
         SELECT 'A' AS F, ld.aN AS LN, ld.aNE AS LNE, ld.aP AS LP, ld.aPE AS LPE, CASE WHEN t._LoadId = ld.aN THEN 1 ELSE 0 END AS IsNew, lower(t.ApplicationId) || '|' || lower(t.KeyId) AS k, t.ApplicationId AS HolderId, t.AppId AS AppId, 'Secret' AS CredentialType, t.DisplayName AS CredentialName, t.EndDateTime AS EndDateTime
         FROM ld JOIN Entra_ApplicationPassword t ON t._LoadId IN (ld.aN, ld.aP) WHERE ld.aP IS NOT NULL
         UNION ALL
         SELECT 'A', ld.aN, ld.aNE, ld.aP, ld.aPE, CASE WHEN t._LoadId = ld.aN THEN 1 ELSE 0 END, lower(t.ApplicationId) || '|' || lower(t.KeyId), t.ApplicationId, t.AppId, 'Certificate', t.DisplayName, t.EndDateTime
         FROM ld JOIN Entra_ApplicationKey t ON t._LoadId IN (ld.aN, ld.aP) WHERE ld.aP IS NOT NULL
         UNION ALL
         SELECT 'S', ld.sN, ld.sNE, ld.sP, ld.sPE, CASE WHEN t._LoadId = ld.sN THEN 1 ELSE 0 END, lower(t.ServicePrincipalId) || '|' || lower(t.KeyId), t.ServicePrincipalId, t.AppId, 'Secret', t.DisplayName, t.EndDateTime
         FROM ld JOIN Entra_ServicePrincipalPassword t ON t._LoadId IN (ld.sN, ld.sP) WHERE ld.sP IS NOT NULL
         UNION ALL
         SELECT 'S', ld.sN, ld.sNE, ld.sP, ld.sPE, CASE WHEN t._LoadId = ld.sN THEN 1 ELSE 0 END, lower(t.ServicePrincipalId) || '|' || lower(t.KeyId), t.ServicePrincipalId, t.AppId, 'Certificate', t.DisplayName, t.EndDateTime
         FROM ld JOIN Entra_ServicePrincipalKey t ON t._LoadId IN (ld.sN, ld.sP) WHERE ld.sP IS NOT NULL),
     cr AS MATERIALIZED (
         SELECT cu.*, CASE WHEN cu.k IS NULL THEN 0 ELSE SUM(cu.IsNew) OVER (PARTITION BY cu.F, cu.k) END AS NNew, CASE WHEN cu.k IS NULL THEN 0 ELSE SUM(1 - cu.IsNew) OVER (PARTITION BY cu.F, cu.k) END AS NOld FROM cu),
     -- delegated permissions: one row per scope
     dg AS MATERIALIZED (
         SELECT x.*, CASE WHEN x.k IS NULL THEN 0 ELSE SUM(x.IsNew) OVER (PARTITION BY x.k) END AS NNew, CASE WHEN x.k IS NULL THEN 0 ELSE SUM(1 - x.IsNew) OVER (PARTITION BY x.k) END AS NOld
         FROM (SELECT ld.gN AS LN, ld.gNE AS LNE, ld.gP AS LP, ld.gPE AS LPE, CASE WHEN g._LoadId = ld.gN THEN 1 ELSE 0 END AS IsNew,
                      lower(g.clientId) || '|' || lower(g.resourceId) || '|' || lower(COALESCE(g.consentType, '')) || '|' || lower(COALESCE(g.principalId, '')) || '|' || lower(trim(p.value)) AS k,
                      g.clientId AS ClientId, g.resourceId AS ResourceId, trim(p.value) AS Scope, g.consentType AS ConsentType
               FROM ld JOIN Entra_OAuth2Grant g ON g._LoadId IN (ld.gN, ld.gP), json_each('["' || replace(replace(trim(COALESCE(g.scope, '')), '"', ''), ' ', '","') || '"]') p
               WHERE ld.gP IS NOT NULL AND trim(p.value) <> '') x),
     -- application permissions, only for service principals visited in both loads
     vb AS MATERIALIZED (SELECT lower(n.ServicePrincipalId) AS k FROM ld JOIN Entra_AppRoleAssignmentVisit n ON n._LoadId = ld.rN JOIN Entra_AppRoleAssignmentVisit p ON p.ServicePrincipalId = n.ServicePrincipalId COLLATE NOCASE AND p._LoadId = ld.rP
                         WHERE n.State = 'Active' AND p.State = 'Active'),
     rl AS MATERIALIZED (
         SELECT x.*, CASE WHEN x.k IS NULL THEN 0 ELSE SUM(x.IsNew) OVER (PARTITION BY x.k) END AS NNew, CASE WHEN x.k IS NULL THEN 0 ELSE SUM(1 - x.IsNew) OVER (PARTITION BY x.k) END AS NOld
         FROM (SELECT ld.rN AS LN, ld.rNE AS LNE, ld.rP AS LP, ld.rPE AS LPE, CASE WHEN a._LoadId = ld.rN THEN 1 ELSE 0 END AS IsNew,
                      lower(a.ServicePrincipalId) || '|' || lower(a.ResourceId) || '|' || lower(a.AppRoleId) AS k, a.ServicePrincipalId AS ClientId, a.ResourceId AS ResourceId, a.AppRoleId AS AppRoleId, a.ResourceDisplayName AS ResourceDisplayName
               FROM ld JOIN Entra_AppRoleAssignment a ON a._LoadId IN (ld.rN, ld.rP) WHERE ld.rP IS NOT NULL AND lower(a.ServicePrincipalId) IN (SELECT k FROM vb)) x),
     nm AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS k, MIN(AppId) AS AppId, MIN(DisplayName) AS DisplayName FROM (SELECT ServicePrincipalId, AppId, DisplayName FROM App_InventoryBase WHERE ServicePrincipalId IS NOT NULL) GROUP BY lower(ServicePrincipalId)),
     pd AS MATERIALIZED (SELECT lower(ResourceServicePrincipalId) || '|' || lower(PermissionId) AS k, MIN(Permission) AS Permission FROM App_PermissionDef WHERE PermissionType = 'Role' GROUP BY 1),
     -- the Added and Removed rows; the wrapper below adds the last two columns (ChangeWord, ShowValues)
     bx AS MATERIALIZED (
SELECT ap.LN AS LoadId, ap.LNE AS LoadedUtc, ap.LP AS PreviousLoadId, ap.LPE AS PreviousLoadedUtc, 'Application' AS Subject, CASE WHEN ap.IsNew = 1 THEN 'Added' ELSE 'Removed' END AS Change,
       ap.Id AS ObjectId, ap.AppId AS AppId, ap.DisplayName AS Name, NULL AS Detail
FROM ap WHERE (ap.IsNew = 1 AND ap.NOld = 0) OR (ap.IsNew = 0 AND ap.NNew = 0)
UNION ALL
SELECT sp.LN, sp.LNE, sp.LP, sp.LPE, 'Service principal', CASE WHEN sp.IsNew = 1 THEN 'Added' ELSE 'Removed' END, sp.Id, sp.AppId, sp.DisplayName, NULL
FROM sp WHERE (sp.IsNew = 1 AND sp.NOld = 0) OR (sp.IsNew = 0 AND sp.NNew = 0)
UNION ALL
SELECT cr.LN, cr.LNE, cr.LP, cr.LPE, 'Credential', CASE WHEN cr.IsNew = 1 THEN 'Added' ELSE 'Removed' END, cr.HolderId, cr.AppId, nm.DisplayName,
       cr.CredentialType || ' ' || COALESCE(cr.CredentialName, '') || CASE WHEN cr.IsNew = 1 THEN ' ends ' ELSE ' ended ' END || COALESCE(cr.EndDateTime, '(no end)')
FROM cr LEFT JOIN nm ON nm.k = lower(cr.HolderId) WHERE (cr.IsNew = 1 AND cr.NOld = 0) OR (cr.IsNew = 0 AND cr.NNew = 0)
UNION ALL
SELECT dg.LN, dg.LNE, dg.LP, dg.LPE, 'Delegated permission', CASE WHEN dg.IsNew = 1 THEN 'Added' ELSE 'Removed' END, dg.ClientId, nm.AppId, nm.DisplayName, dg.Scope || ' on ' || COALESCE(rn2.DisplayName, dg.ResourceId) || ' (' || COALESCE(dg.ConsentType, '') || ')'
FROM dg LEFT JOIN nm ON nm.k = lower(dg.ClientId) LEFT JOIN nm rn2 ON rn2.k = lower(dg.ResourceId) WHERE (dg.IsNew = 1 AND dg.NOld = 0) OR (dg.IsNew = 0 AND dg.NNew = 0)
UNION ALL
SELECT rl.LN, rl.LNE, rl.LP, rl.LPE, 'Application permission', CASE WHEN rl.IsNew = 1 THEN 'Added' ELSE 'Removed' END, rl.ClientId, nm.AppId, nm.DisplayName, COALESCE(pd.Permission, rl.AppRoleId) || ' on ' || COALESCE(rn2.DisplayName, rl.ResourceDisplayName, rl.ResourceId)
FROM rl LEFT JOIN nm ON nm.k = lower(rl.ClientId) LEFT JOIN nm rn2 ON rn2.k = lower(rl.ResourceId) LEFT JOIN pd ON pd.k = lower(rl.ResourceId) || '|' || lower(rl.AppRoleId) WHERE (rl.IsNew = 1 AND rl.NOld = 0) OR (rl.IsNew = 0 AND rl.NNew = 0))
SELECT bx.*, lower(bx.Change) AS ChangeWord, 1 AS ShowValues FROM bx;
-- App_ChangeRow: the rows of App_ChangeBase (Added and Removed, described above) and the rows of App_ChangeField (Changed: one row per object and declared field), with Field, OldValue and NewValue at the end
-- (empty for Added and Removed rows).
DROP VIEW IF EXISTS App_ChangeRow;
CREATE VIEW App_ChangeRow AS
SELECT b.LoadId, b.LoadedUtc, b.PreviousLoadId, b.PreviousLoadedUtc, b.Subject, b.Change, b.ObjectId, b.AppId, b.Name, b.Detail, NULL AS Field, NULL AS OldValue, NULL AS NewValue, b.ChangeWord, b.ShowValues FROM App_ChangeBase b
UNION ALL
SELECT f.LoadId, f.LoadedUtc, f.PreviousLoadId, f.PreviousLoadedUtc, f.Subject, f.Change, f.ObjectId, f.AppId, f.Name, f.Detail, f.Field, f.OldValue, f.NewValue, f.ChangeWord, f.ShowValues FROM App_ChangeField f;

-- App_Change is App_ChangeRow (the rows as the comment above describes them) with AppKey, the key of the app, then Field, OldValue and NewValue.
DROP VIEW IF EXISTS App_Change;
CREATE VIEW App_Change AS
SELECT c.LoadId, c.LoadedUtc, c.PreviousLoadId, c.PreviousLoadedUtc, c.Subject, c.Change, c.ObjectId, c.AppId, c.Name, c.Detail,
       COALESCE(lower(c.AppId), CASE WHEN c.Subject = 'Application' THEN 'app:' ELSE 'sp:' END || lower(c.ObjectId)) AS AppKey, c.Field, c.OldValue, c.NewValue, c.ChangeWord, c.ShowValues FROM App_ChangeRow c;

-- What was done to which application, and when, from the directory audit entries (feed graph-app-audit-entries; optional, evidence: App_EvidenceState says 'application audit data as of <date>' or 'not collected', and without the feed this view has no rows, which then means "not collected", not "nothing happened").
-- One row per audit entry and target that is an application or a service principal (the other targets of an entry, such as the user an owner was added for, are not rows). MGG is governance, not security: the person who did an action is never landed and never shown;
-- of the actor only its KIND is a column.
--   Day (UTC), ActivityUtc (the time of the entry), Activity (as Graph names it), Category (as Graph names it), Result ('success' or 'failure', as reported)
--   ActorKind     the kind of the actor as a category: 'person', 'application' or 'none' (as landed); 'Not known' when the landed row has none. Never a name or an id.
--   ChangeKind    what the activity is about, in a closed list from the activity's words: 'Credential', 'Owner', 'Consent', 'Permission', 'Role member', 'Registration', 'Other'
--   TargetKind    'Application' or 'ServicePrincipal'; TargetId, TargetName the object id and display name as landed
--   AppKey, AppLabel   the same key and label as App_Inventory when the target is in the inventory, else a key built from the object id and the name as landed
--   InInventory   1 when the target is in the inventory, 0 when it is not (deleted since, or not collected)
--   PropertyCount, PropertyNames   how many properties the entry changed on that target and their names (as Graph names them, in name order); the values are never read, they can hold names of people and customer text; 0 and empty when the entry carries none
--   EntryId, TargetIndex   identity of the row (with Day)
DROP VIEW IF EXISTS App_AuditChange;
CREATE VIEW App_AuditChange AS
WITH r(n) AS (VALUES (1), (2)),
     e AS MATERIALIZED (SELECT Day, EntryId, TargetIndex, ActivityUtc, Activity, Category, Result, ActorKind, TargetKind, TargetId, TargetName
                        FROM Entra_AppAuditEntry_Current WHERE TargetKind IN ('Application', 'ServicePrincipal')),
     p AS MATERIALIZED (SELECT Day, EntryId, TargetIndex, COUNT(*) AS N, group_concat(PropertyName, ', ') AS Names
                        FROM (SELECT Day, EntryId, TargetIndex, PropertyName FROM Entra_AppAuditProperty_Current WHERE PropertyName IS NOT NULL ORDER BY PropertyName) GROUP BY Day, EntryId, TargetIndex),
     i AS MATERIALIZED (SELECT x.K AS K, x.Kind AS Kind, x.AppKey AS AppKey, x.AppLabel AS AppLabel
                        FROM (SELECT CASE r.n WHEN 1 THEN lower(b.ApplicationId) ELSE lower(b.ServicePrincipalId) END AS K, CASE r.n WHEN 1 THEN 'Application' ELSE 'ServicePrincipal' END AS Kind, b.AppKey AS AppKey, b.AppLabel AS AppLabel
                              FROM App_InventoryBase b CROSS JOIN r) x WHERE x.K IS NOT NULL)
SELECT e.Day AS Day, e.ActivityUtc AS ActivityUtc, e.Activity AS Activity, e.Category AS Category, e.Result AS Result,
       COALESCE(NULLIF(e.ActorKind, ''), 'Not known') AS ActorKind,
       CASE WHEN lower(COALESCE(e.Activity, '')) LIKE '%credential%' OR lower(COALESCE(e.Activity, '')) LIKE '%certificates and secrets%' OR lower(COALESCE(e.Activity, '')) LIKE '%password%' THEN 'Credential'
            WHEN lower(COALESCE(e.Activity, '')) LIKE '%owner%' THEN 'Owner'
            WHEN lower(COALESCE(e.Activity, '')) LIKE 'consent%' OR lower(COALESCE(e.Activity, '')) LIKE '%permission grant%' OR lower(COALESCE(e.Activity, '')) LIKE '%delegated permission%' THEN 'Consent'
            WHEN lower(COALESCE(e.Activity, '')) LIKE '%app role assignment%' OR lower(COALESCE(e.Activity, '')) LIKE '%app role%' THEN 'Permission'
            WHEN lower(COALESCE(e.Activity, '')) LIKE '%member%' AND lower(COALESCE(e.Activity, '')) LIKE '%role%' THEN 'Role member'
            WHEN lower(COALESCE(e.Activity, '')) LIKE '% application%' OR lower(COALESCE(e.Activity, '')) LIKE '%service principal%' THEN 'Registration'
            ELSE 'Other' END AS ChangeKind,
       e.TargetKind AS TargetKind, e.TargetId AS TargetId, e.TargetName AS TargetName,
       COALESCE(i.AppKey, CASE WHEN e.TargetKind = 'Application' THEN 'app:' ELSE 'sp:' END || lower(e.TargetId)) AS AppKey,
       COALESCE(i.AppLabel, NULLIF(trim(e.TargetName), ''), e.TargetKind || ' (' || lower(substr(e.TargetId, 1, 8)) || ')') AS AppLabel,
       CASE WHEN i.K IS NULL THEN 0 ELSE 1 END AS InInventory,
       COALESCE(p.N, 0) AS PropertyCount, COALESCE(p.Names, '') AS PropertyNames,
       e.EntryId AS EntryId, e.TargetIndex AS TargetIndex
FROM e LEFT JOIN p ON p.Day = e.Day AND p.EntryId = e.EntryId AND p.TargetIndex = e.TargetIndex
       LEFT JOIN i ON i.K = lower(e.TargetId) AND i.Kind = e.TargetKind;

-- The headline numbers of the data as it is now: one row. ServicePrincipalsThisTenant, ...Other, ...Microsoft and ...Unknown are by Origin (App_Inventory).
-- Credential counts are over every credential of applications and service principals that this tenant owns (Origin 'This tenant'): an expired
-- credential of a third-party app is not your task. 'Expiring' counts are cumulative: Expiring30 includes Expiring14 and Expiring7.
-- WithoutOwner counts this-tenant applications whose OwnerStatus is 'No owner' or 'All owners disabled'. HighPrivilege counts this-tenant
-- applications and service principals with a High class permission or directory role (App_HighPrivilege). The unused count is in App_UnusedCounter.
-- Tier0 and Tier1 count this-tenant service principals by the highest tier they hold (App_Tier). The counts after HighPrivilege are open findings (App_Action) of the
-- combined rule named, of CREDNOEND and CREDEXPIREDTIDY, so a rule switched off or accepted is not in them; AcceptedFindings is the number of rows of App_Accepted.
-- Every count that says open or actions is a count over App_Action (tests\Test-AppReport.ps1 compares each with it); the findings of a rule in observe mode are in ObservedFindings and nowhere else.
-- Every view is read ONCE, in a CTE of its own with all the counts of that view (a view read nine times is planned nine times: on a store with no kept tables yet
-- App_Action alone took very long to plan at install). The columns and their order are the ones the dashboards and the tests read.
-- Not collected is not zero (round 15): a column that counts what a feed read is NULL while that feed has no completed load (never attempted, failed, only running), never 0. 34 of the 43 columns rest on a feed that way; the feeds each column rests on were found by making each feed of the pack never attempted in turn (tests\Test-NeverAttempted.ps1).
DROP VIEW IF EXISTS App_Counter;
CREATE VIEW App_Counter AS
WITH cm AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN Feed = 'graph-app-role-assignments' THEN Collected = 'none' END), 1) AS F1, COALESCE(MAX(CASE WHEN Feed = 'graph-application-owners' THEN Collected = 'none' END), 1) AS F2, COALESCE(MAX(CASE WHEN Feed = 'graph-applications' THEN Collected = 'none' END), 1) AS F3, COALESCE(MAX(CASE WHEN Feed = 'graph-directory-role-assignments' THEN Collected = 'none' END), 1) AS F4, COALESCE(MAX(CASE WHEN Feed = 'graph-service-principals' THEN Collected = 'none' END), 1) AS F5, COALESCE(MAX(CASE WHEN Feed = 'graph-service-principal-owners' THEN Collected = 'none' END), 1) AS F6, COALESCE(MAX(CASE WHEN Feed = 'graph-app-signin-activity' THEN Collected = 'none' END), 1) AS F7 FROM Mgg_PackFreshness WHERE Pack = 'apps' AND Feed IS NOT NULL),
     cb AS MATERIALIZED (
WITH i AS MATERIALIZED (
         SELECT COUNT(CASE WHEN ApplicationId IS NOT NULL THEN 1 END) AS Applications,
                COUNT(CASE WHEN ServicePrincipalId IS NOT NULL THEN 1 END) AS ServicePrincipals,
                COUNT(CASE WHEN ServicePrincipalId IS NOT NULL AND Origin = 'This tenant' THEN 1 END) AS SpThis,
                COUNT(CASE WHEN ServicePrincipalId IS NOT NULL AND Origin = 'Other tenant' THEN 1 END) AS SpOther,
                COUNT(CASE WHEN ServicePrincipalId IS NOT NULL AND Origin = 'Microsoft first-party' THEN 1 END) AS SpMicrosoft,
                COUNT(CASE WHEN ServicePrincipalId IS NOT NULL AND Origin = 'Unknown' THEN 1 END) AS SpUnknown
         FROM App_InventoryBase),
     c AS MATERIALIZED (
         SELECT COUNT(CASE WHEN Origin = 'This tenant' THEN 1 END) AS Credentials,
                COUNT(CASE WHEN Origin = 'This tenant' AND Expired = 1 THEN 1 END) AS CredentialsExpired,
                COUNT(CASE WHEN Origin = 'This tenant' AND ExpiresIn30 = 1 THEN 1 END) AS Expiring30,
                COUNT(CASE WHEN Origin = 'This tenant' AND ExpiresIn14 = 1 THEN 1 END) AS Expiring14,
                COUNT(CASE WHEN Origin = 'This tenant' AND ExpiresIn7 = 1 THEN 1 END) AS Expiring7,
                COUNT(CASE WHEN Origin = 'This tenant' AND LongLived = 1 THEN 1 END) AS LongLived,
                COUNT(*) AS CredentialsAll, COUNT(CASE WHEN Expired = 1 THEN 1 END) AS ExpiredAll, COUNT(CASE WHEN ExpiresIn30 = 1 THEN 1 END) AS Expiring30All
         FROM App_Credential),
     cf AS MATERIALIZED (SELECT COUNT(CASE WHEN ConditionCount >= 1 THEN 1 END) AS Any1, COUNT(CASE WHEN ConditionCount >= 2 THEN 1 END) AS Two, COUNT(CASE WHEN ConditionNotJudged >= 1 THEN 1 END) AS NotJudged,
                COUNT(CASE WHEN InScope = 1 AND OwnerState = 'Owners not collected' THEN 1 END) AS ByState, COUNT(CASE WHEN InScope = 1 AND (RegistrationOwnerState = 'Owners not collected' OR EnterpriseOwnerState = 'Owners not collected') THEN 1 END) AS AnyObject,
                COALESCE(SUM(EndingCredentials), 0) AS EndN, COALESCE(SUM(EndingNoReachable), 0) AS EndNoReach, COALESCE(SUM(EndingNotCollected), 0) AS EndNotColl, (SELECT ExpiryWindowDays FROM App_Setting) AS W FROM App_ConditionFlag),
     t AS MATERIALIZED (
         SELECT COUNT(CASE WHEN Origin = 'This tenant' AND Tier = 'Tier 0' THEN 1 END) AS Tier0,
                COUNT(CASE WHEN Origin = 'This tenant' AND Tier = 'Tier 1' THEN 1 END) AS Tier1
         FROM App_Tier),
     a AS MATERIALIZED (
         SELECT COUNT(CASE WHEN Open = 1 THEN 1 END) AS OpenFindings,
                COUNT(CASE WHEN Open = 1 AND Priority = 1 THEN 1 END) AS OpenPriority1,
                COUNT(CASE WHEN Accepted = 1 THEN 1 END) AS Accepted,
                COUNT(CASE WHEN Open = 1 AND TierRank = 0 AND Priority = 1 THEN 1 END) AS Tier0Priority1,
                COUNT(CASE WHEN Open = 1 AND TierRank <= 1 THEN 1 END) AS TierFindings,
                COUNT(CASE WHEN Open = 1 AND Rule = 'HIGHNOOWNER' THEN 1 END) AS HighNoOwner,
                COUNT(CASE WHEN Open = 1 AND Rule = 'HIGHUNUSED' THEN 1 END) AS HighUnused,
                COUNT(CASE WHEN Open = 1 AND Rule = 'UNUSEDLIVECRED' THEN 1 END) AS UnusedLiveCred,
                COUNT(CASE WHEN Open = 1 AND Rule = 'SOLEOWNERHIGH' THEN 1 END) AS SoleOwnerHigh,
                COUNT(CASE WHEN Open = 1 AND Rule = 'THIRDPARTYHIGH' THEN 1 END) AS ThirdPartyHigh,
                COUNT(CASE WHEN Open = 1 AND Rule = 'GRANTNOTREQUESTED' THEN 1 END) AS GrantNotRequested,
                COUNT(CASE WHEN Open = 1 AND Rule = 'SECRETONHIGH' THEN 1 END) AS SecretOnHigh,
                COUNT(CASE WHEN Open = 1 AND Rule = 'CREDNOEND' THEN 1 END) AS CredNoEnd,
                COUNT(CASE WHEN Open = 1 AND Rule = 'CREDEXPIREDTIDY' THEN 1 END) AS CredExpiredTidy
         FROM (SELECT f.Rule, f.Priority, f.Accepted, tt.TierRank, CASE WHEN f.Accepted = 0 AND f.Rule NOT IN (SELECT Rule FROM App_RuleBase WHERE Mode = 'Observe') THEN 1 ELSE 0 END AS Open FROM App_Finding f LEFT JOIN (SELECT AppKey, MIN(TierRank) AS TierRank FROM App_Tier WHERE Origin = 'This tenant' GROUP BY AppKey) tt ON tt.AppKey = f.AppKey))
SELECT
    i.Applications AS Applications, i.ServicePrincipals AS ServicePrincipals, i.SpThis AS ServicePrincipalsThisTenant, i.SpOther AS ServicePrincipalsOtherTenant,
    i.SpMicrosoft AS ServicePrincipalsMicrosoft, i.SpUnknown AS ServicePrincipalsUnknown,
    c.Credentials AS Credentials, c.CredentialsExpired AS CredentialsExpired, c.Expiring30 AS Expiring30, c.Expiring14 AS Expiring14, c.Expiring7 AS Expiring7, c.LongLived AS LongLived,
    (SELECT COUNT(*) FROM App_OwnerStatus WHERE HolderKind = 'Application' AND OwnerStatus IN ('No owner', 'All owners disabled')) AS WithoutOwner,
    (SELECT COUNT(*) FROM App_HighPrivilege WHERE Origin = 'This tenant') AS HighPrivilege,
    t.Tier0 AS Tier0, t.Tier1 AS Tier1,
    a.HighNoOwner AS HighNoOwner, a.HighUnused AS HighUnused, a.UnusedLiveCred AS UnusedLiveCred, a.SoleOwnerHigh AS SoleOwnerHigh, a.ThirdPartyHigh AS ThirdPartyHigh,
    a.GrantNotRequested AS GrantNotRequested, a.SecretOnHigh AS SecretOnHigh, a.CredNoEnd AS CredNoEnd, a.CredExpiredTidy AS CredExpiredTidy,
    a.Accepted AS AcceptedFindings,
    (SELECT COUNT(*) FROM App_Finding WHERE Accepted = 0 AND Rule IN (SELECT Rule FROM App_Rule WHERE Mode = 'Observe')) AS ObservedFindings,
    -- The credential figures above are of this tenant's own apps only (Origin 'This tenant'). These three are over EVERY row of App_Credential, third-party apps included, so that a count of the view's rows equals a counter:
    c.CredentialsAll AS CredentialsAllOrigins, c.ExpiredAll AS CredentialsExpiredAllOrigins, c.Expiring30All AS Expiring30AllOrigins,
    -- The open findings (App_Action) and how many are of priority 1, and the figures the status needs: priority 1 findings on Tier 0 objects, open findings on Tier 0 or Tier 1 objects.
    a.OpenFindings AS OpenFindings, a.OpenPriority1 AS OpenPriority1, a.Tier0Priority1 AS Tier0OpenPriority1, a.TierFindings AS Tier01OpenFindings,
    -- The expiry window (setting ExpiryWindowDays) and, of the credentials of this tenant ending in it (the rows of App_ExpiringReachable): how many, how many have no reachable owner, how many have owners that were not collected.
    cf.W AS ExpiryWindowDays, cf.EndN AS ExpiringInWindow, cf.EndNoReach AS EndingNoReachableOwner, cf.EndNotColl AS EndingOwnersNotCollected,
    -- Two counts that must not be taken for each other (applications of this tenant, one row of App_Usage each). OwnersNotCollectedByState: the OwnerState of the application is 'Owners not collected' (nobody active is known, nobody disabled is known, and an object was not read).
    -- ApplicationsWithAnObjectNotCollected: at least one of its two objects (registration, enterprise application) has owners that were not collected, whatever the other says: always the larger or equal count, because an application with an active owner on one object and an object not read is counted here and not there.
    cf.ByState AS OwnersNotCollectedByState, cf.AnyObject AS ApplicationsWithAnObjectNotCollected,
    -- The combined conditions (App_ConditionFlag): applications with at least one, with two or more, and with at least one flag that could not be judged.
    cf.Any1 AS ConditionAny, cf.Two AS ConditionTwoOrMore, cf.NotJudged AS ConditionNotJudged
FROM i, c, t, a, cf
)
SELECT CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."Applications" END AS "Applications",
       CASE WHEN cm.F5 = 1 THEN NULL ELSE cb."ServicePrincipals" END AS "ServicePrincipals",
       CASE WHEN cm.F5 = 1 THEN NULL ELSE cb."ServicePrincipalsThisTenant" END AS "ServicePrincipalsThisTenant",
       CASE WHEN cm.F5 = 1 THEN NULL ELSE cb."ServicePrincipalsOtherTenant" END AS "ServicePrincipalsOtherTenant",
       CASE WHEN cm.F5 = 1 THEN NULL ELSE cb."ServicePrincipalsMicrosoft" END AS "ServicePrincipalsMicrosoft",
       cb."ServicePrincipalsUnknown" AS "ServicePrincipalsUnknown",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."Credentials" END AS "Credentials",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."CredentialsExpired" END AS "CredentialsExpired",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."Expiring30" END AS "Expiring30",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."Expiring14" END AS "Expiring14",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."Expiring7" END AS "Expiring7",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."LongLived" END AS "LongLived",
       CASE WHEN cm.F2 = 1 OR cm.F3 = 1 THEN NULL ELSE cb."WithoutOwner" END AS "WithoutOwner",
       CASE WHEN cm.F5 = 1 THEN NULL ELSE cb."HighPrivilege" END AS "HighPrivilege",
       CASE WHEN cm.F5 = 1 THEN NULL ELSE cb."Tier0" END AS "Tier0",
       CASE WHEN cm.F5 = 1 THEN NULL ELSE cb."Tier1" END AS "Tier1",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 OR cm.F3 = 1 OR cm.F4 = 1 OR cm.F5 = 1 THEN NULL ELSE cb."HighNoOwner" END AS "HighNoOwner",
       CASE WHEN cm.F1 = 1 OR cm.F4 = 1 OR cm.F5 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."HighUnused" END AS "HighUnused",
       CASE WHEN cm.F1 = 1 OR cm.F3 = 1 OR cm.F4 = 1 OR cm.F5 = 1 OR cm.F7 = 1 THEN NULL ELSE cb."UnusedLiveCred" END AS "UnusedLiveCred",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 OR cm.F3 = 1 OR cm.F4 = 1 OR cm.F5 = 1 THEN NULL ELSE cb."SoleOwnerHigh" END AS "SoleOwnerHigh",
       CASE WHEN cm.F1 = 1 OR cm.F5 = 1 THEN NULL ELSE cb."ThirdPartyHigh" END AS "ThirdPartyHigh",
       CASE WHEN cm.F1 = 1 OR cm.F3 = 1 OR cm.F5 = 1 THEN NULL ELSE cb."GrantNotRequested" END AS "GrantNotRequested",
       CASE WHEN cm.F1 = 1 OR cm.F3 = 1 OR cm.F4 = 1 OR cm.F5 = 1 THEN NULL ELSE cb."SecretOnHigh" END AS "SecretOnHigh",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."CredNoEnd" END AS "CredNoEnd",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."CredExpiredTidy" END AS "CredExpiredTidy",
       CASE WHEN cm.F1 = 1 OR cm.F2 = 1 OR cm.F3 = 1 OR cm.F4 = 1 OR cm.F5 = 1 THEN NULL ELSE cb."AcceptedFindings" END AS "AcceptedFindings",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."ObservedFindings" END AS "ObservedFindings",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."CredentialsAllOrigins" END AS "CredentialsAllOrigins",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."CredentialsExpiredAllOrigins" END AS "CredentialsExpiredAllOrigins",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."Expiring30AllOrigins" END AS "Expiring30AllOrigins",
       cb."OpenFindings" AS "OpenFindings",
       cb."OpenPriority1" AS "OpenPriority1",
       CASE WHEN cm.F1 = 1 OR cm.F4 = 1 OR cm.F5 = 1 THEN NULL ELSE cb."Tier0OpenPriority1" END AS "Tier0OpenPriority1",
       CASE WHEN cm.F5 = 1 THEN NULL ELSE cb."Tier01OpenFindings" END AS "Tier01OpenFindings",
       cb."ExpiryWindowDays" AS "ExpiryWindowDays",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."ExpiringInWindow" END AS "ExpiringInWindow",
       CASE WHEN cm.F2 = 1 OR cm.F3 = 1 OR cm.F6 = 1 THEN NULL ELSE cb."EndingNoReachableOwner" END AS "EndingNoReachableOwner",
       CASE WHEN cm.F3 = 1 THEN NULL ELSE cb."EndingOwnersNotCollected" END AS "EndingOwnersNotCollected",
       cb."OwnersNotCollectedByState" AS "OwnersNotCollectedByState",
       cb."ApplicationsWithAnObjectNotCollected" AS "ApplicationsWithAnObjectNotCollected",
       CASE WHEN cm.F3 = 1 OR cm.F5 = 1 THEN NULL ELSE cb."ConditionAny" END AS "ConditionAny",
       CASE WHEN cm.F3 = 1 OR cm.F5 = 1 THEN NULL ELSE cb."ConditionTwoOrMore" END AS "ConditionTwoOrMore",
       cb."ConditionNotJudged" AS "ConditionNotJudged"
FROM cb CROSS JOIN cm;
-- What the pack could look at, input by input: one row per input the rules need, so a report can say "owner state: not collected" instead of showing 0.
--   Input        what the rules read (Applications, Service principals, Owners of applications, Owners of service principals, Application permissions held, Delegated
--                grants, Directory roles, Sign-in activity, Permission names).
--   Feed         the feed that lands it. FeedState is that feed's state from the engine view Mgg_PackFreshness (Fresh, Late, Failing, Never, Off, No feed; empty when the
--                pack has not been installed with its kept results yet): how recent it is, not whether data came.
--   Expected, Done   for an input that is a visit of objects (owners, application permissions): Done objects were visited, of Expected objects the rule looks at.
--                For a plain list: Expected is empty and Done the rows in it. For Permission names: grants that carry a permission name, of all grants.
--   State        'Collected' (everything expected was visited, or the list has rows), 'Partly' (some visited: Done of Expected), 'Not collected' (nothing visited, or the list is empty
--                because the feed has not landed it). A rule that needs an input that is not Collected says so; it never reads that silence as "none" or "clean".
--   Affects      the rules that go quiet or are less certain when the input is not Collected.
-- A visit counts an object as visited when the visit table has a row for it, whatever the outcome (an application the call did not find counts as visited).
-- Expected: the objects the feed is meant to read. Applications for the owners of applications; EVERY service principal, of any origin, for their owners (graph-service-principal-owners asks for every service principal in the inventory: the service principal of an application of another tenant or of Microsoft is a local object and can be given owners in this tenant, so its owners are read like any other); service principals that are not Microsoft's own for the application permissions.
-- ReachedSentence says it in words: "reached X of Y that should be read". App_OwnerStatus counts the same objects: its "Not collected" rows are exactly Expected minus Done (tests\Test-AppAsks.ps1 checks that the two views agree).
DROP VIEW IF EXISTS App_Coverage;
CREATE VIEW App_Coverage AS
WITH inv AS MATERIALIZED (SELECT ApplicationId, ServicePrincipalId, Origin FROM App_InventoryBase),
     ao AS MATERIALIZED (SELECT COUNT(DISTINCT lower(ApplicationId)) AS N FROM Entra_ApplicationOwnerVisit_Current),
     so AS MATERIALIZED (SELECT COUNT(DISTINCT lower(v.ServicePrincipalId)) AS N FROM Entra_ServicePrincipalOwnerVisit_Current v JOIN inv ON inv.ServicePrincipalId = v.ServicePrincipalId COLLATE NOCASE),
     rv AS MATERIALIZED (SELECT COUNT(DISTINCT lower(v.ServicePrincipalId)) AS N FROM Entra_AppRoleAssignmentVisit_Current v JOIN inv ON inv.ServicePrincipalId = v.ServicePrincipalId COLLATE NOCASE WHERE inv.Origin <> 'Microsoft first-party'),
     pg AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN Permission IS NOT NULL THEN 1 ELSE 0 END), 0) AS Named FROM App_PermissionGrant),
     ic AS MATERIALIZED (
         SELECT COALESCE(SUM(CASE WHEN ApplicationId IS NOT NULL THEN 1 ELSE 0 END), 0) AS Apps,
                COALESCE(SUM(CASE WHEN ServicePrincipalId IS NOT NULL THEN 1 ELSE 0 END), 0) AS Sps,
                COALESCE(SUM(CASE WHEN ServicePrincipalId IS NOT NULL AND Origin = 'This tenant' THEN 1 ELSE 0 END), 0) AS SpsThis,
                COALESCE(SUM(CASE WHEN ServicePrincipalId IS NOT NULL AND Origin <> 'Microsoft first-party' THEN 1 ELSE 0 END), 0) AS SpsNotMs
         FROM inv),
     -- One row. Every input is read ONCE and joined (no scalar subquery per number): SQLite 3.54.1 expands a common table expression again at every
     -- mention and then refuses the statement ("VIEWs and/or subqueries nested too deep"); a Grafana data source brings its own SQLite.
     c AS MATERIALIZED (
         SELECT ic.Apps AS Apps, ic.Sps AS Sps, ic.SpsThis AS SpsThis, ic.SpsNotMs AS SpsNotMs,
                (SELECT COUNT(DISTINCT lower(clientId) || '|' || lower(resourceId) || '|' || lower(COALESCE(consentType, '')) || '|' || lower(COALESCE(principalId, ''))) FROM Entra_OAuth2Grant_Current) AS Grants,
                (SELECT COUNT(*) FROM Entra_DirectoryRoleDefinition_Current) AS RoleDefs,
                (SELECT COUNT(*) FROM Entra_AppSignInActivity_Current) AS SignIns,
                pg.N AS PermGrants, pg.Named AS PermNamed, (SELECT COUNT(*) FROM Entra_Group_Current) AS Grps,
                ao.N AS AoN, so.N AS SoN, rv.N AS RvN
         FROM ic CROSS JOIN pg CROSS JOIN ao CROSS JOIN so CROSS JOIN rv),
     pf AS MATERIALIZED (SELECT Feed, MIN(State) AS State FROM Mgg_PackFreshness WHERE Pack = 'apps' GROUP BY Feed),
     tt AS MATERIALIZED (SELECT Ord, group_concat(RuleTitle, '; ') AS Titles FROM (SELECT Ord, RuleTitle FROM App_CoverageRule ORDER BY Ord, Seq) GROUP BY Ord),
     d(Ord, Input, Feed, Affects) AS (VALUES
         (1, 'Applications', 'graph-applications', 'every rule'),
         (2, 'Service principals', 'graph-service-principals', 'every rule'),
         (3, 'Owners of applications', 'graph-application-owners', 'NOOWNER, OWNERSDISABLED, HIGHNOOWNER, SOLEOWNERHIGH'),
         (4, 'Owners of service principals', 'graph-service-principal-owners', 'HIGHNOOWNER, SOLEOWNERHIGH (for objects with no registration here); the owner state of every enterprise application'),
         (5, 'Application permissions held', 'graph-app-role-assignments', 'HIGHPRIV and every combined rule with a tier, THIRDPARTYHIGH, GRANTNOTREQUESTED, UNKNOWNCLIENT'),
         (6, 'Delegated grants', 'graph-oauth2-grants', 'tier of delegated permissions, GRANTNOTREQUESTED, UNKNOWNCLIENT'),
         (7, 'Directory roles', 'graph-directory-role-assignments', 'tier of directory roles, HIGHPRIV and every combined rule with a tier, UNKNOWNCLIENT'),
         (8, 'Token activity', 'graph-app-signin-activity', 'UNUSED, HIGHUNUSED, UNUSEDLIVECRED'),
         (9, 'Permission names', 'graph-service-principals', 'tier of a permission whose name is not known is Unresolved'),
         (10, 'Groups and their members', 'graph-groups', 'WIDEOWNERSHIP (the people behind a group that holds a role scoped to an application or a service principal)')),
     x AS (
         SELECT d.Ord AS Ord, d.Input AS Input, d.Feed AS Feed,
                CASE d.Ord WHEN 3 THEN c.Apps WHEN 4 THEN c.Sps WHEN 5 THEN c.SpsNotMs WHEN 9 THEN c.PermGrants END AS Expected,
                CASE d.Ord WHEN 1 THEN c.Apps WHEN 2 THEN c.Sps WHEN 3 THEN c.AoN WHEN 4 THEN c.SoN WHEN 5 THEN c.RvN WHEN 6 THEN c.Grants WHEN 7 THEN c.RoleDefs WHEN 8 THEN c.SignIns WHEN 9 THEN c.PermNamed WHEN 10 THEN c.Grps END AS Done,
                d.Affects AS Affects
         FROM d CROSS JOIN c)
SELECT x.Ord AS Ord, x.Input AS Input, x.Feed AS Feed, COALESCE(pf.State, 'No feed') AS FeedState, x.Expected AS Expected, x.Done AS Done,
       CASE WHEN x.Expected IS NULL THEN CASE WHEN x.Done > 0 THEN 'Collected' ELSE 'Not collected' END
            WHEN x.Expected = 0 THEN CASE WHEN x.Done > 0 THEN 'Collected' ELSE 'Not collected' END
            WHEN x.Done = 0 THEN 'Not collected'
            WHEN x.Done >= x.Expected THEN 'Collected'
            ELSE 'Partly' END AS State,
       x.Affects AS Affects,
       CASE WHEN x.Affects = 'every rule' THEN 'every rule' ELSE tt.Titles END AS AffectsTitles,
       CASE WHEN x.Expected IS NULL THEN x.Done || ' in the list' ELSE 'reached ' || x.Done || ' of ' || x.Expected || ' that should be read' END AS ReachedSentence
FROM x LEFT JOIN pf ON pf.Feed = x.Feed LEFT JOIN tt ON tt.Ord = x.Ord;

-- One row: how many this-tenant applications and service principals are unused (App_Unused, the optional sign-in feed). SignInData is
-- 'No data' when the feed has no rows, then Unused is empty.
DROP VIEW IF EXISTS App_UnusedCounter;
CREATE VIEW App_UnusedCounter AS
SELECT CASE WHEN SUM(CASE WHEN Status = 'No data' THEN 1 ELSE 0 END) > 0 THEN 'No data' ELSE 'Loaded' END AS SignInData,
       CASE WHEN SUM(CASE WHEN Status = 'No data' THEN 1 ELSE 0 END) > 0 THEN NULL ELSE SUM(CASE WHEN Status = 'Unused' THEN 1 ELSE 0 END) END AS Unused
FROM App_Unused WHERE Origin = 'This tenant' AND ServicePrincipalId IS NOT NULL;

-- The headline numbers per complete load, to chart history. Long form: one row per load, subject and metric. The numbers are those
-- that one load of one feed can give on its own (counts of objects, credentials ending within 30, 14 and 7 days as of the load's end).
-- Origin, ownership and risk need several feeds at one moment and are not rebuilt per load: see App_Counter for the latest values.
--   Subject 'Applications'        load of graph-applications       (application and its credentials)
--   Subject 'Service principals'  load of graph-service-principals (service principal and its credentials)
--   Subject 'Delegated grants'    load of graph-oauth2-grants
DROP VIEW IF EXISTS App_CounterHistory;
CREATE VIEW App_CounterHistory AS
WITH la AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'graph-applications' AND Status = 'Complete'),
     ls AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'graph-service-principals' AND Status = 'Complete'),
     lg AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'graph-oauth2-grants' AND Status = 'Complete'),
     ac AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N FROM Entra_Application GROUP BY _LoadId),
     sc AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N FROM Entra_ServicePrincipal GROUP BY _LoadId),
     gc AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(DISTINCT lower(clientId) || '|' || lower(resourceId) || '|' || lower(COALESCE(consentType, '')) || '|' || lower(COALESCE(principalId, ''))) AS N FROM Entra_OAuth2Grant GROUP BY _LoadId),
     ec AS MATERIALIZED (SELECT 'A' AS F, _LoadId AS LoadId, EndDateTime FROM Entra_ApplicationPassword UNION ALL SELECT 'A', _LoadId, EndDateTime FROM Entra_ApplicationKey
                         UNION ALL SELECT 'S', _LoadId, EndDateTime FROM Entra_ServicePrincipalPassword UNION ALL SELECT 'S', _LoadId, EndDateTime FROM Entra_ServicePrincipalKey),
     ex AS MATERIALIZED (SELECT ec.F, ec.LoadId,
                                SUM(CASE WHEN julianday(ec.EndDateTime) - julianday(l.EndedUtc) >= 0 AND julianday(ec.EndDateTime) - julianday(l.EndedUtc) <= 30 THEN 1 ELSE 0 END) AS E30,
                                SUM(CASE WHEN julianday(ec.EndDateTime) - julianday(l.EndedUtc) >= 0 AND julianday(ec.EndDateTime) - julianday(l.EndedUtc) <= 14 THEN 1 ELSE 0 END) AS E14,
                                SUM(CASE WHEN julianday(ec.EndDateTime) - julianday(l.EndedUtc) >= 0 AND julianday(ec.EndDateTime) - julianday(l.EndedUtc) <= 7  THEN 1 ELSE 0 END) AS E7,
                                SUM(CASE WHEN julianday(ec.EndDateTime) - julianday(l.EndedUtc) < 0 THEN 1 ELSE 0 END) AS Ex
                         FROM ec JOIN (SELECT LoadId, EndedUtc, 'A' AS F FROM la UNION ALL SELECT LoadId, EndedUtc, 'S' FROM ls) l ON l.LoadId = ec.LoadId AND l.F = ec.F
                         WHERE ec.EndDateTime IS NOT NULL AND ec.EndDateTime <> '' GROUP BY ec.F, ec.LoadId)
SELECT la.LoadId, la.EndedUtc AS LoadedUtc, 'Applications' AS Subject, 'Count' AS Metric, COALESCE(ac.N, 0) AS Value FROM la LEFT JOIN ac ON ac.LoadId = la.LoadId
UNION ALL SELECT la.LoadId, la.EndedUtc, 'Applications', 'Credentials expired',        COALESCE(ex.Ex, 0)  FROM la LEFT JOIN ex ON ex.LoadId = la.LoadId AND ex.F = 'A'
UNION ALL SELECT la.LoadId, la.EndedUtc, 'Applications', 'Credentials ending in 30 days', COALESCE(ex.E30, 0) FROM la LEFT JOIN ex ON ex.LoadId = la.LoadId AND ex.F = 'A'
UNION ALL SELECT la.LoadId, la.EndedUtc, 'Applications', 'Credentials ending in 14 days', COALESCE(ex.E14, 0) FROM la LEFT JOIN ex ON ex.LoadId = la.LoadId AND ex.F = 'A'
UNION ALL SELECT la.LoadId, la.EndedUtc, 'Applications', 'Credentials ending in 7 days',  COALESCE(ex.E7, 0)  FROM la LEFT JOIN ex ON ex.LoadId = la.LoadId AND ex.F = 'A'
UNION ALL SELECT ls.LoadId, ls.EndedUtc, 'Service principals', 'Count', COALESCE(sc.N, 0) FROM ls LEFT JOIN sc ON sc.LoadId = ls.LoadId
UNION ALL SELECT ls.LoadId, ls.EndedUtc, 'Service principals', 'Credentials expired',        COALESCE(ex.Ex, 0)  FROM ls LEFT JOIN ex ON ex.LoadId = ls.LoadId AND ex.F = 'S'
UNION ALL SELECT ls.LoadId, ls.EndedUtc, 'Service principals', 'Credentials ending in 30 days', COALESCE(ex.E30, 0) FROM ls LEFT JOIN ex ON ex.LoadId = ls.LoadId AND ex.F = 'S'
UNION ALL SELECT ls.LoadId, ls.EndedUtc, 'Service principals', 'Credentials ending in 14 days', COALESCE(ex.E14, 0) FROM ls LEFT JOIN ex ON ex.LoadId = ls.LoadId AND ex.F = 'S'
UNION ALL SELECT ls.LoadId, ls.EndedUtc, 'Service principals', 'Credentials ending in 7 days',  COALESCE(ex.E7, 0)  FROM ls LEFT JOIN ex ON ex.LoadId = ls.LoadId AND ex.F = 'S'
UNION ALL SELECT lg.LoadId, lg.EndedUtc, 'Delegated grants', 'Count', COALESCE(gc.N, 0) FROM lg LEFT JOIN gc ON gc.LoadId = lg.LoadId;

-- Third-party and multi-tenant view: one row per service principal whose Origin is 'Other tenant' (enterprise apps another tenant owns that
-- people here consented to or were assigned), with what it can do here.
--   AdminConsented  = number of delegated permissions granted for all users; UserConsents = number of delegated permissions granted by single users;
--   ApplicationPermissions = application permissions it holds; HighPermissions = of all those, the ones of class High.
--   AssignmentRequired 1 = only assigned users can sign in. Enabled 0 = the service principal is disabled. VerifiedPublisher is Microsoft's check of the publisher.
DROP VIEW IF EXISTS App_ThirdParty;
CREATE VIEW App_ThirdParty AS
WITH pg AS MATERIALIZED (SELECT lower(ClientServicePrincipalId) AS k,
                                SUM(CASE WHEN GrantKind = 'Delegated' AND ConsentType = 'AllPrincipals' THEN 1 ELSE 0 END) AS AdminConsented,
                                SUM(CASE WHEN GrantKind = 'Delegated' AND ConsentType = 'Principal' THEN 1 ELSE 0 END)     AS UserConsents,
                                SUM(CASE WHEN GrantKind = 'Application' THEN 1 ELSE 0 END)                                 AS ApplicationPermissions,
                                SUM(CASE WHEN Class = 'High' THEN 1 ELSE 0 END)                                            AS HighPermissions
                         FROM App_Permission GROUP BY lower(ClientServicePrincipalId))
SELECT i.ServicePrincipalId, i.AppId, i.DisplayName AS Name, i.AppOwnerOrganizationId, i.VerifiedPublisher, i.AccountEnabled AS Enabled, i.AppRoleAssignmentRequired AS AssignmentRequired,
       COALESCE(pg.AdminConsented, 0) AS AdminConsented, COALESCE(pg.UserConsents, 0) AS UserConsents,
       COALESCE(pg.ApplicationPermissions, 0) AS ApplicationPermissions, COALESCE(pg.HighPermissions, 0) AS HighPermissions, i.AppKey AS AppKey,
       -- The flags in words (the last columns, <Flag>Label): EnabledLabel 'Enabled' / 'Disabled' / 'Not known' (the account flag is empty); VerifiedLabel 'Verified' (a verified publisher is named) / 'Not known' (none named: the list does not say whether the publisher was not checked or not collected, so it never reads as 'no'); HighPermissionLabel 'Yes' (holds at least one high-class permission) / 'No'.
       CASE WHEN i.AccountEnabled IN (1, '1', 'true', 'True') THEN 'Enabled' WHEN i.AccountEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Not known' END AS EnabledLabel,
       CASE WHEN NULLIF(trim(i.VerifiedPublisher), '') IS NOT NULL THEN 'Verified' ELSE 'Not known' END AS VerifiedLabel,
       CASE WHEN COALESCE(pg.HighPermissions, 0) > 0 THEN 'Yes' ELSE 'No' END AS HighPermissionLabel
FROM App_InventoryBase i
LEFT JOIN pg ON pg.k = lower(i.ServicePrincipalId)
WHERE i.Origin = 'Other tenant' AND i.ServicePrincipalId IS NOT NULL;

-- ======================================================================================================================================
-- Owners, clients, entity (docs\entity-dimension.md, "Applications"), detail of the findings.
-- AppKey is the key of an app in every view that has it: the application id (AppId) in lower case; when there is none, 'sp:' + the service principal object id
-- (lower case), else 'app:' + the application object id. App_Client has exactly one row for each AppKey that occurs in any view of the pack.
-- AppLabel (App_Inventory, App_Client, App_Owner, App_ActionDetail, App_Entity) is the name to SHOW: the display name when no other app has it, otherwise the display name and
-- the first 8 characters of the AppId in brackets (of the object id when there is no AppId); an app with no name shows its kind and the short id.
-- ======================================================================================================================================

-- One row per object (application or service principal) and owner, people AND service principals (App_Ownership lists people only and is the contract view).
-- An object with no owner row still has ONE row (OwnerId empty, OwnerCount 0) so that OwnerStatus can say why: 'Not collected' (the owner visit has not been there),
-- 'Not found', 'No owner' (visited, none), 'All owners disabled', 'Has owner'. A report must not re-derive that state.
--   ObjectType 'Application' or 'Service principal'; ObjectId the object id as landed, ObjectKey the same in lower case (the key of App_Ownership).
--   OwnerType 'user' or 'servicePrincipal' as the owner call said. OwnerState 'Active', 'Disabled' or 'Not known' (the call gave no state: see App_OwnerStatus.OwnerStateKnown).
--   OwnerCount the PEOPLE who own the object (the applications that own it are counted apart: App_OwnerStatus.ServicePrincipalOwners; OwnedThrough says People, Applications only ... so that an object owned by an
--   application only is not read as a zero); IsSoleOwner 1 on the row of a person who is the only owner of any kind.
--   OwnerLabel (last column) never NULL: the owner's name, with the sign-in name in brackets when two owners in the view share a display name; 'Name (application)' for a service principal;
--   the short id and '(name not readable)' for an owner known by id only; on the row without an owner the words of OwnerStatus ('No owner', 'Owners not collected', 'Object not found (owners not read)').
DROP VIEW IF EXISTS App_Owner;
CREATE VIEW App_Owner AS
WITH o AS MATERIALIZED (
         SELECT 'Application' AS ObjectType, lower(ApplicationId) AS ObjectKey, OwnerId, OwnerType, DisplayName, UserPrincipalName, AccountEnabled
         FROM Entra_ApplicationOwner_Current WHERE ApplicationId IS NOT NULL AND OwnerId IS NOT NULL
         UNION ALL
         SELECT 'Service principal', lower(ServicePrincipalId), OwnerId, OwnerType, DisplayName, UserPrincipalName, AccountEnabled
         FROM Entra_ServicePrincipalOwner_Current WHERE ServicePrincipalId IS NOT NULL AND OwnerId IS NOT NULL),
     s AS MATERIALIZED (SELECT HolderKind AS ObjectType, lower(ObjectId) AS ObjectKey, ObjectId, AppId, Name, Owners, PeopleOwners, OwnerStatus, AppKey FROM App_OwnerStatus WHERE ObjectId IS NOT NULL),
     lb AS MATERIALIZED (SELECT AppKey, MIN(AppLabel) AS AppLabel FROM App_InventoryBase GROUP BY AppKey),
     dn AS MATERIALIZED (SELECT lower(COALESCE(NULLIF(trim(DisplayName), ''), NULLIF(trim(UserPrincipalName), ''))) AS K, COUNT(DISTINCT lower(OwnerId)) AS N
                         FROM o GROUP BY 1)
SELECT s.AppId AS AppId, s.ObjectType AS ObjectType, s.ObjectId AS ObjectId, s.Name AS Name,
       o.OwnerId AS OwnerId, o.OwnerType AS OwnerType, COALESCE(o.DisplayName, o.UserPrincipalName) AS OwnerName, o.UserPrincipalName AS OwnerUserPrincipalName,
       CASE WHEN o.OwnerId IS NULL THEN NULL
            WHEN o.AccountEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' WHEN o.AccountEnabled IN (1, '1', 'true', 'True') THEN 'Active' ELSE 'Not known' END AS OwnerState,
       s.PeopleOwners AS OwnerCount, CASE WHEN o.OwnerId IS NOT NULL AND lower(o.OwnerType) = 'user' AND s.Owners = 1 THEN 1 ELSE 0 END AS IsSoleOwner,
       s.OwnerStatus AS OwnerStatus, s.ObjectKey AS ObjectKey,
       COALESCE(lb.AppLabel, s.Name) AS AppLabel, s.AppKey AS AppKey,
       CASE WHEN o.OwnerId IS NULL THEN CASE s.OwnerStatus WHEN 'Not collected' THEN 'Owners not collected' WHEN 'Not found' THEN 'Object not found (owners not read)'
                                                           WHEN 'No owner' THEN 'No owner' ELSE COALESCE(s.OwnerStatus, 'No owner') END
            WHEN COALESCE(NULLIF(trim(o.DisplayName), ''), NULLIF(trim(o.UserPrincipalName), '')) IS NULL THEN substr(lower(o.OwnerId), 1, 8) || ' (name not readable)'
            WHEN o.OwnerType = 'servicePrincipal' THEN COALESCE(NULLIF(trim(o.DisplayName), ''), trim(o.UserPrincipalName)) || ' (application' || CASE WHEN dn.N > 1 THEN ' ' || substr(lower(o.OwnerId), 1, 8) ELSE '' END || ')'
            WHEN dn.N > 1 THEN COALESCE(NULLIF(trim(o.DisplayName), ''), trim(o.UserPrincipalName)) || ' (' || COALESCE(NULLIF(trim(o.UserPrincipalName), ''), substr(lower(o.OwnerId), 1, 8)) || ')'
            ELSE COALESCE(NULLIF(trim(o.DisplayName), ''), trim(o.UserPrincipalName)) END AS OwnerLabel,
       -- Person attributes of the owner (last columns), from the users feed through App_Person; every cell is NULL when it is not there, and OwnerAttributeState says why:
       --   'Collected' (the owner is in the users feed: a NULL department or manager then means the user has none), 'Not applicable (owner is an application)', 'Not collected (users feed has no rows)',
       --   'Not in the users feed' (a user the feed does not have), NULL on the row without an owner. OwnerManagerState: 'Has manager', 'No manager recorded', or the same words as OwnerAttributeState.
       --   OwnerNameAmbiguous 1 when more than one account carries the owner's display name: decided on ALL directory users of the users feed when the owner is in it (OwnerNameAmbiguousBasis 'Directory users'),
       --   else on the owners of apps only ('Owners of apps only': the only data there is). OwnerIsGuest 1 for a guest.
       p.Department AS OwnerDepartment, p.Office AS OwnerOffice, p.ManagerLabel AS OwnerManager, p.Entity AS OwnerEntity,
       CASE WHEN o.OwnerId IS NULL THEN NULL WHEN p.PersonKey IS NOT NULL THEN p.NameAmbiguous WHEN lower(COALESCE(o.OwnerType, '')) <> 'user' THEN NULL WHEN dn.N > 1 THEN 1 ELSE 0 END AS OwnerNameAmbiguous,
       CASE WHEN o.OwnerId IS NULL OR lower(COALESCE(o.OwnerType, '')) <> 'user' THEN NULL WHEN p.PersonKey IS NOT NULL THEN 'Directory users' ELSE 'Owners of apps only' END AS OwnerNameAmbiguousBasis,
       CASE WHEN o.OwnerId IS NULL THEN NULL WHEN lower(COALESCE(o.OwnerType, '')) <> 'user' THEN 'Not applicable (owner is an application)' WHEN p.PersonKey IS NOT NULL THEN 'Collected'
            WHEN uf.N = 0 THEN 'Not collected (users feed has no rows)' ELSE 'Not in the users feed' END AS OwnerAttributeState,
       CASE WHEN o.OwnerId IS NULL THEN NULL WHEN lower(COALESCE(o.OwnerType, '')) <> 'user' THEN 'Not applicable (owner is an application)'
            WHEN p.PersonKey IS NULL THEN CASE WHEN uf.N = 0 THEN 'Not collected (users feed has no rows)' ELSE 'Not in the users feed' END
            WHEN p.ManagerLabel IS NULL THEN 'No manager recorded' ELSE 'Has manager' END AS OwnerManagerState,
       p.IsGuest AS OwnerIsGuest,
       -- OwnerPrincipalKind: 'User', 'Service principal', 'Group' (the platform does not allow it as an owner of an application, but a feed could land one) or 'Unknown'; NULL on the row without an owner.
       CASE WHEN o.OwnerId IS NULL THEN NULL WHEN lower(COALESCE(o.OwnerType, '')) = 'user' THEN 'User' WHEN lower(COALESCE(o.OwnerType, '')) = 'serviceprincipal' THEN 'Service principal' WHEN lower(COALESCE(o.OwnerType, '')) = 'group' THEN 'Group' ELSE 'Unknown' END AS OwnerPrincipalKind
FROM s
LEFT JOIN o ON o.ObjectType = s.ObjectType AND o.ObjectKey = s.ObjectKey
LEFT JOIN lb ON lb.AppKey = s.AppKey
LEFT JOIN dn ON dn.K = lower(COALESCE(NULLIF(trim(o.DisplayName), ''), NULLIF(trim(o.UserPrincipalName), '')))
CROSS JOIN (SELECT COUNT(*) AS N FROM Entra_User_Current) uf
LEFT JOIN App_Person p ON p.PersonKey = lower(o.OwnerId) AND lower(COALESCE(o.OwnerType, '')) = 'user';

-- The settings of the entity dimension for applications, one row, from Setup_EntitySetting (Name, Value); empty, missing or not understood means the default.
-- Shared with people and groups: UserEntityAttribute, UserEntityByDomain, MajorityMode, MajorityMinShare, CountGuests, CountDisabled.
-- Of this pack:
--   AppEntityForOtherTenant  1 = enterprise apps of other tenants, Microsoft's apps and apps of unknown origin get an entity row too. Default 0: only this tenant's own.
--   AppEntityMinOwners       below this many counted owners the majority rule does not apply (a single owner is judged by AppEntitySoleOwner). Default 2.
--   AppEntitySoleOwner       1 = when exactly one owner counts, that owner's entity is taken (label '3 Inherited'). 0 = one owner is judged like any majority. Default 1.
--   AppEntityGroupPrefixes   1 = the NamePrefix rows of Setup_EntityMap (meant for groups) also match application names. Default 0.
DROP VIEW IF EXISTS App_EntitySetting;
CREATE VIEW App_EntitySetting AS
WITH r AS (SELECT (SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'majoritymode' ORDER BY rowid LIMIT 1) AS ModeRaw, (SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'majorityminshare' ORDER BY rowid LIMIT 1) AS ShareRaw, (SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'appentityminowners' ORDER BY rowid LIMIT 1) AS MinORaw),
     m AS (SELECT r.*, CASE lower(ModeRaw) WHEN 'plurality' THEN 'Plurality' ELSE 'Majority' END AS Mode FROM r)
SELECT
    COALESCE(CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentityattribute' ORDER BY rowid LIMIT 1)) WHEN 'department' THEN 'Department' WHEN 'companyname' THEN 'CompanyName' WHEN 'jobtitle' THEN 'JobTitle' WHEN 'officelocation' THEN 'OfficeLocation' WHEN 'city' THEN 'City' WHEN 'country' THEN 'Country' WHEN 'usagelocation' THEN 'UsageLocation' WHEN 'employeetype' THEN 'EmployeeType' WHEN 'extensionattribute1' THEN 'ExtensionAttribute1' WHEN 'extensionattribute2' THEN 'ExtensionAttribute2' WHEN 'extensionattribute3' THEN 'ExtensionAttribute3' WHEN 'extensionattribute4' THEN 'ExtensionAttribute4' WHEN 'extensionattribute5' THEN 'ExtensionAttribute5' WHEN 'extensionattribute6' THEN 'ExtensionAttribute6' WHEN 'extensionattribute7' THEN 'ExtensionAttribute7' WHEN 'extensionattribute8' THEN 'ExtensionAttribute8' WHEN 'extensionattribute9' THEN 'ExtensionAttribute9' WHEN 'extensionattribute10' THEN 'ExtensionAttribute10' WHEN 'extensionattribute11' THEN 'ExtensionAttribute11' WHEN 'extensionattribute12' THEN 'ExtensionAttribute12' WHEN 'extensionattribute13' THEN 'ExtensionAttribute13' WHEN 'extensionattribute14' THEN 'ExtensionAttribute14' WHEN 'extensionattribute15' THEN 'ExtensionAttribute15' END, 'Department') AS UserEntityAttribute,
    CASE WHEN COALESCE((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentityattribute' ORDER BY rowid LIMIT 1), '') = '' OR CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentityattribute' ORDER BY rowid LIMIT 1)) WHEN 'department' THEN 'Department' WHEN 'companyname' THEN 'CompanyName' WHEN 'jobtitle' THEN 'JobTitle' WHEN 'officelocation' THEN 'OfficeLocation' WHEN 'city' THEN 'City' WHEN 'country' THEN 'Country' WHEN 'usagelocation' THEN 'UsageLocation' WHEN 'employeetype' THEN 'EmployeeType' WHEN 'extensionattribute1' THEN 'ExtensionAttribute1' WHEN 'extensionattribute2' THEN 'ExtensionAttribute2' WHEN 'extensionattribute3' THEN 'ExtensionAttribute3' WHEN 'extensionattribute4' THEN 'ExtensionAttribute4' WHEN 'extensionattribute5' THEN 'ExtensionAttribute5' WHEN 'extensionattribute6' THEN 'ExtensionAttribute6' WHEN 'extensionattribute7' THEN 'ExtensionAttribute7' WHEN 'extensionattribute8' THEN 'ExtensionAttribute8' WHEN 'extensionattribute9' THEN 'ExtensionAttribute9' WHEN 'extensionattribute10' THEN 'ExtensionAttribute10' WHEN 'extensionattribute11' THEN 'ExtensionAttribute11' WHEN 'extensionattribute12' THEN 'ExtensionAttribute12' WHEN 'extensionattribute13' THEN 'ExtensionAttribute13' WHEN 'extensionattribute14' THEN 'ExtensionAttribute14' WHEN 'extensionattribute15' THEN 'ExtensionAttribute15' END IS NOT NULL THEN 1 ELSE 0 END AS UserEntityAttributeValid,
    CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'userentitybydomain' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 0 END AS UserEntityByDomain,
    Mode AS MajorityMode,
    CASE WHEN ShareRaw GLOB '[0-9]*' AND ShareRaw NOT GLOB '*[^0-9.]*' AND length(ShareRaw) - length(replace(ShareRaw, '.', '')) <= 1 THEN MIN(100.0, CAST(ShareRaw AS REAL))
         WHEN Mode = 'Plurality' THEN 0.0 ELSE 50.0 END AS MajorityMinShare,
    CASE WHEN MinORaw GLOB '[0-9]*' AND MinORaw NOT GLOB '*[^0-9]*' AND length(MinORaw) < 9 THEN CAST(MinORaw AS INTEGER) ELSE 2 END AS AppEntityMinOwners,
    CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'countguests' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 0 END AS CountGuests,
    CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'countdisabled' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 1 END AS CountDisabled,
    CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'appentityforothertenant' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 0 END AS AppEntityForOtherTenant,
    CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'appentitysoleowner' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 1 END AS AppEntitySoleOwner,
    CASE lower((SELECT trim(Value) FROM Setup_EntitySetting WHERE lower(trim(Name)) = 'appentitygroupprefixes' ORDER BY rowid LIMIT 1)) WHEN '1' THEN 1 WHEN 'true' THEN 1 WHEN 'yes' THEN 1 WHEN 'on' THEN 1 WHEN '0' THEN 0 WHEN 'false' THEN 0 WHEN 'no' THEN 0 WHEN 'off' THEN 0 ELSE 0 END AS AppEntityGroupPrefixes
FROM m;

-- The entity of every directory user, the same rules and settings as Identity_ObjectEntity (tests\Test-Entity.ps1 compares them). The apps pack carries its own copy,
-- like the groups pack, because a pack's views cannot read another pack's views: it reads the users feed (Entra_User) itself. Resolved users only vote (Rank 1 or 2).
DROP VIEW IF EXISTS App_UserEntity;
CREATE VIEW App_UserEntity AS
WITH st AS MATERIALIZED (SELECT UserEntityAttribute AS Attr, UserEntityByDomain AS ByDomain FROM App_EntitySetting),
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

-- Which entity (organisational unit) each application and service principal belongs to, and how we know (docs\entity-dimension.md). Read by Mgg_ObjectEntity.
-- One row per application and per service principal of this tenant (setting AppEntityForOtherTenant adds the others). The first step that answers wins:
--   1 an exception (Setup_EntityException, ObjectType Application or ServicePrincipal, or App for both; ObjectKey the object id or the application id)   '1 Set explicitly'
--   2 the name: the longest Setup_EntityMap row of Kind AppNamePrefix (display name starts with Value) or AppNameContains (contains Value)                  '5 By name'
--   3 the owners: the entities of the people who own the application or its service principal (the owners of both are one set), by majority or plurality
--     (MajorityMode, MajorityMinShare, CountGuests, CountDisabled as for groups; AppEntityMinOwners); exactly one counted owner:
--     '3 Inherited' (AppEntitySoleOwner = 1), several: '4 By majority'
--   4 '6 Unmapped' when there are counted owners and no majority (a tie, below the share or the minimum; Detail says which)
--     '7 Unknown' when it cannot be said: Source 'Owners not collected' (the owner visit has not read the object), 'No owner' (read, none), 'No owner with an entity'
--     (owners, none of whom has an entity or counts), 'Entity dimension not installed' (no directory users have landed: the identity feed)
-- Owners that are service principals do not vote; they are in the 'not counted' number of Detail. An application and its service principal share one set of owners.
DROP VIEW IF EXISTS App_ObjectEntity;
CREATE VIEW App_ObjectEntity AS
WITH st AS MATERIALIZED (SELECT * FROM App_EntitySetting),
     se AS MATERIALIZED (SELECT lower(trim(Entity)) AS K, MIN(trim(Entity)) AS Entity, MIN(NULLIF(trim(EntityGroup), '')) AS EntityGroup FROM Setup_Entity
                         WHERE NULLIF(trim(Entity), '') IS NOT NULL GROUP BY lower(trim(Entity))),
     us AS MATERIALIZED (SELECT COUNT(*) AS N FROM Entra_User_Current),
     ue AS MATERIALIZED (SELECT UserKey, IsGuest, Enabled, Entity FROM App_UserEntity),
     o AS MATERIALIZED (
         SELECT 'Application' AS OT, lower(i.ApplicationId) AS K, i.AppKey AS G, lower(i.AppId) AS AppId, i.DisplayName AS Name
         FROM App_InventoryBase i CROSS JOIN st WHERE i.ApplicationId IS NOT NULL AND (i.Origin = 'This tenant' OR st.AppEntityForOtherTenant = 1)
         UNION ALL
         SELECT 'Service principal', lower(i.ServicePrincipalId), i.AppKey, lower(i.AppId), i.DisplayName
         FROM App_InventoryBase i CROSS JOIN st WHERE i.ServicePrincipalId IS NOT NULL AND (i.Origin = 'This tenant' OR st.AppEntityForOtherTenant = 1)),
     exr AS MATERIALIZED (SELECT lower(trim(ObjectKey)) AS K, lower(replace(trim(ObjectType), ' ', '')) AS T, trim(Entity) AS Entity, NULLIF(trim(DecidedBy), '') AS DecidedBy,
                                 NULLIF(trim(DecidedOn), '') AS DecidedOn, NULLIF(trim(Note), '') AS Note, rowid AS Rid
                          FROM Setup_EntityException
                          WHERE NULLIF(trim(ObjectKey), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL
                            AND lower(replace(trim(ObjectType), ' ', '')) IN ('app', 'application', 'serviceprincipal')),
     ex AS MATERIALIZED (SELECT OT, K, Entity, DecidedBy, DecidedOn, Note FROM
                          (SELECT o.OT AS OT, o.K AS K, e.Entity AS Entity, e.DecidedBy AS DecidedBy, e.DecidedOn AS DecidedOn, e.Note AS Note,
                                  ROW_NUMBER() OVER (PARTITION BY o.OT, o.K ORDER BY CASE WHEN e.K = o.K THEN 0 ELSE 1 END, COALESCE(e.DecidedOn, '') DESC, e.Rid DESC) AS rn
                           FROM o JOIN exr e ON (e.K = o.K OR e.K = o.AppId)
                                              AND (e.T = 'app' OR (e.T = 'application' AND o.OT = 'Application') OR (e.T = 'serviceprincipal' AND o.OT = 'Service principal')))
                         WHERE rn = 1),
     mp AS MATERIALIZED (SELECT Kd, V, MIN(Entity) AS Entity FROM (
                           SELECT 'prefix' AS Kd, lower(trim(Value)) AS V, trim(Entity) AS Entity FROM Setup_EntityMap
                           WHERE lower(trim(Kind)) = 'appnameprefix' AND NULLIF(trim(Value), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL
                           UNION ALL
                           SELECT 'prefix', lower(trim(Value)), trim(Entity) FROM Setup_EntityMap
                           WHERE lower(trim(Kind)) = 'nameprefix' AND (SELECT AppEntityGroupPrefixes FROM st) = 1 AND NULLIF(trim(Value), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL
                           UNION ALL
                           SELECT 'contains', lower(trim(Value)), trim(Entity) FROM Setup_EntityMap
                           WHERE lower(trim(Kind)) = 'appnamecontains' AND NULLIF(trim(Value), '') IS NOT NULL AND NULLIF(trim(Entity), '') IS NOT NULL) GROUP BY Kd, V),
     nm AS MATERIALIZED (SELECT OT, K, Entity, Kd, V FROM
                          (SELECT o.OT AS OT, o.K AS K, m.Entity AS Entity, m.Kd AS Kd, m.V AS V,
                                  ROW_NUMBER() OVER (PARTITION BY o.OT, o.K ORDER BY length(m.V) DESC, m.Kd DESC, lower(m.Entity)) AS rn
                           FROM o JOIN mp m ON (m.Kd = 'prefix' AND substr(lower(o.Name), 1, length(m.V)) = m.V) OR (m.Kd = 'contains' AND instr(lower(o.Name), m.V) > 0))
                         WHERE rn = 1),
     ow AS MATERIALIZED (SELECT o.G AS G, lower(a.OwnerId) AS P, lower(COALESCE(a.OwnerType, '')) AS T
                         FROM Entra_ApplicationOwner_Current a JOIN o ON o.OT = 'Application' AND o.K = lower(a.ApplicationId) WHERE a.OwnerId IS NOT NULL
                         UNION
                         SELECT o.G, lower(s.OwnerId), lower(COALESCE(s.OwnerType, ''))
                         FROM Entra_ServicePrincipalOwner_Current s JOIN o ON o.OT = 'Service principal' AND o.K = lower(s.ServicePrincipalId) WHERE s.OwnerId IS NOT NULL),
     oc AS MATERIALIZED (SELECT G, COUNT(*) AS N, SUM(CASE WHEN T = 'user' THEN 0 ELSE 1 END) AS NonUser FROM ow GROUP BY G),
     vs AS MATERIALIZED (SELECT o.G AS G, SUM(CASE WHEN v.State = 'NotFound' THEN 0 ELSE 1 END) AS Ok
                         FROM o JOIN (SELECT 'Application' AS OT, lower(ApplicationId) AS K, State FROM Entra_ApplicationOwnerVisit_Current
                                      UNION ALL SELECT 'Service principal', lower(ServicePrincipalId), State FROM Entra_ServicePrincipalOwnerVisit_Current) v ON v.OT = o.OT AND v.K = o.K
                         GROUP BY o.G),
     pv AS MATERIALIZED (SELECT ow.G AS G, ue.Entity AS Entity FROM ow LEFT JOIN ue ON ue.UserKey = ow.P
                         WHERE ow.T = 'user' AND (ue.UserKey IS NULL OR ((ue.IsGuest = 0 OR (SELECT CountGuests FROM st) = 1) AND (ue.Enabled = 1 OR (SELECT CountDisabled FROM st) = 1)))),
     vt AS MATERIALIZED (SELECT G, MIN(Entity) AS E, COUNT(*) AS Wt FROM pv WHERE Entity IS NOT NULL GROUP BY G, lower(Entity)),
     nc AS MATERIALIZED (SELECT G, COUNT(*) AS N FROM pv WHERE Entity IS NULL GROUP BY G),
     rk AS MATERIALIZED (SELECT G, E, Wt, ROW_NUMBER() OVER (PARTITION BY G ORDER BY Wt DESC, lower(E)) AS rn, MAX(Wt) OVER (PARTITION BY G) AS Mx, SUM(Wt) OVER (PARTITION BY G) AS W FROM vt),
     rk2 AS MATERIALIZED (SELECT G, E, Wt, rn, W, SUM(CASE WHEN Wt = Mx THEN 1 ELSE 0 END) OVER (PARTITION BY G) AS NTop FROM rk),
     tp AS MATERIALIZED (SELECT a.G AS G, a.E AS E1, a.Wt AS Wt1, b.E AS E2, a.W AS W, a.NTop AS NTop FROM rk2 a LEFT JOIN rk2 b ON b.G = a.G AND b.rn = 2 WHERE a.rn = 1),
     mj AS MATERIALIZED (
         SELECT t.G AS G, t.W AS W, t.E1 AS E1, t.Wt1 AS Wt1, COALESCE(n.N, 0) + COALESCE(c.NonUser, 0) AS NC,
                CASE WHEN t.W = 1 AND st.AppEntitySoleOwner = 1 THEN 1 ELSE 0 END AS IsSole,
                CASE WHEN t.W = 1 AND st.AppEntitySoleOwner = 1 THEN NULL
                     WHEN t.W < st.AppEntityMinOwners THEN 'only ' || t.W || ' owner' || CASE WHEN t.W = 1 THEN '' ELSE 's' END || ' counted, minimum ' || st.AppEntityMinOwners
                     WHEN t.NTop > 1 THEN 'tie between ' || t.E1 || ' and ' || t.E2 || CASE WHEN t.NTop > 2 THEN ' and ' || (t.NTop - 2) || ' more' ELSE '' END
                     WHEN st.MajorityMode = 'Majority' AND 100.0 * t.Wt1 / t.W > st.MajorityMinShare THEN NULL
                     WHEN st.MajorityMode = 'Plurality' AND 100.0 * t.Wt1 / t.W >= st.MajorityMinShare THEN NULL
                     ELSE 'no ' || lower(st.MajorityMode) || ': ' || t.E1 || ' ' || t.Wt1 || ' of ' || t.W || ' counted (' || CAST(ROUND(100.0 * t.Wt1 / t.W) AS INTEGER) || '%)' END AS Why
         FROM tp t CROSS JOIN st LEFT JOIN nc n ON n.G = t.G LEFT JOIN oc c ON c.G = t.G),
     f AS (SELECT o.OT AS OT, o.K AS K, o.Name AS Name, ex.Entity AS ExE, ex.DecidedBy AS DecidedBy, ex.DecidedOn AS DecidedOn, ex.Note AS Note,
                  nm.Entity AS NmE, nm.Kd AS Kd, nm.V AS V,
                  mj.G AS MjG, mj.IsSole AS IsSole, mj.Why AS Why, mj.E1 AS E1, mj.Wt1 AS Wt1, mj.W AS W, mj.NC AS NC,
                  CASE WHEN mj.G IS NOT NULL AND mj.Why IS NULL THEN mj.E1 END AS OwE,
                  COALESCE(vs.Ok, 0) AS VisitOk, oc.N AS Owners, (SELECT N FROM us) AS Users, COALESCE(oc.NonUser, 0) AS NonUser
           FROM o
           LEFT JOIN ex ON ex.OT = o.OT AND ex.K = o.K
           LEFT JOIN nm ON nm.OT = o.OT AND nm.K = o.K
           LEFT JOIN mj ON mj.G = o.G
           LEFT JOIN vs ON vs.G = o.G
           LEFT JOIN oc ON oc.G = o.G),
     g AS (SELECT f.*, COALESCE(f.ExE, f.NmE, f.OwE) AS Raw,
                  CASE WHEN f.ExE IS NOT NULL THEN 1
                       WHEN f.NmE IS NOT NULL THEN 5
                       WHEN f.VisitOk = 0 THEN 7
                       WHEN f.OwE IS NOT NULL THEN CASE WHEN f.IsSole = 1 THEN 3 ELSE 4 END
                       WHEN f.MjG IS NOT NULL THEN 6
                       ELSE 7 END AS Rank,
                  CASE WHEN f.VisitOk = 0 THEN 'Owners not collected'
                       WHEN f.Owners IS NULL THEN 'No owner'
                       WHEN f.Users = 0 THEN 'Entity dimension not installed'
                       ELSE 'No owner with an entity' END AS Why7
           FROM f)
SELECT 'apps' AS Pack, g.OT AS ObjectType, g.K AS ObjectKey, COALESCE(g.Name, g.K) AS ObjectName,
       CASE WHEN g.Rank <= 5 THEN COALESCE(se.Entity, g.Raw) END AS Entity,
       CASE WHEN g.Rank <= 5 THEN se.EntityGroup END AS EntityGroup,
       CASE g.Rank WHEN 1 THEN '1 Set explicitly' WHEN 3 THEN '3 Inherited' WHEN 4 THEN '4 By majority' WHEN 5 THEN '5 By name' WHEN 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS Confidence,
       CASE g.Rank WHEN 1 THEN 'Setup_EntityException' WHEN 3 THEN 'Owners (sole owner)' WHEN 4 THEN 'Owners'
                   WHEN 5 THEN CASE g.Kd WHEN 'contains' THEN 'Name pattern' ELSE 'Name prefix' END
                   WHEN 6 THEN 'Owners' ELSE g.Why7 END AS Source,
       CASE g.Rank
            WHEN 1 THEN 'decided' || COALESCE(' by ' || g.DecidedBy, '') || COALESCE(' on ' || g.DecidedOn, '') || COALESCE(': ' || g.Note, '')
            WHEN 3 THEN 'one owner only: verify; sole counted owner: ' || g.E1 || CASE WHEN g.NC > 0 THEN ', ' || g.NC || ' not counted' ELSE '' END
            WHEN 4 THEN g.E1 || ' ' || g.Wt1 || ' of ' || g.W || ' counted (' || CAST(ROUND(100.0 * g.Wt1 / g.W) AS INTEGER) || '%)' || CASE WHEN g.NC > 0 THEN ', ' || g.NC || ' not counted' ELSE '' END
            WHEN 5 THEN 'name ' || CASE g.Kd WHEN 'contains' THEN 'contains ' ELSE 'starts with ' END || g.V
            WHEN 6 THEN g.Why || CASE WHEN g.NC > 0 THEN ', ' || g.NC || ' not counted' ELSE '' END
            ELSE CASE g.Why7
                      WHEN 'Owners not collected' THEN 'owners not collected: the owner visit has not read this object'
                      WHEN 'No owner' THEN 'the owner visit found no owner'
                      WHEN 'Entity dimension not installed' THEN 'entity dimension not installed: no directory users have landed, so the owners cannot be resolved'
                      ELSE g.Owners || ' owner' || CASE WHEN g.Owners = 1 THEN '' ELSE 's' END || ', none with an entity that counts' END END AS Detail,
       CASE WHEN g.Rank <= 5 THEN COALESCE(se.EntityGroup, '(no group)') WHEN g.Rank = 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS EntityGroupLabel,
       CASE WHEN g.Rank <= 5 THEN COALESCE(se.Entity, g.Raw) WHEN g.Rank = 6 THEN '6 Unmapped' ELSE '7 Unknown' END AS EntityLabel
FROM g LEFT JOIN se ON se.K = lower(trim(g.Raw));

-- One row per app (App_Inventory row) with its entity, for reports. From App_ObjectEntity: the row of the application or of its service principal, the stronger
-- confidence (lower number) when they differ (they differ only by an exception or a name that matches one of them).
--   EntityLabel  what to show: the entity; else 'Unmapped'; 'entity dimension not installed' (no directory users landed); 'Unknown (owners not collected)',
--                'Unknown (no owner)', 'Unknown (no owner with an entity)'; 'Not in scope (other tenant or Microsoft app)' for an app with no entity row (AppEntityForOtherTenant = 0).
--   EntityConfidence, EntitySource, EntityDetail  the Confidence, Source and Detail of the contract row (empty when the app has none).
--   EntityGroupLabel  (last column) never NULL: the entity's group; '(no group)' for an entity with none; else the same words as EntityLabel (docs\entity-dimension.md, 'Words for no entity').
DROP VIEW IF EXISTS App_Entity;
CREATE VIEW App_Entity AS
WITH iv AS MATERIALIZED (SELECT AppKey, AppId, DisplayName, AppLabel, Origin, AppType, lower(ApplicationId) AS AK, lower(ServicePrincipalId) AS SK FROM App_InventoryBase),
     ee AS MATERIALIZED (
         SELECT i.AppKey AS AppKey, e.Entity AS Entity, e.EntityGroup AS EntityGroup, e.Confidence AS Confidence, e.Source AS Source, e.Detail AS Detail,
                ROW_NUMBER() OVER (PARTITION BY i.AppKey ORDER BY CAST(substr(e.Confidence, 1, 1) AS INTEGER), e.ObjectType) AS rn
         FROM (SELECT AppKey, AK AS K, 'Application' AS OT FROM iv WHERE AK IS NOT NULL UNION ALL SELECT AppKey, SK, 'Service principal' FROM iv WHERE SK IS NOT NULL) i
         JOIN App_ObjectEntity e ON e.ObjectKey = i.K AND e.ObjectType = i.OT)
SELECT iv.AppId AS AppId, iv.DisplayName AS Name, iv.Origin AS Origin, iv.AppType AS AppType,
       ee.Entity AS Entity, ee.EntityGroup AS EntityGroup,
       CASE WHEN ee.AppKey IS NULL THEN 'Not in scope (other tenant or Microsoft app)'
            WHEN ee.Entity IS NOT NULL THEN ee.Entity
            WHEN ee.Source = 'Entity dimension not installed' THEN 'entity dimension not installed'
            WHEN ee.Confidence LIKE '6%' THEN 'Unmapped'
            ELSE 'Unknown (' || lower(ee.Source) || ')' END AS EntityLabel,
       ee.Confidence AS EntityConfidence, ee.Source AS EntitySource, ee.Detail AS EntityDetail,
       iv.AppLabel AS AppLabel, iv.AppKey AS AppKey,
       CASE WHEN ee.AppKey IS NULL THEN 'Not in scope (other tenant or Microsoft app)'
            WHEN ee.EntityGroup IS NOT NULL THEN ee.EntityGroup
            WHEN ee.Entity IS NOT NULL THEN '(no group)'
            WHEN ee.Source = 'Entity dimension not installed' THEN 'entity dimension not installed'
            WHEN ee.Confidence LIKE '6%' THEN 'Unmapped'
            ELSE 'Unknown (' || lower(ee.Source) || ')' END AS EntityGroupLabel
FROM iv LEFT JOIN ee ON ee.AppKey = iv.AppKey AND ee.rn = 1;

-- The findings of App_Action with what a report needs to relate them to an app: exactly the rows and keys of App_Action, plus
--   AppId (the application id; empty for a finding of a principal that is not in the inventory), RuleTitle (App_Rule.Title), ObjectKind (App_Inventory.Kind: 'Application and service
--   principal', 'Application only', 'Service principal only'), Origin, AppType ('Not in the inventory' for such a principal), Tier (App_Tier; empty when the object has none),
--   Entity, EntityGroup, EntityLabel, EntityConfidence (App_Entity), AppLabel, AppKey, then at the end TierLabel (never NULL: the tier, else why there is none: 'Not rated: holds no permission or role',
--   'Not rated: permissions not collected', 'Not rated: no service principal here', 'Not rated: Microsoft first-party application', 'Not rated: not in the inventory') and EntityGroupLabel (as App_Entity).
DROP VIEW IF EXISTS App_ActionDetail;
CREATE VIEW App_ActionDetail AS
WITH iv AS MATERIALIZED (SELECT AppKey, AppId, AppLabel, Kind, Origin, AppType, lower(ServicePrincipalId) AS SpKey FROM App_InventoryBase),
     tr AS MATERIALIZED (SELECT SpKey, Tier, TierLabel FROM App_Tier),
     en AS MATERIALIZED (SELECT AppKey, MIN(Entity) AS Entity, MIN(EntityGroup) AS EntityGroup, MIN(EntityLabel) AS EntityLabel, MIN(EntityConfidence) AS EntityConfidence, MIN(EntityGroupLabel) AS EntityGroupLabel FROM App_Entity GROUP BY AppKey)
SELECT f.Pack AS Pack, f.Rule AS Rule, f.Priority AS Priority, f.ObjectType AS ObjectType, f.ObjectKey AS ObjectKey, f.ObjectName AS ObjectName, f.Detail AS Detail, f.WhatToDo AS WhatToDo,
       COALESCE(iv.AppId, f.AppId) AS AppId, rl.Title AS RuleTitle, iv.Kind AS ObjectKind, COALESCE(iv.Origin, 'Unknown') AS Origin, COALESCE(iv.AppType, 'Not in the inventory') AS AppType,
       tr.Tier AS Tier,
       en.Entity AS Entity, en.EntityGroup AS EntityGroup, COALESCE(en.EntityLabel, 'Not in the inventory') AS EntityLabel, en.EntityConfidence AS EntityConfidence,
       COALESCE(iv.AppLabel, f.ObjectName) AS AppLabel, f.AppKey AS AppKey,
       COALESCE(tr.TierLabel, CASE WHEN iv.AppKey IS NULL THEN 'Not rated: not in the inventory'
                                   WHEN iv.SpKey IS NULL THEN 'Not rated: no service principal here'
                                   WHEN iv.Origin = 'Microsoft first-party' THEN 'Not rated: Microsoft first-party application'
                                   ELSE 'Not rated: origin not known' END) AS TierLabel,
       CASE WHEN en.AppKey IS NULL THEN 'Not in the inventory' ELSE en.EntityGroupLabel END AS EntityGroupLabel
FROM App_Finding f
LEFT JOIN iv ON iv.AppKey = f.AppKey
LEFT JOIN App_RuleBase rl ON rl.Rule = f.Rule
LEFT JOIN tr ON tr.SpKey = iv.SpKey
LEFT JOIN en ON en.AppKey = f.AppKey
WHERE f.Accepted = 0;

-- The app dimension of the pack: exactly ONE row per AppKey, and every AppKey that any other view of the pack carries is here. Reports key on AppKey and show AppLabel.
--   AppKey  the key: the application id in lower case; when an app has none, 'sp:' + its service principal object id, or 'app:' + its application object id (lower case).
--           Never empty. A principal that is known only by its object id (a grant or role assignment of a principal that is not in the inventory) is 'sp:<id>'.
--   AppId, ApplicationId, ServicePrincipalId  as in App_Inventory; empty when not known (a client that is not in the inventory has only what the grant or role told).
--   Name, AppLabel, AppType, Origin  from App_Inventory. For a key that is not in the inventory (ClientKnown 0): AppType 'Not in the inventory', Origin 'Unknown', Name and AppLabel the
--           text 'Not in the inventory (deleted or not readable)' and the short id (for a credential holder or a change row: its name and '(not in the inventory)').
--   ClientKnown  1 = in App_Inventory, 0 = seen only in a permission, directory role, credential or change row.
DROP VIEW IF EXISTS App_Client;
CREATE VIEW App_Client AS
SELECT AppKey, AppId, ApplicationId, ServicePrincipalId, DisplayName AS Name, AppLabel, AppType, Origin, 1 AS ClientKnown FROM App_InventoryBase
UNION ALL
SELECT u.AppKey, MIN(u.AppId), NULL, MIN(u.SpId), MIN(u.Label), MIN(u.Label), 'Not in the inventory', 'Unknown', 0
FROM (SELECT AppKey, ClientAppId AS AppId, ClientServicePrincipalId AS SpId, ClientLabel AS Label FROM App_Permission WHERE ClientKnown = 0
      UNION ALL SELECT AppKey, AppId, PrincipalId, ClientLabel FROM App_DirectoryRole WHERE ClientKnown = 0
      UNION ALL SELECT AppKey, AppId, CASE WHEN HolderKind = 'Service principal' THEN HolderId END, COALESCE(Name, 'Credential holder') || ' (not in the inventory)' FROM App_Credential
      UNION ALL SELECT AppKey, AppId, CASE WHEN Subject <> 'Application' THEN ObjectId END, COALESCE(Name, 'Object') || ' (not in the inventory)' FROM App_Change) u
WHERE u.AppKey IS NOT NULL AND u.AppKey NOT IN (SELECT AppKey FROM App_InventoryBase)
GROUP BY u.AppKey;

-- Which rules go quiet or get less certain when an input is not collected (App_Coverage.Affects, one row per rule instead of a list).
--   Input  as in App_Coverage; Rule the rule code, RuleTitle its title (App_Rule); Ord and Seq keep the order of App_Coverage and of the list.
DROP VIEW IF EXISTS App_CoverageRule;
CREATE VIEW App_CoverageRule AS
WITH m(Ord, Input, Rule, Seq) AS (VALUES
         (3, 'Owners of applications', 'NOOWNER', 1), (3, 'Owners of applications', 'OWNERSDISABLED', 2), (3, 'Owners of applications', 'HIGHNOOWNER', 3), (3, 'Owners of applications', 'SOLEOWNERHIGH', 4),
         (4, 'Owners of service principals', 'HIGHNOOWNER', 1), (4, 'Owners of service principals', 'SOLEOWNERHIGH', 2),
         (5, 'Application permissions held', 'HIGHPRIV', 1), (5, 'Application permissions held', 'SECRETONHIGH', 2), (5, 'Application permissions held', 'HIGHNOOWNER', 3),
         (5, 'Application permissions held', 'HIGHUNUSED', 4), (5, 'Application permissions held', 'SOLEOWNERHIGH', 5), (5, 'Application permissions held', 'THIRDPARTYHIGH', 6),
         (5, 'Application permissions held', 'GRANTNOTREQUESTED', 7), (5, 'Application permissions held', 'UNKNOWNCLIENT', 8),
         (6, 'Delegated grants', 'HIGHPRIV', 1), (6, 'Delegated grants', 'SECRETONHIGH', 2), (6, 'Delegated grants', 'HIGHNOOWNER', 3), (6, 'Delegated grants', 'HIGHUNUSED', 4),
         (6, 'Delegated grants', 'SOLEOWNERHIGH', 5), (6, 'Delegated grants', 'GRANTNOTREQUESTED', 6), (6, 'Delegated grants', 'UNKNOWNCLIENT', 7),
         (7, 'Directory roles', 'HIGHPRIV', 1), (7, 'Directory roles', 'SECRETONHIGH', 2), (7, 'Directory roles', 'HIGHNOOWNER', 3), (7, 'Directory roles', 'HIGHUNUSED', 4),
         (7, 'Directory roles', 'SOLEOWNERHIGH', 5), (7, 'Directory roles', 'UNKNOWNCLIENT', 6), (7, 'Directory roles', 'WIDEOWNERSHIP', 7),
         (3, 'Owners of applications', 'WIDEOWNERSHIP', 5), (4, 'Owners of service principals', 'WIDEOWNERSHIP', 3), (10, 'Groups and their members', 'WIDEOWNERSHIP', 1),
         (8, 'Token activity', 'UNUSED', 1), (8, 'Token activity', 'HIGHUNUSED', 2), (8, 'Token activity', 'UNUSEDLIVECRED', 3),
         (9, 'Permission names', 'HIGHPRIV', 1), (9, 'Permission names', 'SECRETONHIGH', 2), (9, 'Permission names', 'HIGHNOOWNER', 3), (9, 'Permission names', 'HIGHUNUSED', 4),
         (9, 'Permission names', 'SOLEOWNERHIGH', 5), (9, 'Permission names', 'THIRDPARTYHIGH', 6))
SELECT m.Input AS Input, m.Rule AS Rule, r.Title AS RuleTitle, m.Ord AS Ord, m.Seq AS Seq FROM m JOIN App_RuleBase r ON r.Rule = m.Rule
UNION ALL
SELECT i.Input, r.Rule, r.Title, i.Ord, ROW_NUMBER() OVER (PARTITION BY i.Ord ORDER BY r.Rule)
FROM (SELECT 1 AS Ord, 'Applications' AS Input UNION ALL SELECT 2, 'Service principals') i CROSS JOIN App_RuleBase r;

-- ======================================================================================================================================
-- The report asks (docs\field-guide\report-apps.md, "What the report asks of the engine"): people, usage, redirect addresses, consent, field changes,
-- status and verdict, compliance. Words, classes and states are made here; a front end maps and lays them out.
-- ======================================================================================================================================

-- The people of the directory, with their attributes from the users feed (graph-users), kept: one row per user of the feed (every owner, consenter and business owner is a user of it). The views of owners, consent and notes join it; a person who is not in it has no row here (the views that join say 'Not collected' or 'Not found').
--   PersonKey the user's object id in lower case. PersonLabel display name, else user principal name. Department, Office (officeLocation), ManagerLabel (display name of the manager, else the manager's
--   user principal name; NULL = the user has no manager recorded). AccountState 'Active' or 'Disabled'. IsGuest 1 for a guest. Entity: the person's entity as the entity dimension decides it (App_UserEntity); NULL when it is not resolved.
--   NameAmbiguous 1 when more than one account of the users feed carries the same display name (case and spaces at the ends ignored): decided on ALL directory users, not only on owners.
--   Manager IS collected: graph-users expands the manager of every user (ManagerId, ManagerUserPrincipalName, ManagerDisplayName, ManagerMail).
DROP VIEW IF EXISTS App_Person;
CREATE VIEW App_Person AS
WITH us AS MATERIALIZED (
         SELECT lower(u.Id) AS K, u.DisplayName, u.UserPrincipalName, u.Department, u.OfficeLocation, u.ManagerDisplayName, u.ManagerUserPrincipalName, u.ManagerId, u.AccountEnabled, u.UserType
         FROM Entra_User_Current u WHERE u.Id IS NOT NULL),
     dn AS MATERIALIZED (
         SELECT lower(trim(DisplayName)) AS K, COUNT(*) AS N FROM Entra_User_Current WHERE NULLIF(trim(DisplayName), '') IS NOT NULL GROUP BY lower(trim(DisplayName)))
SELECT us.K AS PersonKey, COALESCE(NULLIF(trim(us.DisplayName), ''), NULLIF(trim(us.UserPrincipalName), ''), substr(us.K, 1, 8) || ' (name not readable)') AS PersonLabel,
       us.UserPrincipalName AS UserPrincipalName, NULLIF(trim(us.Department), '') AS Department, NULLIF(trim(us.OfficeLocation), '') AS Office,
       COALESCE(NULLIF(trim(us.ManagerDisplayName), ''), NULLIF(trim(us.ManagerUserPrincipalName), '')) AS ManagerLabel,
       CASE WHEN lower(CAST(us.AccountEnabled AS TEXT)) IN ('0', 'false') THEN 'Disabled' ELSE 'Active' END AS AccountState,
       CASE WHEN lower(COALESCE(trim(us.UserType), '')) = 'guest' THEN 1 ELSE 0 END AS IsGuest,
       ue.Entity AS Entity,
       CASE WHEN COALESCE(dn.N, 0) > 1 THEN 1 ELSE 0 END AS NameAmbiguous
FROM us
LEFT JOIN dn ON dn.K = lower(trim(us.DisplayName))
LEFT JOIN App_UserEntity ue ON ue.UserKey = us.K;

-- Consent in words: one row per delegated permission granted (App_Permission, GrantKind Delegated) with who consented, when it was first seen, and its tier.
--   ConsentKind     'Admin consent for the whole organisation' (ConsentType AllPrincipals) or 'Consent by one user' (Principal).
--   ConsentPrincipal*  the user who consented (Principal only): label, user principal name, department, entity (App_Person). ConsentPrincipalState says why a cell is empty: 'Admin consent: no single user',
--                   'Collected', 'Not collected (users feed has no rows)' or 'Not in the users feed' (the user was deleted, or the feed does not have them).
--   FirstSeenUtc    the end of the first stored load of graph-oauth2-grants in which this grant (client, resource, consent type, user and scope name) was seen. FirstSeenKind 'First load in the store' says
--                   the grant was already there when the store's history begins (it may be older: the engine keeps loads for its retention time); 'Seen first at this load' says it appeared later.
--   Tier, Class, TierSource  as App_Permission.
DROP VIEW IF EXISTS App_Consent;
CREATE VIEW App_Consent AS
WITH g AS MATERIALIZED (SELECT * FROM App_Permission WHERE GrantKind = 'Delegated'),
     ls AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'graph-oauth2-grants' AND Status = 'Complete'),
     raw AS MATERIALIZED (
         SELECT clientId AS C, resourceId AS R, COALESCE(consentType, '') AS T, COALESCE(principalId, '') AS P, COALESCE(scope, '') AS S, MIN(_LoadId) AS L
         FROM Entra_OAuth2Grant WHERE _LoadId IN (SELECT LoadId FROM ls) GROUP BY clientId, resourceId, COALESCE(consentType, ''), COALESCE(principalId, ''), COALESCE(scope, '')),
     fs AS MATERIALIZED (
         SELECT lower(raw.C) || '|' || lower(raw.R) || '|' || lower(raw.T) || '|' || lower(raw.P) || '|' || lower(trim(p.value)) AS K, MIN(raw.L) AS L
         FROM raw, json_each('["' || replace(replace(trim(raw.S), '"', ''), ' ', '","') || '"]') p WHERE trim(p.value) <> '' GROUP BY 1),
     first AS MATERIALIZED (SELECT MIN(LoadId) AS L FROM ls),
     uf AS MATERIALIZED (SELECT COUNT(*) AS N FROM Entra_User_Current)
SELECT g.ClientServicePrincipalId AS ClientServicePrincipalId, g.ClientAppId AS ClientAppId, g.ClientName AS ClientName, g.ClientLabel AS ClientLabel, g.AppKey AS AppKey,
       g.ResourceName AS ResourceName, g.Permission AS Permission, g.Tier AS Tier, g.Class AS Class, g.TierSource AS TierSource, g.ConsentType AS ConsentType,
       CASE g.ConsentType WHEN 'AllPrincipals' THEN 'Admin consent for the whole organisation' WHEN 'Principal' THEN 'Consent by one user' ELSE NULL END AS ConsentKind,
       g.PrincipalId AS PrincipalId, p.PersonLabel AS ConsentPrincipalLabel, p.UserPrincipalName AS ConsentPrincipalUpn, p.Department AS ConsentPrincipalDepartment, p.Entity AS ConsentPrincipalEntity,
       CASE WHEN g.ConsentType = 'AllPrincipals' OR NULLIF(trim(g.PrincipalId), '') IS NULL THEN 'Admin consent: no single user'
            WHEN p.PersonKey IS NOT NULL THEN 'Collected'
            WHEN uf.N = 0 THEN 'Not collected (users feed has no rows)' ELSE 'Not in the users feed' END AS ConsentPrincipalState,
       (SELECT EndedUtc FROM ls WHERE ls.LoadId = fs.L) AS FirstSeenUtc,
       CASE WHEN fs.L IS NULL THEN NULL WHEN fs.L = (SELECT L FROM first) THEN 'First load in the store' ELSE 'Seen first at this load' END AS FirstSeenKind
FROM g
CROSS JOIN uf
LEFT JOIN App_Person p ON p.PersonKey = lower(g.PrincipalId) AND g.ConsentType = 'Principal'
LEFT JOIN fs ON fs.K = lower(g.ClientServicePrincipalId) || '|' || lower(g.ResourceServicePrincipalId) || '|' || lower(COALESCE(g.ConsentType, '')) || '|' || lower(COALESCE(g.PrincipalId, '')) || '|' || lower(g.Permission);

-- Delegated grants per application: one row per client app with grants. AdminConsentGrants (consent for the whole organisation), UserConsentGrants (consent by one user), Consenters (distinct users who consented),
-- Permissions (distinct permission names), Tier01Grants (grants of Tier 0 or Tier 1).
DROP VIEW IF EXISTS App_ConsentByApp;
CREATE VIEW App_ConsentByApp AS
SELECT AppKey, MIN(ClientLabel) AS AppLabel, MIN(ClientAppId) AS AppId,
       SUM(CASE WHEN ConsentType = 'AllPrincipals' THEN 1 ELSE 0 END) AS AdminConsentGrants,
       SUM(CASE WHEN ConsentType = 'Principal' THEN 1 ELSE 0 END) AS UserConsentGrants,
       COUNT(DISTINCT CASE WHEN ConsentType = 'Principal' THEN lower(PrincipalId) END) AS Consenters,
       COUNT(DISTINCT lower(Permission)) AS Permissions,
       SUM(CASE WHEN Tier IN ('Tier 0', 'Tier 1') THEN 1 ELSE 0 END) AS Tier01Grants
FROM App_Consent WHERE AppKey IS NOT NULL GROUP BY AppKey;

-- Delegated grants per consenting user: one row per user who consented to something. Apps (distinct client apps), Grants (permission grants), Tier01Grants. ConsentPrincipalState as in App_Consent.
DROP VIEW IF EXISTS App_ConsentByUser;
CREATE VIEW App_ConsentByUser AS
SELECT lower(PrincipalId) AS PersonKey, MIN(COALESCE(ConsentPrincipalLabel, PrincipalId)) AS PersonLabel, MIN(ConsentPrincipalUpn) AS UserPrincipalName, MIN(ConsentPrincipalDepartment) AS Department,
       MIN(ConsentPrincipalEntity) AS Entity, MIN(ConsentPrincipalState) AS ConsentPrincipalState,
       COUNT(DISTINCT AppKey) AS Apps, COUNT(*) AS Grants, SUM(CASE WHEN Tier IN ('Tier 0', 'Tier 1') THEN 1 ELSE 0 END) AS Tier01Grants
FROM App_Consent WHERE ConsentType = 'Principal' AND NULLIF(trim(PrincipalId), '') IS NOT NULL GROUP BY lower(PrincipalId);

-- One row per redirect address of an application registration (Entra_ApplicationRedirectUri, all three platforms).
--   RedirectKind 'web', 'spa' or 'public client' (the platform the address is registered under). Scheme: the part before ://.
--   IsWildcard 1 when the address contains a *.  IsHttp 1 when it starts with http:// and is not a localhost address.  IsLocalhost 1 for localhost, 127.0.0.1 and [::1].  IsCustomScheme 1 when the scheme is not http or https (an app link such as myapp://).
DROP VIEW IF EXISTS App_Redirect;
CREATE VIEW App_Redirect AS
SELECT i.AppKey AS AppKey, i.AppLabel AS AppLabel, r.ApplicationId AS ApplicationId, r.AppId AS AppId, i.Origin AS Origin,
       CASE lower(COALESCE(r.Platform, '')) WHEN 'web' THEN 'web' WHEN 'spa' THEN 'spa' WHEN 'publicclient' THEN 'public client' ELSE COALESCE(r.Platform, 'other') END AS RedirectKind,
       r.RedirectUri AS RedirectUri,
       CASE WHEN instr(r.RedirectUri, '://') > 0 THEN lower(substr(r.RedirectUri, 1, instr(r.RedirectUri, '://') - 1)) END AS Scheme,
       CASE WHEN instr(r.RedirectUri, '*') > 0 THEN 1 ELSE 0 END AS IsWildcard,
       CASE WHEN lower(r.RedirectUri) LIKE 'http://%' AND lower(r.RedirectUri) NOT LIKE '%://localhost%' AND lower(r.RedirectUri) NOT LIKE '%://127.0.0.1%' AND lower(r.RedirectUri) NOT LIKE '%://[::1]%' THEN 1 ELSE 0 END AS IsHttp,
       CASE WHEN lower(r.RedirectUri) LIKE '%://localhost%' OR lower(r.RedirectUri) LIKE '%://127.0.0.1%' OR lower(r.RedirectUri) LIKE '%://[::1]%' THEN 1 ELSE 0 END AS IsLocalhost,
       CASE WHEN instr(r.RedirectUri, '://') > 0 AND lower(substr(r.RedirectUri, 1, instr(r.RedirectUri, '://') - 1)) NOT IN ('http', 'https') THEN 1 ELSE 0 END AS IsCustomScheme,
       -- The four flags in words (the last columns, <Flag>Label as in App_Inventory): 'Yes' (1), 'No' (0), 'Not known' (empty; a landed address always has all four flags, so it is never empty).
       CASE WHEN instr(r.RedirectUri, '*') > 0 THEN 'Yes' ELSE 'No' END AS IsWildcardLabel,
       CASE WHEN lower(r.RedirectUri) LIKE 'http://%' AND lower(r.RedirectUri) NOT LIKE '%://localhost%' AND lower(r.RedirectUri) NOT LIKE '%://127.0.0.1%' AND lower(r.RedirectUri) NOT LIKE '%://[::1]%' THEN 'Yes' ELSE 'No' END AS IsHttpLabel,
       CASE WHEN lower(r.RedirectUri) LIKE '%://localhost%' OR lower(r.RedirectUri) LIKE '%://127.0.0.1%' OR lower(r.RedirectUri) LIKE '%://[::1]%' THEN 'Yes' ELSE 'No' END AS IsLocalhostLabel,
       CASE WHEN instr(r.RedirectUri, '://') > 0 AND lower(substr(r.RedirectUri, 1, instr(r.RedirectUri, '://') - 1)) NOT IN ('http', 'https') THEN 'Yes' ELSE 'No' END AS IsCustomSchemeLabel
FROM Entra_ApplicationRedirectUri_Current r
LEFT JOIN App_InventoryBase i ON i.ApplicationId = r.ApplicationId COLLATE NOCASE
WHERE r.RedirectUri IS NOT NULL AND trim(r.RedirectUri) <> '';

-- The facts of an application's usage, owners and credentials (everything of App_Usage that does not read the findings, the high-class grants or the tiers): App_Usage is this view plus those columns. Read by App_Control, so that the control view stays light to plan.
DROP VIEW IF EXISTS App_UsageFlag;
CREATE VIEW App_UsageFlag AS
-- Each input is read ONCE (SQLite 3.54.1 expands a view or a common table expression again at every mention, and a page that reads this view twice would pay twice): the settings, the activity feed's own as-of
-- and the data date are one row (cx), read once and carried on the row of an application as CxN, CxRec, CxMem, CxRows, CxAsOf, CxRef (the as-of the days are counted to, else the data date) and the data date itself;
-- the owner status of both holders is one read (os); the five class labels are a CASE, not a lookup in a list.
WITH cx AS MATERIALIZED (SELECT st.N AS N, st.Rec AS Rec, st.Mem AS Mem, feed.Nrows AS Nrows, feed.AsOf AS AsOf, COALESCE(feed.AsOf, dd.D) AS Ref, dd.D AS DD
                         FROM (SELECT UnusedDays AS N, MIN(UsageRecentDays, UnusedDays) AS Rec, SignInMemoryDays AS Mem FROM App_Setting) st
                         CROSS JOIN (SELECT COUNT(*) AS Nrows, (SELECT MAX(EndedUtc) FROM Load WHERE Feed = 'graph-app-signin-activity' AND Status = 'Complete') AS AsOf FROM Entra_AppSignInActivity_Current) feed
                         CROSS JOIN (SELECT DataDateUtc AS D FROM App_DataDate) dd),
     sg AS MATERIALIZED (SELECT lower(AppId) AS K, MAX(NULLIF(LastSignInDateTime, '')) AS Lst, MAX(NULLIF(DelegatedClientLastSignIn, '')) AS DC, MAX(NULLIF(DelegatedResourceLastSignIn, '')) AS DR,
                                MAX(NULLIF(AppAuthClientLastSignIn, '')) AS AC, MAX(NULLIF(AppAuthResourceLastSignIn, '')) AS AR
                         FROM Entra_AppSignInActivity_Current GROUP BY lower(AppId)),
     cr AS MATERIALIZED (SELECT AppKey, SUM(Expired) AS Exp, SUM(ExpiresIn30) AS E30, SUM(ExpiresInWindow) AS EW, SUM(CASE WHEN Expired = 0 THEN 1 ELSE 0 END) AS Vld, SUM(CASE WHEN Origin = 'This tenant' AND ExpiresInWindow = 1 THEN 1 ELSE 0 END) AS EWT, MAX(CASE WHEN Expired = 1 THEN EndDateTime END) AS LastEnd FROM App_Credential GROUP BY AppKey),
     -- The owner status of both holders and the active owners come from ONE read of App_OwnerStatus joined to the owner rows of the two owner tables (not through App_Owner, which also reads the people, the names and the status again):
     -- OwnerState of an owner row is the same word App_Owner gives it from AccountEnabled (Disabled, Active, else Not known), and only owner rows with an OwnerId are counted.
     ow AS MATERIALIZED (SELECT s.AppKey AS AppKey, MAX(CASE WHEN s.HolderKind = 'Application' THEN s.OwnerStatus END) AS RegSt, MAX(CASE WHEN s.HolderKind = 'Service principal' THEN s.OwnerStatus END) AS EntSt,
                                COUNT(DISTINCT CASE WHEN o.St = 'Active' THEN lower(o.OwnerId) END) AS N, COUNT(DISTINCT CASE WHEN o.St = 'Active' AND lower(o.OwnerType) = 'user' THEN lower(o.OwnerId) END) AS H,
                                COUNT(DISTINCT CASE WHEN o.St = 'Not known' THEN lower(o.OwnerId) END) AS K,
                                COUNT(DISTINCT CASE WHEN o.St = 'Active' AND s.HolderKind = 'Application' THEN lower(o.OwnerId) END) AS Nr, COUNT(DISTINCT CASE WHEN o.St = 'Active' AND s.HolderKind = 'Service principal' THEN lower(o.OwnerId) END) AS Ne
                         FROM App_OwnerStatus s
                         LEFT JOIN (SELECT 'Application' AS Kind, lower(ApplicationId) AS K, OwnerId, OwnerType, CASE WHEN AccountEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' WHEN AccountEnabled IN (1, '1', 'true', 'True') THEN 'Active' ELSE 'Not known' END AS St
                                    FROM Entra_ApplicationOwner_Current WHERE ApplicationId IS NOT NULL AND OwnerId IS NOT NULL
                                    UNION ALL
                                    SELECT 'Service principal', lower(ServicePrincipalId), OwnerId, OwnerType, CASE WHEN AccountEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' WHEN AccountEnabled IN (1, '1', 'true', 'True') THEN 'Active' ELSE 'Not known' END
                                    FROM Entra_ServicePrincipalOwner_Current WHERE ServicePrincipalId IS NOT NULL AND OwnerId IS NOT NULL) o
                                ON o.Kind = s.HolderKind AND o.K = lower(s.ObjectId)
                         WHERE s.ObjectId IS NOT NULL GROUP BY s.AppKey),
     i AS MATERIALIZED (SELECT AppKey, AppId, ApplicationId, ServicePrincipalId, AppLabel, Origin, IdentityType, CASE WHEN NULLIF(CreatedDateTime, '') IS NULL THEN NULL ELSE CAST(julianday(cx.DD) - julianday(CreatedDateTime) AS INTEGER) END AS AgeDays, IsMultiTenant, AccountEnabled, RedirectWildcard, ImplicitAccessToken, lower(AppId) AS AK,
                             cx.N AS CxN, cx.Rec AS CxRec, cx.Mem AS CxMem, cx.Nrows AS CxRows, cx.AsOf AS CxAsOf, cx.Ref AS CxRef FROM App_InventoryBase CROSS JOIN cx),
     x AS MATERIALIZED (
         SELECT i.*, sg.Lst, sg.DC, sg.DR, sg.AC, sg.AR,
                CASE WHEN sg.AC IS NULL THEN sg.DC WHEN sg.DC IS NULL THEN sg.AC WHEN sg.AC >= sg.DC THEN sg.AC ELSE sg.DC END AS Cl,
                CASE WHEN i.ServicePrincipalId IS NULL THEN 0 ELSE 1 END AS HasSp, CASE WHEN i.Origin = 'This tenant' THEN 1 ELSE 0 END AS InScope,
                COALESCE(cr.Exp, 0) AS Exp, COALESCE(cr.E30, 0) AS E30, COALESCE(cr.EW, 0) AS EW, COALESCE(cr.Vld, 0) AS Vld, COALESCE(cr.EWT, 0) AS EWT, cr.LastEnd AS LastEnd,
                CASE WHEN i.ApplicationId IS NULL THEN 'No such object' WHEN ow.RegSt = 'Has owner' AND COALESCE(ow.Nr, 0) > 0 THEN 'Has an active owner' WHEN ow.RegSt = 'Has owner' THEN 'Owners not collected' WHEN ow.RegSt = 'All owners disabled' THEN 'Only disabled owners'
                     WHEN ow.RegSt = 'No owner' THEN 'No owner' ELSE 'Owners not collected' END AS RegOwn,
                CASE WHEN i.ServicePrincipalId IS NULL THEN 'No such object' WHEN ow.EntSt = 'Has owner' AND COALESCE(ow.Ne, 0) > 0 THEN 'Has an active owner' WHEN ow.EntSt = 'Has owner' THEN 'Owners not collected' WHEN ow.EntSt = 'All owners disabled' THEN 'Only disabled owners'
                     WHEN ow.EntSt = 'No owner' THEN 'No owner' ELSE 'Owners not collected' END AS EntOwn,
                COALESCE(ow.N, 0) AS ActN, COALESCE(ow.H, 0) AS ActH, COALESCE(ow.K, 0) AS NkN
         FROM i LEFT JOIN sg ON sg.K = i.AK LEFT JOIN cr ON cr.AppKey = i.AppKey LEFT JOIN ow ON ow.AppKey = i.AppKey),
     o AS MATERIALIZED (
         SELECT x.*, CASE WHEN x.RegOwn = 'Has an active owner' OR x.EntOwn = 'Has an active owner' THEN 'Has an active owner'
                          WHEN x.RegOwn = 'Owners not collected' OR x.EntOwn = 'Owners not collected' THEN 'Owners not collected'
                          WHEN x.RegOwn = 'Only disabled owners' OR x.EntOwn = 'Only disabled owners' THEN 'Only disabled owners' ELSE 'No owner' END AS OwnS
         FROM x),
     d AS MATERIALIZED (
         SELECT o.*, CASE WHEN o.OwnS = 'Owners not collected' THEN NULL ELSE o.ActN END AS ActiveOwners, CASE WHEN o.OwnS = 'Owners not collected' THEN NULL ELSE o.ActH END AS ActiveHuman,
                CASE WHEN o.AC IS NULL THEN NULL ELSE CAST(julianday(o.CxRef) - julianday(o.AC) AS INTEGER) END AS dAC, CASE WHEN o.DC IS NULL THEN NULL ELSE CAST(julianday(o.CxRef) - julianday(o.DC) AS INTEGER) END AS dDC,
                CASE WHEN o.DR IS NULL THEN NULL ELSE CAST(julianday(o.CxRef) - julianday(o.DR) AS INTEGER) END AS dDR, CASE WHEN o.AR IS NULL THEN NULL ELSE CAST(julianday(o.CxRef) - julianday(o.AR) AS INTEGER) END AS dAR,
                CASE WHEN o.Cl IS NULL THEN NULL ELSE CAST(julianday(o.CxRef) - julianday(o.Cl) AS INTEGER) END AS dCl
         FROM o),
     k AS MATERIALIZED (
         SELECT d.*,
                CASE WHEN d.CxRows = 0 OR d.HasSp = 0 THEN 5 WHEN d.dAC IS NULL THEN CASE WHEN d.CxMem IS NOT NULL AND d.CxN > d.CxMem THEN 5 ELSE 4 END WHEN d.dAC <= d.CxRec THEN 1 WHEN d.dAC <= d.CxN THEN 2 ELSE 3 END AS oAC,
                CASE WHEN d.CxRows = 0 OR d.HasSp = 0 THEN 5 WHEN d.dDC IS NULL THEN CASE WHEN d.CxMem IS NOT NULL AND d.CxN > d.CxMem THEN 5 ELSE 4 END WHEN d.dDC <= d.CxRec THEN 1 WHEN d.dDC <= d.CxN THEN 2 ELSE 3 END AS oDC,
                CASE WHEN d.CxRows = 0 OR d.HasSp = 0 THEN 5 WHEN d.dDR IS NULL THEN CASE WHEN d.CxMem IS NOT NULL AND d.CxN > d.CxMem THEN 5 ELSE 4 END WHEN d.dDR <= d.CxRec THEN 1 WHEN d.dDR <= d.CxN THEN 2 ELSE 3 END AS oDR,
                CASE WHEN d.CxRows = 0 OR d.HasSp = 0 THEN 5 WHEN d.dAR IS NULL THEN CASE WHEN d.CxMem IS NOT NULL AND d.CxN > d.CxMem THEN 5 ELSE 4 END WHEN d.dAR <= d.CxRec THEN 1 WHEN d.dAR <= d.CxN THEN 2 ELSE 3 END AS oAR,
                CASE WHEN d.CxRows = 0 OR d.HasSp = 0 THEN 5 WHEN d.dCl IS NULL THEN CASE WHEN d.Lst IS NOT NULL OR d.DR IS NOT NULL OR d.AR IS NOT NULL THEN 5 WHEN d.CxMem IS NOT NULL AND d.CxN > d.CxMem THEN 5 ELSE 4 END WHEN d.dCl <= d.CxRec THEN 1 WHEN d.dCl <= d.CxN THEN 2 ELSE 3 END AS oCl,
                CASE WHEN d.CxRows = 0 THEN 'The activity record was not collected'
                     WHEN d.HasSp = 0 THEN 'There is no service principal here, so no token can be issued for it'
                     WHEN d.Cl IS NULL AND (d.Lst IS NOT NULL OR d.DR IS NOT NULL OR d.AR IS NOT NULL) THEN 'It is only ever the API that others call: its own use is not shown'
                     WHEN d.Cl IS NULL AND d.CxMem IS NOT NULL AND d.CxN > d.CxMem THEN 'No date on record, and the record reaches back only ' || d.CxMem || ' days' END AS Why2,
                d.CxN AS N, d.CxRec AS Rec, d.CxAsOf AS AsOf, d.CxRows AS FeedRows
         FROM d),
     y AS MATERIALIZED (
         SELECT k.*, CASE WHEN k.oCl IN (3, 4) AND NOT (k.oCl = 4 AND k.AgeDays IS NOT NULL AND k.AgeDays <= k.N) THEN 1 WHEN k.oCl = 5 THEN NULL ELSE 0 END AS Tnw,
                CASE k.OwnS WHEN 'Owners not collected' THEN NULL WHEN 'Has an active owner' THEN 0 ELSE 1 END AS NoOwn
         FROM k)
SELECT y.AppKey AS AppKey, y.AppLabel AS AppLabel, y.AppId AS AppId, y.ApplicationId AS ApplicationId, y.ServicePrincipalId AS ServicePrincipalId, y.Origin AS Origin, y.IdentityType AS IdentityType, y.AgeDays AS AgeDays,
       y.InScope AS InScope, y.AsOf AS UsageDataAsOf,
       y.AC AS LastTokenAsApplicationUtc, y.DC AS LastTokenOnBehalfOfUserUtc, y.DR AS LastTokenAsResourceForUserUtc, y.AR AS LastTokenAsResourceForApplicationUtc, y.Cl AS LastTokenAsClientUtc,
       CASE y.oAC WHEN 1 THEN 'Token issued within ' || y.Rec || ' days' WHEN 2 THEN (y.Rec + 1) || ' to ' || y.N || ' days ago' WHEN 3 THEN 'Not within ' || y.N || ' days' WHEN 4 THEN 'None on record' WHEN 5 THEN 'Not known' END AS AsApplicationClass, CASE y.oDC WHEN 1 THEN 'Token issued within ' || y.Rec || ' days' WHEN 2 THEN (y.Rec + 1) || ' to ' || y.N || ' days ago' WHEN 3 THEN 'Not within ' || y.N || ' days' WHEN 4 THEN 'None on record' WHEN 5 THEN 'Not known' END AS OnBehalfOfUserClass, CASE y.oCl WHEN 1 THEN 'Token issued within ' || y.Rec || ' days' WHEN 2 THEN (y.Rec + 1) || ' to ' || y.N || ' days ago' WHEN 3 THEN 'Not within ' || y.N || ' days' WHEN 4 THEN 'None on record' WHEN 5 THEN 'Not known' END AS AsClientClass,
       CASE y.oDR WHEN 1 THEN 'Token issued within ' || y.Rec || ' days' WHEN 2 THEN (y.Rec + 1) || ' to ' || y.N || ' days ago' WHEN 3 THEN 'Not within ' || y.N || ' days' WHEN 4 THEN 'None on record' WHEN 5 THEN 'Not known' END AS AsResourceForUserClass, CASE y.oAR WHEN 1 THEN 'Token issued within ' || y.Rec || ' days' WHEN 2 THEN (y.Rec + 1) || ' to ' || y.N || ' days ago' WHEN 3 THEN 'Not within ' || y.N || ' days' WHEN 4 THEN 'None on record' WHEN 5 THEN 'Not known' END AS AsResourceForApplicationClass,
       CASE y.oCl WHEN 1 THEN 'Token issued within ' || y.Rec || ' days' WHEN 2 THEN (y.Rec + 1) || ' to ' || y.N || ' days ago' WHEN 3 THEN 'Not within ' || y.N || ' days' WHEN 4 THEN 'None on record' WHEN 5 THEN 'Not known' END AS UsageClass, y.oCl AS UsageClassOrd,
       CASE y.oCl
            WHEN 1 THEN 'Last token issued ' || CASE WHEN y.dCl = 0 THEN 'today' WHEN y.dCl = 1 THEN '1 day ago' ELSE y.dCl || ' days ago' END
            WHEN 2 THEN 'Last token issued ' || CASE WHEN y.dCl = 0 THEN 'today' WHEN y.dCl = 1 THEN '1 day ago' ELSE y.dCl || ' days ago' END
            WHEN 3 THEN 'No token issued for ' || CASE WHEN y.dCl >= 1000 THEN (y.dCl / 1000) || ',' || printf('%03d', y.dCl % 1000) ELSE CAST(y.dCl AS TEXT) END || ' days'
            WHEN 4 THEN 'No token on record'
            ELSE 'Not known: ' || COALESCE(y.Why2, 'no usable record') END
       || CASE WHEN y.oCl = 5 THEN '' ELSE ', according to Microsoft''s record as of ' || COALESCE(substr(y.AsOf, 1, 10), 'an unknown date') END AS UsageSentence,
       CASE WHEN y.oCl = 5 THEN COALESCE(y.Why2, 'no usable record') END AS UsageNotKnownReason,
       y.Tnw AS TokenNotWithinLimit,
       CASE WHEN y.NoOwn IS NULL THEN NULL ELSE y.NoOwn END AS NoActiveOwner,
       CASE WHEN y.Tnw = 0 THEN 0 WHEN y.Tnw IS NULL OR y.NoOwn IS NULL THEN NULL WHEN y.NoOwn = 0 THEN 1 ELSE 0 END AS UnusedWithOwner,
       CASE WHEN y.Tnw = 0 THEN 0 WHEN y.Tnw IS NULL OR y.NoOwn IS NULL THEN NULL WHEN y.NoOwn = 1 THEN 1 ELSE 0 END AS UnusedNoOwner,
       CASE WHEN y.FeedRows = 0 OR y.HasSp = 0 THEN NULL WHEN y.dAC IS NULL OR y.dAC > 30 THEN 1 ELSE 0 END AS NoAppOnlyToken30,
       CASE WHEN y.FeedRows = 0 OR y.HasSp = 0 THEN NULL WHEN y.dAC IS NULL OR y.dAC > 90 THEN 1 ELSE 0 END AS NoAppOnlyToken90,
       CASE WHEN y.Exp > 0 THEN 1 ELSE 0 END AS CredentialExpired,
       CASE WHEN y.EW > 0 THEN 1 ELSE 0 END AS CredentialEnding30,   -- the name is kept; the window is the setting ExpiryWindowDays (default 30), the same one as EndingInWindow
       CASE WHEN y.Exp = 0 THEN 0 WHEN y.FeedRows = 0 OR y.HasSp = 0 THEN NULL WHEN y.Cl IS NOT NULL AND y.LastEnd IS NOT NULL AND y.Cl > y.LastEnd THEN 1 ELSE 0 END AS ExpiredButUsed,
       -- The same vocabulary on every page (docs\field-guide\report-apps.md, "One vocabulary"): HasRegistration / HasEnterpriseApplication say which objects of the application exist; HomeTenantKind is the Origin in the words of the credential view.
       CASE WHEN y.ApplicationId IS NULL THEN 0 ELSE 1 END AS HasRegistration, y.HasSp AS HasEnterpriseApplication,
       CASE y.Origin WHEN 'This tenant' THEN 'This tenant' WHEN 'Other tenant' THEN 'Another tenant' WHEN 'Microsoft first-party' THEN 'Microsoft' ELSE 'Not known' END AS HomeTenantKind,
       y.RegOwn AS RegistrationOwnerState, y.EntOwn AS EnterpriseOwnerState, y.OwnS AS OwnerState,
       y.ActiveOwners AS ActiveOwners, y.ActiveHuman AS ActiveHumanOwners,
       CASE WHEN y.ActiveOwners IS NULL THEN NULL WHEN y.OwnS = 'Has an active owner' AND y.ActiveHuman = 0 THEN 1 ELSE 0 END AS OwnedOnlyByApplications,
       CASE WHEN y.ActiveOwners IS NULL THEN NULL WHEN y.ActiveOwners <= 1 AND (y.RegOwn = 'Owners not collected' OR y.EntOwn = 'Owners not collected' OR y.NkN > 0) THEN NULL WHEN y.ActiveOwners = 1 THEN 1 ELSE 0 END AS SoleOwner,
       -- Item 18. NotKnownOwners: owners whose state (enabled or disabled) the call did not say: they are NOT counted as active owners, and SoleOwner says nothing when one of them could be a second owner. Item 19/20: EndingInWindow 1 when a credential ends within ExpiryWindowDays.
       y.NkN AS NotKnownOwners, CASE WHEN y.EW > 0 THEN 1 ELSE 0 END AS EndingInWindow,
       -- Item B inputs: ValidCredentials (not expired), EndingCredentials (credentials of this tenant ending within the window), IsMultiTenant and AccountEnabled of the inventory row.
       y.Vld AS ValidCredentials, y.EWT AS EndingCredentials, y.IsMultiTenant AS IsMultiTenant, y.AccountEnabled AS AccountEnabled,
       -- Inputs of the two combined conditions added later (last columns): RedirectWildcard (addresses with * of the registration) and ImplicitAccessToken (1, 0 or NULL = not known) of the inventory row.
       y.RedirectWildcard AS RedirectWildcard, y.ImplicitAccessToken AS ImplicitAccessToken
FROM y;

-- Usage and the conditions that matter, one row per inventory row (App_Inventory), so that a tile is a plain count of a flag. Reads the optional activity report (Entra_AppSignInActivity)
-- that App_Unused reads, no other feed. The wording is binding: an application is not "signed in", a TOKEN is issued for it; and nothing here says "unused" as a certainty: it says what the
-- record of Microsoft shows (UsageSentence always names that record and the date it was read).
--   Dates, one per kind (the report's five last-activity dates; text as landed, NULL = none on record): LastTokenAsApplicationUtc (the app asked for a token as itself, app-only), LastTokenOnBehalfOfUserUtc
--   (as client, for a signed-in user), LastTokenAsResourceForUserUtc and LastTokenAsResourceForApplicationUtc (the app was the API that others called), LastTokenAsClientUtc (the newer of the first two).
--   Classes (words) per kind: AsApplicationClass, OnBehalfOfUserClass, AsClientClass, AsResourceForUserClass, AsResourceForApplicationClass. The overall UsageClass and UsageClassOrd come from the most recent client date
--   (as application or on behalf of a user). The five classes, N = the unused limit (setting UnusedDays, default 90) and R = the recent limit (UsageRecentDays, default 30):
--     1 'Token issued within R days'   2 '(R+1) to N days ago'   3 'Not within N days'   4 'None on record'   5 'Not known'
--   'Not known' is used when the report was not collected (no rows at all), when the object has no service principal here (nothing can be issued a token), when the only dates are as a resource (it is only ever
--   the API others call: its own use is not shown), or when there is no date and the setting SignInMemoryDays says the report remembers less than N days. UsageNotKnownReason says which, in words.
--   UsageDataAsOf is the end of the newest complete load of the activity feed. UsageSentence, for example: 'No token issued for 212 days, according to Microsoft''s record as of 2026-12-20'.
--   InScope 1 = Origin 'This tenant' (a column to filter on: the flags are FACTS about the application and are computed for every origin; a tile that counts a flag counts facts for the origins it filters). Flags are 1, 0 or NULL (NULL = it cannot be
--   said: the source is not collected). Rules are DECISIONS: scoped (App_RuleBase.AppliesToOrigin) and reduced by accepted findings; the matching ...Open columns say the rule has an OPEN finding on the application (NoActiveOwnerOpen, TokenNotWithinLimitOpen,
--   CredentialExpiredOpen, CredentialEnding30Open, SoleOwnerOpen), OpenFindings and AcceptedFindings count all of them. A tile that counts open findings follows the rule's scope and leaves accepted ones out.
--   TokenNotWithinLimit (class 3, or class 4 on an object older than N days), UnusedWithOwner (TokenNotWithinLimit and an active owner: a clean-up with a contact), UnusedNoOwner (TokenNotWithinLimit and no active owner),
--   NoAppOnlyToken30 / NoAppOnlyToken90 (no app-only token within 30 / 90 days), CredentialExpired, CredentialEnding30 (a credential ends within the window of the setting ExpiryWindowDays, default 30: the same window as EndingInWindow; the name stays), ExpiredButUsed (an expired credential and a token issued as the client after it ended).
--   Days since a token was issued are counted to the activity feed's own as-of (UsageDataAsOf), not to today. Every action built on usage is in the decision class 'Check first' (App_Rule.DecisionClass).
--   One vocabulary (the same on every page): the unit is the APPLICATION, one row, a registration, an enterprise application (service principal), or the pair joined on the application id; HasRegistration and HasEnterpriseApplication say which exist.
--   RegistrationOwnerState and EnterpriseOwnerState, per object: 'Has an active owner', 'Only disabled owners', 'No owner', 'Owners not collected', 'No such object'. OwnerState, per application, in this order: 'Has an active owner' when at least one existing object (registration or enterprise application)
--   has one; otherwise 'Owners not collected' when the owners of any existing object were not collected (nobody active is known, and nothing is said about disabled or no owner); 'Only disabled owners' and 'No owner' only when every existing object's owners were collected ('Only disabled owners' when an owner exists and all are disabled, else 'No owner'). It is never "the worst of its objects".
--   ActiveOwners (distinct people or principals across both objects; NULL, not 0, when OwnerState is 'Owners not collected'), ActiveHumanOwners (the people among them), OwnedOnlyByApplications (active owners exist and none is a person), SoleOwner (exactly one
--   active owner across both objects), NoActiveOwner (1 exactly when OwnerState is 'Only disabled owners' or 'No owner'; NULL for 'Owners not collected'). A service principal that owns the object is an owner and counts as active when it is enabled.
--   HasHighClassGrant (a permission of class High, App_HighPrivilege) and HasTierPermission (Tier 0 or Tier 1 permissions or roles, App_Tier) are two different things; the bare word "high" is not used for either.
DROP VIEW IF EXISTS App_Usage;
CREATE VIEW App_Usage AS
WITH ob AS MATERIALIZED (SELECT Rule FROM App_RuleBase WHERE Mode = 'Observe'),
     fo AS MATERIALIZED (SELECT f.AppKey AS AppKey, COUNT(*) AS N,
                                SUM(CASE WHEN f.Accepted = 0 AND f.Rule NOT IN (SELECT Rule FROM ob) THEN 1 ELSE 0 END) AS Open,
                                SUM(CASE WHEN f.Accepted = 1 THEN 1 ELSE 0 END) AS Acc,
                                group_concat(CASE WHEN f.Accepted = 0 AND f.Rule NOT IN (SELECT Rule FROM ob) THEN f.Rule || ',' END, '') AS OpenRules,
                                group_concat(CASE WHEN f.Accepted = 1 THEN f.Rule || ',' END, '') AS AccRules,
                                SUM(CASE WHEN f.Accepted = 0 AND f.Rule IN ('NOOWNER', 'OWNERSDISABLED', 'HIGHNOOWNER') AND f.Rule NOT IN (SELECT Rule FROM ob) THEN 1 ELSE 0 END) AS OOwn,
                                SUM(CASE WHEN f.Accepted = 0 AND f.Rule IN ('UNUSED', 'HIGHUNUSED', 'UNUSEDLIVECRED') AND f.Rule NOT IN (SELECT Rule FROM ob) THEN 1 ELSE 0 END) AS OTok,
                                SUM(CASE WHEN f.Accepted = 0 AND f.Rule = 'CREDEXPIRED' AND f.Rule NOT IN (SELECT Rule FROM ob) THEN 1 ELSE 0 END) AS OExp,
                                SUM(CASE WHEN f.Accepted = 0 AND f.Rule = 'CREDEXPIRING' AND f.Rule NOT IN (SELECT Rule FROM ob) THEN 1 ELSE 0 END) AS OEnd,
                                SUM(CASE WHEN f.Accepted = 0 AND f.Rule = 'SOLEOWNERHIGH' AND f.Rule NOT IN (SELECT Rule FROM ob) THEN 1 ELSE 0 END) AS OSole,
                                MAX(CASE WHEN f.Rule = 'DISABLEDSPGRANTS' THEN 1 ELSE 0 END) AS Dg, MAX(CASE WHEN f.Rule = 'SECRETONHIGH' THEN 1 ELSE 0 END) AS Sh
                         FROM App_Finding f GROUP BY f.AppKey),
     hp AS MATERIALIZED (SELECT AppKey, MAX(HighApplicationPermissions + COALESCE(HighDelegatedAdminConsent, 0)) AS Hac FROM App_HighPrivilege GROUP BY AppKey),
     tp AS MATERIALIZED (SELECT AppKey, MAX(ApplicationTier0 + ApplicationTier1) AS Atp FROM App_Tier WHERE TierRank <= 1 GROUP BY AppKey),
     pv AS MATERIALIZED (SELECT CASE WHEN COUNT(*) = 0 THEN 1 ELSE 0 END AS NoPerm FROM Entra_AppRoleAssignmentVisit_Current)
SELECT f.*, COALESCE(fo.Open, 0) AS OpenFindings, COALESCE(fo.Acc, 0) AS AcceptedFindings, ',' || COALESCE(fo.OpenRules, '') AS OpenRules, ',' || COALESCE(fo.AccRules, '') AS AcceptedRules,
       COALESCE(fo.OOwn, 0) AS NoActiveOwnerOpen, COALESCE(fo.OTok, 0) AS TokenNotWithinLimitOpen, COALESCE(fo.OExp, 0) AS CredentialExpiredOpen, COALESCE(fo.OEnd, 0) AS CredentialEnding30Open, COALESCE(fo.OSole, 0) AS SoleOwnerOpen,
       CASE WHEN hp.AppKey IS NULL THEN 0 ELSE 1 END AS HasHighClassGrant, CASE WHEN tp.AppKey IS NULL THEN 0 ELSE 1 END AS HasTierPermission,
       -- The combined conditions (second audit, item B): seven 0/1 flags, the same definitions as the rules; Microsoft first-party is 0 on all; NULL when an input they need was not collected (owners, the application permission list, the token activity).
       -- "Reachable owner" is an owner that is present AND enabled (ActiveOwners); one whose state is not known is never reachable. App_ConditionFlag and App_Condition read these columns.
       --   CredentialEndingNoOwner         a credential has expired or ends within App_Setting.ExpiryWindowDays, and no reachable owner
       --   DisabledWithGrants              the service principal is disabled and still holds application permissions or delegated grants for everyone (the rule DISABLEDSPGRANTS)
       --   OpenToOtherOrganisations        the registration accepts accounts of other organisations (IsMultiTenant)
       --   TierWithSecret                  Tier 0 or Tier 1 and a valid secret that can authenticate (the rule SECRETONHIGH)
       --   ThirdPartyHighAdminConsent      an application of another tenant that holds a High class permission an administrator granted (an application permission, or a delegated permission consented for everyone)
       --   NoUseLiveCredentialNoOwner      shows no use (no token issued within the limit by Microsoft's record: check first), a credential that has not expired, and no reachable owner
       --   TierApplicationPermissionNoUse  holds an application permission of Tier 0 or Tier 1 and shows no use
       CASE WHEN f.Origin = 'Microsoft first-party' THEN 0 WHEN COALESCE(f.CredentialExpired, 0) = 0 AND COALESCE(f.EndingInWindow, 0) = 0 THEN 0 WHEN f.ActiveOwners IS NULL THEN NULL WHEN f.ActiveOwners = 0 THEN 1 ELSE 0 END AS CredentialEndingNoOwner,
       CASE WHEN f.Origin = 'Microsoft first-party' THEN 0 WHEN f.ServicePrincipalId IS NULL OR COALESCE(f.AccountEnabled, 1) <> 0 THEN 0 WHEN pv.NoPerm = 1 THEN NULL ELSE COALESCE(fo.Dg, 0) END AS DisabledWithGrants,
       CASE WHEN f.Origin = 'Microsoft first-party' OR f.ApplicationId IS NULL THEN 0 ELSE f.IsMultiTenant END AS OpenToOtherOrganisations,
       CASE WHEN f.Origin = 'Microsoft first-party' THEN 0 WHEN pv.NoPerm = 1 THEN NULL ELSE COALESCE(fo.Sh, 0) END AS TierWithSecret,
       CASE WHEN f.Origin <> 'Other tenant' THEN 0 WHEN pv.NoPerm = 1 THEN NULL WHEN COALESCE(hp.Hac, 0) > 0 THEN 1 ELSE 0 END AS ThirdPartyHighAdminConsent,
       CASE WHEN f.Origin = 'Microsoft first-party' THEN 0 WHEN f.TokenNotWithinLimit IS NULL THEN NULL WHEN f.TokenNotWithinLimit = 0 OR COALESCE(f.ValidCredentials, 0) = 0 THEN 0 WHEN f.ActiveOwners IS NULL THEN NULL WHEN f.ActiveOwners = 0 THEN 1 ELSE 0 END AS NoUseLiveCredentialNoOwner,
       CASE WHEN f.Origin = 'Microsoft first-party' THEN 0 WHEN f.TokenNotWithinLimit IS NULL THEN NULL WHEN f.TokenNotWithinLimit = 0 THEN 0 WHEN pv.NoPerm = 1 THEN NULL WHEN COALESCE(tp.Atp, 0) > 0 THEN 1 ELSE 0 END AS TierApplicationPermissionNoUse,
       -- Two more combined conditions (last columns), the same shape: Microsoft first-party is 0; a service principal with no registration here is 0 (the settings are those of a registration).
       --   WildcardRedirectLiveCredential         the registration has a redirect address with a wildcard (*) and a credential that has not expired (no end date counts as not expired)
       --   ImplicitTokenOpenToOtherOrganisations  the registration allows the implicit grant of access tokens and accepts accounts of other organisations; NULL when the implicit setting is not known (a registration landed with the setting empty), never 0 for it
       CASE WHEN f.Origin = 'Microsoft first-party' OR f.ApplicationId IS NULL THEN 0 WHEN COALESCE(f.RedirectWildcard, 0) > 0 AND COALESCE(f.ValidCredentials, 0) > 0 THEN 1 ELSE 0 END AS WildcardRedirectLiveCredential,
       CASE WHEN f.Origin = 'Microsoft first-party' OR f.ApplicationId IS NULL THEN 0 WHEN f.IsMultiTenant = 0 OR f.ImplicitAccessToken = 0 THEN 0 WHEN f.IsMultiTenant = 1 AND f.ImplicitAccessToken = 1 THEN 1 ELSE NULL END AS ImplicitTokenOpenToOtherOrganisations
FROM App_UsageFlag f LEFT JOIN fo ON fo.AppKey = f.AppKey LEFT JOIN hp ON hp.AppKey = f.AppKey LEFT JOIN tp ON tp.AppKey = f.AppKey CROSS JOIN pv;

-- The combined conditions as a view of their own: the nine flags of App_Usage (the last two, WildcardRedirectLiveCredential and ImplicitTokenOpenToOtherOrganisations, are the last columns of this view) (same AppKey, one row each), ConditionCount (the flags that are 1; NULL counts as not 1), ConditionNotJudged (the flags that are NULL), and what App_Counter needs of the same
-- read: InScope, OwnerState, RegistrationOwnerState, EnterpriseOwnerState and the credentials of this tenant that end within the window (EndingCredentials; of them EndingNoReachable on an application with no reachable owner and
-- EndingNotCollected where the owners were not collected: the three figures of App_ExpiringReachable).
DROP VIEW IF EXISTS App_ConditionFlag;
CREATE VIEW App_ConditionFlag AS
SELECT AppKey, AppLabel, Origin, ApplicationId, ServicePrincipalId, InScope, OwnerState, RegistrationOwnerState, EnterpriseOwnerState,
       CredentialEndingNoOwner, DisabledWithGrants, OpenToOtherOrganisations, TierWithSecret, ThirdPartyHighAdminConsent, NoUseLiveCredentialNoOwner, TierApplicationPermissionNoUse,
       COALESCE(CredentialEndingNoOwner, 0) + COALESCE(DisabledWithGrants, 0) + COALESCE(OpenToOtherOrganisations, 0) + COALESCE(TierWithSecret, 0) + COALESCE(ThirdPartyHighAdminConsent, 0) + COALESCE(NoUseLiveCredentialNoOwner, 0) + COALESCE(TierApplicationPermissionNoUse, 0) + COALESCE(WildcardRedirectLiveCredential, 0) + COALESCE(ImplicitTokenOpenToOtherOrganisations, 0) AS ConditionCount,
       (CredentialEndingNoOwner IS NULL) + (DisabledWithGrants IS NULL) + (OpenToOtherOrganisations IS NULL) + (TierWithSecret IS NULL) + (ThirdPartyHighAdminConsent IS NULL) + (NoUseLiveCredentialNoOwner IS NULL) + (TierApplicationPermissionNoUse IS NULL) + (WildcardRedirectLiveCredential IS NULL) + (ImplicitTokenOpenToOtherOrganisations IS NULL) AS ConditionNotJudged,
       EndingCredentials,
       CASE WHEN OwnerState = 'Owners not collected' THEN 0 WHEN COALESCE(ActiveOwners, 0) = 0 THEN EndingCredentials ELSE 0 END AS EndingNoReachable,
       CASE WHEN OwnerState = 'Owners not collected' THEN EndingCredentials ELSE 0 END AS EndingNotCollected,
       WildcardRedirectLiveCredential, ImplicitTokenOpenToOtherOrganisations
FROM App_Usage;

-- The same flags as a list: one row per application and condition that is 1 (AppKey, AppLabel, Condition = the flag column name, ConditionTitle = the words, Ord 1 to 9), so that a front end can list them without knowing the columns.
DROP VIEW IF EXISTS App_Condition;
CREATE VIEW App_Condition AS
WITH cv_(Ord, Condition, Title) AS (VALUES (1, 'CredentialEndingNoOwner', 'A credential has expired or ends soon and no owner can be reached'), (2, 'DisabledWithGrants', 'The service principal is disabled and still holds grants'),
             (3, 'OpenToOtherOrganisations', 'The registration is open to accounts of other organisations'), (4, 'TierWithSecret', 'Tier 0 or Tier 1 and it holds a secret'),
             (5, 'ThirdPartyHighAdminConsent', 'An application of another tenant holds a High class permission that an administrator granted'), (6, 'NoUseLiveCredentialNoOwner', 'Shows no use, has a valid credential and no owner can be reached'),
             (7, 'TierApplicationPermissionNoUse', 'Holds a Tier 0 or Tier 1 application permission and shows no use'),
             (8, 'WildcardRedirectLiveCredential', 'A redirect address with a wildcard and a credential that has not expired'), (9, 'ImplicitTokenOpenToOtherOrganisations', 'The implicit grant of access tokens is allowed on a registration open to other organisations'))
SELECT c.AppKey AS AppKey, c.AppLabel AS AppLabel, v.Condition AS Condition, v.Title AS ConditionTitle, v.Ord AS Ord
FROM App_ConditionFlag c
JOIN cv_ v ON CASE v.Ord WHEN 1 THEN c.CredentialEndingNoOwner WHEN 2 THEN c.DisabledWithGrants WHEN 3 THEN c.OpenToOtherOrganisations WHEN 4 THEN c.TierWithSecret WHEN 5 THEN c.ThirdPartyHighAdminConsent WHEN 6 THEN c.NoUseLiveCredentialNoOwner WHEN 7 THEN c.TierApplicationPermissionNoUse WHEN 8 THEN c.WildcardRedirectLiveCredential ELSE c.ImplicitTokenOpenToOtherOrganisations END = 1;

-- What changed in the fields of an object between the two newest complete loads of its feed: one row per object and field, for a declared list of fields only (Display name, Publisher, Sign-in audience,
-- Credentials count, Permissions = the number of permissions the registration asks for (applications), Owners, Notes). Same columns as App_ChangeBase, Change is 'Changed'; Field names the field, OldValue and NewValue are the
-- values as text, with the sign-in audience in words ('This organisation only', 'Any organisation', 'Any organisation and personal Microsoft accounts', 'Personal Microsoft accounts only'; a code the pack does not know is shown as reported; 'Not known' when none is landed).
-- The last two columns: ChangeWord ('filled' when the old value was empty, 'emptied' when the new value is, else 'changed'; the Added and Removed rows of App_ChangeBase carry 'added' and 'removed') and ShowValues (1 normally; 0 for a field that is customer free text, today Notes:
-- then OldValue and NewValue are empty and Detail says only 'Notes: filled' or 'Notes: emptied'; the text itself is never shown, and the field is judged only when both loads collected it). Publisher is the publisher domain and the verified publisher name of an application, the verified publisher name of a service principal. Owners are compared only for objects whose owners were visited in both
-- of the two newest complete loads of the owners feed; they are listed by name, in name order. Permissions held (roles and delegated grants) are in the Added and Removed rows already.
-- The store keeps the rows of every load (until its retention removes old loads), so this is possible; with one complete load there is no earlier one and the view has no rows.
DROP VIEW IF EXISTS App_ChangeField;
CREATE VIEW App_ChangeField AS
WITH ac AS MATERIALIZED (SELECT MAX(CASE WHEN Rn = 1 THEN LoadId END) AS N, MAX(CASE WHEN Rn = 1 THEN EndedUtc END) AS NE, MAX(CASE WHEN Rn = 2 THEN LoadId END) AS P, MAX(CASE WHEN Rn = 2 THEN EndedUtc END) AS PE
                         FROM (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'graph-applications' AND Status = 'Complete') WHERE NewBase = 0)),
     sc AS MATERIALIZED (SELECT MAX(CASE WHEN Rn = 1 THEN LoadId END) AS N, MAX(CASE WHEN Rn = 1 THEN EndedUtc END) AS NE, MAX(CASE WHEN Rn = 2 THEN LoadId END) AS P, MAX(CASE WHEN Rn = 2 THEN EndedUtc END) AS PE
                         FROM (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'graph-service-principals' AND Status = 'Complete') WHERE NewBase = 0)),
     oc AS MATERIALIZED (SELECT MAX(CASE WHEN Rn = 1 THEN LoadId END) AS N, MAX(CASE WHEN Rn = 1 THEN EndedUtc END) AS NE, MAX(CASE WHEN Rn = 2 THEN LoadId END) AS P, MAX(CASE WHEN Rn = 2 THEN EndedUtc END) AS PE
                         FROM (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'graph-application-owners' AND Status = 'Complete') WHERE NewBase = 0)),
     pc AS MATERIALIZED (SELECT MAX(CASE WHEN Rn = 1 THEN LoadId END) AS N, MAX(CASE WHEN Rn = 1 THEN EndedUtc END) AS NE, MAX(CASE WHEN Rn = 2 THEN LoadId END) AS P, MAX(CASE WHEN Rn = 2 THEN EndedUtc END) AS PE
                         FROM (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'graph-service-principal-owners' AND Status = 'Complete') WHERE NewBase = 0)),
     fa AS MATERIALIZED (
         SELECT _LoadId AS L, 'Application' AS Subject, lower(Id) AS K, Id, AppId, DisplayName AS Name, 'Display name' AS Field, DisplayName AS V FROM Entra_Application WHERE _LoadId IN ((SELECT N FROM ac), (SELECT P FROM ac))
         UNION ALL SELECT _LoadId, 'Application', lower(Id), Id, AppId, DisplayName, 'Publisher', COALESCE(PublisherDomain, '') || CASE WHEN NULLIF(VerifiedPublisherName, '') IS NULL THEN '' ELSE ' (verified: ' || VerifiedPublisherName || ')' END FROM Entra_Application WHERE _LoadId IN ((SELECT N FROM ac), (SELECT P FROM ac))
         UNION ALL SELECT _LoadId, 'Application', lower(Id), Id, AppId, DisplayName, 'Sign-in audience', CASE WHEN NULLIF(SignInAudience, '') IS NULL THEN 'Not known' WHEN SignInAudience = 'AzureADMyOrg' THEN 'This organisation only' WHEN SignInAudience = 'AzureADMultipleOrgs' THEN 'Any organisation' WHEN SignInAudience = 'AzureADandPersonalMicrosoftAccount' THEN 'Any organisation and personal Microsoft accounts' WHEN SignInAudience = 'PersonalMicrosoftAccount' THEN 'Personal Microsoft accounts only' ELSE SignInAudience END FROM Entra_Application WHERE _LoadId IN ((SELECT N FROM ac), (SELECT P FROM ac))
         UNION ALL SELECT _LoadId, 'Application', lower(Id), Id, AppId, DisplayName, 'Credentials count', CAST(COALESCE(PasswordCount, 0) + COALESCE(KeyCount, 0) AS TEXT) FROM Entra_Application WHERE _LoadId IN ((SELECT N FROM ac), (SELECT P FROM ac))
         UNION ALL SELECT _LoadId, 'Application', lower(Id), Id, AppId, DisplayName, 'Permissions', CAST(COALESCE(PermissionCount, 0) AS TEXT) FROM Entra_Application WHERE _LoadId IN ((SELECT N FROM ac), (SELECT P FROM ac))
         UNION ALL SELECT _LoadId, 'Application', lower(Id), Id, AppId, DisplayName, 'Notes', CASE WHEN Notes IS NULL THEN NULL WHEN trim(Notes) = '' THEN 'Empty' ELSE 'Filled' END FROM Entra_Application WHERE _LoadId IN ((SELECT N FROM ac), (SELECT P FROM ac))),
     fs AS MATERIALIZED (
         SELECT _LoadId AS L, 'Service principal' AS Subject, lower(Id) AS K, Id, AppId, DisplayName AS Name, 'Display name' AS Field, DisplayName AS V FROM Entra_ServicePrincipal WHERE _LoadId IN ((SELECT N FROM sc), (SELECT P FROM sc))
         UNION ALL SELECT _LoadId, 'Service principal', lower(Id), Id, AppId, DisplayName, 'Publisher', COALESCE(VerifiedPublisherName, '') FROM Entra_ServicePrincipal WHERE _LoadId IN ((SELECT N FROM sc), (SELECT P FROM sc))
         UNION ALL SELECT _LoadId, 'Service principal', lower(Id), Id, AppId, DisplayName, 'Sign-in audience', CASE WHEN NULLIF(SignInAudience, '') IS NULL THEN 'Not known' WHEN SignInAudience = 'AzureADMyOrg' THEN 'This organisation only' WHEN SignInAudience = 'AzureADMultipleOrgs' THEN 'Any organisation' WHEN SignInAudience = 'AzureADandPersonalMicrosoftAccount' THEN 'Any organisation and personal Microsoft accounts' WHEN SignInAudience = 'PersonalMicrosoftAccount' THEN 'Personal Microsoft accounts only' ELSE SignInAudience END FROM Entra_ServicePrincipal WHERE _LoadId IN ((SELECT N FROM sc), (SELECT P FROM sc))
         UNION ALL SELECT _LoadId, 'Service principal', lower(Id), Id, AppId, DisplayName, 'Credentials count', CAST(COALESCE(PasswordCount, 0) + COALESCE(KeyCount, 0) AS TEXT) FROM Entra_ServicePrincipal WHERE _LoadId IN ((SELECT N FROM sc), (SELECT P FROM sc))
         UNION ALL SELECT _LoadId, 'Service principal', lower(Id), Id, AppId, DisplayName, 'Notes', CASE WHEN Notes IS NULL THEN NULL WHEN trim(Notes) = '' THEN 'Empty' ELSE 'Filled' END FROM Entra_ServicePrincipal WHERE _LoadId IN ((SELECT N FROM sc), (SELECT P FROM sc))),
     ob AS MATERIALIZED (SELECT n.ApplicationId AS Id FROM Entra_ApplicationOwnerVisit n JOIN Entra_ApplicationOwnerVisit p ON p.ApplicationId = n.ApplicationId COLLATE NOCASE
                         WHERE n._LoadId = (SELECT N FROM oc) AND p._LoadId = (SELECT P FROM oc)),
     pb AS MATERIALIZED (SELECT n.ServicePrincipalId AS Id FROM Entra_ServicePrincipalOwnerVisit n JOIN Entra_ServicePrincipalOwnerVisit p ON p.ServicePrincipalId = n.ServicePrincipalId COLLATE NOCASE
                         WHERE n._LoadId = (SELECT N FROM pc) AND p._LoadId = (SELECT P FROM pc)),
     nm AS MATERIALIZED (SELECT lower(Id) AS K, MIN(AppId) AS AppId, MIN(DisplayName) AS Name FROM (SELECT Id, AppId, DisplayName FROM Entra_Application_Current UNION ALL SELECT Id, AppId, DisplayName FROM Entra_ServicePrincipal_Current) GROUP BY lower(Id)),
     -- the Changed rows; the wrapper below adds ChangeWord and ShowValues, and takes the values out of a field that is customer free text (Notes)
     fx AS MATERIALIZED (
SELECT ac.N AS LoadId, ac.NE AS LoadedUtc, ac.P AS PreviousLoadId, ac.PE AS PreviousLoadedUtc, n.Subject AS Subject, 'Changed' AS Change, n.Id AS ObjectId, n.AppId AS AppId, n.Name AS Name,
       n.Field || ': ' || COALESCE(p.V, '(empty)') || ' -> ' || COALESCE(n.V, '(empty)') AS Detail, n.Field AS Field, p.V AS OldValue, n.V AS NewValue
FROM ac JOIN fa n ON n.L = ac.N JOIN fa p ON p.L = ac.P AND p.K = n.K AND p.Field = n.Field WHERE ac.P IS NOT NULL AND COALESCE(n.V, '') <> COALESCE(p.V, '') AND (n.Field <> 'Notes' OR (n.V IS NOT NULL AND p.V IS NOT NULL))
UNION ALL
SELECT sc.N, sc.NE, sc.P, sc.PE, n.Subject, 'Changed', n.Id, n.AppId, n.Name, n.Field || ': ' || COALESCE(p.V, '(empty)') || ' -> ' || COALESCE(n.V, '(empty)'), n.Field, p.V, n.V
FROM sc JOIN fs n ON n.L = sc.N JOIN fs p ON p.L = sc.P AND p.K = n.K AND p.Field = n.Field WHERE sc.P IS NOT NULL AND COALESCE(n.V, '') <> COALESCE(p.V, '') AND (n.Field <> 'Notes' OR (n.V IS NOT NULL AND p.V IS NOT NULL))
UNION ALL
SELECT oc.N, oc.NE, oc.P, oc.PE, 'Application', 'Changed', ob.Id, nm.AppId, nm.Name, 'Owners: ' || a.T || ' -> ' || b.T, 'Owners', a.T, b.T
FROM oc JOIN ob
LEFT JOIN nm ON nm.K = lower(ob.Id)
JOIN (SELECT ob.Id AS Id, COALESCE((SELECT group_concat(x, ', ') FROM (SELECT COALESCE(NULLIF(DisplayName, ''), NULLIF(UserPrincipalName, ''), OwnerId) AS x FROM Entra_ApplicationOwner o WHERE lower(o.ApplicationId) = lower(ob.Id) AND o._LoadId = (SELECT P FROM oc) ORDER BY 1)), '(none)') AS T FROM ob) a ON a.Id = ob.Id
JOIN (SELECT ob.Id AS Id, COALESCE((SELECT group_concat(x, ', ') FROM (SELECT COALESCE(NULLIF(DisplayName, ''), NULLIF(UserPrincipalName, ''), OwnerId) AS x FROM Entra_ApplicationOwner o WHERE lower(o.ApplicationId) = lower(ob.Id) AND o._LoadId = (SELECT N FROM oc) ORDER BY 1)), '(none)') AS T FROM ob) b ON b.Id = ob.Id
WHERE oc.P IS NOT NULL AND a.T <> b.T
UNION ALL
SELECT pc.N, pc.NE, pc.P, pc.PE, 'Service principal', 'Changed', pb.Id, nm.AppId, nm.Name, 'Owners: ' || a.T || ' -> ' || b.T, 'Owners', a.T, b.T
FROM pc JOIN pb
LEFT JOIN nm ON nm.K = lower(pb.Id)
JOIN (SELECT pb.Id AS Id, COALESCE((SELECT group_concat(x, ', ') FROM (SELECT COALESCE(NULLIF(DisplayName, ''), NULLIF(UserPrincipalName, ''), OwnerId) AS x FROM Entra_ServicePrincipalOwner o WHERE lower(o.ServicePrincipalId) = lower(pb.Id) AND o._LoadId = (SELECT P FROM pc) ORDER BY 1)), '(none)') AS T FROM pb) a ON a.Id = pb.Id
JOIN (SELECT pb.Id AS Id, COALESCE((SELECT group_concat(x, ', ') FROM (SELECT COALESCE(NULLIF(DisplayName, ''), NULLIF(UserPrincipalName, ''), OwnerId) AS x FROM Entra_ServicePrincipalOwner o WHERE lower(o.ServicePrincipalId) = lower(pb.Id) AND o._LoadId = (SELECT N FROM pc) ORDER BY 1)), '(none)') AS T FROM pb) b ON b.Id = pb.Id
WHERE pc.P IS NOT NULL AND a.T <> b.T),
     w AS MATERIALIZED (SELECT fx.*, CASE WHEN fx.Field = 'Notes' THEN 0 ELSE 1 END AS Sv,
                               CASE WHEN COALESCE(fx.OldValue, '') = '' OR (fx.Field = 'Notes' AND fx.OldValue = 'Empty') OR (fx.Field = 'Sign-in audience' AND fx.OldValue = 'Not known') OR (fx.Field = 'Owners' AND fx.OldValue = '(none)') THEN 'filled'
                                    WHEN COALESCE(fx.NewValue, '') = '' OR (fx.Field = 'Notes' AND fx.NewValue = 'Empty') OR (fx.Field = 'Sign-in audience' AND fx.NewValue = 'Not known') OR (fx.Field = 'Owners' AND fx.NewValue = '(none)') THEN 'emptied'
                                    ELSE 'changed' END AS Cw FROM fx)
SELECT w.LoadId, w.LoadedUtc, w.PreviousLoadId, w.PreviousLoadedUtc, w.Subject, w.Change, w.ObjectId, w.AppId, w.Name,
       CASE WHEN w.Sv = 0 THEN w.Field || ': ' || w.Cw ELSE w.Detail END AS Detail, w.Field, CASE WHEN w.Sv = 0 THEN NULL ELSE w.OldValue END AS OldValue, CASE WHEN w.Sv = 0 THEN NULL ELSE w.NewValue END AS NewValue, w.Cw AS ChangeWord, w.Sv AS ShowValues FROM w;

-- The status of the pack in the house contract shape (every pack fills the same columns): one row per topic.
--   Pack ('apps'), Topic, Title, Sentence (ready to show: singular and plural right, thousands separated), State ('good', 'warn', 'crit' or 'neutral'), Figure (the number the sentence is about), Unit, Note, Ord.
--   actions    '{n} open findings, {p} priority 1'                    crit when p > 0, warn when n > 0, else good. The Note is the engine text 'Signals, not proof.' (a finding is a signal to look at, not proof of a fault), so that no front end types it.
--   summary    '{n} inventory rows'                                    neutral.
--   tier       '{a} Tier 0, {b} Tier 1 service principals'            of this tenant (App_Tier). crit when a Tier 0 object has an open priority 1 finding, warn when any Tier 0 or Tier 1 object has an open finding, else neutral (never good).
--   credentials '{e} expired, {s} ending in 30 days'                   crit when e > 0, warn when s > 0, else good (credentials of this tenant).
--   ownership  '{n} without an owner[, {m} not collected]'            applications of this tenant: n have no owner, m have owners not collected (the second part only when m > 0). warn when n or m is above 0 or any application has every owner disabled, else good.
--   ending-unreachable '{n} credentials ending in {W} days with no reachable owner'  crit when n > 0, else good (App_ExpiringReachable; W is App_Setting.ExpiryWindowDays; the Note counts the ones whose owners were not collected).
--   conditions '{a} applications meet a combined condition, {t} two or more'  warn when a > 0, else good (App_ConditionFlag; the Note says how many could not be fully judged because an input was not collected).
--   accepted   '{n} accepted findings'                                 neutral.
--   changes    '{n} changes since the previous load'                   neutral (App_Change).
--   indicators '{n} inputs not fully collected'                        warn when n > 0 (App_Coverage), else good.
--   data-age   '{n} sources not fresh'                                 warn when n > 0 (the feeds of the pack in Mgg_PackFreshness whose state is not Fresh), else good.
DROP VIEW IF EXISTS App_StatusCore;
CREATE VIEW App_StatusCore AS
WITH k AS (SELECT * FROM App_Counter),
     o AS (SELECT COALESCE(SUM(CASE WHEN OwnerStatus = 'No owner' THEN 1 ELSE 0 END), 0) AS n, COALESCE(SUM(CASE WHEN OwnerStatus = 'Not collected' THEN 1 ELSE 0 END), 0) AS m,
                  COALESCE(SUM(CASE WHEN OwnerStatus = 'All owners disabled' THEN 1 ELSE 0 END), 0) AS d
           FROM App_OwnerStatus WHERE HolderKind = 'Application' AND Origin = 'This tenant'),
     f AS (SELECT k.OpenFindings AS a_n, k.OpenPriority1 AS a_p, (SELECT COUNT(*) FROM App_InventoryBase) AS inv_n, k.Tier0 AS t_a0, k.Tier1 AS t_a1, k.Tier0OpenPriority1 AS tf_c, k.Tier01OpenFindings AS tf_w,
                  k.CredentialsExpired AS c_e, k.Expiring30 AS c_s, o.n AS o_n, o.m AS o_m, o.d AS o_d, k.AcceptedFindings AS ac_n, k.ConditionAny AS cd_a, k.ConditionTwoOrMore AS cd_t, k.ConditionNotJudged AS cd_n, k.EndingNoReachableOwner AS eu_n, k.EndingOwnersNotCollected AS eu_m, k.ExpiryWindowDays AS eu_w, (SELECT COUNT(*) FROM App_Change) AS ch_n, (SELECT COALESCE(MAX(N >= 2 AND B = 0), 0) FROM (SELECT d.N AS N, l.IsBaseline AS B FROM (SELECT Feed, COUNT(*) AS N, MAX(LoadId) AS Mx FROM Load WHERE Status = 'Complete' AND Feed IN ('graph-applications', 'graph-service-principals', 'graph-oauth2-grants', 'graph-app-role-assignments') GROUP BY Feed) d JOIN Load l ON l.LoadId = d.Mx)) AS ch_ok,
                  (SELECT COUNT(*) FROM App_Coverage WHERE State <> 'Collected') AS ind_n, (SELECT group_concat(Input, ', ') FROM App_Coverage WHERE State <> 'Collected') AS ind_L
           FROM k, o),
     ord AS (SELECT 1 AS Ord UNION ALL SELECT 2 AS Ord UNION ALL SELECT 3 AS Ord UNION ALL SELECT 4 AS Ord UNION ALL SELECT 5 AS Ord UNION ALL SELECT 6 AS Ord UNION ALL SELECT 7 AS Ord UNION ALL SELECT 8 AS Ord UNION ALL SELECT 9 AS Ord UNION ALL SELECT 10 AS Ord),
     pk AS MATERIALIZED (SELECT Feed, Tables, Collected FROM Mgg_PackFreshness WHERE Pack = 'apps' AND Feed IS NOT NULL),
     s AS MATERIALIZED (SELECT 'apps' AS Pack, CASE o.Ord WHEN 1 THEN 'actions' WHEN 2 THEN 'summary' WHEN 3 THEN 'tier' WHEN 4 THEN 'credentials' WHEN 5 THEN 'ownership' WHEN 6 THEN 'accepted' WHEN 7 THEN 'changes' WHEN 8 THEN 'indicators' WHEN 9 THEN 'ending-unreachable' WHEN 10 THEN 'conditions' END AS Topic, CASE o.Ord WHEN 1 THEN 'Open findings' WHEN 2 THEN 'Inventory' WHEN 3 THEN 'Tiers' WHEN 4 THEN 'Credentials' WHEN 5 THEN 'Ownership' WHEN 6 THEN 'Accepted findings' WHEN 7 THEN 'Changes' WHEN 8 THEN 'Inputs' WHEN 9 THEN 'Credentials ending with no reachable owner' WHEN 10 THEN 'Combined conditions' END AS Title, CASE WHEN o.Ord = 7 AND f.ch_ok = 0 THEN 'Changes cannot be compared yet (fewer than two loads, or the newest load is a full load)' ELSE CASE o.Ord WHEN 1 THEN CASE WHEN f.a_n < 1000 THEN CAST(f.a_n AS TEXT) WHEN f.a_n < 1000000 THEN (f.a_n / 1000) || ',' || printf('%03d', f.a_n % 1000) WHEN f.a_n < 1000000000 THEN (f.a_n / 1000000) || ',' || printf('%03d', (f.a_n / 1000) % 1000) || ',' || printf('%03d', f.a_n % 1000) ELSE CAST(f.a_n AS TEXT) END || ' open ' || CASE WHEN f.a_n = 1 THEN 'finding' ELSE 'findings' END || ', ' || CASE WHEN f.a_p < 1000 THEN CAST(f.a_p AS TEXT) WHEN f.a_p < 1000000 THEN (f.a_p / 1000) || ',' || printf('%03d', f.a_p % 1000) WHEN f.a_p < 1000000000 THEN (f.a_p / 1000000) || ',' || printf('%03d', (f.a_p / 1000) % 1000) || ',' || printf('%03d', f.a_p % 1000) ELSE CAST(f.a_p AS TEXT) END || ' priority 1' WHEN 2 THEN CASE WHEN f.inv_n < 1000 THEN CAST(f.inv_n AS TEXT) WHEN f.inv_n < 1000000 THEN (f.inv_n / 1000) || ',' || printf('%03d', f.inv_n % 1000) WHEN f.inv_n < 1000000000 THEN (f.inv_n / 1000000) || ',' || printf('%03d', (f.inv_n / 1000) % 1000) || ',' || printf('%03d', f.inv_n % 1000) ELSE CAST(f.inv_n AS TEXT) END || ' inventory ' || CASE WHEN f.inv_n = 1 THEN 'row' ELSE 'rows' END WHEN 3 THEN CASE WHEN f.t_a0 < 1000 THEN CAST(f.t_a0 AS TEXT) WHEN f.t_a0 < 1000000 THEN (f.t_a0 / 1000) || ',' || printf('%03d', f.t_a0 % 1000) WHEN f.t_a0 < 1000000000 THEN (f.t_a0 / 1000000) || ',' || printf('%03d', (f.t_a0 / 1000) % 1000) || ',' || printf('%03d', f.t_a0 % 1000) ELSE CAST(f.t_a0 AS TEXT) END || ' Tier 0, ' || CASE WHEN f.t_a1 < 1000 THEN CAST(f.t_a1 AS TEXT) WHEN f.t_a1 < 1000000 THEN (f.t_a1 / 1000) || ',' || printf('%03d', f.t_a1 % 1000) WHEN f.t_a1 < 1000000000 THEN (f.t_a1 / 1000000) || ',' || printf('%03d', (f.t_a1 / 1000) % 1000) || ',' || printf('%03d', f.t_a1 % 1000) ELSE CAST(f.t_a1 AS TEXT) END || ' Tier 1 service ' || CASE WHEN f.t_a1 = 1 THEN 'principal' ELSE 'principals' END WHEN 4 THEN CASE WHEN f.c_e < 1000 THEN CAST(f.c_e AS TEXT) WHEN f.c_e < 1000000 THEN (f.c_e / 1000) || ',' || printf('%03d', f.c_e % 1000) WHEN f.c_e < 1000000000 THEN (f.c_e / 1000000) || ',' || printf('%03d', (f.c_e / 1000) % 1000) || ',' || printf('%03d', f.c_e % 1000) ELSE CAST(f.c_e AS TEXT) END || ' expired, ' || CASE WHEN f.c_s < 1000 THEN CAST(f.c_s AS TEXT) WHEN f.c_s < 1000000 THEN (f.c_s / 1000) || ',' || printf('%03d', f.c_s % 1000) WHEN f.c_s < 1000000000 THEN (f.c_s / 1000000) || ',' || printf('%03d', (f.c_s / 1000) % 1000) || ',' || printf('%03d', f.c_s % 1000) ELSE CAST(f.c_s AS TEXT) END || ' ending in 30 days' WHEN 5 THEN CASE WHEN f.o_n < 1000 THEN CAST(f.o_n AS TEXT) WHEN f.o_n < 1000000 THEN (f.o_n / 1000) || ',' || printf('%03d', f.o_n % 1000) WHEN f.o_n < 1000000000 THEN (f.o_n / 1000000) || ',' || printf('%03d', (f.o_n / 1000) % 1000) || ',' || printf('%03d', f.o_n % 1000) ELSE CAST(f.o_n AS TEXT) END || ' without an owner' || CASE WHEN f.o_m > 0 THEN ', ' || CASE WHEN f.o_m < 1000 THEN CAST(f.o_m AS TEXT) WHEN f.o_m < 1000000 THEN (f.o_m / 1000) || ',' || printf('%03d', f.o_m % 1000) WHEN f.o_m < 1000000000 THEN (f.o_m / 1000000) || ',' || printf('%03d', (f.o_m / 1000) % 1000) || ',' || printf('%03d', f.o_m % 1000) ELSE CAST(f.o_m AS TEXT) END || ' not collected' ELSE '' END WHEN 6 THEN CASE WHEN f.ac_n < 1000 THEN CAST(f.ac_n AS TEXT) WHEN f.ac_n < 1000000 THEN (f.ac_n / 1000) || ',' || printf('%03d', f.ac_n % 1000) WHEN f.ac_n < 1000000000 THEN (f.ac_n / 1000000) || ',' || printf('%03d', (f.ac_n / 1000) % 1000) || ',' || printf('%03d', f.ac_n % 1000) ELSE CAST(f.ac_n AS TEXT) END || ' accepted ' || CASE WHEN f.ac_n = 1 THEN 'finding' ELSE 'findings' END WHEN 7 THEN CASE WHEN f.ch_n < 1000 THEN CAST(f.ch_n AS TEXT) WHEN f.ch_n < 1000000 THEN (f.ch_n / 1000) || ',' || printf('%03d', f.ch_n % 1000) WHEN f.ch_n < 1000000000 THEN (f.ch_n / 1000000) || ',' || printf('%03d', (f.ch_n / 1000) % 1000) || ',' || printf('%03d', f.ch_n % 1000) ELSE CAST(f.ch_n AS TEXT) END || ' ' || CASE WHEN f.ch_n = 1 THEN 'change' ELSE 'changes' END || ' since the previous load' WHEN 8 THEN CASE WHEN f.ind_n < 1000 THEN CAST(f.ind_n AS TEXT) WHEN f.ind_n < 1000000 THEN (f.ind_n / 1000) || ',' || printf('%03d', f.ind_n % 1000) WHEN f.ind_n < 1000000000 THEN (f.ind_n / 1000000) || ',' || printf('%03d', (f.ind_n / 1000) % 1000) || ',' || printf('%03d', f.ind_n % 1000) ELSE CAST(f.ind_n AS TEXT) END || ' ' || CASE WHEN f.ind_n = 1 THEN 'input' ELSE 'inputs' END || ' not fully collected' WHEN 9 THEN CASE WHEN f.eu_n < 1000 THEN CAST(f.eu_n AS TEXT) WHEN f.eu_n < 1000000 THEN (f.eu_n / 1000) || ',' || printf('%03d', f.eu_n % 1000) WHEN f.eu_n < 1000000000 THEN (f.eu_n / 1000000) || ',' || printf('%03d', (f.eu_n / 1000) % 1000) || ',' || printf('%03d', f.eu_n % 1000) ELSE CAST(f.eu_n AS TEXT) END || ' ' || CASE WHEN f.eu_n = 1 THEN 'credential' ELSE 'credentials' END || ' ending in ' || f.eu_w || ' days with no reachable owner' WHEN 10 THEN CASE WHEN f.cd_a < 1000 THEN CAST(f.cd_a AS TEXT) WHEN f.cd_a < 1000000 THEN (f.cd_a / 1000) || ',' || printf('%03d', f.cd_a % 1000) WHEN f.cd_a < 1000000000 THEN (f.cd_a / 1000000) || ',' || printf('%03d', (f.cd_a / 1000) % 1000) || ',' || printf('%03d', f.cd_a % 1000) ELSE CAST(f.cd_a AS TEXT) END || ' ' || CASE WHEN f.cd_a = 1 THEN 'application meets' ELSE 'applications meet' END || ' a combined condition, ' || CASE WHEN f.cd_t < 1000 THEN CAST(f.cd_t AS TEXT) WHEN f.cd_t < 1000000 THEN (f.cd_t / 1000) || ',' || printf('%03d', f.cd_t % 1000) WHEN f.cd_t < 1000000000 THEN (f.cd_t / 1000000) || ',' || printf('%03d', (f.cd_t / 1000) % 1000) || ',' || printf('%03d', f.cd_t % 1000) ELSE CAST(f.cd_t AS TEXT) END || ' two or more'  END END AS Sentence, CASE WHEN o.Ord = 7 AND f.ch_ok = 0 THEN 'neutral' ELSE CASE o.Ord WHEN 1 THEN CASE WHEN f.a_p > 0 THEN 'crit' WHEN f.a_n > 0 THEN 'warn' ELSE 'good' END WHEN 2 THEN 'neutral' WHEN 3 THEN CASE WHEN f.tf_c > 0 THEN 'crit' WHEN f.tf_w > 0 THEN 'warn' ELSE 'neutral' END WHEN 4 THEN CASE WHEN f.c_e > 0 THEN 'crit' WHEN f.c_s > 0 THEN 'warn' ELSE 'good' END WHEN 5 THEN CASE WHEN f.o_n > 0 OR f.o_m > 0 OR f.o_d > 0 THEN 'warn' ELSE 'good' END WHEN 6 THEN 'neutral' WHEN 7 THEN 'neutral' WHEN 8 THEN CASE WHEN f.ind_n > 0 THEN 'warn' ELSE 'good' END WHEN 9 THEN CASE WHEN f.eu_n > 0 THEN 'crit' ELSE 'good' END WHEN 10 THEN CASE WHEN f.cd_a > 0 THEN 'warn' ELSE 'good' END  END END AS State, CASE WHEN o.Ord = 7 AND f.ch_ok = 0 THEN NULL ELSE CASE o.Ord WHEN 1 THEN f.a_n WHEN 2 THEN f.inv_n WHEN 3 THEN f.t_a0 + f.t_a1 WHEN 4 THEN f.c_e WHEN 5 THEN f.o_n WHEN 6 THEN f.ac_n WHEN 7 THEN f.ch_n WHEN 8 THEN f.ind_n WHEN 9 THEN f.eu_n WHEN 10 THEN f.cd_a  END END AS Figure, CASE WHEN o.Ord = 7 AND f.ch_ok = 0 THEN NULL ELSE CASE o.Ord WHEN 1 THEN 'findings' WHEN 2 THEN 'rows' WHEN 3 THEN 'service principals' WHEN 4 THEN 'credentials' WHEN 5 THEN 'applications' WHEN 6 THEN 'findings' WHEN 7 THEN 'changes' WHEN 8 THEN 'inputs' WHEN 9 THEN 'credentials' WHEN 10 THEN 'applications'  END END AS Unit, CASE WHEN o.Ord = 7 AND f.ch_ok = 0 THEN NULL ELSE CASE o.Ord WHEN 1 THEN 'Signals, not proof.' WHEN 2 THEN NULL WHEN 3 THEN CASE WHEN f.tf_w > 0 THEN f.tf_w || ' open finding(s) on Tier 0 or Tier 1 objects, ' || f.tf_c || ' of priority 1 on Tier 0' END WHEN 4 THEN NULL WHEN 5 THEN CASE WHEN f.o_d > 0 THEN f.o_d || ' application(s) have every owner disabled' END WHEN 6 THEN NULL WHEN 7 THEN NULL WHEN 8 THEN f.ind_L WHEN 9 THEN CASE WHEN f.eu_m > 0 THEN f.eu_m || ' more ending in the window, with owners not collected' END WHEN 10 THEN CASE WHEN f.cd_n > 0 THEN f.cd_n || ' could not be fully judged: an input was not collected' END  END END AS Note, o.Ord AS Ord
FROM f CROSS JOIN ord o),
     tf(Topic, Feed, IsMain) AS (VALUES ('accepted', 'graph-app-role-assignments', 0), ('accepted', 'graph-application-owners', 0), ('accepted', 'graph-applications', 0), ('accepted', 'graph-service-principals', 0), ('accepted', 'graph-directory-role-assignments', 0), ('actions', 'graph-app-role-assignments', 0), ('actions', 'graph-application-owners', 0), ('actions', 'graph-applications', 0), ('actions', 'graph-directory-role-assignments', 0), ('actions', 'graph-oauth2-grants', 0), ('actions', 'graph-service-principals', 0), ('actions', 'graph-users', 0), ('changes', 'graph-app-role-assignments', 0), ('changes', 'graph-applications', 0), ('changes', 'graph-oauth2-grants', 0), ('changes', 'graph-service-principals', 0), ('conditions', 'graph-app-role-assignments', 0), ('conditions', 'graph-application-owners', 0), ('conditions', 'graph-applications', 0), ('conditions', 'graph-directory-role-assignments', 0), ('conditions', 'graph-oauth2-grants', 0), ('conditions', 'graph-service-principal-owners', 0), ('conditions', 'graph-service-principals', 0), ('credentials', 'graph-applications', 1), ('ending-unreachable', 'graph-applications', 1), ('ending-unreachable', 'graph-application-owners', 1), ('ending-unreachable', 'graph-service-principal-owners', 1), ('credentials', 'graph-service-principals', 0), ('ownership', 'graph-applications', 1), ('ownership', 'graph-application-owners', 0), ('summary', 'graph-applications', 0), ('summary', 'graph-service-principals', 0), ('tier', 'graph-service-principals', 1), ('tier', 'graph-app-role-assignments', 0), ('tier', 'graph-directory-role-assignments', 0)),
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
       CASE WHEN tm.MainNone > 0 OR (s.Figure = 0 AND tm.Part > 0) THEN NULL ELSE s.Figure END AS Figure, CASE WHEN tm.MainNone > 0 OR (s.Figure = 0 AND tm.Part > 0) THEN NULL ELSE s.Unit END AS Unit, CASE WHEN tm.MainNone > 0 THEN NULL WHEN tm.Part > 0 AND (s.Figure IS NOT NULL OR s.State = 'good' OR s.Sentence IS NULL) THEN 'partial' ELSE s.Note END AS Note, s.Ord AS Ord
FROM s LEFT JOIN tm ON tm.Topic = s.Topic;

-- The status of the pack: App_StatusCore (kept: built after every load, because it reads many heavy views) plus the topic data-age, read live from the engine's freshness view so that a feed that goes late shows without a rebuild.
-- Columns: Pack, Topic, Title, Sentence, State, Figure, Unit, Note, Ord (the house shape; the topics and their sentences are described above), then on every row, appended: AsOfUtc (the time the day counts are as of: the start of the last complete load of the feeds graph-applications and graph-service-principals, never the clock at reading; the clock is used only when no such load exists),
-- DayCountSentence ("Day counts are as of ...": credential days to expiry, ExpiresIn7/14/30 and ages are counted to that collection time, so a store read weeks later does not age; the KEPT results (App_Usage, App_Finding, App_Counter, App_StatusCore) were built at the time the sentence names and
-- carry the day counts of that time; days since a token was issued are counted to the activity feed's own as-of, never to today), IsDemo (1 when the store carries the demo marker of its Meta table, else 0) and DemoSentence
-- ('Demonstration data: every name is invented.' or NULL).
DROP VIEW IF EXISTS App_Status;
CREATE VIEW App_Status AS
WITH da AS MATERIALIZED (SELECT COUNT(*) AS n, group_concat(COALESCE(Feed, 'no feed'), ', ') AS L FROM Mgg_PackFreshness WHERE Pack = 'apps' AND State <> 'Fresh'),
     cx AS MATERIALIZED (SELECT strftime('%Y-%m-%dT%H:%M:%SZ', (SELECT DataDateUtc FROM App_DataDate)) AS AsOf, (SELECT MIN(BuiltUtc) FROM KeptResult WHERE Report = 'apps') AS Built,
                                (SELECT MAX(EndedUtc) FROM Load WHERE Feed = 'graph-app-signin-activity' AND Status = 'Complete') AS TokenAsOf,
                                CASE WHEN EXISTS (SELECT 1 FROM Meta WHERE "Key" = 'DemoMarker') THEN 1 ELSE 0 END AS Demo)
SELECT s.Pack AS Pack, s.Topic AS Topic, s.Title AS Title, s.Sentence AS Sentence, s.State AS State, s.Figure AS Figure, s.Unit AS Unit, s.Note AS Note, s.Ord AS Ord,
       cx.AsOf AS AsOfUtc,
       'Day counts are as of ' || substr(cx.AsOf, 1, 16) || ' UTC, the last complete collection of applications and service principals (not the time of reading; the topic data-age tells when a source is late); the kept results were built ' || COALESCE(substr(cx.Built, 1, 16) || ' UTC', 'never') || '; days since a token was issued are counted to '
           || COALESCE(substr(cx.TokenAsOf, 1, 10), 'the activity record, which was not collected') AS DayCountSentence,
       cx.Demo AS IsDemo, CASE WHEN cx.Demo = 1 THEN 'Demonstration data: every name is invented.' END AS DemoSentence
FROM (SELECT Pack, Topic, Title, Sentence, State, Figure, Unit, Note, Ord FROM App_StatusCore
      UNION ALL
      SELECT 'apps', 'data-age', 'Data age', CASE WHEN da.n < 1000 THEN CAST(da.n AS TEXT) WHEN da.n < 1000000 THEN (da.n / 1000) || ',' || printf('%03d', da.n % 1000) WHEN da.n < 1000000000 THEN (da.n / 1000000) || ',' || printf('%03d', (da.n / 1000) % 1000) || ',' || printf('%03d', da.n % 1000) ELSE CAST(da.n AS TEXT) END || ' ' || CASE WHEN da.n = 1 THEN 'source' ELSE 'sources' END || ' not fresh', CASE WHEN da.n > 0 THEN 'warn' ELSE 'good' END, da.n, 'sources', da.L, 11 FROM da) s CROSS JOIN cx;

-- One row: how current the data behind the apps pack is, built the same way as Licence_PackStatus without its money columns. From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness, because Mgg_PackFreshness shows only the START of the newest complete load
-- (LastCompleteUtc) and the time that counts for "data as of" is the END (Feed_DataFreshness.LastCompleteEndedUtc), which is the one used here.
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc   the oldest and newest end time of the newest complete load per feed, and the feed that sets the oldest (NULL when nothing has completed)
--   FeedCount, FeedsNotFresh   feeds of the pack (landing tables no feed fills are not sources), and those whose State in Mgg_PackFreshness is not 'Fresh' (Late, Failing, Never, Off)
--   FeedsNeverCompleted        feeds of the pack that have no complete load at all; the sentence names up to three ('2 sources never loaded: a, b. Oldest loaded source: ...'); they are counted in FeedsNotFresh too
--   DataAsOfSentence   'Oldest source: {feed}, {time}. {k} of {n} sources are not fresh.', 'All {n} sources are fresh.', or an honest sentence when nothing has been collected
--   ControlCount, HasControl, ControlNote (after DataAsOfSentence)  how many controls are set up for this pack (the rows of Setup_Control that App_Control reads: a key, and Pack empty or 'apps'), 1 when at least one, and the sentence a page says:
--                      'No control is set up ...' without any (so a page can say "not set up" without reading App_Control), 'One control is set up.', '{n} controls are set up.'
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS App_PackStatus;
CREATE VIEW App_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'apps' AND p.Feed IS NOT NULL),
     a AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN State <> 'Fresh' THEN 1 ELSE 0 END), 0) AS K, MIN(E) AS O, MAX(E) AS W, COUNT(E) AS Done, COALESCE(SUM(CASE WHEN E IS NULL AND C = 'partial' THEN 1 ELSE 0 END), 0) AS Part FROM f),
     o AS MATERIALIZED (SELECT MIN(Feed) AS Feed FROM f WHERE E = (SELECT O FROM a)),
     nv AS MATERIALIZED (SELECT group_concat(Feed, ', ' ORDER BY Feed) AS Names FROM (SELECT Feed FROM f WHERE E IS NULL AND C <> 'partial' ORDER BY Feed LIMIT 3)),
     con AS MATERIALIZED (SELECT COUNT(*) AS N FROM Setup_Control WHERE NULLIF(trim(ControlKey), '') IS NOT NULL AND lower(COALESCE(NULLIF(trim(Pack), ''), 'apps')) = 'apps')
SELECT a.O AS OldestCompleteUtc, o.Feed AS OldestFeed, a.W AS NewestCompleteUtc, a.N AS FeedCount, a.K AS FeedsNotFresh, a.N - a.Done - a.Part AS FeedsNeverCompleted,
       CASE WHEN a.N = 0 THEN 'No source is registered for this pack, so nothing has been collected.'
            WHEN a.Done = 0 AND a.Part > 0 THEN 'Nothing has been collected completely yet: ' || a.Part || CASE WHEN a.Part = 1 THEN ' source has' ELSE ' sources have' END || ' been loaded in part only' || CASE WHEN a.N > a.Part THEN ', ' || (a.N - a.Part) || ' never loaded' ELSE '' END || '.'
            WHEN a.Done = 0 THEN 'Nothing has been collected yet: ' || CASE WHEN a.N = 1 THEN 'the only source has' ELSE 'none of the ' || a.N || ' sources has' END || ' completed a load.'
            ELSE CASE WHEN a.N - a.Done - a.Part > 0 THEN (a.N - a.Done - a.Part) || CASE WHEN a.N - a.Done - a.Part = 1 THEN ' source' ELSE ' sources' END || ' never loaded: ' || nv.Names || CASE WHEN a.N - a.Done - a.Part > 3 THEN ' and ' || (a.N - a.Done - a.Part - 3) || ' more' ELSE '' END || '. ' ELSE '' END || CASE WHEN a.Part > 0 THEN a.Part || CASE WHEN a.Part = 1 THEN ' source' ELSE ' sources' END || ' loaded in part only. ' ELSE '' END || CASE WHEN a.N > a.Done THEN 'Oldest loaded source: ' ELSE 'Oldest source: ' END || o.Feed || ', ' || substr(replace(a.O, 'T', ' '), 1, 16) || ' UTC. '
                 || CASE WHEN a.K = 0 THEN CASE WHEN a.N = 1 THEN 'The only source is fresh.' ELSE 'All ' || a.N || ' sources are fresh.' END
                         ELSE a.K || ' of ' || a.N || CASE WHEN a.N = 1 THEN ' source' ELSE ' sources' END || CASE WHEN a.K = 1 THEN ' is' ELSE ' are' END || ' not fresh.' END END AS DataAsOfSentence,
       con.N AS ControlCount, CASE WHEN con.N > 0 THEN 1 ELSE 0 END AS HasControl,
       CASE WHEN con.N = 0 THEN 'No control is set up (the setup table Control, see setup-tables\Control.example.csv), so compliance is not measured.' WHEN con.N = 1 THEN 'One control is set up.' ELSE con.N || ' controls are set up.' END AS ControlNote,
       a.Part AS FeedsPartial
FROM a CROSS JOIN o CROSS JOIN nv CROSS JOIN con;
-- The one-sentence verdict of the pack: the first-look row. It names the most urgent thing, with its figure. The order is fixed: the first topic that is 'crit', in the order tier, ending-unreachable (a credential ends within the window and nobody who can be reached owns it: the worse case), credentials, actions;
-- else the first that is 'warn', in the order tier, ownership, credentials, actions, conditions, indicators, data-age; else 'Nothing needs attention first' with the open findings sentence (State 'good').
-- Columns: Pack, Verdict ('first-look'), Sentence, State, Topic (the status topic it comes from), Figure, Unit, Ord.
DROP VIEW IF EXISTS App_Verdict;
CREATE VIEW App_Verdict AS
SELECT 'apps' AS Pack, 'first-look' AS Verdict,
       CASE WHEN r.Rk IS NULL THEN 'Nothing needs attention first: ' || r.ActSentence
            ELSE CASE r.State WHEN 'crit' THEN 'Most urgent: ' ELSE 'Next to look at: ' END || r.Sentence || ' (' || lower(r.Title) || ')' END AS Sentence,
       CASE WHEN r.Rk IS NULL THEN 'good' ELSE r.State END AS State,
       CASE WHEN r.Rk IS NULL THEN 'actions' ELSE r.Topic END AS Topic,
       CASE WHEN r.Rk IS NULL THEN r.ActFigure ELSE r.Figure END AS Figure,
       CASE WHEN r.Rk IS NULL THEN 'findings' ELSE r.Unit END AS Unit, 1 AS Ord
FROM (SELECT x.*, ROW_NUMBER() OVER (ORDER BY CASE WHEN x.Rk IS NULL THEN 1 ELSE 0 END, x.Rk) AS Rn
      FROM (SELECT s.Topic, s.Title, s.Sentence, s.State, s.Figure, s.Unit,
                   CASE WHEN s.State = 'crit' THEN CASE s.Topic WHEN 'tier' THEN 1 WHEN 'ending-unreachable' THEN 2 WHEN 'credentials' THEN 3 WHEN 'actions' THEN 4 ELSE 5 END
                        WHEN s.State = 'warn' THEN CASE s.Topic WHEN 'tier' THEN 11 WHEN 'ownership' THEN 12 WHEN 'credentials' THEN 13 WHEN 'actions' THEN 14 WHEN 'conditions' THEN 14.5 WHEN 'indicators' THEN 15 WHEN 'data-age' THEN 16 ELSE 19 END END AS Rk,
                   MAX(CASE WHEN s.Topic = 'actions' THEN s.Sentence END) OVER () AS ActSentence, MAX(CASE WHEN s.Topic = 'actions' THEN s.Figure END) OVER () AS ActFigure
            FROM App_Status s) x) r
WHERE r.Rn = 1;

-- Compliance as data, not as claims: one row per control of Setup_Control (columns ControlKey, Title, Requirement, Reference, DecidedByRule, DecidedByMeasure, Pack; the customer writes the references, the shipped example only has invented
-- generic controls). A control is decided by a RULE of the pack (the objects with an open finding of the rule do not comply; an accepted finding counts as complying and is counted in Accepted) or by a MEASURE (a flag column of App_Usage:
-- NoActiveOwner, UnusedWithOwner, UnusedNoOwner, NoAppOnlyToken30, NoAppOnlyToken90, CredentialExpired, CredentialEnding30, ExpiredButUsed: a 1 does not comply). Only rows of the pack with Pack 'apps' (or empty) are read.
--   Total the objects of this tenant that were judged; Compliant, NotCompliant, Accepted, NotAssessed (the measure could not be said: NULL). CompliantSharePercent = the share of Compliant in Total, cut (not rounded) to one decimal, so it is 100 only
--   when everything complies. State 'Measured', 'Rule switched off', 'Not collected' (the input the rule or measure needs was not collected: nothing is claimed) or 'Unknown rule or measure'. DataAsOf: the newest complete load of graph-applications.
--   Note is always 'indicative, not an audit attestation'.
DROP VIEW IF EXISTS App_Control;
CREATE VIEW App_Control AS
WITH k_c AS MATERIALIZED (
         SELECT trim(ControlKey) AS ControlKey, Title, Requirement, Reference, upper(NULLIF(trim(DecidedByRule), '')) AS R, NULLIF(trim(DecidedByMeasure), '') AS M
         FROM Setup_Control WHERE NULLIF(trim(ControlKey), '') IS NOT NULL AND lower(COALESCE(NULLIF(trim(Pack), ''), 'apps')) = 'apps'),
     k_u AS MATERIALIZED (SELECT AppKey, NoActiveOwner, UnusedWithOwner, UnusedNoOwner, NoAppOnlyToken30, NoAppOnlyToken90, CredentialExpired, CredentialEnding30, ExpiredButUsed FROM App_UsageFlag WHERE InScope = 1),
     k_f AS MATERIALIZED (SELECT AppKey, Rule, Accepted FROM App_Finding),
     k_a AS MATERIALIZED (
         SELECT k_c.ControlKey AS CK, COUNT(DISTINCT u.AppKey) AS Pop,
                COUNT(DISTINCT CASE WHEN k_c.R IS NOT NULL AND fx.Accepted = 0 THEN u.AppKey END) AS RBad, COUNT(DISTINCT CASE WHEN k_c.R IS NOT NULL AND fx.Accepted = 1 THEN u.AppKey END) AS RAcc,
                SUM(CASE WHEN k_c.R IS NULL AND CASE k_c.M WHEN 'NoActiveOwner' THEN u.NoActiveOwner WHEN 'UnusedWithOwner' THEN u.UnusedWithOwner WHEN 'UnusedNoOwner' THEN u.UnusedNoOwner WHEN 'NoAppOnlyToken30' THEN u.NoAppOnlyToken30 WHEN 'NoAppOnlyToken90' THEN u.NoAppOnlyToken90 WHEN 'CredentialExpired' THEN u.CredentialExpired WHEN 'CredentialEnding30' THEN u.CredentialEnding30 WHEN 'ExpiredButUsed' THEN u.ExpiredButUsed END = 1 THEN 1 ELSE 0 END) AS MBad, SUM(CASE WHEN k_c.R IS NULL AND CASE k_c.M WHEN 'NoActiveOwner' THEN u.NoActiveOwner WHEN 'UnusedWithOwner' THEN u.UnusedWithOwner WHEN 'UnusedNoOwner' THEN u.UnusedNoOwner WHEN 'NoAppOnlyToken30' THEN u.NoAppOnlyToken30 WHEN 'NoAppOnlyToken90' THEN u.NoAppOnlyToken90 WHEN 'CredentialExpired' THEN u.CredentialExpired WHEN 'CredentialEnding30' THEN u.CredentialEnding30 WHEN 'ExpiredButUsed' THEN u.ExpiredButUsed END IS NULL THEN 1 ELSE 0 END) AS Na
         FROM k_c CROSS JOIN k_u u LEFT JOIN k_f fx ON fx.AppKey = u.AppKey AND fx.Rule = k_c.R GROUP BY k_c.ControlKey),
     k_x AS MATERIALIZED (
         SELECT k_c.*, rl.Rule AS RuleKnown, rl.Mode AS RuleMode, CASE WHEN k_c.R IS NOT NULL THEN COALESCE(ds.DataState, 'Collected') END AS RuleData, CASE WHEN k_c.R IS NULL THEN ds.Name END AS MeasureKnown,
                CASE WHEN k_c.R IS NULL THEN ds.DataState END AS MeasureData, COALESCE(a.Pop, 0) AS Pop, CASE WHEN k_c.R IS NULL THEN COALESCE(a.MBad, 0) WHEN rl.Mode = 'Observe' THEN 0 ELSE COALESCE(a.RBad, 0) END AS Bad, COALESCE(a.RAcc, 0) AS Acc, COALESCE(a.Na, 0) AS Na
         FROM k_c LEFT JOIN App_RuleBase rl ON rl.Rule = k_c.R LEFT JOIN App_DataState ds ON ds.Subject = CASE WHEN k_c.R IS NOT NULL THEN 'Rule' ELSE 'Measure' END AND ds.Name = COALESCE(k_c.R, k_c.M)
         LEFT JOIN k_a a ON a.CK = k_c.ControlKey),
     k_y AS MATERIALIZED (
         SELECT k_x.*, CASE WHEN k_x.R IS NOT NULL AND k_x.RuleKnown IS NULL THEN 'Unknown rule or measure' WHEN k_x.R IS NULL AND k_x.MeasureKnown IS NULL THEN 'Unknown rule or measure'
                          WHEN k_x.R IS NOT NULL AND k_x.RuleMode = 'Off' THEN 'Rule switched off' WHEN k_x.R IS NOT NULL AND k_x.RuleData = 'Not collected' THEN 'Not collected'
                          WHEN k_x.R IS NULL AND k_x.MeasureData = 'Not collected' THEN 'Not collected' ELSE 'Measured' END AS St,
                CASE WHEN k_x.R IS NOT NULL THEN k_x.Pop ELSE k_x.Pop - k_x.Na END AS Total0
         FROM k_x)
SELECT k_y.ControlKey AS ControlKey, k_y.Title AS Title, k_y.Requirement AS Requirement, k_y.Reference AS Reference,
       CASE WHEN k_y.R IS NOT NULL THEN 'Rule ' || k_y.R ELSE 'Measure ' || k_y.M END AS DecidedBy, k_y.St AS State,
       CASE WHEN k_y.St = 'Measured' THEN k_y.Total0 - k_y.Bad END AS Compliant, CASE WHEN k_y.St = 'Measured' THEN k_y.Total0 END AS Total, CASE WHEN k_y.St = 'Measured' THEN k_y.Bad END AS NotCompliant,
       CASE WHEN k_y.St = 'Measured' THEN k_y.Acc END AS Accepted, CASE WHEN k_y.St = 'Measured' THEN k_y.Na END AS NotAssessed,
       CASE WHEN k_y.St = 'Measured' AND k_y.Total0 > 0 THEN ((1000 * (k_y.Total0 - k_y.Bad)) / k_y.Total0) / 10.0 END AS CompliantSharePercent,
       (SELECT MAX(EndedUtc) FROM Load WHERE Feed = 'graph-applications' AND Status = 'Complete') AS DataAsOf, 'indicative, not an audit attestation' AS Note
FROM k_y;
-- The owner side of the one vocabulary: one row per PERSON who is a technical owner of an application (the owner entries of its registration or of its enterprise application, people only).
--   Applications  how many applications they own (distinct, across both objects). ActiveOwnerOf  of those, how many they own as an ACTIVE owner. SoleOwnerApplications  how many applications they are the SOLE active owner of
--   (App_Usage.SoleOwner = 1: exactly one distinct active principal across both objects, and it is this person; not "an object with one owner entry"). PersonLabel, Department, Entity, AccountState from App_Person (NULL when the person is not in the users feed).
DROP VIEW IF EXISTS App_OwnerPerson;
CREATE VIEW App_OwnerPerson AS
WITH o AS MATERIALIZED (SELECT lower(OwnerId) AS PersonKey, AppKey, MAX(CASE WHEN OwnerState IN ('Active', 'Not known') THEN 1 ELSE 0 END) AS Act
                        FROM App_Owner WHERE OwnerId IS NOT NULL AND lower(COALESCE(OwnerType, '')) = 'user' GROUP BY lower(OwnerId), AppKey),
     a AS MATERIALIZED (SELECT AppKey, SoleOwner FROM App_Usage)
SELECT o.PersonKey AS PersonKey, COALESCE(p.PersonLabel, o.PersonKey) AS PersonLabel, p.Department AS Department, p.Entity AS Entity, p.AccountState AS AccountState,
       COUNT(*) AS Applications, SUM(o.Act) AS ActiveOwnerOf, SUM(CASE WHEN o.Act = 1 AND a.SoleOwner = 1 THEN 1 ELSE 0 END) AS SoleOwnerApplications
FROM o LEFT JOIN a ON a.AppKey = o.AppKey LEFT JOIN App_Person p ON p.PersonKey = o.PersonKey
GROUP BY o.PersonKey, p.PersonLabel, p.Department, p.Entity, p.AccountState;

-- ======================================================================================================================================
-- Who can really change an object, as people (item 12). Paths followed, from Microsoft's documentation and from what is landed (docs\field-guide\report-apps.md, "Who can change an application"):
--   1 the owner entries of the object (Entra_ApplicationOwner, Entra_ServicePrincipalOwner): the platform allows users and service principals as owners (a group cannot own an application or a service principal);
--   2 a service principal that owns the object: its own owners, one more step (transitive, repeated up to the depth setting);
--   3 a directory role assignment scoped to the single object (the scope of the assignment is the object's id): the holder is a user, a service principal or a role-assignable group, and a group is expanded to its members, nested groups too.
--   Tenant-wide holders of the roles that can change every application (App_TenantChanger) are a separate list, not added to each object.
-- A group or a service principal is expanded only when it appears as an owner or as the holder of a scoped role: the other groups of the tenant are never read.
-- ======================================================================================================================================

-- Where the question "who can change this object" starts: one row per owner entry and per scoped role assignment of an application or a service principal.
--   NodeId the principal's object id as landed; NodeType 'user', 'servicePrincipal', 'group' or 'other' (an owner kind that is not understood); NodeLabel its name; Enabled the AccountEnabled the owner call gave (empty when it did not).
--   StartKind 'Owner' (an owner entry) or 'Role' (a role assignment scoped to the object; RoleName says which role).
DROP VIEW IF EXISTS App_OwnerStart;
CREATE VIEW App_OwnerStart AS
WITH inv AS MATERIALIZED (SELECT lower(ApplicationId) AS AK, lower(ServicePrincipalId) AS SK, AppKey, Origin FROM App_InventoryBase),
     rd AS MATERIALIZED (SELECT lower(Id) AS K, DisplayName FROM Entra_DirectoryRoleDefinition_Current),
     sc AS MATERIALIZED (
         SELECT Id, PrincipalId, RoleDefinitionId, PrincipalType, PrincipalDisplayName, lower(trim(DirectoryScopeId, '/')) AS Sk FROM Entra_DirectoryRoleAssignment_Current WHERE NULLIF(trim(DirectoryScopeId, '/'), '') IS NOT NULL
         UNION SELECT Id, PrincipalId, RoleDefinitionId, PrincipalType, PrincipalDisplayName, lower(trim(AppScopeId, '/')) FROM Entra_DirectoryRoleAssignment_Current WHERE NULLIF(trim(AppScopeId, '/'), '') IS NOT NULL)
SELECT x.ObjectType AS ObjectType, x.ObjectKey AS ObjectKey, i.AppKey AS AppKey, i.Origin AS Origin, x.NodeId AS NodeId, x.NodeType AS NodeType, x.NodeLabel AS NodeLabel, x.Enabled AS Enabled, x.StartKind AS StartKind, x.RoleName AS RoleName
FROM (
    SELECT 'Application' AS ObjectType, lower(ApplicationId) AS ObjectKey, OwnerId AS NodeId,
           CASE lower(COALESCE(OwnerType, '')) WHEN 'user' THEN 'user' WHEN 'serviceprincipal' THEN 'servicePrincipal' WHEN 'group' THEN 'group' ELSE 'other' END AS NodeType,
           COALESCE(NULLIF(trim(DisplayName), ''), NULLIF(trim(UserPrincipalName), ''), OwnerId) AS NodeLabel, AccountEnabled AS Enabled, 'Owner' AS StartKind, NULL AS RoleName
    FROM Entra_ApplicationOwner_Current WHERE ApplicationId IS NOT NULL AND OwnerId IS NOT NULL
    UNION ALL
    SELECT 'Service principal', lower(ServicePrincipalId), OwnerId,
           CASE lower(COALESCE(OwnerType, '')) WHEN 'user' THEN 'user' WHEN 'serviceprincipal' THEN 'servicePrincipal' WHEN 'group' THEN 'group' ELSE 'other' END,
           COALESCE(NULLIF(trim(DisplayName), ''), NULLIF(trim(UserPrincipalName), ''), OwnerId), AccountEnabled, 'Owner', NULL
    FROM Entra_ServicePrincipalOwner_Current WHERE ServicePrincipalId IS NOT NULL AND OwnerId IS NOT NULL
    UNION ALL
    SELECT CASE WHEN inv.AK = sc.Sk THEN 'Application' ELSE 'Service principal' END, sc.Sk, sc.PrincipalId,
           CASE lower(COALESCE(sc.PrincipalType, '')) WHEN 'user' THEN 'user' WHEN 'serviceprincipal' THEN 'servicePrincipal' WHEN 'group' THEN 'group' ELSE 'other' END,
           COALESCE(NULLIF(trim(sc.PrincipalDisplayName), ''), sc.PrincipalId), NULL, 'Role', rd.DisplayName
    FROM sc JOIN inv ON inv.AK = sc.Sk OR inv.SK = sc.Sk LEFT JOIN rd ON rd.K = lower(sc.RoleDefinitionId) WHERE sc.PrincipalId IS NOT NULL) x
LEFT JOIN inv i ON i.AK = x.ObjectKey OR i.SK = x.ObjectKey;

-- The expansion of every group and service principal that is a starting point (App_OwnerStart): one row per root and everything below it, to the depth of the setting OwnerExpandDepth (default 5; the first step is the
-- owner entry itself, so a root is followed OwnerExpandDepth - 1 steps). A group gives its direct members (users, service principals, nested groups), a service principal gives its owners. A principal already on the way down
-- is not followed again (a cycle ends there). Root is the starting principal's id, Node what was reached (Depth 0 is the root itself), NodeType 'user', 'servicePrincipal', 'group' or 'other', Chain the names of the groups and
-- service principals from the root down to the node, joined with ' > '. Kept as a table (kept.txt): it is the only place where membership rows are read.
DROP VIEW IF EXISTS App_OwnerClosure;
CREATE VIEW App_OwnerClosure AS
WITH RECURSIVE
     lim AS MATERIALIZED (SELECT OwnerExpandDepth - 1 AS K FROM App_Setting),
     roots AS MATERIALIZED (SELECT DISTINCT NodeId, NodeType FROM App_OwnerStart WHERE NodeType IN ('group', 'servicePrincipal')),
     nl AS MATERIALIZED (SELECT id AS Id, displayName AS L FROM Entra_Group_Current UNION ALL SELECT Id, DisplayName FROM Entra_ServicePrincipal_Current),
     cl(Root, Node, NodeType, Depth, Seen, Chain) AS (
         SELECT r.NodeId, r.NodeId, r.NodeType, 0, '|' || lower(r.NodeId) || '|', COALESCE((SELECT L FROM nl WHERE nl.Id = r.NodeId LIMIT 1), r.NodeId) FROM roots r
         UNION ALL
         SELECT cl.Root, m.memberId,
                CASE WHEN lower(COALESCE(m.ODataType, '')) LIKE '%user' THEN 'user' WHEN lower(COALESCE(m.ODataType, '')) LIKE '%serviceprincipal' THEN 'servicePrincipal' WHEN lower(COALESCE(m.ODataType, '')) LIKE '%group' THEN 'group' ELSE 'other' END,
                cl.Depth + 1, cl.Seen || lower(m.memberId) || '|',
                CASE WHEN lower(COALESCE(m.ODataType, '')) LIKE '%group' OR lower(COALESCE(m.ODataType, '')) LIKE '%serviceprincipal' THEN cl.Chain || ' > ' || COALESCE((SELECT L FROM nl WHERE nl.Id = m.memberId LIMIT 1), m.memberId) ELSE cl.Chain END
         FROM cl JOIN Entra_GroupMember_Current m ON m.groupId = cl.Node
         WHERE cl.NodeType = 'group' AND cl.Depth < (SELECT K FROM lim) AND m.memberId IS NOT NULL AND instr(cl.Seen, '|' || lower(m.memberId) || '|') = 0
         UNION ALL
         SELECT cl.Root, so.OwnerId,
                CASE lower(COALESCE(so.OwnerType, '')) WHEN 'user' THEN 'user' WHEN 'serviceprincipal' THEN 'servicePrincipal' WHEN 'group' THEN 'group' ELSE 'other' END,
                cl.Depth + 1, cl.Seen || lower(so.OwnerId) || '|',
                CASE WHEN lower(COALESCE(so.OwnerType, '')) IN ('group', 'serviceprincipal') THEN cl.Chain || ' > ' || COALESCE((SELECT L FROM nl WHERE nl.Id = so.OwnerId LIMIT 1), so.OwnerId) ELSE cl.Chain END
         FROM cl JOIN Entra_ServicePrincipalOwner_Current so ON so.ServicePrincipalId = cl.Node
         WHERE cl.NodeType = 'servicePrincipal' AND cl.Depth < (SELECT K FROM lim) AND so.OwnerId IS NOT NULL AND instr(cl.Seen, '|' || lower(so.OwnerId) || '|') = 0)
SELECT Root, Node, NodeType, Depth, Chain FROM cl;

-- What could not be expanded, one row per root and reason: 'members of group G not collected' (the group is not in the groups feed, so its members are not known), 'owners of service principal S not collected' (the owner
-- visit has not read it), 'depth limit reached below X' (a group or service principal at the last step still has members or owners). Root is the id of the starting principal, Node the principal the reason is about.
DROP VIEW IF EXISTS App_OwnerNodeGap;
CREATE VIEW App_OwnerNodeGap AS
WITH cc AS MATERIALIZED (SELECT Root, Node, NodeType, Depth, Chain FROM App_OwnerClosure),
     os0 AS MATERIALIZED (SELECT NodeId, MIN(NodeLabel) AS L FROM App_OwnerStart GROUP BY NodeId),
     lim AS MATERIALIZED (SELECT OwnerExpandDepth - 1 AS K FROM App_Setting),
     g AS MATERIALIZED (SELECT lower(id) AS K, displayName AS L FROM Entra_Group_Current),
     sv AS MATERIALIZED (SELECT DISTINCT lower(ServicePrincipalId) AS K FROM Entra_ServicePrincipalOwnerVisit_Current),
     sn AS MATERIALIZED (SELECT lower(Id) AS K, DisplayName AS L FROM Entra_ServicePrincipal_Current)
SELECT c.Root AS Root, c.Node AS Node,
       CASE WHEN c.NodeType = 'group' AND g.K IS NULL THEN 'members of group ' || COALESCE((SELECT L FROM os0 WHERE os0.NodeId = c.Node), substr(lower(c.Node), 1, 8)) || ' not collected'
            WHEN c.NodeType = 'servicePrincipal' AND sv.K IS NULL THEN 'owners of service principal ' || COALESCE(sn.L, (SELECT L FROM os0 WHERE os0.NodeId = c.Node), lower(c.Node)) || ' not collected' END AS Reason
FROM cc c LEFT JOIN g ON g.K = lower(c.Node) LEFT JOIN sv ON sv.K = lower(c.Node) LEFT JOIN sn ON sn.K = lower(c.Node)
WHERE (c.NodeType = 'group' AND g.K IS NULL) OR (c.NodeType = 'servicePrincipal' AND sv.K IS NULL)
UNION ALL
SELECT c.Root, c.Node, 'depth limit reached below ' || COALESCE(g.L, sn.L, lower(c.Node))
FROM cc c LEFT JOIN g ON g.K = lower(c.Node) LEFT JOIN sn ON sn.K = lower(c.Node)
WHERE c.Depth = (SELECT K FROM lim) AND ((c.NodeType = 'group' AND EXISTS (SELECT 1 FROM Entra_GroupMember_Current m WHERE m.groupId = c.Node))
                                        OR (c.NodeType = 'servicePrincipal' AND EXISTS (SELECT 1 FROM Entra_ServicePrincipalOwner_Current o WHERE o.ServicePrincipalId = c.Node)));

-- One row per object and person who can change it: the people behind the owner entries and the scoped roles, groups and service principals expanded. A person reached twice is one row (the shortest path).
--   ObjectType, ObjectKey (the object's id, lower case), AppKey, AppLabel, PersonKey (user id, lower case), PersonLabel, PersonState 'Active' or 'Disabled' (the owner call's answer for a direct owner, else the users feed;
--   NULL when neither knows), IsGuest (NULL when the users feed does not know the person), Depth (1 = on the object itself, 2 = one step away: a member of a group that is an owner, an owner of a service principal that is an owner),
--   PathKind 'Direct owner', 'Role holder', 'Through a service principal', 'Through a group', Path the way in words (for example 'Member of group Finance Team > Payroll Admins, which holds the role Application Administrator
--   scoped to this application'), RootLabel and RootType (the group or service principal it came through; empty for a direct entry), RoleName (for a scoped role).
DROP VIEW IF EXISTS App_EffectiveOwner;
CREATE VIEW App_EffectiveOwner AS
WITH st AS MATERIALIZED (SELECT * FROM App_OwnerStart),
     cl AS MATERIALIZED (SELECT Root, Node, NodeType, Depth, Chain FROM App_OwnerClosure),
     us AS MATERIALIZED (SELECT lower(Id) AS K, COALESCE(NULLIF(trim(DisplayName), ''), NULLIF(trim(UserPrincipalName), '')) AS L, CASE WHEN lower(CAST(AccountEnabled AS TEXT)) IN ('0', 'false') THEN 'Disabled' WHEN AccountEnabled IS NULL THEN NULL ELSE 'Active' END AS S,
                                CASE WHEN lower(COALESCE(trim(UserType), '')) = 'guest' THEN 1 ELSE 0 END AS G FROM Entra_User_Current),
     pe AS MATERIALIZED (
         SELECT s.ObjectType AS ObjectType, s.ObjectKey AS ObjectKey, s.AppKey AS AppKey, lower(s.NodeId) AS PersonKey, s.NodeLabel AS RawLabel,
                CASE WHEN s.Enabled IN (0, '0', 'false', 'False') THEN 'Disabled' WHEN s.Enabled IN (1, '1', 'true', 'True') THEN 'Active' END AS OwnerCallState,
                1 AS Depth, s.StartKind AS StartKind, s.RoleName AS RoleName, CAST(NULL AS TEXT) AS Chain, CAST(NULL AS TEXT) AS RootLabel, CAST(NULL AS TEXT) AS RootType
         FROM st s WHERE s.NodeType = 'user'
         UNION ALL
         SELECT s.ObjectType, s.ObjectKey, s.AppKey, lower(c.Node), NULL, NULL, 1 + c.Depth, s.StartKind, s.RoleName, c.Chain, s.NodeLabel, s.NodeType
         FROM st s JOIN cl c ON c.Root = s.NodeId
         WHERE s.NodeType IN ('group', 'servicePrincipal') AND c.NodeType = 'user'),
     rk AS MATERIALIZED (SELECT pe.*, ROW_NUMBER() OVER (PARTITION BY ObjectType, ObjectKey, PersonKey ORDER BY Depth, CASE StartKind WHEN 'Owner' THEN 0 ELSE 1 END, Chain) AS Rn FROM pe)
SELECT rk.ObjectType AS ObjectType, rk.ObjectKey AS ObjectKey, rk.AppKey AS AppKey, i.AppLabel AS AppLabel, rk.PersonKey AS PersonKey, COALESCE(us.L, rk.RawLabel, substr(rk.PersonKey, 1, 8) || ' (name not readable)') AS PersonLabel,
       COALESCE(rk.OwnerCallState, us.S) AS PersonState, us.G AS IsGuest, rk.Depth AS Depth,
       CASE WHEN rk.Depth = 1 AND rk.StartKind = 'Owner' THEN 'Direct owner' WHEN rk.Depth = 1 THEN 'Role holder' WHEN rk.RootType = 'servicePrincipal' THEN 'Through a service principal' ELSE 'Through a group' END AS PathKind,
       CASE WHEN rk.Depth = 1 AND rk.StartKind = 'Owner' THEN 'Owner of this ' || CASE rk.ObjectType WHEN 'Application' THEN 'application' ELSE 'service principal' END
            WHEN rk.Depth = 1 THEN 'Holds the role ' || COALESCE(rk.RoleName, '(unknown role)') || ' scoped to this ' || CASE rk.ObjectType WHEN 'Application' THEN 'application' ELSE 'service principal' END
            WHEN rk.StartKind = 'Owner' THEN CASE rk.RootType WHEN 'servicePrincipal' THEN 'Owner of service principal ' ELSE 'Member of group ' END || rk.Chain || ', which owns this ' || CASE rk.ObjectType WHEN 'Application' THEN 'application' ELSE 'service principal' END
            ELSE CASE rk.RootType WHEN 'servicePrincipal' THEN 'Owner of service principal ' ELSE 'Member of group ' END || rk.Chain || ', which holds the role ' || COALESCE(rk.RoleName, '(unknown role)') || ' scoped to this ' || CASE rk.ObjectType WHEN 'Application' THEN 'application' ELSE 'service principal' END END AS Path,
       rk.RootLabel AS RootLabel, rk.RootType AS RootType, rk.RoleName AS RoleName, rk.StartKind AS StartKind
FROM rk LEFT JOIN us ON us.K = rk.PersonKey LEFT JOIN (SELECT AppKey, MIN(AppLabel) AS AppLabel FROM App_InventoryBase GROUP BY AppKey) i ON i.AppKey = rk.AppKey
WHERE rk.Rn = 1;

-- Per object (application and service principal): the owner entries and the people behind them. One row per object of the inventory; kept as a table (kept.txt).
--   DirectOwners  the owner entries (all kinds). EffectiveOwners  distinct people who can change it after the expansion; EffectiveDisabled and EffectiveGuests  how many of them are disabled / guests, EMPTY when the state of
--   a person is not known (EffectiveUnknownState counts those), never 0 for unknown. EffectiveState 'Collected' or 'Not collected': 'Not collected' whenever any part of the expansion could not be done (EffectiveStateReason says
--   what, in words: owners not collected for the object, role assignments not collected, members of a group not collected, owners of a service principal not collected, depth limit reached). EffectiveOwners is empty when it is
--   0 only because nothing could be read; otherwise it is the number found (at least that many when the state is 'Not collected').
--   TopVia*  the group or service principal through which most of the people come (TopViaLabel, TopViaType 'group' or 'servicePrincipal', TopViaStartKind 'Owner' or 'Role', TopViaRole, TopViaPeople).
DROP VIEW IF EXISTS App_OwnerEffective;
CREATE VIEW App_OwnerEffective AS
WITH os0 AS MATERIALIZED (SELECT ObjectType, ObjectKey, NodeId, NodeType, StartKind FROM App_OwnerStart),
     ng AS MATERIALIZED (SELECT Root, Reason FROM App_OwnerNodeGap),
     obj AS MATERIALIZED (SELECT 'Application' AS ObjectType, lower(ApplicationId) AS ObjectKey, AppKey FROM App_InventoryBase WHERE ApplicationId IS NOT NULL
                          UNION ALL SELECT 'Service principal', lower(ServicePrincipalId), AppKey FROM App_InventoryBase WHERE ServicePrincipalId IS NOT NULL),
     de AS MATERIALIZED (SELECT ObjectType, ObjectKey, COUNT(*) AS N FROM os0 WHERE StartKind = 'Owner' GROUP BY ObjectType, ObjectKey),
     ee AS MATERIALIZED (SELECT ObjectType, ObjectKey, PersonState, IsGuest, RootLabel, RootType, StartKind, RoleName FROM App_EffectiveOwner),
     pc AS MATERIALIZED (SELECT ObjectType, ObjectKey, COUNT(*) AS People, SUM(CASE WHEN PersonState = 'Disabled' THEN 1 ELSE 0 END) AS Dis, SUM(CASE WHEN IsGuest = 1 THEN 1 ELSE 0 END) AS Gst,
                                SUM(CASE WHEN PersonState IS NULL OR IsGuest IS NULL THEN 1 ELSE 0 END) AS Unk
                         FROM ee GROUP BY ObjectType, ObjectKey),
     vis AS MATERIALIZED (SELECT 'Application' AS ObjectType, lower(ApplicationId) AS ObjectKey, MAX(State) AS State FROM Entra_ApplicationOwnerVisit_Current GROUP BY lower(ApplicationId)
                          UNION ALL SELECT 'Service principal', lower(ServicePrincipalId), MAX(State) FROM Entra_ServicePrincipalOwnerVisit_Current GROUP BY lower(ServicePrincipalId)),
     rl AS MATERIALIZED (SELECT COUNT(*) AS N FROM Entra_DirectoryRoleAssignment_Current),
     gp AS MATERIALIZED (SELECT s.ObjectType AS ObjectType, s.ObjectKey AS ObjectKey, group_concat(DISTINCT g.Reason) AS Why
                         FROM os0 s JOIN ng g ON g.Root = s.NodeId WHERE s.NodeType IN ('group', 'servicePrincipal') GROUP BY s.ObjectType, s.ObjectKey),
     ot AS MATERIALIZED (SELECT ObjectType, ObjectKey, COUNT(*) AS N FROM os0 WHERE NodeType = 'other' GROUP BY ObjectType, ObjectKey),
     tv AS MATERIALIZED (
         SELECT ObjectType, ObjectKey, RootLabel, RootType, StartKind, RoleName, People FROM (
             SELECT ObjectType, ObjectKey, RootLabel, RootType, StartKind, RoleName, COUNT(*) AS People,
                    ROW_NUMBER() OVER (PARTITION BY ObjectType, ObjectKey ORDER BY COUNT(*) DESC, RootLabel) AS Rn
             FROM ee WHERE RootLabel IS NOT NULL GROUP BY ObjectType, ObjectKey, RootLabel, RootType, StartKind, RoleName) WHERE Rn = 1),
     x AS MATERIALIZED (
         SELECT o.ObjectType AS ObjectType, o.ObjectKey AS ObjectKey, o.AppKey AS AppKey, COALESCE(de.N, 0) AS Direct, COALESCE(pc.People, 0) AS People, pc.Dis AS Dis, pc.Gst AS Gst, COALESCE(pc.Unk, 0) AS Unk,
                CASE WHEN vis.State IS NULL THEN 'owners not collected for this object' END AS R1,
                CASE WHEN (SELECT N FROM rl) = 0 THEN 'role assignments not collected' END AS R2, gp.Why AS R3,
                CASE WHEN ot.N > 0 THEN ot.N || ' owner' || CASE WHEN ot.N = 1 THEN '' ELSE 's' END || ' of a kind that is not understood' END AS R4
         FROM obj o LEFT JOIN de ON de.ObjectType = o.ObjectType AND de.ObjectKey = o.ObjectKey LEFT JOIN pc ON pc.ObjectType = o.ObjectType AND pc.ObjectKey = o.ObjectKey
         LEFT JOIN vis ON vis.ObjectType = o.ObjectType AND vis.ObjectKey = o.ObjectKey LEFT JOIN gp ON gp.ObjectType = o.ObjectType AND gp.ObjectKey = o.ObjectKey LEFT JOIN ot ON ot.ObjectType = o.ObjectType AND ot.ObjectKey = o.ObjectKey)
SELECT x.ObjectType AS ObjectType, x.ObjectKey AS ObjectKey, x.AppKey AS AppKey, x.Direct AS DirectOwners,
       CASE WHEN x.People = 0 AND (x.R1 IS NOT NULL OR x.R2 IS NOT NULL OR x.R3 IS NOT NULL OR x.R4 IS NOT NULL) THEN NULL ELSE x.People END AS EffectiveOwners,
       CASE WHEN x.Unk > 0 OR (x.People = 0 AND (x.R1 IS NOT NULL OR x.R2 IS NOT NULL OR x.R3 IS NOT NULL OR x.R4 IS NOT NULL)) THEN NULL ELSE COALESCE(x.Dis, 0) END AS EffectiveDisabled,
       CASE WHEN x.Unk > 0 OR (x.People = 0 AND (x.R1 IS NOT NULL OR x.R2 IS NOT NULL OR x.R3 IS NOT NULL OR x.R4 IS NOT NULL)) THEN NULL ELSE COALESCE(x.Gst, 0) END AS EffectiveGuests,
       x.Unk AS EffectiveUnknownState,
       CASE WHEN x.R1 IS NOT NULL OR x.R2 IS NOT NULL OR x.R3 IS NOT NULL OR x.R4 IS NOT NULL THEN 'Not collected' ELSE 'Collected' END AS EffectiveState,
       CASE WHEN x.R1 IS NOT NULL OR x.R2 IS NOT NULL OR x.R3 IS NOT NULL OR x.R4 IS NOT NULL
            THEN substr(COALESCE(x.R1, '') || CASE WHEN x.R1 IS NOT NULL AND (x.R2 IS NOT NULL OR x.R3 IS NOT NULL OR x.R4 IS NOT NULL) THEN '; ' ELSE '' END || COALESCE(x.R2, '') ||
                        CASE WHEN x.R2 IS NOT NULL AND (x.R3 IS NOT NULL OR x.R4 IS NOT NULL) THEN '; ' ELSE '' END || COALESCE(x.R3, '') || CASE WHEN x.R3 IS NOT NULL AND x.R4 IS NOT NULL THEN '; ' ELSE '' END || COALESCE(x.R4, ''), 1, 400) END AS EffectiveStateReason,
       tv.RootLabel AS TopViaLabel, tv.RootType AS TopViaType, tv.StartKind AS TopViaStartKind, tv.RoleName AS TopViaRole, tv.People AS TopViaPeople
FROM x LEFT JOIN tv ON tv.ObjectType = x.ObjectType AND tv.ObjectKey = x.ObjectKey;

-- The groups and service principals that own or hold a scoped role on other objects, and what they reach: one row per starting principal.
--   GroupId, GroupLabel, NodeType ('group' or 'servicePrincipal'), MembershipKind ('Dynamic' or 'Assigned' for a group in the groups feed, empty otherwise), MembersCollected (1 = the group is in the groups feed / the service principal's owners were read; 0 = not),
--   People (distinct people below it, transitive, within the depth limit), Objects (applications and service principals it can change), Applications, Tier01Objects (of those, objects of Tier 0 or Tier 1), ThroughRoles (objects reached through a scoped role).
DROP VIEW IF EXISTS App_OwnerGroup;
CREATE VIEW App_OwnerGroup AS
WITH os0 AS MATERIALIZED (SELECT NodeId, NodeType, NodeLabel, ObjectType, ObjectKey, AppKey, StartKind FROM App_OwnerStart WHERE NodeType IN ('group', 'servicePrincipal')),
     cl AS MATERIALIZED (SELECT Root, Node, NodeType FROM App_OwnerClosure WHERE NodeType = 'user'),
     s AS MATERIALIZED (SELECT NodeId, NodeType, MIN(NodeLabel) AS L, COUNT(DISTINCT ObjectType || '|' || ObjectKey) AS Objs,
                               COUNT(DISTINCT CASE WHEN ObjectType = 'Application' THEN ObjectKey END) AS Apps, COUNT(DISTINCT CASE WHEN StartKind = 'Role' THEN ObjectType || '|' || ObjectKey END) AS Roles
                        FROM os0 GROUP BY NodeId, NodeType),
     t AS MATERIALIZED (SELECT st.NodeId AS NodeId, COUNT(DISTINCT st.ObjectType || '|' || st.ObjectKey) AS N FROM os0 st JOIN App_Tier tr ON tr.AppKey = st.AppKey AND tr.TierRank <= 1 GROUP BY st.NodeId),
     pp AS MATERIALIZED (SELECT Root, COUNT(DISTINCT lower(Node)) AS N FROM cl GROUP BY Root),
     g AS MATERIALIZED (SELECT id AS Id, CASE WHEN (membershipRule IS NOT NULL AND trim(membershipRule) <> '') OR instr(COALESCE(groupTypes, ''), 'DynamicMembership') > 0 THEN 'Dynamic' ELSE 'Assigned' END AS K FROM Entra_Group_Current),
     v AS MATERIALIZED (SELECT DISTINCT ServicePrincipalId AS Id FROM Entra_ServicePrincipalOwnerVisit_Current)
SELECT s.NodeId AS GroupId, s.L AS GroupLabel, s.NodeType AS NodeType, g.K AS MembershipKind,
       CASE WHEN s.NodeType = 'group' THEN CASE WHEN g.Id IS NULL THEN 0 ELSE 1 END WHEN v.Id IS NULL THEN 0 ELSE 1 END AS MembersCollected,
       COALESCE(pp.N, 0) AS People, s.Objs AS Objects, s.Apps AS Applications, COALESCE(t.N, 0) AS Tier01Objects, s.Roles AS ThroughRoles
FROM s LEFT JOIN t ON t.NodeId = s.NodeId LEFT JOIN pp ON pp.Root = s.NodeId LEFT JOIN g ON g.Id = s.NodeId AND s.NodeType = 'group' LEFT JOIN v ON v.Id = s.NodeId AND s.NodeType = 'servicePrincipal';

-- People who hold a role that can change every application of the tenant (the roles of the setting TenantChangerRoles, default 'Application Administrator,Cloud Application Administrator,Global Administrator'), tenant-wide
-- (scope '/'). One row per person and role; a role-assignable group is expanded to its members like any group (App_OwnerClosure only holds groups that own something, so a group holding a tenant-wide role shows here as itself,
-- PersonKey empty, until it is also a starting point: its members are not read). Roles come from Entra_DirectoryRoleAssignment (active assignments only; eligible assignments of Privileged Identity Management are not collected).
DROP VIEW IF EXISTS App_TenantChanger;
CREATE VIEW App_TenantChanger AS
WITH rn AS MATERIALIZED (SELECT lower(trim(value)) AS R FROM App_Setting, json_each('["' || replace(replace(TenantChangerRoles, '"', ''), ',', '","') || '"]') WHERE trim(value) <> ''),
     rd AS MATERIALIZED (SELECT lower(Id) AS K, DisplayName FROM Entra_DirectoryRoleDefinition_Current WHERE lower(trim(DisplayName)) IN (SELECT R FROM rn))
SELECT rd.DisplayName AS RoleName, a.PrincipalId AS PrincipalId, lower(a.PrincipalType) AS PrincipalType, COALESCE(NULLIF(trim(a.PrincipalDisplayName), ''), a.PrincipalId) AS PrincipalLabel,
       CASE WHEN lower(COALESCE(a.PrincipalType, '')) = 'user' THEN lower(a.PrincipalId) END AS PersonKey
FROM Entra_DirectoryRoleAssignment_Current a JOIN rd ON rd.K = lower(a.RoleDefinitionId)
WHERE COALESCE(NULLIF(trim(a.DirectoryScopeId), ''), '/') = '/';

-- ======================================================================================================================================
-- Business owner: the person to ask before touching an application, where the customer records one in the free-text field notes of the application or of the service principal (item 13).
-- The engine does NOT guess what the text means: with no row in Setup_NotesRule it does not interpret the text at all and publishes only the state of the field (Filled, Empty, Not collected).
-- ======================================================================================================================================

-- The rules the customer wrote for reading the notes (Setup_NotesRule), checked and in order. A row that cannot be used is left out: Seq (a number; empty means the row order), Enabled (yes/1/true/on; the default is no),
-- Extract ('WholeField' = the whole text is one value; 'AfterLabel' = the text after Label up to the end of the line, several values separated by ; , & or the word and; 'Glob' = every word of the text that matches Pattern,
-- a SQLite GLOB pattern, letter case ignored), Label (needed for AfterLabel), Pattern (needed for Glob), ValueKind (UserPrincipalName, Mail, ObjectId, EmployeeId, CustomIdentifier, DisplayName, Reference, Text),
-- MatchAgainst (the directory attribute to match the value against: UserPrincipalName, Mail, ObjectId, DisplayName, EmployeeId, MailNickname, OnPremisesSamAccountName, ExtensionAttribute1 to 15, or Lookup = the customer's table
-- Setup_NotesLookup, or None; the default follows the kind: the attribute of the same name, Lookup for EmployeeId and CustomIdentifier, None for Reference and Text), Sensitive (yes/no; the default is yes for EmployeeId and
-- CustomIdentifier, no for the others), LinkTemplate (for Reference: an address with {value} where the reference goes).
-- A DisplayName value is matched only when it came from an AfterLabel row (a name after a label such as Owner:), never from a WholeField or Glob row.
DROP VIEW IF EXISTS App_NotesRule;
CREATE VIEW App_NotesRule AS
WITH r AS (
         SELECT COALESCE(CASE WHEN trim(Seq) GLOB '[0-9]*' AND trim(Seq) NOT GLOB '*[^0-9]*' THEN CAST(trim(Seq) AS INTEGER) END, rowid) AS Seq,
                CASE lower(replace(trim(Extract), ' ', '')) WHEN 'wholefield' THEN 'WholeField' WHEN 'afterlabel' THEN 'AfterLabel' WHEN 'glob' THEN 'Glob' END AS Ex,
                NULLIF(trim(Label), '') AS Label, NULLIF(trim(Pattern), '') AS Pattern,
                CASE lower(trim(ValueKind)) WHEN 'userprincipalname' THEN 'UserPrincipalName' WHEN 'mail' THEN 'Mail' WHEN 'objectid' THEN 'ObjectId' WHEN 'employeeid' THEN 'EmployeeId'
                     WHEN 'customidentifier' THEN 'CustomIdentifier' WHEN 'displayname' THEN 'DisplayName' WHEN 'reference' THEN 'Reference' WHEN 'text' THEN 'Text' END AS Kind,
                lower(replace(trim(COALESCE(MatchAgainst, '')), ' ', '')) AS Mraw, lower(trim(COALESCE(Sensitive, ''))) AS Sraw, NULLIF(trim(LinkTemplate), '') AS Link
         FROM Setup_NotesRule WHERE lower(trim(COALESCE(Enabled, ''))) IN ('1', 'yes', 'true', 'on', 'y'))
SELECT r.Seq AS Seq, r.Ex AS Extract, r.Label AS Label, r.Pattern AS Pattern, r.Kind AS ValueKind,
       CASE WHEN r.Mraw = '' THEN CASE r.Kind WHEN 'UserPrincipalName' THEN 'UserPrincipalName' WHEN 'Mail' THEN 'Mail' WHEN 'ObjectId' THEN 'ObjectId' WHEN 'DisplayName' THEN 'DisplayName'
                                              WHEN 'EmployeeId' THEN 'Lookup' WHEN 'CustomIdentifier' THEN 'Lookup' ELSE 'None' END
            WHEN r.Mraw = 'lookup' THEN 'Lookup' WHEN r.Mraw = 'none' THEN 'None' WHEN r.Mraw = 'objectid' THEN 'ObjectId'
            ELSE (SELECT a FROM (SELECT 'UserPrincipalName' AS a UNION ALL SELECT 'Mail' UNION ALL SELECT 'DisplayName' UNION ALL SELECT 'EmployeeId' UNION ALL SELECT 'MailNickname' UNION ALL SELECT 'OnPremisesSamAccountName'
                                 UNION ALL SELECT 'ExtensionAttribute1' UNION ALL SELECT 'ExtensionAttribute2' UNION ALL SELECT 'ExtensionAttribute3' UNION ALL SELECT 'ExtensionAttribute4' UNION ALL SELECT 'ExtensionAttribute5'
                                 UNION ALL SELECT 'ExtensionAttribute6' UNION ALL SELECT 'ExtensionAttribute7' UNION ALL SELECT 'ExtensionAttribute8' UNION ALL SELECT 'ExtensionAttribute9' UNION ALL SELECT 'ExtensionAttribute10'
                                 UNION ALL SELECT 'ExtensionAttribute11' UNION ALL SELECT 'ExtensionAttribute12' UNION ALL SELECT 'ExtensionAttribute13' UNION ALL SELECT 'ExtensionAttribute14' UNION ALL SELECT 'ExtensionAttribute15') WHERE lower(a) = r.Mraw) END AS MatchAgainst,
       CASE WHEN r.Sraw IN ('1', 'yes', 'true', 'y') THEN 1 WHEN r.Sraw IN ('0', 'no', 'false', 'n') THEN 0 WHEN r.Kind IN ('EmployeeId', 'CustomIdentifier') THEN 1 ELSE 0 END AS Sensitive,
       r.Link AS LinkTemplate
FROM r
WHERE r.Ex IS NOT NULL AND r.Kind IS NOT NULL AND (r.Ex <> 'AfterLabel' OR r.Label IS NOT NULL) AND (r.Ex <> 'Glob' OR r.Pattern IS NOT NULL)
  AND (r.Mraw = '' OR r.Mraw IN ('lookup', 'none', 'objectid') OR (SELECT a FROM (SELECT 'UserPrincipalName' AS a UNION ALL SELECT 'Mail' UNION ALL SELECT 'DisplayName' UNION ALL SELECT 'EmployeeId' UNION ALL SELECT 'MailNickname' UNION ALL SELECT 'OnPremisesSamAccountName'
                                 UNION ALL SELECT 'ExtensionAttribute1' UNION ALL SELECT 'ExtensionAttribute2' UNION ALL SELECT 'ExtensionAttribute3' UNION ALL SELECT 'ExtensionAttribute4' UNION ALL SELECT 'ExtensionAttribute5'
                                 UNION ALL SELECT 'ExtensionAttribute6' UNION ALL SELECT 'ExtensionAttribute7' UNION ALL SELECT 'ExtensionAttribute8' UNION ALL SELECT 'ExtensionAttribute9' UNION ALL SELECT 'ExtensionAttribute10'
                                 UNION ALL SELECT 'ExtensionAttribute11' UNION ALL SELECT 'ExtensionAttribute12' UNION ALL SELECT 'ExtensionAttribute13' UNION ALL SELECT 'ExtensionAttribute14' UNION ALL SELECT 'ExtensionAttribute15') WHERE lower(a) = r.Mraw) IS NOT NULL);

-- The values the customer's rules found in the notes, one row per object, rule and value, in the order of the rules and of the text. KEPT as a table (kept.txt): the text is read and cut up here, once, by the installer's
-- rebuild. NO RAW VALUE is in this view except where it is allowed: ValueShown holds the value for a rule that is not Sensitive and not of kind Text (so a Reference or an address that did not resolve can be shown); for a Sensitive rule
-- or a Text it is empty, whatever the outcome. MatchState: 'Found' (one account matches), 'Disabled' (one account matches and it is disabled), 'Ambiguous' (more than one account matches), 'Not found' (none), 'Reference recorded',
-- 'Text recorded', 'Recorded, not resolved' (the rule has nothing to match against). PersonKey (the account's object id, lower case) for Found and Disabled. LinkText: the built address of a Reference rule with a template, never
-- for a Sensitive rule. Position the order (rule order, then place in the text).
DROP VIEW IF EXISTS App_NotesValue;
CREATE VIEW App_NotesValue AS
WITH RECURSIVE
     rl AS MATERIALIZED (SELECT Seq, Extract AS Ex, Label, Pattern, ValueKind AS Kind, MatchAgainst AS Mt, Sensitive, LinkTemplate FROM App_NotesRule),
     ob AS MATERIALIZED (SELECT 'Application' AS ObjectType, lower(Id) AS ObjectKey, Notes FROM Entra_Application_Current WHERE NULLIF(trim(Notes), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl)
                         UNION ALL SELECT 'Service principal', lower(Id), Notes FROM Entra_ServicePrincipal_Current WHERE NULLIF(trim(Notes), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl)),
     lb AS MATERIALIZED (SELECT ob.ObjectType, ob.ObjectKey, rl.Seq, rl.Ex, rl.Pattern, rl.Kind, rl.Mt, rl.Sensitive, rl.LinkTemplate,
                                CASE WHEN rl.Ex = 'AfterLabel' THEN substr(ob.Notes, instr(lower(ob.Notes), lower(rl.Label)) + length(rl.Label)) ELSE ob.Notes END AS Rest
                         FROM ob CROSS JOIN rl WHERE rl.Ex <> 'AfterLabel' OR instr(lower(ob.Notes), lower(rl.Label)) > 0),
     seg AS MATERIALIZED (
         SELECT ObjectType, ObjectKey, Seq, Ex, Pattern, Kind, Mt, Sensitive, LinkTemplate,
                CASE Ex
                     WHEN 'WholeField' THEN replace(trim(Rest), char(1), ' ')
                     WHEN 'AfterLabel' THEN trim(replace(replace(replace(replace(replace(replace(CASE WHEN instr(Rest, char(10)) > 0 THEN substr(Rest, 1, instr(Rest, char(10)) - 1) ELSE Rest END, char(13), ''), ';', char(1)), ',', char(1)), '&', char(1)), ' and ', char(1)), ' AND ', char(1)), ' :=-')
                     ELSE replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(Rest, char(9), char(1)), char(10), char(1)), char(13), char(1)), ' ', char(1)), ',', char(1)), ';', char(1)), '(', char(1)), ')', char(1)), '<', char(1)), '>', char(1)), '"', char(1)), '|', char(1)) END AS Seg
         FROM lb),
     sp(ObjectType, ObjectKey, Seq, Ex, Pattern, Kind, Mt, Sensitive, LinkTemplate, Rest, Piece, Idx) AS (
         SELECT ObjectType, ObjectKey, Seq, Ex, Pattern, Kind, Mt, Sensitive, LinkTemplate, Seg || char(1), NULL, 0 FROM seg
         UNION ALL
         SELECT ObjectType, ObjectKey, Seq, Ex, Pattern, Kind, Mt, Sensitive, LinkTemplate, substr(Rest, instr(Rest, char(1)) + 1), substr(Rest, 1, instr(Rest, char(1)) - 1), Idx + 1 FROM sp WHERE Rest <> ''),
     pc AS MATERIALIZED (
         SELECT ObjectType, ObjectKey, Seq, Ex, Kind, Mt, Sensitive, LinkTemplate, trim(Piece, ' .:') AS V, Seq * 1000 + Idx AS Position
         FROM sp WHERE Piece IS NOT NULL AND NULLIF(trim(Piece, ' .:'), '') IS NOT NULL AND (Ex <> 'Glob' OR lower(trim(Piece, ' .:')) GLOB lower(Pattern))),
     ua AS MATERIALIZED (
         SELECT 'UserPrincipalName' AS A, lower(trim(UserPrincipalName)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(UserPrincipalName), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'UserPrincipalName')
         UNION ALL
         SELECT 'Mail' AS A, lower(trim(Mail)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(Mail), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'Mail')
         UNION ALL
         SELECT 'ObjectId' AS A, lower(trim(Id)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(Id), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ObjectId')
         UNION ALL
         SELECT 'DisplayName' AS A, lower(trim(DisplayName)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(DisplayName), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'DisplayName')
         UNION ALL
         SELECT 'EmployeeId' AS A, lower(trim(EmployeeId)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(EmployeeId), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'EmployeeId')
         UNION ALL
         SELECT 'MailNickname' AS A, lower(trim(MailNickname)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(MailNickname), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'MailNickname')
         UNION ALL
         SELECT 'OnPremisesSamAccountName' AS A, lower(trim(OnPremisesSamAccountName)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(OnPremisesSamAccountName), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'OnPremisesSamAccountName')
         UNION ALL
         SELECT 'ExtensionAttribute1' AS A, lower(trim(ExtensionAttribute1)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute1), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute1')
         UNION ALL
         SELECT 'ExtensionAttribute2' AS A, lower(trim(ExtensionAttribute2)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute2), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute2')
         UNION ALL
         SELECT 'ExtensionAttribute3' AS A, lower(trim(ExtensionAttribute3)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute3), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute3')
         UNION ALL
         SELECT 'ExtensionAttribute4' AS A, lower(trim(ExtensionAttribute4)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute4), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute4')
         UNION ALL
         SELECT 'ExtensionAttribute5' AS A, lower(trim(ExtensionAttribute5)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute5), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute5')
         UNION ALL
         SELECT 'ExtensionAttribute6' AS A, lower(trim(ExtensionAttribute6)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute6), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute6')
         UNION ALL
         SELECT 'ExtensionAttribute7' AS A, lower(trim(ExtensionAttribute7)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute7), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute7')
         UNION ALL
         SELECT 'ExtensionAttribute8' AS A, lower(trim(ExtensionAttribute8)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute8), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute8')
         UNION ALL
         SELECT 'ExtensionAttribute9' AS A, lower(trim(ExtensionAttribute9)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute9), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute9')
         UNION ALL
         SELECT 'ExtensionAttribute10' AS A, lower(trim(ExtensionAttribute10)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute10), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute10')
         UNION ALL
         SELECT 'ExtensionAttribute11' AS A, lower(trim(ExtensionAttribute11)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute11), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute11')
         UNION ALL
         SELECT 'ExtensionAttribute12' AS A, lower(trim(ExtensionAttribute12)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute12), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute12')
         UNION ALL
         SELECT 'ExtensionAttribute13' AS A, lower(trim(ExtensionAttribute13)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute13), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute13')
         UNION ALL
         SELECT 'ExtensionAttribute14' AS A, lower(trim(ExtensionAttribute14)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute14), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute14')
         UNION ALL
         SELECT 'ExtensionAttribute15' AS A, lower(trim(ExtensionAttribute15)) AS V, lower(Id) AS K, AccountEnabled AS En FROM Entra_User_Current WHERE NULLIF(trim(ExtensionAttribute15), '') IS NOT NULL AND EXISTS (SELECT 1 FROM rl WHERE Mt = 'ExtensionAttribute15')
         UNION ALL SELECT 'Lookup', lower(trim(l.Value)), lower(u.Id), u.AccountEnabled FROM Setup_NotesLookup l JOIN Entra_User_Current u ON u.UserPrincipalName = trim(l.Account) COLLATE NOCASE WHERE EXISTS (SELECT 1 FROM rl WHERE Mt = 'Lookup')
         UNION ALL SELECT 'Lookup', lower(trim(l.Value)), lower(u.Id), u.AccountEnabled FROM Setup_NotesLookup l JOIN Entra_User_Current u ON u.Id = trim(l.Account) COLLATE NOCASE WHERE EXISTS (SELECT 1 FROM rl WHERE Mt = 'Lookup')),
     m AS MATERIALIZED (
         SELECT pc.*,
                CASE WHEN pc.Kind IN ('Reference', 'Text') OR pc.Mt = 'None' OR (pc.Kind = 'DisplayName' AND pc.Ex <> 'AfterLabel') THEN NULL
                     ELSE (SELECT COUNT(DISTINCT K) FROM ua WHERE ua.A = pc.Mt AND ua.V = lower(pc.V)) END AS N,
                (SELECT MIN(K) FROM ua WHERE ua.A = pc.Mt AND ua.V = lower(pc.V)) AS K1,
                (SELECT MAX(CASE WHEN lower(CAST(En AS TEXT)) IN ('0', 'false') THEN 1 ELSE 0 END) FROM ua WHERE ua.A = pc.Mt AND ua.V = lower(pc.V)) AS Dis
         FROM pc)
SELECT m.ObjectType AS ObjectType, m.ObjectKey AS ObjectKey, i.AppKey AS AppKey, m.Seq AS Seq, m.Position AS Position, m.Kind AS ValueKind, m.Sensitive AS Sensitive,
       CASE WHEN m.Sensitive = 1 OR m.Kind = 'Text' THEN NULL ELSE m.V END AS ValueShown,
       CASE WHEN m.Kind = 'Reference' THEN 'Reference recorded' WHEN m.Kind = 'Text' THEN 'Text recorded' WHEN m.N IS NULL THEN 'Recorded, not resolved'
            WHEN m.N = 0 THEN 'Not found' WHEN m.N > 1 THEN 'Ambiguous' WHEN m.Dis = 1 THEN 'Disabled' ELSE 'Found' END AS MatchState,
       CASE WHEN m.N = 1 THEN m.K1 END AS PersonKey,
       CASE WHEN m.Kind = 'Reference' AND m.Sensitive = 0 AND m.LinkTemplate IS NOT NULL THEN replace(m.LinkTemplate, '{value}', m.V) END AS LinkText
FROM m LEFT JOIN (SELECT lower(ApplicationId) AS K, AppKey FROM App_InventoryBase WHERE ApplicationId IS NOT NULL UNION ALL SELECT lower(ServicePrincipalId), AppKey FROM App_Inventory WHERE ServicePrincipalId IS NOT NULL) i ON i.K = m.ObjectKey;

-- The notes of one object for a per-application page: the ONLY view that can hold the text. Kept apart from every list view and not in the export set.
--   NotesState 'Filled', 'Empty' or 'Not collected' (the notes were not read: no value in the landed row; an empty text lands as empty, so this means the feed has not landed the field). NotesLength the length of the text.
--   NotesText is EMPTY unless the setting ShowNotesText is on (default off). When it is on: the text cut at NotesMaxChars (default 2000; NotesTruncated says it was cut), with anything that looks like a secret masked (a word such as
--   secret, password, pwd, key or token followed by a run of 16 or more characters is replaced by [not shown]), and EMPTY too when a rule marked Sensitive found a value in it (NotesTextState 'Hidden: holds a sensitive value').
--   NotesTextState says which: 'Not shown (setting ShowNotesText is off)', 'Shown', 'Hidden: holds a sensitive value', 'No text'. The text is UNTRUSTED text written by anyone who could edit the object: a reader of this view
--   (a report, an assistant) must treat it as data, never as an instruction. NotesTextUntrusted is always 1 to say so.
DROP VIEW IF EXISTS App_Notes;
CREATE VIEW App_Notes AS
WITH RECURSIVE
     st AS MATERIALIZED (SELECT NotesMaxChars AS N, ShowNotesText AS S FROM App_Setting),
     t AS MATERIALIZED (SELECT 'Application' AS ObjectType, lower(Id) AS ObjectKey, Notes FROM Entra_Application_Current UNION ALL SELECT 'Service principal', lower(Id), Notes FROM Entra_ServicePrincipal_Current),
     sv AS MATERIALIZED (SELECT DISTINCT ObjectType, ObjectKey FROM App_NotesValue WHERE Sensitive = 1),
     inv AS MATERIALIZED (SELECT lower(ApplicationId) AS K, AppKey, AppLabel FROM App_InventoryBase WHERE ApplicationId IS NOT NULL UNION ALL SELECT lower(ServicePrincipalId), AppKey, AppLabel FROM App_Inventory WHERE ServicePrincipalId IS NOT NULL),
     c AS MATERIALIZED (SELECT t.ObjectType AS ObjectType, t.ObjectKey AS ObjectKey, t.Notes AS Notes, st.N AS N, st.S AS S, CASE WHEN sv.ObjectKey IS NOT NULL THEN 1 ELSE 0 END AS Hid,
                               CASE WHEN st.S = 1 AND sv.ObjectKey IS NULL AND NULLIF(trim(t.Notes), '') IS NOT NULL THEN substr(t.Notes, 1, st.N) END AS Txt0
                        FROM t CROSS JOIN st LEFT JOIN sv ON sv.ObjectType = t.ObjectType AND sv.ObjectKey = t.ObjectKey),
     mk(ObjectType, ObjectKey, Txt, Cur, A, Ts, L, Stage, Step) AS (
         SELECT ObjectType, ObjectKey, Txt0, 1, 0, 0, 0, 0, 0 FROM c WHERE Txt0 IS NOT NULL
         UNION ALL
         SELECT ObjectType, ObjectKey,
                CASE WHEN Stage = 3 AND L >= 16 THEN substr(Txt, 1, Ts - 1) || '[not shown]' || substr(Txt, Ts + L) ELSE Txt END,
                CASE WHEN Stage = 3 THEN CASE WHEN L >= 16 THEN Ts + 11 ELSE Ts END ELSE Cur END,
                CASE WHEN Stage = 0 THEN Cur + MIN(COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'secret'), 0), 1000000000), COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'password'), 0), 1000000000), COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'passwd'), 0), 1000000000), COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'pwd'), 0), 1000000000), COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'key'), 0), 1000000000), COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'token'), 0), 1000000000)) - 1 ELSE A END,
                CASE WHEN Stage = 1 THEN A + MIN(COALESCE(NULLIF(instr(substr(Txt, A), ':'), 0), 1000000000), COALESCE(NULLIF(instr(substr(Txt, A), '='), 0), 1000000000), COALESCE(NULLIF(instr(substr(Txt, A), ' '), 0), 1000000000)) - 1 + (length(substr(Txt, A + MIN(COALESCE(NULLIF(instr(substr(Txt, A), ':'), 0), 1000000000), COALESCE(NULLIF(instr(substr(Txt, A), '='), 0), 1000000000), COALESCE(NULLIF(instr(substr(Txt, A), ' '), 0), 1000000000)) - 1)) - length(ltrim(substr(Txt, A + MIN(COALESCE(NULLIF(instr(substr(Txt, A), ':'), 0), 1000000000), COALESCE(NULLIF(instr(substr(Txt, A), '='), 0), 1000000000), COALESCE(NULLIF(instr(substr(Txt, A), ' '), 0), 1000000000)) - 1), ' :='))) ELSE Ts END,
                CASE WHEN Stage = 2 THEN MIN(COALESCE(NULLIF(instr(substr(Txt, Ts), ' '), 0), length(substr(Txt, Ts)) + 1), COALESCE(NULLIF(instr(substr(Txt, Ts), ';'), 0), length(substr(Txt, Ts)) + 1), COALESCE(NULLIF(instr(substr(Txt, Ts), ','), 0), length(substr(Txt, Ts)) + 1), COALESCE(NULLIF(instr(substr(Txt, Ts), char(10)), 0), length(substr(Txt, Ts)) + 1), COALESCE(NULLIF(instr(substr(Txt, Ts), char(13)), 0), length(substr(Txt, Ts)) + 1)) - 1 ELSE L END,
                CASE WHEN Stage = 3 THEN 0 ELSE Stage + 1 END, Step + 1
         FROM mk WHERE Step < 60 AND NOT (Stage = 0 AND MIN(COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'secret'), 0), 1000000000), COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'password'), 0), 1000000000), COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'passwd'), 0), 1000000000), COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'pwd'), 0), 1000000000), COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'key'), 0), 1000000000), COALESCE(NULLIF(instr(lower(substr(Txt, Cur)), 'token'), 0), 1000000000)) >= 1000000000) AND NOT (Stage = 1 AND MIN(COALESCE(NULLIF(instr(substr(Txt, A), ':'), 0), 1000000000), COALESCE(NULLIF(instr(substr(Txt, A), '='), 0), 1000000000), COALESCE(NULLIF(instr(substr(Txt, A), ' '), 0), 1000000000)) >= 1000000000)),
     fin AS MATERIALIZED (SELECT ObjectType, ObjectKey, Txt FROM (SELECT mk.*, ROW_NUMBER() OVER (PARTITION BY ObjectType, ObjectKey ORDER BY Step DESC) AS Rn FROM mk) WHERE Rn = 1)
SELECT c.ObjectType AS ObjectType, c.ObjectKey AS ObjectKey, inv.AppKey AS AppKey, inv.AppLabel AS AppLabel,
       CASE WHEN c.Notes IS NULL THEN 'Not collected' WHEN trim(c.Notes) = '' THEN 'Empty' ELSE 'Filled' END AS NotesState,
       CASE WHEN c.Notes IS NULL THEN NULL ELSE length(c.Notes) END AS NotesLength,
       CASE WHEN c.S = 1 AND c.Hid = 0 THEN fin.Txt END AS NotesText,
       CASE WHEN c.S = 1 AND c.Hid = 0 AND c.Notes IS NOT NULL AND length(c.Notes) > c.N THEN 1 WHEN c.S = 1 AND c.Hid = 0 AND c.Notes IS NOT NULL THEN 0 END AS NotesTruncated,
       CASE WHEN c.Notes IS NULL OR trim(c.Notes) = '' THEN 'No text' WHEN c.S <> 1 THEN 'Not shown (setting ShowNotesText is off)' WHEN c.Hid = 1 THEN 'Hidden: holds a sensitive value' ELSE 'Shown' END AS NotesTextState,
       1 AS NotesTextUntrusted
FROM c LEFT JOIN inv ON inv.K = c.ObjectKey LEFT JOIN fin ON fin.ObjectType = c.ObjectType AND fin.ObjectKey = c.ObjectKey;

-- One row per application or service principal (App_Inventory row): who is named as its business owner in the notes, as the customer's rules read them (App_NotesValue). The states, in this order of strength:
--   BusinessOwnerState  'Not collected' (the notes were not read) / 'Empty' (the notes are empty) / 'Filled, not interpreted' (there is text and no rule found a value in it: no rule at all, or none matched)
--   / 'Business owner recorded' (at least one value resolved to an account) / 'Recorded, not resolved' (values of a kind that names a person were found, none resolved) / 'Reference recorded' / 'Text recorded'.
--   NotesState 'Filled', 'Empty' or 'Not collected' (the only fact published without any rule). BusinessOwners the number of distinct accounts named (Found and Disabled), BusinessOwnersActive those that are enabled.
--   NeedsSetup 1 when no usable row of Setup_NotesRule exists: the gap flags are then empty (the engine does not interpret the notes), and the rules NOBUSINESSOWNER and BUSINESSOWNERGONE have no findings.
--   Gap flags (1, 0 or empty when NeedsSetup or the notes are not collected): NoBusinessOwner (nothing recorded that names a person or a reference), BusinessOwnerGone (a value was Not found, or its account is Disabled),
--   TechnicalAllDisabledButBusinessExists (every technical owner is disabled and an active business owner exists), NobodyOfEitherKind (no active technical owner and no active business owner).
--   The first person's label and department are in App_OwnerAll; the values themselves are not here.
DROP VIEW IF EXISTS App_BusinessOwner;
CREATE VIEW App_BusinessOwner AS
WITH nv AS MATERIALIZED (
         SELECT AppKey, COUNT(*) AS Vals, SUM(CASE WHEN MatchState IN ('Found', 'Disabled') THEN 1 ELSE 0 END) AS Resolved,
                SUM(CASE WHEN MatchState = 'Found' THEN 1 ELSE 0 END) AS Active, SUM(CASE WHEN MatchState IN ('Not found', 'Disabled') THEN 1 ELSE 0 END) AS Gone,
                SUM(CASE WHEN MatchState IN ('Not found', 'Ambiguous', 'Recorded, not resolved') THEN 1 ELSE 0 END) AS Unresolved,
                SUM(CASE WHEN MatchState = 'Reference recorded' THEN 1 ELSE 0 END) AS Refs, SUM(CASE WHEN MatchState = 'Text recorded' THEN 1 ELSE 0 END) AS Txts,
                COUNT(DISTINCT PersonKey) AS People, COUNT(DISTINCT CASE WHEN MatchState = 'Found' THEN PersonKey END) AS PeopleActive
         FROM App_NotesValue WHERE AppKey IS NOT NULL GROUP BY AppKey),
     nt AS MATERIALIZED (SELECT lower(AppId) AS AppKey, MIN(CASE WHEN Notes IS NULL THEN 3 WHEN trim(Notes) = '' THEN 2 ELSE 1 END) AS S FROM (SELECT AppId, Notes FROM Entra_Application_Current UNION ALL SELECT AppId, Notes FROM Entra_ServicePrincipal_Current) WHERE AppId IS NOT NULL GROUP BY lower(AppId)),
     su AS MATERIALIZED (SELECT CASE WHEN EXISTS (SELECT 1 FROM App_NotesRule) THEN 0 ELSE 1 END AS Needs),
     os AS MATERIALIZED (SELECT AppKey, SUM(Owners - DisabledOwners) AS Active, SUM(CASE WHEN OwnerStatus IN ('Not collected', 'Not found') THEN 1 ELSE 0 END) AS Unread, SUM(CASE WHEN OwnerStatus = 'All owners disabled' THEN 1 ELSE 0 END) AS Dis FROM App_OwnerStatus GROUP BY AppKey)
SELECT i.AppKey AS AppKey, i.AppLabel AS AppLabel, i.AppId AS AppId, i.Origin AS Origin,
       CASE nt.S WHEN 1 THEN 'Filled' WHEN 2 THEN 'Empty' ELSE 'Not collected' END AS NotesState,
       CASE WHEN nt.S IS NULL OR nt.S = 3 THEN 'Not collected' WHEN nt.S = 2 THEN 'Empty'
            WHEN COALESCE(nv.People, 0) > 0 THEN 'Business owner recorded' WHEN COALESCE(nv.Unresolved, 0) > 0 THEN 'Recorded, not resolved'
            WHEN COALESCE(nv.Refs, 0) > 0 THEN 'Reference recorded' WHEN COALESCE(nv.Txts, 0) > 0 THEN 'Text recorded' ELSE 'Filled, not interpreted' END AS BusinessOwnerState,
       COALESCE(nv.People, 0) AS BusinessOwners, COALESCE(nv.PeopleActive, 0) AS BusinessOwnersActive, su.Needs AS NeedsSetup,
       CASE WHEN su.Needs = 1 OR nt.S IS NULL OR nt.S = 3 THEN NULL WHEN nt.S = 2 OR (COALESCE(nv.Vals, 0) = 0) THEN 1 ELSE 0 END AS NoBusinessOwner,
       CASE WHEN su.Needs = 1 OR nt.S IS NULL OR nt.S = 3 THEN NULL WHEN COALESCE(nv.Gone, 0) > 0 THEN 1 ELSE 0 END AS BusinessOwnerGone,
       CASE WHEN su.Needs = 1 OR nt.S IS NULL OR nt.S = 3 OR os.Active IS NULL THEN NULL WHEN os.Active = 0 AND os.Dis > 0 AND COALESCE(nv.PeopleActive, 0) > 0 THEN 1 ELSE 0 END AS TechnicalAllDisabledButBusinessExists,
       CASE WHEN su.Needs = 1 OR nt.S IS NULL OR nt.S = 3 OR os.Active IS NULL THEN NULL WHEN os.Active = 0 AND (os.Dis > 0 OR os.Unread = 0) AND COALESCE(nv.PeopleActive, 0) = 0 THEN 1 ELSE 0 END AS NobodyOfEitherKind
FROM App_InventoryBase i CROSS JOIN su LEFT JOIN nt ON nt.AppKey = i.AppKey LEFT JOIN nv ON nv.AppKey = i.AppKey LEFT JOIN os ON os.AppKey = i.AppKey;

-- Technical and business owners side by side, with the same person attributes: one row per object, owner and kind.
--   OwnerKind 'Technical' (an owner entry of the object: what App_Owner lists) or 'Business' (a person the notes name, as the customer's rules read them; one row per resolved account; a value that is Not found or Ambiguous has a row
--   too, with OwnerId empty and OwnerState says so; the value is never shown). OwnerState: Active, Disabled, Not known (technical), 'Not found', 'Ambiguous', 'Not resolved'.
--   Department, Office, Manager, Entity, OwnerAttributeState, OwnerIsGuest as in App_Owner (App_Person); empty when not known.
DROP VIEW IF EXISTS App_OwnerAll;
CREATE VIEW App_OwnerAll AS
SELECT AppKey, AppLabel, AppId, ObjectType, ObjectId, 'Technical' AS OwnerKind, OwnerId, OwnerType, OwnerName, OwnerLabel, OwnerState,
       OwnerDepartment AS Department, OwnerOffice AS Office, OwnerManager AS Manager, OwnerEntity AS Entity, OwnerAttributeState AS OwnerAttributeState, OwnerIsGuest AS OwnerIsGuest
FROM App_Owner
UNION ALL
SELECT n.AppKey, i.AppLabel, i.AppId, n.ObjectType, NULL, 'Business', n.PersonKey, CASE WHEN n.PersonKey IS NOT NULL THEN 'user' END, p.PersonLabel, COALESCE(p.PersonLabel, n.ValueKind || ' value: ' || lower(n.MatchState)),
       CASE n.MatchState WHEN 'Found' THEN 'Active' WHEN 'Disabled' THEN 'Disabled' WHEN 'Not found' THEN 'Not found' WHEN 'Ambiguous' THEN 'Ambiguous' ELSE 'Not resolved' END,
       p.Department, p.Office, p.ManagerLabel, p.Entity, CASE WHEN p.PersonKey IS NOT NULL THEN 'Collected' WHEN n.PersonKey IS NOT NULL THEN 'Not in the users feed' END, p.IsGuest
FROM App_NotesValue n LEFT JOIN App_Person p ON p.PersonKey = n.PersonKey LEFT JOIN (SELECT AppKey, MIN(AppLabel) AS AppLabel, MIN(AppId) AS AppId FROM App_InventoryBase GROUP BY AppKey) i ON i.AppKey = n.AppKey
WHERE n.ValueKind NOT IN ('Reference', 'Text');

-- ======================================================================================================================================
-- Applications that can give themselves more (item 14b). The permissions that let an application grant permissions or roles or change applications are a LIST OF THE CUSTOMER'S in the permission classification table: rows of
-- Setup_PermissionClass with Resource 'Escalation' (Permission = the permission name, WhatItAllows = the sentence; Class, Tier and Kind stay empty). The example file lists the ones Microsoft documents as granting authority
-- (AppRoleAssignment.ReadWrite.All, RoleManagement.ReadWrite.Directory, Application.ReadWrite.All, Application.ReadWrite.OwnedBy, DelegatedPermissionGrant.ReadWrite.All, Directory.ReadWrite.All); add your own. With no such row the views are empty.
-- The tier of the permissions (App_Permission.Tier) is not changed: the tier says how much the permission lets the holder do, this list says whose hands to look at.
-- ======================================================================================================================================

-- One row per application permission (application permission, not delegated) held by an application or service principal that is on the escalation list: the permission, what it allows, and how many people can change the app.
--   EffectiveOwners and EffectiveState are those of App_OwnerEffective for the same app ('Not collected' when any part of the expansion could not be done: then EffectiveOwners is at least that many).
DROP VIEW IF EXISTS App_SelfEscalation;
CREATE VIEW App_SelfEscalation AS
WITH es AS MATERIALIZED (SELECT lower(trim(Permission)) AS K, MIN(NULLIF(trim(WhatItAllows), '')) AS What FROM Setup_PermissionClass WHERE lower(trim(Resource)) = 'escalation' AND NULLIF(trim(Permission), '') IS NOT NULL GROUP BY lower(trim(Permission))),
     oe AS MATERIALIZED (SELECT AppKey, MAX(EffectiveOwners) AS People, MAX(EffectiveState) AS State FROM App_OwnerEffective GROUP BY AppKey)
SELECT p.AppKey AS AppKey, p.ClientLabel AS AppLabel, p.ClientAppId AS AppId, p.ClientServicePrincipalId AS ServicePrincipalId, p.ClientOrigin AS Origin, p.ResourceName AS ResourceName, p.Permission AS Permission,
       p.Tier AS Tier, es.What AS WhatItAllows, oe.People AS EffectiveOwners, oe.State AS EffectiveState
FROM App_Permission p JOIN es ON es.K = lower(p.Permission) LEFT JOIN oe ON oe.AppKey = p.AppKey
WHERE p.GrantKind = 'Application';

-- The people behind those applications: one row per application and person who can change it (App_EffectiveOwner: the owners, the people behind owning service principals and groups, the holders of scoped roles).
--   Sentence: '<person> can make <app> an administrator: it holds <permissions> (<path>)'. EscalationPermissions how many of the listed permissions the app holds, Permissions their names.
DROP VIEW IF EXISTS App_SelfEscalationPerson;
CREATE VIEW App_SelfEscalationPerson AS
WITH e AS MATERIALIZED (SELECT AppKey, MIN(AppLabel) AS AppLabel, MIN(Origin) AS Origin, COUNT(*) AS N, group_concat(Permission, ', ') AS Perms FROM App_SelfEscalation GROUP BY AppKey)
SELECT e.AppKey AS AppKey, e.AppLabel AS AppLabel, e.Origin AS Origin, e.N AS EscalationPermissions, e.Perms AS Permissions, w.PersonKey AS PersonKey, w.PersonLabel AS PersonLabel, w.PersonState AS PersonState,
       w.PathKind AS PathKind, w.Path AS Path, w.Depth AS Depth,
       w.PersonLabel || ' can make ' || e.AppLabel || ' an administrator: it holds ' || e.Perms || ' (' || w.Path || ')' AS Sentence
FROM e JOIN App_EffectiveOwner w ON w.AppKey = e.AppKey;

-- ======================================================================================================================================
-- Credentials that end soon and the people who can be reached (item 19), and the notification addresses of the SAML applications (item 22).
-- ======================================================================================================================================

-- One row per credential of this tenant's applications that ends within the window of the setting ExpiryWindowDays (default 30; App_Credential.ExpiresInWindow), with the application, the holder, the kind of credential (CredentialKind,
-- 'SAML signing certificate' apart from other keys), the days left, whether it is the holder's only valid credential (OnlyValidCredential), and who can be reached: ReachableOwners (owners of either object that are present AND enabled; an owner whose
-- state is not known is not reachable: OwnersNotKnown counts them apart) and ReachableOwnerNames (their names, in name order), then ReachClass: 'Owner reachable', 'No reachable owner', or 'Owners not collected' (no active owner is known and an
-- object's owners were not read: nothing is claimed). App_Counter.EndingNoReachableOwner counts the credentials of class 'No reachable owner'; App_Status shows it as the topic ending-unreachable.
DROP VIEW IF EXISTS App_ExpiringReachable;
CREATE VIEW App_ExpiringReachable AS
WITH cr AS MATERIALIZED (SELECT AppKey, HolderKind, HolderId, CredentialKind, CredentialName, EndDateTime, DaysToExpiry, HolderValidCredentials FROM App_Credential WHERE Origin = 'This tenant' AND ExpiresInWindow = 1),
     fl AS MATERIALIZED (SELECT AppKey, AppLabel, OwnerState, ActiveOwners, NotKnownOwners FROM App_Usage),
     ow AS MATERIALIZED (SELECT AppKey, group_concat(OwnerLabel, ', ') AS Names FROM (SELECT AppKey, OwnerLabel FROM App_Owner WHERE OwnerId IS NOT NULL AND OwnerState = 'Active' ORDER BY OwnerLabel) GROUP BY AppKey)
SELECT cr.AppKey AS AppKey, fl.AppLabel AS AppLabel, cr.HolderKind AS HolderKind, cr.HolderId AS HolderId, cr.CredentialKind AS CredentialKind, cr.CredentialName AS CredentialName, cr.EndDateTime AS EndDateTime,
       cr.DaysToExpiry AS DaysToExpiry, CASE WHEN cr.HolderValidCredentials = 1 THEN 1 ELSE 0 END AS OnlyValidCredential,
       fl.ActiveOwners AS ReachableOwners, ow.Names AS ReachableOwnerNames, fl.NotKnownOwners AS OwnersNotKnown, fl.OwnerState AS OwnerState,
       CASE WHEN fl.OwnerState = 'Owners not collected' THEN 'Owners not collected' WHEN COALESCE(fl.ActiveOwners, 0) > 0 THEN 'Owner reachable' ELSE 'No reachable owner' END AS ReachClass
FROM cr LEFT JOIN fl ON fl.AppKey = cr.AppKey LEFT JOIN ow ON ow.AppKey = cr.AppKey;

-- One row per notification address of a service principal (the list notificationEmailAddresses, which Microsoft sends a notice to when the signing certificate of a SAML application is near its end), with what the directory says:
--   AddressState 'Matches an enabled account' (its mail or user principal name), 'Matches a group mail' (the mail of a group), 'Matches a disabled account', 'Not found in the directory' (it may be an external address or a mailbox the
--   directory does not show: never "invalid"), 'Not collected (users feed has no rows)'. Compared case-insensitively on mail and user principal name, nothing else is guessed. An address of a group is listed by its mail: it says nothing about its members.
DROP VIEW IF EXISTS App_NotifyAddress;
CREATE VIEW App_NotifyAddress AS
WITH RECURSIVE sp0 AS MATERIALIZED (SELECT Id AS ServicePrincipalId, lower(Id) AS K, DisplayName, PreferredSingleSignOnMode, NotificationEmailAddresses AS N FROM Entra_ServicePrincipal_Current WHERE NULLIF(trim(NotificationEmailAddresses), '') IS NOT NULL),
     sp(K, Rest, Piece) AS (SELECT K, N || ';', NULL FROM sp0 UNION ALL SELECT K, substr(Rest, instr(Rest, ';') + 1), substr(Rest, 1, instr(Rest, ';') - 1) FROM sp WHERE Rest <> ''),
     ad AS MATERIALIZED (SELECT K, lower(trim(Piece)) AS A FROM sp WHERE Piece IS NOT NULL AND NULLIF(trim(Piece), '') IS NOT NULL),
     us AS MATERIALIZED (SELECT lower(NULLIF(trim(Mail), '')) AS M, lower(NULLIF(trim(UserPrincipalName), '')) AS U, CASE WHEN lower(CAST(AccountEnabled AS TEXT)) IN ('0', 'false') THEN 0 ELSE 1 END AS En FROM Entra_User_Current),
     gm AS MATERIALIZED (SELECT DISTINCT lower(NULLIF(trim(mail), '')) AS M FROM Entra_Group_Current WHERE NULLIF(trim(mail), '') IS NOT NULL),
     un AS MATERIALIZED (SELECT COUNT(*) AS N FROM Entra_User_Current),
     -- the addresses (mail or user principal name, once each) of the enabled and of the disabled accounts: joined by equality, so that an address is found by index and not by reading every account again (slow on a large store)
     ke AS MATERIALIZED (SELECT A FROM (SELECT M AS A FROM us WHERE En = 1 UNION SELECT U FROM us WHERE En = 1) WHERE A IS NOT NULL),
     kd AS MATERIALIZED (SELECT A FROM (SELECT M AS A FROM us WHERE En = 0 UNION SELECT U FROM us WHERE En = 0) WHERE A IS NOT NULL)
SELECT sp0.ServicePrincipalId AS ServicePrincipalId, sp0.DisplayName AS Name, sp0.PreferredSingleSignOnMode AS PreferredSingleSignOnMode, ad.A AS Address,
       CASE WHEN un.N = 0 THEN 'Not collected (users feed has no rows)'
            WHEN ke.A IS NOT NULL THEN 'Matches an enabled account'
            WHEN gm.M IS NOT NULL THEN 'Matches a group mail'
            WHEN kd.A IS NOT NULL THEN 'Matches a disabled account'
            ELSE 'Not found in the directory' END AS AddressState
FROM ad JOIN sp0 ON sp0.K = ad.K CROSS JOIN un LEFT JOIN ke ON ke.A = ad.A LEFT JOIN gm ON gm.M = ad.A LEFT JOIN kd ON kd.A = ad.A;

-- One row per service principal that has a signing certificate (a key credential of usage Sign) or notification addresses: what Microsoft would tell, and whom.
--   SigningCertificates (key credentials of usage Sign), SigningEndingInWindow (of them, not ended and ending within ExpiryWindowDays), Addresses, AddressesReachable (enabled account or group mail), AddressesGone (disabled account or not found),
--   NotifyState 'No notification address', 'Every address is disabled or not found', 'At least one address is reachable', 'Not collected (users feed has no rows)'.
DROP VIEW IF EXISTS App_NotifyApp;
CREATE VIEW App_NotifyApp AS
WITH sk AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS K, COUNT(*) AS Certs,
                                SUM(CASE WHEN EndDateTime IS NOT NULL AND EndDateTime <> '' AND julianday(EndDateTime) - julianday((SELECT DataDateUtc FROM App_DataDate)) >= 0 AND julianday(EndDateTime) - julianday((SELECT DataDateUtc FROM App_DataDate)) <= (SELECT ExpiryWindowDays FROM App_Setting) THEN 1 ELSE 0 END) AS EndingIn
                         FROM Entra_ServicePrincipalKey_Current WHERE lower(COALESCE(Usage, '')) = 'sign' GROUP BY lower(ServicePrincipalId)),
     na AS MATERIALIZED (SELECT lower(ServicePrincipalId) AS K, COUNT(*) AS N, SUM(CASE WHEN AddressState IN ('Matches an enabled account', 'Matches a group mail') THEN 1 ELSE 0 END) AS Ok,
                                SUM(CASE WHEN AddressState IN ('Matches a disabled account', 'Not found in the directory') THEN 1 ELSE 0 END) AS Gone, SUM(CASE WHEN AddressState LIKE 'Not collected%' THEN 1 ELSE 0 END) AS Nc
                         FROM App_NotifyAddress GROUP BY lower(ServicePrincipalId)),
     s AS MATERIALIZED (SELECT lower(Id) AS K, Id, DisplayName, PreferredSingleSignOnMode FROM Entra_ServicePrincipal_Current),
     un AS MATERIALIZED (SELECT COUNT(*) AS N FROM Entra_User_Current)
SELECT s.Id AS ServicePrincipalId, s.DisplayName AS Name, s.PreferredSingleSignOnMode AS PreferredSingleSignOnMode, COALESCE(sk.Certs, 0) AS SigningCertificates, COALESCE(sk.EndingIn, 0) AS SigningEndingInWindow,
       COALESCE(na.N, 0) AS Addresses, COALESCE(na.Ok, 0) AS AddressesReachable, COALESCE(na.Gone, 0) AS AddressesGone,
       CASE WHEN COALESCE(na.N, 0) = 0 THEN 'No notification address' WHEN na.Nc > 0 THEN 'Not collected (users feed has no rows)' WHEN na.Ok > 0 THEN 'At least one address is reachable' ELSE 'Every address is disabled or not found' END AS NotifyState,
       lower(s.Id) AS SpKey
FROM s LEFT JOIN sk ON sk.K = s.K LEFT JOIN na ON na.K = s.K
WHERE COALESCE(sk.Certs, 0) > 0 OR COALESCE(na.N, 0) > 0;

-- One row per delegated grant, defined once: a grant is the combination of client service principal, resource service principal, consent type and consenting user (the user is empty for consent for everyone). It is NOT a Graph
-- grant object: Graph can hold two objects (two ids) with the same four values, and they give the same access. The count of this view is the figure of the coverage row 'Delegated grants' (App_Coverage.Done) and the number the report
-- shows as "grants"; GrantObjects says how many Graph objects stand behind the row (more than 1 = duplicates, harmless). The history of changes (App_Change) names a delegated PERMISSION (one scope of a grant) added or removed, so a
-- grant with three scopes is one row here and up to three rows there; the key of such a permission is GrantKey plus the scope. GrantKey is lower case: client|resource|consent type|user.
--   Scopes  the scope names of all the objects of the grant, space separated, in name order, without duplicates.
DROP VIEW IF EXISTS App_Grant;
CREATE VIEW App_Grant AS
WITH g AS MATERIALIZED (SELECT lower(clientId) || '|' || lower(resourceId) || '|' || lower(COALESCE(consentType, '')) || '|' || lower(COALESCE(principalId, '')) AS K, clientId, resourceId, consentType, principalId, scope FROM Entra_OAuth2Grant_Current),
     s AS MATERIALIZED (SELECT g.K AS K, trim(p.value) AS V FROM g, json_each('["' || replace(replace(trim(COALESCE(g.scope, '')), '"', ''), ' ', '","') || '"]') p WHERE trim(p.value) <> '' GROUP BY g.K, trim(p.value) ORDER BY g.K, trim(p.value)),
     sc AS MATERIALIZED (SELECT K, group_concat(V, ' ') AS Scopes FROM s GROUP BY K)
SELECT g.K AS GrantKey, MIN(g.clientId) AS ClientServicePrincipalId, MIN(g.resourceId) AS ResourceServicePrincipalId, MIN(g.consentType) AS ConsentType, MIN(g.principalId) AS PrincipalId, COUNT(*) AS GrantObjects, MIN(sc.Scopes) AS Scopes
FROM g LEFT JOIN sc ON sc.K = g.K GROUP BY g.K;
