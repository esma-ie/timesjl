kind: request
target: docs/discrepancies.md
---
Three candidate rows for the first table (D numbers to be given; read from the source,
v4.9.8, and seen in TIMES.jl's models; not yet in a GAMS matrix):

1. `uc_cli.mod` L27-28: the sum runs over CM_BOXMAP(CM_EMIS,CM_HISTS,CM_BOX), but the
   column is VAR_CLIBOX(CM_VAR,CM_BOX,...), with CM_VAR the name in UC_CLI. A user
   constraint on a concentration (UC_CLI of CO2-PPM) therefore holds the column
   VAR_CLIBOX(CO2-PPM,ATM,T), which no climate equation has, and not the reservoir
   VAR_CLIBOX(CO2-ATM,ATM,T): the term limits nothing. UC_CLI of CO2-ATM works.
   Translated as written; demo12_cliuc has both.
2. `equ_ext.cli` L39-41: the coupling term of EQ_CLICONC names the agent's reservoir
   VAR_CLIBOX(CM_VAR,'ATM',T), with CM_VAR the gas itself. That is the reservoir of a gas
   of the user's own (coef_ext.cli L40-41), but those of CH4-MT and N2O-MT are CH4-ATM and
   N2O-ATM (initmty.cli L68-69): with CH4-MT as the agent, the term is a free column and
   the decay of methane adds no CO2. Translated as written; demo12_clifor has both.
3. `ppmain.mod` L1167-1169 with `init_ext.vda` L129 and `equserco.mod` L78, L101: the climate
   term is only in the RHS direction of a dynamic constraint. A constraint with UC_CLI that
   the user gives UC_T_SUCC, and no GROWTH or other attribute of UC_DYNT, stays in the LHS
   direction, and GAMS leaves the term out without a message. Translated as written.
