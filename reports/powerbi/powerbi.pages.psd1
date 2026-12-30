# Page definition of the powerbi pack in one file: data only, pages in the order of the side rail.
@{
    Format = 1
    Pack = 'powerbi'
    Title = 'Power BI'
    StatusView = 'PowerBi_Status'
    VerdictView = 'PowerBi_Verdict'
    PackStatusView = 'PowerBi_PackStatus'
    Needs = @{
        FeedGraphUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'PowerBi_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-users'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedPowerbiCapacities = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'PowerBi_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'powerbi-capacities'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedPowerbiPublishedToWeb = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'PowerBi_WebLink'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'powerbi-published-to-web'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedPowerbiScan = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'PowerBi_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'powerbi-scan'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedPowerbiSharedToOrg = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'PowerBi_OrgLink'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'powerbi-shared-to-org'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RuleNoOwner = @{
            View = 'PowerBi_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'workspace-no-owner'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is not on'
        }
        RuleOrg = @{
            View = 'PowerBi_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'shared-to-org'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is not on'
        }
        RuleOrgOwner = @{
            View = 'PowerBi_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'org-link-owner'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is not on'
        }
        RuleStateOrgLinkOwner = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'powerbi'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'org-link-owner'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        RuleStatePublishedToWeb = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'powerbi'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'published-to-web'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        RuleStateSharedToOrg = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'powerbi'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'shared-to-org'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        RuleStateWebLinkOwner = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'powerbi'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'web-link-owner'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        RuleStateWorkspaceNoOwner = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'powerbi'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'workspace-no-owner'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        RuleWeb = @{
            View = 'PowerBi_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'published-to-web'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is not on'
        }
        RuleWebOwner = @{
            View = 'PowerBi_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'web-link-owner'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is not on'
        }
    }
    Dimensions = @{
        Workspace = @{
            Key = 'WorkspaceKey'
            Label = 'WorkspaceName'
            Search = $true
            Title = 'Workspace'
            View = 'PowerBi_WorkspaceDetail'
        }
    }
    Views = @{
        PowerBi_Action = @{
            Workspace = 'ObjectKey'
        }
        PowerBi_Exposure = @{
            Workspace = 'WorkspaceKey'
        }
        PowerBi_ReportDetail = @{
            Workspace = 'WorkspaceKey'
        }
        PowerBi_WorkspaceDetail = @{
            Workspace = 'WorkspaceKey'
        }
        PowerBi_WorkspaceUser = @{
            Workspace = 'WorkspaceKey'
        }
    }
    Pages = @(
        @{
            Filters = @()
            Name = 'Overview'
            Question = 'What is exposed beyond its workspace, and what has nobody behind it'
            Rows = @(
                , @(
                    @{
                        Id = 'PBO.0'
                        Kind = 'Verdict'
                        Size = 'Lead'
                        Source = 'PowerBi_Verdict'
                        Span = 12
                        Verdict = 'first-look'
                    }
                )
                , @(
                    @{
                        Id = 'PBO.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'What is exposed beyond its workspace, and what has nobody behind it. Items published to the web can be opened by anyone on the internet without signing in; items shared by a link with the whole organisation can be opened by anyone in the tenant who has the link. The two are counted apart and never added. Where a source is not collected the page says so in words, never zero. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'PBO.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Every workspace the scan returned'
                        Source = @(
                            'PowerBi_WorkspaceDetail'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'overview'
                        Title = 'Workspaces scanned'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                        }
                    }
                    @{
                        Id = 'PBO.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'The workspace of one person'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 6
                        Title = 'Personal workspaces'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Personal'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PBO.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Shared workspaces and the rest'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 6
                        Title = 'Other workspaces'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'ne'
                                    Value = 'Personal'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PBO.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Every report the scan returned'
                        Source = 'PowerBi_ReportDetail'
                        Span = 6
                        Title = 'Reports scanned'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_ReportDetail'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PBO.5'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Anyone on the internet can open it'
                        Source = @(
                            'PowerBi_Counter'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'published-to-web'
                        Title = 'Published to the web'
                        Value = @{
                            Agg = 'value'
                            Column = 'PublishedToWeb'
                            Format = 'whole'
                            View = 'PowerBi_Counter'
                        }
                    }
                    @{
                        Id = 'PBO.6'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'Anyone in the tenant with the link'
                        Source = @(
                            'PowerBi_Counter'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'shared-to-org'
                        Title = 'Shared with the whole organisation'
                        Value = @{
                            Agg = 'value'
                            Column = 'SharedToOrganisation'
                            Format = 'whole'
                            View = 'PowerBi_Counter'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PBO.7'
                        Kind = 'Tile'
                        Note = 'The open list of the rules that are on'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'actions'
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                        }
                    }
                    @{
                        Id = 'PBO.8'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'The scan did not return the item'
                        Source = @(
                            'PowerBi_Counter'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'not-placed'
                        Title = 'Shared items with no known workspace'
                        Value = @{
                            Agg = 'value'
                            Column = 'NotPlaced'
                            Format = 'whole'
                            View = 'PowerBi_Counter'
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'PBO.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateWebLinkOwner'
                            'RuleWebOwner'
                        )
                        Note = 'Disabled, gone from the directory or a guest'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 6
                        Title = 'Public links whose owner is not an active member'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'web-link-owner'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'PBO.10'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateWorkspaceNoOwner'
                            'RuleNoOwner'
                        )
                        Note = 'No Admin, or every Admin disabled or gone; needs every source'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 6
                        Title = 'Workspaces with no active owner'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'workspace-no-owner'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PBO.11'
                        Kind = 'Tile'
                        Note = 'Part of the open findings'
                        Source = 'PowerBi_Action'
                        Span = 6
                        Title = 'Priority 1 findings'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Priority'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PBO.12'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiCapacities'
                            'FeedPowerbiScan'
                        )
                        Note = 'Capacities the tenant has'
                        Source = @(
                            'PowerBi_Counter'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'capacities'
                        Title = 'Capacities'
                        Value = @{
                            Agg = 'value'
                            Column = 'Capacities'
                            Format = 'whole'
                            View = 'PowerBi_Counter'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Kind'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PBO.13'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Shared, personal or other, as the scan says.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Workspaces'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 4
                        Title = 'Workspaces by kind'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Workspaces'
                            }
                        )
                        View = 'PowerBi_WorkspaceDetail'
                    }
                    @{
                        Category = 'ObjectType'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PBO.14'
                        Kind = 'Chart'
                        Note = 'One bar per kind of item or workspace, split by priority.'
                        Series = 'Priority'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Findings'
                            }
                        )
                        Source = 'PowerBi_Action'
                        Span = 4
                        Title = 'Open findings by kind of object and priority'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Findings'
                            }
                        )
                        View = 'PowerBi_Action'
                    }
                    @{
                        Category = 'OwnerState'
                        Form = 'stacked'
                        Height = 'M'
                        Id = 'PBO.15'
                        Kind = 'Chart'
                        Note = 'One row per item and link owner; empty is an application or a group, or the state is not known.'
                        Series = 'Exposure'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Links'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 4
                        Title = 'Shared items by state of the link owner'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Links'
                            }
                        )
                        View = 'PowerBi_Exposure'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'ArtifactName'
                                Header = 'Item'
                            }
                            @{
                                Column = 'ArtifactType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'WorkspaceLabel'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'WorkspaceKind'
                                Header = 'Workspace kind'
                            }
                            @{
                                Column = 'CapacityName'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'OwnerName'
                                Header = 'Link owner'
                            }
                            @{
                                Column = 'OwnerPrincipalType'
                                Header = 'Owner kind'
                            }
                            @{
                                Column = 'OwnerStateLabel'
                                Header = 'Owner state'
                            }
                            @{
                                Column = 'PlacedState'
                                Header = 'Placed'
                            }
                            @{
                                Column = 'FirstSeenUtc'
                                Format = 'datetime'
                                Header = 'First seen'
                            }
                        )
                        Drill = @{
                            Key = 'WorkspaceKey'
                            Page = 'Workspace file'
                        }
                        Height = 'L'
                        Id = 'PBO.16'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiCapacities'
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Every item that anyone on the internet can open, oldest first. The workspace opens its file; an item the scan did not return has none.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'FirstSeenUtc'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ArtifactName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 12
                        Title = 'Published to the web'
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'Exposure'
                                Op = 'eq'
                                Value = 'Internet'
                            }
                        )
                    }
                )
            )
            Topic = 'overview'
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Action list'
            Question = 'What needs doing now, most urgent first'
            Rows = @(
                , @(
                    @{
                        Id = 'PAL.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'PowerBi_Status'
                        Span = 12
                        Topic = 'actions'
                    }
                )
                , @(
                    @{
                        Id = 'PAL.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The open findings of the rules that are on, one row each: items published to the web, items shared with the whole organisation, links whose owner is not an active member, and workspaces with no active owner. The detail names the item, the link owner and the workspace, never a person who did something. A rule that is off or only observed gives no row and says so on its tile. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'PAL.1'
                        Kind = 'Tile'
                        Note = 'The open list of the rules that are on'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Status'
                        )
                        Span = 3
                        StateFrom = 'actions'
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                        }
                    }
                    @{
                        Id = 'PAL.2'
                        Kind = 'Tile'
                        Note = 'Part of the open findings'
                        Source = 'PowerBi_Action'
                        Span = 3
                        Title = 'Priority 1'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Priority'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PAL.3'
                        Kind = 'Tile'
                        Note = 'Part of the open findings'
                        Source = 'PowerBi_Action'
                        Span = 3
                        Title = 'Priority 2'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Priority'
                                    Op = 'eq'
                                    Value = 2
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PAL.4'
                        Kind = 'Tile'
                        Note = 'Part of the open findings'
                        Source = 'PowerBi_Action'
                        Span = 3
                        Title = 'Priority 3'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Priority'
                                    Op = 'eq'
                                    Value = 3
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'PAL.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStatePublishedToWeb'
                            'RuleWeb'
                        )
                        Note = 'Findings of this rule'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Items published to the web'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'published-to-web'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'PAL.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateWebLinkOwner'
                            'RuleWebOwner'
                        )
                        Note = 'Findings of this rule'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Public links with an owner who is not active'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'web-link-owner'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'PAL.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateSharedToOrg'
                            'RuleOrg'
                        )
                        Note = 'Findings of this rule'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Items shared with the whole organisation'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'shared-to-org'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'PAL.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateOrgLinkOwner'
                            'RuleOrgOwner'
                        )
                        Note = 'Findings of this rule'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Organisation links with an owner who is not active'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'org-link-owner'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'PAL.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateWorkspaceNoOwner'
                            'RuleNoOwner'
                        )
                        Note = 'No Admin, or every Admin disabled or gone; needs every source'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Workspaces with no active owner'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'workspace-no-owner'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PAL.10'
                        Kind = 'Tile'
                        Note = 'In the open list'
                        Source = 'PowerBi_Rule'
                        Span = 3
                        Title = 'Rules that are on'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Rule'
                            Where = @(
                                @{
                                    Column = 'Mode'
                                    Op = 'eq'
                                    Value = 'On'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PAL.11'
                        Kind = 'Tile'
                        Note = 'Not in the open list; see Indicators'
                        Source = 'PowerBi_Rule'
                        Span = 3
                        Title = 'Rules only observed or off'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Rule'
                            Where = @(
                                @{
                                    Column = 'Mode'
                                    Op = 'ne'
                                    Value = 'On'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PAL.12'
                        Kind = 'Tile'
                        Note = 'An item can have several findings'
                        Source = 'PowerBi_Action'
                        Span = 3
                        Title = 'Objects with a finding'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ObjectKey'
                            View = 'PowerBi_Action'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'ObjectType'
                        Form = 'stacked'
                        Height = 'M'
                        Id = 'PAL.13'
                        Kind = 'Chart'
                        Note = 'One bar per kind of item or workspace, split by priority.'
                        Series = 'Priority'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Findings'
                            }
                        )
                        Source = 'PowerBi_Action'
                        Span = 6
                        Title = 'Findings by kind of object and priority'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Findings'
                            }
                        )
                        View = 'PowerBi_Action'
                    }
                    @{
                        Category = 'RuleTitle'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'PAL.14'
                        Kind = 'Chart'
                        Note = 'One bar per rule that has findings.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Findings'
                            }
                        )
                        Source = 'PowerBi_Action'
                        Span = 6
                        Title = 'Findings by rule'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Findings'
                            }
                        )
                        View = 'PowerBi_Action'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'RuleTitle'
                                Header = 'Finding'
                            }
                            @{
                                Column = 'ObjectName'
                                Header = 'Item or workspace'
                            }
                            @{
                                Column = 'ObjectType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'What'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Height = 'XL'
                        Id = 'PAL.15'
                        Kind = 'Table'
                        Note = 'Priority one is the highest. The workspaces with no active owner open their file on the Workspaces page.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RuleTitle'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ObjectName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Action'
                        Span = 12
                        Title = 'Open findings, most urgent first'
                        View = 'PowerBi_Action'
                    }
                )
            )
            Topic = 'actions'
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Published to the web'
            Question = 'Which items can anyone on the internet open, and who stands behind each link'
            Rows = @(
                , @(
                    @{
                        Id = 'PPW.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'PowerBi_Status'
                        Span = 12
                        Topic = 'published-to-web'
                    }
                )
                , @(
                    @{
                        Id = 'PPW.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Items published to the web can be opened by anyone on the internet without signing in. This is the page that matters most: every item here is public until the link is removed. The link owner is the owner of the link: the page shows who owns it and whether that account is still an active member, never who opened anything. An item with several link owners has one row for each. An item the scan did not return has no workspace and says so. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'PPW.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Distinct items, one count for the two kinds of owner row'
                        Source = @(
                            'PowerBi_Counter'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'published-to-web'
                        Title = 'Items published to the web'
                        Value = @{
                            Agg = 'value'
                            Column = 'PublishedToWeb'
                            Format = 'whole'
                            View = 'PowerBi_Counter'
                        }
                    }
                    @{
                        Id = 'PPW.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'One row for each item and link owner'
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Public: link owners listed'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PPW.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Items counted once for each state of an owner'
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Public: link owner is an active member'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'OwnerState'
                                    Op = 'eq'
                                    Value = 'Active'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PPW.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'The account is disabled in the directory'
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Public: link owner is disabled'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'OwnerState'
                                    Op = 'eq'
                                    Value = 'Disabled'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PPW.5'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'The directory is loaded and does not hold the person'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Public: link owner is gone from the directory'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'OwnerState'
                                    Op = 'eq'
                                    Value = 'Gone'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PPW.6'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'A guest account'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Public: link owner is a guest'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'OwnerState'
                                    Op = 'eq'
                                    Value = 'Guest'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PPW.7'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Has no state; a person whose state cannot be told is here too'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Public: link owner is an application or a group'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'OwnerState'
                                    Op = 'empty'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PPW.8'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'The scan did not return the item'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Public: no known workspace'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'PlacedState'
                                    Op = 'ne'
                                    Value = 'Placed'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'PPW.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateWebLinkOwner'
                            'RuleWebOwner'
                        )
                        Note = 'The owner is disabled, gone or a guest'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Public: findings of the link owner rule'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'web-link-owner'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PPW.10'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Placed in a shared workspace'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Public: in the shared workspace kind'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'WorkspaceKind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PPW.11'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Placed in the workspace of one person'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Public: in a personal workspace'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'WorkspaceKind'
                                    Op = 'eq'
                                    Value = 'Personal'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PPW.12'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'The workspace is on a capacity'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Public: on a dedicated capacity'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'IsOnDedicatedCapacity'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'OwnerStateLabel'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PPW.13'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'One row for each item and link owner; empty is an application or a group.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Links'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 4
                        Title = 'Items by state of the link owner'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Links'
                            }
                        )
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'Exposure'
                                Op = 'eq'
                                Value = 'Internet'
                            }
                        )
                    }
                    @{
                        Category = 'ArtifactType'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PPW.14'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Report, dashboard, dataset and the rest, as the list gives them.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Links'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 4
                        Title = 'Items by kind'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Links'
                            }
                        )
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'Exposure'
                                Op = 'eq'
                                Value = 'Internet'
                            }
                        )
                    }
                    @{
                        Category = 'WorkspaceLabel'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'PPW.15'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Empty is an item the scan did not return.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Links'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 4
                        Title = 'Items by workspace'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Links'
                            }
                        )
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'Exposure'
                                Op = 'eq'
                                Value = 'Internet'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'ArtifactName'
                                Header = 'Item'
                            }
                            @{
                                Column = 'ArtifactType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'WorkspaceLabel'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'WorkspaceKind'
                                Header = 'Workspace kind'
                            }
                            @{
                                Column = 'CapacityName'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'OwnerName'
                                Header = 'Link owner'
                            }
                            @{
                                Column = 'OwnerPrincipalType'
                                Header = 'Owner kind'
                            }
                            @{
                                Column = 'OwnerStateLabel'
                                Header = 'Owner state'
                            }
                            @{
                                Column = 'PlacedState'
                                Header = 'Placed'
                            }
                            @{
                                Column = 'FirstSeenUtc'
                                Format = 'datetime'
                                Header = 'First seen'
                            }
                        )
                        Drill = @{
                            Key = 'WorkspaceKey'
                            Page = 'Workspace file'
                        }
                        Height = 'L'
                        Id = 'PPW.16'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiCapacities'
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Oldest first. First seen is the start of the oldest stored load that held the item. The workspace opens its file; an item the scan did not return has none.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'FirstSeenUtc'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ArtifactName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 12
                        Title = 'Items published to the web, one row each'
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'Exposure'
                                Op = 'eq'
                                Value = 'Internet'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'RuleTitle'
                                Header = 'Finding'
                            }
                            @{
                                Column = 'ObjectName'
                                Header = 'Item'
                            }
                            @{
                                Column = 'ObjectType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'What'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Height = 'L'
                        Id = 'PPW.17'
                        Kind = 'Table'
                        Note = 'The items of this page that a rule that is on has found; priority one is the highest.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RuleTitle'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ObjectName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Action'
                        Span = 12
                        Title = 'Findings on these items'
                        View = 'PowerBi_Action'
                        Where = @(
                            @{
                                Column = 'Rule'
                                Op = 'in'
                                Value = @(
                                    'published-to-web'
                                    'web-link-owner'
                                )
                            }
                        )
                    }
                )
            )
            Topic = 'published-to-web'
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Shared to the whole organisation'
            Question = 'Which items are shared by a link with the whole organisation, and who stands behind each link'
            Rows = @(
                , @(
                    @{
                        Id = 'PSO.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'PowerBi_Status'
                        Span = 12
                        Topic = 'shared-to-org'
                    }
                )
                , @(
                    @{
                        Id = 'PSO.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Items shared by a link with the whole organisation can be opened by anyone in the tenant who has the link; nobody outside the tenant can. It is less serious than a public link and is counted apart. The link owner is the owner of the link: the page shows who owns it and whether that account is still an active member, never who opened anything. An item with several link owners has one row for each. An item the scan did not return has no workspace and says so. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'PSO.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'Distinct items, one count for the two kinds of owner row'
                        Source = @(
                            'PowerBi_Counter'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'shared-to-org'
                        Title = 'Items shared with the whole organisation'
                        Value = @{
                            Agg = 'value'
                            Column = 'SharedToOrganisation'
                            Format = 'whole'
                            View = 'PowerBi_Counter'
                        }
                    }
                    @{
                        Id = 'PSO.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'One row for each item and link owner'
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Organisation: link owners listed'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PSO.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'Items counted once for each state of an owner'
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Organisation: link owner is an active member'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                                @{
                                    Column = 'OwnerState'
                                    Op = 'eq'
                                    Value = 'Active'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PSO.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'The account is disabled in the directory'
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Organisation: link owner is disabled'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                                @{
                                    Column = 'OwnerState'
                                    Op = 'eq'
                                    Value = 'Disabled'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PSO.5'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'The directory is loaded and does not hold the person'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Organisation: link owner is gone from the directory'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                                @{
                                    Column = 'OwnerState'
                                    Op = 'eq'
                                    Value = 'Gone'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PSO.6'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'A guest account'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Organisation: link owner is a guest'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                                @{
                                    Column = 'OwnerState'
                                    Op = 'eq'
                                    Value = 'Guest'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PSO.7'
                        Kind = 'Tile'
                        Note = 'Has no state; a person whose state cannot be told is here too'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Organisation: link owner is an application or a group'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                                @{
                                    Column = 'OwnerState'
                                    Op = 'empty'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PSO.8'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'The scan did not return the item'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Organisation: no known workspace'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                                @{
                                    Column = 'PlacedState'
                                    Op = 'ne'
                                    Value = 'Placed'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'PSO.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateOrgLinkOwner'
                            'RuleOrgOwner'
                        )
                        Note = 'The owner is disabled, gone or a guest'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Organisation: findings of the link owner rule'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'org-link-owner'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PSO.10'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'Placed in a shared workspace'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Organisation: in the shared workspace kind'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                                @{
                                    Column = 'WorkspaceKind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PSO.11'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Placed in the workspace of one person'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Organisation: in a personal workspace'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                                @{
                                    Column = 'WorkspaceKind'
                                    Op = 'eq'
                                    Value = 'Personal'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PSO.12'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'The workspace is on a capacity'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Organisation: on a dedicated capacity'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                                @{
                                    Column = 'IsOnDedicatedCapacity'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'OwnerStateLabel'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PSO.13'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'One row for each item and link owner; empty is an application or a group.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Links'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 4
                        Title = 'Items by state of the link owner'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Links'
                            }
                        )
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'Exposure'
                                Op = 'eq'
                                Value = 'Organisation'
                            }
                        )
                    }
                    @{
                        Category = 'ArtifactType'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PSO.14'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'Report, dashboard, dataset and the rest, as the list gives them.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Links'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 4
                        Title = 'Items by kind'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Links'
                            }
                        )
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'Exposure'
                                Op = 'eq'
                                Value = 'Organisation'
                            }
                        )
                    }
                    @{
                        Category = 'WorkspaceLabel'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'PSO.15'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'Empty is an item the scan did not return.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Links'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 4
                        Title = 'Items by workspace'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Links'
                            }
                        )
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'Exposure'
                                Op = 'eq'
                                Value = 'Organisation'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'ArtifactName'
                                Header = 'Item'
                            }
                            @{
                                Column = 'ArtifactType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                            @{
                                Column = 'WorkspaceLabel'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'WorkspaceKind'
                                Header = 'Workspace kind'
                            }
                            @{
                                Column = 'CapacityName'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'OwnerName'
                                Header = 'Link owner'
                            }
                            @{
                                Column = 'OwnerPrincipalType'
                                Header = 'Owner kind'
                            }
                            @{
                                Column = 'OwnerStateLabel'
                                Header = 'Owner state'
                            }
                            @{
                                Column = 'PlacedState'
                                Header = 'Placed'
                            }
                            @{
                                Column = 'FirstSeenUtc'
                                Format = 'datetime'
                                Header = 'First seen'
                            }
                        )
                        Drill = @{
                            Key = 'WorkspaceKey'
                            Page = 'Workspace file'
                        }
                        Height = 'L'
                        Id = 'PSO.16'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiCapacities'
                            'FeedPowerbiScan'
                            'FeedPowerbiSharedToOrg'
                        )
                        Note = 'Oldest first. First seen is the start of the oldest stored load that held the item. The workspace opens its file; an item the scan did not return has none.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'FirstSeenUtc'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ArtifactName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 12
                        Title = 'Items shared with the whole organisation, one row each'
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'Exposure'
                                Op = 'eq'
                                Value = 'Organisation'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'RuleTitle'
                                Header = 'Finding'
                            }
                            @{
                                Column = 'ObjectName'
                                Header = 'Item'
                            }
                            @{
                                Column = 'ObjectType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'What'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Height = 'L'
                        Id = 'PSO.17'
                        Kind = 'Table'
                        Note = 'The items of this page that a rule that is on has found; priority one is the highest.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RuleTitle'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ObjectName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Action'
                        Span = 12
                        Title = 'Findings on these items'
                        View = 'PowerBi_Action'
                        Where = @(
                            @{
                                Column = 'Rule'
                                Op = 'in'
                                Value = @(
                                    'shared-to-org'
                                    'org-link-owner'
                                )
                            }
                        )
                    }
                )
            )
            Topic = 'shared-to-org'
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Workspaces'
            Question = 'Which workspaces exist, whose they are, and which have nobody to answer for them'
            Rows = @(
                , @(
                    @{
                        Id = 'PWS.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'PowerBi_Status'
                        Span = 12
                        Topic = 'workspaces'
                    }
                )
                , @(
                    @{
                        Id = 'PWS.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The workspaces the scan returned, shared and personal, with their capacity and their Admins. A workspace with no active owner is a finding of the engine: no Admin, or every Admin disabled or gone from the directory; a classic workspace is left out because the scan does not return its users. The display name of a workspace is a label and is shown. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'PWS.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Every workspace the scan returned'
                        Source = @(
                            'PowerBi_WorkspaceDetail'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'workspaces'
                        Title = 'Workspaces scanned'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                        }
                    }
                    @{
                        Id = 'PWS.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Kind shared'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 6
                        Title = 'Shared workspaces'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PWS.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'The workspace of one person'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 6
                        Title = 'Personal workspaces'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Personal'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PWS.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Neither shared nor personal'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 6
                        Title = 'Other kinds'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'ne'
                                    Value = 'Personal'
                                }
                                @{
                                    Column = 'Kind'
                                    Op = 'ne'
                                    Value = 'Shared'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'PWS.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateWorkspaceNoOwner'
                            'RuleNoOwner'
                        )
                        Note = 'A finding of the engine; needs every source'
                        Source = @(
                            'PowerBi_Action'
                            'PowerBi_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'With no active owner'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'workspace-no-owner'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PWS.6'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'No row with the right Admin, in every kind and state'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 3
                        Title = 'Without an Admin'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                            Where = @(
                                @{
                                    Column = 'Owners'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PWS.7'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'As the scan counts them'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 3
                        Title = 'Reports in them'
                        Value = @{
                            Agg = 'sum'
                            Column = 'ReportCount'
                            Format = 'whole'
                            View = 'PowerBi_WorkspaceDetail'
                        }
                    }
                    @{
                        Id = 'PWS.8'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'As the scan counts them'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 3
                        Title = 'Datasets in them'
                        Value = @{
                            Agg = 'sum'
                            Column = 'DatasetCount'
                            Format = 'whole'
                            View = 'PowerBi_WorkspaceDetail'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Kind'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PWS.9'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Shared, personal or other, as the scan says.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Workspaces'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 4
                        Title = 'Workspaces by kind'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Workspaces'
                            }
                        )
                        View = 'PowerBi_WorkspaceDetail'
                    }
                    @{
                        Category = 'State'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PWS.10'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'The state the scan gives: active, deleted and the like.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Workspaces'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 4
                        Title = 'Workspaces by state'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Workspaces'
                            }
                        )
                        View = 'PowerBi_WorkspaceDetail'
                    }
                    @{
                        Category = 'CapacityLabel'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'PWS.11'
                        Kind = 'Chart'
                        Note = 'Empty is a workspace that is not on a dedicated capacity.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Workspaces'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 4
                        Title = 'Workspaces by capacity'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Workspaces'
                            }
                        )
                        View = 'PowerBi_WorkspaceDetail'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'PowerBi_WorkspaceUser'
                        )
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'ObjectName'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'ObjectType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'What'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Drill = @{
                            Key = 'ObjectKey'
                            Page = 'Workspace file'
                        }
                        Height = 'M'
                        Id = 'PWS.12'
                        Kind = 'Table'
                        Note = 'The finding of the engine for each; the workspace opens its file.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ObjectName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Action'
                        Span = 12
                        Title = 'Workspaces with no active owner'
                        View = 'PowerBi_Action'
                        Where = @(
                            @{
                                Column = 'Rule'
                                Op = 'eq'
                                Value = 'workspace-no-owner'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'WorkspaceName'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'CapacityLabel'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'CapacitySku'
                                Header = 'Capacity SKU'
                            }
                            @{
                                Column = 'ReportCount'
                                Format = 'whole'
                                Header = 'Reports'
                            }
                            @{
                                Column = 'DatasetCount'
                                Format = 'whole'
                                Header = 'Datasets'
                            }
                            @{
                                Column = 'UserCount'
                                Format = 'whole'
                                Header = 'People'
                            }
                            @{
                                Column = 'Owners'
                                Format = 'whole'
                                Header = 'Admins'
                            }
                            @{
                                Column = 'OwnersOk'
                                Format = 'whole'
                                Header = 'Active Admins'
                            }
                            @{
                                Column = 'OwnersLost'
                                Format = 'whole'
                                Header = 'Lost Admins'
                            }
                        )
                        Drill = @{
                            Key = 'WorkspaceKey'
                            Page = 'Workspace file'
                        }
                        Height = 'XL'
                        Id = 'PWS.13'
                        Kind = 'Table'
                        Note = 'Fewest Admins first. Admins who are active counts a group or an application, a guest and a person whose state is not known as well. The workspace opens its file.'
                        Sort = @(
                            @{
                                Column = 'Owners'
                                Order = 'asc'
                            }
                            @{
                                Column = 'WorkspaceName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 12
                        Title = 'Workspaces, one row each'
                        View = 'PowerBi_WorkspaceDetail'
                    }
                )
            )
            Topic = 'workspaces'
        }
        @{
            Filters = @()
            Name = 'Not placed'
            Question = 'Which shared items has the scan not placed in a workspace'
            Rows = @(
                , @(
                    @{
                        Id = 'PNP.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'PowerBi_Status'
                        Span = 12
                        Topic = 'not-placed'
                    }
                )
                , @(
                    @{
                        Id = 'PNP.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Shared items whose workspace the scan did not return: a dashboard or a dataflow the scan does not cover, a workspace it has not reached yet, or a scan that never completed. Such an item is shown as having no workspace and nothing is guessed from its name. It is not a verdict on the item: it is a gap in what the report can see. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'PNP.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Published to the web and shared to the organisation, counted apart'
                        Source = @(
                            'PowerBi_Counter'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'not-placed'
                        Title = 'Shared items with no known workspace'
                        Value = @{
                            Agg = 'value'
                            Column = 'NotPlaced'
                            Format = 'whole'
                            View = 'PowerBi_Counter'
                        }
                    }
                    @{
                        Id = 'PNP.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Public items without a known workspace'
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Public items with no known workspace'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'PlacedState'
                                    Op = 'ne'
                                    Value = 'Placed'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PNP.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Organisation links without a known workspace'
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Organisation items with no known workspace'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Organisation'
                                }
                                @{
                                    Column = 'PlacedState'
                                    Op = 'ne'
                                    Value = 'Placed'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PNP.4'
                        Kind = 'Tile'
                        Note = 'One row for each item and link owner'
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Shared items placed'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'PlacedState'
                                    Op = 'eq'
                                    Value = 'Placed'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'ArtifactType'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PNP.5'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'One row for each item and link owner.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Links'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Items with no known workspace, by kind'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Links'
                            }
                        )
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'PlacedState'
                                Op = 'ne'
                                Value = 'Placed'
                            }
                        )
                    }
                    @{
                        Category = 'Exposure'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PNP.6'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Internet is published to the web; organisation is a link for the whole organisation.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Links'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 6
                        Title = 'Items with no known workspace, by exposure'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Links'
                            }
                        )
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'PlacedState'
                                Op = 'ne'
                                Value = 'Placed'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'ArtifactName'
                                Header = 'Item'
                            }
                            @{
                                Column = 'ArtifactType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Exposure'
                                Header = 'Exposure'
                            }
                            @{
                                Column = 'OwnerName'
                                Header = 'Link owner'
                            }
                            @{
                                Column = 'OwnerStateLabel'
                                Header = 'Owner state'
                            }
                            @{
                                Column = 'PlacedState'
                                Header = 'Placed'
                            }
                            @{
                                Column = 'FirstSeenUtc'
                                Format = 'datetime'
                                Header = 'First seen'
                            }
                        )
                        Height = 'L'
                        Id = 'PNP.7'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphUsers'
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Published to the web comes first. Ask the link owner which workspace holds the item.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Exposure'
                                Order = 'asc'
                            }
                            @{
                                Column = 'FirstSeenUtc'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ArtifactName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 12
                        Title = 'Shared items with no known workspace'
                        View = 'PowerBi_Exposure'
                        Where = @(
                            @{
                                Column = 'PlacedState'
                                Op = 'ne'
                                Value = 'Placed'
                            }
                        )
                    }
                )
            )
            Topic = 'not-placed'
        }
        @{
            Filters = @()
            Name = 'Capacities'
            Question = 'Which capacities exist and which workspaces run on them'
            Rows = @(
                , @(
                    @{
                        Id = 'PCA.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'PowerBi_Status'
                        Span = 12
                        Topic = 'capacities'
                    }
                )
                , @(
                    @{
                        Id = 'PCA.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The capacities of the tenant and the workspaces on them. A workspace with no capacity name is not on a dedicated capacity. A capacity that is not active carries workspaces that may not work. No cost is shown: the pack has no price list. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'PCA.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiCapacities'
                            'FeedPowerbiScan'
                        )
                        Note = 'Capacities the tenant has'
                        Source = @(
                            'PowerBi_Counter'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'capacities'
                        Title = 'Capacities'
                        Value = @{
                            Agg = 'value'
                            Column = 'Capacities'
                            Format = 'whole'
                            View = 'PowerBi_Counter'
                        }
                    }
                    @{
                        Id = 'PCA.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'The scan says the workspace is on a capacity'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 6
                        Title = 'Workspaces on a dedicated capacity'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                            Where = @(
                                @{
                                    Column = 'IsOnDedicatedCapacity'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PCA.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Shared capacity'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 6
                        Title = 'Workspaces not on a dedicated capacity'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                            Where = @(
                                @{
                                    Column = 'IsOnDedicatedCapacity'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PCA.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiCapacities'
                            'FeedPowerbiScan'
                        )
                        Note = 'Suspended or paused by the service'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 6
                        Title = 'Workspaces on a capacity that is not active'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                            Where = @(
                                @{
                                    Column = 'CapacityState'
                                    Op = 'filled'
                                }
                                @{
                                    Column = 'CapacityState'
                                    Op = 'ne'
                                    Value = 'Active'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PCA.5'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Every workspace the scan returned'
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 3
                        Title = 'Workspaces scanned'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceDetail'
                        }
                    }
                    @{
                        Id = 'PCA.6'
                        Kind = 'Tile'
                        Note = 'Published or shared items placed on a capacity'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Shared items on a dedicated capacity'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'IsOnDedicatedCapacity'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PCA.7'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiPublishedToWeb'
                            'FeedPowerbiScan'
                        )
                        Note = 'Published to the web and placed on a capacity'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Public items on a dedicated capacity'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                            Where = @(
                                @{
                                    Column = 'Exposure'
                                    Op = 'eq'
                                    Value = 'Internet'
                                }
                                @{
                                    Column = 'IsOnDedicatedCapacity'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PCA.8'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiCapacities'
                            'FeedPowerbiScan'
                        )
                        Note = 'Reports of a workspace that has a capacity'
                        Source = 'PowerBi_ReportDetail'
                        Span = 3
                        Title = 'Reports on a dedicated capacity'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_ReportDetail'
                            Where = @(
                                @{
                                    Column = 'CapacityName'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'CapacityLabel'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'PCA.9'
                        Kind = 'Chart'
                        Note = 'Empty is a workspace that is not on a dedicated capacity.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Workspaces'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 4
                        Title = 'Workspaces by capacity'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Workspaces'
                            }
                        )
                        View = 'PowerBi_WorkspaceDetail'
                    }
                    @{
                        Category = 'CapacitySku'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PCA.10'
                        Kind = 'Chart'
                        Note = 'The size of the capacity as the service names it.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Workspaces'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 4
                        Title = 'Workspaces by capacity size'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Workspaces'
                            }
                        )
                        View = 'PowerBi_WorkspaceDetail'
                    }
                    @{
                        Category = 'CapacityState'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'PCA.11'
                        Kind = 'Chart'
                        Note = 'Empty is a workspace with no capacity.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Workspaces'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 4
                        Title = 'Workspaces by state of the capacity'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Workspaces'
                            }
                        )
                        View = 'PowerBi_WorkspaceDetail'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'CapacityLabel'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'CapacitySku'
                                Header = 'Size'
                            }
                            @{
                                Column = 'CapacityRegion'
                                Header = 'Region'
                            }
                            @{
                                Column = 'CapacityState'
                                Header = 'Capacity state'
                            }
                            @{
                                Column = 'WorkspaceName'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'ReportCount'
                                Format = 'whole'
                                Header = 'Reports'
                            }
                            @{
                                Column = 'DatasetCount'
                                Format = 'whole'
                                Header = 'Datasets'
                            }
                        )
                        Drill = @{
                            Key = 'WorkspaceKey'
                            Page = 'Workspace file'
                        }
                        Height = 'L'
                        Id = 'PCA.12'
                        Kind = 'Table'
                        Note = 'One row for each workspace; the capacity has no list of its own. The workspace opens its file.'
                        Sort = @(
                            @{
                                Column = 'CapacityName'
                                Order = 'asc'
                            }
                            @{
                                Column = 'WorkspaceName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 12
                        Title = 'Workspaces on a dedicated capacity'
                        View = 'PowerBi_WorkspaceDetail'
                        Where = @(
                            @{
                                Column = 'IsOnDedicatedCapacity'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'WorkspaceName'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'ReportCount'
                                Format = 'whole'
                                Header = 'Reports'
                            }
                            @{
                                Column = 'DatasetCount'
                                Format = 'whole'
                                Header = 'Datasets'
                            }
                            @{
                                Column = 'Owners'
                                Format = 'whole'
                                Header = 'Admins'
                            }
                        )
                        Drill = @{
                            Key = 'WorkspaceKey'
                            Page = 'Workspace file'
                        }
                        Height = 'L'
                        Id = 'PCA.13'
                        Kind = 'Table'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Shared capacity is not a defect; the list tells where a dedicated capacity is not in use.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'WorkspaceName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 12
                        Title = 'Workspaces not on a dedicated capacity'
                        View = 'PowerBi_WorkspaceDetail'
                        Where = @(
                            @{
                                Column = 'IsOnDedicatedCapacity'
                                Op = 'eq'
                                Value = 0
                            }
                        )
                    }
                )
            )
            Topic = 'capacities'
        }
        @{
            Filters = @()
            Name = 'Indicators'
            Question = 'Which rules stand behind the action list'
            RailHint = 'Reads the rules; no status topic of its own'
            Rows = @(
                , @(
                    @{
                        Id = 'PIN.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The rules behind the open list. On means evaluated and in the list; only observed means evaluated and recorded but not in the list; off means not evaluated. A rule can be on and still find nothing while the data it reads is not collected: the tile of the rule on the Action list says so in words.'
                    }
                )
                , @(
                    @{
                        Id = 'PIN.1'
                        Kind = 'Tile'
                        Note = 'Every rule of the pack'
                        Source = 'PowerBi_Rule'
                        Span = 3
                        Title = 'Rules'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Rule'
                        }
                    }
                    @{
                        Id = 'PIN.2'
                        Kind = 'Tile'
                        Note = 'In the open list'
                        Source = 'PowerBi_Rule'
                        Span = 3
                        Title = 'Rules that are on'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Rule'
                            Where = @(
                                @{
                                    Column = 'Mode'
                                    Op = 'eq'
                                    Value = 'On'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PIN.3'
                        Kind = 'Tile'
                        Note = 'Recorded, not in the open list'
                        Source = 'PowerBi_Rule'
                        Span = 3
                        Title = 'Rules only observed'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Rule'
                            Where = @(
                                @{
                                    Column = 'Mode'
                                    Op = 'eq'
                                    Value = 'Observe'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PIN.4'
                        Kind = 'Tile'
                        Note = 'Not evaluated'
                        Source = 'PowerBi_Rule'
                        Span = 3
                        Title = 'Rules that are off'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Rule'
                            Where = @(
                                @{
                                    Column = 'Mode'
                                    Op = 'eq'
                                    Value = 'Off'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PIN.5'
                        Kind = 'Tile'
                        Note = 'A row of the setup table changed the default'
                        Source = 'PowerBi_Rule'
                        Span = 6
                        Title = 'Rules with a setup row'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Rule'
                            Where = @(
                                @{
                                    Column = 'Source'
                                    Op = 'eq'
                                    Value = 'Setup table'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PIN.6'
                        Kind = 'Tile'
                        Note = 'No row in the setup table'
                        Source = 'PowerBi_Rule'
                        Span = 6
                        Title = 'Rules at their default'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Rule'
                            Where = @(
                                @{
                                    Column = 'Source'
                                    Op = 'eq'
                                    Value = 'Default'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Meaning'
                                Header = 'What the rule finds'
                            }
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority now'
                            }
                            @{
                                Column = 'DefaultPriority'
                                Format = 'whole'
                                Header = 'Default priority'
                            }
                            @{
                                Column = 'Mode'
                                Header = 'Mode'
                            }
                            @{
                                Column = 'Source'
                                Header = 'From'
                            }
                        )
                        Height = 'M'
                        Id = 'PIN.7'
                        Kind = 'Table'
                        Note = 'Priority one is the highest. The mode is On, Observe or Off. From says whether the priority and the mode are the default or a row of the setup table.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Meaning'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Rule'
                        Span = 12
                        Title = 'The rules behind the action list'
                        View = 'PowerBi_Rule'
                    }
                )
                , @(
                    @{
                        Id = 'PIN.20'
                        Kind = 'Tile'
                        Note = 'Every feed the rule reads has a complete load'
                        Source = 'Mgg_RuleState'
                        Span = 4
                        Title = 'Rules evaluated'
                        Value = @{
                            Agg = 'count'
                            View = 'Mgg_RuleState'
                            Where = @(
                                @{
                                    Column = 'Pack'
                                    Op = 'eq'
                                    Value = 'powerbi'
                                }
                                @{
                                    Column = 'State'
                                    Op = 'eq'
                                    Value = 'Evaluated'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PIN.21'
                        Kind = 'Tile'
                        Note = 'A feed the rule reads has only a partial load'
                        Source = 'Mgg_RuleState'
                        Span = 4
                        Title = 'Rules evaluated in part'
                        Value = @{
                            Agg = 'count'
                            View = 'Mgg_RuleState'
                            Where = @(
                                @{
                                    Column = 'Pack'
                                    Op = 'eq'
                                    Value = 'powerbi'
                                }
                                @{
                                    Column = 'State'
                                    Op = 'eq'
                                    Value = 'Partial'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'PIN.22'
                        Kind = 'Tile'
                        Note = 'The rule gives no finding until its source is collected'
                        Source = 'Mgg_RuleState'
                        Span = 4
                        Title = 'Rules whose source is not collected'
                        Value = @{
                            Agg = 'count'
                            View = 'Mgg_RuleState'
                            Where = @(
                                @{
                                    Column = 'Pack'
                                    Op = 'eq'
                                    Value = 'powerbi'
                                }
                                @{
                                    Column = 'State'
                                    Op = 'eq'
                                    Value = 'Not collected'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'State'
                        Form = 'bars'
                        Height = 'S'
                        Id = 'PIN.23'
                        Kind = 'Chart'
                        Note = 'Evaluated, evaluated in part, or not collected. A rule that is not collected gives no finding, so its count is words, never zero.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Rules'
                            }
                        )
                        Source = 'Mgg_RuleState'
                        Span = 12
                        Title = 'Rules by what the engine could say'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Rules'
                            }
                        )
                        View = 'Mgg_RuleState'
                        Where = @(
                            @{
                                Column = 'Pack'
                                Op = 'eq'
                                Value = 'powerbi'
                            }
                        )
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @()
            Name = 'About'
            Question = 'How old the data is, and what the report cannot see'
            Rows = @(
                , @(
                    @{
                        Id = 'PAB.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'PowerBi_Status'
                        Span = 12
                        Topic = 'data-age'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'PAB.1'
                        Kind = 'Tile'
                        Note = 'Sources of this pack whose last load is older than expected'
                        Source = @(
                            'Mgg_PackFreshnessKept'
                            'PowerBi_Status'
                        )
                        Span = 6
                        StateFrom = 'data-age'
                        Title = 'Sources not fresh'
                        Value = @{
                            Agg = 'count'
                            View = 'Mgg_PackFreshnessKept'
                            Where = @(
                                @{
                                    Column = 'Pack'
                                    Op = 'eq'
                                    Value = 'powerbi'
                                }
                                @{
                                    Column = 'Feed'
                                    Op = 'filled'
                                }
                                @{
                                    Column = 'State'
                                    Op = 'ne'
                                    Value = 'Fresh'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'PAB.2'
                        Kind = 'Tile'
                        Note = 'Every source the pack reads'
                        Source = 'Mgg_PackFreshnessKept'
                        Span = 6
                        Title = 'Sources of this pack'
                        Value = @{
                            Agg = 'count'
                            View = 'Mgg_PackFreshnessKept'
                            Where = @(
                                @{
                                    Column = 'Pack'
                                    Op = 'eq'
                                    Value = 'powerbi'
                                }
                                @{
                                    Column = 'Feed'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'PAB.3'
                        Kind = 'Tile'
                        Note = 'The oldest of the newest complete loads of the sources'
                        Source = 'PowerBi_PackStatus'
                        Span = 6
                        Title = 'Oldest complete load (UTC)'
                        Value = @{
                            Agg = 'value'
                            Column = 'OldestCompleteUtc'
                            Format = 'datetime'
                            View = 'PowerBi_PackStatus'
                        }
                    }
                    @{
                        Id = 'PAB.4'
                        Kind = 'Tile'
                        Note = 'Customer setup tables of this pack that hold a row'
                        Source = 'PowerBi_PackStatus'
                        Span = 6
                        Title = 'Setup tables filled'
                        Value = @{
                            Agg = 'value'
                            Column = 'SetupFilled'
                            Format = 'whole'
                            View = 'PowerBi_PackStatus'
                        }
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Feed'
                                Header = 'Source'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'LastCompleteUtc'
                                Format = 'datetime'
                                Header = 'Last complete (UTC)'
                            }
                            @{
                                Column = 'AgeMinutes'
                                Format = 'whole'
                                Header = 'Age, minutes'
                            }
                            @{
                                Column = 'CadenceMinutes'
                                Format = 'whole'
                                Header = 'Expected every, minutes'
                            }
                            @{
                                Column = 'LastLoadStatus'
                                Header = 'Last load'
                            }
                            @{
                                Column = 'StaleItems'
                                Format = 'whole'
                                Header = 'Items out of date'
                            }
                        )
                        Height = 'M'
                        Id = 'PAB.5'
                        Kind = 'Table'
                        Note = 'Times are in UTC; age and the expected interval are in minutes.'
                        Sort = @(
                            @{
                                Column = 'State'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Feed'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mgg_PackFreshnessKept'
                        Span = 12
                        Title = 'Data as of, per source'
                        View = 'Mgg_PackFreshnessKept'
                        Where = @(
                            @{
                                Column = 'Pack'
                                Op = 'eq'
                                Value = 'powerbi'
                            }
                            @{
                                Column = 'Feed'
                                Op = 'filled'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'SetupNote'
                                Header = 'What is set up'
                            }
                            @{
                                Column = 'SetupCount'
                                Format = 'whole'
                                Header = 'Setup tables'
                            }
                            @{
                                Column = 'SetupFilled'
                                Format = 'whole'
                                Header = 'Filled'
                            }
                            @{
                                Column = 'DataAsOfSentence'
                                Header = 'Data as of'
                            }
                        )
                        Height = 'S'
                        Id = 'PAB.6'
                        Kind = 'Table'
                        Note = 'The rule table is optional; the default of every rule is in force while no row is set.'
                        Sort = @(
                            @{
                                Column = 'SetupNote'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_PackStatus'
                        Span = 12
                        Title = 'Setup of this pack'
                        View = 'PowerBi_PackStatus'
                    }
                )
                , @(
                    @{
                        Id = 'PAB.7'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Signals, not proof. Every figure names the view it comes from. The report adds nothing of its own: it shows what the Power BI pack says.'
                    }
                )
                , @(
                    @{
                        Id = 'PAB.8'
                        Kind = 'Note'
                        Span = 12
                        Text = 'What this report cannot see. The pack reads the two lists of widely shared items, the workspace scan with its reports, datasets and workspace users, and the capacities. It does not know who opened an item or how often, the rights a person holds on a single report, the sensitivity label names, items that were shared to a person or to a group, or what a capacity costs. A workspace the scan has not reached has no row, and an item whose workspace is not returned is shown as not placed.'
                    }
                )
            )
            Topic = 'data-age'
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Export'
            Question = 'The lists of the pack to take away'
            RailHint = 'Lists to take away; no status topic of its own'
            Rows = @(
                , @(
                    @{
                        Id = 'PEX.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The lists of the pack, one row each, as the views hold them. No usage and no sign-in is in any list; nobody who did an action is shown, only the owners of links and workspaces. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Exposure'
                                Header = 'Exposure'
                            }
                            @{
                                Column = 'ArtifactName'
                                Header = 'Item'
                            }
                            @{
                                Column = 'ArtifactType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                            @{
                                Column = 'WorkspaceLabel'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'WorkspaceKind'
                                Header = 'Workspace kind'
                            }
                            @{
                                Column = 'CapacityName'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'OwnerName'
                                Header = 'Link owner'
                            }
                            @{
                                Column = 'OwnerPrincipalType'
                                Header = 'Owner kind'
                            }
                            @{
                                Column = 'OwnerStateLabel'
                                Header = 'Owner state'
                            }
                            @{
                                Column = 'PlacedState'
                                Header = 'Placed'
                            }
                            @{
                                Column = 'FirstSeenUtc'
                                Format = 'datetime'
                                Header = 'First seen'
                            }
                        )
                        Drill = @{
                            Key = 'WorkspaceKey'
                            Page = 'Workspace file'
                        }
                        Height = 'XL'
                        Id = 'PEX.1'
                        Kind = 'Table'
                        Note = 'Published to the web and shared with the organisation, counted apart. The workspace opens its file.'
                        Sort = @(
                            @{
                                Column = 'Exposure'
                                Order = 'asc'
                            }
                            @{
                                Column = 'FirstSeenUtc'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ArtifactName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 12
                        Title = 'Shared items, one row each'
                        View = 'PowerBi_Exposure'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'WorkspaceName'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'CapacityLabel'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'CapacitySku'
                                Header = 'Capacity SKU'
                            }
                            @{
                                Column = 'CapacityRegion'
                                Header = 'Region'
                            }
                            @{
                                Column = 'ReportCount'
                                Format = 'whole'
                                Header = 'Reports'
                            }
                            @{
                                Column = 'DatasetCount'
                                Format = 'whole'
                                Header = 'Datasets'
                            }
                            @{
                                Column = 'UserCount'
                                Format = 'whole'
                                Header = 'People'
                            }
                            @{
                                Column = 'Owners'
                                Format = 'whole'
                                Header = 'Admins'
                            }
                            @{
                                Column = 'OwnersOk'
                                Format = 'whole'
                                Header = 'Active Admins'
                            }
                            @{
                                Column = 'OwnersLost'
                                Format = 'whole'
                                Header = 'Lost Admins'
                            }
                        )
                        Drill = @{
                            Key = 'WorkspaceKey'
                            Page = 'Workspace file'
                        }
                        Height = 'XL'
                        Id = 'PEX.2'
                        Kind = 'Table'
                        Note = 'Every workspace the scan returned. The workspace opens its file.'
                        Sort = @(
                            @{
                                Column = 'WorkspaceName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 12
                        Title = 'Workspaces, one row each'
                        View = 'PowerBi_WorkspaceDetail'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'ReportName'
                                Header = 'Report'
                            }
                            @{
                                Column = 'WorkspaceName'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'WorkspaceKind'
                                Header = 'Workspace kind'
                            }
                            @{
                                Column = 'CapacityName'
                                Header = 'Capacity'
                            }
                        )
                        Drill = @{
                            Key = 'WorkspaceKey'
                            Page = 'Workspace file'
                        }
                        Height = 'XL'
                        Id = 'PEX.3'
                        Kind = 'Table'
                        Note = 'Every report the scan returned.'
                        Sort = @(
                            @{
                                Column = 'WorkspaceName'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ReportName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_ReportDetail'
                        Span = 12
                        Title = 'Reports, one row each'
                        View = 'PowerBi_ReportDetail'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'RuleTitle'
                                Header = 'Finding'
                            }
                            @{
                                Column = 'ObjectName'
                                Header = 'Item or workspace'
                            }
                            @{
                                Column = 'ObjectType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'What'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Height = 'XL'
                        Id = 'PEX.4'
                        Kind = 'Table'
                        Note = 'The open list of the rules that are on.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RuleTitle'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ObjectName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Action'
                        Span = 12
                        Title = 'Open findings, one row each'
                        View = 'PowerBi_Action'
                    }
                )
            )
            Topic = $null
        }
        @{
            DrillKey = 'Workspace'
            Filters = @(
                'Workspace'
            )
            Hidden = $true
            ListsFindings = $true
            Name = 'Workspace file'
            NothingChosen = 'Empty until one workspace is chosen'
            Question = 'Everything about one workspace'
            RailHint = 'Opened from a row of any table that names a workspace'
            Rows = @(
                , @(
                    @{
                        Id = 'PWF.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Opened from a row of any table that names a workspace. The display name of a workspace, a report and a capacity is a label and is shown. The people with a right on the workspace are relations of it: the Admins are its owners. Nothing says who opened or changed anything. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'WorkspaceName'
                                Header = 'Workspace'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'CapacityLabel'
                                Header = 'Capacity'
                            }
                            @{
                                Column = 'CapacitySku'
                                Header = 'Size'
                            }
                            @{
                                Column = 'CapacityRegion'
                                Header = 'Region'
                            }
                            @{
                                Column = 'CapacityState'
                                Header = 'Capacity state'
                            }
                            @{
                                Column = 'ReportCount'
                                Format = 'whole'
                                Header = 'Reports'
                            }
                            @{
                                Column = 'DatasetCount'
                                Format = 'whole'
                                Header = 'Datasets'
                            }
                            @{
                                Column = 'UserCount'
                                Format = 'whole'
                                Header = 'People'
                            }
                            @{
                                Column = 'Owners'
                                Format = 'whole'
                                Header = 'Admins'
                            }
                            @{
                                Column = 'OwnersOk'
                                Format = 'whole'
                                Header = 'Active Admins'
                            }
                            @{
                                Column = 'OwnersLost'
                                Format = 'whole'
                                Header = 'Lost Admins'
                            }
                        )
                        Height = 'S'
                        Id = 'PWF.1'
                        Kind = 'Table'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'As the scan returned it.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'WorkspaceName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_WorkspaceDetail'
                        Span = 12
                        Title = 'The workspace'
                        View = 'PowerBi_WorkspaceDetail'
                    }
                )
                , @(
                    @{
                        Id = 'PWF.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'The open list for this workspace'
                        Source = 'PowerBi_Action'
                        Span = 3
                        Title = 'Findings for this workspace'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_Action'
                        }
                    }
                    @{
                        Id = 'PWF.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Reports the scan returned for it'
                        Source = 'PowerBi_ReportDetail'
                        Span = 3
                        Title = 'Reports in it'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_ReportDetail'
                        }
                    }
                    @{
                        Id = 'PWF.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'Published or shared items the scan placed here'
                        Source = 'PowerBi_Exposure'
                        Span = 3
                        Title = 'Shared items placed in it'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ArtifactKey'
                            View = 'PowerBi_Exposure'
                        }
                    }
                    @{
                        Id = 'PWF.5'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedPowerbiScan'
                        )
                        Note = 'One row for each person, group or application'
                        Source = 'PowerBi_WorkspaceUser'
                        Span = 3
                        Title = 'People with a right'
                        Value = @{
                            Agg = 'count'
                            View = 'PowerBi_WorkspaceUser'
                        }
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Name'
                            }
                            @{
                                Column = 'PrincipalType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                            @{
                                Column = 'PersonState'
                                Header = 'State'
                            }
                        )
                        Height = 'M'
                        Id = 'PWF.6'
                        Kind = 'Table'
                        Note = 'Relations of the workspace. The state is empty for a group or an application.'
                        Sort = @(
                            @{
                                Column = 'AccessRight'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_WorkspaceUser'
                        Span = 6
                        Title = 'People with a right on it'
                        View = 'PowerBi_WorkspaceUser'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'ReportName'
                                Header = 'Report'
                            }
                            @{
                                Column = 'CapacityName'
                                Header = 'Capacity'
                            }
                        )
                        Height = 'M'
                        Id = 'PWF.7'
                        Kind = 'Table'
                        Note = 'Reports the scan returned.'
                        Sort = @(
                            @{
                                Column = 'ReportName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_ReportDetail'
                        Span = 6
                        Title = 'Reports in it'
                        View = 'PowerBi_ReportDetail'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Exposure'
                                Header = 'Exposure'
                            }
                            @{
                                Column = 'ArtifactName'
                                Header = 'Item'
                            }
                            @{
                                Column = 'ArtifactType'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'OwnerName'
                                Header = 'Link owner'
                            }
                            @{
                                Column = 'OwnerStateLabel'
                                Header = 'Owner state'
                            }
                            @{
                                Column = 'FirstSeenUtc'
                                Format = 'datetime'
                                Header = 'First seen'
                            }
                        )
                        Height = 'M'
                        Id = 'PWF.8'
                        Kind = 'Table'
                        Note = 'Published to the web comes first.'
                        Sort = @(
                            @{
                                Column = 'Exposure'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ArtifactName'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Exposure'
                        Span = 12
                        Title = 'Shared items placed in it'
                        View = 'PowerBi_Exposure'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'RuleTitle'
                                Header = 'Finding'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'What'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Height = 'S'
                        Id = 'PWF.9'
                        Kind = 'Table'
                        Note = 'Only a workspace with no active owner has a finding of its own; the findings of its items are on the Published to web and Shared pages.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                        )
                        Source = 'PowerBi_Action'
                        Span = 12
                        Title = 'Findings for this workspace'
                        View = 'PowerBi_Action'
                    }
                )
            )
            Topic = $null
        }
    )
}
