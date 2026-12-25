-- Targeted integrity checks using controlled copies of a genuine ordinary world. Not historical outcomes.
local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn';local F=require'scripts.figures'
local function copy(t)if type(t)~='table'then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function yes()return true end
local function step(w)local s=assert(T.start(w));while s.phase=='seeking' do w,s=T.advance_detached(w,yes);assert(w,s)end;if s.choice_kind=='creator' then assert(E.Creator.choose(w,s.choice_id,'observe'));E.Chronicle.collect(w)elseif s.choice_kind=='community' then w=assert(T.resolve_community(w,s.choice_id,'delegate',yes))end;return w end
local function eligible(l,y)for _,p in ipairs(l.people)do if p.status=='resident' and p.first_seen<y and p.adult_year<=y and p.aging_year<=y then return p end end end
local function target(w)
 local h=w.civilization.figures;if h then for _,r in ipairs{h,h.colonies or {}}do for i,l in ipairs(r.lines or {})do local c=l.mortality_carry
 if c and c.f>.1 and c.f<.95 and eligible(l,w.meta.year+1)then return l end end end end
end
local world=assert(W.new_standard(3874973,true,true));assert(world.civilization.figure_mortality_carry_version==1)
while not target(world) and world.meta.year<400 do world=step(world)end;local original=assert(target(world));local y=world.meta.year+1
for _,case in ipairs{'continuous','missed_year','wrong_region','other_seed','other_line','other_species','other_civ','other_site','lost_site','empty_site','duplicate_house','missing_carry','no_eligible'}do
 local w=copy(world);local l=target(w);local prev=l.mortality_carry;local t;for _,z in ipairs(w.civilization.settlements)do if z.id==l.settlement_id then t=z end end
 local source=t.civilization_id;local d=1-prev.f/2; t.deaths=d;w.meta.year=y
 local people={};for _,p in ipairs(l.people)do if p.status=='resident' then people[p.id]=true end end
 if case=='missed_year'then prev.y=prev.y-1 elseif case=='wrong_region'then prev.region=-3 elseif case=='other_seed'then prev.seed=-1 elseif case=='other_line'then prev.line='foreign' elseif case=='other_species'then prev.species='foreign' elseif case=='other_civ'then prev.civ='foreign' elseif case=='other_site'then prev.site='foreign' elseif case=='lost_site'then t.civilization_id='foreign' elseif case=='empty_site'then t.population=0 elseif case=='duplicate_house'then
 local fake=copy(l);fake.id=l.id..'.alternate';table.insert(w.civilization.figures.lines,fake)
 elseif case=='missing_carry'then l.mortality_carry=nil elseif case=='no_eligible'then for _,p in ipairs(l.people)do if people[p.id] then p.adult_year=y+2;p.aging_year=y+20 end end end
 local pop=t.population;F.step(w,y);local died,lost=0,0
 for _,p in ipairs(l.people)do if people[p.id] then if p.status=='dead' then assert(p.death_year==y and p.adult_year<=y);died=died+1 elseif p.status=='untraced' then assert(not p.death_year);lost=lost+1 end end end
 assert(t.population==pop and t.deaths==d);assert(died==(case=='continuous' and 1 or 0),case)
 if case=='lost_site' or case=='empty_site' then assert(not l.mortality_carry and lost>0 and l.untraced==y)
 elseif case=='no_eligible' or case=='duplicate_house' then assert(not l.mortality_carry and lost==0)
 else assert(l.mortality_carry and l.mortality_carry.y==y and math.abs(l.mortality_carry.f-(case=='continuous' and prev.f+d-1 or d))<1e-10) end
 local held=l.mortality_carry;F.step(w,y);assert(l.mortality_carry==held and t.population==pop,'double spend same year')
 print('GUARD',case,world.meta.year,original.id,original.settlement_id,('%.4f'):format(d),died,lost)
end
