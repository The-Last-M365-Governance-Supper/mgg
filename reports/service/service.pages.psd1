# Page definition of the service pack in one file: data only, pages in the order of the side rail.
@{
    Format = 1
    Pack = 'service'
    Title = 'Service'
    StatusView = 'Svc_Status'
    VerdictView = 'Svc_Verdict'
    PackStatusView = 'Svc_PackStatus'
    Needs = @{
        FeedGraphServiceHealth = @{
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
                    Value = 'Svc_Action'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-service-health'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedGraphServiceIssues = @{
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
                    Value = 'Svc_Incident'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-service-issues'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        FeedGraphServiceMessages = @{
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
                    Value = 'Svc_MessageList'
                }
                @{
                    Column = 'Feed'
                    Op = 'eq'
                    Value = 'graph-service-messages'
                }
            )
            Words = 'Not collected'
            WordsFrom = 'Sentence'
        }
        RuleDegraded = @{
            View = 'Svc_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'SVC-DEGRADED'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is not on'
        }
        RuleInterrupted = @{
            View = 'Svc_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'SVC-INTERRUPTED'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is not on'
        }
        RuleIssueLong = @{
            View = 'Svc_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'ISSUE-LONG'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is not on'
        }
        RuleMsgAction = @{
            View = 'Svc_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'MSG-ACTION'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is not on'
        }
        RuleMsgMajor = @{
            View = 'Svc_Rule'
            Where = @(
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'MSG-MAJOR'
                }
                @{
                    Column = 'Mode'
                    Op = 'eq'
                    Value = 'On'
                }
            )
            Words = 'rule is not on'
        }
        RuleStateIssueLong = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'service'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'ISSUE-LONG'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        RuleStateMsgAction = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'service'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'MSG-ACTION'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        RuleStateMsgMajor = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'service'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'MSG-MAJOR'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        RuleStateSvcDegraded = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'service'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'SVC-DEGRADED'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
        RuleStateSvcInterrupted = @{
            View = 'Mgg_RuleState'
            Where = @(
                @{
                    Column = 'Pack'
                    Op = 'eq'
                    Value = 'service'
                }
                @{
                    Column = 'Rule'
                    Op = 'eq'
                    Value = 'SVC-INTERRUPTED'
                }
                @{
                    Column = 'State'
                    Op = 'ne'
                    Value = 'Not collected'
                }
            )
            Words = 'not evaluated'
        }
    }
    Dimensions = @{
        Issue = @{
            Key = 'IssueId'
            Label = 'Title'
            Search = $true
            Title = 'Issue'
            View = 'Svc_Incident'
        }
        Message = @{
            Key = 'MessageId'
            Label = 'Title'
            Search = $true
            Title = 'Message'
            View = 'Svc_MessageList'
        }
    }
    Views = @{
        Svc_Action = @{
            Issue = 'ObjectKey'
            Message = 'ObjectKey'
        }
        Svc_Incident = @{
            Issue = 'IssueId'
        }
        Svc_MessageList = @{
            Message = 'MessageId'
        }
        Svc_Post = @{
            Issue = 'IssueId'
        }
    }
    Pages = @(
        @{
            Filters = @()
            Name = 'Overview'
            Question = 'What Microsoft says is broken now, and what needs doing by a date'
            Rows = @(
                , @(
                    @{
                        Id = 'SVO.0'
                        Kind = 'Verdict'
                        Size = 'Lead'
                        Source = 'Svc_Verdict'
                        Span = 12
                        Verdict = 'first-look'
                    }
                )
                , @(
                    @{
                        Id = 'SVO.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'What Microsoft reports now for every service of the tenant, the incidents and advisories that are open, and the Message Center posts that ask for something by a date. A service with no status is shown as not known, never as fine. Where a source is not collected the page says so in words, never zero. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'SVO.1'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceHealth'
                        )
                        Note = 'Every service the health feed lists'
                        Source = 'Svc_Service'
                        Span = 3
                        Title = 'Services'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Service'
                        }
                    }
                    @{
                        Id = 'SVO.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceHealth'
                        )
                        Note = 'Microsoft reports an interruption'
                        Source = 'Svc_Service'
                        Span = 3
                        Title = 'Interrupted now'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Service'
                            Where = @(
                                @{
                                    Column = 'State'
                                    Op = 'eq'
                                    Value = 'Interrupted'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SVO.3'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceHealth'
                        )
                        Note = 'Any status that is not good and not an interruption'
                        Source = 'Svc_Service'
                        Span = 3
                        Title = 'Degraded now'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Service'
                            Where = @(
                                @{
                                    Column = 'State'
                                    Op = 'eq'
                                    Value = 'Degraded'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SVO.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceHealth'
                        )
                        Note = 'No problem reported'
                        Source = 'Svc_Service'
                        Span = 3
                        Title = 'Operational'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Service'
                            Where = @(
                                @{
                                    Column = 'State'
                                    Op = 'eq'
                                    Value = 'Operational'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SVO.5'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceHealth'
                        )
                        Note = 'No status given; not counted as fine'
                        Source = 'Svc_Service'
                        Span = 6
                        Title = 'State not known'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Service'
                            Where = @(
                                @{
                                    Column = 'State'
                                    Op = 'eq'
                                    Value = 'Unknown'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SVO.6'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceHealth'
                        )
                        Note = 'Interrupted or degraded'
                        Source = @(
                            'Svc_Service'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'services'
                        Title = 'Services with a problem now'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Service'
                            Where = @(
                                @{
                                    Column = 'State'
                                    Op = 'in'
                                    Value = @(
                                        'Interrupted'
                                        'Degraded'
                                    )
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SVO.7'
                        Kind = 'Tile'
                        Note = 'The open list of the rules that are on'
                        Source = @(
                            'Svc_Action'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'actions'
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                        }
                    }
                    @{
                        Id = 'SVO.8'
                        Kind = 'Tile'
                        Note = 'Something is broken and not resolved'
                        Source = @(
                            'Svc_Incident'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'incidents'
                        Title = 'Open incidents'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Incident'
                                }
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SVO.9'
                        Kind = 'Tile'
                        Note = 'Something may be wrong or a limit is known'
                        Source = @(
                            'Svc_Incident'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'advisories'
                        Title = 'Open advisories'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Advisory'
                                }
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SVO.10'
                        Kind = 'Tile'
                        Note = 'An action date within the window and the post still current'
                        Source = @(
                            'Svc_MessageList'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'messages-due'
                        Title = 'Messages that need action soon'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'ActionBand'
                                    Op = 'eq'
                                    Value = 'Due soon'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SVO.11'
                        Kind = 'Tile'
                        Note = 'Posts marked as a major change that have not ended'
                        Source = @(
                            'Svc_MessageList'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'major-changes'
                        Title = 'Major changes announced'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'IsMajorChange'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SVO.12'
                        Kind = 'Tile'
                        Note = 'Every issue the feed has shown, once'
                        Source = @(
                            'Svc_IssueHistory'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'history'
                        Title = 'Issues seen in all'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_IssueHistory'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'State'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SVO.13'
                        Kind = 'Chart'
                        Needs = @(
                            'FeedGraphServiceHealth'
                        )
                        Note = 'One bar per state the engine gives.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Services'
                            }
                        )
                        Source = 'Svc_Service'
                        Span = 4
                        Title = 'Services by state'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Services'
                            }
                        )
                        View = 'Svc_Service'
                    }
                    @{
                        Category = 'Service'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SVO.14'
                        Kind = 'Chart'
                        Note = 'Incidents and advisories that are not resolved.'
                        Series = 'Kind'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Issues'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 4
                        Title = 'Open issues by service and kind'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Issues'
                            }
                        )
                        View = 'Svc_Incident'
                        Where = @(
                            @{
                                Column = 'IsOpen'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                    @{
                        Category = 'ActionBand'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SVO.15'
                        Kind = 'Chart'
                        Note = 'One bar per band of the action date; the window is a setting.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Messages'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 4
                        Title = 'Posts that are current, by how soon'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Messages'
                            }
                        )
                        View = 'Svc_MessageList'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Svc_Action'
                        )
                        Columns = @(
                            @{
                                Column = 'Service'
                                Header = 'Service'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'StatusLabel'
                                Header = 'Status'
                            }
                            @{
                                Column = 'OpenIncidents'
                                Format = 'whole'
                                Header = 'Open incidents'
                            }
                            @{
                                Column = 'OpenAdvisories'
                                Format = 'whole'
                                Header = 'Open advisories'
                            }
                            @{
                                Column = 'LongestOpenDays'
                                Format = 'one'
                                Header = 'Longest open, days'
                            }
                        )
                        Height = 'L'
                        Id = 'SVO.16'
                        Kind = 'Table'
                        Note = 'Interrupted and degraded come before operational. The status is in words, as the engine gives it for the code Microsoft sends.'
                        Sort = @(
                            @{
                                Column = 'StateRank'
                                Order = 'asc'
                            }
                            @{
                                Column = 'OpenIncidents'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Service'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_Service'
                        Span = 12
                        Title = 'Services now, a problem first'
                        View = 'Svc_Service'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Message'
                            }
                            @{
                                Column = 'Services'
                                Header = 'Services'
                            }
                            @{
                                Column = 'Category'
                                Header = 'Category'
                            }
                            @{
                                Column = 'Severity'
                                Header = 'Severity'
                            }
                            @{
                                Column = 'ActionRequiredBy'
                                Format = 'date'
                                Header = 'Action by'
                            }
                            @{
                                Column = 'ActionInDays'
                                Format = 'whole'
                                Header = 'Days to go'
                            }
                            @{
                                Column = 'ActionBand'
                                Header = 'How soon'
                            }
                            @{
                                Column = 'Tags'
                                Header = 'Tags'
                            }
                        )
                        Drill = @{
                            Key = 'MessageId'
                            Page = 'Message file'
                        }
                        Height = 'L'
                        Id = 'SVO.17'
                        Kind = 'Table'
                        Note = 'Posts that are current and whose action date is within the window, nearest date first. The post opens its file.'
                        Sort = @(
                            @{
                                Column = 'ActionInDays'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 12
                        Title = 'What is due soon'
                        View = 'Svc_MessageList'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'ActionBand'
                                Op = 'eq'
                                Value = 'Due soon'
                            }
                        )
                    }
                )
            )
            Topic = 'services'
        }
        @{
            Filters = @()
            ListsFindings = $true
            Name = 'Action list'
            Question = 'What needs doing now, most urgent first'
            Rows = @(
                , @(
                    @{
                        Id = 'SAL.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Svc_Status'
                        Span = 12
                        Topic = 'actions'
                    }
                )
                , @(
                    @{
                        Id = 'SAL.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The open findings of the rules that are on, one row each: services that are interrupted or degraded now, incidents open for a long time, messages with an action date coming up, and major changes that are announced. The detail names the service, the issue or the message, never a person. A rule that is off or only observed gives no row and says so on its tile. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'SAL.1'
                        Kind = 'Tile'
                        Note = 'The open list of the rules that are on'
                        Source = @(
                            'Svc_Action'
                            'Svc_Status'
                        )
                        Span = 3
                        StateFrom = 'actions'
                        Title = 'Open findings'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                        }
                    }
                    @{
                        Id = 'SAL.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceHealth'
                        )
                        Note = 'Part of the open findings'
                        Source = 'Svc_Action'
                        Span = 3
                        Title = 'Priority 1'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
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
                        Id = 'SAL.3'
                        Kind = 'Tile'
                        Note = 'Part of the open findings'
                        Source = 'Svc_Action'
                        Span = 3
                        Title = 'Priority 2'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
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
                        Id = 'SAL.4'
                        Kind = 'Tile'
                        Note = 'Part of the open findings'
                        Source = 'Svc_Action'
                        Span = 3
                        Title = 'Priority 3'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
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
                        Id = 'SAL.5'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateSvcInterrupted'
                            'RuleInterrupted'
                        )
                        Note = 'Findings of this rule'
                        Source = @(
                            'Svc_Action'
                            'Svc_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'A service is interrupted now'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'SVC-INTERRUPTED'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'SAL.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateSvcDegraded'
                            'RuleDegraded'
                        )
                        Note = 'Findings of this rule'
                        Source = @(
                            'Svc_Action'
                            'Svc_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'A service is degraded now'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'SVC-DEGRADED'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'SAL.7'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateIssueLong'
                            'RuleIssueLong'
                        )
                        Note = 'Findings of this rule'
                        Source = @(
                            'Svc_Action'
                            'Svc_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'An incident has been open for days'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'ISSUE-LONG'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'SAL.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateMsgAction'
                            'RuleMsgAction'
                        )
                        Note = 'Findings of this rule'
                        Source = @(
                            'Svc_Action'
                            'Svc_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'A message needs action soon'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'MSG-ACTION'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'SAL.9'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateMsgMajor'
                            'RuleMsgMajor'
                        )
                        Note = 'Findings of this rule'
                        Source = @(
                            'Svc_Action'
                            'Svc_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'A major change is announced'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'MSG-MAJOR'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SAL.10'
                        Kind = 'Tile'
                        Note = 'In the open list'
                        Source = 'Svc_Rule'
                        Span = 3
                        Title = 'Rules that are on'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Rule'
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
                        Id = 'SAL.11'
                        Kind = 'Tile'
                        Note = 'Not in the open list; see Indicators'
                        Source = 'Svc_Rule'
                        Span = 3
                        Title = 'Rules only observed or off'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Rule'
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
                        Id = 'SAL.12'
                        Kind = 'Tile'
                        Note = 'Service, issue or message'
                        Source = 'Svc_Action'
                        Span = 3
                        Title = 'Kinds of object with a finding'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'ObjectType'
                            View = 'Svc_Action'
                        }
                    }
                )
                , @(
                    @{
                        Category = 'ObjectType'
                        Form = 'stacked'
                        Height = 'M'
                        Id = 'SAL.13'
                        Kind = 'Chart'
                        Note = 'One bar per kind of object, split by priority.'
                        Series = 'Priority'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Findings'
                            }
                        )
                        Source = 'Svc_Action'
                        Span = 6
                        Title = 'Findings by kind of object and priority'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Findings'
                            }
                        )
                        View = 'Svc_Action'
                    }
                    @{
                        Category = 'RuleTitle'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SAL.14'
                        Kind = 'Chart'
                        Note = 'One bar per rule that has findings.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Findings'
                            }
                        )
                        Source = 'Svc_Action'
                        Span = 6
                        Title = 'Findings by rule'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Findings'
                            }
                        )
                        View = 'Svc_Action'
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
                                Header = 'Object'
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
                        Id = 'SAL.15'
                        Kind = 'Table'
                        Note = 'Priority one is the highest. The incident and the message open their files from the Incidents and Messages due pages.'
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
                        Source = 'Svc_Action'
                        Span = 12
                        Title = 'Open findings, most urgent first'
                        View = 'Svc_Action'
                    }
                )
            )
            Topic = 'actions'
        }
        @{
            Filters = @()
            Name = 'Incidents'
            Question = 'Which incidents are open, for how long, and where'
            Rows = @(
                , @(
                    @{
                        Id = 'SIN.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Svc_Status'
                        Span = 12
                        Topic = 'incidents'
                    }
                )
                , @(
                    @{
                        Id = 'SIN.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Incidents are things that are broken for people of the tenant. Open means not resolved and without an end time. The days count from the start to the data date of the pack. The text of the issue is Microsoft''s and is shown as it came. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'SIN.1'
                        Kind = 'Tile'
                        Note = 'Not resolved'
                        Source = @(
                            'Svc_Incident'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'incidents'
                        Title = 'Open incidents'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Incident'
                                }
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SIN.2'
                        Kind = 'Tile'
                        Note = 'Open and resolved, as the feed lists them'
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Incidents in the feed'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Incident'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SIN.3'
                        Kind = 'Tile'
                        Note = 'Still listed by the feed after the end'
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Resolved incidents'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Incident'
                                }
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SIN.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceIssues'
                            'FeedGraphServiceMessages'
                        )
                        Note = 'From the start to the data date'
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Longest open incident, days'
                        Value = @{
                            Agg = 'max'
                            Column = 'OpenDays'
                            Format = 'one'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Incident'
                                }
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SIN.5'
                        Kind = 'Tile'
                        Note = 'Distinct services'
                        Source = 'Svc_Incident'
                        Span = 4
                        Title = 'Services with an open incident'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'Service'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Incident'
                                }
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SIN.5b'
                        Kind = 'Tile'
                        Note = 'Distinct services, open or resolved'
                        Source = 'Svc_Incident'
                        Span = 4
                        Title = 'Services with any incident in the feed'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'Service'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Incident'
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'SIN.6'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateIssueLong'
                            'RuleIssueLong'
                        )
                        Note = 'Open longer than the setting; the rule is ISSUE-LONG'
                        Source = @(
                            'Svc_Action'
                            'Svc_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 4
                        Title = 'Open for days, a finding'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'ISSUE-LONG'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Service'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SIN.7'
                        Kind = 'Chart'
                        Note = 'One bar per service with an open incident.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Incidents'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Open incidents by service'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Incidents'
                            }
                        )
                        View = 'Svc_Incident'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Incident'
                            }
                            @{
                                Column = 'IsOpen'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                    @{
                        Category = 'Feature'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'SIN.8'
                        Kind = 'Chart'
                        Note = 'One bar per feature of a service, open and resolved.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Incidents'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Incidents in the feed by feature'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Incidents'
                            }
                        )
                        View = 'Svc_Incident'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Incident'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Incident'
                            }
                            @{
                                Column = 'Service'
                                Header = 'Service'
                            }
                            @{
                                Column = 'Feature'
                                Header = 'Feature'
                            }
                            @{
                                Column = 'StatusLabel'
                                Header = 'Status'
                            }
                            @{
                                Column = 'Started'
                                Format = 'datetime'
                                Header = 'Started'
                            }
                            @{
                                Column = 'OpenDays'
                                Format = 'one'
                                Header = 'Open, days'
                            }
                            @{
                                Column = 'Posts'
                                Format = 'whole'
                                Header = 'Posts'
                            }
                            @{
                                Column = 'LastPost'
                                Format = 'datetime'
                                Header = 'Last post'
                            }
                        )
                        Drill = @{
                            Key = 'IssueId'
                            Page = 'Incident file'
                        }
                        Height = 'M'
                        Id = 'SIN.9'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphServiceIssues'
                            'FeedGraphServiceMessages'
                        )
                        Note = 'The title and the impact are Microsoft''s. The incident opens its file with the posts of its timeline.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'OpenDays'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 12
                        Title = 'Open incidents, longest first'
                        View = 'Svc_Incident'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Incident'
                            }
                            @{
                                Column = 'IsOpen'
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
                                Column = 'Title'
                                Header = 'Incident'
                            }
                            @{
                                Column = 'Service'
                                Header = 'Service'
                            }
                            @{
                                Column = 'Feature'
                                Header = 'Feature'
                            }
                            @{
                                Column = 'StatusLabel'
                                Header = 'Status'
                            }
                            @{
                                Column = 'Started'
                                Format = 'datetime'
                                Header = 'Started'
                            }
                            @{
                                Column = 'Ended'
                                Format = 'datetime'
                                Header = 'Ended'
                            }
                            @{
                                Column = 'OpenDays'
                                Format = 'one'
                                Header = 'Open, days'
                            }
                            @{
                                Column = 'Posts'
                                Format = 'whole'
                                Header = 'Posts'
                            }
                            @{
                                Column = 'LastPost'
                                Format = 'datetime'
                                Header = 'Last post'
                            }
                        )
                        Drill = @{
                            Key = 'IssueId'
                            Page = 'Incident file'
                        }
                        Height = 'L'
                        Id = 'SIN.10'
                        Kind = 'Table'
                        Note = 'Resolved ones that the feed still lists; every issue ever seen is on the History page.'
                        Sort = @(
                            @{
                                Column = 'Started'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 12
                        Title = 'Resolved incidents, newest first'
                        View = 'Svc_Incident'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Incident'
                            }
                            @{
                                Column = 'IsOpen'
                                Op = 'eq'
                                Value = 0
                            }
                        )
                    }
                )
            )
            Topic = 'incidents'
        }
        @{
            Filters = @()
            Name = 'Advisories'
            Question = 'Which advisories are open, and for which services'
            Rows = @(
                , @(
                    @{
                        Id = 'SAD.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Svc_Status'
                        Span = 12
                        Topic = 'advisories'
                    }
                )
                , @(
                    @{
                        Id = 'SAD.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Advisories are things that may be wrong, or limits Microsoft makes known. Open means not resolved and without an end time. The days count from the start to the data date of the pack. The text of the issue is Microsoft''s and is shown as it came. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'SAD.1'
                        Kind = 'Tile'
                        Note = 'Not resolved'
                        Source = @(
                            'Svc_Incident'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'advisories'
                        Title = 'Open advisories'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Advisory'
                                }
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SAD.2'
                        Kind = 'Tile'
                        Note = 'Open and resolved, as the feed lists them'
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Advisories in the feed'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Advisory'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SAD.3'
                        Kind = 'Tile'
                        Note = 'Still listed by the feed after the end'
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Resolved advisories'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Advisory'
                                }
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SAD.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceIssues'
                            'FeedGraphServiceMessages'
                        )
                        Note = 'From the start to the data date'
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Longest open advisory, days'
                        Value = @{
                            Agg = 'max'
                            Column = 'OpenDays'
                            Format = 'one'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Advisory'
                                }
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SAD.5'
                        Kind = 'Tile'
                        Note = 'Distinct services'
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Services with an open advisory'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'Service'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Advisory'
                                }
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SAD.5b'
                        Kind = 'Tile'
                        Note = 'Distinct services, open or resolved'
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Services with any advisory in the feed'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'Service'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Advisory'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Service'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SAD.7'
                        Kind = 'Chart'
                        Note = 'One bar per service with an open advisory.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Advisories'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Open advisories by service'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Advisories'
                            }
                        )
                        View = 'Svc_Incident'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Advisory'
                            }
                            @{
                                Column = 'IsOpen'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                    @{
                        Category = 'Feature'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'SAD.8'
                        Kind = 'Chart'
                        Note = 'One bar per feature of a service, open and resolved.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Advisories'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 6
                        Title = 'Advisories in the feed by feature'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Advisories'
                            }
                        )
                        View = 'Svc_Incident'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Advisory'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Incident'
                            }
                            @{
                                Column = 'Service'
                                Header = 'Service'
                            }
                            @{
                                Column = 'Feature'
                                Header = 'Feature'
                            }
                            @{
                                Column = 'StatusLabel'
                                Header = 'Status'
                            }
                            @{
                                Column = 'Started'
                                Format = 'datetime'
                                Header = 'Started'
                            }
                            @{
                                Column = 'OpenDays'
                                Format = 'one'
                                Header = 'Open, days'
                            }
                            @{
                                Column = 'Posts'
                                Format = 'whole'
                                Header = 'Posts'
                            }
                            @{
                                Column = 'LastPost'
                                Format = 'datetime'
                                Header = 'Last post'
                            }
                        )
                        Drill = @{
                            Key = 'IssueId'
                            Page = 'Incident file'
                        }
                        Height = 'M'
                        Id = 'SAD.9'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphServiceIssues'
                            'FeedGraphServiceMessages'
                        )
                        Note = 'The title and the impact are Microsoft''s. The advisory opens its file with the posts of its timeline.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'OpenDays'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 12
                        Title = 'Open advisories, longest first'
                        View = 'Svc_Incident'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Advisory'
                            }
                            @{
                                Column = 'IsOpen'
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
                                Column = 'Title'
                                Header = 'Incident'
                            }
                            @{
                                Column = 'Service'
                                Header = 'Service'
                            }
                            @{
                                Column = 'Feature'
                                Header = 'Feature'
                            }
                            @{
                                Column = 'StatusLabel'
                                Header = 'Status'
                            }
                            @{
                                Column = 'Started'
                                Format = 'datetime'
                                Header = 'Started'
                            }
                            @{
                                Column = 'Ended'
                                Format = 'datetime'
                                Header = 'Ended'
                            }
                            @{
                                Column = 'OpenDays'
                                Format = 'one'
                                Header = 'Open, days'
                            }
                            @{
                                Column = 'Posts'
                                Format = 'whole'
                                Header = 'Posts'
                            }
                            @{
                                Column = 'LastPost'
                                Format = 'datetime'
                                Header = 'Last post'
                            }
                        )
                        Drill = @{
                            Key = 'IssueId'
                            Page = 'Incident file'
                        }
                        Height = 'L'
                        Id = 'SAD.10'
                        Kind = 'Table'
                        Note = 'Resolved ones that the feed still lists; every issue ever seen is on the History page.'
                        Sort = @(
                            @{
                                Column = 'Started'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 12
                        Title = 'Resolved advisories, newest first'
                        View = 'Svc_Incident'
                        Where = @(
                            @{
                                Column = 'Kind'
                                Op = 'eq'
                                Value = 'Advisory'
                            }
                            @{
                                Column = 'IsOpen'
                                Op = 'eq'
                                Value = 0
                            }
                        )
                    }
                )
            )
            Topic = 'advisories'
        }
        @{
            Filters = @()
            Name = 'Messages due'
            Question = 'Which Message Center posts need doing by a date, and how soon'
            Rows = @(
                , @(
                    @{
                        Id = 'SMD.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Svc_Status'
                        Span = 12
                        Topic = 'messages-due'
                    }
                )
                , @(
                    @{
                        Id = 'SMD.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Message Center posts that ask for something by a date, grouped by how soon. Due soon is a date within the window, which is a setting (see Indicators); passed is a date that is behind the data date; later is further out. A post that has ended is not counted. A post may name several services. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'SMD.1'
                        Kind = 'Tile'
                        Note = 'Posts that have not ended'
                        Source = 'Svc_MessageList'
                        Span = 6
                        Title = 'Posts that are current'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SMD.2'
                        Kind = 'Tile'
                        Note = 'An action date within the window'
                        Source = @(
                            'Svc_MessageList'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'messages-due'
                        Title = 'Need action soon'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'ActionBand'
                                    Op = 'eq'
                                    Value = 'Due soon'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SMD.3'
                        Kind = 'Tile'
                        Note = 'A date behind the data date'
                        Source = 'Svc_MessageList'
                        Span = 6
                        Title = 'Action date has passed'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'ActionBand'
                                    Op = 'eq'
                                    Value = 'Past'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SMD.4'
                        Kind = 'Tile'
                        Note = 'A date beyond the window'
                        Source = 'Svc_MessageList'
                        Span = 6
                        Title = 'Action date later'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'ActionBand'
                                    Op = 'eq'
                                    Value = 'Later'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SMD.5'
                        Kind = 'Tile'
                        Note = 'Information only'
                        Source = 'Svc_MessageList'
                        Span = 3
                        Title = 'No action date'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'ActionBand'
                                    Op = 'eq'
                                    Value = 'No action date'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SMD.6'
                        Kind = 'Tile'
                        Note = 'Every post of the newest load, ended ones too'
                        Source = 'Svc_MessageList'
                        Span = 3
                        Title = 'Posts in the Message Center'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                        }
                    }
                    @{
                        Id = 'SMD.7'
                        Kind = 'Tile'
                        Note = 'An end time behind the data date'
                        Source = 'Svc_MessageList'
                        Span = 3
                        Title = 'Posts that have ended'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 0
                                }
                            )
                        }
                    }
                    @{
                        Basis = 'off'
                        Id = 'SMD.8'
                        Kind = 'Tile'
                        Needs = @(
                            'RuleStateMsgAction'
                            'RuleMsgAction'
                        )
                        Note = 'Action date today or within the window, ended posts included'
                        Source = @(
                            'Svc_Action'
                            'Svc_Rule'
                            'Mgg_RuleState'
                        )
                        Span = 3
                        Title = 'Findings of the rule'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                            Where = @(
                                @{
                                    Column = 'Rule'
                                    Op = 'eq'
                                    Value = 'MSG-ACTION'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'ActionBand'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SMD.9'
                        Kind = 'Chart'
                        Note = 'One bar per band of the action date.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Messages'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 4
                        Title = 'Current posts by how soon'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Messages'
                            }
                        )
                        View = 'Svc_MessageList'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                    @{
                        Category = 'Category'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SMD.10'
                        Kind = 'Chart'
                        Note = 'The categories as the service gives them.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Messages'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 4
                        Title = 'Posts that need action soon, by category'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Messages'
                            }
                        )
                        View = 'Svc_MessageList'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'ActionBand'
                                Op = 'eq'
                                Value = 'Due soon'
                            }
                        )
                    }
                    @{
                        Category = 'Service'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'SMD.11'
                        Kind = 'Chart'
                        Note = 'A post that names several services is counted for each.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Messages'
                            }
                        )
                        Source = 'Svc_MessageService'
                        Span = 4
                        Title = 'Posts that need action soon, by service'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Messages'
                            }
                        )
                        View = 'Svc_MessageService'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'ActionBand'
                                Op = 'eq'
                                Value = 'Due soon'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Category = 'Category'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SMD.11a'
                        Kind = 'Chart'
                        Note = 'Every post in the Message Center, current or ended.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Posts'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 6
                        Title = 'All posts, by category'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Posts'
                            }
                        )
                        View = 'Svc_MessageList'
                    }
                    @{
                        Category = 'Service'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'SMD.11b'
                        Kind = 'Chart'
                        Note = 'A post that names several services counts once for each; one that names none counts as No service named.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Posts'
                            }
                        )
                        Source = 'Svc_MessageService'
                        Span = 6
                        Title = 'All posts, by service'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Posts'
                            }
                        )
                        View = 'Svc_MessageService'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Message'
                            }
                            @{
                                Column = 'Services'
                                Header = 'Services'
                            }
                            @{
                                Column = 'Category'
                                Header = 'Category'
                            }
                            @{
                                Column = 'Severity'
                                Header = 'Severity'
                            }
                            @{
                                Column = 'IsMajorChangeLabel'
                                Header = 'Major change'
                            }
                            @{
                                Column = 'ActionRequiredBy'
                                Format = 'date'
                                Header = 'Action by'
                            }
                            @{
                                Column = 'ActionInDays'
                                Format = 'whole'
                                Header = 'Days to go'
                            }
                            @{
                                Column = 'ActionBand'
                                Header = 'How soon'
                            }
                            @{
                                Column = 'Tags'
                                Header = 'Tags'
                            }
                        )
                        Drill = @{
                            Key = 'MessageId'
                            Page = 'Message file'
                        }
                        Height = 'L'
                        Id = 'SMD.12'
                        Kind = 'Table'
                        Note = 'The post opens its file. The window is a setting.'
                        Sort = @(
                            @{
                                Column = 'ActionInDays'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 12
                        Title = 'Due soon, nearest date first'
                        View = 'Svc_MessageList'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'ActionBand'
                                Op = 'eq'
                                Value = 'Due soon'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Message'
                            }
                            @{
                                Column = 'Services'
                                Header = 'Services'
                            }
                            @{
                                Column = 'Category'
                                Header = 'Category'
                            }
                            @{
                                Column = 'Severity'
                                Header = 'Severity'
                            }
                            @{
                                Column = 'IsMajorChangeLabel'
                                Header = 'Major change'
                            }
                            @{
                                Column = 'ActionRequiredBy'
                                Format = 'date'
                                Header = 'Action by'
                            }
                            @{
                                Column = 'ActionInDays'
                                Format = 'whole'
                                Header = 'Days to go'
                            }
                            @{
                                Column = 'ActionBand'
                                Header = 'How soon'
                            }
                            @{
                                Column = 'Tags'
                                Header = 'Tags'
                            }
                        )
                        Drill = @{
                            Key = 'MessageId'
                            Page = 'Message file'
                        }
                        Height = 'L'
                        Id = 'SMD.13'
                        Kind = 'Table'
                        Note = 'Nothing in the engine''s open list; a person decides whether it was done.'
                        Sort = @(
                            @{
                                Column = 'ActionInDays'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 12
                        Title = 'The action date has passed, most recent first'
                        View = 'Svc_MessageList'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'ActionBand'
                                Op = 'eq'
                                Value = 'Past'
                            }
                        )
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Message'
                            }
                            @{
                                Column = 'Services'
                                Header = 'Services'
                            }
                            @{
                                Column = 'Category'
                                Header = 'Category'
                            }
                            @{
                                Column = 'Severity'
                                Header = 'Severity'
                            }
                            @{
                                Column = 'IsMajorChangeLabel'
                                Header = 'Major change'
                            }
                            @{
                                Column = 'ActionRequiredBy'
                                Format = 'date'
                                Header = 'Action by'
                            }
                            @{
                                Column = 'ActionInDays'
                                Format = 'whole'
                                Header = 'Days to go'
                            }
                            @{
                                Column = 'ActionBand'
                                Header = 'How soon'
                            }
                            @{
                                Column = 'Tags'
                                Header = 'Tags'
                            }
                        )
                        Drill = @{
                            Key = 'MessageId'
                            Page = 'Message file'
                        }
                        Height = 'L'
                        Id = 'SMD.14'
                        Kind = 'Table'
                        Note = 'Posts with an action date beyond the window.'
                        Sort = @(
                            @{
                                Column = 'ActionInDays'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 12
                        Title = 'Later, nearest date first'
                        View = 'Svc_MessageList'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'ActionBand'
                                Op = 'eq'
                                Value = 'Later'
                            }
                        )
                    }
                )
            )
            Topic = 'messages-due'
        }
        @{
            Filters = @()
            Name = 'Major changes'
            Question = 'Which major changes are announced, and which of them ask for something'
            Rows = @(
                , @(
                    @{
                        Id = 'SMC.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Svc_Status'
                        Span = 12
                        Topic = 'major-changes'
                    }
                )
                , @(
                    @{
                        Id = 'SMC.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Posts that Microsoft marks as a major change and that have not ended. A major change is announced, not necessarily urgent: it is a post to read and to plan for. The ones with an action date also appear on the Messages due page. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'SMC.1'
                        Kind = 'Tile'
                        Note = 'Marked as a major change and not ended'
                        Source = @(
                            'Svc_MessageList'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'major-changes'
                        Title = 'Major changes announced'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'IsMajorChange'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SMC.2'
                        Kind = 'Tile'
                        Note = 'They also ask for something by a date'
                        Source = 'Svc_MessageList'
                        Span = 6
                        Title = 'With an action date'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'IsMajorChange'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'ActionRequiredBy'
                                    Op = 'filled'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SMC.3'
                        Kind = 'Tile'
                        Note = 'An action date within the window'
                        Source = 'Svc_MessageList'
                        Span = 6
                        Title = 'Major changes that need action soon'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'IsMajorChange'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'ActionBand'
                                    Op = 'eq'
                                    Value = 'Due soon'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SMC.4'
                        Kind = 'Tile'
                        Note = 'As the service rates the post'
                        Source = 'Svc_MessageList'
                        Span = 6
                        Title = 'Critical or high severity'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_MessageList'
                            Where = @(
                                @{
                                    Column = 'IsCurrent'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'IsMajorChange'
                                    Op = 'eq'
                                    Value = 1
                                }
                                @{
                                    Column = 'Severity'
                                    Op = 'in'
                                    Value = @(
                                        'Critical'
                                        'High'
                                    )
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Category'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SMC.5'
                        Kind = 'Chart'
                        Note = 'The categories as the service gives them.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Messages'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 4
                        Title = 'Major changes by category'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Messages'
                            }
                        )
                        View = 'Svc_MessageList'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'IsMajorChange'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                    @{
                        Category = 'Severity'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SMC.6'
                        Kind = 'Chart'
                        Note = 'The severity as the service gives it.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Messages'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 4
                        Title = 'Major changes by severity'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Messages'
                            }
                        )
                        View = 'Svc_MessageList'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'IsMajorChange'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                    @{
                        Category = 'Service'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'SMC.7'
                        Kind = 'Chart'
                        Note = 'A post that names several services is counted for each.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Messages'
                            }
                        )
                        Source = 'Svc_MessageService'
                        Span = 4
                        Title = 'Major changes by service'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Messages'
                            }
                        )
                        View = 'Svc_MessageService'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'IsMajorChange'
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
                                Column = 'Title'
                                Header = 'Message'
                            }
                            @{
                                Column = 'Services'
                                Header = 'Services'
                            }
                            @{
                                Column = 'Category'
                                Header = 'Category'
                            }
                            @{
                                Column = 'Severity'
                                Header = 'Severity'
                            }
                            @{
                                Column = 'Started'
                                Format = 'date'
                                Header = 'Announced'
                            }
                            @{
                                Column = 'ActionRequiredBy'
                                Format = 'date'
                                Header = 'Action by'
                            }
                            @{
                                Column = 'ActionInDays'
                                Format = 'whole'
                                Header = 'Days to go'
                            }
                            @{
                                Column = 'ActionBand'
                                Header = 'How soon'
                            }
                            @{
                                Column = 'Tags'
                                Header = 'Tags'
                            }
                        )
                        Drill = @{
                            Key = 'MessageId'
                            Page = 'Message file'
                        }
                        Height = 'XL'
                        Id = 'SMC.8'
                        Kind = 'Table'
                        Note = 'The post opens its file. An empty action date means the post asks for none.'
                        Sort = @(
                            @{
                                Column = 'Started'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 12
                        Title = 'Major changes, newest first'
                        View = 'Svc_MessageList'
                        Where = @(
                            @{
                                Column = 'IsCurrent'
                                Op = 'eq'
                                Value = 1
                            }
                            @{
                                Column = 'IsMajorChange'
                                Op = 'eq'
                                Value = 1
                            }
                        )
                    }
                )
            )
            Topic = 'major-changes'
        }
        @{
            Filters = @()
            Name = 'History'
            Question = 'How often each service had an incident or an advisory'
            Rows = @(
                , @(
                    @{
                        Id = 'SHI.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Svc_Status'
                        Span = 12
                        Topic = 'history'
                    }
                )
                , @(
                    @{
                        Id = 'SHI.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Every issue the feed has shown, once, also those that have left the service''s list since, counted by the day it started. This is how often a service had an incident or an advisory, not how long it was degraded: the pack does not keep the state of a service per load. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Id = 'SHI.1'
                        Kind = 'Tile'
                        Note = 'Every issue ever shown, once'
                        Source = @(
                            'Svc_IssueHistory'
                            'Svc_Status'
                        )
                        Span = 6
                        StateFrom = 'history'
                        Title = 'Issues seen in all'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_IssueHistory'
                        }
                    }
                    @{
                        Id = 'SHI.2'
                        Kind = 'Tile'
                        Note = 'Something was broken'
                        Source = 'Svc_IssueHistory'
                        Span = 6
                        Title = 'Incidents seen'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_IssueHistory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Incident'
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SHI.3'
                        Kind = 'Tile'
                        Note = 'Something may have been wrong'
                        Source = 'Svc_IssueHistory'
                        Span = 6
                        Title = 'Advisories seen'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_IssueHistory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Advisory'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SHI.4'
                        Kind = 'Tile'
                        Note = 'Distinct services'
                        Source = 'Svc_IssueHistory'
                        Span = 6
                        Title = 'Services with an issue'
                        Value = @{
                            Agg = 'distinct'
                            Column = 'Service'
                            View = 'Svc_IssueHistory'
                        }
                    }
                )
                , @(
                    @{
                        Id = 'SHI.5'
                        Kind = 'Tile'
                        Note = 'The feed gave no classification'
                        Source = 'Svc_IssueHistory'
                        Span = 3
                        Title = 'Issues of no kind given'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_IssueHistory'
                            Where = @(
                                @{
                                    Column = 'Kind'
                                    Op = 'eq'
                                    Value = 'Not given'
                                }
                            )
                        }
                    }
                    @{
                        Id = 'SHI.6'
                        Kind = 'Tile'
                        Note = 'The oldest issue the store still holds'
                        Source = 'Svc_IssueHistory'
                        Span = 3
                        Title = 'Oldest start'
                        Value = @{
                            Agg = 'min'
                            Column = 'Started'
                            Format = 'date'
                            View = 'Svc_IssueHistory'
                        }
                    }
                    @{
                        Id = 'SHI.7'
                        Kind = 'Tile'
                        Note = 'The newest issue the store holds'
                        Source = 'Svc_IssueHistory'
                        Span = 3
                        Title = 'Newest start'
                        Value = @{
                            Agg = 'max'
                            Column = 'Started'
                            Format = 'date'
                            View = 'Svc_IssueHistory'
                        }
                    }
                    @{
                        Id = 'SHI.8'
                        Kind = 'Tile'
                        Note = 'Incidents and advisories not resolved'
                        Source = 'Svc_Incident'
                        Span = 3
                        Title = 'Open now'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Incident'
                            Where = @(
                                @{
                                    Column = 'IsOpen'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
                        }
                    }
                )
                , @(
                    @{
                        Category = 'Service'
                        Form = 'bars'
                        Height = 'L'
                        Id = 'SHI.9'
                        Kind = 'Chart'
                        Note = 'One bar per service, split by incident and advisory.'
                        Series = 'Kind'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Issues'
                            }
                        )
                        Source = 'Svc_IssueHistory'
                        Span = 6
                        Title = 'Issues by service and kind'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Issues'
                            }
                        )
                        View = 'Svc_IssueHistory'
                    }
                    @{
                        Category = 'Kind'
                        Form = 'bars'
                        Height = 'M'
                        Id = 'SHI.10'
                        Kind = 'Chart'
                        Note = 'The classification the service gives.'
                        Sort = @(
                            @{
                                Order = 'desc'
                                Value = 'Issues'
                            }
                        )
                        Source = 'Svc_IssueHistory'
                        Span = 6
                        Title = 'Issues by kind'
                        Values = @(
                            @{
                                Agg = 'count'
                                Format = 'whole'
                                Label = 'Issues'
                            }
                        )
                        View = 'Svc_IssueHistory'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Issue'
                            }
                            @{
                                Column = 'Service'
                                Header = 'Service'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Started'
                                Format = 'datetime'
                                Header = 'Started'
                            }
                            @{
                                Column = 'AgeDays'
                                Format = 'whole'
                                Header = 'Age, days'
                            }
                        )
                        Height = 'XL'
                        Id = 'SHI.11'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphServiceIssues'
                            'FeedGraphServiceMessages'
                        )
                        Note = 'The ones that the service still lists open their file on the Incidents and Advisories pages.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Started'
                                Order = 'desc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_IssueHistory'
                        Span = 12
                        Title = 'Issues seen, newest first'
                        View = 'Svc_IssueHistory'
                    }
                )
            )
            Topic = 'history'
        }
        @{
            Filters = @()
            Name = 'Indicators'
            Question = 'Which rules stand behind the action list, and which settings they use'
            RailHint = 'Reads the rules and settings; no status topic of its own'
            Rows = @(
                , @(
                    @{
                        Id = 'SIC.n'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The rules behind the open list and the three settings that the Message Center and incident rules use. On means evaluated and in the list; only observed means evaluated and recorded but not in the list; off means not evaluated. A setting is what the customer or the default put in force.'
                    }
                )
                , @(
                    @{
                        Id = 'SIC.1'
                        Kind = 'Tile'
                        Note = 'Every rule of the pack'
                        Source = 'Svc_Rule'
                        Span = 3
                        Title = 'Rules'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Rule'
                        }
                    }
                    @{
                        Id = 'SIC.2'
                        Kind = 'Tile'
                        Note = 'In the open list'
                        Source = 'Svc_Rule'
                        Span = 3
                        Title = 'Rules that are on'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Rule'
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
                        Id = 'SIC.3'
                        Kind = 'Tile'
                        Note = 'Recorded, not in the open list'
                        Source = 'Svc_Rule'
                        Span = 3
                        Title = 'Rules only observed'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Rule'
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
                        Id = 'SIC.4'
                        Kind = 'Tile'
                        Note = 'Not evaluated'
                        Source = 'Svc_Rule'
                        Span = 3
                        Title = 'Rules that are off'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Rule'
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
                        Id = 'SIC.5'
                        Kind = 'Tile'
                        Note = 'A setting; a post due within it needs action soon'
                        Source = 'Svc_Setting'
                        Span = 3
                        Title = 'Window for an action date, days'
                        Value = @{
                            Agg = 'max'
                            Column = 'ActionDays'
                            Format = 'whole'
                            View = 'Svc_Setting'
                        }
                    }
                    @{
                        Id = 'SIC.6'
                        Kind = 'Tile'
                        Note = 'A setting; the rule on long-open incidents'
                        Source = 'Svc_Setting'
                        Span = 3
                        Title = 'An incident is open long from, days'
                        Value = @{
                            Agg = 'max'
                            Column = 'LongOpenDays'
                            Format = 'whole'
                            View = 'Svc_Setting'
                        }
                    }
                    @{
                        Id = 'SIC.7'
                        Kind = 'Tile'
                        Note = 'A setting; the days of the incident count of the history'
                        Source = 'Svc_Setting'
                        Span = 3
                        Title = 'History looks back, days'
                        Value = @{
                            Agg = 'max'
                            Column = 'HistoryDays'
                            Format = 'whole'
                            View = 'Svc_Setting'
                        }
                    }
                    @{
                        Id = 'SIC.8'
                        Kind = 'Tile'
                        Note = 'A row of the setup table changed the default'
                        Source = 'Svc_Rule'
                        Span = 3
                        Title = 'Rules with a setup row'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Rule'
                            Where = @(
                                @{
                                    Column = 'HasSetupRow'
                                    Op = 'eq'
                                    Value = 1
                                }
                            )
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
                        )
                        Height = 'M'
                        Id = 'SIC.9'
                        Kind = 'Table'
                        Note = 'Priority one is the highest. The mode is On, Observe or Off.'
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
                        Source = 'Svc_Rule'
                        Span = 12
                        Title = 'The rules behind the action list'
                        View = 'Svc_Rule'
                    }
                )
                , @(
                    @{
                        Id = 'SIC.20'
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
                                    Value = 'service'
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
                        Id = 'SIC.21'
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
                                    Value = 'service'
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
                        Id = 'SIC.22'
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
                                    Value = 'service'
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
                        Id = 'SIC.23'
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
                                Value = 'service'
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
                        Id = 'SAB.0'
                        Kind = 'Verdict'
                        Size = 'Normal'
                        Source = 'Svc_Status'
                        Span = 12
                        Topic = 'data-age'
                    }
                )
                , @(
                    @{
                        Basis = 'off'
                        Id = 'SAB.1'
                        Kind = 'Tile'
                        Note = 'Sources of this pack whose last load is older than expected'
                        Source = @(
                            'Mgg_PackFreshnessKept'
                            'Svc_Status'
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
                                    Value = 'service'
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
                        Id = 'SAB.2'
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
                                    Value = 'service'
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
                        Id = 'SAB.3'
                        Kind = 'Tile'
                        Note = 'The day every age and every days-to-go of the pack is counted to'
                        Source = 'Svc_DataDate'
                        Span = 6
                        Title = 'Data date'
                        Value = @{
                            Agg = 'value'
                            Column = 'DataDate'
                            Format = 'text'
                            View = 'Svc_DataDate'
                        }
                    }
                    @{
                        Id = 'SAB.4'
                        Kind = 'Tile'
                        Note = 'Customer setup tables of this pack that hold a row'
                        Source = 'Svc_PackStatus'
                        Span = 6
                        Title = 'Setup tables filled'
                        Value = @{
                            Agg = 'value'
                            Column = 'SetupFilled'
                            Format = 'whole'
                            View = 'Svc_PackStatus'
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
                        Id = 'SAB.5'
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
                                Value = 'service'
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
                        )
                        Height = 'S'
                        Id = 'SAB.6'
                        Kind = 'Table'
                        Note = 'The settings and rules are optional; the defaults are in force while no row is set.'
                        Sort = @(
                            @{
                                Column = 'SetupNote'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_PackStatus'
                        Span = 6
                        Title = 'Setup of this pack'
                        View = 'Svc_PackStatus'
                    }
                    @{
                        Basis = @(
                            'Svc_MessageList'
                        )
                        Columns = @(
                            @{
                                Column = 'DataDate'
                                Header = 'Data date'
                            }
                            @{
                                Column = 'DataDateUtc'
                                Format = 'datetime'
                                Header = 'Moment (UTC)'
                            }
                        )
                        Height = 'S'
                        Id = 'SAB.7'
                        Kind = 'Table'
                        Note = 'The oldest of the newest complete loads of the three sources.'
                        Sort = @(
                            @{
                                Column = 'DataDate'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_DataDate'
                        Span = 6
                        Title = 'The data date'
                        View = 'Svc_DataDate'
                    }
                )
                , @(
                    @{
                        Id = 'SAB.8'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Signals, not proof. Every figure names the view it comes from. The report adds nothing of its own: it shows what the service pack says.'
                    }
                )
                , @(
                    @{
                        Id = 'SAB.9'
                        Kind = 'Note'
                        Span = 12
                        Text = 'What this report cannot see. The pack reads the service health, the issues with their posts and the Message Center of the tenant. It does not know who in the tenant is affected by an incident, what a message means for a particular setting, or whether a requested action was done. The state of a service is kept for now only, not per load.'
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
                        Id = 'SEX.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'The lists of the pack, one row each, as the views hold them. No person is in any list. The text of an issue and of a post is Microsoft''s and is shown as it came. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Basis = @(
                            'Svc_Action'
                        )
                        Columns = @(
                            @{
                                Column = 'Service'
                                Header = 'Service'
                            }
                            @{
                                Column = 'State'
                                Header = 'State'
                            }
                            @{
                                Column = 'OpenIssues'
                                Format = 'whole'
                                Header = 'Open issues'
                            }
                            @{
                                Column = 'OpenIncidents'
                                Format = 'whole'
                                Header = 'Open incidents'
                            }
                            @{
                                Column = 'OpenAdvisories'
                                Format = 'whole'
                                Header = 'Open advisories'
                            }
                            @{
                                Column = 'LongestOpenDays'
                                Format = 'one'
                                Header = 'Longest open, days'
                            }
                        )
                        Height = 'L'
                        Id = 'SEX.1'
                        Kind = 'Table'
                        Note = 'Every service of the health feed.'
                        Sort = @(
                            @{
                                Column = 'Service'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_Service'
                        Span = 12
                        Title = 'Services, one row each'
                        View = 'Svc_Service'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Issue'
                            }
                            @{
                                Column = 'Service'
                                Header = 'Service'
                            }
                            @{
                                Column = 'Feature'
                                Header = 'Feature'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'Impact'
                                Header = 'Impact'
                            }
                            @{
                                Column = 'Started'
                                Format = 'datetime'
                                Header = 'Started'
                            }
                            @{
                                Column = 'Ended'
                                Format = 'datetime'
                                Header = 'Ended'
                            }
                            @{
                                Column = 'OpenDays'
                                Format = 'one'
                                Header = 'Open, days'
                            }
                            @{
                                Column = 'Posts'
                                Format = 'whole'
                                Header = 'Posts'
                            }
                            @{
                                Column = 'LastPost'
                                Format = 'datetime'
                                Header = 'Last post'
                            }
                        )
                        Drill = @{
                            Key = 'IssueId'
                            Page = 'Incident file'
                        }
                        Height = 'XL'
                        Id = 'SEX.2'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphServiceIssues'
                            'FeedGraphServiceMessages'
                        )
                        Note = 'Every issue the service lists. The issue opens its file.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Started'
                                Order = 'desc'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 12
                        Title = 'Issues, one row each'
                        View = 'Svc_Incident'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Message'
                            }
                            @{
                                Column = 'Services'
                                Header = 'Services'
                            }
                            @{
                                Column = 'Category'
                                Header = 'Category'
                            }
                            @{
                                Column = 'Severity'
                                Header = 'Severity'
                            }
                            @{
                                Column = 'Started'
                                Format = 'date'
                                Header = 'Announced'
                            }
                            @{
                                Column = 'Ended'
                                Format = 'date'
                                Header = 'Ends'
                            }
                            @{
                                Column = 'ActionRequiredBy'
                                Format = 'date'
                                Header = 'Action by'
                            }
                            @{
                                Column = 'ActionInDays'
                                Format = 'whole'
                                Header = 'Days to go'
                            }
                            @{
                                Column = 'ActionBand'
                                Header = 'How soon'
                            }
                            @{
                                Column = 'Tags'
                                Header = 'Tags'
                            }
                        )
                        Drill = @{
                            Key = 'MessageId'
                            Page = 'Message file'
                        }
                        Height = 'XL'
                        Id = 'SEX.3'
                        Kind = 'Table'
                        Note = 'Every post of the Message Center. The post opens its file.'
                        Sort = @(
                            @{
                                Column = 'ActionInDays'
                                Order = 'asc'
                            }
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 12
                        Title = 'Messages, one row each'
                        View = 'Svc_MessageList'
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
                                Header = 'Object'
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
                        Id = 'SEX.4'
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
                        Source = 'Svc_Action'
                        Span = 12
                        Title = 'Open findings, one row each'
                        View = 'Svc_Action'
                    }
                )
            )
            Topic = $null
        }
        @{
            DrillKey = 'Issue'
            Filters = @(
                'Issue'
            )
            Hidden = $true
            ListsFindings = $true
            Name = 'Incident file'
            NothingChosen = 'Empty until one issue is chosen'
            Question = 'Everything about one issue'
            RailHint = 'Opened from a row of any table that names an issue'
            Rows = @(
                , @(
                    @{
                        Id = 'SIF.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Opened from a row of any table that names an issue. The title, the impact and the text of the posts are Microsoft''s and are shown as they came; a post may contain markup when its content type says so. No person is named. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Issue'
                            }
                            @{
                                Column = 'Service'
                                Header = 'Service'
                            }
                            @{
                                Column = 'Feature'
                                Header = 'Feature'
                            }
                            @{
                                Column = 'FeatureGroup'
                                Header = 'Feature group'
                            }
                            @{
                                Column = 'Kind'
                                Header = 'Kind'
                            }
                            @{
                                Column = 'StatusLabel'
                                Header = 'Status'
                            }
                            @{
                                Column = 'OriginLabel'
                                Header = 'Origin'
                            }
                            @{
                                Column = 'Impact'
                                Header = 'Impact'
                            }
                            @{
                                Column = 'Started'
                                Format = 'datetime'
                                Header = 'Started'
                            }
                            @{
                                Column = 'Ended'
                                Format = 'datetime'
                                Header = 'Ended'
                            }
                            @{
                                Column = 'LastModified'
                                Format = 'datetime'
                                Header = 'Last changed'
                            }
                            @{
                                Column = 'OpenDays'
                                Format = 'one'
                                Header = 'Open, days'
                            }
                            @{
                                Column = 'Posts'
                                Format = 'whole'
                                Header = 'Posts'
                            }
                        )
                        Height = 'S'
                        Id = 'SIF.1'
                        Kind = 'Table'
                        Needs = @(
                            'FeedGraphServiceIssues'
                            'FeedGraphServiceMessages'
                        )
                        Note = 'Everything the feed holds about the issue, as it came.'
                        ShowSentence = $true
                        Sort = @(
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_Incident'
                        Span = 12
                        Title = 'The issue'
                        View = 'Svc_Incident'
                    }
                )
                , @(
                    @{
                        Id = 'SIF.2'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceIssues'
                            'FeedGraphServiceMessages'
                        )
                        Note = 'From the start to the data date, or to the end'
                        Source = 'Svc_Incident'
                        Span = 4
                        Title = 'Open days'
                        Value = @{
                            Agg = 'max'
                            Column = 'OpenDays'
                            Format = 'one'
                            View = 'Svc_Incident'
                        }
                    }
                    @{
                        Id = 'SIF.3'
                        Kind = 'Tile'
                        Note = 'Posts the service wrote'
                        Source = 'Svc_Post'
                        Span = 4
                        Title = 'Posts in the timeline'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Post'
                        }
                    }
                    @{
                        Id = 'SIF.4'
                        Kind = 'Tile'
                        Needs = @(
                            'FeedGraphServiceHealth'
                        )
                        Note = 'The open list for this issue'
                        Source = 'Svc_Action'
                        Span = 4
                        Title = 'Findings for this issue'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                        }
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'PostNo'
                                Format = 'whole'
                                Header = 'No'
                            }
                            @{
                                Column = 'Posted'
                                Format = 'datetime'
                                Header = 'Posted'
                            }
                            @{
                                Column = 'PostTypeLabel'
                                Header = 'Kind of post'
                            }
                            @{
                                Column = 'Text'
                                Header = 'Text'
                            }
                        )
                        Height = 'L'
                        Id = 'SIF.5'
                        Kind = 'Table'
                        Note = 'In the order the service gave the posts.'
                        Sort = @(
                            @{
                                Column = 'PostNo'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_Post'
                        Span = 12
                        Title = 'Timeline'
                        View = 'Svc_Post'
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
                        Id = 'SIF.6'
                        Kind = 'Table'
                        Note = 'Only a long-open incident has a finding of its own.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_Action'
                        Span = 12
                        Title = 'Findings for this issue'
                        View = 'Svc_Action'
                    }
                )
            )
            Topic = $null
        }
        @{
            DrillKey = 'Message'
            Filters = @(
                'Message'
            )
            Hidden = $true
            ListsFindings = $true
            Name = 'Message file'
            NothingChosen = 'Empty until one post is chosen'
            Question = 'Everything about one Message Center post'
            RailHint = 'Opened from a row of any table that names a post'
            Rows = @(
                , @(
                    @{
                        Id = 'SMF.0'
                        Kind = 'Note'
                        Span = 12
                        Text = 'Opened from a row of any table that names a Message Center post. The title and the dates are Microsoft''s and are shown as they came. No person is named. Signals, not proof.'
                    }
                )
                , @(
                    @{
                        Columns = @(
                            @{
                                Column = 'Title'
                                Header = 'Message'
                            }
                            @{
                                Column = 'Services'
                                Header = 'Services'
                            }
                            @{
                                Column = 'Category'
                                Header = 'Category'
                            }
                            @{
                                Column = 'Severity'
                                Header = 'Severity'
                            }
                            @{
                                Column = 'Started'
                                Format = 'date'
                                Header = 'Announced'
                            }
                            @{
                                Column = 'Ended'
                                Format = 'date'
                                Header = 'Ends'
                            }
                            @{
                                Column = 'LastModified'
                                Format = 'datetime'
                                Header = 'Last changed'
                            }
                            @{
                                Column = 'ActionRequiredBy'
                                Format = 'date'
                                Header = 'Action by'
                            }
                            @{
                                Column = 'ActionInDays'
                                Format = 'whole'
                                Header = 'Days to go'
                            }
                            @{
                                Column = 'ActionBand'
                                Header = 'How soon'
                            }
                            @{
                                Column = 'Tags'
                                Header = 'Tags'
                            }
                        )
                        Height = 'S'
                        Id = 'SMF.1'
                        Kind = 'Table'
                        Note = 'Everything the feed holds about the post.'
                        Sort = @(
                            @{
                                Column = 'Title'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_MessageList'
                        Span = 12
                        Title = 'The post'
                        View = 'Svc_MessageList'
                    }
                )
                , @(
                    @{
                        Id = 'SMF.2'
                        Kind = 'Tile'
                        Note = 'Negative: the date has passed; empty: no action date'
                        Source = 'Svc_MessageList'
                        Span = 4
                        Title = 'Days to the action date'
                        Value = @{
                            Agg = 'max'
                            Column = 'ActionInDays'
                            Format = 'whole'
                            View = 'Svc_MessageList'
                        }
                    }
                    @{
                        Id = 'SMF.3'
                        Kind = 'Tile'
                        Note = 'Services the post names'
                        Source = 'Svc_MessageList'
                        Span = 4
                        Title = 'Services named'
                        Value = @{
                            Agg = 'max'
                            Column = 'ServiceCount'
                            Format = 'whole'
                            View = 'Svc_MessageList'
                        }
                    }
                    @{
                        Id = 'SMF.4'
                        Kind = 'Tile'
                        Note = 'The open list for this post'
                        Source = 'Svc_Action'
                        Span = 4
                        Title = 'Findings for this post'
                        Value = @{
                            Agg = 'count'
                            View = 'Svc_Action'
                        }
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
                        Id = 'SMF.5'
                        Kind = 'Table'
                        Note = 'A post with an action date soon, and a post that is a major change, each have a finding.'
                        Sort = @(
                            @{
                                Column = 'Priority'
                                Order = 'asc'
                            }
                            @{
                                Column = 'RuleTitle'
                                Order = 'asc'
                            }
                        )
                        Source = 'Svc_Action'
                        Span = 12
                        Title = 'Findings for this post'
                        View = 'Svc_Action'
                    }
                )
            )
            Topic = $null
        }
    )
}
