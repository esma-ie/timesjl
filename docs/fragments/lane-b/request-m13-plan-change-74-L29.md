kind: request
target: docs/m13-plan.md
---
For M1.3 change 74 (lane C; the stochastic damage terms, eqdamage.mod
L95-132): eqdamage.mod L29, `$IFI %STAGES%==YES OPTION SWW<=SW_TSW;
LOOP(SOW,DAM_COST(R,T,C,CUR)$S_DAM_COST(R,T,C,CUR,'1',SOW) =
DAM_COST(R,T,C,CUR)+EPS);`, is not translated. M1.5 change 9 put a
stand-in for it into the count of L68 (`card0` in `dam_prep!`,
`src/model/eqdamage.jl`): under STAGES YES a S_DAM_COST record of stage
'1' for a member of SOW counts as a DAM_COST record. The stand-in does
not test R, T, C and CUR, over which L29 assigns, so a S_DAM_COST record
at a year that is not a milestone counts there and would add nothing in
GAMS; and it has no test (no crafted case has S_DAM_COST). Change 74
translates L29 in its place, after L28, and takes the stand-in out.
