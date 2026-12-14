# M1.3 preprocessing: plan (31 Oct 2026)

<!-- A small copy of the real document, cut down for reference/python/test_fragments.py. Not kept current. -->

### Changes, one pull request each

| Change | What | GAMS | Check |
| --- | --- | --- | --- |
| 70 | The DD reader takes the stochastic attributes and tree parameters (today `initmty.stc` stops it, src/dd/compile.jl); the declarations of initmty.stc. The crafted cases below, with their GAMS references (CPLEX and HiGHS). | initmty.stc; initmty.mod L435-437 | layer 1 at the input dump, every case |
| 71 | Preprocessing of the uncertain attributes and the `MX` macros | prep_ext.stc; recurrin.stc L18-50 | layer 1 at ppm |
| 75 | SPINES | recurrin.stc L52-182; eqmain.mod L30-37; mod_equa.mod L213 | layers 1 to 3 on demo12_spines |
| 76 | The solve loops: decomposed deterministic runs, the tradeoff phases, SENSIS. The harness exports GAMS's matrix of each solve, as it does for the steps of a stepped run (harness 0.3.4) | solve.stc; sensis.stc; clearsol.stc | layers 2 and 3 for each solve |

James, 21 Nov 2026 (q1): change 73 is built in parallel with 71 and 72, in a
second tab and its own worktree; change 74 starts once 72 and 73 are merged.
After change 76, the preprocessing timings are rerun on the final stack for

### Change 73 as built (26 Nov 2026)

The tags are in `src/model/sow_tags.jl`, with the table of SW_NOTAGS
(setglobs.gms L348) and SW_TAGS (stages.stc L12-15). Every equation and bound
builder asks them where its GAMS file has a tag:

### Time

About four to five working days, longer than the two to three given at the
check-in of 19 Nov 2026: reading the files showed the solve loops (change
76) and SPINES (change 75), which need their own harness and macro work.
Elastic demand (change 69) comes first, about half a day. With them done,
every item of the gate is translated, and the gate question is asked again
after a nightly pass on the merged stack.

## Open items

- QA log: `pp_qaput` calls write QA_CHECK.LOG and set PUTOUT, PUTGRP and
