# Checks of the generated pages of the powerbi pack. Data only: each entry names figures of the pages that must agree.
@{
    Equal = @(
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.1'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'overview'
            }
            Name = 'Workspaces scanned: Overview against the status topic overview'
        }
        @{
            A = @{
                File = 'powerbi-workspaces'
                Id = 'PWS.1'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'workspaces'
            }
            Name = 'Workspaces scanned: Workspaces against the status topic workspaces'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.1'
            }
            B = @{
                File = 'powerbi-workspaces'
                Id = 'PWS.1'
            }
            Name = 'Workspaces scanned: Overview against Workspaces'
        }
        @{
            A = @{
                File = 'powerbi-capacities'
                Id = 'PCA.5'
            }
            B = @{
                File = 'powerbi-workspaces'
                Id = 'PWS.1'
            }
            Name = 'Workspaces scanned: Capacities against Workspaces'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.5'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'published-to-web'
            }
            Name = 'Published to the web: Overview against the status topic published-to-web'
        }
        @{
            A = @{
                File = 'powerbi-published-to-web'
                Id = 'PPW.1'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'published-to-web'
            }
            Name = 'Published to the web: Published to web against the status topic'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.5'
            }
            B = @{
                File = 'powerbi-published-to-web'
                Id = 'PPW.1'
            }
            Name = 'Published to the web: Overview against Published to web'
        }
        @{
            A = @{
                File = 'powerbi-action-list'
                Id = 'PAL.5'
            }
            B = @{
                File = 'powerbi-published-to-web'
                Id = 'PPW.1'
            }
            Name = 'Published to the web: findings of the rule on the Action list against Published to web (one finding for each item)'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.6'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'shared-to-org'
            }
            Name = 'Shared with the organisation: Overview against the status topic shared-to-org'
        }
        @{
            A = @{
                File = 'powerbi-shared-to-org'
                Id = 'PSO.1'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'shared-to-org'
            }
            Name = 'Shared with the organisation: Shared page against the status topic'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.6'
            }
            B = @{
                File = 'powerbi-shared-to-org'
                Id = 'PSO.1'
            }
            Name = 'Shared with the organisation: Overview against the Shared page'
        }
        @{
            A = @{
                File = 'powerbi-action-list'
                Id = 'PAL.7'
            }
            B = @{
                File = 'powerbi-shared-to-org'
                Id = 'PSO.1'
            }
            Name = 'Shared with the organisation: findings of the rule on the Action list against the Shared page (one finding for each item)'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.7'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'actions'
            }
            Name = 'Open findings: Overview against the status topic actions'
        }
        @{
            A = @{
                File = 'powerbi-action-list'
                Id = 'PAL.1'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'actions'
            }
            Name = 'Open findings: Action list against the status topic actions'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.7'
            }
            B = @{
                File = 'powerbi-action-list'
                Id = 'PAL.1'
            }
            Name = 'Open findings: Overview against the Action list'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.11'
            }
            B = @{
                File = 'powerbi-action-list'
                Id = 'PAL.2'
            }
            Name = 'Priority 1 findings: Overview against the Action list'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.8'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'not-placed'
            }
            Name = 'Shared items with no known workspace: Overview against the status topic not-placed'
        }
        @{
            A = @{
                File = 'powerbi-not-placed'
                Id = 'PNP.1'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'not-placed'
            }
            Name = 'Shared items with no known workspace: Not placed against the status topic not-placed'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.8'
            }
            B = @{
                File = 'powerbi-not-placed'
                Id = 'PNP.1'
            }
            Name = 'Shared items with no known workspace: Overview against Not placed'
        }
        @{
            A = @{
                File = 'powerbi-published-to-web'
                Id = 'PPW.8'
            }
            B = @{
                File = 'powerbi-not-placed'
                Id = 'PNP.2'
            }
            Name = 'Public items with no known workspace: Published to web against Not placed'
        }
        @{
            A = @{
                File = 'powerbi-shared-to-org'
                Id = 'PSO.8'
            }
            B = @{
                File = 'powerbi-not-placed'
                Id = 'PNP.3'
            }
            Name = 'Organisation items with no known workspace: Shared page against Not placed'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.12'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'capacities'
            }
            Name = 'Capacities: Overview against the status topic capacities'
        }
        @{
            A = @{
                File = 'powerbi-capacities'
                Id = 'PCA.1'
            }
            B = @{
                StatusView = 'PowerBi_Status'
                Topic = 'capacities'
            }
            Name = 'Capacities: Capacities against the status topic capacities'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.12'
            }
            B = @{
                File = 'powerbi-capacities'
                Id = 'PCA.1'
            }
            Name = 'Capacities: Overview against Capacities'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.10'
            }
            B = @{
                File = 'powerbi-action-list'
                Id = 'PAL.9'
            }
            Name = 'Workspaces with no active owner: Overview against the Action list'
        }
        @{
            A = @{
                File = 'powerbi-workspaces'
                Id = 'PWS.5'
            }
            B = @{
                File = 'powerbi-action-list'
                Id = 'PAL.9'
            }
            Name = 'Workspaces with no active owner: Workspaces against the Action list'
        }
        @{
            A = @{
                File = 'powerbi-overview'
                Id = 'PBO.9'
            }
            B = @{
                File = 'powerbi-action-list'
                Id = 'PAL.6'
            }
            Name = 'Public links with an owner who is not active: Overview against the Action list'
        }
        @{
            A = @{
                File = 'powerbi-published-to-web'
                Id = 'PPW.9'
            }
            B = @{
                File = 'powerbi-action-list'
                Id = 'PAL.6'
            }
            Name = 'Public links with an owner who is not active: Published to web against the Action list'
        }
        @{
            A = @{
                File = 'powerbi-shared-to-org'
                Id = 'PSO.9'
            }
            B = @{
                File = 'powerbi-action-list'
                Id = 'PAL.8'
            }
            Name = 'Organisation links with an owner who is not active: Shared page against the Action list'
        }
        @{
            A = @{
                File = 'powerbi-about'
                Id = 'PAB.1'
            }
            B = @{
                StatusView = 'PowerBi_Status'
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
            File = 'powerbi-overview'
            Parent = 'PBO.1'
            Parts = @(
                'PBO.2'
                'PBO.3'
            )
            Says = 'Workspaces scanned = personal + other'
        }
        @{
            File = 'powerbi-overview'
            Parent = 'PBO.1'
            Parts = @()
            PartsOfChart = 'PBO.13'
            Says = 'Workspaces scanned = the bars of the chart by kind'
        }
        @{
            File = 'powerbi-action-list'
            Parent = 'PAL.1'
            Parts = @(
                'PAL.2'
                'PAL.3'
                'PAL.4'
            )
            Says = 'Open findings = priority 1 + priority 2 + priority 3'
        }
        @{
            File = 'powerbi-action-list'
            Parent = 'PAL.1'
            Parts = @(
                'PAL.5'
                'PAL.6'
                'PAL.7'
                'PAL.8'
                'PAL.9'
            )
            Says = 'Open findings = the five rules of the pack (published to the web + public link owner + shared to the organisation + organisation link owner + workspace with no active owner)'
        }
        @{
            File = 'powerbi-action-list'
            Parent = 'PAL.1'
            Parts = @()
            PartsOfChart = 'PAL.13'
            Says = 'Open findings = the bars of the chart by kind of object and priority'
        }
        @{
            File = 'powerbi-action-list'
            Parent = 'PAL.1'
            Parts = @()
            PartsOfChart = 'PAL.14'
            Says = 'Open findings = the bars of the chart by rule'
        }
        @{
            File = 'powerbi-published-to-web'
            Parent = 'PPW.1'
            Parts = @(
                'PPW.3'
                'PPW.4'
                'PPW.5'
                'PPW.6'
                'PPW.7'
            )
            Says = 'Items published to the web = link owner active + disabled + gone + guest + application or group (an item with several link owners would be counted under each state)'
        }
        @{
            File = 'powerbi-published-to-web'
            Parent = 'PPW.1'
            Parts = @(
                'PPW.8'
                'PPW.10'
                'PPW.11'
            )
            Says = 'Items published to the web = no known workspace + in a shared workspace + in a personal workspace'
        }
        @{
            File = 'powerbi-published-to-web'
            Parent = 'PPW.2'
            Parts = @()
            PartsOfChart = 'PPW.13'
            Says = 'Link owners listed = the bars of the chart by state of the link owner'
        }
        @{
            File = 'powerbi-published-to-web'
            Parent = 'PPW.2'
            Parts = @()
            PartsOfChart = 'PPW.14'
            Says = 'Link owners listed = the bars of the chart by kind of item'
        }
        @{
            File = 'powerbi-published-to-web'
            Parent = 'PPW.2'
            Parts = @()
            PartsOfChart = 'PPW.15'
            Says = 'Link owners listed = the bars of the chart by workspace'
        }
        @{
            File = 'powerbi-shared-to-org'
            Parent = 'PSO.1'
            Parts = @(
                'PSO.3'
                'PSO.4'
                'PSO.5'
                'PSO.6'
                'PSO.7'
            )
            Says = 'Items shared with the organisation = link owner active + disabled + gone + guest + application or group (an item with several link owners would be counted under each state)'
        }
        @{
            File = 'powerbi-shared-to-org'
            Parent = 'PSO.1'
            Parts = @(
                'PSO.8'
                'PSO.10'
                'PSO.11'
            )
            Says = 'Items shared with the organisation = no known workspace + in a shared workspace + in a personal workspace'
        }
        @{
            File = 'powerbi-shared-to-org'
            Parent = 'PSO.2'
            Parts = @()
            PartsOfChart = 'PSO.13'
            Says = 'Link owners listed = the bars of the chart by state of the link owner'
        }
        @{
            File = 'powerbi-shared-to-org'
            Parent = 'PSO.2'
            Parts = @()
            PartsOfChart = 'PSO.14'
            Says = 'Link owners listed = the bars of the chart by kind of item'
        }
        @{
            File = 'powerbi-shared-to-org'
            Parent = 'PSO.2'
            Parts = @()
            PartsOfChart = 'PSO.15'
            Says = 'Link owners listed = the bars of the chart by workspace'
        }
        @{
            File = 'powerbi-workspaces'
            Parent = 'PWS.1'
            Parts = @(
                'PWS.2'
                'PWS.3'
                'PWS.4'
            )
            Says = 'Workspaces scanned = shared + personal + other kinds'
        }
        @{
            File = 'powerbi-workspaces'
            Parent = 'PWS.1'
            Parts = @()
            PartsOfChart = 'PWS.9'
            Says = 'Workspaces scanned = the bars of the chart by kind'
        }
        @{
            File = 'powerbi-workspaces'
            Parent = 'PWS.1'
            Parts = @()
            PartsOfChart = 'PWS.10'
            Says = 'Workspaces scanned = the bars of the chart by state'
        }
        @{
            File = 'powerbi-workspaces'
            Parent = 'PWS.1'
            Parts = @()
            PartsOfChart = 'PWS.11'
            Says = 'Workspaces scanned = the bars of the chart by capacity'
        }
        @{
            File = 'powerbi-not-placed'
            Parent = 'PNP.1'
            Parts = @(
                'PNP.2'
                'PNP.3'
            )
            Says = 'Shared items with no known workspace = public + organisation (counted apart, as the engine counts them)'
        }
        @{
            File = 'powerbi-capacities'
            Parent = 'PCA.5'
            Parts = @(
                'PCA.2'
                'PCA.3'
            )
            Says = 'Workspaces scanned = on a dedicated capacity + not on one'
        }
        @{
            File = 'powerbi-capacities'
            Parent = 'PCA.5'
            Parts = @()
            PartsOfChart = 'PCA.9'
            Says = 'Workspaces scanned = the bars of the chart by capacity'
        }
        @{
            File = 'powerbi-capacities'
            Parent = 'PCA.5'
            Parts = @()
            PartsOfChart = 'PCA.10'
            Says = 'Workspaces scanned = the bars of the chart by capacity size'
        }
        @{
            File = 'powerbi-capacities'
            Parent = 'PCA.5'
            Parts = @()
            PartsOfChart = 'PCA.11'
            Says = 'Workspaces scanned = the bars of the chart by state of the capacity'
        }
        @{
            File = 'powerbi-indicators'
            Parent = 'PIN.1'
            Parts = @(
                'PIN.2'
                'PIN.3'
                'PIN.4'
            )
            Says = 'Rules = on + only observed + off (the engines three modes)'
        }
        @{
            File = 'powerbi-indicators'
            Parent = 'PIN.1'
            Parts = @(
                'PIN.5'
                'PIN.6'
            )
            Says = 'Rules = with a setup row + at their default'
        }
    )
}
