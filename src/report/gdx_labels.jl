# The label table of a GDX file, read with GAMS's own GDX library (M1.6 change 2; m16-q13 (b),
# James, 26 Dec 2026). Layer 4 takes GAMS's label order from the label table of a reference's
# pre-solve GDX file, `raw/tjl_presolve.gdx` (G71). The Arrow dumps do not hold that order: their
# label list is gams.transfer's (G55).
#
# This file translates no GAMS code. It calls four functions of the GDX library that ships with
# GAMS (`libgdxcclib64.so`, the C interface of `gdxcc.h`): create, open for reading, the number of
# labels, and each label by its number, 1 to n, in the file's order. It needs a GAMS system folder:
# `ENV["TIMESJL_GAMS_SYSDIR"]`, or the folder of the `gams` program found on the PATH. Without GAMS
# it throws, and layer 4 cannot order labels (the reference folders and GAMS are on the same
# machine; nothing here runs in CI without GAMS).

"""
    gams_sysdir() -> String or nothing

The GAMS system folder: `ENV["TIMESJL_GAMS_SYSDIR"]`, else the folder of `gams` on the PATH (links
followed), else `nothing`.
"""
function gams_sysdir()
    d = get(ENV, "TIMESJL_GAMS_SYSDIR", "")
    isempty(d) || return d
    g = Sys.which("gams")
    return g === nothing ? nothing : dirname(realpath(g))
end

function _gdx_lib(sysdir)
    sysdir === nothing && throw(ArgumentError("no GAMS system folder: set TIMESJL_GAMS_SYSDIR or put `gams` on the PATH"))
    lib = joinpath(sysdir, Sys.isapple() ? "libgdxcclib64.dylib" : Sys.iswindows() ? "gdxcclib64.dll" : "libgdxcclib64.so")
    isfile(lib) || throw(ArgumentError("no GDX library in $sysdir ($lib)"))
    return lib
end

"""
    gdx_label_table(path; sysdir=gams_sysdir()) -> Vector{String}

The labels of the GDX file `path`, in the file's own order (label numbers 1 to n, `gdxUMUelGet`).
That order is GAMS's label order of the run that wrote the file (G71). A label is returned as
its bytes; one that is not valid UTF-8 (a Latin-1 byte such as 0xA4) is kept as it is.
"""
function gdx_label_table(path::AbstractString; sysdir=gams_sysdir())
    lib = Base.Libc.Libdl.dlopen(_gdx_lib(sysdir))
    f(name) = Base.Libc.Libdl.dlsym(lib, name)
    isfile(path) || throw(ArgumentError("no GDX file $path"))
    h = Ref{Ptr{Cvoid}}(C_NULL)
    msg = zeros(UInt8, 256)
    ok = ccall(f(:gdxcreated), Cint, (Ref{Ptr{Cvoid}}, Cstring, Ptr{UInt8}, Cint), h, sysdir, msg, 256)
    ok == 0 && throw(ErrorException("GDX library: " * unsafe_string(pointer(msg))))
    try
        err = Ref{Cint}(0)
        ccall(f(:c__gdxopenread), Cint, (Ptr{Cvoid}, Cstring, Ref{Cint}), h[], path, err) == 0 &&
            throw(ErrorException("GDX library: cannot open $path (error $(err[]))"))
        nsym, nuel = Ref{Cint}(0), Ref{Cint}(0)
        ccall(f(:c__gdxsysteminfo), Cint, (Ptr{Cvoid}, Ref{Cint}, Ref{Cint}), h[], nsym, nuel)
        buf = zeros(UInt8, 256)
        map_ = Ref{Cint}(0)
        labels = Vector{String}(undef, nuel[])
        for i in 1:nuel[]
            ccall(f(:c__gdxumuelget), Cint, (Ptr{Cvoid}, Cint, Ptr{UInt8}, Ref{Cint}), h[], i, buf, map_) == 0 &&
                throw(ErrorException("GDX library: label $i of $path"))
            labels[i] = unsafe_string(pointer(buf))
        end
        ccall(f(:c__gdxclose), Cint, (Ptr{Cvoid},), h[])
        return labels
    finally
        ccall(f(:gdxfree), Cint, (Ref{Ptr{Cvoid}},), h)
    end
end
