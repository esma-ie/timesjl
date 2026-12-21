kind: request
target: README.md
---
In "Quick start", "What you need", the row "Operating system": the workstation has run
Linux since 13 Dec 2026 and CI runs on ubuntu-latest only, so Windows is no longer
tested. Replace the row with:

| Operating system | Linux (tested: in CI and on the maintainer's workstation). Windows and macOS are not tested in CI; every dependency, HiGHS included, has Windows and macOS builds |

Also in "Quick start", step 3: the sample output and the timings in the paragraph after
it were made on a Windows workstation (18 Nov 2026). Keep them as dated, or remake them
on Linux, as TIMES.jl with HiGHS gives them (no CPLEX timing).
