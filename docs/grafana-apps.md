# Grafana dashboards: app registrations and service principals

`reports\apps\grafana\` holds eight Grafana dashboards, one per question, over the views of the apps report
(`reports\apps\views.sql`, rules in `docs\field-guide\report-apps.md`). The engine only collects; the dashboards only read views.

**Not rendered yet.** These dashboards have not been opened in Grafana: there was no Grafana to open them in. What was checked is
the JSON (it parses, uids, tag strip, data links) and that every panel query runs on fixture stores (`tests\Test-AppDashboards.ps1`). Colours, bar and donut layout, the hidden `AppId` columns and the data links
from bar charts follow the licence pages; these pages have not been looked at in Grafana.

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Dashboard schema version 39, core panels only (stat, bar chart, donut, time series, table, text). |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The only plugin needed. Data source options as in `docs\grafana-licences.md` (read-only, `temp_store(2)`). |
| The apps report in the store | `reports\apps\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report apps` |
| Feeds | `graph-applications`, `graph-service-principals`, `graph-application-owners`, `graph-service-principal-owners`, `graph-app-role-assignments`, `graph-oauth2-grants`, `graph-directory-role-assignments`; optional: `graph-app-signin-activity` | Each with at least one complete load. |

## Import

1. **Dashboards** > **New** > **Import**, upload each `apps-*.json` (or all eight through a provisioning folder).
2. Pick the SQLite data source in **Data source** on any page; the strip carries the choice to the other pages.
3. The strip lists the dashboards tagged `mgg-apps`. The titles start with a number to keep the pages in order.

## Variables

| Variable | Pages | What it does |
|---|---|---|
| `ds` Data source | all | Which SQLite data source the panels read. |
| `origin` Origin | 1, 2, 3, 4, 5 | This tenant, Other tenant, Microsoft first-party, Unknown (`App_Inventory.Origin`). **Opens on This tenant**; tick All to see everything. The Microsoft list is your file `MicrosoftTenant`. |
| `class` Permission class | 4 | The classes in use (`App_Permission`, `App_PermissionRequested`, `App_DirectoryRole`). Default All. Your own class names appear when your `PermissionClass` file uses them. |
| `application` Application | 2, 3, 4, 5, 6 | Pick applications by name (first 1,000 of the chosen origin); default All. All is a marker value, not a list of every id, so it stays fast at large size. |
| `lookup_origin`, `app` | 8 | The Look-up lists applications of any origin by default; `app` is one application. |

## The pages

Each page has the question as its description and as a header band, and a Data as of card (the oldest last complete load of
the feeds the page needs; "not loaded yet" when one has none).

| Page (file, uid) | Question | Variables | Panels | Views |
|---|---|---|---|---|
| 1 Overview (`apps-overview.json`, `mgg-app-overview`) | Where do we stand? | Origin | Applications and service principals (with history line); credentials ending in 30 and 7 days, without owner (status colours), high privilege; service principals by origin; credentials by time left; credential type; counts over time; applications with the most high-privilege permissions; Needs attention table | `App_Counter`, `App_CounterHistory`, `App_Inventory`, `App_Credential`, `App_HighPrivilege`, `App_OwnerStatus` |
| 2 Credentials (`apps-credentials.json`, `mgg-app-credentials`) | Which credentials have ended, end soon, or live too long? | Origin, Application | Cards: expired, 7, 14, 30 days, long-lived, all; ending by month (by type); applications with credentials ending in 30 days; type; lifetime; history; table of credentials to act on | `App_Credential`, `App_CounterHistory` |
| 3 Ownership (`apps-ownership.json`, `mgg-app-ownership`) | Who owns the applications, and which have nobody? | Origin, Application | Cards: with owner, without owner, all owners disabled, not collected, service principals without owner, owner state unknown; status donut; status by kind; owners per application; table of applications that need an owner | `App_OwnerStatus` |
| 4 Permissions (`apps-permissions.json`, `mgg-app-permissions`) | What can they do and how risky is it? | Origin, Permission class, Application | Cards: application, delegated, class High, requested not granted, high directory roles, names not found; donuts by class (application, delegated); most high-privilege applications; directory roles; most granted permissions; requested-but-not-granted table | `App_Permission`, `App_PermissionRequested`, `App_HighPrivilege`, `App_DirectoryRole` |
| 5 Unused (`apps-unused.json`, `mgg-app-unused`) | Is anybody still using them? | Origin, Application | Cards: unused, active, new, no service principal, sign-in data; status donut; days since last sign-in; table of unused applications | `App_Unused`, `App_UnusedCounter` |
| 6 Third-party and multi-tenant (`apps-thirdparty.json`, `mgg-app-thirdparty`) | Which apps of other tenants have access, and which of ours accept other tenants? | Application | Cards; third-party apps with the most permissions; verified publisher; sign-in audience of our apps; two tables | `App_ThirdParty`, `App_Inventory` |
| 7 Change log (`apps-changes.json`, `mgg-app-changes`) | What changed between the two newest loads? | none | Cards: objects added and removed, credentials added, permissions granted and removed; changes by kind; counts over time; table of changes | `App_Change`, `App_CounterHistory` |
| 8 Look-up (`apps-lookup.json`, `mgg-app-lookup`) | Everything about one application | Origin (`lookup_origin`), Application (`app`) | Cards: name, origin, next credential, owners, high-privilege items, sign-in; tables: details, credentials, owners and directory roles, permissions granted, permissions requested, redirect URIs | `App_Inventory`, `App_Credential`, `App_OwnerStatus`, `App_DirectoryRole`, `App_Permission`, `App_PermissionRequested`, `App_HighPrivilege`, `App_Unused`, and the engine view `Entra_ApplicationRedirectUri_Current` |

Every application name in a table or bar chart on pages 1 to 7 is a data link to the Look-up with that application chosen
(`/d/mgg-app-lookup?var-app=<AppId>`). The Look-up is the one page with more than two tables: it is the page that shows everything.

## The Unused page and the sign-in feed

Only pages 5 and 8 read `App_Unused`, which reads the optional feed `graph-app-signin-activity`. That feed uses a Microsoft Graph
**beta** endpoint and needs Microsoft Entra ID P1 or P2. A store that has never landed the feed has an empty table for it (the installer makes it, `reports\apps\landing-tables.txt`),
so `App_Unused` answers "No data" and the page says "No sign-in data: the beta report graph-app-signin-activity has
not been collected", the same as when the feed landed with no rows. Once the feed has run, the page shows the data. Pages 1 to 4, 6 and 7 do not depend on it.

## How the pages look

Core panels only. The look follows the licence Overview (`docs\grafana-licences.md`): header band and Data as of; two large
tiles and four small ones; charts of comparison as horizontal bars; at most one or two tables, at the bottom.

- **Identity colours, the same on every page.** Origin: This tenant `#338ced`, Other tenant `#e76624`, Microsoft first-party `#9887ef`, Unknown `#a3a3a3`. Credential type: Secret `#00a888`, Certificate `#d28e05`. Permission class: High `#e24d8b`, Medium `#4cb9c9`, Standard `#a9b4c2`, Unresolved `#6b6b6b`.
- **Status colours only for status.** Good `#0aac23`, warning `#fbb315`, critical `#dc3c3d`: credentials expired or ending within 7 days red, 14 and 30 days amber, owner and sign-in status. A count that is not a status (applications, high privilege) is blue or its identity colour.
- **Empty panels say why**, in one explanatory row ("No credential ends within 30 days", "Needs a second load of graph-applications", "No owners collected: graph-application-owners has not run").

## Cost

Panel queries read the report views, so a panel costs what its view costs. The slowest panels are the ones that read `App_HighPrivilege` and the Overview's Needs attention table; the whole set of queries (default and All) runs in a short time on the demo store. No timing of a real store is published.

## Panels the dashboards do not have yet

Not built here (the existing panels keep working, none reads a view whose columns changed): a Tier overview (`App_Tier` by Tier and Origin, a donut), "Tier 0 and Tier 1 apps" table with WorstItem and WhatItAllows, "Combined findings" cards from the new `App_Counter` columns (Tier0, Tier1, HighNoOwner, HighUnused, UnusedLiveCred, SoleOwnerHigh, ThirdPartyHigh, GrantNotRequested, SecretOnHigh, CredNoEnd, CredExpiredTidy, AcceptedFindings), an "Accepted" table from `App_Accepted`, an "App type" donut from `App_Inventory.AppType`, and a "What we could not see" strip from `App_Coverage` (state per input) on every page that shows a count of owners or unused apps.

## The action list and the owner list (home page)

Three views join the apps pack to the home page (`docs\reports.md`, "Joining the home page"):

| View | One row per | Rule |
|---|---|---|
| `App_Action` | open finding | Pack `apps`, applications and service principals of this tenant (Origin This tenant), except THIRDPARTYHIGH (Other tenant). One finding per object and rule; findings on `Setup_AppExpected` are in `App_Accepted` instead. |
| `App_Rule` | rule | The sixteen rules with default priority and the state after the setup table `AppRule` (Rule, Enabled, Priority); Kind says Plain or Combined, Scope says whose objects. |
| `App_Ownership` | object and person who owns it | Only people (a service principal as owner is counted, no row). State Disabled or Active as the owner call says, empty when it did not (Application.Read.All alone gives an id only). This report does not read the users feed, so it never says Gone or Guest. |

The previous view of that name, with the owner status per object (Has owner, No owner, All owners disabled...), is now `App_OwnerStatus`. The Ownership page reads it.

| Rule | Default priority | Finding | What to do |
|---|---|---|---|
| `CREDEXPIRED` | 1 high | The object has credentials and every one has expired (one expired next to a valid one is not reported) | Check whether the application is still used, then add a new secret or certificate; retire it only when the owner confirms. |
| `CREDEXPIRING` | 2 medium | A credential ends within 30 days | Renew it before it ends. |
| `NOOWNER` | 2 | An application without an owner (not claimed until the owner visit has read it) | Name a current person as owner; check whether it is used before anyone retires it. |
| `OWNERSDISABLED` | 2 | An application whose owners are all disabled | Same. |
| `HIGHPRIV` | 2 | The service principal holds Tier 0 or Tier 1 permissions or directory roles (`App_Tier`; tiers from `Setup_PermissionClass`, else a name pattern); Detail gives the tier, the worst item and what it allows | Check that it needs this much access. |
| `LONGLIVED` | 3 low | A credential lives longer than `LongLivedDays` | Replace it with one that has a shorter life. |
| `UNUSED` | 3 | No sign-in within `UnusedDays` (says nothing while the optional sign-in feed has no data) | Ask the owner whether it is still needed. |

| `CREDNOEND` | 2 | A credential with no end date, or ending more than `FarFutureYears` (10) from now; replaces LONGLIVED | Replace it with one that ends within a few years. |
| `CREDEXPIREDTIDY` | 3 | Expired credentials remain next to a valid one | Check that the working credential is the one in use, then delete the expired ones. |
| `SECRETONHIGH` | 2 (1 for Tier 0) | A Tier 0 or Tier 1 app has a valid secret | Use a certificate. |
| `HIGHNOOWNER` | 1 | Tier 0 or 1 and no owner or all owners disabled; replaces NOOWNER, OWNERSDISABLED, HIGHPRIV | Name an owner today. |
| `HIGHUNUSED` | 1 | Tier 0 or 1 and unused (needs sign-in data); replaces HIGHPRIV, UNUSED, UNUSEDLIVECRED | Ask the owner first; if it is not needed, disable it, and delete its credentials after a quiet period. |
| `UNUSEDLIVECRED` | 2 | Unused and still has a valid credential; replaces UNUSED | Check with the owner that it is unused, then disable it or delete the credentials. |
| `SOLEOWNERHIGH` | 2 | Tier 0 or 1 with exactly one owner; replaces HIGHPRIV | Name a second owner. |
| `THIRDPARTYHIGH` | 1 | A service principal of another tenant holds Tier 0 or 1 application permissions (publisher verified or not in Detail) | Check with the business owner. |
| `GRANTNOTREQUESTED` | 3 | A granted permission the registration no longer requests (application permissions; delegated per `GrantNotRequestedDelegated`) | Check that the application no longer needs the grant, then remove it. |

The setup table `AppRule` switches a rule off (Enabled 0, false, no, off) or gives it another priority (1, 2, 3). Example: `reports\apps\setup-tables\AppRule.example.csv`.

The file `reports\apps\kept.txt` keeps `App_Inventory`, `App_Tier`, `App_Finding` (under `App_Action` and `App_Accepted`), `App_Ownership`, `App_Counter` and `App_Change` as tables (`docs\reports.md`, "Kept results"), because the home pages ask for them in many panels.
