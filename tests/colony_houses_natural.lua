local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local Kin=require'scripts.figure_kin_story'
local function yes()return true end
local function clone(x)
 if type(x)~='table' then return x end;local o={};for k,v in pairs(x) do o[k]=clone(v) end;return o
end
local function equal(a,b)
 if type(a)~=type(b) then return false end;if type(a)~='table' then return a==b end
 for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
 for k,v in pairs(b) do if a[k]==nil then return false end end;return true
end
local function step(w)
 local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
 elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes)) end
 return w
end
-- Exercise the game's real save/checksum/load code; stand-in for Defold's
-- storage transports plain tables by value, not by sharing an object graph.
local storage={}; sys={save=function(path,v) storage[path]=clone(v);return true end,
 load=function(path)return clone(storage[path]) end}
local reader=require'scripts.figures_reader'
local ui=require'scripts.colony_house_reader'
local figures=require'scripts.figures'
local oldstep=figures.step
local projects=require'scripts.strategic_projects'
local n_birth,n_death,n_offers,n_candidates=0,0,0,0
local checked={}
figures.step=function(w,y)
 local budget=require("tests.colony_sample_budget").before(w,y)
 oldstep(w,y)
 local h=w.civilization.figures;local q=h and h.colonies
 if not q then return end
 local by_town={}
 for _,e in ipairs(q.events) do if e.year==y and (e.kind=='birth' or e.kind=='death') then
  local t
  for _,town in ipairs(w.civilization.settlements) do if town.id==e.settlement_id then assert(not t);t=town end end
  assert(t and e.society_id==t.civilization_id)
  local v=by_town[t] or {birth=0,death=0};by_town[t]=v;v[e.kind]=v[e.kind]+1
  budget(t,e,v[e.kind])
  for _,l in ipairs(h.lines) do assert(l.settlement_id~=t.id) end
  local entry=w.meta.seed..':'..e.lineage_id..':'..y..':'..e.id
  if not checked[entry] then
   if e.kind=='birth' then n_birth=n_birth+1;assert(e.parent_id) else n_death=n_death+1 end
   checked[entry]=true
  end
 end end
end
for _,argpair in ipairs({{3874973,119},{87867631,146},{15050,150}}) do
 local seed,first=unpack(argpair)
 local a=assert(W.new_standard(seed,true,true));a.civilization.colony_houses_version=nil
 local b=assert(W.new_standard(seed,true,true));local t,k=0
 while b.meta.year<first+40 and t<90 do
  a=step(a);b=step(b); t=t+1
  local h=b.civilization.figures
  local q=h and h.colonies
  for _,town in ipairs(b.civilization.settlements) do
   local ca,cb=projects.offers(a,town.region_id),projects.offers(b,town.region_id)
   assert(equal(ca,cb),'project offer diverged')
   for i,offer in ipairs(ca) do
    local xa,xb=projects.house_duty_candidates(a,offer),projects.house_duty_candidates(b,cb[i])
    assert(equal(xa,xb),'personal duty roster diverged');n_offers=n_offers+1;n_candidates=n_candidates+#xa
   end
  end
  if q then h.colonies=nil end
  b.civilization.colony_houses_version=nil
  assert(equal(a,b),'rest of world diverged '..seed..'/'..t)
  b.civilization.colony_houses_version=1
  if q then h.colonies=q end
  if q then
   local l=q.lines[1];assert(l.origin_year==first and l.colony.cohort==26)
   assert(not l.people[1].parent_id and not l.people[1].birth_year and #q.lines<=12)
   assert(l.people[1].id~=h.lines[1].people[1].id)
   local seen={}
   for _,lines in ipairs({h.lines,q.lines}) do
    for _,line in ipairs(lines) do assert(not seen[line.settlement_id]);seen[line.settlement_id]=true end
   end
   local known,parent_of=Kin.links(l,b.meta.year)
   for i,p in ipairs(l.people) do assert(known(i) and p.species_id==h.lines[1].species_id)
    if i>1 then assert(parent_of(i)) end
   end
   if not k then k=l.id;print('first',seed,b.meta.year,l.origin_year,l.colony.region_id,l.name,l.people[1].name,l.id) end
  elseif b.meta.year>=first then error('missing registry '..seed..'/'..b.meta.year) end
 end
 local h=b.civilization.figures;local q=h.colonies;local l=q.lines[1]
 local function browse(w)
  local old=assert(reader.select(w,1,1))
  assert(reader.lines(w)[1].id==old.line.id and old.line.id~=l.id)
  local self={world=w,world_index=1,view='history',figure_line=1,figure_person=1}
  local stamp=E.Save.boundary_stamp(w)
  assert(ui.available(w,old.line) and ui.action(self,'colony_open'))
  local labels,btn={},{}
  local function text(_,x,y,v)labels[#labels+1]=v end
  local function button(_,x,y,z,h,v,action)btn[action]=true end
  assert(ui.draw(self,{width=960,height=540,margin=14},text,button,{}))
  assert(btn.colony_next_person and btn.colony_origin)
  local function find_label(fragment) for _,v in ipairs(labels) do if v:find(fragment,1,true) then return true end end end
  assert(find_label(l.name) and find_label(l.people[1].name) and find_label('отмечен на месте'))
  assert(ui.action(self,'colony_next_person'));labels={}
  assert(ui.draw(self,{width=1200,height=540,margin=14},text,button,{}))
  assert(find_label(l.people[2].name) and find_label('Родитель: '..l.people[1].name))
  assert(ui.action(self,'colony_origin') and not self.colony_page and reader.select(w,self.figure_line,self.figure_person).person.id==old.person.id)
  assert(E.Save.boundary_stamp(w)==stamp,'reader changed world')
 end
 browse(b);assert(E.Save.save(b,'test_colony_'..seed));local loaded=assert(E.Save.load('test_colony_'..seed))
 assert(equal(loaded.civilization.figures,h));browse(loaded)
 assert(E.Save.save(a,'legacy_'..seed));local legacy=assert(E.Save.load('legacy_'..seed))
 assert(legacy.civilization.colony_houses_version==nil and not legacy.civilization.figures.colonies)
 assert(t<90 and k and #l.people>=2)
 print('OK',seed,t,b.meta.year,#q.lines,#l.people,l.people[2].birth_year,l.people[2].name)
end

assert(n_death>0 and n_birth>0);print('UNIQUE EVENTS with exact town-year budgets',n_birth,'births',n_death,'deaths')

print('Unchanged ordinary project offers',n_offers,'eligible duty candidates',n_candidates)
