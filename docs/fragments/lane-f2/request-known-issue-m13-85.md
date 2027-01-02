kind: request
target: docs/m13-plan.md
---
For docs/release-notes.md (which the fragments tool cannot name as a target): one line for
"### Known issues", under "**The model**" (list of the tag v27.0.0; M1.3
change 85 corrects it on `main`). The list is for faults that can change a run, and this
one changes no row, column, bound, result or report, so it may also be left out:

- With dynamic timeslices, the preprocessed set RCS_COMBAL lacks the 'N' records of
  the timeslices that are turned off, which GAMS keeps (dynslite.vda L85). Nothing later
  reads them: the model and its results are the same.
