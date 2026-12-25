local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'; local yes=function()return true end
local function step(w) local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
 elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes)) end
 return w end
local H=require'scripts.house_duties';local P=require'scripts.house_duty_panel';local L=require'scripts.colony_house_reader'
local function copy(t) if type(t)~='table' then return t end;local o={};for k,v in pairs(t) do o[k]=copy(v) end;return o end
local function one(t,k,id) for _,v in ipairs(t or {})do if v[k]==id then return v end end end
local files={};sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,load=function(k)return copy(files[k] or {})end}
local function save(w) return W.save(1,w) end
local function adult(w,q) return T.house_duty_candidates(w,q) end
local function caption(w,line,who,expected)
 local source=one(w.civilization.figures.lines,'society_id',line.society_id);local oi
 for i,v in ipairs(w.civilization.figures.lines) do if v==source then oi=i end end
 local host={view='history',world_index=1,figure_line=oi,figure_person=1,world=w,nodes={},buttons={}}
 assert(L.action(host,'colony_open'));local locals=L.lines(w);local n=0
 for i,ln in ipairs(locals) do if ln==line then break end;if ln.society_id==line.society_id and ln.species_id==line.species_id then assert(L.action(host,'colony_next'));n=n+1 end end
 for i,p in ipairs(line.people) do if p.id==who then break end;assert(L.action(host,'colony_next_person')) end
 local out;local before=E.Save.boundary_stamp(w)
 for _,width in ipairs({960,1200}) do
  local shown,btn,geometry=nil,{},{}
  local function text(_,x,y,v,scale)
   if v:match('ед%. матер%.') then assert(not shown);shown=v
    assert(x>320 and x<width-160 and y==168 and scale==.46)
    if os.getenv('EON_LOCAL_LAYOUT') then print('METRIC',width,'text',x,y,scale,0,v) end
   end
  end
  local function button(_,x,y,wd,ht,_,key)
   assert(x-wd/2>=12 and x+wd/2<=width-12);btn[key]=true;geometry[#geometry+1]={y,ht}
  end
  assert(L.draw(host,{width=width,height=540,margin=12},text,button,{},nil))
  assert((shown~=nil)==expected and btn.colony_tree and btn.colony_origin)
  if shown then for _,g in ipairs(geometry) do assert(g[1]+g[2]/2<162) end end
  -- Same panel. Enter the real dated-look view when it is offered; return
  -- to the exact person and verify that no step/slot changed.
  if btn.colony_epoch then assert(L.action(host,'colony_epoch') and host.colony_page.wardrobe)
   assert(L.action(host,'colony_epoch_back') and not host.colony_page.wardrobe)
   assert(line.people[host.colony_page.p].id==who)
  end
  if width==960 then out=shown else assert(out==shown) end
 end
 assert(E.Save.boundary_stamp(w)==before);return out
end
local function communal_stage(w,id,year,stage)
 for i=1,9 do
  for _,e in ipairs(T.strategic_journal(w)) do
   if e.kind=='strategic_work' and e.year==year and e.data.id==id and e.data.completed==stage then
    assert(not e.data.measure.house_work);return e.data.measure
   end
  end
  if w.meta.year>year+2 then break end;w=step(w)
 end;error('communal parity')
end
local function run(seed,site,first,family,yr,expected_unpaid,expected_closed,fresh_pair)
 local w=assert(W.new_standard(seed,true,true));local q
 -- Preserve the legacy two-person snapshot at the same seed before testing the actual fresh line.
 if expected_closed then w.civilization.figure_birth_sampling_version=nil;w.civilization.figure_capacity_sampling_version=nil end
 local trained=false
 for i=1,110 do
  if w.meta.year>=yr then
   local offers=T.strategic_offers(w,site)
   q=one(offers,'family',family)
   if q and q.available then break end
   local course=one(offers,'family',first)
   if not trained and first and course and course.available then
    local rr;w,rr=T.support_project(w,course,yes);assert(w,rr);trained=true
    print('course',seed,w.meta.year,site,course.cost,course.materials);io.flush()
   end
  end
  if w.meta.year>yr+90 then error('no offer '..w.meta.year) end
  w=step(w)
 end
 assert(q and q.available);local ln=one(L.lines(w),'settlement_id',q.town);assert(ln and not ln.founding and ln.colony.region_id==site)
 local surname=ln.name;local original=one(w.civilization.figures.lines,'society_id',ln.society_id)
 local d=P.choices({world=w},{region=site},q,T)
 if expected_closed then
  assert(seed==87867631 and w.meta.year==491 and site==60 and q.town=='settlement_6' and q.destination==59 and q.cost==8 and q.materials==.04)
  assert(#d==0 and #adult(w,q)==0 and #ln.people==2 and ln.id=='colony.civilization_2.settlement_6')
  local stamp,echo=E.Save.boundary_stamp(w),w.creator.influence
  for i,yr_dead in ipairs({231,254}) do local p=ln.people[i];assert(p.id==ln.id..'.'..i and p.status=='dead' and p.death_year==yr_dead)
   local z,err=T.support_project(w,q,yes,{house=ln.id,person=p.id});assert(not z and err=='house_duty_ineligible')
  end
  local z,err=T.support_project(w,q,yes,{house=original.id,person=original.people[1].id})
  assert(not z and err=='house_duty_ineligible' and E.Save.boundary_stamp(w)==stamp and w.creator.influence==echo)
  local communal,cr=assert(T.support_project(w,q,save));assert(not cr.data.measure.house_duty and communal.creator.influence==echo-8)
  local now=assert(W.load(1));assert(#T.house_duties(now,site)==0)
  local cm=communal_stage(now,cr.data.id,492,1);local route=assert(cm.route)
  assert(cm.materials==.04 and not cm.house_work and route.from=='settlement_7' and route.to=='settlement_6'
   and route.from_region==59 and route.to_region==60 and math.abs(route.amount-.2)<1e-8)
  print('PASS local house ended before communal commission',seed,site,ln.id,231,254,492,cm.materials,route.amount);return
 end
 if fresh_pair then
  assert(seed==87867631 and w.meta.year==491 and site==60 and ln.id=='colony.civilization_2.settlement_6')
  assert(q.town=='settlement_6' and q.destination==59 and q.cost==8 and q.materials==.04)
  assert(#ln.people==73 and #d==2 and #adult(w,q)==2)
  assert(d[1].id==ln.id..'.71' and d[1].name=='Таиун' and d[2].id==ln.id..'.72' and d[2].name=='Илет')
  local stamp,echo=E.Save.boundary_stamp(w),w.creator.influence
  for i,death in ipairs({231,254}) do local p=ln.people[i];assert(p.status=='dead' and p.death_year==death and p.id==ln.id..'.'..i)
   local z,err=T.support_project(w,q,yes,{house=ln.id,person=p.id});assert(not z and err=='house_duty_ineligible') end
  local missing=ln.people[69];assert(missing.status=='untraced' and missing.sample_end_year==468 and not missing.death_year)
  local z,err=T.support_project(w,q,yes,{house=ln.id,person=missing.id});assert(not z and err=='house_duty_ineligible')
  assert(E.Save.boundary_stamp(w)==stamp and w.creator.influence==echo)
 end
 assert(#d>0);local x=d[1]
 local function invalid(h,p) local z,r=T.support_project(w,q,yes,{house=h,person=p});assert(not z and r=='house_duty_ineligible',r) end
 invalid(original.id,original.people[1].id);invalid(ln.id,original.people[1].id)
 local dead,young=0,0
 for _,p in ipairs(ln.people) do if p.death_year or p.adult_year>w.meta.year then invalid(ln.id,p.id);if p.death_year then dead=dead+1 else young=young+1 end end end
 local bad=copy(w);local b=one(L.lines(bad),'id',ln.id)
 b.colony.observer.person_id=original.people[1].id;assert(#adult(bad,q)==0)
 -- Prefer someone with an actual grown descendant, whose identity can be checked.
 local k,up=require('scripts.figure_kin_story').links(ln,w.meta.year);local who
 for j,pp in ipairs(ln.people) do local parent=up(j)
  if parent and one(d,'id',pp.id) and one(d,'id',ln.people[parent].id) then x=one(d,'id',ln.people[parent].id);who=pp.id;break end end
 local old=assert(E.Save.boundary_stamp(w));local echo=w.creator.influence
 assert(not T.support_project(w,q,function()return false,'no' end,{house=ln.id,person=x.id}));assert(E.Save.boundary_stamp(w)==old)
 local communal,cr=assert(T.support_project(w,q,yes));assert(not cr.data.measure.house_duty)
 local now,entry=assert(T.support_project(w,q,save,{house=ln.id,person=x.id}));local cost=echo-now.creator.influence
 assert(cost==q.cost and communal.creator.influence==now.creator.influence and entry.data.measure.house_duty.person_name==x.name)
 now=assert(W.load(1));local m=assert(T.house_duties(now,site)[1]);assert(m.person==x.id and m.house==ln.id and not m.inherited and m.status=='active')
 assert(not caption(now,one(L.lines(now),'id',ln.id),x.id,false))
 local recv=x.id
 if who then
  local h=assert(one(m.handoffs,'target',who));local transferred,hr=assert(T.act_on_house_duty(now,h,save));assert(hr.data.measure.from==x.id and hr.data.measure.to==who)
  now=assert(W.load(1));local follow=assert(T.house_duties(now,site)[1]);assert(follow.inherited.from.id==x.id and follow.inherited.to.id==who)
  assert(not T.act_on_house_duty(now,h,yes));recv=who
 else print('no adult successor at appointment',seed,site) end
 local function receipt(z)
  for _,e in ipairs(z.chronicle.entries) do local a=H.evidence(e);if a and a.project==entry.data.id and a.person==recv then assert(a.house==ln.id and a.town==q.town and e.region_id==site);return e,a end end end
 local matched
 for j=1,8 do now=step(now);local e,a=receipt(now);if e then matched=e;break end;if now.meta.year>m.deadline+3 then break end end
 if expected_unpaid then
  assert(not matched and now.meta.year>m.deadline and #T.house_duties(now,site)==0)
  assert(not caption(now,one(L.lines(now),'id',ln.id),recv,false))
  print('PASS expired without personal work',seed,site,entry.year,m.deadline,now.meta.year);return
 end
 assert(matched,'no paid result seed '..seed..' region '..site..' on '..q.family)
 assert(save(now));now=assert(W.load(1));local e,a=receipt(now);assert(e and a and e.id==matched.id)
 local cm=communal_stage(communal,entry.data.id,e.year,a.stage);local mm=e.data.measure
 if fresh_pair then
  assert(e.id==372 and e.year==492 and recv==ln.id..'.71' and a.stage==1 and mm.materials==.04 and cost==8)
  assert(mm.route.from=='settlement_7' and mm.route.to=='settlement_6' and mm.route.from_region==59 and mm.route.to_region==60 and math.abs(mm.route.amount-.2)<1e-8)
 end
 assert(cm.materials==mm.materials and cm.material_before==mm.material_before and cm.material_after==mm.material_after and cm.industry_added==mm.industry_added)
 if mm.route then assert(cm.route.amount==mm.route.amount and cm.route.goods==mm.route.goods and cm.route.from==mm.route.from and cm.route.to==mm.route.to) end
 local local_line=one(L.lines(now),'id',ln.id)
 local paid=assert(caption(now,local_line,recv,true))
 for _,other in ipairs(local_line.people) do if other.id~=recv then assert(not caption(now,local_line,other.id,false));break end end
 assert((family=='partnership' and math.abs(e.data.measure.materials-.04)<1e-8) or (family=='workshop_retool' and math.abs(e.data.measure.materials-.2)<1e-8))
 print('PASS local duty',seed,site,ln.id,surname,q.family,entry.year,e.year,e.id,x.name,a.name,a.person,'echo',cost,paid,'dead/young rejected',dead,young,'handoff',who or '-');io.flush()
end
run(3874973,81,'workshop_program','workshop_retool',134)
run(87867631,111,'workshop_program','workshop_retool',162)
run(87867631,60,nil,'partnership',222,true)
run(87867631,60,nil,'partnership',491,nil,true) -- preceding saved-rule model: two historical deaths; independent communal delivery
run(87867631,60,nil,'partnership',491,false,false,true) -- fresh census: verify the two living candidates and the real price/payment
run(15050,12,nil,'partnership',452)
