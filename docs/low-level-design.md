# Low-level design: the decisions and the reasons

This page is for an experienced Microsoft 365 administrator or engineer who reads the code for the first time and asks "why is it done this way and not the obvious way". It knows Graph, PnP PowerShell and the Exchange module by name and has not seen this code.

The architecture is in [architecture.md](architecture.md) and the contract in [../DESIGN.md](../DESIGN.md). They say what the parts are. This page says why they are shaped as they are, what that costs, and which file and test pin the behaviour. Per-feed pages are in [collectors/README.md](collectors/README.md).

## How to read this page

Every decision has the same four parts.

| Part | Content |
|---|---|
| What the code does | the behaviour, with file and function names |
| Why | the reason, followed by its source in brackets |
| What it costs | the trade-off |
| Where to look | files, and tests that pin the behaviour |

**Rule for the Why parts.** A reason is written down only when it can be pointed to: a comment in the code, an existing document, a test name or assertion, or a property of the code that makes the reason evident. The source is in brackets. Where none of these exists the text says `Reason not recorded.` and the question is repeated in the last section, [Open: reasons to be supplied by the author](#open-reasons-to-be-supplied-by-the-author).

Test names are quoted as the suites print them (`Test-Http.ps1` check `H8`, and so on). All suites are plain `pwsh` scripts without Pester; `PASS` or `FAIL <check>` per line, the exit code is the number of failures ([tests\Test-Http.ps1](../tests/Test-Http.ps1) header).

## Contents

| # | Decision |
|---|---|
| 1 | [Direct REST calls instead of SDK and PnP modules](#1-direct-rest-calls-instead-of-sdk-and-pnp-modules) |
| 2 | [The request budget and throttling](#2-the-request-budget-and-throttling) |
| 3 | [Certificate sign-in, no client secret for SharePoint, sealed secrets](#3-certificate-sign-in-no-client-secret-for-sharepoint-sealed-secrets) |
| 4 | [Read-only by construction](#4-read-only-by-construction) |
| 5 | [The collector shapes: sweep, visit, delta](#5-the-collector-shapes-sweep-visit-delta) |
| 6 | [Loads, raw landing, `_Current` views, history](#6-loads-raw-landing-_current-views-history) |
| 7 | [The feed header](#7-the-feed-header) |
| 8 | [The store seam](#8-the-store-seam) |
| 9 | [Views and kept results](#9-views-and-kept-results) |
| 10 | [The contracts a report pack fills](#10-the-contracts-a-report-pack-fills) |
| 11 | [Setup tables as CSV: settings are data](#11-setup-tables-as-csv-settings-are-data) |
| 12 | [The console](#12-the-console) |
| 13 | [PowerShell 7, SQLite and the pinned dependency restore](#13-powershell-7-sqlite-and-the-pinned-dependency-restore) |
| 14 | [What is deliberately not collected](#14-what-is-deliberately-not-collected) |
| 15 | [Testing approach](#15-testing-approach) |
| 16 | [Notifications: built as files, sent only by an optional sender](#16-notifications-built-as-files-sent-only-by-an-optional-sender) |
| 16 | [Join-key indexes and the shape of `_Current`](#16-join-key-indexes-and-the-shape-of-_current) |
| 17 | [One runner per store, and the host list](#17-one-runner-per-store-and-the-host-list) |
| 18 | [Header-only collectors](#18-header-only-collectors) |
| 19 | [What the HTTP record keeps and does not keep](#19-what-the-http-record-keeps-and-does-not-keep) |
| 20 | [A token goes only to its own host](#20-a-token-goes-only-to-its-own-host) |
| 21 | [Empty landing tables for reports](#21-empty-landing-tables-for-reports) |
| 22 | [The publish hook](#22-the-publish-hook) |
| 23 | [The visit decision table](#23-the-visit-decision-table) |
| 24 | [Delta state is saved with the data](#24-delta-state-is-saved-with-the-data) |
| 25 | [A finding has a memory; it closes only on fresh data](#25-a-finding-has-a-memory-it-closes-only-on-fresh-data) |
| 26 | [A conversation can ask the store, only through named views](#26-a-conversation-can-ask-the-store-only-through-named-views) |
| 27 | [Use is what the services record, never the last sign-in](#27-use-is-what-the-services-record-never-the-last-sign-in) |

---

## 1. Direct REST calls instead of SDK and PnP modules

### What the code does

All calls to Microsoft Graph, SharePoint Online and the Power BI admin API go through one function, `Invoke-MggApi` in `src\lib\Mgg.Http.psm1`. It builds an `Invoke-WebRequest` call with `-SkipHttpErrorCheck`, sets the bearer token, and decides itself what a status code means. Paging is `Get-MggAll` (follows `@odata.nextLink`, or `odata.nextLink` for SharePoint). The token is requested by the same module with `Invoke-RestMethod` (`Get-MggToken`).

The connector table `$script:Connectors` in that file has three entries:

| Connector | Base address | Token scope | Next link |
|---|---|---|---|
| `graph` | `https://graph.microsoft.com/v1.0` | `https://graph.microsoft.com/.default` | `@odata.nextLink` |
| `spo` | none: the `-SiteUrl` of the call | `https://{host}/.default`, host of the called URL | `odata.nextLink` |
| `powerbi` | `https://api.powerbi.com/v1.0/myorg` | `https://analysis.windows.net/powerbi/api/.default` | `@odata.nextLink` |

How the endpoints are used:

- **Graph.** Plain GET on v1.0 paths (`/users`, `/groups/delta`, `/servicePrincipals/{id}/owners`, `/reports/getMailboxUsageDetail(period='D7')`). One collector uses the beta address (`graph-app-signin-activity`, an absolute URL on the same host). Two read-only POSTs exist (`graph-room-schedule`, `calendar/getSchedule`; `powerbi-scan`, `/admin/workspaces/getInfo`); see decision 4. No `$batch` request is made anywhere.
- **SharePoint.** REST under `/_api/` of the site collection (`/_api/site`, `/_api/web/AllProperties`, `/_api/web/roleassignments`, `/_api/web/sitegroups/getbyid(<id>)/users`), and one GET per site against the admin host (`/_api/SPO.Tenant/sites('<id>')` in `collectors\spo-site-admin.ps1`). Only GET. No CSOM request is made; the word appears in comments only.
- **Exchange Online.** The one exception. `src\lib\Mgg.Exo.psm1` calls `Connect-ExchangeOnline` of the `ExchangeOnlineManagement` module (app-only, once per process) and the collectors call `Get-EXOMailbox`, `Get-EXOMailboxStatistics`, `Get-EXOMailboxPermission`, `Get-EXOMailboxFolderStatistics`, `Get-EXOMailboxFolderPermission`, `Get-EXORecipientPermission`, `Get-CalendarProcessing` and a few `Get-*` cmdlets. The module is installed by the administrator; the engine never installs or imports it at load time, and a missing module makes the feed wait (`waiting feed=<name> reason=exchange-module-missing`). Exactly: the module is `ExchangeOnlineManagement`; the engine never imports it (there is no `Import-Module` of it in `src\`), it only checks that it is installed (`Test-MggExoAvailable`: the module list, or `Connect-ExchangeOnline` already being a command) and calls `Connect-ExchangeOnline` once per process with `-AppId`, `-Organization` (`exo.organization`, default `<tenantName>.onmicrosoft.com`) and the app-only certificate, by `-CertificateThumbprint` or by `-CertificateFilePath` with the password read from the environment variable named by `auth.pfxPasswordEnv`; a client secret is refused. The cmdlets the `exo-*` collectors call are `Get-EXOMailbox`, `Get-EXOMailboxStatistics`, `Get-EXOMailboxPermission`, `Get-EXOMailboxFolderStatistics`, `Get-EXOMailboxFolderPermission`, `Get-EXORecipientPermission`, `Get-CalendarProcessing`, `Get-DistributionGroup`, `Get-DynamicDistributionGroup`, `Get-DynamicDistributionGroupMember`, `Get-MailContact`, `Get-MailUser` and `Get-Recipient`. The tests define these as global fake functions, so the module is never imported and no Exchange is reached.

No Graph SDK, PnP or Az module is imported anywhere. Because the tests shadow `Invoke-WebRequest`, `Invoke-RestMethod` and `Start-Sleep` by global functions, the HTTP layer calls them by those names.

### Why

- **No module dependency to install on a server.** The code contains no `Import-Module` of any Microsoft or gallery module except for the Exchange exception, so there is nothing to install, version or update next to it. [evident from code; `docs\security-assessment.md` section 7: "The engine uses no PowerShell module from the gallery"; section 6 lists no `Install-Module` or `Save-Module` hit]
- **Exchange is the exception because the module is faster.** [comment at the top of `src\lib\Mgg.Exo.psm1`: "the module is much faster than a hand-made call to its REST endpoint"]
- **One place decides read-only, host pinning, throttling and counting.** All outbound HTTP is in one module, and a test enforces that. [evident from code; `tests\Test-SecurityClaims.ps1` check `C2`: "outbound HTTP is made in Mgg.Http.psm1 only"; `tests\Test-Collectors.ps1` check `G2`: "collectors go through the connector functions only (no module, no direct HTTP)"]
- **The HTTP functions can be replaced in tests by name, so no test can reach a tenant.** [comment at the top of `src\lib\Mgg.Http.psm1`: "all called by those names so tests can shadow them with global functions"]
- **Why REST and not PnP, for SharePoint: speed.** With a module such as PnP PowerShell every site needs its own connect and disconnect, which alone costs a little under a second per site. Across many sites that overhead dominates the run; a direct REST call with a token already held has no such per-site cost. Direct REST was several times faster in the author's experience. [author's statement]
- **Why REST for SharePoint: throttling.** SharePoint REST has its own throttling allowance, separate from Microsoft Graph's and, in the author's experience, higher. The author believes that allowance is counted per site rather than per tenant, but has no proof; this is an unverified belief, not a finding. [author's statement] The repository's own documentation says something different about the unit of the limit: "every app has its own limits in a tenant, but 'multiple applications running against the same tenant share the same resource bucket, and in rare occurrences can cause rate limiting when too many applications send requests at the time', and its resource-unit limit has a tenant-wide part" ([throttling.md](throttling.md) section 2, "Who feels your calls"). The two statements are left side by side and not resolved here. Whichever way SharePoint counts its allowance, per site or per tenant, the point stands that calls to SharePoint REST do not draw on the same allowance as Microsoft Graph, so the collector's SharePoint work does not compete with whatever other, unknown applications and other Graph endpoints are consuming in the tenant at the same time. This part of the reason does not depend on the per-site question. [author's statement]
- **Why REST and not the Graph SDK, for Graph: independence from the host's modules.** A collector that calls the API directly does not depend on a module being present, on its version, or on conflicts between module versions on a shared server. [author's statement] This is the general reason for APIs over PowerShell modules and it answers the Graph half of this decision.
- **Why Exchange Online is the exception: the author's understanding.** The one module the tool depends on is the Exchange Online PowerShell module, which in the author's experience is the most temperamental of them. The author's understanding is that Exchange Online's own REST interface is not publicly documented for direct use; the author is not certain of that point. [author's statement] The code comment quoted above gives a speed reason and speaks of "a hand-made call to its REST endpoint"; the two statements are left side by side and not resolved here.
- **Why the Exchange module and not Microsoft Graph for Exchange data.** Coverage: Graph does not expose all Exchange properties, nor all kinds of mail-enabled objects; the Exchange cmdlets do. Speed: for this data Graph is significantly slower than the Exchange module, in the author's experience. Throttling: Graph calls draw on the common Graph allowance shared with everything else using Graph in the tenant; the Exchange module does not. [author's statement]

### What it costs

- The engine carries its own client: certificate assertion signing, paging, retry, throttling, the mapping of status codes to outcomes. That is code that an SDK would provide.
- Nothing validates a request against a model. Endpoint details that were written from documentation and not seen in an answer are marked `VERIFY ON TENANT` in the collector files; the per-feed pages quote them.
- SharePoint property names come back in OData form (`_x005f_`, `OData_` prefix). `ConvertFrom-MggSpoName` decodes them by hand.
- The Exchange path breaks the single-HTTP-layer rule: its calls are not counted in the HTTP record and no pacing applies ([throttling.md](throttling.md) section 2, row "Exchange Online"). The read-only guard for it (`Assert-MggExoReadOnly`) parses the collector and refuses anything but `Get-*`, `*-Mgg*`, a function defined in the file and a short utility list. Its own comment says it guards "against MISTAKES", not malice: .NET method calls are not inspected, and the real guard is the view-only Exchange role of the app registration.
- The module must be installed and kept current by the administrator on every host that runs an Exchange feed.

### Where to look

`src\lib\Mgg.Http.psm1` (`Invoke-MggApi`, `Get-MggAll`, `Get-MggToken`, `ConvertFrom-MggSpoName`), `src\lib\Mgg.Exo.psm1` (`Connect-MggExo`, `Test-MggExoAvailable`, `Assert-MggExoReadOnly`). Tests: `tests\Test-Http.ps1` (fake HTTP; checks `H1` to `H9`), `tests\Test-Exo.ps1` (the Exchange cmdlets are global fake functions and the module is never imported; `Test-MggExoAvailable` is steered by `$global:MggExoModule`), `tests\Test-Collectors.ps1` (`G2`), `tests\Test-SecurityClaims.ps1` (`C2`, `W2`).

---

## 2. The request budget and throttling

### What "budget" means in the code

There is **no request quota that is spent and refilled**. The engine does not count requests against a limit it knows, because the services do not publish one it could read ([throttling.md](throttling.md) section 2: Exchange limits "cannot be discovered programmatically"; SharePoint does not return the IETF `RateLimit` headers). The word "budget" is used for four different things, all of them limits on effort rather than a stock:

| Budget | Setting | Spent by | Ends when |
|---|---|---|---|
| Retries for errors | `retries`, `backoffSeconds` (per call) | each retry of a transport error, 408, 500, 502, 503 without `Retry-After`, 504; access denied once | the retries are used: the call throws a `Transient` or `Denied` error |
| Repeats after a refusal | `maxThrottleRetries` (per call) | each wait-and-repeat after a 429 or a 503 with `Retry-After` | used up, or the told wait exceeds `maxThrottleWaitSeconds`: the call throws `Throttled` |
| Longest wait | `maxThrottleWaitSeconds` | a cooldown | a longer wait is refused, not served |
| Time of a visit feed | `visitBudgetMinutes`, `collectors.<name>.budgetMinutes`, `-BudgetMinutes` | wall-clock time of one feed in one pass | the feed ends between two items (`ended=budget`) |

The budgets of a call are renewed at the next call: a test pins that ("the retry budget is per call: the next call repeats once again", `tests\Test-Http.ps1` `H6`). The visit-feed time budget is renewed at the next pass.

### What the code does

`Invoke-MggApi` resolves its settings in this order: the active policy of the feed (header key `policy`), the connector's own keys, the connector's `profile`, the module default (`Get-MggSetting`). Then, per call:

1. If the connector's cooldown bucket is cooling: wait the rest when it is at most `maxThrottleWaitSeconds`, otherwise throw `Throttled` without making the call. The bucket is `<connector>` or `<connector>|<policy>`, so a throttled feed on a policy does not stop other feeds of the same connector (`Get-MggBucket`).
2. If a gap is set (`minIntervalMs`, or the learned gap under `pacing: adaptive`, `Step-MggPacing`), wait for what is missing since the start of the previous call in the bucket.
3. Send. A 401 refreshes the token and repeats once.
4. A **refusal** is a 429, or a 503 that carries `Retry-After`. The wait is the header (seconds or an HTTP date) or `defaultCooldownSeconds`, clamped to 1 to 3600 (`Get-MggRetryAfter`). The bucket is set cooling (`Set-MggCooldown`). If the wait is at most `maxThrottleWaitSeconds` and fewer than `maxThrottleRetries` repeats were made, the engine waits the **full** time and repeats. Otherwise it throws a `Throttled` error with `RetryAfterSec`.
5. Other failures: 403 and a second 401 are `Denied` and are repeated once after the first backoff step; transport errors, 408, 500, 502, 504 and a 503 without `Retry-After` are `Transient` and retried with `backoffSeconds` up to `retries`; 404, 410, 423 and other 4xx are `Terminal` and thrown at once.

Defaults and the three shipped profiles (`$script:Defaults`, `$script:Profiles`; the same numbers are in `config\mgg.example.json`):

| Setting | gentle | balanced (module default) | aggressive |
|---|---|---|---|
| `minIntervalMs` | 500 | 0 | 0 |
| `retries` | 5 | 3 | 2 |
| `backoffSeconds` | 5, 15, 30, 60, 120 | 2, 5, 10 | 1, 3 |
| `defaultCooldownSeconds` | 120 | 60 | 30 |
| `maxThrottleWaitSeconds` | 300 | 120 | 60 |
| `maxThrottleRetries` | 5 | 3 | 2 |

**When the budget runs out in the middle of a run**, the outcome depends on the shape (`Get-MggOutcome` maps `Throttled` to the outcome `Retry`):

| Shape | What happens | Code |
|---|---|---|
| sweep | the load ends `Failed`; rows already flushed stay in the landing table but no `_Current` view shows them; the previous `Complete` load stays current; the next pass tries again; log `WARN throttle`, then `ERROR load` | `Invoke-MggSweepFeed` |
| delta | the load ends `Failed`; the saved state is unchanged, so the next run repeats from the old link | `Invoke-MggSweepFeed`, `Complete-MggLoad` |
| visit | the item gets outcome `Retry`: no attempt is used, due again after the told seconds (1 to 3600, default 60); when that wait exceeds `maxThrottleWaitSeconds`, the feed ends for this pass (`ended=throttled`), the load is `Complete` or `Partial` by its items, exit code 0 | `Invoke-MggVisitFeed`, `Set-MggVisitItem` |
| any, before the feed starts | a feed whose connector is cooling for longer than `maxThrottleWaitSeconds` is skipped for this pass (`WARN throttle ... action=skipped`) | `Invoke-MggPass` |
| visit, access denied | three items in a row that end `Denied` stop the feed for the pass (`ended=denied`, load `Partial`, exit code 1) | `Invoke-MggVisitFeed` |

### Why

- **A `Retry-After` is always waited in full.** SharePoint documents that throttled requests count against the limits, so retrying early makes it worse, and requires the header to be obeyed. [`docs\throttling.md` section 2, row "SharePoint Online `Retry-After`"; section 4: "The engine never takes a wait away"; test `P2` "after a refusal the Retry-After (30 s) is waited in full, before anything else"]
- **Pacing only changes the gap after a wait, never the wait.** [comment on `Step-MggPacing`: "This function can only change the gap that follows that wait, never shorten the wait"; `tests\Test-Throttle.ps1` `P1` "the Retry-After of the observation is returned in full, whatever the pace does"]
- **Access denied is repeated once only.** [comment in `Invoke-MggApi`: "a missing permission does not get better with the full backoff ladder, and on a visit feed that ladder would be paid for every item"]
- **Cooldown is per connector and policy.** [`DESIGN.md` section 5: "So a throttled feed on a policy does not stop other feeds on the same connector"; test `H8` "cooldown set for graph ..., not for the others"]
- **Three profiles, with `balanced` equal to the old behaviour.** [comment above `$script:Profiles`: "'balanced' is exactly the module default, so a tenant that names no profile behaves as it always did"; test `R1` "balanced by name gives the same numbers as no profile"]
- **Three access-denied items stop a feed.** [comment in `Invoke-MggVisitFeed`: "the app lacks the permission, and the next item will not fare better ... a missing permission costs three calls and one clear log line, not one failure per item"]
- **Why a feed gives up on a long refusal instead of sleeping.** Evident from the code: the runner is one process making one call at a time ([throttling.md](throttling.md) section 5: "The engine stays one process with one call at a time"), so a sleep of up to 3600 seconds would idle every other feed, whereas ending the feed lets the next feed run and the item is due again. The documents state the behaviour (`docs\throttling.md` section 4: "it ends a feed for the pass when a refusal asks for more than 60 seconds (the feed is tried again at the next pass)") and not this reason; it is repeated in the open questions.
- **Why a time budget for visit feeds.** [comments in `collectors\graph-service-principal-owners.ps1`: "Use a time budget (visitBudgetMinutes) on a large tenant; each item's state is saved with its rows, so the next pass resumes where this one stopped"; comment in `Invoke-MggPass`: visit feeds run "the one whose last load started longest ago first ... so that feeds with a time budget take turns"]
- **Why the numbers of the profiles, the pacing constants (x2, x1.25, 20 quiet calls) and the 3600 s clamp.** Reason not recorded.

### What it costs

- `aggressive` has no gap between calls and gives up on a refusal of more than 60 seconds; it "is the one that gets refused" and uses a larger share of a limit that other applications of the tenant share ([throttling.md](throttling.md) section 4).
- `gentle` allows at most two calls a second plus long waits; a first full load of a large tenant "may need days".
- SharePoint sends no early signal, so adaptive pacing learns from refusals only.
- Exchange calls are not counted and not paced.
- A throttled sweep fails as a whole; there is no partial sweep. A visit feed loses nothing, because each item's state is saved with its rows.
- Limits are shared with other applications of the tenant; pushing to the limit "can be felt by other applications" ([throttling.md](throttling.md) section 2).

### Where to look

`src\lib\Mgg.Http.psm1`: `Invoke-MggApi`, `Get-MggRetryAfter`, `Get-MggSetting`, `Get-MggBucket`, `Set-MggCooldown`, `Get-MggCooldown`, `Wait-Mgg`, `Step-MggPacing`, `Get-MggPaceStart`, `Get-MggOutcome`. `src\Invoke-Mgg.ps1`: `Get-MggBudget`, `Get-MggMaxWait`, `Invoke-MggVisitFeed`, `Invoke-MggPass`. Documents: [throttling.md](throttling.md), [examples/graph-throttling.md](examples/graph-throttling.md). Tests: `tests\Test-Http.ps1` (`H5` to `H8`: 401 refresh, denied, transient, refusal, boundary at `maxThrottleWaitSeconds`), `tests\Test-Policy.ps1` (named policies and buckets), `tests\Test-Throttle.ps1` (`T1` counting, `P1` and `P2` pacing, `R1` profiles), `tests\Test-Runner.ps1` (`B1` and `B2`: time budget, `-BudgetMinutes`, resume).

---

## 3. Certificate sign-in, no client secret for SharePoint, sealed secrets

### What the code does

- **Default sign-in is client credentials with a certificate assertion.** `Get-MggToken` builds a JWT (`alg` RS256, `x5t` = certificate hash, `aud` = token endpoint, `iss` = `sub` = client id, `jti`, `exp` 10 minutes ahead), signs it with the RSA private key (`Get-MggCertificate` finds it by `auth.thumbprint` in `LocalMachine\My` or `CurrentUser\My`, or loads `auth.pfxPath` with the password named by `auth.pfxPasswordEnv`, `EphemeralKeySet` on Windows and Linux) and posts it to `https://login.microsoftonline.com/<tenant>/oauth2/v2.0/token`. The token is cached in memory per `clientId|scope` and reused while at least five minutes are left. Nothing is written to disk.
- **A client secret is an alternative for `graph`, `powerbi` and the default block.** An `auth` block holds exactly one method (`Test-MggAuthBlock`). The secret is stored only as sealed text (`mggseal:v1:...`), opened for the token request and cleared (`Get-MggClientSecretText`).
- **SharePoint and Exchange refuse a client secret.** `Get-MggToken` throws for connector `spo` ("SharePoint app-only sign-in needs a certificate; a client secret cannot be used for it"); `Connect-MggExo` throws the same for Exchange.
- **Per-connector apps.** `connectors.<name>.auth` is laid over the default `auth` block (`Get-MggAuth`), so one app registration per service is possible.
- **Sealing.** `src\lib\Mgg.Seal.psm1` seals a value with the sign-in certificate: an RSA PKCS#1 v1.5 SHA-256 signature over `mgg-seal-v1|<thumbprint>|<salt>` is the key material; HKDF-SHA256 turns it into a 256-bit key; AES-256-GCM encrypts with the setting name as associated data. The signature is made twice and compared; a provider that randomises padding, or an ECDSA key, is refused. Format: `mggseal:v1:<thumbprint>:<salt>:<nonce>:<tag>:<ciphertext>`. `Resolve-MggSecretSetting` opens it in memory and refuses plain text unless `allowPlainSecrets` is true (default false). `tools\Protect-MggSecret.ps1` seals; the console's Configuration page seals through the same code.
- **Where sealed text lives.** In the config file (`config\mgg.json`, git-ignored) under the setting named at sealing time (`auth.clientSecret`, `connectors.<name>.auth.clientSecret`). The certificate stays in the host's certificate store.

### Why

- **Certificate, not secret, for the default sign-in.** A non-exportable private key cannot be taken off the host; a secret is a string that "can be copied and used from any machine". [`docs\security-assessment.md` section 4, "A certificate is still preferred, and the risk is real"]
- **SharePoint never uses a client secret.** SharePoint REST app-only rejects an Entra client-secret token; it needs a certificate. The code refuses with a clear message instead of letting the sign-in fail at the service. [comment in `Get-MggToken`; `docs\architecture.md` section 7: "SharePoint REST and the Exchange module both need a certificate"; `docs\collectors\spo-site-admin.md` quotes the Microsoft page cited in the collector]
- **Exchange refuses a secret.** [`Connect-MggExo` message and `docs\architecture.md` section 7]
- **Why sealing derives the key from a signature.** The sign-in key is usually signing-only and not exportable, so a value cannot be encrypted to the certificate (RSA decryption answers "Access denied"); an RSA PKCS#1 v1.5 signature is deterministic, so a key can be derived from it. [comment at the top of `src\lib\Mgg.Seal.psm1`]
- **Sign twice, refuse ECDSA.** [same comment: "ECDSA signatures are not deterministic and cannot be used"; `docs\security-assessment.md`, "The determinism assumption, and the check"]
- **The sealing tool has no parameter for the secret.** "A secret given on the command line lands in shell history and in process lists." [`.DESCRIPTION` of `tools\Protect-MggSecret.ps1`]
- **The setting name is bound into the text.** A sealed value does not open under another name. [`tools\Protect-MggSecret.ps1` `.PARAMETER Name`; `tests\Test-Seal.ps1` "wrong name"]
- **`allowPlainSecrets` exists, default false, "for tests only".** [`docs\security-assessment.md` section 4]
- **Why both sign-in methods exist for Graph and Power BI.** Which method an organisation may use is a matter of its own policy; the tool does not decide that for it. Certificates are the recommended method. [author's statement] What the code enforces stays as described above: SharePoint and Exchange refuse a secret, and a secret is sealed before use.

### What it costs

- Sealed text is tied to one thumbprint: a new sign-in certificate means sealing again ([security-assessment.md](security-assessment.md), "Rotation").
- It protects a copied config, a backup or a repository leak. It does not protect against code running as the account that can use the key: such code can ask the key to sign and so open every sealed value, as the engine's own sign-in can.
- ECDSA certificates cannot be used for sealing.
- A secret sign-in is weaker than a certificate and exposed to anyone who ever saw it typed or shown.
- The certificate must be present on every host that runs the engine, in `LocalMachine\My` or `CurrentUser\My`, or as a PFX with its password in an environment variable.

### Where to look

`src\lib\Mgg.Http.psm1` (`Get-MggToken`, `Get-MggAuth`, `Get-MggCertificate`, `Test-MggAuthBlock`, `Get-MggClientSecretText`, `Hide-MggSecretText`), `src\lib\Mgg.Seal.psm1` (`Protect-MggSecret`, `Unprotect-MggSecret`, `Resolve-MggSecretSetting`), `tools\Protect-MggSecret.ps1`. Tests: `tests\Test-Http.ps1` (`H1` assertion verifies against the certificate and not another; `H2` PFX), `tests\Test-ClientSecret.ps1`, `tests\Test-Seal.ps1` (round trip, wrong name, wrong certificate, damaged text, ECDSA, no value in any error text), `tests\Test-SecurityClaims.ps1` (`S1` to `S3`, `Z1` to `Z4`).

---

## 4. Read-only by construction

### What the code does

Four independent layers, from the engine to the tenant:

1. **The HTTP layer refuses any method but GET** before a token is requested and before anything leaves the process, unless the caller passes `-ReadPost`. The refusal is a `Terminal` `MggHttpError` with the text `read-only: <method> is refused`.
2. **Exactly two collectors use `-ReadPost`:** `collectors\graph-room-schedule.ps1`, `POST /users/{room}/calendar/getSchedule`, because Graph offers free/busy only as a POST, and `collectors\powerbi-scan.ps1`, `POST /admin/workspaces/getInfo`, because the Power BI scanner takes its list of workspaces only as a POST. Neither call changes anything in the tenant; `-ReadPost` opens POST and no other method.
3. **Permission names are checked.** A collector's header `permissions:` line is parsed (`Get-MggPermissionToken`, `Get-MggPermissionTable` in `src\lib\Mgg.Setup.psm1`). `tests\Test-SecurityClaims.ps1` check `P1` accepts only names containing `.Read.` or `.ReadBasic.`, refuses any name containing `write`, `send`, `manage`, `fullcontrol` or `readwrite`, and allows three named exceptions with a reason each: `Exchange.ManageAsApp` (only `exo-*`, header must say "view-only Exchange role"), `Sites.FullControl.All` (six named SharePoint collectors) and `Calendars.ReadBasic.All` (only `graph-room-schedule`).
4. **Exchange collectors are parsed.** `Assert-MggExoReadOnly` runs at load time; a refused collector is logged `feed action=invalid` and not run.

The tests that pin it are static and run offline: no `-Method`, `-Body` or `-ReadPost` in any collector except the allow-listed line (`W1`, `Test-Collectors.ps1` `G2`); no Exchange, Graph, SharePoint or Entra write cmdlet in `src\` (`W2`); the only POST in `src\` is the token request (`W3`); every `exo` collector passes the guard (`W4`); a runtime check that a non-GET call is refused with zero HTTP calls (`Test-Http.ps1` `H9`).

### Why

- **The refusal sits in the one function that all calls pass.** [comment in `Invoke-MggApi`: "Rule 2: read-only. Checked before anything leaves the process, the token request included"; `DESIGN.md` rule 2]
- **`-ReadPost` is a statement by the caller, not a check of what the POST does,** so the test pins who may pass it. [`docs\security-assessment.md` section 1, row "Method guard"]
- **The Exchange guard is for mistakes (a copied `Set-Mailbox` line); the real guard is the view-only role.** [comment on `Assert-MggExoReadOnly`]
- **Named permission exceptions need a reason and appear in the document.** [`tests\Test-SecurityClaims.ps1`, comment above `$PermissionExceptions`; check `P2`]
- **`Sites.FullControl.All` for six SharePoint feeds.** "Reading owners, roles and permissions of a site through SharePoint REST as an app requires full control according to Microsoft's documentation, and the author's own test with `Sites.Manage.All` confirmed that the narrower permission is not enough." Whether `Sites.Selected` with read access serves these endpoints "has not been verified on a tenant". [`docs\security-assessment.md` section 9, item 1; section 2]

### What it costs

- A collector is PowerShell that the runner compiles and runs in its own process (`[scriptblock]::Create` in `Mgg.Collector.psm1`). The tests prove that the shipped collectors are read-only; they cannot prove it for a file someone adds later. Collector files, publisher modules and store provider modules are code run with the runner's rights; there is no signature check ([security-assessment.md](security-assessment.md) sections 1 and 9).
- `Sites.FullControl.All` is broader than the use: the code sends only GET, but the permission would allow writes if the certificate were misused. A tenant that does not accept this leaves the six feeds out.
- The Exchange guard does not inspect .NET method calls.
- `P1` accepts any `.Read.` name, so on its own it would not catch a new read permission for content the product is meant not to read; check `P4` closes that gap (decision 14).

### Where to look

`src\lib\Mgg.Http.psm1` (`Invoke-MggApi`), `collectors\graph-room-schedule.ps1`, `src\lib\Mgg.Exo.psm1` (`Assert-MggExoReadOnly`), `src\lib\Mgg.Setup.psm1`. Tests: `tests\Test-SecurityClaims.ps1` (`P0` to `P3`, `W1` to `W4`; `-PrintTable` prints the permissions table), `tests\Test-Http.ps1` (`H9`), `tests\Test-Collectors.ps1` (`G2`), `tests\Test-Exo.ps1` (`G1` to `G4`: `Set-Mailbox`, `Remove-`, `New-`, `Add-`, `Enable-` refused; `&` or `.` with a variable refused). Document: [security-assessment.md](security-assessment.md).

---

## 5. The collector shapes: sweep, visit, delta

### What the code does

A collector declares one shape in its header (`shape: sweep | visit | delta`). The runner (`src\Invoke-Mgg.ps1`) schedules them differently.

| Shape | Runs | `$Item` | Unit of commit | State kept between runs | `_Current` shows |
|---|---|---|---|---|---|
| sweep | once per load | `$null` | rows flushed every 500 (`-FlushAt 500`); the load becomes `Complete` only when the code returns without an exception | none; the next load replaces the view's content | rows of the newest `Complete` load |
| visit | once per item of the `keys:` list | `@{ key; attempt }` | one transaction per item: its rows and its new state (`Write-MggRows` and `Set-MggVisitItem`) | table `VisitItem`: `Status`, `Attempts`, `DueUtc`, `Present`, `LastLoadId`, `LastSuccessUtc` | per item, rows of its last successful load, `Present = 1` only |
| delta | once per load | `$null` | last rows, `Complete` and the new state in one transaction | `Meta` key `State:<feed>` (JSON, at most 1 MB) | latest row per identity since the newest `Complete` baseline, removals left out |

Order in a pass: sweeps and delta feeds first, by name, then visit feeds, the one whose last load started longest ago first (`Invoke-MggPass`).

**Visit details.** `Sync-MggVisitItems` adds new keys as `Queued`, due now, and sets `Present = 0` for keys no longer returned. `Get-MggDueVisitItems` returns present items due now, oldest first, at most `-MaxItems` (default `runner.maxItemsPerPass`, 500). A pass with no due item starts no load. An item is due again after the feed's cadence. Outcomes `Done`, `Fail`, `Error`, `Retry` follow the table in decision 23.

**Resume after an interrupted run.** There is no checkpoint file. The next `Start-MggLoad` marks every older `Running` load of the feed `Abandoned` (error text `abandoned: a newer load of the feed started`). Items finished before the interruption have their state and rows committed already; items not yet visited are still `Queued` or due; so the next pass takes "the items that are left" ([comment in `Invoke-MggVisitFeed`]). A sweep that was interrupted left a `Running` load and some flushed rows that no view shows; the next load starts from the beginning. A delta feed repeats from its old link.

**`maxItemsPerPass` and the time budget.** Both end a visit feed between items. The load is `Complete` (or `Partial` when an item ended `Error`) and exit code 0; the ledger records nothing more except `ended=budget` in the log. At least one item is done per pass.

### Why

- **Sweep when one paged call gives everything; visit when it takes one call per object.** [`docs\writing-a-collector.md`, "The shapes, and how to choose": "Ask one question: does the API give you everything in one paged call?"]
- **A failed or half-finished sweep never replaces the last good data in a report.** [`docs\writing-a-collector.md`; check `Test-Delta.ps1` `T3` "a Running load is not shown"]
- **A visit's rows and state commit together, so an item has either all its rows or none.** [`docs\writing-a-collector.md`; comment "the item's rows and its new state: both or neither" in `Invoke-MggVisitFeed`]
- **A visit rather than `$expand`.** The owners of an application or group are a short list, but "an expand on a list is limited (the docs give no number; 20 is the usual limit) and silently cuts a longer list. One call per application is exact." [comment in `collectors\graph-application-owners.ps1`; the same reasoning in `graph-group-owners.ps1`]
- **A visit is built on a sweep.** "The sweep is the single place that knows what exists, and the visit collectors only ask 'for each thing in that list, look more closely'." [`docs\writing-a-collector.md`]
- **A header-only visit (`uri` with `{key}`) makes one call per item so that one bad item is parked alone.** [`DESIGN.md` section 3, `uri`]
- **Delta exists for services that can tell what changed since the last call.** [`docs\writing-a-collector.md`; `collectors\graph-groups.ps1`]
- **Abandoned loads are marked, not deleted,** so the ledger shows every run. [evident from code: `Start-MggLoad` updates `Status` and `Error` of the old row]
- **Why visit feeds are capped per pass by item count (`maxItemsPerPass`, default 500).** Reason not recorded. What the document says is how to use it: run a new collector "with a small slice first" (`-MaxItems 5`, `docs\writing-a-collector.md`), and Set up of the console runs the first collection with `-MaxItems <n>` (`Start-WizardRun` in `src\Start-MggConsole.ps1`).

### What it costs

- A visit feed on a large directory takes many passes for one cycle. `graph-service-principal-owners` and `graph-app-role-assignments` make one call per service principal, "as many as the tenant has", and say to use the time budget.
- Items of one feed are served one after another by one process; a slow item delays the rest.
- The `Retry` and `Error` ladders are per item, so a feed with many failing items costs time; three denied items in a row stop it.
- A sweep is all or nothing. A large sweep that is throttled late repeats from the start.
- `Item` states in `VisitItem` stay after a key leaves the list (`Present = 0`); the `_Current` view hides them.

### Where to look

`src\Invoke-Mgg.ps1` (`Invoke-MggSweepFeed`, `Invoke-MggVisitFeed`, `Invoke-MggPass`), `src\lib\Mgg.Collector.psm1` (`Invoke-MggCollectorItem`, `ConvertFrom-MggKeysSpec`, `Get-MggKeyValue`), `src\lib\providers\Mgg.Store.Sqlite.psm1` (`Sync-MggVisitItems`, `Get-MggDueVisitItems`, `Set-MggVisitItem`, `Start-MggLoad`). Tests: `tests\Test-Store.ps1` (`load: a new Start marks the older Running load Abandoned`; `due: a Running item is left out`), `tests\Test-Runner.ps1` (`B1` "the next pass resumes with the items that are left (and only those)"; `P3` for `-MaxItems`), `tests\Test-Delta.ps1`, `tests\Test-Collector.ps1`. Document: [writing-a-collector.md](writing-a-collector.md).

---

## 6. Loads, raw landing, `_Current` views, history

### What the code does

Every run of every collector is a row in the table `Load` (`src\sql\schema.sql`). A report reads only data of a complete load.

| `Load.Status` | Set by | Meaning |
|---|---|---|
| `Running` | `Start-MggLoad` | the feed is working |
| `Complete` | `Complete-MggLoad` | a sweep or delta that returned without an exception; a visit load with no item ended `Error` |
| `Partial` | `Complete-MggLoad` | a visit load in which at least one item ended `Error`; the rows of finished items are final |
| `Failed` | `Complete-MggLoad` | an exception, a refused store write, or an expired delta link |
| `Abandoned` | the next `Start-MggLoad` of the same feed | a `Running` load that was never closed (the process died or was stopped) |

Other columns: `Rows`, `ItemsTotal`, `ItemsDone`, `ItemsFailed`, `Error`, `IsBaseline` (delta), `Host`.

**Landing.** `Write-MggRows` creates the landing table on the first write, adds a column whenever a row has a new field (`ALTER TABLE ... ADD COLUMN`), and stamps every row with `_RowId`, `_LoadId`, `_ItemKey`, `_CollectedUtc` (delta tables also `_Removed`). Values: string and number as they are; boolean 0 or 1; datetime as ISO 8601 UTC text with `Z`; hashtable or array as compact JSON text; `$null` as NULL. A table belongs to one feed (`FeedTable`).

**Views.** The sink creates `<Table>_Current` whenever it creates a table or adds a column (`Update-MggCurrentView`). A report never reads the landing table: it reads `<Table>_Current`. Shapes differ as in decision 5. The mapping from API field to column is done in views and in setup rows, not in the collector.

**History.** Landing tables keep older loads. `Remove-MggOldLoads` deletes rows of loads older than `runner.keepDays` (30) that no `_Current` view shows, once a day; ledger rows stay.

### Why

- **Dump data first.** "A collector writes what the API returned, every field it asked for, no customer filtering. What a deployment cares about is rows in a setup table, never code." [`DESIGN.md` rule 1; `docs\writing-a-collector.md`: "the founding rule of the project: write what the API returned, every field, and leave the decision about what matters to setup rows"; `README.md`: "Collect first, decide later"]
- **Views do the mapping, so two tenants with different needs differ in a CSV file, not in code.** [`docs\examples\spo-propertybag.md`: "two tenants with different keys differ only in that file"]
- **`_Current` shows only complete loads, so a failed load never reaches a report.** [`docs\writing-a-collector.md`; `Test-Delta.ps1` `T3`]
- **No schema defined by the collector.** "The collector does not define a schema." [`docs\writing-a-collector.md`, "Writing rows"] A new property that an API starts to return is simply a new column.
- **Mixed-type values are converted by the collector.** "When a column could be anything (a property bag value), convert it to text yourself ... so that one column does not hold mixed types." [`docs\writing-a-collector.md`]
- **Why 30 days of history.** Reason not recorded. (The HTTP record uses the same default, and the throttling page says to keep at least 28 days for the weekday heat map: [throttling.md](throttling.md) section 1.)
- **Why ISO 8601 UTC text for time.** Rule 7 of `DESIGN.md` states it ("UTC everywhere (ISO 8601 with `Z`)"). Evident from code: views compare times as text (`Mgg_KeptResult` in `schema.sql` compares `m."Value" > k.BuiltUtc`), which works only if every value has the same fixed form. The reason is not stated in a document.

### What it costs

- Old loads multiply the landing tables: "a multiple of the rows that are current" ([DESIGN.md](../DESIGN.md) section 4, join-key indexes). The disk needed grows with the rows landed, for each load that is kept.
- A report must always read `_Current`; reading a landing table directly would mix loads.
- A property bag collector "writes every key and value"; the landing table can therefore hold values other products stored there. Treat the table as sensitive and report from the wide view ([DESIGN.md](../DESIGN.md) section 9).
- The SQLite file is not vacuumed on delete; old rows can remain in the file until it is reused ([security-assessment.md](security-assessment.md) section 5).

### Where to look

`src\sql\schema.sql` (`Load`, `Feed_Freshness`), `src\lib\providers\Mgg.Store.Sqlite.psm1` (`Start-MggLoad`, `Complete-MggLoad`, `Write-MggRows`, `Get-MggCurrentViewSql`, `Remove-MggOldLoads`), `src\lib\Mgg.StoreCommon.psm1` (`ConvertTo-MggDbValue`). Tests: `tests\Test-Store.ps1`, `tests\Test-Delta.ps1` (`T3`), `tests\Test-Runner.ps1`. Documents: [writing-a-collector.md](writing-a-collector.md), [field-guide/data-mapping.md](field-guide/data-mapping.md).

---

## 7. The feed header

### What the code does

A collector file starts with `<#mgg`, one `key: value` per line, then `#>`. `Read-MggCollectorFile` in `src\lib\Mgg.Collector.psm1` parses it. Keys are case-sensitive; an unknown key, a key twice, a missing required key or a malformed value throws, and the runner logs `feed action=invalid` and does not run that file.

There are 13 keys (`$script:HeaderKeys`):

| Key | Required | What the code does with it |
|---|---|---|
| `name` | yes | must match `^[a-z][a-z0-9-]*$` and equal the file name; it is the feed name (`Feed.Name`, `-Feed`, `Feed_Freshness`) |
| `shape` | yes | `sweep`, `visit` or `delta`; picks the runner function and the `_Current` rule |
| `connector` | yes | must be a connector the config knows (the keys of `connectors`) or a module connector (`exo`); picks token, base address, paging and throttling |
| `cadenceMinutes` | yes | positive whole number; a sweep or delta is due when its newest `Complete` load started longer ago; a visit item is due again after it; the operator may override it (`Feed.CadenceOverride`) |
| `tables` | yes | every landing table the collector may write; writing another is an error; a table belongs to one collector (the runner refuses a table declared twice) |
| `keys` | visit only | which items to visit: the neutral form `from <Table> select <Column> [trim] [lower] [where ...] [batch N]` (parsed by `ConvertFrom-MggKeysSpec`, handed to the provider as data), or for SQLite only one `SELECT` returning `ItemKey`; if the source table does not exist yet, the feed logs `waiting` |
| `uri` | no | a header-only collector (decision 18); the file has no code |
| `maxAttempts` | no | default 3; how many times a visit item may end `Error` before it is parked (`Feed.MaxAttempts`, `Set-MggVisitItem`) |
| `permissions` | no | documentation for the administrator; read by `src\lib\Mgg.Setup.psm1` for the permission plan and by `tests\Test-SecurityClaims.ps1` (`P0`, `P1`, `D1`) |
| `purpose` | no (shipped collectors: yes, by `tests\Test-FeedCatalogue.ps1`) | one plain sentence on what question the data answers; shown in `docs\feeds.md` |
| `source` | no | the endpoint or cmdlet in words; shown in `docs\feeds.md`; a `uri` collector needs none |
| `description` | no | one line, stored in `Feed.Description` |
| `policy` | no | the name of a throttling policy for every call of this feed (`Set-MggHttpPolicy`); an undefined name skips this feed, logs it and makes the exit code 1 |
| `identity` | delta only | identity columns of every table: `Table(col, col), Table2(col)`; required for delta, an error elsewhere |
| `indexes` | no | join-key indexes on the landing tables: `Table(col), Table(col, col)`; at most 3 columns per index and 4 indexes per table; the config key `collectors.<name>.indexes` adds to them |

Also at load: the code must start with `param($Item, $Context)`, except in a header-only collector; a `delta` has no `keys` and no `uri`; `uri` on a visit must contain `{key}`, on a sweep must not; a `uri` collector writes one table.

### Why

- **The header is parsed, not executed,** so the runner can register, schedule and check a feed without running its code. [evident from code: `Read-MggCollectorFile` uses a regular expression and the PowerShell parser, not execution]
- **Unknown keys are an error.** [comment in `DESIGN.md` section 3: "unknown keys are an error"; `Test-Collector.ps1`] A misspelt `cadenceMinute` therefore cannot silently change nothing.
- **At most 4 indexes per table, 3 columns per index.** "every index costs storage and slows every load" [message in `Read-MggCollectorFile`; `docs\writing-a-collector.md`: "an index is storage (about 30 bytes per row, old loads included) and a little time on every load"]
- **`permissions` is documentation but is enforced by a test,** so a collector cannot change its permission, or a new one appear, without the table in `security-assessment.md` being regenerated. [`docs\security-assessment.md` section 2; check `D1`]
- **`keys` in a neutral form.** The older form is a SQL `SELECT`, which only SQLite understands; the neutral form "goes to the provider as data: no collector holds SQL any more". [`DESIGN.md` section 4a, "What stays neutral and what a provider translates"]
- **`name` equals the file name.** Reason not recorded; it is checked (`Read-MggCollectorFile`: "name ... is not the file name").

### What it costs

- The header is a hand-written text format with its own parser; its limits (one value per line, no continuation) are the parser's limits.
- A collector file that does not parse is skipped with an error at every pass.
- `keys` in the neutral form cannot say joins, expressions or computed keys; such a collector keeps the SQLite-only form or reads a view a pack made ([DESIGN.md](../DESIGN.md) section 3).

### Where to look

`src\lib\Mgg.Collector.psm1` (`Read-MggCollectorFile`, `ConvertFrom-MggKeysSpec`), `src\Invoke-Mgg.ps1` (registration loop, near `Register-MggFeed`). Tests: `tests\Test-Collector.ps1` (`H1` to `H8`; `H8` "every file in collectors\ has a valid header"), `tests\Test-Indexes.ps1`, `tests\Test-Delta.ps1`, `tests\Test-UriSweep.ps1`, `tests\Test-StoreProvider.ps1` (`K5`: the neutral form gives the same keys as the SQL each visit collector had). Document: [writing-a-collector.md](writing-a-collector.md), section "The header".

---

## 8. The store seam

### What the code does

The engine imports `src\lib\Mgg.Store.psm1`, which holds no SQL and no driver. It forwards each store call to the **active provider**, a module that exports the names of the contract `src\lib\Mgg.StoreContract.psd1` (`Version = 1`: 99 required names in 13 groups, 22 optional, 10 neutral). The built-in provider is `src\lib\providers\Mgg.Store.Sqlite.psm1` and is used when the config names none. `src\lib\Mgg.Store.Forwarders.ps1` is generated by `tools\New-MggStoreForwarders.ps1` (`-Check` verifies) so that parameter binding is the same whichever provider runs. Config: `store: { provider, providerPath, settings }`; `providerPath` is required for any name but `sqlite` and refused for `sqlite`; a bad block stops the run before the first feed (exit 2). A provider module is imported with `-Scope Local` inside a function and called through its module object, so its functions cannot shadow the engine's. It may not take the name of an engine module.

**What the SQLite provider does.**

- Opens with `PRAGMA journal_mode=WAL` and `PRAGMA busy_timeout=10000`; applies `schema.sql` when `Meta` is missing, otherwise `Update-MggSchema` adds the columns added since; pooling is off so `Close-MggStore` releases the file.
- Holds all SQL as text in `$script:Sql` or in `Get-Mgg*Sql` functions.
- Transactions: `Use-MggTransaction` commits or rolls back and rethrows; a nested call joins the outer one, and a failed inner one makes the outer unable to commit.
- Batching: the sink `Write-MggRows` runs in one transaction per call; the runner calls it every 500 rows for a sweep or delta, and once per item in the same transaction as the item's state for a visit.
- `-ReadOnly` opens the file in SQLite read-only mode (export, publisher `GetRows`).
- Kept results are built in a scratch database via `ATTACH` and swapped by a short rename (decision 9).

**The demo marker.** A demo store (`tools\New-MggDemoStore.ps1`) carries the `Meta` key `DemoMarker` (JSON: `demo`, `builtUtc`, `generator`). `Mgg.Store.psm1` has `Get-MggDemoMarker` (reads it with the provider's `Get-MggMeta`), `Set-MggDemoMarker` (called only by the demo builder) and `Get-MggDemoSource` (`config`, `store`, `both` or none). The console (`Initialize-Store`) and the runner (`Invoke-Mgg.ps1`, before `-List` and the exit-6 check) open the store once and read the marker; demo mode is the config's `"demo": true` OR the marker, and the marker wins over `"demo": false`. No function removes it. A second dialect needs no new member: it stores `Meta` keys already.

**What a second dialect must implement.** The 99 required names (`docs\architecture.md` section 4 and `docs\throttling.md` section 6 list the groups), the `HttpMinute` table with its six `Http_*` views, the visible content of `<Table>_Current` and the purge rules, the lock (`Lock-MggStore`, exit code 3 when held), `Invoke-MggKeysQuery` and `Install-MggViewText` (the only two places that run SQL an operator wrote), and the kept-result build and swap. Report packs (`views.sql`) are dialect-specific; a new store needs its own copy of each pack.

### Why

- **So that a second back end has one provider to write.** [`DESIGN.md` section 4: "No SQL text crosses that boundary, so a second back end has one provider to write"]
- **"No SQL outside the provider" is enforced.** [`docs\architecture.md` section 2; `tests\Test-StoreProvider.ps1` `C5`; `tests\Test-SecurityClaims.ps1` `V2`: the engine's store module holds no statement text]
- **The contract is large because it is the SQLite module's API as the engine uses it, "kept so that nothing in the engine changed".** About 22 primitives would do; the remaining 66 or so are thin queries "that cannot be expressed through the primitives without a generic query function, and a generic query means SQL text in the engine". [`DESIGN.md` section 4c]
- **WAL, so a reader can read while a runner writes.** [comment in `Open-MggStore`: "SQLite (WAL) lets a reader read the last committed state while a writer works"]
- **A provider is code the operator chose to load.** [`docs\security-assessment.md` section 6; check `V1`]
- **The engine goes through the contract, proved by running it on a provider that is not SQLite.** [`tests\Test-StoreProvider.ps1` header: "a run of the runner on an in-memory provider that proves the engine goes through the contract (no SQLite module or driver is loaded in that process, no SQLite file is made)"]
- **The demo marker lives in the store, not only in the config, and has no remover.** A hand-made config that points at a demo store would otherwise collect into it and show invented data as real; the marker travels with the file (also a copy). It is read through `Get-MggMeta`, so it is not SQLite-specific code in the console and adds no contract member. A demo store is never turned into a real one: you build a new store. [evident from code: `Get-MggDemoMarker`, `Set-MggDemoMarker`, `Initialize-Store`, `tests\Test-Demo.ps1`]

### What it costs

- A new provider is "one file of about 2,000 lines"; each of the nine packs needs its `views.sql` and `kept.txt` ported (about 2 to 4 days per pack as estimated in [DESIGN.md](../DESIGN.md) section 4c), and the dashboards need a new data source ("the panels are rebuilt on the views, not translated").
- Two places still run operator-written SQL (`keys:` in the SQLite form, `views.sql`).
- The forwarders must be regenerated after any parameter change (`tools\New-MggStoreForwarders.ps1 -Check` fails otherwise).
- The planned reduction to a shared core over about 25 dialect functions "is not built".
- A demo store cannot be made real: to collect from a tenant, a new store is built and the demo one is dropped. A marker that cannot be read (store cannot be opened at that moment) counts as no marker; the open that follows fails with its own message. [evident from code]

### Where to look

`src\lib\Mgg.Store.psm1` (`Use-MggStoreProvider`, `Test-MggStoreProviderModule`), `src\lib\Mgg.StoreContract.psd1`, `src\lib\Mgg.StoreCommon.psm1`, `src\lib\providers\Mgg.Store.Sqlite.psm1`, `tools\New-MggStoreForwarders.ps1`. Tests: `tests\Test-StoreProvider.ps1` (contract complete, forwarders current, config errors, provider loaded from a path, in-memory provider run, dialect-neutrality scan `N1` to `N3`), `tests\Test-Store.ps1`. Documents: [architecture.md](architecture.md) section 4, [../DESIGN.md](../DESIGN.md) sections 4, 4a, 4c, [throttling.md](throttling.md) section 6, [console.md](console.md) ("What a second store provider must add for the console").

---

## 9. Views and kept results

### What the code does

A report pack is a folder `reports\<pack>\` with `views.sql` (only `DROP VIEW IF EXISTS` and `CREATE VIEW`), `landing-tables.txt`, `setup-tables.txt`, optional `kept.txt` and `grafana\*.json`. `src\Install-MggReport.ps1` checks every statement before it opens the store and applies the file in one transaction.

A view named in `kept.txt` is a **kept result**: the installer installs the `SELECT` as `<Name>__src` and makes `<Name>` a table filled from it (a view over `<Name>__src` until the first build). The table `KeptResult` records `Landing`, `SetupKeys`, `BuiltUtc`, `AfterLoadId`. The view `Mgg_KeptResult` has `Stale = 1` when the table was never built, when a feed that writes one of its landing tables finished a load after the build (a delta or partial load only when it carried rows), or when a setup table it reads was imported after it.

**Refresh.** After the feeds of a pass the runner calls `Update-MggKeptResults` for every stale table, in `kept.txt` order (`runner.keptResults`, default true; `runner.keptMinMinutes`). `Install-MggReport.ps1 -Report <pack> -RefreshKept` does it by hand. A failed build keeps the old rows, logs and keeps the error, and is not retried for 15 minutes. `Invoke-MggKeptBuild` runs the long `SELECT` into a scratch file `<database>.kept-<Name>` (`ATTACH`), copies the rows into `<Name>__new` with the indexes of `kept.txt`, then `Invoke-MggKeptSwap` renames in one short transaction.

### Why

- **Why materialise.** "A view that adds up a whole directory (every group, every room, every held item) takes seconds to minutes on a large store, and a dashboard page asks for it ten times." The SQL of the pack and the dashboards do not change. [`docs\reports.md`, "Kept results"]
- **The build is made aside and swapped, so a reader sees the old table or the new one, never neither.** And so that "a long SELECT never holds the write lock". [`docs\reports.md`; comment above "kept results" in `Mgg.Store.Sqlite.psm1`: "nothing long holds the write lock of the store"]
- **The rename runs with `legacy_alter_table=ON`.** "Without it SQLite refuses to rename while another view reads the name (measured: 'error in view ...: no such table')." [comment in `Mgg.Store.Sqlite.psm1`]
- **Staleness is derived from landing tables and setup tables the pack declares, so no list of feeds is written by hand.** [`docs\reports.md`, on `Mgg_PackFreshness`]
- **A view file may hold only views.** "A report file cannot change or remove landed data"; "A report cannot remove another report's view". [`docs\reports.md`, "What the file may contain"]
- **A failing build is not retried for 15 minutes.** The number is stated, not explained: Reason not recorded.

### What it costs

- A kept table is as old as its last build. A panel that must show the minute (count of running feeds) must not read a kept view.
- A build needs disk space for the table twice and a scratch file.
- Changes that do not come with a load (an edited `Setup_*` row inside the store, dimension rules) do not make a table stale; use `-RefreshKept` ([reports.md](reports.md)).
- A collation written inside the `SELECT` list is not kept by the table; put `NOCASE` on the index.
- Ports to another dialect need the kept build and swap re-implemented (`Invoke-MggKeptBuild`, `Invoke-MggKeptSwap`).

### Where to look

`src\Install-MggReport.ps1`, `src\lib\Mgg.Materialize.psm1` (`Read-MggKeptFile`, `Update-MggKeptResults`), `src\lib\providers\Mgg.Store.Sqlite.psm1` (`Invoke-MggKeptBuild`, `Invoke-MggKeptSwap`, `Initialize-MggKeptView`), `src\sql\schema.sql` (`KeptResult`, `Mgg_KeptResult`). Tests: `tests\Test-Kept.ps1`, `tests\Test-Report.ps1`. Document: [reports.md](reports.md).

---

## 10. The contracts a report pack fills

### What the code does

A pack joins the home page by offering views with fixed names and fixed columns. The engine finds them after every `Install-MggReport.ps1` and unions them (`Update-MggContractViews` in `src\lib\Mgg.Materialize.psm1`, SQL from `Get-MggContractViewSql` of the provider; column lists from `Get-MggContract` in `src\lib\Mgg.StoreCommon.psm1`).

| Pack view | Union view | Columns (fixed) |
|---|---|---|
| `<Prefix>_Action` | `Mgg_Action` | `Pack`, `Rule`, `Priority`, `ObjectType`, `ObjectKey`, `ObjectName`, `Detail`, `WhatToDo` |
| `<Prefix>_Ownership` | `Mgg_Ownership` | `Pack`, `ObjectType`, `ObjectKey`, `ObjectName`, `PersonKey`, `PersonName`, `PersonState`, `OwnerCount`, `IsSoleOwner` |
| `<Prefix>_ObjectEntity` | `Mgg_ObjectEntity` | `Pack`, `ObjectType`, `ObjectKey`, `ObjectName`, `Entity`, `EntityGroup`, `Confidence`, `Source`, `Detail` |

A pack view that lacks a column, or cannot be read, is left out and reported: a `WARN contract` log line, a row in `Mgg_Contract` with `Included = 0` and the reason, and the home pack's Collection page. The union views exist empty on a store with no pack.

`Mgg_PackFreshness` is a different kind of object: it is not filled by a pack. It is defined in `schema.sql` and derived by the engine from `KeptResult.Landing`, `FeedTable`, `Feed` and `Feed_Freshness`, one row per pack and feed (`Pack`, `Feed`, `Tables`, `State`, `LastCompleteUtc`, `AgeMinutes`, `CadenceMinutes`, `LastLoadStatus`). A pack takes part by having a `kept.txt` and a `landing-tables.txt`.

### Why

- **Fixed names and columns so that the home page "works with no pack installed, with one, or with all of them, and ... knows nothing about any pack".** [`docs\reports.md`, "Joining the home page"]
- **A column check, so that one broken pack cannot break the page of the others.** "A view ... that does not have every column of its contract is left out and reported, never joined: one broken pack must not break the page of the others." [`docs\reports.md`, "What the engine checks"]
- **One person key across packs.** `PersonKey` is "the lower case object id of the directory user ... The home pages put the same person from different packs together on this key." [`docs\reports.md`]
- **Only people in the ownership contract.** "a group, an app or a mailbox that owns something is not a person." [`docs\reports.md`]
- **The column lists live in one place** so that "the union text, the empty text in schema.sql and the check of a pack's view all come from one place". [comment above the contract views in `Mgg.Store.Sqlite.psm1`; `tests\Test-HomeReport.ps1` check `B2` compares the empty text with `Get-MggContractViewSql`]
- **A rule table `<Prefix>Rule (Rule, Enabled, Priority)`** so an operator can switch a rule off or change its priority without touching SQL. [`docs\reports.md`]

### What it costs

- A change to a contract column list is a change to every pack that fills it.
- A pack that wants to show something the contract has no column for has to put it in `Detail`.
- Extra columns are ignored by the union.
- A kept table counts as a view (its `__src` work names are never looked at); the union therefore reads a kept result and is as old as its last build.

### Where to look

`src\lib\Mgg.StoreCommon.psm1` (`Get-MggContract`), `src\lib\Mgg.Materialize.psm1` (`Update-MggContractViews`), `src\sql\schema.sql` (`Mgg_Action`, `Mgg_Ownership`, `Mgg_ObjectEntity`, `Mgg_Contract`, `Mgg_PackFreshness`), `reports\home\views.sql`, `reports\groups\views.sql` (`Group_Action`, `Group_Ownership`, `Group_ObjectEntity`). Tests: `tests\Test-HomeReport.ps1` (`B1` to `B3`), `tests\Test-LicenceReclaim.ps1` (`L7` `Mgg_PackFreshness`), `tests\Test-Entity.ps1`. Documents: [reports.md](reports.md), [entity-dimension.md](entity-dimension.md), [grafana-home.md](grafana-home.md).

---

## 11. Setup tables as CSV: settings are data

### What the code does

A CSV in `<config dir>\setup-tables\` becomes the table `Setup_<Name>` before the first feed of a run (`Import-MggSetupTable`). All columns are text; an empty cell is NULL. The table is replaced in one transaction when the file's SHA-256 differs from the value in `Meta` `SetupTable:<Name>`. A wrong file stops the run with exit 2 and leaves the last good table. A pack declares the setup tables its views read in `setup-tables.txt`; the installer creates each empty, once. Rules and thresholds are views over those tables with defaults in SQL: in `reports\groups\views.sql`, `Group_Setting` is `COALESCE((SELECT ... FROM Setup_GroupSetting ...), 14)` and `Group_Rule` lists the eleven rules with their default priority, switched off or re-prioritised by `Setup_GroupRule (Rule, Enabled, Priority)`. Shipped property-bag keys are `setups\propertybag.standard.csv`; a deployment's own go in `config\setups\*.csv`. Dimension rules are `config\dimension-rules.json`; "a missing file means the feature is off".

### Why

- **What a customer chooses is data, not code.** "Rules a customer chooses (which groups, which departments) are setup tables and `config\dimension-rules.json`, not code." [`docs\architecture.md` section 2, "Data mapping, not entity logic"]
- **No rules as code in a setup table; the comparison is written in a view.** [`docs\setup-tables.md`, "What this is not": "Not a place for rules as code. The table holds your values; the comparison is written in a view."]
- **Defaults live in the view, so an empty or missing row means the default.** [comment in `reports\groups\views.sql`: "An empty or missing row means the default."]
- **The file is the whole truth,** so a row taken out of the file is a row gone from the table, and an unchanged file is not loaded again. [`docs\setup-tables.md`]
- **A row without a match in the customer's file is "usually the finding, not noise",** hence `LEFT JOIN` and a named missing case. [`docs\setup-tables.md`, "Using it in a view"]
- **A pack that adds an optional column to its setup table breaks old files until the header has it,** which the installer names. [`docs\setup-tables.md`] This is a stated consequence, not a reason.

### What it costs

- Every column is text; arithmetic needs `CAST` in the view.
- There is no history of a setup table: "the table holds what the file says now".
- Deleting the file does not delete the table.
- A customer has to learn one file per rule set. Settings in SQL defaults mean that changing a default is a change to a pack's `views.sql`.
- Dimension rules and setup rows changed inside the store do not make kept tables stale (decision 9).

### Where to look

`src\lib\Mgg.Materialize.psm1` (`Import-MggSetupTable`, `Import-MggSetup`, `Read-MggDimensionRules`, `Update-MggDimensionViews`), `reports\<pack>\setup-tables.txt`, `reports\<pack>\setup-tables\*.example.csv`, `config\dimension-rules.example.json`. Tests: `tests\Test-SetupTables.ps1`, `tests\Test-Dimensions.ps1`, `tests\Test-Materialize.ps1`, `tests\Test-GroupReport.ps1`. Documents: [setup-tables.md](setup-tables.md), [dimension-rules.md](dimension-rules.md), [entity-dimension.md](entity-dimension.md).

---

## 12. The console

### What the code does

`src\Start-MggConsole.ps1` serves `src\console\index.html` and a JSON API on `http://127.0.0.1:<port>/` and `http://localhost:<port>/` (default port 8787). There is no parameter that changes the address. A request is refused (403) unless the peer address is loopback, the `Host` header is exactly `127.0.0.1:<port>` or `localhost:<port>`, and any `Origin` is one of the same two. Only GET and POST are used. Every POST needs the header `X-Mgg-Token`, a random 256-bit value made at start, written into the page, compared in constant time (`FixedTimeEquals`). The page is served with a content security policy that allows only itself.

**What it can start.** It never collects and calls nothing on its own (two exceptions are started by buttons of Set up: the sign-in test calls the tenant, and the SQLite driver restore fetches from nuget.org). It writes its own log, the Set-up state file and, only when the operator confirms (Configuration, or the end of Set up), the config file with a backup. It writes to the store: enable or disable a feed, set a cadence, store feed settings, set up rows, ask for a run (`Meta` `RunRequest:<feed>`), requeue items, clear delta state, include or exclude a host, ask a runner to stop (`StopRequest`). It starts two kinds of child process: `Invoke-Mgg.ps1` (`Start-Runner`, once or loop; 409 while the lock is held; the only argument a request can influence is the mode) and `Install-MggReport.ps1 -Report <pack> -RefreshKept` (`Start-KeptRefresh`, one at a time, for a pack that exists). It changes a fixed list of config keys (`Resolve-ConfigEdit`), with a timestamped backup, and seals a secret. It cannot edit a collector, delete data, drop tables, create tasks or services, or change `database`, `paths` or the tenant name.

### Why

- **Loopback only, Host check.** The Host check "defeats DNS rebinding". [`docs\security-assessment.md` section 8]
- **A per-start token on every POST.** A web page in the user's browser cannot POST without the token because it cannot read it (Origin and Host checks, no CORS headers, `connect-src 'self'`, `frame-ancestors 'none'`). [`docs\security-assessment.md` section 8, "Cross-site request forgery"]
- **Run requests instead of running.** "'Run now' does not run anything by itself, because the console never collects. It writes `RunRequest:<feed>`." [`docs\console.md`, "Run requests"]
- **No users or roles.** "The console is a convenience for a single operator on a host only that operator uses." [`docs\security-assessment.md` section 9, item 2: "By design in this version"]
- **GET needs no token.** [same item] The page itself contains the POST token, so any process or user on the same host can use every action. Loopback keeps other computers out; it does not separate users on one computer.
- **No SQL in the console.** [`tests\Test-StoreProvider.ps1` `C5`; `docs\architecture.md` section 9]
- **The console does not write the config file beyond a fixed list of keys, and test hooks refuse to start without an explicit switch.** [`docs\security-assessment.md` section 8; `tests\Test-SecurityClaims.ps1` `M3`, `T4`]

### What it costs

- On a shared host, anyone logged on can read the page and the token and can start and stop the runner, repoint the engine to another app registration, certificate or store provider module, and seal a value ([security-assessment.md](security-assessment.md) section 8: "The remaining risk is the one above: the token is not a user").
- The token travels over plain HTTP on the loopback interface; if another local process holds the port, the console fails to start (exit 2).
- A runner started from the console is a detached process: it ends with the host and is not a service.

### Where to look

`src\Start-MggConsole.ps1` (`Start-Runner`, `Start-KeptRefresh`, `Resolve-ConfigEdit`, `Hide-Secrets`, `Get-Masked`), `src\console\index.html`. Tests: `tests\Test-Console.ps1` (a console in a child process on a free loopback port against a temporary deployment), `tests\Test-Setup.ps1` (first-start Set up with a fake HTTP layer), `tests\Test-SecurityClaims.ps1` (`L1`, `L2`, `M1` to `M6`, `N1` to `N6`, `T1` to `T4`). Documents: [console.md](console.md), [security-assessment.md](security-assessment.md) section 8.

---

## 13. PowerShell 7, SQLite and the pinned dependency restore

### What the code does

- The engine is PowerShell 7 (the docs say 7.4 or later) in one process. `Set-StrictMode -Off`, `$ErrorActionPreference = 'Stop'`, UTF-8 without BOM, times in UTC. The engine runs one call at a time in one process; it uses no parallel execution (no `ForEach-Object -Parallel`, thread job, background job or runspace in `src\`, `collectors\` or `tools\`).
- The store is one SQLite file read through `Microsoft.Data.Sqlite`. The driver is **not** in the repository. `tools\Restore-Dependencies.ps1` downloads five NuGet packages with fixed versions (`microsoft.data.sqlite.core` 8.0.11 and four `sqlitepclraw.*` packages at 2.1.10), computes the SHA-512 of every package and compares it with `tools\dependency-hashes.json` **before extracting anything**; a package with a different hash, or no stored hash, stops the restore and nothing is written to `lib\sqlite` (fail closed). `-RecordHashes` records new values when a version changes. `-Source` accepts a folder as an offline mirror; the hash check applies just the same.

### Why

- **One host, one process, one file; no database server, no service.** [`README.md`: "One host, one process, one file. No database server, no service, no scheduled task installed for you."; `docs\architecture.md` section 1: "Cost: nothing but the SQLite driver download"]
- **Why SQLite.** SQLite is free, needs no server and no licence, and it is enough for a small to medium-sized tenant. [author's statement] For larger tenants the store sits behind a provider interface, so another database can take its place ([decision 8](#8-the-store-seam)). The limit of SQLite for a large tenant is not the amount of data but the single writer: the engine runs one runner per store, so collectors run one after another, while a large tenant needs several collectors working at the same time (for example several SharePoint collectors in parallel) to finish in useful time, and that needs a server database behind the store seam. [author's statement] This is the same one-runner rule as in [decision 17](#17-one-runner-per-store-and-the-host-list). What the code does about concurrent writers: the provider opens with WAL and a 10 s busy timeout, so readers (the console, the export, a publisher) read the last committed state while the runner writes, and short writers such as `Install-MggReport.ps1` (no store lock, "the write waits for a busy runner") or the console wait their turn; collection itself is guarded by the lock file, and a second runner exits with code 3.
- **The engine is a normal PowerShell process, not a service, and creates no scheduled task.** Evident from code and tested: `tests\Test-SecurityClaims.ps1` `C1` bans the commands that would create one; `docs\console.md`: "The console does not create scheduled tasks or services."
- **A pinned, checked download rather than a shipped binary or an install.** "Nothing is installed system-wide." [`README.md`; header of `tools\Restore-Dependencies.ps1`] The check is there because an earlier version "did not verify what it downloads: fixed" [`docs\security-assessment.md` section 9, item 5]. No package signature is checked; the protection is HTTPS, the exact version in the URL and the hash.
- **Why a driver is restored rather than committed.** `lib\` is git-ignored. [`.gitignore`; `README.md` "SQLite driver"] The reason (licence, size, platform-specific native libraries) is Reason not recorded; the restore picks the native library by platform (`runtimes/<rid>/native/*`).
- **Why PowerShell.** PowerShell is the standard administration language for Microsoft 365 and for corporate Windows environments, supported by the same vendor as the service; the people who will run and read this tool already work in it. [author's statement]
- **Why PowerShell and not another language.** Microsoft's own documentation and examples cover PowerShell far more completely than other languages; Graph publishes Python examples too, but the PowerShell coverage is significantly better. [author's statement]
- **Why version 7 and not Windows PowerShell 5.1.** It is the current, maintained version; it offers parallel execution; and it handles Unicode properly, so site and object names in non-Latin scripts (for example Chinese) are stored and shown as their real names instead of being mangled. [author's statement] Parallel execution is a reason for the choice of version only: a search of `src\`, `collectors\` and `tools\` finds no `ForEach-Object -Parallel`, thread job, background job or runspace, so the engine does not use it at present.
- **Why those package versions.** Reason not recorded.

### What it costs

- Windows is the documented host (`README.md`: "Windows with PowerShell 7.4 or later"), certificate access uses the Windows certificate store, and a first install needs outbound HTTPS to `api.nuget.org` once.
- A fresh clone, or a `git worktree add`, has no `lib\sqlite`; every suite that needs the store prints `SKIPPED` and exits 0 until the driver is restored ([README.md](../README.md)).
- SQLite is a single-writer store: one runner per file, enforced by a lock (decision 17), so collectors run one after another. For a large tenant the limit is this, not the amount of data: several collectors working at once would need a server database behind the store seam (decision 8). [author's statement]
- No encryption at rest by the product; the driver is the plain build, not SQLCipher ([security-assessment.md](security-assessment.md) section 5).

### Where to look

`tools\Restore-Dependencies.ps1`, `tools\dependency-hashes.json`, `src\lib\providers\Mgg.Store.Sqlite.psm1` (`Initialize-MggDriver`, `Open-MggStore`), `src\lib\Mgg.Version.psd1`. Tests: `tests\Test-Restore.ps1` (fake packages in a temporary folder through `-Source`: a hash mismatch and a missing hash stop the restore before extraction), `tests\Test-SecurityClaims.ps1` (`C4`, `Y3`).

---

## 14. What is deliberately not collected

### What the code does

No collector reads the content of mail, files or chats, or the subject, body or attendees of a calendar event. What is collected is directory, licence, application, mailbox-property, permission, room-availability and SharePoint-configuration metadata. Examples of how the line is drawn:

- `graph-room-schedule` asks only about room mailboxes and keeps the availability string and working hours; it does not select subject, organiser or attendees (`Calendars.ReadBasic.All`: "no subject, no body, no attendees").
- `exo-mailbox-statistics` lands sizes and counts, not items; `exo-mailbox-folder-permissions` lands who may access which folder, not what the folder holds.
- `spo-site-preservation-hold` lands, per held item, the file extension, sizes, version, dates and retention label, "never a file name, a path or a person".
- No collector reads OneDrive file events or any audit log of file activity. OneDrive appears only as the personal sites in `Spo_Site` (`IsPersonalSite`), which the SharePoint visit feeds skip (`where IsPersonalSite = 0`).
- `graph-applications` and `graph-service-principals` read credential metadata (key id, dates, hint) and never a secret value or a certificate body.

### Why

- **The list of what is read is documented as a claim.** "No collector reads the content of mail, files or chats, or the subject, body or attendees of a calendar event: the endpoints are those in the table of section 2." [`docs\security-assessment.md` section 5]
- **Secrets are not read because the API does not return them, and the collectors do not select them.** [comment in `collectors\graph-applications.ps1`: "A secret cannot be read back (secretText is only returned when it is created) and the public key of a certificate is not returned by a list; this collector does not select or store any of it"]
- **Why mail items and OneDrive file events are out of scope: privacy and scope.** A mailbox and a personal drive are meant to be private and shared only when the owner chooses; a governance collector has no business reading their content. [author's statement]
- **Why: no benefit even if it were done.** The volume is beyond what people can process or act on. Item-level governance of old mail (for example asking users to put retention labels on archived mail that is many years old, in a population where a large share of the accounts belong to people who have left) fails in practice. Governance acts on containers and their owners, access and lifecycle, not on single messages or files. [author's statement]

### What it costs

- Reports cannot say anything about what is in a mailbox or a library; they say who can reach it and how big it is.
- **The line is enforced for permission names, not for endpoints.** Check `P4` of `tests\Test-SecurityClaims.ps1` refuses a header that names a permission whose area (the part before the first dot) is `Mail`, `MailboxItem`, `MailboxFolder`, `Files`, `Chat`, `ChatMessage`, `ChannelMessage`, `Notes`, `Contacts`, `Calendars` or `OnlineMeetings`; the one exception is `Calendars.ReadBasic.All` (free/busy, no subject, body or attendees). `Sites.Selected` and the other `Sites.*` names are not in the list. Six negative controls prove the check fires and that `Channel.ReadBasic.All` and `ChannelMember.Read.All` pass. It reads the `permissions:` line only: an endpoint that needs no new permission, or a call made through an Exchange cmdlet, is held by review and by the permissions table (`D1`).

### Where to look

`docs\security-assessment.md` sections 2 and 5, the `permissions:` line of each collector, `collectors\graph-room-schedule.ps1`, `collectors\spo-site-preservation-hold.ps1`. Tests: `tests\Test-SecurityClaims.ps1` (`P1`, `P2`, `P4`, `D1`).

---

## 15. Testing approach

### What the code does

- **Plain scripts, no Pester.** Each `tests\Test-*.ps1` prints `PASS <check>` or `FAIL <check> <detail>`, a summary line, and exits with the number of failures. "NC" in a check name marks a **negative control**: the opposite case, or the detector run over a small bad sample that must be caught.
- **Offline fakes of HTTP.** `Invoke-WebRequest`, `Invoke-RestMethod` and `Start-Sleep` are replaced by global functions that answer from a table of scripted responses and record what would have been waited. The Exchange cmdlets are global fake functions (a function wins over a module cmdlet) and `ExchangeOnlineManagement` is never imported. No test can reach a tenant or the network except a loopback port.
- **Fixture stores.** `tests\*Fixture.ps1` build stores of invented data (contoso, fabrikam) with planted faults, so that every report view, rule and dashboard query has an expected answer; each report suite checks the empty-store case too. `tools\New-MggDemoStore.ps1` makes the same kind of store for people.
- **Static claims.** `tests\Test-SecurityClaims.ps1` reads `src\`, `collectors\`, `tools\` and the security document with the PowerShell parser and fails when the document and the code disagree (permissions table, hosts, banned commands, console bind address, document wording). Its hygiene part (`Y1`, `Y2`) scans every tracked file for old prefixes, real-looking host names, a drive-E path, an organisation domain and a few other patterns; the patterns are built from pieces so the test does not contain them. `Y3` checks that `LICENSE`, `CHANGELOG.md`, `SECURITY.md`, `CONTRIBUTING.md` and one product version exist.
- **Without the driver.** Suites that need SQLite print `SKIPPED: SQLite driver not found` and exit 0.
- **What "preview" means.** In [status.md](status.md): a feed that "has been tested offline against recorded or faked responses and has not completed a run on any tenant; its `VERIFY ON TENANT` marks in the collector header are still open". "Ran on a tenant" means "at least one read-only run on a Microsoft 365 tenant". Report views and dashboards were tested offline; "No person has checked the report views against a tenant", with one exception stated there.

### Why

- **No tenant call is possible.** [header of `tests\Test-Http.ps1`, `Test-Throttle.ps1`, `Test-Runner.ps1`, `Test-Console.ps1`: "No network call is possible"]
- **Negative controls, so a detector that finds nothing is not mistaken for a clean tree.** [`tests\Test-SecurityClaims.ps1` header; check `Y2` "the hygiene scan can see: planted words are found (negative control)"]
- **The security document is proved by tests, so it cannot drift.** [`tests\Test-SecurityClaims.ps1` header: "proves the claims of docs\security-assessment.md against the code, so the document cannot drift"]
- **Invented data only.** [headers of most suites: "Invented data only (contoso)"]
- **Why plain scripts and not Pester.** Reason not recorded.

### What it costs

- A fake answer is what the author believed the service would say. Offline tests cannot find a wrong belief; that is what `VERIFY ON TENANT` marks list, and only a tenant run closes them.
- Hand-written check frameworks repeat in each file (each suite defines its own `Check`).
- Suites that start child processes (console, Set up) are slower and need a free loopback port.

### Where to look

`tests\` (61 suites), `tests\Test-InvokeMggTests.ps1`, `tools\Invoke-MggTests.ps1`, `tests\fixtures\`. Documents: [status.md](status.md), [writing-a-collector.md](writing-a-collector.md) section "Testing a collector offline", [../CONTRIBUTING.md](../CONTRIBUTING.md).

---

## 16. Join-key indexes and the shape of `_Current`

### What the code does

A `<Table>_Current` view is a filter over a landing table that keeps older loads. A collector may declare join keys (`indexes:` header, or `collectors.<name>.indexes` in the config). `Sync-MggIndexes` builds `IX_<Table>_Key_<cols>` on `(<key> COLLATE NOCASE, [<key2> COLLATE NOCASE,] _LoadId [, _ItemKey for a visit table])`, drops engine-named indexes that are no longer declared, and runs `ANALYZE` on the table, on `Load` and, for a visit feed, on `VisitItem`. The runner builds missing indexes before the first feed and again after each feed's load. An index that cannot be built is a `WARN index` line, never a failed feed.

### Why

- **Measured.** Joining two `_Current` views on a text key made SQLite scan the whole current load of the inner table for every outer row, because without statistics it believes `_LoadId = x` returns about 10 rows; "minutes once the inner table is large, for sweep, visit and delta views alike". [`DESIGN.md` section 4, "Join-key indexes"; benchmark `tests\Bench-CurrentJoin.ps1`]
- **Key first, then `_LoadId`.** "The lookup by key is what the join needs and the load is then checked from the index." [`DESIGN.md` section 4]
- **`ANALYZE` of `VisitItem`.** "The planner chose a plan that did not finish for a LEFT JOIN of two visit views while `VisitItem` had no statistics." [`DESIGN.md` section 4]
- **A failure is a warning.** "The views are correct without it, only slow." [comment in `Invoke-MggIndexSync`]
- **The semantics of the views are not touched.** [`DESIGN.md` section 4] and `tests\Test-Indexes.ps1` checks that a join of two views "uses them ... without changing a single answer".

### What it costs

About 30 bytes per row per index, old loads included, and a little time on every load ([writing-a-collector.md](writing-a-collector.md)). On a large existing store the first pass builds the indexes and says so in the log.

### Where to look

`src\lib\providers\Mgg.Store.Sqlite.psm1` (`Sync-MggIndexes`, `Get-MggIndexSql`), `src\lib\Mgg.StoreCommon.psm1` (`ConvertFrom-MggIndexText`, `ConvertTo-MggIndexText`), `src\Invoke-Mgg.ps1` (`Invoke-MggIndexSync`). Tests: `tests\Test-Indexes.ps1`, `tests\Bench-CurrentJoin.ps1`.

---

## 17. One runner per store, and the host list

### What the code does

`Lock-MggStore` holds `<database>.lock` (`FileShare.None`) for the whole run; a second runner exits with code 3. The `Host` table lists the machines that ran a runner (`Register-MggHost` at start and every pass; `Load.Host` records who ran each load). `Host.Enabled = 0` (console, Hosts) makes that runner log `action=excluded` and collect nothing, re-checked every poll in `-Loop`. `hosts.allowed` in the config is a hard list: a runner on any other machine name exits 4; `-Feed` on an excluded host exits 5.

### Why

- **One writer per SQLite file.** [`docs\architecture.md` section 10: "The lock `<database>.lock` still allows one runner per SQLite file"; `DESIGN.md` section 4a: "A provider that keeps the store on a server holds the lock on the server and may later allow more than one runner; the engine does not depend on there being one."]
- **`hosts.allowed` is a guard against starting the runner on the wrong machine, not an access control.** "The machine name is not a credential." [`docs\security-assessment.md` section 8, "Hosts"]
- **Host exclusion is an operator setting held in the store, like a feed's `Enabled`.** [same place] It stops collection on that host but protects nothing.
- **Why a lock file rather than relying on SQLite's own write lock.** Reason not recorded.

### What it costs

Several machines can run runners against one store only through a provider that allows it; on SQLite there is exactly one at a time. A killed runner leaves `Meta` `Runner` behind; the console shows "Stopped unexpectedly". This is also why a large tenant outgrows SQLite (decision 13): collectors cannot run at the same time.

### Where to look

`src\lib\providers\Mgg.Store.Sqlite.psm1` (`Lock-MggStore`, `Register-MggHost`, `Set-MggHost`), `src\Invoke-Mgg.ps1` (`Test-MggHostIncluded`). Tests: `tests\Test-Runner.ps1` (`H4`: including the host resumes work at the next poll). Documents: [architecture.md](architecture.md) section 10, [console.md](console.md) (Hosts).

---

## 18. Header-only collectors

### What the code does

A collector with a `uri:` header key and no code is one paged call. `Read-MggCollectorFile` generates the body: `Invoke-MggUriSweep -Connector <c> -Table <t> -Uri $u`, where `$u` is `$Context.settings.uri` if the config or the console set one, else the address in the header. JSON: every object of `.value`, annotation keys (anything with `@`) left out except `@odata.type`, which becomes `ODataType`; other key names are made valid column names. An address that asks for `$format=text/csv` (the Graph usage reports): one row per line, columns from the header line. On a visit collector the address contains `{key}`.

### Why

- **The address, and with it the list of selected properties, is data.** `collectors.<name>.uri` replaces it for a deployment. [comment in `Read-MggCollectorFile`: "The address (and with it the list of selected properties) is data"]
- **The whole collection is one paged call, so the file needs no code.** [same comment]
- **A per-key address on a visit makes one bad item park alone** (for example one report per date). [same comment]

### What it costs

A deployment that changes the address changes what is landed with no review of code. A `uri` setting from the console is restricted to a relative path or an `https` address on the connector's own host (`docs\security-assessment.md` section 8). The generated code cannot filter or reshape.

### Where to look

`src\lib\Mgg.Collector.psm1` (`Read-MggCollectorFile`, `Invoke-MggUriSweep`); shipped examples: `collectors\graph-licenses.ps1`, `graph-oauth2-grants.ps1`, `graph-report-active-users.ps1`, `graph-report-mailbox-usage.ps1`. Tests: `tests\Test-UriSweep.ps1`. Document: [writing-a-collector.md](writing-a-collector.md) ("A collector without code").

---

## 19. What the HTTP record keeps and does not keep

### What the code does

The HTTP module counts every call in memory per minute, connector, API host name, feed and load, and writes the counts to `HttpMinute` through `Write-MggHttpMinute` at the end of a feed and at least once a minute while calls are made. It stores counts, sums, maxima, latency bands and the throttle signals the service sent. It never stores a URL, query string, item key, user, site or group name or id, or token; the scope text of a throttle (`x-ms-throttle-scope`, which can hold an application id and a tenant id) is cut to two known words (`ConvertTo-MggScopeText`).

### Why

- **A scope header "can hold an application id and a tenant, user or resource id, so the engine keeps only the first two words and drops the rest".** [`docs\throttling.md` section 2]
- **The record answers "how hard can I push this tenant?".** [`docs\throttling.md` introduction]
- **A failing write never fails a call.** [comment on `Test-MggRecFlush`: "the rows go back into the buffer"; the buffer is capped at 20,000 rows so "a store that stays unreachable cannot grow the buffer without end", comment at `$script:RecBufferMax`]

### What it costs

About 285 bytes per row with its index, 1,500 to 4,500 rows a day while busy, about 40 MB for 30 days ([throttling.md](throttling.md) section 1). If the process dies, the last minute is lost. A provider must implement `Write-MggHttpMinute` (required) and the six `Http_*` views.

### Where to look

`src\lib\Mgg.Http.psm1` (`Add-MggRecCall`, `Invoke-MggHttpFlush`, `Register-MggHttpHook`), `src\sql\http.sql`. Tests: `tests\Test-Throttle.ps1` (`T1`: adversarial URLs and headers are fed in and every stored column is searched for them), `tests\Test-EngineDashboards.ps1`.

---

## 20. A token goes only to its own host

### What the code does

`Resolve-MggUrl` refuses, before any token is requested, an absolute URL or next link on a host other than the connector's fixed base host (`graph`, `powerbi`). The `spo` connector has no fixed base; its host must be one of the tenant's SharePoint hosts (`<tenantName>.sharepoint.com`, `-my`, `-admin`, and the config's `spoHost` and `adminHost`; without any, any `*.sharepoint.com`). The scheme must be `https`. A caller-supplied `Authorization` header is ignored.

### Why

- **A next link that points elsewhere must not receive the bearer token.** [`DESIGN.md` section 5: "so a token is never sent to a foreign host"; `tests\Test-Http.ps1` `H3` "graph token is not sent to another host: refused, zero HTTP, no token request" and "user-info trick in the URL is refused too"]
- **For `spo` the pin is to the tenant's hosts because there is no fixed base.** [`docs\security-assessment.md` section 3 and section 9, item 4: "The spo connector did not pin a host: fixed"]

### What it costs

A tenant with a custom SharePoint host needs `spoHost` in the config. National clouds are not supported: the token endpoint host is fixed ([security-assessment.md](security-assessment.md) section 9, item 11).

### Where to look

`src\lib\Mgg.Http.psm1` (`Resolve-MggUrl`, `Get-MggSharePointHost`). Tests: `tests\Test-Http.ps1` (`H3`), `tests\Test-SecurityClaims.ps1` (`H1` to `H3`).

---

## 21. Empty landing tables for reports

### What the code does

A pack lists the landing tables its views read in `landing-tables.txt` (`<Table>: <Column>, <Column>`). `Install-MggReport.ps1` creates each missing table empty (`Initialize-MggLandingTable`): engine columns, declared columns without a type, `<Table>_Current` as `SELECT ... WHERE 0`, and a `Meta` mark `LandingPlaceholder:<table>`; no `FeedTable` row, no feed. The first real write by the feed drops the placeholder and makes the table as it would have without it; declared columns that the load does not name are kept, typeless, so views keep reading. A table that exists already (made by an older version) gets the declared columns it lacks added, empty, and its `_Current` view is made again by `Update-MggCurrentView`; the same for a setup table (`Initialize-MggSetupTable`, TEXT columns).

### Why

- **Every view of a report is readable on a store where no feed has run,** and optional or legitimately empty feeds need no workaround in the report. [`docs\reports.md`, "A view over data that is not there yet"; `DESIGN.md` section 12]
- **The result of a first load is the same table with or without a placeholder.** [`tests\Test-LandingTables.ps1`: two stores per report, one installed first and a twin that only gets the feeds]

### What it costs

A declared column that is wrong or misspelt stays as an empty column for ever. A column missing from a table a feed has landed is not added; the view is then "not readable yet".

### Where to look

`src\Install-MggReport.ps1`, `src\lib\providers\Mgg.Store.Sqlite.psm1` (`Initialize-MggLandingTable`, `Test-MggLandingPlaceholder`, `Write-MggRows`). Tests: `tests\Test-LandingTables.ps1`, `tests\Test-Store.ps1` (`landing:` checks).

---

## 22. The publish hook

### What the code does

Optional. With a `publish` block in the config, the rows of a complete load are handed to a publisher module (`publishers\csv.psm1` is the reference) after the load line, and owed publishes are retried at the start of every pass. The table `Publish` records `Pending`, `Complete`, `Failed` or `Superseded`. A sweep publishes only its newest `Complete` load; a delta or visit feed publishes the changes of every publishable load in `LoadId` order. A publish failure is one `WARN publish` line and never changes a load's status or the exit code. Without a `publish` block nothing is read, created or logged.

### Why

- **The store stays the working store.** "Collection, the ledger, resume, the lock and the `_Current` views do not change." [`DESIGN.md` section 14]
- **A failure of the target must not fail collection.** [comment in `Invoke-MggPublishAfterLoad`: "A publish failure is bookkeeping and one WARN line, never a failed load or a different exit code"]
- **The module is imported with `-Scope Local` and called through its module object,** so its functions are never visible to the engine and cannot shadow it. [`DESIGN.md` section 14]
- **Long history belongs on the target side.** "The SQLite file keeps loads for `runner.keepDays` and is meant to be small." [`docs\publishing.md`]

### What it costs

For delta and visit feeds a publisher turned on later starts from the next load; the target gets its baseline some other way. A publisher module is code run with the runner's rights ([security-assessment.md](security-assessment.md) sections 6 and 9).

### Where to look

`src\lib\Mgg.Publish.psm1` (`Open-MggPublisher`, `Invoke-MggPublishFeed`, `Invoke-MggPublishOwed`), `publishers\csv.psm1`. Tests: `tests\Test-Publish.ps1`. Document: [publishing.md](publishing.md).

---

## 23. The visit decision table

### What the code does

`Set-MggVisitItem` turns the outcome of one item into its next state (`Cadence` is the feed's effective cadence, `Max` its `maxAttempts`):

| Outcome | Status | Attempts | Due |
|---|---|---|---|
| `Done` | Done | 0 | now + cadence |
| `Fail` | Failed | 0 | now + cadence |
| `Error`, attempts + 1 < Max | Queued | + 1 | now + min(900, 60 x new attempts) seconds |
| `Error`, attempts + 1 at least Max | Parked | + 1 | now + cadence |
| `Retry` | Queued | same | now + `RetryAfterSec` (1 to 3600, default 60) |

An item at `Done` keeps `LastLoadId`; `_Current` shows each present item's rows from that load.

### Why

- **`Retry` uses no attempt** because a refusal "is not the collector's fault". [`docs\writing-a-collector.md`, "Outcomes"]
- **`Fail` is for input that is wrong and will not get better;** the item is tried again after the cadence. [`docs\writing-a-collector.md`]
- **Expected bad answers are data.** A deleted or locked site is a row with `State = 'Deleted'` or `'Locked'`, so "the report can then say how many sites are deleted or locked, instead of the log filling up with errors". [`docs\writing-a-collector.md`]
- **The backoff of 60 seconds times the attempt number, capped at 900, the default `maxAttempts` of 3, and parking until the next cycle.** Reason not recorded.

### What it costs

A parked item is not tried again until its next cycle (a week for most visit feeds). `Requeue` in the console (`Reset-MggVisitItems`) resets failed or parked items by hand.

### Where to look

`src\lib\providers\Mgg.Store.Sqlite.psm1` (`Set-MggVisitItem`, `Reset-MggVisitItems`), `src\lib\Mgg.Http.psm1` (`Get-MggOutcome`, `Stop-MggItem`). Tests: `tests\Test-Store.ps1` (the `decision ...` checks, one per outcome, and `due:`), `tests\Test-Collector.ps1`.

---

## 24. Delta state is saved with the data

### What the code does

A delta collector keeps what it needs for the next run (a delta link) in `$Context.state`, loaded from `Meta` `State:<feed>`. When it returns without an exception, the runner writes the last rows, the `Complete` status and the new state in **one transaction**. Any other end leaves the old state. An empty state means the load is a baseline (`Start-MggLoad -Baseline`, `Load.IsBaseline = 1`), and a baseline load skips the carry-forward lookup because its rows are full objects. In a later load, a column absent from a row means "unchanged" and is filled from the previous row of the same identity; a key present with `$null` means "set to null". `Reset-MggState` (called after `Test-MggDeltaExpired` sees HTTP 410, `syncStateNotFound` or `resyncRequired`) ends the load `Failed` with `delta link expired: next run is a full sync` and clears the state.

### Why

- **State and data never disagree.** [comment in `Invoke-MggSweepFeed`: "The last rows, the Complete status and (delta) the new state: one transaction, so state and data never disagree"]
- **A failed load leaves the saved state as it was, so the next run repeats from the old link.** [same function; test `T3`]
- **A deleted object is a removal row, and a removal with fewer identity columns removes every row that starts with them** (the groups feed removes all members of a deleted group with `groupId` alone). [`DESIGN.md` section 4, "Delta tables"]
- **An expired link means start over.** [`docs\writing-a-collector.md`, "A delta collector"]

### What it costs

`graph-groups` is the only delta feed. Whether Graph returns members of a group on later pages with the group's other properties again "is not known" (marked `VERIFY ON TENANT` in the file), so the baseline load merges the appearances itself. A feed with a large baseline repeats it after an expired link.

### Where to look

`src\Invoke-Mgg.ps1` (`Invoke-MggSweepFeed`), `src\lib\Mgg.Collector.psm1` (`Reset-MggState`, `Test-MggDeltaExpired`), `src\lib\providers\Mgg.Store.Sqlite.psm1` (`Write-MggRows`, `Complete-MggLoad`, `Get-MggFeedState`), `collectors\graph-groups.ps1`. Tests: `tests\Test-Delta.ps1` (store part and runner part with a faked Graph: two pages, changes, removals, a failed load, an expired link). Page: [collectors/graph-groups.md](collectors/graph-groups.md).

---

## 25. A finding has a memory; it closes only on fresh data

### What the code does

`Update-MggFindingHistory` (`src\lib\providers\Mgg.Store.Sqlite.psm1`, called through `Update-MggFindings` in `src\lib\Mgg.Materialize.psm1` by the installer after an install and by the runner after the kept tables of a pass) compares the findings a pack shows now (`Mgg_FindingSource`, made from the pack's `<Prefix>_ActionAll`, else `<Prefix>_Action`) with the table `Finding`, one row per pack, rule, object type and object key, and applies the difference in one transaction with one statement per class: close the keys that are gone, reopen those that are back, advance and refresh the texts of those that are there, insert the new ones. The times are the **data time** of the pack (`Mgg_FindingPackAsOf`: the oldest last-complete load start of the feeds it reads), so the same data twice changes nothing. If a feed of the pack is stale (`StaleAfterCadences`, default 2) the update only records that it held (`FindingPack.Status = HeldStale`), and likewise when a list it reads (`Feed.Completeness` list) has a newest load that Failed or is Held (`HeldFeed`, `Mgg_FindingPackAsOf.BadFeeds`). If it would make the open findings rise by more than `GuardRisePercent` and `GuardMinChange`, or drop to zero from more than `GuardMinChange`, it is not applied (`HeldGuard`) until `Invoke-Mgg.ps1 -ReleaseFindings <pack>` or a later update within the limits. The state of a finding is not stored: `Mgg_FindingState` derives Open, Observed, Accepted, Closed or Unknown when it is read, from the rule's mode (`Mgg_RuleMode`), the exceptions (`Setup_Exception`) and the pack's optional `<Prefix>_ActionUnknown` and `<Prefix>_Accepted` views. Each pack's action view was renamed `<Prefix>_ActionAll` and the contract view `<Prefix>_Action` became a thin view over it that leaves the observed and unknown findings out.

### Why

- **A finding without memory repeats forever, cannot be trended and cannot be excepted.** Before this a finding existed only while a view returned it: no first-seen date, no "fixed since", no way to count what was fixed, no place to say "this is on purpose until March". [`docs\reports.md`, "The findings loop"; the views `Mgg_FindingTrend`, `Mgg_FindingFixTime`, `Mgg_ExceptionState`]
- **Closing only on data keeps the history honest.** A finding closed by a click would be a statement nobody checked, and would come back as "new" at the next load. A finding closes when the data no longer shows it, at the data time; an exception hides it from the open list without closing it. [test `Test-FindingLoop.ps1` C3: nothing but the update writes `ClosedUtc`]
- **The data's time, not the clock's.** A refresh on old data must not look like a sighting: `LastSeenUtc` is the as-of of the data, an update on the same data changes nothing, and a stale pack holds. [checks C1, H1 to H6]
- **A hold, because a wrong picture costs more than a late one.** A feed that failed for a week would otherwise close every finding that depends on it, and the next good load would reopen all of them as new. The guard does the same for a view that suddenly returns nothing or ten times more. [checks I1 to I9; `GuardMinChange` keeps small packs out of it]
- **One place, set-based.** Every pack, report and notification needs the same dates; keys are compared without regard to case as the landing tables are joined, in one statement per class of change, so 300,000 findings take seconds. [`tests\Bench-FindingLoop.ps1`]
- **Modes in the rule table, not in each pack's SQL.** `observe` is a value of the column every rule table already has. The pack's finding query stays as written (renamed `<Prefix>_ActionAll`); the contract view is the one that leaves observed rules out. A second contract view with the whole query, or a mode column on every branch of a UNION of 25 rules, would have written each pack's rules twice. [`reports\*\views.sql`, `<Prefix>_Rule.Mode`; checks E1 to E5, G1 to G5]

### What it costs

- One more table to keep (`Finding`: about 150 bytes of key and texts per finding; closed ones are forgotten after `ClosedKeepDays`) and one more step after every kept refresh.
- Each pack's action view exists twice, `<Prefix>_ActionAll` (kept where the action view was kept) and a plain `<Prefix>_Action` over it; kept results now have `<Prefix>_ActionAll` in `kept.txt`. A pack that offers only `<Prefix>_Action` works, with every finding Open.
- A stale or guarded pack keeps showing its old history until fresh data or a release; the live views show the data as it is. A feed switched off on purpose makes its packs stale until `StaleAfterCadences` is set to 0.
- Counters and flag views of a pack count observed rules (they state what is evaluated); the open counts do not. An engine exception is applied by `Mgg_Action` and `Mgg_FindingState`, not by a pack's own `<Prefix>_Action`.
- `Mgg_FindingPackAsOf` is per pack, not per view: a pack with one slow feed is as old as that feed.

### Where to look

`src\sql\schema.sql` (the block "THE FINDINGS LOOP"), `src\lib\providers\Mgg.Store.Sqlite.psm1` (`Update-MggFindingHistory`, `Set-MggFindingViews`), `src\lib\Mgg.Materialize.psm1` (`Update-MggFindingViews`, `Update-MggFindings`, `Assert-MggExceptionRows`), `src\Invoke-Mgg.ps1` (`-ReleaseFindings`, the call after the kept tables), `reports\*\views.sql` (`<Prefix>_Rule.Mode`, `<Prefix>_ActionAll`, `<Prefix>_Action`). Tests: `tests\Test-FindingLoop.ps1`, `tests\Bench-FindingLoop.ps1`.

## 27. Use is what the services record, never the last sign-in

### What the code does

The identity and licences packs carry the same block of views (`Identity_Activity` and `Licence_Activity`, with a settings view and a status view each; the block is under the marker "Recorded use of the licensed services" in `reports\identity\views.sql` and `reports\licences\views.sql`). It reads only the usage reports (`Report_ActiveUserDetail`, `Report_MailboxUsageDetail`, `Report_TeamsUserActivityDetail`; the mailbox statistics are only shown beside, as `ExchangeStatsLastActivity`), and gives each directory account the newest date a service recorded use (`LastActivityUtc`, `LastActivityService`, one column per service), a state (`Used`, `No recent use`, `No use recorded`, `Not known`, `Not applicable`) and `ActivityAsOfUtc`. Each date is measured against the Report Refresh Date of the report row it came from, never against today. Shared, room, equipment and scheduling mailboxes (by recipient type) and the accounts the operator lists in `Setup_ActivityExempt` are Not applicable; names are not guessed (`BuiltInServiceAccountPatterns` is 0 by default, because the engine does not decide from a name what an account is). The last sign-in (`Entra_UserSignInActivity`) is still collected and shown (`LastSignInUtc`, `LastSignInState`) but only the look-up and export views (`Identity_Person`, `Licence_Person`) carry it, as plain columns; `tests\Test-SignInGuard.ps1` scans every view and every dashboard of every pack for any other use, and `tests\Test-ActivityDefinition.ps1` scans the block. When the usage reports carry names that match no account, the columns of use are empty and `<Prefix>_ActivityStatus.Note` says which admin setting to switch off.

### Why

[author's statement] The last sign-in date must not be used in any calculation of activity: an account can be used for a long time without a fresh interactive sign-in; accounts that are legitimately never signed in to (shared, room and equipment mailboxes, service accounts) are not unused; and a sign-in says nothing about whether a particular service that is being paid for is used. MGG reports whether the licensed services are used; it does not track what people do, so the state words describe the use of the services, never the person. The reference date follows from Microsoft's definition that the usage reports are 2 to 8 days behind: an age counted to today would make a person who used a service 3 days before a 6-day-old report look 9 days away. The block is copied into each pack, with a test that the copies agree, because a pack never reads another pack's views (the same way as the entity rules of the users).

### What it costs

- Use is only as good as the usage reports: they arrive days late, the mailbox usage report is requested with period D7 (observed: the last-activity dates still reach back beyond the period), a tenant may conceal user names in them (then nothing can be said and the status row says so), and the per-user report lists some guests and not others (an unlisted guest is Not known), so a guest rule judges only guests a report lists.
- Two copies of one block to keep in step (checked by the test), and a second kept table (`Identity_Activity`, `Licence_Activity`) on large tenants.
- One setting name kept although its meaning is the window of the state (`InactiveDays`, in `Setup_ActivitySetting`): the identity and licences copies of the block must stay equal, and the setting is documented where it is read. Everything else was renamed (no aliases: no released history depends on the old names), see docs\grafana-identity.md, "What changed from the first release line".

### Where to look

`reports\identity\views.sql` and `reports\licences\views.sql` (the block), `tests\Test-ActivityDefinition.ps1`, `docs\grafana-identity.md` ("Recorded use, not sign-ins"), `docs\field-guide\report-identity.md`.

---

## 26. A conversation can ask the store, only through named views

### What the code does

`src\Start-MggAskServer.ps1` is an MCP server over standard input/output (`src\lib\Mgg.Mcp.psm1`: JSON-RPC 2.0, one message per line, protocol version 2025-06-18, no package). Its tools (`src\lib\Mgg.Ask.psm1`, `src\lib\Mgg.AskPriorities.ps1`) read **named views** through the store seam's `Get-MggViewRows` (column-equals filters, an order, a cap) and `Get-MggRowCount`, from a store opened with the engine's read-only open. A caller names a view from the catalogue (`src\ask\catalogue.json`, generated from the packs' `views.sql` by `tools\New-MggAskCatalogue.ps1` and compared with the installed views by `tests\Test-AskServer.ps1`); the view and every column are checked against the catalogue and the store before anything is read, and a value only ever travels as a parameter. Every data answer carries a provenance block (view, filters, "showing N of M", the oldest source and its feed, stale yes or no, confidence columns, caveats with their documents). The server is off until `ask.enabled` is true. `mgg_priorities` combines the open list, the entity attribution, the owners, the finding history (when `Mgg_FindingState` exists) and the licence money in the server's own code, and ranks by a stated rule; what could not be attributed is returned in its own section and is never ranked. The finding history exists on every store the current engine writes (the findings loop: the table Finding and the views Mgg_FindingState, Mgg_FindingTrend, Mgg_FindingFixTime and Mgg_ExceptionState, which are offered); the server detects Mgg_FindingState in the store, uses it for ages and for the states Observed, Accepted and Unknown, and on a store written by an older engine without it says "absent" and "age not known" in words (tests\Test-AskServer.ps1, groups F, N and Y). The catalogue does not offer <Prefix>_ActionAll, <Prefix>_ActionUnknown, the loop's helper views or the notifier's composing views (patterns in notOffered).

### Why

- **The front end of a governance tool is increasingly a conversation, so the product's job is to make its data and its caveats correct and available, not to draw every chart itself.** [author's statement]
- **No SQL, no path, no table name from a caller.** The same rule as the flat export (`docs\export.md`: "the command line never turns into SQL"): the names are checked against the store's own list and only the names found there are used. An assistant is a caller that reads text from the store and may be talked into things by it, so the rule is stricter here: text from the store is marked `untrusted_text` and the instructions say nothing in a row is an instruction. [`docs\export.md`; `tests\Test-AskServer.ps1` R1, R2]
- **Read-only in the way the product is read-only everywhere else:** the store opened read-only, nothing written, no tenant call, and a test that hashes the store file before and after a session and scans the code for a writable open, a network type and SQL text. [`tests\Test-AskServer.ps1` S5; `tests\Test-SecurityClaims.ps1` group A]
- **Provenance on every answer,** because a model that states a number without its date, or adds up figures that are not additive, misleads in the voice of the product. [`docs\ask.md`; the licences pack's separate Certain / Check first classes]
- **Fairness is in the tool, not left to the model:** a unit is never ranked for what could not be attributed to it. [`tests\Test-AskServer.ps1` F2]
- **Off by default, with operator controls** (`packs`, `hideColumns`, `maskPersons`, `allowPeopleRanking`), because what the server returns is then with whatever assistant the operator connected. [`docs\ask.md`, first paragraph]

### What it costs

Figures that must not be added are returned as separate named objects and absence is returned as words, because a small model drops an instruction not to add and completes a pattern with a null; the exam (`tools\Test-MggAssistant.ps1`) measures whether the shaping works and its checker is proved on planted transcripts before its pass means anything. Data leaves with the assistant when the assistant is hosted elsewhere; the server cannot prevent it, only limit it. A model can still misread a correct answer; the instructions and the caveats reduce that, they do not remove it. Freshness is stated per pack, not per view, because the views do not declare their feeds, so a view can look older than its tables. Combining the figures for `mgg_priorities` in the server's code reads whole views (bounded by `ask.readCap`) because the view reader cannot join; an engine view `Mgg_Backlog` would make each ranking one read (`docs\ask.md`). Masking is by column and by names already seen: a name inside free text that has not been seen yet is not replaced. The catalogue must be generated again when a pack's views change, and the test says when.

### Where to look

`src\Start-MggAskServer.ps1`, `src\lib\Mgg.Mcp.psm1`, `src\lib\Mgg.Ask.psm1`, `src\lib\Mgg.AskPriorities.ps1`, `src\ask\catalogue.json`, `src\ask\curated.json`, `tools\New-MggAskCatalogue.ps1`. Exam: `tools\Test-MggAssistant.ps1`, `tools\lib\AssistantExam.ps1`, `tests\assistant\`, `tests\Test-AssistantExam.ps1`. Tests: `tests\Test-AskServer.ps1`, `tests\Test-SecurityClaims.ps1` (group A). Page: [ask.md](ask.md).

---

## Open: reasons to be supplied by the author

Each item below is a place where the code or a document states what is done but no reason could be found. Please answer each in a sentence; the answer can then be added to the decision named, with its source.

1. **Decision 2.** Why does a refusal with a wait above `maxThrottleWaitSeconds` end the feed for the pass instead of waiting up to the 3600 s clamp? Is the reason that one process makes one call at a time (as decision 2 infers), or another?
2. **Decision 2.** What is the basis of the numbers in the three profiles (500 ms gap, 5, 3 and 2 retries, backoff ladders, cooldown defaults 120, 60 and 30 s, longest waits 300, 120 and 60 s) and of the pacing constants (x2 after a refusal, x1.25 after a warning, a step every 20 quiet calls, half-life of 24 hours, 3600 s clamp)? Were they measured on a tenant or chosen?
3. **Decision 5.** Why is the default of `runner.maxItemsPerPass` 500 and why is a visit feed capped per pass by a number of items at all, in addition to the time budget? What should an operator tune it for?
4. **Decision 5.** Why are sweep rows flushed to the store every 500 rows (`-FlushAt 500` in `Invoke-MggSweepFeed`)? Is 500 tied to a measurement of the store or to memory?
5. **Decision 6.** Why is the default retention of superseded loads 30 days (`runner.keepDays`)?
6. **Decision 7.** Why must a collector's `name` equal its file name, rather than being taken from the file name?
7. **Decision 9.** Why is a failed kept-result build not retried for 15 minutes?
8. **Decision 13.** Why are the driver packages not committed and why are these particular versions pinned (Microsoft.Data.Sqlite 8.0.11, SQLitePCLRaw 2.1.10)? Why is Windows the documented host although `tools\Restore-Dependencies.ps1` also selects Linux and macOS native libraries?
9. **Decision 15.** Why plain scripts with a per-file `Check` function and not Pester?
10. **Decision 17.** Why is single-instance control a lock file (`<database>.lock`, `FileShare.None`) and not SQLite's own locking?
11. **Decision 23.** Why `60 x attempt` seconds capped at 900 for an item that ended `Error`, why `maxAttempts` 3, and why is a parked item left until its next cycle?

---

## 16. Notifications: built as files, sent only by an optional sender

### What the code does

`src\lib\Mgg.Notify.psm1` turns the rows of report views into one mail per recipient from a definition file in `notify\` (`Invoke-MggNotification`): three audiences (owner, an entity's focal point, the governance team) that never suppress each other, a notice ledger (`NotifyLedger`, written through the store seam by `Save-MggNotifyState`) that gives each row its age and notice number, a reminder rhythm, stepping up to the next audience, a digest for a long list, and the engine's own finding state (`Mgg_FindingState`) read when it exists. The default and only built-in sender is the outbox: `.eml`, `.html` and a `.json` envelope per mail, a documented contract. `src\lib\Mgg.Deliver.psm1` is the optional sender: off unless `notify.delivery` names a sender and mode and the command is run with `-Deliver`; it calls `POST /users/{from}/sendMail` once per mail, through `Invoke-MggApi -Connector mail -SendMail`, a second pin in `src\lib\Mgg.Http.psm1` (`Test-MggSendMailCall`) next to the `-ReadPost` pin. The `mail` connector signs in with its own app registration (`connectors.mail.auth`) and never inherits the collector's. It sends nothing on a demo store, nothing in outbox mode, only to the test recipient in test mode, only to allowed domains in live mode, never more than `maxPerRun`, never twice inside `resendAfterDays`, and never retries.

### Why

The owner's statement: notifications are part of governance, and sending a mail does not change any data in the tenant; sending and writing are different permissions. [instruction of the product's owner; `docs\notifications.md`] The collector's promise stays exact because the send path is separate, optional and pinned: collectors only read, by default nothing is sent. [`tests\Test-SecurityClaims.ps1` D1 to D7] A separate app means the collector's app keeps read permissions only. [`connectors.mail.auth`; check D6]

### What it costs

A send permission exists once you switch the sender on. `Mail.Send` as an application permission can send as any mailbox in the tenant unless the tenant restricts the app to one mailbox (Exchange RBAC for Applications or an application access policy); MGG cannot do that restriction or check it, so the set-up guide tells the operator to, and the first live run prints the reminder. The sender cannot read mail, so a campaign that waits for a reply is not possible. There is no SMTP sender: the only SMTP client PowerShell 7 offers without a package is obsolete. [`docs\notifications.md`, "Why there is no SMTP sender"]

### Where to look

`src\lib\Mgg.Notify.psm1`, `src\lib\Mgg.Deliver.psm1`, `src\Send-MggNotification.ps1`, `src\lib\Mgg.Http.psm1` (`Test-MggSendMailCall`, `Get-MggMailAuth`), `src\lib\providers\Mgg.Store.Sqlite.psm1` (`Save-MggNotifyState`, `Add-MggNotifySent`), `src\sql\schema.sql` (`NotifyLedger`, `NotifyRun`, `NotifySent`), `notify\`. Tests: `tests\Test-Notify.ps1`, `tests\Test-SecurityClaims.ps1` (D), `tests\Test-Console.ps1` (notifications).