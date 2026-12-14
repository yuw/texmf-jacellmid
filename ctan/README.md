# jacellmid

A LaTeX package that centers Japanese text vertically in table cells (LuaTeX-ja, (u)pTeX).

Version 20261215.0, 2026-12-15.
Author: Yuwsuke Kieda

A Japanese README is in `README-ja.md`.

## Description

In a LaTeX table, the contents of a cell are placed on the baseline, and the height and depth of the row are determined by the strut (`\strutbox` scaled by `\arraystretch`; the ratio of height to depth is 7 to 3).
Japanese characters are designed at the center of their body, so the center of the body does not coincide with the center of the row.

Once the package is loaded, the center of the body of Japanese characters is placed at the center of the row (halfway between the rules above and below) in the cells of every `tabular` that follows.
Nothing is added to the cells or to the column specification.

The height of the table, the positions of the rules, the extent of the `colortbl` fills and the column widths do not change.
Japanese and Latin text are moved by the same amount, so the relation between their baselines does not change in cells of mixed Japanese and Latin text.
The shift is derived from the strut (`\@arstrutbox`) of each table.
When the class, the font size, the JFM, `\arraystretch` or `\extrarowheight` changes, the shift is derived again from the values of that table.

The package also provides the following.

- A clearance between the body of Japanese characters and the horizontal rules (`rulesep`).
  The row then has a fixed height that does not depend on the contents, and a row whose contents extend beyond the body is extended by the amount needed.
- Compensation for the thickness of `\hline` (`rulecompensate`), so that the line pitch across a rule is the same as without the rule.
- Repositioning of rows whose height is determined by a figure or a large formula (LuaTeX-ja only).

## Usage

```latex
\usepackage{jacellmid}

\begin{tabular}{|c|c|}\hline
  和文 & English \\\hline
\end{tabular}
```

```latex
\usepackage[rulesep=halfleading]{jacellmid}   % when loading
\jacellmidsetup{rulesep=halfleading}          % later; half the line gap
\jacellmidsetup{rulesep=6pt}                  % a dimension
\jacellmidsetup{rulesep=halfleading,overhang=.2\zw}   % also give the allowed overhang
```

Every key can be used both in `\usepackage[...]{jacellmid}` and in `\jacellmidsetup{...}`.
`\jacellmidsetup` obeys grouping, and the values are evaluated each time a table is typeset.

| Key | Default | Summary | (u)pTeX |
|---|---|---|---|
| `off` / `on` | `on` | Disable / enable. Same as `\jacellmiddisable` and `\jacellmidenable` | yes |
| `refchar=`character | `漢` | The character used to measure the center of the body | yes |
| `tall=true`/`false` | `true` | Reposition tall rows at the center of the finished row | — |
| `baseline=row`/`cell` | `row` | When repositioning, `row` moves all cells that contain characters by the same amount and keeps the baselines of the row aligned; `cell` moves the Japanese text of each cell toward the center of the row | — |
| `percell` | off | When the font size differs from cell to cell, derive the center from that size | — |
| `env={...}` | `{tabular,tabular*}` | The environments in which rows are repositioned. `array` in math, `longtable` and `tabularx` are added here or with `\jacellmidaddenv` | — |
| `rulesep=`value | none | Clearance between the body of Japanese characters and the horizontal rules (above and below). The value is a dimension, a relative value such as `+2pt`, `halfleading` (half the line gap) or `linegap` (the line gap) | yes (*) |
| `abovesep=`dimension | none | Specify only the clearance above | yes |
| `belowsep=`dimension | none | Specify only the clearance below | yes |
| `overhang=`dimension | `0pt` | The amount by which contents may extend beyond the body of Japanese characters. Rows whose contents stay within it are not extended | — |
| `inksep=`dimension | same as `rulesep` | Minimum distance between contents that exceed the allowed overhang and the horizontal rules | — |
| `rulecompensate=true`/`false` | automatic | Compensate for the thickness of `\hline`. Enabled when a clearance is specified | yes |
| `reset` | — | Return the clearance and the rule compensation to no setting (other keys are not changed) | yes |

"yes" marks keys that also take effect with (u)pTeX; "—" marks keys that are accepted but do nothing (they are accepted so that the same source compiles).
(*) With (u)pTeX, `halfleading` changes nothing, and the clearance applies uniformly to the whole table.

Commands: `\jacellmidsetup`, `\jacellmidenable`, `\jacellmiddisable`, `\jacellmidon`, `\jacellmidoff`, `\jacellmidaddenv`, `\jacellmidmeasure`.

## Requirements

- LuaLaTeX with LuaTeX-ja, or pLaTeX / upLaTeX.
  Loading the package with pdfTeX or XeTeX raises an error.
- LaTeX 2022-06-01 or later.
  Tested with TeX Live 2025 and 2026 (the output of the checks is identical on both).
- `array` is loaded automatically.
  No other package is loaded.
- Horizontal writing only.
  Nothing is done in vertical writing.

The method differs between the engines: LuaTeX-ja moves the contents of the cells, and (u)pTeX changes the split of the strut into height and depth.
With (u)pTeX there is no repositioning of tall rows, no `percell`, and no switching per column or per cell.

## Limitations

- The compensation for the rule thickness does not apply to the horizontal rules of `longtable` or to the rules of `booktabs` (the vertical centering and the clearance from horizontal rules do apply).
- `tabularray` is not supported.
- Underlines made by `lua-ul` do not move together with the characters.

## Documentation

The documentation is in English (`-en`) and in Japanese (`-ja`).

- `doc/jacellmid-en.pdf`, `doc/jacellmid-ja.pdf`: the manual (usage, options, differences between engines, use together with other packages, limitations).
- `doc/jacellmid-technical-en.pdf`, `doc/jacellmid-technical-ja.pdf`: the technical notes (how the package works, hooks and callbacks, verification, known issues).
- `doc/jacellmid-typography-en.pdf`, `doc/jacellmid-typography-ja.pdf`: the typography notes (what is placed relative to what, and what is not moved).
- `doc/jacellmid-theory-en.pdf`, `doc/jacellmid-theory-ja.pdf`: the theory notes (requirements, definitions, propositions and proofs, comparison of the model with the implementation).

The samples and the numbers in the documents are measured from the actual tables each time the documents are typeset.
`doc/jacellmid-doc.sty` and `doc/jacellmid-doc.lua` are the helpers that typeset and measure them.
The values that cannot be measured in the documents themselves are written to `doc/jacellmid-doc-booktabs.dat` (by `jacellmid-doc-booktabs.tex`, with LuaLaTeX) and `doc/jacellmid-doc-uptex.dat` (by `jacellmid-doc-uptex.tex`, with upLaTeX), and are read by the documents.

To typeset the documents, run LuaLaTeX twice on each of them in `doc/`.
They need jlreq, LuaTeX-ja, TikZ, xcolor, colortbl, amsmath, fancyvrb, hologo, jslogo and hyperref.

The tests and the Lean 4 files that check the propositions of the theory notes are in the repository:
https://github.com/yuw/texmf-jacellmid

## Installation

| Files | Location |
|---|---|
| `tex/jacellmid.sty`, `tex/jacellmid-luatex.def`, `tex/jacellmid-ptex.def`, `tex/jacellmid-oldarray.def` | `tex/latex/jacellmid/` |
| `tex/jacellmid.lua` | `tex/lualatex/jacellmid/` |
| `doc/*`, `README.md`, `README-ja.md`, `LICENSE` | `doc/latex/jacellmid/` |

## License

MIT License (`LICENSE`).
