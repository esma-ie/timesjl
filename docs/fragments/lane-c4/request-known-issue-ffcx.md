kind: request
target: docs/translation-guide.md
---
For `docs/release-notes.md` (no target of its own in the tool), "Known issues", "The model", of v27.0.0 (the release page too). The tag has the fault: `cal_nored!` in its
`src/model/cal_red.jl`. Text:

"- With `REDUCE` not `YES`, a factor that changes with the age of the plant is applied in more places than in GAMS.
  This concerns `FLO_FUNCX` on an emission or another auxiliary flow (a by-product such as heat or a material) of a
  vintaged process, when the flow is given as a factor on a source flow (`FLO_EMIS`, `FLO_EFF`, `VDA_EMCB` or
  `FLO_SUM`). TIMES.jl applies the change with age to the flow in costs and taxes on it, cumulative limits, user
  constraints, and bounds and shares of the flow. GAMS leaves it out of all of these with `REDUCE` off
  (cal_nored.red L15-19) and applies it only in the commodity balance and the peak equation (cal_fflo.mod L16-30).
  The model and the optimum can then differ from GAMS's. With `$SET REDUCE YES` the two agree, and a model without
  `FLO_FUNCX` on such a flow is not affected."

Corrected by M1.3 change 88 for the next release. Note for the next release's notes: with `REDUCE` off such a
model changes its result, and as in GAMS the optimum is then not the one of `REDUCE YES`.

Only RTP_FFCX reaches a user of the tag: the RTP_FFCS factor needs a STAGES or SENSIS run, and the tag refuses both.
