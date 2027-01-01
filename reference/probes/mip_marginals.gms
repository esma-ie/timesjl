* TIMES.jl probe MIP marginals: what a solver returns as marginals of a small MIP.
* One optimum: y1 = y2 = 1, x1 = 6, x2 = 1, cost 51. With y fixed there the LP has one dual solution, and
* the LP relaxation another, so the numbers tell which LP the marginals come from:
*                     demand     cap1     cap2       y1       y2
*   y fixed at 1           8       -3        0       -8        3
*   LP relaxation       8.75    -3.75    -0.75    -12.5        0
Variable z;
Positive Variables x1, x2;
Binary Variables y1, y2;
Equations obj, demand, cap1, cap2;
obj.. z =e= 5*x1 + 8*x2 + 10*y1 + 3*y2;
demand.. x1 + x2 =g= 7;
cap1.. x1 - 6*y1 =l= 0;
cap2.. x2 - 4*y2 =l= 0;
Model m / all /;
option optcr = 0, optca = 0;
solve m using mip minimizing z;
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
putclose r;
