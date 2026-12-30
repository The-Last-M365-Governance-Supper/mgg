# The store provider contract, version 1 (DESIGN.md section 4a). Data, no code: Mgg.Store.psm1 reads it to forward calls, tests read it to check
# a provider, docs say what it means. A provider is a .psm1 module that exports every name under Required (same parameters, same results,
# same errors as the built-in SQLite provider src\lib\providers\Mgg.Store.Sqlite.psm1, which is the reference).
@{
    Version  = 1
    Required = @{
        'Lifecycle' = @('Open-MggStore', 'Close-MggStore', 'Open-MggReadStore', 'Lock-MggStore', 'Test-MggStoreLocked', 'Get-MggStoreInfo', 'Test-MggStoreBusy', 'Initialize-MggSchema', 'Use-MggTransaction')
        'Feeds and loads' = @('Register-MggFeed', 'Get-MggFeed', 'Set-MggFeed', 'Start-MggLoad', 'Complete-MggLoad', 'Get-MggFeedTable', 'Get-MggLoadList', 'Get-MggNewestLoadStart', 'Get-MggLoadStartByFeed', 'Get-MggFreshness', 'Move-MggTable')
        'Rows: sink, current views, purge, indexes' = @('Write-MggRows', 'Update-MggCurrentView', 'Remove-MggOldLoads', 'Write-MggHttpMinute', 'Sync-MggIndexes', 'Get-MggLoadRange', 'Get-MggRowReader', 'Initialize-MggLandingTable', 'Test-MggLandingPlaceholder')
        'Visit items' = @('Sync-MggVisitItems', 'Get-MggDueVisitItems', 'Set-MggVisitItem', 'Reset-MggVisitItems', 'Get-MggVisitNextDue', 'Get-MggVisitItemCount', 'Get-MggVisitItemList', 'Set-MggVisitDueNow')
        'Meta and operator state' = @('Get-MggMeta', 'Set-MggMeta', 'Remove-MggMeta', 'Get-MggMetaList', 'Get-MggRunRequest', 'Set-MggRunRequest', 'Remove-MggRunRequest', 'Get-MggFeedSetting', 'Set-MggFeedSetting', 'Get-MggFeedState', 'Set-MggFeedState', 'Clear-MggFeedState')
        'Catalogue' = @('Test-MggObject', 'Get-MggTableColumns', 'Get-MggTableList', 'Get-MggRowCount', 'Assert-MggReadable')
        'Publish bookkeeping' = @('Get-MggPublish', 'Set-MggPublishPending', 'Add-MggPublishPending', 'Set-MggPublishComplete', 'Set-MggPublishFailed', 'Set-MggPublishSuperseded', 'Get-MggPublishOwedLoad')
        'Setup rows and tables' = @('Get-MggSetupRow', 'Get-MggSetupSource', 'Test-MggSetupRow', 'Add-MggSetupRow', 'Set-MggSetupEnabled', 'Sync-MggSetupRows', 'New-MggSetupTable', 'Initialize-MggSetupTable', 'Get-MggUnlistedSetupKey', 'Get-MggKeyProfile', 'Get-MggColumnProfile', 'Remove-MggSetupRow', 'Get-MggSetupTableRow', 'Set-MggSetupTableRow', 'Set-MggSetupTableStamp')
        'Generated views' = @('Set-MggPivotView', 'Set-MggDimensionView', 'Set-MggDimensionRules', 'Remove-MggView', 'Get-MggContractCandidate', 'Set-MggContractView', 'Set-MggContractList')
        'Kept results' = @('Set-MggKeptDefinition', 'Get-MggKeptResult', 'Get-MggKeptAfterLoad', 'Initialize-MggKeptView', 'Remove-MggKept', 'Invoke-MggKeptBuild', 'Invoke-MggKeptSwap', 'Set-MggKeptBuilt', 'Set-MggKeptError')
        'Findings loop' = @('Set-MggFindingViews', 'Get-MggFindingSetting', 'Get-MggFindingPack', 'Update-MggFindingHistory')
        'What a figure rests on' = @('Set-MggBasis')
        'Operator SQL' = @('Invoke-MggKeysQuery', 'Install-MggViewText')
    }
    # Offered when the provider has them; the engine never calls them. Raw access (tests, the operator) and the text of the generated statements (tests, docs).
    # Get-MggLoadSummary is the one the console calls (pipeline operating numbers, run history, loads per host): when a provider lacks it the console sums Get-MggLoadList instead, slower and capped.
    # Get-MggHttpSummary (-Kind Connector | Hour | Minute | Event, -Hours) is the one the console's Throttling tab calls: without it the tab says "not available with this store provider".
    # Get-MggViewRows (-View, -Where column->value, -OrderBy, -Limit) is the one the notification engine (Mgg.Notify.psm1) reads a named view with: without it a notification run says so and stops.
    # Invoke-MggStoreCheckpoint (-Mode Passive | Truncate) folds the write-ahead log into the file; the runner asks for a passive one between feeds, a provider without a log has none.
    # Set-MggStoreAtRest leaves the store as one self-contained file a reader can open (called at the end of a pass, an install, a demo build, the console's exit); a provider without it has nothing to do.
    # Save-MggNotifyState and Add-MggNotifySent are the only writes of the notification command (the notice ledger, the run record, the sent-log of the optional sender); the tables are read with Get-MggViewRows.
    # Register-MggHost, Get-MggHost, Set-MggHost keep the list of hosts and which of them may collect (the runner and the console call them): a provider without them
    # has no host list, every host may run, and the console says so.
    Optional = @('Invoke-MggQuery', 'Invoke-MggNonQuery', 'Get-MggStoreSql', 'Get-MggCurrentViewSql', 'Get-MggPurgeSql', 'Get-MggPreviousRowSql', 'Get-MggIndexSql', 'Get-MggLoadSummary', 'Get-MggHttpSummary', 'Register-MggHost', 'Get-MggHost', 'Set-MggHost', 'Get-MggPlaceholderViewSql', 'Get-MggPivotViewSql', 'Get-MggDimViewSql', 'Get-MggContractViewSql', 'Get-MggContractListSql', 'Get-MggViewRows', 'Invoke-MggStoreCheckpoint', 'Set-MggStoreAtRest', 'Save-MggNotifyState', 'Add-MggNotifySent')
    # Not part of a provider: no SQL in them. Mgg.StoreCommon.psm1 has them once; Mgg.Store.psm1 exports them; a provider may import that module.
    Neutral  = @('Get-MggHostName', 'Get-MggStoreConstant', 'Merge-MggSetting', 'ConvertFrom-MggIndexText', 'ConvertTo-MggIndexText', 'Get-MggPlaceholderKey', 'Get-MggKeptStamp', 'ConvertFrom-MggKeptIndexText', 'ConvertTo-MggKeptIndexText', 'Get-MggContract')
}
