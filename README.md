# tablet

Print tabular data as an aligned table. A small Crush CLI on the `text`
library.

```sh
tablet data.csv
tablet rows.json --markdown
cat data.tsv | tablet --format tsv
tablet --help
```

## Input

CSV, TSV, or JSON rows (an array of objects, like `gh --json` output).
The format is detected from the file extension (`.csv`, `.tsv`,
`.json`) and can be overridden with `--format tsv|csv|json`. A file
with an unknown extension defaults to CSV. With no file argument, or
`-` as the file, input is read from stdin — `io.read_line` is ambient
in 0.13.0, so stdin needs no extra capability and the caps stay
exactly `fs.exists, fs.read`. Stdin defaults to CSV unless `--format`
is given.

- **TSV:** the same parser as CSV with a tab delimiter.
- **JSON rows:** each object is a row, keys are the columns, column
  order is the first object's key order. A row missing a key renders
  that cell empty; extra keys in later rows are ignored. Cell values:
  strings as-is, numbers/bools via `conv.to_str`, null as empty,
  nested objects and arrays as compact JSON.

## Output

An aligned terminal table by default, or a markdown table with
`--markdown`.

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

Markdown format: `| ` + cells + ` |` per row, separator `| --- |`
with at least three dashes per column (more when the column is wider;
cells are padded to the column widths, as in the terminal table):

```
| name  | age | city   |
| ------|-----|------- |
| alice | 30  | berlin |
| bob   | 5   | oslo   |
```

## Flags

- `--format tsv|csv|json` — override format detection.
- `--markdown` — markdown table instead of the terminal table.
- `--cols a,b,c` — select and reorder columns by name (no spaces
  around the commas; an unknown name is an error).
- `--sort <col>` — sort data rows by a column, lexicographic on the
  cell strings (so `100` sorts before `30`), stable: equal keys keep
  their input order. The header row stays first.
- `--max-width <n>` — truncate cells wider than `n` chars: the first
  `n-3` chars + `...` (for `n >= 3`), a hard cut for `n` of 1 or 2.
  Cells exactly `n` chars wide are unchanged. Truncation is by
  character, so multi-byte cells truncate cleanly.

## Limits

- **No quoted fields (v1 and v2).** Input is a simple split on
  commas/tabs. A comma inside a field breaks the row — there is no
  `"..."` handling, no escaping. The registry has a real RFC 4180
  parser (`nixpt/csv-crush`) and a table formatter (`nixpt/table-crush`),
  but adopting them would break this tool's pinned contracts: the CSV
  lib enables quoted fields, and the table lib renders its own
  ASCII/box/Markdown shapes instead of the v1 terminal format. The
  hand-rolled parser and renderer on `text` keep the exact formats the
  tests pin.
- Ragged rows: fewer cells than the header render missing cells as
  empty; extra cells beyond the header are kept, widening the table.
- A trailing carriage return is stripped from each line, so CRLF files
  work.
- Column widths are character counts, not bytes, so non-ASCII cells
  align. East Asian wide characters count as 1 (their display width is
  2), so a table mixing them may still look off by a cell.
- JSON input that is not an array of objects is a clean error
  (`tablet: error: ...`, exit 1). INVALID JSON is fatal in 0.13.0:
  `json.parse` has no catchable error, so a malformed JSON file exits
  1 without the `tablet: error:` prefix. Same class of limit as jpath.
- Empty file / empty stdin and missing file print
  `tablet: error: ...` and exit 1. Errors print to stdout (0.13.0 has
  no stderr print); the non-zero exit is what marks a failure.

## Dependencies

`text` v0.1.0 (`pranix/text-crush`, git+tag) for `split`, `pad_right`,
`repeat`, and `join`. JSON parsing (`json.parse`/`json.stringify`),
key listing (`collections.keys`/`entries`), and stdin (`io.read_line`)
are ambient stdlib in 0.13.0 — no extra deps, no extra caps. The CLI
itself needs exactly `--fs: fs.exists, fs.read` (see `crush-run caps`).

## Tests

```sh
./run-tests.sh
```

Four stages: capability audit, crush-test suite (32 cases), CLI
fixture tests (exact `diff` against the `.expected` files, so
trailing spaces are checked — including TSV, JSON rows, markdown,
`--cols`, `--sort`, `--max-width`, `--format`, and stdin cases),
`crush-pkg check`.

## Publish

Not published yet. When it is: public repo + tag, then a PR to
`nixpt/capsules` adding `packages/tablet.toml` (category `cli`).
