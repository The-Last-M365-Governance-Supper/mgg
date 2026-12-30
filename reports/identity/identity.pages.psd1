# Page definition of the identity pack in one file: data only, pages in the order of the side rail.
@{
    Format = 1
    Pack = 'identity'
    Title = 'Identity'
    StatusView = 'Identity_Status'
    VerdictView = 'Identity_Verdict'
    PackStatusView = 'Identity_PackStatus'
    Needs = @{
        ApprovedList = @{
            View = 'Identity_Counter'
            Where = @(
                @{
                    Column = 'ApprovedDomains'
                    Op = 'gt'
                    Value = 0
                }
            )
            Words = 'Not set up'
        }
        Compared = @{
            View = 'Identity_Status'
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
            Words = 'Not compared'
        }
        FeedExoMailboxes = @{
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
                    Value = 'Identity_Action'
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
        FeedGraphDirectoryRoleAssignments = @{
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
                    Value = 'Identity_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-directory-role-assignments'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedGraphGroups = @{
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
                    Value = 'Identity_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-groups'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedGraphLicenses = @{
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
                    Value = 'Identity_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-licenses'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedGraphReportActiveUsers = @{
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
                    Value = 'Identity_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-report-active-users'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedGraphReportMailboxUsage = @{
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
                    Value = 'Identity_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-report-mailbox-usage'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedGraphUserAuthMethods = @{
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
                    Value = 'Identity_Method'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-user-auth-methods'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedGraphUserLicenses = @{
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
                    Value = 'Identity_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-user-licenses'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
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
                    Value = 'Identity_Action'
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
        MarkGuestNoRecentUse = @{
            Holds = @(
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Partial'
                }
            )
            Mark = $true
            View = 'Mgg_RuleStateKept'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-NO-RECENT-USE'
                }
            )
            Words = 'Partly collected'
        }
        MarkGuestNoUseRecorded = @{
            Holds = @(
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Partial'
                }
            )
            Mark = $true
            View = 'Mgg_RuleStateKept'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-NO-USE-RECORDED'
                }
            )
            Words = 'Partly collected'
        }
        MarkIdentityActionActiveUsers = @{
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
                    Value = 'Identity_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-report-active-users'
                }
            )
            Words = 'Partly collected'
        }
        MarkNoprot = @{
            Holds = @(
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Partial'
                }
            )
            Mark = $true
            View = 'Mgg_RuleStateKept'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'NOPROT'
                }
            )
            Words = 'Partly collected'
        }
        MarkNoprotExpired = @{
            Holds = @(
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Partial'
                }
            )
            Mark = $true
            View = 'Mgg_RuleStateKept'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'NOPROT-EXPIRED'
                }
            )
            Words = 'Partly collected'
        }
        MarkNouseLicensed = @{
            Holds = @(
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Partial'
                }
            )
            Mark = $true
            View = 'Mgg_RuleStateKept'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'NOUSE-LICENSED'
                }
            )
            Words = 'Partly collected'
        }
        RuleGuestDisabled = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-DISABLED'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        RuleGuestNoRecentUse = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-NO-RECENT-USE'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        RuleGuestNoUseRecorded = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-NO-USE-RECORDED'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        RuleGuestPending = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-PENDING'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        RuleGuestUnapproved = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-UNAPPROVED'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        RuleNoProt = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'NOPROT'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        RuleNoProtExpired = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'NOPROT-EXPIRED'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        RuleNoUseLicensed = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'NOUSE-LICENSED'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        RulePhoneBeside = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'PHONE-BESIDE-STRONG'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        RulePrivWeak = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'PRIV-WEAK'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        RuleWeakPhone = @{
            View = 'Identity_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'WEAK-PHONE'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is off'
        }
        StateGuestDisabled = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-DISABLED'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        StateGuestNoRecentUse = @{
            View = 'Mgg_RuleStateKept'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-NO-RECENT-USE'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        StateGuestNoUseRecorded = @{
            View = 'Mgg_RuleStateKept'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-NO-USE-RECORDED'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        StateGuestPending = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-PENDING'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        StateGuestUnapproved = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'GUEST-UNAPPROVED'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        StateNoprot = @{
            View = 'Mgg_RuleStateKept'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'NOPROT'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        StateNoprotExpired = @{
            View = 'Mgg_RuleStateKept'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'NOPROT-EXPIRED'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        StateNouseLicensed = @{
            View = 'Mgg_RuleStateKept'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'NOUSE-LICENSED'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        StatePrivWeak = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'identity'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'PRIV-WEAK'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        TierCompared = @{
            View = 'Identity_TierPair'
            Words = 'No earlier read'
        }
        UsageReports = @{
            View = 'Identity_ActivityStatus'
            Where = @(
                @{
                    Column = 'ReportRows'
                    Op = 'gt'
                    Value = 0
                }
                @{
                    Column = 'ReportRowsMatched'
                    Op = 'gt'
                    Value = 0
                }
            )
            Words = 'No use data'
        }
    }
    Dimensions = @{
        Department = @{
            Key = 'Department'
            Label = 'Department'
            Title = 'Department'
            View = 'Identity_TierCount'
        }
        Entity = @{
            Key = 'EntityLabel'
            Label = 'EntityLabel'
            Title = 'Entity'
            View = 'Identity_ObjectEntity'
            Within = 'EntityGroup'
        }
        EntityGroup = @{
            Key = 'EntityGroupLabel'
            Label = 'EntityGroupLabel'
            Title = 'Entity group'
            View = 'Identity_ObjectEntity'
        }
        Person = @{
            Key = 'UserId'
            Label = 'UserPrincipalName'
            Search = $true
            Title = 'Person'
            View = 'Identity_User'
        }
        SourceDomain = @{
            Key = 'SourceDomain'
            Label = 'SourceDomain'
            Title = 'Source domain'
            View = 'Identity_Guest'
        }
        UserType = @{
            Key = 'UserType'
            Label = 'UserType'
            Title = 'Account type'
            View = 'Identity_User'
        }
    }
    Views = @{
        Identity_Action = @{
            Person = 'ObjectKey'
        }
        Identity_Activity = @{
            UserType = 'UserType'
        }
        Identity_Guest = @{
            SourceDomain = 'SourceDomain'
        }
        Identity_Method = @{
            Person = 'UserId'
        }
        Identity_ObjectEntity = @{
            Entity = 'EntityLabel'
            EntityGroup = 'EntityGroupLabel'
        }
        Identity_Person = @{
            UserType = 'UserType'
        }
        Identity_Role = @{
            Person = 'UserId'
        }
        Identity_TierChange = @{
            Person = 'UserId'
        }
        Identity_TierCount = @{
            Department = 'Department'
        }
        Identity_User = @{
            Department = 'Department'
            Person = 'UserId'
            UserType = 'UserType'
        }
        Identity_UserChange = @{
            Person = 'UserId'
        }
    }
    Pages = @(
        @{
            Filters = @()
            Name = 'Overview'
            Question = 'How many accounts there are, and what the pack says about them'
            Rows = @(
                , @(
                    @{
                        Id = 'IOV.0'
                        Kind = 'Verdict'
                        Size = 'Lead'
                        Source = 'Identity_Verdict'
                        Span = 12
                        Verdict = 'first-look'
                    }
                )
                , @(
                    @{
                        Id = 'IOV.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Accounts are the directory accounts, members and guests. A disabled account is not a finding by itself: leavers, shared mailboxes and service accounts are kept on purpose. A guest is not bad by itself. Not known is not none: where a source is not collected the page says so in words.'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IOV.1'
                        Kind = 'Tile'
                        Note = 'Every directory account, members and guests'
                        Source = 'Identity_User'
                        Span = 4
                        StateFrom = 'overview'
                        Title = 'Accounts'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_User'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IOV.2'
                        Kind = 'Tile'
                        Note = 'Part of the accounts'
                        Source = 'Identity_User'
                        Span = 4
                        Title = 'Members'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_User'
                            Where = @(
                                @{
                                    Column = 'UserType'
                                    Op = 'eq'
                                    Value = 'Member'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IOV.3'
                        Kind = 'Tile'
                        Note = 'Part of the accounts'
                        Source = 'Identity_User'
                        Span = 4
                        StateFrom = 'guests'
                        Title = 'Guests'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_User'
                            Where = @(
                                @{
                                    Column = 'UserType'
                                    Op = 'eq'
                                    Value = 'Guest'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IOV.4'
                        Kind = 'Tile'
                        Note = 'Part of the accounts'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Enabled members'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_User'
                            Where = @(
                                @{
                                    Column = 'UserType'
                                    Op = 'eq'
                                    Value = 'Member'
                                }
                                @{
                                    Column = 'Enabled'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IOV.5'
                        Kind = 'Tile'
                        Note = 'Part of the accounts: leavers, shared mailboxes and service accounts are among them'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Disabled members'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_User'
                            Where = @(
                                @{
                                    Column = 'UserType'
                                    Op = 'eq'
                                    Value = 'Member'
                                }
                                @{
                                    Column = 'Enabled'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IOV.6'
                        Kind = 'Tile'
                        Note = 'Part of the accounts'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Enabled guests'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_User'
                            Where = @(
                                @{
                                    Column = 'UserType'
                                    Op = 'eq'
                                    Value = 'Guest'
                                }
                                @{
                                    Column = 'Enabled'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IOV.7'
                        Kind = 'Tile'
                        Note = 'Part of the accounts'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Disabled guests'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_User'
                            Where = @(
                                @{
                                    Column = 'UserType'
                                    Op = 'eq'
                                    Value = 'Guest'
                                }
                                @{
                                    Column = 'Enabled'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IOV.8'
                        Kind = 'Tile'
                        Note = 'The open list of the rules that are on'
                        Source = 'Identity_Action'
                        Span = 4
                        StateFrom = 'actions'
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                        }
                    }
                    @{
                        Id = 'IOV.9'
                        Kind = 'Tile'
                        Note = 'Part of the open findings'
                        Source = 'Identity_Action'
                        Span = 4
                        Title = 'Open findings, priority one'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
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
                        Id = 'IOV.10'
                        Kind = 'Tile'
                        Note = 'Distinct accounts in the open list'
                        Source = 'Identity_Action'
                        Span = 4
                        Title = 'Accounts with a finding'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ObjectKey'
                            View = 'Identity_Action'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IOV.9b'
                        Kind = 'Tile'
                        Note = 'Part of the open findings'
                        Source = 'Identity_Action'
                        Span = 6
                        Title = 'Open findings, priority two'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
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
                        Basis = @(
                            'Identity_Activity'
                        )
                        Id = 'IOV.9c'
                        Kind = 'Tile'
                        Note = 'Part of the open findings'
                        Source = 'Identity_Action'
                        Span = 6
                        Title = 'Open findings, priority three'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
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
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Category = 'UserType'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IOV.11'
                        Kind = 'Chart'
                        Note = 'One bar per account type.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_User'
                        Span = 4
                        Title = 'Accounts, by account type'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_User'
                    }
                    @{
                        Category = 'Tier'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IOV.12'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'The strongest method each enabled account has registered.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_TierCount'
                        Span = 4
                        Title = 'Enabled accounts read, by strongest method'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Users'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_TierCount'
                    }
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Category = 'ActivityState'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IOV.13'
                        Kind = 'Chart'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'The engine''s state from the usage reports, at their refresh date. Not known is not unused.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = @(
                            'Identity_User'
                            'Identity_ActivityStatus'
                        )
                        Span = 4
                        Title = 'Accounts, by use of the services'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_User'
                    }
                )
            )
            Topic = 'overview'
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Action list'
            Question = 'What needs looking at first, by rule'
            Rows = @(
                , @(
                    @{
                        Id = 'IAL.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'actions'
                    }
                )
                , @(
                    @{
                        Id = 'IAL.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The open list of the rules that are on. A rule that is off or only observed has no rows, and its tile says so. Signals, not proof: a finding says where to look first, not what is wrong. A priority is the rule''s own: one is high, two medium, three low.'
                    }
                )
                , @(
                    @{
                        Id = 'IAL.1'
                        Kind = 'Tile'
                        Note = 'Every row of the open list'
                        Source = 'Identity_Action'
                        Span = 6
                        StateFrom = 'actions'
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                        }
                    }
                    @{
                        Id = 'IAL.2'
                        Kind = 'Tile'
                        Note = 'Part of the open findings'
                        Source = 'Identity_Action'
                        Span = 6
                        Title = 'Open, priority one'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Priority'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IAL.3'
                        Kind = 'Tile'
                        Note = 'Distinct accounts'
                        Source = 'Identity_Action'
                        Span = 6
                        Title = 'Accounts with a finding'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ObjectKey'
                            View = 'Identity_Action'
                        }
                    }
                    @{
                        Id = 'IAL.4'
                        Kind = 'Tile'
                        Note = 'Off or only observed: they give no rows'
                        Source = 'Identity_Rule'
                        Span = 6
                        Title = 'Rules not on'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Rule'
                            Where = @(
                                @{
                                    Column = 'Mode'
                                    Op = 'ne'
                                    Value = 'On'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'IAL.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RulePrivWeak'
                            'StatePrivWeak'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Privileged account below the strongest tier'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'PRIV-WEAK'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'IAL.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleNoProt'
                            'StateNoprot'
                            'MarkNoprot'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                            'Mgg_RuleStateKept'
                        )
                        Span = 3
                        Title = 'No sign-in protection, not explained'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'NOPROT'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'IAL.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleNoProtExpired'
                            'StateNoprotExpired'
                            'MarkNoprotExpired'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                            'Mgg_RuleStateKept'
                        )
                        Span = 3
                        Title = 'No sign-in protection, exemption ended'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'NOPROT-EXPIRED'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'IAL.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleGuestUnapproved'
                            'StateGuestUnapproved'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Guest from a domain that is not approved'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'GUEST-UNAPPROVED'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'IAL.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleGuestPending'
                            'StateGuestPending'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Guest invitation not accepted'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'GUEST-PENDING'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'IAL.10'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleGuestNoUseRecorded'
                            'StateGuestNoUseRecorded'
                            'MarkGuestNoUseRecorded'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                            'Mgg_RuleStateKept'
                        )
                        Span = 3
                        Title = 'Accepted guest with no use recorded'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'GUEST-NO-USE-RECORDED'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'IAL.11'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleGuestNoRecentUse'
                            'StateGuestNoRecentUse'
                            'MarkGuestNoRecentUse'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                            'Mgg_RuleStateKept'
                        )
                        Span = 3
                        Title = 'Guest with no recent use'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'GUEST-NO-RECENT-USE'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'IAL.12'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleGuestDisabled'
                            'StateGuestDisabled'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Guest disabled but still present'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'GUEST-DISABLED'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IAL.13'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphLicenses'
                            'RuleNoUseLicensed'
                            'StateNouseLicensed'
                            'MarkNouseLicensed'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                            'Mgg_RuleStateKept'
                        )
                        Span = 4
                        Title = 'Paid licence and no recent use'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'NOUSE-LICENSED'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IAL.14'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleWeakPhone'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                        )
                        Span = 4
                        Title = 'Strongest method is a phone'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'WEAK-PHONE'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IAL.15'
                        Kind = 'Tile'
                        Needs = @(
                            'RulePhoneBeside'
                        )
                        Note = 'Open findings of this rule'
                        Source = @(
                            'Identity_Action'
                            'Identity_Rule'
                        )
                        Span = 4
                        Title = 'Phone still registered beside a strong method'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'PHONE-BESIDE-STRONG'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'RuleTitle'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IAL.18'
                        Kind = 'Chart'
                        Note = 'One bar per rule that has open findings, by the rule''s title.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Findings'
                            }
                        )
                        Source = 'Identity_Action'
                        Span = 12
                        Title = 'Open findings, by rule'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Findings'
                            }
                        )
                        View = 'Identity_Action'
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
                                Header = 'Account'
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
                        Drill = @{
                            Key = 'ObjectKey'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IAL.16'
                        Kind = 'Table'
                        Note = 'One row per account and rule. Open an account for its file. The exemption-ended rule is in the next table: its sentence quotes a reason that a person typed.'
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
                        Source = 'Identity_Action'
                        Span = 12
                        Title = 'Open findings'
                        View = 'Identity_Action'
                        Where = @(
                            @{
                                Column = 'Rule'
                                Op = 'ne'
                                Value = 'NOPROT-EXPIRED'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_CounterHistory'
                        )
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
                                Header = 'Account'
                            }
                            @{
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Drill = @{
                            Key = 'ObjectKey'
                            Page = 'Person file'
                        }
                        Height = 'S'
                        Id = 'IAL.17'
                        Kind = 'Table'
                        Note = 'The accounts that have no method and whose exemption has ended. The engine''s sentence quotes the exemption reason, which is customer free text, so it is not shown.'
                        Sort = @(
                            @{
                                Column = 'ObjectName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Action'
                        Span = 12
                        Title = 'Exemption ended'
                        View = 'Identity_Action'
                        Where = @(
                            @{
                                Column = 'Rule'
                                Op = 'eq'
                                Value = 'NOPROT-EXPIRED'
                            }
                        )
                    }
                )
            )
            Topic = 'actions'
        }
        @{
            Filters = @(
                'Department'
            )
            Name = 'Sign-in strength'
            Question = 'How strong is the strongest method of each enabled account'
            Rows = @(
                , @(
                    @{
                        Id = 'ISS.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'strength'
                    }
                )
                , @(
                    @{
                        Id = 'ISS.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The strongest method each enabled account has registered, from the authentication methods feed. A guest, a disabled account and an account the feed has not reached are not read: Not read is not None. A method is a fact about the account; a sign-in is an event and is not shown anywhere.'
                    }
                )
                , @(
                    @{
                        Id = 'ISS.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled accounts whose methods were read'
                        Source = 'Identity_TierCount'
                        Span = 4
                        StateFrom = 'strength'
                        Title = 'Accounts read'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Users'
                            Format = 'whole'
                            View = 'Identity_TierCount'
                        }
                    }
                    @{
                        Id = 'ISS.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Strongest method is a security key, Windows Hello or a platform credential'
                        Source = 'Identity_TierCount'
                        Span = 4
                        Title = 'Phishing-resistant'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Users'
                            Format = 'whole'
                            View = 'Identity_TierCount'
                            Where = @(
                                @{
                                    Column = 'TierRank'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'ISS.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Strongest method is an authenticator app or a token'
                        Source = 'Identity_TierCount'
                        Span = 4
                        Title = 'Strong app'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Users'
                            Format = 'whole'
                            View = 'Identity_TierCount'
                            Where = @(
                                @{
                                    Column = 'TierRank'
                                    Op = 'eq'
                                    Value = 2
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'ISS.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Strongest method is a phone'
                        Source = 'Identity_TierCount'
                        Span = 4
                        Title = 'Phone'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Users'
                            Format = 'whole'
                            View = 'Identity_TierCount'
                            Where = @(
                                @{
                                    Column = 'TierRank'
                                    Op = 'eq'
                                    Value = 3
                                }
                            )
                        }
                    }
                    @{
                        Id = 'ISS.5'
                        Kind = 'Tile'
                        Note = 'Read, and no method that counts'
                        Source = 'Identity_TierCount'
                        Span = 4
                        Title = 'None'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Users'
                            Format = 'whole'
                            View = 'Identity_TierCount'
                            Where = @(
                                @{
                                    Column = 'TierRank'
                                    Op = 'eq'
                                    Value = 4
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_CounterHistory'
                        )
                        Id = 'ISS.6'
                        Kind = 'Tile'
                        Note = 'Enabled members the feed has not reached; all departments, the filter does not apply'
                        Source = 'Identity_Counter'
                        Span = 4
                        Title = 'Not read yet'
                        Value = @{
                            Agg = 'value'
                            Column = 'NotRead'
                            Format = 'whole'
                            View = 'Identity_Counter'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Tier'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'ISS.7'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'One bar per tier.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_TierCount'
                        Span = 4
                        Title = 'Accounts read, by strongest method'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Users'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_TierCount'
                    }
                    @{
                        Category = 'Department'
                        Form = 'share'
                        Height = 'L'
                        Id = 'ISS.8'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Each bar is one department; the parts are the share of its accounts per tier.'
                        Series = 'Tier'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Share'
                            }
                        )
                        Source = 'Identity_TierCount'
                        Span = 8
                        Title = 'Strongest method, by department'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Users'
                                Format = 'percent'
                                Label = 'Share'
                            }
                        )
                        View = 'Identity_TierCount'
                    }
                )
                , @(
                    @{
                        Category = 'EntityLabel'
                        Form = 'share'
                        Height = 'L'
                        Id = 'ISS.10'
                        Kind = 'Chart'
                        Note = 'Each bar is one entity; the parts are the share of its enabled accounts per tier. Accounts whose methods were read.'
                        Series = 'Tier'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Share'
                            }
                        )
                        Source = 'Identity_User'
                        Span = 12
                        Title = 'Strongest method, by entity'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'percent'
                                Label = 'Share'
                            }
                        )
                        View = 'Identity_User'
                        Where = @(
                            @{
                                Column = 'Enabled'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'MethodsRead'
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
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'UserType'
                                Header = 'Account type'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Strongest method'
                            }
                            @{
                                Column = 'Users'
                                Format = 'whole'
                                Header = 'Accounts'
                            }
                            @{
                                Column = 'Privileged'
                                Format = 'whole'
                                Header = 'Privileged'
                            }
                            @{
                                Column = 'WithPhone'
                                Format = 'whole'
                                Header = 'With a phone'
                            }
                        )
                        Height = 'L'
                        Id = 'ISS.9'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'One row per department, account type and tier. Privileged counts accounts that hold a privileged role. With a phone counts accounts that still have a phone registered.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Department'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Users'
                                Order = 'desc'
                            }
                        )
                        Source = 'Identity_TierCount'
                        Span = 12
                        Title = 'Strongest method, by department'
                        View = 'Identity_TierCount'
                    }
                )
            )
            Topic = 'strength'
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'No protection'
            Question = 'Which enabled accounts have no sign-in method that counts, and which of those are explained'
            Rows = @(
                , @(
                    @{
                        Id = 'INP.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'no-protection'
                    }
                )
                , @(
                    @{
                        Id = 'INP.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Enabled accounts whose methods were read and that have no method that counts. The methods feed alone decides: no licence, use or sign-in sharpens or softens it. A password, a recovery address and a temporary access pass are no protection. Shared, room and equipment mailboxes and service accounts are left off. An exemption that is still valid explains an account; one that has ended shows it again.'
                    }
                )
                , @(
                    @{
                        Id = 'INP.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled, read, no method that counts'
                        Source = 'Identity_NoProtection'
                        Span = 6
                        Title = 'On the worklist'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_NoProtection'
                        }
                    }
                    @{
                        Id = 'INP.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'No exemption covers the account; includes the ended ones'
                        Source = 'Identity_NoProtection'
                        Span = 6
                        StateFrom = 'no-protection'
                        Title = 'Not explained'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_NoProtection'
                            Where = @(
                                @{
                                    Column = 'FlagUnexplained'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'INP.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Part of not explained: an exemption covered the account and has ended'
                        Source = 'Identity_NoProtection'
                        Span = 6
                        Title = 'Exemption ended'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_NoProtection'
                            Where = @(
                                @{
                                    Column = 'Status'
                                    Op = 'eq'
                                    Value = 'Exemption ended'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'INP.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'An exemption is still valid'
                        Source = 'Identity_NoProtection'
                        Span = 6
                        Title = 'Explained'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_NoProtection'
                            Where = @(
                                @{
                                    Column = 'Status'
                                    Op = 'eq'
                                    Value = 'Explained'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'INP.5'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled, read, no method, not applicable: not on the worklist'
                        Source = 'Identity_Counter'
                        Span = 3
                        Title = 'Routine accounts left off'
                        Value = @{
                            Agg = 'value'
                            Column = 'NoMethodRoutine'
                            Format = 'whole'
                            View = 'Identity_Counter'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'INP.6'
                        Kind = 'Tile'
                        Note = 'Rows the customer wrote'
                        Source = 'Identity_Exemption'
                        Span = 3
                        Title = 'Exemptions in the setup table'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Exemption'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_CounterHistory'
                        )
                        Id = 'INP.7'
                        Kind = 'Tile'
                        Note = 'Of the exemptions, on the worklist'
                        Source = 'Identity_Exemption'
                        Span = 3
                        Title = 'Exemptions that match nobody'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Exemption'
                            Where = @(
                                @{
                                    Column = 'Matches'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'INP.8'
                        Kind = 'Tile'
                        Note = 'Ended, or the date is not understood'
                        Source = 'Identity_Exemption'
                        Span = 3
                        Title = 'Exemptions that have ended'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Exemption'
                            Where = @(
                                @{
                                    Column = 'Status'
                                    Op = 'ne'
                                    Value = 'Active'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Status'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'INP.9'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'One bar per status.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_NoProtection'
                        Span = 6
                        Title = 'The worklist, by status'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_NoProtection'
                    }
                    @{
                        Category = 'Department'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'INP.10'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Accounts on the worklist with no valid exemption.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_NoProtection'
                        Span = 6
                        Title = 'Not explained, by department'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_NoProtection'
                        Where = @(
                            @{
                                Column = 'FlagUnexplained'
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
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'Status'
                                Header = 'Status'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'CreatedDateTime'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'Licences'
                                Format = 'whole'
                                Header = 'Licences'
                            }
                            @{
                                Column = 'PaidLicences'
                                Format = 'whole'
                                Header = 'Paid licences'
                            }
                            @{
                                Column = 'FlagCount'
                                Format = 'whole'
                                Header = 'Findings'
                            }
                            @{
                                Column = 'ActivityState'
                                Header = 'Use of the services'
                            }
                            @{
                                Column = 'ExemptValidUntil'
                                Format = 'date'
                                Header = 'Exemption until'
                            }
                            @{
                                Column = 'HasExemptReasonLabel'
                                Header = 'Exemption reason filled'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'INP.11'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphLicenses'
                            'FeedGraphReportMailboxUsage'
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUserLicenses'
                            'FeedGraphUsers'
                        )
                        Note = 'One row per account. Open an account for its file. An empty exemption date is no end date or no exemption, not known. The exemption reason is customer free text and is not shown; Exemption reason filled: yes or no.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'FlagCount'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Status'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_NoProtection'
                        Span = 12
                        Title = 'The worklist'
                        View = 'Identity_NoProtection'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_CounterHistory'
                        )
                        Columns = @(
                            @{
                                Column = 'Pattern'
                                Header = 'Account name pattern'
                            }
                            @{
                                Column = 'ValidUntil'
                                Format = 'date'
                                Header = 'Valid until'
                            }
                            @{
                                Column = 'Status'
                                Header = 'Status'
                            }
                            @{
                                Column = 'HasReasonLabel'
                                Header = 'Reason filled'
                            }
                            @{
                                Column = 'Matches'
                                Format = 'whole'
                                Header = 'Worklist accounts it matches'
                            }
                        )
                        Height = 'M'
                        Id = 'INP.12'
                        Kind = 'Table'
                        Note = 'The rows of the exemption setup table, with how many accounts on the worklist each matches. The reason is customer free text and is not shown; Reason filled: yes or no. A pattern that matches nobody shows as zero.'
                        Sort = @(
                            @{
                                Column = 'Status'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Pattern'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Exemption'
                        Span = 12
                        Title = 'Exemptions'
                        View = 'Identity_Exemption'
                    }
                )
            )
            Topic = 'no-protection'
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Weak methods'
            Question = 'Which accounts rely on a phone, and which have only one method'
            RailHint = 'Phone, and one method only'
            Rows = @(
                , @(
                    @{
                        Id = 'IWM.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Accounts whose strongest method is a phone, and accounts with a strong method that still have a phone registered. The default method of an account is not collected, so the second list is a stand-in: it lists people who could still be asked for a phone. Both lists are shown whether or not the rule behind them is on. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'IWM.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled accounts read'
                        Source = 'Identity_TierCount'
                        Span = 3
                        Title = 'Phone is the strongest'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Users'
                            Format = 'whole'
                            View = 'Identity_TierCount'
                            Where = @(
                                @{
                                    Column = 'TierRank'
                                    Op = 'eq'
                                    Value = 3
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IWM.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'A strong method and a phone, both registered'
                        Source = 'Identity_PhoneBesideStrong'
                        Span = 3
                        Title = 'Phone beside a strong method'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_PhoneBesideStrong'
                        }
                    }
                    @{
                        Id = 'IWM.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled accounts read'
                        Source = 'Identity_TierCount'
                        Span = 3
                        Title = 'No method that counts'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Users'
                            Format = 'whole'
                            View = 'Identity_TierCount'
                            Where = @(
                                @{
                                    Column = 'TierRank'
                                    Op = 'eq'
                                    Value = 4
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IWM.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled accounts read with exactly one method'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'One method that counts'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_User'
                            Where = @(
                                @{
                                    Column = 'Enabled'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'MethodsRead'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'MethodCount'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Department'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IWM.5'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled accounts whose strongest method is a phone.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_User'
                        Span = 6
                        Title = 'Phone is the strongest, by department'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_User'
                        Where = @(
                            @{
                                Column = 'FlagWeakPhone'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                    @{
                        Category = 'Department'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IWM.6'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Accounts with a strong method and a phone.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_PhoneBesideStrong'
                        Span = 6
                        Title = 'Phone beside a strong method, by department'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_PhoneBesideStrong'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Strongest method'
                            }
                            @{
                                Column = 'MethodCount'
                                Format = 'whole'
                                Header = 'Methods that count'
                            }
                            @{
                                Column = 'StrongMethods'
                                Format = 'whole'
                                Header = 'Strong methods'
                            }
                            @{
                                Column = 'FlagCount'
                                Format = 'whole'
                                Header = 'Findings'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'L'
                        Id = 'IWM.7'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphReportMailboxUsage'
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'MarkIdentityActionActiveUsers'
                        )
                        Note = 'One row per account. Open an account for its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Department'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_PhoneBesideStrong'
                        Span = 12
                        Title = 'Phone beside a strong method'
                        View = 'Identity_PhoneBesideStrong'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'MethodCount'
                                Format = 'whole'
                                Header = 'Methods that count'
                            }
                            @{
                                Column = 'Licences'
                                Format = 'whole'
                                Header = 'Licences'
                            }
                            @{
                                Column = 'FlagCount'
                                Format = 'whole'
                                Header = 'Findings'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'L'
                        Id = 'IWM.8'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphReportMailboxUsage'
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUserLicenses'
                            'FeedGraphUsers'
                        )
                        Note = 'One row per enabled account whose strongest method is a phone. Open an account for its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Department'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_User'
                        Span = 12
                        Title = 'Phone is the strongest method'
                        View = 'Identity_User'
                        Where = @(
                            @{
                                Column = 'FlagWeakPhone'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Privileged accounts'
            Question = 'Who holds a privileged role, and how strong is their method'
            Rows = @(
                , @(
                    @{
                        Id = 'IPA.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'privileged'
                    }
                )
                , @(
                    @{
                        Id = 'IPA.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Accounts that hold a directory role, directly or through a group that holds the role, with the strength of their strongest method. Privileged is the role definition''s own flag. Only active assignments are collected: eligible ones are not. A disabled account that still holds a role is listed and is never priority one.'
                    }
                )
                , @(
                    @{
                        Id = 'IPA.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled accounts that hold a privileged role'
                        Source = 'Identity_Privileged'
                        Span = 6
                        Title = 'Privileged accounts, enabled'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Privileged'
                            Where = @(
                                @{
                                    Column = 'IsPrivileged'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'Enabled'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IPA.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'StatePrivWeak'
                        )
                        Note = 'Enabled, privileged, not phishing-resistant or not read'
                        Source = @(
                            'Identity_Privileged'
                            'Mgg_RuleState'
                        )
                        Span = 6
                        StateFrom = 'privileged'
                        Title = 'Below the strongest tier'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Privileged'
                            Where = @(
                                @{
                                    Column = 'Priority1'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IPA.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Part of the privileged accounts'
                        Source = 'Identity_Privileged'
                        Span = 6
                        Title = 'Methods not read yet'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Privileged'
                            Where = @(
                                @{
                                    Column = 'IsPrivileged'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'Enabled'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'TierRank'
                                    Op = 'eq'
                                    Value = 5
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IPA.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'Kept on purpose or forgotten: the page does not say which'
                        Source = 'Identity_Privileged'
                        Span = 6
                        Title = 'Disabled, still hold a role'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Privileged'
                            Where = @(
                                @{
                                    Column = 'Enabled'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IPA.9'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled privileged accounts whose sign-in methods were not read: the rule on weak methods leaves them out'
                        Source = 'Identity_Counter'
                        Span = 6
                        Title = 'Privileged accounts no rule judges, methods not read'
                        Value = @{
                            Agg = 'max'
                            Column = 'PrivilegedNotRead'
                            Format = 'whole'
                            View = 'Identity_Counter'
                        }
                    }
                    @{
                        Id = 'IPA.9n'
                        Kind = 'Note'
                        Span = 6
                        Text = 'An account whose sign-in methods were not read is not a finding: nobody knows how strong its method is. It is counted here so that it is not mistaken for a safe account.'
                    }
                )
                , @(
                    @{
                        Category = 'Tier'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IPA.5'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled accounts that hold a privileged role.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_Privileged'
                        Span = 6
                        Title = 'Privileged accounts, by strongest method'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_Privileged'
                        Where = @(
                            @{
                                Column = 'IsPrivileged'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'Enabled'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                    @{
                        Category = 'PrivRoleCount'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IPA.6'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled accounts that hold a privileged role: one bar per number of such roles.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_Privileged'
                        Span = 6
                        Title = 'Privileged accounts, by number of privileged roles'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_Privileged'
                        Where = @(
                            @{
                                Column = 'IsPrivileged'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'Enabled'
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
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'RoleNames'
                                Header = 'Roles'
                            }
                            @{
                                Column = 'PrivRoleCount'
                                Format = 'whole'
                                Header = 'Privileged roles'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Strongest method'
                            }
                            @{
                                Column = 'MethodCount'
                                Format = 'whole'
                                Header = 'Methods that count'
                            }
                            @{
                                Column = 'FlagCount'
                                Format = 'whole'
                                Header = 'Findings'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IPA.7'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphReportMailboxUsage'
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'MarkIdentityActionActiveUsers'
                        )
                        Note = 'One row per account that holds a privileged role. The weakest method comes first; not read comes before none. Open an account for its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'TierRank'
                                Order = 'desc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Privileged'
                        Span = 12
                        Title = 'Enabled privileged accounts, weakest first'
                        View = 'Identity_Privileged'
                        Where = @(
                            @{
                                Column = 'IsPrivileged'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'Enabled'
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
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'RoleNames'
                                Header = 'Roles'
                            }
                            @{
                                Column = 'RoleCount'
                                Format = 'whole'
                                Header = 'Role count'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Strongest method'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'S'
                        Id = 'IPA.8'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'One row per disabled account. A disabled account is not a finding by itself.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Privileged'
                        Span = 12
                        Title = 'Disabled accounts that still hold a role'
                        View = 'Identity_Privileged'
                        Where = @(
                            @{
                                Column = 'Enabled'
                                Op = 'eq'
                                Value = 0
                            }
                        )
                    }
                )
            )
            Topic = 'privileged'
        }
        @{
            Filters = @()
            Name = 'Roles'
            Question = 'Who holds which directory role, directly or through a group'
            RailHint = 'Who holds which role'
            Rows = @(
                , @(
                    @{
                        Id = 'IRO.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Who holds which directory role. A holder is shown as the holder of the role, never as the one who gave it. Through a group means the account is a direct member of a group that holds the role; groups inside the group are not opened. Scoped means an administrative unit or an application, tenant means the whole directory. Only active assignments are collected.'
                    }
                )
                , @(
                    @{
                        Id = 'IRO.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'One per account and role, direct or through a group'
                        Source = 'Identity_Role'
                        Span = 3
                        Title = 'Role assignments'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Role'
                        }
                    }
                    @{
                        Id = 'IRO.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'Distinct accounts'
                        Source = 'Identity_Role'
                        Span = 3
                        Title = 'Accounts that hold a role'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'UserId'
                            View = 'Identity_Role'
                        }
                    }
                    @{
                        Id = 'IRO.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'Distinct roles that someone holds'
                        Source = 'Identity_Role'
                        Span = 3
                        Title = 'Roles in use'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'RoleName'
                            View = 'Identity_Role'
                        }
                    }
                    @{
                        Id = 'IRO.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'Part of the assignments'
                        Source = 'Identity_Role'
                        Span = 3
                        Title = 'Held through a group'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Role'
                            Where = @(
                                @{
                                    Column = 'Via'
                                    Op = 'eq'
                                    Value = 'Group'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IRO.5'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphUsers'
                        )
                        Note = 'Part of the assignments'
                        Source = 'Identity_Role'
                        Span = 3
                        Title = 'Held directly'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Role'
                            Where = @(
                                @{
                                    Column = 'Via'
                                    Op = 'eq'
                                    Value = 'Direct'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IRO.6'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'An administrative unit or an application'
                        Source = 'Identity_Role'
                        Span = 3
                        Title = 'Scoped to part of the directory'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Role'
                            Where = @(
                                @{
                                    Column = 'Scope'
                                    Op = 'eq'
                                    Value = 'Scoped'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IRO.7'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'The role definition''s own flag; an empty flag counts as privileged'
                        Source = 'Identity_Role'
                        Span = 3
                        Title = 'Assignments of privileged roles'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Role'
                            Where = @(
                                @{
                                    Column = 'IsPrivileged'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IRO.8'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'Accounts, not assignments'
                        Source = 'Identity_Privileged'
                        Span = 3
                        Title = 'Role holders on disabled accounts'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Privileged'
                            Where = @(
                                @{
                                    Column = 'Enabled'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'RoleName'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'IRO.9'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'One bar per role: accounts that hold it directly or through a group.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Assignments'
                            }
                        )
                        Source = 'Identity_Role'
                        Span = 8
                        Title = 'Role assignments, by role'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Assignments'
                            }
                        )
                        View = 'Identity_Role'
                    }
                    @{
                        Category = 'Scope'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'IRO.10'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'Tenant or scoped.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Assignments'
                            }
                        )
                        Source = 'Identity_Role'
                        Span = 4
                        Title = 'Role assignments, by scope'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Assignments'
                            }
                        )
                        View = 'Identity_Role'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'UserType'
                                Header = 'Type'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'RoleNames'
                                Header = 'Roles'
                            }
                            @{
                                Column = 'RoleCount'
                                Format = 'whole'
                                Header = 'Role count'
                            }
                            @{
                                Column = 'PrivRoleCount'
                                Format = 'whole'
                                Header = 'Privileged roles'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Strongest method'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IRO.11'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'One row per account that holds a role, with all its roles in one cell. Open an account for its file and one row per role.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'PrivRoleCount'
                                Order = 'desc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Privileged'
                        Span = 12
                        Title = 'Who holds which role'
                        View = 'Identity_Privileged'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'RoleName'
                                Header = 'Role'
                            }
                            @{
                                Column = 'ViaName'
                                Header = 'How it is held'
                            }
                            @{
                                Column = 'GroupName'
                                Header = 'Through group'
                            }
                            @{
                                Column = 'Scope'
                                Header = 'Scope'
                            }
                            @{
                                Column = 'IsPrivilegedLabel'
                                Header = 'Privileged'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IRO.12'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphDirectoryRoleAssignments'
                            'FeedGraphGroups'
                            'FeedGraphUsers'
                        )
                        Note = 'One row per role an account holds, directly or through a group; the group is named when the role came through one. A holder is shown as the holder of the role, never as the one who gave it. Open an account for its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RoleName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Role'
                        Span = 12
                        Title = 'One row per account and role'
                        View = 'Identity_Role'
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @()
            Name = 'Methods'
            Question = 'What is registered, by tier'
            Rows = @(
                , @(
                    @{
                        Id = 'IME.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'methods'
                    }
                )
                , @(
                    @{
                        Id = 'IME.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'What is registered on the accounts, by tier. Only the type and the date of a method are read: never a phone number, an address, a device name or the method itself. A password, a recovery address and a temporary access pass are listed and do not count as a sign-in factor. The tier of each kind is the engine''s table, which the customer may change.'
                    }
                )
                , @(
                    @{
                        Id = 'IME.0t'
                        Kind = 'Tile'
                        Note = 'Every method row of the accounts read, those that count and those that do not'
                        Source = @(
                            'Identity_Method'
                            'Identity_Status'
                        )
                        Span = 12
                        StateFrom = 'methods'
                        Title = 'Methods registered, all kinds'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Method'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IME.1'
                        Kind = 'Tile'
                        Note = 'A tier above none'
                        Source = 'Identity_Method'
                        Span = 3
                        Title = 'Registered methods that count'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Method'
                            Where = @(
                                @{
                                    Column = 'CountsAsMethod'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IME.2'
                        Kind = 'Tile'
                        Note = 'Distinct accounts'
                        Source = 'Identity_Method'
                        Span = 3
                        Title = 'Accounts with a method that counts'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'UserId'
                            View = 'Identity_Method'
                            Where = @(
                                @{
                                    Column = 'CountsAsMethod'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IME.3'
                        Kind = 'Tile'
                        Note = 'Distinct kinds that count'
                        Source = 'Identity_Method'
                        Span = 3
                        Title = 'Kinds of method in use'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'MethodKey'
                            View = 'Identity_Method'
                            Where = @(
                                @{
                                    Column = 'CountsAsMethod'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IME.4'
                        Kind = 'Tile'
                        Note = 'A password, a recovery address or a temporary access pass'
                        Source = 'Identity_Method'
                        Span = 3
                        Title = 'Entries that are no sign-in factor'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Method'
                            Where = @(
                                @{
                                    Column = 'CountsAsMethod'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IME.5'
                        Kind = 'Tile'
                        Note = 'Rows of the tier table: the defaults and the customer''s rows'
                        Source = 'Identity_MethodTier'
                        Span = 4
                        Title = 'Kinds the table rates'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_MethodTier'
                        }
                    }
                    @{
                        Id = 'IME.6'
                        Kind = 'Tile'
                        Note = 'Rows of the customer''s tier table'
                        Source = 'Identity_MethodTier'
                        Span = 4
                        Title = 'Kinds the customer rated'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_MethodTier'
                            Where = @(
                                @{
                                    Column = 'Source'
                                    Op = 'eq'
                                    Value = 'Setup'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IME.7'
                        Kind = 'Tile'
                        Note = 'Listed, and not a sign-in factor'
                        Source = 'Identity_MethodTier'
                        Span = 4
                        Title = 'Kinds rated none'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_MethodTier'
                            Where = @(
                                @{
                                    Column = 'Tier'
                                    Op = 'eq'
                                    Value = 'None'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Tier'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IME.8'
                        Kind = 'Chart'
                        Note = 'One bar per tier; none are the entries that are no factor.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Methods'
                            }
                        )
                        Source = 'Identity_Method'
                        Span = 4
                        Title = 'Registered methods, by tier'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Methods'
                            }
                        )
                        View = 'Identity_Method'
                    }
                    @{
                        Category = 'MethodCount'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IME.9'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'Enabled accounts whose methods were read.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_User'
                        Span = 4
                        Title = 'Accounts, by number of methods that count'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_User'
                        Where = @(
                            @{
                                Column = 'Enabled'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'MethodsRead'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                    @{
                        Category = 'Tier'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IME.10'
                        Kind = 'Chart'
                        Note = 'The engine''s table of tiers, by kind.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Kinds'
                            }
                        )
                        Source = 'Identity_MethodTier'
                        Span = 4
                        Title = 'Kinds rated, by tier'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Kinds'
                            }
                        )
                        View = 'Identity_MethodTier'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Strongest method'
                            }
                            @{
                                Column = 'StrongMethods'
                                Format = 'whole'
                                Header = 'Strong methods'
                            }
                            @{
                                Column = 'HasPhoneLabel'
                                Header = 'Has a phone'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'L'
                        Id = 'IME.11'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'One row per enabled account read. Has a phone: one is yes, zero is no. Open an account for its file. A count, not a finding: whether one method is too few is the customer''s ruling.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Department'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_User'
                        Span = 12
                        Title = 'Accounts with exactly one method that counts'
                        View = 'Identity_User'
                        Where = @(
                            @{
                                Column = 'Enabled'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'MethodsRead'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'MethodCount'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                )
                , @(
                    @{
                        Category = 'MethodName'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IME.12'
                        Kind = 'Chart'
                        Note = 'One bar per kind that counts as a sign-in factor, in plain words; an account with two methods of one kind counts once.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_Method'
                        Span = 12
                        Title = 'Accounts, by kind of method'
                        Values = @(
                            @{
                                Agg = 'distinct'
                                Column = 'UserId'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_Method'
                        Where = @(
                            @{
                                Column = 'CountsAsMethod'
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
                                Column = 'MethodName'
                                Header = 'Kind of method'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Tier'
                            }
                            @{
                                Column = 'TierRank'
                                Format = 'whole'
                                Header = 'Tier rank'
                            }
                            @{
                                Column = 'Source'
                                Header = 'Where it is set'
                            }
                        )
                        Height = 'M'
                        Id = 'IME.13'
                        Kind = 'Table'
                        Note = 'One row per kind of method in the tier table: the engine''s default, or a row of the customer''s setup table. The strongest tier is rank one.'
                        Sort = @(
                            @{
                                Column = 'TierRank'
                                Order = 'asc'
                            }
                            @{
                                Column = 'MethodName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_MethodTier'
                        Span = 12
                        Title = 'How each kind is rated'
                        View = 'Identity_MethodTier'
                    }
                )
            )
            Topic = 'methods'
        }
        @{
            Filters = @(
                'SourceDomain'
            )
            ListsFindings = $true
            Name = 'Guests'
            Question = 'Where guests come from, and which are pending, disabled, from an unapproved domain or show no recent use'
            Rows = @(
                , @(
                    @{
                        Id = 'IGU.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'guests'
                    }
                )
                , @(
                    @{
                        Id = 'IGU.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Guests are not bad by themselves: many work in a Teams team or a shared file. Acceptance of an invitation is one fact, use of the services another. The usage reports list some guests and not others: a guest no report lists is Not known, not unused. Nothing here reads a sign-in. Signals, not proof: ask the person who invited the guest.'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IGU.1'
                        Kind = 'Tile'
                        Note = 'Every guest account in view'
                        Source = 'Identity_Guest'
                        Span = 6
                        StateFrom = 'guests'
                        Title = 'Guests'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Guest'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IGU.2'
                        Kind = 'Tile'
                        Note = 'Part of the guests'
                        Source = 'Identity_Guest'
                        Span = 6
                        Title = 'Invitation not accepted'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Guest'
                            Where = @(
                                @{
                                    Column = 'InvitationState'
                                    Op = 'eq'
                                    Value = 'PendingAcceptance'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IGU.3'
                        Kind = 'Tile'
                        Note = 'Part of the guests'
                        Source = 'Identity_Guest'
                        Span = 6
                        Title = 'Invitation accepted'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Guest'
                            Where = @(
                                @{
                                    Column = 'InvitationState'
                                    Op = 'eq'
                                    Value = 'Accepted'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IGU.4'
                        Kind = 'Tile'
                        Note = 'Disabled but still in the directory: kept on purpose or forgotten'
                        Source = 'Identity_Guest'
                        Span = 6
                        Title = 'Disabled guests'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Guest'
                            Where = @(
                                @{
                                    Column = 'Enabled'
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
                            'Identity_ObjectEntity'
                        )
                        Id = 'IGU.5'
                        Kind = 'Tile'
                        Needs = @(
                            'ApprovedList'
                        )
                        Note = 'Needs the approved list of the customer'
                        Source = @(
                            'Identity_Guest'
                            'Identity_Counter'
                        )
                        Span = 3
                        Title = 'Not from an approved domain'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Guest'
                            Where = @(
                                @{
                                    Column = 'DomainApproved'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IGU.6'
                        Kind = 'Tile'
                        Note = 'Distinct domains the guests come from'
                        Source = 'Identity_Guest'
                        Span = 3
                        Title = 'Source domains'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'SourceDomain'
                            View = 'Identity_Guest'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Id = 'IGU.7'
                        Kind = 'Tile'
                        Note = 'At least one rule that is on'
                        Source = 'Identity_Guest'
                        Span = 3
                        Title = 'Guests with a finding'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Guest'
                            Where = @(
                                @{
                                    Column = 'FlagCount'
                                    Op = 'gt'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Id = 'IGU.8'
                        Kind = 'Tile'
                        Note = 'Rules that are on, counted per guest and rule'
                        Source = 'Identity_Guest'
                        Span = 3
                        Title = 'Open findings about guests'
                        Value = @{
                            Agg = 'sum'
                            Column = 'FlagCount'
                            Format = 'whole'
                            View = 'Identity_Guest'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IGU.9'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphReportActiveUsers'
                            'FeedGraphUsers'
                            'UsageReports'
                        )
                        Note = 'Use recorded within the engine''s window of the usage report date'
                        Source = @(
                            'Identity_Guest'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Guests with use recorded'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Guest'
                            Where = @(
                                @{
                                    Column = 'ActivityState'
                                    Op = 'eq'
                                    Value = 'Used'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IGU.10'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphReportActiveUsers'
                            'FeedGraphUsers'
                            'UsageReports'
                        )
                        Note = 'The newest recorded use is older than the engine''s window'
                        Source = @(
                            'Identity_Guest'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Guests with no recent use'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Guest'
                            Where = @(
                                @{
                                    Column = 'ActivityState'
                                    Op = 'eq'
                                    Value = 'No recent use'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IGU.11'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphReportActiveUsers'
                            'FeedGraphUsers'
                            'UsageReports'
                        )
                        Note = 'A report lists the guest and shows no use'
                        Source = @(
                            'Identity_Guest'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Guests with no use recorded'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Guest'
                            Where = @(
                                @{
                                    Column = 'ActivityState'
                                    Op = 'eq'
                                    Value = 'No use recorded'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Id = 'IGU.12'
                        Kind = 'Tile'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'No report lists the guest, or none is collected: not the same as unused'
                        Source = @(
                            'Identity_Guest'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Guests whose use is not known'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Guest'
                            Where = @(
                                @{
                                    Column = 'ActivityState'
                                    Op = 'eq'
                                    Value = 'Not known'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Category = 'ActivityState'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IGU.13'
                        Kind = 'Chart'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'The engine''s state from the usage reports, at their refresh date.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Guests'
                            }
                        )
                        Source = @(
                            'Identity_Guest'
                            'Identity_ActivityStatus'
                        )
                        Span = 6
                        Title = 'Guests, by state of use'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Guests'
                            }
                        )
                        View = 'Identity_Guest'
                    }
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Category = 'SourceDomain'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IGU.14'
                        Kind = 'Chart'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'One bar per domain the guests come from; the parts are the state of use.'
                        Series = 'ActivityState'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Guests'
                            }
                        )
                        Source = @(
                            'Identity_Guest'
                            'Identity_ActivityStatus'
                        )
                        Span = 6
                        Title = 'Guests, by source domain and state of use'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Guests'
                            }
                        )
                        View = 'Identity_Guest'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Guest'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'SourceDomain'
                                Header = 'Source domain'
                            }
                            @{
                                Column = 'InvitationStateName'
                                Header = 'Invitation'
                            }
                            @{
                                Column = 'InvitationChanged'
                                Format = 'date'
                                Header = 'Invitation changed'
                            }
                            @{
                                Column = 'CreatedDateTime'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'AgeDays'
                                Format = 'whole'
                                Header = 'Age, days'
                            }
                            @{
                                Column = 'DomainApprovedLabel'
                                Header = 'Domain approved'
                            }
                            @{
                                Column = 'ActivityState'
                                Header = 'Use of the services'
                            }
                            @{
                                Column = 'ActivityAsOfUtc'
                                Format = 'date'
                                Header = 'Report as of'
                            }
                            @{
                                Column = 'FlagCount'
                                Format = 'whole'
                                Header = 'Findings'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IGU.15'
                        Kind = 'Table'
                        Note = 'One row per guest. Domain approved: one is yes, zero is no, empty is not known (no approved list). Age counts to the data date. Open a guest for the file.'
                        Sort = @(
                            @{
                                Column = 'FlagCount'
                                Order = 'desc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Guest'
                        Span = 12
                        Title = 'Guests'
                        View = 'Identity_Guest'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Guest'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'SourceDomain'
                                Header = 'Source domain'
                            }
                            @{
                                Column = 'InvitationStateName'
                                Header = 'Invitation'
                            }
                            @{
                                Column = 'InvitationChanged'
                                Format = 'date'
                                Header = 'Invitation changed'
                            }
                            @{
                                Column = 'CreatedDateTime'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'AgeDays'
                                Format = 'whole'
                                Header = 'Age, days'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'M'
                        Id = 'IGU.16'
                        Kind = 'Table'
                        Note = 'One row per guest whose invitation is still open. Age counts to the data date, never to today. Ask the inviter whether the guest is still wanted.'
                        Sort = @(
                            @{
                                Column = 'AgeDays'
                                Order = 'desc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Guest'
                        Span = 12
                        Title = 'Invitations not accepted'
                        View = 'Identity_Guest'
                        Where = @(
                            @{
                                Column = 'InvitationState'
                                Op = 'eq'
                                Value = 'PendingAcceptance'
                            }
                        )
                    }
                )
            )
            Topic = 'guests'
        }
        @{
            Filters = @()
            Name = 'Guest domains'
            Question = 'Which domains the guests come from'
            RailHint = 'Guests by source domain'
            Rows = @(
                , @(
                    @{
                        Id = 'IGD.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'guest-domains'
                    }
                )
                , @(
                    @{
                        Id = 'IGD.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Guests by the domain they come from. A domain is approved when it is in the customer''s setup table of approved domains. Without that table no domain is approved or unapproved. Guests are not bad by themselves.'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IGD.1'
                        Kind = 'Tile'
                        Note = 'One row per domain'
                        Source = 'Identity_GuestDomain'
                        Span = 3
                        Title = 'Source domains'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_GuestDomain'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IGD.2'
                        Kind = 'Tile'
                        Needs = @(
                            'ApprovedList'
                        )
                        Note = 'In the customer''s approved list'
                        Source = @(
                            'Identity_GuestDomain'
                            'Identity_Counter'
                        )
                        Span = 3
                        Title = 'Approved domains'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_GuestDomain'
                            Where = @(
                                @{
                                    Column = 'Approved'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IGD.3'
                        Kind = 'Tile'
                        Needs = @(
                            'ApprovedList'
                        )
                        Note = 'Not in the approved list'
                        Source = @(
                            'Identity_GuestDomain'
                            'Identity_Counter'
                        )
                        Span = 3
                        Title = 'Domains not approved'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_GuestDomain'
                            Where = @(
                                @{
                                    Column = 'Approved'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IGD.4'
                        Kind = 'Tile'
                        Note = 'Every guest'
                        Source = 'Identity_GuestDomain'
                        Span = 3
                        Title = 'Guests from those domains'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Guests'
                            Format = 'whole'
                            View = 'Identity_GuestDomain'
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Category = 'SourceDomain'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IGD.5'
                        Kind = 'Chart'
                        Note = 'One bar per domain.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Guests'
                            }
                        )
                        Source = 'Identity_GuestDomain'
                        Span = 4
                        Title = 'Guests, by source domain'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Guests'
                                Format = 'whole'
                                Label = 'Guests'
                            }
                        )
                        View = 'Identity_GuestDomain'
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Category = 'SourceDomain'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IGD.6'
                        Kind = 'Chart'
                        Note = 'Guests whose invitation is still open.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Not accepted'
                            }
                        )
                        Source = 'Identity_GuestDomain'
                        Span = 4
                        Title = 'Invitations not accepted, by source domain'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Pending'
                                Format = 'whole'
                                Label = 'Not accepted'
                            }
                        )
                        View = 'Identity_GuestDomain'
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Category = 'SourceDomain'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IGD.7'
                        Kind = 'Chart'
                        Note = 'Disabled but still in the directory: kept on purpose or forgotten.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Disabled'
                            }
                        )
                        Source = 'Identity_GuestDomain'
                        Span = 4
                        Title = 'Disabled guests, by source domain'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Disabled'
                                Format = 'whole'
                                Label = 'Disabled'
                            }
                        )
                        View = 'Identity_GuestDomain'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Columns = @(
                            @{
                                Column = 'SourceDomain'
                                Header = 'Source domain'
                            }
                            @{
                                Column = 'Guests'
                                Format = 'whole'
                                Header = 'Guests'
                            }
                            @{
                                Column = 'Used'
                                Format = 'whole'
                                Header = 'Used'
                            }
                            @{
                                Column = 'NoRecentUse'
                                Format = 'whole'
                                Header = 'No recent use'
                            }
                            @{
                                Column = 'NoUseRecorded'
                                Format = 'whole'
                                Header = 'No use recorded'
                            }
                            @{
                                Column = 'NotKnown'
                                Format = 'whole'
                                Header = 'Not known'
                            }
                            @{
                                Column = 'Pending'
                                Format = 'whole'
                                Header = 'Invitation not accepted'
                            }
                            @{
                                Column = 'Disabled'
                                Format = 'whole'
                                Header = 'Disabled'
                            }
                            @{
                                Column = 'ApprovedLabel'
                                Header = 'Approved'
                            }
                            @{
                                Column = 'Findings'
                                Format = 'whole'
                                Header = 'Findings'
                            }
                        )
                        Height = 'M'
                        Id = 'IGD.8'
                        Kind = 'Table'
                        Note = 'One row per domain. Approved: yes or no. Use is the usage reports'' word at their refresh date; Not known is not unused.'
                        Sort = @(
                            @{
                                Column = 'Guests'
                                Order = 'desc'
                            }
                            @{
                                Column = 'SourceDomain'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_GuestDomain'
                        Span = 12
                        Title = 'Guests by source domain'
                        View = 'Identity_GuestDomain'
                    }
                )
            )
            Topic = 'guest-domains'
        }
        @{
            Filters = @(
                'UserType'
            )
            Name = 'Use by workload'
            Question = 'Which accounts have use of the services recorded, in which workload, and which have none'
            Rows = @(
                , @(
                    @{
                        Id = 'IUW.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'use'
                    }
                )
                , @(
                    @{
                        Id = 'IUW.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Measured against the refresh date of the usage reports, which lags behind the load by days; never against today. A signal, not proof. This is not a sign-in: it is a date per service in the usage reports. Not known means no report lists the account, which is not the same as no use. Shared, room and equipment mailboxes and service accounts are not applicable and are never called unused.'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IUW.1'
                        Kind = 'Tile'
                        Note = 'One row per directory account in view'
                        Source = 'Identity_Activity'
                        Span = 3
                        Title = 'Accounts'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Activity'
                        }
                    }
                    @{
                        Id = 'IUW.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphReportActiveUsers'
                            'FeedGraphUsers'
                            'UsageReports'
                            'FeedGraphReportMailboxUsage'
                            'FeedExoMailboxes'
                        )
                        Note = 'Use recorded within the engine''s window'
                        Source = @(
                            'Identity_Activity'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Used'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Activity'
                            Where = @(
                                @{
                                    Column = 'ActivityState'
                                    Op = 'eq'
                                    Value = 'Used'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IUW.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphReportActiveUsers'
                            'FeedGraphUsers'
                            'UsageReports'
                            'FeedGraphReportMailboxUsage'
                            'FeedExoMailboxes'
                        )
                        Note = 'The newest recorded use is older than the engine''s window'
                        Source = @(
                            'Identity_Activity'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'No recent use'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Activity'
                            Where = @(
                                @{
                                    Column = 'ActivityState'
                                    Op = 'eq'
                                    Value = 'No recent use'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IUW.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphReportActiveUsers'
                            'FeedGraphUsers'
                            'UsageReports'
                            'FeedGraphReportMailboxUsage'
                        )
                        Note = 'A report lists the account and shows no use'
                        Source = @(
                            'Identity_Activity'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'No use recorded'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Activity'
                            Where = @(
                                @{
                                    Column = 'ActivityState'
                                    Op = 'eq'
                                    Value = 'No use recorded'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IUW.5'
                        Kind = 'Tile'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'No report lists the account, or the reports are not collected'
                        Source = @(
                            'Identity_Activity'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Not known'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Activity'
                            Where = @(
                                @{
                                    Column = 'ActivityState'
                                    Op = 'eq'
                                    Value = 'Not known'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IUW.6'
                        Kind = 'Tile'
                        Needs = @(
                            'UsageReports'
                            'FeedExoMailboxes'
                            'FeedGraphUsers'
                        )
                        Note = 'Use is not expected: shared, room, equipment or service account'
                        Source = @(
                            'Identity_Activity'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Not applicable'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Activity'
                            Where = @(
                                @{
                                    Column = 'ActivityState'
                                    Op = 'eq'
                                    Value = 'Not applicable'
                                }
                            )
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IUW.7'
                        Kind = 'Tile'
                        Note = 'The refresh date every age on this page counts to'
                        Source = 'Identity_ActivityStatus'
                        Span = 3
                        Title = 'Usage reports as of'
                        Value = @{
                            Agg = 'value'
                            Column = 'ReportsAsOfUtc'
                            Format = 'date'
                            View = 'Identity_ActivityStatus'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IUW.8'
                        Kind = 'Tile'
                        Note = 'Between the refresh date and the end of the load'
                        Source = 'Identity_ActivityStatus'
                        Span = 3
                        Title = 'Reports behind the load, days'
                        Value = @{
                            Agg = 'value'
                            Column = 'ReportsLagDays'
                            Format = 'whole'
                            View = 'Identity_ActivityStatus'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IUW.9'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphReportActiveUsers'
                            'FeedGraphUsers'
                            'UsageReports'
                            'FeedGraphReportMailboxUsage'
                        )
                        Note = 'Accounts with a date, any date'
                        Source = @(
                            'Identity_Activity'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Exchange use recorded'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Activity'
                            Where = @(
                                @{
                                    Column = 'ExchangeLastActivity'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IUW.10'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphReportActiveUsers'
                            'FeedGraphUsers'
                            'UsageReports'
                        )
                        Note = 'Accounts with a date, any date'
                        Source = @(
                            'Identity_Activity'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Teams use recorded'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Activity'
                            Where = @(
                                @{
                                    Column = 'TeamsLastActivity'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IUW.11'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphReportActiveUsers'
                            'FeedGraphUsers'
                            'UsageReports'
                        )
                        Note = 'Accounts with a date, any date'
                        Source = @(
                            'Identity_Activity'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'OneDrive use recorded'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Activity'
                            Where = @(
                                @{
                                    Column = 'OneDriveLastActivity'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IUW.12'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphReportActiveUsers'
                            'FeedGraphUsers'
                            'UsageReports'
                        )
                        Note = 'Accounts with a date, any date'
                        Source = @(
                            'Identity_Activity'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'SharePoint use recorded'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Activity'
                            Where = @(
                                @{
                                    Column = 'SharePointLastActivity'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Id = 'IUW.13'
                        Kind = 'Tile'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'Not known, not applicable and no use recorded are never in it'
                        Source = @(
                            'Identity_NoUse'
                            'Identity_ActivityStatus'
                        )
                        Span = 4
                        Title = 'Enabled members with no recent use'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_NoUse'
                        }
                    }
                    @{
                        Id = 'IUW.14'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphLicenses'
                            'FeedGraphReportActiveUsers'
                            'FeedGraphReportMailboxUsage'
                            'FeedGraphUserLicenses'
                            'FeedGraphUsers'
                            'UsageReports'
                        )
                        Note = 'Check first: signals, not proof'
                        Source = @(
                            'Identity_NoUse'
                            'Identity_ActivityStatus'
                        )
                        Span = 4
                        StateFrom = 'use'
                        Title = 'Of them, holding a paid licence'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_NoUse'
                            Where = @(
                                @{
                                    Column = 'HoldsPaid'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IUW.15'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphLicenses'
                            'FeedGraphReportMailboxUsage'
                            'FeedGraphUserLicenses'
                            'FeedGraphUsers'
                            'UsageReports'
                        )
                        Note = 'Part of the enabled members with no recent use'
                        Source = @(
                            'Identity_NoUse'
                            'Identity_ActivityStatus'
                        )
                        Span = 4
                        Title = 'Of them, holding no paid licence'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_NoUse'
                            Where = @(
                                @{
                                    Column = 'HoldsPaid'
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
                            'Identity_Activity'
                        )
                        Id = 'IUW.15a'
                        Kind = 'Tile'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'Enabled members only; guests and disabled accounts are not in it'
                        Source = @(
                            'Identity_Counter'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Enabled members, use recorded'
                        Value = @{
                            Agg = 'max'
                            Column = 'MembersUsed'
                            View = 'Identity_Counter'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Id = 'IUW.15b'
                        Kind = 'Tile'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'Enabled members a report lists with no use'
                        Source = @(
                            'Identity_Counter'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Enabled members, no use recorded'
                        Value = @{
                            Agg = 'max'
                            Column = 'MembersNoUseRecorded'
                            View = 'Identity_Counter'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Id = 'IUW.15c'
                        Kind = 'Tile'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'Counted apart; not known is not unused'
                        Source = @(
                            'Identity_Counter'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Enabled members, use not known'
                        Value = @{
                            Agg = 'max'
                            Column = 'MembersNotKnown'
                            View = 'Identity_Counter'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Id = 'IUW.15d'
                        Kind = 'Tile'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'Shared, room, equipment or service accounts'
                        Source = @(
                            'Identity_Counter'
                            'Identity_ActivityStatus'
                        )
                        Span = 3
                        Title = 'Enabled members, use not applicable'
                        Value = @{
                            Agg = 'max'
                            Column = 'MembersNotApplicable'
                            View = 'Identity_Counter'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'ActivityState'
                        Form = 'stacked'
                        Height = 'M'
                        Id = 'IUW.16'
                        Kind = 'Chart'
                        Needs = @(
                            'UsageReports'
                        )
                        Note = 'The segments are the workload of the newest recorded use; an account with no use has none.'
                        Series = 'LastActivityService'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = @(
                            'Identity_Activity'
                            'Identity_ActivityStatus'
                        )
                        Span = 12
                        Title = 'Accounts by state, and the workload of the newest use'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_Activity'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Columns = @(
                            @{
                                Column = 'Service'
                                Header = 'Workload'
                            }
                            @{
                                Column = 'AsOfUtc'
                                Format = 'date'
                                Header = 'Report as of'
                            }
                            @{
                                Column = 'Members'
                                Format = 'whole'
                                Header = 'Enabled members'
                            }
                            @{
                                Column = 'Used'
                                Format = 'whole'
                                Header = 'Used'
                            }
                            @{
                                Column = 'NoRecentUse'
                                Format = 'whole'
                                Header = 'No recent use'
                            }
                            @{
                                Column = 'NoUseRecorded'
                                Format = 'whole'
                                Header = 'No use recorded'
                            }
                            @{
                                Column = 'NotKnown'
                                Format = 'whole'
                                Header = 'Not known'
                            }
                            @{
                                Bar = @{
                                    Of = 'largest'
                                    Parts = @(
                                        @{
                                            Column = 'Used'
                                            Role = 'good'
                                        }
                                        @{
                                            Column = 'NoRecentUse'
                                            Role = 'warn'
                                        }
                                        @{
                                            Column = 'NoUseRecorded'
                                            Role = 'neutral'
                                        }
                                        @{
                                            Column = 'NotKnown'
                                            Role = 'neutral'
                                        }
                                    )
                                }
                                Header = 'Enabled members by state of use'
                            }
                        )
                        Height = 'S'
                        Id = 'IUW.18'
                        Kind = 'Table'
                        Note = 'One row per workload, each against the refresh date of the report that supplies it. Enabled members only: the account type filter does not apply to this table.'
                        Sort = @(
                            @{
                                Column = 'Sort'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_UseByService'
                        Span = 12
                        Title = 'Use, per workload'
                        View = 'Identity_UseByService'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'ActivityState'
                                Header = 'State'
                            }
                            @{
                                Column = 'ActivityReason'
                                Header = 'Reason'
                            }
                            @{
                                Column = 'ExchangeLastActivity'
                                Header = 'Exchange'
                            }
                            @{
                                Column = 'TeamsLastActivity'
                                Header = 'Teams'
                            }
                            @{
                                Column = 'OneDriveLastActivity'
                                Header = 'OneDrive'
                            }
                            @{
                                Column = 'SharePointLastActivity'
                                Header = 'SharePoint'
                            }
                            @{
                                Column = 'LastActivityUtc'
                                Header = 'Newest use'
                            }
                            @{
                                Column = 'LastActivityService'
                                Header = 'Workload'
                            }
                            @{
                                Column = 'DaysSinceActivity'
                                Format = 'whole'
                                Header = 'Days before the report date'
                            }
                        )
                        Drill = @{
                            Key = 'DirectoryId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IUW.19'
                        Kind = 'Table'
                        Note = 'One row per account. Dates are the newest use each workload reported; days count to the refresh date of the usage report. An empty date is not known, not no use. Open an account for its file.'
                        Sort = @(
                            @{
                                Column = 'ActivityState'
                                Order = 'asc'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Activity'
                        Span = 12
                        Title = 'Recorded use per account and workload'
                        View = 'Identity_Activity'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'PaidLicences'
                                Format = 'whole'
                                Header = 'Paid licences'
                            }
                            @{
                                Column = 'LastActivityUtc'
                                Header = 'Newest use'
                            }
                            @{
                                Column = 'LastActivityService'
                                Header = 'Workload'
                            }
                            @{
                                Column = 'DaysSinceActivity'
                                Format = 'whole'
                                Header = 'Days before the report date'
                            }
                            @{
                                Column = 'ActivityAsOfUtc'
                                Format = 'date'
                                Header = 'Report as of'
                            }
                            @{
                                Column = 'FlagCount'
                                Format = 'whole'
                                Header = 'Findings'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'L'
                        Id = 'IUW.20'
                        Kind = 'Table'
                        Note = 'A signal, not proof: the usage reports show use of Exchange, Teams, SharePoint and OneDrive only. Ask the person or the manager before anything is taken away. Open an account for its file.'
                        Sort = @(
                            @{
                                Column = 'PaidLicences'
                                Order = 'desc'
                            }
                            @{
                                Column = 'DaysSinceActivity'
                                Order = 'desc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_NoUse'
                        Span = 12
                        Title = 'Enabled members with no recent use'
                        View = 'Identity_NoUse'
                    }
                )
            )
            Topic = 'use'
        }
        @{
            Filters = @()
            Name = 'Changes'
            Question = 'What changed between the two newest stored loads'
            Rows = @(
                , @(
                    @{
                        Id = 'ICH.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'changes'
                    }
                )
                , @(
                    @{
                        Id = 'ICH.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'A change is a fact to read, not a fault. History reaches only as far back as the stored loads. Each source is compared between its two newest complete loads. With only one stored load there is nothing to compare, and the page shows no changes: that is not the same as nothing changed.'
                    }
                )
                , @(
                    @{
                        Id = 'ICH.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'TierCompared'
                            'Compared'
                        )
                        Note = 'Between the two newest reads of the methods'
                        Source = @(
                            'Identity_TierChange'
                            'Identity_TierPair'
                            'Identity_Status'
                        )
                        Span = 3
                        Title = 'Moved up a tier'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_TierChange'
                            Where = @(
                                @{
                                    Column = 'Move'
                                    Op = 'eq'
                                    Value = 'Upgrade'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'ICH.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'TierCompared'
                            'Compared'
                        )
                        Note = 'Between the two newest reads of the methods'
                        Source = @(
                            'Identity_TierChange'
                            'Identity_TierPair'
                            'Identity_Status'
                        )
                        Span = 3
                        Title = 'Moved down a tier'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_TierChange'
                            Where = @(
                                @{
                                    Column = 'Move'
                                    Op = 'eq'
                                    Value = 'Downgrade'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'ICH.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'TierCompared'
                            'Compared'
                        )
                        Note = 'Part of those that moved down'
                        Source = @(
                            'Identity_TierChange'
                            'Identity_TierPair'
                            'Identity_Status'
                        )
                        Span = 3
                        Title = 'Left with no method'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_TierChange'
                            Where = @(
                                @{
                                    Column = 'Move'
                                    Op = 'eq'
                                    Value = 'Downgrade'
                                }
                                @{
                                    Column = 'ToRank'
                                    Op = 'eq'
                                    Value = 4
                                }
                            )
                        }
                    }
                    @{
                        Id = 'ICH.4'
                        Kind = 'Tile'
                        Needs = @(
                            'TierCompared'
                            'Compared'
                        )
                        Note = 'The accounts that can be compared'
                        Source = @(
                            'Identity_TierMatrix'
                            'Identity_TierPair'
                            'Identity_Status'
                        )
                        Span = 3
                        Title = 'Accounts read both times'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Users'
                            Format = 'whole'
                            View = 'Identity_TierMatrix'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'ICH.5'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'Compared'
                        )
                        Note = 'In the newest load of the users, not in the one before'
                        Source = @(
                            'Identity_UserChange'
                            'Identity_Status'
                        )
                        Span = 3
                        Title = 'Accounts added'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_UserChange'
                            Where = @(
                                @{
                                    Column = 'Change'
                                    Op = 'eq'
                                    Value = 'Added'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'ICH.6'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'Compared'
                        )
                        Note = 'In the load before, not in the newest'
                        Source = @(
                            'Identity_UserChange'
                            'Identity_Status'
                        )
                        Span = 3
                        Title = 'Accounts removed'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_UserChange'
                            Where = @(
                                @{
                                    Column = 'Change'
                                    Op = 'eq'
                                    Value = 'Removed'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'ICH.7'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'Compared'
                        )
                        Note = 'Part of the accounts added'
                        Source = @(
                            'Identity_UserChange'
                            'Identity_Status'
                        )
                        Span = 3
                        Title = 'Guests added'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_UserChange'
                            Where = @(
                                @{
                                    Column = 'Change'
                                    Op = 'eq'
                                    Value = 'Added'
                                }
                                @{
                                    Column = 'UserType'
                                    Op = 'eq'
                                    Value = 'Guest'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'ICH.8'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'Compared'
                        )
                        Note = 'Part of the accounts removed'
                        Source = @(
                            'Identity_UserChange'
                            'Identity_Status'
                        )
                        Span = 3
                        Title = 'Guests removed'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_UserChange'
                            Where = @(
                                @{
                                    Column = 'Change'
                                    Op = 'eq'
                                    Value = 'Removed'
                                }
                                @{
                                    Column = 'UserType'
                                    Op = 'eq'
                                    Value = 'Guest'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'ToTier'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'ICH.9'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                            'TierCompared'
                            'Compared'
                        )
                        Note = 'Accounts that moved, by the tier they are in now; the parts are up and down.'
                        Series = 'Move'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = @(
                            'Identity_TierChange'
                            'Identity_TierPair'
                        )
                        Span = 4
                        Title = 'Moves between tiers'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_TierChange'
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Category = 'LoadedUtc'
                        Form = 'line'
                        Height = 'M'
                        Id = 'ICH.10'
                        Kind = 'Chart'
                        Note = 'One point per stored load of the users; guests and enabled members are the other lines.'
                        Series = 'Metric'
                        Source = 'Identity_CounterHistory'
                        Span = 4
                        Title = 'Accounts per stored load'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Value'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_CounterHistory'
                        Where = @(
                            @{
                                Column = 'Subject'
                                Op = 'eq'
                                Value = 'Users'
                            }
                        )
                    }
                    @{
                        Category = 'LoadedUtc'
                        Form = 'line'
                        Height = 'M'
                        Id = 'ICH.11'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'One point per read of the methods. A read reaches a part of the accounts, so these are the accounts that read reached, not the tenant.'
                        Series = 'Metric'
                        ShowSentence = $true
                        Source = 'Identity_CounterHistory'
                        Span = 4
                        Title = 'Accounts read, by tier per stored load'
                        Values = @(
                            @{
                                Agg = 'sum'
                                Column = 'Value'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_CounterHistory'
                        Where = @(
                            @{
                                Column = 'Subject'
                                Op = 'eq'
                                Value = 'Strength'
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
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'FromTier'
                                Header = 'Tier before'
                            }
                            @{
                                Column = 'ToTier'
                                Header = 'Tier now'
                            }
                            @{
                                Column = 'Move'
                                Header = 'Move'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'ICH.12'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'What changed on the object between two stored loads, not who changed it.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'LoadedUtc'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Move'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_TierChange'
                        Span = 12
                        Title = 'What changed: strongest method'
                        View = 'Identity_TierChange'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'FromTier'
                                Header = 'Tier before'
                            }
                            @{
                                Column = 'ToTier'
                                Header = 'Tier now'
                            }
                            @{
                                Column = 'Users'
                                Format = 'whole'
                                Header = 'Accounts'
                            }
                        )
                        Height = 'M'
                        Id = 'ICH.13'
                        Kind = 'Table'
                        Note = 'Accounts read in both loads. The rows where both tiers are equal are the accounts that stayed.'
                        Sort = @(
                            @{
                                Column = 'FromRank'
                                Order = 'asc'
                            }
                            @{
                                Column = 'ToRank'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_TierMatrix'
                        Span = 12
                        Title = 'The moves, by tier before and after'
                        View = 'Identity_TierMatrix'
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
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'UserType'
                                Header = 'Type'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'CreatedDate'
                                Format = 'date'
                                Header = 'Created'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'M'
                        Id = 'ICH.14'
                        Kind = 'Table'
                        Note = 'What changed on the object between two stored loads, not who changed it.'
                        Sort = @(
                            @{
                                Column = 'LoadedUtc'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Change'
                                Order = 'asc'
                            }
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_UserChange'
                        Span = 12
                        Title = 'What changed: accounts added and removed'
                        View = 'Identity_UserChange'
                    }
                )
            )
            Topic = 'changes'
        }
        @{
            Filters = @(
                'EntityGroup'
                'Entity'
            )
            Name = 'Entities'
            Question = 'Which entity each account belongs to, and how that is known'
            RailHint = 'The entity of each account'
            Rows = @(
                , @(
                    @{
                        Id = 'IEN.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Which entity (organisational unit) each account belongs to, and how that is known. A customer convention is setup: an account whose attribute value the map does not know, or that has no value, is something to fix in the map or in the directory, not a fault of the account.'
                    }
                )
                , @(
                    @{
                        Id = 'IEN.1'
                        Kind = 'Tile'
                        Note = 'One row per directory account'
                        Source = 'Identity_ObjectEntity'
                        Span = 3
                        Title = 'Accounts'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_ObjectEntity'
                        }
                    }
                    @{
                        Id = 'IEN.2'
                        Kind = 'Tile'
                        Note = 'An exception row names the entity'
                        Source = 'Identity_ObjectEntity'
                        Span = 3
                        Title = 'Set explicitly'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_ObjectEntity'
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
                        Id = 'IEN.3'
                        Kind = 'Tile'
                        Note = 'The attribute or the mail domain is in the map'
                        Source = 'Identity_ObjectEntity'
                        Span = 3
                        Title = 'From the account'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_ObjectEntity'
                            Where = @(
                                @{
                                    Column = 'Confidence'
                                    Op = 'eq'
                                    Value = '2 Own attribute'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'IEN.4'
                        Kind = 'Tile'
                        Note = 'A value exists and the map does not know it'
                        Source = 'Identity_ObjectEntity'
                        Span = 3
                        Title = 'Not in the map'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_ObjectEntity'
                            Where = @(
                                @{
                                    Column = 'Confidence'
                                    Op = 'eq'
                                    Value = '6 Unmapped'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IEN.5'
                        Kind = 'Tile'
                        Note = 'No value at all: the directory is to fix'
                        Source = 'Identity_ObjectEntity'
                        Span = 6
                        Title = 'Unknown'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_ObjectEntity'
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
                        Id = 'IEN.6'
                        Kind = 'Tile'
                        Note = 'Not in the map, or unknown'
                        Source = 'Identity_ObjectEntity'
                        Span = 6
                        Title = 'Without an entity'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_ObjectEntity'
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
                        Height = 'M'
                        Id = 'IEN.7'
                        Kind = 'Chart'
                        Note = 'One bar per way of knowing.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_ObjectEntity'
                        Span = 4
                        Title = 'Accounts, by how the entity is known'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_ObjectEntity'
                    }
                    @{
                        Category = 'EntityGroupLabel'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'IEN.8'
                        Kind = 'Chart'
                        Note = 'A group of the entity setup table; the words for no group are the engine''s.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Accounts'
                            }
                        )
                        Source = 'Identity_ObjectEntity'
                        Span = 8
                        Title = 'Accounts, by entity group'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Accounts'
                            }
                        )
                        View = 'Identity_ObjectEntity'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'ObjectName'
                                Header = 'Account'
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
                                Header = 'How it is known'
                            }
                            @{
                                Column = 'Source'
                                Header = 'Source'
                            }
                        )
                        Drill = @{
                            Key = 'ObjectKey'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IEN.9'
                        Kind = 'Table'
                        Note = 'One row per account. Open an account for its file.'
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
                        Source = 'Identity_ObjectEntity'
                        Span = 12
                        Title = 'Accounts and their entity'
                        View = 'Identity_ObjectEntity'
                    }
                )
            )
            Topic = $null
        }
        @{
            Filters = @()
            Name = 'Indicators'
            Question = 'Which rules are on, and which numbers they use'
            RailHint = 'The rules and their settings'
            Rows = @(
                , @(
                    @{
                        Id = 'IIN.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The rules of the pack and the numbers they use. Nothing here is a threshold of the report: the engine owns each rule, its switch and its priority, and the customer may change them in the setup tables.'
                    }
                )
                , @(
                    @{
                        Id = 'IIN.1'
                        Kind = 'Tile'
                        Note = 'Every rule of the pack'
                        Source = 'Identity_Rule'
                        Span = 3
                        Title = 'Rules'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Rule'
                        }
                    }
                    @{
                        Id = 'IIN.2'
                        Kind = 'Tile'
                        Note = 'Evaluated and in the open list'
                        Source = 'Identity_Rule'
                        Span = 3
                        Title = 'Rules that are on'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Rule'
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
                        Id = 'IIN.3'
                        Kind = 'Tile'
                        Note = 'Evaluated and recorded, not in the open list'
                        Source = 'Identity_Rule'
                        Span = 3
                        Title = 'Rules only observed'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Rule'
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
                        Id = 'IIN.4'
                        Kind = 'Tile'
                        Note = 'Not evaluated'
                        Source = 'Identity_Rule'
                        Span = 3
                        Title = 'Rules that are off'
                        Value = @{
                            Agg = 'count'
                            View = 'Identity_Rule'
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
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IIN.5'
                        Kind = 'Tile'
                        Note = 'The day every age counts to: the end of the newest load of the users'
                        Source = 'Identity_Setting'
                        Span = 3
                        Title = 'Data date'
                        Value = @{
                            Agg = 'value'
                            Column = 'DataDate'
                            Format = 'date'
                            View = 'Identity_Setting'
                        }
                    }
                    @{
                        Id = 'IIN.6'
                        Kind = 'Tile'
                        Note = 'Before the refresh date of the usage report'
                        Source = 'Identity_ActivitySetting'
                        Span = 3
                        Title = 'Window for no recent use, days'
                        Value = @{
                            Agg = 'value'
                            Column = 'InactiveDays'
                            Format = 'whole'
                            View = 'Identity_ActivitySetting'
                        }
                    }
                    @{
                        Id = 'IIN.7'
                        Kind = 'Tile'
                        Note = 'Counted to the data date'
                        Source = 'Identity_Setting'
                        Span = 3
                        Title = 'Window for an open invitation, days'
                        Value = @{
                            Agg = 'value'
                            Column = 'PendingInviteDays'
                            Format = 'whole'
                            View = 'Identity_Setting'
                        }
                    }
                    @{
                        Id = 'IIN.8'
                        Kind = 'Tile'
                        Note = 'Setting of the shared use block'
                        Source = 'Identity_ActivitySetting'
                        Span = 3
                        Title = 'Recent use, days'
                        Value = @{
                            Agg = 'value'
                            Column = 'RecentActivityDays'
                            Format = 'whole'
                            View = 'Identity_ActivitySetting'
                        }
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Rule'
                            }
                            @{
                                Column = 'Topic'
                                Header = 'Topic'
                            }
                            @{
                                Column = 'Meaning'
                                Header = 'What it means'
                            }
                            @{
                                Column = 'Priority'
                                Format = 'whole'
                                Header = 'Priority'
                            }
                            @{
                                Column = 'Mode'
                                Header = 'Mode'
                            }
                            @{
                                Column = 'Source'
                                Header = 'Where it is set'
                            }
                        )
                        Height = 'L'
                        Id = 'IIN.9'
                        Kind = 'Table'
                        Note = 'One row per rule. Priority: one is high, two medium, three low. Where it is set: the engine''s default, or a row of the customer''s setup table.'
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
                        Source = 'Identity_Rule'
                        Span = 12
                        Title = 'The rules'
                        View = 'Identity_Rule'
                    }
                )
                , @(
                    @{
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
                        Id = 'IIN.10'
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
                                Value = 'identity'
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
                        Id = 'IAB.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'data-age'
                    }
                )
                , @(
                    @{
                        Id = 'IAB.0b'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Identity_Status'
                        Span = 12
                        Topic = 'setup'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'IAB.1'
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
                                    Value = 'identity'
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
                        Id = 'IAB.2'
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
                                    Value = 'identity'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IAB.3'
                        Kind = 'Tile'
                        Note = 'The refresh date of the usage reports'
                        Source = 'Identity_ActivityStatus'
                        Span = 6
                        Title = 'Usage reports as of'
                        Value = @{
                            Agg = 'value'
                            Column = 'ReportsAsOfUtc'
                            Format = 'date'
                            View = 'Identity_ActivityStatus'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IAB.4'
                        Kind = 'Tile'
                        Note = 'Between the refresh date and the end of the load'
                        Source = 'Identity_ActivityStatus'
                        Span = 6
                        Title = 'Usage reports behind the load, days'
                        Value = @{
                            Agg = 'value'
                            Column = 'ReportsLagDays'
                            Format = 'whole'
                            View = 'Identity_ActivityStatus'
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
                        Id = 'IAB.5'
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
                                Value = 'identity'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Id = 'IAB.6'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Signals, not proof. Every figure names the view it comes from. The report adds nothing of its own: it shows what the identity pack says.'
                    }
                )
                , @(
                    @{
                        Id = 'IAB.7'
                        Kind = 'Note'
                        Span = 12
                        Text = 'What this report cannot see. The methods are read for enabled members only: a guest, a disabled account and an account the feed has not reached are Not read, which is not None. The default method of an account is not collected. Only active role assignments are collected, and groups inside a role group are not opened. Use of the services is what the usage reports record, at their refresh date, which lags by days; a guest or an unlicensed account is mostly not listed, and the reports may hide user names in the tenant. A person''s last sign-in is collected and shown on the Export page as a plain fact, never as a signal: it says how someone authenticates, not whether they work. Who invited a guest, and who sponsors them, is not collected. Several statements of the pack are marked to be verified on the tenant.'
                    }
                )
            )
            Topic = 'data-age'
        }
        @{
            Filters = @(
                'UserType'
            )
            Name = 'Export'
            Question = 'Every account, one row each, to take to Excel'
            RailHint = 'One row per account'
            Rows = @(
                , @(
                    @{
                        Id = 'IEX.0n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'One row per directory account, to take to Excel: use the panel menu of a table to download it. Four tables, because one table of more than about ten columns is split. Account enabled and the flags: one is yes, zero is no, empty is not known.'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'UserType'
                                Header = 'Type'
                            }
                            @{
                                Column = 'EnabledLabel'
                                Header = 'Account enabled'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'CompanyName'
                                Header = 'Company'
                            }
                            @{
                                Column = 'CreatedDateTime'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Strongest method'
                            }
                            @{
                                Column = 'MethodCount'
                                Format = 'whole'
                                Header = 'Methods that count'
                            }
                            @{
                                Column = 'StrongMethods'
                                Format = 'whole'
                                Header = 'Strong methods'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IEX.1'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                        )
                        Note = 'One row per directory account. Methods are what is registered on the account.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_User'
                        Span = 12
                        Title = 'Accounts, one row each: what it is and its strongest method'
                        View = 'Identity_User'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'Licences'
                                Format = 'whole'
                                Header = 'Licences'
                            }
                            @{
                                Column = 'PaidLicences'
                                Format = 'whole'
                                Header = 'Paid licences'
                            }
                            @{
                                Column = 'RoleNames'
                                Header = 'Roles'
                            }
                            @{
                                Column = 'PrivRoleCount'
                                Format = 'whole'
                                Header = 'Privileged roles'
                            }
                            @{
                                Column = 'ExemptionStatus'
                                Header = 'Exemption'
                            }
                            @{
                                Column = 'ExemptValidUntil'
                                Format = 'date'
                                Header = 'Exemption until'
                            }
                            @{
                                Column = 'SourceDomain'
                                Header = 'Source domain'
                            }
                            @{
                                Column = 'FlagCount'
                                Format = 'whole'
                                Header = 'Findings'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IEX.2'
                        Kind = 'Table'
                        Note = 'One row per directory account. Exemption: Active or Expired, empty when none. Source domain is for guests only.'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_User'
                        Span = 12
                        Title = 'Accounts, one row each: licences, roles and findings'
                        View = 'Identity_User'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_Activity'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'ActivityState'
                                Header = 'Use of the services'
                            }
                            @{
                                Column = 'LastActivityUtc'
                                Format = 'date'
                                Header = 'Newest use'
                            }
                            @{
                                Column = 'LastActivityService'
                                Header = 'Workload'
                            }
                            @{
                                Column = 'ActivityAsOfUtc'
                                Format = 'date'
                                Header = 'Report as of'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IEX.3'
                        Kind = 'Table'
                        Note = 'The engine''s state from the usage reports, at their refresh date, not today. Newest use is the newest date a usage report holds for the account: not a sign-in.'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Person'
                        Span = 12
                        Title = 'Accounts, one row each: use of the services'
                        View = 'Identity_Person'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'LastSignInInteractive'
                                Format = 'date'
                                Header = 'Last interactive sign-in'
                            }
                            @{
                                Column = 'LastSignInNonInteractive'
                                Format = 'date'
                                Header = 'Last non-interactive sign-in'
                            }
                            @{
                                Column = 'LastSignInSuccessful'
                                Format = 'date'
                                Header = 'Last successful sign-in'
                            }
                            @{
                                Column = 'SignInDataCollected'
                                Header = 'Sign-in data collected'
                            }
                        )
                        Drill = @{
                            Key = 'UserId'
                            Page = 'Person file'
                        }
                        Height = 'XL'
                        Id = 'IEX.4'
                        Kind = 'Table'
                        Note = 'A fact, not a sign of activity: three plain dates as the directory states them. An empty date is not known; Sign-in data collected: one is yes, zero is no.'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Person'
                        Span = 12
                        Title = 'Accounts, one row each: the sign-in times, as facts'
                        View = 'Identity_Person'
                    }
                )
            )
            Topic = $null
        }
        @{
            DrillKey = 'Person'
            Filters = @(
                'Person'
            )
            Hidden = $true
            ListsFindings = $true
            Name = 'Person file'
            NothingChosen = 'Empty until one account is chosen'
            Question = 'Everything about one account'
            RailHint = 'Opened from a row of any table that names an account'
            Rows = @(
                , @(
                    @{
                        Id = 'IPF.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Opened from a row of any table that names an account, on any page of this pack. The user principal name is shown on purpose, so the account can be found in the directory. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Identity_CounterHistory'
                        )
                        Columns = @(
                            @{
                                Column = 'DisplayName'
                                Header = 'Account'
                            }
                            @{
                                Column = 'UserPrincipalName'
                                Header = 'User name'
                            }
                            @{
                                Column = 'UserType'
                                Header = 'Type'
                            }
                            @{
                                Column = 'EnabledLabel'
                                Header = 'Account enabled'
                            }
                            @{
                                Column = 'Department'
                                Header = 'Department'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Strongest method'
                            }
                            @{
                                Column = 'CreatedDateTime'
                                Format = 'date'
                                Header = 'Created'
                            }
                            @{
                                Column = 'AgeDays'
                                Format = 'whole'
                                Header = 'Age, days'
                            }
                            @{
                                Column = 'ActivityState'
                                Header = 'Use of the services'
                            }
                            @{
                                Column = 'ActivityAsOfUtc'
                                Format = 'date'
                                Header = 'Report as of'
                            }
                        )
                        Height = 'S'
                        Id = 'IPF.1'
                        Kind = 'Table'
                        Note = 'Account enabled: one is yes, zero is no. Use of the services is the engine''s state from the usage reports, at their refresh date, not today; it is not a sign-in. Empty is not known.'
                        Sort = @(
                            @{
                                Column = 'DisplayName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_User'
                        Span = 12
                        Title = 'The account'
                        View = 'Identity_User'
                    }
                )
                , @(
                    @{
                        Id = 'IPF.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'A security key, Windows Hello, a platform credential, an app or a token'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Strong methods'
                        Value = @{
                            Agg = 'sum'
                            Column = 'StrongMethods'
                            Format = 'whole'
                            View = 'Identity_User'
                        }
                    }
                    @{
                        Id = 'IPF.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserAuthMethods'
                            'FeedGraphUsers'
                        )
                        Note = 'A tier above none'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Methods that count'
                        Value = @{
                            Agg = 'sum'
                            Column = 'MethodCount'
                            Format = 'whole'
                            View = 'Identity_User'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IPF.4'
                        Kind = 'Tile'
                        Note = 'Directly or through a group'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Roles held'
                        Value = @{
                            Agg = 'sum'
                            Column = 'RoleCount'
                            Format = 'whole'
                            View = 'Identity_User'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IPF.5'
                        Kind = 'Tile'
                        Note = 'Counted to the data date, never to today'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Age of the account, days'
                        Value = @{
                            Agg = 'sum'
                            Column = 'AgeDays'
                            Format = 'whole'
                            View = 'Identity_User'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'IPF.6'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserLicenses'
                            'FeedGraphUsers'
                        )
                        Note = 'Distinct licences held, directly or by a group'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Licences'
                        Value = @{
                            Agg = 'sum'
                            Column = 'Licences'
                            Format = 'whole'
                            View = 'Identity_User'
                        }
                    }
                    @{
                        Id = 'IPF.7'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphUserLicenses'
                            'FeedGraphUsers'
                        )
                        Note = 'Of those, not free or trial'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Paid licences'
                        Value = @{
                            Agg = 'sum'
                            Column = 'PaidLicences'
                            Format = 'whole'
                            View = 'Identity_User'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IPF.8'
                        Kind = 'Tile'
                        Note = 'Of the roles held'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Privileged roles'
                        Value = @{
                            Agg = 'sum'
                            Column = 'PrivRoleCount'
                            Format = 'whole'
                            View = 'Identity_User'
                        }
                    }
                    @{
                        Basis = @(
                            'Identity_ObjectEntity'
                        )
                        Id = 'IPF.9'
                        Kind = 'Tile'
                        Note = 'Rules that are on, counted per account'
                        Source = 'Identity_User'
                        Span = 3
                        Title = 'Findings on the account'
                        Value = @{
                            Agg = 'sum'
                            Column = 'FlagCount'
                            Format = 'whole'
                            View = 'Identity_User'
                        }
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'MethodName'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Tier'
                                Header = 'Strongest of the registered'
                            }
                            @{
                                Column = 'CountsAsMethodLabel'
                                Header = 'Counts as a method'
                            }
                            @{
                                Column = 'RegisteredDate'
                                Format = 'date'
                                Header = 'Registered'
                            }
                        )
                        Height = 'M'
                        Id = 'IPF.10'
                        Kind = 'Table'
                        Note = 'One row per registered method. Counts as a method: one is yes, zero is no (a password, a recovery address, a temporary access pass). Only the tier and the date are read.'
                        Sort = @(
                            @{
                                Column = 'TierRank'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RegisteredDate'
                                Order = 'desc'
                            }
                        )
                        Source = 'Identity_Method'
                        Span = 6
                        Title = 'Methods registered'
                        View = 'Identity_Method'
                    }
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
                                Column = 'WhatToDo'
                                Header = 'What to do'
                            }
                        )
                        Height = 'M'
                        Id = 'IPF.12'
                        Kind = 'Table'
                        Note = 'One row per rule. The engine''s sentence of what was found is on the Action list: for one rule it quotes free text a person typed, so it is not shown here.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Action'
                        Span = 6
                        Title = 'Open findings'
                        View = 'Identity_Action'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'RoleName'
                                Header = 'Role'
                            }
                            @{
                                Column = 'Scope'
                                Header = 'Scope'
                            }
                            @{
                                Column = 'IsPrivilegedLabel'
                                Header = 'Privileged'
                            }
                        )
                        Height = 'S'
                        Id = 'IPF.11'
                        Kind = 'Table'
                        Note = 'One row per role the account holds itself. Privileged: one is yes, zero is no.'
                        Sort = @(
                            @{
                                Column = 'RoleName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Role'
                        Span = 6
                        Title = 'Roles held directly'
                        View = 'Identity_Role'
                        Where = @(
                            @{
                                Column = 'Via'
                                Op = 'eq'
                                Value = 'Direct'
                            }
                        )
                    }
                    @{
                        Columns = @(
                            @{
                                Column = 'RoleName'
                                Header = 'Role'
                            }
                            @{
                                Column = 'GroupName'
                                Header = 'Through group'
                            }
                            @{
                                Column = 'Scope'
                                Header = 'Scope'
                            }
                            @{
                                Column = 'IsPrivilegedLabel'
                                Header = 'Privileged'
                            }
                        )
                        Height = 'S'
                        Id = 'IPF.11g'
                        Kind = 'Table'
                        Note = 'One row per role. The account is a direct member of a group that holds the role; groups inside the group are not opened.'
                        Sort = @(
                            @{
                                Column = 'RoleName'
                                Order = 'asc'
                            }
                        )
                        Source = 'Identity_Role'
                        Span = 6
                        Title = 'Roles held through a group'
                        View = 'Identity_Role'
                        Where = @(
                            @{
                                Column = 'Via'
                                Op = 'eq'
                                Value = 'Group'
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
                                Column = 'FromTier'
                                Header = 'Tier before'
                            }
                            @{
                                Column = 'ToTier'
                                Header = 'Tier now'
                            }
                            @{
                                Column = 'Move'
                                Header = 'Move'
                            }
                        )
                        Height = 'S'
                        Id = 'IPF.13'
                        Kind = 'Table'
                        Note = 'What changed on the object between two stored loads, not who changed it.'
                        Sort = @(
                            @{
                                Column = 'LoadedUtc'
                                Order = 'desc'
                            }
                        )
                        Source = 'Identity_TierChange'
                        Span = 6
                        Title = 'Strongest method, changed'
                        View = 'Identity_TierChange'
                    }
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
                                Column = 'UserType'
                                Header = 'Type'
                            }
                        )
                        Height = 'S'
                        Id = 'IPF.14'
                        Kind = 'Table'
                        Note = 'What changed on the object between two stored loads, not who changed it.'
                        Sort = @(
                            @{
                                Column = 'LoadedUtc'
                                Order = 'desc'
                            }
                        )
                        Source = 'Identity_UserChange'
                        Span = 6
                        Title = 'Account added or removed'
                        View = 'Identity_UserChange'
                    }
                )
            )
            Topic = $null
        }
    )
}
