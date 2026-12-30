# Is this licence justified? The logic, the set-up and the settings

**Status: design, not built. This is a map of where the project may go: it may or may not be built, and no date is promised.** This page records the rules given by the author on 25 December 2026 for judging a licence, what the organisation has to set up for them, and the settings. Where something exists in the engine already, the page says so. The reclaim logic that ships today ([grafana-licences.md](grafana-licences.md)) stays in force until this replaces it, after the two have been compared row for row and in money.

## The idea

A licence is never judged alone. It is judged against **what the holder is**, **what it owns**, **what it reads**, and **what the organisation has decided that kind of account needs**. [author's statement]

Three consequences shape everything below.

- A figure is a price difference where a cheaper licence would do, and a full price only where nothing can use the licence. A seat is never counted twice.
- The judgement runs both ways. An account can hold too much, and it can hold too little. Too little is a cost and a risk, shown apart and never set off against a saving.
- Where the data to judge is missing, the result is "cannot judge", in words, with no money on it.

## What the holder is: the kind of account

The kind comes from the mailbox, because the directory alone cannot tell.

| Kind | Taken from |
|---|---|
| Person | a user mailbox, or no mailbox |
| Shared mailbox | the mailbox's recipient type |
| Room, Equipment | the mailbox's recipient type |
| Service account | a user mailbox that matches the organisation's own rule (see Set-up) |
| Guest | the directory |
| Not known | the mailbox feed has no complete load: "mailbox data not collected" |

A disabled account is not one thing. It can be a room, a shared mailbox, a leaver or a service account, and each is judged differently. A disabled user mailbox is not always a leaver.

**Service accounts follow a convention, and breaking it is a finding in both directions**: an account that matches the rule and looks like a person, and an account that behaves like a service account and does not match the rule. Neither is an accusation; both are what the report is for. [author's statement] The engine adds no traits of its own to the organisation's rule in the first form.

## The outcome of a seat

One row per account and licence, one outcome, one amount. When several rules apply, all are listed and the first of this order decides.

| Outcome | Meaning | Amount | Decision |
|---|---|---|---|
| **Dead** (shown as "Dead: cannot be used") | Nothing can use the licence. The clear case: an account that cannot sign in holds a product that works only for a signed-in person. Needs no mailbox or usage data. | full price | certain |
| **Oversized** | A cheaper licence would cover what the account needs. | the price difference, never the seat | certain only when the engine measured the need and the smaller licence has a price and is not kept on purpose; otherwise check first |
| **Merely entitled** | The account neither produces nor consumes in the workload the licence serves. | full price | always check first |
| **Justified** | The account produces, or consumes, or its need set requires the licence, or the organisation keeps it on purpose. | none | none |
| **Cannot judge** | A source or a rule the judgement needs is absent. The row says which. | none, ever | none |

**Evidence** is of three kinds: *produces* (owns content in the workload), *consumes* (uses content of others), *neither*. Only "neither" makes a candidate: a person who never published a report may still need the licence to read one. Ownership comes from the packs' ownership views. Consumption comes from Microsoft's usage reports per service, measured against the report's own refresh date; it is a state per account, not a list of what was opened. A person's last sign-in is not used.

**Where content lives changes the answer.** A reader of content in a workspace on a capacity the organisation already owns needs no licence of their own. That saving is an action on the workspace, counted only for readers whose whole need disappears. It needs feeds that do not exist yet; until then the column reads "Not collected".

## An unmet need is not a seat

An account that needs cover no seat gives it gets its own row: the account, the kind of need, the licence that would close it and what that costs.

| Kind of need | Comes from |
|---|---|
| Technical | a fact the engine measured: a mailbox over the size limit, an archive, a hold |
| Protection | the organisation's rule (for example mailboxes that are published and attacked) |
| Compliance | the organisation's rule (for example mailboxes that hold sensitive records) |

An unmet need is always "check first": it rests on a rule or a threshold, and the remedy is a purchase. A measured need says "measured" in its reason. One licence that closes two needs of an account is counted once.

## Money

- One seat, one amount. Certain and check-first amounts are never added together.
- An amount exists only with a loaded price list. Without one the report says so and shows no zero.
- A freed seat is described in words: it returns to a pool with room, or to a pool about to run out. "Avoids a purchase" is its own figure for the second case and is not called a saving.
- *Proposed, not yet the author's rule:* a saving carries the date from which it is real, taken from the subscription's renewal date, because a seat freed in the middle of a term reduces nothing until the commitment can change.

## Limits the reader must know

- **Holds.** Only litigation hold is collected. A mailbox can be under a hold the engine cannot see, so a step-down on a mailbox is "check first" until hold data is complete.
- **The path.** A licence that arrives through a licensing group cannot be removed from one person. The row names the path, because the action is then a change of membership or of the group.
- **Parts that are not used, only needed.** Nobody "uses" protection or compliance features in a way a usage report shows. Whether an account needs them is the organisation's rule. With empty rule tables, few step-downs from the largest suites can be certain, and the report says that this is why.

## Set-up: what the organisation supplies

All of it is setup tables ([setup-tables.md](setup-tables.md)): CSV files that are the master, loaded whole. Every rule table ships **empty**; a rule that is not set up shows as "Not set up" and its outcomes as "cannot judge", never as a default guess. Names below are working names.

| Table | Columns | What it decides |
|---|---|---|
| Service account rule | `RuleKey`, `Pattern`, `MatchOn` (name or sign-in name), `Note`, `DecidedBy`, `DecidedOn` | which accounts are service accounts; both convention findings |
| Protection rule | `RuleKey`, `Condition`, `NeedsPart`, `Note`, `DecidedBy`, `DecidedOn` | which mailboxes need the protection part |
| Compliance rule | same columns | which mailboxes need the compliance part |
| Baseline by account kind | `AccountKind`, product, `Expectation` (expected, allowed, not allowed), `Note` | what each kind of account should hold |
| Price list (exists) | product, yearly price, currency, valid from | every amount |
| Keep list and do-not-delete list (exist) | as today | what is kept on purpose |

An invented example of a service account rule row: `SVC-1, svc-*, Name, "Automation accounts", J. Example, 2026-12-01`.

**Shipped filled in, because it is a fact about Microsoft's products and not about the organisation:** the kind of each product and of each plan inside a suite (serves the mailbox; protects or governs the mailbox; works only for a signed-in person; mixed; other), the mailbox size a product allows, and whether it includes archive, hold, protection and compliance. The table carries its date. The organisation can override a row; the report shows whose value is in force. A later second table of this sort: which add-on needs which base licence, so that no proposal names a combination that cannot be bought.

## Configure: the settings

| Setting | Default | Meaning |
|---|---|---|
| `SharedMailboxGB` (exists) | 50 | size above which a shared mailbox needs a licence |
| Watch and Critical weeks of the pool runway (exist) | 13 and 4 | decide "returns to a pool about to run out" |
| Window of the usage reports | the report's own period | how far back "consumes" looks; stated on every row that depends on it |
| Grace days for a new account | not set | an account younger than this is "new", not judged ([completeness.md](completeness.md), rule 4) |

A setting without a value reads "not set" in words; nothing is assumed in its place.

## What it needs from the engine

Exists: mailbox recipient type on reclaim rows; product class, family and service plans; price, keep and do-not-delete lists; usage reports per account; ownership views for applications, groups and sites; family overlap. To build: the account kind on every seat and person; the product and plan kinds as a shipped, dated table; the outcome and unmet-need views; the four rule tables and their status; the step-down target and price difference. Later: Power BI ownership, readers and capacities; add-on prerequisites.

## Open

- The traits of "behaves like a service account" beyond the organisation's own rule.
- Whether "Dead" is the word for a page a manager reads.
- Where the line sits for "consumes" in workloads that have no usage report, where the only source names what a person did.
- The renewal date on a saving.
