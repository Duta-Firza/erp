# 0011. Spreadsheet and CSV libraries for employee import

- **Status:** Accepted
- **Date:** 2026-12-03
- **Related:** PPL-04, PLT-02, [0002](0002-nestjs-postgresql-drizzle.md)

## Context

PPL-04 lets HR import up to 1,000 employees from an XLSX or CSV file of at most 5 MB. The API has to:

- read real spreadsheet date cells as dates;
- write an XLSX template with a second "Petunjuk" sheet that lists the company's codes;
- parse CSV files with or without a byte-order mark.

An XLSX file is a ZIP archive, so a small upload can expand to a very large size when it is unpacked (a
"ZIP bomb"). The parser runs in the worker on files uploaded by users, so this has to be bounded.

The libraries must be published on npm, maintained, MIT or similarly licensed, and work with the
API's CommonJS build and TypeScript `nodenext` resolution.

## Decision

- **XLSX:** [`read-excel-file`](https://www.npmjs.com/package/read-excel-file) to read and
  [`write-excel-file`](https://www.npmjs.com/package/write-excel-file) to write the template. Both are
  pinned exactly (9.3.20 and 4.1.1 at adoption).
- **CSV:** [`csv-parse`](https://www.npmjs.com/package/csv-parse), sync API with `bom: true`, pinned
  exactly (7.0.3 at adoption).
- **Writing CSV** (the CSV template and the error report) uses a small in-house serializer. It applies
  RFC 4180 quoting and the formula-injection prefix from the PPL-04 clarifications. No `csv-stringify`.
- **ZIP guard:** before any XLSX reaches `read-excel-file`, `src/people/imports/xlsx-guard.ts` checks the
  archive itself:
  - it reads the ZIP central directory;
  - it rejects ZIP64, encrypted entries, more than 200 entries, and a workbook without
    `[Content_Types].xml` and `xl/workbook.xml`;
  - it inflates every entry with `zlib.inflateRawSync({ maxOutputLength })` against a total budget of
    50 MB unpacked, and compares the real sizes with the declared ones.
  
  None of the candidate libraries limits the unpacked size, so the guard is ours.

## Consequences

- **Positive:**
  - The two libraries are small (about 9.8 MB installed with `csv-parse`, 9 packages) and have no
    known vulnerabilities at adoption.
  - Both XLSX libraries come from one actively maintained author and ship dual ESM/CJS builds with
    bundled types.
  - Real date cells come back as `Date` objects, and a template with several sheets is supported.
  - The ZIP guard bounds memory and CPU for any uploaded workbook, whatever library parses it later.
- **Negative / trade-offs:**
  - `read-excel-file` reads the whole file into memory. That is fine at 5 MB and 1,000 rows, but a
    larger import would need a streaming reader.
  - We maintain the ZIP guard and the CSV serializer ourselves, so both have their own unit tests,
    including a ZIP-bomb fixture.
- **Follow-ups:**
  - Revisit the choice if imports ever need more than 1,000 rows or files above 5 MB.
  - Dependabot keeps the exact pins current. Check the ZIP guard tests on each XLSX library upgrade.

## Alternatives considered

| Option | Why not |
|---|---|
| `exceljs` 4.4.0 | No release since 2023-10 and many open issues. About 50 MB and 169 packages installed, with moderate audit findings (`uuid`). It has streaming, but we don't need it at this size. |
| SheetJS (`xlsx`, or the `node-xlsx` and `@e965/xlsx` wrappers and mirrors) | The author does not publish it on npm. The wrappers and mirrors add an extra party to the supply chain. |
| `xlsx-populate` 1.21.0 | Effectively unmaintained. It pulls in `jszip` and `lodash` and cannot stream. |
| `papaparse` 5.7.1 for CSV | A maintained option, but its API is built for the browser. `csv-parse` has a plain sync API, no dependencies, and belongs to the maintained `csv` project. |
| `@fast-csv/parse` 5.0.8 for CSV | A slower release cadence than `csv-parse`, and no advantage at this size. |
