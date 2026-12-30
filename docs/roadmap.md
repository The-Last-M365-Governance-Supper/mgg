# The map: where the project may go

This page lists work that has been thought through and written down, and is not built. It is a map, not a plan: an item may or may not be built, by the maintainers or by someone else, and no date is promised for any of it. The released product is what [what-you-get.md](what-you-get.md) and [status.md](status.md) say, nothing more.

## Items on the map

| Item | The design | What exists today |
|---|---|---|
| Completeness by source: lists whole, loops over time, missing partners between lists read directly, a grace period for new objects, findings that can lead to removal | [completeness.md](completeness.md) | Sweep and delta loads are all-or-nothing; the rest is design |
| One model under every pack: object and container, and the two relations between them | [object-model.md](object-model.md) | Each pack has its own views; ownership, entity and actions are joined by the engine |
| A configuration that detects itself: facts are read, meanings are proposed and a person confirms | [self-detecting-setup.md](self-detecting-setup.md) | Set-up tests the sign-in and chooses feeds; rule tables are filled by hand |
| Is this licence justified: the kind of account, the outcomes of a seat, unmet needs, the organisation's rule tables | [licence-justification.md](licence-justification.md) | The reclaim logic of [grafana-licences.md](grafana-licences.md) |

## Where a contribution is most wanted

Three areas sit at the edge of the product, are different in every organisation, and are better built by the people who run them.

| Area | What it would be | Where it attaches |
|---|---|---|
| **Ticketing systems** (ServiceNow and others) | A finding, or a batch of findings for one owner or unit, becomes a ticket in the organisation's own system, and the ticket's state can be read back | The notification outbox ([notifications.md](notifications.md)): each notice is already written as files with a machine-readable envelope. A connector picks them up. The publishing hook ([publishing.md](publishing.md)) is the place for whole result sets |
| **Power Platform** | Flows and connectors that take the engine's results into the tools an organisation already works in: an approval, a message in a channel, a list a team maintains | The same outbox and the flat export ([export.md](export.md)) |
| **Canvas apps** | A front end where an owner sees what is theirs and answers a question about it (is this still needed, who should own it) | The exported results as a data source; the answer comes back as a setup table the engine reads ([setup-tables.md](setup-tables.md)) |

The rule for all three: **the core stays generic and read-only, and a connector lives at the edge.** The engine offers files, a hook and tables that any connector can use; it does not learn the name of a ticketing product. A connector may write to a ticket system, a list or an app. It never writes to the tenant on the engine's behalf, and it uses the interfaces those systems offer: nothing that drives a screen and nothing that works around an organisation's own process.

## If you want to build one

Contributions to an item on the map are welcome. A design page is the description to build against; where it says "open", the question is open and your proposal is as good as ours.

1. Say so first, in an issue that names the item and the part you take, so two people do not build the same thing.
2. Keep the lines the product does not cross. They are not negotiable in a contribution:
   - It only reads. No call that changes a tenant.
   - It reports owners of objects, movements and trends. It never lands or shows the person who did an action, and holds no address, browser or location of a sign-in.
   - A person's last sign-in is a fact that may be shown; it is never a reason for a finding or a saving.
   - A figure is shown with its reason. What cannot be judged is said in words, with no number.
   - Rules about an organisation ship empty. Nothing guesses what a customer's free text means.
3. Follow [../CONTRIBUTING.md](../CONTRIBUTING.md): invented data only, a test with a control that proves the test can fail, the whole suite green.
4. A design may change while you build. If the page and your experience disagree, say where; the page is corrected, with the reason.

A contribution is under the licence of the repository ([../LICENSE](../LICENSE)). The maintainers decide what is merged and when it is released.
