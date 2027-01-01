# M1.6 change 5 (docs/m16-plan.md, "The changes", row 5): sol_flo.red and sol_ire.rpt as
# rptlite.rpt L141-144 include them, TIMES v4.9.8 (src/report/sol_flo.jl, src/report/sol_ire.jl,
# `rptlite_flows!` in src/report/rptlite.jl).
#
# 1. A hand-made dump (Arrow format v1), in a temporary folder. One region, twelve processes:
#    PA  an activity variable, its flows substituted (RP_PGACT, RPC_ACT, RPC_FFUNC, RPC_EMIS)
#    PB  in RPC_ACT but not in RP_PGACT: its flows are flow variables (L18 only)
#    PN  no activity variable (NO_ACT), ordinary flows (L25, L27); a FLO_FUNC flow from the
#        activity L25 sets (L34 after L25). It is in NO_ACT and in RPC_ACT, a combination no
#        TIMES run makes: ppmain.mod L839 clears RPC_ACT, and after it pp_reduce.red L65 and
#        L87 write it for no NO_ACT process (the header of src/report/sol_flo.jl).
#    PK  no activity variable, a trade process (L26, L28), with its commodity in RPC_AIRE. A
#        combination pp_reduce.red cannot make: RPC_AIRE is on processes of RP_PGACT (L68), and
#        NO_ACT holds none of those (L71, L76; ppm_ext.vda L73-74). It is here to show that the
#        statements run in GAMS's order; no TIMES run depends on that order.
#    PI  a trade process with trade variables and auxiliary flows; with RPC_PG, RP_AIRE and a
#        PRC_ACTFLO but not in NO_ACT: L26 and L28 give it no activity (NO_ACT alone)
#    PJ  a trade process whose trade flow REDUCE gave by the activity (RPC_AIRE); its C2 is in
#        RPC_AIRE and RTPCS_VARF but not in RPC_IRE: no PAR_IRE (L14, L15)
#    PV  a vintaged process with shape entries (RTP_FFCX under PRC_VINT)
#    PF  NO_ACT with a flow of RPC_PG, but not in RP_FLO: L25 and L27 give it no activity; in
#        RPC_IRE for EXP, but not in RP_AIRE: nor do L26 and L28
#    PG  in RP_FLO with a flow of RPC_PG, but not in NO_ACT: L25 and L27 give it no activity
#    PH  NO_ACT, a trade flow under RP_AIRE, but its commodity not in RPC_PG: L26 and L28 give
#        it no activity. In RPC_IRE and RTP_VINTYR but not in RTPCS_VARF: no PAR_IRE (L14)
#    PM  NO_ACT with a flow term (L25, L27) and a trade term (L26, L28): at S1 both, so L26
#        replaces what L25 gave (`$=`, not a sum of the two); at S2 the trade sum is zero, so
#        L26 leaves what L25 gave. A hand-made combination (RP_FLO and RPC_IRE on one process).
#    PT  in RP_PGACT and RPC_ACT, but with no timeslice in PRC_TS and no PRC_ACTFLO: outside
#        the domain of L21 and L22
#    The values the tests expect are written as the GAMS expression, in its order.
#    Conditions with a row that only the condition excludes:
#    - at L18 each of R, V, T, P, C and S; v in V on RTP_VINTYR (L21); t in T on
#      RTP_VINTYR (the stops of L22, L25 and L26: PV, PN and PK at the period 2000, with no
#      PRC_ACTFLO); membership of RTP_VINTYR (L21); v in V on F_IOSET (L19);
#    - L21, L22 `$PRC_TS`: VAR_ACT of PV at S2 (PRC_TS has S1 only);
#    - L21 `$=` against `=`: VAR_FLO of PA for CE2 at S2, written by L18; L21's sum is zero
#      there (CE2 is not in RPC_ACT) and no later line assigns it;
#    - L25, L27 RP_FLO (PF) and NO_ACT (PG); L26, L28 RPC_PG (PH), NO_ACT (PI) and RP_AIRE
#      (the EXP flow of PK); L22 RP_PGACT (PB) and, for its stop, PRC_TS (PT);
#    - L26 `$=` after L25, L28 after L27 (PM);
#    - L34 RTPCS_VARF: PV's C2 at ANNUAL has an ACT_FLO and an activity below it but is not
#      in RTPCS_VARF; sol_ire.rpt L14 RTPCS_VARF (PH);
#    - sol_ire.rpt L15, for its stop: RPC_AIRE (PI), RTPCS_VARF (vintage 2000 of PJ, in
#      RTP_VINTYR at 2020 only), RTP_VINTYR (vintage 2020 of PJ), RPC_IRE (C2 of PJ).
#    Each was checked on 31 Dec 2026 by taking the condition out of the code, one at a time:
#    a test turns red.
#    Index filters with no row of their own. Each was taken out of the code on 31 Dec 2026, one
#    at a time, and every test stayed green: the dump has no member that only that filter
#    excludes.
#    - src/report/sol_flo.jl: r and p on RTP_VINTYR; r, p and c on RPC_ACT (L21, L22); s on
#      PRC_TS; r, p and c on RPC_PG (L25, L27); r, p, c and ie on RPC_IRE (L26, L28); s on the
#      records of VAR_FLO and VAR_IRE that L25 to L28 read; r, v, t and p on the records L27
#      and L28 run over; r, s and ts on RS_TREE; r, t, p, c and s on RTPCS_VARF (L34, L40); com
#      on RPC_ACT (L35); cg1 and com on FS_EMIT.
#    - src/report/sol_ire.jl: r, p, c and ie on RPC_IRE; r, t, p, c and s on RTPCS_VARF; r, t,
#      p, com, s and io on F_IOSET.
#    The divisions of sol_flo.red L22, L25 and L26 (the known difference K5 of
#    docs/known-differences.md: `_sf_inv_actflo`). The dump has a PRC_ACTFLO for every member
#    of the three domains, also where the variable has no record (vintage 2000 of PV for L22,
#    CX of PN and vintage 2000 of PM for L25, vintage 2000 of PK and of PM for L26), and none
#    or one that the tests remove just outside them (PB, PT, vintages 1990 and 2000 of PA for
#    L22; PF, PG, vintage 2000 of PN for L25; PF, PH, PI, vintage 2020 of PK and of PM for L26). The tests take one entry out
#    or make it EPS: a stop naming the line inside a domain, with or without a variable
#    record; no stop and the same values outside. The same for the division of sol_ire.rpt L15,
#    which is GAMS's own execution error and not part of K5.
# 2. With ENV["TIMESJL_LAYER4_REFERENCE"] (reference run folders of TIMES_Demo demo12 or of a
#    crafted case, `;` between them), not in CI: `rptlite!` and `rptlite_flows!` on `postsolve/`
#    against `final/` (layer 4, 1e-6 and exact). PAR_FLOM, PAR_IRE, PAR_IREM and VAR_ACT pass.
#    Two symbols are changed again by later report lines, which this change does not translate:
#    PAR_FLO passes once rptmisc.rpt L84 (the storage output flows) is applied to it, and
#    F_INOUTS is compared only where rptlite.rpt L130 left F_IOSET empty (rptmisc.rpt L108
#    clears it, so `final/` has none).
#    TIMES_Demo is CC BY 4.0 (redistribute = "public", reference/suite.toml, reference/crafted.toml).

using Test, JSON
using TIMES: ReportState, postsolve_state, run_reports!, layer4, worklist, mismatches, rpt_set, rpt_param, rpt_records,
             rpt_level, rpt_marginal, rpt_put!, GamsParam, gv, sol_flo!, sol_ire!, sol_pgprim, rptlite_flows!,
             RPTLITE_STEP, RPTLITE_FLOWS_STEP
using TIMES.Reference: SV_EPS, read_symbol, load_dump

module SolFloHelpers
import JSON, TIMES
const Arrow = TIMES.Reference.Arrow

"""
Write a dump folder: `syms` is a list of (name, :set, domain, members), (name, :parameter, domain,
records) with records a list of labels => value (`:eps` for EPS), (name, :variable, domain,
records) with records a list of labels => (level, marginal) (a positive variable; `:eps` for
EPS), or (name, :alias, target).
"""
function write_dump(dir, syms)
    mkpath(dir)
    entries = Any[]
    seen = String[]
    num(x) = x === :eps ? -0.0 : Float64(x)
    sv(x) = Int8(x === :eps ? Int(TIMES.Reference.SV_EPS) : 0)
    for s in syms
        if s[2] == :alias
            push!(entries, Dict("name" => s[1], "kind" => "alias", "type" => "", "dimension" => 1, "domain" => Any["*"],
                                "description" => "", "records" => 0, "file" => nothing, "alias_with" => s[3]))
            continue
        end
        name, kind, domain, recs = s
        N = length(domain)
        key(r) = kind == :set ? r : r.first
        cols = Pair{Symbol,Any}[]
        for i in 1:N
            push!(cols, Symbol("d", i) => String[key(r)[i] for r in recs])
            foreach(r -> (key(r)[i] in seen || push!(seen, key(r)[i])), recs)
        end
        if kind == :set
            push!(cols, :element_text => String["" for _ in recs])
        elseif kind == :parameter
            push!(cols, :value => Float64[num(r.second) for r in recs], :value__sv => Int8[sv(r.second) for r in recs])
        else
            n = length(recs)
            push!(cols, :level => Float64[num(r.second[1]) for r in recs], :level__sv => Int8[sv(r.second[1]) for r in recs],
                  :marginal => Float64[num(r.second[2]) for r in recs], :marginal__sv => Int8[sv(r.second[2]) for r in recs],
                  :lower => zeros(n), :lower__sv => zeros(Int8, n), :upper => fill(Inf, n), :upper__sv => zeros(Int8, n),
                  :scale => ones(n), :scale__sv => zeros(Int8, n))
        end
        file = isempty(recs) ? nothing : name * ".arrow"
        file === nothing || Arrow.write(joinpath(dir, file), NamedTuple(cols))
        push!(entries, Dict("name" => name, "kind" => string(kind), "type" => kind == :variable ? "positive" : "",
                            "dimension" => N, "domain" => domain, "description" => "", "records" => length(recs), "file" => file))
    end
    Arrow.write(joinpath(dir, "uels.arrow"), (uel=seen,))
    open(joinpath(dir, "manifest.json"), "w") do io
        JSON.print(io, Dict("format" => "timesjl-dump", "format_version" => 1, "source" => "test", "uels" => "uels.arrow",
                            "symbols" => entries))
    end
    return dir
end
end # module SolFloHelpers

const SF_Y = ("REG1", "2010", "2010")      # region, vintage, period of most records

# The state before rptlite.rpt L141; `extra` adds symbols (RTP_FFCS for the refusal); `act`, `flo`
# and `ire` add records to VAR_ACT, VAR_FLO and VAR_IRE.
function solflo_dump(dir; extra=[], act=[], flo=[], ire=[])
    y = SF_Y
    SolFloHelpers.write_dump(dir, vcat([
        ("ALL_REG", :set, ["*"], [("REG1",), ("EXT",)]),
        ("REG", :set, ["ALL_REG"], [("REG1",)]),
        ("R", :alias, "REG"),
        ("ALLYEAR", :set, ["*"], [("1990",), ("2000",), ("2010",), ("2020",)]),
        ("MODLYEAR", :set, ["ALLYEAR"], [("2000",), ("2010",), ("2020",)]),
        ("V", :alias, "MODLYEAR"),
        ("MILESTONYR", :set, ["ALLYEAR"], [("2010",), ("2020",)]),
        ("T", :alias, "MILESTONYR"),
        ("PRC", :set, ["*"], [("PA",), ("PB",), ("PN",), ("PK",), ("PI",), ("PJ",), ("PV",), ("PF",), ("PG",), ("PH",), ("PM",), ("PT",)]),
        ("P", :alias, "PRC"),
        ("COM_GRP", :set, ["*"], [("ACT",), ("C1",), ("C2",), ("CE",), ("CE2",), ("CX",), ("CGX",)]),
        ("CG1", :alias, "COM_GRP"),
        ("COM", :set, ["COM_GRP"], [("C1",), ("C2",), ("CE",), ("CE2",), ("CX",)]),
        ("C", :alias, "COM"),
        ("ALL_TS", :set, ["*"], [("ANNUAL",), ("S1",), ("S2",)]),
        ("S", :alias, "ALL_TS"),
        ("TS", :alias, "ALL_TS"),
        ("IMPEXP", :set, ["*"], [("IMP",), ("EXP",)]),
        ("IE", :alias, "IMPEXP"),
        ("IN_OUT", :set, ["*"], [("IN",), ("OUT",)]),
        ("IO", :alias, "IN_OUT"),
        ("RTP_VINTYR", :set, ["REG", "ALLYEAR", "ALLYEAR", "PRC"],
         vcat([(y..., p) for p in ("PA", "PB", "PN", "PK", "PI", "PJ", "PV", "PF", "PG", "PH", "PM", "PT")],
              [("REG1", "1990", "2010", "PA"),                # 1990 is not in V: no activity flow of that vintage (L21)
               ("REG1", "2000", "2010", "PV"),                # no VAR_ACT record: in the domain of L22 all the same
               ("REG1", "2000", "2010", "PM"),                # no VAR_FLO or VAR_IRE record: in the domains of L25 and L26
               ("REG1", "2000", "2010", "PK"),                # no VAR_IRE record: in the domain of L26
               # 2000 is not in T, and vintage 2020 has no PRC_ACTFLO: outside L22, L25 and L26
               ("REG1", "2020", "2000", "PV"), ("REG1", "2020", "2000", "PN"), ("REG1", "2020", "2000", "PK"),
               ("REG1", "2000", "2020", "PJ")])),             # RTPCS_VARF has no 2020: outside sol_ire.rpt L14, L15
        ("RP_PGACT", :set, ["R", "P"], [("REG1", "PA"), ("REG1", "PV"), ("REG1", "PT")]),
        ("RPC_ACT", :set, ["REG", "PRC", "CG"], [("REG1", "PA", "C1"), ("REG1", "PB", "C1"), ("REG1", "PN", "C1"), ("REG1", "PV", "C1"),
                                                 ("REG1", "PT", "C1")]),
        ("PRC_TS", :set, ["ALL_REG", "PRC", "ALL_TS"], [("REG1", "PA", "S1"), ("REG1", "PA", "S2"), ("REG1", "PB", "S1"), ("REG1", "PV", "S1")]),
        ("PRC_ACTFLO", :parameter, ["REG", "ALLYEAR", "PRC", "CG"],
         [("REG1", "2010", "PA", "C1") => 2.0, ("REG1", "1990", "PA", "C1") => 2.0, ("REG1", "2000", "PA", "C1") => 2.0,
          ("REG1", "2010", "PV", "C1") => 1.0, ("REG1", "2010", "PN", "C1") => 2.0,
          ("REG1", "2010", "PN", "C2") => 4.0, ("REG1", "2000", "PN", "C1") => 2.0, ("REG1", "2010", "PK", "C1") => 3.0,
          ("REG1", "2010", "PJ", "C1") => 4.0, ("REG1", "2010", "PF", "C1") => 2.0, ("REG1", "2010", "PG", "C1") => 2.0,
          ("REG1", "2010", "PH", "C1") => 2.0, ("REG1", "2010", "PM", "C1") => 2.0, ("REG1", "2010", "PM", "C2") => 4.0,
          ("REG1", "2010", "PI", "C1") => 5.0,
          # the members of the three domains where the variable has no record
          ("REG1", "2000", "PV", "C1") => 1.0, ("REG1", "2010", "PN", "CX") => 8.0, ("REG1", "2000", "PM", "C1") => 2.0,
          ("REG1", "2000", "PM", "C2") => 4.0, ("REG1", "2000", "PK", "C1") => 3.0]),
        ("NO_ACT", :set, ["R", "P"], [("REG1", "PN"), ("REG1", "PK"), ("REG1", "PF"), ("REG1", "PH"), ("REG1", "PM")]),
        ("RP_FLO", :set, ["R", "P"], [("REG1", "PA"), ("REG1", "PB"), ("REG1", "PN"), ("REG1", "PV"), ("REG1", "PG"), ("REG1", "PM")]),
        ("RPC_PG", :set, ["R", "P", "C"], [("REG1", "PA", "C1"), ("REG1", "PN", "C1"), ("REG1", "PN", "C2"), ("REG1", "PK", "C1"),
          ("REG1", "PN", "CX"),                               # no VAR_FLO record: in the domain of L25 all the same
          ("REG1", "PF", "C1"), ("REG1", "PG", "C1"), ("REG1", "PM", "C1"), ("REG1", "PM", "C2"), ("REG1", "PI", "C1")]),
        ("RP_AIRE", :set, ["R", "P", "IE"], [("REG1", "PK", "IMP"), ("REG1", "PH", "IMP"), ("REG1", "PM", "IMP"), ("REG1", "PI", "IMP")]),
        ("RPC_IRE", :set, ["ALL_REG", "P", "C", "IE"],
         [("REG1", "PK", "C1", "IMP"), ("REG1", "PK", "C1", "EXP"), ("REG1", "PI", "C1", "IMP"), ("REG1", "PI", "C1", "EXP"),
          ("REG1", "PJ", "C1", "EXP"), ("REG1", "PH", "C1", "IMP"), ("REG1", "PM", "C2", "IMP"),
          ("REG1", "PF", "C1", "EXP")]),                      # EXP is not in RP_AIRE of PF: outside L26 and L28
        ("RPC_AIRE", :set, ["ALL_REG", "PRC", "COM"], [("REG1", "PK", "C1"), ("REG1", "PJ", "C1"),
          ("REG1", "PJ", "C2")]),                             # C2 is not in RPC_IRE of PJ: outside sol_ire.rpt L14, L15
        ("VAR_ACT", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "S"],
         vcat(act, [(y..., "PA", "S1") => (10.0, 3.0), (y..., "PA", "S2") => (:eps, 0.0), (y..., "PB", "S1") => (5.0, 1.0),
          (y..., "PN", "S2") => (1.5, 0.0),       # kept by `$=`: no flow of PN at S2
          ("REG1", "1990", "2010", "PA", "S1") => (7.0, 0.0),    # in RTP_VINTYR, but 1990 is not in V: no flow (L21)
          ("REG1", "2000", "2020", "PA", "S1") => (4.0, 0.0),    # not in RTP_VINTYR: no flow (L21)
          (y..., "PJ", "S1") => (6.0, 1.2), (y..., "PV", "S1") => (2.0, 0.0),
          (y..., "PV", "S2") => (3.0, 0.4)])),               # S2 is not in PRC_TS of PV: no flow (L21, L22)
        ("VAR_FLO", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S"],
         vcat(flo, [(y..., "PA", "C2", "S1") => (5.0, 0.5),            # L18, then replaced by L34
          (y..., "PA", "CX", "S1") => (1.0, 0.0),            # L18, then removed by L34 (no ACT_FLO)
          (y..., "PA", "CE", "S1") => (0.3, 0.0),            # L18, read by L40 for CE2, then replaced by L40
          (y..., "PB", "C2", "S2") => (:eps, 0.1),           # an EPS level is copied
          (y..., "PB", "C2", "S1") => (0.0, 0.2),            # a level of 0 is not
          ("REG1", "1990", "2010", "PB", "C2", "S1") => (3.0, 0.0),   # 1990 is not in V
          ("EXT", "2010", "2010", "PB", "C2", "S1") => (3.0, 0.0),    # EXT is not in R
          ("REG1", "2010", "2000", "PB", "C2", "S1") => (3.0, 0.0),   # 2000 is not in T
          (y..., "PZ", "C2", "S1") => (3.0, 0.0),            # PZ is not in P
          (y..., "PB", "CGX", "S1") => (3.0, 0.0),           # CGX is a group, not in C
          (y..., "PB", "C2", "SX") => (3.0, 0.0),            # SX is not in ALL_TS
          (y..., "PN", "C1", "S1") => (6.0, 0.6), (y..., "PN", "C2", "S1") => (4.0, 0.2),
          ("REG1", "2000", "2020", "PN", "C1", "S1") => (8.0, 0.7),   # not in RTP_VINTYR: L27 but not L25
          (y..., "PN", "CE", "S1") => (1.1, 0.0),            # L18, then removed by L40 (no FS_EMIT)
          (y..., "PA", "CE2", "S2") => (0.7, 0.0),           # L18; L21's sum is zero there and `$=` leaves it
          (y..., "PF", "C1", "S1") => (2.0, 0.3), (y..., "PG", "C1", "S1") => (2.0, 0.3),
          (y..., "PM", "C1", "S1") => (6.0, 0.6), (y..., "PM", "C1", "S2") => (2.0, 0.2)])),
        ("VAR_IRE", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S", "IE"],
         vcat(ire, [(y..., "PK", "C1", "S1", "IMP") => (9.0, 0.9), (y..., "PK", "C1", "S1", "EXP") => (7.0, 0.5),   # EXP: not in RP_AIRE
          (y..., "PI", "C1", "S1", "IMP") => (11.0, :eps), (y..., "PI", "C1", "S1", "EXP") => (0.0, -0.4),
          (y..., "PJ", "C1", "S1", "EXP") => (99.0, 9.0),    # not read: RPC_AIRE
          (y..., "PH", "C1", "S1", "IMP") => (4.0, 0.4), (y..., "PM", "C2", "S1", "IMP") => (8.0, 0.8)])),
        ("RTPCS_VARF", :set, ["ALL_REG", "ALLYEAR", "P", "C", "ALL_TS"],
         [("REG1", "2010", "PA", "C2", "S1"), ("REG1", "2010", "PA", "C2", "ANNUAL"), ("REG1", "2010", "PA", "CX", "S1"),
          ("REG1", "2010", "PV", "C2", "S1"), ("REG1", "2010", "PN", "CX", "S1"), ("REG1", "2010", "PA", "CE", "S1"),
          ("REG1", "2010", "PA", "CE2", "S1"), ("REG1", "2010", "PV", "CE", "S1"), ("REG1", "2010", "PN", "CE", "S1"),
          ("REG1", "2010", "PI", "C1", "S1"), ("REG1", "2010", "PJ", "C1", "S1"), ("REG1", "2010", "PK", "C1", "S1"),
          ("REG1", "2010", "PJ", "C2", "S1")]),
        ("RPC_FFUNC", :set, ["R", "P", "C"], [("REG1", "PA", "C2"), ("REG1", "PA", "CX"), ("REG1", "PV", "C2"), ("REG1", "PN", "CX")]),
        ("RS_TREE", :set, ["ALL_REG", "TS", "TS"],
         [("REG1", "ANNUAL", "ANNUAL"), ("REG1", "ANNUAL", "S1"), ("REG1", "ANNUAL", "S2"), ("REG1", "S1", "S1"), ("REG1", "S2", "S2")]),
        ("RS_FR", :parameter, ["R", "S", "S"],
         [("REG1", "ANNUAL", "ANNUAL") => 1.0, ("REG1", "ANNUAL", "S1") => 1.0, ("REG1", "ANNUAL", "S2") => 1.0,
          ("REG1", "S1", "S1") => 1.0, ("REG1", "S2", "S2") => 1.0]),
        ("RTCS_FR", :parameter, ["R", "T", "C", "S", "S"], [("REG1", "2010", "C1", "S1", "S1") => 0.1]),
        ("ACT_FLO", :parameter, ["REG", "ALLYEAR", "PRC", "CG", "S"],
         [("REG1", "2010", "PA", "C2", "S1") => 0.5, ("REG1", "2010", "PA", "C2", "ANNUAL") => 0.25,
          ("REG1", "2010", "PV", "C2", "S1") => 3.0, ("REG1", "2010", "PN", "CX", "S1") => 2.0,
          ("REG1", "2010", "PV", "C2", "ANNUAL") => 3.0]),    # (PV,C2,ANNUAL) is not in RTPCS_VARF: no flow (L34)
        ("PRC_VINT", :set, ["REG", "PRC"], [("REG1", "PV")]),
        ("RTP_FFCX", :parameter, ["REG", "ALLYEAR", "ALLYEAR", "PRC", "CG", "CG"],
         [(y..., "PV", "ACT", "C2") => 0.2, (y..., "PV", "CGX", "CE") => 1.0,
          (y..., "PA", "ACT", "C2") => 9.0]),                # not read: PA is not in PRC_VINT
        ("RPC_EMIS", :set, ["R", "P", "COM_GRP"], [("REG1", "PA", "CE"), ("REG1", "PA", "CE2"), ("REG1", "PV", "CE"), ("REG1", "PN", "CE")]),
        ("FS_EMIT", :set, ["R", "P", "COM", "COM_GRP", "C"],
         [("REG1", "PA", "CE", "CGX", "C1"), ("REG1", "PA", "CE", "CGX", "C2"),
          ("REG1", "PA", "CE2", "CGX", "CE"),                # an emission of an emission of the same process
          ("REG1", "PV", "CE", "CGX", "C2")]),
        ("COEF_PTRAN", :parameter, ["REG", "ALLYEAR", "PRC", "CG", "C", "CG", "TS"],
         [("REG1", "2010", "PA", "CGX", "C1", "CE", "S1") => 0.01, ("REG1", "2010", "PA", "CGX", "C2", "CE", "S1") => 0.1,
          ("REG1", "2010", "PA", "CGX", "CE", "CE2", "S1") => 2.0, ("REG1", "2010", "PV", "CGX", "C2", "CE", "S1") => 0.5]),
        ("PAR_FLO", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S"], [(y..., "PB", "CX", "S1") => 55.0]),     # cleared by L141
        ("PAR_FLOM", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S"], [(y..., "PB", "CX", "S1") => 66.0]),    # cleared by L141
        ("PAR_IRE", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S", "IMPEXP"], [(y..., "PI", "CX", "S1", "IMP") => 77.0]),   # cleared by L13
        ("PAR_IREM", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S", "IMPEXP"], [(y..., "PI", "CX", "S1", "IMP") => 88.0]),  # cleared by L13
        ("F_IOSET", :set, ["R", "ALLYEAR", "T", "P", "C", "S", "IO"],
         [(y..., "PI", "CE", "S1", "OUT"), (y..., "PI", "CX", "S1", "IN"), (y..., "PI", "C2", "S1", "OUT"),
          ("REG1", "1990", "2010", "PI", "CE", "S1", "OUT")]),   # 1990 is not in V: its F_INOUTS record is not assigned
        ("IRE_FLOSUM", :parameter, ["REG", "ALLYEAR", "PRC", "COM", "TS", "IE", "COM", "IO"],
         [("REG1", "2010", "PI", "C1", "S1", "IMP", "CE", "OUT") => 0.1, ("REG1", "2010", "PI", "C1", "S1", "EXP", "CE", "OUT") => 0.5,
          ("REG1", "2010", "PI", "C1", "S1", "IMP", "C2", "OUT") => :eps]),
        ("F_INOUTS", :parameter, ["R", "ALLYEAR", "T", "P", "C", "S", "IO"],
         [(y..., "PI", "CX", "S1", "IN") => 5.0,              # in F_IOSET, the sum is 0: removed
          ("REG1", "1990", "2010", "PI", "CE", "S1", "OUT") => 3.0,   # in F_IOSET with a sum of 0, but 1990 is not in V: kept
          (y..., "PA", "C1", "ANNUAL", "IN") => 2.0]),        # not in F_IOSET: left alone
    ], extra))
end

solflo_state(dir; switches=Dict{String,String}()) = ReportState(dir; labels=String[], switches)
function sf_vals(st, n)
    r = rpt_records(st, n)
    Dict(k => (r.special["value"][i] == SV_EPS ? :eps : r.values["value"][i]) for (i, k) in enumerate(r.keys))
end
function sf_attr(st, n, col)
    r = rpt_records(st, n)
    Dict(k => (r.special[col][i] == SV_EPS ? :eps : r.values[col][i]) for (i, k) in enumerate(r.keys))
end
function sf_without!(st, name, key)
    p = rpt_param(st, name)
    v = copy(p.values)
    delete!(v, key)
    rpt_put!(st, name, GamsParam{length(key)}(name, collect(keys(v)), v))
end
function sf_with!(st, name, key, x)          # x = 0.0 is EPS
    v = copy(rpt_param(st, name).values)
    v[key] = x
    rpt_put!(st, name, GamsParam{length(key)}(name, collect(keys(v)), v))
end

# The values the statements give, as the GAMS expressions (the file header of src/report/sol_flo.jl)
const SF_ACT_PN = 6.0 * (1 / 2.0) + 4.0 * (1 / 4.0)                              # L25
const SF_ACT_PK = 9.0 * (1 / 3.0)                                                # L26
const SF_ACT_PM_S1 = 8.0 * (1 / 4.0)                                             # L26 replaces L25's 6.0 * (1 / 2.0)
const SF_ACT_PM_S2 = 2.0 * (1 / 2.0)                                             # L25; L26's sum is zero there
const SF_PA_C2 = 10.0 * 1.0 * (1 + 0.1) * (0.5 * 1.0)                            # L34-37
const SF_PA_C2_ANNUAL = 10.0 * 1.0 * (1 + 0.0) * (0.25 * 1.0)                    # the EPS term of S2 adds nothing
const SF_PV_C2 = 2.0 * 1.0 * (1 + 0.1) * (3.0 * (1 + 0.2))                       # the shape entry of a vintaged process
const SF_PN_CX = SF_ACT_PN * 1.0 * (1 + 0.1) * (2.0 * 1.0)                       # VAR_ACT as L25 set it
const SF_PA_CE = 20.0 * 1.0 * (1 + 0.1) * 0.01 * 1.0 + SF_PA_C2 * 1.0 * (1 + 0.0) * 0.1 * 1.0   # L40-43, FS_EMIT's order
const SF_PA_CE2 = 0.3 * 1.0 * (1 + 0.0) * 2.0 * 1.0                              # from CE before L40 (G51), not from SF_PA_CE
const SF_PV_CE = SF_PV_C2 * 1.0 * (1 + 0.0) * 0.5 * (1 + 1.0)

@testset "sol_flo.red PAR_FLO '' .L: L18, L21, L25-26, L34-37, L40-43" begin
    y = SF_Y
    st = solflo_state(solflo_dump(mktempdir()))
    rpt_put!(st, "PAR_FLO", GamsParam{6}("PAR_FLO", NTuple{6,String}[], Dict{NTuple{6,String},Float64}()))   # L141
    sol_flo!(st, "PAR_FLO", "", ".L")
    @test sf_vals(st, "PAR_FLO") == Dict(
        (y..., "PB", "C2", "S2") => :eps,                                    # L18
        (y..., "PA", "CE2", "S2") => 0.7,                                    # L18, left by L21's `$=`
        (y..., "PF", "C1", "S1") => 2.0, (y..., "PG", "C1", "S1") => 2.0, (y..., "PM", "C1", "S1") => 6.0, (y..., "PM", "C1", "S2") => 2.0,
        (y..., "PN", "C1", "S1") => 6.0, (y..., "PN", "C2", "S1") => 4.0, ("REG1", "2000", "2020", "PN", "C1", "S1") => 8.0,
        (y..., "PA", "C1", "S1") => 10.0 * 2.0, (y..., "PA", "C1", "S2") => :eps, (y..., "PV", "C1", "S1") => 2.0 * 1.0,   # L21
        (y..., "PA", "C2", "S1") => SF_PA_C2, (y..., "PA", "C2", "ANNUAL") => SF_PA_C2_ANNUAL,                           # L34-37
        (y..., "PV", "C2", "S1") => SF_PV_C2, (y..., "PN", "CX", "S1") => SF_PN_CX,
        (y..., "PA", "CE", "S1") => SF_PA_CE, (y..., "PA", "CE2", "S1") => SF_PA_CE2, (y..., "PV", "CE", "S1") => SF_PV_CE)   # L40-43
    @test SF_PA_CE2 == 0.6 && SF_ACT_PN == 4.0 && SF_ACT_PM_S1 == 2.0 && 6.0 * (1 / 2.0) == 3.0
    # L25, L26: VAR_ACT.L of the NO_ACT processes; `$=` keeps PN at S2; L26 replaces L25's value of PM
    # at S1 and leaves it at S2; no record for PF (not in RP_FLO), PG and PI (not in NO_ACT), PH
    # (not in RPC_PG), nor where the variable has no record (vintage 2000 of PM and PK); nothing
    # else changes
    lv = sf_attr(st, "VAR_ACT", "level")
    @test lv == Dict((y..., "PA", "S1") => 10.0, (y..., "PA", "S2") => :eps, (y..., "PB", "S1") => 5.0, (y..., "PN", "S2") => 1.5,
                     (y..., "PJ", "S1") => 6.0, (y..., "PV", "S1") => 2.0, (y..., "PV", "S2") => 3.0,
                     (y..., "PN", "S1") => SF_ACT_PN, (y..., "PK", "S1") => SF_ACT_PK,
                     (y..., "PM", "S1") => SF_ACT_PM_S1, (y..., "PM", "S2") => SF_ACT_PM_S2,
                     ("REG1", "1990", "2010", "PA", "S1") => 7.0, ("REG1", "2000", "2020", "PA", "S1") => 4.0)
    # a new record has GAMS's defaults for the other attributes; the marginals are not touched
    @test sf_attr(st, "VAR_ACT", "upper")[(y..., "PN", "S1")] == Inf && sf_attr(st, "VAR_ACT", "marginal")[(y..., "PN", "S1")] == 0.0
    @test sf_attr(st, "VAR_ACT", "marginal")[(y..., "PA", "S1")] == 3.0
    @test st.written == Set(["PAR_FLO", "VAR_ACT"])
    # the same call on the dump as it is (PAR_FLO not cleared first), to compare with below
    st = sol_flo!(solflo_state(solflo_dump(mktempdir())), "PAR_FLO", "", ".L")
    base = (sf_vals(st, "PAR_FLO"), sf_attr(st, "VAR_ACT", "level"))
    @test base[2] == lv && length(base[1]) == 20
    # L25 and L26 divide by PRC_ACTFLO (the known difference K5, `_sf_inv_actflo`): absent or EPS for a
    # member of the statement's domain, a stop that names the line and the entry, whether the
    # variable has a record there (C2 of PN for L25; vintage 2010 of PK for L26) or none (CX of PN
    # for L25; vintage 2000 of PK for L26). PN is in the domain of L25 alone, PK of L26 alone.
    for (key, line) in ((("REG1", "2010", "PN", "C2"), "L25"), (("REG1", "2010", "PN", "CX"), "L25"),
                        (("REG1", "2010", "PK", "C1"), "L26"), (("REG1", "2000", "PK", "C1"), "L26")), eps in (false, true)
        st = solflo_state(solflo_dump(mktempdir()))
        eps ? sf_with!(st, "PRC_ACTFLO", key, 0.0) : sf_without!(st, "PRC_ACTFLO", key)
        @test_throws DomainError sol_flo!(st, "PAR_FLO", "", ".L")
        @test_throws "sol_flo.red $line (TIMES v4.9.8) divides by PRC_ACTFLO($(join(key, ","))), which is $(eps ? "EPS" : "absent")" sol_flo!(st, "PAR_FLO", "", ".L")
        @test st.written == Set(["PRC_ACTFLO"])                              # the test wrote it; the stop comes before any write
    end
    # a member of both domains (vintage 2000 of PM, C2): L25 runs first
    st = solflo_state(solflo_dump(mktempdir()))
    sf_without!(st, "PRC_ACTFLO", ("REG1", "2000", "PM", "C2"))
    @test_throws "sol_flo.red L25" sol_flo!(st, "PAR_FLO", "", ".L")
    # no stop outside the two domains, and the same values: PF (NO_ACT, not in RP_FLO; its trade
    # flow not under RP_AIRE), PG (RP_FLO, not NO_ACT), PH (its commodity not in RPC_PG), PI (not
    # NO_ACT), vintage 2000 of PN (a flow record, but not in RTP_VINTYR), vintage 2020 of PK and
    # of PM (L26: not in RTP_VINTYR with a period in T), and the entries L22
    # divides by, which this call does not run (L21 multiplies): vintage 2000 of PV
    for key in (("REG1", "2010", "PF", "C1"), ("REG1", "2010", "PG", "C1"), ("REG1", "2010", "PH", "C1"), ("REG1", "2010", "PI", "C1"),
                ("REG1", "2000", "PN", "C1"), ("REG1", "2020", "PK", "C1"), ("REG1", "2020", "PM", "C2"),
                ("REG1", "2000", "PV", "C1")), eps in (false, true)
        st = solflo_state(solflo_dump(mktempdir()))
        eps ? sf_with!(st, "PRC_ACTFLO", key, 0.0) : sf_without!(st, "PRC_ACTFLO", key)
        sol_flo!(st, "PAR_FLO", "", ".L")
        @test (sf_vals(st, "PAR_FLO"), sf_attr(st, "VAR_ACT", "level")) == base
    end
    # an EPS PRC_ACTFLO outside the domains, with every member of them present: no stop (GAMS has
    # none either: G113), the same values
    st = solflo_state(solflo_dump(mktempdir()))
    sf_with!(st, "PRC_ACTFLO", ("REG1", "2010", "PB", "C1"), 0.0)
    sol_flo!(st, "PAR_FLO", "", ".L")
    @test (sf_vals(st, "PAR_FLO"), sf_attr(st, "VAR_ACT", "level")) == base
    # a VAR_ACT record with no PRC_ACTFLO is no error in this call: L21 multiplies, L22 does not run
    st = solflo_state(solflo_dump(mktempdir(); act=[("REG1", "2000", "2010", "PV", "S1") => (5.0, 0.0)]))
    sf_without!(st, "PRC_ACTFLO", ("REG1", "2000", "PV", "C1"))
    sol_flo!(st, "PAR_FLO", "", ".L")
    @test !haskey(sf_vals(st, "PAR_FLO"), ("REG1", "2000", "2010", "PV", "C1", "S1"))
    # L21 multiplies: an absent PRC_ACTFLO gives no flow and no error
    st = solflo_state(solflo_dump(mktempdir()))
    sf_without!(st, "PRC_ACTFLO", ("REG1", "2010", "PA", "C1"))
    sol_flo!(st, "PAR_FLO", "", ".L")
    @test !haskey(sf_vals(st, "PAR_FLO"), (y..., "PA", "C1", "S1"))
end

@testset "sol_flo.red PAR_FLO M .M: L22, L27-28, the exit at L31" begin
    y = SF_Y
    st = solflo_state(solflo_dump(mktempdir()))
    rpt_put!(st, "PAR_FLOM", GamsParam{6}("PAR_FLOM", NTuple{6,String}[], Dict{NTuple{6,String},Float64}()))  # L141
    sol_flo!(st, "PAR_FLO", "M", ".M")
    # L18 does not run (no marginal of a flow variable), L22 alone fills PAR_FLOM; L34-43 do not run.
    # Nothing for PV at S2 (not in PRC_TS), nor for its vintage 2000 (no VAR_ACT record), nor for
    # PT (no timeslice in PRC_TS)
    @test sf_vals(st, "PAR_FLOM") == Dict((y..., "PA", "C1", "S1") => 3.0 * (1 / 2.0))
    @test sf_vals(st, "PAR_FLO") == Dict((y..., "PB", "CX", "S1") => 55.0)       # not this call's target
    mg = sf_attr(st, "VAR_ACT", "marginal")
    @test mg[(y..., "PN", "S1")] == 0.6 * 2.0 + 0.2 * 4.0                         # L27, RPC_PG's order
    @test mg[("REG1", "2000", "2020", "PN", "S1")] == 0.7 * 2.0                   # L27 has no RTP_VINTYR
    @test mg[(y..., "PK", "S1")] == 0.9 * 3.0                                     # L28: IMP only (RP_AIRE)
    @test mg[(y..., "PA", "S1")] == 3.0 && mg[(y..., "PJ", "S1")] == 1.2 && mg[(y..., "PB", "S1")] == 1.0
    @test mg[(y..., "PM", "S1")] == 0.8 * 4.0 && 0.6 * 2.0 == 1.2                 # L28 replaces L27's 0.6 * 2.0
    @test mg[(y..., "PM", "S2")] == 0.2 * 2.0                                     # L27; L28's sum is zero there
    # the nonzero marginals, all of them: none for PF, PG, PH, PI
    @test Set(k for (k, x) in mg if x != 0.0) == Set([(y..., "PA", "S1"), (y..., "PB", "S1"), (y..., "PJ", "S1"), (y..., "PV", "S2"),
                                                      (y..., "PN", "S1"), ("REG1", "2000", "2020", "PN", "S1"), (y..., "PK", "S1"),
                                                      (y..., "PM", "S1"), (y..., "PM", "S2")])
    @test sf_attr(st, "VAR_ACT", "level")[(y..., "PA", "S1")] == 10.0 && sf_attr(st, "VAR_ACT", "level")[(y..., "PN", "S1")] == 0.0
    @test st.written == Set(["PAR_FLOM", "VAR_ACT"])
    # the same call on the dump as it is (PAR_FLOM not cleared first), to compare with below
    st = sol_flo!(solflo_state(solflo_dump(mktempdir())), "PAR_FLO", "M", ".M")
    base = (sf_vals(st, "PAR_FLOM"), sf_attr(st, "VAR_ACT", "marginal"))
    @test base[2] == mg && length(base[1]) == 2
    # L22 divides by PRC_ACTFLO (the known difference K5, `_sf_inv_actflo`): absent or EPS for a member
    # of the statement's domain, a stop that names the line and the entry, whether VAR_ACT has a
    # record there (vintage 2010 of PA) or none (vintage 2000 of PV)
    for key in (("REG1", "2010", "PA", "C1"), ("REG1", "2000", "PV", "C1")), eps in (false, true)
        st = solflo_state(solflo_dump(mktempdir()))
        eps ? sf_with!(st, "PRC_ACTFLO", key, 0.0) : sf_without!(st, "PRC_ACTFLO", key)
        @test_throws DomainError sol_flo!(st, "PAR_FLO", "M", ".M")
        @test_throws "sol_flo.red L22 (TIMES v4.9.8) divides by PRC_ACTFLO($(join(key, ","))), which is $(eps ? "EPS" : "absent")" sol_flo!(st, "PAR_FLO", "M", ".M")
        @test st.written == Set(["PRC_ACTFLO"])
    end
    # no stop outside the domain, and the same values: vintage 1990 of PA (in RTP_VINTYR, but 1990
    # is not in V), vintage 2000 of PA (a VAR_ACT record, but not in RTP_VINTYR), PB (in RPC_ACT,
    # not in RP_PGACT) and PT (no timeslice in PRC_TS), which have no PRC_ACTFLO in the dump at all
    for key in (("REG1", "1990", "PA", "C1"), ("REG1", "2000", "PA", "C1"), ("REG1", "2010", "PB", "C1"), ("REG1", "2010", "PT", "C1")),
        eps in (false, true)
        st = solflo_state(solflo_dump(mktempdir()))
        eps ? sf_with!(st, "PRC_ACTFLO", key, 0.0) : sf_without!(st, "PRC_ACTFLO", key)
        sol_flo!(st, "PAR_FLO", "M", ".M")
        @test (sf_vals(st, "PAR_FLOM"), sf_attr(st, "VAR_ACT", "marginal")) == base
    end
    # L27, L28 multiply, and L25, L26 do not run in this call: an absent PRC_ACTFLO in their domains
    # is no stop. A flow record with only a marginal and no PRC_ACTFLO (CX of PN) adds nothing;
    st = solflo_state(solflo_dump(mktempdir(); flo=[(y..., "PN", "CX", "S1") => (0.0, 0.3)]))
    sf_without!(st, "PRC_ACTFLO", (y[1], y[2], "PN", "CX"))
    sol_flo!(st, "PAR_FLO", "M", ".M")
    @test sf_attr(st, "VAR_ACT", "marginal")[(y..., "PN", "S1")] == 0.6 * 2.0 + 0.2 * 4.0
    # with its PRC_ACTFLO it is a term of L27
    st = solflo_state(solflo_dump(mktempdir(); flo=[(y..., "PN", "CX", "S1") => (0.0, 0.3)]))
    sol_flo!(st, "PAR_FLO", "M", ".M")
    @test sf_attr(st, "VAR_ACT", "marginal")[(y..., "PN", "S1")] == 0.6 * 2.0 + 0.2 * 4.0 + 0.3 * 8.0
    # the trade process the same (L28; vintage 2010 of PK has a VAR_IRE record)
    st = solflo_state(solflo_dump(mktempdir()))
    sf_without!(st, "PRC_ACTFLO", ("REG1", "2010", "PK", "C1"))
    sol_flo!(st, "PAR_FLO", "M", ".M")
    @test !haskey(sf_attr(st, "VAR_ACT", "marginal"), (y..., "PK", "S1"))
    # L27 multiplies: an absent PRC_ACTFLO gives no marginal and no error
    st = solflo_state(solflo_dump(mktempdir()))
    sf_without!(st, "PRC_ACTFLO", ("REG1", "2000", "PN", "C1"))
    sol_flo!(st, "PAR_FLO", "M", ".M")
    @test !haskey(sf_attr(st, "VAR_ACT", "marginal"), ("REG1", "2000", "2020", "PN", "S1"))
end

@testset "sol_flo.red: %3, %PGPRIM%, RTP_FFCS" begin
    dir = solflo_dump(mktempdir())
    @test_throws ArgumentError sol_flo!(solflo_state(dir), "PAR_FLO", "", ".LO")
    @test sol_pgprim(solflo_state(dir)) == "ACT"
    @test sol_pgprim(solflo_state(dir; switches=Dict("PGPRIM" => "'c1'"))) == "C1"   # the label as the state spells it
    # %PGPRIM% names the group of the shape entry in L37: with another group PV's entry is not found
    st = solflo_state(dir; switches=Dict("PGPRIM" => "CGX"))
    sol_flo!(st, "PAR_FLO", "", ".L")
    @test sf_vals(st, "PAR_FLO")[(SF_Y..., "PV", "C2", "S1")] == 2.0 * 1.0 * (1 + 0.1) * (3.0 * (1 + 0.0))
    # L13-14 and sol_ire.rpt L18: a state that declares RTP_FFCS is refused
    d2 = solflo_dump(mktempdir(); extra=[("RTP_FFCS", :parameter, ["R", "ALLYEAR", "P", "CG", "CG"], [])])
    @test_throws "sol_flo.red L13-14" sol_flo!(solflo_state(d2), "PAR_FLO", "", ".L")
    @test_throws "sol_ire.rpt L18" sol_ire!(solflo_state(d2))
end

@testset "rptlite.rpt L141-144: sol_flo.red twice, then sol_ire.rpt, as a report step" begin
    y = SF_Y
    st = run_reports!(solflo_state(solflo_dump(mktempdir())); steps=[RPTLITE_FLOWS_STEP])
    @test st.written == Set(["PAR_FLO", "PAR_FLOM", "VAR_ACT", "PAR_IRE", "PAR_IREM", "F_INOUTS"])
    @test RPTLITE_FLOWS_STEP[3] === rptlite_flows! && occursin("rptlite.rpt L141-144", RPTLITE_FLOWS_STEP[2])
    # L141: what PAR_FLO and PAR_FLOM held is gone
    @test length(sf_vals(st, "PAR_FLO")) == 19 && !haskey(sf_vals(st, "PAR_FLO"), (y..., "PB", "CX", "S1"))
    @test sf_vals(st, "PAR_FLOM") == Dict((y..., "PA", "C1", "S1") => 1.5)
    # sol_ire.rpt L13-15: PI from its trade variables (an EPS marginal stays, a zero level leaves no
    # record); PJ and PK from the activity (PK's as sol_flo.red L26 and L28 set it: GAMS's order, on
    # a combination TIMES cannot make, the file header); the old record gone; none for PH and PM
    # (not in RTPCS_VARF)
    @test sf_vals(st, "PAR_IRE") == Dict((y..., "PI", "C1", "S1", "IMP") => 11.0, (y..., "PJ", "C1", "S1", "EXP") => 6.0 * 4.0,
                                         (y..., "PK", "C1", "S1", "IMP") => SF_ACT_PK * 3.0, (y..., "PK", "C1", "S1", "EXP") => SF_ACT_PK * 3.0)
    @test sf_vals(st, "PAR_IREM") == Dict((y..., "PI", "C1", "S1", "IMP") => :eps, (y..., "PI", "C1", "S1", "EXP") => -0.4,
                                          (y..., "PJ", "C1", "S1", "EXP") => 1.2 / 4.0,
                                          (y..., "PK", "C1", "S1", "IMP") => (0.9 * 3.0) / 3.0, (y..., "PK", "C1", "S1", "EXP") => (0.9 * 3.0) / 3.0)
    # L19-20: the sum over RPC_IRE of IRE_FLOSUM times PAR_IRE; EPS stays; a zero sum removes the
    # record; an entry outside F_IOSET is left alone
    @test sf_vals(st, "F_INOUTS") == Dict((y..., "PI", "CE", "S1", "OUT") => 0.1 * 11.0 + 0.5 * 0.0, (y..., "PI", "C2", "S1", "OUT") => :eps,
                                          (y..., "PA", "C1", "ANNUAL", "IN") => 2.0, ("REG1", "1990", "2010", "PI", "CE", "S1", "OUT") => 3.0)
    # L15 divides only under RPC_AIRE, and there for every member, as GAMS does (`x/a`, not
    # `x*(1/a)`: G113); this is GAMS's own error, not the known difference K5 of sol_flo.red.
    # Absent or EPS, whatever VAR_ACT has there: a marginal (PJ), no record (vintages 2010 and 2000
    # of PK, sol_flo.red not run), a record whose marginal is an exact zero (PK). The message is
    # the general one of a division; the stop comes before any write
    for (key, act) in ((("REG1", "2010", "PJ", "C1"), []), (("REG1", "2010", "PK", "C1"), []), (("REG1", "2000", "PK", "C1"), []),
                       (("REG1", "2010", "PK", "C1"), [(y..., "PK", "S1") => (5.0, 0.0)])), eps in (false, true)
        st = solflo_state(solflo_dump(mktempdir(); act))
        eps ? sf_with!(st, "PRC_ACTFLO", key, 0.0) : sf_without!(st, "PRC_ACTFLO", key)
        @test_throws DomainError sol_ire!(st)
        @test_throws "division by $(eps ? "EPS" : "0.0") (GAMS: division by zero)" sol_ire!(st)
        @test st.written == Set(["PRC_ACTFLO"])
    end
    # no stop outside the domain, and the same values: PI (not in RPC_AIRE), PH (nor in RTPCS_VARF),
    # vintage 2000 of PJ (in RTP_VINTYR at 2020 only, where RTPCS_VARF has nothing), vintage 2020 of
    # PJ (not in RTP_VINTYR), C2 of PJ (not in RPC_IRE)
    ire_vals = st -> (sf_vals(st, "PAR_IRE"), sf_vals(st, "PAR_IREM"), sf_vals(st, "F_INOUTS"))
    base = ire_vals(sol_ire!(solflo_state(solflo_dump(mktempdir()))))
    @test length(base[1]) == 2 && length(base[2]) == 3
    for key in (("REG1", "2010", "PI", "C1"), ("REG1", "2010", "PH", "C1"), ("REG1", "2000", "PJ", "C1"), ("REG1", "2020", "PJ", "C1"),
                ("REG1", "2010", "PJ", "C2")), eps in (false, true)
        st = solflo_state(solflo_dump(mktempdir()))
        eps ? sf_with!(st, "PRC_ACTFLO", key, 0.0) : sf_without!(st, "PRC_ACTFLO", key)
        @test ire_vals(sol_ire!(st)) == base
    end
    # sol_ire! alone reads VAR_ACT as it stands: without sol_flo.red, PK has no activity
    st = sol_ire!(solflo_state(solflo_dump(mktempdir())))
    @test !haskey(sf_vals(st, "PAR_IRE"), (y..., "PK", "C1", "S1", "IMP")) && sf_vals(st, "PAR_IRE")[(y..., "PJ", "C1", "S1", "EXP")] == 24.0
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "rptlite_flows! on postsolve/ against final/ (layer 4): $ref" begin
            fin = joinpath(ref, "final")
            before = Set(x.name for x in worklist(layer4(postsolve_state(ref), fin)))
            st = run_reports!(postsolve_state(ref); steps=[RPTLITE_STEP, RPTLITE_FLOWS_STEP])
            mine = ["PAR_FLO", "PAR_FLOM", "PAR_IRE", "PAR_IREM", "F_INOUTS", "VAR_ACT"]
            @test issubset(mine, st.written)
            for rtol in (1e-6, 0.0)
                r = layer4(st, fin; rtol)
                stat = Dict(x.name => x.status for x in r.symbols)
                @test all(n -> stat[n] == :pass, ["PAR_FLOM", "PAR_IRE", "PAR_IREM", "VAR_ACT"])
                # the two symbols later report lines change again (the file header)
                @test issubset([x.name for x in mismatches(r)], ["PAR_FLO", "F_INOUTS"])
                @test stat["F_INOUTS"] == :pass || !isempty(rpt_set(st, "F_IOSET").keys)
                @test isempty(setdiff(Set(x.name for x in worklist(r)), before))
            end
            # PAR_FLO with rptmisc.rpt L84 applied:
            #   PAR_FLO(R,V,T,P,C,S)$RPCS_VAR(R,P,C,S) $= VAR_SOUT.L(R,V,T,P,C,S)*STG_EFF(R,V,P);
            pf = copy(rpt_param(st, "PAR_FLO").values)
            sout, eff, rpcs = rpt_level(st, "VAR_SOUT"), rpt_param(st, "STG_EFF"), rpt_set(st, "RPCS_VAR")
            n84 = 0
            for k in sout.keys
                (haskey(sout, k) && (k[1], k[4], k[5], k[6]) in rpcs) || continue
                x = gv(sout, k) * gv(eff, (k[1], k[2], k[4]))
                iszero(x) || (pf[k] = x.v; n84 += 1)
            end
            f = read_symbol(load_dump(fin), "PAR_FLO")
            ff = Dict(k => (f.special["value"][i] == SV_EPS ? 0.0 : f.values["value"][i]) for (i, k) in enumerate(f.keys))
            @test pf == ff
            @test n84 > 0 || isempty(setdiff([x.name for x in mismatches(layer4(st, fin))], ["F_INOUTS"]))
        end
    end
end
