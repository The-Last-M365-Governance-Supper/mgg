# Example: a huge per-user Graph collection with its own throttling

This page is for an administrator who knows Microsoft Graph and has not seen this project before. It uses one collector,
`collectors\graph-user-auth-methods.ps1`, to show how a feed that makes very many calls gets its own throttling settings
and its own cooldown, so that it can be slow and patient without holding back the other feeds.

All names and values here are examples (`contoso`). Every statement about behaviour was checked against the code in
`src\lib\Mgg.Http.psm1`, `src\lib\Mgg.Store.psm1` and `src\Invoke-Mgg.ps1`. What could not be checked without a tenant is
listed in the last section.

## 1. What the example shows

The collector reads the authentication methods (MFA methods: password, authenticator app, phone, FIDO2 key, e-mail, and so
on) of every enabled member user. Graph has no call that returns the methods of all users at once, so the collector makes one
call per user:

    GET https://graph.microsoft.com/v1.0/users/{id}/authentication/methods

The example shows four things:

1. A named throttling policy (`patient`) in the configuration, with its own retry and wait settings.
2. A collector that names the policy in its header (`policy: patient`).
3. A cooldown that belongs to the policy, not to the whole connector.
4. A feed that is run in slices and resumes where it stopped.

## 2. Why this collection is huge, and how Graph answers when pushed

A tenant with 20,000 enabled member users means 20,000 calls for one complete collection. The user list itself
(`/users?$top=999`) takes about 20 calls. The directory sweeps are therefore cheap, and this feed is expensive.

When an application sends calls faster than Graph is willing to serve them, Graph answers HTTP 429 (too many requests), and
sometimes 503, with a `Retry-After` header. The header holds a number of seconds, or an HTTP date. The caller is expected to
stop calling for that long. If it does not, Graph keeps answering 429 and the waits can grow. Graph applies limits per
service, so the limit that a per-user authentication-methods call runs into is not necessarily the one the directory calls
run into.

The engine reads `Retry-After` as seconds or as an HTTP date. A missing or unreadable header means `defaultCooldownSeconds`.
The result is always clamped to 1 to 3600 seconds.

## 3. Status to behaviour

This is what the HTTP layer does with each answer. It applies to every connector; the numbers come from the settings in
section 4.

| Answer | What happens |
|---|---|
| 2xx | The answer is returned. |
| 401, the first time in a call | The token is refreshed and the call is repeated once. |
| 429, or 503 with a `Retry-After` header | The wait is `Retry-After`. A cooldown for the bucket is started (section 5). If the wait is not more than `maxThrottleWaitSeconds`, the process sleeps that long and repeats the call; this happens at most `maxThrottleRetries` times for one call. If the wait is longer, or the rounds are used up, the call fails as "throttled" and the item is tried again later. |
| 401 the second time, 403 | Treated as "denied". The call is repeated after a pause from `backoffSeconds`, at most `retries` times, then it fails as an error. |
| Network error, 408, 500, 502, 503 without `Retry-After`, 504 | Treated as "transient". Same pause-and-repeat as above, then it fails as an error. |
| 404, 410, 423, any other 4xx | Final. No repeat. The call fails. |

What the failure means for one user (one "item") of a visit feed:

| Failure | The item |
|---|---|
| Throttled | Stays queued, due again after the `Retry-After` seconds (1 to 3600). No attempt is used up. |
| Error (denied, transient, or any other exception) | Stays queued with one more attempt, due after 60 seconds times the attempt number (at most 900). After `maxAttempts` (3) attempts it is parked until its next weekly turn. |
| Final (for example 404 where the collector does not allow it) | Marked failed until its next weekly turn. |

In this collector a 404 on the first page is not a failure. A user who was deleted after the last user sweep is written as a
row with `State = NotFound`, and the item is done.

## 4. The settings, and a worked example

Settings live in `config\mgg.json`. A setting is looked up in this order, and the first one found is used:

1. the active policy, `policies.<name>`;
2. the connector, `connectors.<connector>`;
3. the built-in default.

Every key is optional in both places.

| Setting | Meaning | Built-in default |
|---|---|---|
| `retries` | How many times one call is repeated after "denied" or "transient" answers. | 3 |
| `backoffSeconds` | The pauses between those repeats, one entry per repeat. If there are more repeats than entries, the last entry is used again. | 2, 5, 10 |
| `defaultCooldownSeconds` | The wait used when a 429 has no usable `Retry-After`. | 60 |
| `maxThrottleWaitSeconds` | The longest `Retry-After` the process will sleep through inside the call. Anything longer is handed back to the runner. | 120 |
| `maxThrottleRetries` | How many sleep-and-repeat rounds one call may make on 429. | 3 |
| `minIntervalMs` | The least time between the starts of two calls made under the same policy and connector. The engine sleeps the missing part before a call. 0 means no pacing. | 0 |

The template `config\mgg.example.json` ships this policy:

    "policies": {
      "patient": { "retries": 5, "backoffSeconds": [5, 15, 30, 60, 120], "defaultCooldownSeconds": 120,
                   "maxThrottleWaitSeconds": 300, "maxThrottleRetries": 5, "minIntervalMs": 200 }
    }

The numbers are a starting point, not a measured recommendation.

**Worked example: Graph answers 429 with `Retry-After: 300`.**

Under the plain `graph` connector (`maxThrottleWaitSeconds` 120): 300 is more than 120, so the call does not sleep. It fails
as throttled. The item is queued again, due in 300 seconds. The runner sees a wait above the limit and ends this feed for the
current pass. In the following passes the feed is skipped while more than 120 seconds of its cooldown are left. Once 120 or
less are left, the feed runs again, and its first call waits out the rest inside the process.

Under `patient` (`maxThrottleWaitSeconds` 300, `maxThrottleRetries` 5): 300 is within the limit, so the call sleeps 300 seconds
and repeats. If Graph answers 429 again, it sleeps again, up to five sleeps for that one call (25 minutes at 300 seconds
each) and then fails as throttled. A `Retry-After: 301` would fail at once, as under the default, because 301 is above 300.

**Worked example: pacing.** With `minIntervalMs: 200` the engine never starts two calls closer than 200 ms. The calls of this
feed run one after the other, so the time a call takes counts toward the gap. 20,000 users take at least 20,000 x 0.2 s,
which is about 67 minutes, plus whatever the calls themselves cost beyond 200 ms. Pacing is there to stay under the limit
instead of running into it. It does not make the feed faster.

One consequence of sleeping inside the call: the runner is one process that works through the feeds one after the other. While
this feed sleeps 300 seconds, no other feed runs. The sweeps are run first in each pass, so they are not waiting behind the
sleep within that pass, but keep `maxThrottleWaitSeconds` of a patient policy at a value you can accept as a pause of the whole
runner.

## 5. The cooldown bucket

A cooldown is the engine's memory that Graph asked it to stop. Without policies a cooldown belongs to the connector
(`graph`), and every feed on that connector is held back by it.

With policies, a cooldown raised while a policy is active belongs to the bucket `<connector>|<policy>`, for example
`graph|patient`. Without a policy it belongs to `graph`. A call looks only at its own bucket.

The effect: when this feed is throttled, `graph|patient` is cooling, and the feed is skipped until it is over. The directory
sweeps (`graph-users`, `spo-sites`) run without a policy, so they use the bucket `graph`, which is not cooling, and they keep
running on schedule. The reverse also holds: a throttled sweep does not stop this feed.

This is an assumption about Graph, and the buckets do not enforce it: if Graph throttles the whole application and not just
this endpoint, the sweeps will get their own 429 answers and cool their own bucket. Nothing is lost; each feed just waits
for its own bucket.

`Get-MggCooldown -Connector graph` returns the seconds left in the bucket of the active policy. `-Policy patient` asks for
a named bucket, and `-Policy ''` for the plain connector bucket.

## 6. The collector

The file `collectors\graph-user-auth-methods.ps1` starts with this header:

    <#mgg
    name: graph-user-auth-methods
    shape: visit
    connector: graph
    policy: patient
    cadenceMinutes: 10080
    tables: Entra_UserAuthMethod, Entra_UserAuthMethodVisit
    keys: SELECT Id AS ItemKey FROM Entra_User_Current WHERE UserType = 'Member' AND AccountEnabled = 1
    permissions: Microsoft Graph UserAuthenticationMethod.Read.All (application)
    description: ...
    #>

- `shape: visit` means the code runs once per item. `keys` is the query that lists the items: here the object ids of the
  users from the last complete run of `graph-users`. The feed waits (and logs `waiting`) until that table exists.
- `policy: patient` selects the policy for every call this feed makes. The name must be lower case letters, digits and
  hyphens, starting with a letter. If the configuration does not define the policy, the runner logs an error for this feed,
  skips it, runs the other feeds, and exits with code 1.
- `cadenceMinutes: 10080` is one week: each user is visited again a week after the last successful visit.
- The key query is limited to enabled members. Each user is one call, so the user count is the cost. Disabled accounts cannot
  sign in. A guest normally signs in with the methods of its home tenant. To include guests, remove the `UserType`
  condition from the header.

For each user the code does this:

1. Checks that the item key is a GUID; otherwise the item fails without a call.
2. Calls `/users/{id}/authentication/methods`, allowing a 404 on the first page, and follows `@odata.nextLink` if there is
   one.
3. On a 404 it writes one row to `Entra_UserAuthMethodVisit` with `State = NotFound` and stops.
4. Otherwise it writes one row per method to `Entra_UserAuthMethod` and one row to `Entra_UserAuthMethodVisit` with
   `State = Active` and `MethodCount`.

The collector stores what Graph returned and decides nothing about it. A method row has `UserId`, `MethodType`
(the `@odata.type` without `#microsoft.graph.`, for example `phoneAuthenticationMethod`) and `CreatedDateTime`, nothing else: the phone number,
the mail address, the display name, the method id and the whole method object are not landed (no view reads them and they identify a person's contact or device).
What a report counts as "MFA registered" is a question for the report, not for the collector. A store filled by an older build still holds those columns until the operator removes them: see `docs\upgrade-and-uninstall.md`.

## 7. Running it in slices

A first full collection of a large tenant takes many hours at a gentle pace. The runner can be started and stopped freely, because each user is
saved on its own.

Before the first run, the `graph-users` sweep must have run, because it fills the key list.

Useful switches of `src\Invoke-Mgg.ps1`:

- `-MaxItems <n>` caps the users visited per feed in one pass (default `runner.maxItemsPerPass`, 500).
- `-MaxRuntimeMinutes <n>` makes the runner stop starting new items after that time. The item in progress finishes first, and
  so does a throttle sleep in progress, so the run can end later than asked.
- `-Feed graph-user-auth-methods` runs only this feed, whether it is due or not. **Do not use it to continue a stopped
  run.** A forced run makes every present user due again, including those done last time, so it starts over from the whole
  list. Use it deliberately, to refresh now.
- A run without `-Feed` visits only users that are due: those never visited, those queued after a throttle or an error, and
  those whose week is over. This is how to continue a run. Every other feed that is due runs too, which is normal.

Example of one slice:

    pwsh -NoProfile -File src\Invoke-Mgg.ps1 -MaxItems 2000 -MaxRuntimeMinutes 60

Under `-Loop`, `-MaxItems` applies to each pass, and `-MaxRuntimeMinutes` to the whole run.

## 8. Seeing progress, and how resume works

`pwsh -NoProfile -File src\Invoke-Mgg.ps1 -List` prints `Visit_Freshness`, which can also be read with any SQLite tool. For
this feed:

| Column | Meaning |
|---|---|
| `ItemsPresent` | Users in the current key list. |
| `ItemsDone` | Users whose last visit worked. |
| `ItemsQueued` | Users waiting: not yet visited, throttled, or failed with an error and not yet parked. |
| `ItemsFailed` | Users that failed with a final answer. |
| `ItemsParked` | Users that used up their attempts. |
| `ItemsNeverSucceeded` | Users never visited successfully. During the first collection this counts down to zero. |
| `OldestSuccessUtc` | The oldest successful visit. After the first collection it shows how stale the data is. |

The log (`logs\mgg-<yyyyMMdd>.log`) has a `throttle` line each time an item is throttled, with the wait, and an `item-error` line
for each error. A `load` line at the end of a slice shows `ended=throttled` or `ended=max-runtime` when the slice did not run
out of users.

Resume works because the state is stored per user, not per run. The rows of one user and the new state of that user are written
in one transaction. If the process is stopped or killed, the user in progress is as it was before and is still due; every
user already finished keeps its state and is not due for another week. The next run takes the due users, oldest due first.

Data from a half-finished collection is already usable. The `Entra_UserAuthMethod_Current` view shows, for each user that is
present, the rows of that user's last successful visit. A user not yet visited has no rows.

## 9. Tuning

- Throttled often (many `throttle` lines): raise `minIntervalMs` first, so the feed stays under the limit. Waiting after the
  fact costs more than pacing.
- Throttled seldom but with long waits: raise `maxThrottleWaitSeconds` so that the call sleeps and repeats instead of ending
  the pass, and keep in mind that the whole runner sleeps with it.
- Errors rather than throttles: look at the `item-error` text. A permanent 403 means the permission or the admin consent is
  missing, and no setting will help.
- Calls are slow but not throttled: lower `minIntervalMs` towards 0 and watch for 429.
- Make one change at a time and look at the `throttle` lines of one slice. The right values depend on the tenant and the time
  of day; the shipped numbers are guesses.

## 10. The cheaper alternative, and when it is not enough

For the common question "which users have MFA registered, and with what kind of method", Graph has a report that answers
for all users in a few paged calls instead of one call per user:

    GET /reports/authenticationMethods/userRegistrationDetails

It returns one row per user with summary fields such as whether the user is registered for MFA and which methods are
registered. A sweep collector for it would be a small copy of `graph-users` (one sweep, paged with `$top`, no policy needed).
This build does not contain such a collector.

The per-user call is still needed when the report is not enough: the individual method objects with their ids, creation
dates, phone numbers and e-mail addresses, device details of an authenticator app, the registered FIDO2 keys, or any need
for current data rather than the report's data, which may be behind.

## 11. What is not verified

Nothing in this example was run against a tenant. The collector, policy and tests were run only against faked answers. Open
points, also marked `VERIFY ON TENANT:` in the collector where they concern the collector:

- That `UserAuthenticationMethod.Read.All` (application) is the permission needed, and that the admin consent for it is
  given.
- What a deleted user answers: the collector assumes 404 on the first page.
- What a guest user answers, and whether the methods call is useful for guests at all.
- The field names of each method type. Only `id` and `@odata.type` are assumed to be present; the other columns stay empty
  when the field is absent, and `Detail` always holds everything.
- The limits Graph applies to this endpoint, and whether it answers 429 with a usable `Retry-After`. The numbers of the
  `patient` policy are guesses.
- Whether throttling of this endpoint is independent of the directory calls (section 5).
- The name, fields, permission and licence needed for the report in section 10. They are from memory, not from this project.
- That the feed completes in a time you can accept for your user count. Measure one slice first.
