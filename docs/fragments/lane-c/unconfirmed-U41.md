kind: unconfirmed
---
+ | U41 | ppmain.mod's BOH/EOH statements: records on one target where the source is another symbol (M1.3 change 78) | G92 was run on GAMS for the form with one symbol on both sides (v4.9.8 L1009, L1014, L1020). Whether L1011 (UC_CUMACT into UC_CUMFLO), L1016 (ACT_CUM into FLO_CUM) and L1024-1025 (COM_CUMNET, COM_CUMPRD into COM_CUM) follow the same order was open when change 78 was built. | Settled (31 Dec 2026) by G118: they do. GAMS's values of that run are the expected values of `test/unit/test_m13_ppmain_cum_order.jl`. |
