# Moises Governance Grid (MGG)

<p align="center">
  <img src="docs/images/cover.jpg" alt="Book cover: a prophet with a staff parts a sea of API endpoints while the Governance Board looks on. The banner says: Dump data first" width="420">
</p>

<p align="center"><b>Collect first, decide later.</b></p>

Collects Microsoft 365 inventory and governance data into one SQLite file, for reporting with Grafana, Power BI, Excel or any
tool that reads SQLite or CSV.

**Version 1.0.0, Windows, PowerShell 7, Apache 2.0.** 75 collectors (23 have run on a tenant, 52 are preview) and 12 report packs: apps, copilot, groups, home, identity, licences, mailboxes, powerbi, retention, rooms, service and sites.

| You want to | Go to |
|---|---|
| See it work, with invented data and no tenant | [The 15 minute demo](#see-it-in-about-15-minutes-no-tenant-needed) |
| Know what each report answers, and what it cannot | [What you get](docs/what-you-get.md) |
| Install it on a real tenant | [What you need](#what-you-need), then [Install](#install) |
| Know which permissions to grant | [Permissions](docs/permissions.md) |
| Approve it, or refuse it | [Security assessment](docs/security-assessment.md) |
| Know what has been proved and what has not | [Status](docs/status.md) |
| Understand how it is built, and why | [Architecture](docs/architecture.md), [Design decisions](docs/low-level-design.md) |
| Fix something that does not work | [Troubleshooting](docs/troubleshooting.md) |
| Find anything else | [Index of the documentation](docs/README.md) |
| Read the Holy Book (pictures and psalms, no commands) | [The book, as a web site](https://the-last-m365-governance-supper.github.io/mgg/) |

## See it in about 15 minutes (no tenant needed)

You need Windows with PowerShell 7.4 or later and outbound HTTPS to `api.nuget.org` (once, for the SQLite driver). Everything below uses invented data (tenant contoso) and calls no tenant. Unpack the zip (it makes one folder, `mgg`), open PowerShell 7 (`pwsh`) and change into that folder (for example `cd .\mgg`; for a `git clone`, the folder git made). Run the commands below from there. The demo build alone takes 5 to 8 minutes; the restore and the console add a few more, and the optional report step below a few more again. If you downloaded the zip with a browser, run the first command once before anything else: Windows marks files downloaded with a browser, and PowerShell refuses to run marked scripts ("is not digitally signed"). A clone made with `git clone` does not need it.

```powershell
# 0. only for a zip downloaded with a browser: remove the Windows mark from every file of the folder
Get-ChildItem -Recurse -File | Unblock-File

# 1. get the SQLite driver (five pinned packages into lib\sqlite, nothing installed system-wide)
pwsh -NoProfile -File .\tools\Restore-Dependencies.ps1

# 2. build the demo store, with a demo config next to it (5 to 8 minutes); every report pack is installed into it, and a short summary is printed
pwsh -NoProfile -File .\tools\New-MggDemoStore.ps1 -WriteConfig config\mgg.demo.json

# 3. list the feeds in it (reads the store, collects nothing)
pwsh -NoProfile -File .\src\Invoke-Mgg.ps1 -ConfigPath config\mgg.demo.json -List

# 4. start the console and open the address it prints
pwsh -NoProfile -File .\src\Start-MggConsole.ps1 -ConfigPath config\mgg.demo.json
```

Two options are optional: add `-Port 8765` to pick the port, and `-NoBrowser` to stop the console opening your browser. The demo build already installs every report pack, so you do not run `Install-MggReport.ps1` for the demo store (that step is for a real store).

**Then export a report pack and open a report on it (a demonstration, no server in between).** You now hold a store full of invented data. Two steps. (1) Export the licences pack to a folder inside the unpacked folder (the demo store from the steps above is the source): `pwsh -NoProfile -File .\src\Export-MggView.ps1 -ConfigPath config\mgg.demo.json -Pack licences -OutDir .\exports\licences` (it writes one CSV file per view of the pack, the engine's own views, a one-row `Mgg_Export.csv` and a `manifest.json`, and prints a line saying that the folder holds invented data); (2) open the report. It needs Power BI Desktop (the only step that does). The package ships the report as `powerbi\MGG-Licences.zip`: unpack it into an empty folder, open `MGG Licences.pbip` in it, and set the report's one parameter, `SourceFolder`, to the full path of the folder the export wrote (the `exports\licences` folder inside the unpacked `mgg` folder; Power BI wants a full path). `powerbi\README.md` has the steps. The report reads the CSV files in the folder and nothing else, so there is no server in the path. Details of the command: `docs\export.md`. This path is a demonstration of the product working end to end and carries no promise: the files' names and columns may change in any release, the store's own tables and the paid server store are not promised to have the same shape, and later functionality will not always be part of the free edition.
The demo config says `"demo": true` and carries a fake tenant id, so nothing can be collected with it: the console shows a banner and disables Start pass, Start loop and Run now (the server refuses those requests too), and `Invoke-Mgg.ps1` refuses to run a feed against it (exit 6); `-List` works. To see the Grafana dashboards on the same store, see `docs\demo-store.md` and `grafana\README.md`.

- **Collect first, decide later.** A collector writes what the service returned. No filtering, joining or name resolution on the way in.
- **Read-only collectors.** Every collector only reads from the tenant. By default nothing is sent: governance notifications are built as mail files in an outbox. An optional sender, off until you configure it, can send notification mail from one mailbox you name; it cannot read mail (see Notifications).
- **Your rules are files, not code.** Which groups matter, how objects are grouped, your own lists and your report views each
  have a fixed place outside the engine.
- **One host, one process, one file.** No database server, no service, no scheduled task installed for you.

`DESIGN.md` is the contract of the engine. `docs\README.md` is the index of everything else.
For a security assessor: `docs\security-assessment.md` (what is read, what is never written, hosts, permissions, secrets, data at rest, known limits), proved by `tests\Test-SecurityClaims.ps1`.
For a manager or service owner: `docs\what-you-get.md` (what each report pack answers, what it cannot tell you, what it needs and costs; no commands).
For the person installing or running it: `docs\troubleshooting.md` (symptom, cause, what to do, with the message texts).
For upgrading, going back, moving a store and removing the product: `docs\upgrade-and-uninstall.md`.
For someone who reads the code: `docs\low-level-design.md` (the decisions, with the reasons, the costs and the tests that pin them) and `docs\collectors\README.md` (one page per feed that has run on a tenant: endpoints, tables, state, throttling, open marks).

## Notifications

Governance notifications turn the open findings into mails for the people who have to act: the owner of the item, the focal point of a unit, the governance team. A mail says what is wrong, what to do, how long it has been open and which notice it is; a person with nothing to do gets no mail; what nobody could be told goes to the governance team. Ten definitions ship (`notify\`): your actions, a unit's actions, licence reclaim, licence reconciliation, the do-not-delete review, the licence runway, high-risk applications, site owners, groups and credentials.

**MGG builds the mails; it does not send them. Delivery is yours: point your own mail tool at the outbox** (each mail is an `.eml`, an `.html` and a `.json` envelope, a documented contract). An optional Graph sender, off by default, can send them from one mailbox you name, with a separate app registration that holds only `Mail.Send`; it cannot read mail. Try it on the demo: `Send-MggNotification.ps1 -ConfigPath <demo config> -Name my-actions -WhatIf`, or open the console's **Notifications** page. Details: `docs\notifications.md`.

## Status

Version 1.0.0. Twenty-three of the 75 collectors have completed at least one read-only run on a Microsoft 365 tenant: users, groups and group owners, licences, applications, service principals, their owners, grants, role assignments and sign-in activity, directory roles, Exchange mailboxes with recipient and folder permissions, two Graph usage reports, service health and issues, and SharePoint sites with their admin properties, access and property bags. The other 52 collectors are preview: they were tested offline against recorded or faked responses only and have not completed a run on any tenant (their `VERIFY ON TENANT` marks are still open). The report packs and Grafana dashboards are query-tested on fixture stores; no person has checked the report views against a tenant, and the dashboards have not been looked at in Grafana (only the Look-up page of the licences pack has). A second tenant has not been tried, so expect assumptions that only show up elsewhere. The table of every feed and pack is in `docs\status.md`; what changed is in `CHANGELOG.md`.

**No tenant yet? Go straight to "See it in about 15 minutes" above: it needs no app registration and no certificate.** The requirements below are for collecting from a real tenant.

**No support, no promise.** The software is free and given as it is (Apache License 2.0, no warranty). There is no support, and no promise of compatibility or of updates: views, tables and the export format may change in any version. The project is based in the European Union and follows its regulations. The engine reads data about your staff; whether and how you may process it depends on the law where you are, and that is yours to check before you run it. Please send no data of a tenant to this project, in an issue or anywhere else: descriptions and patterns only. How the project is released, what is maintained and how to contribute a fix, a collector, a setup, a case or a connector is in `CONTRIBUTING.md` and in `DESIGN.md`, section 15.
## What you need

| | |
|---|---|
| Host | Windows with PowerShell 7.4 or later (get it from Microsoft's official page, "Installing PowerShell on Windows" on learn.microsoft.com). Outbound HTTPS to Microsoft 365. |
| App registration | One Entra app with a certificate. The certificate (with private key) in the Windows certificate store of the account that runs the engine. |
| Permissions | Application permissions, read-only, per collector: see the table below. Grant only those of the collectors you run. What is read and the smallest set per pack: [docs/permissions.md](docs/permissions.md). |
| SQLite driver | Downloaded once from `api.nuget.org` into `lib\sqlite` by `tools\Restore-Dependencies.ps1` (five pinned packages). Needs outbound HTTPS to `api.nuget.org`. Nothing is installed system-wide. |
| Exchange feeds only | The `ExchangeOnlineManagement` module already installed on the host. The engine never downloads it. |
| Disk | Grows with the rows landed, for each load that is kept; the demo store shows the size of a small tenant. |

## Install

**Step 0 (before anything else): get the files and the SQLite driver.** Nothing below works without the driver.

1. Install PowerShell 7.4 or later from Microsoft's official page, "Installing PowerShell on Windows" (learn.microsoft.com). Either the MSI or the **portable zip build** works; the zip needs no administrator rights (unpack it anywhere and start `pwsh.exe` from there). Start MGG with `pwsh`, not `powershell.exe` (Windows PowerShell 5.1 is not supported). MGG checks the version at start and refuses an older one with a clear message.
2. Get the code: `git clone`, or download the zip and unpack it. Either works. The release zip holds one folder, `mgg`.
3. Open PowerShell 7 and change into the folder (`cd .\mgg` for the zip). If you downloaded the zip with a browser, unblock it first (see "If a zip you downloaded will not run" below, or step 0 of the quick start above). Then restore the driver. It needs outbound HTTPS to `api.nuget.org`. Success looks like this: a few seconds later it lists the restored dlls and ends with a `restored to ...\lib\sqlite` line; every package was checked against its recorded hash first (a failed check stops it with an error instead):

```powershell
pwsh -NoProfile -File .\tools\Restore-Dependencies.ps1
```

   It downloads five pinned NuGet packages into `lib\sqlite` and installs nothing system-wide. It checks the version pin, HTTPS and a **SHA-512 of every package against `tools\dependency-hashes.json`**; on a mismatch, or a package with no recorded hash, it stops and extracts nothing (`docs\security-assessment.md`, section 7). The shipped hash file has the values filled in. It is empty only if the restore stops with "no SHA-512 recorded for <package>" (you can also open `tools\dependency-hashes.json`: each package under `packages` should show a long hex value). Then record them once with `pwsh -NoProfile -File .\tools\Restore-Dependencies.ps1 -RecordHashes`, compare them with the package pages on nuget.org, then run the restore as above.

**If a zip you downloaded will not run.** Windows marks files from a browser download with a "from the Internet" zone mark (an alternate data stream). Microsoft's
`about_Execution_Policies` page says that with the default policy on Windows, RemoteSigned, PowerShell does not run an unsigned script that carries the mark, unless the script is
unblocked with `Unblock-File`. Unblock the whole folder once, before you use it (run this inside the unpacked folder; it is the same command as step 0 of the quick start):

```powershell
Get-ChildItem -Recurse -File | Unblock-File
```

You can also right-click the zip, choose Properties and tick Unblock before you unpack it. Files fetched by `git clone` come from git, not from a browser, so they normally carry no mark. The same page says that `Invoke-WebRequest` downloads (which the restore uses) may not be marked either. Changing the execution policy is not needed.
Source: <https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies>.

**Certificates.** A certificate in `CurrentUser\My` needs no elevated prompt. A certificate in `LocalMachine\My` needs a prompt started with "Run as administrator", to create it there.

**The quick way: start the console and follow Set up.** After step 0:

```powershell
pwsh -NoProfile -File .\src\Start-MggConsole.ps1
```

The console opens in your browser (add `-Port 8765` to pick the port, `-NoBrowser` to stop it opening). With no config yet it opens on **Set up**: nine short steps, one per screen, each checked before the next opens. Step 1 checks this machine and, if step 0 was skipped, offers to fetch the SQLite driver. It then takes the tenant and the application, makes or chooses the certificate, lets you pick report packs and shows exactly which permissions they need, tests the sign-in once (only when you press the button), picks the store and the pace, writes the config, installs the packs, runs a small first collection, and tells you what to set in Grafana. Set up never exports a private key and writes nothing until step 8. If you reload the page you come back to the same step. Details: `docs\console.md`, "Set up".

**By hand** (the same, without the pages). Step 0 first: the restore must have run.

```powershell
# 1. your config (git-ignored; copy the example, the example itself is not read): tenant, app id, certificate thumbprint, where the store goes
Copy-Item .\config\mgg.example.json .\config\mgg.json
notepad .\config\mgg.json

# 2. see what there is, without running anything
pwsh -File .\src\Invoke-Mgg.ps1 -List

# 3. a first small run: one feed that needs only User.Read.All
pwsh -File .\src\Invoke-Mgg.ps1 -Feed graph-users

# 4. everything that is due
pwsh -File .\src\Invoke-Mgg.ps1
```

**No tenant yet?** Try the demo store: `pwsh -NoProfile -File .\tools\New-MggDemoStore.ps1 -WriteConfig .\config\mgg.demo.json` builds it (5 to 8 minutes) and writes a config that points at it, then prints three commands to run: list the feeds, start the console, and build the notification mails of the demo (`-WhatIf` first). By hand: copy `config\mgg.example.json` to `config\mgg.json`, set `database` to the demo store path and add `"demo": true`, run `src\Invoke-Mgg.ps1 -List`. See `docs\demo-store.md`.

Without `-ConfigPath`, these commands read `config\mgg.json`; add `-ConfigPath <file>` to use another config (as the demo commands above do).

`-List` shows every feed, its cadence and when it last completed. A run prints one line per feed and writes the same lines to
`logs\`.

To keep it current, schedule step 4 yourself (Task Scheduler), or run it with `-Loop`. `-BudgetMinutes` limits how long the
per-item feeds work in one pass; they carry on where they stopped.

**Which account runs the schedule.** Run the scheduled runner as a group managed service account (gMSA) or another dedicated account that no person signs in with, not
as a person's own account. A gMSA has a password that Active Directory makes and rotates, so nobody knows it, nobody types it and nothing in the scheduled task stores it.
Give the sign-in certificate's private key to that account only: the key must be readable by it and by no one else (plus the administrators who install it). The two cmdlets
involved are `New-ADServiceAccount` (create the account) and `Install-ADServiceAccount` (make it usable on the host that runs the task); your directory
administrator knows the rest. A person who leaves, changes their password or has their account locked then cannot stop the collection, and the collection does not
run with that person's rights.

### In the config

| Key | What |
|---|---|
| `tenantName` | The `<name>` of `<name>.sharepoint.com`. |
| `auth.tenantId`, `auth.clientId`, `auth.thumbprint` | The app registration and its certificate. |
| `database` | The SQLite file. Created on the first run. |
| `exo.organization` | `<name>.onmicrosoft.com`, for the Exchange feeds. |
| `runner.keepDays` | How long earlier loads are kept (default 30). Raise it if you want history. |
| `collectors.<name>` | Input for one collector, for example which groups are licensing groups. |
| `publish` | Optional. Hand every complete load to a publisher module: `provider`, `feeds`, `maxAttempts`, `settings` (`docs\publishing.md`). |

Never commit `config\mgg.json`. It is git-ignored, as are the store, the logs and the exports.

**Sealed secrets.** A config value that is a secret (a password, a client secret; no connector needs one yet) is never written in plain text.
Seal it with the sign-in certificate and paste the printed text into the config:

    pwsh -NoProfile -File .\tools\Protect-MggSecret.ps1 -Name connectors.contosoapi.auth.password -ConfigPath .\config\mgg.json

The tool asks for the secret without showing it (or reads it from the pipeline, or from `-FromEnvironment <VAR>`); it takes no secret as an
argument. Use the config path as the name. See "Sealed secrets" in `docs\security-assessment.md`.

## Collectors

| Collector | What it lands | Permission (application) |
|---|---|---|
| `graph-users` | every user, with the fifteen extension attributes and the manager | Graph `User.Read.All` |
| `graph-user-signin-activity` | last sign-in times per user | Graph `User.Read.All`, `AuditLog.Read.All`; Entra ID P1 or P2 |
| `graph-directory-audit-licences` | directory audit entries of licence changes and of members added to or removed from licensing groups; movements and trends, never which person | Graph `AuditLog.Read.All`, `Group.Read.All` |
| `graph-user-auth-methods` | authentication methods per user | Graph `UserAuthenticationMethod.Read.All` |
| `graph-user-employment-dates` | optional, off by default: employee hire date and leave date per user (capacity planning, never a judgement of a person) | Graph `User.Read.All`, `User-LifeCycleInfo.Read.All` |
| `graph-groups` | every group and its direct members; after the first run only what changed | Graph `Group.Read.All`, `GroupMember.Read.All` |
| `graph-group-owners` | the owners of every group | Graph `Group.Read.All` |
| `graph-licenses` | every licence the tenant has, units bought and used, service plans | Graph `LicenseAssignment.Read.All` or `Directory.Read.All` |
| `graph-user-licenses` | every licence on every user, and whether a group or a person assigned it | Graph `User.Read.All` |
| `graph-subscriptions` | the commercial subscriptions: units, status, trial flag, created and next lifecycle date (built, not yet run against a tenant) | Graph `Organization.Read.All` or `Directory.Read.All` |
| `graph-licensing-groups` | the groups you name, the licences each assigns, their members | Graph `Group.Read.All`, `User.Read.All` |
| `graph-report-active-users` | the active user detail report | Graph `Reports.Read.All` |
| `graph-report-m365-app-user-detail` | the Microsoft 365 Apps usage report, one row per user: last activity and use per app and platform | Graph `Reports.Read.All` |
| `graph-report-copilot-usage-user-detail`, `graph-report-copilot-user-count-summary`, `graph-report-copilot-user-count-trend` | the Microsoft 365 Copilot usage report, Microsoft's own summary and trend (preview) | Graph `Reports.Read.All` |
| `graph-report-mailbox-usage` | the mailbox usage detail report | Graph `Reports.Read.All` |
| `graph-report-onedrive-usage-account` | the OneDrive usage report, one row per account | Graph `Reports.Read.All` |
| `graph-report-sharepoint-activity-user` | the SharePoint activity report, one row per user | Graph `Reports.Read.All` |
| `graph-report-sharepoint-site-usage` | the SharePoint site usage detail report, one row per site | Graph `Reports.Read.All` |
| `graph-report-teams-team-activity` | the Teams team activity detail report, one row per team | Graph `Reports.Read.All` |
| `graph-report-teams-user-activity` | the Teams user activity detail report, one row per user | Graph `Reports.Read.All` |
| `graph-teams` | every Teams team (id, name, description, visibility) | Graph `Team.ReadBasic.All` |
| `graph-team-settings` | the settings of every team (archived, member, guest, messaging and fun settings), one call per team | Graph `TeamSettings.Read.All` |
| `graph-team-channels` | every channel of every team with its type (standard, private, shared) and host, one call per team | Graph `Channel.ReadBasic.All` |
| `graph-team-channel-members` | the direct members and roles of every private and shared channel, one call per channel | Graph `ChannelMember.Read.All` |
| `exo-mailboxes` | every mailbox with its properties | `Exchange.ManageAsApp` and a view-only Exchange role |
| `exo-recipient-permissions` | Send As on every recipient | same |
| `exo-mailbox-permissions` | Full Access on shared, room and equipment mailboxes | same |
| `exo-mailbox-folder-permissions` | folder permissions per mailbox | same |
| `exo-mailbox-statistics` | size, item counts, last logon per mailbox | same |
| `exo-calendar-processing` | booking settings of rooms and equipment | same |
| `exo-mail-contacts` | mail contacts and mail users, with their external address | same (View-Only Recipients) |
| `exo-distribution-groups` | distribution and mail-enabled security groups: owners, who may send, moderation | same |
| `exo-dynamic-distribution-groups` | dynamic distribution groups and their recipient filter | same |
| `exo-dynamic-distribution-group-members` | the current members of each dynamic group (count and list) | same |
| `graph-places` | rooms and room lists: capacity, building, floor | Graph `Place.Read.All` |
| `graph-room-schedule` | when each room was busy, per half hour; no subjects, no organisers | Graph `Calendars.ReadBasic.All` |
| `graph-service-health` | the health of every Microsoft 365 service now, one row per service | Graph `ServiceHealth.Read.All` |
| `graph-service-issues` | every incident and advisory of the service health, with the posts of its timeline | Graph `ServiceHealth.Read.All` |
| `graph-service-messages` | every Message Center post, raw: category, severity, services, tags, action-required date, body | Graph `ServiceMessage.Read.All` |
| `graph-app-credential-signin-activity` | when each secret or certificate of an application last signed in (Graph beta endpoint) | Graph `AuditLog.Read.All`; Entra ID P1 or P2 |
| `graph-app-role-assigned-to` | who is assigned to each enterprise application, one call per service principal | Graph `Application.Read.All` |
| `graph-assigned-group-sizes` | member count and dynamic flag of each group that an application is assigned to | Graph `Group.Read.All` |
| `graph-app-consent-requests` | admin consent requests waiting for approval, without who asked or who reviewed | Graph `ConsentRequest.Read.All` |
| `graph-publisher-tenants` | name and default domain of the tenant that publishes each application of another tenant | Graph `CrossTenantInformation.ReadBasic.All` |
| `graph-app-audit-entries` | optional: directory audit entries of application objects, by the kind of actor (never which person) | Graph `AuditLog.Read.All` |
| `graph-app-token-issues` | optional (beta endpoint): token issues of applications per day, aggregated; no user, address or place | Graph `AuditLog.Read.All`; Entra ID P1 or P2 |
| `graph-app-governance-settings` | optional: tenant settings that govern applications (registration, consent, credential lifetime limits) | Graph `Policy.Read.All` |
| `graph-app-management-policies` | optional: custom application management policies and what they are assigned to | Graph `Policy.Read.All`, `Application.Read.All` |
| `graph-app-federated-credentials` | optional: federated identity credentials of applications (issuer, subject) | Graph `Application.Read.All` |
| `graph-site-app-grants` | optional, off by default: which applications were granted access to a site (selected sites) | Graph `Sites.FullControl.All` (full control of all sites; a separate grant from the SharePoint one) |
| `exo-application-access-policies` | Exchange application access policies: application, scope group, access right | same |
| `exo-service-principals` | the service principal references of Exchange Online | same |
| `exo-app-role-assignments` | Exchange role assignments of service principals with their management scopes | same |
| `spo-sites` | every site collection | Graph `Sites.Read.All` |
| `spo-site-propertybag` | every property bag key and value per site | SharePoint `Sites.FullControl.All` |
| `spo-site-owners` | site collection admins and owners per site | SharePoint `Sites.FullControl.All` |
| `spo-site-web` | language, time zone, dates per site | SharePoint `Sites.FullControl.All` |
| `spo-site-preservation-hold` | what each site's Preservation Hold library keeps: sizes, dates, labels; no file names | SharePoint `Sites.FullControl.All` |
| `spo-site-admin` | tenant-administration properties of each site: search restriction (Restricted Content Discovery, needs SharePoint Advanced Management), sharing, lock, label; whole answer as JSON; read from the admin host | SharePoint `Sites.FullControl.All` |
| `spo-site-access` | who holds a role on the root web of each site: role assignments and site group members (Everyone, guests, people); not folders, files or links | SharePoint `Sites.FullControl.All` |
| `powerbi-workspaces` | every workspace | Power BI read-only admin API |
| `powerbi-published-to-web` | every item published to the web (open to the internet), with the owner of the link | Power BI read-only admin API (`Tenant.Read.All`, or a service principal allowed for it by the tenant setting) |
| `powerbi-shared-to-org` | every item shared by a link with the whole organisation, with the owner of the link | the same |
| `powerbi-scan` | the metadata scan, light: workspaces (personal ones as their own kind), reports, datasets, the people with a role on each workspace; groups of 100, one at a time | the same, with the detailed metadata setting for the users |
| `powerbi-capacities` | every capacity: id, name, SKU, region, state | the same |

SharePoint gives app-only callers no narrower permission that can read site users and the property bag; `Sites.FullControl.All`
is what the API demands. The collectors still only read.

Writing your own: `docs\writing-a-collector.md`. What each collector that has run on a tenant calls and writes: `docs\collectors\README.md`.

## Where your own things go

| You want to | Put it in | Read |
|---|---|---|
| say which groups are licensing groups, or give a collector other input | `collectors.<name>` in the config | the collector's header |
| group objects by department, company, country, cost centre | `config\dimension-rules.json` (copy `config\dimension-rules.example.json` to that name; only the example ships) | `docs\dimension-rules.md` |
| bring your own list: product names, prices, a baseline, exceptions | a CSV in `config\setup-tables\` (the packs ship starters as `reports\<pack>\setup-tables\<Name>.example.csv`: copy one there and drop `.example` from the name) | `docs\setup-tables.md` |
| turn property bag keys into columns | a CSV in `config\setups\` | `docs\examples\spo-propertybag.md` |
| define a report | `reports\<name>\views.sql`, or a file of your own | `docs\reports.md` |
| hand someone a flat table | `src\Export-MggView.ps1 -View <name>` | `docs\export.md` |
| also land the data in another database or in files | a publisher module (`publishers\csv.psm1` is the reference), named in `publish` in the config | `docs\publishing.md` |

None of these needs a change to the engine.

## Looking at the data

- **Views.** Every landing table has a `<Table>_Current` view with the rows of the last complete load. Reports are views on top:
  `pwsh -File .\src\Install-MggReport.ps1 -Report licences`. Reports that ship: `licences`, `apps`, `mailboxes`, `identity`, `sites`, `rooms`, `retention`, `groups`, `service`, `copilot` (needs the licence feeds), `powerbi`, and `home` (the first page: what needs doing across the packs you installed, is the data fresh and complete, who owns what). Whatever pack you install, the installer installs `home` after it when the store has none, because it holds the basis tables (`Mgg_ViewBasis` and three more) that every tile asks whether its figure was collected; one line says so, and `-Report home` alone still works.
- **Ask.** An AI assistant that speaks MCP can ask the store through `src\Start-MggAskServer.ps1` (off until `ask.enabled` is set): named views only, read-only, every answer with where it comes from. **What it returns leaves this machine if your assistant is hosted elsewhere:** read the privacy statement first, `docs\ask.md`; the same page describes the exam for the assistant you connect (`tools\Test-MggAssistant.ps1`).
- **Flat export.** `pwsh -File .\src\Export-MggView.ps1 -View Licence_Demand` writes a CSV that Excel opens.
- **Grafana.** Tested: Grafana OSS 13.4 with the frser-sqlite-datasource plugin 4.1.3 (older versions not tried); on a hardened Windows host see the Microsoft Defender note in `grafana\README.md`. A SQLite data source on the store file (path options `_pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)`: not `mode=ro`, which cannot recover a WAL and fails with "database is locked (261)"; without `temp_store(2)` heavier queries fail with "unable to open database file (14)"); `grafana\README.md` provisions the data source and every pack dashboard, `tools\New-MggDemoStore.ps1` builds a store of invented data to try it with no tenant (`docs\demo-store.md`); `dashboards\` holds more dashboards as files. **Generated and hand-made pages.** The packs identity, powerbi, service, mailboxes and rooms (and the licences pages beside its hand-made ones) have pages that `tools\New-MggGrafanaDashboards.ps1` writes from a page definition (`reports\<pack>\<pack>.pages.psd1`, `docs\page-definition.md`, `reports\<pack>\grafana-generated\`); the other packs, the engine dashboards (`reports\engine\grafana\`) and `dashboards\shared-mailboxes.json` stay hand-made. A pack is read from one folder only (`src\lib\Mgg.PackDashboards.ps1`). **Pages with a time axis open on the last 90 days when they are opened directly**; the menu on the left of a generated page opens it on the dates the data covers. **Known blemishes of the generated pages:** on the Action list pages the findings table shows three to four rows before it scrolls, because the text columns wrap (the line under the table says how many rows there are); the last label of the value axis on a narrow bar chart can be cut.
- **Console.** `pwsh -File .\src\Start-MggConsole.ps1` opens a local page (this machine only) with feeds, loads and freshness:
  `docs\console.md`.
- **Is it fresh?** `Feed_Freshness` and `Visit_Freshness` say when each collector last completed and what is still queued.

Before building a report, read `docs\field-guide\`: which field means what, and the traps.

## Tests

The full suite (well over a hundred suites) takes well over an hour; plan for two to three hours on a modest host.

```powershell
pwsh -NoProfile -File .\tools\Invoke-MggTests.ps1
```

Temporary files: every run gets its own folder (`mgg-tests-<id>`) under the system temp folder, each suite works in a subfolder of it as its `TEMP`, and the whole folder is removed when the run ends (also after a failure, a time limit or Ctrl+C; the size removed is printed); to put it on another drive give `-TempRoot <folder>` or set the environment variable `MGG_TEST_TEMP`, and `-KeepTemp` keeps it for inspection.

All offline, no tenant needed. The runner runs every `tests\Test-*.ps1` in turn and ends with one table: suites run, passed, failed, SKIPPED (with the reason) and total time. It exits non-zero if a suite failed or was skipped (`-AllowSkip` accepts skips). It stops before running anything, with "run tools\Restore-Dependencies.ps1 first", when `lib\sqlite` is missing. Tests that need the SQLite driver print `SKIPPED` when it is missing. Each suite has a time limit (`-TimeoutMinutes`, default 30, or a `# mgg-test-timeout-minutes: N` line in the suite) and a memory ceiling for its process tree (`-MaxMemoryGB`, default 8); a suite over either is stopped with all its child processes and reported FAILED ("timed out after N minutes", "stopped: memory above N GB"), and the run goes on. No child of the runner outlives it (Windows: job object; Linux: stopped in a finally block, so a SIGKILL of the runner is not covered).

Two suites, `Test-ViewsOnSqlite` and `Test-DashboardsOnSqlite`, need the environment variable `MGG_SQLITE_CLI` set to the path of the `sqlite3` command-line tool (`sqlite3.exe`) of version 3.54.1; without it those suites are SKIPPED and the runner ends `NOT CLEAN` with exit 1 although nothing failed, and it says so in its last lines. Set the variable and run again, or accept the skip with `-AllowSkip`. The tool is not part of the package: it is the `sqlite-tools` download for Windows from sqlite.org (unpack it anywhere; nothing is installed), and `sqlite3.exe --version` prints its version as the first word.

### A clean run from the release zip (no .git folder)

Unpack the zip, copy or restore `lib\sqlite` (`tools\Restore-Dependencies.ps1`), set `MGG_SQLITE_CLI` as described above, and run the same command. A clean run looks like this: every `tests\Test-*.ps1` suite run, all passed, 0 failed, 0 SKIPPED, `Result: OK`, exit 0 (the number of suites grows; the runner's table prints it). Nothing is skipped because there is no git: `tests\Test-HygieneZip.ps1` uses the unpacked folder itself as the tree it copies (that is exactly the case it proves: a folder with no `.git`), and says so in its first line (`source of the copy: the unpacked tree itself (no git)`). The count grows when suites are added; what matters is `0 failed, 0 SKIPPED`.

### What the tests skip and why

`lib\` is not in git (`.gitignore`), so a fresh clone or a `git worktree add` has no `lib\sqlite` until `tools\Restore-Dependencies.ps1` is run or the folder is copied from another installation. Without it, **every suite that opens a store prints one `SKIPPED` line and exits 0**, which looks like a pass. With the driver in place, on Windows with PowerShell 7, no suite is skipped (the runner reports it if one is).

| Skip | Suites | Reason | Legitimate? |
|---|---|---|---|
| `SKIPPED: SQLite driver not found` (whole suite) | App/Group/Home/Identity/Mailbox/PowerBi/Retention/Room/Service/Site `Report` and `Dashboards`, PlainFiguresHold, Report, Kept, Publish, Runner, Store, SetupTables, LandingTables, Indexes, Dimensions, Delta, Export, Console, Throttle, EngineDashboards, Setup | a missing tool: `lib\sqlite\Microsoft.Data.Sqlite.dll` | yes, they need a real store; run `pwsh -File tools\Restore-Dependencies.ps1` (downloads five pinned NuGet packages) or copy `lib\sqlite` |
| `SKIPPED` for the store part only | Import, Materialize, StoreProvider (K5, K6) | same driver; the part without a store still runs | yes |
| `SKIPPED: the certificate checks need the Windows certificate store` | Setup | platform: not Windows | yes |
| `SKIPPED: no Edge or Chrome found` (whole suite) | ConsoleScript | a missing tool: a Chromium-based browser (Edge, Chrome; or name one in `MGG_TEST_BROWSER`); the suite parses the console page's script in a headless browser | yes; it needs no store and no driver |
| `NOTE S4 skipped` (one check) | Console | no network adapter with a non-loopback IPv4 address up | yes |
| none | Exo, Collector(s), Http, Policy, Seal, SecurityClaims, the other `*Collectors` | these never need the driver; Exo uses fake Exchange functions and never imports `ExchangeOnlineManagement` | n/a |



## Attribution

Every place a person looks shows one line, `Moises Governance Grid <version> - X Domino Consulting`: the footer of the console (also in demo mode), the first line of `Invoke-Mgg.ps1 -List`, the last panel of every Grafana dashboard, and the engine view `Mgg_Product` for other front ends. It comes from one place, `src\lib\Mgg.Version.psd1` (`Product`, `Vendor`, `Version`); after a change run `tools\Update-MggFooter.ps1` to rewrite the dashboards (`tests\Test-Footer.ps1` fails when they are out of date).

How this project was made, and by whom, is in `AI-INVOLVEMENT.md`.

## Licence and changes

Apache License 2.0. See `LICENSE` and `NOTICE`. The names Moises Governance Grid and MGG are not licensed for use by others (section 6 of the licence). Changes: `CHANGELOG.md`. What has run where: `docs\status.md`. Security: `SECURITY.md`. Contributing: `CONTRIBUTING.md`.
