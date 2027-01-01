kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 17 as built (1 Jan 2027)

Crafted cases for the run options the code reads but no GAMS reference had set
(m15-g5 and the list of 14 Dec 2026). Lines are of v4.9.8. "Taken out" is
what changes in TIMES.jl's own model (REDUCE NO) when the one line that sets
the option is taken out of the case: a wrong value would show there. The GAMS
references are still to run.

| Option | GAMS lines that read it | TIMES.jl | Data that make it visible | Case; taken out |
| --- | --- | --- | --- | --- |
| OBJ STD | initmty.mod L421 (ALTOBJ 0); through ALTOBJ: ppmain.mod L146-165, L498-506, eqobjinv.mod L265, eqobjfix.mod L172. The other tests of %OBJ% ask for MOD, ALT or LIN | the DD reader sets ALTOBJ; `src/prep/ppmain.jl`, `ppmain_life.jl`, `src/model/eqobjinv_prep.jl`, `eqobjfix_prep.jl` | periods whose middle year is not the milestone year | demo12_optstd; 1,208 EQL_CAPACT rows, the objective's rows, EQ_PEAK, EQ_CUMFLO, and 24 rows more with it |
| DISCSHIFT | maindrv.mod L71; eqobjinv.mod L19, L76-80; rpt_obj.rpt L23, L34-35 | `discshift` | NCAP_DRATE, NCAP_ILED (demo12_objinv) | demo12_optstd (0.3); EQ_OBJINV and EQ_OBJSALV of both regions |
| MID_YEAR | maindrv.mod L71 | `discshift` | any investment | none needed: TIMES-NZ and OTUS9r set it |
| VARCOST LIN | coef_obj.mod L136; eqobjvar.mod L17; eqobj.mod L59; eqbndcst.mod L86-87; dynslite.vda L29; coef_alt.lin L43; rpt_obj.rpt L125 | `src/coef/coef_obj.jl`, `src/model/eqobj.jl` | any variable cost; cost bounds for eqbndcst.mod | none needed: TIMES-NZ and OTUS9r set it (no cost bounds there) |
| EOTIME | initsys.mod L36-41; init_ext.vda L120; bnd_cum.mod L13, L19, L27, L34; the climate files | `src/dd/compile.jl`, `src/ext/vda/init_ext.jl`, `src/model/bndmain.jl` | cumulative bounds to EOH; NCAP_BND N after EOTIME | demo12_optscal (2100); the names of 19 EQ_CUMFLO and 1 EQ_CUMNET rows and of their columns |
| CUCSCAL | eqmain.mod L17; bnd_cum.mod L39-40; eqcumcom.mod L26; equserco.mod L49; solputta.ans L195-196; sensis.stc L26-27; solve.stp L186 | `src/model/bndmain.jl`, `eqcumcom.jl`, `equserco.jl` | COM_CUMNET, COM_CUMPRD, a UC_CUMCOM (demo12_cumc) | demo12_optscal (400); 3 EQ_CUMNET, 1 EQ_CUMPRD, 2 EQE_UCR, 2 column bounds |
| CUFSCAL | eqmain.mod L16; bnd_cum.mod L23-24; eqcumflo.mod L39; uc_flo.mod L77; rptmisc.rpt L151-152; sensis.stc L23-24; solve.stp L188 | `src/model/bndmain.jl`, `eqcumflo.jl`, `equserco.jl`; `src/report/rptmisc.jl` | FLO_CUM, a UC_CUMFLO | demo12_optscal (25); 22 EQ_CUMFLO, 1 EQE_UCR, 18 column bounds |
| TRIVINT | coef_csv.mod L21, L33 | `src/model/coef_csv.jl` | simulated vintages (demo12_capvac) | demo12_optscal (10); 27 EQ(l)_CAPVAC rows, 20 EQ_ACTFLO and 20 EQ_PTRANS only without it |
| DEF_IEBD | preppm.mod L55; prepparm.gms L22, L26 | `src/prep/interp.jl` | bounds and shares with no interpolation option | demo12_optprep (3); 24 EQE_OUTSHR and 3 EQG_CPT only with it, 28 EQG_OUTSHR only without |
| SHARETOL | pp_qafs.mod L41-44, L58, L75, L77, L95-96 | `pp_qafs!` | small shares; a sum a little over 1 | demo12_optprep (0.01); EQ(l)_INSHR rows; QA log: 2 lines only with, 6 only without |
| SHARELAX | pp_qafs.mod L59, L76, L100 | `pp_qafs!` | shares whose sum is 1 | demo12_optsow (NO): share rows and 14 lines of the QA log. demo12_optprep (`no`): nothing, as it must; NO there instead changes 298 EQE_INSHR among others |
| RUNTIMES | initsys.mod L17-19 | `qa_title` | none needed | demo12_optprep (4.9.8), demo12_optsow (too long): the title line of the QA log |
| MAXSOW | initsys.mod L38, L107-108 | the DD reader | a name that is a number (1500) | demo12_optsow (5); the order of rows and columns, and ALLSOW |
| GDXPATH | initmty.mod L415-416; wrtbprice.mod L34; readbprice.mod L14; prepxtra.mod L81, L86, L91; init_ext.vda L141-149; spoint.mod L10 | `src/prep/elastic.jl`, `preppm.jl` | a run with TIMESED NO | demo12_optpath (`opt_`); only the name of the base-price file |

- **Corrected.** `SHARELAX no` left the relaxation off in TIMES.jl; the tests
  are `$IF`, which is case-exact, so GAMS leaves it on. The run title with
  RUNTIMES: `(v)` when it is set to nothing, Runtime in place of Restart at
  licence level 2, and a title longer than 43 places is cut in the QA log.
- **Checked and right as it was.** The folder `gamssave` (initmty.mod L416) has no
  effect on Linux. MAXSOW's label order and size of ALLSOW.
- **What the gates do not see.** Layer 2 matches rows and columns by name, so
  MAXSOW's order shows in the input dump (ALLSOW, the label order) and not in
  the matrix check. GDXPATH changes no model: the file name is looked at by hand.
- **Not reached by a case.** The read side of GDXPATH (readbprice.mod L14: U44);
  the word Runtime (from the source alone); GDXPATH's uses in init_ext.vda and
  spoint.mod, which are refused.
- **Solves.** Every case is optimal with HiGHS, and REDUCE YES and NO agree to
  1e-9 or better. demo12_optstd keeps 2005 a period of one year: with 2005 to
  2007 the demands of 2005 were met by the dummy imports.
