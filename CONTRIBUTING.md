# Contributing

**We do not want your data.** No collected rows, exports, stores, logs or screenshots of a tenant, in an issue, a pull request or a test; no real names, domains, addresses, ids, sizes or figures. Descriptions and patterns only.

What you send is yours to check before you send it. The project is based in the European Union and follows its regulations; that is the only yardstick it uses. It looks at every contribution for data that should not be there and removes what it finds without discussion. It does not promise to find everything. That you handed it over of your own good will changes nothing: it is not accepted, it is removed, and sending it does not make the project its keeper.

The free release is given as it is: no support, no promise of compatibility, no obligation to answer, to merge or to update. Views, tables and the export format may change in any version. The full statement is `DESIGN.md`, section 15.

## What is maintained

Collection is kept current, and new API versions are added where the author's own work needs them. Nothing is built on request.

## Sending code

- **Merged when the project can use it.** There is no obligation to merge, and none to maintain what is merged.
- **Your own work only.** You may submit only what you have the right to give: your own work, not an employer's and not another product's code.
- **Tests must pass.** Run `pwsh -NoProfile -File .\tools\Invoke-MggTests.ps1` before you send a change (about half an hour; it needs the SQLite driver: `tools\Restore-Dependencies.ps1`). A new behaviour comes with a test in `tests\`; plain `pwsh`, no Pester, `PASS` or `FAIL` per check. The runner stops a suite that runs over 30 minutes or whose process tree uses over 8 GB (`-TimeoutMinutes`, `-MaxMemoryGB`; a suite that really needs longer says so with `# mgg-test-timeout-minutes: N` in its first lines), so a new test must end by itself and must not grow without bound.
- **Invented data only.** Tests, fixtures and docs use invented data: the tenant `contoso`, `example.com` addresses, made-up names and ids.
- **No tenant identifiers.** No tenant id, app id, certificate thumbprint, host name, mail domain or user name of a real environment anywhere in the tree. `tests\Test-SecurityClaims.ps1` scans the tracked files for some of these; do not rely on it alone.
- **Say what you know.** Docs, comments and tests give no size, count, proportion or timing of a real environment, rounded or not. Figures are those of the demo store or of a named synthetic store the tree can build.
- **Keep it read-only.** A collector reads. `tests\Test-Collectors.ps1` and `tests\Test-SecurityClaims.ps1` fail on a write call.
- **Building something from the map.** Work that is designed and not built is listed in `docs\roadmap.md`, with the lines a contribution must keep. Open an issue naming the item before you start.

## Your own collectors

You can add a feed yourself, without a change to the engine: `docs\writing-a-collector.md`. A collector begins with a `<#mgg ... #>` header: `name` (equal to the file name), `shape` (`sweep`, `visit` or `delta`), `connector`, `cadenceMinutes`, `tables`, and optionally `keys`, `identity`, `indexes`, `permissions`, `description`; then `param($Item, $Context)`. Mark every point you could not confirm against Microsoft's documentation with `VERIFY ON TENANT`, and do not claim a feed ran on a tenant unless it did (`docs\status.md`).

Give your collectors and your tables your own prefix. A feed you add may later appear in the project under another name and in another shape; nobody reconciles the two.

## Setups and cases

The engine does not guess what an organisation decides for itself: which entity an object belongs to, how licences are assigned, when something counts as in use, how a bill is split, and much more. A working setup is welcome as patterns, never as values.

A case the engine cannot express yet is welcome as a description, in the issue form (`.github\ISSUE_TEMPLATE\case.yml`):
1. what you wanted decided or shown;
2. how your organisation decides it today, in words;
3. what the engine did;
4. what kind of organisation, roughly.

A case may be answered in a later version, by a quote for customisation, or not at all.

## Connectors

The core hands findings over in one shape through generic hooks. A connector is a separate piece at the edge that delivers them to another system (ticketing, log platforms, SIEM). The author has no access to most such systems, so connectors come from the people who run them.

A contributed connector ships with its own test against a stand-in endpoint, and is labelled "contributed: written and maintained by its author, not tested by this project against the real system". It carries what the engine produces, which is governance findings about objects and their owners. It never adds who performed an action, and the engine does not become a security feed because the destination is a security product.