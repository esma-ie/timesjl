kind: as-built
target: docs/m13-plan.md
before: ## Open items
---
## Change 86 as built (1 Jan 2027)

In a stepped run (TIMESTEP), solve.stp L115 (v4.9.8) takes the vintages after
the step out of V: `V(FORWARD) = NO;`. V is MODLYEAR (setglobs.gms L147). A sum
over RTP_VINTYR(R,V,T,P) or VNT(V,T) then skips them. T is MILESTONYR and keeps
every period, so a period after the step stays in the sum, with the vintages that
are in V. Two sums of EQ_OBJVAR (`eq_objvar!`, `src/model/eqobj.jl`) did not test
the vintage:

- eqobjvar.mod L36-39, the dispatching costs: start-ups (L37), start-ups by type
  (L38) and load changes (L39). OBJ_PVT(R,T,CUR) is not cut at the end of the step, so
  the terms of a later vintage had a real coefficient, on a column that GAMS does
  not have.
- eqobjvar.mod L98-100 with cal_caps.mod L17-27, the costs on the flows tied to
  capacity (found by reading the file for the same omission): the terms of
  VAR_NCAP, the constant of NCAP_PASTI and the terms of VAR_SCAP. The years of these
  costs are cut at the end of the step, so they were 0 unless a later
  period has cost years inside the step, as with OBJ LIN.

Both now ask for the vintage in V, as the activity, trade, flow and storage costs
of the same row did already. EQ_ANNVAR (OBJANN YES, `src/model/eqobjann.jl`) uses
the same code and is corrected with it. In a run without TIMESTEP every vintage is
in V and nothing changes.

The effect before the change, in a stepped run with such data: extra columns in
EQ_OBJVAR for the vintages after the step (VAR_UPS, VAR_UPT, VAR_UDP). No other
equation of the step holds them, so with costs of 0 or more the optimum is the
same: the gate of demo12_absstp failed in layer 2, steps 1 and 2,
while the objective of each step agreed with GAMS's.

Also read for the same omission, with nothing to correct: the other terms of
`src/model/eqobj.jl` (EQ_OBJINV, EQ_OBJFIX, EQ_OBJSALV), `eqobjann.jl`,
`eqobjinv_prep.jl`, `eqobjfix_prep.jl`, the cost bounds of `eqbndcst.jl`,
`src/ext/dsc/prepret.jl` and `src/ext/stc/eq_obj.jl`.

The same omission is in other files. It is not corrected here; M1.3 change 89
corrects it:

- `src/ext/vda/cstbal.jl`, EQ_OBJBAL: the two sums over RTP_VINTYR (powerflo.vda
  L414 and L429). The second reader has seen the second one (L429) make a difference,
  in TIMES.jl against the same model without the later vintages: on the first step of
  demo12_steplin (OBJ LIN), with costs planted on trade flows, EQ_OBJBAL has 561 terms
  in each region for 449. The first one (L414, a grid's generation) has not been seen
  in a run.
- `src/model/equserco.jl`, `cal_caps!` (cal_caps.mod L17 through uc_flo.mod) and
  `uc_cap_online!` (uc_cap.mod L36-43). They can differ only where a user
  constraint of the step reads a period after it; not seen in a run.

Checks: `test/unit/test_objvar_stepped.jl` (new), on the first step of demo12_step3
and demo12_steplin with records planted for the period 2030: the vintage 2030 has no
term in any of the three dispatching costs nor in the two parts of cal_caps.mod,
and the vintage 2020 has one, two of them checked by hand. The seven tests
of the vintage 2030 fail on the code before the change. The tests of the stepped
cases demo12_step, demo12_step2, demo12_step3 and demo12_steplin against GAMS's
dumps and matrices, and of OBJANN, pass. The gate of demo12_absstp
passes with this change: layers 1 and 2 and the solves in all three steps (GAMS 54, both
variants, from the dump and from the DD files).
