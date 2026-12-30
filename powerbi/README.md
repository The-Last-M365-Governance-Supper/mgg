# A demonstration report for the licences pack (Power BI)

`MGG-Licences.zip` is a Power BI project, a demonstration: a report on the licences pack that reads the folder of CSV files which the pack export writes. It shows that the numbers of the pack can be taken to a report with no server in between. It holds no data, no name, no address and no id of any organisation.

## What is in it

The zip unpacks to a Power BI project (`MGG Licences.pbip`, a report folder and a semantic model folder, all plain text files). There is one parameter, `SourceFolder`. The report reads the files of that folder and nothing else.

## What you need

- Power BI Desktop on Windows.
- A folder written by the export of the pack, from a store that holds the licences pack:

```
pwsh -NoProfile -File src\Export-MggView.ps1 -Pack licences -OutDir .\exports\licences
```

(Any folder will do; `docs\export.md` describes the command. Use a demo store first: the files then hold invented data.)

## Steps

1. Unpack `MGG-Licences.zip` into an empty folder.
2. Open `MGG Licences.pbip` with Power BI Desktop.
3. Under Transform data, Edit parameters, set `SourceFolder` to the folder that the export wrote (the project ships with a placeholder path; use the full path of the folder, for example the `exports\licences` folder of the unpacked `mgg` folder).
4. Refresh.

## Built for one shape of the export

The report is built for one shape of the export folder, and its About page says so: the page shows the shape value it was built for and compares it with the `ExportShape` that the export writes into `Mgg_Export.csv`. When the two differ, the footer of every page and the About page say that the folder has another shape than the report was built for. The refresh may then fail, or a figure may be missing or wrong.

**Built for release candidate 8 of MGG 1.0.0** (the tree of commit `8fde983`), shape value `8c0117d8438e`.

This tree is later than that release candidate. Its licence views have more columns, and a few more views, so the shape value of a folder exported from this tree is another one, and the report shows the warning above until its author has rebuilt it for the new shape. The report in the zip is shipped as it was made; it was not edited for this tree.

## No promise

This is a demonstration. There is no promise that the files or the report stay as they are in a later release: the names and the columns of the export, and with them this report, may change in any release, and a new release may bring a new report or none.

## Tests

`tests\Test-PublicReport.ps1` unpacks the zip and checks that it holds only project files and nothing that belongs to an organisation (no data file, no cache folder, no drive path but the placeholder, no network path, no address, no link but the schema hosts, no identifier).
