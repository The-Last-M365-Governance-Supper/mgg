# Second pages file of tests\Test-PageDefGrafana.ps1: the target of a Drill that goes to a page of another file. Invented data.
@{
    Format = 1; Pack = 'pdtb'; Title = 'Page definition test, items'
    StatusView = 'PdT_Status'; VerdictView = 'PdT_Verdict'; PackStatusView = 'PdT_PackStatus'
    Dimensions = @{ Item = @{ View = 'PdT_Item'; Label = 'ItemName'; Key = 'ItemKey'; Title = 'Item'; Search = $true } }
    Views = @{ PdT_Item = @{ Item = 'ItemKey' } }
    Pages = @(
        @{
            Topic = 'items'; Name = 'Item passport'; Question = 'One item'; DrillKey = 'Item'; NothingChosen = 'Choose an item in a table of another page'
            Filters = @('Item')
            Rows = @(
                , @( @{ Id = 'I.1'; Kind = 'Tile'; Span = 6; Title = 'Items'; Source = 'PdT_Item'; Value = @{ Agg = 'count'; View = 'PdT_Item' } }
                     @{ Id = 'I.2'; Kind = 'Tile'; Span = 6; Title = 'Tier'; Source = 'PdT_Item'; Value = @{ Agg = 'max'; View = 'PdT_Item'; Column = 'Tier' } } )
            )
        }
    )
}
