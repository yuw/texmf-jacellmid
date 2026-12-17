# jacellmid

A LaTeX package that centers Japanese text vertically in table cells (LuaTeX-ja, (u)pTeX).

日本語：[README-ja.md](README-ja.md)

## What it does

Once the package is loaded, the center of the body of Japanese characters is placed at the center of the row (halfway between the rules above and below) in the cells of every `tabular` that follows.
Nothing is added to the cells or to the column specification.

```latex
\usepackage{jacellmid}

\begin{tabular}{|c|c|}\hline
  和文 & English \\\hline
\end{tabular}
```

The height of the table, the positions of the rules, the extent of the `colortbl` fills and the column widths do not change.
Japanese and Latin text are moved by the same amount, so the relation between their baselines does not change in cells of mixed Japanese and Latin text.

In a LaTeX table, the contents of a cell are placed on the baseline, and the height and depth of the row are determined by the strut (`\strutbox` scaled by `\arraystretch`; the ratio of height to depth is 7 to 3).
Japanese characters are designed at the center of their body, so the center of the body does not coincide with the center of the row.
jacellmid derives the shift from the strut (`\@arstrutbox`) of each table.
When the class, the font size, the JFM, `\arraystretch` or `\extrarowheight` changes, the shift is derived again from the values of that table.

## Documentation

There are four documents in `doc/latex/jacellmid/`.
Each has a Japanese version (replace `-en` with `-ja` in the file name).

| Document | Contents |
|---|---|
| `jacellmid-en.pdf` | Manual. Usage, options, differences between engines, use together with other packages, limitations |
| `jacellmid-technical-en.pdf` | Technical notes. How the package works, hooks and callbacks, verification, known issues |
| `jacellmid-typography-en.pdf` | Typography. What is placed relative to what, and what is not moved |
| `jacellmid-theory-en.pdf` | Theory. Requirements, definitions, propositions and proofs, comparison of the model with the implementation |

The samples and the numbers in the documents are measured from the actual tables each time the documents are typeset.
The distribution on CTAN contains only the manual.

## Clearance between cells and horizontal rules

The clearance between the body of Japanese characters and the horizontal rules can be specified.
The row then has a fixed height that is determined by this clearance and does not depend on the contents.

```latex
\usepackage[rulesep=halfleading]{jacellmid}   % when loading
\jacellmidsetup{rulesep=halfleading}          % later; half the line gap
\jacellmidsetup{rulesep=6pt}                  % a dimension
\jacellmidsetup{rulesep=+2pt}                 % relative to the current value
\jacellmidsetup{rulesep=halfleading,overhang=.2\zw}   % also give the allowed overhang
```

Settings are made with `\jacellmidsetup`, which accepts the same keys as the options of `\usepackage`.
The values are evaluated each time a table is typeset.
With `\jacellmidsetup{rulesep=.5\baselineskip}` in the preamble, a table set in `\small` uses the `\baselineskip` of `\small`.

`halfleading` is half the line gap in the table (the line pitch minus the size of the body).
It is equal to the clearance that a row of Japanese text has to begin with, so the height of the row remains that of the strut.

A row whose contents extend beyond the body of Japanese characters (a Latin "g" or parentheses, subscripts in math, larger characters, a figure) is extended by the amount needed to keep the same distance as `rulesep` from the contents.
With `overhang`, the row is not extended for an overhang up to that amount.
With `inksep`, the distance kept from the overhanging contents can differ from `rulesep`.
Struts inside paragraph cells (`p` columns and the like) are not counted as contents.

Setting a clearance also turns on the compensation for the thickness of `\hline`.
The center of a horizontal rule then lies on the boundary between rows, and the line pitch does not change across a rule.
Neither takes effect unless it is set (when the package is only loaded, everything except the vertical centering is as LaTeX sets it).

## Tall rows

When the height of a row is determined by a figure or a large formula, LuaTeX-ja examines the row once all its cells are available and repositions the contents.
By default, all cells that contain characters are moved by the same amount, so the baselines of the row stay aligned.
Cells that contain only a `\rule` or a figure are not aligned.

To move the Japanese text of each cell toward the center of the row separately, specify `baseline=cell` (the baselines are then no longer aligned).

```latex
\jacellmidsetup{baseline=cell}
```

## Options

Every key can be used both in `\usepackage[...]{jacellmid}` and in `\jacellmidsetup{...}`.
`\jacellmidsetup` obeys grouping, and the values are fixed when a table is typeset.

| Key | Default | Summary | (u)pTeX |
|---|---|---|---|
| `off` / `on` | `on` | Disable / enable. Same as `\jacellmiddisable` and `\jacellmidenable` | yes |
| `refchar=`character | `漢` | The character used to measure the center of the body | yes |
| `tall=true`/`false` | `true` | Reposition tall rows at the center of the finished row | — |
| `baseline=row`/`cell` | `row` | When repositioning, `row` moves all cells that contain characters by the same amount and keeps the baselines of the row aligned; `cell` moves the Japanese text of each cell toward the center of the row | — |
| `percell` | off | When the font size differs from cell to cell, derive the center from that size. Combined with `baseline=cell`, each cell is centered separately | — |
| `env={...}` | `{tabular,tabular*,tabularx}` | The environments in which rows are repositioned. `array` in math and `longtable` are added here or with `\jacellmidaddenv` | — |
| `rulesep=`value | none | Clearance between the body of Japanese characters and the horizontal rules (above and below). Determines the height of the row. The value is a dimension, a relative value such as `+2pt`, `halfleading` (half the line gap) or `linegap` (the line gap) | yes (*) |
| `abovesep=`dimension | none | Specify only the clearance above | yes |
| `belowsep=`dimension | none | Specify only the clearance below | yes |
| `overhang=`dimension | `0pt` | The amount by which contents may extend beyond the body of Japanese characters. Rows whose contents stay within it are not extended | — |
| `inksep=`dimension | `rulesep` − `overhang` | Minimum distance between contents that exceed the allowed overhang and the horizontal rules | — |
| `rulecompensate=true`/`false` | automatic | Compensate for the thickness of `\hline`, so that the line pitch across a rule is the same as without the rule. Enabled when a clearance is specified | yes |
| `reset` | — | Return the clearance and the rule compensation to no setting (other keys are not changed) | yes |

"yes" marks keys that also take effect with (u)pTeX; "—" marks keys that are accepted but do nothing (they are accepted so that the same source compiles).
(*) With (u)pTeX, `halfleading` changes nothing (half the line gap is the clearance that the strut gives to begin with).
With (u)pTeX, the clearance applies uniformly to the whole table and cannot differ from row to row.

## Supported environments

| | |
|---|---|
| Engines | LuaTeX (with LuaTeX-ja), (u)pTeX |
| TeX Live | 2025, 2026 (the output of the checks is confirmed to be identical on both) |
| Required packages | `array` (loaded automatically). No other package is loaded |

Loading the package with pdfTeX or XeTeX raises an error.
Nothing is done in vertical writing.

The method differs between the engines (LuaTeX-ja moves the contents of the cells; (u)pTeX changes the split of the strut into height and depth).
See the section "Differences between engines" of the manual.

## Limitations

- The compensation for the rule thickness does not apply to the rules of `booktabs` (the vertical centering and the clearance from horizontal rules do apply).
- `tabularray` is not supported.
- With (u)pTeX there is no repositioning of tall rows, no `percell`, and no switching per column or per cell.

For details, see the section "Limitations" of the manual.

## Installation

**The top level of this repository is itself a texmf tree** (there is no intermediate `texmf/` directory).
Merge it into TEXMFHOME or the like, or specify it as an additional tree.

```sh
# use it as an additional tree (the trailing comma is required)
export TEXMFAUXTREES=/path/to/texmf-jacellmid,
```

```sh
# put it into TEXMFHOME
cp -R tex doc "$(kpsewhich -var-value=TEXMFHOME)"/
mktexlsr "$(kpsewhich -var-value=TEXMFHOME)"
```

## Directory layout

```
texmf-jacellmid/                  <- this is the TEXMF root
├── tex
│   ├── latex/jacellmid/          the .sty and the .def for each engine
│   └── lualatex/jacellmid/       the Lua code that repositions rows
├── doc
│   ├── latex/jacellmid/          documentation (.tex and .pdf of the four documents, in English and Japanese), shared helpers, README
│   ├── run.sh                    script that runs the tests and typesets the documentation
│   └── test/                     test documents
├── lean/                         verification of the propositions of the theory notes with Lean
├── ctan/                         README files for the CTAN archive
└── tools/ctan/                   script that builds the CTAN archive
```

`doc/test/`, `lean/`, `ctan/` and `tools/` are outside the TDS layout.
The archive for CTAN (`tools/ctan/mkctan.sh`) contains `tex/`, the manual and the files needed to typeset it, the README files in `ctan/` and `LICENSE`.
It does not contain the technical notes, the typography notes or the theory notes.

## Tests

```sh
cd doc
./run.sh all        # everything
./run.sh check      # difference between the center of the body and the center of the row
./run.sh regress    # rules and column widths do not change with and without jacellmid
./run.sh deps       # array is the only package loaded
./run.sh uptex      # checks with (u)pTeX
./run.sh theory     # propositions of the theory notes (Lean), and comparison of the model with the implementation
./run.sh crosstl    # compare the output of the checks with another year's TeX Live
./run.sh doc        # typeset the documentation (fails when a measured value does not match the text)
```

`run.sh` adds the top level of the repository through `TEXMFAUXTREES`, so the package can be tried without installing it.

## Author

Yuwsuke Kieda

## License

MIT License. Copyright (c) 2026 Yuwsuke Kieda

The full text is in `LICENSE` in the repository.
<https://github.com/yuw/texmf-jacellmid>
