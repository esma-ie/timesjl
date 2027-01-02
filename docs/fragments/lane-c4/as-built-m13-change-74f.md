kind: as-built
target: docs/m13-plan.md
before: ### Left open by changes 74a and 74b (1 Jan 2027)
---
### Change 74f as built (2 Jan 2027)

The power-flow grid and the gas grid in a run with STAGES YES, v4.9.8. Change
73 had already put the tags on every row and term of powerflo.vda. One function
was wrong, `powerflo_vars!`, and the gas grid does not exist in such a run.

Two things hold for SPINES YES too, which sets STAGES YES (maindrv.mod L35):
the declarations of L209-219 and the clear of GG_KGF. The rows do not: there
equ_ext.vda L74 makes %VAR% the macros `Z_` of recurrin.stc L127-175, and those
of the capacities read SOW 1 alone (L147-154), so L279, L285-287 and L351-358
take VAS_XCAP, VAS_CAP and VAS_NCAP at SOW 1. That is change 75 and is not in
TIMES.jl. The table is for STAGES YES.

The texts of L209, L211, L229, L231, L254, L283, L349 and of the tags in L407
are what GAMS 54 makes of them at the place of the line: compile-only programs
that include maindrv.mod and write the expanded text with `$ECHO` (2 Jan
2027). The other lines follow from the same values of the tags.

| powerflo.vda (v4.9.8) | Text under STAGES YES | TIMES.jl | Before this change |
| --- | --- | --- | --- |
| L209-211: GRIDIO, XCAP (positive), COMAUX (free); L401: GRIDIO again | `VAS_GRIDIO(R,YEAR,C,C,S,IO,WW)`, `VAS_XCAP(R,YEAR,ITEM,WW)`, `VAS_COMAUX(R,T,C,S,WW)` | `powerflo_vars!` | **wrong**: the VAR_ names whatever the tags, so every builder stopped with a `KeyError` |
| L213-219: the row declarations | `ES_GR_x(..,T,WW)` | `eqtag`, `swt` | right |
| L224: the reference node's angle | `VAS_COMAUX.FX(R,T,C,S,SOW)=EPS`: every T, S and SOW | `bnd_powerflo!` | right on the columns the rows made, once they are declared |
| L229: the discrete candidate lines | `SUM(SW_TSW(SOW,V,W),VAS_DNCAP(r,v,p,W),unit)`: one bracket pair holds both the sum and `,unit`, so by the text it does not compile (not tried) | refused in every run (`ptdf_mip`) | not reached |
| L231: VAR_GRVIRT | `SUM(IE(XPT),VAS_IRE(r,t,t,p,'ACT',s,ie,SOW))` | `grvirt!` | right |
| L234-246: GR_CAPUP, CAP_BND, RTP_VARP of a candidate line | no tag: the deterministic CAP_BND alone. An S_CAP_BND bounds VAS_CAP (bnd_set.mod L31-33) and does not change GR_CAPUP | `ptdf_candidates!` | right |
| L247: the virtual flow is free | `VAS_IRE.LO(..,'EXP',SOW)=-INF`, every SOW | `bnd_powerflo!` | right |
| L254-340: POWFLO, PTDFLO, VIRTCAP, VIRTBND, GENALL, DEMALL | the row at `SW_T(T,SOW)`, every variable at `,SOW` | `eq_gr_powflo!` to `eq_gr_demall!` | right |
| L343-358: XBND | the capacity as `SUM(SW_TSW(SOW,V,W),VAS_NCAP(R,V,P ,W))`: the SOW alive in the vintage's period | `eq_gr_xbnd!` (`at = v`) | right |
| L363-370: IREAUX in EQ_COMBAL and EQ_PEAK | `,SOW` | `ireaux!` | right |
| L402-433: OBJBAL | `EQ_OBJBAL(RDCUR(R,CUR),SOW)`; L407-408 set %SOW% to `,WW` inside `SUM(SW_TSW(SOW,T,WW),..)` | `eq_objbal!` (`at = t`) | right |
| L437-459: RPTB | the reports of a stochastic run | not translated | not reached |

**gasgrids.vda.** It has no tag: its rows name `VAR_IRE` and `VAR_ACT`, which
a stochastic run has not declared when they are compiled. It is never
compiled there: init_ext.vda L133 (`$ IF %STAGES%==YES $CLEAR GG_KGF`) empties
GG_KGF at compile time, and L8 exits at each of the three includes. Seen in
GAMS 54: with GG_KGF data, CARD(GG_KGF) is 0 at all three under STAGES YES and
positive without it. So a gas pipeline is an ordinary trade process in a
stochastic run. Nothing is refused and nothing was to be translated; the DD
reader already does the clear. A SENSIS run has %STAGES% `Yes`, is not
cleared, and keeps its gas grid (change 76). Only GG_KGF is cleared: GG_PRBD
still makes the gas nodes grid nodes (L42-51).

Two crafted cases reach the lines above: demo12_stcgrid the phase-angle rows,
the trade bound and the costs, demo12_stcptdf the PTDF rows (L70 takes the
reactance off each node with PTDF data, so one grid cannot have both). Some
terms are in neither, and were checked by reading only (U60):

- ES_GR_GENALL: the imports (L298-303) and the net storage output (L304-306);
- ES_GR_DEMALL: the exports (L325-331) and the withdrawals (L336-338);
- EQ_OBJBAL: the cost on VAS_COMPRD (L409-410);
- an uncertain coefficient: no case has S_COM_FR (RTCS_FR, L297 and L323) or
  S_FLO_FUNC (RTP_FFCS, in the flow term of L296, L322 and L415). What differs
  by SOW is the investment cost (S_NCAP_COST) and the bound of VAS_CAP
  (S_CAP_BND), so no row of powerflo.vda has another coefficient in another SOW.

The two variants of demo12_stcgrid have different optima, 24,279,472.94 with
REDUCE YES and 24,239,930.26 with REDUCE off, in TIMES.jl (HiGHS) and in GAMS (D99):
ES_GR_XBND counts the capacity of a line only where PRC_CAP holds (L349-358).
With REDUCE off REG1 has PRC_CAP for the line and for IMPELC1, both without a
cost, so its trade bound costs nothing to widen; REDUCE YES takes PRC_CAP away
(pp_reduce.red L20-43), and REG1's bound then reads the line's capacity in
REG2, which has a cost. Without `pfx.dd` the optima are equal. The whole LP
equals GAMS's in both variants (layer 2 at 1e-9, 2 Jan 2027).

The crafted case demo12_stcptdf has the PTDF rows, with a candidate line whose
cost and capacity bound differ by SOW. TIMES.jl makes 7,243 rows and 9,803
columns with REDUCE YES, 17,969 and 20,007 with REDUCE off, among them 96 rows
ES_GR_PTDFLO, 184 ES_GR_VIRTCAP and 23 ES_GR_VIRTBND in each, and the optimum
24,236,117.74 in both (HiGHS). Its GAMS reference was made on 2 Jan 2027, and
the whole LP equals GAMS's in both variants (layer 2 at 1e-9). Both cases have
rows worked out by hand in `test/unit/test_stc_grid.jl`.
