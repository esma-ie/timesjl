kind: status
---
- 26 Dec 2026: lane C (harness item pfts-lists): with %POWERFLO% YES the
  probe's ppmain_tslvl step no longer compares PRC_MAP at prelv, and with
  %POWERFLO% YES and GR_PTDF data its ppmain_life step no longer compares
  NCAP_BND (`ppmain_tslvl_symbols`, src/prep/ppmain_prelv.jl;
  `ppmain_life_symbols`, src/prep/ppmain_life.jl). powerflo.vda, included at
  pp_prelv.vda L114, adds PRC_MAP(R,'DISTR',P) at L55 for a line within a
  region and sets NCAP_BND(GR_CANDID,'UP') = MAX(EPS,...) at L180 (inside
  `IF(DFUNC`, L172; DFUNC from GR_PTDF, L44-45); the pp_prelv step compares
  both at prelv. The translation was right and is unchanged. Probe on the
  crafted v4.9.8 references, the nightly's 18 pf-ts cases plus demo12_pfd,
  demo12_pfdf and demo12_pfx, both variants: 0 FAIL (1470 step lines, all
  PASS); the 12 FAIL lines of probe-crafted-pf-ts (22-25 Dec) are gone.
