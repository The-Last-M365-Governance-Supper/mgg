<#
.SYNOPSIS  Static rules for the read path, over every collector file and the Exchange module: a Graph list call has a $select or says why not ("no-select:"), no collector follows a next link by hand, nothing in the Exchange part suppresses an error.
READS:  collectors\*.ps1, src\lib\Mgg.Exo.psm1. No network, no store. Exit code = number of failed checks.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red } }
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking

function Get-SelectProblem {
    # The Graph list calls of one collector text that have neither a $select in their address nor a "no-select:" comment in the lines just above (or in the call). Returns descriptions.
    param([string]$Text, [string]$File, [string]$HeaderUri, [string]$Connector)
    $problems = @()
    $lines = $Text -split "`r?`n"
    if ($HeaderUri -and $Connector -eq 'graph') {
        # a header-only collector: the uri line is the call. A CSV usage report ($format=text/csv) is a report download, not a list of directory objects.
        if ($HeaderUri -notmatch 'select=' -and $HeaderUri -notmatch '\$format=text/csv' -and $Text -notmatch '(?m)^\s*#?\s*no-select:') { $problems += "${File}: header uri has no `$select and the file has no no-select: reason" }
    }
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
    $assigns = @{}
    foreach ($a in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
        if ($a.Left -is [System.Management.Automation.Language.VariableExpressionAst]) { $k = $a.Left.VariablePath.UserPath.ToLowerInvariant(); $assigns[$k] = [string]$assigns[$k] + ' ' + $a.Right.Extent.Text }
    }
    foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $name = [string]$c.CommandElements[0].Extent.Text
        if ($name -notin 'Get-MggAll', 'Invoke-MggPaged') { continue }
        $els = @($c.CommandElements)
        $conn = $null; $uri = $null
        for ($i = 1; $i -lt $els.Count - 1; $i++) {
            if ($els[$i] -is [System.Management.Automation.Language.CommandParameterAst]) {
                if ($els[$i].ParameterName -eq 'Connector') { $conn = $els[$i + 1].Extent.Text.Trim('''"') }
                if ($els[$i].ParameterName -eq 'Uri') { $uri = $els[$i + 1].Extent.Text }
            }
        }
        if ($conn -ne 'graph') { continue }
        $uriText = $uri
        if ($uri -match '^\$([A-Za-z_]\w*)$') { $uriText = [string]$assigns[$Matches[1].ToLowerInvariant()] }
        $line = $c.Extent.StartLineNumber
        $above = ($lines[([math]::Max(0, $line - 9))..($line - 1)] -join "`n")
        $has = ($uriText -match 'select=') -or ($above -match 'no-select:') -or ($c.Extent.Text -match 'no-select:')
        if (-not $has) { $problems += "${File}:${line}: $name -Uri $uri has no `$select and no no-select: reason above it" }
    }
    $problems
}

$files = @(Get-ChildItem (Join-Path $root 'collectors') -Filter *.ps1)
$problems = @(); $nextLink = @(); $count = 0
foreach ($f in $files) {
    $text = [IO.File]::ReadAllText($f.FullName)
    $c = Read-MggCollectorFile -Path $f.FullName
    $count++
    $problems += @(Get-SelectProblem -Text $text -File $f.Name -HeaderUri $c.Uri -Connector $c.Connector)
    # a next link followed by hand: the string of the property in code (comments are not code)
    $tokens = $null; $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$tokens, [ref]$errors)
    foreach ($t in $tokens) { if ($t.Kind -ne 'Comment' -and $t.Text -match 'nextLink') { $nextLink += "$($f.Name):$($t.Extent.StartLineNumber)" } }
}
Check "R1 every Graph list call of the $count collectors has a `$select or a no-select: reason" ($problems.Count -eq 0) ($problems -join ' | ')
Check 'R2 no collector follows a next link by hand: the paging helper does it (a hand-written loop has no guards)' ($nextLink.Count -eq 0) ($nextLink -join ', ')

# the rule itself bites: a call without a select, without and with the reason
$bad = "param(`$Item, `$Context)`n`$null = Get-MggAll -Connector graph -Uri '/things' -OnPage { param(`$v) }`n"
Check 'R3 NC a Graph list call without a $select and without a reason is found' (@(Get-SelectProblem -Text $bad -File 'x.ps1' -HeaderUri $null -Connector 'graph').Count -eq 1)
$okReason = "param(`$Item, `$Context)`n# no-select: the endpoint has no OData options`n`$null = Get-MggAll -Connector graph -Uri '/things' -OnPage { param(`$v) }`n"
Check 'R3 NC the same call with a no-select: reason is accepted' (@(Get-SelectProblem -Text $okReason -File 'x.ps1' -HeaderUri $null -Connector 'graph').Count -eq 0)
$okSel = "param(`$Item, `$Context)`n`$uri = '/things?`$select=id,name'`n`$null = Invoke-MggPaged -Connector graph -Uri `$uri -OnPage { param(`$v) }`n"
Check 'R3 NC a call whose address (through a variable) holds $select is accepted' (@(Get-SelectProblem -Text $okSel -File 'x.ps1' -HeaderUri $null -Connector 'graph').Count -eq 0)
Check 'R3 NC a header-only collector without a select in its uri is found' (@(Get-SelectProblem -Text "<#mgg#>`n" -File 'h.ps1' -HeaderUri '/things' -Connector 'graph').Count -eq 1)

# ---- the Exchange part: nothing suppresses an error (every list read fails closed)
$exoFiles = @(Get-ChildItem (Join-Path $root 'collectors') -Filter 'exo-*.ps1') + @(Get-Item (Join-Path $root 'src\lib\Mgg.Exo.psm1'))
# the places that are allowed to look quietly: availability probes and the read function itself (which sets Stop)
$allowedFunctions = 'Test-MggExoAvailable', 'Get-MggExoLoadedVersion', 'Invoke-MggExoRead'
$found = @()
foreach ($f in $exoFiles) {
    $text = [IO.File]::ReadAllText($f.FullName)
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$tokens, [ref]$errors)
    $funcs = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
    for ($ti = 0; $ti -lt $tokens.Count; $ti++) {
        $t = $tokens[$ti]
        if ($t.Kind -eq 'Comment') { continue }
        $next = if ($ti + 1 -lt $tokens.Count) { $tokens[$ti + 1] } else { $null }
        $next2 = if ($ti + 2 -lt $tokens.Count) { $tokens[$ti + 2] } else { $null }
        $hit = $false
        if ($t.Kind -eq 'Parameter' -and $t.Text -match '^-(ErrorAction|EA)$' -and $next.Text -ne 'Stop') { $hit = $true }       # only Stop belongs here
        if ($t.Text -match '^(SilentlyContinue|Ignore)$') { $hit = $true }
        if ($t.Kind -eq 'Redirection' -and $t.Text -match '^2>') { $hit = $true }
        if ($t.Kind -eq 'Variable' -and $t.Text -match 'ErrorActionPreference' -and -not ($next.Text -eq '=' -and $next2.Text -eq "'Stop'")) { $hit = $true }      # an assignment of 'Stop' is the opposite of suppressing
        if (-not $hit) { continue }
        $in = @($funcs | Where-Object { $_.Extent.StartOffset -le $t.Extent.StartOffset -and $_.Extent.EndOffset -ge $t.Extent.EndOffset } | ForEach-Object { $_.Name })
        if (@($in | Where-Object { $allowedFunctions -contains $_ }).Count -gt 0) { continue }
        $found += "$($f.Name):$($t.Extent.StartLineNumber) '$($t.Text)'"
    }
}
Check 'X1 no exo collector and nothing else of Mgg.Exo.psm1 suppresses an error (-ErrorAction, SilentlyContinue, Ignore, 2>, $ErrorActionPreference) outside the availability probes and the read function' ($found.Count -eq 0) ($found -join ' | ')
$exoCollectors = @(Get-ChildItem (Join-Path $root 'collectors') -Filter 'exo-*.ps1')
$direct = @()
foreach ($f in $exoCollectors) {
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
    $own = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
    foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $n = [string]$c.CommandElements[0].Extent.Text
        if ($n -match '^Get-' -and $n -ne 'Get-MggExoList' -and $own -notcontains $n) { $direct += "$($f.Name):$($c.Extent.StartLineNumber) $n" }
    }
}
Check 'X2 every Exchange read of every exo collector goes through Get-MggExoList (no direct Get-* call that could be run without -ErrorAction Stop)' ($direct.Count -eq 0 -and $exoCollectors.Count -eq 13) ($direct -join ' | ')
Check 'X3 NC the scan finds a suppressed error when there is one' ($(
    $t = $null; $e = $null; $null = [System.Management.Automation.Language.Parser]::ParseInput('Get-X -ErrorAction SilentlyContinue 2>$null', [ref]$t, [ref]$e)
    @($t | Where-Object { $_.Kind -ne 'Comment' -and ($_.Text -match '^SilentlyContinue$' -or ($_.Kind -eq 'Redirection' -and $_.Text -match '^2>')) }).Count -eq 2))

Write-Host "Test-ReadRules: $script:pass passed, $script:fail failed"
exit $script:fail
