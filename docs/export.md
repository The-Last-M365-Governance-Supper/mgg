# Flat export to CSV

Writes any view or table of the store to a CSV file, for Excel or for a tool that reads files. It is the same data the
reports read, with nothing added: `Entra_User_Current` gives the users of the newest complete load, `Spo_SitePropertyBag_Wide`
gives the wide property bag, a `<Table>_Dim` view gives the dimension columns.

```
pwsh -NoProfile -File src\Export-MggView.ps1 -View Entra_User_Current
pwsh -NoProfile -File src\Export-MggView.ps1 -View Exo_Mailbox_Current -Columns UserPrincipalName,PrimarySmtpAddress -MaxRows 1000 -OutFile C:\Reports\mailboxes.csv
```

| Parameter | |
|---|---|
| `-ConfigPath` | the runner's config file; default `config\mgg.json`. Only `database`, `paths.driver`, `paths.logs` and `paths.exports` are read. |
| `-View <name>[,<name>...]` | a table or view of the store, any letter case. A plain identifier (letters, digits, underscore), and it must exist. A list (`-View A,B,C`) exports each one to a file of its own in the same process (see "Several views in one process"). |
| `-Columns a,b,c` | optional: these columns, in this order. Each one is a plain identifier and must be a column of the view. Default: all columns. |
| `-MaxRows <n>` | optional: write at most `n` data rows. The log line says when more rows were left out. 0 or absent: all rows. |
| `-OutDir <folder>` | optional: the folder for the files of one or more views, named `<View>-<yyyyMMdd-HHmmss>.csv`. Default: `paths.exports`. Not together with `-OutFile`. |
| `-OutFile <path>` | optional, one view only (several views and `-OutFile`: exit 2). Default: `<config dir>\exports\<View>-<yyyyMMdd-HHmmss>.csv` (`paths.exports` in the config moves the folder). An existing file of that name is replaced when the export is complete. |
| `-NeutraliseFormulas` | optional: text that begins with `=`, `+`, `-` or `@` gets a leading apostrophe, so Excel cannot run it as a formula. Off by default because it changes the data (a phone number `+49 ...` becomes `'+49 ...`). Use it when the file goes to people who open it in Excel and the data holds text that other people typed, such as display names. |

There is no `-Where`: the command line never turns into SQL. The names are checked against the store's own list of tables,
views and columns, and only the names found there go into the query. To export a subset of rows, make a view for it (setup
tables and generated views are how the engine does that) or filter in the spreadsheet.

## The file

- UTF-8 **with** a byte order mark, so Excel reads accented and non-Latin text correctly. CRLF line ends. The first line is the header.
- A field is in double quotes when it holds a comma, a double quote or a line break, or starts or ends with a space; a quote inside is doubled (RFC 4180).
- NULL is an empty field. Numbers are written with a dot, without thousands separators. Dates are what the store holds, ISO 8601 text with `Z` (`2025-01-31T08:00:00Z`); the export does not convert them to a locale date. (Excel may still show such text as a date; use the text import wizard if you need it untouched.)
- The rows are streamed from the database to the file: a million rows do not sit in memory.
- The file is written under a temporary name in the same folder (`.<name>.<random>.tmp`) and renamed when it is complete. A failed export leaves no half file and does not touch an earlier file of the same name.

## A whole pack: one folder of files for a report

A report needs many views. One command writes all of them, one CSV file per view, into one folder:

```
pwsh -NoProfile -File src\Export-MggView.ps1 -Pack licences -OutDir C:\Reports\licences
pwsh -NoProfile -File src\Export-MggView.ps1 -Pack licences -OutDir C:\Reports\licences -SkipUnreadable
```

| Parameter | |
|---|---|
| `-Pack <name>` | a report pack: a folder under `reports\` that has a `views.sql` (`paths.reports` in the config moves it). Checked against the folders found there; anything else is refused with exit code 2 and nothing is written. |
| `-OutDir <folder>` | the folder for the files. Created when it does not exist. Required with `-Pack`: without it the command ends with exit code 2 and a message, and never asks for it (an unattended export cannot wait for an answer). |
| `-SkipUnreadable` | optional. By default a view that cannot be read fails the whole export and the message names the view. With this switch the view is left out and the manifest lists it under `skipped` with the reason. |
| `-ConfigPath`, `-NeutraliseFormulas` | as for a single view. |

**What goes into the folder.** One file per view of the pack's `views.sql` that the store holds, named after the view exactly as the pack declares it (`Licence_Seat.csv`), and one file per engine view that exists in the store: `Mgg_Action`, `Mgg_Ownership`, `Mgg_ObjectEntity`, `Mgg_PackFreshness`, `Mgg_Product`. `Mgg_Export.csv` is one more file: one row with `Pack`, `EngineVersion`, `ExportShape`, `ExportedUtc` and `DemoStore` (1, 0, or empty when not known), for a report that reads CSV files only. A view the store holds is always written, with a header line only when it has no rows. A view the pack declares that the store does not hold is not written; the manifest lists it under `notInStore`. Each file is exactly the file `-View <name>` makes (same encoding, line ends and quoting, byte for byte), and the same `-NeutraliseFormulas` choice applies to all of them.

**Safe to point a report at.** The files are first written into a temporary folder next to `-OutDir` (`.<folder>.<random>.tmp`). Only when every view has been exported are they moved into `-OutDir`, the manifest last, and files that the previous manifest listed and the new one does not are removed. A failed export therefore leaves the previous set as it was, and removes its temporary folder. (A report that has the folder open while the files are moved can still see the move in progress; refresh it after the command ends.)

**An export that was killed.** A process that is killed (power loss, `Stop-Process`) cannot remove its temporary folder; the previous set is untouched, but the folder stays and holds data. At the start of every `-Pack` export the leftover staging folders of the SAME output folder are removed: a folder beside `-OutDir` whose name is exactly `.<folder>.<8 lowercase hex characters>.tmp` for this folder name (another output's folders, other names, files and links are never touched). One line is logged per folder removed (`INFO export action="removed leftover staging folder" folder=... bytes=... owner=dead`). A running export is told from a dead one by a marker file in its temporary folder, `.mgg-export-owner`: the id and the start time of the process, and the file is held open until the export ends. The owner counts as running when a process with that id exists and started at that time (a reused id does not count). When one leftover belongs to a running export, or a leftover cannot be removed because something holds a file of it open, or a folder without a marker changed in the last two minutes (an export that has just started), the export stops with `Another export into '<folder>' is in progress ...`, exit code 3, and changes nothing at all (no other leftover is removed, the previous set stays). Wait until the other export ends, or, when it is dead, remove the folder by hand.

**`manifest.json`** (in the same folder, UTF-8 without a byte order mark):

| Field | Meaning |
|---|---|
| `pack` | the pack, as the folder under `reports\` spells it |
| `engineVersion` | the version of the engine that made the files |
| `versionNote` | says that the files match that version only, so a report can compare `engineVersion` with the one it was made for and refuse a folder from another version rather than show wrong figures |
| `exportedUtc` | when the export ran |
| `exportShape` | 12 hex characters that change whenever the shape of the files changes (a file or column added, removed or renamed) and never with the rows: SHA-256 of the sorted `<file>|<header line>` of every pack and engine view file |
| `demoStore`, `demoBuiltUtc`, `note` | `true` when the store is the demo store (the engine's demo marker, or `"demo": true` in the config) and the files hold invented data; `false` for any other store (the files hold the organisation's own data); `null` when the marker could not be read (treat the files as real data) |
| `feeds` | per feed the pack reads, from `Mgg_PackFreshness`: `feed`, `state`, `lastCompleteUtc` (the date of the data) |
| `files` | per file: `file`, `view`, `kind` (`pack`, `engine`, or `export` for `Mgg_Export.csv`), `rows`, `bytes` |
| `skipped` | views left out with `-SkipUnreadable`: `view`, `reason` |
| `notInStore` | views that were declared or expected but are not in the store |

The command prints one plain line before its log line, saying which kind of store it was:
`This is the DEMO store: the files hold invented data.` or `This is NOT the demo store: the files hold the organisation's own data.` There is no gate: exporting one's own data is a deliberate act of the operator, and the line only says what the folder holds. Exit code: 0 written; 1 a view could not be read (without `-SkipUnreadable`) or the files could not be written; 2 configuration, store, an unknown or malformed `-Pack`, or a missing parameter; 3 another export into the same `-OutDir` is running (see below).

**What this is, and is not.** The pack export is a demonstration that the product works from the collected data to a report, with no server in between. It carries no promise: file names, columns and their meaning may change in any release, the store's own tables and the paid server store are not promised to have the same shape as these files, and later functionality will not always be part of the free edition. A report built on a folder works with the version named in its manifest.
## Several views in one process

Each `pwsh` start costs about a second (the runtime, the modules, the store). To export many views, give them in one call; each gets
its own file, the file content is exactly what a call per view writes:

```
pwsh -NoProfile -File src\Export-MggView.ps1 -View Entra_User_Current,Entra_GroupMember_Current,Exo_Mailbox_Current -OutDir C:\Reports
```

All names (and `-Columns`, which must exist in every view) are checked first: one wrong name is exit 2 and nothing is written. A view
whose export fails does not stop the others; it logs an `ERROR export` line and the exit code ends as 1. There is no "all views"
switch: the store has hundreds of tables and views, and no list of the ones meant for export, so name them.
Measured on 16 views of a demo store (the largest 400,000 rows): 94 s with one process per view, 11 s with one process
(PowerShell route), 5.5 s with the compiled route.

## Speed

Writing a million rows is mostly a question of what PowerShell does per row, not of the database. The row loop is in
`src\lib\Mgg.RowWriter.psm1`, in two routes that write the **same bytes** (the tests compare both with the earlier per-value writer, which they keep as the reference):

- **compiled**: a small C# class, its source is the text in that module (nothing binary is in the repository), compiled once per process with `Add-Type`
  (about 0.5 s). It reads the reader and builds the text 2,000 rows at a time.
- **powershell**: one `GetValues` per row into a reused array, the type and quoting test inline, no pipeline, no object per row.

`MGG_ROW_WRITER` chooses (environment variable): unset or `auto`: the first 20,000 rows in PowerShell and the rest compiled, so a small export never pays
for the compile; `compiled`: compile at once; `powershell`: never compile (use it where compiling is not allowed or fails; the result then is slower, not different).
If compilation fails, the PowerShell route is used. The csv publisher uses the same writer (`WriteCsv`, `docs\publishing.md`).

Measured on a laptop-class machine, SQLite store on a local disk, invented rows (400,000 rows of 4 columns; 150,000 rows of 30 columns; 60,000 rows of 8 columns with long text, quotes, line breaks, NULL, blobs), warm process, rows per second:

| | before | powershell | compiled |
|---|---|---|---|
| narrow and long (4 columns) | about 30,000 | 266,000 | 743,000 |
| wide (30 columns) | about 4,500 | 40,000 | 110,000 |
| long text, quotes, line breaks (8 columns) | about 13,000 | 67,000 | 310,000 |

Whole `pwsh` runs, start-up included (about 1 s): 400,000 rows 13.8 s before, 3.1 s powershell, 2.4 s compiled or auto; 150,000 wide rows 34.4 s, 5.3 s, 3.3 s;
60,000 text rows 5.6 s, 3.0 s, 2.0 s. What is left in the compiled route is the SQLite driver reading the rows (the same loop writing to nowhere runs at 594,000 / 117,000 / 299,000 rows per second).
Memory does not grow with the row count: peak working set of the export process 130 MB at 100,000 rows and 130 MB at 400,000 rows (powershell route), 160 MB and 167 MB (auto).

## While the runner works

The store is opened read-only: nothing in the database is created, upgraded or changed, and the runner's lock file is not
taken. It works while a runner holds the store lock and writes; it sees the data as of the last committed load (a view only
shows complete loads in any case).

## Excel's row limit

An Excel sheet holds 1,048,576 rows, one of which is the header. More than **1,048,575** data rows: the export still writes the whole
file, ends with exit code 0, and prints a `WARN export ... reason="more than 1048575 rows ..."` line (also in the log). Excel
would cut the rest off silently when it opens the file, so for such a view use `-MaxRows`, `-Columns` or a smaller view, or read the file with a tool that has no such limit.

## Output and exit code

One line in the runner's log style, on the screen and in `logs\mgg-<yyyyMMdd>.log`:

```
2026-03-02T09:14:07Z INFO export view=Entra_User_Current rows=65210 columns=41 file=C:\...\exports\Entra_User_Current-20260302-091407.csv seconds=12.4
```

Exit code: 0 written (also with the Excel warning); 1 the export failed (for example the file is open in Excel and cannot be replaced);
2 configuration, driver, store, or a wrong `-View`, `-Columns` or `-MaxRows` (nothing is written).
