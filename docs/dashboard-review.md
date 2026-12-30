# Dashboard review (dataviz checklist)

> **Note (rc15).** This review was made of the hand-made pages. The packs identity, powerbi, service, mailboxes and rooms now ship generated pages (eports\<pack>\grafana-generated\) and their hand-made folders are gone; the figures below that name their files (identity-guests.json, mailboxes-shared.json and so on) describe the pages as they were. The generated pages are checked by 	ests\Test-<Pack>Dashboards.ps1 and 	ests\Test-PlainFiguresHold.ps1.

Scope: the 75 pack dashboards in `reports\*\grafana\` (about 870 panels with a query), checked with the dataviz skill's checklist by a script that reads the JSON, then by eye
on the flagged panels. Nothing here is a bug: every panel runs and returns rows on the demo store (`tools\Test-MggDashboardQueries.ps1`, `docs\demo-store.md`).

**Changed in this pass: nothing.** No panel had a missing unit, a missing title or a dual axis; the safe local fixes did not occur. Everything below is a recommendation for you to rank and decide.

## Clean (checked, no finding)

- **Dual axis (two y-scales): 0.** No override moves a series to the right axis.
- **Missing unit on a time series or bar chart: 0** (all 148 have a unit; most use `locale`, which is fine for counts).
- **Missing title: 0.** Panel titles are unique within each dashboard.
- **Legends:** every pie chart (48) shows its legend.

## Findings, ranked

| Rank | Finding | Count | Why it matters | Suggested fix |
|---|---|---|---|---|
| 1 | Time series and bar charts have no y-axis label (`custom.axisLabel` empty) | 148 panels, all packs | The unit is `locale` (a plain number), so the title is the only hint what is counted | Set the axis label to the measure ("Applications", "GB", "Mailboxes"); a mechanical pass once the wording is chosen |
| 2 | Tables of 10 or more columns | 13 (list below) | Hard to read on a normal screen, the panel scrolls sideways | Hide secondary columns by default (field override) or split into a summary and a detail table |
| 3 | Legend hidden on a chart with several series | 5 (list below) | The reader cannot name the series by colour alone | Show the legend, or direct-label the ends |
| 4 | Pie charts | 48 | Slices that are close in size cannot be compared; many have more than 5 slices | Keep for 2 to 4 slices, otherwise a sorted bar; the legend is already shown |
| 5 | Table cells coloured by background | 77 panels (1 to 7 coloured columns) | Colour is the state signal; the number is printed, so it is not colour alone, but a status word would help colour-blind readers | Add a text mapping (value mapping with a word) to the coloured column |
| 6 | Stat tiles filled by a threshold colour | 143 | Same as above, the number is shown | Keep; add a unit or word in the title where the threshold means "bad" |

### Rank 2: wide tables
- engine-pace.json / Loads (14 columns)
- engine-throttling.json / Calls and waiting per hour (14 columns)
- engine-throttling.json / Throttle events (10 columns)
- home-collection.json / Feeds (12 columns)
- identity-guests.json / Guests with a finding (10 columns)
- licences-failures.json / Failing assignments (10 columns)
- licences-groups.json / Licensing groups: members and licensed (10 columns)
- licences-pool.json / Licence pool (10 columns)
- licences-reclaim.json / Reclaim candidates, per user (10 columns)
- licences-pool.json / Licence pool (10 columns)
- service-messages.json / Message list (11 columns)
- sites-exposure.json / Sites with search restriction and access (13 columns)
- sites-exposure.json / Open to search and looks sensitive (11 columns)

### Rank 3: legend hidden on a multi-series chart
- apps-ownership.json / Applications by number of owners
- apps-permissions.json / Most granted permissions
- apps-unused.json / Days since the last sign-in
- engine-when.json / Refusal share by hour of day, all weekdays
- licences-overview.json / Largest departments

### Rank 5 and 6: where (count of panels per dashboard, top 12)
- home-overview.json: 15
- mailboxes-shared.json: 8
- identity-guests.json: 7
- home-collection.json: 7
- mailboxes-folders.json: 7
- identity-overview.json: 7
- sites-ownership.json: 7
- identity-privileged.json: 6
- home-people.json: 6
- sites-sharing.json: 6
- sites-overview.json: 5
- mailboxes-overview.json: 5

Total: 434 findings in 6 groups.


