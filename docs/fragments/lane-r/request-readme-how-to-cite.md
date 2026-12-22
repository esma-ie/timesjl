kind: request
target: README.md
---
In "How to cite": the version is 27.0.0 (Project.toml and CITATION.cff), and there is a
release. Replace "TIMES.jl has no release and no DOI yet, so give the commit you used
(the first seven characters of its hash) and the date you accessed it." with "Give the
version you used (27.0.0 is the first release, a preview); for a commit between
releases, give the first seven characters of its hash and the date you accessed it.
TIMES.jl has no DOI." In the quoted citation and in the BibTeX entry, `version 0.0.1`
and `version = {0.0.1}` become 27.0.0, and the year 2026 becomes 2027 (`(2026)` in the
quoted citation, `year = {2026}` in the BibTeX entry), as in CITATION.cff's
preferred-citation (James: year 2027). The URL `https://github.com/esma-ie/TIMESjl`
in both becomes `https://github.com/esma-ie/timesjl`, as in CITATION.cff.
