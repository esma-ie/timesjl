kind: as-built
target: docs/m13-plan.md
before: ## Open items
---
## Change 83 as built (1 Jan 2027)

eqdamage.mod L30 (v4.9.8) is

    LOOP(RDCUR(R,CUR), RXX(RTC)$DAM_COST(RTC,CUR) = YES);

RTC is named as a whole tuple, so the loop's R does not control it (G135).
Every RTC with a DAM_COST in a currency that any region discounts in enters
RXX. `dam_prep!` asked for the record's own region and dropped the records
GAMS keeps; it now asks whether any region discounts in the currency. The
two readings differ only where a region has a damage cost in a currency that
it does not discount in and another region does.

What such a record does in the later statements, each checked in the code:

| Lines | Effect | Code |
| --- | --- | --- |
| L31 | its commodity enters TRACKC | `trackc`, from `rxx` |
| L32, L38-40, L50-53 | DAM_TVOC, DAM_TQTY and DAM_ELAST as for any other record | from `rxx`; no change |
| L34-35 | without DAM_ELAST 'N', its balance is an equality with VAR_COMNET | from `rxx`; no change |
| L41-47, L64, L67, L140 | DAM_STEP, DAM_ELAST, DAM_COEF and DAM_NUM | from `trackc`; no change |
| L55-62, L69, L161 | DAM_SIZE, RTDAM and the final DAM_TVOC 'N' | from `rxx`; no change |
| L79 | no EQ_DAMAGE row: RTC(R,T,C) controls R, and the SUM over RDCUR(R,CUR) asks for the region's own currency | `eq_damage!`; no change |
| L93-110 | no term in EQ_OBJDAM: RDCUR(R,CUR) controls R. L116 is the same head in the non-linear form (refused) | `eq_damage!`; no change |
| L141-146 | bounds of VAR_DAM columns that no row creates | `bnd_dam!` bounds only columns that exist; no change. GAMS still stores the .UP values; no layer compares them (layer 1 takes sets and parameters, layer 2 the columns of the matrix) |
| L160 | RXX, TRACKC and DAM_TVOC cleared | no change |

Crafted case demo12_damcur (`reference/dd/README.md`): REG2 has damage costs
in MUSD, which only REG1 discounts in, and REG1 one in MGBP, which no region
discounts in. Without an exchange rate preppm.mod L27-28 do not run curex.gms,
whose L82 would remove such records. From the DD files, TIMES.jl alone, the
change adds 6 EQE_COMBAL rows and 6 VAR_COMNET columns (REG2's TOTCO2) with
REDUCE YES and with NO, and changes no other row, column or bound; RTDAM goes
from 6 to 18 records, DAM_SIZE from 24 to 72. REG1's GAS stays out.

Checks: `test/unit/test_eqdamage_damcur.jl` (new; its first test set fails on
the code before the change), the damage tests of M1.3 change 69b and M1.5
changes 9 and 23, and the order fingerprint of demo12_dam (made from the
pre-solve state, so it does not run `dam_prep!`; the tests do). Every other
crafted case with DAM_COST data has it in MEuro05, which both regions
discount in, so its RXX is unchanged.

Parity (1 Jan 2027): the GAMS reference of demo12_damcur is made, with CPLEX
and HiGHS, both variants. Layers 1 to 3 pass from the DD files (24
comparisons) and from GAMS's input dump (22); none fails. The model has 3,264
rows and 4,564 columns with REDUCE as run, 8,726 and 9,748 with REDUCE off,
the same in GAMS and TIMES.jl. The second reader also compared `dam_prep!`
with the verbatim GAMS lines on 60 random states: 19,231 records, no mismatch
at 1e-9.

The same pattern elsewhere. The v4.9.8 source was searched for a LOOP that
controls R and an assignment whose left side names, without indexes, a tuple
set holding a region. Besides L30 there are three:

- rpt_dam.mod L16, the same statement: not translated yet (M1.6 change 16).
  Its RXX must be taken over the regions in the same way.
- powerflo.vda L81, `GR_GID(TRACKC)$(GR_GID(TRACKC)=DONE) = MY_F` in the loop
  over GR_ARC(R,C,REG,COM) of L76: read over all of TRACKC, as GAMS does
  (`src/ext/vda/powerflo.jl`).
- solve.stp L232, `VAR_BLND.L(RT_PP,BLE,OPR)=0`, in the loop over R that
  L199 opens in one of its forms: read over all of RT_PP, as GAMS does
  (`src/model/bnd_stp.jl`).

eqobsalv.mod L55, `SALV_INV(OBJ_SUMSI(RTP,K))$NCAP_CPX(RTP)` in a loop over
the last period, is the same rule with a year: read over every RTP
(`src/model/eqobjfix_prep.jl`). The search was by script over the source text.
It does not see a tuple set that reaches a statement as a batch-include or
macro argument.
