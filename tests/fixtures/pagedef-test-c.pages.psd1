# Third pages file of tests\Test-PageDefGrafana.ps1: a file whose only page is hidden (a detail page that is not on the rail), so its rail has no page. Invented data.
@{
    Format = 1; Pack = 'pdtc'; Title = 'Page definition test, hidden only'
    StatusView = 'PdT_Status'; VerdictView = 'PdT_Verdict'; PackStatusView = 'PdT_PackStatus'
    Dimensions = @{}
    Views = @{}
    Pages = @(
        @{
            Topic = $null; Name = 'Hidden only'; Hidden = $true; Question = 'A page that is not on the rail, in a file with no other page'
            Filters = @()
            Rows = @(
                , @( @{ Id = 'H.1'; Kind = 'Tile'; Span = 12; Title = 'Seats'; Source = 'PdT_Seat'; Value = @{ Agg = 'count'; View = 'PdT_Seat' } } )
            )
        }
    )
}
