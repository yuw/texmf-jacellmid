# Verification with Lean

日本語：[README-ja.md](README-ja.md)

The propositions of `doc/latex/jacellmid/jacellmid-theory-en.pdf` (formalization of the jacellmid package), rewritten in Lean 4.
The correspondence between the statements and the Lean theorems is given in the section "Verification with Lean" of that document.

| File | Contents |
|---|---|
| `Jacellmid.lean` | The shift and the vertical center, the sign of δ, the split of the strut, truncation of the shift, clearance from horizontal rules (fixed height and fixed size, edges of the row, movable groups, clearance of an extended group), clearance based on the line gap, groups of horizontal rules, integer truncation |

## How to check

Run it in a workspace that has Lean 4 and Mathlib.

```bash
lean/check.sh
```

The workspace is given by the environment variable `LEAN_WS` (the default is `~/lean/mathlib-ws`; confirmed with Lean v4.35.0 and Mathlib v4.35.0).
When `ok   Jacellmid.lean` is printed, all proofs have passed.
When there is no workspace, `SKIP` is printed and the script ends with exit code 2.

`doc/run.sh theory` runs this together with the comparison of the model with the implementation (`doc/test/09-theory.tex`).

## What is and is not verified

What is verified here is that the formulas written in the document (the model) have the properties stated there.
Whether the model agrees with the behavior of `jacellmid.lua` and TeX cannot be verified by the Lean proofs.
That is verified by `doc/test/09-theory.tex`, which compares the measurements of typeset tables with the predictions of the model.
