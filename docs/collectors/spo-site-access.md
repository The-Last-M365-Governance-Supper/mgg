# `spo-site-access`

Reads who holds a role on the root web of each site collection: the role assignments (one row per principal and role) and the members of each SharePoint site group that holds a role.

| | |
|---|---|
| Shape | visit, weekly (`cadenceMinutes: 10080`), `maxAttempts: 3` |
| Connector | `spo` (SharePoint REST) |
| File | [collectors\spo-site-access.ps1](../../collectors/spo-site-access.ps1) |
| Item key | site URL, from `keys: from Spo_Site_Current select WebUrl where IsPersonalSite = 0` |
| Tables | `Spo_SiteRoleAssignment`, `Spo_SiteGroupMember`, `Spo_SiteAccessVisit` |
| Declared indexes | `SiteId`, `SiteUrl` and `LoginName` on the first two tables; `SiteId` and `SiteUrl` on `Spo_SiteAccessVisit` |

## Endpoints

On the site's own host (GET only):

1. `GET /_api/site?$select=Id,GroupId`, `-AllowStatus 404, 423` (deleted or locked site: an answer).
2. `GET /_api/web/roleassignments?$expand=Member,RoleDefinitionBindings&$select=PrincipalId,Member/Id,Member/LoginName,Member/Title,Member/Email,Member/PrincipalType,Member/IsHiddenInUI,RoleDefinitionBindings/Id,RoleDefinitionBindings/Name,RoleDefinitionBindings/RoleTypeKind,RoleDefinitionBindings/Hidden,RoleDefinitionBindings/BasePermissions&$top=500`.
3. For each SharePoint group (`PrincipalType` 8) among them, once: `GET /_api/web/sitegroups/getbyid(<id>)/users?$select=Id,LoginName,Title,Email,PrincipalType,UserPrincipalName,IsHiddenInUI&$top=500`.

Not read, "on purpose": unique permissions below the root web (subsites, lists, folders, files) and sharing links, which "need a deep scan of every item"; Entra group membership is not expanded (a group claim is landed as the one principal it is).

## Permission

`SharePoint Sites.FullControl.All (application)`, certificate sign-in. Broader than the use ([security-assessment.md](../security-assessment.md) section 9, item 1).

## Paging and batching

The file follows `odata.nextLink` itself (`Read-Pages`) because "the cap must be able to stop it"; a repeated next link is an error. Page size 500. Two limits per site, as settings `collectors.spo-site-access.maxRowsPerSite` (default 20000: role rows plus group member rows) and `maxMinutesPerSite` (default 10). A site that reaches either is landed as far as it was read and marked `Truncated = 1`; "what is missing is the tail of the member lists, not the assignments (they are read first)".

## What it writes

- `Spo_SiteRoleAssignment`: `SiteId`, `SiteUrl`, `PrincipalId`, `PrincipalType`, `LoginName`, `Title`, `Email`, `IsHiddenInUI`, `RoleId`, `RoleName`, `RoleTypeKind`, `RoleHidden`, `BasePermissionsLow`, `BasePermissionsHigh`.
- `Spo_SiteGroupMember`: `SiteId`, `SiteUrl`, `GroupId`, `GroupTitle`, `MemberId`, `LoginName`, `PrincipalType`, `Title`, `Email`, `UserPrincipalName`, `IsHiddenInUI`.
- `Spo_SiteAccessVisit`: `SiteId`, `SiteUrl`, `State` (`Active`, `Deleted`, `Locked`), `GroupId`, `Assignments`, `RoleRows`, `SiteGroups`, `GroupsNotRead`, `MemberRows`, `Pages`, `Truncated`, `TruncatedReason`.

## State and resume

Visit feed: see [README.md](README.md). All rows of a site are collected in memory and written together at the end, so a site has all its rows or none. A group whose member list answers 404 is counted in `GroupsNotRead`.

## Throttling

Default connector policy for `spo`. The number of calls per site depends on the number of site groups and the pages of each; the two caps bound the work of one item.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file:

1. "VERIFY ON TENANT: that $expand=Member,RoleDefinitionBindings with a $select of Member/... and RoleDefinitionBindings/... answers one entry per principal with Member (Id, LoginName, Title, Email, PrincipalType) and RoleDefinitionBindings (Id, Name, RoleTypeKind, Hidden, BasePermissions {Low, High} as text) in odata=nometadata JSON; that $top=500 and a next link (odata.nextLink) are honoured for this collection; that /sitegroups/getbyid(<id>)/users pages the same way."
2. "VERIFY ON TENANT: the login names of the two "everyone" principals: Everyone = c:0(.s|true , Everyone except external users = c:0-.f|rolemanager|spo-grid-all-users/<tenant id>. The collector lands the login name as it comes; the report (reports\sites\views.sql, Site_Access) recognises them."
3. "VERIFY ON TENANT: that SharePoint answers PrincipalType 8 for a SharePoint group, 1 for a user, 4 for a security group (the collector only uses 8 to know which principals to expand)."

## Tests

`tests\Test-SiteAccessCollector.ps1` (offline, faked SharePoint; check `Z4`: the tables are written by this collector only), `tests\SiteFixture.ps1`, `tests\Test-SiteReport.ps1`, `tests\Test-StoreProvider.ps1` (`K5`).
