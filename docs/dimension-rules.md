# Dimension rules

A report often has to say which department, company, cost centre or country an object belongs to. Which column carries that, and how its values map to a name, is different for every customer, so the engine does not know any of it. You describe it in a file; the engine turns it into one view per table. Nothing here is built into the product: you choose how many dimensions there are and what they are called.

The file is `config\dimension-rules.json` (not committed). Copy `config\dimension-rules.example.json` and change it. The path can be set with `paths.dimensionRules` in `config\mgg.json` (relative to the config file). **If the file does not exist the feature is off and nothing is created.**

## What you get

For an object with `"table": "Exo_Mailbox"` the runner creates the view `Exo_Mailbox_Dim` at the end of every pass: every row of `Exo_Mailbox_Current`, plus for each dimension you define two columns:

- `<Name>`: the result (for a dimension called `Entity`, the column `Entity`);
- `<Name>Rule`: which rule gave it, for example `2: Department like FIN%`, so a report can show how sure the assignment is. NULL when no rule matched and the default was used.

## The file

```json
{
  "objects": [
    {
      "name": "mailbox",
      "table": "Exo_Mailbox",
      "dimensions": [
        {
          "name": "Entity",
          "rules": [
            { "column": "CustomAttribute5", "lookup": "costcodes" },
            { "column": "Department", "like": "FIN%", "value": "Contoso Finance" },
            { "column": "Company", "equals": "Contoso Retail", "value": "Contoso Retail" },
            { "column": "Department", "asIs": true }
          ]
        },
        {
          "name": "Country",
          "default": "Unknown",
          "rules": [ { "column": "CountryOrRegion", "lookup": "countries" } ]
        }
      ]
    }
  ],
  "lookups": {
    "costcodes": [
      { "key": "CC-1001", "value": "Contoso Finance" },
      { "key": "CC-2001", "value": "Contoso Retail" }
    ],
    "countries": [
      { "key": "Netherlands", "value": "NL" },
      { "key": "Germany", "value": "DE" }
    ]
  }
}
```

- **object**: `name` (your label), `table` (a landing table such as `Exo_Mailbox`; one object per table) and `dimensions`.
- **dimension**: `name` (letters, digits and `_`, starting with a letter; it becomes the column name, and `<name>Rule` becomes the second column), `rules` and an optional `default`. The default is the result when no rule matches (text; if you leave it out it is `Unassigned`; `"default": null` gives NULL).
- **rules**: in order, **the first rule that matches wins**. "Try CustomAttribute5, else Department" is two rules in that order. Each rule has `column` and exactly one of:
  - `like` with `value`: a SQL LIKE pattern (`%` any text, `_` one character). Not case-sensitive for plain letters.
  - `equals` with `value`: the whole column value must be equal. Case does not matter.
  - `lookup`: the name of a list under `lookups`. The column value is searched in the list's `key`s (case does not matter); the result is that entry's `value`. No entry, no match: the next rule is tried.
  - `asIs: true`: the column value itself, trimmed, is the result. Empty or blank values do not match.
- **lookups**: named lists of `{ "key": ..., "value": ... }`. A key may appear once per list.

A NULL or blank column never matches `like`, `equals`, `lookup` or `asIs`. Dimensions do not depend on each other: two dimensions may read the same column, each through its own lookup (a cost code to an entity, and the same cost code to a group).

## What happens when something is missing

The rules are read again at every pass, so the view follows both the file and the data.

- The table has not landed yet: no view, one `WARN dimension` line. It appears when the table does.
- A rule's column is not in the table (yet): that rule is skipped, one `WARN` line; the other rules still work and keep their numbers.
- A dimension is called like a column the table already has (or `<name>Rule` is): that dimension is skipped with a `WARN`. Rename it.
- A table that you take out of the file: its `_Dim` view is dropped.

## Mistakes in the file

A file that is not valid is refused as a whole with a message that says where, for example `objects[1] (mailbox), dimension Entity, rules[2]: exactly one of like, equals, lookup, asIs is needed (found none)`. The run logs `ERROR dimension`, the exit code is 1, and the previous rules and views stay as they were. Checked: JSON syntax, unknown keys, one kind per rule, lookups that are not defined, duplicate names, and that every object, table, column, dimension and lookup name is a plain name. Values (patterns, results, keys) can hold any text; they are stored as data.

## Where the rules are kept

Every load copies the file into the tables `DimObject`, `DimDimension`, `DimRule` and `DimLookup` of the database (a full replace), so the setup can be inspected with SQL. Edit the file, not the tables: the next pass overwrites them.
