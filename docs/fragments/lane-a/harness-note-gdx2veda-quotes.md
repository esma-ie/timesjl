kind: harness-note
---
- `gdx2veda` 54.6.1 does not double a `"` inside a label or a description: a description `3" pipe, high` is written `"3" pipe, high"`, which `read_veda` and `vdparse.py` cannot split with certainty (they misread or refuse the line). Seen on a small GDX file of our own (1 Jan 2027); none of the 990 `.vde` and `.vds` files of the open references has one.
