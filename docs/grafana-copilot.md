# Grafana dashboards: is the Copilot licence used?

MGG counts licences; it is not an HR tool. This pack says whether a Microsoft 365 Copilot seat is used, according to Microsoft's usage report, and what an unused seat costs. It does not measure people.

`reports\copilot\grafana\` holds two Grafana dashboards over the views of the Copilot report (`reports\copilot\views.sql`, described in [field-guide/report-copilot.md](field-guide/report-copilot.md)). The dashboards only read views; the sentences and states come from `Copilot_Verdict` and `Copilot_Status`, and no panel holds a threshold or a state's wording.

**Not rendered yet.** These dashboards have not been opened in Grafana, and the three feeds behind them have not run on a tenant (built, not yet run against a tenant). What was checked is the JSON (it parses, uids, tag strip, fixed colours, no stacking to percent, at most four tiles in a row, a Data as of card, the footer) and that every panel query runs and shows the right numbers and words on fixture stores (`tests\Test-CopilotDashboards.ps1`).

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana and the SQLite data source plugin | as in [grafana-licences.md](grafana-licences.md) | Core panels only (stat, bar chart, time series, table, text). |
| The Copilot report in the store | `reports\copilot\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report copilot`. The licences pack is not needed. |
| Feeds | `graph-report-copilot-usage-user-detail`, `graph-report-copilot-user-count-summary`, `graph-report-copilot-user-count-trend`, and the licence feeds `graph-licenses`, `graph-user-licenses`, `graph-users` | Each with at least one complete load. Without the report feeds the pages say "not known"; they never show 0. |
| Permission | `Reports.Read.All` (Microsoft Graph, application) | The one the other usage reports use; no new permission. |

## The pages

| Page | Question | Panels |
|---|---|---|
| **1 Copilot overview** (`mgg-copilot-overview`) | Is the Copilot licence used, and what do the unused seats cost? | The verdict as text (`Copilot_Verdict`); four tiles (seats, seats with a recorded use, seats without recent use, cost of the seats without recent use per year); the seats with a recorded use per app beside Microsoft's own count; the seats by entity and state; Microsoft's enabled and active users per day; the entity table, where an entity under `SmallGroupFloor` seats reads "group too small to show". |
| **2 Copilot seats** (`mgg-copilot-seats`) | Which seats, in which state, and which are worth asking about? | The seats (`Copilot_Seat`) with filters for the state and the entity, worst state first; the findings (`Copilot_Action`): seat never used and seat without recent use, always "check first". |

Every page ends with the Data as of card (the oldest and newest last-complete end time of the feeds the page reads; the report's own date is in the verdict sentence) and the product footer. States have fixed colours on both pages and none of them is green: Used is blue, No recent use amber, Never used orange, Not known grey. A tile that has no value because the report is not there says "not known" in grey.

## Unverified points

- Whether a real answer carries the CSV headers of Microsoft's reference pages (the names were checked against those pages, not against a run), and whether the application permission is enough.
- How the pages look: nothing was rendered.
