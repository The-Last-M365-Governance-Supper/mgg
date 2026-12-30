# Test definition of tests\Test-PageDefGrafana.ps1: one pack of invented views (the test builds them in a scratch store, PdT_*), covering every construct of the format
# (docs\page-definition.md). Plain data. Everything in it is invented.
@{
    Format = 1; Pack = 'pdt'; Title = 'Page definition test'
    StatusView = 'PdT_Status'; VerdictView = 'PdT_Verdict'; PackStatusView = 'PdT_PackStatus'

    # What a visual needs before it may show a number: the view must have a row. The words are what it says instead.
    Needs = @{
        SeatsCollected = @{ View = 'PdT_Feed'; Where = @( @{ Column = 'Feed'; Op = 'eq'; Value = 'seats' } ); Words = 'not collected' }
        PriceList      = @{ View = 'PdT_Price'; Words = 'no price list loaded'; Money = $true }
    }

    Dimensions = @{
        Licence     = @{ View = 'PdT_Pool'; Label = 'ProductName'; Key = 'SkuId'; Title = 'Licence' }
        EntityGroup = @{ View = 'PdT_Seat'; Label = 'EntityGroupLabel'; Key = 'EntityGroupLabel'; Title = 'Entity group' }
        Entity      = @{ View = 'PdT_Seat'; Label = 'EntityLabel'; Key = 'EntityLabel'; Title = 'Entity'; Within = 'EntityGroup' }
        Person      = @{ View = 'PdT_Seat'; Label = 'PersonLabel'; Key = 'UserId'; Title = 'Person'; Search = $true }
    }
    Views = @{
        PdT_Pool = @{ Licence = 'SkuId' }
        PdT_Seat = @{ Licence = 'SkuId'; Person = 'UserId'; Entity = 'EntityLabel'; EntityGroup = 'EntityGroupLabel' }
    }

    Pages = @(
        @{
            Topic = 'briefing'; Name = 'Briefing'; Question = 'What to look at first'
            Filters = @()
            Rows = @(
                , @( @{ Id = 'B.0'; Kind = 'Banner'; Span = 12; State = 'warn'; Text = 'Invented data: the figures on these pages are made up for the test' } )
                , @( @{ Id = 'B.1'; Kind = 'Verdict'; Span = 12; Verdict = 'pool'; Size = 'Lead'; Source = 'PdT_Verdict' } )
                , @( @{ Id = 'B.6'; Kind = 'Note'; Span = 4; Text = 'A short note.' }
                     @{ Id = 'B.7'; Kind = 'Note'; Span = 4; Text = 'A long note in a narrow place: the pool figures on this page are those of the newest load, the seats are those of the people in view, and a figure that needs a source that is not there says so in words instead of showing a zero.' }
                     @{ Id = 'B.8'; Kind = 'Note'; Span = 4; Text = "How to read the dots`n`n- green: nothing to do`n- amber: have a look`n- red: act`n- blue: a fact, neither good nor bad" } )
                , @( @{
                        Id = 'B.3'; Kind = 'Strip'; Span = 12; Height = 'S'; Title = 'Where the money goes'; Source = @('PdT_Seat', 'PdT_Price'); Needs = @('PriceList'); Note = 'Full width is what is bought.'
                        Parts = @(
                            @{ Label = 'Consumed'; Role = 'neutral'; Agg = 'sum'; View = 'PdT_Seat'; Column = 'YearlyValue'; UnitFrom = 'Currency'; Where = @( @{ Column = 'Currency'; Op = 'eq'; Value = 'EUR' } ) }
                            @{ Label = 'Unused'; Role = 'warn'; Agg = 'sum'; View = 'PdT_Seat'; Column = 'YearlyValue'; UnitFrom = 'Currency'; Where = @( @{ Column = 'Currency'; Op = 'eq'; Value = 'EUR' }, @{ Column = 'Seats'; Op = 'lt'; Value = 3 } ) }
                            @{ Label = 'Certain to take back'; Role = 'good'; Within = 'Unused'; Agg = 'sum'; View = 'PdT_Seat'; Column = 'YearlyValue'; UnitFrom = 'Currency'; Where = @( @{ Column = 'Currency'; Op = 'eq'; Value = 'EUR' }, @{ Column = 'Seats'; Op = 'lt'; Value = 1 } ) }
                        )
                    } )
                , @(
                    @{
                        Id = 'B.4'; Kind = 'Table'; Span = 6; Height = 'XL'; Title = 'Which pool runs out first'; Source = 'PdT_Pool'; NoteFrom = 'pool'
                        View = 'PdT_Pool'
                        Where = @( @{ Column = 'LoadedUtc'; Op = 'ge'; Value = '2026-06' } )
                        Columns = @(
                            @{ Header = 'Licence'; Column = 'ProductName' }
                            @{ Header = 'Pool used'; Bar = @{ Column = 'Util'; Of = 100; StateColumn = 'PoolState' } }
                            @{ Header = 'Loaded'; Column = 'LoadedUtc'; Format = 'date' }
                            @{ Header = 'State'; Column = 'PoolStateText'; StateColumn = 'PoolState' }
                        )
                        Sort = @( @{ Column = 'Util'; Order = 'desc' } )
                    }
                    @{
                        Id = 'B.5'; Kind = 'Table'; Span = 6; Height = 'XL'; Title = 'Consumed against bought'; Source = 'PdT_Pool'; Note = 'Consumed units against what is left.'
                        View = 'PdT_Pool'
                        Where = @( @{ Column = 'LoadedUtc'; Op = 'ge'; Value = '2026-06' } )
                        Columns = @(
                            @{ Header = 'Licence'; Column = 'ProductName' }
                            @{ Header = 'Consumed / left'; Bar = @{ SplitAs = 'columns'; Parts = @( @{ Column = 'Consumed'; Role = 'neutral' }, @{ Column = 'Spare'; Role = 'warn' } ); Of = 'largest' } }
                            @{ Header = 'Consumed'; Column = 'Consumed'; Format = 'whole' }
                            @{ Header = 'Left'; Column = 'Spare'; Format = 'whole' }
                        )
                        Sort = @( @{ Column = 'Spare'; Order = 'desc' } )
                    }
                )
            )
        }

        @{
            Topic = 'pool'; Name = 'Pool'; Question = 'How full is each pool, and what changed'
            Filters = @('Licence')
            Rows = @(
                , @( @{ Id = 'P.1'; Kind = 'Tile'; Span = 3; Title = 'Fullest pool'; Source = 'PdT_Pool'; Value = @{ Agg = 'max'; View = 'PdT_Pool'; Column = 'Util'; Format = 'percent' } }
                     @{ Id = 'P.2'; Kind = 'Tile'; Span = 3; Title = 'Loads over the line'; Source = 'PdT_Pool'; StateFrom = 'pool'; Value = @{ Agg = 'count'; View = 'PdT_Pool'; Where = @( @{ Column = 'Util'; Op = 'gt'; Value = 80 } ) } }
                     @{ Id = 'P.3'; Kind = 'Tile'; Span = 3; Title = 'Loads full or nearly'; Source = 'PdT_Pool'; Note = 'Either over the line or with no spare'; Value = @{ Agg = 'count'; View = 'PdT_Pool'; Where = @( @{ Any = @( @{ Column = 'Util'; Op = 'gt'; Value = 95 }, @{ Column = 'Spare'; Op = 'lt'; Value = 12 } ) } ) } }
                     @{ Id = 'P.4'; Kind = 'Tile'; Span = 3; Title = 'Loads with no spare'; Source = 'PdT_Pool'; Value = @{ Agg = 'count'; View = 'PdT_Pool'; Where = @( @{ Column = 'Spare'; Op = 'lt'; Value = 0 } ) } } )
                , @( @{ Id = 'P.5'; Kind = 'Chart'; Span = 4; Height = 'M'; Form = 'bars'; Title = 'Pool used, newest load'; Source = 'PdT_Pool'; Note = 'Percent of purchased units.'
                        View = 'PdT_Pool'; Category = 'ProductName'; Where = @( @{ Column = 'LoadedUtc'; Op = 'ge'; Value = '2026-06' } )
                        Values = @( @{ Label = 'Pool used'; Agg = 'max'; Column = 'Util'; Format = 'percent' } )
                        Sort = @( @{ Value = 'Pool used'; Order = 'desc' } ) }
                     @{ Id = 'P.6'; Kind = 'Chart'; Span = 8; Height = 'M'; Form = 'line'; Title = 'Consumed over the loads'; Source = 'PdT_Pool'
                        View = 'PdT_Pool'; Category = 'LoadedUtc'; Series = 'ProductName'
                        Values = @( @{ Label = 'Consumed'; Agg = 'sum'; Column = 'Consumed'; Format = 'whole' } ) } )
                , @( @{ Id = 'P.7'; Kind = 'Chart'; Span = 12; Height = 'M'; Form = 'line'; Title = 'Consumed and bought over the loads'; Source = 'PdT_Pool'
                        View = 'PdT_Pool'; Category = 'LoadedUtc'
                        Values = @( @{ Label = 'Consumed'; Agg = 'sum'; Column = 'Consumed'; Format = 'whole' }, @{ Label = 'Bought'; Agg = 'sum'; Column = 'Purchased'; Format = 'whole' } ) } )
            )
        }

        @{
            Topic = 'seats'; Name = 'Seats'; Question = 'Who holds which licence'
            Filters = @('EntityGroup', 'Entity')
            Rows = @(
                , @( @{ Id = 'S.1'; Kind = 'Tile'; Span = 3; Title = 'People'; Source = @('PdT_Seat', 'PdT_Feed'); Needs = @('SeatsCollected'); Value = @{ Agg = 'distinct'; View = 'PdT_Seat'; Column = 'UserId' } }
                     @{ Id = 'S.2'; Kind = 'Tile'; Span = 3; Title = 'Seats'; Source = 'PdT_Seat'; Value = @{ Agg = 'count'; View = 'PdT_Seat'; Empty = 0 } }
                     @{ Id = 'S.3'; Kind = 'Tile'; Span = 3; Title = 'Yearly value'; Source = @('PdT_Seat', 'PdT_Price'); Needs = @('PriceList'); Note = 'Yearly value of the seats shown'; Value = @{ Agg = 'sum'; View = 'PdT_Seat'; Column = 'YearlyValue'; Format = 'whole'; UnitFrom = 'Currency' } }
                     @{ Id = 'S.4'; Kind = 'Tile'; Span = 3; Title = 'Seats with no value'; Source = 'PdT_Seat'; Value = @{ Agg = 'count'; View = 'PdT_Seat'; Where = @( @{ Column = 'YearlyValue'; Op = 'le'; Value = 0 } ) } } )
                , @( @{
                        Id = 'S.5'; Kind = 'Table'; Span = 12; Height = 'L'; Title = 'Seats'; Source = @('PdT_Seat', 'PdT_Price')
                        View = 'PdT_Seat'
                        Columns = @(
                            @{ Header = 'Person'; Column = 'DisplayName' }
                            @{ Header = 'Licence'; Column = 'ProductName' }
                            @{ Header = 'Entity'; Column = 'EntityLabel' }
                            @{ Header = 'Seats'; Column = 'Seats'; Format = 'whole' }
                            @{ Header = 'Value'; Column = 'YearlyValue'; Format = 'one'; Needs = @('PriceList') }
                            @{ Header = 'Currency'; Column = 'Currency' }
                        )
                        Totals = @( @{ Header = 'Seats'; Agg = 'sum'; Format = 'whole' } )
                        Sort = @( @{ Column = 'DisplayName'; Order = 'asc' } )
                        Drill = @{ Page = 'Person'; Key = 'UserId' }
                    } )
                , @( @{
                        Id = 'S.6'; Kind = 'Table'; Span = 6; Height = 'L'; Title = 'Seats of one licence'; Source = 'PdT_Seat'
                        View = 'PdT_Seat'
                        Where = @( @{ Column = 'SkuId'; Op = 'eq'; Value = 'sku1' }, @{ Any = @( @{ Column = 'Seats'; Op = 'ge'; Value = 4 }, @{ Column = 'Currency'; Op = 'eq'; Value = 'USD' } ) } )
                        Columns = @(
                            @{ Header = 'Person'; Column = 'DisplayName' }
                            @{ Header = 'Seats'; Column = 'Seats'; Format = 'whole' }
                            @{ Header = 'Currency'; Column = 'Currency'; Needs = @('PriceList') }
                        )
                        Sort = @( @{ Column = 'DisplayName'; Order = 'asc' } )
                        Drill = @{ File = 'pagedef-test-b.pages.psd1'; Page = 'Item passport'; Key = 'ItemKey' }
                    }
                     @{
                        Id = 'S.7'; Kind = 'Table'; Span = 6; Height = 'L'; Title = 'Seats per entity group'; Source = @('PdT_Seat', 'PdT_Price')
                        View = 'PdT_Seat'; GroupBy = @('Entity group')
                        Columns = @(
                            @{ Header = 'Entity group'; Column = 'EntityGroupLabel' }
                            @{ Header = 'Person'; Column = 'DisplayName' }
                            @{ Header = 'Seats'; Column = 'Seats'; Format = 'whole'; Subtotal = 'sum' }
                            @{ Header = 'Value'; Column = 'YearlyValue'; Format = 'one'; Subtotal = 'sum'; Needs = @('PriceList') }
                            @{ Header = 'Currency'; Column = 'Currency' }
                        )
                        Sort = @( @{ Column = 'EntityGroupLabel'; Order = 'asc' }, @{ Column = 'DisplayName'; Order = 'asc' } )
                    } )
                # charts with a series, a share and money
                , @( @{ Id = 'S.8'; Kind = 'Chart'; Span = 6; Height = 'M'; Form = 'columns'; Title = 'Seats per licence and entity group'; Source = 'PdT_Seat'
                        View = 'PdT_Seat'; Category = 'ProductName'; Series = 'EntityGroupLabel'
                        Values = @( @{ Label = 'Seat rows'; Agg = 'count' } ) }
                     @{ Id = 'S.9'; Kind = 'Chart'; Span = 6; Height = 'M'; Form = 'stacked'; Title = 'Seats held, per licence and entity group'; Source = 'PdT_Seat'
                        View = 'PdT_Seat'; Category = 'ProductName'; Series = 'EntityGroupLabel'
                        Values = @( @{ Label = 'Seats held'; Agg = 'sum'; Column = 'Seats'; Format = 'whole' } )
                        Sort = @( @{ Value = 'Seats held'; Order = 'desc' } ) } )
                , @( @{ Id = 'S.10'; Kind = 'Chart'; Span = 6; Height = 'M'; Form = 'share'; Title = 'Share of the seats of a licence, per entity group'; Source = 'PdT_Seat'
                        View = 'PdT_Seat'; Category = 'ProductName'; Series = 'EntityGroupLabel'
                        Values = @( @{ Label = 'Share of seats'; Agg = 'sum'; Column = 'Seats' } ) }
                     @{ Id = 'S.11'; Kind = 'Chart'; Span = 6; Height = 'M'; Form = 'share'; Title = 'Share of the seat rows, per licence'; Source = 'PdT_Seat'
                        View = 'PdT_Seat'; Category = 'ProductName'
                        Values = @( @{ Label = 'Share of rows'; Agg = 'count' } )
                        Sort = @( @{ Value = 'Share of rows'; Order = 'desc' } ) } )
                , @( @{ Id = 'S.12'; Kind = 'Chart'; Span = 6; Height = 'M'; Form = 'bars'; Title = 'Yearly value per licence, one currency'; Source = @('PdT_Seat', 'PdT_Price'); Needs = @('PriceList')
                        View = 'PdT_Seat'; Category = 'ProductName'; Where = @( @{ Column = 'Currency'; Op = 'eq'; Value = 'EUR' } )
                        Values = @( @{ Label = 'Value'; Agg = 'sum'; Column = 'YearlyValue'; Format = 'whole'; UnitFrom = 'Currency' } )
                        Sort = @( @{ Value = 'Value'; Order = 'desc' } ) }
                     @{ Id = 'S.13'; Kind = 'Chart'; Span = 6; Height = 'M'; Form = 'stacked'; Title = 'Yearly value per licence and entity group'; Source = @('PdT_Seat', 'PdT_Price'); Needs = @('PriceList')
                        View = 'PdT_Seat'; Category = 'ProductName'; Series = 'EntityGroupLabel'
                        Values = @( @{ Label = 'Value'; Agg = 'sum'; Column = 'YearlyValue'; Format = 'whole'; UnitFrom = 'Currency' } ) } )
                # an amount as a bar: the bar shows nothing while the price list is not loaded, the currency column beside it says the words
                , @( @{
                        Id = 'S.15'; Kind = 'Table'; Span = 12; Height = 'M'; Title = 'Yearly value as a bar'; Source = @('PdT_Seat', 'PdT_Price')
                        View = 'PdT_Seat'
                        Columns = @(
                            @{ Header = 'Person'; Column = 'DisplayName' }
                            @{ Header = 'Yearly value'; Bar = @{ Column = 'YearlyValue'; Of = 'largest' }; Needs = @('PriceList') }
                            @{ Header = 'Currency'; Column = 'Currency'; Needs = @('PriceList') }
                        )
                        Sort = @( @{ Column = 'YearlyValue'; Order = 'desc' } )
                    } )
            )
        }

        @{
            Topic = $null; Name = 'Person'; Question = 'One person'; Hidden = $true; DrillKey = 'Person'; RailHint = 'choose a person in a table'
            NothingChosen = 'Choose a person in a table on the Seats page'
            Filters = @('Person')
            Rows = @(
                , @( @{ Id = 'D.1'; Kind = 'Tile'; Span = 6; Title = 'Seats'; Source = 'PdT_Seat'; Value = @{ Agg = 'count'; View = 'PdT_Seat' } }
                     @{ Id = 'D.2'; Kind = 'Tile'; Span = 6; Title = 'Entities'; Source = 'PdT_Seat'; Value = @{ Agg = 'distinct'; View = 'PdT_Seat'; Column = 'EntityLabel' } } )
                , @( @{ Id = 'D.3'; Kind = 'Table'; Span = 12; Height = 'M'; Title = 'Licences of the person'; Source = 'PdT_Seat'; View = 'PdT_Seat'
                        Columns = @( @{ Header = 'Licence'; Column = 'ProductName' }, @{ Header = 'Entity'; Column = 'EntityLabel' }, @{ Header = 'Assigned by group'; Column = 'AssignedByGroupName' } )
                        Sort = @( @{ Column = 'ProductName'; Order = 'asc' } ) } )
            )
        }

        @{
            Topic = 'findings'; Name = 'Findings'; Question = 'What to look at, as signals'; ListsFindings = $true
            Filters = @()
            Rows = @(
                , @( @{ Id = 'F.1'; Kind = 'Tile'; Span = 6; Title = 'Open findings'; Source = 'PdT_Finding'; Value = @{ Agg = 'count'; View = 'PdT_Finding' } }
                     @{ Id = 'F.2'; Kind = 'Tile'; Span = 6; Title = 'Findings of priority one'; Source = 'PdT_Finding'; Value = @{ Agg = 'count'; View = 'PdT_Finding'; Where = @( @{ Column = 'Priority'; Op = 'eq'; Value = 1 } ) } } )
                , @( @{ Id = 'F.3'; Kind = 'Table'; Span = 12; Height = 'M'; Title = 'Findings'; Source = 'PdT_Finding'; View = 'PdT_Finding'
                        Columns = @( @{ Header = 'Object'; Column = 'ObjectName' }, @{ Header = 'Owner'; Column = 'OwnerName' }, @{ Header = 'Reason'; Column = 'Reason' } )
                        Sort = @( @{ Column = 'Priority'; Order = 'asc' } ) } )
            )
        }

        # A simulation: the reader ticks people, the tiles recalculate over the ticked ones. Nothing ticked says so; it is not everybody.
        @{
            Topic = $null; Name = 'What if'; Question = 'What would the ticked people hold'; Simulation = $true; Selection = 'Person'; RailHint = 'tick people'
            NothingChosen = 'Tick people to see what they hold'
            Filters = @('Person')
            Rows = @(
                , @( @{ Id = 'W.1'; Kind = 'Tile'; Span = 6; Title = 'Seats of the ticked'; Source = 'PdT_Seat'; Value = @{ Agg = 'sum'; View = 'PdT_Seat'; Column = 'Seats'; Format = 'whole' } }
                     @{ Id = 'W.2'; Kind = 'Tile'; Span = 6; Title = 'People ticked'; Source = 'PdT_Seat'; Value = @{ Agg = 'distinct'; View = 'PdT_Seat'; Column = 'UserId' } } )
            )
        }
    )
}
