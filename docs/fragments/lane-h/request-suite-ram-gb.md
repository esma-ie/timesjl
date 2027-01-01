kind: request
target: reference/suite.toml
---
In the header, after the paragraph "Threads (James, 26 Nov 2026; ...)", a paragraph on the
new optional key:

```
# RAM (harness 0.3.14): `ram_gb = <GB>` is what a run of the model reserves in the run pool while
# it has no measured peak (its first run). Without the line: 16, and 4 for a crafted case
# (reference/crafted.toml). Later runs reserve the peak of their last OK
# run and a tenth, or more if a run since then that was not OK took more.
```

Recommended with it: `ram_gb = 4` in the entry `TIMES_Demo-demo12`. It is in the core tier, so its
first run in a new folder still reserves 16 GB; the crafted cases, which are demo12 with a few
records more, reserve 4 (their reference jobs held at most 0.45 GB).
