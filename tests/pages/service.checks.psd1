# Checks of the generated pages of the service pack. Data only: each entry names figures of the pages that must agree.
@{
    Equal = @(
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.6'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'services'
            }
            Name = 'Services with a problem: Overview against the status topic services'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.7'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'actions'
            }
            Name = 'Open findings: Overview against the status topic actions'
        }
        @{
            A = @{
                File = 'service-action-list'
                Id = 'SAL.1'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'actions'
            }
            Name = 'Open findings: Action list against the status topic actions'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.7'
            }
            B = @{
                File = 'service-action-list'
                Id = 'SAL.1'
            }
            Name = 'Open findings: Overview against the Action list'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.8'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'incidents'
            }
            Name = 'Open incidents: Overview against the status topic incidents'
        }
        @{
            A = @{
                File = 'service-incidents'
                Id = 'SIN.1'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'incidents'
            }
            Name = 'Open incidents: Incidents against the status topic incidents'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.8'
            }
            B = @{
                File = 'service-incidents'
                Id = 'SIN.1'
            }
            Name = 'Open incidents: Overview against Incidents'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.9'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'advisories'
            }
            Name = 'Open advisories: Overview against the status topic advisories'
        }
        @{
            A = @{
                File = 'service-advisories'
                Id = 'SAD.1'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'advisories'
            }
            Name = 'Open advisories: Advisories against the status topic advisories'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.9'
            }
            B = @{
                File = 'service-advisories'
                Id = 'SAD.1'
            }
            Name = 'Open advisories: Overview against Advisories'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.10'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'messages-due'
            }
            Name = 'Messages that need action soon: Overview against the status topic messages-due'
        }
        @{
            A = @{
                File = 'service-messages-due'
                Id = 'SMD.2'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'messages-due'
            }
            Name = 'Messages that need action soon: Messages due against the status topic messages-due'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.10'
            }
            B = @{
                File = 'service-messages-due'
                Id = 'SMD.2'
            }
            Name = 'Messages that need action soon: Overview against Messages due'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.11'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'major-changes'
            }
            Name = 'Major changes: Overview against the status topic major-changes'
        }
        @{
            A = @{
                File = 'service-major-changes'
                Id = 'SMC.1'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'major-changes'
            }
            Name = 'Major changes: Major changes against the status topic major-changes'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.11'
            }
            B = @{
                File = 'service-major-changes'
                Id = 'SMC.1'
            }
            Name = 'Major changes: Overview against Major changes'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.12'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'history'
            }
            Name = 'Issues seen: Overview against the status topic history'
        }
        @{
            A = @{
                File = 'service-history'
                Id = 'SHI.1'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'history'
            }
            Name = 'Issues seen: History against the status topic history'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.12'
            }
            B = @{
                File = 'service-history'
                Id = 'SHI.1'
            }
            Name = 'Issues seen: Overview against History'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.2'
            }
            B = @{
                File = 'service-action-list'
                Id = 'SAL.5'
            }
            Name = 'Interrupted services: Overview against the findings of the rule on the Action list'
        }
        @{
            A = @{
                File = 'service-overview'
                Id = 'SVO.3'
            }
            B = @{
                File = 'service-action-list'
                Id = 'SAL.6'
            }
            Name = 'Degraded services: Overview against the findings of the rule on the Action list'
        }
        @{
            A = @{
                File = 'service-incidents'
                Id = 'SIN.6'
            }
            B = @{
                File = 'service-action-list'
                Id = 'SAL.7'
            }
            Name = 'Incidents open for days: Incidents against the rule tile on the Action list'
        }
        @{
            A = @{
                File = 'service-action-list'
                Id = 'SAL.9'
            }
            B = @{
                File = 'service-major-changes'
                Id = 'SMC.1'
            }
            Name = 'Major changes: Action list rule tile against Major changes (one finding for each announced major change)'
        }
        @{
            A = @{
                File = 'service-messages-due'
                Id = 'SMD.8'
            }
            B = @{
                File = 'service-action-list'
                Id = 'SAL.8'
            }
            Name = 'Findings of the message rule: Messages due against the Action list'
        }
        @{
            A = @{
                File = 'service-about'
                Id = 'SAB.1'
            }
            B = @{
                StatusView = 'Svc_Status'
                Topic = 'data-age'
            }
            Name = 'Sources not fresh: About against the status topic data-age'
        }
    )
    Rules = @(
        @{
            Check = 'NoViewTwice'
            Says = 'No generated query names one view twice: SQLite expands a view once per mention and then fails where other versions run; the rule holds for every view.'
        }
        @{
            Check = 'NeedNotOnOwnView'
            Says = 'A Needs entry never looks at the view its own tile, table, strip or chart reads: the generated query would name that view twice. It looks at the setup table, the basis row or the status view instead.'
        }
    )
    Sums = @(
        @{
            File = 'service-overview'
            Parent = 'SVO.1'
            Parts = @(
                'SVO.2'
                'SVO.3'
                'SVO.4'
                'SVO.5'
            )
            Says = 'Services = interrupted + degraded + operational + not known (the four states of the engine)'
        }
        @{
            File = 'service-overview'
            Parent = 'SVO.1'
            Parts = @()
            PartsOfChart = 'SVO.13'
            Says = 'Services = the bars of the chart by state'
        }
        @{
            File = 'service-action-list'
            Parent = 'SAL.1'
            Parts = @(
                'SAL.2'
                'SAL.3'
                'SAL.4'
            )
            Says = 'Open findings = priority 1 + priority 2 + priority 3'
        }
        @{
            File = 'service-action-list'
            Parent = 'SAL.1'
            Parts = @(
                'SAL.5'
                'SAL.6'
                'SAL.7'
                'SAL.8'
                'SAL.9'
            )
            Says = 'Open findings = the five rules of the pack (service interrupted + service degraded + incident open for days + message needs action + major change)'
        }
        @{
            File = 'service-action-list'
            Parent = 'SAL.1'
            Parts = @()
            PartsOfChart = 'SAL.13'
            Says = 'Open findings = the bars of the chart by kind of object and priority'
        }
        @{
            File = 'service-action-list'
            Parent = 'SAL.1'
            Parts = @()
            PartsOfChart = 'SAL.14'
            Says = 'Open findings = the bars of the chart by rule'
        }
        @{
            File = 'service-incidents'
            Parent = 'SIN.2'
            Parts = @(
                'SIN.1'
                'SIN.3'
            )
            Says = 'Incidents in the feed = open + resolved'
        }
        @{
            File = 'service-incidents'
            Parent = 'SIN.1'
            Parts = @()
            PartsOfChart = 'SIN.7'
            Says = 'Open incidents = the bars of the chart by service'
        }
        @{
            File = 'service-incidents'
            Parent = 'SIN.2'
            Parts = @()
            PartsOfChart = 'SIN.8'
            Says = 'Incidents in the feed = the bars of the chart by feature'
        }
        @{
            File = 'service-advisories'
            Parent = 'SAD.2'
            Parts = @(
                'SAD.1'
                'SAD.3'
            )
            Says = 'Advisories in the feed = open + resolved'
        }
        @{
            File = 'service-advisories'
            Parent = 'SAD.1'
            Parts = @()
            PartsOfChart = 'SAD.7'
            Says = 'Open advisories = the bars of the chart by service'
        }
        @{
            File = 'service-advisories'
            Parent = 'SAD.2'
            Parts = @()
            PartsOfChart = 'SAD.8'
            Says = 'Advisories in the feed = the bars of the chart by feature'
        }
        @{
            File = 'service-messages-due'
            Parent = 'SMD.1'
            Parts = @(
                'SMD.2'
                'SMD.3'
                'SMD.4'
                'SMD.5'
            )
            Says = 'Posts that are current = due soon + passed + later + no action date (the four bands of the engine)'
        }
        @{
            File = 'service-messages-due'
            Parent = 'SMD.1'
            Parts = @()
            PartsOfChart = 'SMD.9'
            Says = 'Posts that are current = the bars of the chart by how soon'
        }
        @{
            File = 'service-messages-due'
            Parent = 'SMD.2'
            Parts = @()
            PartsOfChart = 'SMD.10'
            Says = 'Need action soon = the bars of the chart by category'
        }
        @{
            File = 'service-messages-due'
            Parent = 'SMD.6'
            Parts = @(
                'SMD.1'
                'SMD.7'
            )
            Says = 'Posts in the Message Center = current + ended'
        }
        @{
            File = 'service-major-changes'
            Parent = 'SMC.1'
            Parts = @()
            PartsOfChart = 'SMC.5'
            Says = 'Major changes = the bars of the chart by category'
        }
        @{
            File = 'service-major-changes'
            Parent = 'SMC.1'
            Parts = @()
            PartsOfChart = 'SMC.6'
            Says = 'Major changes = the bars of the chart by severity'
        }
        @{
            File = 'service-history'
            Parent = 'SHI.1'
            Parts = @(
                'SHI.2'
                'SHI.3'
                'SHI.5'
            )
            Says = 'Issues seen = incidents + advisories + kind not given'
        }
        @{
            File = 'service-history'
            Parent = 'SHI.1'
            Parts = @()
            PartsOfChart = 'SHI.10'
            Says = 'Issues seen = the bars of the chart by kind'
        }
        @{
            File = 'service-indicators'
            Parent = 'SIC.1'
            Parts = @(
                'SIC.2'
                'SIC.3'
                'SIC.4'
            )
            Says = 'Rules = on + only observed + off (the engines three modes)'
        }
    )
}
