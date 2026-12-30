<#mgg
name: powerbi-workspaces
shape: sweep
completeness: list
connector: powerbi
cadenceMinutes: 1440
tables: PowerBi_Workspace
permissions: Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting)
purpose: Which Power BI workspaces exist in the tenant.
source: Power BI admin REST API GET /admin/groups
description: Every Power BI workspace of the tenant from the admin API, all fields the API returns.
#>
param($Item, $Context)

# /admin/groups has no next link: it is paged by $top / $skip (Invoke-MggPaged -OffsetPaging). Each page is one call, so rows still reach the store page by page.
# The END is an EMPTY page, not a short one: a server-side page cap (a page smaller than $top that is not the last) would have ended a "stop at the first short page" loop after page 1
# and stored a fraction of the workspaces as a complete load. The next $skip is the number of rows that came, not $top. A page that repeats the one before it is an error.
# The API gives no total that could be trusted for the end ("@odata.count" is the size of the page; VERIFY ON TENANT whether it is the total, if it is the count could replace the
# extra last call), so the cost is one more call.
# no-select: the admin API has no $select; $top and $skip are all it takes. Every field it returns is a column; the key field Id is checked on every row (-Require).
# VERIFY ON TENANT: $top = 5000 is the documented maximum; the admin API allows few calls per hour, which a tenant
#   with very many workspaces can reach (the HTTP layer then reports Throttled and the load fails until the next run).
$idPattern = '^[A-Za-z][A-Za-z0-9_]{0,60}$'

$null = Invoke-MggPaged -Connector powerbi -Uri '/admin/groups' -OffsetPaging 5000 -OnPage {
    param($values)
    foreach ($w in $values) {
        if ($w -isnot [System.Collections.IDictionary]) { continue }
        $row = [ordered]@{}
        foreach ($e in $w.GetEnumerator()) {                                   # no $select: every returned field is a column
            $name = [string]$e.Key
            if ($name -notmatch $idPattern) { continue }                       # '@odata.*' annotations
            $col = $name.Substring(0, 1).ToUpperInvariant() + $name.Substring(1)
            if ($row.Contains($col)) { Set-MggRowField $row $col $e.Value } else { $row[$col] = $e.Value }
        }
        Write-MggRow -Table PowerBi_Workspace -Require Id -Row $row
    }
}
