kind: request
target: docs/m13-plan.md
---
Two edits in files outside change 74d's paths, for the managing session to
place (the patches are with the lane's handoff). A STAGES run is refused
until change 74g, so neither changes a run today.

1. `src/model/qack_prep.jl`: `bnd_cum_data!` and `bnd_ucw_data!` call
   `bnd_cum_data_stc!` and `bnd_ucw_data_stc!` (bnd_cum.mod L9-38,
   bnd_ucw.mod L23-25, bnd_ucv.mod L37-43). Without it a STAGES run from DD
   files would read its uncertain limits as they were before those
   statements. Needed before 74g.
2. `src/model/eqcumflo.jl`: eqcumflo.mod L16 turns the test of L44 to
   S_FLO_CUM(...,'UP','1',SOW) under STAGES without SPINES. TIMES.jl still
   tests FLO_CUM 'UP'. The two differ where the uncertain limit is EPS and
   the deterministic one is not, or the other way round; no case has that.
   Found by a search of the v4.9.8 source for S_FLO_CUM, S_COM_CUM and
   %SW1%, with a unit test in the patch; not run in GAMS.
