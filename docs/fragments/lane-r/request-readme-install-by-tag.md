kind: request
target: README.md
---
In "Quick start", "2. Install TIMES.jl": install the release by its tag. Replace the
code block `Pkg.add(url="https://github.com/esma-ie/TIMESjl")` with:

```julia
using Pkg
Pkg.add(url="https://github.com/esma-ie/timesjl", rev="v27.0.0")
```

and after the paragraph that follows it ("This installs TIMES.jl ... from its GitHub
address."), add:

`rev="v27.0.0"` installs the first release, 27.0.0, a preview of Phase 1
([release notes](docs/release-notes.md)). Leave out `rev` to install the newest
`main` instead.
