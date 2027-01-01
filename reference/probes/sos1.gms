* TIMES.jl probe SOS1/semicontinuous, part 1: does the MIP solver honour SOS1 variables?
* Two sets of three variables; the set is the last index, as in VAR_DNCAP(R,ALLYEAR,P,UNIT)
* (mod_vars.dsc L14, TIMES v4.9.8). At most one variable of each set may be above 0.
* Objective: 18 honoured (x2 = 3 in both sets), 44 if the sets are ignored, 9 if they are taken as one.
Sets p / p1*p2 /, i / i1*i3 /;
Parameters c(i) / i1 2, i2 3, i3 1 /, cap(i) / i1 4, i2 3, i3 5 /;
Variable z;
SOS1 Variable x(p,i);
x.up(p,i) = cap(i);
Equations obj, lim(p);
obj.. z =e= sum((p,i), c(i)*x(p,i));
lim(p).. sum(i, x(p,i)) =l= 20;
Model m / all /;
option optcr = 0, optca = 0;
solve m using mip maximizing z;
file r / 'result.txt' /;
put r;
put 'model status ' m.modelstat:0:0 ', solve status ' m.solvestat:0:0 /;
if(m.modelstat = 1,
   put 'objective ' z.l:0:6 /;
   loop((p,i), put 'x(' p.tl:0 ',' i.tl:0 ') = ' x.l(p,i):0:6 /);
   if(abs(z.l - 18) < 1e-6, put 'SOS1: honoured' /);
   if(abs(z.l - 44) < 1e-6, put 'SOS1: IGNORED' /);
   if(abs(z.l - 9) < 1e-6, put 'SOS1: all variables taken as ONE set' /);
else
   put 'SOS1: no optimal solution returned' /;
);
putclose r;
