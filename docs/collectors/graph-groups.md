# `graph-groups`

Reads every group of the tenant and its direct members, kept up to date with a delta query. The first run reads everything; later runs read only what changed.

| | |
|---|---|
| Shape | **delta**, daily (`cadenceMinutes: 1440`) |
| Connector | `graph` |
| File | [collectors\graph-groups.ps1](../../collectors/graph-groups.ps1) |
| Tables | `Entra_Group`, `Entra_GroupMember` |
| Identity | `Entra_Group(id)`, `Entra_GroupMember(groupId, memberId)` |
| Declared indexes | `Entra_Group(id)`, `Entra_GroupMember(groupId)`, `Entra_GroupMember(memberId)` |

## Endpoints

`GET /groups/delta?$select=id,displayName,mail,mailNickname,mailEnabled,securityEnabled,groupTypes,visibility,createdDateTime,onPremisesSyncEnabled,onPremisesSamAccountName,membershipRule,description,members` (v1.0). The first address may be replaced by `collectors.graph-groups.uri` (a deployment may change the selected properties). Later runs call the saved `@odata.deltaLink`.

## Permission

`Microsoft Graph Group.Read.All and GroupMember.Read.All, or Directory.Read.All (application)`.

## Paging and batching

`Get-MggAll -Result $paging -OnPage`: follows `@odata.nextLink`; `$paging.deltaLink` receives the final `@odata.deltaLink`. A run that ends without a delta link throws ("nothing was saved").

## What it writes

- `Entra_Group` (identity `id`): the selected properties as columns (`@odata.type` becomes `ODataType`; `members` is not a column). A changed group carries only its changed properties; the engine fills absent columns from the previous row.
- `Entra_GroupMember` (identity `groupId`, `memberId`): one row per group and member, `ODataType` says user or nested group.
- A deleted group is a removal row in `Entra_Group` (`Write-MggRow -Removed`) and a removal row in `Entra_GroupMember` with `groupId` alone, which removes every member row of that group. A removed member has a removal row.

## State and resume

State is `$Context.state.deltaLink` in `Meta` `State:<feed>`. An empty state makes the load a baseline (`Load.IsBaseline = 1`). In a baseline the file merges the several appearances of one group property by property and writes it once at the end; in later loads every appearance is written and the engine merges. The state is saved only when the load ends `Complete`, in the same transaction as the last rows. If Graph answers that the link is no longer valid (`Test-MggDeltaExpired`: HTTP 410, `syncStateNotFound` or `resyncRequired`) the file calls `Reset-MggState`: the load ends `Failed` with `delta link expired: next run is a full sync`, the state is cleared, and the next run is a baseline. The console API route `POST /api/feeds/<name>/resync` clears the state by hand ([console.md](../console.md), "Actions and what they change").

## Throttling

Default connector policy. A throttled baseline fails the load and leaves the state untouched.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file: "VERIFY ON TENANT (all of it is from the documentation of /groups/delta, none of it was seen on a tenant):" and then

1. "members@delta is returned for $select=...,members, as an array of { @odata.type, id, @removed? }."
2. "On a first sync one group can come on several pages, with more members each time. Whether the later appearances carry the group's other properties again is not known: this collector does not depend on it (it merges the appearances itself)."
3. "A deleted group comes as { id, @removed = { reason } }. Graph does not list its members then."
4. "An expired or unusable delta token answers HTTP 410 (syncStateNotFound / resyncRequired): Test-MggDeltaExpired."

The marks are still in the file.

## Tests

`tests\Test-Delta.ps1` (the runner part uses this collector with a faked Graph: two pages, changes, removals, a failed load, an expired link), `tests\Test-GroupCollectors.ps1`, `tests\Test-GroupReport.ps1`, `tests\Test-GroupDashboards.ps1`, `tests\GroupFixture.ps1`. Document: [writing-a-collector.md](../writing-a-collector.md), "A delta collector".
