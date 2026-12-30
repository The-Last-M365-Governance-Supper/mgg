# The named filter states of the page-definition tests (docs\page-definition.md). Every generator's test reads this file, so all of them test the identical cases.
# Resolved against a definition and a store by tools\lib\PageDefStates.ps1; a state that does not apply to a page (no filter, or no chained filter) is skipped for that page.
@{
    Format     = 1
    NoMatchKey = '(no such key)'
    States = @(
        @{ Name = 'none';    Pick = '';               What = 'nothing chosen: every filter on All' }
        @{ Name = 'one';     Pick = 'FirstKey';       What = "the first key, in the dimension's own order (label, then key, ordinal), of the page's first filter" }
        @{ Name = 'nothing'; Pick = 'NoMatch';        What = "a key that is in no row, on the page's first filter: no row of any filtered view matches" }
        @{ Name = 'chained'; Pick = 'ParentAndChild'; What = 'on a page with a chained filter: the first parent that has children, and its first child' }
    )
}
