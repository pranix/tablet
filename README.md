# tablet

Print a CSV file as an aligned table. A small Crush CLI on the `text`
library.

```sh
tablet data.csv
tablet --help
```

## Format

The first row is the header, then a separator row, then the data rows.
Each column is sized to the widest cell in that column (header included,
counted in characters) and padded with spaces; columns are joined with
` | `. The separator row repeats `-` to each column's width, joined with
`-|-`. Every column is padded, including the last, so output lines may
end with spaces. The separator's pipes line up under the ` | ` pipes.

Example — `name,age,city` / `alice,30,berlin` / `bob,5,oslo`:

```
name  | age | city  
------|-----|-------
alice | 30  | berlin
bob   | 5   | oslo  
```

## Limits

- **No quoted fields (v1).** Input is a simple split on commas. A comma
  inside a field breaks the row — there is no `"..."` handling, no
  escaping. A quoted-field CSV parser is a later version.
- Ragged rows: fewer cells than the header render missing cells as
  empty; extra cells beyond the header are kept, widening the table.
- A trailing carriage return is stripped from each line, so CRLF files
  work.
- Column widths are character counts, not bytes, so non-ASCII cells
  align. East Asian wide characters count as 1 (their display width is
  2), so a table mixing them may still look off by a cell.
- Empty file and missing file print `tablet: error: ...` and exit 1.
  Errors print to stdout (0.13.0 has no stderr print); the non-zero
  exit is what marks a failure.

## Dependencies

`text` v0.1.0 (`pranix/text-crush`, git+tag) for `split`, `pad_right`,
`repeat`, and `join`. The CLI itself needs exactly `--fs: fs.exists,
fs.read` (see `crush-run caps`).

## Tests

```sh
./run-tests.sh
```

Four stages: capability audit, crush-test suite, CLI fixture tests
(exact `diff` against the `.expected` files, so trailing spaces are
checked), `crush-pkg check`.

## Publish

Not published yet. When it is: public repo + tag, then a PR to
`nixpt/capsules` adding `packages/tablet.toml` (category `cli`).
