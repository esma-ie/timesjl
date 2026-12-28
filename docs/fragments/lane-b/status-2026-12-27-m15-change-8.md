kind: status
---
- 27 Dec 2026 (split 28 Dec 2026): M1.5 change 8: the DD reader refuses the run options of
  #223 d1 to d4 (`src/dd/controls.jl`): the 17 names the source sets with
  `$SETGLOBAL` and leaves open to the run, set by the run (d3); MERGE YES (d4);
  ERR_ABORT NO (d2); a solve method other than LP, SOLMIP YES, GAMS_CGI WWW,
  DATAGDXI YES with DATAGDX YES, the data loaded from a GDX file, POWERFLO and
  IREAUXBAL set by the run, VDA not YES, an extension argument of initmty.mod
  with stage files (d1). Each is exact where GAMS reads its switch, but four
  cases the lane's switch table names (SOLMIP after a run file's `$SET DSC YES`;
  MIXLP, NONLP, SOLMIP under SOLVE_NOW NO; VDA `Yes`; d3). An option set
  in a form `run_switches` reads otherwise than GAMS moved to M1.5 change 18 (James,
  28 Dec 2026). Unit tests on demo12 (CI). The M1.5 inventory has 56 lines to
  settle, from 88.
