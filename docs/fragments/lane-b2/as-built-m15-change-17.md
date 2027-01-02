kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 17 as built (1 Jan 2027)

Crafted cases for the run options the code reads but no GAMS reference had set
(m15-g5 and the list of 14 Dec 2026). Lines are of v4.9.8. "Taken out" is
what changes in TIMES.jl's own model (REDUCE NO) when the one line that sets
the option is taken out of the case: a wrong value would show there. Against
their GAMS references (v4.9.8, made on Linux, 2 Jan 2027) layers 1 to 3 pass on
all five cases, both variants, from the DD files and from the dump, and the QA
logs are equal.

| Option | GAMS lines that read it | TIMES.jl | Data that make it visible | Case; taken out |
| --- | --- | --- | --- | --- |
| OBJ STD | initmty.mod L421 (ALTOBJ 0); L426 leaves %CTST% empty. Read through ALTOBJ: ppmain.mod L146, L150, L164, L498, L506, eqobjinv.mod L265, eqobjfix.mod L172; also initmty.mod L424-425 (MACRO, VALIDATE), solve.stp L104, coef_alt.lin L49 and coef_ext.cli L144-154, which this case does not reach. The other tests of %OBJ% ask for MOD, ALT or LIN: initmty.mod L422-423, L427-432, ppmain.mod L145, L1043, L1047, eqobj.mod L59, eqobjvar.mod L15-16, eqcumflo.mod L20-35, eqcumcom.mod L19-23, eqbndcst.mod L84-87, rpt_obj.rpt L123-124, coef_alt.lin L41-56, equ_ext.cli L98-99. eqmain.mod L33 and L169-170 use it in file names and as an argument | the DD reader sets ALTOBJ; `src/prep/ppmain.jl`, `ppmain_life.jl`, `src/model/eqobjinv_prep.jl`, `eqobjfix_prep.jl` | periods whose middle year is not the milestone year | demo12_optstd; 1,174 EQL_CAPACT, 20 EQG_COMBAL, 18 EQ_CUMFLO and 22 EQ_PEAK rows, and 2 each of EQ_OBJFIX, EQ_OBJINV, EQ_OBJSALV and EQ_OBJVAR; 24 rows only with it (4 EQL_CAPACT, 4 EQ_ACTFLO, 16 EQ_PTRANS) |
| DISCSHIFT | maindrv.mod L71; eqobjinv.mod L19, L76-80; rpt_obj.rpt L23, L34-35 | `discshift` | NCAP_DRATE, NCAP_ILED (demo12_objinv) | demo12_optstd (0.3); EQ_OBJINV and EQ_OBJSALV of both regions |
| MID_YEAR | maindrv.mod L71 | `discshift` | any investment | none needed: TIMES-NZ and OTUS9r set it |
| VARCOST LIN | coef_obj.mod L136; eqobjvar.mod L17; eqbndcst.mod L86-87; rpt_obj.rpt L125. Not readers: initmty.mod L431, eqobj.mod L59 and coef_alt.lin L43 set it to LIN under OBLONG YES with OBJ ALT | `src/coef/coef_obj.jl`, `src/model/eqobj.jl` | any variable cost; cost bounds for eqbndcst.mod | none needed: TIMES-NZ and OTUS9r set it (no cost bounds there) |
| EOTIME | initsys.mod L36-41; init_ext.vda L120; bnd_cum.mod L13, L19, L27, L34; the climate files | `src/dd/compile.jl`, `src/ext/vda/init_ext.jl`, `src/model/bndmain.jl` | cumulative bounds to EOH; NCAP_BND N after EOTIME | demo12_optscal (2100); the names of 19 EQ_CUMFLO and 1 EQ_CUMNET rows and of their columns |
| CUCSCAL | eqmain.mod L17; bnd_cum.mod L39-40; eqcumcom.mod L26; equserco.mod L49; solputta.ans L195-196; sensis.stc L26-27; solve.stp L186 | `src/model/bndmain.jl`, `eqcumcom.jl`, `equserco.jl` | COM_CUMNET, COM_CUMPRD, a UC_CUMCOM (demo12_cumc) | demo12_optscal (400); 3 EQ_CUMNET, 1 EQ_CUMPRD, 2 EQE_UCR, 2 column bounds |
| CUFSCAL | eqmain.mod L16; bnd_cum.mod L23-24; eqcumflo.mod L39; uc_flo.mod L77; rptmisc.rpt L151-152; sensis.stc L23-24; solve.stp L188 | `src/model/bndmain.jl`, `eqcumflo.jl`, `equserco.jl`; `src/report/rptmisc.jl` | FLO_CUM, a UC_CUMFLO | demo12_optscal (25); 22 EQ_CUMFLO, 1 EQE_UCR, 18 column bounds |
| TRIVINT | coef_csv.mod L21, L33 | `src/model/coef_csv.jl` | simulated vintages (demo12_capvac) | demo12_optscal (10); 27 EQ(l)_CAPVAC rows, 20 EQ_ACTFLO and 20 EQ_PTRANS only without it |
| DEF_IEBD | preppm.mod L55; prepparm.gms L22, L26 | `src/prep/interp.jl` | bounds and shares with no interpolation option | demo12_optprep (3); 24 EQE_OUTSHR and 3 EQG_CPT only with it, 28 EQG_OUTSHR only without |
| SHARETOL | pp_qafs.mod L41-44, L58, L75, L77, L95-96 | `pp_qafs!` | small shares; a sum a little over 1 | demo12_optprep (0.01); EQ(l)_INSHR rows; QA log: 2 lines only with, 6 only without |
| SHARELAX | pp_qafs.mod L59, L76, L100 | `pp_qafs!` | shares whose sum is 1 | demo12_optsow (NO): share rows and 14 lines of the QA log. demo12_optprep (`no`): nothing, as it must; NO there instead changes 298 EQE_INSHR among others |
| RUNTIMES | initsys.mod L17-19 | `qa_title` | none needed | demo12_optprep (4.9.8), demo12_optsow (too long): the title line of the QA log |
| MAXSOW | initsys.mod L38, L107-108 | the DD reader | a name that is a number (1500) | demo12_optsow (5); the order of rows and columns, and ALLSOW |
| GDXPATH | initmty.mod L415-416; wrtbprice.mod L34; readbprice.mod L14; prepxtra.mod L81, L86, L91; init_ext.vda L141-149; spoint.mod L10 | `src/prep/elastic.jl`, `preppm.jl` | a run with TIMESED NO | demo12_optpath (`opt_`); only the name of the base-price file, `opt_demo12_optpath_dp.gdx` |

- **Corrected.** `SHARELAX no` left the relaxation off in TIMES.jl; the tests
  are `$IF`, which is case-exact, so GAMS leaves it on. The run title with
  RUNTIMES: `(v)` when it is set to nothing, Runtime in place of Restart at
  licence level 2, and a title longer than 43 places is cut in the QA log.
- **Checked and right as it was.** The folder `gamssave` (initmty.mod L416) has no
  effect on Linux. MAXSOW's label order and size of ALLSOW.
- **What the gates do not see.** Layer 2 matches rows and columns by name, so
  MAXSOW's order shows at the gate's first step, "DD files -> input", which
  compares ALLSOW and the whole label list (`dd_input`, scripts/m13_gate.jl), and
  not in the matrix check. EOTIME's cut of NCAP_BND N 2300 (init_ext.vda L120)
  shows in the sets and parameters, not in the matrix. GDXPATH
  changes no model: the file name was looked at by hand. GAMS left
  `opt_demo12_optpath_dp.gdx` in the case's solve folders, the name of
  wrtbprice.mod L34 in small letters, since the harness runs GAMS with lower-case
  file names.
- **Not reached by a case.** The read side of GDXPATH (readbprice.mod L14: U44);
  the word Runtime (from the source alone); GDXPATH's uses in init_ext.vda and
  spoint.mod, which are refused.
- **Solves.** Every case is optimal with HiGHS, REDUCE YES and NO give the same
  objective, and it is GAMS's (layer 3). demo12_optstd keeps 2005 a
  period of two years. With 2005 to 2007 its middle year is 2006, when the
  residual capacity of the demand devices has fallen on its way to 0 in 2010
  (prep_ext.vda L53-57: 0.8 of the 2005 value for RAPEELC, as in TIMES.jl), and
  the dummy imports meet the rest. So no case has a first period under OBJ STD whose
  middle year is not its milestone year.
