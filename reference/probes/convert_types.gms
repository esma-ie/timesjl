* TIMES.jl probe CONVERT column types: one variable of every discrete type, exported by CONVERT with the
* harness's own options (reference/gams/convert.opt). run_probes.py prints what the two GDX files hold.
Sets p / p1*p2 /, i / i1*i3 /;
Variable z;
Positive Variable co;
Binary Variable bi;
Integer Variable in1;
SemiCont Variable sc;
SemiInt Variable si;
SOS1 Variable so1(p,i);
SOS2 Variable so2(i);
co.up = 4;
in1.lo = 1;
in1.up = 7;
sc.lo = 3;
sc.up = 10;
si.lo = 2;
si.up = 6;
so1.up(p,i) = 5;
so2.up(i) = 8;
Equations obj, lim;
obj.. z =e= co + 2*bi + 3*in1 + 4*sc + 5*si + sum((p,i), ord(i)*so1(p,i)) + sum(i, so2(i));
lim.. co + bi + in1 + sc + si + sum((p,i), so1(p,i)) + sum(i, so2(i)) =g= 2;
Model m / all /;
m.optfile = 1;
solve m using mip minimizing z;
