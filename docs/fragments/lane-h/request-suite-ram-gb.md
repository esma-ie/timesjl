kind: request
target: reference/suite.toml
---
In the header, after the paragraph "Threads (James, 26 Nov 2026; ...)", a paragraph on the
new optional key (no entry needs it now):

```
# RAM (harness 0.3.14): `ram_gb = <GB>` is what a run of the model reserves in the run pool while
# it has no measured peak (its first run). Without the line: 16, and 4 for a crafted case
# (reference/crafted.toml). Later runs reserve their last measured peak and a tenth.
```
