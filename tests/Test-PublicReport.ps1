<#
.SYNOPSIS  The public licence report (powerbi\MGG-Licences.zip, a Power BI project with no data) holds nothing it must not hold: only project file kinds, no organisation's name, address, id, path or link.
.DESCRIPTION
Unpacks the zip to a temporary folder and fails when it holds: a file other than .pbip, .pbir, .pbism, .tmdl, .json, .gitignore or .platform; a folder named .pbi (the local cache of Power BI Desktop);
a drive path other than the placeholder C:\mgg\export\licences; a UNC path; a mail address or the text mailto:; a link to a host other than developer.microsoft.com (json-schemas) and www.w3.org;
a GUID; the text onmicrosoft or sharepoint.com; the words Sql or SourceKind in the model's parameters (the data source of the report is a folder of files, nothing else); the words contract, stable,
supported or guarantee in the texts of the pages (no promise about the files or the report).
Every rule is a function over text with a negative control: the same function is run over a planted text and must find it, and over the allowed text and must find nothing.
READS:  powerbi\MGG-Licences.zip. WRITES: a temporary folder under $env:TEMP, removed at the end. No network. Exit code = number of failed checks.
#>
[CmdletBinding()]
param([string]$ZipPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $ZipPath) { $ZipPath = Join-Path $root 'powerbi\MGG-Licences.zip' }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red } }

$allowedPlaceholder = 'C:\mgg\export\licences'
$allowedExt = @('.pbip', '.pbir', '.pbism', '.tmdl', '.json', '.gitignore', '.platform')

# ---------------------------------------------------------------- the rules: each takes the text (and the kind of file) and returns what it found
function Get-JsonUnescaped([string]$Text, [bool]$IsJson) { if ($IsJson) { $Text.Replace('\\', '\') } else { $Text } }      # a path in a JSON string has doubled backslashes
function Find-DrivePath([string]$Text, [bool]$IsJson = $false) {
    $t = Get-JsonUnescaped $Text $IsJson
    @([regex]::Matches($t, '(?<![A-Za-z0-9])[A-Za-z]:[\\/][^\s"''<>|]*') | ForEach-Object { $_.Value.TrimEnd('\', '/') } | Where-Object { $_ -cne $allowedPlaceholder })
}
function Find-Unc([string]$Text, [bool]$IsJson = $false) {
    $t = Get-JsonUnescaped $Text $IsJson
    @([regex]::Matches($t, '(?<![\\A-Za-z0-9:])\\\\[A-Za-z0-9_.$-]+\\[A-Za-z0-9_.$-]+') | ForEach-Object { $_.Value })
}
function Find-Mail([string]$Text) {
    @([regex]::Matches($Text, '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}') | ForEach-Object { $_.Value }) + @([regex]::Matches($Text, '(?i)mailto:') | ForEach-Object { $_.Value })
}
function Find-ForeignLink([string]$Text) {
    @([regex]::Matches($Text, '(?i)\b(?:https?|ftp)://([^/\s"''<>\\]+)([^\s"''<>\\]*)') | Where-Object {
            $h = $_.Groups[1].Value.ToLowerInvariant(); $p = $_.Groups[2].Value
            -not (($h -eq 'developer.microsoft.com' -and $p -match '^/json-schemas(/|$)') -or $h -eq 'www.w3.org')
        } | ForEach-Object { $_.Value })
}
function Find-Guid([string]$Text) { @([regex]::Matches($Text, '(?i)\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b') | ForEach-Object { $_.Value }) }
function Find-TenantText([string]$Text) { @([regex]::Matches($Text, '(?i)onmicrosoft|sharepoint\.com') | ForEach-Object { $_.Value }) }
function Find-DataSourceWord([string]$Text) { @([regex]::Matches($Text, '\b(?:Sql|SourceKind)\b') | ForEach-Object { $_.Value }) }
function Find-PromiseWord([string]$Text) { @([regex]::Matches($Text, '(?i)\b(?:contract|stable|supported|guarantee)\b') | ForEach-Object { $_.Value }) }
function Test-AllowedName([string]$RelPath) {
    $leaf = Split-Path -Leaf $RelPath
    if ($leaf -ceq '.gitignore') { return $true }
    $ext = [IO.Path]::GetExtension($leaf).ToLowerInvariant()
    ($allowedExt -contains $ext) -and $ext -ne '.gitignore'
}
function Test-PbiFolder([string]$RelPath) { @($RelPath -split '[\\/]' | Where-Object { $_ -ceq '.pbi' }).Count -gt 0 }

# ---------------------------------------------------------------- negative controls: planted text, built from pieces so that this file itself holds none of it
$d = 'D' + ':\'; $c = 'C' + ':\'
$at = '@'; $dom = 'example' + '.org'
Check 'N1 control: a drive path other than the placeholder is found, the placeholder is not' ((Find-DrivePath ("path = `"${d}data\export`"")).Count -eq 1 -and (Find-DrivePath ("path = `"${c}Users\someone`"")).Count -eq 1 -and (Find-DrivePath ("= `"$allowedPlaceholder`" meta")).Count -eq 0 -and (Find-DrivePath ('"C:\\mgg\\export\\licences"') $true).Count -eq 0 -and (Find-DrivePath ('"D:\\x"') $true).Count -eq 1)
Check 'N2 control: a UNC path is found (also inside a JSON string), a drive path with doubled backslashes is not one' ((Find-Unc ('\\' + 'fileserver\share\x')).Count -eq 1 -and (Find-Unc ('"\\\\fileserver\\share\\x"') $true).Count -eq 1 -and (Find-Unc ('"C:\\mgg\\export\\licences"') $true).Count -eq 0 -and (Find-Unc $allowedPlaceholder).Count -eq 0)
Check 'N3 control: a mail address and the text mailto: are found, a word with an at sign alone is not' ((Find-Mail ("someone${at}${dom}")).Count -eq 1 -and (Find-Mail ('mail' + 'to:someone')).Count -eq 1 -and (Find-Mail 'the @odata.type column').Count -eq 0)
Check 'N4 control: a link to another host is found; the schema host and the w3 host are not' ((Find-ForeignLink ('https://' + 'contoso.example/x')).Count -eq 1 -and (Find-ForeignLink ('https://' + 'developer.microsoft.com/other')).Count -eq 1 -and (Find-ForeignLink 'https://developer.microsoft.com/json-schemas/fabric/pbip/pbipProperties/1.0.0/schema.json').Count -eq 0 -and (Find-ForeignLink 'http://www.w3.org/2000/svg').Count -eq 0)
Check 'N5 control: a GUID is found, a 20-character object name is not' ((Find-Guid ('id ' + '12345678-1234-1234-1234-123456789abc')).Count -eq 1 -and (Find-Guid 'a1c0de00000000000001').Count -eq 0)
Check 'N6 control: onmicrosoft and sharepoint.com are found' ((Find-TenantText ('contoso.on' + 'microsoft.com')).Count -eq 1 -and (Find-TenantText ('contoso.share' + 'point.com')).Count -eq 1 -and (Find-TenantText 'Microsoft Power BI').Count -eq 0)
Check 'N7 control: Sql and SourceKind are found as words, not inside other words' ((Find-DataSourceWord ('Sql' + '.Database(x)')).Count -eq 1 -and (Find-DataSourceWord ('Source' + 'Kind = x')).Count -eq 1 -and (Find-DataSourceWord 'Table.SqlLike SourceKinds').Count -eq 0)
Check 'N8 control: the promise words are found as words in any letter case' ((Find-PromiseWord 'A stable shape').Count -eq 1 -and (Find-PromiseWord 'We Guarantee it').Count -eq 1 -and (Find-PromiseWord 'supported and contract').Count -eq 2 -and (Find-PromiseWord 'unstable contracts').Count -eq 0)
Check 'N9 control: a file kind that is not allowed, and a folder named .pbi, are found' (-not (Test-AllowedName 'x/data.xlsx') -and -not (Test-AllowedName 'x/cache.abf') -and (Test-AllowedName 'x/.gitignore') -and (Test-AllowedName 'x/a.tmdl') -and (Test-AllowedName 'x/.platform') -and (Test-PbiFolder 'x/.pbi/cache') -and -not (Test-PbiFolder 'x/pbi/cache'))

# ---------------------------------------------------------------- the zip
if (-not (Test-Path -LiteralPath $ZipPath -PathType Leaf)) { Check 'Z0 the zip exists' $false $ZipPath; Write-Host "Test-PublicReport: $script:pass passed, $script:fail failed"; exit $script:fail }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-pubreport-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $null = New-Item -ItemType Directory -Force -Path $tmp
    [IO.Compression.ZipFile]::ExtractToDirectory($ZipPath, $tmp)
    $base = (Resolve-Path -LiteralPath $tmp).ProviderPath.TrimEnd('\') + '\'
    $files = @(Get-ChildItem -LiteralPath $tmp -Recurse -File -Force)
    $dirs = @(Get-ChildItem -LiteralPath $tmp -Recurse -Directory -Force)
    $rel = { param($f) $f.FullName.Substring($base.Length) }
    Check 'Z1 the zip unpacks to a Power BI project: one .pbip at the top, a report folder and a semantic model folder' (@(Get-ChildItem -LiteralPath $tmp -File -Filter *.pbip).Count -eq 1 -and @(Get-ChildItem -LiteralPath $tmp -Directory -Filter '*.Report').Count -eq 1 -and @(Get-ChildItem -LiteralPath $tmp -Directory -Filter '*.SemanticModel').Count -eq 1) "$($files.Count) files"
    $badNames = @($files | Where-Object { -not (Test-AllowedName (& $rel $_)) } | ForEach-Object { & $rel $_ })
    Check 'Z2 no file of another kind than .pbip, .pbir, .pbism, .tmdl, .json, .gitignore or .platform (no data, no cache, no image, no script)' ($badNames.Count -eq 0) (($badNames | Select-Object -First 5) -join '; ')
    $pbi = @($dirs | Where-Object { $_.Name -ceq '.pbi' } | ForEach-Object { & $rel $_ })
    Check 'Z3 no folder named .pbi (the local cache and settings of Power BI Desktop)' ($pbi.Count -eq 0) ($pbi -join '; ')
    $hits = @{ drive = @(); unc = @(); mail = @(); link = @(); guid = @(); tenant = @(); word = @(); promise = @() }
    $pageFilter = '(?i)[\\/]definition[\\/]pages[\\/]'
    $paramFiles = 0
    foreach ($f in $files) {
        $r = & $rel $f; $isJson = ($f.Extension -ieq '.json')
        $text = [IO.File]::ReadAllText($f.FullName)
        foreach ($x in (Find-DrivePath $text $isJson)) { $hits.drive += "$r : $x" }
        foreach ($x in (Find-Unc $text $isJson)) { $hits.unc += "$r : $x" }
        foreach ($x in (Find-Mail $text)) { $hits.mail += "$r : $x" }
        foreach ($x in (Find-ForeignLink $text)) { $hits.link += "$r : $x" }
        foreach ($x in (Find-Guid $text)) { $hits.guid += "$r : $x" }
        foreach ($x in (Find-TenantText $text)) { $hits.tenant += "$r : $x" }
        if ($f.Name -ieq 'expressions.tmdl') { $paramFiles++; foreach ($x in (Find-DataSourceWord $text)) { $hits.word += "$r : $x" } }
        if ($isJson -and $r -match $pageFilter) { foreach ($x in (Find-PromiseWord $text)) { $hits.promise += "$r : $x" } }
    }
    Check 'Z4 no drive path but the placeholder C:\mgg\export\licences' ($hits.drive.Count -eq 0) (($hits.drive | Select-Object -First 5) -join '; ')
    Check 'Z4 the placeholder is there: the one parameter SourceFolder holds it' (@($files | Where-Object { $_.Name -ieq 'expressions.tmdl' -and ([IO.File]::ReadAllText($_.FullName)) -match 'SourceFolder\s*=\s*"C:\\mgg\\export\\licences"' }).Count -eq 1)
    Check 'Z5 no UNC path' ($hits.unc.Count -eq 0) (($hits.unc | Select-Object -First 5) -join '; ')
    Check 'Z6 no mail address and no mailto:' ($hits.mail.Count -eq 0) (($hits.mail | Select-Object -First 5) -join '; ')
    Check 'Z7 no link to a host other than developer.microsoft.com/json-schemas and www.w3.org' ($hits.link.Count -eq 0) (($hits.link | Select-Object -First 5) -join '; ')
    Check 'Z8 no GUID' ($hits.guid.Count -eq 0) (($hits.guid | Select-Object -First 5) -join '; ')
    Check 'Z9 no onmicrosoft and no sharepoint.com' ($hits.tenant.Count -eq 0) (($hits.tenant | Select-Object -First 5) -join '; ')
    Check 'Z10 the model has its parameters file (expressions.tmdl) and the words Sql and SourceKind are not in it' ($paramFiles -eq 1 -and $hits.word.Count -eq 0) "files=$paramFiles $($hits.word -join '; ')"
    Check 'Z11 no contract, stable, supported or guarantee in the texts of the pages' ($hits.promise.Count -eq 0) (($hits.promise | Select-Object -First 5) -join '; ')
    $pageFiles = @($files | Where-Object { $_.Extension -ieq '.json' -and (& $rel $_) -match $pageFilter })
    Check 'Z12 the rules saw the pages: the zip holds page and visual definitions to scan' ($pageFiles.Count -ge 10) "$($pageFiles.Count)"
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "Test-PublicReport: $script:pass passed, $script:fail failed"
exit $script:fail
