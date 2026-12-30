# Notifications

Turn the rows of any report view into e-mails for the people who have to act. "Your 14 items." There is no report-specific code: a **definition file** says which views to read, how to lay the rows out and who gets what.

- Engine: `src\lib\Mgg.Notify.psm1` (`Invoke-MggNotification`, `Get-MggNotification`).
- Command: `src\Send-MggNotification.ps1`.
- Definitions, templates, themes: the `notify\` folder (`paths.notify` in the config moves it).
- Rows are read through the store seam (`Get-MggViewRows`, an optional store function: a view by name, column-equals filters, order, cap). The engine writes no SQL.

**By default nothing leaves the computer.** The sender that is on is the `outbox`: each mail is written as files (see "The outbox"). An optional sender, off until you configure it, can hand the mail to a mail system from one mailbox you name (see "Delivery"). Collectors only read; the sender cannot read mail.

## The shipped definitions

| Definition | Says | Audiences | Views read |
|---|---|---|---|
| `my-actions` | The general digest: every open finding on what a person owns, highest priority first, with what to do, how long it has been open and which notice this is. | owner: one mail per owner; all: the governance team (overview, stepped up, held, observed, ended, and the findings nobody can be written to) | `Notify_OwnedFinding`, `Notify_PackCount`, `Notify_AcceptedReview` |
| `entity-actions` | Per unit (entity): counts per area and the worst ten. | scope: the unit's focal point; all: findings that belong to no unit and units nobody can be written to | `Notify_EntityFinding`, `Notify_EntityPack` |
| `licence-reclaim` | Per unit: Certain seats (remove) and Check-first seats (what breaks, what to check) as two sections that are **never added together**; room and equipment accounts as a third. | scope; all | `Notify_LicenceReclaim` |
| `do-not-delete-review` | Do-not-delete entries that need a decision, to the requesting entity **and** to the current entity. | scope; all | `Notify_DoNotDeleteReview` |
| `licence-governance` | The licence reconciliation findings for the licensing team: a direct assignment where a group gives the licence, assignment errors, members without the licence, a new licence no group gives. | all (the licensing team, `Licensing team` in `recipients.json`) | `Notify_LicenceGovernance` |
| `licence-runway` | Licences that run out inside the window of the licence settings, with the date, the date after certain reclaim and the cost to buy; pools with no projection said in words. | all | `Notify_LicenceRunway`, `Notify_LicenceNoProjection` |
| `app-high-risk` | Applications that combine high privilege with a weakness, with the tier and what it allows. | owner; all (high privilege with no owner) | `Notify_AppHighRisk` |
| `site-owner` | Exposure findings on a person's sites. | owner; all (sites with no owner who can be written to, with the reason) | `Notify_SiteFinding` |
| `group-ownership` | Groups with no owner or with owner problems. | all, scope (department), owner | `Notify_GroupAction` |
| `app-credentials` | Expired and soon-to-expire secrets and certificates. | all | `Notify_AppCredential`, `Notify_AppCredentialSummary` |

All of them say the data's "as of" date, give every row a "what to do", end with "Signals, not proof.", and send nothing to a person who has nothing to do. Thresholds live in the views and in the packs' setting tables, never in a definition. The views are in `notify\views.sql` (install it after the packs; the demo store has it).

## Audiences, not steps

The three tiers are **audiences**, not steps in time. `all` is the governance (or service) team: everything, one table, plus what the other audiences cannot be told. `scope` is an entity's focal point: only that entity. `owner` is the person who owns or caused the item: only their items, with steps to fix. All of them can go out in one run; `-Tier owner,scope` chooses.

**One audience's gap never suppresses another's mail.** A unit with no focal point, an owner with no address, an object with no owner: each is skipped for that audience only, and listed in the governance mail under "Nobody to write to" (a definition's `all` tier with `"listUnresolved": true`), so a gap is visible, not silent. Objects with no findable owner or focal point reach the governance team instead of being dropped.

**Recipients.** The governance team: `recipients.json` under the name `Governance team` (`"toScope"` in the definition) or a fixed `to`. A unit's focal point, in order of precedence: its own row in the setup table **`Setup_EntityContact`** (`Entity`, `EntityGroup`, `Role`, `Address`, `DecidedBy`, `DecidedOn`; a row with an empty `Entity` and an `EntityGroup` is the contact of the whole group, used for an entity that has no row of its own and no entry in `recipients.json`), then its entry in `notify\recipients.json`, then its entity group's contact. **The setup table wins over `recipients.json`**: it is dated and decided by someone; the file is the quick start. An owner: the address in the data (the owner's mail or sign-in name).

## Two modes per run

`-Mode open` (default): everything still open, except what the recipient was told about less than `remindEveryDays` ago. `-Mode new`: only what the recipient has not been told about before. On a first run they are the same.

## A finding and its notices

The life of a **finding** (first seen, still there, closed, accepted with a reason and an end date, observed only) is the engine's, in the view `Mgg_FindingState` (built on branch `findings-loop`). The notification module only reads it: `State`, `DaysOpen`, `DataIsStale`, the exception columns. When the view does not exist, the age is "not known" and the mails are built anyway.

The life of a **notice** is the notification module's, in the table `NotifyLedger` (definition, audience, recipient, pack, rule, object key, `FirstNotifiedUtc`, `LastNotifiedUtc`, `TimesNotified`, `SteppedUpUtc`). It is written only when mails are really built to the outbox or sent: `-WhatIf` and the console's Preview write nothing. From it, and from `Mgg_FindingState`:

- **Age in the mail**: every row can show "open for N days" (`OpenDays`) and "notice number K" (`Notice`); the shipped definitions do.
- **Reminder rhythm**: `ledger.remindEveryDays` (default 7): an unchanged finding is not told again to the same recipient more often than that; a new finding always goes out.
- **Stepping up**: `ledger.escalateAfterDays` (the shipped definitions use 21; absent = off): a finding open longer than that also appears in the next audience's mail (owner, then focal point, then governance) in the section "Open longer than 21 days", with its age and how many notices the lower audience received.
- **Only Open findings are noticed.** `Observed` findings are counted in the governance mail and never sent to owners or focal points. `Accepted` findings are never sent; the governance mail lists exceptions that end within `exceptionWarnDays` (default 14) or have ended. `Unknown` ("could not be judged: data missing") is its own governance section. `Closed` findings leave the notice ledger, and the governance mail says how many closed since the last run, per rule.
- **Stale data**: `ledger.whenStale` `hold` (default: findings whose source is stale are not sent; the governance mail says how many are held and why) or `say` (sent, with "based on data from <date>"). A mass-change guard of the engine (`Mgg_FindingGuard`, `Held = 1`) holds the whole pack the same way.
- **Digest**: when one recipient would get more than `ledger.digestOver` (default 25) findings in one definition, the mail shows counts per rule and the worst ten; the full list is attached.
- `Notify_FindingAge` (a view) shows, per definition, audience, pack and rule, how many findings, how many notices and how many stepped up: a report can show it.

**Accepted lists.** The apps pack's accepted list (`Setup_AppExpected`) removes findings from `Mgg_Action` already, so they are never sent. The licences pack's do-not-delete list keeps accounts out of reclaim; entries past their review date are listed for the governance team (`Notify_AcceptedReview`). The other packs have **no accepted list** yet; one general contract for all packs would let every definition honour it (not built here).

## Money

A column marked `"money": true` in a definition is dropped from the mail (and its attachment) for an audience that may not see money. `showMoney` per definition, per audience; the default is **governance yes, focal point yes, owner no**. Whether that default is right is the organisation's decision: change it per definition.

## The definition

One JSON file, `notify\<name>.json`. Unknown keys are a fault. All faults are reported together, before any query runs.

| Key | Meaning |
|---|---|
| `enabled` | `false` switches the definition off (default `true`). |
| `description` | Free text. |
| `resultSets` | Named result sets: `{ "name": { "view", "where", "orderBy", "maxRows" } }`. `where` is column-equals (one value per column), `orderBy` is `["Col", "Col DESC"]`, `maxRows` caps the read (default 50,000; more rows is an error, not a silent cut). |
| `sections` | The tables of the mail, see below. |
| `scalars` | `{ "resultSet", "fields": [{ "token", "field", "format" }] }`: each column of the **first row** of one set becomes a token (empty text when the set has no row). For summary tiles. |
| `ledger` | The notice ledger of the definition: `{ resultSet, pack, rule, key, remindEveryDays (7), escalateAfterDays, whenStale (hold or say), digestOver (25), exceptionWarnDays (14) }`. `resultSet` is the set of findings; `pack`, `rule` and `key` name its columns (defaults `Pack`, `Rule`, `ObjectKey`). It adds the result sets `escalated`, `closed`, `held`, `observed`, `unknown`, `exceptions` and `byrule` that sections may read. |
| `showMoney` | `{ all, scope, owner }` true or false: whether an audience sees columns marked `money`. Default: `all` and `scope` yes, `owner` no. |
| `asOfField` | Column of the first result set whose first row gives `{{AS_OF}}` (date). Without it, or when it is not a date, `{{AS_OF}}` is the run date. |
| `tiers` | `all`, `scope`, `owner`, see below. |
| `bodyTemplate` | HTML template, a path inside `notify\` (for example `templates\owner-list.html`). |
| `theme` | `light` (default), `dark`, `unicorn`, or a CSS file in `notify\themes\`. A missing theme falls back to light with a warning. |
| `attachIfOver` | Attach a CSV when a section has more rows than this (default 20). |
| `tokens` | Static tokens: `{ "INTRO": "text" }`. Text only; it is encoded when it goes into the body. |
| `sendIfEmpty` | Send even when there are no rows (default `false`). |
| `strictTokens` | An unknown `{{TOKEN}}` is an error (default `true`). |
| `allowMailto` | Allow `mailto:` links (default `false`). |
| `allowedLinkHosts` | Hosts a link may point to when its host comes from data, for example `["sharepoint.contoso.com", "*.contoso.com"]`. Exact host or `*.suffix`, case-insensitive; `*.contoso.com` does not match `contoso.com` or `evil-contoso.com`. |

### Sections

| Key | Meaning |
|---|---|
| `id` | Letters and digits. Gives the tokens `{{SEC_<ID>}}` (the HTML), `{{SEC_<ID>_COUNT}}` and `{{SEC_<ID>_<AGG>}}`. |
| `resultSet` | The set the rows come from. |
| `where` | `{ "Column": value }` or `{ "Column": [v1, v2] }`, equality, applied in memory after the read (text without regard to case). One view with a `Status` column can feed a "critical" and a "warning" section. Thresholds belong in the view or a setup table, never here. |
| `heading`, `countLabel`, `emptyText` | Text. `countLabel` may use `{{COUNT}}`. |
| `maxRows` | Rows shown (default 20). The rest: "N more rows in the attachment" (or "not shown" when there is no attachment). |
| `columns` | `{ field, label, format, maxLength, link, cssClass, cssClassMap, money }` (`money: true`: dropped for an audience that does not see money). A class comes only from `cssClass` (one fixed class, pattern-checked) or from `cssClassMap` (`{ "Critical": "cell-critical" }`, chosen by the cell's own value); no data value is ever written into a class attribute. `format`: `number`, `decimal`, `percent` (0.25 shows as 25.0%), `date`, `none`. No `columns`: every column of the rows. |
| `hideIfEmpty` | `true`: the section is left out when it has no rows (the governance sections of the ledger). |
| `rowClass` | `{ "field": "Status", "map": { "Critical": "row-critical" } }`. The class comes **only from the map**; a value not in the map gets no class. |
| `aggregates` | `{ name, op, field, format }`; `op`: `sum`, `count`, `max`, `min`, `first`. Over all rows of the section, not only the shown ones. |
| `attachIfOver`, `attachmentColumns` | Per section. The CSV has `attachmentColumns`, else the section's column fields, else all columns. |

A column `link` is a template with `{Field}` placeholders (any column of the row, URL-escaped) or `{Field|raw}` (not escaped, for a value that is a URL itself). When the **host** of a link comes from data (the template starts with a placeholder, or has one before the first `/` of `https://...`), the link is written only if the resolved host is on `allowedLinkHosts`; with no list it is plain text, and a definition with such a link and no list is invalid. A fixed literal host needs no list. Example: `https://contoso.example/group/{ObjectKey}`.

### Tiers

Each tier is optional (`"enabled": false` or leave it out) and chosen at run time with `-Tier`.

| Tier | One mail per | Recipients | Keys |
|---|---|---|---|
| `all` | run | fixed (`to`), or a name in `recipients.json` (`toScope`) | `to` or `toScope`, `listUnresolved`, `subject`, `sections` |
| `scope` | distinct value of a column | the addresses mapped to that value in `notify\recipients.json` | `scopeColumn`, `subject`, `sections` |
| `owner` | distinct value of `groupBy` | the distinct valid addresses found in all `toFields` columns of the group's rows | `groupBy`, `toFields`, `nameField`, `ccScopeColumn`, `subject`, `sections` |

- `recipients.json` is `{ "Finance": ["a@contoso.com"], "Sales": "b@contoso.com" }`.
- Rows whose scope value is empty are **not** a skipped scope: they are collected in one bucket, reported as `unscoped: <n> rows` in the tier summary and in `-WhatIf`, get no scope mail, and count neither as a skip nor as a failure; they still go to tier `owner` when they have recipients. A scope with a value but no mapping (or no valid address) is **counted and logged as skipped**. It does not stop the other tiers, nor tier `owner` for the people in that scope.
- `ccScopeColumn` (owner tier) adds the recipients of the scope(s) the group's rows belong to as cc.
- `nameField` gives `{{OWNER_NAME}}` for the greeting. A name is never made from the address.
- `sections` limits the tier to some sections (default all). A group with no rows in those sections gets no mail.
- "Nothing to send" means no rows in any result set that a section reads (a set that only feeds `scalars` does not count), unless `sendIfEmpty`.
- `-Scope <value>` narrows the scope tier, and the owner tier through `ccScopeColumn`.

### Templates and tokens

`{{TOKEN}}` is replaced literally and in one pass: a value that holds `$0`, `{{OTHER}}` or regex characters comes through unchanged. An unknown token is an error that lists every name (strict mode).

Built in: `{{SUBJECT}}`, `{{NAME}}`, `{{DATE}}` (`04 Mar 2026`), `{{AS_OF}}`, `{{TIER}}`, `{{SCOPE}}`, `{{OWNER}}`, `{{OWNER_NAME}}`, `{{TOTAL_ROWS}}`, `{{BODY_SECTIONS}}` (all sections of the tier in order), `{{THEME_CSS}}`, `{{THEME_OPEN}}`, `{{THEME_CLOSE}}`, `{{BANNER}}` (the test banner), plus the section tokens, scalar tokens and static tokens. Subjects may use the text tokens only.

Blocks: `{{#if TOKEN}}...{{/if}}` and `{{#unless TOKEN}}...{{/unless}}`. True means the token exists and is neither empty nor `0`. No nesting, no else, no expressions. Blocks are resolved on the template text before any value goes in, so a data value can never open or close a block. A malformed or nested block is a fault.

### Themes

A theme is `notify\themes\<name>.css`: table-layout friendly, no images, no scripts, no external resource (a file with `url()`, `@import` or markup is refused). `light`, `dark` and `unicorn` ship; each has `row-critical`, `row-warning`, `row-ok`, `cell-critical`, `cell-warning`, `cell-ok`.

Every theme also adds `<meta name="color-scheme" content="light only">` and its `supported-color-schemes` twin to the head (when the template has one) and a white `bgcolor` to a body that has none, so dark-mode mail clients do not invert the tables.

A theme may have decoration in `<name>.theme.json`, from a fixed vocabulary: `bodyOpen` / `bodyClose` lists of `{ "stripe": { "height", "cells" } }` (a one-row table of cells, each with its own `bgcolor`, colours walked round the hue circle in code) and `{ "emojiBanner": ["&#129412;"], "background": "#ff6eb4" }`, and `greeting: { before, after }` put around "Dear <name>," once. Emoji are HTML entities only. No theme name is known to the engine. `unicorn` is the light theme plus two rainbow stripes (9 and 5 px, 42 cells), a pink emoji banner at the top and under the bottom stripe, and a unicorn and rainbow around the greeting.

## Attachments

A section with more rows than `attachIfOver` gets a CSV: UTF-8 with a byte order mark, RFC 4180 quoting, CRLF. A text cell that starts with `=`, `+`, `-`, `@`, tab or CR gets a leading apostrophe (spreadsheet formula injection); numbers are left alone. The file is named from the notification name, the scope or owner and the date (`group-ownership-sales-20260304.csv`), written to a unique temp folder and removed after the run. XLSX is not offered: it would need a library.

## The outbox: a stable contract

The default sender is the **outbox**: every mail is written as files into `paths.outbox` (default `<config dir>\outbox`). Nothing leaves the computer. The files are a contract: any mail tool can deliver them without knowing MGG.

For each mail, `<n>` is a running number (`001`, `002`, ... , continuing after the highest number in the folder; nothing is overwritten) and `<slug>` is the definition name, plus the recipient or scope for a per-person mail (`my-actions-ada-lovelace-contoso-com`):

| File | What it is |
|---|---|
| `<n>-<slug>.json` | The **envelope**, UTF-8 JSON: `contract` (1), `definition`, `tier`, `builtAt` (UTC, ISO 8601), `to` (list), `cc` (list), `subject`, `html` (file name of the body), `eml` (file name of the whole mail), `attachments` (names), `attachmentFiles` (file names in this folder), `rows`. |
| `<n>-<slug>.html` | The body, UTF-8, self-contained HTML (inline CSS, no images, no scripts, no external resources). |
| `<n>-<slug>.eml` | The whole mail as RFC 5322 / MIME: `To`, `Cc`, `Subject` (RFC 2047 when not ASCII), `Date`, `X-MGG-Definition`, an HTML part and each attachment, base64. There is **no `From`**: the sender is your mail system's. `X-Unsent: 1` makes a mail client open it as a draft. |
| `<n>-<slug>.<name>` | A copy of each CSV attachment. |

Rules a delivery tool can rely on: a mail is complete when its `.json` exists (it is written last); the `.html` and `.eml` carry the same content; the subject in the envelope is the subject in the `.eml`; the contract number changes only when a field changes meaning. A tool that sends the outbox should move or mark the files it has sent: MGG never reads the outbox back, and a file left in the folder is a mail not yet handled.

## Delivery (optional, off by default)

The product's promise is exact: **collectors only read; by default nothing is sent.** An optional sender, switched off until you configure it, can hand notification mail to a mail system from **one mailbox you name**. Notification is part of governance, and sending a mail does not change any data in the tenant. The sender **cannot read mail**, and no collector declares a mail permission (the claims test fails if one does).

You do not need it: the outbox is a complete result, and any tool of your own can deliver it (above). If you want MGG to deliver, use it in this order.

### 1. A separate app registration, one mailbox

The sender is the `mail` connector. It has **its own sign-in**: `connectors.mail.auth` (tenant id, client id, certificate or sealed secret), exactly as `connectors.spo.auth` gives SharePoint its own app. Unlike the other connectors it does **not** inherit the collector's app: with no `connectors.mail.auth` the sender refuses to run, unless the config says in so many words `"connectors": { "mail": { "shareCollectorApp": true } }` (not recommended: the collector's app would then hold a send permission).

This is the general pattern the product is designed for: **permissions spread over several app registrations, one per connector**, each holding only what its connector needs, so the collector's app keeps read permissions only, the SharePoint app its own, and the sending app one permission, scoped to one mailbox.

1. Register a new app (for example "MGG notification sender"). Give it one application permission: **Mail.Send**. Grant admin consent. Give it a certificate (preferred) and put its thumbprint into `connectors.mail.auth`.
2. **Restrict the app to the one sender mailbox. This is not optional.** `Mail.Send` as an application permission lets the app send as **any mailbox in the tenant** unless the tenant limits it. Use Exchange RBAC for Applications with a management scope that contains only the sender mailbox (or, the older way, an application access policy for a mail-enabled security group that holds only that mailbox). Commands are in "Restricting the app" below. The sender prints this reminder on its first live run.
3. **Check it** (manual, never done by MGG): with the app's own identity, a send from a mailbox **outside** the scope must be refused (Graph answers 403). If it is not refused, the restriction is not in force; do not go live.

### 2. The sender mailbox is usually a shared mailbox

Use a **shared mailbox** (no licence is needed while it is under the size limit) as `from`, for example `governance-notices@contoso.com`. Graph `POST /users/{from}/sendMail` sends as it. Replies go to that mailbox: make sure someone reads it, or set `replyTo` to a mailbox that is read. The mailbox must exist; MGG does not create it.

### 3. The config

```json
"connectors": {
  "mail": { "auth": { "tenantId": "contoso.onmicrosoft.com", "clientId": "<the sender app>", "thumbprint": "<its certificate>" } }
},
"notify": {
  "maxMailsPerRun": 200,
  "delivery": {
    "sender": "graph",
    "from": "governance-notices@contoso.com",
    "replyTo": "it-governance@contoso.com",
    "mode": "test",
    "testRecipient": "you@contoso.com",
    "allowedRecipientDomains": ["contoso.com"],
    "maxPerRun": 50,
    "resendAfterDays": 7
  }
}
```

| Key | Meaning |
|---|---|
| `sender` | `outbox` (default) or `graph`. |
| `from` | The ONE mailbox address the mail is sent from (required for `graph`). |
| `replyTo` | Optional: where replies go. |
| `mode` | `outbox` (default: nothing is sent), `test`, `live`. |
| `testRecipient` | In `test` mode every mail goes to this one address only, with the real recipients shown at the top of the body and in the subject (`[TEST for ...]`). Required for `test`. |
| `allowedRecipientDomains` | Required and non-empty for `live`. A recipient outside the list is not sent to; the refusal is logged and counted as failed. |
| `maxPerRun` | Default 50. A run that would send more stops **before sending anything** and says how many it would send. |
| `resendAfterDays` | Default 7. The same definition is not sent to the same recipient again inside this window; a changed content plus `-Force` sends it again. The window is kept in the sent-log (table `NotifySent`, which holds hashes, not bodies). |

### 4. The modes, in the order to use them

1. **outbox**: `Send-MggNotification.ps1 -Name x` builds files. Look at them.
2. **`-WhatIf` with `-Deliver`**: shows recipient, subject and size of every mail; sends nothing.
3. **test**: `mode: "test"`, then `Send-MggNotification.ps1 -Name x -Deliver`. Everything goes to you. The console page offers "Send in test mode" for the same run when a test recipient is configured.
4. **live**: `mode: "live"` with `allowedRecipientDomains`, then `-Deliver` on the command line. **Live sending is from the command line only; there is no button for it.**

Never on a demo store (demo marker or `"demo": true`): the command refuses with the demo message. A failed send is recorded and does not stop the run. Each send or refusal is one log line: definition, masked recipient, mode, result; never the body. The sender does not retry a send (a retry after an unclear answer could deliver twice); run it again for the failed ones. Attachments are carried as in the outbox; the subject and body are exactly what the outbox would have written.

### Restricting the app (commands, as text; run them yourself)

Exchange RBAC for Applications (current way):

```
New-ServicePrincipal -AppId <app id> -ObjectId <service principal object id> -DisplayName "MGG notification sender"
New-ManagementScope -Name "MGG sender mailbox" -RecipientRestrictionFilter "PrimarySmtpAddress -eq 'governance-notices@contoso.com'"
New-ManagementRoleAssignment -App "MGG notification sender" -Role "Application Mail.Send" -CustomResourceScope "MGG sender mailbox"
Test-ServicePrincipalAuthorization -Identity "MGG notification sender" -Resource governance-notices@contoso.com     # InScope = True
Test-ServicePrincipalAuthorization -Identity "MGG notification sender" -Resource someone.else@contoso.com          # InScope = False
```

Application access policy (the older way):

```
New-ApplicationAccessPolicy -AppId <app id> -PolicyScopeGroupId notices-senders@contoso.com -AccessRight RestrictAccess -Description "MGG sender: this mailbox only"
Test-ApplicationAccessPolicy -Identity governance-notices@contoso.com -AppId <app id>      # AccessCheckResult: Granted
Test-ApplicationAccessPolicy -Identity someone.else@contoso.com -AppId <app id>            # AccessCheckResult: Denied
```

Check the restriction once by hand: send as another mailbox with the app's identity and expect a refusal. (Policy changes can take time to apply.)

### Why there is no SMTP sender

`System.Net.Mail.SmtpClient` is the only SMTP client PowerShell 7 offers without a new package, and Microsoft marks it obsolete for new development: it has no modern authentication, no implicit TLS, and weak control of the TLS handshake. A package would be a new dependency in a product that has none for this. So the product ships the **Graph sender and the outbox contract**. An organisation with an SMTP relay delivers the `.eml` files with its own tool (a relay accepts them as they are; add the `From` the relay requires).

## The command

```
pwsh -NoProfile -File src\Send-MggNotification.ps1 -Name group-ownership -WhatIf
pwsh -NoProfile -File src\Send-MggNotification.ps1 -Name my-actions -Deliver
pwsh -NoProfile -File src\Send-MggNotification.ps1 -List
```

The second line is the optional sender (Delivery): test or live as configured. Options you can add to a line: `-ConfigPath <file>`, `-Tier all,scope,owner`, `-Scope Sales`, `-TestRecipient me@contoso.com`, `-Mode new` or `-Mode open`, `-Force` (with `-Deliver`).

`-WhatIf` renders everything and reports counts per tier; it writes and sends nothing. `-List` shows each definition and whether it is valid. With `-Deliver`, `-WhatIf` also prints recipient, subject and size of each mail. `-Mode` is `open` (default) or `new`. `-Force` sends again inside `resendAfterDays` when the content changed. Exit: 0 done (also nothing to send, a skipped scope); 1 at least one mail failed; 2 configuration, an invalid or unknown definition, or a delivery over `maxMailsPerRun`.

Each run logs one line per tier (`planned`, `built` for the outbox or `sent` for a real delivery, `skipped`, `failed`, and for the scope tier `unscoped=<n> rows`). Addresses in the log are masked as `a***@contoso.com`.

## Worked example on the demo store

```
pwsh -NoProfile -File tools\New-MggDemoStore.ps1 -Output demo\mgg-demo.db -WriteConfig demo\mgg.json      # also installs notify\views.sql
pwsh -NoProfile -File src\Send-MggNotification.ps1 -ConfigPath demo\mgg.json -List
pwsh -NoProfile -File src\Send-MggNotification.ps1 -ConfigPath demo\mgg.json -Name my-actions -WhatIf
pwsh -NoProfile -File src\Send-MggNotification.ps1 -ConfigPath demo\mgg.json -Name my-actions

# on a store you installed yourself: pwsh -NoProfile -File src\Install-MggReport.ps1 -ConfigPath <config> -File notify\views.sql
```

`notify\views.sql` holds the views the definitions read, small selects over the packs' own views and the contracts (`Mgg_Action`, `Mgg_Ownership`, `Mgg_ObjectEntity`); install it after the apps, groups and home packs. The mails are in `demo\outbox`: open the `.html` files in a browser.

- `app-credentials`: expired and soon-to-expire secrets and certificates, tier `all` only. Four tiles from `scalars`, a red banner from `{{#if EXPIRED}}`, two sections ("Already expired", "Expiring soon") from one view through `where`, rows coloured through `rowClass`.
- `group-ownership`: findings of the groups pack (`Mgg_Action` joined to `Mgg_Ownership` and the owner's directory record). All three tiers: the governance team, one mail per department (recipients from `notify\recipients.json`), one mail per owner with the department in cc. A group with no owner has nobody to write to: it appears in the tier `all` mail only.

Edit `notify\recipients.json` to your own departments. The shipped addresses are invented.

## The console page

"Notifications" in the console lists the definitions (name, description, enabled, audiences, views read, last run) with three actions. **Preview** renders one recipient's mail in the page from current data and writes nothing. **Build to outbox** runs the same build as the command (a local write: the outbox folder and the notice ledger); it is allowed on a demo store, where the page shows the outbox as a file name, not a path. **Send in test mode** appears only when a sender, mode `test` and a test recipient are configured, and never on a demo store. The outbox list shows each mail (file, recipient, definition, built at) with a link that opens the built mail in the page. There is no live-sending control: live sending is `Send-MggNotification.ps1 -Name ... -Deliver` on the command line. The page says in one line: "MGG builds the mails; it does not send them. Delivery is yours: point your own mail tool at the outbox."

## Not built

- **Confirmation by reply mail** (a campaign where the recipient replies and the reply is matched and recorded). It needs reading a mailbox, which the product does not do; it is a decision for the owner of the product.
- A general accepted list for every pack (see above).
- Domains whose data the packs do not carry yet: Power BI sharing, Power Platform, guests and inactive users as notification definitions (the data for guests and inactive users is in the identity pack; the definitions are not written).

## Safety rules

- Every data value is HTML-encoded in text positions.
- Values in attributes are validated, not only encoded. A class comes only from the definition (`cssClass`, `cssClassMap`, `rowClass.map`), must match `^[A-Za-z0-9_-]{1,40}$`, and no data value is ever written into a class attribute. A link whose host comes from data needs the host on `allowedLinkHosts`. A link is written only when the result is an absolute `https` URL (or `mailto:` when `allowMailto`) without white space, quotes, angle brackets or user info; otherwise the cell is plain text.
- Addresses are checked with a conservative pattern, de-duplicated without regard to case, and a mail never goes out with no valid recipient.
- Subjects lose CR and LF.
- The engine reads through the store seam and writes no SQL. The command opens the store read-only for reading; its only writes are the notice ledger, the run record and the sent-log (`NotifyLedger`, `NotifyRun`, `NotifySent`), through the seam, and only when mails are really built or sent.
- A hard cap on a delivery run (`maxMailsPerRun`; with `-Deliver` it also stops `-WhatIf`). Building to the outbox sends nothing, so a build over the cap goes on and logs how many mails it built and which limit would stop a delivery. Try a definition with `-WhatIf` and `-TestRecipient` first.
- The log holds masked addresses, counts and names, never a body.

## Deliberately not there

- XLSX attachments (needs a library; CSV opens in Excel).
- Scheduling. Run the command from the scheduler you already use.
- A full run history. `NotifyRun` keeps one row per real run (definition, time, mode, sender, mails); the per-tier counts are in the log.
- Unsubscribe and per-recipient preferences. Recipients are a file you own.
- Conditions other than `{{#if}}` / `{{#unless}}`, loops, nested blocks.
- Retry. A failed mail is counted and logged; run again for it (the optional sender never retries a send by itself).
