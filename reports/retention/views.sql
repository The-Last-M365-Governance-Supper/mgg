-- Retention report views: how much storage the Preservation Hold libraries of SharePoint sites hold, where, how old it is, when it is released under the
-- retention in force, and what would be released, and when, under a different retention period (the what-if).
-- Reads (their _Current views): Spo_SitePreservationHold (one row per held item) and Spo_SitePreservationHoldVisit (one row per site visited),
--   Spo_Site (site names), Spo_SitePropertyBag (the site classification, when a rule asks for it), Report_SharePointSiteUsageDetail (site storage,
--   optional), and the setup tables Setup_RetentionSetting, Setup_RetentionPolicy, Setup_RetentionScenario, Setup_RetentionRule. The engine tables
--   Load and VisitItem give the load history and the scan health.
-- Feeds: spo-site-preservation-hold (the items), spo-sites (site names and the visit list), optionally spo-site-propertybag and the site usage report.
-- Every landing table and column read here is declared in landing-tables.txt (next to this file), so every view is readable on a store where no feed has run.
--
-- SCALE. Nothing a dashboard reads is per item. The chain is:  Retention_ItemBase (one row per held item: dates cleaned, sizes, flags)
--   -> Retention_ItemRelease (item x scenario: the policy that applies and the release date)  -> Retention_SiteDay (the aggregate every page reads:
--   scenario, site, release date, bytes, items)  -> Retention_Site, Retention_Release, Retention_WhatIf, Retention_WhatIfTotal, Retention_WhatIfSite, Retention_Projection.
--   Retention_Extension, Retention_AgeBucket, Retention_LabelSummary and Retention_VersionBucket each scan the items once. Retention_Item is the
--   per-item list of the policy in force: it is for a look-up of one site (filter on SiteId), never for a panel without a filter.
--   A view over a very large item table reads all of them on every query. At that size Retention_SiteDay (and the four scans above) must be kept as a table
--   after each load, see docs\grafana-retention.md "Known limits".
--
-- THE RULES (the same for the policy in force and for every scenario)
--   Release date of an item = the later of  (start date + RetainDays)  and  (the date it entered the library + MinDaysInLibrary): the timer job only
--   looks at content that has been in the library for more than 30 days (Microsoft Learn, "Learn about retention for SharePoint and OneDrive").
--   Start date = Created, Modified or Held (the date it entered the library), as the rule says (StartFrom).
--   The first row that matches wins, by this precedence:  1 Label  >  2 SiteUrl  >  3 Classification  >  4 All.  Inside SiteUrl an exact address beats a
--   prefix (a key ending in *) and a longer prefix beats a shorter one. Inside every other scope, and for equal SiteUrl keys, the row lower in the setup
--   table wins. A scenario row beats a policy row of the same scope and key. A scenario never removes a policy row: it adds rows, and where its rows are
--   more specific or equal and later, they win; everything else stays as the policy in force says.
--   An item whose dates are implausible (before ImplausibleBeforeYear, after tomorrow, or no usable date) is counted as 'Implausible' and left out of
--   every projection. An item no rule matches is 'NoPolicy' (never released). A rule with RetainDays forever|permanent|never|keep|-1 gives 'Permanent'.

-- The data date of the pack, one row: the oldest, over the feeds the pack reads, of the start of each feed's newest complete load (the engine's rule, Mgg_FindingPackAsOf;
-- tests\Test-NoClock.ps1 compares the two). The as-of date of every projection defaults to it, never to the clock. DataDateUtc is the moment, DataDate the day (yyyy-mm-dd);
-- both are empty when no required feed ever completed. NotCollected names the evidence-only feeds (landing-tables.txt, "# evidence-only") that have no complete load; EvidenceText says of EACH evidence feed "<what> as of <its own date>", "(old)" when it is older than EvidenceOldCadences cadences (setup setting, default 2) before the data date, or "<what> not collected"; OldEvidence names the old ones. Evidence never moves the data date and never makes the pack stale.
DROP VIEW IF EXISTS Retention_DataDate;
CREATE VIEW Retention_DataDate AS
WITH ev(Ord, Feed, What) AS (VALUES (1, 'spo-site-propertybag', 'site property bag'), (2, 'graph-report-sharepoint-site-usage', 'site usage report'), (3, 'graph-users', 'user list')),
     r AS MATERIALIZED (SELECT MIN(L) AS D FROM (SELECT MAX(StartedUtc) AS L FROM Load WHERE Status = 'Complete' AND Feed IN ('spo-site-preservation-hold', 'spo-sites') GROUP BY Feed)),
     s AS MATERIALIZED (
         SELECT x.Ord AS Ord, x.Feed AS Feed, x.What AS What, x.L AS L,
                CASE WHEN x.L IS NULL THEN 'Not collected'
                     WHEN (SELECT D FROM r) IS NOT NULL AND julianday((SELECT D FROM r)) - julianday(x.L) > COALESCE((SELECT CAST(trim(Value) AS REAL) FROM Setup_RetentionSetting WHERE lower(trim(Setting)) = 'evidenceoldcadences' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 2) * x.C / 1440.0 THEN 'Old' ELSE 'Current' END AS State
         FROM (SELECT ev.Ord AS Ord, ev.Feed AS Feed, ev.What AS What, (SELECT MAX(StartedUtc) FROM Load WHERE Feed = ev.Feed AND Status = 'Complete') AS L,
                      COALESCE((SELECT COALESCE(CadenceOverride, CadenceMinutes) FROM Feed WHERE Name = ev.Feed), 1440) AS C FROM ev) AS x)
SELECT (SELECT D FROM r) AS DataDateUtc, substr((SELECT D FROM r), 1, 10) AS DataDate,
       (SELECT group_concat(Feed, ', ') FROM s WHERE State = 'Not collected') AS NotCollected,
       (SELECT group_concat(Txt, '; ') FROM (SELECT s.What || CASE s.State WHEN 'Not collected' THEN ' not collected' WHEN 'Old' THEN ' as of ' || substr(s.L, 1, 10) || ' (old)' ELSE ' as of ' || substr(s.L, 1, 10) END AS Txt FROM s ORDER BY s.Ord)) AS EvidenceText,
       (SELECT group_concat(What, ', ') FROM s WHERE State = 'Old') AS OldEvidence;

-- One row per evidence-only feed of the pack (landing-tables.txt, "# evidence-only"): the date of ITS OWN newest complete load, and State: Current, Old (older than Setup_RetentionSetting's EvidenceOldCadences cadences of the feed,
-- default 2, before the data date of the pack) or Not collected (no complete load). Text is what a page says: "<what> as of <date>", with "(old)", or "<what> not collected". Evidence is never undated:
-- a result that rests on it says so. It never makes the pack stale and never holds the finding history; it may support a finding, but its age or absence never makes one certain.
DROP VIEW IF EXISTS Retention_EvidenceState;
CREATE VIEW Retention_EvidenceState AS
WITH ev(Ord, Feed, What) AS (VALUES (1, 'spo-site-propertybag', 'site property bag'), (2, 'graph-report-sharepoint-site-usage', 'site usage report'), (3, 'graph-users', 'user list')),
     s AS MATERIALIZED (
         SELECT x.Ord AS Ord, x.Feed AS Feed, x.What AS What, x.L AS L,
                CASE WHEN x.L IS NULL THEN 'Not collected'
                     WHEN (SELECT DataDateUtc FROM Retention_DataDate) IS NOT NULL AND julianday((SELECT DataDateUtc FROM Retention_DataDate)) - julianday(x.L) > COALESCE((SELECT CAST(trim(Value) AS REAL) FROM Setup_RetentionSetting WHERE lower(trim(Setting)) = 'evidenceoldcadences' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 2) * x.C / 1440.0 THEN 'Old' ELSE 'Current' END AS State
         FROM (SELECT ev.Ord AS Ord, ev.Feed AS Feed, ev.What AS What, (SELECT MAX(StartedUtc) FROM Load WHERE Feed = ev.Feed AND Status = 'Complete') AS L,
                      COALESCE((SELECT COALESCE(CadenceOverride, CadenceMinutes) FROM Feed WHERE Name = ev.Feed), 1440) AS C FROM ev) AS x)
SELECT s.Feed AS Feed, s.What AS What, s.L AS LastCompleteUtc, substr(s.L, 1, 10) AS DataDate, s.State AS State, s.What || CASE s.State WHEN 'Not collected' THEN ' not collected' WHEN 'Old' THEN ' as of ' || substr(s.L, 1, 10) || ' (old)' ELSE ' as of ' || substr(s.L, 1, 10) END AS Text FROM s ORDER BY s.Ord;

-- Settings, one row, from the setup table Setup_RetentionSetting (columns Setting, Value; the last row of a setting wins; an unusable value = the default).
--   AsOfDate               YYYY-MM-DD, "now" for every projection. Default: the data date of the pack (Retention_DataDate), never the clock.
--   ImplausibleBeforeYear  a date before this year is implausible. Default 1990.
--   StoragePricePerGbYear  price of one GB of storage for one year; empty = no money shown.
--   StoragePriceCurrency   the currency of that price (EUR, USD, ...), as typed. Money has no meaning without it: a price with no currency is NOT USED (the what-if shows no money)
--                          and is never added to a price in another currency. Empty = none given.
--   MinDaysInLibrary       days an item stays in the library before the timer job may release it. Default 30.
--   ClassificationPropertyKey  the property bag key that holds a site's classification (rules of scope Classification). Default Classification.
--   ActionMinHeldGb        a site must hold at least this many GB to be named by an action rule. Default 1.
--   WhatIfFreeNowGb        the rule scenario-frees fires when a scenario frees this many GB more than the policy in force, now. Default 100.
--   VersionSharePercent    the rule version-heavy fires when versions are at least this percent of the held bytes. Default 50.
DROP VIEW IF EXISTS Retention_Setting;
CREATE VIEW Retention_Setting AS
WITH v AS MATERIALIZED (SELECT lower(trim(Setting)) AS K, trim(Value) AS V, rowid AS R FROM Setup_RetentionSetting
                        WHERE Setting IS NOT NULL AND Value IS NOT NULL AND trim(Value) <> '')
SELECT
    COALESCE((SELECT V FROM v WHERE K = 'asofdate' AND V GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(V) = V ORDER BY R DESC LIMIT 1), (SELECT DataDate FROM Retention_DataDate)) AS AsOfDate,
    CASE WHEN EXISTS (SELECT 1 FROM v WHERE K = 'asofdate' AND V GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND date(V) = V) THEN 'Setup table' ELSE 'Data date' END AS AsOfSource,
    COALESCE((SELECT CAST(V AS INTEGER) FROM v WHERE K = 'implausiblebeforeyear' AND V GLOB '[0-9][0-9][0-9][0-9]' ORDER BY R DESC LIMIT 1), 1990) AS ImplausibleBeforeYear,
    (SELECT CAST(V AS REAL) FROM v WHERE K = 'storagepricepergbyear' AND V GLOB '[0-9]*' AND V NOT GLOB '*[^0-9.]*' AND V NOT GLOB '*.*.*' ORDER BY R DESC LIMIT 1) AS StoragePricePerGbYear,
    (SELECT upper(V) FROM v WHERE K = 'storagepricecurrency' ORDER BY R DESC LIMIT 1) AS StoragePriceCurrency,
    COALESCE((SELECT CAST(V AS INTEGER) FROM v WHERE K = 'mindaysinlibrary' AND V NOT GLOB '*[^0-9]*' AND length(V) <= 4 ORDER BY R DESC LIMIT 1), 30) AS MinDaysInLibrary,
    COALESCE((SELECT V FROM v WHERE K = 'classificationpropertykey' ORDER BY R DESC LIMIT 1), 'Classification') AS ClassificationPropertyKey,
    COALESCE((SELECT CAST(V AS REAL) FROM v WHERE K = 'actionminheldgb' AND V GLOB '[0-9]*' AND V NOT GLOB '*[^0-9.]*' AND V NOT GLOB '*.*.*' ORDER BY R DESC LIMIT 1), 1.0) AS ActionMinHeldGb,
    COALESCE((SELECT CAST(V AS REAL) FROM v WHERE K = 'whatiffreenowgb' AND V GLOB '[0-9]*' AND V NOT GLOB '*[^0-9.]*' AND V NOT GLOB '*.*.*' ORDER BY R DESC LIMIT 1), 100.0) AS WhatIfFreeNowGb,
    COALESCE((SELECT CAST(V AS INTEGER) FROM v WHERE K = 'versionsharepercent' AND V NOT GLOB '*[^0-9]*' AND length(V) <= 3 ORDER BY R DESC LIMIT 1), 50) AS VersionSharePercent,
    -- StoragePriceRowsNoCurrency (last): 1 when a usable price is typed and no currency, so the price is not used (0 otherwise); StoragePriceNote: '1 storage price without a currency left out, not used' (empty text when 0).
    CASE WHEN EXISTS (SELECT 1 FROM v WHERE K = 'storagepricepergbyear' AND V GLOB '[0-9]*' AND V NOT GLOB '*[^0-9.]*' AND V NOT GLOB '*.*.*') AND NOT EXISTS (SELECT 1 FROM v WHERE K = 'storagepricecurrency') THEN 1 ELSE 0 END AS StoragePriceRowsNoCurrency,
    CASE WHEN EXISTS (SELECT 1 FROM v WHERE K = 'storagepricepergbyear' AND V GLOB '[0-9]*' AND V NOT GLOB '*[^0-9.]*' AND V NOT GLOB '*.*.*') AND NOT EXISTS (SELECT 1 FROM v WHERE K = 'storagepricecurrency') THEN '1 storage price without a currency left out, not used' ELSE '' END AS StoragePriceNote;

-- The retention rows as written, cleaned up: the policy in force (Origin 'Policy', Scenario 'In force') and the scenarios (Origin 'Scenario'), one row per
-- setup row, valid or not. A row that cannot be used has Valid = 0 and Problem says why; nothing else reads it.
--   Scope      Label, SiteUrl, Classification or All (case ignored; 'site' is read as SiteUrl)
--   Key        lower case; for SiteUrl without the trailing / and without the * (IsPrefix = 1 when it had one); empty for All
--   RetainDays whole days, or empty with Permanent = 1 for forever, permanent, never, keep or -1
--   StartFrom  Created (also when empty), Modified or Held (the date the item entered the library)
--   Spec       how specific a SiteUrl key is: an exact address 1000000, a prefix its length; 0 for the other scopes
DROP VIEW IF EXISTS Retention_PolicyRule;
CREATE VIEW Retention_PolicyRule AS
WITH s AS (
        SELECT 'Policy' AS Origin, 'In force' AS Scenario, Scope, "Key" AS KeyText, RetainDays, StartFrom, rowid AS R, 0 AS OriginRank FROM Setup_RetentionPolicy
        UNION ALL
        SELECT 'Scenario', trim(Scenario), Scope, "Key", RetainDays, StartFrom, rowid, 1 FROM Setup_RetentionScenario WHERE Scenario IS NOT NULL AND trim(Scenario) <> ''),
     n AS (
        SELECT Origin, Scenario, OriginRank, R,
               CASE lower(trim(COALESCE(Scope, ''))) WHEN 'label' THEN 'Label' WHEN 'siteurl' THEN 'SiteUrl' WHEN 'site' THEN 'SiteUrl'
                                                      WHEN 'classification' THEN 'Classification' WHEN 'all' THEN 'All' END AS Scope,
               lower(trim(COALESCE(KeyText, ''))) AS K,
               lower(trim(COALESCE(RetainDays, ''))) AS Rd,
               lower(trim(COALESCE(StartFrom, ''))) AS Sf
        FROM s),
     m AS (
        SELECT n.*,
               CASE WHEN Scope = 'SiteUrl' THEN rtrim(rtrim(K, '*'), '/') WHEN Scope = 'All' THEN '' ELSE K END AS KeyClean,
               CASE WHEN Scope = 'SiteUrl' AND K LIKE '%*' THEN 1 ELSE 0 END AS Pfx,
               CASE WHEN Rd <> '' AND Rd NOT GLOB '*[^0-9]*' AND length(Rd) <= 6 THEN CAST(Rd AS INTEGER) END AS Days,
               CASE WHEN Rd IN ('forever', 'permanent', 'never', 'keep', '-1') THEN 1 ELSE 0 END AS Perm,
               CASE Sf WHEN '' THEN 'Created' WHEN 'created' THEN 'Created' WHEN 'modified' THEN 'Modified' WHEN 'held' THEN 'Held' END AS Start
        FROM n)
SELECT Origin, Scenario, Scope,
       CASE Scope WHEN 'Label' THEN 1 WHEN 'SiteUrl' THEN 2 WHEN 'Classification' THEN 3 WHEN 'All' THEN 4 END AS ScopeRank,
       KeyClean AS "Key", Pfx AS IsPrefix, Days AS RetainDays, Perm AS Permanent, Start AS StartFrom,
       CASE WHEN Scope = 'SiteUrl' THEN CASE WHEN Pfx = 1 THEN length(KeyClean) ELSE 1000000 END ELSE 0 END AS Spec,
       OriginRank, R,
       CASE WHEN Scope IS NULL THEN 'Scope is not Label, SiteUrl, Classification or All'
            WHEN Scope <> 'All' AND KeyClean = '' THEN 'Key is empty'
            WHEN Days IS NULL AND Perm = 0 THEN 'RetainDays is not a whole number of days or forever'
            WHEN Start IS NULL THEN 'StartFrom is not Created, Modified or Held'
            WHEN Origin = 'Scenario' AND lower(Scenario) = 'in force' THEN 'Scenario name In force is reserved' END AS Problem,
       CASE WHEN Scope IS NULL OR (Scope <> 'All' AND KeyClean = '') OR (Days IS NULL AND Perm = 0) OR Start IS NULL
                 OR (Origin = 'Scenario' AND lower(Scenario) = 'in force') THEN 0 ELSE 1 END AS Valid, CASE Scope WHEN 'Label' THEN 'Retention label' WHEN 'SiteUrl' THEN 'Site address' WHEN 'Classification' THEN 'Site classification' WHEN 'All' THEN 'Every site' ELSE 'Not known' END AS ScopeName
FROM m;

-- The scenarios: 'In force' (the policy in force, always present) and one row per named scenario of Setup_RetentionScenario.
DROP VIEW IF EXISTS Retention_Scenario;
CREATE VIEW Retention_Scenario AS
SELECT 'In force' AS Scenario, 0 AS SortOrder, (SELECT COUNT(*) FROM Retention_PolicyRule WHERE Origin = 'Policy' AND Valid = 1) AS Rules,
       (SELECT COUNT(*) FROM Retention_PolicyRule WHERE Origin = 'Policy' AND Valid = 0) AS IgnoredRows
UNION ALL
SELECT Scenario, 1, SUM(Valid), SUM(1 - Valid) FROM Retention_PolicyRule WHERE Origin = 'Scenario' AND lower(Scenario) <> 'in force' GROUP BY Scenario;

-- The rows that apply to each scenario: the policy rows (every scenario sees them) and the scenario's own rows. Valid rows only.
DROP VIEW IF EXISTS Retention_RuleSet;
CREATE VIEW Retention_RuleSet AS
SELECT sc.Scenario AS Scenario, r.Origin, r.Scope, r.ScopeRank, r."Key", r.IsPrefix, r.RetainDays, r.Permanent, r.StartFrom, r.Spec, r.OriginRank, r.R
FROM Retention_Scenario sc JOIN Retention_PolicyRule r ON r.Valid = 1 AND (r.Origin = 'Policy' OR r.Scenario = sc.Scenario);

-- The policy of each retention label, per scenario: the best row of scope Label (a scenario row beats a policy row; of equal rows the lower one wins).
DROP VIEW IF EXISTS Retention_LabelPolicy;
CREATE VIEW Retention_LabelPolicy AS
WITH c AS (SELECT Scenario, "Key" AS Label, RetainDays, Permanent, StartFrom,
                  ROW_NUMBER() OVER (PARTITION BY Scenario, "Key" ORDER BY OriginRank DESC, R DESC) AS Rn
           FROM Retention_RuleSet WHERE Scope = 'Label')
SELECT Scenario, Label, RetainDays, Permanent, StartFrom FROM c WHERE Rn = 1;

-- The policy of each site, per scenario: one row for every site that was visited and has a library, and every scenario. The best row of scope SiteUrl,
-- Classification or All (precedence at the top of this file). Matched = 0 when no row applies: the site's content is never released (NoPolicy).
--   Classification  the value of the property bag key of ClassificationPropertyKey (lower case), empty when the site has none.
--   MatchScope / MatchKey say which row decided.
DROP VIEW IF EXISTS Retention_SitePolicy;
CREATE VIEW Retention_SitePolicy AS
WITH cls AS MATERIALIZED (SELECT lower(SiteId) AS SiteKey, lower(trim(MAX(PropertyValue))) AS Class
                          FROM Spo_SitePropertyBag_Current
                          WHERE PropertyKey = (SELECT ClassificationPropertyKey FROM Retention_Setting) COLLATE NOCASE AND PropertyValue IS NOT NULL AND trim(PropertyValue) <> ''
                          GROUP BY lower(SiteId)),
     site AS MATERIALIZED (SELECT v.SiteId AS SiteId, v.SiteUrl AS SiteUrl, lower(rtrim(v.SiteUrl, '/')) AS UrlKey, c.Class AS Class
                           FROM Spo_SitePreservationHoldVisit_Current v LEFT JOIN cls c ON c.SiteKey = lower(v.SiteId)
                           WHERE v.State = 'Active' AND v.SiteId IS NOT NULL),
     cand AS (SELECT r.Scenario AS Scenario, s.SiteId AS SiteId, r.Scope AS Scope, r."Key" AS MatchKey, r.RetainDays AS RetainDays, r.Permanent AS Permanent, r.StartFrom AS StartFrom,
                     ROW_NUMBER() OVER (PARTITION BY r.Scenario, s.SiteId ORDER BY r.ScopeRank, r.Spec DESC, r.OriginRank DESC, r.R DESC) AS Rn
              FROM site s JOIN Retention_RuleSet r
                ON r.Scope <> 'Label'
               AND (r.Scope = 'All'
                    OR (r.Scope = 'SiteUrl' AND CASE WHEN r.IsPrefix = 1 THEN substr(s.UrlKey, 1, length(r."Key")) = r."Key" ELSE s.UrlKey = r."Key" END)
                    OR (r.Scope = 'Classification' AND s.Class = r."Key")))
SELECT sc.Scenario AS Scenario, s.SiteId AS SiteId, s.SiteUrl AS SiteUrl, s.Class AS Classification,
       CASE WHEN c.Scope IS NULL THEN 0 ELSE 1 END AS Matched, c.RetainDays AS RetainDays, COALESCE(c.Permanent, 0) AS Permanent, c.StartFrom AS StartFrom,
       c.Scope AS MatchScope, c.MatchKey AS MatchKey, CASE c.Scope WHEN 'Label' THEN 'Retention label' WHEN 'SiteUrl' THEN 'Site address' WHEN 'Classification' THEN 'Site classification' WHEN 'All' THEN 'Every site' ELSE 'No policy matches' END AS MatchScopeName
FROM Retention_Scenario sc CROSS JOIN site s
LEFT JOIN cand c ON c.Scenario = sc.Scenario AND c.SiteId = s.SiteId AND c.Rn = 1;

-- One row per held item (the current load of each site), cleaned. Not for dashboards. SiteId is read as it is landed (the collector lands it in lower case), so
-- that a filter on SiteId can use the index of the landing table.
--   HeldBytes     the bytes the item holds with its versions: the largest of TotalSizeBytes, TotalFileStreamSizeBytes and SizeBytes (a missing one counts as 0).
--   VersionBytes  HeldBytes minus the current size (0 when the size is unknown).
--   CreatedD, ModifiedD, EnteredD  the dates (YYYY-MM-DD) or NULL when empty or unreadable. HeldD = the date the item entered the library: EnteredD, else
--                 ModifiedD, else CreatedD. VERIFY ON TENANT: which of the landed dates is the real "entered the library" date.
--   Implausible   1 when a present date is before ImplausibleBeforeYear or after tomorrow, or when no date is usable. DateProblem says which.
DROP VIEW IF EXISTS Retention_ItemBase;
CREATE VIEW Retention_ItemBase AS
WITH st AS MATERIALIZED (SELECT printf('%04d-01-01', ImplausibleBeforeYear) AS Y0, ImplausibleBeforeYear AS Y, date(AsOfDate, '+1 day') AS Tomorrow FROM Retention_Setting),
     i AS (SELECT h.SiteId AS SiteId, h.ItemId AS ItemId, h.Extension AS Extension, NULLIF(trim(h.RetentionLabel), '') AS Label,
                  h.SizeBytes AS SizeBytes, h.VersionCount AS VersionCount,
                  MAX(COALESCE(h.TotalSizeBytes, 0), COALESCE(h.TotalFileStreamSizeBytes, 0), COALESCE(h.SizeBytes, 0)) AS HeldBytes,
                  CASE WHEN h.Created  GLOB '[0-9][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]*' THEN substr(h.Created, 1, 10) END AS CreatedD,
                  CASE WHEN h.Modified GLOB '[0-9][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]*' THEN substr(h.Modified, 1, 10) END AS ModifiedD,
                  CASE WHEN h.EnteredUtc GLOB '[0-9][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]*' THEN substr(h.EnteredUtc, 1, 10) END AS EnteredD
           FROM Spo_SitePreservationHold_Current h)
SELECT i.SiteId AS SiteId, i.ItemId AS ItemId, i.Extension AS Extension, i.Label AS Label, lower(i.Label) AS LabelKey,
       i.SizeBytes AS SizeBytes, i.HeldBytes AS HeldBytes,
       CASE WHEN i.SizeBytes IS NULL THEN 0 ELSE MAX(i.HeldBytes - i.SizeBytes, 0) END AS VersionBytes,
       i.VersionCount AS VersionCount, i.CreatedD AS CreatedD, i.ModifiedD AS ModifiedD, i.EnteredD AS EnteredD,
       COALESCE(i.EnteredD, i.ModifiedD, i.CreatedD) AS HeldD,
       CASE WHEN COALESCE(i.EnteredD, i.ModifiedD, i.CreatedD) IS NULL THEN 1
            WHEN i.CreatedD < st.Y0 OR i.CreatedD > st.Tomorrow OR i.ModifiedD < st.Y0 OR i.ModifiedD > st.Tomorrow OR i.EnteredD < st.Y0 OR i.EnteredD > st.Tomorrow THEN 1 ELSE 0 END AS Implausible,
       CASE WHEN COALESCE(i.EnteredD, i.ModifiedD, i.CreatedD) IS NULL THEN 'No usable date'
            WHEN i.CreatedD < st.Y0 OR i.ModifiedD < st.Y0 OR i.EnteredD < st.Y0 THEN 'Before ' || st.Y
            WHEN i.CreatedD > st.Tomorrow OR i.ModifiedD > st.Tomorrow OR i.EnteredD > st.Tomorrow THEN 'In the future' END AS DateProblem
FROM i CROSS JOIN st;

-- Item x scenario: the policy that applies to the item (a label rule first, else the site's rule) and its release date. Not for dashboards.
--   Kind: 'Dated' (a release date), 'Permanent' (the rule keeps it forever), 'NoPolicy' (no rule matches), 'Implausible' (dates cannot be trusted, or a date
--   that is not a real calendar day; no projection). StartD = the start date the rule asks for.
--   ReleaseDate = the later of StartD + RetainDays and HeldD + MinDaysInLibrary (Dated only). Dates are compared as text (YYYY-MM-DD): date() is called
--   twice per item and only there, because a date function per date and item is what a scan of a very large item table cannot afford.
DROP VIEW IF EXISTS Retention_ItemRelease;
CREATE VIEW Retention_ItemRelease AS
WITH md AS MATERIALIZED (SELECT '+' || MinDaysInLibrary || ' days' AS Plus FROM Retention_Setting),
     x AS (
        SELECT sp.Scenario AS Scenario, b.SiteId AS SiteId, b.ItemId AS ItemId, b.Extension AS Extension, b.Label AS Label,
               b.HeldBytes AS HeldBytes, b.VersionBytes AS VersionBytes, b.SizeBytes AS SizeBytes, b.VersionCount AS VersionCount,
               b.HeldD AS HeldD, b.Implausible AS Implausible, b.DateProblem AS DateProblem,
               CASE WHEN lp.Label IS NOT NULL THEN 1 ELSE sp.Matched END AS Matched,
               CASE WHEN lp.Label IS NOT NULL THEN lp.Permanent ELSE sp.Permanent END AS Permanent,
               CASE WHEN lp.Label IS NOT NULL THEN lp.RetainDays ELSE sp.RetainDays END AS RetainDays,
               CASE WHEN lp.Label IS NOT NULL THEN lp.StartFrom ELSE sp.StartFrom END AS StartFrom,
               CASE WHEN lp.Label IS NOT NULL THEN 'Label' ELSE sp.MatchScope END AS MatchScope,
               CASE WHEN lp.Label IS NOT NULL THEN lp.Label ELSE sp.MatchKey END AS MatchKey,
               b.CreatedD AS CreatedD, b.ModifiedD AS ModifiedD
        FROM Retention_ItemBase b
        CROSS JOIN Retention_SitePolicy sp ON sp.SiteId = b.SiteId       -- CROSS JOIN: the items are the outer loop, the site policy is read through its index on (Scenario, SiteId)
        LEFT JOIN Retention_LabelPolicy lp ON lp.Scenario = sp.Scenario AND lp.Label = b.LabelKey),
     y AS (
        SELECT x.*, CASE x.StartFrom WHEN 'Created' THEN x.CreatedD WHEN 'Modified' THEN x.ModifiedD WHEN 'Held' THEN x.HeldD END AS StartD,
               CASE WHEN x.Implausible = 0 AND x.Matched = 1 AND x.Permanent = 0
                    THEN MAX(date(CASE x.StartFrom WHEN 'Created' THEN x.CreatedD WHEN 'Modified' THEN x.ModifiedD WHEN 'Held' THEN x.HeldD END, '+' || x.RetainDays || ' days'), date(x.HeldD, md.Plus)) END AS Rel
        FROM x CROSS JOIN md)
SELECT y.Scenario AS Scenario, y.SiteId AS SiteId, y.ItemId AS ItemId, y.Extension AS Extension, y.Label AS Label, y.HeldBytes AS HeldBytes, y.VersionBytes AS VersionBytes,
       y.SizeBytes AS SizeBytes, y.VersionCount AS VersionCount, y.HeldD AS HeldD,
       CASE WHEN y.Implausible = 1 THEN 'Implausible' WHEN y.Matched = 0 THEN 'NoPolicy' WHEN y.Permanent = 1 THEN 'Permanent'
            WHEN y.Rel IS NULL THEN 'Implausible' ELSE 'Dated' END AS Kind,
       y.DateProblem AS DateProblem, y.MatchScope AS MatchScope, y.MatchKey AS MatchKey, y.RetainDays AS RetainDays, y.StartFrom AS StartFrom, y.StartD AS StartD, y.Rel AS ReleaseDate
FROM y;

-- THE AGGREGATE every page reads: per scenario, site, kind and release date. Items, HeldBytes (with versions), VersionBytes, CurrentBytes, VersionedItems
-- (more than one version), OldestHeld (the oldest HeldD). ReleaseDate and ReleaseMonth (YYYY-MM) are empty unless Kind = 'Dated'.
-- This is the table to keep after each load at full scale (key: Scenario, SiteId, ReleaseDate; an index on (Scenario, SiteId, ReleaseMonth) serves every view below).
DROP VIEW IF EXISTS Retention_SiteDay;
CREATE VIEW Retention_SiteDay AS
SELECT Scenario, SiteId, Kind, ReleaseDate, substr(ReleaseDate, 1, 7) AS ReleaseMonth,
       COUNT(*) AS Items, SUM(HeldBytes) AS HeldBytes, SUM(VersionBytes) AS VersionBytes, SUM(HeldBytes) - SUM(VersionBytes) AS CurrentBytes,
       SUM(CASE WHEN VersionCount > 1 THEN 1 ELSE 0 END) AS VersionedItems, MIN(HeldD) AS OldestHeld
FROM Retention_ItemRelease
GROUP BY Scenario, SiteId, Kind, ReleaseDate;

-- The policy in force, item by item: one row per held item with the rule that applies, the start date and the release date; Status in plain words.
-- For the look-up of one site (WHERE SiteId = ...). A panel must never read it without a site filter.
DROP VIEW IF EXISTS Retention_Item;
CREATE VIEW Retention_Item AS
SELECT r.SiteId AS SiteId, r.ItemId AS ItemId, r.Extension AS Extension, r.Label AS Label, r.HeldBytes AS HeldBytes, r.VersionBytes AS VersionBytes, r.SizeBytes AS SizeBytes,
       r.VersionCount AS VersionCount, r.HeldD AS HeldDate, r.Kind AS Kind, r.DateProblem AS DateProblem, r.MatchScope AS MatchScope, r.MatchKey AS MatchKey,
       r.RetainDays AS RetainDays, r.StartFrom AS StartFrom, r.StartD AS StartDate, r.ReleaseDate AS ReleaseDate, substr(r.ReleaseDate, 1, 7) AS ReleaseMonth,
       CASE r.Kind WHEN 'Dated' THEN CASE WHEN r.ReleaseDate <= st.AsOfDate THEN 'Due now' ELSE 'Held until release' END
                   WHEN 'Permanent' THEN 'Kept for good by the policy' WHEN 'NoPolicy' THEN 'No policy matches: never released'
                   ELSE 'Implausible date: not projected' END AS Status, v.SiteUrl AS SiteUrl, CASE WHEN r.ReleaseDate IS NOT NULL THEN substr(r.ReleaseDate, 1, 7) || '-01' END AS MonthStart, CASE r.MatchScope WHEN 'Label' THEN 'Retention label' WHEN 'SiteUrl' THEN 'Site address' WHEN 'Classification' THEN 'Site classification' WHEN 'All' THEN 'Every site' ELSE 'No policy matches' END AS MatchScopeName
FROM Retention_ItemRelease r CROSS JOIN Retention_Setting st LEFT JOIN Spo_SitePreservationHoldVisit_Current v ON v.SiteId = r.SiteId WHERE r.Scenario = 'In force';

-- One row per visited site that has a library, under the policy in force: held storage, where it comes from and when it is released.
--   HeldBytes, Items, VersionBytes, VersionSharePercent, OldestHeld; DueNowBytes (release date up to the as-of date: the timer job takes it at its next run),
--   Release30Bytes / Release90Bytes / Release365Bytes (released after the as-of date and within 30 / 90 / 365 days; each includes the shorter windows, none includes DueNowBytes),
--   Within12MonthsBytes = DueNowBytes + Release365Bytes. PermanentBytes (kept for good by a rule), NoPolicyBytes (no rule matches: never released), ImplausibleItems/Bytes.
--   StorageBytes (the site's used storage from the usage report) and LiveBytes (StorageBytes - HeldBytes, 0 at the least) are empty without that feed.
--   Truncated = 1: the collector stopped at its item or time limit; the numbers are a lower bound.
DROP VIEW IF EXISTS Retention_Site;
CREATE VIEW Retention_Site AS
WITH st AS MATERIALIZED (SELECT AsOfDate AS A, date(AsOfDate, '+30 days') AS P30, date(AsOfDate, '+90 days') AS P90, date(AsOfDate, '+365 days') AS P365 FROM Retention_Setting),
     d AS (SELECT SiteId, SUM(Items) AS Items, SUM(HeldBytes) AS HeldBytes, SUM(VersionBytes) AS VersionBytes, MIN(OldestHeld) AS OldestHeld,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate <= st.A THEN HeldBytes ELSE 0 END) AS DueNowBytes,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate > st.A AND ReleaseDate <= st.P30 THEN HeldBytes ELSE 0 END) AS Release30Bytes,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate > st.A AND ReleaseDate <= st.P90 THEN HeldBytes ELSE 0 END) AS Release90Bytes,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate > st.A AND ReleaseDate <= st.P365 THEN HeldBytes ELSE 0 END) AS Release365Bytes,
                  SUM(CASE WHEN Kind = 'Permanent' THEN HeldBytes ELSE 0 END) AS PermanentBytes,
                  SUM(CASE WHEN Kind = 'NoPolicy' THEN HeldBytes ELSE 0 END) AS NoPolicyBytes,
                  SUM(CASE WHEN Kind = 'Implausible' THEN Items ELSE 0 END) AS ImplausibleItems,
                  SUM(CASE WHEN Kind = 'Implausible' THEN HeldBytes ELSE 0 END) AS ImplausibleBytes
           FROM Retention_SiteDay CROSS JOIN st WHERE Scenario = 'In force' GROUP BY SiteId),
     u AS MATERIALIZED (SELECT lower(Site_Id) AS K, MAX(CAST(NULLIF(trim(Storage_Used__Byte_), '') AS INTEGER)) AS Bytes, MAX(lower(COALESCE(Root_Web_Template, ''))) AS Tpl, MAX(lower(COALESCE(Root_Web_Template, ''))) AS Tpl
                        FROM Report_SharePointSiteUsageDetail_Current WHERE Site_Id IS NOT NULL GROUP BY lower(Site_Id))
SELECT v.SiteId AS SiteId, v.SiteUrl AS SiteUrl, COALESCE(NULLIF(s.DisplayName, ''), v.SiteUrl) AS SiteName,
       COALESCE(d.Items, 0) AS Items, COALESCE(d.HeldBytes, 0) AS HeldBytes, COALESCE(d.VersionBytes, 0) AS VersionBytes,
       CASE WHEN COALESCE(d.HeldBytes, 0) > 0 THEN ROUND(100.0 * d.VersionBytes / d.HeldBytes, 1) END AS VersionSharePercent,
       d.OldestHeld AS OldestHeld,
       COALESCE(d.DueNowBytes, 0) AS DueNowBytes, COALESCE(d.Release30Bytes, 0) AS Release30Bytes, COALESCE(d.Release90Bytes, 0) AS Release90Bytes,
       COALESCE(d.Release365Bytes, 0) AS Release365Bytes, COALESCE(d.DueNowBytes, 0) + COALESCE(d.Release365Bytes, 0) AS Within12MonthsBytes,
       COALESCE(d.PermanentBytes, 0) AS PermanentBytes, COALESCE(d.NoPolicyBytes, 0) AS NoPolicyBytes,
       COALESCE(d.ImplausibleItems, 0) AS ImplausibleItems, COALESCE(d.ImplausibleBytes, 0) AS ImplausibleBytes,
       u.Bytes AS StorageBytes, CASE WHEN u.Bytes IS NOT NULL THEN MAX(u.Bytes - COALESCE(d.HeldBytes, 0), 0) END AS LiveBytes,
       COALESCE(v.Truncated, 0) AS Truncated, v.LibraryItemCount AS LibraryItemCount,
       CASE WHEN u.Bytes > 0 THEN ROUND(100.0 * COALESCE(d.HeldBytes, 0) / u.Bytes, 1) END AS HeldPercentOfSite,
       CASE WHEN lower(CAST(s.IsPersonalSite AS TEXT)) IN ('1', 'true') OR COALESCE(u.Tpl, '') LIKE 'onedrive%' OR COALESCE(u.Tpl, '') LIKE 'spspers%' THEN 'Personal'
            WHEN v.GroupId IS NOT NULL OR COALESCE(u.Tpl, '') LIKE '%group%' THEN 'Group-connected'
            WHEN COALESCE(u.Tpl, '') LIKE '%channel%' THEN 'Channel'
            WHEN COALESCE(u.Tpl, '') LIKE '%communication%' OR COALESCE(u.Tpl, '') LIKE 'sitepagepublishing%' THEN 'Communication'
            WHEN COALESCE(u.Tpl, '') LIKE 'sts%' OR COALESCE(u.Tpl, '') LIKE '%team site%' THEN 'Team site'
            ELSE 'Other' END AS Kind,
       ROUND(COALESCE(d.HeldBytes, 0) / 1073741824.0, 2) AS HeldGB, ROUND(COALESCE(d.VersionBytes, 0) / 1073741824.0, 2) AS VersionGB, ROUND(COALESCE(d.DueNowBytes, 0) / 1073741824.0, 2) AS DueNowGB,
       ROUND(COALESCE(d.Release30Bytes, 0) / 1073741824.0, 2) AS Release30GB, ROUND(COALESCE(d.Release90Bytes, 0) / 1073741824.0, 2) AS Release90GB, ROUND(COALESCE(d.Release365Bytes, 0) / 1073741824.0, 2) AS Release365GB,
       ROUND((COALESCE(d.DueNowBytes, 0) + COALESCE(d.Release365Bytes, 0)) / 1073741824.0, 2) AS Within12MonthsGB, ROUND(COALESCE(d.PermanentBytes, 0) / 1073741824.0, 2) AS PermanentGB,
       ROUND(COALESCE(d.NoPolicyBytes, 0) / 1073741824.0, 2) AS NoPolicyGB, ROUND(COALESCE(d.ImplausibleBytes, 0) / 1073741824.0, 2) AS ImplausibleGB,
       ROUND(u.Bytes / 1073741824.0, 2) AS StorageGB, CASE WHEN u.Bytes IS NOT NULL THEN ROUND(MAX(u.Bytes - COALESCE(d.HeldBytes, 0), 0) / 1073741824.0, 2) END AS LiveGB
FROM Spo_SitePreservationHoldVisit_Current v
LEFT JOIN d ON d.SiteId = v.SiteId
LEFT JOIN Spo_Site_Current s ON s.SiteId = v.SiteId COLLATE NOCASE
LEFT JOIN u ON u.K = lower(v.SiteId)
WHERE v.State = 'Active' AND v.SiteId IS NOT NULL;

-- Who owns a scanned site, as far as the data goes: one row per site of Retention_Site. The site usage report names ONE owner by user principal name (Owner_Principal_Name); the contract key of a person
-- is the directory object id, so the name is mapped to a person through the users list (Entra_User, an evidence-only table of this pack). A name that does not resolve is never given a guessed key.
--   OwnerName     the user principal name the report gives (empty when it names none)
--   PersonKey     the lower case object id of that user; empty unless OwnerState is 'Resolved'
--   OwnerState    'Resolved'; 'Owner named by the report, not found in the directory' (the users are collected and do not hold the name); 'No owner named by the report';
--                 'Not checked: the site usage report is not collected'; 'Not checked: the users are not collected, so the name is not mapped to a person'
--   UsersEvidence the user list as evidence, with its own date ("user list as of <date>", "(old)" or "not collected"): a person resolved from an old list is a person as of that date.
DROP VIEW IF EXISTS Retention_OwnerState;
CREATE VIEW Retention_OwnerState AS
WITH r AS MATERIALIZED (SELECT lower(Site_Id) AS K, MAX(NULLIF(trim(Owner_Principal_Name), '')) AS Upn, MAX(NULLIF(trim(Owner_Display_Name), '')) AS Name
                        FROM Report_SharePointSiteUsageDetail_Current WHERE Site_Id IS NOT NULL GROUP BY lower(Site_Id)),
     us AS MATERIALIZED (SELECT lower(UserPrincipalName) AS Upn, lower(Id) AS Pk, DisplayName AS DisplayName, UserType AS UserType,
                                CASE WHEN lower(CAST(AccountEnabled AS TEXT)) IN ('0', 'false') THEN 0 ELSE 1 END AS En
                         FROM Entra_User_Current WHERE Id IS NOT NULL AND UserPrincipalName IS NOT NULL),
     f AS (SELECT (SELECT COUNT(*) FROM Report_SharePointSiteUsageDetail_Current) AS Rep, (SELECT COUNT(*) FROM us) AS Usr)
SELECT s.SiteUrl AS ObjectKey, s.SiteName AS ObjectName, r.Upn AS OwnerName,
       CASE WHEN f.Rep > 0 AND r.Upn IS NOT NULL AND f.Usr > 0 THEN us.Pk END AS PersonKey, COALESCE(us.DisplayName, r.Name, r.Upn) AS PersonName,
       CASE WHEN us.Pk IS NULL THEN NULL WHEN us.En = 0 THEN 'Disabled' WHEN lower(COALESCE(us.UserType, '')) = 'guest' THEN 'Guest' ELSE 'Active' END AS PersonState,
       CASE WHEN f.Rep = 0 THEN 'Not checked: the site usage report is not collected'
            WHEN r.Upn IS NULL THEN 'No owner named by the report'
            WHEN f.Usr = 0 THEN 'Not checked: the users are not collected, so the name is not mapped to a person'
            WHEN us.Pk IS NULL THEN 'Owner named by the report, not found in the directory'
            ELSE 'Resolved' END AS OwnerState,
       (SELECT Text FROM Retention_EvidenceState WHERE Feed = 'graph-users') AS UsersEvidence, s.HeldBytes AS HeldBytes, ROUND(s.HeldBytes / 1073741824.0, 2) AS HeldGB
FROM Retention_Site s CROSS JOIN f
LEFT JOIN r ON r.K = lower(s.SiteId)
LEFT JOIN us ON us.Upn = lower(r.Upn);

-- Ownership in the shape every pack offers the home page (docs\reports.md, "The ownership contract"): one row per site whose owner the usage report names and the directory knows. A site whose
-- owner does not resolve has NO row (see Retention_OwnerState for why). OwnerCount counts people: 1, the one the report names; IsSoleOwner is 0 because the report names a single owner and says nothing
-- of the others, so it is never claimed that this person is the only one.
DROP VIEW IF EXISTS Retention_Ownership;
CREATE VIEW Retention_Ownership AS
SELECT 'retention' AS Pack, 'Site' AS ObjectType, ObjectKey AS ObjectKey, ObjectName AS ObjectName, PersonKey AS PersonKey, PersonName AS PersonName, PersonState AS PersonState,
       1 AS OwnerCount, 0 AS IsSoleOwner
FROM Retention_OwnerState WHERE OwnerState = 'Resolved' AND PersonKey IS NOT NULL;

-- Release calendar under the policy in force: per month of the release date, the bytes released and the running total. Past months are the content that is
-- already due. Phase: 'Past due' (before the as-of month), 'Current month', 'Future'. MonthsAhead = whole months from the as-of month (negative = past).
DROP VIEW IF EXISTS Retention_Release;
CREATE VIEW Retention_Release AS
WITH st AS MATERIALIZED (SELECT substr(AsOfDate, 1, 7) AS M FROM Retention_Setting),
     m AS (SELECT ReleaseMonth, SUM(Items) AS Items, SUM(HeldBytes) AS ReleasedBytes, SUM(VersionBytes) AS VersionBytes, COUNT(DISTINCT SiteId) AS Sites
           FROM Retention_SiteDay WHERE Scenario = 'In force' AND Kind = 'Dated' GROUP BY ReleaseMonth)
SELECT m.ReleaseMonth AS ReleaseMonth, m.Items AS Items, m.Sites AS Sites, m.ReleasedBytes AS ReleasedBytes, m.VersionBytes AS VersionBytes,
       SUM(m.ReleasedBytes) OVER (ORDER BY m.ReleaseMonth) AS CumulativeBytes, SUM(m.Items) OVER (ORDER BY m.ReleaseMonth) AS CumulativeItems,
       CASE WHEN m.ReleaseMonth < st.M THEN 'Past due' WHEN m.ReleaseMonth = st.M THEN 'Current month' ELSE 'Future' END AS Phase,
       (CAST(substr(m.ReleaseMonth, 1, 4) AS INTEGER) - CAST(substr(st.M, 1, 4) AS INTEGER)) * 12 + CAST(substr(m.ReleaseMonth, 6, 2) AS INTEGER) - CAST(substr(st.M, 6, 2) AS INTEGER) AS MonthsAhead, m.ReleaseMonth || '-01' AS MonthStart, ROUND(m.ReleasedBytes / 1073741824.0, 2) AS ReleasedGB, ROUND(m.VersionBytes / 1073741824.0, 2) AS VersionGB, ROUND(SUM(m.ReleasedBytes) OVER (ORDER BY m.ReleaseMonth) / 1073741824.0, 2) AS CumulativeGB
FROM m CROSS JOIN st;

-- Month by month, every scenario against the policy in force: bytes released in the month and running total, the same under the policy in force, and the
-- difference (positive = the scenario releases more). The months are every month in which anything is released under any scenario. 'In force' is not a row here.
DROP VIEW IF EXISTS Retention_WhatIf;
CREATE VIEW Retention_WhatIf AS
WITH m AS (SELECT Scenario, ReleaseMonth AS M, SUM(HeldBytes) AS B, SUM(Items) AS N
           FROM Retention_SiteDay WHERE Kind = 'Dated' GROUP BY Scenario, ReleaseMonth),
     months AS (SELECT DISTINCT M FROM m),
     g AS (SELECT sc.Scenario AS Scenario, months.M AS M FROM Retention_Scenario sc CROSS JOIN months WHERE sc.Scenario <> 'In force'),
     t AS (SELECT g.Scenario AS Scenario, g.M AS M, COALESCE(s.B, 0) AS B, COALESCE(s.N, 0) AS N, COALESCE(i.B, 0) AS IB, COALESCE(i.N, 0) AS IN_
           FROM g LEFT JOIN m s ON s.Scenario = g.Scenario AND s.M = g.M LEFT JOIN m i ON i.Scenario = 'In force' AND i.M = g.M)
SELECT Scenario, M AS ReleaseMonth, B AS ReleasedBytes, N AS Items,
       SUM(B) OVER (PARTITION BY Scenario ORDER BY M) AS CumulativeBytes,
       IB AS InForceBytes, IN_ AS InForceItems, SUM(IB) OVER (PARTITION BY Scenario ORDER BY M) AS InForceCumulativeBytes,
       B - IB AS DifferenceBytes, SUM(B) OVER (PARTITION BY Scenario ORDER BY M) - SUM(IB) OVER (PARTITION BY Scenario ORDER BY M) AS DifferenceCumulativeBytes, M || '-01' AS MonthStart, ROUND(B / 1073741824.0, 2) AS ReleasedGB, ROUND(SUM(B) OVER (PARTITION BY Scenario ORDER BY M) / 1073741824.0, 2) AS CumulativeGB, ROUND(IB / 1073741824.0, 2) AS InForceGB, ROUND(SUM(IB) OVER (PARTITION BY Scenario ORDER BY M) / 1073741824.0, 2) AS InForceCumulativeGB, ROUND((B - IB) / 1073741824.0, 2) AS DifferenceGB, ROUND((SUM(B) OVER (PARTITION BY Scenario ORDER BY M) - SUM(IB) OVER (PARTITION BY Scenario ORDER BY M)) / 1073741824.0, 2) AS DifferenceCumulativeGB
FROM t;

-- Per scenario ('In force' included): what is released now (release date up to the as-of date) and within 12 months (release date up to the as-of date + 365
-- days, now included), what is never released (Permanent, NoPolicy), what is left out (Implausible), and the difference to the policy in force.
-- PricePerYear: gain within 12 months in GB x StoragePricePerGbYear (the yearly storage cost that stops once the content is released); empty without the price.
-- PricePerYear and Currency are empty when the price has no currency: a price is a figure in a currency, so a price without one is not used (Retention_Setting.StoragePriceNote says so).
-- Currency: the currency of PricePerYear (StoragePriceCurrency); empty with PricePerYear. Money is never added across rows of different currencies.
DROP VIEW IF EXISTS Retention_WhatIfTotal;
CREATE VIEW Retention_WhatIfTotal AS
WITH st AS MATERIALIZED (SELECT AsOfDate AS A, date(AsOfDate, '+365 days') AS P365, CASE WHEN StoragePriceCurrency IS NOT NULL THEN StoragePricePerGbYear END AS Price, StoragePriceCurrency AS Cur FROM Retention_Setting),
     a AS (SELECT Scenario, SUM(Items) AS Items, SUM(HeldBytes) AS HeldBytes,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate <= st.A THEN HeldBytes ELSE 0 END) AS FreedNowBytes,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate <= st.A THEN Items ELSE 0 END) AS FreedNowItems,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate <= st.P365 THEN HeldBytes ELSE 0 END) AS Freed12Bytes,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate <= st.P365 THEN Items ELSE 0 END) AS Freed12Items,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate > st.P365 THEN HeldBytes ELSE 0 END) AS LaterBytes,
                  SUM(CASE WHEN Kind = 'Permanent' THEN HeldBytes ELSE 0 END) AS PermanentBytes,
                  SUM(CASE WHEN Kind = 'NoPolicy' THEN HeldBytes ELSE 0 END) AS NoPolicyBytes,
                  SUM(CASE WHEN Kind = 'Implausible' THEN HeldBytes ELSE 0 END) AS ImplausibleBytes,
                  SUM(CASE WHEN Kind = 'Implausible' THEN Items ELSE 0 END) AS ImplausibleItems
           FROM Retention_SiteDay CROSS JOIN st GROUP BY Scenario),
     z AS (SELECT sc.Scenario AS Scenario, sc.SortOrder AS SortOrder, COALESCE(a.Items, 0) AS Items, COALESCE(a.HeldBytes, 0) AS HeldBytes,
                  COALESCE(a.FreedNowBytes, 0) AS FreedNowBytes, COALESCE(a.FreedNowItems, 0) AS FreedNowItems,
                  COALESCE(a.Freed12Bytes, 0) AS Freed12Bytes, COALESCE(a.Freed12Items, 0) AS Freed12Items, COALESCE(a.LaterBytes, 0) AS LaterBytes,
                  COALESCE(a.PermanentBytes, 0) AS PermanentBytes, COALESCE(a.NoPolicyBytes, 0) AS NoPolicyBytes,
                  COALESCE(a.ImplausibleBytes, 0) AS ImplausibleBytes, COALESCE(a.ImplausibleItems, 0) AS ImplausibleItems
           FROM Retention_Scenario sc LEFT JOIN a ON a.Scenario = sc.Scenario)
SELECT z.Scenario AS Scenario, z.SortOrder AS SortOrder, z.Items AS Items, z.HeldBytes AS HeldBytes,
       z.FreedNowBytes AS FreedNowBytes, z.FreedNowItems AS FreedNowItems, z.Freed12Bytes AS Freed12Bytes, z.Freed12Items AS Freed12Items, z.LaterBytes AS LaterBytes,
       z.PermanentBytes AS PermanentBytes, z.NoPolicyBytes AS NoPolicyBytes, z.ImplausibleBytes AS ImplausibleBytes, z.ImplausibleItems AS ImplausibleItems,
       z.HeldBytes - z.Freed12Bytes - z.ImplausibleBytes AS KeptBytes,
       i.FreedNowBytes AS InForceNowBytes, i.Freed12Bytes AS InForce12Bytes,
       z.FreedNowBytes - i.FreedNowBytes AS GainNowBytes, z.Freed12Bytes - i.Freed12Bytes AS Gain12Bytes,
       CASE WHEN st.Price IS NOT NULL THEN ROUND((z.Freed12Bytes - i.Freed12Bytes) / 1073741824.0 * st.Price, 2) END AS PricePerYear,
       CASE WHEN st.Price IS NOT NULL THEN st.Cur END AS Currency, ROUND(z.HeldBytes / 1073741824.0, 2) AS HeldGB, ROUND(z.FreedNowBytes / 1073741824.0, 2) AS FreedNowGB, ROUND(z.Freed12Bytes / 1073741824.0, 2) AS Freed12GB, ROUND(z.LaterBytes / 1073741824.0, 2) AS LaterGB, ROUND(z.PermanentBytes / 1073741824.0, 2) AS PermanentGB, ROUND(z.NoPolicyBytes / 1073741824.0, 2) AS NoPolicyGB, ROUND(z.ImplausibleBytes / 1073741824.0, 2) AS ImplausibleGB, ROUND((z.HeldBytes - z.Freed12Bytes - z.ImplausibleBytes) / 1073741824.0, 2) AS KeptGB, ROUND(i.FreedNowBytes / 1073741824.0, 2) AS InForceNowGB, ROUND(i.Freed12Bytes / 1073741824.0, 2) AS InForce12GB, ROUND((z.FreedNowBytes - i.FreedNowBytes) / 1073741824.0, 2) AS GainNowGB, ROUND((z.Freed12Bytes - i.Freed12Bytes) / 1073741824.0, 2) AS Gain12GB
FROM z CROSS JOIN st JOIN z i ON i.Scenario = 'In force';

-- Per scenario and site: what the site frees now and within 12 months under the scenario, under the policy in force, and the gain (scenario minus policy in force).
-- Top sites by gain: ORDER BY Gain12Bytes DESC. 'In force' is not a row here.
DROP VIEW IF EXISTS Retention_WhatIfSite;
CREATE VIEW Retention_WhatIfSite AS
WITH st AS MATERIALIZED (SELECT AsOfDate AS A, date(AsOfDate, '+365 days') AS P365 FROM Retention_Setting),
     a AS (SELECT Scenario, SiteId,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate <= st.A THEN HeldBytes ELSE 0 END) AS NowBytes,
                  SUM(CASE WHEN Kind = 'Dated' AND ReleaseDate <= st.P365 THEN HeldBytes ELSE 0 END) AS Bytes12, SUM(HeldBytes) AS Held, SUM(CASE WHEN Kind = 'Implausible' THEN HeldBytes ELSE 0 END) AS Impl
           FROM Retention_SiteDay CROSS JOIN st GROUP BY Scenario, SiteId)
SELECT s.Scenario AS Scenario, s.SiteId AS SiteId, COALESCE(NULLIF(n.DisplayName, ''), p.SiteUrl) AS SiteName, p.SiteUrl AS SiteUrl,
       s.NowBytes AS FreedNowBytes, s.Bytes12 AS Freed12Bytes, i.NowBytes AS InForceNowBytes, i.Bytes12 AS InForce12Bytes,
       s.NowBytes - i.NowBytes AS GainNowBytes, s.Bytes12 - i.Bytes12 AS Gain12Bytes, s.Held AS HeldBytes, s.Held - s.Bytes12 - s.Impl AS KeptBytes, rs.Kind AS Kind, ROUND(s.NowBytes / 1073741824.0, 2) AS FreedNowGB, ROUND(s.Bytes12 / 1073741824.0, 2) AS Freed12GB, ROUND(i.NowBytes / 1073741824.0, 2) AS InForceNowGB, ROUND(i.Bytes12 / 1073741824.0, 2) AS InForce12GB, ROUND((s.NowBytes - i.NowBytes) / 1073741824.0, 2) AS GainNowGB, ROUND((s.Bytes12 - i.Bytes12) / 1073741824.0, 2) AS Gain12GB, ROUND(s.Held / 1073741824.0, 2) AS HeldGB, ROUND((s.Held - s.Bytes12 - s.Impl) / 1073741824.0, 2) AS KeptGB
FROM a s JOIN a i ON i.Scenario = 'In force' AND i.SiteId = s.SiteId LEFT JOIN Retention_Site rs ON rs.SiteId = s.SiteId
LEFT JOIN Retention_SitePolicy p ON p.Scenario = 'In force' AND p.SiteId = s.SiteId
LEFT JOIN Spo_Site_Current n ON n.SiteId = s.SiteId COLLATE NOCASE
WHERE s.Scenario <> 'In force';

-- The held storage that is left over time under the policy in force: for each month of the release calendar from the as-of month on, the bytes that are
-- still held at the end of the month (all held bytes minus everything released up to that month, including what is already due). The line to set against the
-- real held bytes of Retention_CounterHistory. Months before the as-of month are not shown.
DROP VIEW IF EXISTS Retention_Projection;
CREATE VIEW Retention_Projection AS
WITH tot AS MATERIALIZED (SELECT COALESCE(SUM(HeldBytes), 0) AS Held FROM Retention_SiteDay WHERE Scenario = 'In force')
SELECT r.ReleaseMonth AS ReleaseMonth, tot.Held - r.CumulativeBytes AS ProjectedHeldBytes, r.CumulativeBytes AS ReleasedSoFarBytes, r.ReleaseMonth || '-01' AS MonthStart, ROUND((tot.Held - r.CumulativeBytes) / 1073741824.0, 2) AS ProjectedHeldGB, ROUND(r.CumulativeBytes / 1073741824.0, 2) AS ReleasedSoFarGB
FROM Retention_Release r CROSS JOIN tot WHERE r.Phase <> 'Past due';

-- By file extension (the extension only; the collector never lands a name): items and bytes, largest first. Items without an extension are '(none)'.
DROP VIEW IF EXISTS Retention_Extension;
CREATE VIEW Retention_Extension AS
SELECT COALESCE(NULLIF(Extension, ''), '(none)') AS Extension, COUNT(*) AS Items, SUM(HeldBytes) AS HeldBytes, SUM(VersionBytes) AS VersionBytes
FROM Retention_ItemBase GROUP BY COALESCE(NULLIF(Extension, ''), '(none)');

-- By age of the item in the library (as-of date minus HeldD). Items with an implausible date are in their own bucket and in no other.
DROP VIEW IF EXISTS Retention_AgeBucket;
CREATE VIEW Retention_AgeBucket AS
WITH st AS MATERIALIZED (SELECT AsOfDate AS A FROM Retention_Setting),
     b AS (SELECT CASE WHEN Implausible = 1 THEN 99 WHEN julianday(st.A) - julianday(HeldD) < 30 THEN 1 WHEN julianday(st.A) - julianday(HeldD) < 90 THEN 2
                       WHEN julianday(st.A) - julianday(HeldD) < 365 THEN 3 WHEN julianday(st.A) - julianday(HeldD) < 730 THEN 4
                       WHEN julianday(st.A) - julianday(HeldD) < 1825 THEN 5 ELSE 6 END AS O, HeldBytes, VersionBytes
           FROM Retention_ItemBase CROSS JOIN st)
SELECT CASE O WHEN 1 THEN 'Under 30 days' WHEN 2 THEN '30 to 89 days' WHEN 3 THEN '90 days to 1 year' WHEN 4 THEN '1 to 2 years' WHEN 5 THEN '2 to 5 years'
              WHEN 6 THEN '5 years and older' ELSE 'Implausible date' END AS AgeBucket,
       O AS SortOrder, COUNT(*) AS Items, SUM(HeldBytes) AS HeldBytes, SUM(VersionBytes) AS VersionBytes
FROM b GROUP BY O;

-- By retention label (the label name the item carries; '(no label)' for the rest).
DROP VIEW IF EXISTS Retention_LabelSummary;
CREATE VIEW Retention_LabelSummary AS
SELECT COALESCE(Label, '(no label)') AS Label, COUNT(*) AS Items, SUM(HeldBytes) AS HeldBytes, SUM(VersionBytes) AS VersionBytes
FROM Retention_ItemBase GROUP BY COALESCE(Label, '(no label)');

-- Items by the ratio of version bytes to the bytes of the current version: No versions (ratio 0), Under 1x, 1x to 5x, 5x to 20x, 20x and above, and
-- Size unknown (the current size was not returned).
DROP VIEW IF EXISTS Retention_VersionBucket;
CREATE VIEW Retention_VersionBucket AS
WITH b AS (SELECT CASE WHEN SizeBytes IS NULL OR SizeBytes <= 0 THEN 6 WHEN VersionBytes = 0 THEN 1 WHEN VersionBytes < SizeBytes THEN 2
                       WHEN VersionBytes < 5 * SizeBytes THEN 3 WHEN VersionBytes < 20 * SizeBytes THEN 4 ELSE 5 END AS O, HeldBytes, VersionBytes
           FROM Retention_ItemBase)
SELECT CASE O WHEN 1 THEN 'No versions' WHEN 2 THEN 'Under 1x' WHEN 3 THEN '1x to 5x' WHEN 4 THEN '5x to 20x' WHEN 5 THEN '20x and above' ELSE 'Size unknown' END AS VersionBucket,
       O AS SortOrder, COUNT(*) AS Items, SUM(HeldBytes) AS HeldBytes, SUM(VersionBytes) AS VersionBytes
FROM b GROUP BY O;

-- The headline numbers of the scan, one row; cheap (the visit table only, no item is read). HeldBytes and Items are what the newest visit of each site found.
--   SitesWithLibrary, SitesWithoutLibrary (visited, no library), SitesGone (deleted or locked), TruncatedSites, HeldBytes, Items, CurrentBytes, VersionBytes,
--   TenantStorageBytes (sum of the usage report, empty without it) and HeldPercentOfTenant.
DROP VIEW IF EXISTS Retention_Counter;
CREATE VIEW Retention_Counter AS
WITH v AS MATERIALIZED (SELECT COALESCE(SUM(CASE WHEN State = 'Active' THEN 1 ELSE 0 END), 0) AS WithLib, COALESCE(SUM(CASE WHEN State = 'NoLibrary' THEN 1 ELSE 0 END), 0) AS NoLib,
                               COALESCE(SUM(CASE WHEN State IN ('Deleted', 'Locked') THEN 1 ELSE 0 END), 0) AS Gone,
                               COALESCE(SUM(CASE WHEN State = 'Active' AND Truncated = 1 THEN 1 ELSE 0 END), 0) AS Trunc,
                               COALESCE(SUM(CASE WHEN State = 'Active' THEN ItemsRead ELSE 0 END), 0) AS Items,
                               COALESCE(SUM(CASE WHEN State = 'Active' THEN HeldBytes ELSE 0 END), 0) AS Held,
                               COALESCE(SUM(CASE WHEN State = 'Active' THEN SizeBytes ELSE 0 END), 0) AS Cur
                        FROM Spo_SitePreservationHoldVisit_Current),
     u AS MATERIALIZED (SELECT SUM(CAST(NULLIF(trim(Storage_Used__Byte_), '') AS INTEGER)) AS Bytes FROM Report_SharePointSiteUsageDetail_Current),
     h AS MATERIALIZED (SELECT EXISTS (SELECT 1 FROM Load WHERE Feed = 'spo-site-preservation-hold' AND Status IN ('Complete', 'Partial')) AS Has)
SELECT CASE WHEN h.Has THEN v.WithLib END AS SitesWithLibrary, CASE WHEN h.Has THEN v.NoLib END AS SitesWithoutLibrary, CASE WHEN h.Has THEN v.Gone END AS SitesGone, CASE WHEN h.Has THEN v.Trunc END AS TruncatedSites,
       CASE WHEN h.Has THEN v.Items END AS Items, CASE WHEN h.Has THEN v.Held END AS HeldBytes,
       CASE WHEN h.Has THEN v.Cur END AS CurrentBytes, CASE WHEN h.Has THEN MAX(v.Held - v.Cur, 0) END AS VersionBytes, u.Bytes AS TenantStorageBytes,
       CASE WHEN h.Has AND u.Bytes > 0 THEN ROUND(100.0 * v.Held / u.Bytes, 1) END AS HeldPercentOfTenant,
       -- added with the columns round: SitesRead = the three site counts added (NULL while the visit feed has no load), HeldGB, CurrentGB, VersionGB, TenantStorageGB, VersionSharePercent (versions as a share of the held bytes)
       CASE WHEN h.Has THEN v.WithLib + v.NoLib + v.Gone END AS SitesRead,
       CASE WHEN h.Has THEN ROUND(v.Held / 1073741824.0, 2) END AS HeldGB, CASE WHEN h.Has THEN ROUND(v.Cur / 1073741824.0, 2) END AS CurrentGB,
       CASE WHEN h.Has THEN ROUND(MAX(v.Held - v.Cur, 0) / 1073741824.0, 2) END AS VersionGB, ROUND(u.Bytes / 1073741824.0, 2) AS TenantStorageGB,
       CASE WHEN h.Has AND v.Held > 0 THEN ROUND(100.0 * MAX(v.Held - v.Cur, 0) / v.Held, 1) END AS VersionSharePercent
FROM v CROSS JOIN u CROSS JOIN h;

-- The held storage per complete (or partial) load of the visit feed, long form like the other reports: LoadId, LoadedUtc, Subject, Metric, Value.
-- A visit load reads the sites that were due, not necessarily all of them: a point is what that load found, not the whole tenant. The line is the real
-- curve to put against Retention_Projection when every load visits every site (budget and cadence permitting).
DROP VIEW IF EXISTS Retention_CounterHistory;
CREATE VIEW Retention_CounterHistory AS
WITH l AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'spo-site-preservation-hold' AND Status IN ('Complete', 'Partial')),
     x AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS Sites, SUM(CASE WHEN State = 'Active' THEN 1 ELSE 0 END) AS WithLib,
                               SUM(CASE WHEN State = 'NoLibrary' THEN 1 ELSE 0 END) AS NoLib,
                               SUM(CASE WHEN State = 'Active' THEN COALESCE(ItemsRead, 0) ELSE 0 END) AS Items, SUM(CASE WHEN State = 'Active' THEN COALESCE(HeldBytes, 0) ELSE 0 END) AS Held
                        FROM Spo_SitePreservationHoldVisit GROUP BY _LoadId)
SELECT l.LoadId AS LoadId, l.EndedUtc AS LoadedUtc, 'Held storage' AS Subject, 'Held bytes' AS Metric, COALESCE(x.Held, 0) AS Value FROM l LEFT JOIN x ON x.LoadId = l.LoadId
UNION ALL SELECT l.LoadId, l.EndedUtc, 'Held storage', 'Items', COALESCE(x.Items, 0) FROM l LEFT JOIN x ON x.LoadId = l.LoadId
UNION ALL SELECT l.LoadId, l.EndedUtc, 'Sites', 'Sites with a library', COALESCE(x.WithLib, 0) FROM l LEFT JOIN x ON x.LoadId = l.LoadId
UNION ALL SELECT l.LoadId, l.EndedUtc, 'Sites', 'Sites without a library', COALESCE(x.NoLib, 0) FROM l LEFT JOIN x ON x.LoadId = l.LoadId;

-- Scan health from the engine's visit ledger (VisitItem) and the newest visit of each site, one row per outcome, every site in exactly one:
--   Failed and Parked (the ledger says so), Not yet visited (never succeeded), then by what the last successful visit found: With library, With library
--   (truncated: the collector stopped at its limit), Without library, Deleted or locked.
DROP VIEW IF EXISTS Retention_ScanHealth;
CREATE VIEW Retention_ScanHealth AS
WITH vi AS MATERIALIZED (SELECT ItemKey, Status, LastSuccessUtc FROM VisitItem WHERE Feed = 'spo-site-preservation-hold' AND Present = 1),
     v AS MATERIALIZED (SELECT _ItemKey AS ItemKey, State, Truncated FROM Spo_SitePreservationHoldVisit_Current),
     c AS (SELECT CASE WHEN vi.Status = 'Failed' THEN 'Failed' WHEN vi.Status = 'Parked' THEN 'Parked' WHEN vi.LastSuccessUtc IS NULL THEN 'Not yet visited'
                       WHEN v.State = 'Active' AND v.Truncated = 1 THEN 'With library (truncated)' WHEN v.State = 'Active' THEN 'With library'
                       WHEN v.State = 'NoLibrary' THEN 'Without library' WHEN v.State IN ('Deleted', 'Locked') THEN 'Deleted or locked' ELSE 'Not yet visited' END AS Outcome
           FROM vi LEFT JOIN v ON v.ItemKey = vi.ItemKey),
     o(Outcome, SortOrder) AS (VALUES ('With library', 1), ('With library (truncated)', 2), ('Without library', 3), ('Deleted or locked', 4), ('Failed', 5), ('Parked', 6), ('Not yet visited', 7))
SELECT o.Outcome AS Outcome, o.SortOrder AS SortOrder, (SELECT COUNT(*) FROM c WHERE c.Outcome = o.Outcome) AS Sites
FROM o;

-- The sites that failed or are parked, with the ledger's error text (the engine's message; it can name the site).
DROP VIEW IF EXISTS Retention_ScanFailure;
CREATE VIEW Retention_ScanFailure AS
SELECT ItemKey AS SiteUrl, Status AS Status, Attempts AS Attempts, LastAttemptUtc AS LastAttemptUtc, Error AS Error
FROM VisitItem WHERE Feed = 'spo-site-preservation-hold' AND Present = 1 AND Status IN ('Failed', 'Parked');

-- The findings Retention_Action can make, one row per rule: whether it is on and its priority (1 high, 2 medium, 3 low).
-- A row in setup-tables\RetentionRule.csv (Rule, Enabled, Priority; rule name case ignored) changes the default: Enabled 0, no, false or off switches the
-- rule off; Priority 1, 2 or 3 replaces the default. No row = the default. The last row of the file wins when a rule is listed twice.
DROP VIEW IF EXISTS Retention_ActionRule;
CREATE VIEW Retention_ActionRule AS
WITH d(Rule, DefaultPriority, Meaning) AS (VALUES
        ('held-exceeds-live', 2, 'A site holds more preserved content than live content (needs the site usage report)'),
        ('never-released',     2, 'Held content that no retention row matches: it is never released'),
        ('scenario-frees',     3, 'A what-if scenario would free much more than the policy in force, now'),
        ('version-heavy',      3, 'Versions are most of the held bytes of a site')),
     v AS MATERIALIZED (SELECT lower(trim(Rule)) AS K,
                               CASE WHEN lower(trim(COALESCE(Enabled, ''))) IN ('0', 'no', 'false', 'off') THEN 0 ELSE 1 END AS En,
                               CASE WHEN trim(Priority) IN ('1', '2', '3') THEN CAST(trim(Priority) AS INTEGER) END AS Pr, lower(trim(COALESCE(Enabled, ''))) AS Raw, MAX(rowid) AS Last
                        FROM Setup_RetentionRule WHERE Rule IS NOT NULL AND trim(Rule) <> '' GROUP BY lower(trim(Rule)))
SELECT d.Rule AS Rule, COALESCE(v.En, 1) AS Enabled, COALESCE(v.Pr, d.DefaultPriority) AS Priority, d.DefaultPriority AS DefaultPriority,
       CASE WHEN v.K IS NULL THEN 'Default' ELSE 'Setup table' END AS Source, d.Meaning AS Meaning,
       CASE WHEN COALESCE(v.En, 1) = 0 THEN 'Off' WHEN v.Raw = 'observe' THEN 'Observe' WHEN v.Raw IN ('1', 'yes', 'true', 'on') THEN 'On' WHEN d.Rule IN () THEN 'Observe' ELSE 'On' END AS Mode      -- On, Observe or Off. Rules that start in observe when the setup table has no row: list them in IN ()
FROM d LEFT JOIN v ON v.K = d.Rule;

-- The findings, in the shape every report's action view has: Pack, Rule, Priority (1 high, 2 medium, 3 low), ObjectType, ObjectKey, ObjectName, Detail, WhatToDo.
-- held-exceeds-live  a site that holds at least ActionMinHeldGb and more preserved than live content (ObjectType Site, key = site address)
-- never-released     a site with at least ActionMinHeldGb that no retention row matches (Site)
-- version-heavy      a site with at least ActionMinHeldGb whose versions are VersionSharePercent or more of the held bytes (Site)
-- scenario-frees     a scenario that frees at least WhatIfFreeNowGb more than the policy in force, now (ObjectType Scenario, key = its name)
DROP VIEW IF EXISTS Retention_ActionAll;
CREATE VIEW Retention_ActionAll AS
WITH cfg AS MATERIALIZED (SELECT ActionMinHeldGb * 1073741824.0 AS MinHeld, WhatIfFreeNowGb * 1073741824.0 AS FreeNow, VersionSharePercent AS VerPct FROM Retention_Setting),
     rl AS MATERIALIZED (SELECT Rule, Priority FROM Retention_ActionRule WHERE Enabled = 1 AND Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'retention' AND State = 'Not collected')),
     -- evidence: the property bag (the classification a Classification row matches on) and the site usage report (the live size). Old or missing evidence never makes a finding certain.
     pb AS MATERIALIZED (SELECT COALESCE((SELECT State FROM Retention_EvidenceState WHERE Feed = 'spo-site-propertybag'), 'Not collected') AS S, (SELECT Text FROM Retention_EvidenceState WHERE Feed = 'spo-site-propertybag') AS T,
                                (SELECT COUNT(*) FROM Retention_PolicyRule WHERE Valid = 1 AND Scope = 'Classification') AS ClassRows),
     us AS MATERIALIZED (SELECT COALESCE((SELECT State FROM Retention_EvidenceState WHERE Feed = 'graph-report-sharepoint-site-usage'), 'Not collected') AS S, (SELECT Text FROM Retention_EvidenceState WHERE Feed = 'graph-report-sharepoint-site-usage') AS T),
     s AS MATERIALIZED (SELECT * FROM Retention_Site)
SELECT 'retention' AS Pack, 'held-exceeds-live' AS Rule, rl.Priority AS Priority, 'Site' AS ObjectType, s.SiteUrl AS ObjectKey, s.SiteName AS ObjectName,
       printf('%.1f', s.HeldBytes / 1073741824.0) || ' GB held against ' || printf('%.1f', s.LiveBytes / 1073741824.0) || ' GB of live content' || CASE WHEN us.S = 'Current' THEN '' ELSE '; ' || COALESCE(us.T, 'site usage report not collected') || ': the live size may have changed since' END AS Detail,
       CASE WHEN us.S = 'Current' THEN '' ELSE 'Check first: the live size comes from an old usage report. ' END || 'Ask the owner to leave it: the held content is released by the retention policy, not by clean-up. Read the release calendar and the what-if projection to see when it goes and what a different period would free.' AS WhatToDo
FROM s CROSS JOIN cfg CROSS JOIN us JOIN rl ON rl.Rule = 'held-exceeds-live' WHERE s.LiveBytes IS NOT NULL AND s.HeldBytes > s.LiveBytes AND s.HeldBytes >= cfg.MinHeld
UNION ALL
SELECT 'retention', 'never-released', rl.Priority, 'Site', s.SiteUrl, s.SiteName,
       printf('%.1f', s.NoPolicyBytes / 1073741824.0) || ' GB held that no retention row matches: never released' || CASE WHEN pb.ClassRows > 0 AND pb.S <> 'Current' THEN '; a Classification row exists and the site property bag is ' || COALESCE(pb.T, 'site property bag not collected') || ', so the site may match it' ELSE '' END,
       CASE WHEN pb.ClassRows > 0 AND pb.S <> 'Current' THEN 'Check first: the classification of the site is not known from current data. ' ELSE '' END || 'Add a RetentionPolicy row (scope All, SiteUrl, Classification or Label) that describes the retention in force for this site, or confirm that it is kept for good.'
FROM s CROSS JOIN cfg CROSS JOIN pb JOIN rl ON rl.Rule = 'never-released' WHERE s.NoPolicyBytes >= cfg.MinHeld
UNION ALL
SELECT 'retention', 'version-heavy', rl.Priority, 'Site', s.SiteUrl, s.SiteName,
       s.VersionSharePercent || ' percent of ' || printf('%.1f', s.HeldBytes / 1073741824.0) || ' GB held is versions',
       'Versions are kept with the file until it is released. A version limit on the source libraries would stop the growth; the version ratios per site show where it is largest.'
FROM s CROSS JOIN cfg JOIN rl ON rl.Rule = 'version-heavy' WHERE s.HeldBytes >= cfg.MinHeld AND s.VersionSharePercent >= cfg.VerPct
UNION ALL
SELECT 'retention', 'scenario-frees', rl.Priority, 'Scenario', w.Scenario, w.Scenario,
       'Frees ' || printf('%.1f', w.GainNowBytes / 1073741824.0) || ' GB more than the policy in force now and ' || printf('%.1f', w.Gain12Bytes / 1073741824.0) || ' GB more within 12 months',
       'Read the what-if projection for the scenario and see the sites that gain most before deciding to change the retention period.'
FROM Retention_WhatIfTotal w CROSS JOIN cfg JOIN rl ON rl.Rule = 'scenario-frees' WHERE w.Scenario <> 'In force' AND w.GainNowBytes >= cfg.FreeNow AND w.GainNowBytes > 0;

-- ===== The open list and the findings loop (docs\reports.md, "The findings loop") =====
-- Retention_Action is the contract view: the findings that need doing now. Retention_ActionAll (above) is every finding of the rules that are evaluated, a rule in observe mode
-- included (Mode 'Observe' in Retention_ActionRule: the value observe in the Enabled column of Setup_RetentionRule). This view leaves the observed rules out; the engine reads
-- Retention_ActionAll for the history of findings, Mgg_FindingState. The eight columns are the contract's and do not change.
DROP VIEW IF EXISTS Retention_Action;
CREATE VIEW Retention_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo, rt.Meaning AS RuleTitle
FROM Retention_ActionAll AS a
LEFT JOIN Retention_ActionRule AS rt ON rt.Rule = a.Rule
WHERE COALESCE(rt.Mode, '') <> 'Observe'
  -- an active exception (Setup_Exception) accepts the finding: not one to do, as in the engine's open list (Mgg_Action); it stays in <Prefix>_ActionAll and in the exception lists (round 16, ask 49)
  AND NOT EXISTS (SELECT 1 FROM Mgg_ExceptionActive AS e WHERE e.Pack = a.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = a.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = a.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND a.ObjectName LIKE e.LikePattern ESCAPE '\')));

-- ===== Status, verdict and pack status (the trio every pack carries: docs\reports.md, "Status and verdict views") =====

-- One row: how current the data behind the retention pack is and whether the customer setup it reads is filled, in the shape of Licence_PackStatus (money). From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness: the time that counts for "data as of" is the END of the newest complete load (Feed_DataFreshness.LastCompleteEndedUtc).
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc, FeedCount, FeedsNotFresh, FeedsNeverCompleted, DataAsOfSentence   as in Licence_PackStatus (a feed that never completed is counted, named, and never read as fresh)
--   Currencies, MoneyNote, PriceRowsNoCurrency, PriceRowsNote   the currencies of the usable prices and the sentence a page says; NULL currencies and a sentence saying that no money is shown while no usable price exists
--   SetupCount, SetupFilled, HasSetup, SetupNote   the customer setup tables this pack reads that the customer is expected to fill: how many, how many hold a row, 1 when at least one does, and the sentence ('Not set up: ...' names the empty ones; 'No customer setup is needed for this pack.' without any)
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS Retention_PackStatus;
CREATE VIEW Retention_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'retention' AND p.Feed IS NOT NULL),
     a AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN State <> 'Fresh' THEN 1 ELSE 0 END), 0) AS K, MIN(E) AS O, MAX(E) AS W, COUNT(E) AS Done, COALESCE(SUM(CASE WHEN E IS NULL AND C = 'partial' THEN 1 ELSE 0 END), 0) AS Part FROM f),
     o AS MATERIALIZED (SELECT MIN(Feed) AS Feed FROM f WHERE E = (SELECT O FROM a)),
     nv AS MATERIALIZED (SELECT group_concat(Feed, ', ' ORDER BY Feed) AS Names FROM (SELECT Feed FROM f WHERE E IS NULL AND C <> 'partial' ORDER BY Feed LIMIT 3)),
     cu AS MATERIALIZED (SELECT CASE WHEN StoragePricePerGbYear IS NOT NULL AND NULLIF(trim(StoragePriceCurrency), '') IS NOT NULL THEN StoragePriceCurrency END AS Cur, StoragePriceRowsNoCurrency AS N, StoragePriceNote AS Note FROM Retention_Setting),
     st AS MATERIALIZED (SELECT 'RetentionPolicy' AS Name, (SELECT COUNT(*) FROM Setup_RetentionPolicy WHERE NULLIF(trim(Scope), '') IS NOT NULL) > 0 AS Filled
                         UNION ALL SELECT 'RetentionScenario' AS Name, (SELECT COUNT(*) FROM Setup_RetentionScenario WHERE NULLIF(trim(Scenario), '') IS NOT NULL) > 0 AS Filled),
     su AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(Filled), 0) AS F, group_concat(CASE WHEN Filled = 0 THEN Name END, ', ' ORDER BY Name) AS Empty, group_concat(CASE WHEN Filled = 1 THEN Name END, ', ' ORDER BY Name) AS Done FROM st)
SELECT a.O AS OldestCompleteUtc, o.Feed AS OldestFeed, a.W AS NewestCompleteUtc, a.N AS FeedCount, a.K AS FeedsNotFresh, a.N - a.Done - a.Part AS FeedsNeverCompleted,
       CASE WHEN a.N = 0 THEN 'No source is registered for this pack, so nothing has been collected.'
            WHEN a.Done = 0 AND a.Part > 0 THEN 'Nothing has been collected completely yet: ' || a.Part || CASE WHEN a.Part = 1 THEN ' source has' ELSE ' sources have' END || ' been loaded in part only' || CASE WHEN a.N > a.Part THEN ', ' || (a.N - a.Part) || ' never loaded' ELSE '' END || '.'
            WHEN a.Done = 0 THEN 'Nothing has been collected yet: ' || CASE WHEN a.N = 1 THEN 'the only source has' ELSE 'none of the ' || a.N || ' sources has' END || ' completed a load.'
            ELSE CASE WHEN a.N - a.Done - a.Part > 0 THEN (a.N - a.Done - a.Part) || CASE WHEN a.N - a.Done - a.Part = 1 THEN ' source' ELSE ' sources' END || ' never loaded: ' || nv.Names || CASE WHEN a.N - a.Done - a.Part > 3 THEN ' and ' || (a.N - a.Done - a.Part - 3) || ' more' ELSE '' END || '. ' ELSE '' END || CASE WHEN a.Part > 0 THEN a.Part || CASE WHEN a.Part = 1 THEN ' source' ELSE ' sources' END || ' loaded in part only. ' ELSE '' END || CASE WHEN a.N > a.Done THEN 'Oldest loaded source: ' ELSE 'Oldest source: ' END || o.Feed || ', ' || substr(replace(a.O, 'T', ' '), 1, 16) || ' UTC. '
                 || CASE WHEN a.K = 0 THEN CASE WHEN a.N = 1 THEN 'The only source is fresh.' ELSE 'All ' || a.N || ' sources are fresh.' END
                         ELSE a.K || ' of ' || a.N || CASE WHEN a.N = 1 THEN ' source' ELSE ' sources' END || CASE WHEN a.K = 1 THEN ' is' ELSE ' are' END || ' not fresh.' END END AS DataAsOfSentence,
       cu.Cur AS Currencies,
       CASE WHEN cu.Cur IS NULL THEN 'No storage price is set (the setting StoragePricePerGbYear with a currency), so no money is shown'
            ELSE 'Money in ' || cu.Cur || ' at the storage price of the setting' END
       || CASE WHEN cu.N > 0 THEN '. ' || cu.Note ELSE '' END AS MoneyNote,
       cu.N AS PriceRowsNoCurrency,
       COALESCE(cu.Note, '') AS PriceRowsNote, (SELECT COUNT(*) FROM Retention_PolicyRule WHERE Scope = 'Classification' AND Valid = 1) AS ClassificationRows,
       su.N AS SetupCount, su.F AS SetupFilled, CASE WHEN su.F > 0 THEN 1 ELSE 0 END AS HasSetup,
       CASE WHEN su.N = 0 THEN 'No customer setup is needed for this pack.'
            WHEN su.F = 0 THEN 'Not set up: ' || su.Empty || '.'
            WHEN su.F = su.N THEN 'Set up: ' || su.Done || '.'
            ELSE 'Set up: ' || su.Done || '. Not set up: ' || su.Empty || '.' END AS SetupNote,
       a.Part AS FeedsPartial
FROM a CROSS JOIN o CROSS JOIN nv CROSS JOIN cu CROSS JOIN su;
-- One row per topic of the retention pack in the house shape of Licence_Status: Pack, Topic, Title, Sentence (ready to show), State ('good', 'warn', 'crit' or 'neutral'), Figure (the number the sentence is about; NULL when none), Unit, Ord, Note.
-- Every topic tests the feed or feeds ITS figure comes from, in this order: collected? then set up? then judge. A topic that cannot be judged (not collected, not set up, not comparable yet) is 'neutral' with Figure and Unit both NULL and the reason in the Sentence: never 0, never 'good'.
-- A topic that is only partly collected may keep its Figure when its Sentence says what the figure covers and what is missing; its Note is then 'partial' and its State is never 'good'. Unit is NULL whenever Figure is NULL.
-- Topics, in Ord order: overview, held, actions, coverage, versions, policy, what-if, data-age, setup.
-- Counts come from the kept counter and action views of the pack; the data age and the setup sentence from Retention_PackStatus (read once). Whole-tenant figures; no filter context exists in a view.
-- A signal is a thing to look at, not proof; no topic names the person who did something.
DROP VIEW IF EXISTS Retention_Status;
CREATE VIEW Retention_Status AS
WITH c AS MATERIALIZED (SELECT * FROM Retention_Counter),
     ac AS MATERIALIZED (SELECT COUNT(*) AS AcN, COALESCE(SUM(CASE WHEN Priority = 1 THEN 1 ELSE 0 END), 0) AS AcP FROM Retention_Action),
     ps AS MATERIALIZED (SELECT FeedCount AS PsN, FeedsNotFresh AS PsK, OldestCompleteUtc AS PsO, FeedsNeverCompleted AS PsV, SetupCount AS PsSc, SetupFilled AS PsSf, SetupNote AS PsSn FROM Retention_PackStatus),
     cl AS MATERIALIZED (SELECT ',' || COALESCE(group_concat(Tables, ','), '') || ',' AS L FROM (SELECT p.Tables AS Tables FROM Mgg_PackFreshness p JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'retention' AND p.Feed IS NOT NULL AND ff.LastCompleteEndedUtc IS NOT NULL)),
     fl AS MATERIALIZED (SELECT (instr(L, ',spo_sitepreservationhold,') > 0 OR instr(L, ',spo_sitepreservationholdvisit,') > 0) AS HasHold, (instr(L, ',report_sharepointsiteusagedetail,') > 0) AS HasUsage FROM cl),
     po AS MATERIALIZED (SELECT COUNT(*) AS PolN FROM Setup_RetentionPolicy WHERE NULLIF(trim(Scope), '') IS NOT NULL),
     wi AS MATERIALIZED (SELECT COUNT(*) AS WiN, MAX(GainNowBytes) AS WiMax FROM Retention_WhatIfTotal WHERE SortOrder > 0),
     pr AS MATERIALIZED (SELECT COUNT(*) AS PrN, COALESCE(SUM(Matched), 0) AS PrM FROM Retention_PolicyReach),
     lb AS MATERIALIZED (SELECT COUNT(*) AS N, MAX(LoadId) AS Mx FROM "Load" WHERE Feed = 'spo-site-preservation-hold' AND Status IN ('Complete', 'Partial')),
     ch AS MATERIALIZED (SELECT CASE WHEN lb.N >= 2 AND l.IsBaseline = 0 THEN 1 ELSE 0 END AS CmH, (SELECT COALESCE(SUM("Change" IN ('Grew', 'Shrank')), 0) FROM Retention_Change) AS ChN, (SELECT COALESCE(SUM(Comparable = 0), 0) FROM Retention_Change) AS ChT FROM lb LEFT JOIN "Load" l ON l.LoadId = lb.Mx),
     x AS MATERIALIZED (SELECT * FROM c CROSS JOIN ac CROSS JOIN ps CROSS JOIN fl CROSS JOIN po CROSS JOIN wi CROSS JOIN pr CROSS JOIN ch),
     o AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11))
SELECT 'retention' AS Pack,
       CASE o.column1
         WHEN 1 THEN 'overview'
         WHEN 2 THEN 'held'
         WHEN 3 THEN 'actions'
         WHEN 4 THEN 'coverage'
         WHEN 5 THEN 'versions'
         WHEN 6 THEN 'policy'
         WHEN 7 THEN 'what-if'
         WHEN 8 THEN 'data-age'
         WHEN 9 THEN 'setup'
          WHEN 10 THEN 'policy-reach'
          WHEN 11 THEN 'changes'
       END AS Topic,
       CASE o.column1
         WHEN 1 THEN 'Sites'
         WHEN 2 THEN 'Held content'
         WHEN 3 THEN 'Open findings'
         WHEN 4 THEN 'Sites read'
         WHEN 5 THEN 'Versions'
         WHEN 6 THEN 'Retention policy'
         WHEN 7 THEN 'What-if scenarios'
         WHEN 8 THEN 'Data age'
         WHEN 9 THEN 'Customer setup'
          WHEN 10 THEN 'Policy reach'
          WHEN 11 THEN 'Changes'
       END AS Title,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasHold THEN printf('%,d', SitesWithLibrary + SitesWithoutLibrary + SitesGone) || CASE WHEN SitesWithLibrary + SitesWithoutLibrary + SitesGone = 1 THEN ' site' ELSE ' sites' END || ' read: ' || printf('%,d', SitesWithLibrary) || ' with a preservation hold library, ' || printf('%,d', SitesWithoutLibrary) || ' without, ' || printf('%,d', SitesGone) || ' no longer answering' ELSE 'Sites read not collected (the preservation hold library is not collected)' END
         WHEN 2 THEN CASE WHEN HasHold THEN printf('%,d', Items) || CASE WHEN Items = 1 THEN ' item' ELSE ' items' END || ' held in ' || printf('%,d', SitesWithLibrary) || CASE WHEN SitesWithLibrary = 1 THEN ' site' ELSE ' sites' END || '; ' || printf('%.1f', HeldBytes / 1073741824.0) || ' GB held' ELSE 'Held content not collected' END
         WHEN 3 THEN CASE WHEN HasHold THEN printf('%,d', AcN) || CASE WHEN AcN = 1 THEN ' open finding' ELSE ' open findings' END || ', ' || printf('%,d', AcP) || ' priority 1' ELSE 'Open findings not collected (the preservation hold library is not collected)' END
         WHEN 4 THEN CASE WHEN HasHold THEN printf('%,d', SitesWithLibrary) || ' sites read, ' || printf('%,d', SitesWithoutLibrary) || ' without a library, ' || printf('%,d', SitesGone) || ' no longer answering, ' || printf('%,d', TruncatedSites) || ' read only in part' ELSE 'Sites read not collected (the preservation hold library is not collected)' END
         WHEN 5 THEN CASE WHEN HasHold THEN CASE WHEN HeldBytes > 0 THEN 'Versions are ' || printf('%.1f', 100.0 * VersionBytes / HeldBytes) || '% of the held bytes' ELSE 'No held bytes' END ELSE 'Versions not collected (the preservation hold library is not collected)' END
         WHEN 6 THEN CASE WHEN HasHold AND PolN > 0 THEN printf('%,d', PolN) || CASE WHEN PolN = 1 THEN ' retention policy row is' ELSE ' retention policy rows are' END || ' set up' ELSE CASE WHEN NOT HasHold THEN 'Retention policy not collected (the preservation hold library is not collected)' ELSE 'Retention policy not set up: release dates cannot be said (setup table RetentionPolicy)' END END
         WHEN 7 THEN CASE WHEN HasHold AND WiN > 0 THEN 'The largest gain now is ' || printf('%.1f', COALESCE(WiMax, 0) / 1073741824.0) || ' GB more freed than the policy in force' ELSE CASE WHEN NOT HasHold THEN 'What-if scenarios not collected (the preservation hold library is not collected)' ELSE 'What-if scenarios not set up (setup table RetentionScenario)' END END
         WHEN 8 THEN CASE WHEN PsN = 0 THEN 'No source is registered' WHEN PsO IS NULL THEN 'Nothing has been collected yet' WHEN PsK = 0 THEN CASE WHEN PsN = 1 THEN 'The only source is fresh' ELSE 'All ' || PsN || ' sources fresh' END ELSE PsK || ' of ' || PsN || CASE WHEN PsN = 1 THEN ' source' ELSE ' sources' END || ' not fresh' || CASE WHEN PsV > 0 THEN '; ' || PsV || ' never loaded' ELSE '' END END
         WHEN 9 THEN PsSn
          WHEN 10 THEN CASE WHEN NOT HasHold THEN 'Policy reach not collected (the preservation hold library is not collected)' WHEN PolN = 0 AND WiN = 0 THEN 'Policy reach not set up (setup table RetentionPolicy)' ELSE printf('%,d', PrM) || ' of ' || printf('%,d', PrN) || CASE WHEN PrN = 1 THEN ' site' ELSE ' sites' END || ' with a library are matched by a policy row of their own (a label rule covers items, not sites, and is not counted here)' END
          WHEN 11 THEN CASE WHEN NOT HasHold THEN 'Changes not collected (the preservation hold library is not collected)' WHEN CmH = 0 THEN 'Changes cannot be compared yet: they need two loads of the preservation hold library, and the newest must not be a full reload' ELSE printf('%,d', ChN) || CASE WHEN ChN = 1 THEN ' site' ELSE ' sites' END || ' with a change in held bytes since the previous read of the site' || CASE WHEN ChT > 0 THEN '; ' || printf('%,d', ChT) || CASE WHEN ChT = 1 THEN ' site' ELSE ' sites' END || ' read only in part, so not compared' ELSE '' END END
       END AS Sentence,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasHold THEN 'neutral' ELSE 'neutral' END
         WHEN 2 THEN CASE WHEN HasHold THEN 'neutral' ELSE 'neutral' END
         WHEN 3 THEN CASE WHEN HasHold THEN CASE WHEN AcP > 0 THEN 'crit' WHEN AcN > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 4 THEN CASE WHEN HasHold THEN CASE WHEN TruncatedSites + SitesGone > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 5 THEN CASE WHEN HasHold THEN 'neutral' ELSE 'neutral' END
         WHEN 6 THEN CASE WHEN HasHold AND PolN > 0 THEN 'neutral' ELSE 'neutral' END
         WHEN 7 THEN CASE WHEN HasHold AND WiN > 0 THEN 'neutral' ELSE 'neutral' END
         WHEN 8 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN 'neutral' WHEN PsK > 0 OR PsV > 0 THEN 'warn' ELSE 'good' END
         WHEN 9 THEN 'neutral'
          WHEN 10 THEN 'neutral'
          WHEN 11 THEN 'neutral'
       END AS State,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasHold THEN SitesWithLibrary + SitesWithoutLibrary + SitesGone END
         WHEN 2 THEN CASE WHEN HasHold THEN Items END
         WHEN 3 THEN CASE WHEN HasHold THEN AcN END
         WHEN 4 THEN CASE WHEN HasHold THEN TruncatedSites + SitesGone END
         WHEN 5 THEN CASE WHEN HasHold THEN VersionSharePercent END
         WHEN 6 THEN CASE WHEN HasHold AND PolN > 0 THEN PolN END
         WHEN 7 THEN CASE WHEN HasHold AND WiN > 0 THEN WiN END
         WHEN 8 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END
         WHEN 9 THEN CASE WHEN PsSf = 0 THEN NULL ELSE PsSf END
          WHEN 10 THEN CASE WHEN HasHold AND (PolN > 0 OR WiN > 0) THEN PrM END
          WHEN 11 THEN CASE WHEN HasHold AND CmH > 0 THEN ChN END
       END AS Figure,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasHold THEN CASE WHEN (SitesWithLibrary + SitesWithoutLibrary + SitesGone) IS NOT NULL THEN 'sites' END END
         WHEN 2 THEN CASE WHEN HasHold THEN CASE WHEN (Items) IS NOT NULL THEN 'items' END END
         WHEN 3 THEN CASE WHEN HasHold THEN CASE WHEN (AcN) IS NOT NULL THEN 'findings' END END
         WHEN 4 THEN CASE WHEN HasHold THEN CASE WHEN (TruncatedSites + SitesGone) IS NOT NULL THEN 'sites' END END
         WHEN 5 THEN CASE WHEN HasHold THEN CASE WHEN (VersionSharePercent) IS NOT NULL THEN 'percent' END END
         WHEN 6 THEN CASE WHEN HasHold AND PolN > 0 THEN CASE WHEN (PolN) IS NOT NULL THEN 'policy rows' END END
         WHEN 7 THEN CASE WHEN HasHold AND WiN > 0 THEN CASE WHEN (WiN) IS NOT NULL THEN 'scenarios' END END
         WHEN 8 THEN CASE WHEN (CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END) IS NOT NULL THEN 'sources' END
         WHEN 9 THEN CASE WHEN (CASE WHEN PsSf = 0 THEN NULL ELSE PsSf END) IS NOT NULL THEN 'setup tables' END
          WHEN 10 THEN CASE WHEN HasHold AND (PolN > 0 OR WiN > 0) THEN 'sites' END
          WHEN 11 THEN CASE WHEN HasHold AND CmH > 0 THEN 'sites' END
       END AS Unit,
       o.column1 AS Ord,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasHold THEN NULL END
         WHEN 2 THEN CASE WHEN HasHold THEN NULL END
         WHEN 3 THEN CASE WHEN HasHold THEN 'Signals, not proof.' END
         WHEN 4 THEN CASE WHEN HasHold THEN NULL END
         WHEN 5 THEN CASE WHEN HasHold THEN NULL END
         WHEN 6 THEN CASE WHEN HasHold AND PolN > 0 THEN NULL END
         WHEN 7 THEN CASE WHEN HasHold AND WiN > 0 THEN NULL END
         WHEN 8 THEN NULL
         WHEN 9 THEN NULL
          WHEN 10 THEN CASE WHEN HasHold AND (PolN > 0 OR WiN > 0) THEN 'partial' END
          WHEN 11 THEN CASE WHEN HasHold AND CmH > 0 AND ChT > 0 THEN 'partial' END
       END AS Note
FROM x CROSS JOIN o;
-- The one-sentence verdict of the retention pack: the first-look row. It names the most urgent topic of Retention_Status with its figure (crit first, in the order actions; then warn, in the order actions, coverage, data-age); among topics of equal State the open findings (actions) come first; with neither, 'Nothing needs attention first.' (good);
-- when no topic could be judged (nothing collected) it says so (neutral). A topic that rests on data that is not collected or not set up is counted in a closing sentence, never read as fine.
-- Columns: Pack, Verdict ('first-look'), Sentence, State, Ord, Topic (the status topic it comes from), Figure, Unit. Always exactly one row.
DROP VIEW IF EXISTS Retention_Verdict;
CREATE VIEW Retention_Verdict AS
WITH s AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit,
                               CASE WHEN State = 'crit' AND Topic = 'actions' THEN 1 WHEN State = 'crit' THEN 50 WHEN State = 'warn' AND Topic = 'actions' THEN 101 WHEN State = 'warn' AND Topic = 'coverage' THEN 102 WHEN State = 'warn' AND Topic = 'data-age' THEN 103 WHEN State = 'warn' THEN 150 END AS Rk,
                               CASE WHEN Topic <> 'setup' AND (Sentence LIKE '%not collected%' OR Sentence LIKE '%not set up%') THEN 1 ELSE 0 END AS Nc
                        FROM Retention_Status),
     b AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit FROM s WHERE Rk IS NOT NULL ORDER BY Rk LIMIT 1),
     k AS MATERIALIZED (SELECT COALESCE(SUM(Nc), 0) AS Nc, COALESCE(SUM(CASE WHEN State = 'good' THEN 1 ELSE 0 END), 0) AS G FROM s)
SELECT 'retention' AS Pack, 'first-look' AS Verdict,
       CASE WHEN b.Topic IS NOT NULL THEN CASE b.State WHEN 'crit' THEN 'Most urgent: ' ELSE 'Next to look at: ' END || b.Sentence 
            WHEN k.G > 0 THEN 'Nothing needs attention first.'
            ELSE 'Nothing can be judged yet.' END
       || CASE WHEN k.Nc > 0 THEN ' ' || k.Nc || CASE WHEN k.Nc = 1 THEN ' topic rests' ELSE ' topics rest' END || ' on data that is not collected or not set up.' ELSE '' END AS Sentence,
       CASE WHEN b.Topic IS NOT NULL THEN b.State WHEN k.G > 0 THEN 'good' ELSE 'neutral' END AS State, 1 AS Ord,
       b.Topic AS Topic, b.Figure AS Figure, b.Unit AS Unit
FROM k LEFT JOIN b ON 1;

-- Which policy covers which site, under the policy in force: one row per visited site that has a library. Matched 1 = a policy row of its own (a site address, a classification or the all-sites row) applies;
-- 0 = none does (a label rule covers items, not sites, so it is not counted here). MatchScope, MatchScopeName and MatchKey say which row decided; HeldBytes, HeldGB and Items what the site holds.
-- This is policy reach, not scan coverage (Retention_Status topic 'coverage' stays scan coverage).
DROP VIEW IF EXISTS Retention_PolicyReach;
CREATE VIEW Retention_PolicyReach AS
SELECT s.SiteId AS SiteId, s.SiteUrl AS SiteUrl, s.SiteName AS SiteName, s.Kind AS Kind, p.Matched AS Matched, CASE p.Matched WHEN 1 THEN 'Yes' ELSE 'No' END AS MatchedLabel,
       p.MatchScope AS MatchScope, p.MatchScopeName AS MatchScopeName, p.MatchKey AS MatchKey, p.RetainDays AS RetainDays, p.Permanent AS Permanent, p.StartFrom AS StartFrom,
       s.HeldBytes AS HeldBytes, ROUND(s.HeldBytes / 1073741824.0, 2) AS HeldGB, s.Items AS Items
FROM Retention_SitePolicy p JOIN Retention_Site s ON s.SiteId = p.SiteId
WHERE p.Scenario = 'In force';

-- Held space per policy scope (one row per scope that decides for at least one site, and one row for the sites no policy row reaches).
DROP VIEW IF EXISTS Retention_ScopeHeld;
CREATE VIEW Retention_ScopeHeld AS
SELECT MatchScopeName AS ScopeName, COUNT(*) AS Sites, SUM(Items) AS Items, SUM(HeldBytes) AS HeldBytes, ROUND(SUM(HeldBytes) / 1073741824.0, 2) AS HeldGB
FROM Retention_PolicyReach GROUP BY MatchScopeName;

-- The named what-if scenarios only: one row per scenario of Setup_RetentionScenario. The policy in force is never a row of it (it is not a choice). A scenario appears here
-- whether or not it releases anything in any month, so a picker built on it misses none.
DROP VIEW IF EXISTS Retention_NamedScenario;
CREATE VIEW Retention_NamedScenario AS
SELECT Scenario, Rules, IgnoredRows FROM Retention_Scenario WHERE Scenario <> 'In force';

-- What changed on held content between two stored loads of the visit feed: one row per site that a complete (or partial) load found with a library and an earlier load found too.
-- The visit feed reads the sites that were due, so the comparison is per site: the site's newest visit against its previous one (LoadedUtc, PreviousLoadedUtc are the ends of those two loads).
--   Change  Grew, Shrank or Unchanged (held bytes); Comparable 1 when neither visit stopped at its limit (a truncated visit is a lower bound, so a difference is not told then; Change says Not comparable).
--   No rows when the newest load of a site is a full reload (a baseline: IsBaseline = 1) or when there is only one load: the same rule as the change lists of the other packs, so a page never reads "no change" where the answer is "cannot be compared".
--   No person and no file name appears: only sites, counts and bytes.
DROP VIEW IF EXISTS Retention_Change;
CREATE VIEW Retention_Change AS
WITH l AS MATERIALIZED (SELECT LoadId, EndedUtc, IsBaseline FROM Load WHERE Feed = 'spo-site-preservation-hold' AND Status IN ('Complete', 'Partial')),
     v AS MATERIALIZED (SELECT x._LoadId AS LoadId, x.SiteId AS SiteId, x.SiteUrl AS SiteUrl, COALESCE(x.HeldBytes, 0) AS HeldBytes, COALESCE(x.ItemsRead, 0) AS Items, COALESCE(x.Truncated, 0) AS Truncated,
                               ROW_NUMBER() OVER (PARTITION BY x.SiteId ORDER BY x._LoadId DESC) AS Rn
                        FROM Spo_SitePreservationHoldVisit x JOIN l ON l.LoadId = x._LoadId WHERE x.State = 'Active' AND x.SiteId IS NOT NULL)
SELECT n.SiteId AS SiteId, n.SiteUrl AS SiteUrl, ln.EndedUtc AS LoadedUtc, lp.EndedUtc AS PreviousLoadedUtc,
       p.HeldBytes AS OldHeldBytes, n.HeldBytes AS NewHeldBytes, n.HeldBytes - p.HeldBytes AS DeltaBytes, p.Items AS OldItems, n.Items AS NewItems, n.Items - p.Items AS DeltaItems,
       CASE WHEN n.Truncated = 1 OR p.Truncated = 1 THEN 'Not comparable' WHEN n.HeldBytes > p.HeldBytes THEN 'Grew' WHEN n.HeldBytes < p.HeldBytes THEN 'Shrank' ELSE 'Unchanged' END AS Change,
       CASE WHEN n.Truncated = 1 OR p.Truncated = 1 THEN 0 ELSE 1 END AS Comparable,
       ROUND((n.HeldBytes - p.HeldBytes) / 1073741824.0, 2) AS DeltaGB
FROM v n JOIN v p ON p.SiteId = n.SiteId AND p.Rn = 2 JOIN l ln ON ln.LoadId = n.LoadId JOIN l lp ON lp.LoadId = p.LoadId
WHERE n.Rn = 1 AND ln.IsBaseline = 0;
