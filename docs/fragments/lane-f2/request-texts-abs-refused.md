kind: request
target: docs/m13-plan.md
---
These texts still say that ABS is refused. Words to add in each place, the history
kept: "(translated since, M1.7 change 7)".

1. docs/m13-plan.md: "the ABS extension is refused by its switch" and "(the ABS
   extension, refused with it)".
2. docs/m13-plan.md, the two lines on "The ECB, CLI, ABS, MCA and IER extensions", and
   the line that lists the ETL, CLI, ABS, ECB and MLF extensions as not translated.
3. docs/translation-guide.md, the M1.3 status line with "Refused: WAVER, the
   ETL/CLI/ABS/".
4. docs/gams-julia-map.md: the row of `coef_ext.vda` ("refused: WAVER, ETL/CLI/ABS/MACRO")
   and the row of `eqlducs.vda` L12-124 ("the SPRSV term of eq_sudload (ABS)", named
   there as not translated; now `sprsv!`, src/ext/abs/uc_cap.jl).
5. docs/release-notes.md: the refusal list is generated from the code
   (scripts/release_refusals.jl); please generate it again after the merge
   (the section was already behind the code before this change: the WAVER rows). Its
   line "| ABS | outside | - |" comes from the table [ABS] of scripts/m15_controls.toml,
   which this change sets to "translated", with its pending items.
6. scripts/m15_inventory.jl L53-54 still lists the extension "abs" among the files
   outside Phase 1. Tried with "abs" among the Phase 1 files instead: one line of the
   inventory changes, R_W_T (equ_ext.abs L45, a macro the file sets for itself), from
   "outside" to a candidate for "internal", which then needs a table. Not changed here.
