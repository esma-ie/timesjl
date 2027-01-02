kind: request
target: docs/m15-plan.md
---
Waits for James's yes to a change of the known-issue list of the tag v27.0.0. Items 1 to 4
of this request are placed (2 Jan 2027).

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
