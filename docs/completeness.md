# Completeness: what must be whole, and what arrives over time

**Status: design, a map of where the project may go: it may or may not be built further, and no date is promised. Rule 1 (the kind of a source, the shrink limit of a source) and the hold on finding history for a list that failed today are built; rules 2 to 7 are not.** This page records decisions taken by the author on 25 December 2026 and what the engine does today. Where a rule is not in the code yet, the page says so. It is for the engineer who will build it and for the operator who wants to know how far a figure can be trusted.

## The problem in one paragraph

A tenant cannot be read in one instant. Reading takes hours, the tenant changes meanwhile, and the lists are read at different moments. A report that joins those lists as if they were one moment produces rows that were never true: a person with a licence that was removed this morning, a new team that seems to have no group, a group that seems to have no values ten minutes after it was created. Some of these rows only look odd. Others start an incident, or point a clean-up at something that is merely new.

## What is not attempted

No design on this page pretends to a snapshot. Nothing is "promoted" as one consistent moment, neither a pack nor the whole store: packs share feeds (almost every pack reads the user list), so two packs promoted at different times would disagree about who exists. The unit the engine can vouch for is one read of one source. [author's statement: a consistent set of a changing tenant "might be impossible"]

## Rule 1: completeness is a property of the source

| Kind of source | Examples | Rule |
|---|---|---|
| **List** (first level): what exists | all sites with their properties, users, subscriptions, the licences each user holds | Complete, or not shown. A short list is not a data quality detail: a user count that falls by half overnight is read as a mass deletion and starts an incident. |
| **Loop** (second level): one more read per item of a list | access per site, owners per application, statistics per mailbox | Arrives over time, item by item. Never complete at one moment, and that is accepted. Each item carries its own date. |
| **Loop that is a set by meaning** | the members of licensing groups | Read together with its list in one complete read, although it is loop work, because licence counts are wrong on a partial membership. |
| **Very large, slowly changing** | every group with its members | Never a full set at any moment. Changes are slow and a late change is not critical. Shown as it is, with dates. |

**Today.** Sweep and delta feeds are already all-or-nothing: a view sees only the newest complete load, and a running or failed load is invisible. Visit feeds (loops) are visible item by item while a round is still running, and nothing marks a half-finished round. Licensing groups have their own feed and are read complete. The large groups feed reads the group list and the members in one delta read whose first run must finish in one piece; by this rule the list and the members should be separated. **Built (schema version 6).** A collector declares its kind in the header, `completeness: list | loop | rolling`; it is optional for a third-party collector (derived from the shape: sweep and delta are lists, visit is a loop) and required of every collector shipped here (`tests\Test-Collector.ps1`, K7). It is stored in `Feed.Completeness` and shown in `Feed_Freshness`, `Mgg_PackFreshness` and the console. The guard against a short list is in the runner: a sweep load that completed but returned fewer than `shrinkMinPercent` percent of the rows of the previous Complete load, when that had at least `shrinkMinRows`, is `Held`; the previous load stays visible and one WARN line says feed, previous rows, new rows, percent and how to accept it (`acceptShrink`).

### Kind and limit of every shipped collector

The limit of a source is, in this order: the config (`collectors.<name>.shrinkMinPercent` / `shrinkMinRows`) or the console's setting of the feed, then the collector's own header (`shrinkMinPercent`, `shrinkMinRows`), then the engine's default of 50 percent and 20 rows. 0 percent turns the guard off for a feed. The guard looks only at sweeps that are lists.

- **Tight limit (90 percent, 30 rows) for lists whose shortfall is an incident:** `graph-users`, `exo-mailboxes`, `graph-licensing-groups`. The reasoning: a tenant does not lose a tenth of its users, mailboxes or licensing groups overnight without notice, and a list that is 10 percent short already makes every count and every "no longer exists" finding wrong. 30 rows because under about 30 objects a single day's ordinary leaver is more than a tenth, and the guard would cry wolf.
- **Looser but still tight (80 percent) for rows that move with the organisation's own actions:** `graph-user-licenses` (80, 30: a clean-up campaign legitimately removes assignments) and `graph-licenses` (80, 10: a subscription list is short, and a subscription that ends is real).
- **Off (0 percent) on purpose:** `graph-service-issues`, a window of open and recently resolved incidents: a big incident ageing out of the window is a normal drop, not a cut-short read.
- Every other list keeps the engine default (50 percent, 20 rows). Loops and the rolling groups feed are not looked at.

All limits are settings: change the header of a collector you own, or set the config key per deployment.

| Collector | Kind | Limit |
|---|---|---|
| graph-users | list | 90 percent, 30 rows |
| graph-user-licenses | list | 80 percent, 30 rows |
| graph-licenses | list | 80 percent, 10 rows |
| graph-licensing-groups (groups, their licences and members) | list | 90 percent, 30 rows |
| exo-mailboxes | list | 90 percent, 30 rows |
| graph-service-issues | list | off |
| graph-groups (every group with its members; delta) | rolling | none |
| every visit collector (20: calendar processing, folder and mailbox permissions, mailbox statistics, dynamic distribution group members, app role assignments, application and service principal owners, group owners, room schedule, team channels, channel members, team settings, user auth methods, the six site visits) | loop | none |
| every other sweep (the rest of the lists: sites, teams, applications, service principals, directory roles, OAuth grants, places, reports, service health and messages, Power BI workspaces, distribution groups, mail contacts, recipient permissions, user sign-in activity, app sign-in activity) | list | engine default, 50 percent, 20 rows |

**A result is not built on a list whose newest load failed or is held today (`HeldFeed`).** The hold on finding history already covered a feed that is very old or never completed (`HeldStale`, `Mgg_FindingPackAsOf`). It did not cover a feed whose newest load failed or is held while the load before it is still recent. Now it does: when a list a pack reads (completeness list, feed switched on) has a newest load that is `Failed` or `Held`, the pack's history is held as `HeldFeed` (nothing closed, reopened or advanced), with the feed and its status in the reason, until a good load of that feed. Only the history waits. Kept tables are not gated and nothing is promoted: that was considered and rejected. Loops and rolling feeds are not a reason.

## Rule 2: a view may count a list; it may not treat a loop as a set

- A total, a count, or a conclusion from a missing row ("no owner", "not assigned", "shows no use", "nothing to reclaim") is drawn from complete lists only.
- Over a loop, a view shows each item with its date, says "not yet read" for an item the loop has not reached, and gives totals as "N of M read".
- A result that only describes one object from one source (a credential and its end date, a site's properties) can always be shown with that object's date.

**Today.** The apps pack does this for owners ("Not collected"). Other packs do not, and kept tables are rebuilt when any one feed behind them changes, one table at a time. **A known wrong row:** the user list loads today, the user-licences read fails and yesterday's stays; a user disabled and unlicensed today appears as a certain reclaim with a yearly value for a seat that is already free. The hold on finding history covers only feeds that are very old, not a feed that failed today.

## Rule 3: between two lists, a missing partner is not yet a fact

A team, its group, the group's site, the sites of its private and shared channels and the group mailbox are one family. They share one link: the directory id of the group. The lists that hold them are read at different times, so a family member that is newer than the other list appears to have no partner.

1. **Fetch, do not wait.** When one member arrives and a partner is missing, read exactly that partner by the shared id. [author's design: "select what is needed and continue"] The answer is evidence:

   | The direct read returns | Meaning |
   |---|---|
   | the object | matched; it was only newer than the list |
   | not found | a real orphan, confirmed by a direct question |
   | found among deleted items | deleted and still restorable until a known date: a broken family, with its cause and its deadline |
   | refused | "could not be read"; never an orphan |

2. **For groups, the delta read is cheap** and brings a new group within the same pass.
3. **For sites, the delta read is not a change signal.** Observed: a delta read made soon after the previous one returns far more sites than people could have changed. The cause is not documented; the author's assumption is that the service's own machinery updates site metadata. Either way the site delta, and by the same caution a site's "last modified" date, must not be read as "a person changed this site".

**Today.** The team list does not carry a creation date, and a channel site's link to its team is not collected, so channel sites appear as sites with no group. No feed takes its items from "what is unmatched". **Not built.**

## Rule 4: a new object gets time

The direct read answers "does the partner exist". It cannot answer "is it finished". A group exists minutes before the service has created all its parts, and hours or a day before the organisation's own follow-up has filled its values.

A rule that reports something missing (values, an owner, an entity, a partner) does not fire on an object younger than a grace period. Until then the object is "new, created N hours ago". After it, the same gap is a finding, and a stronger one: "created 9 days ago and still has no values" says the follow-up failed. The length of the period is the organisation's setting, per kind of rule; the engine cannot know how often their follow-up runs.

## Rule 5: a finding that can lead to removal needs a direct answer

A finding that says an object has lost something, or can be removed, is what a clean-up acts on. It is drawn only from complete lists, only about objects past their grace period, and only after a direct read of the object or its partner confirmed it. Absence in a list is never enough. Where no direct read is possible, the finding must be seen on two rounds before it is open.

## Rule 6: where a group came from is a fact; who made it is not shown

For a new group the directory audit can be asked, by the group's id, how it was created. Asking by id is exact and cheap; searching a log by name is slow and can return another group. What is kept is the entity of the creator at that moment and the kind of creator (a person, an application, an administrative account), labelled as derived ("suggested entity, from the creator's unit at creation"). The person's name is used for the lookup and is neither stored nor shown. Frozen at creation, the value stays true when the creator later moves. What an organisation concludes from the kind of creator is its own rule, held in setup.

## Rule 7: one way to ask about a group

Access is almost always given to a group: on a site, a mailbox, an application, a licence, a workspace. Every pack therefore meets the same four cases (the group is not in the list yet, is not finished, is gone, or is very large or nested) and today each answers them differently. The engine gets one service that every pack uses: resolve a group id found in any access row, fetch it directly when it is missing and record the answer of rule 3, apply the grace period of rule 4, and give its kind and size once. It is a loop driven by the access rows, so it never needs the read of every group to be complete.

## What it costs

- A direct read per unmatched object: a handful per pass, not a second pass over the tenant.
- One more state on many pages ("not yet read", "not yet matched", "new"). Fewer rows are findings; the ones that remain are safe to act on.
- Totals over loops read "N of M" until a round has reached every item.
- Results that count from several lists are as old as the oldest of them, and each result has to say which reads it was built from.

## Open

- Whether the limits chosen above (90 and 80 percent) hold up on real tenants; they are proposals from reasoning and are settings.
- The grace periods, and whether one setting or one per kind of rule.
- Which read returns a channel site's team reliably.
- Whether a pack's kept tables can be swapped together; later kept views read earlier ones by name.
- The order of feeds inside a pass, so that the lists which announce new objects run before the delta and the fetch.
