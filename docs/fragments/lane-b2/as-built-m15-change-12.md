kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 12 as built (1 Jan 2027)

The run option VINTOPT 1: fillvint.gms L22-35, called for VDA_FLOP and ACT_EFF
(prep_ext.vda L42-43) and then for FLO_FUNC, FLO_SUM, NCAP_CDME, NCAP_CHPR and
FLO_SHAR (preppm.mod L246-250), v4.9.8. `fillvint!`, `src/prep/fillvint.jl`.

- **What it does.** The value of a vintaged process at period T becomes the
  average of the values at T and at V, the model year LEAD(T) before T. The
  weight on T is PASTSUM(R,T,P): where, between V (0) and T (1), the middle of
  the years after V lies or, when later, the start of the period plus the
  lead time, or plus half of what the period has beyond the technical life.
- **PASTSUM is made once** (L24), by the call for VDA_FLOP, so from NCAP_ILED
  and NCAP_TLIFE before prep_ext.vda L66-67 and L82 change them and before
  TIMES gives NCAP_TLIFE its default. It is in the state at the prep
  checkpoint, and preppm.mod L251 clears it. `preppm_symbols` therefore leaves
  PASTSUM out under VINTOPT 1.
- **No rolling update.** The averages go to a cache inside the loop and into
  the attribute after it, so the value at V is the one from before the call.
- **Left out:** the processes of PRC_SIMV (L29), which still have a PASTSUM;
  a period whose LEAD(T)-th year before is no model year; the NCAP_CHPR
  records of type N, which the call's BD does not hold.
- **As GAMS has it, worth knowing.** A value at T with none at V is averaged
  with 0 (D77 in docs/discrepancies.md). FLO_SHAR is not interpolated by default, so a share given for 2010
  and 2020 alone is made smaller in both (in demo12_vintopt1, 0.3 becomes
  0.24 in 2020). And a value at a period that is not in RTP has the weight 0,
  so it takes the value at V, if there is one.
- **The option's text.** All three lines are `$IF`, without quotes: `1`, blanks
  around it apart. A value with quotes of its own is stopped (change 18). VINTOPT
  2 (L15) is as it was.
- **With the periods of OBJ MOD** the start of a period from the second on is
  never before the middle of its LEAD years. That middle then decides PASTSUM
  only for a negative NCAP_ILED, which the crafted case has. The first period
  is different: ppmain.mod L154 can keep the user's B, and L162 then gives
  LEAD = M-B+1, so B is before the middle whenever LEAD is above 1 (B 2000
  and M 2005: LEAD 6, middle 2002.5). In demo12 the first period, 2005, has
  LEAD 1.

Proof: `test/unit/test_m15_vintopt.jl`, by hand from the statements; each
statement changed in turn makes it fail. The crafted case demo12_vintopt1 runs
from its DD files to the optimum, which invests in the three new plants. Against
its GAMS reference (v4.9.8, made on Linux, 1 Jan 2027) layers 1 to 3 pass in
both variants, from the dump and from the DD files.
