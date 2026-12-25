local E=require'scripts.eon';local W=require'scripts.world_slots';local F=require'scripts.figures';local sample=require'scripts.figure_birth_sample'
local seed=tonumber(arg[1]);local native=F.step
local function start(on) local w=assert(W.new_standard(seed,true,true));local c=w.civilization;assert(c.figure_birth_sampling_version==1 and c.figure_capacity_sampling_version==1);c.figure_birth_sampling_version=on and 1 or nil;c.figure_capacity_sampling_version=on and arg[2]~='birth-only' and 1 or nil;return w end
local a,b=start(false),start(true);local total,sub1,delta_count=0,0,0
local function each(w,fn)
 local h=w.civilization.figures;if h then for _,r in ipairs{h,h.colonies or {}} do for _,l in ipairs(r.lines or {})do fn(l,r) end end end
end
local gap={};local credited={};local function tick(w)
 local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
 if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
end
local permit=sample.permit;sample.permit=function(w,c,l,t,y,active,qualifies)
 local key=l.id;local last=credited[key];local old=l.birth_carry
 local result=permit(w,c,l,t,y,active,qualifies)
 if l.birth_carry then
  if not last or last.year~=y-1 or not old or old.f~=last.f then last={sum=0,n=0};credited[key]=last end
  last.sum=last.sum+t.births;last.n=last.n+(result and 1 or 0);last.year=y;last.f=l.birth_carry.f
  assert(last.n<=math.floor(last.sum+1e-8),"birth budget "..key)
 else credited[key]=nil end
 return result
end
local function count(l) local n,d,u=0,0,0;for _,p in ipairs(l.people)do if p.status=="resident" then n=n+1 elseif p.status=="dead" then d=d+1 else u=u+1 end end;return n,d,u end
F.step=function(w,y)
 if w~=b or w.civilization.figures and w.civilization.figures.last_year>=y then return native(w,y) end
 local sizes={};each(w,function(l)sizes[l.id]=#l.people end);local out=native(w,y)
 local m={};for _,t in ipairs(w.civilization.settlements or {}) do m[t.id]=t end
 each(w,function(l) local t=m[l.settlement_id];local p=l.people[#l.people]
   if sizes[l.id] and #l.people>sizes[l.id] and p.birth_year==y then total=total+1;if t.births<1 then sub1=sub1+1 end
    assert(not p.death_year and t.births>0 and p.parent_id)
    local par=l.people[assert(tonumber(p.parent_id:sub(#l.id+2)))];assert(par and par.status=="resident" and par.id==p.parent_id and not par.death_year and not par.sample_end_year and par.adult_year<y,"parent eligibility survived trim")
   end
   if t and t.population>0 and not l.untraced then local n=count(l);if n>math.floor(t.population) then
    local q=gap[l.id] or {first=y,n=0};gap[l.id]=q;q.n=q.n+1 end end
 end)
 return out
end
while a.meta.year<550 do tick(a);tick(b)
 assert(a.meta.year==b.meta.year and a.rng_states.biosphere==b.rng_states.biosphere and a.rng_states.map==b.rng_states.map,"timeline")
 local ac,bc=a.civilization,b.civilization;assert(#ac.settlements==#bc.settlements)
 for i,t in ipairs(ac.settlements)do local u=bc.settlements[i];assert(t.id==u.id and t.population==u.population and t.births==u.births and t.deaths==u.deaths and t.materials==u.materials)end
end
local aa={};each(a,function(l)aa[l.id]=l end);local towns={};for _,t in ipairs(b.civilization.settlements)do towns[t.id]=t end
local before,after,over=0,0,0;local losses,affected=0,0
each(b,function(l)local ll=aa[l.id];local n,d,u=count(l);local t=towns[l.settlement_id];local old=ll and count(ll)
 local nn=0;for _,p in ipairs(l.people) do if p.end_reason=="sample_capacity" then assert(p.status=="untraced" and not p.death_year and p.sample_end_year~=nil); nn=nn+1 end end;losses=losses+nn;if nn>0 then affected=affected+1 end
 if t and t.population>0 and not l.untraced then
  if old==0 then before=before+1 end;if n==0 then after=after+1 end;if n>t.population then over=over+1 end
  if old==0 or n>t.population or l.name=="Кералан" or l.name=="Сарисам" then print("HOUSE",seed,l.name,old,n,d,u,t.population,gap[l.id] and gap[l.id].first,gap[l.id] and gap[l.id].n) end
 end
end)
local gaps=0;for _,v in pairs(gap)do gaps=gaps+1 end
if arg[2]~="birth-only" then assert(over==0 and gaps==0,"named register exceeds actual living population") end
print("RESULT",seed,before,after,over,total,sub1,"any_gap_houses",gaps,"losses",losses,affected)
