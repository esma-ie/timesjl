* TIMES.jl probe default MIP solver: the solver GAMS has active for each model type. run_probes.py adds
* the solver that ran, from the SOLVE SUMMARY.
Variable z;
Integer Variable n;
n.up = 9;
Equations obj, lim;
obj.. z =e= 3*n;
lim.. 2*n =g= 5;
Model m / all /;
option optcr = 0, optca = 0;
solve m using mip minimizing z;
file r / 'result.txt' /;
put r;
put 'active for LP ' system.LP ', MIP ' system.MIP ', RMIP ' system.RMIP /;
put 'model status ' m.modelstat:0:0 ', solve status ' m.solvestat:0:0 ', objective ' z.l:0:6 ' (9 expected)' /;
putclose r;
