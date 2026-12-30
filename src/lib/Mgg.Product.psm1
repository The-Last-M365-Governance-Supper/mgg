# Mgg.Product.psm1 - the product line (name, version, vendor) from its one source, src\lib\Mgg.Version.psd1.
# Everything a person looks at shows the same line: the console footer, the first line of Invoke-Mgg.ps1 -List, the footer panel of every Grafana dashboard
# (tools\Update-MggFooter.ps1 writes it, tests\Test-Footer.ps1 checks it) and the engine view Mgg_Product (docs\reports.md) for other front ends.
# The separator is a plain " - " (no character that a console code page could garble).
Set-StrictMode -Off

function Get-MggProduct {
    # @{ Product; Version; Vendor; FooterText }. -Path: another psd1 (tests).
    [CmdletBinding()]
    param([string]$Path)
    if (-not $Path) { $Path = Join-Path $PSScriptRoot 'Mgg.Version.psd1' }
    $d = Import-PowerShellDataFile -LiteralPath $Path
    @{ Product = [string]$d.Product; Version = [string]$d.Version; Vendor = [string]$d.Vendor; FooterText = ('{0} {1} - {2}' -f $d.Product, $d.Version, $d.Vendor) }
}

function Get-MggFooterText {
    # The footer line: "Moises Governance Grid 1.0.0 - X Domino Consulting"
    [CmdletBinding()]
    param([string]$Path)
    (Get-MggProduct -Path $Path).FooterText
}

Export-ModuleMember -Function Get-MggProduct, Get-MggFooterText
