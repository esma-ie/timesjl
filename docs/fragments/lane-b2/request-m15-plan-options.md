kind: request
target: docs/m15-plan.md
---
1. The list "Read by the translated code, never compared with GAMS as set by a
   run file": take out EOTIME (BOTIME stays), CUCSCAL and CUFSCAL, DEF_IEBD,
   TRIVINT, SHARELAX and SHARETOL, RUNTIMES, GDXPATH and MAXSOW (DEBUG YES and
   DATAGDX stay), and add after the list: "Change 17 (1 Jan 2027) has a crafted
   case for EOTIME, CUCSCAL, CUFSCAL, DEF_IEBD, TRIVINT, SHARELAX, SHARETOL,
   RUNTIMES, GDXPATH and MAXSOW; layers 1 to 3 pass on all of them, both
   variants."
2. The paragraph on %SYSTEM.LICENSELEVEL% that ends "initsys.mod L18 (the word
   `Runtime` in the title, with RUNTIMES set), is not followed; it does not
   touch the model." New: "is followed since change 17 (`qa_title`)."
3. "**To confirm.** MAXSOW (translated): ... nothing was compared with GAMS."
   New: "MAXSOW (translated): confirmed by demo12_optsow (change 17), which sets
   it: ALLSOW and the label order are GAMS's, and layers 1 to 3 pass." The
   sentence on SYSPREFIX stays to confirm.
4. The row "translated | 19" of the inventory's table: "9 of them have something
   pending" becomes "6 of them", "a report side in M1.6 (ANNCOST)" becomes "(ANNCOST,
   DISCSHIFT)", and "or no comparison with GAMS yet (OBJ STD, MID_YEAR, DISCSHIFT,
   VARCOST)" goes out: demo12_optstd has OBJ STD and DISCSHIFT, and TIMES-NZ and
   OTUS9r have MID_YEAR and VARCOST LIN.
5. Beside this plan, docs/release-notes.md: the item "These options are
   translated but have never been compared with a GAMS run that sets them" is out
   of date. New, two items in its place:

   - These options have been compared with GAMS, each on a small test case that
     sets it: `OBJ STD`, `DISCSHIFT`, `CUCSCAL`, `CUFSCAL`, `EOTIME`, `MAXSOW`,
     `DEF_IEBD`, `GDXPATH`, `RUNTIMES`, `SHARELAX NO`, `SHARETOL` and `TRIVINT`.
     `MID_YEAR` and `VARCOST LIN` have been compared on two full models that set
     them, TIMES-NZ and OTUS9r. TIMES.jl builds the same model as GAMS each time,
     and the small cases have the same optimum. One combination has not been
     compared: `VARCOST LIN` in a model with limits on total costs (`REG_BNDCST`,
     `REG_CUMCST`).
   - These options are translated but have never been compared with a GAMS run
     that sets them: `VINTOPT 2`, `MEMCLEAN NO`, `SHELL ANSWER` and `DEBUG YES`.
6. The same list of docs/release-notes.md: take out the item "`SHARELAX no` in
   small letters turns the relaxation off in TIMES.jl and leaves it on in GAMS
   (read)". Change 17 corrected it, and demo12_optprep compares it with GAMS.
