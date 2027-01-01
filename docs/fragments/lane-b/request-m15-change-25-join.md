kind: request
target: docs/m15-plan.md
---
For the join of M1.5 changes 18 and 25.

1. "Change 25 as built", the first two items, in place of "The value
(`var_uc_value`, G132): ..." and "The licence level (K3): ...":

- The value (`var_uc_value`, G132). The table of the run's controls
  (`maindrv_switches`, change 18) holds VAR_UC as GAMS has it where the run
  reaches maindrv.mod, so initmty.mod L447 (a stepped run) and L448 (licence
  level 2) have acted in it, each in its place among the run's own lines: a
  `$SETGLOBAL VAR_UC NO` before `$BATINCLUDE initmty.mod` is YES there, one
  after it is NO. Only eqmain.mod L197 is left to apply: with UC_TIME or
  UC_UCN data a global, or no value, becomes YES, and a `$SET` of the run
  file stays. `var_uc` compares the result in capitals, `var_uc_anycase`
  without regard to case, for pp_qack.mod L53 alone.
- The licence level (K3): `maindrv_switches` puts the `licence_level` of
  `run_model` and `run_switches`, which is also the `--licence-level` of
  `scripts/run_dd.jl`, in the switch table under `SYSTEM.LICENSELEVEL` when it
  is not 0, so it goes along with the switches from state to state. The gate
  and the probes give none: level 0. The value of VAR_UC in a table made from
  a run file has L448 in it already; the key is read for a table made by hand.
  The other test of the level in the source, initsys.mod L18 (the word
  `Runtime` in the title, with RUNTIMES set), is not followed; it does not
  touch the model.

2. The same section, in place of the item "`run_switches` (`src/run.jl`) keeps
whether the run file wrote ...":

- The table says what its VAR_UC is, under `VAR_UC_SCOPE`: SET (a `$SET` of the
  run file), SETGLOBAL (a global, the run's or the source's), or UNSET (no
  value, in a run with TIMESTEP or at licence level 2: a TIMESTEP or a
  `$DROPGLOBAL VAR_UC` after initmty.mod). A table made by hand without it, for
  a state that starts from a GAMS dump, has no place for its lines: no VAR_UC is
  read as YES in a stepped run, at level 2 or with the data, and another value
  than YES is an error in such a run.

3. The same section, in place of "A scoped value other than YES stops a stepped
run and a stochastic run, as solve.stp L14 and stages.stc L21 do
(`var_uc_stages!`).":

- A stepped run whose value is not YES stops, whatever set it (solve.stp L14),
  and so does a stochastic run with a scoped value other than YES (stages.stc
  L21, `var_uc_stages!`). In `run_model` the DD reader meets both lines first
  and stops there; `var_uc_value` and `var_uc_stages!` stop a state built from a
  table.

4. The same section, the table "Every read of %VAR_UC% in the source", the row of
initmty.mod:

| initmty.mod L445-448 | sets YES in a stepped run, and at licence level 2 | compiled by the DD reader (`maindrv_switches`); `var_uc_value` for a table made by hand; the level as `run_model` is given it (K3) |

5. "Change 18 as built", the last open item: "VARCOST and VAR_UC set by the run
file's own `$SET` are not followed through every read" holds for VARCOST only now.

6. `scripts/m15_controls.toml`, `[VAR_UC]`, the note (not a shared document, and
not this lane's file), in place of "Unset or a global value becomes YES ... stops a
stepped (solve.stp L14) and a stochastic run (stages.stc L21).":

Unset, or a global set before $BATINCLUDE initmty.mod, becomes YES in a stepped
run (initmty.mod L447) and at licence level 2 (L448; the licence_level of
run_model); a global set after it replaces that YES; UC_TIME or UC_UCN data make
either YES (eqmain.mod L197); the run file's own $SET hides all three
(maindrv_switches, src/dd/controls.jl; var_uc_value, src/model/equserco.jl). A
value other than YES stops a stepped run (solve.stp L14), a scoped one also a
stochastic run (stages.stc L21).

7. `scripts/m15_controls.toml`, `[BOTIME]`, the `pending` text, in place of "Not
refused and not followed through every read: VARCOST and VAR_UC set by the run
file's own $SET.":

Not refused and not followed through every read: VARCOST set by the run file's own
$SET (VAR_UC is followed since M1.5 change 25: see [VAR_UC]).
