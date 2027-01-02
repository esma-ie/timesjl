kind: request
target: docs/discrepancies.md
---
A row for the discrepancies, whose number the managing session gives. Text:
"`cal_nored.red` L15, L18-19 (v4.9.8; the same in v4.9.7): the shape factors of
an emission flow are never applied when REDUCE is not YES. L15 makes SHP3 a
local name (`$SETLOCAL SHP3 ""`), L18 and L19 set it with `$SET`, and `%SHP3%` in L27
takes the local one (G62), which is empty. So 1+RTP_FFCX and 1+RTP_FFCS are
missing there, while cal_red.red (REDUCE YES) has them: the LP with REDUCE
off is not equivalent to the one with REDUCE when such a factor is on an emission flow of a
cumulative or an objective row. Seen in the GAMS matrix of demo12_stcdat (RTP_FFCS) and in a small
program of L15-19, GAMS 54.6.1, 1 Jan 2027, for both factors. Followed: RTP_FFCS
(M1.3 change 74e). Not yet: RTP_FFCX in `cal_nored!`, a deterministic case. It looks
unintended; a candidate to report to ETSAP."

The RTP_FFCX factor is a change of a deterministic line outside change 74e. It
needs an owner, and a crafted case: an FLO_EMIS with an age-dependent shape (FLO_FUNCX)
on a vintaged process, with a cost or a cumulative limit on the emission, REDUCE off.

The header of `src/model/cal_red.jl` says that RPC_EMIS stays empty with REDUCE NO.
It does not: init_ext.vda L105 fills it from FLO_EMIS.
