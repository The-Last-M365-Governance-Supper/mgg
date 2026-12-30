-- Copilot report views: is a Microsoft 365 Copilot licence used?
-- MGG counts licences; it is not an HR tool. This pack says whether a Microsoft 365 Copilot seat is used, according to Microsoft's usage report, and what an unused seat costs. It does not measure people.
-- Reads (their _Current views): Report_CopilotUsageUserDetail, Report_CopilotUserCountSummary, Report_CopilotUserCountTrend (the pack's own feeds), Entra_License, Entra_UserLicense, Entra_User (the licence feeds),
--        Mgg_ObjectEntity (the entity dimension), Feed_DataFreshness (engine), and your setup tables Setup_CopilotSetting, Setup_CopilotRule, Setup_LicenceProduct, Setup_LicencePrice and Setup_DoNotDelete.
-- Feeds:  graph-report-copilot-usage-user-detail, graph-report-copilot-user-count-summary, graph-report-copilot-user-count-trend, and the licence feeds graph-licenses, graph-user-licenses, graph-users.
-- The pack stands alone: it reads no view of another pack. The licences pack's definitions of a seat, a price and the do-not-delete list are copied here (Copilot_Seat, Copilot_Price,
-- Copilot_Protect) and checked against the licences pack by tests\Test-CopilotPack.ps1.
-- Every view is dropped and created again, so the file can be applied as often as needed.
--
-- Rules of this pack (binding; tests\Test-CopilotPack.ps1 checks them):
--   1. Everything is measured against the REPORT's own refresh date (AsOfDate), never against today: Microsoft's usage reports are days behind. DaysSinceUse = refresh date - last activity date.
--   2. The states describe the SEAT, never the person: Used, No recent use, Never used, Not known. No view says inactive, idle or dormant.
--   3. No per-person count anywhere. A person has a date, a state and the apps with a recorded use (a date each). The prompt counts and active-day counts Microsoft gives stay in the landing
--      table; no view reads them. Breakdowns below SmallGroupFloor seats show "group too small to show", not a figure.
--   4. The last sign-in date is not used.
--   5. Sentences name their source: "according to Microsoft's usage report as of <date>".

-- Settings, one row each (Setup_CopilotSetting: Setting, Value; an empty or invalid number means the default).
--   UnusedDays             30   a seat whose last recorded use is more than this many days before the refresh date reads No recent use
--   SmallGroupFloor         5   an entity with fewer seats than this shows no breakdown ("group too small to show")
--   CopilotProductPattern  Copilot  words, separated by semicolons: a licence whose product name or part number contains one is a Copilot seat (empty = none)
--   CopilotProductExclude  Studio   words that take a licence out again, for example Microsoft Copilot Studio (empty = nothing excluded)
-- A grace period for a new seat (days since assignment) is NOT offered: the store holds no assignment date. Entra_UserLicense.LastUpdatedDateTime is the last change of the assignment state,
-- which an error or a group change also moves, so it is not used for it.
DROP VIEW IF EXISTS Copilot_Setting;
CREATE VIEW Copilot_Setting AS
WITH d(Setting, DefaultValue, IsNumber, Meaning) AS (VALUES
        ('UnusedDays',             '30',      1, 'Days before the report refresh date after which a last recorded use no longer counts as recent'),
        ('SmallGroupFloor',        '5',       1, 'Seats an entity needs before a breakdown of it is shown (below it: group too small to show)'),
        ('CopilotProductPattern',  'Copilot', 0, 'Words, separated by semicolons: a licence whose product name or part number contains one is a Copilot seat (empty = none)'),
        ('CopilotProductExclude',  'Studio',  0, 'Words that take a licence out of the Copilot seats again, for example Microsoft Copilot Studio (empty = nothing excluded)')),
     v AS MATERIALIZED (SELECT lower(trim(Setting)) AS K, trim(COALESCE(Value, '')) AS V, MAX(rowid) AS Last
                        FROM Setup_CopilotSetting WHERE Setting IS NOT NULL AND trim(Setting) <> '' GROUP BY lower(trim(Setting)))
SELECT d.Setting AS Setting,
       CASE WHEN d.IsNumber = 1 THEN CASE WHEN v.V <> '' AND v.V NOT GLOB '*[^0-9]*' AND length(v.V) <= 6 THEN v.V ELSE d.DefaultValue END ELSE COALESCE(v.V, d.DefaultValue) END AS Value,
       CASE WHEN d.IsNumber = 1 THEN CAST(CASE WHEN v.V <> '' AND v.V NOT GLOB '*[^0-9]*' AND length(v.V) <= 6 THEN v.V ELSE d.DefaultValue END AS INTEGER) END AS NumValue,
       d.DefaultValue AS DefaultValue,
       CASE WHEN v.K IS NULL THEN 'Default'
            WHEN d.IsNumber = 1 AND NOT (v.V <> '' AND v.V NOT GLOB '*[^0-9]*' AND length(v.V) <= 6) THEN 'Default (the setup value is not a whole number)'
            ELSE 'Setup table' END AS Source,
       d.Meaning AS Meaning
FROM d LEFT JOIN v ON v.K = lower(d.Setting);

-- The data date of the pack, one row: the oldest, over the feeds the pack reads, of the start of each feed's newest complete load (the engine's rule, Mgg_FindingPackAsOf;
-- tests\Test-NoClock.ps1 compares the two). The pack never reads the clock: use is measured against the usage report's own refresh date (Copilot_AsOf), and the one test that needs
-- a "today" (is a price in force yet, Copilot_Price) counts from this date. DataDateUtc is the moment, DataDate the day (yyyy-mm-dd); both are empty when no feed ever completed.
DROP VIEW IF EXISTS Copilot_DataDate;
CREATE VIEW Copilot_DataDate AS
WITH r AS MATERIALIZED (SELECT MIN(L) AS D FROM (SELECT MAX(StartedUtc) AS L FROM Load WHERE Status = 'Complete' AND Feed IN ('graph-licenses', 'graph-user-licenses', 'graph-users', 'graph-report-copilot-usage-user-detail', 'graph-report-copilot-user-count-summary', 'graph-report-copilot-user-count-trend') GROUP BY Feed))
SELECT (SELECT D FROM r) AS DataDateUtc, substr((SELECT D FROM r), 1, 10) AS DataDate;

-- Price in force per licence part number: the licences pack's definition (Licence_Price) read from the same setup table, Setup_LicencePrice (file LicencePrice.csv: SkuPartNumber, YearlyPrice,
-- Currency, ValidFrom). The row with the newest ValidFrom that is not in the future; a licence with no usable row has no price (NULL, never 0). This pack does not read the licences pack's views
-- (a pack stands alone, and kept tables are built per pack): this is a copy of that one definition, and tests\Test-CopilotPack.ps1 checks that it agrees with Licence_Price on a store that has both.
-- A price is a figure in a currency: a row whose Currency is empty is NOT USED (the licence counts as not priced, as in the licences pack); Copilot_Status says how many rows were left out (topic unused-cost).
-- It is the only place the pack needs a "today", and it takes the pack's data date (Copilot_DataDate), never the clock: a price valid from a day after the data is not in force yet.
DROP VIEW IF EXISTS Copilot_Price;
CREATE VIEW Copilot_Price AS
WITH pr AS MATERIALIZED (
        SELECT lower(trim(SkuPartNumber)) AS SkuKey, CAST(trim(YearlyPrice) AS REAL) AS YearlyPrice,
               upper(trim(Currency)) AS Currency, VK AS ValidFrom,
               ROW_NUMBER() OVER (PARTITION BY lower(trim(SkuPartNumber)) ORDER BY VK DESC, Rid DESC) AS Rn
        FROM (SELECT *, rowid AS Rid, CASE WHEN ValidFrom IS NULL OR trim(ValidFrom) = '' THEN '0000-00-00' ELSE date(trim(ValidFrom)) END AS VK FROM Setup_LicencePrice)
        WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND YearlyPrice IS NOT NULL
          AND trim(YearlyPrice) GLOB '*[0-9]*' AND trim(YearlyPrice) NOT GLOB '*[^0-9.]*'
          AND length(trim(YearlyPrice)) - length(replace(trim(YearlyPrice), '.', '')) <= 1
          AND NULLIF(upper(trim(Currency)), '') IS NOT NULL
          AND VK IS NOT NULL AND VK <= (SELECT DataDate FROM Copilot_DataDate))
SELECT SkuKey AS SkuKey, YearlyPrice AS YearlyPrice, Currency AS Currency, ValidFrom AS ValidFrom FROM pr WHERE Rn = 1;

-- The do-not-delete list as far as it concerns a licence: the rows of Setup_DoNotDelete (the engine's setup table) whose Scope is Licence or both, normalised as the licences pack does
-- (Licence_Protect): Kind upn, id or pat (UserPrincipalName, ObjectId, NamePattern; case, spaces, - and _ ignored), Key = the lower-case value, Pattern = the value as a LIKE pattern (ESCAPE '\').
-- A copy of that definition for the same reason as Copilot_Price, and checked against Licence_Protect in the same test. The licences pack's text setting ProtectNamePatterns (patterns kept in its
-- own setting file) is not read here: a person is kept from the Copilot findings by a row of the do-not-delete list.
DROP VIEW IF EXISTS Copilot_Protect;
CREATE VIEW Copilot_Protect AS
WITH t AS (SELECT replace(replace(replace(lower(trim(COALESCE(Kind, ''))), ' ', ''), '_', ''), '-', '') AS K, trim(Value) AS Value,
                  lower(replace(trim(COALESCE(Scope, '')), ' ', '')) AS Sc
           FROM Setup_DoNotDelete WHERE Value IS NOT NULL AND trim(Value) <> ''),
     u AS (SELECT CASE K WHEN 'userprincipalname' THEN 'upn' WHEN 'upn' THEN 'upn' WHEN 'objectid' THEN 'id' WHEN 'id' THEN 'id' WHEN 'namepattern' THEN 'pat' WHEN 'pattern' THEN 'pat' END AS Kind,
                  Value, CASE WHEN Sc IN ('', 'inactive') THEN 'inactive' WHEN Sc IN ('licence', 'license', 'licences') THEN 'licence' ELSE '*' END AS Scope FROM t)
SELECT Kind, Value, lower(Value) AS Key, replace(replace(replace(replace(lower(Value), '\', '\\'), '%', '\%'), '_', '\_'), '*', '%') AS Pattern, Scope
FROM u WHERE Kind IS NOT NULL AND Scope IN ('licence', '*');

-- The licences that count as Copilot seats: the licences of the tenant (Entra_License, feed graph-licenses) whose product name or part number contains a word of CopilotProductPattern and none of
-- CopilotProductExclude (case ignored). The product name is the one of your file LicenceProduct.csv (Setup_LicenceProduct), else the part number (Microsoft's subscribedSkus call gives no display
-- name). One row per licence, with its price in force from Copilot_Price (empty when it has none; never 0).
DROP VIEW IF EXISTS Copilot_Product;
CREATE VIEW Copilot_Product AS
WITH pw AS MATERIALIZED (SELECT DISTINCT lower(trim(replace(j.value, '*', ''))) AS W
                         FROM Copilot_Setting s, json_each('["' || replace(replace(replace(replace(s.Value, '\', ''), '"', ''), ',', ';'), ';', '","') || '"]') j
                         WHERE s.Setting = 'CopilotProductPattern' AND trim(replace(j.value, '*', '')) <> ''),
     xw AS MATERIALIZED (SELECT DISTINCT lower(trim(replace(j.value, '*', ''))) AS W
                         FROM Copilot_Setting s, json_each('["' || replace(replace(replace(replace(s.Value, '\', ''), '"', ''), ',', ';'), ';', '","') || '"]') j
                         WHERE s.Setting = 'CopilotProductExclude' AND trim(replace(j.value, '*', '')) <> ''),
     nm AS MATERIALIZED (SELECT lower(trim(SkuPartNumber)) AS PartKey, MIN(trim(ProductName)) AS ProductName FROM Setup_LicenceProduct
                         WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND ProductName IS NOT NULL AND trim(ProductName) <> '' GROUP BY lower(trim(SkuPartNumber))),
     p AS MATERIALIZED (SELECT l.skuId AS SkuId, l.skuPartNumber AS SkuPartNumber, COALESCE(nm.ProductName, l.skuPartNumber, l.skuId) AS ProductName
                        FROM Entra_License_Current l LEFT JOIN nm ON nm.PartKey = lower(trim(l.skuPartNumber)))
SELECT p.SkuId AS SkuId, p.SkuPartNumber AS SkuPartNumber, p.ProductName AS ProductName, pr.YearlyPrice AS YearlyPrice, pr.Currency AS Currency
FROM p LEFT JOIN Copilot_Price pr ON pr.SkuKey = lower(trim(p.SkuPartNumber))
WHERE EXISTS (SELECT 1 FROM pw WHERE instr(lower(COALESCE(p.ProductName, '')), pw.W) > 0 OR instr(lower(COALESCE(p.SkuPartNumber, '')), pw.W) > 0)
  AND NOT EXISTS (SELECT 1 FROM xw WHERE instr(lower(COALESCE(p.ProductName, '')), xw.W) > 0 OR instr(lower(COALESCE(p.SkuPartNumber, '')), xw.W) > 0);
-- Microsoft's usage report, one row per user principal name (lower case key): the report's own dates only. The prompt counts and active-day counts of the report are NOT read here
-- (rule 3 above); they stay in Report_CopilotUsageUserDetail. A date that is empty or not a date is NULL. ReportName is the name as the report gives it (a hash when the tenant
-- conceals names in reports).
DROP VIEW IF EXISTS Copilot_Report;
CREATE VIEW Copilot_Report AS
SELECT lower(trim(u.User_Principal_Name)) AS UserKey, MIN(trim(u.User_Principal_Name)) AS UserPrincipalName, MIN(u.Display_Name) AS ReportName,
       MAX(date(NULLIF(trim(u.Report_Refresh_Date), ''))) AS RefreshDate, MIN(NULLIF(trim(u.Report_Period), '')) AS ReportPeriod,
       MAX(date(NULLIF(trim(u.Last_Activity_Date), ''))) AS LastUse,
       MAX(date(NULLIF(trim(u.Microsoft_365_Copilot_Last_Activity_Date), ''))) AS M365CopilotLastUse,
       MAX(date(NULLIF(trim(u.Copilot_Chat_Last_Activity_Date), ''))) AS CopilotChatLastUse,
       MAX(date(NULLIF(trim(u.Copilot_Chat__work__Last_Activity_Date), ''))) AS ChatWorkLastUse,
       MAX(date(NULLIF(trim(u.Copilot_Chat__web__Last_Activity_Date), ''))) AS ChatWebLastUse,
       MAX(date(NULLIF(trim(u.Microsoft_Teams_Copilot_Last_Activity_Date), ''))) AS TeamsLastUse,
       MAX(date(NULLIF(trim(u.Word_Copilot_Last_Activity_Date), ''))) AS WordLastUse,
       MAX(date(NULLIF(trim(u.Excel_Copilot_Last_Activity_Date), ''))) AS ExcelLastUse,
       MAX(date(NULLIF(trim(u.PowerPoint_Copilot_Last_Activity_Date), ''))) AS PowerPointLastUse,
       MAX(date(NULLIF(trim(u.Outlook_Copilot_Last_Activity_Date), ''))) AS OutlookLastUse,
       MAX(date(NULLIF(trim(u.OneNote_Copilot_Last_Activity_Date), ''))) AS OneNoteLastUse,
       MAX(date(NULLIF(trim(u.Loop_Copilot_Last_Activity_Date), ''))) AS LoopLastUse,
       MAX(date(NULLIF(trim(u.Edge_Last_Activity_Date), ''))) AS EdgeLastUse
FROM Report_CopilotUsageUserDetail_Current u
WHERE u.User_Principal_Name IS NOT NULL AND trim(u.User_Principal_Name) <> ''
GROUP BY lower(trim(u.User_Principal_Name));

-- One row: what the reports say about themselves.
--   ReportDate, SummaryDate, TrendDate  the refresh date of each of the three reports (Microsoft's own, the day the figures are as of)
--   AsOfDate     ReportDate, else SummaryDate, else TrendDate; the date every state is measured against. Empty when no report was collected.
--   ReportPeriod the period the user report covers (D7, D28, D90, D180 or ALL): a user with no date has none in this period
--   ReportRows   users in the user report
--   ReportState  'None' (no user report collected), 'Concealed' (the tenant conceals names: no row has a user name, so none can be matched to a seat), 'Present'
--   CollectedDate the day the user report feed last completed a load (Feed_DataFreshness); the report was refreshed AsOfDate, so the gap is how far behind it already was
DROP VIEW IF EXISTS Copilot_AsOf;
CREATE VIEW Copilot_AsOf AS
WITH d AS MATERIALIZED (SELECT COUNT(*) AS Cnt, MAX(RefreshDate) AS D, MIN(CASE WHEN ReportPeriod NOT GLOB '*[^0-9]*' THEN ReportPeriod || ' days' ELSE ReportPeriod END) AS P, SUM(CASE WHEN UserPrincipalName LIKE '%@%' THEN 1 ELSE 0 END) AS Named FROM Copilot_Report),
     s AS MATERIALIZED (SELECT MAX(date(NULLIF(trim(Report_Refresh_Date), ''))) AS D FROM Report_CopilotUserCountSummary_Current),
     t AS MATERIALIZED (SELECT MAX(date(NULLIF(trim(Report_Refresh_Date), ''))) AS D FROM Report_CopilotUserCountTrend_Current),
     f AS MATERIALIZED (SELECT substr(LastCompleteEndedUtc, 1, 10) AS C FROM Feed_DataFreshness WHERE Feed = 'graph-report-copilot-usage-user-detail')
SELECT d.D AS ReportDate, s.D AS SummaryDate, t.D AS TrendDate, COALESCE(d.D, s.D, t.D) AS AsOfDate, d.P AS ReportPeriod, d.Cnt AS ReportRows,
       CASE WHEN d.Cnt = 0 THEN 'None' WHEN d.Named = 0 THEN 'Concealed' ELSE 'Present' END AS ReportState,
       CASE WHEN d.Cnt > 0 AND d.Named = 0 THEN 1 ELSE 0 END AS Concealed,
       (SELECT C FROM f) AS CollectedDate
FROM d, s, t;

-- One row: what the usage report (the user report, graph-report-copilot-usage-user-detail) says about itself, and nothing else: no summary, no trend. The seat, counter, status and verdict views measure
-- use against THIS view, so that a missing trend or summary report does not turn them to words (round 16, ask 63: Mgg_ViewFeedState lists the feeds each view really reads).
--   AsOfDate     the refresh date of the usage report (ReportDate); empty when no usage report was collected (Copilot_AsOf falls back to the summary and the trend)
--   the other columns as in Copilot_AsOf: ReportDate, ReportPeriod, ReportRows, ReportState, Concealed, CollectedDate
DROP VIEW IF EXISTS Copilot_UseAsOf;
CREATE VIEW Copilot_UseAsOf AS
WITH d AS MATERIALIZED (SELECT COUNT(*) AS Cnt, MAX(RefreshDate) AS D, MIN(CASE WHEN ReportPeriod NOT GLOB '*[^0-9]*' THEN ReportPeriod || ' days' ELSE ReportPeriod END) AS P, SUM(CASE WHEN UserPrincipalName LIKE '%@%' THEN 1 ELSE 0 END) AS Named FROM Copilot_Report),
     f AS MATERIALIZED (SELECT substr(LastCompleteEndedUtc, 1, 10) AS C FROM Feed_DataFreshness WHERE Feed = 'graph-report-copilot-usage-user-detail')
SELECT d.D AS ReportDate, d.D AS AsOfDate, d.P AS ReportPeriod, d.Cnt AS ReportRows,
       CASE WHEN d.Cnt = 0 THEN 'None' WHEN d.Named = 0 THEN 'Concealed' ELSE 'Present' END AS ReportState,
       CASE WHEN d.Cnt > 0 AND d.Named = 0 THEN 1 ELSE 0 END AS Concealed,
       (SELECT C FROM f) AS CollectedDate
FROM d;

-- One row per seat (a person and a Copilot licence product): the licence assignment as the licence feed landed it (Entra_UserLicense, one seat however many ways it is held), the person from the
-- users feed, the entity from the entity dimension (Mgg_ObjectEntity), the usage report's row for the same user principal name, and the state. The report row is joined on the landed column
-- with COLLATE NOCASE, so the feed's index on User_Principal_Name serves the join (tests\Test-CopilotPack.ps1 and docs\field-guide\report-copilot.md show the plan line).
--   PersonLabel, DisplayName, UserPrincipalName, Department, UserType, AccountState (Enabled, Disabled, empty when the user is not in the users feed)
--   Entity, EntityGroup, EntityConfidence, EntityLabel, EntityGroupLabel   as in the licences pack (docs\entity-dimension.md): EntityLabel never empty, '7 Unknown' when the dimension does not know the person
--   SkuId, SkuPartNumber, ProductName   the licence; Currency, YearlyValue  its price in force per seat and year (empty when it has no price, never 0; never add across currencies)
--   AsOfDate     the refresh date of Microsoft's usage report; ReportPeriod the period it covers
--   InReport     1 when the report has a row for this user, else 0
--   LastUse      the last activity date of the report (any app); empty when the report gives none
--   DaysSinceUse AsOfDate - LastUse in whole days (not today's date); empty when LastUse is empty
--   State        Used (LastUse is at most UnusedDays before AsOfDate), No recent use (older), Never used (the report has the user and no date: none in its period), Not known (no row in the report,
--                no report collected, or the names in the report are concealed). The words describe the seat, not the person.
--   StateReason  for Not known: why; empty otherwise.   StateSort  1 Never used, 2 No recent use, 3 Not known, 4 Used
--   <App>LastUse the last activity date per app (Microsoft 365 Copilot app, Copilot Chat, Chat work, Chat web, Teams, Word, Excel, PowerPoint, Outlook, OneNote, Loop, Edge)
--   AppsUsed     the apps with a recorded date, as one text; empty when none. Which apps, not how often.
--   Protected    1 when the do-not-delete list (Copilot_Protect: scope Licence or both) names this person: no action is raised for the seat
DROP VIEW IF EXISTS Copilot_Seat;
CREATE VIEW Copilot_Seat AS
WITH cfg AS MATERIALIZED (SELECT (SELECT NumValue FROM Copilot_Setting WHERE Setting = 'UnusedDays') AS UnusedDays),
     a AS MATERIALIZED (SELECT AsOfDate, ReportPeriod, ReportState FROM Copilot_UseAsOf),
     pt AS MATERIALIZED (SELECT Kind, Key, Pattern FROM Copilot_Protect),
     en AS MATERIALIZED (SELECT ObjectKey AS K, MIN(Entity) AS Entity, MIN(EntityGroup) AS EntityGroup, MIN(Confidence) AS Confidence FROM Mgg_ObjectEntity WHERE ObjectType = 'User' GROUP BY ObjectKey),
     s AS MATERIALIZED (SELECT MIN(ul.UserId) AS UserId, MIN(ul.UserPrincipalName) AS UserPrincipalName, MIN(ul.SkuId) AS SkuId, MIN(p.SkuPartNumber) AS SkuPartNumber, MIN(p.ProductName) AS ProductName,
                               MIN(p.Currency) AS Currency, MIN(p.YearlyPrice) AS YearlyValue
                        FROM Entra_UserLicense_Current ul JOIN Copilot_Product p ON lower(p.SkuId) = lower(ul.SkuId)
                        GROUP BY lower(ul.UserId), lower(ul.SkuId)),
     x AS (
        SELECT s.UserId AS UserId, s.UserPrincipalName AS UserPrincipalName, us.DisplayName AS DisplayName, us.Department AS Department, us.UserType AS UserType,
               CASE WHEN us.Id IS NULL THEN NULL WHEN us.AccountEnabled IN (0, '0', 'false', 'False') THEN 'Disabled' ELSE 'Enabled' END AS AccountState,
               s.SkuId AS SkuId, s.SkuPartNumber AS SkuPartNumber, s.ProductName AS ProductName,
               en.Entity AS Entity, en.EntityGroup AS EntityGroup, en.Confidence AS EntityConfidence, COALESCE(en.Entity, en.Confidence, '7 Unknown') AS EntityLabel,
               COALESCE(en.EntityGroup, CASE WHEN en.Entity IS NOT NULL THEN '(no group)' ELSE COALESCE(en.Confidence, '7 Unknown') END) AS EntityGroupLabel,
               s.Currency AS Currency, s.YearlyValue AS YearlyValue, a.AsOfDate AS AsOfDate, a.ReportPeriod AS ReportPeriod, a.ReportState AS ReportState, cfg.UnusedDays AS UnusedDays,
               CASE WHEN u.User_Principal_Name IS NULL THEN 0 ELSE 1 END AS InReport, date(NULLIF(trim(u.Last_Activity_Date), '')) AS LastUse,
               date(NULLIF(trim(u.Microsoft_365_Copilot_Last_Activity_Date), '')) AS M365CopilotLastUse, date(NULLIF(trim(u.Copilot_Chat_Last_Activity_Date), '')) AS CopilotChatLastUse,
               date(NULLIF(trim(u.Copilot_Chat__work__Last_Activity_Date), '')) AS ChatWorkLastUse, date(NULLIF(trim(u.Copilot_Chat__web__Last_Activity_Date), '')) AS ChatWebLastUse,
               date(NULLIF(trim(u.Microsoft_Teams_Copilot_Last_Activity_Date), '')) AS TeamsLastUse, date(NULLIF(trim(u.Word_Copilot_Last_Activity_Date), '')) AS WordLastUse,
               date(NULLIF(trim(u.Excel_Copilot_Last_Activity_Date), '')) AS ExcelLastUse, date(NULLIF(trim(u.PowerPoint_Copilot_Last_Activity_Date), '')) AS PowerPointLastUse,
               date(NULLIF(trim(u.Outlook_Copilot_Last_Activity_Date), '')) AS OutlookLastUse, date(NULLIF(trim(u.OneNote_Copilot_Last_Activity_Date), '')) AS OneNoteLastUse,
               date(NULLIF(trim(u.Loop_Copilot_Last_Activity_Date), '')) AS LoopLastUse, date(NULLIF(trim(u.Edge_Last_Activity_Date), '')) AS EdgeLastUse
        FROM s CROSS JOIN a CROSS JOIN cfg
        LEFT JOIN Entra_User_Current us ON us.Id = s.UserId COLLATE NOCASE
        LEFT JOIN en ON en.K = lower(s.UserId)
        LEFT JOIN Report_CopilotUsageUserDetail_Current u ON u.User_Principal_Name = s.UserPrincipalName COLLATE NOCASE
             AND u._RowId = (SELECT MAX(v._RowId) FROM Report_CopilotUsageUserDetail_Current v WHERE v.User_Principal_Name = s.UserPrincipalName COLLATE NOCASE))
SELECT x.UserId AS UserId, x.UserPrincipalName AS UserPrincipalName, x.DisplayName AS DisplayName,
       CASE WHEN NULLIF(x.DisplayName, '') IS NOT NULL AND x.UserPrincipalName IS NOT NULL THEN x.DisplayName || ' (' || x.UserPrincipalName || ')'
            ELSE COALESCE(NULLIF(x.DisplayName, ''), x.UserPrincipalName, x.UserId) END AS PersonLabel,
       x.Department AS Department, x.UserType AS UserType, x.AccountState AS AccountState,
       x.SkuId AS SkuId, x.SkuPartNumber AS SkuPartNumber, x.ProductName AS ProductName,
       x.Entity AS Entity, x.EntityGroup AS EntityGroup, x.EntityConfidence AS EntityConfidence, x.EntityLabel AS EntityLabel, x.EntityGroupLabel AS EntityGroupLabel,
       x.Currency AS Currency, x.YearlyValue AS YearlyValue, x.AsOfDate AS AsOfDate, x.ReportPeriod AS ReportPeriod, x.InReport AS InReport, x.LastUse AS LastUse,
       CASE WHEN x.LastUse IS NOT NULL AND x.AsOfDate IS NOT NULL AND x.ReportState = 'Present' THEN CAST(julianday(x.AsOfDate) - julianday(x.LastUse) AS INTEGER) END AS DaysSinceUse,
       CASE WHEN x.ReportState <> 'Present' OR x.InReport = 0 THEN 'Not known'
            WHEN x.LastUse IS NULL THEN 'Never used'
            WHEN julianday(x.AsOfDate) - julianday(x.LastUse) <= x.UnusedDays THEN 'Used'
            ELSE 'No recent use' END AS State,
       CASE WHEN x.ReportState = 'None' THEN 'No usage report has been collected'
            WHEN x.ReportState = 'Concealed' THEN 'The usage report conceals user names'
            WHEN x.InReport = 0 THEN 'The usage report has no row for this user' END AS StateReason,
       CASE WHEN x.ReportState <> 'Present' OR x.InReport = 0 THEN 3 WHEN x.LastUse IS NULL THEN 1 WHEN julianday(x.AsOfDate) - julianday(x.LastUse) <= x.UnusedDays THEN 4 ELSE 2 END AS StateSort,
       x.M365CopilotLastUse AS M365CopilotLastUse, x.CopilotChatLastUse AS CopilotChatLastUse, x.ChatWorkLastUse AS ChatWorkLastUse, x.ChatWebLastUse AS ChatWebLastUse,
       x.TeamsLastUse AS TeamsLastUse, x.WordLastUse AS WordLastUse, x.ExcelLastUse AS ExcelLastUse, x.PowerPointLastUse AS PowerPointLastUse, x.OutlookLastUse AS OutlookLastUse,
       x.OneNoteLastUse AS OneNoteLastUse, x.LoopLastUse AS LoopLastUse, x.EdgeLastUse AS EdgeLastUse,
       NULLIF(substr(CASE WHEN x.M365CopilotLastUse IS NOT NULL THEN ', Microsoft 365 Copilot app' ELSE '' END || CASE WHEN x.CopilotChatLastUse IS NOT NULL THEN ', Copilot Chat' ELSE '' END
            || CASE WHEN x.ChatWorkLastUse IS NOT NULL THEN ', Copilot Chat (work)' ELSE '' END || CASE WHEN x.ChatWebLastUse IS NOT NULL THEN ', Copilot Chat (web)' ELSE '' END
            || CASE WHEN x.TeamsLastUse IS NOT NULL THEN ', Teams' ELSE '' END || CASE WHEN x.WordLastUse IS NOT NULL THEN ', Word' ELSE '' END
            || CASE WHEN x.ExcelLastUse IS NOT NULL THEN ', Excel' ELSE '' END || CASE WHEN x.PowerPointLastUse IS NOT NULL THEN ', PowerPoint' ELSE '' END
            || CASE WHEN x.OutlookLastUse IS NOT NULL THEN ', Outlook' ELSE '' END || CASE WHEN x.OneNoteLastUse IS NOT NULL THEN ', OneNote' ELSE '' END
            || CASE WHEN x.LoopLastUse IS NOT NULL THEN ', Loop' ELSE '' END || CASE WHEN x.EdgeLastUse IS NOT NULL THEN ', Edge' ELSE '' END, 3), '') AS AppsUsed,
       CASE WHEN EXISTS (SELECT 1 FROM pt WHERE (pt.Kind = 'upn' AND pt.Key = lower(x.UserPrincipalName)) OR (pt.Kind = 'id' AND pt.Key = lower(x.UserId))
                                              OR (pt.Kind = 'pat' AND (lower(COALESCE(x.DisplayName, '')) LIKE pt.Pattern ESCAPE '\' OR lower(COALESCE(x.UserPrincipalName, '')) LIKE pt.Pattern ESCAPE '\')))
            THEN 1 ELSE 0 END AS Protected
FROM x;

-- Users that Microsoft's usage report lists and that hold no Copilot seat in the licence data ("in the report, no seat found"): the licence data is older or newer than the report,
-- or the licence is not matched by CopilotProductPattern. Never dropped. Empty when the report conceals names (nothing can be matched then).
-- State is worked out as in Copilot_Seat but is not a seat: it is not in any seat count or cost.
DROP VIEW IF EXISTS Copilot_NoSeat;
CREATE VIEW Copilot_NoSeat AS
WITH cfg AS MATERIALIZED (SELECT (SELECT NumValue FROM Copilot_Setting WHERE Setting = 'UnusedDays') AS UnusedDays),
     a AS MATERIALIZED (SELECT AsOfDate, ReportState FROM Copilot_UseAsOf),
     held AS MATERIALIZED (SELECT DISTINCT lower(UserPrincipalName) AS K FROM Copilot_Seat WHERE UserPrincipalName IS NOT NULL)
SELECT r.UserPrincipalName AS UserPrincipalName, r.ReportName AS ReportName, a.AsOfDate AS AsOfDate, r.LastUse AS LastUse,
       CASE WHEN r.LastUse IS NOT NULL THEN CAST(julianday(a.AsOfDate) - julianday(r.LastUse) AS INTEGER) END AS DaysSinceUse,
       CASE WHEN r.LastUse IS NULL THEN 'Never used' WHEN julianday(a.AsOfDate) - julianday(r.LastUse) <= cfg.UnusedDays THEN 'Used' ELSE 'No recent use' END AS State,
       'In the report, no seat found in the licence data' AS Note
FROM Copilot_Report r CROSS JOIN a CROSS JOIN cfg
WHERE a.ReportState = 'Present' AND r.UserKey NOT IN (SELECT K FROM held);

-- One row: the seats and their states, according to Microsoft's usage report as of AsOfDate.
--   Seats, Used, NoRecentUse, NeverUsed, NotKnown   seats in each state (Seats = the four added)
--   InReportNoSeat   users in the report with no seat in the licence data (Copilot_NoSeat), not counted in Seats
--   SeatsNoPrice     seats whose licence has no price
--   AsOfDate, ReportPeriod, ReportState, UnusedDays, SmallGroupFloor   as in Copilot_AsOf and Copilot_Setting
-- Money per state is in Copilot_TotalsByCurrency: one figure per state, never added across currencies.
DROP VIEW IF EXISTS Copilot_Totals;
CREATE VIEW Copilot_Totals AS
WITH se AS MATERIALIZED (SELECT lower(UserPrincipalName) AS K, State, YearlyValue FROM Copilot_Seat)
SELECT COUNT(*) AS Seats,
       COALESCE(SUM(State = 'Used'), 0) AS Used, COALESCE(SUM(State = 'No recent use'), 0) AS NoRecentUse,
       COALESCE(SUM(State = 'Never used'), 0) AS NeverUsed, COALESCE(SUM(State = 'Not known'), 0) AS NotKnown,
       (SELECT COUNT(*) FROM Copilot_Report r WHERE (SELECT ReportState FROM Copilot_UseAsOf) = 'Present' AND r.UserKey NOT IN (SELECT K FROM se WHERE K IS NOT NULL)) AS InReportNoSeat,
       COALESCE(SUM(YearlyValue IS NULL), 0) AS SeatsNoPrice,
       COALESCE(SUM(YearlyValue IS NULL AND State IN ('No recent use', 'Never used')), 0) AS UnusedNoPrice,
       (SELECT AsOfDate FROM Copilot_UseAsOf) AS AsOfDate, (SELECT ReportPeriod FROM Copilot_UseAsOf) AS ReportPeriod, (SELECT ReportState FROM Copilot_UseAsOf) AS ReportState,
       (SELECT NumValue FROM Copilot_Setting WHERE Setting = 'UnusedDays') AS UnusedDays, (SELECT NumValue FROM Copilot_Setting WHERE Setting = 'SmallGroupFloor') AS SmallGroupFloor
FROM se;

-- Yearly value of the seats in each state, one row per currency (a seat without a price is in none of them: Copilot_Totals.SeatsNoPrice). One figure per state; UnusedValue is
-- NoRecentValue + NeverValue, the seats without recent use. NotKnownValue is the seats the report cannot judge: not a saving, not a waste.
DROP VIEW IF EXISTS Copilot_TotalsByCurrency;
CREATE VIEW Copilot_TotalsByCurrency AS
SELECT Currency AS Currency, COUNT(*) AS SeatsPriced,
       SUM(CASE WHEN State = 'Used' THEN YearlyValue END) AS UsedValue,
       SUM(CASE WHEN State = 'No recent use' THEN YearlyValue END) AS NoRecentValue,
       SUM(CASE WHEN State = 'Never used' THEN YearlyValue END) AS NeverValue,
       SUM(CASE WHEN State = 'Not known' THEN YearlyValue END) AS NotKnownValue,
       SUM(CASE WHEN State IN ('No recent use', 'Never used') THEN YearlyValue END) AS UnusedValue,
       COALESCE(SUM(State IN ('No recent use', 'Never used')), 0) AS UnusedSeatsPriced,
       (SELECT AsOfDate FROM Copilot_UseAsOf) AS AsOfDate
FROM Copilot_Seat
WHERE YearlyValue IS NOT NULL
GROUP BY Currency;

-- One row per entity (the entity dimension, as in the licences pack): seats and their states. An entity with fewer seats than SmallGroupFloor shows its seat count only: Shown is 0,
-- the state counts are empty and Note says "group too small to show" (a count of one or two seats would name a person).
DROP VIEW IF EXISTS Copilot_ByEntity;
CREATE VIEW Copilot_ByEntity AS
WITH f AS MATERIALIZED (SELECT NumValue AS Floor FROM Copilot_Setting WHERE Setting = 'SmallGroupFloor'),
     g AS (SELECT EntityLabel, MIN(EntityGroupLabel) AS EntityGroupLabel, COUNT(*) AS Seats,
                  SUM(State = 'Used') AS Used, SUM(State = 'No recent use') AS NoRecentUse, SUM(State = 'Never used') AS NeverUsed, SUM(State = 'Not known') AS NotKnown
           FROM Copilot_Seat GROUP BY EntityLabel)
SELECT g.EntityLabel AS EntityLabel, g.EntityGroupLabel AS EntityGroupLabel, g.Seats AS Seats,
       CASE WHEN g.Seats >= f.Floor THEN 1 ELSE 0 END AS Shown,
       CASE WHEN g.Seats >= f.Floor THEN g.Used END AS Used, CASE WHEN g.Seats >= f.Floor THEN g.NoRecentUse END AS NoRecentUse,
       CASE WHEN g.Seats >= f.Floor THEN g.NeverUsed END AS NeverUsed, CASE WHEN g.Seats >= f.Floor THEN g.NotKnown END AS NotKnown,
       CASE WHEN g.Seats >= f.Floor THEN NULL ELSE 'group too small to show' END AS Note,
       (SELECT AsOfDate FROM Copilot_UseAsOf) AS AsOfDate
FROM g CROSS JOIN f;

-- Seats without recent use (No recent use and Never used) per entity and currency, in money per year; empty ("group too small to show") below SmallGroupFloor seats in the entity.
DROP VIEW IF EXISTS Copilot_ByEntityValue;
CREATE VIEW Copilot_ByEntityValue AS
WITH f AS MATERIALIZED (SELECT NumValue AS Floor FROM Copilot_Setting WHERE Setting = 'SmallGroupFloor'),
     n AS MATERIALIZED (SELECT EntityLabel, COUNT(*) AS Seats FROM Copilot_Seat GROUP BY EntityLabel),
     v AS (SELECT EntityLabel, Currency, COUNT(*) AS SeatsPriced, SUM(CASE WHEN State IN ('No recent use', 'Never used') THEN YearlyValue END) AS UnusedValue
           FROM Copilot_Seat WHERE YearlyValue IS NOT NULL GROUP BY EntityLabel, Currency)
SELECT v.EntityLabel AS EntityLabel, v.Currency AS Currency, v.SeatsPriced AS SeatsPriced,
       CASE WHEN n.Seats >= f.Floor THEN v.UnusedValue END AS UnusedValue,
       CASE WHEN n.Seats >= f.Floor THEN NULL ELSE 'group too small to show' END AS Note,
       (SELECT AsOfDate FROM Copilot_UseAsOf) AS AsOfDate
FROM v JOIN n ON n.EntityLabel = v.EntityLabel CROSS JOIN f;

-- One row per app: the seats with a recorded use of the app (people counted once, from Copilot_Seat) beside Microsoft's own count of active users of the app (its summary report),
-- and whether they differ. Microsoft counts every user it knows over the report period; the seats count only the holders found in the licence data, so a difference is a reason to look,
-- not an error. Below SmallGroupFloor seats in all, no count is shown (group too small to show).
--   Holders          seats' holders with a recorded use of the app          MicrosoftActive  the app's "Active Users" in Microsoft's summary report (empty when it was not collected)
--   Difference       Holders - MicrosoftActive     Differs  'Same', 'Differs' or 'Not compared'      Note  the sentence      SummaryAsOf  the refresh date of the summary
DROP VIEW IF EXISTS Copilot_ByApp;
CREATE VIEW Copilot_ByApp AS
WITH se AS MATERIALIZED (SELECT UserId, M365CopilotLastUse, CopilotChatLastUse, TeamsLastUse, WordLastUse, ExcelLastUse, PowerPointLastUse, OutlookLastUse, OneNoteLastUse, LoopLastUse, EdgeLastUse FROM Copilot_Seat),
     s AS MATERIALIZED (SELECT * FROM Report_CopilotUserCountSummary_Current ORDER BY date(NULLIF(trim(Report_Refresh_Date), '')) DESC LIMIT 1),
     fl AS MATERIALIZED (SELECT (SELECT NumValue FROM Copilot_Setting WHERE Setting = 'SmallGroupFloor') AS Floor, (SELECT COUNT(*) FROM se) AS Seats,
                                (SELECT date(NULLIF(trim(Report_Refresh_Date), '')) FROM s) AS SummaryAsOf),
     p AS (
        SELECT 1 AS Ord, 'Microsoft 365 Copilot app' AS App, COUNT(DISTINCT CASE WHEN M365CopilotLastUse IS NOT NULL THEN lower(UserId) END) AS Mine, (SELECT CAST(NULLIF(trim(Microsoft_365_Copilot_Active_Users), '') AS INTEGER) FROM s) AS Ms FROM se
        UNION ALL SELECT 2, 'Copilot Chat', COUNT(DISTINCT CASE WHEN CopilotChatLastUse IS NOT NULL THEN lower(UserId) END), (SELECT CAST(NULLIF(trim(Copilot_Chat_Active_Users), '') AS INTEGER) FROM s) FROM se
        UNION ALL SELECT 3, 'Teams', COUNT(DISTINCT CASE WHEN TeamsLastUse IS NOT NULL THEN lower(UserId) END), (SELECT CAST(NULLIF(trim(Microsoft_Teams_Active_Users), '') AS INTEGER) FROM s) FROM se
        UNION ALL SELECT 4, 'Word', COUNT(DISTINCT CASE WHEN WordLastUse IS NOT NULL THEN lower(UserId) END), (SELECT CAST(NULLIF(trim(Word_Active_Users), '') AS INTEGER) FROM s) FROM se
        UNION ALL SELECT 5, 'Excel', COUNT(DISTINCT CASE WHEN ExcelLastUse IS NOT NULL THEN lower(UserId) END), (SELECT CAST(NULLIF(trim(Excel_Active_Users), '') AS INTEGER) FROM s) FROM se
        UNION ALL SELECT 6, 'PowerPoint', COUNT(DISTINCT CASE WHEN PowerPointLastUse IS NOT NULL THEN lower(UserId) END), (SELECT CAST(NULLIF(trim(PowerPoint_Active_Users), '') AS INTEGER) FROM s) FROM se
        UNION ALL SELECT 7, 'Outlook', COUNT(DISTINCT CASE WHEN OutlookLastUse IS NOT NULL THEN lower(UserId) END), (SELECT CAST(NULLIF(trim(Outlook_Active_Users), '') AS INTEGER) FROM s) FROM se
        UNION ALL SELECT 8, 'OneNote', COUNT(DISTINCT CASE WHEN OneNoteLastUse IS NOT NULL THEN lower(UserId) END), (SELECT CAST(NULLIF(trim(OneNote_Active_Users), '') AS INTEGER) FROM s) FROM se
        UNION ALL SELECT 9, 'Loop', COUNT(DISTINCT CASE WHEN LoopLastUse IS NOT NULL THEN lower(UserId) END), (SELECT CAST(NULLIF(trim(Loop_Active_Users), '') AS INTEGER) FROM s) FROM se
        UNION ALL SELECT 10, 'Edge', COUNT(DISTINCT CASE WHEN EdgeLastUse IS NOT NULL THEN lower(UserId) END), (SELECT CAST(NULLIF(trim(Edge_Active_Users), '') AS INTEGER) FROM s) FROM se)
SELECT p.App AS App,
       CASE WHEN fl.Seats >= fl.Floor THEN p.Mine END AS Holders, p.Ms AS MicrosoftActive,
       CASE WHEN fl.Seats >= fl.Floor AND p.Ms IS NOT NULL THEN p.Mine - p.Ms END AS Difference,
       CASE WHEN fl.Seats < fl.Floor OR p.Ms IS NULL THEN 'Not compared' WHEN p.Mine = p.Ms THEN 'Same' ELSE 'Differs' END AS Differs,
       CASE WHEN fl.Seats = 0 THEN 'No Copilot seat was found in the licence data'
            WHEN fl.Seats < fl.Floor THEN 'group too small to show'
            WHEN p.Ms IS NULL THEN 'Microsoft''s summary report has no count for this app (not collected yet, or the column is missing)'
            WHEN p.Mine = p.Ms THEN 'The seats show the same number of holders with a recorded use as Microsoft''s own count'
            WHEN p.Mine < p.Ms THEN 'Microsoft counts ' || (p.Ms - p.Mine) || ' more active ' || CASE WHEN p.Ms - p.Mine = 1 THEN 'user' ELSE 'users' END || ' than the seats show with a recorded use'
            ELSE 'The seats show ' || (p.Mine - p.Ms) || ' more ' || CASE WHEN p.Mine - p.Ms = 1 THEN 'holder' ELSE 'holders' END || ' with a recorded use than Microsoft''s own count' END AS Note,
       (SELECT AsOfDate FROM Copilot_UseAsOf) AS AsOfDate, fl.SummaryAsOf AS SummaryAsOf, p.Ord AS Ord
FROM p CROSS JOIN fl;

-- Microsoft's own trend: one row per report day, the users who are enabled for Copilot and the users who used any app (Microsoft's "Any App" counts), as Microsoft reports them.
-- Below SmallGroupFloor enabled users the counts are empty and Note says "group too small to show". AsOfDate is the refresh date of the trend report.
DROP VIEW IF EXISTS Copilot_Trend;
CREATE VIEW Copilot_Trend AS
WITH f AS MATERIALIZED (SELECT NumValue AS Floor FROM Copilot_Setting WHERE Setting = 'SmallGroupFloor'),
     t AS (SELECT date(NULLIF(trim(Report_Date), '')) AS Day, CAST(NULLIF(trim(Any_App_Enabled_Users), '') AS INTEGER) AS En, CAST(NULLIF(trim(Any_App_Active_Users), '') AS INTEGER) AS Ac,
                  date(NULLIF(trim(Report_Refresh_Date), '')) AS AsOfDate
           FROM Report_CopilotUserCountTrend_Current)
SELECT t.Day AS Day, CASE WHEN t.En >= f.Floor THEN t.En END AS EnabledUsers, CASE WHEN t.En >= f.Floor THEN t.Ac END AS ActiveUsers,
       CASE WHEN t.En < f.Floor THEN 'group too small to show' END AS Note, t.AsOfDate AS AsOfDate
FROM t CROSS JOIN f
WHERE t.Day IS NOT NULL;

-- The rules of the findings (the contract of docs\reports.md): one row per rule with its effective state. Setup_CopilotRule (Rule, Enabled, Priority) switches a rule off (0, false, no, off),
-- puts it in observe mode (observe) or changes its priority (1 high, 2 medium, 3 low). Both rules are decision class "Check first": the person may be on leave or new.
--   seat-never-used      a seat with no use in Microsoft's usage report for its whole period
--   seat-no-recent-use   a seat whose last recorded use is more than UnusedDays before the report's refresh date
DROP VIEW IF EXISTS Copilot_Rule;
CREATE VIEW Copilot_Rule AS
WITH d(Rule, DefaultPriority, Title, Meaning) AS (VALUES
        ('seat-never-used',    2, 'Copilot seat never used',          'A Copilot seat with no use recorded in Microsoft''s usage report for its period (check first)'),
        ('seat-no-recent-use', 3, 'Copilot seat without recent use',  'A Copilot seat whose last recorded use is more than UnusedDays before the report''s refresh date (check first)')),
     s AS (SELECT lower(trim(Rule)) AS R, MIN(lower(trim(COALESCE(Enabled, '')))) AS En, MIN(trim(COALESCE(Priority, ''))) AS Pr
           FROM Setup_CopilotRule WHERE Rule IS NOT NULL AND trim(Rule) <> '' GROUP BY lower(trim(Rule)))
SELECT d.Rule AS Rule, d.Title AS Title, d.Meaning AS Meaning, d.DefaultPriority AS DefaultPriority,
       CASE WHEN s.En IN ('0', 'false', 'no', 'off', 'n') THEN 0 ELSE 1 END AS Enabled,
       CASE WHEN s.Pr IN ('1', '2', '3') THEN CAST(s.Pr AS INTEGER) ELSE d.DefaultPriority END AS Priority,
       CASE WHEN s.R IS NULL THEN 0 ELSE 1 END AS HasSetupRow,
       CASE WHEN s.En IN ('0', 'false', 'no', 'off', 'n') THEN 'Off' WHEN s.En = 'observe' THEN 'Observe' WHEN s.En IN ('1', 'true', 'yes', 'on', 'y') THEN 'On'
            WHEN d.Rule IN () THEN 'Observe' ELSE 'On' END AS Mode
FROM d LEFT JOIN s ON s.R = lower(d.Rule);

-- The findings: one row per person and rule, only for the rules that are switched on. Decision class is always "2 Check first" (the same label as Licence_Reclaim): the person may be on leave or
-- new, so the text says to ask before taking the seat back. Never "Certain". Seats of people on the licences pack's do-not-delete list (scope Licence or both) raise nothing. The engine's
-- exceptions (Setup_Exception) apply in Mgg_Action as for every pack. Extra columns after the eight of the contract: Decision, AsOfDate, LastUse, DaysSinceUse, ProductName, EntityLabel, Currency, YearlyValue, Mode (the rule's mode, so that the thin view below reads one table).
DROP VIEW IF EXISTS Copilot_ActionAll;
CREATE VIEW Copilot_ActionAll AS
WITH rl AS MATERIALIZED (SELECT Rule, Priority, Mode FROM Copilot_Rule WHERE Enabled = 1 AND Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'copilot' AND State = 'Not collected')),
     c AS (
        SELECT CASE State WHEN 'Never used' THEN 'seat-never-used' ELSE 'seat-no-recent-use' END AS Rule, lower(UserId) AS ObjectKey, MIN(PersonLabel) AS ObjectName,
               State AS State, MIN(AsOfDate) AS AsOfDate, MIN(ReportPeriod) AS ReportPeriod, MIN(LastUse) AS LastUse, MIN(DaysSinceUse) AS DaysSinceUse, MIN(ProductName) AS ProductName,
               MIN(EntityLabel) AS EntityLabel, MIN(Currency) AS Currency, MIN(YearlyValue) AS YearlyValue, MIN((SELECT NumValue FROM Copilot_Setting WHERE Setting = 'UnusedDays')) AS UnusedDays
        FROM Copilot_Seat WHERE State IN ('Never used', 'No recent use') AND Protected = 0 GROUP BY lower(UserId), State)
SELECT 'copilot' AS Pack, c.Rule AS Rule, rl.Priority AS Priority, 'User' AS ObjectType, c.ObjectKey AS ObjectKey, c.ObjectName AS ObjectName,
       CASE c.State WHEN 'Never used'
            THEN 'According to Microsoft''s usage report as of ' || c.AsOfDate || ', no use is recorded for this Copilot seat in the report''s period (' || COALESCE(c.ReportPeriod, 'period not given') || ').'
            ELSE 'According to Microsoft''s usage report as of ' || c.AsOfDate || ', the last recorded use of this Copilot seat is ' || c.LastUse || ', ' || c.DaysSinceUse || ' days before the report date (more than ' || c.UnusedDays || ' days).' END AS Detail,
       'Check first: the person may be on leave or new. Ask before taking the seat back; if the seat is not needed, remove the licence in the Microsoft 365 admin centre.' AS WhatToDo,
       '2 Check first' AS Decision, c.AsOfDate AS AsOfDate, c.LastUse AS LastUse, c.DaysSinceUse AS DaysSinceUse, c.ProductName AS ProductName, c.EntityLabel AS EntityLabel,
       c.Currency AS Currency, c.YearlyValue AS YearlyValue, rl.Mode AS Mode
FROM c JOIN rl ON rl.Rule = c.Rule;

-- The contract view (eight columns): the findings that need doing now, without the rules in observe mode.
DROP VIEW IF EXISTS Copilot_Action;
CREATE VIEW Copilot_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo, rt.Title AS RuleTitle
FROM Copilot_ActionAll AS a
LEFT JOIN Copilot_Rule AS rt ON rt.Rule = a.Rule
WHERE a.Mode <> 'Observe'
  -- an active exception (Setup_Exception) accepts the finding: not one to do, as in the engine's open list (Mgg_Action); it stays in <Prefix>_ActionAll and in the exception lists (round 16, ask 49)
  AND NOT EXISTS (SELECT 1 FROM Mgg_ExceptionActive AS e WHERE e.Pack = a.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = a.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = a.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND a.ObjectName LIKE e.LikePattern ESCAPE '\')));

-- The figures the sentences are made from, one row, with the numbers also as text with thousands separators (the same words in every front end). Tenant-level counts only.
--   MoneyText    the cost per year of the seats without recent use, '4,320 EUR' or '1,980 EUR and 500 USD'; empty when no such seat has a price
--   MoneyFigure  the same as a number when it is one currency, else empty;  MoneyCurrency its currency
--   UnusedPriced seats without recent use that have a price; UnusedUnpriced those that have none
--   AppsCompared, AppsDiffer  apps of Copilot_ByApp that could be compared with Microsoft's own count, and those that differ
DROP VIEW IF EXISTS Copilot_Figures;
CREATE VIEW Copilot_Figures AS
-- Each input is read ONCE (SQLite 3.54.1 expands a view or a common table expression again at every mention, and a page that reads this view twice, or Copilot_Status and Copilot_Verdict that read it, would pay twice):
-- Copilot_Totals (t), Copilot_TotalsByCurrency (c: one aggregate over its rows for the count of currencies, the first one, the figure, the priced seats and the text), Copilot_ByApp (b) and Copilot_UseAsOf (a), each mentioned once.
WITH t AS MATERIALIZED (SELECT * FROM Copilot_Totals),
     c AS MATERIALIZED (SELECT COUNT(CASE WHEN UnusedValue > 0 THEN 1 END) AS Cur, MIN(CASE WHEN UnusedValue > 0 THEN Currency END) AS Cur1, SUM(CASE WHEN UnusedValue > 0 THEN CAST(ROUND(UnusedValue) AS INTEGER) END) AS V1,
                       COALESCE(SUM(UnusedSeatsPriced), 0) AS Priced,
                       group_concat(CASE WHEN UnusedValue > 0 THEN (CASE WHEN CAST(ROUND(UnusedValue) AS INTEGER) < 1000 THEN CAST(CAST(ROUND(UnusedValue) AS INTEGER) AS TEXT) WHEN CAST(ROUND(UnusedValue) AS INTEGER) < 1000000 THEN CAST(CAST(ROUND(UnusedValue) AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(ROUND(UnusedValue) AS INTEGER) % 1000) WHEN CAST(ROUND(UnusedValue) AS INTEGER) < 1000000000 THEN CAST(CAST(ROUND(UnusedValue) AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(ROUND(UnusedValue) AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(ROUND(UnusedValue) AS INTEGER) % 1000) ELSE CAST(CAST(ROUND(UnusedValue) AS INTEGER) AS TEXT) END) || ' ' || Currency END, ' and ' ORDER BY Currency) AS Txt
                  FROM Copilot_TotalsByCurrency),
     b AS MATERIALIZED (SELECT COALESCE(SUM(Differs <> 'Not compared'), 0) AS Compared, COALESCE(SUM(Differs = 'Differs'), 0) AS Differ, MIN(SummaryAsOf) AS SummaryAsOf FROM Copilot_ByApp),
     a AS MATERIALIZED (SELECT CollectedDate FROM Copilot_UseAsOf),
     i AS (SELECT t.Seats AS Seats, t.Used AS Used, t.NoRecentUse AS NoRecentUse, t.NeverUsed AS NeverUsed, t.NotKnown AS NotKnown, t.NoRecentUse + t.NeverUsed AS UnusedSeats,
                  t.InReportNoSeat AS InReportNoSeat, t.SeatsNoPrice AS SeatsNoPrice, t.AsOfDate AS AsOfDate, t.ReportPeriod AS ReportPeriod, t.ReportState AS ReportState, t.UnusedDays AS UnusedDays,
                  c.Priced AS UnusedPriced, t.UnusedNoPrice AS UnusedUnpriced, c.Txt AS MoneyText, CASE WHEN c.Cur = 1 THEN c.V1 END AS MoneyFigure, CASE WHEN c.Cur = 1 THEN c.Cur1 END AS MoneyCurrency,
                  c.Cur AS MoneyCurrencies, b.Compared AS AppsCompared, b.Differ AS AppsDiffer, b.SummaryAsOf AS SummaryAsOf, a.CollectedDate AS CollectedDate,
                  CASE WHEN a.CollectedDate IS NOT NULL AND t.AsOfDate IS NOT NULL THEN MAX(0, CAST(julianday(a.CollectedDate) - julianday(t.AsOfDate) AS INTEGER)) END AS AgeAtCollection
           FROM t, c, b, a)
SELECT i.*, (CASE WHEN CAST(Seats AS INTEGER) < 1000 THEN CAST(CAST(Seats AS INTEGER) AS TEXT) WHEN CAST(Seats AS INTEGER) < 1000000 THEN CAST(CAST(Seats AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(Seats AS INTEGER) % 1000) WHEN CAST(Seats AS INTEGER) < 1000000000 THEN CAST(CAST(Seats AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(Seats AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(Seats AS INTEGER) % 1000) ELSE CAST(CAST(Seats AS INTEGER) AS TEXT) END) AS SeatsT, (CASE WHEN CAST(Used AS INTEGER) < 1000 THEN CAST(CAST(Used AS INTEGER) AS TEXT) WHEN CAST(Used AS INTEGER) < 1000000 THEN CAST(CAST(Used AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(Used AS INTEGER) % 1000) WHEN CAST(Used AS INTEGER) < 1000000000 THEN CAST(CAST(Used AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(Used AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(Used AS INTEGER) % 1000) ELSE CAST(CAST(Used AS INTEGER) AS TEXT) END) AS UsedT, (CASE WHEN CAST(NoRecentUse AS INTEGER) < 1000 THEN CAST(CAST(NoRecentUse AS INTEGER) AS TEXT) WHEN CAST(NoRecentUse AS INTEGER) < 1000000 THEN CAST(CAST(NoRecentUse AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(NoRecentUse AS INTEGER) % 1000) WHEN CAST(NoRecentUse AS INTEGER) < 1000000000 THEN CAST(CAST(NoRecentUse AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(NoRecentUse AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(NoRecentUse AS INTEGER) % 1000) ELSE CAST(CAST(NoRecentUse AS INTEGER) AS TEXT) END) AS NoRecentUseT, (CASE WHEN CAST(NeverUsed AS INTEGER) < 1000 THEN CAST(CAST(NeverUsed AS INTEGER) AS TEXT) WHEN CAST(NeverUsed AS INTEGER) < 1000000 THEN CAST(CAST(NeverUsed AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(NeverUsed AS INTEGER) % 1000) WHEN CAST(NeverUsed AS INTEGER) < 1000000000 THEN CAST(CAST(NeverUsed AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(NeverUsed AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(NeverUsed AS INTEGER) % 1000) ELSE CAST(CAST(NeverUsed AS INTEGER) AS TEXT) END) AS NeverUsedT, (CASE WHEN CAST(NotKnown AS INTEGER) < 1000 THEN CAST(CAST(NotKnown AS INTEGER) AS TEXT) WHEN CAST(NotKnown AS INTEGER) < 1000000 THEN CAST(CAST(NotKnown AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(NotKnown AS INTEGER) % 1000) WHEN CAST(NotKnown AS INTEGER) < 1000000000 THEN CAST(CAST(NotKnown AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(NotKnown AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(NotKnown AS INTEGER) % 1000) ELSE CAST(CAST(NotKnown AS INTEGER) AS TEXT) END) AS NotKnownT, (CASE WHEN CAST(UnusedSeats AS INTEGER) < 1000 THEN CAST(CAST(UnusedSeats AS INTEGER) AS TEXT) WHEN CAST(UnusedSeats AS INTEGER) < 1000000 THEN CAST(CAST(UnusedSeats AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(UnusedSeats AS INTEGER) % 1000) WHEN CAST(UnusedSeats AS INTEGER) < 1000000000 THEN CAST(CAST(UnusedSeats AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(UnusedSeats AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(UnusedSeats AS INTEGER) % 1000) ELSE CAST(CAST(UnusedSeats AS INTEGER) AS TEXT) END) AS UnusedSeatsT,
       (CASE WHEN CAST(InReportNoSeat AS INTEGER) < 1000 THEN CAST(CAST(InReportNoSeat AS INTEGER) AS TEXT) WHEN CAST(InReportNoSeat AS INTEGER) < 1000000 THEN CAST(CAST(InReportNoSeat AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(InReportNoSeat AS INTEGER) % 1000) WHEN CAST(InReportNoSeat AS INTEGER) < 1000000000 THEN CAST(CAST(InReportNoSeat AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(InReportNoSeat AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(InReportNoSeat AS INTEGER) % 1000) ELSE CAST(CAST(InReportNoSeat AS INTEGER) AS TEXT) END) AS InReportNoSeatT, (CASE WHEN CAST(UnusedUnpriced AS INTEGER) < 1000 THEN CAST(CAST(UnusedUnpriced AS INTEGER) AS TEXT) WHEN CAST(UnusedUnpriced AS INTEGER) < 1000000 THEN CAST(CAST(UnusedUnpriced AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(UnusedUnpriced AS INTEGER) % 1000) WHEN CAST(UnusedUnpriced AS INTEGER) < 1000000000 THEN CAST(CAST(UnusedUnpriced AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(UnusedUnpriced AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(UnusedUnpriced AS INTEGER) % 1000) ELSE CAST(CAST(UnusedUnpriced AS INTEGER) AS TEXT) END) AS UnusedUnpricedT, (CASE WHEN CAST(UnusedDays AS INTEGER) < 1000 THEN CAST(CAST(UnusedDays AS INTEGER) AS TEXT) WHEN CAST(UnusedDays AS INTEGER) < 1000000 THEN CAST(CAST(UnusedDays AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(UnusedDays AS INTEGER) % 1000) WHEN CAST(UnusedDays AS INTEGER) < 1000000000 THEN CAST(CAST(UnusedDays AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(UnusedDays AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(UnusedDays AS INTEGER) % 1000) ELSE CAST(CAST(UnusedDays AS INTEGER) AS TEXT) END) AS UnusedDaysT, (CASE WHEN CAST(AppsDiffer AS INTEGER) < 1000 THEN CAST(CAST(AppsDiffer AS INTEGER) AS TEXT) WHEN CAST(AppsDiffer AS INTEGER) < 1000000 THEN CAST(CAST(AppsDiffer AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(AppsDiffer AS INTEGER) % 1000) WHEN CAST(AppsDiffer AS INTEGER) < 1000000000 THEN CAST(CAST(AppsDiffer AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(AppsDiffer AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(AppsDiffer AS INTEGER) % 1000) ELSE CAST(CAST(AppsDiffer AS INTEGER) AS TEXT) END) AS AppsDifferT, (CASE WHEN CAST(AppsCompared AS INTEGER) < 1000 THEN CAST(CAST(AppsCompared AS INTEGER) AS TEXT) WHEN CAST(AppsCompared AS INTEGER) < 1000000 THEN CAST(CAST(AppsCompared AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(AppsCompared AS INTEGER) % 1000) WHEN CAST(AppsCompared AS INTEGER) < 1000000000 THEN CAST(CAST(AppsCompared AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(AppsCompared AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(AppsCompared AS INTEGER) % 1000) ELSE CAST(CAST(AppsCompared AS INTEGER) AS TEXT) END) AS AppsComparedT
FROM i;

-- One sentence for the store, in the same words on every front end. Verdict 'use'. Columns: Pack, Verdict, Sentence, State (good, warn, crit or neutral), Ord, and the figures it is made from.
--   good    every seat shows a recorded use      warn  a seat has no recent use, never used, or is not in the report      crit  no seat with a known state shows a use      neutral  nothing to judge yet
DROP VIEW IF EXISTS Copilot_Verdict;
CREATE VIEW Copilot_Verdict AS
WITH nc AS MATERIALIZED (SELECT (NOT EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'graph-licenses' AND Status = 'Complete') OR NOT EXISTS (SELECT 1 FROM "Load" WHERE Feed = 'graph-user-licenses' AND Status = 'Complete')) AS N)
SELECT 'copilot' AS Pack, 'use' AS Verdict,
       CASE
         WHEN nc.N THEN 'Copilot seats not collected: the licences the tenant bought or the licences held by users were not read, so no seat can be counted.'
         WHEN f.Seats = 0 AND f.ReportState = 'None' THEN 'No Copilot seat was found in the licence data, and Microsoft''s usage report has not been collected yet.'
         WHEN f.Seats = 0 THEN 'No Copilot seat was found in the licence data.'
              || CASE WHEN f.InReportNoSeat > 0 THEN ' Microsoft''s usage report as of ' || f.AsOfDate || ' lists ' || f.InReportNoSeatT || CASE WHEN f.InReportNoSeat = 1 THEN ' licence holder' ELSE ' licence holders' END || ' with no seat found in the licence data.' ELSE '' END
         WHEN f.ReportState = 'None' THEN f.SeatsT || CASE WHEN f.Seats = 1 THEN ' Copilot seat was found in the licence data; Microsoft''s usage report has not been collected yet, so its use is not known.'
                                                           ELSE ' Copilot seats were found in the licence data; Microsoft''s usage report has not been collected yet, so their use is not known.' END
         WHEN f.ReportState = 'Concealed' THEN 'Microsoft''s usage report as of ' || f.AsOfDate || ' conceals user names, so it cannot be matched to the ' || f.SeatsT || CASE WHEN f.Seats = 1 THEN ' Copilot seat' ELSE ' Copilot seats' END
                                               || '. Show user names in the report settings of the Microsoft 365 admin centre to see their use.'
         ELSE f.UsedT || ' of ' || f.SeatsT || ' Copilot ' || CASE WHEN f.Seats = 1 THEN 'seat shows' ELSE 'seats show' END || ' a recorded use in the last ' || f.UnusedDaysT || CASE WHEN f.UnusedDays = 1 THEN ' day' ELSE ' days' END
              || ', according to Microsoft''s usage report as of ' || f.AsOfDate || '.'
              || CASE WHEN f.UnusedSeats = 0 THEN '' ELSE
                   CASE WHEN f.NeverUsed > 0 THEN ' ' || f.NeverUsedT || CASE WHEN f.NeverUsed = 1 THEN ' has' ELSE ' have' END || ' never been used' ELSE '' END
                   || CASE WHEN f.UnusedPriced = 0
                           THEN CASE WHEN f.NeverUsed > 0 THEN '.' ELSE '' END || ' No price is set for Copilot, so what the ' || CASE WHEN f.UnusedSeats = 1 THEN 'seat' ELSE 'seats' END || ' without recent use cost is not known.'
                           ELSE CASE WHEN f.NeverUsed > 0 THEN '; ' || CASE WHEN f.UnusedSeats = 1 THEN 'the seat' ELSE 'together the seats' END
                                     ELSE ' ' || CASE WHEN f.UnusedSeats = 1 THEN 'The seat' ELSE 'The seats' END END
                                || ' without recent use ' || CASE WHEN f.UnusedSeats = 1 THEN 'costs ' ELSE 'cost ' END || f.MoneyText || ' per year'
                                || CASE WHEN f.UnusedUnpriced > 0 THEN '; ' || f.UnusedUnpricedT || CASE WHEN f.UnusedUnpriced = 1 THEN ' seat has no price and is' ELSE ' seats have no price and are' END || ' not counted' ELSE '' END || '.' END
                 END
              || CASE WHEN f.NotKnown > 0 THEN ' ' || f.NotKnownT || CASE WHEN f.NotKnown = 1 THEN ' seat is not in the report, so its use is not known.' ELSE ' seats are not in the report, so their use is not known.' END ELSE '' END
       END AS Sentence,
       CASE WHEN nc.N OR f.Seats = 0 OR f.ReportState <> 'Present' THEN 'neutral'
            WHEN f.Seats = f.NotKnown THEN 'neutral'
            WHEN f.Used = 0 AND f.UnusedSeats > 0 THEN 'crit'
            WHEN f.UnusedSeats > 0 OR f.NotKnown > 0 THEN 'warn'
            ELSE 'good' END AS State,
       1 AS Ord,
       CASE WHEN nc.N THEN NULL ELSE f.Seats END AS Seats, CASE WHEN nc.N OR f.ReportState = 'None' THEN NULL ELSE f.Used END AS Used, CASE WHEN nc.N OR f.ReportState = 'None' THEN NULL ELSE f.NoRecentUse END AS NoRecentUse, CASE WHEN nc.N OR f.ReportState = 'None' THEN NULL ELSE f.NeverUsed END AS NeverUsed, CASE WHEN nc.N THEN NULL ELSE f.NotKnown END AS NotKnown, CASE WHEN nc.N OR f.ReportState = 'None' THEN NULL ELSE f.InReportNoSeat END AS InReportNoSeat, f.UnusedDays AS UnusedDays,
       f.AsOfDate AS AsOfDate, f.ReportPeriod AS ReportPeriod, f.MoneyFigure AS UnusedPerYear, f.MoneyCurrency AS Currency, f.MoneyText AS UnusedPerYearText
FROM Copilot_Figures f CROSS JOIN nc;

-- The same facts as one row per topic, for a status page or a notification: Pack, Topic, Title, Sentence, State (good, warn, crit or neutral), Figure, Unit, Note, Ord.
-- Topics: seats, used, no-recent-use, never-used, unused-cost, not-known, by-app, data-age. A figure that cannot be told (no report, concealed names, nothing to measure) is empty, never 0, and the
-- sentence says why. No threshold and no wording is anywhere else: panels and exports read this view and Copilot_Verdict.
DROP VIEW IF EXISTS Copilot_Status;
CREATE VIEW Copilot_Status AS
-- One row (w) read ONCE, cross-joined with the eight row numbers: SQLite 3.54.1 expands a common table expression again at every mention and refuses
-- a view that mentions a heavy one eight times ("VIEWs and/or subqueries nested too deep"). A Grafana data source brings its own SQLite.
WITH w AS MATERIALIZED (
        SELECT f.*, CASE WHEN f.Seats = 0 THEN 'noseats' WHEN f.ReportState = 'None' THEN 'noreport' WHEN f.ReportState = 'Concealed' THEN 'concealed' ELSE 'ok' END AS Kind,
               CASE WHEN f.Seats = 0 THEN 'No Copilot seat was found in the licence data, so there is nothing to measure.'
                    WHEN f.ReportState = 'None' THEN 'Not known: Microsoft''s usage report has not been collected yet.'
                    WHEN f.ReportState = 'Concealed' THEN 'Not known: Microsoft''s usage report as of ' || f.AsOfDate || ' conceals user names, so it cannot be matched to the seats.' END AS Why,
               nc.N AS PriceRowsNoCurrency
        FROM Copilot_Figures f CROSS JOIN (SELECT COUNT(*) AS N FROM Setup_LicencePrice
                                           WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND YearlyPrice IS NOT NULL
                           AND trim(YearlyPrice) GLOB '*[0-9]*' AND trim(YearlyPrice) NOT GLOB '*[^0-9.]*'
                           AND length(trim(YearlyPrice)) - length(replace(trim(YearlyPrice), '.', '')) <= 1
                           AND NULLIF(upper(trim(Currency)), '') IS NULL) nc),
     r(RowNo) AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8)),
     pk AS MATERIALIZED (SELECT Feed, Tables, Collected FROM Mgg_PackFreshness WHERE Pack = 'copilot' AND Feed IS NOT NULL),
     s AS MATERIALIZED (SELECT 'copilot' AS Pack,
       CASE r.RowNo
  WHEN 1 THEN 'seats'
  WHEN 2 THEN 'used'
  WHEN 3 THEN 'no-recent-use'
  WHEN 4 THEN 'never-used'
  WHEN 5 THEN 'unused-cost'
  WHEN 6 THEN 'not-known'
  WHEN 7 THEN 'by-app'
  WHEN 8 THEN 'data-age'
 END AS Topic,
       CASE r.RowNo
  WHEN 1 THEN 'Copilot seats'
  WHEN 2 THEN 'Seats with a recorded use'
  WHEN 3 THEN 'Seats without recent use'
  WHEN 4 THEN 'Seats never used'
  WHEN 5 THEN 'Cost of seats without recent use'
  WHEN 6 THEN 'Seats not known'
  WHEN 7 THEN 'Per-app counts against Microsoft''s own'
  WHEN 8 THEN 'Age of the usage report'
 END AS Title,
       CASE r.RowNo
  WHEN 1 THEN CASE
  WHEN Seats = 0 THEN 'No Copilot seat was found in the licence data.' ELSE SeatsT || CASE
  WHEN Seats = 1 THEN ' Copilot seat was' ELSE ' Copilot seats were' END || ' found in the licence data.' END
  WHEN 2 THEN CASE
  WHEN Kind <> 'ok' THEN Why
            ELSE UsedT || CASE
  WHEN Used = 1 THEN ' Copilot seat shows' ELSE ' Copilot seats show' END || ' a recorded use in the last ' || UnusedDaysT || CASE
  WHEN UnusedDays = 1 THEN ' day' ELSE ' days' END || ', according to Microsoft''s usage report as of ' || AsOfDate || '.' END
  WHEN 3 THEN CASE
  WHEN Kind <> 'ok' THEN Why
            ELSE NoRecentUseT || CASE
  WHEN NoRecentUse = 1 THEN ' Copilot seat has' ELSE ' Copilot seats have' END || ' a last recorded use more than ' || UnusedDaysT || CASE
  WHEN UnusedDays = 1 THEN ' day' ELSE ' days' END || ' before the report date, according to Microsoft''s usage report as of ' || AsOfDate || '.' END
  WHEN 4 THEN CASE
  WHEN Kind <> 'ok' THEN Why
            ELSE NeverUsedT || CASE
  WHEN NeverUsed = 1 THEN ' Copilot seat has' ELSE ' Copilot seats have' END || ' no use recorded in Microsoft''s usage report as of ' || AsOfDate || ' (report period ' || COALESCE(ReportPeriod, 'not given') || ').' END
  WHEN 5 THEN CASE
  WHEN Kind <> 'ok' THEN Why
           
  WHEN UnusedSeats = 0 THEN 'No Copilot seat is without recent use, according to Microsoft''s usage report as of ' || AsOfDate || '.'
           
  WHEN UnusedPriced = 0 THEN 'No price is set for Copilot, so what the ' || CASE
  WHEN UnusedSeats = 1 THEN 'seat' ELSE UnusedSeatsT || ' seats' END || ' without recent use cost is not known.'
            ELSE 'The ' || CASE
  WHEN UnusedSeats = 1 THEN 'seat' ELSE UnusedSeatsT || ' seats' END || ' without recent use ' || CASE
  WHEN UnusedSeats = 1 THEN 'costs ' ELSE 'cost ' END || MoneyText || ' per year, according to Microsoft''s usage report as of ' || AsOfDate || '.' END
  WHEN 6 THEN CASE
  WHEN Kind = 'noseats' THEN Why
  WHEN Kind = 'noreport' THEN Why
  WHEN Kind = 'concealed' THEN Why
           
  WHEN NotKnown = 0 THEN 'Every Copilot seat has a row in Microsoft''s usage report as of ' || AsOfDate || '.'
            ELSE NotKnownT || CASE
  WHEN NotKnown = 1 THEN ' Copilot seat has' ELSE ' Copilot seats have' END || ' no row in Microsoft''s usage report as of ' || AsOfDate || ', so ' || CASE
  WHEN NotKnown = 1 THEN 'its use' ELSE 'their use' END || ' is not known.' END
  WHEN 7 THEN CASE
  WHEN Kind <> 'ok' THEN Why
           
  WHEN AppsCompared = 0 THEN 'Microsoft''s own per-app counts are not available (the summary report has not been collected, or the group is too small to show), so the seats are not compared.'
           
  WHEN AppsDiffer = 0 THEN 'For all ' || AppsComparedT || ' apps compared, the seats with a recorded use equal Microsoft''s own count in its summary report as of ' || SummaryAsOf || '.'
            ELSE 'For ' || AppsDifferT || ' of ' || AppsComparedT || ' apps, the seats with a recorded use differ from Microsoft''s own count in its summary report as of ' || SummaryAsOf || '.' END
  WHEN 8 THEN CASE
  WHEN ReportState = 'None' AND AsOfDate IS NULL THEN 'Microsoft''s usage report has not been collected yet.'
           
  WHEN AgeAtCollection IS NULL THEN 'Microsoft''s usage report is as of ' || AsOfDate || '.'
            ELSE 'Microsoft''s usage report is as of ' || AsOfDate || '; it was collected on ' || CollectedDate || ', ' || (CASE
  WHEN CAST(AgeAtCollection AS INTEGER) < 1000 THEN CAST(CAST(AgeAtCollection AS INTEGER) AS TEXT)
  WHEN CAST(AgeAtCollection AS INTEGER) < 1000000 THEN CAST(CAST(AgeAtCollection AS INTEGER) / 1000 AS TEXT) || ',' || printf('%03d', CAST(AgeAtCollection AS INTEGER) % 1000)
  WHEN CAST(AgeAtCollection AS INTEGER) < 1000000000 THEN CAST(CAST(AgeAtCollection AS INTEGER) / 1000000 AS TEXT) || ',' || printf('%03d', (CAST(AgeAtCollection AS INTEGER) / 1000) % 1000) || ',' || printf('%03d', CAST(AgeAtCollection AS INTEGER) % 1000) ELSE CAST(CAST(AgeAtCollection AS INTEGER) AS TEXT) END) || CASE
  WHEN AgeAtCollection = 1 THEN ' day' ELSE ' days' END || ' later.' END
 END || CASE WHEN r.RowNo = 5 AND PriceRowsNoCurrency > 0 THEN ' ' || PriceRowsNoCurrency || CASE WHEN PriceRowsNoCurrency = 1 THEN ' price row' ELSE ' price rows' END || ' without a currency left out, not used.' ELSE '' END AS Sentence,
       CASE r.RowNo
  WHEN 1 THEN 'neutral'
  WHEN 2 THEN CASE
  WHEN Kind = 'ok' AND Used > 0 THEN 'good' ELSE 'neutral' END
  WHEN 3 THEN CASE
  WHEN Kind <> 'ok' THEN 'neutral'
  WHEN NoRecentUse > 0 THEN 'warn' ELSE 'good' END
  WHEN 4 THEN CASE
  WHEN Kind <> 'ok' THEN 'neutral'
  WHEN NeverUsed > 0 THEN 'warn' ELSE 'good' END
  WHEN 5 THEN CASE
  WHEN Kind <> 'ok' THEN 'neutral'
  WHEN UnusedSeats = 0 THEN 'good'
  WHEN UnusedPriced = 0 THEN 'neutral' ELSE 'warn' END
  WHEN 6 THEN CASE
  WHEN Kind <> 'ok' THEN 'neutral'
  WHEN NotKnown > 0 THEN 'warn' ELSE 'good' END
  WHEN 7 THEN 'neutral'
  WHEN 8 THEN 'neutral'
 END AS State,
       CASE r.RowNo
  WHEN 1 THEN Seats
  WHEN 2 THEN CASE
  WHEN Kind = 'ok' THEN Used END
  WHEN 3 THEN CASE
  WHEN Kind = 'ok' THEN NoRecentUse END
  WHEN 4 THEN CASE
  WHEN Kind = 'ok' THEN NeverUsed END
  WHEN 5 THEN CASE
  WHEN Kind = 'ok' AND UnusedSeats > 0 AND MoneyCurrencies = 1 THEN MoneyFigure END
  WHEN 6 THEN CASE
  WHEN Kind = 'ok' THEN NotKnown END
  WHEN 7 THEN CASE
  WHEN Kind = 'ok' AND AppsCompared > 0 THEN AppsDiffer END
  WHEN 8 THEN AgeAtCollection
 END AS Figure,
       CASE r.RowNo
  WHEN 1 THEN 'seats'
  WHEN 2 THEN 'seats'
  WHEN 3 THEN 'seats'
  WHEN 4 THEN 'seats'
  WHEN 5 THEN CASE
  WHEN Kind = 'ok' AND UnusedSeats > 0 AND MoneyCurrencies = 1 THEN MoneyCurrency || ' per year'
  WHEN Kind = 'ok' AND MoneyCurrencies > 1 THEN 'several currencies' ELSE 'money per year' END
  WHEN 6 THEN 'seats'
  WHEN 7 THEN 'apps differing'
  WHEN 8 THEN 'days'
 END AS Unit,
       CASE r.RowNo
  WHEN 1 THEN COALESCE('Licence products counted: ' || (SELECT group_concat(ProductName, ', ') FROM Copilot_Product) || '.', 'No licence product matches the setting CopilotProductPattern.')
  WHEN 2 THEN 'Used means the last recorded use is at most ' || UnusedDaysT || CASE
  WHEN UnusedDays = 1 THEN ' day' ELSE ' days' END || ' before the report''s refresh date (setting UnusedDays).'
  WHEN 3 THEN 'Check first: the person may be on leave or new. The state describes the seat, not the person.'
  WHEN 4 THEN 'Never used means no date in the report''s period; a use before the period is not in the report. Check first: the person may be on leave or new.'
  WHEN 5 THEN CASE
  WHEN Kind = 'ok' AND UnusedUnpriced > 0 AND UnusedPriced > 0 THEN UnusedUnpricedT || CASE
  WHEN UnusedUnpriced = 1 THEN ' seat has no price and is' ELSE ' seats have no price and are' END || ' not counted.'
            ELSE 'The seats without recent use are those with No recent use and Never used; the price is the licence price in force from the licences pack.' END
  WHEN 6 THEN CASE
  WHEN InReportNoSeat > 0 THEN InReportNoSeatT || CASE
  WHEN InReportNoSeat = 1 THEN ' licence holder is' ELSE ' licence holders are' END || ' in the report with no seat found in the licence data.'
            ELSE 'No licence holder of the report is without a seat in the licence data.' END
  WHEN 7 THEN 'Microsoft counts every user it knows over the report period; the seats count the holders found in the licence data. A difference is a reason to look, not an error.'
  WHEN 8 THEN 'Every state is measured against the report''s own refresh date, never against today: Microsoft''s usage reports are days behind.'
 END AS Note,
       r.RowNo AS Ord
FROM r CROSS JOIN w),
     tf(Topic, Feed, IsMain) AS (VALUES ('seats', 'graph-licenses', 1), ('seats', 'graph-user-licenses', 1), ('used', 'graph-licenses', 1), ('used', 'graph-user-licenses', 1), ('used', 'graph-report-copilot-usage-user-detail', 1), ('never-used', 'graph-licenses', 1), ('never-used', 'graph-user-licenses', 1), ('never-used', 'graph-report-copilot-usage-user-detail', 1), ('no-recent-use', 'graph-licenses', 1), ('no-recent-use', 'graph-user-licenses', 1), ('no-recent-use', 'graph-report-copilot-usage-user-detail', 1), ('not-known', 'graph-licenses', 1), ('not-known', 'graph-user-licenses', 1), ('not-known', 'graph-report-copilot-usage-user-detail', 1), ('unused-cost', 'graph-licenses', 1), ('unused-cost', 'graph-user-licenses', 1), ('unused-cost', 'graph-report-copilot-usage-user-detail', 1), ('by-app', 'graph-licenses', 1), ('by-app', 'graph-user-licenses', 1), ('by-app', 'graph-report-copilot-usage-user-detail', 1), ('by-app', 'graph-report-copilot-user-count-summary', 1)),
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

-- ===== Status, verdict and pack status (the trio every pack carries: docs\reports.md, "Status and verdict views") =====

-- One row: how current the data behind the copilot pack is and whether the customer setup it reads is filled, in the shape of Licence_PackStatus (money). From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness: the time that counts for "data as of" is the END of the newest complete load (Feed_DataFreshness.LastCompleteEndedUtc).
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc, FeedCount, FeedsNotFresh, FeedsNeverCompleted, DataAsOfSentence   as in Licence_PackStatus (a feed that never completed is counted, named, and never read as fresh)
--   Currencies, MoneyNote, PriceRowsNoCurrency, PriceRowsNote   the currencies of the usable prices and the sentence a page says; NULL currencies and a sentence saying that no money is shown while no usable price exists
--   SetupCount, SetupFilled, HasSetup, SetupNote   the customer setup tables this pack reads that the customer is expected to fill: how many, how many hold a row, 1 when at least one does, and the sentence ('Not set up: ...' names the empty ones; 'No customer setup is needed for this pack.' without any)
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS Copilot_PackStatus;
CREATE VIEW Copilot_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'copilot' AND p.Feed IS NOT NULL),
     a AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN State <> 'Fresh' THEN 1 ELSE 0 END), 0) AS K, MIN(E) AS O, MAX(E) AS W, COUNT(E) AS Done, COALESCE(SUM(CASE WHEN E IS NULL AND C = 'partial' THEN 1 ELSE 0 END), 0) AS Part FROM f),
     o AS MATERIALIZED (SELECT MIN(Feed) AS Feed FROM f WHERE E = (SELECT O FROM a)),
     nv AS MATERIALIZED (SELECT group_concat(Feed, ', ' ORDER BY Feed) AS Names FROM (SELECT Feed FROM f WHERE E IS NULL AND C <> 'partial' ORDER BY Feed LIMIT 3)),
     cu AS MATERIALIZED (SELECT group_concat(C, ', ' ORDER BY C) AS Cur FROM (SELECT DISTINCT Currency AS C FROM Copilot_Price WHERE Currency IS NOT NULL AND trim(Currency) <> '')),
     nc AS MATERIALIZED (SELECT (SELECT COUNT(*) FROM Setup_LicencePrice
                         WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND YearlyPrice IS NOT NULL
                           AND trim(YearlyPrice) GLOB '*[0-9]*' AND trim(YearlyPrice) NOT GLOB '*[^0-9.]*'
                           AND length(trim(YearlyPrice)) - length(replace(trim(YearlyPrice), '.', '')) <= 1
                           AND NULLIF(upper(trim(Currency)), '') IS NULL) AS N),
     st AS MATERIALIZED (SELECT 'LicencePrice' AS Name, (SELECT COUNT(*) FROM Setup_LicencePrice WHERE NULLIF(trim(SkuPartNumber), '') IS NOT NULL) > 0 AS Filled),
     su AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(Filled), 0) AS F, group_concat(CASE WHEN Filled = 0 THEN Name END, ', ' ORDER BY Name) AS Empty, group_concat(CASE WHEN Filled = 1 THEN Name END, ', ' ORDER BY Name) AS Done FROM st)
SELECT a.O AS OldestCompleteUtc, o.Feed AS OldestFeed, a.W AS NewestCompleteUtc, a.N AS FeedCount, a.K AS FeedsNotFresh, a.N - a.Done - a.Part AS FeedsNeverCompleted,
       CASE WHEN a.N = 0 THEN 'No source is registered for this pack, so nothing has been collected.'
            WHEN a.Done = 0 AND a.Part > 0 THEN 'Nothing has been collected completely yet: ' || a.Part || CASE WHEN a.Part = 1 THEN ' source has' ELSE ' sources have' END || ' been loaded in part only' || CASE WHEN a.N > a.Part THEN ', ' || (a.N - a.Part) || ' never loaded' ELSE '' END || '.'
            WHEN a.Done = 0 THEN 'Nothing has been collected yet: ' || CASE WHEN a.N = 1 THEN 'the only source has' ELSE 'none of the ' || a.N || ' sources has' END || ' completed a load.'
            ELSE CASE WHEN a.N - a.Done - a.Part > 0 THEN (a.N - a.Done - a.Part) || CASE WHEN a.N - a.Done - a.Part = 1 THEN ' source' ELSE ' sources' END || ' never loaded: ' || nv.Names || CASE WHEN a.N - a.Done - a.Part > 3 THEN ' and ' || (a.N - a.Done - a.Part - 3) || ' more' ELSE '' END || '. ' ELSE '' END || CASE WHEN a.Part > 0 THEN a.Part || CASE WHEN a.Part = 1 THEN ' source' ELSE ' sources' END || ' loaded in part only. ' ELSE '' END || CASE WHEN a.N > a.Done THEN 'Oldest loaded source: ' ELSE 'Oldest source: ' END || o.Feed || ', ' || substr(replace(a.O, 'T', ' '), 1, 16) || ' UTC. '
                 || CASE WHEN a.K = 0 THEN CASE WHEN a.N = 1 THEN 'The only source is fresh.' ELSE 'All ' || a.N || ' sources are fresh.' END
                         ELSE a.K || ' of ' || a.N || CASE WHEN a.N = 1 THEN ' source' ELSE ' sources' END || CASE WHEN a.K = 1 THEN ' is' ELSE ' are' END || ' not fresh.' END END AS DataAsOfSentence,
       cu.Cur AS Currencies,
       CASE WHEN cu.Cur IS NULL THEN 'No prices are loaded (the setup table LicencePrice), so no money is shown'
            ELSE 'Money in ' || cu.Cur || ' at price table prices' END
       || CASE WHEN nc.N > 0 THEN '. ' || nc.N || CASE WHEN nc.N = 1 THEN ' price row' ELSE ' price rows' END || ' without a currency left out, not used' ELSE '' END AS MoneyNote,
       nc.N AS PriceRowsNoCurrency,
       CASE WHEN nc.N > 0 THEN nc.N || CASE WHEN nc.N = 1 THEN ' price row' ELSE ' price rows' END || ' without a currency left out, not used' ELSE '' END AS PriceRowsNote,
       su.N AS SetupCount, su.F AS SetupFilled, CASE WHEN su.F > 0 THEN 1 ELSE 0 END AS HasSetup,
       CASE WHEN su.N = 0 THEN 'No customer setup is needed for this pack.'
            WHEN su.F = 0 THEN 'Not set up: ' || su.Empty || '.'
            WHEN su.F = su.N THEN 'Set up: ' || su.Done || '.'
            ELSE 'Set up: ' || su.Done || '. Not set up: ' || su.Empty || '.' END AS SetupNote,
       a.Part AS FeedsPartial
FROM a CROSS JOIN o CROSS JOIN nv CROSS JOIN cu CROSS JOIN nc CROSS JOIN su;
