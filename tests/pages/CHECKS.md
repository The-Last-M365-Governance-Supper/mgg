# Checks of the generated pages: identity, powerbi, service, mailboxes, rooms

For each pack there are two data files: `<pack>.checks.psd1` (figures that must agree, and two rules) and `<pack>.expected.psd1` (what a visual must say when one feed is missing). The generator does not read them. They are written for a test: for each entry, run the query of the named panel on a demo store (every filter on All, the default state) and compare as described below. A failing entry names the page and the tile.

Pages are named by their page name (`identity-overview` is the page "Overview" of the pack `identity`; the pack file lists its pages in the order of the side rail). `Id` is the Id of a visual on that page in the pack definition file (`IOV.8`). Where a page name and an Id cannot be found, the entry is stale and the test should fail.

## Sums

Entry: `File` (page), `Parent` (Id of a tile), `Parts` (Ids of tiles) or `PartsOfChart` (Id of a bar chart), `Says` (the sentence a reader would say).

Must equal: the figure of the parent tile equals the sum of the figures of the part tiles, or the sum of the bars of the named chart (the last column of the chart query). A breakdown next to its total has to add up on screen; a reader adds the parts and compares. A part that is "not known" or "no recent use" is a part like any other, so nothing is left out of the total. A difference of 0.5 or more fails (money and counts are whole numbers; a small tolerance covers rounding of a percent). A tile that shows words (its source is not collected, or "No device data") has no number: leave it out of the sum, name it, and report the entry as partly compared, not as a failure.

## Equal

Entry: `Name`, `A`, `B`. Each side is one of three forms.

- `@{ File = ...; Id = ... }`: the figure of that tile.
- `@{ StatusView = ...; Topic = ... }`: the figure the pack status view holds for that topic (column `Figure`, the one number in the engine's sentence).
- `@{ Sum = @( ... ) }`: the figures of several tiles added together (used on the first side only).

Must equal: A and B give the same number (two dates are compared as text). The same fact appears on two pages, or on a page and in the engine's own sentence, and a reader who sees two numbers stops trusting both. A side that names a page of another pack (the Home page, `home-overview`) is compared only when that pack's pages are generated too; otherwise report the entry as not compared.

## Rules

Entry: `Check` (a name) and `Says`.

- `NoViewTwice`: no generated query names one view twice. SQLite expands a view once per mention and then fails where other versions run (no such table, or nested too deep); the rule holds for every view, so the test needs no list of views known to fail.
- `NeedNotOnOwnView`: a Needs entry never looks at the view its own tile, table, strip or chart reads, because the generated query would then name that view twice. A need reads the setup table, the basis row or the status view instead.

## Expected (files `<pack>.expected.psd1`)

One entry per visual, per feed the visual rests on and per feed state: `Pack`, `Page` (the topic of the page, as in the dashboard uid), `VisualId`, `Feed`, `FeedState` (`never`: the feed was never attempted; `failed`: it only has failed loads) and `Expected`. Every other feed of the pack is read in full. `Expected` is what the visual says when that one feed is not read: `figure` (the figure, no mark, because the figure does not rest on that feed), `words` (short words such as "Not collected" for a tile, no rows and a title ending "not collected" for a table or chart, because the figure rests wholly on that feed) or `figure-partial` (the figure stays and its title starts with "partial", or ends with "partly collected" for a table or chart, because the feed is one of several the figure rests on, so the figure is a lower bound).

An entry may carry `Ideal`: what the visual should say if the engine could name the feeds of a figure column by column. The generator judges on the feeds of the whole view a figure reads, so the state shown is `Expected` and `Ideal` is given only where the two differ. Every such difference is an over-marking: the page says more (words, or the partial mark) than the figure needs, never less.

A test makes the feed never attempted, then failed, on a copy of a demo store, rebuilds the kept results, generates or reads the pages, runs the panel and compares. A page that needs something chosen is judged after the first key its variable offers.

## How a test could run them

1. Generate the pages of the pack from its definition file on a demo store.
2. For each Sums and Equal entry, run the panel queries of the named Ids with all filters on All and compare.
3. For the two Rules, scan every generated query and every Needs entry.
4. For each Expected entry, make the feed missing on a copy of the store, rebuild the kept results, run the panel and compare the class of what it says (figure, words, figure-partial) with `Expected`.
