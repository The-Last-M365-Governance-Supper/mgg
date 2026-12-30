# Page definition of the mailboxes pack in one file: data only, pages in the order of the side rail.
@{
    Format = 1
    Pack = 'mailboxes'
    Title = 'Mailboxes'
    StatusView = 'Mailbox_Status'
    VerdictView = 'Mailbox_Verdict'
    PackStatusView = 'Mailbox_PackStatus'
    Needs = @{
        ChangesKnown = @{
            View = 'Mailbox_Status'
            Where = @(
                @{
                    Column = 'Topic'
                    Op = 'eq'
                    Value = 'changes'
                }
                @{
                    Column = 'Figure'
                    Op = 'filled'
                }
            )
            Words = 'Not comparable'
        }
        MarkMailboxAccessSummaryUsers = @{
            Holds = @(
                @{
                    Column = 'Collected'
                    Op = 'eq'
                    Value = 'complete'
                }
            )
            Mark = $true
            View = 'Mgg_ViewFeedState'
            Where = @(
                @{
                    Column = 'View'
                    Op = 'eq'
                    Value = 'Mailbox_AccessSummary'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-users'
                }
            )
            Words = 'Partly collected'
        }
        RestsMailboxAccessFolderMbx = @{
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
                    Value = 'Mailbox_Access'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxAccessFullAccessMbx = @{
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
                    Value = 'Mailbox_Access'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxAccessMbx = @{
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
                    Value = 'Mailbox_Access'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'exo-mailboxes'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxAccessMbxSendAs = @{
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
                    Value = 'Mailbox_Access'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxAccessSummaryFolderFullAccessMbxSendAsStatsUsage = @{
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
                    Value = 'Mailbox_AccessSummary'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailbox-statistics'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-report-mailbox-usage'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsage = @{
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
                    Value = 'Mailbox_AccessSummary'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-report-mailbox-usage'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsageUsers = @{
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
                    Value = 'Mailbox_AccessSummary'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-report-mailbox-usage'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsers = @{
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
                    Value = 'Mailbox_AccessSummary'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxCounterFolderMbx = @{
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
                    Value = 'Mailbox_Counter'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxCounterFullAccessMbx = @{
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
                    Value = 'Mailbox_Counter'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxCounterMbx = @{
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
                    Value = 'Mailbox_Counter'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'exo-mailboxes'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxCounterMbxSendAs = @{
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
                    Value = 'Mailbox_Counter'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxExternalTrusteeFolderFullAccessMbxSendAs = @{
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
                    Value = 'Mailbox_ExternalTrustee'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxExternalTrusteeFolderFullAccessMbxSendAsUsers = @{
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
                    Value = 'Mailbox_ExternalTrustee'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxFolderAnonymousFolderMbx = @{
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
                    Value = 'Mailbox_FolderAnonymous'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailboxes'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxInventoryMbx = @{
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
                    Value = 'Mailbox_Inventory'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'exo-mailboxes'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxInventoryMbxUsage = @{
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
                    Value = 'Mailbox_Inventory'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-report-mailbox-usage'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxNearQuotaMbxUsage = @{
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
                    Value = 'Mailbox_NearQuota'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-report-mailbox-usage'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxObjectEntityMbx = @{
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
                    Value = 'Mailbox_ObjectEntity'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'exo-mailboxes'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxObjectEntityMbxUsers = @{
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
                    Value = 'Mailbox_ObjectEntity'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers = @{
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
                    Value = 'Mailbox_OrphanTrustee'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxSharedNoDelegateFolderFullAccessMbxSendAs = @{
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
                    Value = 'Mailbox_SharedNoDelegate'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxSharedNoDelegateFolderFullAccessMbxSendAsStatsUsageUsers = @{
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
                    Value = 'Mailbox_SharedNoDelegate'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailbox-statistics'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-report-mailbox-usage'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxSharedNoDelegateFullAccessMbxSendAsUsage = @{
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
                    Value = 'Mailbox_SharedNoDelegate'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-report-mailbox-usage'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxTrusteeFolderFullAccessMbxSendAsUsers = @{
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
                    Value = 'Mailbox_Trustee'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailbox-folder-permissions'
                        'exo-mailbox-permissions'
                        'exo-mailboxes'
                        'exo-recipient-permissions'
                        'graph-users'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RestsMailboxUnusedMbxUsage = @{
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
                    Value = 'Mailbox_Unused'
                }
                @{
                    Column = 'Feed'
                    Op = 'in'
                    Value = @(
                        'exo-mailboxes'
                        'graph-report-mailbox-usage'
                    )
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RulesEvaluated = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'mailboxes'
                }
                @{
                    Column = 'State'
                    Op = 'eq'
                    Value = 'Evaluated'
                }
            )
            Words = 'Not evaluated'
        }
    }
    Dimensions = @{
        Entity = @{
            Key = 'EntityLabel'
            Label = 'EntityLabel'
            Title = 'Entity'
            View = 'Mailbox_Entity'
            Within = 'EntityGroup'
        }
        EntityGroup = @{
            Key = 'EntityGroupLabel'
            Label = 'EntityGroupLabel'
            Title = 'Entity group'
            View = 'Mailbox_Entity'
        }
        Mailbox = @{
            Key = 'MailboxKey'
            Label = 'UserPrincipalName'
            Search = $true
            Title = 'Mailbox'
            View = 'Mailbox_Inventory'
        }
        MailboxType = @{
            Key = 'MailboxType'
            Label = 'MailboxType'
            Title = 'Type of mailbox'
            View = 'Mailbox_Inventory'
        }
        ObjectEntity = @{
            Key = 'EntityLabel'
            Label = 'EntityLabel'
            Title = 'Entity'
            View = 'Mailbox_ObjectEntity'
            Within = 'ObjectEntityGroup'
        }
        ObjectEntityGroup = @{
            Key = 'EntityGroupLabel'
            Label = 'EntityGroupLabel'
            Title = 'Entity group'
            View = 'Mailbox_ObjectEntity'
        }
        Priority = @{
            Key = 'Priority'
            Label = 'Priority'
            Title = 'Priority'
            View = 'Mailbox_Rule'
        }
        Rule = @{
            Key = 'Rule'
            Label = 'Title'
            Title = 'Finding'
            View = 'Mailbox_Rule'
        }
    }
    Views = @{
        Mailbox_Access = @{
            Mailbox = 'MailboxKey'
            MailboxType = 'MailboxType'
        }
        Mailbox_AccessChange = @{
            Mailbox = 'MailboxKey'
        }
        Mailbox_AccessSummary = @{
            Mailbox = 'MailboxKey'
            MailboxType = 'MailboxType'
        }
        Mailbox_Action = @{
            Entity = 'EntityLabel'
            EntityGroup = 'EntityGroupLabel'
            Priority = 'Priority'
            Rule = 'Rule'
        }
        Mailbox_ExternalTrustee = @{
            Mailbox = 'MailboxKey'
            MailboxType = 'MailboxType'
        }
        Mailbox_FolderAnonymous = @{
            Mailbox = 'MailboxKey'
            MailboxType = 'MailboxType'
        }
        Mailbox_Inventory = @{
            Mailbox = 'MailboxKey'
            MailboxType = 'MailboxType'
        }
        Mailbox_NearQuota = @{
            Mailbox = 'MailboxKey'
            MailboxType = 'MailboxType'
        }
        Mailbox_ObjectEntity = @{
            ObjectEntity = 'EntityLabel'
            ObjectEntityGroup = 'EntityGroupLabel'
        }
        Mailbox_OrphanTrustee = @{
            Entity = 'EntityLabel'
            EntityGroup = 'EntityGroupLabel'
            Mailbox = 'MailboxKey'
            MailboxType = 'MailboxType'
        }
        Mailbox_SharedNoDelegate = @{
            Mailbox = 'MailboxKey'
        }
        Mailbox_Unused = @{
            Mailbox = 'MailboxKey'
            MailboxType = 'MailboxType'
        }
    }
    Pages = @(
        @{
            Filters = @()
            Name = 'Briefing'
            Question = 'What to read first'
            RailHint = 'What to read first'
            Rows = @(
                , @(
                    @{
                        Id = 'BR.0'
                        Kind = 'Verdict'
                        Size = 'Lead'
                        Source = 'Mailbox_Verdict'
                        Span = 12
                        Verdict = 'first-look'
                    }
                )
                , @(
                    @{
                        Id = 'BR.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Every shared mailbox in the list'
                        Source = 'Mailbox_Inventory'
                        Span = 3
                        Title = 'Shared mailboxes'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'BR.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxSharedNoDelegateFolderFullAccessMbxSendAs'
                        )
                        Note = 'Full Access was read and nobody holds any right'
                        Source = 'Mailbox_SharedNoDelegate'
                        Span = 3
                        Title = 'Nobody can open them'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_SharedNoDelegate'
                        }
                    }
                    @{
                        Id = 'BR.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'Shared mailboxes: entries for a deleted, disabled or unknown account'
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 3
                        Title = 'Access entries to clean up'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_OrphanTrustee'
                            Where = @(
                                @{
                                    Column = 'MailboxType'
                                    Op = 'eq'
                                    Value = 'SharedMailbox'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'BR.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsage'
                        )
                        Note = 'Shared mailboxes the usage report shows no use for'
                        Source = 'Mailbox_AccessSummary'
                        Span = 3
                        Title = 'No use, people can still open'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                                @{
                                    Column = 'ActivityStatus'
                                    Op = 'eq'
                                    Value = 'Unused'
                                }
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'eq'
                                    Value = 'Has delegates'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'ActivityStatus'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'BR.5'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsMailboxInventoryMbxUsage'
                        )
                        Note = 'Use is the usage report''s word, counted to its own refresh date.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        Title = 'Shared mailboxes, by use'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Mailbox_Inventory'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Shared'
                            }
                        )
                    }
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Category = 'PathLabel'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'BR.6'
                        Kind = 'Chart'
                        Note = 'Entries of shared mailboxes: a mailbox, a holder and a right each.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Entries'
                            }
                        )
                        Source = 'Mailbox_Access'
                        Span = 4
                        Title = 'Who can open, by right'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Entries'
                            }
                        )
                        View = 'Mailbox_Access'
                        Where = @(
                            @{
                                Column = 'IsRoutine'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsDeny'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsAccess'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'MailboxType'
                                Op = 'eq'
                                Value = 'SharedMailbox'
                            }
                        )
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'Delegates'
                                Format = 'whole'
                                Header = 'Holders'
                            }
                            @{
                                Column = 'ActivityStatus'
                                Header = 'Use'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'L'
                        Id = 'BR.7'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsageUsers'
                        )
                        Note = 'Shared mailboxes, most holders first. Open a mailbox for its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Delegates'
                                Order = 'desc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_AccessSummary'
                        Span = 4
                        Title = 'Mailboxes with the most holders'
                        View = 'Mailbox_AccessSummary'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Shared'
                            }
                        )
                    }
                )
            )
            Topic = $null
            WaitsForViews = @(
                'Mailbox_AccessChange'
            )
        }
        @{
            Filters = @()
            Name = 'Overview'
            Question = 'How many mailboxes of each kind there are, and what the pack says about them'
            Rows = @(
                , @(
                    @{
                        Id = 'OV.0a'
                        Kind = 'Verdict'
                        Size = 'Lead'
                        Source = 'Mailbox_Verdict'
                        Span = 12
                        Verdict = 'first-look'
                    }
                )
                , @(
                    @{
                        Id = 'OV.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Every kind'
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        StateFrom = 'overview'
                        Title = 'Mailboxes'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                        }
                    }
                    @{
                        Id = 'OV.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Part of the mailboxes'
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        Title = 'User mailboxes'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'User'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'OV.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Part of the mailboxes'
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        Title = 'Shared mailboxes'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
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
                        Id = 'OV.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Part of the mailboxes'
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        Title = 'Room mailboxes'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Room'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'OV.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Part of the mailboxes'
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        Title = 'Equipment mailboxes'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Equipment'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'OV.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Scheduling and any other type; part of the mailboxes'
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        Title = 'Other kinds'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'in'
                                    Value = @(
                                        'Scheduling'
                                        'Other'
                                    )
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'OV.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'The open list of the rules that are on'
                        Source = @(
                            'Mailbox_Action'
                            'Mgg_RuleState'
                        )
                        Span = 4
                        StateFrom = 'actions'
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Action'
                        }
                    }
                    @{
                        Id = 'OV.8'
                        Kind = 'Tile'
                        Needs = @(
                            'ChangesKnown'
                        )
                        Note = 'Gained and lost since the previous stored load'
                        Source = @(
                            'Mailbox_AccessChange'
                            'Mailbox_Status'
                        )
                        Span = 4
                        StateFrom = 'changes'
                        Title = 'Access changes'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessChange'
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_Name'
                        )
                        Id = 'OV.9'
                        Kind = 'Tile'
                        Note = 'People and accounts that hold a right on a mailbox'
                        Source = 'Mailbox_Access'
                        Span = 4
                        StateFrom = 'access'
                        Title = 'Holders'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'TrusteeId'
                            View = 'Mailbox_Access'
                            Where = @(
                                @{
                                    Column = 'IsRoutine'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsDeny'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsAccess'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'TrusteeKind'
                                    Op = 'ne'
                                    Value = 'Everyone'
                                }
                                @{
                                    Column = 'TrusteeKind'
                                    Op = 'ne'
                                    Value = 'Anonymous'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Kind'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'OV.10'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'One bar per kind of mailbox.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        Title = 'Mailboxes, by kind'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Mailbox_Inventory'
                    }
                    @{
                        Category = 'ActivityStatus'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'OV.11'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsMailboxInventoryMbxUsage'
                        )
                        Note = 'Use is the usage report''s word, counted to its own refresh date.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        Title = 'Mailboxes, by use'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Mailbox_Inventory'
                    }
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Category = 'PathLabel'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'OV.12'
                        Kind = 'Chart'
                        Note = 'Entries: a mailbox, a holder and a right each.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Entries'
                            }
                        )
                        Source = 'Mailbox_Access'
                        Span = 4
                        Title = 'Who can open, by right'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Entries'
                            }
                        )
                        View = 'Mailbox_Access'
                        Where = @(
                            @{
                                Column = 'IsRoutine'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsDeny'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsAccess'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                )
            )
            Topic = 'overview'
            WaitsForViews = @(
                'Mailbox_AccessChange'
                'Mailbox_Name'
            )
        }
        @{
            Filters = @(
                'EntityGroup'
                'Entity'
                'Rule'
                'Priority'
            )
            ListsFindings = $true
            Name = 'Action list'
            Question = 'What to do first'
            Rows = @(
                , @(
                    @{
                        Id = 'AL.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'actions'
                    }
                )
                , @(
                    @{
                        Id = 'AL.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'The rules that are on, one finding per mailbox and rule'
                        Source = @(
                            'Mailbox_Action'
                            'Mgg_RuleState'
                        )
                        Span = 4
                        StateFrom = 'actions'
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Action'
                        }
                    }
                    @{
                        Id = 'AL.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'The engine''s highest priority'
                        Source = @(
                            'Mailbox_Action'
                            'Mgg_RuleState'
                        )
                        Span = 4
                        Title = 'Open, priority one'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Action'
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
                        Id = 'AL.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'Distinct mailboxes'
                        Source = @(
                            'Mailbox_Action'
                            'Mgg_RuleState'
                        )
                        Span = 4
                        Title = 'Mailboxes with a finding'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ObjectKey'
                            View = 'Mailbox_Action'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'RuleTitle'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'AL.5'
                        Kind = 'Chart'
                        Needs = @(
                            'RulesEvaluated'
                        )
                        Note = 'One bar per rule that has an open finding. The rule is shown by its key.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Findings'
                            }
                        )
                        Source = @(
                            'Mailbox_Action'
                            'Mgg_RuleState'
                        )
                        Span = 4
                        Title = 'Open findings, by rule'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Findings'
                            }
                        )
                        View = 'Mailbox_Action'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'Title'
                                Header = 'Rule'
                            }
                            @{
                                Column = 'EnabledLabel'
                                Header = 'On'
                            }
                            @{
                                Column = 'Mode'
                                Header = 'Mode'
                            }
                            @{
                                Column = 'Source'
                                Header = 'Set by'
                            }
                        )
                        Height = 'M'
                        Id = 'AL.6'
                        Kind = 'Table'
                        Note = 'One row per rule. Mode says whether a rule is on, only watched, or off; a rule that is only watched is evaluated and recorded but is not in the open list.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_Rule'
                        Span = 8
                        Title = 'The rules, and whether they are on'
                        View = 'Mailbox_Rule'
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
                                Header = 'Rule'
                            }
                            @{
                                Column = 'ObjectName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'EntityLabel'
                                Header = 'Entity'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'What was found'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Height = 'XL'
                        Id = 'AL.7'
                        Kind = 'Table'
                        Note = 'One row per mailbox and rule. Signals, not proof: check first. The first rows are shown.'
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
                        Source = 'Mailbox_Action'
                        Span = 12
                        Title = 'Open findings, most urgent first'
                        View = 'Mailbox_Action'
                    }
                )
            )
            Topic = 'actions'
        }
        @{
            Filters = @(
                'MailboxType'
                'Mailbox'
            )
            Name = 'Who can open'
            Question = 'Who can open each mailbox, and by which right'
            Rows = @(
                , @(
                    @{
                        Id = 'WO.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'access'
                    }
                )
                , @(
                    @{
                        Id = 'WO.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'At least one person or account can open them'
                        Source = 'Mailbox_AccessSummary'
                        Span = 6
                        Title = 'Mailboxes with a holder'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'eq'
                                    Value = 'Has delegates'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_Name'
                        )
                        Id = 'WO.2'
                        Kind = 'Tile'
                        Note = 'People and accounts that hold a right on a mailbox'
                        Source = 'Mailbox_Access'
                        Span = 6
                        StateFrom = 'access'
                        Title = 'Holders'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'TrusteeId'
                            View = 'Mailbox_Access'
                            Where = @(
                                @{
                                    Column = 'IsRoutine'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsDeny'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsAccess'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'TrusteeKind'
                                    Op = 'ne'
                                    Value = 'Everyone'
                                }
                                @{
                                    Column = 'TrusteeKind'
                                    Op = 'ne'
                                    Value = 'Anonymous'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'WO.3'
                        Kind = 'Tile'
                        Note = 'Mailboxes the engine says have many holders (the limit is a setting)'
                        Source = 'Mailbox_AccessSummary'
                        Span = 4
                        Title = 'Many holders'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'ManyDelegates'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'WO.4'
                        Kind = 'Tile'
                        Needs = @(
                            'MarkMailboxAccessSummaryUsers'
                        )
                        Note = 'Everybody who holds a right has a disabled account'
                        Source = 'Mailbox_AccessSummary'
                        Span = 4
                        Title = 'Only disabled holders'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'eq'
                                    Value = 'Only disabled delegates'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'WO.4b'
                        Kind = 'Tile'
                        Note = 'Some of the access paths of the mailbox were read, not all: no settled status'
                        Source = 'Mailbox_AccessSummary'
                        Span = 4
                        Title = 'Partly read'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'eq'
                                    Value = 'Partly read'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'WO.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxAccessFullAccessMbx'
                        )
                        Note = 'A mailbox, a holder and the right Full Access'
                        Source = 'Mailbox_Access'
                        Span = 3
                        Title = 'Full access entries'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Access'
                            Where = @(
                                @{
                                    Column = 'IsRoutine'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsDeny'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsAccess'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'Path'
                                    Op = 'eq'
                                    Value = 'Mailbox'
                                }
                                @{
                                    Column = 'AccessRight'
                                    Op = 'eq'
                                    Value = 'FullAccess'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'WO.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxAccessMbxSendAs'
                        )
                        Note = 'A mailbox and a holder who may send as it'
                        Source = 'Mailbox_Access'
                        Span = 3
                        Title = 'Send as entries'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Access'
                            Where = @(
                                @{
                                    Column = 'IsRoutine'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsDeny'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsAccess'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'Path'
                                    Op = 'eq'
                                    Value = 'SendAs'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'WO.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxAccessMbx'
                        )
                        Note = 'A mailbox and a holder who may send on behalf of it'
                        Source = 'Mailbox_Access'
                        Span = 3
                        Title = 'Send on behalf entries'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Access'
                            Where = @(
                                @{
                                    Column = 'IsRoutine'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsDeny'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsAccess'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'Path'
                                    Op = 'eq'
                                    Value = 'SendOnBehalf'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'WO.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxAccessFolderMbx'
                        )
                        Note = 'A mailbox, a folder and a holder, at limited details or above'
                        Source = 'Mailbox_Access'
                        Span = 3
                        Title = 'Folder sharing entries'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Access'
                            Where = @(
                                @{
                                    Column = 'IsRoutine'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsDeny'
                                    Op = 'eq'
                                    Value = 0
                                }
                                @{
                                    Column = 'IsAccess'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'Path'
                                    Op = 'eq'
                                    Value = 'Folder'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'WO.8a'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxCounterFullAccessMbx'
                        )
                        Note = 'Distinct pairs; routine entries, Deny entries, Everyone and Anonymous left out'
                        Source = 'Mailbox_Counter'
                        Span = 3
                        Title = 'Full access, mailbox and person pairs'
                        Value = @{
                            Agg = 'max'
                            Column = 'FullAccessPairs'
                            View = 'Mailbox_Counter'
                        }
                    }
                    @{
                        Id = 'WO.8b'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxCounterMbxSendAs'
                        )
                        Note = 'Distinct pairs; routine entries, Deny entries, Everyone and Anonymous left out'
                        Source = 'Mailbox_Counter'
                        Span = 3
                        Title = 'Send as, mailbox and person pairs'
                        Value = @{
                            Agg = 'max'
                            Column = 'SendAsPairs'
                            View = 'Mailbox_Counter'
                        }
                    }
                    @{
                        Id = 'WO.8c'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxCounterMbx'
                        )
                        Note = 'Distinct pairs; routine entries, Deny entries, Everyone and Anonymous left out'
                        Source = 'Mailbox_Counter'
                        Span = 3
                        Title = 'Send on behalf, mailbox and person pairs'
                        Value = @{
                            Agg = 'max'
                            Column = 'SendOnBehalfPairs'
                            View = 'Mailbox_Counter'
                        }
                    }
                    @{
                        Id = 'WO.8d'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxCounterFolderMbx'
                        )
                        Note = 'Distinct pairs; routine entries, Deny entries, Everyone and Anonymous left out'
                        Source = 'Mailbox_Counter'
                        Span = 3
                        Title = 'Folder sharing, mailbox and person pairs'
                        Value = @{
                            Agg = 'max'
                            Column = 'FolderPairs'
                            View = 'Mailbox_Counter'
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'WO.8e'
                        Kind = 'Tile'
                        Note = 'The mailbox''s own account, system and inherited entries'
                        Source = 'Mailbox_Access'
                        Span = 12
                        Title = 'Routine entries left out'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Access'
                            Where = @(
                                @{
                                    Column = 'IsRoutine'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Category = 'PathLabel'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'WO.9'
                        Kind = 'Chart'
                        Note = 'Entries per kind of permission; a mailbox and a holder can have more than one.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Entries'
                            }
                        )
                        Source = 'Mailbox_Access'
                        Span = 4
                        Title = 'Who can open, by right'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Entries'
                            }
                        )
                        View = 'Mailbox_Access'
                        Where = @(
                            @{
                                Column = 'IsRoutine'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsDeny'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsAccess'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                    @{
                        Category = 'AccessStatus'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'WO.10'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'One bar per state of access, from the engine.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Mailbox_AccessSummary'
                        Span = 4
                        Title = 'Mailboxes, by who can open them'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Mailbox_AccessSummary'
                    }
                    @{
                        Basis = @(
                            'Mailbox_Name'
                        )
                        Category = 'TrusteeKind'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'WO.11'
                        Kind = 'Chart'
                        Note = 'Entries per kind of holder: a user, a guest, another mailbox, an account that is gone, a name that matches nobody.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Entries'
                            }
                        )
                        Source = 'Mailbox_Access'
                        Span = 4
                        Title = 'Holders, by kind of account'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Entries'
                            }
                        )
                        View = 'Mailbox_Access'
                        Where = @(
                            @{
                                Column = 'IsRoutine'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsDeny'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsAccess'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_Name'
                        )
                        Columns = @(
                            @{
                                Column = 'MailboxName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'Address'
                            }
                            @{
                                Column = 'PathLabel'
                                Header = 'Permission'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                            @{
                                Column = 'RightsWords'
                                Header = 'Rights held, in words'
                            }
                            @{
                                Column = 'FolderPath'
                                Header = 'Folder'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Header = 'Holder'
                            }
                            @{
                                Column = 'TrusteeKind'
                                Header = 'Holder kind'
                            }
                            @{
                                Column = 'TrusteeDepartment'
                                Header = 'Department'
                            }
                            @{
                                Column = 'TrusteeEnabledLabel'
                                Header = 'Account enabled'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'XL'
                        Id = 'WO.12'
                        Kind = 'Table'
                        Note = 'One row per mailbox, holder and right. Choose a mailbox above to see all of its holders. Account enabled: one is yes, zero is no, empty is not known. The person who gave the right is never shown.'
                        Sort = @(
                            @{
                                Column = 'MailboxName'
                                Order = 'asc'
                            }
                            @{
                                Column = 'PathLabel'
                                Order = 'asc'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_Access'
                        Span = 12
                        Title = 'Who can open which mailbox, and by which right'
                        View = 'Mailbox_Access'
                        Where = @(
                            @{
                                Column = 'IsRoutine'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsDeny'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsAccess'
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
                                Column = 'DisplayName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'AccessStatus'
                                Header = 'Access'
                            }
                            @{
                                Column = 'FullAccess'
                                Format = 'whole'
                                Header = 'Full access'
                            }
                            @{
                                Column = 'SendAs'
                                Format = 'whole'
                                Header = 'Send as'
                            }
                            @{
                                Column = 'SendOnBehalf'
                                Format = 'whole'
                                Header = 'Send on behalf'
                            }
                            @{
                                Column = 'FolderShares'
                                Format = 'whole'
                                Header = 'Folder sharing'
                            }
                            @{
                                Column = 'Delegates'
                                Format = 'whole'
                                Header = 'Holders'
                            }
                            @{
                                Column = 'DisabledDelegates'
                                Format = 'whole'
                                Header = 'Disabled holders'
                            }
                            @{
                                Column = 'ActivityStatus'
                                Header = 'Use'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'L'
                        Id = 'WO.13'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsageUsers'
                        )
                        Note = 'One row per mailbox: the holders per right, counted once per person. Open a mailbox for its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Delegates'
                                Order = 'desc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_AccessSummary'
                        Span = 12
                        Title = 'Mailboxes and the people who can open them'
                        View = 'Mailbox_AccessSummary'
                    }
                )
            )
            Topic = 'access'
            WaitsForViews = @(
                'Mailbox_AccessChange'
                'Mailbox_Name'
            )
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Shared without delegate'
            Question = 'Which shared mailboxes can nobody open'
            Rows = @(
                , @(
                    @{
                        Id = 'SD.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'shared-no-delegate'
                    }
                )
                , @(
                    @{
                        Id = 'SD.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxSharedNoDelegateFolderFullAccessMbxSendAs'
                        )
                        Note = 'Full Access was read and nobody holds any right'
                        Source = 'Mailbox_SharedNoDelegate'
                        Span = 6
                        StateFrom = 'shared-no-delegate'
                        Title = 'Shared, nobody can open'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_SharedNoDelegate'
                        }
                    }
                    @{
                        Id = 'SD.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxSharedNoDelegateFolderFullAccessMbxSendAs'
                            'RestsMailboxSharedNoDelegateFullAccessMbxSendAsUsage'
                        )
                        Note = 'Part of the first tile: the usage report shows no use'
                        Source = 'Mailbox_SharedNoDelegate'
                        Span = 6
                        Title = 'And show no use'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_SharedNoDelegate'
                            Where = @(
                                @{
                                    Column = 'ActivityStatus'
                                    Op = 'eq'
                                    Value = 'Unused'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'SD.3'
                        Kind = 'Tile'
                        Note = 'Shared mailboxes the Full Access feed has not read: not in the list'
                        Source = 'Mailbox_AccessSummary'
                        Span = 4
                        Title = 'Not read yet'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'eq'
                                    Value = 'Not read yet'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'SD.3b'
                        Kind = 'Tile'
                        Note = 'Shared mailboxes some of whose access paths were read: not in the list'
                        Source = 'Mailbox_AccessSummary'
                        Span = 4
                        Title = 'Shared, partly read'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'eq'
                                    Value = 'Partly read'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'SD.4'
                        Kind = 'Tile'
                        Note = 'Shared mailboxes whose holders all have a disabled account'
                        Source = 'Mailbox_AccessSummary'
                        Span = 4
                        Title = 'Shared, only disabled holders'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'eq'
                                    Value = 'Only disabled delegates'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'Address'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'Created'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'SizeGB'
                                Format = 'one'
                                Header = 'Size, GB'
                            }
                            @{
                                Column = 'ActivityStatus'
                                Header = 'Use'
                            }
                            @{
                                Column = 'DaysSinceActivity'
                                Format = 'whole'
                                Header = 'Days without use'
                            }
                            @{
                                Column = 'ReportAsOfUtc'
                                Format = 'date'
                                Header = 'Report as of'
                            }
                            @{
                                Column = 'FolderReadLabel'
                                Header = 'Folders read'
                            }
                            @{
                                Column = 'EveryoneShares'
                                Format = 'whole'
                                Header = 'To everyone'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'L'
                        Id = 'SD.5'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxSharedNoDelegateFolderFullAccessMbxSendAsStatsUsageUsers'
                        )
                        Note = 'Signals, not proof: check first whether the mail in it is still needed or held, and who answers for it. Days without use are counted to the usage report''s refresh date. Folders read: the folder feed has read the mailbox. To everyone: folder entries for everyone in the organisation or anyone.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_SharedNoDelegate'
                        Span = 12
                        Title = 'Shared mailboxes nobody can open'
                        View = 'Mailbox_SharedNoDelegate'
                    }
                )
            )
            Topic = 'shared-no-delegate'
            WaitsForViews = @(
                'Mailbox_AccessChange'
            )
        }
        @{
            Filters = @()
            Name = 'Through groups'
            Question = 'Who can open a mailbox because of a group'
            RailHint = 'Not available: groups are not opened'
            Rows = @(
                , @(
                    @{
                        Id = 'TG.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Not available yet. The mailboxes pack does not open groups: a group that holds a right on a mailbox is listed as a name that was not found (page Access to clean up), and its members are not counted as holders. Until the engine opens groups, the number of holders of a mailbox that is opened through a group is too low, and nothing on any page says otherwise. This page will show the mailboxes opened through a group, the group, its members and the nesting.'
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @(
                'EntityGroup'
                'Entity'
                'MailboxType'
                'Mailbox'
            )
            ListsFindings = $true
            Name = 'Access to clean up'
            Question = 'Which access entries point at an account that no longer works'
            Rows = @(
                , @(
                    @{
                        Id = 'CU.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'orphan-access'
                    }
                )
                , @(
                    @{
                        Id = 'CU.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Signals, not proof. A holder with a disabled account is not always removable, and its access may be kept on purpose: check first. Groups are not opened: a group that holds a right is listed as a name that was not found, which is also what a contact or a removed account looks like.'
                    }
                )
                , @(
                    @{
                        Id = 'CU.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'One row per access entry'
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 6
                        StateFrom = 'orphan-access'
                        Title = 'Entries to clean up'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_OrphanTrustee'
                        }
                    }
                    @{
                        Id = 'CU.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'Distinct mailboxes'
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 6
                        Title = 'Mailboxes with such an entry'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'MailboxKey'
                            View = 'Mailbox_OrphanTrustee'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'CU.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'Part of the entries: the account was deleted and its entry stayed'
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 6
                        Title = 'Deleted account'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_OrphanTrustee'
                            Where = @(
                                @{
                                    Column = 'Reason'
                                    Op = 'eq'
                                    Value = 'Deleted account'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'CU.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'Part of the entries: the holder has a disabled account'
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 6
                        Title = 'Disabled account'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_OrphanTrustee'
                            Where = @(
                                @{
                                    Column = 'Reason'
                                    Op = 'eq'
                                    Value = 'Disabled account'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'CU.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'Part of the entries: a group, a contact or a removed account'
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 6
                        Title = 'Name not found'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_OrphanTrustee'
                            Where = @(
                                @{
                                    Column = 'Reason'
                                    Op = 'eq'
                                    Value = 'Name not found'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'CU.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'Part of the entries: more than one object has the name'
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 6
                        Title = 'Ambiguous name'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_OrphanTrustee'
                            Where = @(
                                @{
                                    Column = 'Reason'
                                    Op = 'eq'
                                    Value = 'Ambiguous name'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Reason'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'CU.7'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'One bar per reason, one part per kind of permission.'
                        Series = 'PathLabel'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Entries'
                            }
                        )
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 5
                        Title = 'Entries, by reason and right'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Entries'
                            }
                        )
                        View = 'Mailbox_OrphanTrustee'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'MailboxName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'EntityLabel'
                                Header = 'Entity'
                            }
                            @{
                                Column = 'Reason'
                                Header = 'Reason'
                            }
                            @{
                                Column = 'PathLabel'
                                Header = 'Permission'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Header = 'Holder'
                            }
                            @{
                                Column = 'TrusteeText'
                                Header = 'As written'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'L'
                        Id = 'CU.8'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'One row per access entry. As written is what Exchange returned. Open a mailbox for its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'MailboxName'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Reason'
                                Order = 'asc'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 7
                        Title = 'Entries that point at an account that no longer works'
                        View = 'Mailbox_OrphanTrustee'
                    }
                )
            )
            Topic = 'orphan-access'
        }
        @{
            Filters = @(
                'MailboxType'
                'Mailbox'
            )
            ListsFindings = $true
            Name = 'Outside and everyone'
            Question = 'Which mailboxes are open to accounts outside, or to everyone'
            Rows = @(
                , @(
                    @{
                        Id = 'OE.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'outside'
                    }
                )
                , @(
                    @{
                        Id = 'OE.0b'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'open-folders'
                    }
                )
                , @(
                    @{
                        Id = 'OE.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Signals, not proof. Foreign address is a guess from the domain: a second accepted domain that no mailbox uses shows up there too. A calendar shared on purpose is common: check first.'
                    }
                )
                , @(
                    @{
                        Id = 'OE.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxExternalTrusteeFolderFullAccessMbxSendAs'
                        )
                        Note = 'A guest, an external folder user or a foreign address'
                        Source = 'Mailbox_ExternalTrustee'
                        Span = 3
                        Title = 'Entries of outside accounts'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_ExternalTrustee'
                        }
                    }
                    @{
                        Id = 'OE.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxExternalTrusteeFolderFullAccessMbxSendAs'
                        )
                        Note = 'Distinct mailboxes'
                        Source = 'Mailbox_ExternalTrustee'
                        Span = 3
                        Title = 'Mailboxes open to outside'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'MailboxKey'
                            View = 'Mailbox_ExternalTrustee'
                        }
                    }
                    @{
                        Id = 'OE.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxFolderAnonymousFolderMbx'
                        )
                        Note = 'Everyone in the organisation, or anyone'
                        Source = 'Mailbox_FolderAnonymous'
                        Span = 3
                        Title = 'Folders shared with everyone'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_FolderAnonymous'
                        }
                    }
                    @{
                        Id = 'OE.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxFolderAnonymousFolderMbx'
                        )
                        Note = 'Distinct mailboxes'
                        Source = 'Mailbox_FolderAnonymous'
                        Span = 3
                        Title = 'Mailboxes with such a folder'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'MailboxKey'
                            View = 'Mailbox_FolderAnonymous'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Reason'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'OE.5'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsMailboxExternalTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'One bar per reason.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Entries'
                            }
                        )
                        Source = 'Mailbox_ExternalTrustee'
                        Span = 6
                        Title = 'Outside entries, by reason'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Entries'
                            }
                        )
                        View = 'Mailbox_ExternalTrustee'
                    }
                    @{
                        Category = 'Exposure'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'OE.6'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsMailboxFolderAnonymousFolderMbx'
                        )
                        Note = 'One bar per exposure, one part per who the folder is shared with.'
                        Series = 'SharedWith'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Folders'
                            }
                        )
                        Source = 'Mailbox_FolderAnonymous'
                        Span = 6
                        Title = 'Open folders, by what can be seen'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Folders'
                            }
                        )
                        View = 'Mailbox_FolderAnonymous'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'MailboxName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'Reason'
                                Header = 'Reason'
                            }
                            @{
                                Column = 'PathLabel'
                                Header = 'Permission'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                            @{
                                Column = 'TrusteeName'
                                Header = 'Holder'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'L'
                        Id = 'OE.7'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxExternalTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'One row per access entry. Open a mailbox for its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'MailboxName'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Reason'
                                Order = 'asc'
                            }
                            @{
                                Column = 'TrusteeName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_ExternalTrustee'
                        Span = 6
                        Title = 'Access held by accounts outside the organisation'
                        View = 'Mailbox_ExternalTrustee'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'MailboxName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'FolderPath'
                                Header = 'Folder'
                            }
                            @{
                                Column = 'SharedWith'
                                Header = 'Shared with'
                            }
                            @{
                                Column = 'Level'
                                Header = 'Level'
                            }
                            @{
                                Column = 'Exposure'
                                Header = 'What can be seen'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'L'
                        Id = 'OE.8'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxFolderAnonymousFolderMbx'
                        )
                        Note = 'One row per mailbox, folder and entry. Open a mailbox for its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'MailboxName'
                                Order = 'asc'
                            }
                            @{
                                Column = 'FolderPath'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_FolderAnonymous'
                        Span = 6
                        Title = 'Folders shared with everyone'
                        View = 'Mailbox_FolderAnonymous'
                    }
                )
            )
            Topic = 'outside'
        }
        @{
            Filters = @()
            Name = 'Wide reach'
            Question = 'Who can open the most mailboxes'
            Rows = @(
                , @(
                    @{
                        Id = 'WR.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'reach'
                    }
                )
                , @(
                    @{
                        Id = 'WR.0b'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'access'
                    }
                )
                , @(
                    @{
                        Id = 'WR.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'A holder is a person or account that holds a right on a mailbox; the person who gave the right is never shown. The counts are the pack''s own, per holder, over the whole tenant. Full Access is collected for shared, room and equipment mailboxes only, so the reach into user mailboxes is send as, send on behalf and folder sharing.'
                    }
                )
                , @(
                    @{
                        Id = 'WR.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'People and accounts with a right on a mailbox'
                        Source = 'Mailbox_Trustee'
                        Span = 6
                        StateFrom = 'access'
                        Title = 'Holders'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Trustee'
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'WR.2'
                        Kind = 'Tile'
                        Note = 'The most mailboxes one holder can read'
                        Source = 'Mailbox_Trustee'
                        Span = 6
                        Title = 'Widest reach'
                        Value = @{
                            Agg = 'max'
                            Column = 'CanReadMailboxes'
                            View = 'Mailbox_Trustee'
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'WR.3'
                        Kind = 'Tile'
                        Note = 'Holders the engine says reach many mailboxes (the limit is a setting)'
                        Source = 'Mailbox_Trustee'
                        Span = 6
                        Title = 'Can read many'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Trustee'
                            Where = @(
                                @{
                                    Column = 'ManyMailboxes'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_Name'
                        )
                        Id = 'WR.4'
                        Kind = 'Tile'
                        Note = 'The access may be kept on purpose'
                        Source = 'Mailbox_Trustee'
                        Span = 6
                        Title = 'Holders with a disabled account'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Trustee'
                            Where = @(
                                @{
                                    Column = 'AccountEnabled'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_Name'
                        )
                        Category = 'TrusteeKind'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'WR.5'
                        Kind = 'Chart'
                        Note = 'One bar per kind of holder.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Holders'
                            }
                        )
                        Source = 'Mailbox_Trustee'
                        Span = 12
                        Title = 'Holders, by kind of account'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Holders'
                            }
                        )
                        View = 'Mailbox_Trustee'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_Name'
                        )
                        Columns = @(
                            @{
                                Column = 'TrusteeNameShown'
                                Header = 'Holder'
                            }
                            @{
                                Column = 'TrusteeKind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'AccountEnabledLabel'
                                Header = 'Enabled'
                            }
                            @{
                                Column = 'CanReadMailboxes'
                                Format = 'whole'
                                Header = 'Can read'
                            }
                            @{
                                Column = 'Mailboxes'
                                Format = 'whole'
                                Header = 'All'
                            }
                            @{
                                Column = 'SharedMailboxes'
                                Format = 'whole'
                                Header = 'Shared'
                            }
                            @{
                                Column = 'FullAccessMailboxes'
                                Format = 'whole'
                                Header = 'Full access'
                            }
                            @{
                                Column = 'SendAsMailboxes'
                                Format = 'whole'
                                Header = 'Send as'
                            }
                            @{
                                Column = 'SendOnBehalfMailboxes'
                                Format = 'whole'
                                Header = 'On behalf'
                            }
                            @{
                                Column = 'FolderMailboxes'
                                Format = 'whole'
                                Header = 'Folder'
                            }
                        )
                        Height = 'L'
                        Id = 'WR.6'
                        Kind = 'Table'
                        Note = 'One row per holder. Enabled: one is an enabled account, zero a disabled one, empty not known. Can read: Full Access, or a folder entry at read level or above. All, Shared and the rights count mailboxes. The first rows are shown.'
                        Sort = @(
                            @{
                                Column = 'CanReadMailboxes'
                                Order = 'desc'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_Trustee'
                        Span = 12
                        Title = 'Holders, widest reach first'
                        View = 'Mailbox_Trustee'
                    }
                )
            )
            Topic = 'reach'
            WaitsForViews = @(
                'Mailbox_AccessChange'
                'Mailbox_Name'
            )
        }
        @{
            Filters = @(
                'MailboxType'
                'Mailbox'
            )
            ListsFindings = $true
            Name = 'Still used'
            Question = 'Which mailboxes show no use, and who can still open them'
            Rows = @(
                , @(
                    @{
                        Id = 'SU.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'unused'
                    }
                )
                , @(
                    @{
                        Id = 'SU.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Signals, not proof. Use is the word of the usage report, counted to the report''s own refresh date. A mailbox that only receives mail can show no use and still be needed. No use alone does not make a mailbox removable: it can hold records, be on hold, or be kept on purpose. Check first, and ask who uses it.'
                    }
                )
                , @(
                    @{
                        Id = 'SU.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxUnusedMbxUsage'
                        )
                        Note = 'The usage report shows no use for the engine''s limit of days'
                        Source = 'Mailbox_Unused'
                        Span = 6
                        StateFrom = 'unused'
                        Title = 'Show no use'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Unused'
                        }
                    }
                    @{
                        Id = 'SU.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsageUsers'
                        )
                        Note = 'Part of the first tile'
                        Source = 'Mailbox_AccessSummary'
                        Span = 6
                        Title = 'Unused, people can open it'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'ActivityStatus'
                                    Op = 'eq'
                                    Value = 'Unused'
                                }
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'eq'
                                    Value = 'Has delegates'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SU.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsage'
                        )
                        Note = 'Part of the first tile: Full Access was read and nobody holds a right'
                        Source = 'Mailbox_AccessSummary'
                        Span = 6
                        Title = 'Unused, nobody can open it'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'ActivityStatus'
                                    Op = 'eq'
                                    Value = 'Unused'
                                }
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'eq'
                                    Value = 'No delegates'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SU.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsageUsers'
                        )
                        Note = 'Part of the first tile: who can open it is only partly known'
                        Source = 'Mailbox_AccessSummary'
                        Span = 6
                        Title = 'Unused, Full Access not read'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'ActivityStatus'
                                    Op = 'eq'
                                    Value = 'Unused'
                                }
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'eq'
                                    Value = 'Full Access not collected'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SU.4b'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsage'
                            'MarkMailboxAccessSummaryUsers'
                        )
                        Note = 'Part of the first tile: not read yet, partly read, or only disabled holders'
                        Source = 'Mailbox_AccessSummary'
                        Span = 6
                        Title = 'Unused, other states of access'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessSummary'
                            Where = @(
                                @{
                                    Column = 'ActivityStatus'
                                    Op = 'eq'
                                    Value = 'Unused'
                                }
                                @{
                                    Column = 'AccessStatus'
                                    Op = 'in'
                                    Value = @(
                                        'Not read yet'
                                        'Partly read'
                                        'Only disabled delegates'
                                    )
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SU.4c'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbxUsage'
                        )
                        Note = 'The usage report does not list the mailbox: use is not known, not none'
                        Source = 'Mailbox_Inventory'
                        Span = 6
                        Title = 'No data'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'ActivityStatus'
                                    Op = 'eq'
                                    Value = 'No data'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'ActivityStatus'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'SU.5'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsUsageUsers'
                        )
                        Note = 'One bar per use; one part per state of access.'
                        Series = 'AccessStatus'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Mailbox_AccessSummary'
                        Span = 5
                        Title = 'Use, and whether people can open'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Mailbox_AccessSummary'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'ActivityStatus'
                                Header = 'Use'
                            }
                            @{
                                Column = 'DaysSinceActivity'
                                Format = 'whole'
                                Header = 'Days without use'
                            }
                            @{
                                Column = 'ReportAsOfUtc'
                                Format = 'date'
                                Header = 'Report as of'
                            }
                            @{
                                Column = 'AccessStatus'
                                Header = 'Access'
                            }
                            @{
                                Column = 'Delegates'
                                Format = 'whole'
                                Header = 'Holders'
                            }
                            @{
                                Column = 'Created'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'SizeGB'
                                Format = 'one'
                                Header = 'Size, GB'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'L'
                        Id = 'SU.6'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxAccessSummaryFolderFullAccessMbxSendAsStatsUsage'
                            'MarkMailboxAccessSummaryUsers'
                        )
                        Note = 'One row per mailbox. Days without use are counted to the usage report''s refresh date. Open a mailbox for its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'ActivityStatus'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_AccessSummary'
                        Span = 7
                        Title = 'Mailboxes that show no use, or have no data'
                        View = 'Mailbox_AccessSummary'
                        Where = @(
                            @{
                                Column = 'ActivityStatus'
                                Op = 'in'
                                Value = @(
                                    'Unused'
                                    'No data'
                                )
                            }
                        )
                    }
                )
            )
            Topic = 'unused'
        }
        @{
            Filters = @(
                'MailboxType'
                'Mailbox'
            )
            Name = 'Size and archive'
            Question = 'Which mailboxes are near their limit, and which have an archive'
            Rows = @(
                , @(
                    @{
                        Id = 'SZ.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'quota'
                    }
                )
                , @(
                    @{
                        Id = 'SZ.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Every mailbox the filter lets through'
                        Source = 'Mailbox_Inventory'
                        Span = 6
                        Title = 'Mailboxes in view'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                        }
                    }
                    @{
                        Id = 'SZ.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxNearQuotaMbxUsage'
                        )
                        Note = 'Part of the mailboxes: the engine''s share of the send limit is used'
                        Source = 'Mailbox_NearQuota'
                        Span = 6
                        StateFrom = 'quota'
                        Title = 'Near or over the limit'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_NearQuota'
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_Entity'
                        )
                        Id = 'SZ.3'
                        Kind = 'Tile'
                        Note = 'Part of the mailboxes'
                        Source = 'Mailbox_Inventory'
                        Span = 6
                        Title = 'Within the limit'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'QuotaStatus'
                                    Op = 'eq'
                                    Value = 'OK'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_Entity'
                        )
                        Id = 'SZ.4'
                        Kind = 'Tile'
                        Note = 'Part of the mailboxes: the size or the limit is not known, not none'
                        Source = 'Mailbox_Inventory'
                        Span = 6
                        Title = 'No size or limit data'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'QuotaStatus'
                                    Op = 'eq'
                                    Value = 'No size or quota data'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SZ.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'An archive mailbox is active'
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        Title = 'With an archive'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'HasArchiveLabel'
                                    Op = 'eq'
                                    Value = 'Yes'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_Entity'
                        )
                        Category = 'QuotaStatus'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SZ.6'
                        Kind = 'Chart'
                        Note = 'One bar per state, one part per kind of mailbox.'
                        Series = 'Kind'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Mailbox_Inventory'
                        Span = 8
                        Title = 'Against the limit'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Mailbox_Inventory'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_Entity'
                        )
                        Category = 'QuotaStatus'
                        Form = 'bars'
                        Height = 'S'
                        Id = 'SZ.6a'
                        Kind = 'Chart'
                        Note = 'One bar per state, one part per archive state (Yes, No, Not known).'
                        Series = 'HasArchiveLabel'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Mailbox_Inventory'
                        Span = 12
                        Title = 'Against the limit, with and without an archive'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Mailbox_Inventory'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_Entity'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'SizeGB'
                                Format = 'one'
                                Header = 'Size, GB'
                            }
                            @{
                                Column = 'QuotaGB'
                                Format = 'one'
                                Header = 'Limit, GB'
                            }
                            @{
                                Column = 'PercentOfQuota'
                                Format = 'percent'
                                Header = 'Percent of limit'
                            }
                            @{
                                Column = 'QuotaStatus'
                                Header = 'Against the limit'
                            }
                            @{
                                Column = 'HasArchiveLabel'
                                Header = 'Has archive'
                            }
                            @{
                                Column = 'ArchiveGB'
                                Format = 'one'
                                Header = 'Archive, GB'
                            }
                            @{
                                Column = 'ItemCount'
                                Format = 'whole'
                                Header = 'Items'
                            }
                            @{
                                Column = 'SizeSource'
                                Header = 'Size from'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'XL'
                        Id = 'SZ.7'
                        Kind = 'Table'
                        Note = 'One row per mailbox. Percent of limit is the size over the send limit. Mailboxes without a limit or a size come last. Open a mailbox for its file.'
                        Sort = @(
                            @{
                                Column = 'PercentOfQuota'
                                EmptyLast = $true
                                Order = 'desc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_Inventory'
                        Span = 12
                        Title = 'Mailboxes, fullest first'
                        View = 'Mailbox_Inventory'
                    }
                )
            )
            Topic = 'quota'
            WaitsForViews = @(
                'Mailbox_Entity'
            )
        }
        @{
            Filters = @()
            Name = 'Licence need'
            Question = 'What each shared mailbox needs, and what it holds'
            RailHint = 'Judged in the Licences report'
            Rows = @(
                , @(
                    @{
                        Id = 'LN.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Not available in this report. What a shared mailbox needs (its size, an archive, a hold) and which licence it holds are facts of the licences, and the Licences report judges them: whether the licence fits the need. This pack shows the size and the archive on the page Size and archive. No money is shown here.'
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Sign-in account'
            Question = 'Which shared mailboxes have a sign-in account that is still enabled'
            RailHint = 'The state of the mailbox''s own account'
            Rows = @(
                , @(
                    @{
                        Id = 'SI.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Signals, not proof. A shared mailbox is opened by its delegates, not by signing in to its own account, and its account is normally disabled. An account that is enabled is something to check, not proof of a problem. The state is the flag Exchange reports; when Exchange did not say, the state is not known, and it is never counted as enabled or as disabled.'
                    }
                )
                , @(
                    @{
                        Id = 'SI.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Every shared mailbox'
                        Source = 'Mailbox_Inventory'
                        Span = 3
                        Title = 'Shared mailboxes'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SI.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Part of the shared mailboxes'
                        Source = 'Mailbox_Inventory'
                        Span = 3
                        Title = 'Account enabled'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                                @{
                                    Column = 'AccountState'
                                    Op = 'eq'
                                    Value = 'Enabled'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SI.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Part of the shared mailboxes'
                        Source = 'Mailbox_Inventory'
                        Span = 3
                        Title = 'Account disabled'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                                @{
                                    Column = 'AccountState'
                                    Op = 'eq'
                                    Value = 'Disabled'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SI.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'Part of the shared mailboxes: Exchange did not say'
                        Source = 'Mailbox_Inventory'
                        Span = 3
                        Title = 'State not known'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_Inventory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Shared'
                                }
                                @{
                                    Column = 'AccountState'
                                    Op = 'eq'
                                    Value = 'Not known'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'AccountState'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'SI.6'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsMailboxInventoryMbx'
                        )
                        Note = 'One bar per state, as Exchange says.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Mailbox_Inventory'
                        Span = 4
                        Title = 'Shared mailboxes, by state of the account'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Mailbox_Inventory'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Shared'
                            }
                        )
                    }
                    @{
                        Basis = @(
                            'Mailbox_Entity'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'Address'
                            }
                            @{
                                Column = 'AccountState'
                                Header = 'Account'
                            }
                            @{
                                Column = 'ActivityStatus'
                                Header = 'Use'
                            }
                            @{
                                Column = 'Created'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'L'
                        Id = 'SI.7'
                        Kind = 'Table'
                        Note = 'One row per mailbox. Open a mailbox for its file.'
                        Sort = @(
                            @{
                                Column = 'AccountState'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_Inventory'
                        Span = 8
                        Title = 'Shared mailboxes whose account is enabled, or whose state is not known'
                        View = 'Mailbox_Inventory'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Shared'
                            }
                            @{
                                Column = 'AccountState'
                                Op = 'in'
                                Value = @(
                                    'Enabled'
                                    'Not known'
                                )
                            }
                        )
                    }
                )
            )
            Topic = $null
            WaitsForViews = @(
                'Mailbox_Entity'
            )
        }
        @{
            Filters = @()
            Name = 'Responsible'
            Question = 'Who answers for each shared mailbox, and what happens when that person leaves'
            RailHint = 'Not available: not collected'
            Rows = @(
                , @(
                    @{
                        Id = 'RS.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Not available yet. Who answers for a mailbox is not collected: the people who can open a mailbox are holders, not owners, and a shared mailbox may have nobody who answers for it, which the data cannot show. This page will show it once the customer records a responsible person, in a list or in a custom attribute; only whether it is filled will be shown, never its text.'
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @()
            Name = 'Forwarding and hold'
            Question = 'Which shared mailboxes send their mail elsewhere, and which cannot be removed'
            RailHint = 'Not available: not in any view'
            Rows = @(
                , @(
                    @{
                        Id = 'FH.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Not available yet. The pack collects where a mailbox forwards its mail and whether it is on hold, but no view shows it. Until it does, a mailbox that shows no use cannot be read beside a hold, and a forward to an outside address is not seen anywhere.'
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @(
                'ObjectEntityGroup'
                'ObjectEntity'
            )
            Name = 'Entities'
            Question = 'Which entity each mailbox belongs to, and where the delegates come from another one'
            RailHint = 'The entity of each mailbox'
            Rows = @(
                , @(
                    @{
                        Id = 'EN.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'An entity is the organisational unit a mailbox belongs to. It is found from an exception, or from the department of the account behind the mailbox when the map of departments knows it. A shared, room or equipment mailbox has no account of its own and is unknown unless an exception says otherwise. Confidence says how the entity was found.'
                    }
                )
                , @(
                    @{
                        Id = 'EN.1'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxObjectEntityMbx'
                        )
                        Note = 'One row per mailbox'
                        Source = 'Mailbox_ObjectEntity'
                        Span = 4
                        Title = 'Mailboxes'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_ObjectEntity'
                        }
                    }
                    @{
                        Id = 'EN.2'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxObjectEntityMbx'
                        )
                        Note = 'Part of the mailboxes: an exception says it'
                        Source = 'Mailbox_ObjectEntity'
                        Span = 4
                        Title = 'Entity set explicitly'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_ObjectEntity'
                            Where = @(
                                @{
                                    Column = 'Confidence'
                                    Op = 'eq'
                                    Value = '1 Set explicitly'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'EN.3'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxObjectEntityMbxUsers'
                        )
                        Note = 'Part of the mailboxes: the department of the account is in the map'
                        Source = 'Mailbox_ObjectEntity'
                        Span = 4
                        Title = 'Entity from the account'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_ObjectEntity'
                            Where = @(
                                @{
                                    Column = 'Confidence'
                                    Op = 'eq'
                                    Value = '2 Own attribute'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'EN.4'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxObjectEntityMbxUsers'
                        )
                        Note = 'Part of the mailboxes: the account has a department the map does not know'
                        Source = 'Mailbox_ObjectEntity'
                        Span = 4
                        Title = 'Department not in the map'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_ObjectEntity'
                            Where = @(
                                @{
                                    Column = 'Confidence'
                                    Op = 'eq'
                                    Value = '6 Unmapped'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'EN.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxObjectEntityMbxUsers'
                        )
                        Note = 'Part of the mailboxes: nothing answers'
                        Source = 'Mailbox_ObjectEntity'
                        Span = 4
                        Title = 'Entity unknown'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_ObjectEntity'
                            Where = @(
                                @{
                                    Column = 'Confidence'
                                    Op = 'eq'
                                    Value = '7 Unknown'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'EN.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxObjectEntityMbxUsers'
                        )
                        Note = 'No entity name: the department is not in the map, or nothing answers'
                        Source = 'Mailbox_ObjectEntity'
                        Span = 4
                        Title = 'Without an entity'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_ObjectEntity'
                            Where = @(
                                @{
                                    Column = 'Entity'
                                    Op = 'empty'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Confidence'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'EN.7'
                        Kind = 'Chart'
                        Needs = @(
                            'RestsMailboxObjectEntityMbxUsers'
                        )
                        Note = 'One bar per confidence.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Mailboxes'
                            }
                        )
                        Source = 'Mailbox_ObjectEntity'
                        Span = 5
                        Title = 'Mailboxes, by how the entity was found'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Mailbox_ObjectEntity'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'ObjectName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'EntityGroupLabel'
                                Header = 'Entity group'
                            }
                            @{
                                Column = 'EntityLabel'
                                Header = 'Entity'
                            }
                            @{
                                Column = 'Confidence'
                                Header = 'Found by'
                            }
                            @{
                                Column = 'Source'
                                Header = 'Source'
                            }
                        )
                        Height = 'L'
                        Id = 'EN.8'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxObjectEntityMbxUsers'
                        )
                        Note = 'One row per mailbox. Found by says how the entity was found. The first rows are shown.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'EntityGroupLabel'
                                Order = 'asc'
                            }
                            @{
                                Column = 'EntityLabel'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ObjectName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_ObjectEntity'
                        Span = 7
                        Title = 'Each mailbox and its entity'
                        View = 'Mailbox_ObjectEntity'
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @()
            Name = 'Changes'
            Question = 'What access was gained or lost since the load before'
            Rows = @(
                , @(
                    @{
                        Id = 'CH.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'changes'
                    }
                )
                , @(
                    @{
                        Id = 'CH.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'A change is a fact to read, not a fault. History reaches only as far back as the stored loads, and each right is compared between the two newest complete loads of its own source. With only one stored load there is nothing to compare, and the page shows no changes: that is not the same as nothing changed.'
                    }
                )
                , @(
                    @{
                        Id = 'CH.1'
                        Kind = 'Tile'
                        Needs = @(
                            'ChangesKnown'
                        )
                        Note = 'Each right against its own previous load'
                        Source = @(
                            'Mailbox_AccessChange'
                            'Mailbox_Status'
                        )
                        Span = 6
                        StateFrom = 'changes'
                        Title = 'Changes since the previous load'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessChange'
                        }
                    }
                    @{
                        Id = 'CH.2'
                        Kind = 'Tile'
                        Needs = @(
                            'ChangesKnown'
                        )
                        Note = 'Part of the changes'
                        Source = @(
                            'Mailbox_AccessChange'
                            'Mailbox_Status'
                        )
                        Span = 6
                        Title = 'Access gained'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessChange'
                            Where = @(
                                @{
                                    Column = 'Change'
                                    Op = 'eq'
                                    Value = 'Gained'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'CH.3'
                        Kind = 'Tile'
                        Needs = @(
                            'ChangesKnown'
                        )
                        Note = 'Part of the changes'
                        Source = @(
                            'Mailbox_AccessChange'
                            'Mailbox_Status'
                        )
                        Span = 6
                        Title = 'Access lost'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_AccessChange'
                            Where = @(
                                @{
                                    Column = 'Change'
                                    Op = 'eq'
                                    Value = 'Lost'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'CH.4'
                        Kind = 'Tile'
                        Needs = @(
                            'ChangesKnown'
                        )
                        Note = 'Distinct mailboxes'
                        Source = @(
                            'Mailbox_AccessChange'
                            'Mailbox_Status'
                        )
                        Span = 6
                        Title = 'Mailboxes with a change'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'MailboxKey'
                            View = 'Mailbox_AccessChange'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'PathLabel'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'CH.5'
                        Kind = 'Chart'
                        Needs = @(
                            'ChangesKnown'
                        )
                        Note = 'One bar per kind of permission, gained and lost side by side.'
                        Series = 'Change'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Entries'
                            }
                        )
                        Source = @(
                            'Mailbox_AccessChange'
                            'Mailbox_Status'
                        )
                        Span = 4
                        Title = 'Gained and lost, by right'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Entries'
                            }
                        )
                        View = 'Mailbox_AccessChange'
                    }
                    @{
                        Category = 'LoadedUtc'
                        Form = 'line'
                        Height = 'M'
                        Id = 'CH.6'
                        Kind = 'Chart'
                        Note = 'One point per stored load of the mailbox list.'
                        Series = 'Metric'
                        ShowSentence = $true
                        Source = 'Mailbox_CounterHistory'
                        Span = 4
                        Title = 'Mailboxes per stored load'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Value'
                                Format = 'whole'
                                Label = 'Mailboxes'
                            }
                        )
                        View = 'Mailbox_CounterHistory'
                        Where = @(
                            @{
                                Column = 'Subject'
                                Op = 'eq'
                                Value = 'Mailboxes'
                            }
                        )
                    }
                    @{
                        Category = 'LoadedUtc'
                        Form = 'line'
                        Height = 'M'
                        Id = 'CH.7'
                        Kind = 'Chart'
                        Note = 'One line per source: Send As, Full Access, folder sharing.'
                        Series = 'Subject'
                        ShowSentence = $true
                        Source = 'Mailbox_CounterHistory'
                        Span = 4
                        Title = 'Entries per stored load'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Value'
                                Format = 'whole'
                                Label = 'Entries'
                            }
                        )
                        View = 'Mailbox_CounterHistory'
                        Where = @(
                            @{
                                Column = 'Metric'
                                Op = 'eq'
                                Value = 'Entries'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'LoadedUtc'
                                Format = 'datetime'
                                Header = 'Stored load (UTC)'
                            }
                            @{
                                Column = 'PreviousLoadedUtc'
                                Format = 'datetime'
                                Header = 'Compared with (UTC)'
                            }
                            @{
                                Column = 'Change'
                                Header = 'Change'
                            }
                            @{
                                Column = 'PathLabel'
                                Header = 'Permission'
                            }
                            @{
                                Column = 'MailboxName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'Trustee'
                                Header = 'Holder'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                            @{
                                Column = 'Detail'
                                Header = 'Detail'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'XL'
                        Id = 'CH.8'
                        Kind = 'Table'
                        Note = 'What changed on the object between two stored loads, not who changed it. Open a mailbox for its file. The first rows are shown.'
                        Sort = @(
                            @{
                                Column = 'LoadedUtc'
                                Order = 'desc'
                            }
                            @{
                                Column = 'MailboxName'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Trustee'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_AccessChange'
                        Span = 12
                        Title = 'What changed'
                        View = 'Mailbox_AccessChange'
                    }
                )
            )
            Topic = 'changes'
        }
        @{
            Filters = @()
            Name = 'Indicators'
            Question = 'What each figure means, and the limits behind it'
            RailHint = 'What each figure means, and its limits'
            Rows = @(
                , @(
                    @{
                        Id = 'IN.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Each figure of this report in one line, with the view it comes from. A signal says where to look; it is not proof. The limits are the pack''s settings (the setup table MailboxSetting); the report applies none of its own.'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Columns = @(
                            @{
                                Column = 'UnusedDays'
                                Format = 'whole'
                                Header = 'No-use days'
                            }
                            @{
                                Column = 'LargeDelegateCount'
                                Format = 'whole'
                                Header = 'Many holders from'
                            }
                            @{
                                Column = 'LargeTrusteeCount'
                                Format = 'whole'
                                Header = 'Wide reach from'
                            }
                            @{
                                Column = 'QuotaWarnPercent'
                                Format = 'percent'
                                Header = 'Near the limit at'
                            }
                            @{
                                Column = 'DataDate'
                                Format = 'date'
                                Header = 'Data date'
                            }
                        )
                        Height = 'S'
                        Id = 'IN.1'
                        Kind = 'Table'
                        Note = 'One row. No-use days: days without use, counted to the usage report''s refresh date, before a mailbox shows no use. Many holders from: holders that make many holders. Wide reach from: mailboxes one holder can read that make a wide reach. Near the limit at: the share of the send limit used. The defaults apply where the setup table has no value. Data date is the day the newest complete load of a mailbox source ended.'
                        Sort = @(
                            @{
                                Column = 'DataDate'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_Setting'
                        Span = 12
                        Title = 'Limits in force'
                        View = 'Mailbox_Setting'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Columns = @(
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'Title'
                                Header = 'Rule'
                            }
                            @{
                                Column = 'EnabledLabel'
                                Header = 'On'
                            }
                            @{
                                Column = 'Mode'
                                Header = 'Mode'
                            }
                            @{
                                Column = 'Source'
                                Header = 'Set by'
                            }
                        )
                        Height = 'M'
                        Id = 'IN.2'
                        Kind = 'Table'
                        Note = 'One row per rule. A rule that is only watched is evaluated and recorded but is not in the open list.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_Rule'
                        Span = 12
                        Title = 'The rules, and whether they are on'
                        View = 'Mailbox_Rule'
                    }
                )
                , @(
                    @{
                        Id = 'IN.3'
                        Kind = 'Note'
                        Span = 6
                        Text = 'Who can open. Nobody can open: Full Access was read and no person holds any right, on any path. Many holders: distinct people over all rights reach the limit. Not read yet: the Full Access source has not read the mailbox. Partly read: some of the access paths of the mailbox were read and some were not; it says neither that it has holders nor that nobody does. Full Access not collected: a user mailbox, for which Full Access is not read; it does not say that nobody has it. Only disabled holders: everybody who holds a right has a disabled account. Holders are people and accounts that hold a right; the person who gave the right is never shown.'
                    }
                    @{
                        Id = 'IN.4'
                        Kind = 'Note'
                        Span = 6
                        Text = 'Still used and size. Active, unused, new and no data are the usage report''s words, counted to the report''s refresh date, never to today. A mailbox the report does not list is no data, not unused. Near or over the limit: used space against the mailbox''s own send limit. Sign-in account: the flag Exchange reports; not known is never counted as enabled or disabled. The mailbox''s own last user action or last logon is not shown anywhere.'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Columns = @(
                            @{
                                Column = 'Rule'
                                Header = 'Rule code'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'Missing'
                                Header = 'Source not collected'
                            }
                        )
                        Height = 'M'
                        Id = 'IN.5'
                        Kind = 'Table'
                        Note = 'One row per rule, from the engine. Evaluated: every source the rule reads was collected. Partial: a source was read in part. Not collected: a source is missing, the rule finds nothing and the tiles of its findings say so.'
                        Sort = @(
                            @{
                                Column = 'State'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Rule'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mgg_RuleState'
                        Span = 12
                        Title = 'What each rule rests on'
                        View = 'Mgg_RuleState'
                        Where = @(
                            @{
                                Column = 'Pack'
                                Op = 'eq'
                                Value = 'mailboxes'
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
                        Id = 'AB.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'data-age'
                    }
                )
                , @(
                    @{
                        Id = 'AB.0b'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Mailbox_Status'
                        Span = 12
                        Topic = 'setup'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'AB.1'
                        Kind = 'Tile'
                        Note = 'Sources of this pack whose last load is older than expected'
                        Source = 'Mgg_PackFreshnessKept'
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
                                    Value = 'mailboxes'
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
                        Id = 'AB.2'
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
                                    Value = 'mailboxes'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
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
                                Header = 'Expected every'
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
                        Height = 'L'
                        Id = 'AB.3'
                        Kind = 'Table'
                        Note = 'Times are in UTC; age and the expected interval are in minutes. Items out of date counts the items of a source whose data is older than the source''s limit.'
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
                                Value = 'mailboxes'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Id = 'AB.4'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Signals, not proof. Every figure names the view it comes from. The report adds nothing of its own: it shows what the mailboxes pack says.'
                    }
                )
                , @(
                    @{
                        Id = 'AB.5'
                        Kind = 'Note'
                        Span = 12
                        Text = 'What this report cannot see. Full Access is read for shared, room, equipment and scheduling mailboxes only: for a user mailbox it is not collected, and that is not the same as nobody having it. Groups that hold a right are not opened: their members are not counted as holders. Who owns a mailbox is not collected: the people who can open it are holders, not owners. Where a mailbox forwards its mail and whether it is on hold are collected and not shown yet. The mailbox''s own last user action or last logon is not shown anywhere; use is the usage report''s word, counted to its refresh date, and a mailbox the report does not list is no data. The usage report may hide names in the tenant; then no mailbox matches it. Folder sharing is read per mailbox and may be partly read. Trustees are resolved by name: a name that matches nobody is listed as not found. Several statements of the pack are marked to be verified on the tenant.'
                    }
                )
            )
            Topic = 'data-age'
        }
        @{
            Filters = @(
                'MailboxType'
                'Mailbox'
            )
            Name = 'Export'
            Question = 'Every mailbox, one row each, to take to Excel'
            RailHint = 'One row per mailbox'
            Rows = @(
                , @(
                    @{
                        Basis = @(
                            'Mailbox_Entity'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'Address'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'Created'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'AccountState'
                                Header = 'Account'
                            }
                            @{
                                Column = 'ActivityStatus'
                                Header = 'Use'
                            }
                            @{
                                Column = 'ReportLastActivity'
                                Format = 'date'
                                Header = 'Last use in the usage report'
                            }
                            @{
                                Column = 'ReportAsOfUtc'
                                Format = 'date'
                                Header = 'Report as of'
                            }
                            @{
                                Column = 'QuotaStatus'
                                Header = 'Against the limit'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'XL'
                        Id = 'X.1'
                        Kind = 'Table'
                        Note = 'One row per mailbox. Use the panel menu to download the table. Account is the flag Exchange reports; not known is not enabled and not disabled.'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_Inventory'
                        Span = 12
                        Title = 'Mailboxes, one row each: what it is'
                        View = 'Mailbox_Inventory'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'AccessStatus'
                                Header = 'Access'
                            }
                            @{
                                Column = 'FullAccess'
                                Format = 'whole'
                                Header = 'Full access'
                            }
                            @{
                                Column = 'SendAs'
                                Format = 'whole'
                                Header = 'Send as'
                            }
                            @{
                                Column = 'SendOnBehalf'
                                Format = 'whole'
                                Header = 'On behalf'
                            }
                            @{
                                Column = 'FolderShares'
                                Format = 'whole'
                                Header = 'Folder sharing'
                            }
                            @{
                                Column = 'Delegates'
                                Format = 'whole'
                                Header = 'Holders'
                            }
                            @{
                                Column = 'DisabledDelegates'
                                Format = 'whole'
                                Header = 'Disabled holders'
                            }
                            @{
                                Column = 'EveryoneShares'
                                Format = 'whole'
                                Header = 'To everyone'
                            }
                        )
                        Drill = @{
                            Key = 'MailboxKey'
                            Page = 'Mailbox file'
                        }
                        Height = 'XL'
                        Id = 'X.2'
                        Kind = 'Table'
                        Note = 'One row per mailbox: the holders per right, counted once per person. To everyone: folder entries for everyone in the organisation or anyone.'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_AccessSummary'
                        Span = 12
                        Title = 'Mailboxes, one row each: who can open it'
                        View = 'Mailbox_AccessSummary'
                    }
                )
            )
            Topic = $null
            WaitsForViews = @(
                'Mailbox_AccessChange'
                'Mailbox_Entity'
            )
        }
        @{
            DrillKey = 'Mailbox'
            Filters = @(
                'Mailbox'
            )
            Hidden = $true
            ListsFindings = $true
            Name = 'Mailbox file'
            NothingChosen = 'Empty until one mailbox is chosen'
            Question = 'Everything about one mailbox'
            RailHint = 'Opened from a row of any table that names a mailbox'
            Rows = @(
                , @(
                    @{
                        Id = 'MF.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Opened from a row of any table that names a mailbox. The address is shown on purpose, so the mailbox can be found in Exchange. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_Entity'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Mailbox'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'Address'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'Created'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'AccountState'
                                Header = 'Account'
                            }
                            @{
                                Column = 'ActivityStatus'
                                Header = 'Use'
                            }
                            @{
                                Column = 'ReportAsOfUtc'
                                Format = 'date'
                                Header = 'Report as of'
                            }
                            @{
                                Column = 'HasArchiveLabel'
                                Header = 'Has archive'
                            }
                            @{
                                Column = 'QuotaStatus'
                                Header = 'Against the limit'
                            }
                        )
                        Height = 'S'
                        Id = 'MF.1'
                        Kind = 'Table'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_Inventory'
                        Span = 12
                        Title = 'What it is'
                        View = 'Mailbox_Inventory'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_AccessChange'
                        )
                        Id = 'MF.2'
                        Kind = 'Tile'
                        Note = 'Distinct holders over all rights'
                        Source = 'Mailbox_AccessSummary'
                        Span = 3
                        Title = 'People who can open it'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Delegates'
                            Format = 'whole'
                            View = 'Mailbox_AccessSummary'
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_Entity'
                        )
                        Id = 'MF.3'
                        Kind = 'Tile'
                        Note = 'The mailbox statistics, else the usage report'
                        Source = 'Mailbox_Inventory'
                        Span = 3
                        Title = 'Size, GB'
                        Value = @{
                            Agg = 'sum'
                            Column = 'SizeGB'
                            Format = 'one'
                            View = 'Mailbox_Inventory'
                        }
                    }
                    @{
                        Basis = @(
                            'Mailbox_Entity'
                        )
                        Id = 'MF.4'
                        Kind = 'Tile'
                        Note = 'Size over the send limit'
                        Source = 'Mailbox_Inventory'
                        Span = 3
                        Title = 'Percent of its limit'
                        Value = @{
                            Agg = 'max'
                            Column = 'PercentOfQuota'
                            Format = 'percent'
                            View = 'Mailbox_Inventory'
                        }
                    }
                    @{
                        Id = 'MF.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'Access for a deleted, disabled or unknown account'
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 3
                        Title = 'Entries to clean up'
                        Value = @{
                            Agg = 'count'
                            View = 'Mailbox_OrphanTrustee'
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Mailbox_Name'
                        )
                        Columns = @(
                            @{
                                Column = 'PathLabel'
                                Header = 'Permission'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                            @{
                                Column = 'RightsWords'
                                Header = 'Rights held, in words'
                            }
                            @{
                                Column = 'FolderPath'
                                Header = 'Folder'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Header = 'Holder'
                            }
                            @{
                                Column = 'TrusteeKind'
                                Header = 'Holder kind'
                            }
                            @{
                                Column = 'TrusteeDepartment'
                                Header = 'Department'
                            }
                            @{
                                Column = 'TrusteeEnabledLabel'
                                Header = 'Account enabled'
                            }
                        )
                        Height = 'L'
                        Id = 'MF.6'
                        Kind = 'Table'
                        Note = 'One row per holder and right. Account enabled: one is yes, zero is no, empty is not known. The person who gave the right is never shown.'
                        Sort = @(
                            @{
                                Column = 'PathLabel'
                                Order = 'asc'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_Access'
                        Span = 12
                        Title = 'Who can open it, and by which right'
                        View = 'Mailbox_Access'
                        Where = @(
                            @{
                                Column = 'IsRoutine'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsDeny'
                                Op = 'eq'
                                Value = 0
                            }
                            @{
                                Column = 'IsAccess'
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
                                Column = 'Reason'
                                Header = 'Reason'
                            }
                            @{
                                Column = 'PathLabel'
                                Header = 'Permission'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Header = 'Holder'
                            }
                            @{
                                Column = 'TrusteeText'
                                Header = 'As written'
                            }
                        )
                        Height = 'M'
                        Id = 'MF.7'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxOrphanTrusteeFolderFullAccessMbxSendAsUsers'
                        )
                        Note = 'One row per access entry.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Reason'
                                Order = 'asc'
                            }
                            @{
                                Column = 'TrusteeNameShown'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_OrphanTrustee'
                        Span = 6
                        Title = 'Entries to clean up'
                        View = 'Mailbox_OrphanTrustee'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'Reason'
                                Header = 'Reason'
                            }
                            @{
                                Column = 'PathLabel'
                                Header = 'Permission'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                            @{
                                Column = 'TrusteeName'
                                Header = 'Holder'
                            }
                        )
                        Height = 'M'
                        Id = 'MF.8'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxExternalTrusteeFolderFullAccessMbxSendAs'
                        )
                        Note = 'One row per access entry.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Reason'
                                Order = 'asc'
                            }
                            @{
                                Column = 'TrusteeName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_ExternalTrustee'
                        Span = 6
                        Title = 'Access held by accounts outside'
                        View = 'Mailbox_ExternalTrustee'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'FolderPath'
                                Header = 'Folder'
                            }
                            @{
                                Column = 'SharedWith'
                                Header = 'Shared with'
                            }
                            @{
                                Column = 'Level'
                                Header = 'Level'
                            }
                            @{
                                Column = 'Exposure'
                                Header = 'What can be seen'
                            }
                        )
                        Height = 'M'
                        Id = 'MF.9'
                        Kind = 'Table'
                        Needs = @(
                            'RestsMailboxFolderAnonymousFolderMbx'
                        )
                        Note = 'One row per folder and entry.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'FolderPath'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_FolderAnonymous'
                        Span = 6
                        Title = 'Folders shared with everyone'
                        View = 'Mailbox_FolderAnonymous'
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'LoadedUtc'
                                Format = 'datetime'
                                Header = 'Stored load (UTC)'
                            }
                            @{
                                Column = 'Change'
                                Header = 'Change'
                            }
                            @{
                                Column = 'PathLabel'
                                Header = 'Permission'
                            }
                            @{
                                Column = 'Trustee'
                                Header = 'Holder'
                            }
                            @{
                                Column = 'AccessRight'
                                Header = 'Right'
                            }
                        )
                        Height = 'M'
                        Id = 'MF.10'
                        Kind = 'Table'
                        Note = 'What changed on the object between two stored loads, not who changed it.'
                        Sort = @(
                            @{
                                Column = 'LoadedUtc'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Trustee'
                                Order = 'asc'
                            }
                        )
                        Source = 'Mailbox_AccessChange'
                        Span = 6
                        Title = 'Access gained and lost'
                        View = 'Mailbox_AccessChange'
                    }
                )
            )
            Topic = $null
            WaitsForViews = @(
                'Mailbox_AccessChange'
                'Mailbox_Entity'
                'Mailbox_Name'
            )
        }
    )
}
