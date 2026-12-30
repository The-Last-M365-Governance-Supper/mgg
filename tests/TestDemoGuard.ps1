# TestDemoGuard.ps1 - dot-sourced by the suites that read the shared demo store (demo\mgg-demo.db) and copy or hash it.
# Assert-MggDemoStoreFree stops the suite up front, with ONE line and exit code 2 (a failed precondition: the runner reports the suite FAILED), when another process (a console,
# a viewer) holds the store open: a copy of the file needs read access that excludes a writer, and fails half way through the suite with "file is being used by another process".
# It tests exactly that: open for reading with sharing Read only (what Copy-Item does). A store that does not exist (a suite builds its own in a temp folder) is not checked.
function Assert-MggDemoStoreFree {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    $fs = $null
    try { $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read) }
    catch [System.IO.IOException] {
        Write-Host "PRECONDITION FAILED: the demo store $Path is held by another process (probably a console started on it); close the console on that store and run the suite again."
        exit 2
    }
    finally { if ($fs) { $fs.Dispose() } }
}
