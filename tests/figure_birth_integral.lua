local S=require "scripts.figure_birth_sample"
local l={id="a",species_id="sp",society_id="c",settlement_id="t",founding={region_id=1}}
local w={meta={seed=12}};local c={figures={lines={l}}}
local t={id="t",region_id=1,civilization_id="c",population=10.4,births=.6}
local function p(y,ok) return S.permit(w,c,l,t,y,{1},ok~=false) end
assert(not p(1) and p(2));assert(not p(4));assert(not p(5,false));assert(not p(6))
w.meta.seed=99;assert(not p(7));t.births=2.2;assert(p(8));t.births=0;assert(not p(9))
t.births=.6;t.population=1.99;assert(not p(10) and not l.birth_carry)
t.population=10.9;assert(not p(11));t.region_id=2;assert(not p(12));t.region_id=1;c.figures.lines[2]=l
assert(not p(13));c.figures.lines[2]=nil;assert(not p(14));l.birth_carry.f=0/0;assert(not p(15))
t.births=math.huge;assert(not p(16));t.births=.6;l.birth_carry=true;assert(not p(17))
print("birth sample: continuity; observed population; positive fractional accounting; no synthetic ancestry")
