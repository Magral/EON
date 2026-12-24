local W,E,T,H,K,POS=require'scripts.world_slots',require'scripts.eon',require'scripts.civilization_turn',require'scripts.house_duties',require'scripts.figure_kin_story',require'scripts.figure_evidence_archive'
local P=require'scripts.house_interest_profile'
local function copy(t)if type(t)~='table'then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local files={};sys={get_save_file=function(a,b)return b end,load=function(k)return copy(files[k])end,save=function(k,v)files[k]=copy(v);return true end}
local function yes()return true end
local function step(w)local s=assert(T.start(w));while s.phase=='seeking'do w,s=T.advance_detached(w,yes);assert(w,s) end;if s.choice_kind=='creator'then assert(E.Creator.choose(w,s.choice_id,'observe'));E.Chronicle.collect(w)elseif s.choice_kind=='community' then w=assert(T.resolve_community(w,s.choice_id,'delegate',yes))end;return w end
local function at(w,year)while w.meta.year<year do w=step(w) end;return w end
local function find(rs,k,v)for _,e in ipairs(rs or {})do if e[k]==v then return e end end end
local function line(w,h)return assert(find(w.civilization.figures.lines,'id',h)) end
local function root(seed)local w=assert(W.new_standard(seed,true,true));w.civilization.figure_birth_sampling_version=1;w.civilization.figure_capacity_sampling_version=1;return w end

local base=at(root(235245964),497)
assert(base.meta.year==497)
local q=assert(find(T.strategic_offers(base,71),"family","partnership"));assert(q.available and q.destination==87)
local key="lineage.civilization_1";local d=assert(find(T.house_duty_candidates(base,q),"id",key..".296"));assert(d.name=="Тарир")
local named,order=assert(T.support_project(base,q,yes,{house=d.house_id,person=d.id}))
local public=assert(T.support_project(base,q,yes));local job=order.data.id
print("INITIAL",base.meta.year,q.cost,q.materials,q.years,d.id,d.name,d.birth_year)
local mark
for _,zz in ipairs{{named,"named"},{public,"public"}} do
 local w=zz[1];local state="active";for i=1,28 do
  local h=line(w,key);local p=assert(find(h.people,"id",d.id));local status=find(T.house_duties(w,71),"id",job)
  local stages={};local closing
  for _,e in ipairs(T.strategic_journal(w)) do if e.data.id==job then if e.kind=="strategic_work" then stages[#stages+1]={year=e.year,person=e.data.measure.house_work and e.data.measure.house_work.person or "-",m=e.data.measure.materials,amount=e.data.measure.route.amount} elseif e.kind=="strategic_failed" or e.kind=="strategic_finished" then closing=e end end end
  if p.status=="untraced" and zz[2]=="named" then
   assert(not p.death_year and p.end_reason=="sample_capacity")
   if status then assert(status.status=="missing_actor" and #status.handoffs==0)
    if not mark then mark=true;local withdrawn,wr=assert(T.act_on_house_duty(w,status.withdraw,yes));assert(wr.kind=="strategic_duty_withdrawn" and withdrawn.creator.influence==w.creator.influence)
     print("ACTUAL-MISSING",w.meta.year,p.name,p.sample_last_confirmed,p.sample_end_year,status.completed,status.deadline,wr.data.measure.paid) end
   end
  end
  if closing then assert(closing.data.measure.reason=="deadline" and #stages==0 and closing.data.measure.materials==0 and p.sample_end_year==498 and not p.death_year);print("FINISH",zz[2],w.meta.year,p.status,p.death_year,p.sample_end_year,closing.kind,closing.data.measure.reason,#stages,closing.data.measure.materials)
    for _,v in ipairs(stages) do print("DELIVERY",zz[2],v.year,v.person,v.amount,v.m) if zz[2]=="named" then assert(v.person==p.id and (not p.sample_end_year or v.year<=p.sample_end_year))else assert(v.person=="-") end end
    break end
  w=step(w)
 end
end
assert(mark,"actual candidate never lost observation");print("MISSING-OBSERVED",tostring(mark))
