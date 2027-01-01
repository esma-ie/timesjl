# M1.3 change 79: coef_ext.vda L75 (v4.9.8), `$IFI NOT %SENSIS%==YES OPTION CLEAR=RPCG_PTRAN;`, with %SENSIS% as
# maindrv.mod L33-36 leave it:
#
#     $   IFI %STAGES% == YES $SET STAGES YES                      (L33)
#     $   IFI %SENSIS% == YES $SET STAGES Yes                      (L34)
#     $   IFI %SPINES% == YES $SET STAGES YES                      (L35)
#     $   IF  %STAGES% == YES $SET SENSIS 'NO' SET OBJANN NO       (L36)
#
# So RPCG_PTRAN is kept when SENSIS is YES in any case and %STAGES% is not exactly YES at L36: SENSIS alone, or
# SENSIS beside STAGES (L34 writes `Yes` after L33). It is cleared in every other run, also with SENSIS YES beside
# SPINES YES (L35 writes YES after L34, so L36 sets SENSIS to NO): that row is the one a read of the switch as the
# run file wrote it gets wrong. The kept and cleared results of the unquoted rows are GAMS's (G116: maindrv.mod
# L33-36 and coef_ext.vda L75 run on GAMS 54.6.1 for the 64 combinations of the three switches; no TIMES model run).

using TIMES: coef_ext!, coef_ext_unported, coef_obj!, coef_alt!, coef_shp!, gset, gput!

isdefined(@__MODULE__, :PPM_DEMO12) || (const PPM_DEMO12 = joinpath(FIXTURES, "demo12_off_ppm"))
isdefined(@__MODULE__, :coef_obj_start) || include("coef_obj_case.jl")
isdefined(@__MODULE__, :COEF_EXT_CASE_SWITCHES) || include("coef_ext_case.jl")

@testset "coef_ext.vda L75: RPCG_PTRAN kept only when %SENSIS% is still YES after maindrv.mod L36" begin
    rec = ("REG1", "ELCTNGAS01", "ELCGAS", "ELC", "NRG", "ELC")
    base = coef_obj_start(PPM_DEMO12; switches=COEF_EXT_CASE_SWITCHES)
    coef_obj!(base); coef_alt!(base); coef_shp!(base)
    function kept(sw...)
        tm = deepcopy(base)
        delete!(tm.switches, "STAGES")                            # the case's own `STAGES NO`
        foreach(((k, v),) -> tm.switches[k] = v, sw)              # set here: the steps before are not the subject
        gput!(tm, "RPCG_PTRAN", Set([rec]))
        @test isempty(coef_ext_unported(tm))
        coef_ext!(tm)
        return rec in gset(tm, "RPCG_PTRAN").members
    end
    # cleared: %SENSIS% is not YES at L75
    @test !kept()
    @test !kept("SENSIS" => "NO")
    @test !kept("STAGES" => "YES")
    @test !kept("SPINES" => "YES")
    @test !kept("SENSIS" => "YES", "SPINES" => "YES")             # L35 then L36: SENSIS set to NO (red with the raw read)
    @test !kept("SENSIS" => "yes", "SPINES" => "yes")
    @test !kept("SENSIS" => "YES", "SPINES" => "YES", "STAGES" => "YES")
    # a SENSIS value that still carries quotes is not YES at L75, as before change 79 (a run file's single quotes
    # are gone when it is read, `run_switches`); not a statement about GAMS (U42)
    # GAMS takes a quoted YES as YES (G116: `$SET` drops the quotes); these two rows change with M1.5 change 18
    @test !kept("SENSIS" => "'YES'")
    @test !kept("SENSIS" => "\"YES\"")
    # kept: SENSIS YES in any case ($IFI), %STAGES% `Yes` at L36
    @test kept("SENSIS" => "YES")
    @test kept("SENSIS" => "yes")
    @test kept("SENSIS" => "Yes")
    @test kept("SENSIS" => "YES", "STAGES" => "YES")              # L34 after L33: `Yes`, L36 does not fire
    @test kept("SENSIS" => "YES", "STAGES" => "NO")
    @test kept("SENSIS" => "YES", "SPINES" => "NO")
    # the work sets of L76 are cleared in both
    tm = deepcopy(base); tm.switches["SENSIS"] = "YES"; coef_ext!(tm)
    @test all(isempty(gset(tm, n)) for n in ("TRACKPC", "RP_GRP", "CG_GRP", "RP_DCGG", "RTP_CAPYR", "RP_CGC"))
end
