kind: as-built
target: docs/m13-plan.md
before: ### Left open by changes 74a and 74b (1 Jan 2027)
---
### Change 74d as built (1 Jan 2027)

The bounds of a stochastic model: the lines of bndmain.mod and its includes
(v4.9.8) that only a STAGES run has, in `src/ext/stc/bounds.jl`.

- `bnd_cap_stc!`: bnd_set.mod L29-33. Of the four parameters bndmain.mod
  passes only S_CAP_BND is declared (initmty.stc L43); L30 leaves the file
  for the others. Its values come after CAP_BND, for the SOWs of the period
  (`$SW_T(T,SOW)`, bndmain.mod L42).
- `bnd_cum_stc!`, `bnd_cum_data_stc!`: bnd_cum.mod L9 puts S_FLO_CUM and
  S_COM_CUM **in the place of** FLO_CUM and COM_CUM in L12, L16, L23-24, L30,
  L31, L38 and L39-40. The deterministic tables keep only the statements on
  their modifier 'N'. Their limits reach the bounds through stages.stc, which
  copies them to each SOW (fillsow.stc L39, L44).
- `bnd_ucw_stc!`: bnd_ucw.mod L12 and bnd_ucv.mod L29-31, L48-54. The
  families with a period are bounded for the SOWs of the period SUC_L later
  (G90), so a constraint with SUC_L 1 has no bound in the last period. The
  uncertain S_UC_RHS* come second, and not in phase -2.
- `bnd_ucw_data_stc!`: the count of the deviation bounds of a tradeoff run
  (bnd_ucv.mod L37-43, bnd_ucw.mod L23-25), in a SENSIS run too (`$IFI`).
- Read against the source and right as change 73 left them: bnd_act.mod L18,
  bnd_flo.mod L26-35, bnd_stg.mod L14 and L20, bnd_elas.mod L21, and the
  NCAP, CAP, COMNET, COMPRD, objective and CUMCST bounds.
- Not here: bnd_ucv.mod L56-96 and solve.stc L45-46, L97-98 (the solve
  loops, change 76); COM_FR%MX% of bnd_elas.mod L24 (74e); the bounds of the
  extensions, VAR_RCAP, VAR_DAM and the like (74f). No refusal is new, gone
  or reworded.

Check (v4.9.8 references made under Windows), at 1e-9:

- The lower and upper bound of every column of GAMS's matrix on demo12_stc,
  stc3, stcext and stclam, both variants (9,065 to 22,570 columns, 520 to 644
  of them with a bound set). No column is left out: the objective's columns
  that TIMES.jl did not make before change 74c (VAS_UC, VAS_UCR, VAS_EXPOBJ,
  VAS_UPDEV) are compared from the bound table and the declared bounds.
- The bound table against every variable record of GAMS's pre-solve dump, both
  ways, on those and on demo12_stcmx, spines and tradeoff (1,696 to 2,636
  records). Left out: VAS_UC of demo12_tradeoff, which solve.stc changes
  between its solves, before the dump.
- S_FLO_CUM, S_COM_CUM, FLO_CUM, COM_CUM, RC_CUMCOM and SW_PARM from GAMS's
  coef dump to its pre-solve dump on the seven cases. Not compared: CNT, and
  SW_PHASE on tradeoff, which solve.stc has changed by then (the test holds it
  to -1, from the text).
- A second set of references, made on Linux, holds a pre-solve dump for two of
  these, demo12_stc and stc3 with REDUCE off, and no matrix: their variable
  records match too.

The whole LP, with TIMESJL_STC_WHOLE_LP=1: run once with the first commit
of change 74c and the two edits this change asks for (`eqcumflo.jl`,
`qack_prep.jl`) laid over this one, it is GAMS's on the same four cases, both
variants: rows, columns, coefficients, right-hand sides, bounds and
objective, by name, at 1e-9. Without all three the differences are in
the objective's rows and columns alone.

A deterministic model: all 67 order fingerprints are the same, bounds
included.

What the references reach. Bounds set on columns of GAMS's matrix, by family:
VAS_ACT (432 to 532), VAS_CUMFLO (48; 66 on stc3), VAS_UCRT (20; 24),
VAS_UCRTS (18 to 31), VAS_CAP (2, both from S_CAP_BND; none on stc3) and
VAS_CUMCOM (2, stc3 alone). Of the uncertain data that is S_CAP_BND UP,
S_FLO_CUM UP (also EPS), S_COM_CUM NET UP and S_UC_RHSRT UP; on tradeoff also
'N' records of UC_RHS and S_UC_RHS in the count. Every other statement of the
new file has unit tests with values by hand only
(`test/unit/test_stc_bounds.jl`). Every other family has no bound on a column
in these cases: the storage bound of demo12_stcext (STGOUT_BND LO) sets none.
`bnd_ucw_stc!` with SUC_L and the S_ tables empty gives the same table as the
statements of change 73 it replaces, on hand-made data of the six families.
