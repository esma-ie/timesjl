kind: request
target: README.md
---
Replace the status box at the top (it starts "> **Status (1 Dec 2026): Phase 1.") with
the text below. Its first line says that this is a preview; the milestone states follow
docs/translation-guide.md, "Status", and docs/release-notes.md. Change the date to the
day of the tag if it is not 1 Jan 2027.

> **Status (1 Jan 2027): first release, 27.0.0, a preview** of Phase 1
> ([release notes](docs/release-notes.md)). M1.0 to M1.4 passed; M1.5 (run options)
> and M1.6 (reports) under way; the complete Phase 1 release is M1.7, later. The
> Phase 2 speed work runs alongside, on its own branch, and is not in the release.
> TIMES.jl reads a TIMES model from its own `.run` and DD files,
> preprocesses it, builds it and solves it without GAMS. It runs city,
> national and multi-regional models: New York City (OTNYC, OTCGEN), New
> Zealand (TIMES-NZ) and the United States in nine regions (OTUS9r, 2.5
> million rows). On the five open models of the M1.3 gate (demo12, TIMES-NZ-steady,
> OTCGEN, OTNYC, OTUS9r) its preprocessing matches GAMS's at 1e-9, REDUCE
> off and as run; demo12's model matches GAMS's matrix and objective in CI, and
> on OTUS9r GAMS's optimum was cross-evaluated in TIMES.jl's model (layer 3 one
> way, #61). These checks were made against TIMES v4.9.7 references; against
> v4.9.8 the changed GAMS files were checked on crafted demo12 cases
> ([Probes against GAMS](#probes-against-gams)). It does not write TIMES's
> report parameters or VEDA files yet (M1.6), a few TIMES features are not
> translated yet ([the list](docs/release-notes.md#what-timesjl-refuses)), and its
> interfaces may still change before M1.7. It is still much slower than GAMS at
> building a model; that is the Phase 2 work. See [Progress](#progress).
>
> TIMES.jl is an independent project of ESMA Ltd. It is not an official
> IEA-ETSAP product and is not endorsed by IEA-ETSAP or the TIMES maintainers.
