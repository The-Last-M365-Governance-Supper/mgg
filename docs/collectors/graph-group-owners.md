# `graph-group-owners`

Lists the owners of every group, one row per owner, one call per group.

| | |
|---|---|
| Shape | visit, weekly (`cadenceMinutes: 10080`) |
| Connector | `graph` |
| File | [collectors\graph-group-owners.ps1](../../collectors/graph-group-owners.ps1) |
| Item key | group object id, from `keys: from Entra_Group_Current select id` (so `graph-groups` must have landed first) |
| Tables | `Entra_GroupOwner`, `Entra_GroupOwnerVisit` |
| Declared indexes | `Entra_GroupOwner(GroupId)`, `(OwnerId)`, `Entra_GroupOwnerVisit(GroupId)` |

## Endpoints

`GET /groups/{id}/owners?$select=id,displayName,userPrincipalName,accountEnabled&$top=100`. The key must be a GUID, otherwise `Stop-MggItem -Fail`. A 404 on the first page is allowed: the group was deleted after the group sweep.

## Permission

`Microsoft Graph Group.Read.All (application)` for the owners' ids and types; add `User.Read.All` or `Directory.Read.All` to also get the name and state of user owners. With `Group.Read.All` alone a user owner comes back as `@odata.type` and id only; the report takes the name and state from the directory users instead.

## Paging and batching

The file follows `@odata.nextLink` itself, page size 100 requested. It is a visit because "the owners of a group are a short list that /groups/delta does not carry, and $expand=owners on the group list is limited (and silently cuts a longer list)" (file comment).

## What it writes

`Entra_GroupOwner`: `GroupId`, `OwnerId`, `OwnerType`, `DisplayName`, `UserPrincipalName`, `AccountEnabled`.

`Entra_GroupOwnerVisit`: `GroupId`, `State` (`Active` or `NotFound`), `OwnerCount`.

## State and resume

Visit feed: see [README.md](README.md).

## Throttling

Default connector policy; one call per group.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file:

1. "that $select=id,displayName,userPrincipalName,accountEnabled is accepted on /groups/{id}/owners, a collection of directory objects (if it answers 400, remove the $select: the default properties of a user already hold the name and user principal name)."
2. "that /groups/{id}/owners answers for every kind of group of the tenant (Microsoft 365, security, mail-enabled security and distribution groups). The documentation lists the call for groups; a group that answers 404 is landed as State = NotFound, any other answer is an error."
3. "that the owners of a group synced from an on-premises directory are returned (or are empty): the report treats such a group's owner list as "managed on premises" and does not call a synced group without owners ownerless."

## Tests

`tests\Test-GroupCollectors.ps1`, `tests\GroupFixture.ps1`, `tests\Test-StoreProvider.ps1` (`K5`), `tests\Test-Setup.ps1`.
