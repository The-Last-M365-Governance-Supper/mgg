<#
.SYNOPSIS  Lands the objects of the pipeline in a table of the store, through the store contract (any store provider). NOT A COLLECTOR.
.DESCRIPTION
  Any script can hand its result to the store:

      Import-Csv .\rooms.csv | pwsh -NoProfile -File src\Import-MggRows.ps1 -Table Local_Rooms -Mode Replace
      Get-Something | .\src\Import-MggRows.ps1 -Table Local_Things -Mode Upsert -Key Id

  What it does:
    - creates the table and adds the columns it meets; a column is typed by the VALUES (whole number, number, text), never by its name: "007" stays "007";
      objects and lists are stored as compact JSON text; dates as ISO text with Z.
    - -Mode Replace   the run is the whole content of the table. A failed run, or an empty one, leaves the previous content.
      -Mode Append    every row is added; earlier runs stay (the column ImportKey, a GUID, is added to tell rows apart).
      -Mode Upsert    -Key names the columns that identify a row: a row with a known key replaces that row, a new key adds one, nothing is removed.
                      The columns a row does not carry keep their previous value (the engine's delta rule).
    - records every run in the ledger (feed import-<table>, cadence -CadenceMinutes, default 1440), so Feed_Freshness and the console show it.
    - a row that cannot be stored (not an object, no property, a column name that is not a plain name, a missing key, or whatever the store refuses) goes to the table
      <Table>_Reject with its row number, the reason and the row as JSON (that table holds the rejects of the LAST run only), and the run goes on.
    - returns one object: Table, Mode, Feed, Status (Complete | Failed), Received, Written, Rejected, RejectTable, LoadId, Error.
  Read the table through <Table>_Current (Replace: the newest complete run; Append and Upsert: all rows kept since the first run).

  THIS IS NOT A COLLECTOR: it makes no HTTP call, has no throttling, no retry and no resume, and the runner does not schedule it. A run that is cut in the middle is
  abandoned (the ledger says Abandoned at the next start of that feed) and the previous content stays. It does not take the runner's lock: it writes in short
  transactions like the console does.
.PARAMETER Table      a plain name, at most 53 characters; not a name of the engine, not ending in _Current or _Reject
.PARAMETER Mode       Replace | Append | Upsert
.PARAMETER Key        Upsert only: the column(s) that identify a row
.PARAMETER AllowEmpty Replace: accept an empty input as the new (empty) content. Without it an empty input is a failed run.
.PARAMETER ConfigPath the engine's config (default ..\config\mgg.json): only `database`, `store` and `paths.driver` are read. Nothing else, no tenant call.
Exit: 0 Complete; 1 the run Failed (nothing was replaced); 2 configuration, store or request.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Table,
    [Parameter(Mandatory)][ValidateSet('Replace', 'Append', 'Upsert')][string]$Mode,
    [string[]]$Key,
    [string]$ConfigPath,
    [int]$CadenceMinutes = 1440,
    [switch]$AllowEmpty,
    [Parameter(ValueFromPipeline)]$InputObject
)
begin {
    # START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement that runs (inside begin {} here, because a script with named blocks may have no statement between param and begin), in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
    if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
    Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Runtime.psm1') -DisableNameChecking
    Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
    Set-StrictMode -Off
    $ErrorActionPreference = 'Stop'
    $script:ctx = $null; $script:store = $null
    $repo = Split-Path -Parent $PSScriptRoot
    function Stop-Import([int]$Code, [string]$Message) { $e = [Exception]::new($Message); $e.Data['MggExit'] = $Code; throw $e }
    try {
        if (-not $ConfigPath) { $ConfigPath = Join-Path $repo 'config\mgg.json' }
        if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) { Stop-Import 2 "config file not found: $ConfigPath" }
        $ConfigPath = (Resolve-Path -LiteralPath $ConfigPath).ProviderPath
        $configDir = Split-Path -Parent $ConfigPath
        try { $config = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json -AsHashtable -Depth 50 } catch { Stop-Import 2 "config file is not valid JSON: $($_.Exception.Message)" }
        if ($config -isnot [System.Collections.IDictionary]) { Stop-Import 2 'config file is not a JSON object' }
        foreach ($m in 'Mgg.Store', 'Mgg.Collector', 'Mgg.Import') {
            try { Import-Module (Join-Path $PSScriptRoot "lib\$m.psm1") -DisableNameChecking -Global } catch { Stop-Import 2 "module $m could not be loaded: $($_.Exception.Message)" }
        }
        try { $sc = Resolve-MggStoreConfig -Config $config -ConfigDir $configDir -RepoDir $repo; Use-MggStoreProvider -StoreConfig $sc; $openArgs = Get-MggStoreOpenArgs $sc } catch { Stop-Import 2 $_.Exception.Message }
        try { $script:store = Open-MggStore @openArgs } catch { Stop-Import 2 $_.Exception.Message }
        try { $script:ctx = Open-MggImport -Store $script:store -Table $Table -Mode $Mode -Key $Key -CadenceMinutes $CadenceMinutes -AllowEmpty:$AllowEmpty }
        catch { Stop-Import 2 $_.Exception.Message }
    } catch {
        if ($script:store) { try { Close-MggStore -Store $script:store } catch { } }
        $script:ctx = $null
        if ($_.Exception.Data['MggExit']) { Write-Host $_.Exception.Message; exit ([int]$_.Exception.Data['MggExit']) }
        throw
    }
}
process {
    if ($script:ctx) { Add-MggImportRow -Context $script:ctx -InputObject $InputObject }
}
end {
    if ($script:ctx) {
        $r = Complete-MggImport -Context $script:ctx
        $r
        exit $(if ($r.Status -ne 'Complete') { 1 } else { 0 })
    }
}
clean {
    # also when the pipeline upstream failed or was stopped: the run is abandoned, the previous content stays
    if ($script:ctx -and -not $script:ctx.Done) { try { $null = Complete-MggImport -Context $script:ctx -Failure 'the run was interrupted before the end of the input' } catch { } }
    if ($script:store) { try { Close-MggStore -Store $script:store } catch { } }
}
