# The one source of truth for the product name, vendor and version. Read through src\lib\Mgg.Product.psm1 (Get-MggFooterText) by the runner (-List), the console (footer, /api/status),
# the engine view Mgg_Product and tools\Update-MggFooter.ps1 (the footer panel of every dashboard).
@{
    Product = 'Moises Governance Grid'
    Vendor = 'X Domino Consulting'
    Version = '1.0.0'
    Edition = 'Christmas edition'
    Released = '2026-12-28'
    MinimumPowerShell = '7.4'    # the lowest PowerShell MGG runs on (Mgg.Runtime.psm1 refuses older ones; README, docs and the inlined start-up check of each entry script say the same, tests check)
}
