kind: request
target: docs/translation-guide.md
---
For `docs/release-notes.md` (no target of its own in the tool), "Known issues", "The model", of v27.0.0 (the release page too). The tag has the fault: `cal_nored!` in its
`src/model/cal_red.jl`. Text:

"- With `REDUCE` not `YES`, an emission factor that changes with the age of the plant (`FLO_FUNCX` on an emission
  of a vintaged process, given with `FLO_EMIS` or `VDA_EMCB`) is applied in more places than in GAMS. TIMES.jl
  applies the change with age to the emission in costs and taxes on it, cumulative limits, user constraints, and
  bounds and shares of the flow. GAMS leaves it out of all of these with `REDUCE` off, and applies it only in the
  commodity balance (cal_nored.red L15-19). The model and the optimum can then differ from GAMS's. With
  `$SET REDUCE YES` the two agree, and a model without `FLO_FUNCX` on an emission is not affected."

Corrected by M1.3 change 88 for the next release. Note for the next release's notes: with `REDUCE` off such a
model changes its result, and as in GAMS the optimum is then not the one of `REDUCE YES`.

Only RTP_FFCX reaches a user of the tag: the RTP_FFCS factor needs a STAGES or SENSIS run, and the tag refuses both.
