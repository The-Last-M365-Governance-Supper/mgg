<#mgg
name: spo-site-preservation-hold
shape: visit
completeness: loop
connector: spo
cadenceMinutes: 10080
tables: Spo_SitePreservationHold, Spo_SitePreservationHoldVisit
indexes: Spo_SitePreservationHold(SiteId), Spo_SitePreservationHold(SiteUrl), Spo_SitePreservationHoldVisit(SiteId)
keys: from Spo_Site_Current select WebUrl where IsPersonalSite = 0
maxAttempts: 3
permissions: SharePoint Sites.FullControl.All (application)
purpose: How much content a retention hold keeps in each site's Preservation Hold library (file type and size only, no names).
source: SharePoint REST GET /_api/web/lists/getbytitle('Preservation Hold Library') and its items, per site
description: The items of the Preservation Hold library of each site collection, one row per item: id, file extension only (never a file name, a path or a person), sizes, version string, dates, retention label. Item key = site URL.
#>
param($Item, $Context)

# Privacy: this collector reads the file extension, sizes, dates and the retention label name of each held item. It does not request, and
# never lands, a file name, a path, a URL of an item or the name of the person who created or changed it.
# Settings (config\mgg.json, collectors.spo-site-preservation-hold): maxItemsPerSite (default 100000) and maxMinutesPerSite (default 30). A site
# that reaches either is landed as far as it was read and marked Truncated = 1 in the visit row: its numbers are a lower bound.
$siteUrl = ([string]$Item.key).Trim().TrimEnd('/')
if ($siteUrl -notmatch '^https://[a-z0-9-]+\.sharepoint\.com(/|$)') {
    Stop-MggItem -Fail "Item key is not a SharePoint Online site URL: $siteUrl"
}
$guid = '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
$maxItems = 100000; $maxMinutes = 30
if ($Context -and $Context.settings) {
    $v = 0; if ([int]::TryParse([string]$Context.settings['maxItemsPerSite'], [ref]$v) -and $v -gt 0) { $maxItems = $v }
    $v = 0; if ([int]::TryParse([string]$Context.settings['maxMinutesPerSite'], [ref]$v) -and $v -gt 0) { $maxMinutes = $v }
}
$pageSize = 5000          # the list view threshold: a page at or below it, filtered on the indexed Id column only

function ConvertTo-Ext([object]$Value) {
    # the extension only: lower case letters and digits, at most 12 characters. Anything else is not an extension.
    $t = ([string]$Value).Trim().TrimStart('.').ToLowerInvariant()
    if ($t -match '^[a-z0-9]{1,12}$') { $t } else { $null }
}
function ConvertTo-Text([object]$Value) {
    # empty or missing = NULL, never an empty text
    if ($null -eq $Value) { return $null }
    $t = ([string]$Value).Trim()
    if ($t -eq '') { $null } else { $t }
}
function ConvertTo-Long([object]$Value) {
    # SharePoint answers sizes as text or as a number depending on the field; empty or unreadable = NULL, never 0
    if ($null -eq $Value) { return $null }
    $d = 0L; if ([long]::TryParse(([string]$Value).Trim(), [Globalization.NumberStyles]::Integer, [cultureinfo]::InvariantCulture, [ref]$d)) { return $d }
    $null
}
function ConvertTo-IsoUtc([object]$Value) {
    if ($null -eq $Value -or "$Value" -eq '') { return $null }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [cultureinfo]::InvariantCulture) }
    $d = [datetime]::MinValue
    if ([datetime]::TryParse([string]$Value, [cultureinfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$d)) {
        return $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [cultureinfo]::InvariantCulture)
    }
    $null
}

# 1. the site: a deleted or locked site is an answer, not a failure
$s = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/site?$select=Id,GroupId' -AllowStatus 404, 423
if ($s.Status -in 404, 423) {
    Write-MggRow -Table Spo_SitePreservationHoldVisit -Row ([ordered]@{
        SiteId = $null; SiteUrl = $siteUrl; State = $(if ($s.Status -eq 404) { 'Deleted' } else { 'Locked' }); GroupId = $null
        ItemsRead = 0; Pages = 0; Truncated = 0; TruncatedReason = $null; LibraryItemCount = $null; FieldsUsed = $null; FoldersSkipped = 0; HeldBytes = 0; SizeBytes = 0 })
    return
}
if (-not $s.Body -or -not $s.Body['Id']) { throw "No site id in the answer of /_api/site for $siteUrl" }
$siteId  = "$($s.Body['Id'])".ToLowerInvariant()
$groupId = "$($s.Body['GroupId'])".ToLowerInvariant()
$g = [guid]::Empty
if (-not [guid]::TryParse($groupId, [ref]$g) -or $g -eq [guid]::Empty) { $groupId = $null }

# 2. the library. It exists only where retention or a hold has put something in it: a site without it is a normal answer.
# VERIFY ON TENANT: the library is hidden and its internal URL name is PreservationHoldLibrary (documented in guides, not in a Microsoft reference);
#   it sits in the root web of the site collection; GetList('<server-relative-url>/PreservationHoldLibrary') answers for a hidden list.
# VERIFY ON TENANT: a site without the library answers 404 (not 500). A 500 would be an Error with attempts and then parked.
$rel = ([uri]$siteUrl).AbsolutePath.TrimEnd('/')
$listUri = '/_api/web/GetList(''' + ($rel + '/PreservationHoldLibrary').Replace("'", "''") + ''')?$select=Id,ItemCount,Hidden'
$l = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri $listUri -AllowStatus 404
if ($l.Status -eq 404) {
    # VERIFY ON TENANT: the display title of the library in the language of the site; the English title is tried as a second way in.
    $l = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/web/lists/getbytitle(''Preservation Hold Library'')?$select=Id,ItemCount,Hidden' -AllowStatus 404
}
if ($l.Status -eq 404 -or -not $l.Body -or -not $l.Body['Id']) {
    Write-MggRow -Table Spo_SitePreservationHoldVisit -Row ([ordered]@{
        SiteId = $siteId; SiteUrl = $siteUrl; State = 'NoLibrary'; GroupId = $groupId
        ItemsRead = 0; Pages = 0; Truncated = 0; TruncatedReason = $null; LibraryItemCount = 0; FieldsUsed = $null; FoldersSkipped = 0; HeldBytes = 0; SizeBytes = 0 })
    return
}
$listId = "$($l.Body['Id'])".ToLowerInvariant()
if ($listId -notmatch $guid) { throw "No list id in the answer for the Preservation Hold library of $siteUrl" }
$libCount = ConvertTo-Long $l.Body['ItemCount']
$listBase = "/_api/web/lists(guid'$listId')"

# 3. which optional fields the library has. A $select that names a field the list lacks fails the whole call, so the optional ones are
# asked for only when this call has seen them. FieldsUsed in the visit row says which were present (a few short words, not the field list).
$f = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri ($listBase + '/fields?$select=InternalName')
$have = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($x in @($f.Body['value'])) { if ($x -and $x['InternalName']) { $null = $have.Add([string]$x['InternalName']) } }
$select = [System.Collections.Generic.List[string]]::new()
foreach ($c in 'Id', 'FSObjType', 'Created', 'Modified') { $select.Add($c) }
# VERIFY ON TENANT: File_x0020_Type (extension), SMTotalSize (size of the file with its versions and metadata), SMTotalFileStreamSize,
#   OData__UIVersionString (the version label of the current version, '3.0'), OData__ComplianceTag (retention label name) and
#   OData__ComplianceTagWrittenTime (when the label was written). Each is asked for only when the field list above has it.
$optional = [ordered]@{ ext = 'File_x0020_Type'; total = 'SMTotalSize'; stream = 'SMTotalFileStreamSize'; ver = 'OData__UIVersionString'
                        label = 'OData__ComplianceTag'; labeled = 'OData__ComplianceTagWrittenTime' }
$use = @{}
foreach ($k in $optional.Keys) { if ($have.Contains($optional[$k])) { $use[$k] = $optional[$k]; $select.Add($optional[$k]) } }
# VERIFY ON TENANT: $expand=File with File/Length, File/TimeCreated and File/TimeLastModified (the size of the current version in bytes and
#   the dates of the file object in the library: the best candidate for "when it entered the library"; item Created/Modified may instead
#   carry the dates of the original file). Which pair means what must be read on the first real rows.
$select.Add('File/Length'); $select.Add('File/TimeCreated'); $select.Add('File/TimeLastModified')
$query = '$select=' + ($select -join ',') + '&$expand=File&$orderby=Id&$top=' + $pageSize

# 4. the items, in Id order. Each page asks for Id greater than the last Id seen: Id is indexed, so the list view threshold is not hit
# however large the library is, and no skip token has to survive between pages.
$rows = [System.Collections.Generic.List[object]]::new()
$lastId = 0L; $pages = 0; $folders = 0; $truncated = 0; $reason = $null
$started = [datetime]::UtcNow
while ($true) {
    $uri = $listBase + '/items?' + $query + '&$filter=' + [uri]::EscapeDataString("Id gt $lastId")
    $r = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri $uri
    $pages++
    $vals = @($r.Body['value'])
    if ($vals.Count -eq 0 -or -not $vals[0]) { break }
    foreach ($it in $vals) {
        if (-not $it) { continue }
        $id = ConvertTo-Long $it['Id']
        if ($null -eq $id) { continue }
        if ($id -gt $lastId) { $lastId = $id }
        if ([int](ConvertTo-Long $it['FSObjType']) -eq 1) { $folders++; continue }        # a folder holds nothing itself
        $file = $it['File']
        $ver  = if ($use.ContainsKey('ver')) { ConvertTo-Text $it[$use.ver] } else { $null }
        $major = $null; if ($ver -match '^\s*(\d+)\.') { $major = [int]$Matches[1] }
        $rows.Add([ordered]@{
            SiteId = $siteId; SiteUrl = $siteUrl; ItemId = $id
            Extension = $(if ($use.ContainsKey('ext')) { ConvertTo-Ext $it[$use.ext] } else { $null })
            SizeBytes = $(if ($file -is [System.Collections.IDictionary]) { ConvertTo-Long $file['Length'] } else { $null })
            TotalSizeBytes = $(if ($use.ContainsKey('total')) { ConvertTo-Long $it[$use.total] } else { $null })
            TotalFileStreamSizeBytes = $(if ($use.ContainsKey('stream')) { ConvertTo-Long $it[$use.stream] } else { $null })
            VersionString = $ver; VersionCount = $major
            Created = (ConvertTo-IsoUtc $it['Created']); Modified = (ConvertTo-IsoUtc $it['Modified'])
            EnteredUtc = $(if ($file -is [System.Collections.IDictionary]) { ConvertTo-IsoUtc $file['TimeCreated'] } else { $null })
            FileModifiedUtc = $(if ($file -is [System.Collections.IDictionary]) { ConvertTo-IsoUtc $file['TimeLastModified'] } else { $null })
            RetentionLabel = $(if ($use.ContainsKey('label')) { ConvertTo-Text $it[$use.label] } else { $null })
            LabelAppliedUtc = $(if ($use.ContainsKey('labeled')) { ConvertTo-IsoUtc $it[$use.labeled] } else { $null })
        })
    }
    if ($vals.Count -lt $pageSize) { break }
    if ($rows.Count -ge $maxItems) { $truncated = 1; $reason = "maxItemsPerSite $maxItems"; break }
    if (([datetime]::UtcNow - $started).TotalMinutes -ge $maxMinutes) { $truncated = 1; $reason = "maxMinutesPerSite $maxMinutes"; break }
}
# HeldBytes of the visit = the sum over the items of the largest of total size, stream size and current size (a missing one counts as 0): the same
# rule as Retention_ItemBase in reports\retention\views.sql, so that the cheap site totals and the item views agree.
$heldSum = 0L; $sizeSum = 0L
foreach ($row in $rows) {
    $heldSum += [math]::Max([long]$row.SizeBytes, [math]::Max([long]$row.TotalSizeBytes, [long]$row.TotalFileStreamSizeBytes))
    $sizeSum += [long]$row.SizeBytes
    Write-MggRow -Table Spo_SitePreservationHold -Row $row
}
Write-MggRow -Table Spo_SitePreservationHoldVisit -Row ([ordered]@{
    SiteId = $siteId; SiteUrl = $siteUrl; State = 'Active'; GroupId = $groupId
    ItemsRead = $rows.Count; Pages = $pages; FoldersSkipped = $folders; Truncated = $truncated; TruncatedReason = $reason
    LibraryItemCount = $libCount; FieldsUsed = (@($use.Keys | Sort-Object) -join ','); HeldBytes = $heldSum; SizeBytes = $sizeSum })
