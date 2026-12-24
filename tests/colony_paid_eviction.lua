local E=require'scripts.eon';local T=require'scripts.civilization_turn';local W=require'scripts.world_slots';local P=require'scripts.strategic_projects';local H=require'scripts.house_duties'
local function yes()return true end
local function step(w) local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w) elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes)) end return w end
local function one(t,k,id) for _,v in ipairs(t or {})do if v[k]==id then return v end end end
local function offer(w,reg,family)
for _,v in ipairs(T.strategic_offers(w,reg))do if v.available and v.family==family then return v end end end
local function tag(...) print(...);io.flush() end
local function region(w,r) return E.Civilization.region(w,r) end
local function cost(q) return q.cost,q.materials end
local L=require'scripts.colony_house_reader';local A=require'scripts.figure_evidence_archive'
local function copy(t)if type(t)~='table' then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function equal(a,b)if type(a)~=type(b) then return false elseif type(a)~='table' then return a==b end
 for k,v in pairs(a)do if not equal(v,b[k]) then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local function sgroup(w,id) local v=w.civilization.figures.colonies;return assert(one(v.lines,'id',id)) end
local function member(w,id,who)local l=sgroup(w,id);for i,p in ipairs(l.people) do if p.id==who then return p,i,l end end end
local function card(w,id,who)
 local p,i,l=member(w,id,who);local list=w.civilization.figures.lines;local oi
 for j,st in ipairs(list)do if st.society_id==l.society_id then oi=j;break end end
 local host={world=w,world_index=1,figure_line=oi,figure_person=1,view='history',nodes={},buttons={}}
 assert(L.action(host,'colony_open'));for _,row in ipairs(L.lines(w))do if row==l then break end;if row.society_id==l.society_id then assert(L.action(host,'colony_next')) end end
 for j=2,i do assert(L.action(host,'colony_next_person')) end
 local row,work,access;assert(L.draw(host,{width=960,height=540,margin=12},function(_,_,_,v)
  if v:find('ед. матер.',1,true) then assert(not row);row=v
  elseif v:find('Поручения рода по записям',1,true) then assert(not work);work=v
  elseif v:find('У поселения ·',1,true) or v:find('Поселение может ',1,true) then assert(not access);access=v end
 end,function()end,{},nil));return row,work,access
end
local buf={};sys={save=function(k,v) buf[k]=copy(v);return true end,load=function(k)return copy(buf[k])end}
local Profile=require "scripts.house_interest_profile"
local function profile(w,house,who,job,expected,retained)
 local _,_,line=member(w,house,who);local bef=E.Save.boundary_stamp(w)
 local v=assert(Profile.read(w,line));local j=assert(v.projects[job]);assert(v.pact+v.craft==1 and v[expected]==1)
 local found=0;for _,stage in pairs(j.stages) do found=found+1;if retained then assert(stage.archived) end end
 assert(found==(expected=="pact" and not retained and 2 or 1))
 if not retained then
  local bad=copy(w);local _,_,bl=member(bad,house,who)
  local source=assert(one(bad.chronicle.entries,"id",j.stages[1].id));bad.chronicle.entries[#bad.chronicle.entries+1]=copy(source)
  assert(not Profile.read(bad,bl).projects[job],"duplicate paid receipt cannot become credit")
  local dup=bad.chronicle.entries[#bad.chronicle.entries];dup.id=bad.chronicle.sequence+1
  dup.year=dup.year+1;dup.ref=job.."/strategic_work/"..dup.year
  dup.data.measure.house_work.house="foreign"
  if dup.data.measure.route then dup.data.measure.route.year=dup.year end
  assert(not Profile.read(bad,bl).projects[job],"same project, conflicting house")
 end
 local acts=Profile.next(w,line)
 local receipt,label,hint=card(w,house,who);assert(receipt and label==Profile.work_text(v) and hint==Profile.access_text(v,acts))
 assert(acts and E.Save.boundary_stamp(w)==bef)
 local ss={};for _,q in ipairs(acts.passages) do ss[#ss+1]=table.concat({q.kind,q.consent or "consent",q.work_reason or "no-work-limit"},":") end
 print("PROFILE",w.meta.seed,w.meta.year,Profile.work_text(v),"recorded stages",found,#acts.projects,#acts.passages,table.concat(ss,"/"))
 return acts
end
local function run(seed,site,begin,kind,target,control)
 local w=assert(W.new_standard(seed,true,true));while w.meta.year<begin do w=step(w) end
 local q;if kind=='workshop_retool' then w=assert(T.support_project(w,assert(offer(w,site,'workshop_program')),yes));repeat w=step(w);q=offer(w,site,kind) until q else q=assert(offer(w,site,kind)) end
 local adults=T.house_duty_candidates(w,q);local a=assert(one(adults,'id',target))
 local now,entry=assert(T.support_project(w,q,yes,{person=a.id,house=a.house_id}));local job=entry.data.id
 local last,txt,first;for j=1,12 do now=step(now);local done=false
 for _,e in ipairs(now.chronicle.entries)do local v=H.evidence(e)
  if v and v.project==job and v.person==a.id then first=first or e;last=e end
  if e.data and e.data.id==job and e.kind=='strategic_finished' then done=true end end
 if done and last then break end end;assert(last and first)
 txt=assert(card(now,a.house_id,a.id));local holder,i,line=member(now,a.house_id,a.id)
 assert(not holder.last_paid_role,'must not duplicate a live record')
 local k=kind=="partnership" and "pact" or "craft"
 local account=profile(now,a.house_id,a.id,job,k,false)
 if k=="pact" then
  local title=assert(Profile.access_text(Profile.read(now,line),account));assert(title:find("нет согласия",1,true) and title:find("пока хватает материалов",1,true))
  local bad=false;for _,r in ipairs(account.passages) do
   if r.project==job and r.kind=="materials" then assert(r.consent=="no_consent" and r.work_possible==false and r.work_reason=="buyer_stock");bad=true end
  end;assert(bad)
 end
 local data=copy(last);local mark=now.meta.year
 local base=control and copy(now)
 local appended=A.append;local seen=0
 if A.local_personal then A.append=function(state,next_row)
  if state~=base and #state.chronicle.entries==384 and state.chronicle.entries[1].id==last.id then
   -- Genuine eviction from the standard collector; only the negative forks
   -- below alter the outgoing row. Never insert an archive during a read.
   seen=seen+1
   for _,mode in ipairs{'unpaid','wrong charge','foreign','duplicate','wrong clock'}do
    local broken=copy(state);local head=broken.chronicle.entries[1];local bp=member(broken,a.house_id,a.id)
    local prior=copy(bp.last_paid_role)
    if mode=='unpaid' then head.data.measure.materials=0
    elseif mode=='wrong charge' then head.data.measure.materials=kind=='partnership' and .03 or .22
    elseif mode=='foreign' then head.data.measure.house_work.house='unregistered family'
    elseif mode=='duplicate' then broken.chronicle.entries[2].ref=head.ref
    else broken.chronicle.sequence=broken.chronicle.sequence+1 end
    appended(broken,next_row);assert(equal(prior,bp.last_paid_role),'accepted damaged evictee '..mode)
   end
  end
  return appended(state,next_row)
 end end
 for j=1,360 do
  if now.chronicle.entries[1].id>last.id then break end
  if now.planetary.outcome and not now.planetary.observing then E.Planetary.observe(now);if base then E.Planetary.observe(base) end end
  now=step(now);if base then base=step(base);local old=member(base,a.house_id,a.id);old.last_paid_role=nil
   holder=member(now,a.house_id,a.id);local saved=holder.last_paid_role;holder.last_paid_role=nil
   assert(equal(base,now),'world changed apart from annotated paid work on year '..now.meta.year);holder.last_paid_role=saved end
 end
 local start=now.chronicle.entries[1].id
 assert(start>last.id and #now.chronicle.entries==384 and not one(now.chronicle.entries,'id',last.id),'not a real natural eviction, first '..start)
 A.append=appended
 holder,i,line=member(now,a.house_id,a.id)
 if A.local_personal then assert(seen>0) end
 if not A.local_personal then assert(not card(now,a.house_id,a.id));tag('BASELINE LOST',seed,mark,last.id,now.meta.year,start,holder.name);return end
 local archived=assert(A.local_personal(now,line,holder,i));assert(archived.compact_evidence and archived.ref==last.ref and archived.id==last.id and archived.data.measure.materials==last.data.measure.materials)
 assert(H.evidence(archived).person==a.id and not holder.last_paid_role.receipt.x and card(now,a.house_id,a.id)==txt)
 assert(E.Save.save(now,'archive'));local z=assert(E.Save.load('archive'));assert(card(z,a.house_id,a.id)==txt)
 local p,at,l=member(z,a.house_id,a.id);local restored=p.last_paid_role;p.last_paid_role=nil
 assert(not Profile.read(z,l).projects[job])
 assert(not card(z,a.house_id,a.id) and not p.last_paid_role,'no retrospective backfill')
 p.last_paid_role=restored;local rec=restored.receipt
 local function bad(k,value) local was=rec[k];rec[k]=value;assert(not A.local_personal(z,l,p,at) and not card(z,a.house_id,a.id),k);rec[k]=was end
 bad('who',l.people[at==1 and 2 or 1].id);bad('h','foreign');bad('t','unrelated');bad('s',0);bad('b',0);bad('b',kind=='partnership' and .03 or .22);bad('y',p.adult_year-1);bad('ref','unpaid');if kind=='workshop_retool' then bad('hi',rec.lo) else local amt=rec.route.amount;rec.route.amount=0;assert(not A.local_personal(z,l,p,at));rec.route.amount=amt end
 local other=l.people[at==1 and 2 or 1];assert(other)
 local other_saved=other.last_paid_role;other.last_paid_role=p.last_paid_role
 assert(not A.local_personal(z,l,other,at==1 and 2 or 1));other.last_paid_role=other_saved
 local raw=now.chronicle.entries;assert(not one(raw,'id',data.id) and not one(raw,'ref',data.ref))
 local future=profile(z,a.house_id,a.id,job,k,true)
 for _,r in ipairs(future.passages) do assert(r.project~=job) end
 local hash=E.Save.boundary_stamp(z);assert(A.local_personal(z,l,p,at) and card(z,a.house_id,a.id)==txt and hash==E.Save.boundary_stamp(z))
 tag('ARCHIVE OK',seed,line.name,p.name,kind,mark,last.year,last.id,now.meta.year,start,data.data.measure.materials,txt,control and 'same world' or '')
end
run(3874973,81,134,'workshop_retool','colony.civilization_1.settlement_2.2',true)
run(35230650,62,285,'partnership','colony.civilization_1.settlement_2.48',true)
