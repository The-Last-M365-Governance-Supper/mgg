# Field guide

Practical notes for people who build reports on the landing tables of this project. The engine collects what Microsoft returns; this guide says what that data means, how to join it, which traps to expect and how to build the common reports.

It is guidance, not part of the engine's contract (`DESIGN.md` is). Where a statement depends on your tenant, the text says "check on your tenant". Collectors that do not exist yet are marked "not collected yet".

| Page | Read it when |
|---|---|
| [data-mapping.md](data-mapping.md) | You need to know which table and column holds a field, which Microsoft property it comes from, and what to do about its type, its text form or its join key. |
| [patterns.md](patterns.md) | You build something that resolves permission trustees, expands nested groups, guards a load, shares one definition between reports, shows data dates, matches product codes, or exports access data. |
| [report-shared-mailboxes.md](report-shared-mailboxes.md) | You build a shared mailbox report: storage, quota, activity, archive, licence, access review. |
| [report-rooms.md](report-rooms.md) | You build a room and equipment report: booking mode, utilisation, devices, location. |
| [report-identity.md](report-identity.md) | You build the identity or licences report and need to know what "used" means: recorded use of the licensed services, never the last sign-in. |
| [report-licences.md](report-licences.md) | You build a licence report: pool, holders, assignment path, errors. |
| [report-apps.md](report-apps.md) | You build an app registration and service principal report: inventory and origin, owners, credentials expiring, permissions and risk class, unused apps, changes. |
| [report-mailboxes.md](report-mailboxes.md) | You build a mailbox access report: who can open, send as or send on behalf of which mailboxes (Full Access, Send As, Send on Behalf, folder sharing), top trustees, deleted and outside trustees, shared mailboxes nobody uses, unused and nearly full mailboxes, changes. |
| [report-copilot.md](report-copilot.md) | You build or read the Copilot report: is a Microsoft 365 Copilot seat used, according to Microsoft's usage report, and what does an unused seat cost. States of a seat, the report's refresh date, why there are no counts per person, the settings. |

Conventions used in all pages:

- Report views read the `_Current` views, never the raw landing tables.
- Examples use SQLite syntax and `contoso` where a name is needed.
- Thresholds and lists (bands, counted licence codes, depth limits) are "suggested defaults" kept as setup data in tables you own.
- Grouping by department, company, cost centre or similar is done with dimension rules: see [../dimension-rules.md](../dimension-rules.md).
