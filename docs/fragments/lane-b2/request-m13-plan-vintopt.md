kind: request
target: docs/m13-plan.md
---
VINTOPT 1 is translated (M1.5 change 12) and no longer refused. Two as-built notes still list it, and two
places say that it moved to M1.5. Exact text, then its replacement:

1. About L998 (the as-built note on prep_ext.vda).
   Now: "Refused: STAGES, POWERFLO, WAVER YES, %VINTOPT% 1, GR_VARGEN data, the"
   New: "Refused: STAGES, POWERFLO, WAVER YES, %VINTOPT% 1 (translated since, M1.5 change 12), GR_VARGEN data, the"
2. About L1021 (the as-built note on preppm.mod L218-252).
   Now: "Refused: %VINTOPT% 1 (L245-251). L253"
   New: "Refused: %VINTOPT% 1 (L245-251; translated since, M1.5 change 12). L253"
3. About L204 (the gate audit, "Moved to M1.5 as run options, refused with their message until then").
   Now: "%VINTOPT% 1 (fillvint.gms), %WAVER% YES (fillwave.gms)"
   New: "%VINTOPT% 1 (fillvint.gms; translated, M1.5 change 12), %WAVER% YES (fillwave.gms)"
4. About L298 (the table of the gate audit).
   Now: "| %OBJANN%, %VALIDATE%, %VINTOPT% 1, %WAVER%, %INTEXT_ONLY%, %PREP_ANS% | M1.5 (q1) |"
   New: "| %OBJANN%, %VALIDATE%, %VINTOPT% 1, %WAVER%, %INTEXT_ONLY%, %PREP_ANS% | M1.5 (q1); %VINTOPT% 1 translated in M1.5 change 12 |"
