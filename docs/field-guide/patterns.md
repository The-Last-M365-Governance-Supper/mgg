# Patterns

Reusable techniques for reports built on the landing tables. Each one names the problem, the method and the failure it prevents. The SQL is SQLite; adapt it to your reporting database if you copy the data elsewhere.

1. [Resolving a trustee string](#1-resolving-a-trustee-string)
2. [Expanding nested groups](#2-expanding-nested-groups)
3. [Guarding a load against mass disappearance](#3-guarding-a-load-against-mass-disappearance)
4. [One definition of a derived fact](#4-one-definition-of-a-derived-fact)
5. [Data date per source, confidence per value](#5-data-date-per-source-and-a-label-on-derived-values)
6. [LIKE wildcards and other matching traps](#6-like-wildcards-and-other-matching-traps)
7. [Flat exports per question](#7-flat-exports-per-question)

## 1. Resolving a trustee string

**Problem.** A permission names its holder as text: `Exo_MailboxPermission.User`, `Exo_RecipientPermission.Trustee`, the entries of `Exo_Mailbox.GrantSendOnBehalfTo`, the entries of `Exo_CalendarProcessing.ResourceDelegates`. The text can be a UPN, a primary address, `DOMAIN\name`, a display name, a GUID, an SID, or a distinguished name. Several directory objects can match one string.

**Method.** Keep one row per distinct trustee string (not per permission) and resolve each string in a fixed order. The first step that finds exactly one object wins. Record which step resolved it.

| Step | Test on the string | Look up in | Outcome |
|---|---|---|---|
| 0 | `NT AUTHORITY\SELF` (the mailbox's own account) | nothing | Set aside as "self"; exclude from reviews and say so. |
| 1 | Is a GUID | `Entra_User.Id`, `Entra_Group.Id` | `ObjectId` |
| 2 | Starts with `S-1-` (an SID) | nothing | `Orphaned`: the account no longer exists. |
| 3 | Contains `@` | `Entra_User.UserPrincipalName`, then `Entra_User.Mail`, then `Exo_Mailbox.PrimarySmtpAddress`, then `Entra_Group.Mail` | `Upn` or `Smtp` |
| 4 | Is `DOMAIN\name`: take the part after the backslash | `Entra_User.OnPremisesSamAccountName`, then `Exo_Mailbox.Alias` or `Name` | `SamAccountName` or `RecipientName` |
| 5 | A bare name | `Exo_Mailbox.Alias`, `Name`, `DisplayName`, `Entra_Group.MailNickname`, `DisplayName` | `RecipientName` |
| 6 | Nothing matched | | `Unresolved` |

Rules that make it safe:

- Compare with `lower()` on both sides; trim the string first.
- Within one step, collect the distinct object ids. One id: resolved. More than one: outcome `Ambiguous`. Never pick the first.
- `Ambiguous`, `Unresolved` and `Orphaned` are real outcomes with their own value in the result column. The permission row stays in the report with its raw text and the outcome. A report that joins to the directory with an inner join silently drops these rows; use a left join from the permission and show the outcome.
- Keep the raw text next to the resolved identity. When the raw text is all you have, show that.
- Carry the resolved object's type (user, group, mailbox) so a later step can decide whether to expand it.
- Resolve every distinct string once per load and reuse the answer for the next mailbox that has the same string. Re-resolve strings whose outcome is `Unresolved` or `Ambiguous` on every load; the directory may have changed.

**Prevents.** Rows that vanish because no join matched; the wrong person shown because two objects have the same display name; a guess that makes a review wrong in a way nobody can see; a count of "people with access" that excludes orphaned accounts.

## 2. Expanding nested groups

**Problem.** A permission is granted to a group. The review needs the people, and a group can contain groups, which can contain the first group again.

**Method.** `Entra_GroupMember_Current` holds direct members only. Walk it with a recursive query that carries the depth and the path.

Depth convention used in this guide:

| Depth | Meaning |
|---|---|
| 0 | The trustee is the person: a direct grant. |
| 1 | The person is a direct member of the group that holds the grant. |
| 2 | A member of a group that is a member of the granted group, and so on. |

Guard against loops and runaway depth:

- **Cycle guard.** Carry the path as text with the ids of the groups already visited, for example `|id1|id2|`. Do not follow a nested group whose id is already in the path.
- **Depth limit.** Stop at a fixed depth, for example 10. Choose it, write it on the report, and flag the rows where the walk stopped because of the limit (a row at the limit that still has a nested group below it). The limit is a safety net, not a way to hide deep content.
- Only follow members whose `ODataType` is `#microsoft.graph.group`; emit users as result rows. Other kinds (devices, contacts, service principals) are listed with their kind, or left out on purpose, never counted as people by accident.

```sql
WITH RECURSIVE walk(grantGroup, groupId, memberId, odataType, depth, path) AS (
  SELECT g.Id, g.Id, m.MemberId, m.ODataType, 1, '|' || lower(g.Id) || '|'
  FROM Entra_Group_Current g
  JOIN Entra_GroupMember_Current m ON lower(m.GroupId) = lower(g.Id)
  WHERE lower(g.Id) IN (SELECT lower(ObjectId) FROM TrusteeGroup)     -- the groups you expand
  UNION ALL
  SELECT w.grantGroup, w.memberId, m.MemberId, m.ODataType, w.depth + 1,
         w.path || lower(w.memberId) || '|'
  FROM walk w
  JOIN Entra_GroupMember_Current m ON lower(m.GroupId) = lower(w.memberId)
  WHERE w.odataType = '#microsoft.graph.group'
    AND instr(w.path, '|' || lower(w.memberId) || '|') = 0        -- cycle guard
    AND w.depth < 10                                              -- depth limit
)
SELECT grantGroup, memberId, depth, path FROM walk WHERE odataType = '#microsoft.graph.user';
```

`TrusteeGroup` stands for the distinct group trustees found by pattern 1. A person can appear more than once for one grant (two routes); keep the shortest depth for "how" and keep a count of routes if a report needs it. Build the chain text (`Group A > Group B > person`) from the names along the path, not from the ids.

Edge cases to state on the report:

- A trustee that is a group but not expandable here (a dynamic distribution group, or a group missing from `Entra_Group_Current`): show it as "group, members unknown", not as a group with no members.
- A group with zero members is a valid result, and shows the grant as "unused by anybody".
- Guests are users with `UserType = 'Guest'`; decide whether they count as people and say so.

**Prevents.** Infinite recursion; a review that shows direct group members but not nested ones, or the reverse; an "empty group" that is really an unexpandable one; an off-by-one in the reported nesting level that makes two reports disagree.

## 3. Guarding a load against mass disappearance

**Problem.** A source returns far fewer rows than yesterday (throttling, a permission change, an API fault, a partial page list). If the load treats absence as deletion, the report shows an organisation that lost most of its mailboxes overnight.

**Method.**

- The engine already shows only the newest complete load in `_Current` and never replaces it with a failed or partial one. Keep it that way: read `_Current`, not the raw table.
- For tables you build yourself (a materialised report table, a history table, a derived list), compare before you replace: the new row count against the previous one. Refuse the replacement, and keep the old data, when the new count is below a floor (for example 80 to 90 percent of the previous count) or when more than a few percent of the identities are about to be marked deleted. Apply a minimum absolute number so a table of ten rows does not trip the guard on one change.
- Make the override explicit and logged: a named setting or a one-off command, not a changed threshold.
- Treat "no rows" for an object that had rows as suspicious. In a visit feed (`Exo_MailboxPermissionVisit`), only `State = 'Active'` proves the read happened. A mailbox with no permission rows and no visit is "not read", not "nobody has access".
- Treat an absent column as "keep", not as NULL. When a sub-call fails, the property is missing from the row; overwriting the stored value with NULL turns a failed call into data.
- Soft delete (a `DeletedAt` or "last seen" column) is better than a hard delete when a guard might be wrong.
- Show the guard result: "load refused: 412 of 9,800 rows" on the data-dates page.

**Prevents.** A report that looks fine and is wrong for a day; empty dashboards after a transient fault; an access review that lists a mailbox as having no access because its read failed.

## 4. One definition of a derived fact

**Problem.** "Licensed", "inactive", "over quota", "booking mode", "direct access" are computed in two reports with slightly different conditions. The numbers disagree and nobody knows which is right.

**Method.**

- Define each derived fact once, in one view, and have every report read that view. Name the view after the fact (`Mailbox_Facts`, `Room_BookingMode`), and keep the rule's constants (thresholds, lists of codes) in a small table of setup data next to it.
- Put the rule's text or a rule id into a column of the view. The dimension views of this project do this with `<Name>Rule`: the value and the rule that produced it travel together.
- Define the "not known" case explicitly. A fact that cannot be computed is `Unknown`, not 0 and not "No".
- Write the definition in one sentence on the report page. If the sentence needs "it depends", the fact has two definitions and needs two names.
- Test with a reconciliation query: the totals of every report that shows the fact must equal `SELECT count(*) FROM <fact view> WHERE ...`.
- When the definition changes, change it in the view; do not patch a report.

**Prevents.** Two pages that show different counts for the same word; a threshold changed in one place and not the other; a fact quietly redefined by a report author.

## 5. Data date per source and a label on derived values

**Problem.** A report mixes sources of different age: the daily mailbox list, the weekly permission visits, a usage report that is two days old. A reader sees one page and assumes one date.

**Method.**

- Provide one data-dates view with a row per source: source name, "as of" and age. Take the "as of" from `max(_CollectedUtc)` of the `_Current` view of the table, or from `Feed_Freshness` (last complete load, `IsStale`). For a CSV report use its own report date column, because it is older than the load that fetched it.
- Show the relevant date on each page, next to the figures that depend on it.
- Measure "days since last activity" against the report date of that source, not against the current date.
- A derived value carries a source or confidence label when more than one source or rule could have produced it: for example `Source = 'usage report'` or `'mailbox statistics'` for a size, or `Resolution = 'Smtp'` for a trustee. A reader can then see how sure the value is, and a report can filter to the strongest source.
- When two sources disagree, show which one the page uses and why; do not average them.

**Prevents.** Decisions on figures that are weeks old without anyone knowing; "inactive" status that flips every day with no change in data; unexplained differences between two pages.

## 6. LIKE wildcards and other matching traps

| Trap | Why it bites | Do this instead |
|---|---|---|
| `_` in `LIKE` | In `LIKE`, `_` is any single character. `'%SPE_E3%'` also matches `SPEXE3`. Product codes are full of underscores. | Compare whole codes with `=`. If you must use `LIKE`, add `ESCAPE '\'` and write `\_`. |
| `%` in the middle of nothing | `'%E3%'` matches `SPE_E3`, `ENTERPRISEPACK_E3_X` and anything containing it. | Match exact codes from a setup list. |
| Substring on a joined list | A text such as `A,B,C` hides `SPE_E3` inside `...SPE_E3_FOO`. | Do not store lists as text. Join `Entra_UserLicense` to `Entra_License` and compare `SkuPartNumber` by equality. For a JSON list use `json_each`. |
| Case | SQLite `=` is case-sensitive; SQLite `LIKE` is case-insensitive for plain ASCII letters. The two behave differently. | Use `lower()` on both sides of `=`. Remember that `LIKE` ignores case. |
| Brackets | Another database's `[abc]` character class does nothing in SQLite `LIKE`. | Use `GLOB` for classes, or equality. |
| `NULL` | `x <> 'Licensed'` is not true when `x` is NULL. | `x IS NOT 'Licensed'`, or `coalesce(x, '') <> 'Licensed'`. |
| Integer division | `used / quota * 100` with two integers gives 0 or 100. | Multiply by `1.0` first: `used * 100.0 / quota`. |
| Text sizes | `CAST('1.5 GB (1,610,612,736 bytes)' AS REAL)` returns `1.5`. | Parse the digits in brackets (see [data-mapping.md](data-mapping.md)). |
| Empty GUID | `00000000-0000-0000-0000-000000000000` is "none", but it is a valid-looking value. | `nullif(x, '00000000-0000-0000-0000-000000000000')` at the first view. |
| Empty string | A property that Exchange leaves blank is stored as an empty string in some tables and NULL in others. | `nullif(trim(x), '')` at the first view. |
| Booleans as words | CSV reports hold `True`/`False` words; collector rows hold `0`/`1`. | Normalise once in the first view. |
| Duplicate keys | Two objects with the same name or address multiply rows in a join. | Test the key for uniqueness (`GROUP BY ... HAVING count(*) > 1`) before you rely on it. |

## 7. Flat exports per question

**Problem.** Access data is nested: mailbox, permission, trustee, group, nested group, person. One flat table that holds every combination has a row for each mailbox times each granted group times each member times each route. Its size grows with the product, it hits the row limit of the tool that reads it, and the path column becomes a long text that cannot be filtered.

**Method.** Build one flat view per question, each with a stable, small grain:

| Question | Grain (one row per) |
|---|---|
| Who has which kind of access to this mailbox? | mailbox, permission type, trustee (resolved or not) |
| Which groups are used as trustees, and how big are they? | trustee group, with a member count and the depth reached |
| Which people reach this mailbox through a group? | mailbox, permission type, person, shortest route |
| What can this person reach? (the inverse) | person, mailbox, permission type |
| Which permissions could not be resolved? | permission, with the outcome |

Rules:

- Keep the first view at the grain of the grant, with the group as a row. Expand to people only in the views that need people, and cache the expansion per group (one row per group and person), not per mailbox.
- Store the route as the shortest path and a route count, not every path. Paths are for display; filter on columns.
- Put the depth and the "stopped at limit" flag in columns, not in the path text.
- Check the expected row count before you build the export: sum over grants of the member count of the granted group. If it exceeds what the consuming tool can hold, aggregate (counts per group) or filter (one mailbox type, one question) instead of cutting rows.
- Make the inverse question its own export. Searching the large table for one person is slow and pushes the row count to the limit.

**Prevents.** A report that loads slowly or truncates silently at a tool's row limit; a path column nobody can query; the pressure to drop nested members to make the table fit.
