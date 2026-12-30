<#
.SYNOPSIS  Tests of src\lib\Mgg.Materialize.psm1. Plain pwsh, no Pester.
Part 1 (always): Get-MggPivotSql, which is pure text generation.
Part 2 (needs the SQLite driver in lib\sqlite, else one SKIPPED line): Import-MggSetup and Update-MggPivotView on a temporary database under $env:TEMP.
Exit code = number of failed checks.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force

$script:pass = 0
$script:fail = 0
function Check {
    param([string]$Name, $Ok, [string]$Detail)
    if ($Ok) { $script:pass++; Write-Host "PASS $Name" } else { $script:fail++; Write-Host "FAIL $Name $Detail" }
}
function CheckEq {
    param([string]$Name, $Actual, $Expected)
    Check $Name (($null -ne $Actual) -and ("$Actual" -ceq "$Expected")) "expected [$Expected] got [$Actual]"
}
function CheckThrows {
    param([string]$Name, [scriptblock]$Script, [string]$Like = '*')
    try { $null = & $Script; Check $Name $false 'no error was raised' }
    catch { Check $Name ("$($_.Exception.Message)" -like $Like) "error was: $($_.Exception.Message)" }
}
function Section {
    param([string]$Name, [scriptblock]$Script)
    try { & $Script } catch { Check "$Name (section aborted)" $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" }
}
function Pivot {
    param($Setup, [string]$View = 'Bag_Wide', [string]$Source = 'Bag_Current', [string[]]$Keys = @('SiteId', 'SiteUrl'), [string]$Name = 'PropertyKey', [string]$Value = 'PropertyValue')
    Get-MggPivotSql -ViewName $View -SourceTable $Source -KeyColumns $Keys -NameColumn $Name -ValueColumn $Value -Setup $Setup
}
function Row { param([string]$Key, [string]$Out) [pscustomobject]@{ PropertyKey = $Key; OutputName = $Out } }

# ================================================================ part 1: Get-MggPivotSql (pure)
Section 'pivot text' {
    $sql = Pivot @((Row 'GroupId' 'GroupId'), (Row 'dlc_sitehaspolicy' 'Dlc_SiteHasPolicy'))
    $expected = @(
        'DROP VIEW IF EXISTS "Bag_Wide";'
        'CREATE VIEW "Bag_Wide" AS'
        'SELECT'
        '    "SiteId", "SiteUrl",'
        '    MAX(CASE WHEN "PropertyKey" = ''GroupId'' COLLATE NOCASE THEN "PropertyValue" END) AS "GroupId",'
        '    MAX(CASE WHEN "PropertyKey" = ''dlc_sitehaspolicy'' COLLATE NOCASE THEN "PropertyValue" END) AS "Dlc_SiteHasPolicy"'
        'FROM "Bag_Current"'
        'GROUP BY "SiteId", "SiteUrl";'
    ) -join "`n"
    Check 'pivot: returns one string' ($sql -is [string]) "$($sql.GetType().FullName)"
    CheckEq 'pivot: generated text for a small setup' $sql $expected
    Check 'pivot: starts with DROP VIEW IF EXISTS, then CREATE VIEW' ($sql -match '^DROP VIEW IF EXISTS "Bag_Wide";\s+CREATE VIEW "Bag_Wide" AS') $sql
    CheckEq 'pivot: the match is case-insensitive (COLLATE NOCASE on every column)' ([regex]::Matches($sql, "= '[^']+' COLLATE NOCASE THEN").Count) 2
    CheckEq 'pivot: one column per setup row' ([regex]::Matches($sql, 'MAX\(CASE WHEN').Count) 2
    CheckEq 'pivot: setup rows may be hashtables' (Pivot @(@{ PropertyKey = 'GroupId'; OutputName = 'GroupId' }, @{ PropertyKey = 'dlc_sitehaspolicy'; OutputName = 'Dlc_SiteHasPolicy' })) $expected

    $one = Pivot @((Row 'NoCrawl' 'NoCrawl')) -View 'V1' -Source 'T1' -Keys 'Id' -Name 'K' -Value 'V'
    CheckEq 'pivot: one key column, other names' $one ("DROP VIEW IF EXISTS `"V1`";`nCREATE VIEW `"V1`" AS`nSELECT`n    `"Id`",`n    MAX(CASE WHEN `"K`" = 'NoCrawl' COLLATE NOCASE THEN `"V`" END) AS `"NoCrawl`"`nFROM `"T1`"`nGROUP BY `"Id`";")
}

Section 'pivot empty setup' {
    $expected = "DROP VIEW IF EXISTS `"Bag_Wide`";`nCREATE VIEW `"Bag_Wide`" AS`nSELECT`n    `"SiteId`", `"SiteUrl`"`nFROM `"Bag_Current`"`nGROUP BY `"SiteId`", `"SiteUrl`";"
    CheckEq 'pivot: empty setup gives the key columns only' (Pivot @()) $expected
    CheckEq 'pivot: $null setup is the same' (Pivot $null) $expected
    CheckEq 'pivot: no -Setup at all is the same' (Get-MggPivotSql -ViewName 'Bag_Wide' -SourceTable 'Bag_Current' -KeyColumns 'SiteId', 'SiteUrl' -NameColumn 'PropertyKey' -ValueColumn 'PropertyValue') $expected
    Check 'pivot: empty setup has no MAX column' ((Pivot @()) -notmatch 'MAX\(') ''
}

Section 'pivot key literal' {
    $sql = Pivot @((Row "it's" 'Its'))
    Check 'pivot: a single quote in a key is doubled' ($sql.Contains("`"PropertyKey`" = 'it''s' COLLATE NOCASE")) $sql
    $evil = "x' THEN 1 END) AS a FROM Feed; DROP TABLE Feed; --"
    $sql = Pivot @((Row $evil 'Evil'))
    Check 'pivot: a key that tries to end the literal stays inside it' ($sql.Contains("= 'x'' THEN 1 END) AS a FROM Feed; DROP TABLE Feed; --' COLLATE NOCASE THEN `"PropertyValue`" END) AS `"Evil`"")) $sql
    # outside the literals there must be no statement but the two generated ones: remove every '...' literal ('' inside allowed) and count ;
    $stripped = [regex]::Replace($sql, "'(?:[^']|'')*'", "''")
    CheckEq 'pivot: outside the string literals there are exactly two statements' ([regex]::Matches($stripped, ';').Count) 2
    Check 'pivot: outside the string literals nothing of the key is left' ($stripped -notmatch 'DROP TABLE') $stripped
    $sql = Pivot @((Row 'key with "double" quotes; and -- dashes' 'Odd'))
    Check 'pivot: other punctuation in a key is kept as data' ($sql.Contains("= 'key with `"double`" quotes; and -- dashes' COLLATE NOCASE")) $sql
    $sql = Pivot @((Row 'vti_x005f_key' 'Vti'), (Row 'Ünïcödé' 'Uni'))
    Check 'pivot: non-ASCII keys are kept' ($sql.Contains("= 'Ünïcödé' COLLATE NOCASE")) $sql
    CheckThrows 'pivot: an empty PropertyKey is refused' { Pivot @((Row '' 'Empty')) } '*no PropertyKey*'
    CheckThrows 'pivot: a NUL character in a key is refused' { Pivot @((Row "a$([char]0)b" 'Nul')) } '*NUL*'
}

Section 'pivot identifiers' {
    foreach ($bad in 'Bad Name', 'a"b', '1x', 'x;y', "x'y", 'a-b', 'a.b', '_x', ('n' * 62), 'Näme') {
        CheckThrows "pivot: OutputName [$bad] refused" { Pivot @((Row 'k' $bad)) } '*Invalid OutputName*'
    }
    CheckThrows 'pivot: empty OutputName refused' { Pivot @((Row 'k' '')) } '*Invalid OutputName*'
    Check 'pivot: an OutputName of 61 characters is accepted' ((Pivot @((Row 'k' ('n' * 61)))).Contains('AS "' + ('n' * 61) + '"')) ''
    Check 'pivot: an OutputName that is a SQL keyword is accepted, quoted' ((Pivot @((Row 'k' 'Group'))).Contains('AS "Group"')) ''
    CheckThrows 'pivot: bad view name refused' { Pivot @() -View 'V"; DROP TABLE Feed; --' } '*Invalid view name*'
    CheckThrows 'pivot: bad source table refused' { Pivot @() -Source 'T 1' } '*Invalid source table*'
    CheckThrows 'pivot: bad key column refused' { Pivot @() -Keys 'SiteId', 'Site Url' } '*Invalid key column*'
    CheckThrows 'pivot: bad name column refused' { Pivot @() -Name 'Property"Key' } '*Invalid name column*'
    CheckThrows 'pivot: bad value column refused' { Pivot @() -Value 'Value)' } '*Invalid value column*'
    CheckThrows 'pivot: a view named like its source refused' { Pivot @() -View 'bag_current' } '*name of its source*'
    CheckThrows 'pivot: a key column listed twice refused' { Pivot @() -Keys 'SiteId', 'siteid' } '*twice*'
}

Section 'pivot duplicates' {
    CheckThrows 'pivot: duplicate OutputName refused' { Pivot @((Row 'a' 'Same'), (Row 'b' 'Same')) } '*Duplicate OutputName*'
    CheckThrows 'pivot: duplicate OutputName in another case refused' { Pivot @((Row 'a' 'Same'), (Row 'b' 'SAME')) } '*Duplicate OutputName*'
    CheckThrows 'pivot: an OutputName equal to a key column refused' { Pivot @((Row 'a' 'SiteUrl')) } '*Duplicate OutputName*'
    Check 'pivot: two keys for two names are fine (control)' ((Pivot @((Row 'a' 'One'), (Row 'b' 'Two'))) -match 'AS "Two"') ''
}

Section 'standard setup file' {
    $csv = Join-Path $root 'setups\propertybag.standard.csv'
    $rows = @(Import-Csv -LiteralPath $csv)
    CheckEq 'standard csv: header' ((Get-Content -LiteralPath $csv -TotalCount 1)) 'SetupName,Source,PropertyKey,OutputName'
    CheckEq 'standard csv: 29 keys' $rows.Count 29
    Check 'standard csv: every row is standard / spo-propertybag' (-not ($rows | Where-Object { $_.SetupName -cne 'standard' -or $_.Source -cne 'spo-propertybag' })) ''
    $sql = Get-MggPivotSql -ViewName 'Spo_SitePropertyBag_Wide' -SourceTable 'Spo_SitePropertyBag_Current' -KeyColumns 'SiteId', 'SiteUrl' -NameColumn 'PropertyKey' -ValueColumn 'PropertyValue' -Setup $rows
    CheckEq 'standard csv: makes a valid pivot with 29 columns' ([regex]::Matches($sql, 'MAX\(CASE WHEN').Count) 29
    $bytes = [IO.File]::ReadAllBytes($csv)
    Check 'standard csv: UTF-8 without BOM' (-not ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB)) ''
}

# ================================================================ part 2: with the store
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
$driverLoaded = [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type])
if (-not $driverLoaded -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: Import-MggSetup and Update-MggPivotView checks, SQLite driver not found (run tools\Restore-Dependencies.ps1)'
}
else {
    Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force
    $work = Join-Path $env:TEMP ('mgg-test-materialize-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $work
    $script:S = $null
    function Q { param([string]$Sql, $P) Invoke-MggQuery -Store $script:S -Sql $Sql -Parameters $P }
    function Q1 { param([string]$Sql, $P) $r = @(Q $Sql $P); if ($r.Count) { @($r[0].psobject.Properties)[0].Value } }
    $pivot = @{ ViewName = 'Bag_Wide'; SourceTable = 'Bag_Current'; KeyColumns = @('SiteId', 'SiteUrl'); NameColumn = 'PropertyKey'; ValueColumn = 'PropertyValue'; SetupSource = 'spo-propertybag' }
    try {
        Section 'setup import' {
            $script:S = Open-MggStore -Path (Join-Path $work 'm.db') -DriverPath $DriverPath
            $n = Import-MggSetup -Store $script:S -Path (Join-Path $root 'setups\propertybag.standard.csv')
            CheckEq 'import: returns the rows imported' $n 29
            CheckEq 'import: rows are in PropertySetup, enabled' (Q1 'SELECT COUNT(*) FROM PropertySetup WHERE Source = ''spo-propertybag'' AND SetupName = ''standard'' AND Enabled = 1') '29'
            CheckEq 'import: key and output name' (Q1 'SELECT OutputName FROM PropertySetup WHERE PropertyKey = ''dlc_sitehaspolicy''') 'Dlc_SiteHasPolicy'
            $null = Invoke-MggNonQuery -Store $script:S -Sql 'UPDATE PropertySetup SET Enabled = 0 WHERE PropertyKey = ''NoCrawl'''
            $null = Import-MggSetup -Store $script:S -Path (Join-Path $root 'setups\propertybag.standard.csv')
            CheckEq 'import: again is an upsert, no new rows' (Q1 'SELECT COUNT(*) FROM PropertySetup') '29'
            CheckEq 'import: again keeps Enabled = 0' (Q1 'SELECT Enabled FROM PropertySetup WHERE PropertyKey = ''NoCrawl''') '0'

            $own = Join-Path $work 'own.csv'
            [IO.File]::WriteAllText($own, "SetupName,Source,PropertyKey,OutputName`ncontoso,spo-propertybag,groupid,M365GroupId`ncontoso,spo-propertybag,contoso_costcenter,CostCenter`ncontoso,other-source,GroupId,OtherGroupId`n,,,`n")
            CheckEq 'import: a deployment file' (Import-MggSetup -Store $script:S -Path $own) 3
            $r = @(Q 'SELECT SetupName, PropertyKey, OutputName FROM PropertySetup WHERE Source = ''spo-propertybag'' AND PropertyKey = ''GroupId''')
            Check 'import: the same key in another case replaces the row (upsert on Source, PropertyKey)' ($r.Count -eq 1 -and $r[0].SetupName -ceq 'contoso' -and $r[0].OutputName -ceq 'M365GroupId') ($r | ConvertTo-Json -Compress)
            CheckEq 'import: the same key under another Source is its own row' (Q1 'SELECT OutputName FROM PropertySetup WHERE Source = ''other-source''') 'OtherGroupId'
            CheckEq 'import: total rows' (Q1 'SELECT COUNT(*) FROM PropertySetup') '31'

            $bad = Join-Path $work 'bad.csv'
            [IO.File]::WriteAllText($bad, "SetupName,Source,PropertyKey,OutputName`ncontoso,spo-propertybag,ok_key,OkName`ncontoso,spo-propertybag,some_key,Bad Name`n")
            CheckThrows 'import: an OutputName that is not an identifier is refused' { Import-MggSetup -Store $script:S -Path $bad } '*OutputName*'
            CheckEq 'import: a refused file imports nothing' (Q1 'SELECT COUNT(*) FROM PropertySetup WHERE PropertyKey = ''ok_key''') '0'
            [IO.File]::WriteAllText($bad, "SetupName,Source,Key,OutputName`ncontoso,spo-propertybag,k,N`n")
            CheckThrows 'import: a file without the PropertyKey column is refused' { Import-MggSetup -Store $script:S -Path $bad } '*PropertyKey*'
            CheckThrows 'import: a missing file is refused' { Import-MggSetup -Store $script:S -Path (Join-Path $work 'none.csv') } '*not found*'
        }

        Section 'pivot view' {
            $made = Update-MggPivotView -Store $script:S @pivot
            Check 'pivot view: quiet when the source does not exist yet' ($made -eq $false -and @(Q 'SELECT name FROM sqlite_master WHERE name = ''Bag_Wide''').Count -eq 0) "returned $made"

            Register-MggFeed -Store $script:S -Name 'bag' -Shape visit -Connector spo -CadenceMinutes 60 -Tables 'Bag' -KeysSql 'SELECT 1 AS ItemKey'
            $null = Sync-MggVisitItems -Store $script:S -Feed 'bag' -Keys 'https://contoso.sharepoint.com/sites/a', 'https://contoso.sharepoint.com/sites/b'
            $load = Start-MggLoad -Store $script:S -Feed 'bag'
            $a = 'https://contoso.sharepoint.com/sites/a'; $b = 'https://contoso.sharepoint.com/sites/b'
            $null = Write-MggRows -Store $script:S -Table 'Bag' -LoadId $load -ItemKey $a -Rows @(
                @{ SiteId = 'id-a'; SiteUrl = $a; PropertyKey = 'GROUPID'; PropertyValue = 'g-1' },
                @{ SiteId = 'id-a'; SiteUrl = $a; PropertyKey = 'NoCrawl'; PropertyValue = 'true' },
                @{ SiteId = 'id-a'; SiteUrl = $a; PropertyKey = 'contoso_costcenter'; PropertyValue = 'cc-7' },
                @{ SiteId = 'id-a'; SiteUrl = $a; PropertyKey = 'not_in_setup'; PropertyValue = 'secret' })
            $null = Set-MggVisitItem -Store $script:S -Feed 'bag' -ItemKey $a -Outcome Done -LoadId $load
            $null = Write-MggRows -Store $script:S -Table 'Bag' -LoadId $load -ItemKey $b -Rows @(
                @{ SiteId = 'id-b'; SiteUrl = $b; PropertyKey = 'SiteClosed'; PropertyValue = 'false' })
            $null = Set-MggVisitItem -Store $script:S -Feed 'bag' -ItemKey $b -Outcome Done -LoadId $load
            Complete-MggLoad -Store $script:S -LoadId $load -Status Complete

            $made = Update-MggPivotView -Store $script:S @pivot
            CheckEq 'pivot view: created when the source exists' $made 'True'
            $rows = @(Q 'SELECT * FROM Bag_Wide ORDER BY SiteId')
            CheckEq 'pivot view: one row per key columns' $rows.Count 2
            $cols = @($rows[0].psobject.Properties | ForEach-Object { $_.Name })
            CheckEq 'pivot view: key columns, then one column per enabled setup row' $cols.Count 31
            CheckEq 'pivot view: key columns first' ($cols[0..1] -join ',') 'SiteId,SiteUrl'
            Check 'pivot view: the key matches whatever its case (GROUPID stored, groupid in the setup)' ($rows[0].M365GroupId -ceq 'g-1') ($rows[0] | ConvertTo-Json -Compress)
            CheckEq 'pivot view: a deployment key is a column' $rows[0].CostCenter 'cc-7'
            Check 'pivot view: a disabled setup row is not a column' ($cols -notcontains 'NoCrawl') ($cols -join ',')
            Check 'pivot view: a key that is not in the setup is not shown' (-not (($rows | ConvertTo-Json -Compress) -match 'secret')) ''
            Check 'pivot view: a site without the key has NULL' ($null -eq $rows[1].M365GroupId -and $rows[1].SiteClosed -ceq 'false') ($rows[1] | ConvertTo-Json -Compress)

            $null = Invoke-MggNonQuery -Store $script:S -Sql 'UPDATE PropertySetup SET Enabled = 1 WHERE PropertyKey = ''NoCrawl'''
            $null = Update-MggPivotView -Store $script:S @pivot
            CheckEq 'pivot view: run again after a setup change: the view is replaced' (Q1 'SELECT NoCrawl FROM Bag_Wide WHERE SiteId = ''id-a''') 'true'
            $other = $pivot.Clone(); $other.ViewName = 'Bag_None'; $other.SetupSource = 'no-such-source'
            $null = Update-MggPivotView -Store $script:S @other
            $r = @(Q 'SELECT * FROM Bag_None ORDER BY SiteId')
            Check 'pivot view: no setup rows: the key columns only' ($r.Count -eq 2 -and @($r[0].psobject.Properties).Count -eq 2) ($r | ConvertTo-Json -Compress)
            $missing = $pivot.Clone(); $missing.ViewName = 'Bag_Missing'; $missing.ValueColumn = 'NoSuchColumn'
            CheckEq 'pivot view: quiet when the source lacks a column' (Update-MggPivotView -Store $script:S @missing) 'False'
        }
    }
    finally {
        if ($script:S) { try { Close-MggStore -Store $script:S } catch { } }
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "Test-Materialize: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
