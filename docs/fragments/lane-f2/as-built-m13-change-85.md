kind: as-built
target: docs/m13-plan.md
before: ## Open items
---
## Change 85 as built (1 Jan 2027)

dynslite.vda L85-86 (v4.9.8) take the records of the timeslices turned off out
of two balance sets:

    RCS_COMBAL(R,T,C,S,BD)$NORTS(R,T,S) = NO;
    RCS_COMPRD(R,T,C,S,BD)$NORTS(R,T,S) = NO;

Both sets are declared over LIM (LO, FX, UP, N; setglobs.gms L40-41), and BD is
LO, FX and UP only (initsys.mod L71-73). So GAMS leaves their 'N' records
in place. `dynslite_reduce!` (`src/ext/vda/dynslite.jl`) took them out whatever
the label; it now tests the label.

- Where an 'N' record comes from: ppmain.mod L1225, for a commodity whose
  COM_LIM is 'N'. RCS_COMPRD gets 'FX' records alone (ppmain.mod L1228,
  powerflo.vda L387), so nothing changes there in any model.
- RTX_MARK (L89) is declared over BD itself (eqflomrk.mod L15) and can hold no
  'N': nothing to correct.
- The later readers of the two sets, each read in the source: the rows take LO
  and FX (eqcombal.mod L19), the bound of VAR_COMPRD FX (bndmain.mod L59), the
  reports BD (rptmisc.rpt L111), the base prices LO and FX (wrtbprice.mod
  L17-18). coef_ext.vda L47 removes every label, but only over RTCS_VARC, which
  no longer holds the slice. pp_qack.mod L49, bnd_elas.mod L38, powerflo.vda
  L387, resloadc.vda L55, eqdamage.mod L35 and coef_ext.abs L87-90 write LO, UP
  or FX. Three more are in files that are not translated: ppm_ext.mlf L24 reads
  FX, solputta.ans L159-160 read LO and FX, and coef_ext.cli L167 writes FX. A kept 'N' record therefore changes no row, no column, no right side
  and no report: the difference was in layer 1 only.

Checks: `test/unit/test_dynslite_reduce.jl` (new). Records of each label planted
in a timeslice that is off and in one that is on, on demo12_tsoff; its two tests
of the 'N' label fail on the code before the change. A second test set generates
demo12_tsoff with and without an 'N' record for every commodity in every
timeslice that is off: the two LPs are the same.

Found by the gate of demo12_abstso (M1.7 change 7): layer 1 on RCS_COMBAL, 18
records in GAMS alone, every one 'N', in both variants; layers 2 and 3 passed. With
this change the gate passes layers 1 to 3 (GAMS 54, both variants, from the dump and
from the DD files).

Left open, the same pattern in PRELEV: COM_BNDNET and COM_BNDPRD are declared
over LIM too (initmty.mod L220-221), and dynslite.vda L31-32 clear them over BD.
`dynslite_prelev!` clears every label. pp_prelv.vda L117-122 reads their 'N'
records before the include of PRELEV (L125) and no later statement does, so this
can show in layer 1 only.
