* TIMES.jl probe SOS1/semicontinuous, part 2: does the MIP solver honour semi-continuous variables?
* y is 0 or between 3 and UP (--UP=10 or --UP=INF), as VAR_SNCAP (mod_vars.dsc L15-19, TIMES v4.9.8).
* Demand 1 is cheapest without y (w = 1, cost 2), demand 2 with it (y = 3, cost 3).
* Objective: 5 honoured, 6 if y is continuous from 3 up, 3 if it is continuous from 0 up.
$if not set UP $set UP 10
Set d / d1*d2 /;
Parameter dem(d) / d1 1, d2 2 /;
Variable z;
Positive Variable w(d);
SemiCont Variable y(d);
w.up(d) = 10;
y.lo(d) = 3;
y.up(d) = %UP%;
Equations obj, bal(d);
obj.. z =e= sum(d, y(d) + 2*w(d));
bal(d).. y(d) + w(d) =g= dem(d);
Model m / all /;
option optcr = 0, optca = 0;
solve m using mip minimizing z;
file r / 'result.txt' /;
put r;
put 'model status ' m.modelstat:0:0 ', solve status ' m.solvestat:0:0 /;
if(m.modelstat = 1,
   put 'objective ' z.l:0:6 /;
   loop(d, put 'y(' d.tl:0 ') = ' y.l(d):0:6 ', w(' d.tl:0 ') = ' w.l(d):0:6 /);
   if(abs(z.l - 5) < 1e-6, put 'semi-continuous: honoured' /);
   if(abs(z.l - 6) < 1e-6, put 'semi-continuous: taken as CONTINUOUS from its lower bound' /);
   if(abs(z.l - 3) < 1e-6, put 'semi-continuous: lower bound IGNORED' /);
else
   put 'semi-continuous: no optimal solution returned' /;
);
putclose r;
