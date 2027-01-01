kind: request
target: docs/m15-plan.md
---
1. The list "Read by the translated code, never compared with GAMS as set by a
   run file": take out EOTIME (BOTIME stays), CUCSCAL and CUFSCAL, DEF_IEBD,
   TRIVINT, SHARELAX and SHARETOL, RUNTIMES, GDXPATH and MAXSOW (DEBUG YES and
   DATAGDX stay), and add after the list: "Change 17 (1 Jan 2027) has a crafted
   case for EOTIME, CUCSCAL, CUFSCAL, DEF_IEBD, TRIVINT, SHARELAX, SHARETOL,
   RUNTIMES, GDXPATH and MAXSOW; their references are to run."
2. The paragraph on %SYSTEM.LICENSELEVEL% that ends "initsys.mod L18 (the word
   `Runtime` in the title, with RUNTIMES set), is not followed; it does not
   touch the model." New: "is followed since change 17 (`qa_title`)."
3. "**To confirm.** MAXSOW (translated): ... nothing was compared with GAMS."
   New: "MAXSOW (translated): demo12_optsow sets it (change 17); its reference is to run."
4. The row "translated | 19" of the inventory's table: "no comparison with GAMS
   yet (OBJ STD, MID_YEAR, DISCSHIFT, VARCOST)" becomes "no comparison with GAMS
   yet (OBJ STD, DISCSHIFT: demo12_optstd, to run)".
5. Beside this plan: the item of docs/release-notes.md "These options are
   translated but have never been compared with a GAMS run that sets them".
   Once the five references pass, take out the twelve options of change 17
   (VINTOPT 2, MEMCLEAN NO, SHELL ANSWER and DEBUG YES stay). Until then the
   item is true as it stands.
