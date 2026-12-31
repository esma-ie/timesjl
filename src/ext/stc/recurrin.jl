# M1.3 change 71: the stochastic run switch as the files below maindrv.mod read it, and the `MX`
# macros of recurrin.stc (label MXPAR), which prep_ext.stc L23 includes.
#
# GAMS: maindrv.mod L33-35, initmty.stc L10, recurrin.stc L13-50, v4.9.8.
#
# Everything in recurrin.stc L18-50 is a compile-time directive: `$SETGLOBAL`, `$MACRO` and one
# declaration (L47, `PARAMETER RTCS_FRMX(R,T,C,S,S)`). Its effects are in the dumps already (the
# declaration of RTCS_FRMX, and the absence of the parameter RTCS_FR that ppmain.mod L739 then
# declares no more, G2). What TIMES.jl needs from it is which macros the later files expand:
# `mxpar_stc` says it. The macros themselves are used by the equations of the stochastic model
# (eqcapact.mod through eqmain.mod L64-65 `%MX%`, eqcombal.mod L110, eqpeak.mod L82, cal_*.mod and
# the other `RTCS_FR(...)` readers, equcrtp.vda L75): M1.3 change 74. Their multipliers RTP_SAFS
# and RCS_SSFR are filled by stages.stc (change 72). Before the ppm checkpoint only ppmain.mod
# L739-743 (v4.9.8) reads a macro of this file: `RTCS_FR%MX%` names the parameter L742-743 assign
# (`rtcs_fr_target_stc`).

"""
    stages_stc(tm) -> String

`%STAGES%` as maindrv.mod and the files it includes read it (preppm.mod L216, recurrin.stc L19 and
L37, the SOW tags of maindrv.mod L66-67): initmty.stc L10 sets it YES (global) whenever the run sets
STAGES, SPINES or SENSIS to YES in any case (initmty.mod L435-437, `\$IFI`); then maindrv.mod L33
sets it YES under STAGES, L34 `Yes` under SENSIS (scoped, so it hides the global YES: G62) and L35
YES under SPINES, in that order. `""` when none of the three is YES.

GAMS: maindrv.mod L33-35, initmty.stc L10, initmty.mod L435-437, v4.9.8.
"""
function stages_stc(tm)
    ifi(n) = uppercase(strip(gswitch(tm, n, ""), ['\'', '"', ' '])) == "YES"
    s = ""
    ifi("STAGES") && (s = "YES")      # maindrv.mod L33: $IFI %STAGES% == YES $SET STAGES YES
    ifi("SENSIS") && (s = "Yes")      # L34: $IFI %SENSIS% == YES $SET STAGES Yes
    ifi("SPINES") && (s = "YES")      # L35: $IFI %SPINES% == YES $SET STAGES YES
    return s
end

"""
    stages_on_stc(tm) -> Bool

preppm.mod L216 `\$IFI %STAGES% == YES \$BATINCLUDE prep_ext.stc`: case-blind, so true for a
STAGES, SPINES or SENSIS run (`stages_stc`).

GAMS: preppm.mod L216, v4.9.8.
"""
stages_on_stc(tm) = uppercase(stages_stc(tm)) == "YES"

"""
    mxpar_stc(tm) -> NamedTuple

The compile-time outcome of recurrin.stc L18-50 (label MXPAR), reached from prep_ext.stc L23 under
`stages_on_stc(tm)`:

- `varmac`: L19 `\$IF %STAGES%==YES \$SETGLOBAL VARMAC '1==1' SETGLOBAL VAS VAS` (case-exact: not
  under SENSIS, where %STAGES% is `Yes`).
- `need`: L21-25, the macros are needed with S_NCAP_AFS or S_COM_FR DEFINED, or %SPINES% YES
  (`\$IFI`). Without, L25 jumps to NONEED and L33 exits: %MX% stays empty (setglobs.gms) and no
  macro is defined, so `COEF_AF%MX%` is COEF_AF and so on.
- `mx`: L38 `\$SETGLOBAL MX MX`, on the DEFPAR path (L27: %TST% is YES, as %OBMAC% is YES on any
  GAMS from 23.0, initmty.mod L21 and recurrin.stc L13-14; so L28-30, the `\$error` and the
  `\$KILL S_NCAP_AFS S_COM_FR`, are never reached).
- `coef_afmx`: L46, `COEF_AFMX(R,V,T,P,S,BD)` is `COEF_AF(R,V,T,P,S,BD)*(1+RTP_SAFS(R,T,P,S,SOW))`
  under %STAGES% YES (`SUM(SOW,1+RTP_SAFS(...))` otherwise, L37); else L41 maps it to COEF_AF.
- `com_frmx`: L49, `COM_FRMX(R,T,C,S)` is `COM_FR(R,T,C,S)*(1+S_COM_FR(R,T,C,S,'1',SOW))` (with the
  same `SUM` form off %STAGES% YES); else L43 maps it to COM_FR.
- `rtcs_frmx`: L47-48, RTCS_FRMX is a parameter and `RTCS_FR(R,T,C,S,TS)` a macro,
  `RTCS_FRMX(R,T,C,S,TS)+SUM(SW_T2W(SOW,T,W,T0),RCS_SSFR(R,C,S,TS,W,T0))`; else L42 maps RTCS_FRMX
  to RTCS_FR.
- `prc_dynucmx`: under %SPINES% YES the macro comes from the SPINES section (L52-182, change 75);
  else L44 maps PRC_DYNUCMX to PRC_DYNUC.

DEFINED is read as having records (G35), as `hasdata` does for DAM_COST at preppm.mod L105
(`preppm!`); a DEFINED parameter with no record (an empty `//` list in a DD file) is U10.

GAMS: recurrin.stc L13-50, v4.9.8.
"""
function mxpar_stc(tm)
    stc = stages_on_stc(tm)
    spines = uppercase(strip(gswitch(tm, "SPINES", ""), ['\'', '"', ' '])) == "YES"
    afs, cfr = hasdata(tm, "S_NCAP_AFS", 6), hasdata(tm, "S_COM_FR", 6)
    need = stc && (afs || cfr || spines)                            # L21-25
    return (; varmac=stc && stages_stc(tm) == "YES",                # L19
            need, mx=need,                                          # L25, L38
            coef_afmx=need && afs, com_frmx=need && cfr, rtcs_frmx=need && cfr,   # L41-49
            prc_dynucmx=need && spines)                             # L44 (SPINES: L52-182)
end

"""
    rtcs_fr_target_stc(data) -> String

The parameter ppmain.mod L742-743 (v4.9.8; L740-741 in v4.9.7) assign, `RTCS_FR%MX%(RTC(R,T,C),S,TS)`: RTCS_FRMX when the run
declares it as a parameter (recurrin.stc L47, S_COM_FR DEFINED under STAGES; ppmain.mod L739
`\$IF NOT PARTYPE RTCS_FRMX PARAMETER RTCS_FR(R,T,C,S,S) //;` then declares no RTCS_FR), else
RTCS_FR (%MX% empty, or the macro of recurrin.stc L42 mapping RTCS_FRMX to RTCS_FR). Read from the
dump's symbol table, which holds GAMS's compile-time declarations (G2).

GAMS: ppmain.mod L739-743, recurrin.stc L42, L47, v4.9.8.
"""
function rtcs_fr_target_stc(data)
    s = get(data.dump.symbols, "RTCS_FRMX", nothing)
    return s !== nothing && s.kind === :parameter ? "RTCS_FRMX" : "RTCS_FR"
end
