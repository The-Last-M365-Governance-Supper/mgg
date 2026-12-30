# Page definition of the licences pack, format 1 (docs\page-definition.md, section 7 made real).
# Visual keys: Source (the views it reads, hover text), Note (one visible line: typed text without digits, NoteFrom a topic, NoteColumn a column of a single-row view).
# Data only: no SQL, no sentence, no threshold, no colour. Key and column names were checked against reports\licences\views.sql.
#
# The status and verdict views and the Class column of the per-licence views are made by reports\licences\views.sql (this tree). A per-licence detail page ('licence') does not exist, so the Drill of 4.10 is left out.
@{
    Format         = 1
    Pack           = 'licences'
    Title          = 'Licences'
    StatusView     = 'Licence_Status'
    VerdictView    = 'Licence_Verdict'
    PackStatusView = 'Licence_PackStatus'

    # A figure that needs a source says words, never 0, while the source is not there; money needs the price list (docs\page-definition.md, section 10).
    Needs = @{
        PriceList = @{ View = 'Licence_PackStatus'; Where = @( @{ Column = 'Currencies'; Op = 'filled' } ); Words = 'no price list loaded'; Money = $true }
    }

    Dimensions = @{
        Licence      = @{ View = 'Licence_Product'; Label = 'ProductName';      Key = 'SkuId';            Title = 'Licence' }
        LicenceClass = @{ View = 'Licence_Product'; Label = 'Class';            Key = 'Class';            Title = 'Licence class' }
        EntityGroup  = @{ View = 'Licence_Person';  Label = 'EntityGroupLabel'; Key = 'EntityGroupLabel'; Title = 'Entity group' }
        Entity       = @{ View = 'Licence_Person';  Label = 'EntityLabel';      Key = 'EntityLabel';      Title = 'Entity'; Within = 'EntityGroup' }
        Person       = @{ View = 'Licence_Person';  Label = 'PersonLabel';      Key = 'UserId';           Title = 'Person'; Search = $true }
    }

    Views = @{
        Licence_Product     = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_Projection  = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_Reconcile   = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_Demand      = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_UserChange  = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_PoolHistory = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_Cost        = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_ReclaimCost = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_Seat        = @{ Licence = 'SkuId'; Person = 'UserId'; Entity = 'EntityLabel'; EntityGroup = 'EntityGroupLabel' }
    }

    Pages = @(
        @{
            Topic = 'briefing'; Name = 'Briefing'; Question = 'What to look at first'
            Filters = @()
            Rows = @(
                , @( @{ Id = 'B.1'; Kind = 'Verdict'; Span = 12; Verdict = 'runway'; Size = 'Lead'; Source = 'Licence_Verdict' } )
                , @( @{ Id = 'B.2'; Kind = 'Verdict'; Span = 12; Verdict = 'group-licensing'; Size = 'Normal'; Source = 'Licence_Verdict' } )
                , @( @{
                        Id = 'B.3'; Kind = 'Strip'; Span = 12; Height = 'S'
                        Title = 'Where the money goes, per year'
                        Source = @('Licence_Cost', 'Licence_ReclaimCost', 'Licence_PackStatus'); Needs = @('PriceList')
                        Note = 'Full width is what is bought.'
                        Parts = @(
                            @{ Label = 'Consumed';            Role = 'neutral'; Agg = 'sum'; View = 'Licence_Cost';        Column = 'ConsumedPerYear'; UnitFrom = 'Currency' }
                            @{ Label = 'Unused';              Role = 'warn';    Agg = 'sum'; View = 'Licence_Cost';        Column = 'UnusedPerYear';   UnitFrom = 'Currency' }
                            # "of which": a value inside 'Unused', shown as its own line under the strip, never added to the total
                            @{ Label = 'Certain to take back'; Role = 'good'; Within = 'Unused'; Agg = 'sum'; View = 'Licence_ReclaimCost'; Column = 'ReclaimPerYear'; UnitFrom = 'Currency' }
                        )
                    } )
                , @(
                    @{
                        Id = 'B.4'; Kind = 'Table'; Span = 6; Height = 'XL'
                        Title = 'Which pool runs out first'
                        Source = 'Licence_Projection'
                        NoteFrom = 'runway'
                        View = 'Licence_Projection'
                        Columns = @(
                            @{ Header = 'Licence';   Column = 'ProductName' }
                            @{ Header = 'Pool used'; Bar = @{ Column = 'UtilisationPercent'; Of = 100; StateColumn = 'RunwayStateKey' } }
                            @{ Header = 'Run-out';   Column = 'RunOutDate'; Format = 'date' }
                            @{ Header = 'Weeks';     Column = 'WeeksToRunOut'; Format = 'one' }
                            @{ Header = 'Buy 3M';    Column = 'UnitsToBuy3M'; Format = 'whole' }
                            @{ Header = 'Cost 3M';   Column = 'Cost3MText'; Needs = @('PriceList') }
                            @{ Header = 'State';     Column = 'RunwayState'; StateColumn = 'RunwayStateKey' }
                        )
                        Sort = @( @{ Column = 'WeeksToRunOut'; Order = 'asc'; EmptyLast = $true } )
                    }
                    @{
                        Id = 'B.5'; Kind = 'Table'; Span = 6; Height = 'XL'
                        Title = 'Membership against licences'
                        Source = 'Licence_Reconcile'
                        Note = 'Group members against people licensed through the group.'
                        View = 'Licence_Reconcile'
                        Columns = @(
                            @{ Header = 'Licence';     Column = 'ProductName' }
                            @{ Header = 'Members / licensed'; Bar = @{ Parts = @(
                                    @{ Column = 'UsersViaGroup';         Role = 'neutral' }
                                    @{ Column = 'MembersWithoutLicence'; Role = 'warn' } ); Of = 'largest' } }
                            @{ Header = 'Members';     Column = 'GroupMembers'; Format = 'whole' }
                            @{ Header = 'Licensed';    Column = 'UsersViaGroup'; Format = 'whole' }
                            @{ Header = 'No licence';  Column = 'MembersWithoutLicence'; Format = 'whole' }
                            @{ Header = 'Not member';  Column = 'LicensedNotMember'; Format = 'whole' }
                            @{ Header = 'Unexplained'; Column = 'Unexplained'; Format = 'whole' }
                        )
                        Sort = @( @{ Column = 'Unexplained'; Order = 'desc' } )
                    }
                )
            )
        }

        @{
            Topic = 'runway'; Name = 'Pool and runway'
            Question = 'How full is each pool, when does it run out, and what does it cost'
            Filters = @('Licence', 'LicenceClass')
            Rows = @(
                , @( @{ Id = '4.0'; Kind = 'Verdict'; Span = 12; Verdict = 'runway'; Size = 'Normal'; Source = 'Licence_Verdict' } )
                , @(
                    @{ Id = '4.1'; Kind = 'Tile'; Span = 2; Title = 'Fullest pool'; Source = 'Licence_Projection'; Note = 'Consumed over purchased units'
                       Value = @{ Agg = 'max'; View = 'Licence_Projection'; Column = 'UtilisationPercent'; Format = 'percent' } }
                    @{ Id = '4.2'; Kind = 'Tile'; Span = 2; Title = 'Earliest run-out'; Source = 'Licence_Projection'; Note = 'At the current weekly growth'; StateFrom = 'runway'
                       Value = @{ Agg = 'min'; View = 'Licence_Projection'; Column = 'RunOutDate'; Format = 'date' } }
                    @{ Id = '4.3'; Kind = 'Tile'; Span = 2; Title = 'Cost to last three months'; Source = @('Licence_Projection', 'Licence_PackStatus'); Needs = @('PriceList'); Note = 'Units to buy at the price table price'
                       Value = @{ Agg = 'sum'; View = 'Licence_Projection'; Column = 'Cost3M'; Format = 'whole'; UnitFrom = 'Currency' } }
                    @{ Id = '4.4'; Kind = 'Tile'; Span = 2; Title = 'Licences short of demand'; Source = 'Licence_Demand'; Note = 'Groups ask for more than is bought'
                       Value = @{ Agg = 'count'; View = 'Licence_Demand'; Where = @( @{ Column = 'Shortfall'; Op = 'gt'; Value = 0 } ) } }
                    @{ Id = '4.5'; Kind = 'Tile'; Span = 2; Title = 'Seats gained'; Source = 'Licence_UserChange'; Note = 'Since the previous load'
                       Value = @{ Agg = 'count'; View = 'Licence_UserChange'; Where = @( @{ Column = 'Change'; Op = 'eq'; Value = 'Gained' } ) } }
                    @{ Id = '4.6'; Kind = 'Tile'; Span = 2; Title = 'Seats lost'; Source = 'Licence_UserChange'; Note = 'Since the previous load'
                       Value = @{ Agg = 'count'; View = 'Licence_UserChange'; Where = @( @{ Column = 'Change'; Op = 'eq'; Value = 'Lost' } ) } }
                )
                , @(
                    @{ Id = '4.7'; Kind = 'Chart'; Span = 4; Height = 'M'; Form = 'bars'
                       Title = 'Pool used, per licence'; Source = 'Licence_Projection'; Note = 'Percent of purchased units.'
                       View = 'Licence_Projection'; Category = 'ProductName'
                       Values = @( @{ Label = 'Pool used'; Agg = 'max'; Column = 'UtilisationPercent'; Format = 'percent' } )
                       Sort = @( @{ Value = 'Pool used'; Order = 'desc' } ) }
                    @{ Id = '4.8'; Kind = 'Chart'; Span = 8; Height = 'M'; Form = 'line'
                       Title = 'Consumed units over the stored loads'; Source = 'Licence_PoolHistory'; Note = 'One point per load.'
                       View = 'Licence_PoolHistory'; Category = 'LoadedUtc'; Series = 'ProductName'
                       Values = @( @{ Label = 'Consumed'; Agg = 'sum'; Column = 'ConsumedUnits'; Format = 'whole' } ) }
                )
                , @(
                    @{
                        Id = '4.10'; Kind = 'Table'; Span = 12; Height = 'L'
                        Title = 'Buy or reclaim'
                        Source = 'Licence_Projection'; Note = 'A straight line through the stored loads: a signal, not a forecast.'
                        View = 'Licence_Projection'
                        Columns = @(
                            @{ Header = 'Licence';  Column = 'ProductName' }
                            @{ Header = 'Pool used'; Bar = @{ Column = 'UtilisationPercent'; Of = 100; StateColumn = 'RunwayStateKey' } }
                            @{ Header = 'State';    Column = 'RunwayState'; StateColumn = 'RunwayStateKey' }
                            @{ Header = 'Run-out';  Column = 'RunOutDate'; Format = 'date' }
                            @{ Header = 'Weeks';    Column = 'WeeksToRunOut'; Format = 'one' }
                            @{ Header = 'Buy 3M';   Column = 'UnitsToBuy3M'; Format = 'whole' }
                            @{ Header = 'Cost 3M';  Column = 'Cost3MText'; Needs = @('PriceList') }
                            @{ Header = 'Certain seats'; Column = 'CertainSeats'; Format = 'whole' }
                            @{ Header = 'Days gained';   Column = 'DaysGainedByReclaim'; Format = 'whole' }
                            @{ Header = 'In words'; Column = 'RunwaySentence' }
                        )
                        Sort  = @( @{ Column = 'WeeksToRunOut'; Order = 'asc'; EmptyLast = $true } )
                        # Drill = @{ Page = 'licence'; Key = 'SkuId' }   a per-licence detail page does not exist yet
                    }
                )
            )
        }

        # The same row of two tables with the split bar of the second drawn as one bar column per part (SplitAs = 'columns'), so a reader can say which form reads better.
        # A variant: Hidden (not on the rail), no topic of its own; the dashboard file is licences-briefing-variant.json.
        @{
            Topic = $null; Name = 'Briefing variant'; Hidden = $true; Question = 'The table row of the briefing, with the split bar of the second table as one bar column per part'
            Filters = @()
            Rows = @(
                , @(
                    @{
                        Id = 'V.4'; Kind = 'Table'; Span = 6; Height = 'XL'
                        Title = 'Which pool runs out first'
                        Source = 'Licence_Projection'
                        NoteFrom = 'runway'
                        View = 'Licence_Projection'
                        Columns = @(
                            @{ Header = 'Licence';   Column = 'ProductName' }
                            @{ Header = 'Pool used'; Bar = @{ Column = 'UtilisationPercent'; Of = 100; StateColumn = 'RunwayStateKey' } }
                            @{ Header = 'Run-out';   Column = 'RunOutDate'; Format = 'date' }
                            @{ Header = 'Weeks';     Column = 'WeeksToRunOut'; Format = 'one' }
                            @{ Header = 'Buy 3M';    Column = 'UnitsToBuy3M'; Format = 'whole' }
                            @{ Header = 'Cost 3M';   Column = 'Cost3MText'; Needs = @('PriceList') }
                            @{ Header = 'State';     Column = 'RunwayState'; StateColumn = 'RunwayStateKey' }
                        )
                        Sort = @( @{ Column = 'WeeksToRunOut'; Order = 'asc'; EmptyLast = $true } )
                    }
                    @{
                        Id = 'V.5'; Kind = 'Table'; Span = 6; Height = 'XL'
                        Title = 'Membership against licences'
                        Source = 'Licence_Reconcile'
                        Note = 'Group members against people licensed through the group.'
                        View = 'Licence_Reconcile'
                        Columns = @(
                            @{ Header = 'Licence';     Column = 'ProductName' }
                            @{ Header = 'Members / licensed'; Bar = @{ SplitAs = 'columns'; Parts = @(
                                    @{ Column = 'UsersViaGroup';         Role = 'neutral' }
                                    @{ Column = 'MembersWithoutLicence'; Role = 'warn' } ); Of = 'largest' } }
                            @{ Header = 'Members';     Column = 'GroupMembers'; Format = 'whole' }
                            @{ Header = 'Licensed';    Column = 'UsersViaGroup'; Format = 'whole' }
                            @{ Header = 'No licence';  Column = 'MembersWithoutLicence'; Format = 'whole' }
                            @{ Header = 'Not member';  Column = 'LicensedNotMember'; Format = 'whole' }
                            @{ Header = 'Unexplained'; Column = 'Unexplained'; Format = 'whole' }
                        )
                        Sort = @( @{ Column = 'Unexplained'; Order = 'desc' } )
                    }
                )
            )
        }    )
}
