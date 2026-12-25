-- Real stop-to-stop fork. The society may sign without a named worker: the
-- work, not the ancestry, opens the option. Neither branch promises a cargo.
local E=require "scripts.eon";local T=require "scripts.civilization_turn"
local W=require "scripts.world_slots";local P=require "scripts.house_interest_profile"
local function yes()return true end
local function step(w)
 local r=assert(T.start(w));while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
 elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes)) end
 return w
end
local function at(w,y) while w.meta.year<y do w=step(w) end;return w end
local function by(t,k,v)for _,e in ipairs(t)do if e[k]==v then return e end end end
local function line(w)
 return assert(by(w.civilization.figures.lines,"id","lineage.civilization_3"))
end
local function field_profile(w,job)
 local l=line(w);local before=assert(E.Save.boundary_stamp(w))
 local paid=assert(P.read(w,l));local access=assert(P.next(w,l));local count,possible=0,0
 for _,q in ipairs(access.passages) do
  if q.project==job and q.flow=="passage_sign" then count=count+1
   if q.work_possible and not q.consent then possible=possible+1 end
  end
 end
 assert(before==E.Save.boundary_stamp(w));return paid.projects[job],count,possible,access
end
local w=at(assert(W.new_standard(15050,true,true)),452)
local f=assert(by(T.strategic_offers(w,11),"family","partnership"));assert(f.destination==12 and f.available)
local n=assert(by(T.house_duty_candidates(w,f),"id","lineage.civilization_3.3"))
local named,record=T.support_project(w,f,yes,{house=n.house_id,person=n.id});assert(named,record)
local job=record.data.id;local community,cr=T.support_project(w,f,yes);assert(community and cr.data.id==job)
local d=assert(by(T.house_duties(named,11),"id",job));local h=assert(by(d.handoffs,"target","lineage.civilization_3.6"))
local hand=assert(T.act_on_house_duty(named,h,yes));local expected=named.creator.influence
local one,a,b=field_profile(named,job);assert(not one and a==0 and b==0)
-- All branches use the same zero-input responses at real stops.
for _,case in ipairs{{named,"no_handoff"},{hand,"handoff"},{community,"community"}} do
 local z=at(case[1],459);local x,c,can,access=field_profile(z,job)
 assert(z.meta.year==459 and math.abs(z.creator.influence-99.35)<1e-8)
 if case[2]=="no_handoff" then
  assert(x and x.stages[1] and not x.stages[2] and c==0 and can==0)
  local reason
  for _,e in ipairs(T.strategic_journal(z)) do if e.data.id==job and e.kind=="strategic_failed" then reason=e.data.measure.reason end end
  assert(reason=="deadline")
 else
  assert(c==5 and can==3)
  if case[2]=="handoff" then assert(x and x.stages[1].who==h.target and x.stages[2].who==h.target)
  else assert(not x) end
  -- Elect a real contract and let it expire; an unaccepted proposal is
  -- *not* shown as an expired signed contract in either negative path.
  local raw=assert(by(T.passage_offers(z,11),"kind","materials"))
  assert(raw.project==job and not raw.consent and not raw.work_possible and not access.expired[job])
  local signed=assert(T.sign_passage(z,raw,yes));local _,nopts,_,after=field_profile(signed,job)
  assert(nopts==0 and #after.passages==1 and after.passages[1].work_reason==raw.work_reason)
  local ended=at(signed,464);local _,_,_,later=field_profile(ended,job);assert(later.expired[job])
  assert(not field_profile(w,job))
 end
 print("PATH",case[2],z.meta.year,z.creator.influence,x and 1 or 0,c,can)
end
print("PASS: named stage ≠ public agreement, exact prices/expiry and no turn on read")

-- The *settlement* chooses between investments. Do not bill either course to
-- the house or appoint a teacher from a portrait. Here the choice produces
-- different commands on future turns, not a random reputation bonus.
local function settlement_line(w,r)
 for _,group in ipairs{w.civilization.figures.lines,w.civilization.figures.colonies.lines} do
  for _,l in ipairs(group) do if (l.founding or l.colony).region_id==r then return l end end
 end;error("no certified house at region "..r)
end
local function choose(w,r,f)
 local l=settlement_line(w,r);local v=assert(P.next(w,l));local q=assert(by(v.projects,"family",f),f.." missing at year "..w.meta.year)
 local raw=assert(by(T.strategic_offers(w,r),"key",q.key));assert(q.cost==raw.cost and q.materials==raw.materials and q.stamp==raw.stamp)
 return assert(T.support_project(w,raw,yes))
end
local base=at(assert(W.new_standard(9021049,true,true)),265)
for _,program in ipairs{"outreach_program","workshop_program","observe"} do
 local z=program=="observe" and base or choose(base,71,program)
 z=at(z,267);local l=settlement_line(z,71);local jobs=P.next(z,l).projects
 if program=="outreach_program" then
  assert(by(jobs,"family","outreach_lesson") and not by(jobs,"family","workshop_retool"))
  z=choose(z,71,"outreach_lesson")
 elseif program=="workshop_program" then
  assert(by(jobs,"family","workshop_retool") and not by(jobs,"family","outreach_lesson"))
 end
 z=at(z,326);l=settlement_line(z,87);local q=by(P.next(z,l).projects,"family","joint_research")
 if program=="outreach_program" then
  assert(q and q.field=="engineering" and q.materials==.08 and q.cost==0);z=at(choose(z,87,"joint_research"),327)
  local paid
  for _,e in ipairs(T.strategic_journal(z)) do if e.year==327 and e.kind=="strategic_work" and e.data.family=="joint_research" then paid=e end end
  assert(paid and not paid.data.measure.house_work)
 else assert(not q) end
 print("COURSE",program,267,326,q and q.field or "no joint project")
end

-- Different world, same rules: both settlements agree, but a supplier has no
-- spare stock. A signed contract is still not an executed delivery.
local trial=at(assert(W.new_standard(235245964,true,true)),319)
local o
for _,q in ipairs(T.strategic_offers(trial,71)) do if q.available and q.family=="partnership" and q.destination==87 then o=q end end
assert(o,"exchange not ready "..trial.meta.year)
-- Same available offer, payer and goods. Do not select a convenient future survivor:
-- the first named adult can do one stage; his adult child can take the explicit handoff.
assert(trial.meta.year==320 and o.cost==8 and o.materials==.04)
local actor=assert(T.house_duty_candidates(trial,o)[1])
assert(actor.id=="lineage.civilization_1.130" and actor.name=="Тарир")
local staged,entry=T.support_project(trial,o,yes,{house=actor.house_id,person=actor.id});assert(staged,entry)
local job=entry.data.id;local original=settlement_line(staged,71)
local child=assert(by(original.people,"id","lineage.civilization_1.156"))
assert(child.name=="Каис" and child.parent_id==actor.id and child.adult_year==318 and child.status=="resident")
local duty=assert(by(T.house_duties(staged,71),"id",job));local give=assert(by(duty.handoffs,"target",child.id))
local handed,transfer=T.act_on_house_duty(staged,give,yes);assert(handed and transfer.year==320)
assert(transfer.data.measure.from==actor.id and transfer.data.measure.to==child.id and handed.creator.influence==staged.creator.influence)
local without=at(staged,323);local no_line=settlement_line(without,71);local died=assert(by(no_line.people,"id",actor.id))
local one=assert(P.read(without,no_line).projects[job])
assert(died.status=="dead" and died.death_year==321 and one.stages[1].id==280 and one.stages[1].who==actor.id and not one.stages[2])
assert(not by(P.next(without,no_line).passages,"kind","materials"))
local endw=at(handed,323);local local_line=settlement_line(endw,71)
local facts=P.read(endw,local_line);local trade=assert(facts.projects[job])
assert(trade.stages[1].id==280 and trade.stages[1].year==321 and trade.stages[1].who==child.id
    and trade.stages[2].id==281 and trade.stages[2].year==323 and trade.stages[2].who==child.id)
local req=assert(by(P.next(endw,local_line).passages,"kind","materials"))
assert(not req.consent and req.work_reason=="supplier_stock" and not req.work_possible)
local text=P.access_text(facts,P.next(endw,local_line));assert(text:find("можно подписать договор",1,true) and text:find("у поставщика нет излишка",1,true))
print("SUPPLY",endw.meta.seed,trade.stages[1].id,trade.stages[2].id,text)
