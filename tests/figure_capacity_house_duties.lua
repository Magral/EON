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
local fresh=at(root(235245964),320);local o=assert(find(T.strategic_offers(fresh,71),'family','partnership'));assert(o.cost==8 and o.materials==.04 and o.destination==87)
local staged,entry,witness,child
for _,a in ipairs(T.house_duty_candidates(fresh,o)) do local w0,e0=assert(T.support_project(fresh,o,yes,{house=a.house_id,person=a.id}));local job=assert(find(T.house_duties(w0,71),'id',e0.data.id))
 if job.handoffs and job.handoffs[1] then staged,entry,witness,child=w0,e0,a,job.handoffs[1];break end end
assert(staged and witness and child)
local hand,tr=assert(T.act_on_house_duty(staged,child,yes));assert(tr.year==320 and tr.data.measure.to==child.target and tr.data.measure.from==witness.id)
local z=at(hand,323);local l=line(z,witness.house_id);local p=assert(find(l.people,'id',child.target));local paid=P.read(z,l).projects[entry.data.id]
assert(paid and paid.stages[1] and paid.stages[1].who==p.id and paid.stages[2] and paid.stages[2].who==p.id)
assert(p.sample_last_deed==paid.stages[2].year and p.sample_last_deed==323)
local stamp=assert(E.Save.boundary_stamp(z));assert(W.save(1,z));z=assert(W.load(1));assert(stamp==E.Save.boundary_stamp(z) and find(line(z,witness.house_id).people,'id',p.id).sample_last_deed==323)
print('PAID-LIVE',235245964,320,witness.id,child.target,paid.stages[1].id,paid.stages[1].year,paid.stages[2].id,paid.stages[2].year)
-- Controlled terminal-record visibility copy of this real paid person (no claim of a naturally lost worker).
local function view(end_at)
 local zz=copy(z);local ll=line(zz,witness.house_id);local pp=assert(find(ll.people,'id',p.id));assert(pp.status=='resident');pp.status='untraced';pp.end_reason='sample_capacity';pp.sample_end_year=end_at;pp.sample_last_confirmed=end_at-1
 local rows=P.read(zz,ll).projects[entry.data.id];local k=K.links(ll,zz.meta.year);local i=tonumber(pp.id:match('%.(%d+)$'));assert(k(i)==pp);return rows
end
local same=view(323);assert(same and same.stages[1] and same.stages[2], 'lost historical paid stage');local pre=view(322);print('UNTRACKED-PAY',pre and pre.stages[1] and pre.stages[1].year,pre and pre.stages[2] and pre.stages[2].year)
assert(not(pre and pre.stages[2]),'after-boundary payment incorrectly credited to individual')

assert(pre and pre.stages[1] and pre.stages[1].who==p.id and pre.stages[1].year==321)
-- Separate negative control: a real appointment left the sampling window while unpaid.
local zz=copy(staged);local ll=line(zz,witness.house_id);local pp=assert(find(ll.people,"id",witness.id))
pp.status="untraced";pp.end_reason="sample_capacity";pp.sample_last_confirmed=pp.last_birth or pp.first_seen;pp.sample_end_year=320
for i=#ll.archive.active,1,-1 do if ll.people[ll.archive.active[i]]==pp then table.remove(ll.archive.active,i)end end
assert(not pp.death_year)
local item=assert(find(T.house_duties(zz,71),"id",entry.data.id));assert(item.status=="missing_actor" and #item.handoffs==0)
local oldecho=zz.creator.influence
local withdrawn,wr=assert(T.act_on_house_duty(zz,item.withdraw,yes));assert(wr.kind=="strategic_duty_withdrawn" and wr.data.measure.paid==0 and withdrawn.creator.influence==oldecho)
local waited=at(zz,327);local paid=P.read(waited,line(waited,witness.house_id)).projects[entry.data.id]
assert(not paid and not find(T.house_duties(waited,71),"id",entry.data.id));local reason=false
for _,e in ipairs(T.strategic_journal(waited))do if e.data.id==entry.data.id then assert(e.kind~="strategic_work");if e.kind=="strategic_failed" and e.data.measure.reason=="deadline" then reason=true end end end
assert(reason,"normal deadline did not close the unattended project")
print("REGISTRY DUTY: missing_actor is not a death/new representative; manual withdrawal or normal deadline; zero work/materials. Previously documented stage 321 kept in two-stage case.")
