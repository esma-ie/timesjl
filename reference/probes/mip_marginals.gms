* TIMES.jl probe MIP marginals: what a solver returns as marginals of a small MIP.
* One optimum: y1 = y2 = 1, x1 = 6, x2 = 1, cost 51. With y fixed there the LP has one dual solution, and
* the LP relaxation another, so the numbers tell which LP the marginals come from:
*                     demand     cap1     cap2       y1       y2
*   y fixed at 1           8       -3        0       -8        3
*   LP relaxation       8.75    -3.75    -0.75    -12.5        0
* NA for all of them: the solver returned no marginals. GAMS 54 returns none for a MIP unless asked
* (its release notes, requestMarginals and CPLEX's solvefinal), so the cases differ in who asks:
*   --TIMES=YES          the settings of a TIMES solve: the run file's options and solve.mod L14-18 (v4.9.8)
*   --FINAL=YES          a cplex.opt with solvefinal 1 (read only with optfile = 1, so with --TIMES=YES)
*   requestMarginals=1   GAMS's own option, on the command line
* The last lines hold what three forms of the TIMES reports make of the marginals (rptmisc.rpt, v4.9.8):
* a $= (L62-64), a rounded copy under a $-condition (L21) and a quotient under one (L44).
$if not set TIMES $set TIMES NO
$if not set FINAL $set FINAL NO
$ifi %FINAL%==YES $echo solvefinal 1 > cplex.opt
Variable z;
Positive Variables x1, x2;
Binary Variables y1, y2;
Equations obj, demand, cap1, cap2;
obj.. z =e= 5*x1 + 8*x2 + 10*y1 + 3*y2;
demand.. x1 + x2 =g= 7;
cap1.. x1 - 6*y1 =l= 0;
cap2.. x2 - 4*y2 =l= 0;
Model m / all /;
option optcr = 0;
$ifthen.times %TIMES%==YES
option reslim = 50000, profile = 1, solveopt = replace;
option iterlim = 999999, limrow = 0, limcol = 0, solprint = off, bratio = 1;
m.optfile = 1;
m.prioropt = 0;
m.modelstat = 0;
m.tolproj = 1e-8;
$endif.times
solve m using mip minimizing z;
Scalars rdf / 0.5 /, par_combalem / 0 /, par_actm / 0 /, par_ncapm / 0 /;
par_combalem $= demand.m*rdf;
par_actm$x1.m = round(x1.m*rdf, 7);
par_ncapm$(y1.m*rdf) = y1.m/rdf;
file r / 'result.txt' /;
put r;
put 'model status ' m.modelstat:0:0 ', solve status ' m.solvestat:0:0 /;
put 'name            level     marginal' /;
put 'obj     ' obj.l:13:6    obj.m:13:6 /;
put 'demand  ' demand.l:13:6 demand.m:13:6 /;
put 'cap1    ' cap1.l:13:6   cap1.m:13:6 /;
put 'cap2    ' cap2.l:13:6   cap2.m:13:6 /;
put 'x1      ' x1.l:13:6     x1.m:13:6 /;
put 'x2      ' x2.l:13:6     x2.m:13:6 /;
put 'y1      ' y1.l:13:6     y1.m:13:6 /;
put 'y2      ' y2.l:13:6     y2.m:13:6 /;
put 'reports: PAR_COMBALEM' par_combalem:13:6 ', PAR_ACTM' par_actm:13:6 ', PAR_NCAPM' par_ncapm:13:6 /;
putclose r;
