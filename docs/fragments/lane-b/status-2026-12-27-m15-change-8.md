kind: status
---
- 27 Dec 2026: M1.5 change 8: the DD reader refuses the run options of
  #223 d1 to d4 (`src/dd/controls.jl`): the 17 names the source sets with
  `$SETGLOBAL` and leaves open to the run, set by the run (d3); MERGE YES (d4);
  ERR_ABORT NO (d2); MIXLP, NONLP, SOLMIP YES, GAMS_CGI WWW, DATAGDXI YES,
  the data loaded from a GDX file, POWERFLO and IREAUXBAL set by the run,
  VDA not YES, an extension argument of initmty.mod, and an option set
  where `run_switches` does not read it (d1). Unit tests on demo12 (CI);
  no open suite model or crafted case stops. The M1.5 inventory has 54
  lines to settle, from 88.
