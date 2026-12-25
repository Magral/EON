-- Compare the saved legacy rule with the enabled fresh ordinary rule. No historical load is migrated.
local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn';local F=require'scripts.figures';local P=require'scripts.strategic_projects'
local function copy(t) if type(t)~='table' then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local files={};sys={get_save_file=function(a,b)return b end,load=function(k)return copy(files[k])end,save=function(k,v)files[k]=copy(v);return true end}
local seed=assert(tonumber(arg[1]));local goal=assert(tonumber(arg[2]));local yes=function()return true end
local yearly,expected={},{};local totals={};local on=false
local function registry(w,f)local h=w.civilization.figures;if h then for _,r in ipairs{h,h.colonies or {}}do for _,l in ipairs(r.lines or {})do f(l,r)end end end end
local function step(w)local s=assert(T.start(w));while s.phase=='seeking' do local detail;w,s,detail=T.advance_detached(w,yes);assert(w,tostring(s)..':'..tostring(detail))end;if s.choice_kind=='creator' then assert(E.Creator.choose(w,s.choice_id,'observe'));E.Chronicle.collect(w)elseif s.choice_kind=='community' then w=assert(T.resolve_community(w,s.choice_id,'delegate',yes))end;return w end
local function site(w,l)for _,t in ipairs(w.civilization.settlements)do if t.id==l.settlement_id and t.population>0 and t.civilization_id==l.society_id and not l.untraced then return t end end end
local normal=F.step
F.step=function(w,y)
 if w.civilization.figures and w.civilization.figures.last_year>=y then return normal(w,y) end
 local a={};for _,t in ipairs(w.civilization.settlements or {})do
  a[#a+1]=('%s:%s:%a:%a:%a:%a'):format(t.id,t.civilization_id,t.population,t.births or 0,t.deaths or 0,t.materials or 0)
 end
 local snap=table.concat(a,'/')..(' RNG:%s/%s'):format(tostring(w.rng_states and w.rng_states.map),tostring(w.rng_states and w.rng_states.biosphere))
 if on then assert(yearly[y]==snap,'aggregate/RNG year '..y)else yearly[y]=snap end
 local old,spent={},{};registry(w,function(l)local t=site(w,l);local eligible=false
  for _,p in ipairs(l.people)do if p.status=='resident' then old[p.id]={aging=p.aging_year,adult=p.adult_year}
   if p.aging_year<=y and p.adult_year<=y and p.first_seen<y then eligible=true end end end
  if t and eligible then
   local prior=totals[l.id];if not prior or prior.y~=y-1 or prior.site~=t.id or prior.region~=t.region_id then prior={used=0,mass=0,site=t.id,region=t.region_id}end
   prior.y=y;prior.mass=prior.mass+(t.deaths or 0);totals[l.id]=prior;spent[l.id]=prior
  else totals[l.id]=nil end
 end)
 normal(w,y)
 registry(w,function(l)for _,p in ipairs(l.people)do
  if old[p.id] and p.status=='dead' then assert(p.death_year==y and old[p.id].aging<=y and old[p.id].adult<=y)
   local b=assert(spent[l.id]);b.used=b.used+1;assert(b.used<=b.mass+1e-8,'overspent '..l.id..' '..y)
  elseif old[p.id] and p.status=='untraced' then assert(not p.death_year) end
 end end)
end
local raw=F.step; F.step=function(...) local ok,err=pcall(raw,...); if not ok then print('HOOK',err);error(err)end end
local function summary(w)
 local high,highest,n,d=0,0,0,0;local named={}
 registry(w,function(l)for _,p in ipairs(l.people)do if p.birth_year then
  if p.status=='resident' then n=n+1;local age=w.meta.year-p.birth_year;highest=math.max(age,highest);if age>100 then high=high+1 end end
  if p.status=='dead' then d=d+1 end
  if l.id=='lineage.civilization_2' and (p.id==l.id..'.6' or p.id==l.id..'.8') then named[#named+1]=p.name..' b'..p.birth_year..' '..p.status..' '..(p.death_year or '-')end
 end end end);return n,d,highest,high,table.concat(named,'; ')
end
for mode=0,1 do
 on=mode==1;totals={};local w=assert(W.new_standard(seed,true,true));assert(w.civilization.figure_mortality_carry_version==1);w.civilization.figure_birth_sampling_version=nil;w.civilization.figure_capacity_sampling_version=nil -- isolate pre-census mortality in both historical year-zero branches
 if not on then w.civilization.figure_mortality_carry_version=nil end -- explicit previous-version fixture at year zero
 local stops=0;local qs=0
 while w.meta.year<goal do w=step(w);stops=stops+1
  local a={};for _,t in ipairs(w.civilization.settlements or {})do for _,q in ipairs(P.offers(w,t.region_id))do
   a[#a+1]=table.concat({q.key,q.cost,q.materials,q.recipient_materials or '-',q.partner_materials or '-',tostring(q.available)},':');qs=qs+1 end end
  local stamp=w.meta.year..'/'..w.planet.climate.season_index..'/'..w.creator.influence..'/'..table.concat(a,'|')
  if on then assert(stamp==expected[stops],'price/stop mismatch '..stops..' y'..w.meta.year)else expected[stops]=stamp end
 end
 if on then assert(#expected==stops)end
 if seed==3874973 and w.meta.year>=200 then
  -- Load the real mature snapshot from each branch; no conversion, death on boot, or invented birthdays.
  local stamp=assert(E.Save.boundary_stamp(w));assert(E.Save.save(w,'mortality_qa'))
  local loaded=assert(E.Save.load('mortality_qa'));assert(E.Save.boundary_stamp(loaded)==stamp)
  assert(loaded.civilization.figure_mortality_carry_version==(on and 1 or nil));w=loaded
  local h;for _,l in ipairs(w.civilization.figures.lines) do if l.id=="lineage.civilization_2" then h=l end end
  assert(h and h.species_id=="burrower" and h.settlement_id=="settlement_3")
  for _,row in ipairs{{6,"Таиет",148,158,192},{8,"Ульир",157,167,200}} do
    local p=h.people[row[1]]
    assert(p.id==h.id.."."..row[1] and p.name==row[2] and p.birth_year==row[3] and p.adult_year==row[4])
    if on then assert(p.status=="dead" and p.death_year==row[5] and p.end_reason=="death")
    else assert(p.status=="resident" and not p.death_year) end
  end
 end
 print('MODE',seed,mode,w.meta.year,stops,qs,summary(w));io.flush()
end
