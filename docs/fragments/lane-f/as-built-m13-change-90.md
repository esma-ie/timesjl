kind: as-built
target: docs/m13-plan.md
before: ## Open items
---
## Change 90 as built (2 Jan 2027)

Corrections of change 61 (gas grids, gasgrids.vda v4.9.8), found while M1.7
change 3 compared `gasgrids_main!` with gasgrids.vda run by GAMS itself on random
grids. They are in the code of M1.7 change 3.

1. **L35, the density of a node.**
   `LOOP(GR_GRID(J,TRACKC), GG_DENS(R,C)$((NOT GG_DENS(R,C))$GR_GRID(J,R,C)) = GG_DENS(TRACKC))`.
   Change 61 read it as changing nothing. TRACKC is named whole, so it does not
   control R and C (G179): every node of the grid without a density takes that
   of the first node that has one. Without it the node is no gas-grid node
   (L36-44), and its end of each pipeline has no EQ_GG_MFLO, EQ_GG_MBND,
   EQ_GG_PDIF1, EQ_GG_PDIF2, EQ_GG_HLEV, EQ_GG_STEP, EQ_GG_PRIO or EQ_GG_WEYMST.
2. **Explicit zeros.** An EPS in GG_KGF, GG_KLP, GG_GAMMA, GG_PRBD or GG_DENS is a
   record: it counts in `$GG_KGF(..)` and `NOT` (L47-50, L86), in `$=` (L53-54)
   and in the products of L80-92. Change 61 dropped some of them.

A third one came with the first reading of M1.7 change 3. L8,
`$IFE NOT CARD(GG_KGF) $EXIT`, counts the data of the run when GAMS compiles it,
in each of the three includes. `gasgrids_main!` and `gasgrids_decl!` asked for GG_KGF as it was by
then, which is empty when fillparm.gms has reset an option that stands
alone, or L94 has cleared every pipeline. DECL then kept the EQ_IRE rows that
L111-113 delete. Now `gasgrid_on` answers for every such test:

| Test | Where | Answer |
| --- | --- | --- |
| `CARD(GR_PTDF)+CARD(GG_KGF)` | init_ext.vda L135 | `data_switches!`, with `gasgrid_on` |
| `DEFINED PRC_REACT` | init_ext.vda L134; mod_vars.mod L95 | the switch POWERFLO. In a dump made after powerflo.vda has emptied the data, GR_TOP is declared (powerflo.vda L16), which tells the same |
| `CARD(GG_KGF)=0` | powerflo.vda L198 | `gasgrid_on` (`powerflo_prep!`) |
| `NOT CARD(GG_KGF)` | gasgrids.vda L8 | `gasgrid_on` (`gasgrids_main!`, `gasgrids_decl!`; `eq_gg!` through POWERFLO and GG_RTPC) |
| `CARD(GG_PP)` | gasgrids.vda L30 | `gasgrid_switches!`: the switch SOLMIP |
| `DEFINED GG_MM` | mod_ext.vda L54 | the same as L8 (GG_MM is declared at L26): the rows `eq_gg!` makes |

The input and init states show the fact by the records. Later the switch is
carried along. A dump shows it at every checkpoint: GG_M1 is declared only past
L8, and a GAMS dump gives VAR_GG_Y the type binary under SOLMIP YES (L106). With
STAGES YES init_ext.vda L133 clears GG_KGF first, so the answer is no, as in
change 74f.

What the random grids show. gasgrids.vda run by GAMS on 680 grids: the data
statements agree at 1e-12, and every row, column, bound and type at 1e-11 on the
656 grids for which GAMS makes a matrix. With the code of v27.0.0 the second
reader found 48 of 61 linear grids different in the data and 38 of 51 in the
matrix. On demo12_ggpp's data without GG_PP and without REG2's density the
objective of v27.0.0 is 0.17 % low. demo12_gg and demo12_gg2 give a density for
both nodes, so they are unchanged.

The docstring of `bnd_gasgrids!` (gasgrids.vda L115-126) still cites v4.9.7. It is
left so on purpose: M1.3 change 87, on another branch, rewrites that function and
cites v4.9.8 there.
