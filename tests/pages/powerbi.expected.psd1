# Expected state of every figure of the pack's pages when one feed is never attempted or failed. Expected: figure (no mark), words (the visual says words and draws no figure), figure-partial (figure with the partial mark). Ideal is given only where the generator cannot express the decision exactly and shows the other state.
@{
    Format = 1
    Entries = @(
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.1'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.1'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.1'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.1'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.1'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.1'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.12'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.12'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.12'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.12'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.12'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.12'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.12'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.12'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.13'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.13'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.13'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.13'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.13'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.13'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.13'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.13'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.14'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.14'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.14'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.14'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.14'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.14'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.14'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.14'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.15'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.15'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.15'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.15'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.15'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.15'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.15'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.15'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.2'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.2'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.2'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.2'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.2'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.2'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.2'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.2'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.3'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.3'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.3'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.3'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.3'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.3'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.3'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.3'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.4'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.4'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.4'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.4'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.4'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.4'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.5'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.5'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.5'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.5'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.5'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.5'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.6'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.6'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.6'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.6'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.6'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.6'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.7'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.7'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.7'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.7'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.7'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.7'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.8'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.8'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.8'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.8'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.8'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.8'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.8'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.8'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.9'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.9'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.9'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.9'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.9'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.9'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.9'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'actions'; VisualId = 'PAL.9'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.1'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.1'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.1'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.1'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.10'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.10'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.10'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.10'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.10'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.10'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.10'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.10'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.11'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.11'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.11'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.11'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.11'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.11'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.11'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.11'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.12'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.12'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.12'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.12'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.12'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.12'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.12'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.12'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.13'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.13'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.13'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.13'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.14'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.14'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.14'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.14'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.14'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.14'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.14'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.14'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.15'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.15'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.15'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.15'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.15'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.15'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.15'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.15'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.16'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.16'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.16'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.16'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.16'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.16'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.16'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.16'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.2'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.2'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.2'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.2'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.3'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.3'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.3'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.3'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.4'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.4'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.4'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.4'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.5'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.5'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.5'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.5'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.5'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.5'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.6'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.6'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.6'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.6'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.6'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.6'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.7'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.7'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.7'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.7'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.7'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.7'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.8'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.8'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.8'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.8'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.8'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.8'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.8'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.8'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.9'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.9'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.9'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.9'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.9'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.9'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.9'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'overview'; VisualId = 'PBO.9'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.1'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.1'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.1'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.1'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.1'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.1'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.10'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.10'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.10'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.10'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.11'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.11'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.11'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.11'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.12'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.12'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.12'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.12'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.13'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.13'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.13'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.13'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.2'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.2'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.2'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.2'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.3'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.3'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.3'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.3'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.4'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.4'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.4'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.4'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.5'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.5'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.5'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.5'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.6'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.6'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.6'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.6'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.6'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.6'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.7'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.7'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.7'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.7'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.7'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.7'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.8'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.8'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.8'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.8'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.9'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.9'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.9'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'capacities'; VisualId = 'PCA.9'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.1'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.1'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.1'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.1'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.1'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.1'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.2'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.2'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.2'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.2'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.3'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.3'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.3'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.3'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.4'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.4'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.4'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.4'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.4'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.4'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'export'; VisualId = 'PEX.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.1'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.1'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.1'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.1'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.1'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.1'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.2'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.2'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.2'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.2'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.2'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.2'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.2'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.2'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.3'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.3'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.3'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.3'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.3'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.3'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.3'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.3'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.4'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.4'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.4'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.4'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.4'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.4'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.5'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.5'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.5'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.5'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.5'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.5'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.6'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.6'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.6'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.6'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.6'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.6'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.7'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.7'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.7'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.7'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.7'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.7'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'not-placed'; VisualId = 'PNP.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.1'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.1'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.1'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.1'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.1'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.1'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.10'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.10'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.10'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.10'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.10'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.10'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.10'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.10'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.11'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.11'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.11'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.11'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.11'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.11'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.11'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.11'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.12'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.12'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.12'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.12'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.12'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.12'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.12'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.12'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.13'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.13'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.13'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.13'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.13'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.13'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.13'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.13'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.14'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.14'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.14'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.14'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.14'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.14'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.14'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.14'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.15'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.15'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.15'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.15'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.15'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.15'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.15'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.15'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.16'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.16'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.16'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.16'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.16'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.16'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.16'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.16'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.17'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.17'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.17'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.17'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.17'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.17'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.17'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.17'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.17'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.17'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.2'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.2'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.2'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.2'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.2'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.2'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.2'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.2'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.3'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.3'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.3'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.3'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.3'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.3'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.3'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.3'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.4'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.4'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.4'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.4'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.4'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.4'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.5'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.5'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.5'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.5'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.5'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.5'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.6'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.6'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.6'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.6'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.6'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.6'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.7'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.7'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.7'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.7'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.7'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.7'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.8'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.8'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.8'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.8'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.8'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.8'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.8'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.8'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.9'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.9'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.9'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.9'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.9'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.9'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.9'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'published-to-web'; VisualId = 'PPW.9'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.1'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.1'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.1'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.1'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.1'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.1'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.1'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.10'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.10'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.10'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.10'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.10'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.10'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.10'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.10'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.11'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.11'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.11'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.11'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.11'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.11'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.11'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.11'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.12'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.12'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.12'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.12'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.12'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.12'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.12'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.12'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.13'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.13'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.13'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.13'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.13'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.13'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.13'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.13'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.14'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.14'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.14'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.14'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.14'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.14'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.14'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.14'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.14'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.14'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.15'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.15'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.15'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.15'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.15'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.15'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.15'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.15'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.15'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.15'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.16'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.16'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.16'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.16'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.16'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.16'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.16'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.16'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.16'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.16'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.17'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.17'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.17'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.17'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.17'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.17'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.17'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.17'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.17'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.17'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.2'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.2'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.2'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.2'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.2'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.2'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.2'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.2'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.3'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.3'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.3'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.3'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.3'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.3'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.3'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.3'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.4'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.4'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.4'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.4'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.4'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.4'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.5'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.5'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.5'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.5'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.5'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.5'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.6'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.6'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.6'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.6'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.6'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.6'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.6'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.7'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.7'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.7'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.7'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.7'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.7'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.7'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.8'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.8'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.8'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.8'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.8'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.8'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.8'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.8'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.9'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.9'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.9'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.9'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.9'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.9'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.9'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'shared-to-org'; VisualId = 'PSO.9'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.1'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.1'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.1'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.1'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.2'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.2'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.2'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.2'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.2'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.2'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.2'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.2'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.3'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.3'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.3'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.3'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.4'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.4'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.4'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.4'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.4'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.4'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.4'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.5'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.5'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.6'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.6'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.7'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.7'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.7'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.7'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.8'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.8'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.8'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.8'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.8'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.8'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words'; Ideal = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.8'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.8'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.9'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.9'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.9'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.9'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.9'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.9'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.9'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspace-file'; VisualId = 'PWF.9'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.1'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.1'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.1'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.1'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.1'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.1'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.10'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.10'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.10'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.10'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.10'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.10'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.11'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.11'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial'; Ideal = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.11'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.11'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.11'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.11'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.12'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.12'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.12'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.12'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.12'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.12'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.12'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.12'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.12'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.12'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.13'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.13'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.13'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.13'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure-partial' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.13'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.13'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.2'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.2'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.2'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.2'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.2'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.2'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.3'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.3'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.3'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.3'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.3'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.3'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.4'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.4'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.4'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.4'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.4'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.4'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.5'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.5'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.5'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.5'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.5'; Feed = 'powerbi-published-to-web'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.5'; Feed = 'powerbi-published-to-web'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.5'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.5'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.5'; Feed = 'powerbi-shared-to-org'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.6'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.6'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.6'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.6'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.6'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.6'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.7'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.7'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.7'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.7'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.7'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.7'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.8'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.8'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.8'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.8'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.8'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.8'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.9'; Feed = 'graph-users'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.9'; Feed = 'graph-users'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.9'; Feed = 'powerbi-capacities'; FeedState = 'never'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.9'; Feed = 'powerbi-capacities'; FeedState = 'failed'; Expected = 'figure' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.9'; Feed = 'powerbi-scan'; FeedState = 'never'; Expected = 'words' }
        @{ Pack = 'powerbi'; Page = 'workspaces'; VisualId = 'PWS.9'; Feed = 'powerbi-scan'; FeedState = 'failed'; Expected = 'words' }
    )
}

