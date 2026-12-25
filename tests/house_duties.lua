local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local H=require "scripts.house_duties"
local V=require "scripts.figure_activities_view"
local R=require "scripts.chronicle_project_result"
local function dup(x)
    if type(x)~="table" then return x end
    local o={};for k,v in pairs(x) do o[k]=dup(v) end;return o
end
if not sys or not sys.get_save_file then
    local f={};sys={get_save_file=function(_,n)return n end,save=function(k,w)f[k]=dup(w);return true end,
        load=function(k)return dup(f[k] or {})end}
end
local function save(w) return Slots.save(1,w) end
local function yes() return true end
local function no() return false,"controlled_save_failure" end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function find(list,k,v)
    for _,q in ipairs(list) do if q[k]==v then return q end end
end
local function observe(w)
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
end
local function season(w)
    local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state();observe(w)
end
local function resolve(w,r)
    if r.phase=="choice" then
        if r.choice_kind=="creator" then observe(w)
        elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes)) end
    end
    return w
end
local function next_boundary(w,resolve_now)
    local r=assert(T.start(w))
    while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
    if resolve_now then w=resolve(w,r) end
    return w,r
end
local function until_year(w,y)
    for i=1,28 do
        if w.meta.year>=y then return w end
        w=next_boundary(w,true)
    end
    error("normal time did not advance to "..y)
end
local function get(w,r,f)
    return assert(find(T.strategic_offers(w,r),"family",f))
end
local function town(w,id)
    return assert(find(w.civilization.settlements,"id",id))
end
local function works(w,id)
    local out={}
    for _,e in ipairs(w.chronicle.entries) do
        local a=H.evidence(e)
        if a and a.project==id then out[#out+1]={a=a,e=e} end
    end
    return out
end
local function project_entry(w,id,kind)
    for _,e in ipairs(w.chronicle.entries) do
        if e.kind==kind and e.data and e.data.id==id then return e end
    end
end
local function line(w,house)
    return assert(find(w.civilization.figures.lines,"id",house))
end
local function intent(a)
    return {house=a.house_id,person=a.id}
end

local craft=assert(Slots.new_standard(1466206,true,true))
while #craft.civilization.settlements==0 and craft.meta.year<118 do season(craft) end
for _=1,5 do craft=next_boundary(craft,true) end
local Panel=require "scripts.strategic_project_panel"
local Reader=require "scripts.figures_reader"
local Nav=require "scripts.ui_navigation"
local function route(w,family,duty)
    local v=assert(Reader.select(w,1,1))
    local host={world=w,world_index=1,view="history",turn_clock=true,figure_line=1}
    host.history_filter,host.history_offset="all",4
    local page=E.Chronicle.page(w,4,"all",4)
    local first=assert(page[1]).id
    local before=stamp(w)
    local target=assert(Panel.house_target(host,v.line))
    assert(target.region==75 and target.duty==duty and (target.quote and target.quote.family)==family)
    local old=v.line.founding
    v.line.founding={version=1,region_id=75,settlement_id="different",society_id=v.line.society_id}
    assert(not Panel.house_target(host,v.line,true))
    v.line.founding=old
    local reads=0
    local function enter(s,r)
        assert(r==75 and s.view=="history")
        s.figure_line,s.view,s.layer,s.selected_region=nil,"map","biome",r
        reads=reads+1
    end
    assert(not Panel.open_house(host,v,enter),"stale/mismatched drawn target must not open")
    assert(Panel.house_target(host,v.line,true))
    host.creator_modal=true
    assert(not Panel.open_house(host,v,enter),"mandatory choice must block")
    host.creator_modal=nil
    assert(Panel.open_house(host,v,enter) and reads==1)
    local p=host.projects_sheet
    assert(p.house_return.line==v.line.id and p.house_return.person==v.person.id and p.house_return.slot==1)
    assert((p.quote and p.quote.family)==family and p.duty_id==duty and (p.duty_mode=="detail")==not not duty)
    assert(Panel.action(host,"projects_close",function() error("opening or closing must not save") end,nil,function(h,origin)
        assert(h==host and origin==p.house_return);reads=reads+1
        Nav.resume_history(h)
        h.figure_line,h.figure_person=origin.line_index,origin.person_index
    end))
    assert(host.view=="history" and host.history_offset==4 and host.history_filter=="all")
    assert(E.Chronicle.page(w,host.history_offset,host.history_filter,4)[1].id==first)
    assert(Reader.select(w,host.figure_line,host.figure_person).person.id==v.person.id)
    assert(reads==2 and not host.projects_sheet and stamp(w)==before)
end
route(craft,"workshop_program")
local course=get(craft,75,"workshop_program")
assert(#T.house_duty_candidates(craft,course)==0)
craft=until_year(assert(T.support_project(craft,course,yes)),120)
local q=get(craft,75,"workshop_retool")
route(craft,"workshop_retool")
local base=stamp(craft)
local candidates=T.house_duty_candidates(craft,q)
local adult=assert(find(candidates,"id","lineage.civilization_1.4"))
local child=assert(find(candidates,"id","lineage.civilization_1.8"))
assert(adult.first_seen<=craft.meta.year and child.birth_year<=craft.meta.year)
assert(stamp(craft)==base and #T.house_duties(craft)==0)
assert(select(2,T.support_project(craft,q,yes,{house=adult.house_id,person="unfounded_member"}))=="house_duty_ineligible")
assert(select(2,T.support_project(craft,q,no,intent(adult)))=="strategic_save_failed" and stamp(craft)==base)
local civic,civic_r=assert(T.support_project(craft,q,yes))
local current,receipt=T.support_project(craft,q,save,intent(adult))
assert(current and receipt.kind=="strategic_supported" and receipt.data.measure.house_duty.person_name==adult.name)
assert(not civic_r.data.measure.house_duty and #T.house_duties(civic)==0)
current=assert(Slots.load(1)); assert(#works(current,receipt.data.id)==0)
local d=assert(T.house_duties(current,75)[1]);assert(d.id==receipt.data.id and d.person==adult.id and d.completed==0)
assert(d.terms and d.terms.family=="workshop_retool" and d.terms.region==75
    and d.terms.cost==0 and d.terms.materials==.2 and d.terms.paid==0)
assert(not d.inherited,"assigning a family worker is not an inherited role")

route(current,nil,d.id)
local deliver=assert(find(d.handoffs,"target",child.id))
local urgent=dup(current)
urgent.creator.pending={id="controlled_pending",year=urgent.meta.year}
assert(#T.house_duties(urgent,75)==0 and select(2,T.act_on_house_duty(urgent,deliver,yes))=="stale_house_duty_quote")
assert(T.start(urgent).choice_kind=="creator","mandatory choice lost precedence")
local adopted=stamp(current)
assert(select(2,T.act_on_house_duty(current,deliver,no))=="house_duty_save_failed" and stamp(current)==adopted)
local handed,hrec=T.act_on_house_duty(current,deliver,save)
assert(handed and hrec.kind=="strategic_duty_handoff" and hrec.data.measure.from==adult.id and hrec.data.measure.to==child.id)
assert(select(2,T.act_on_house_duty(handed,deliver,yes))=="stale_house_duty_quote")
assert(stamp(current)==adopted)
local reloaded=assert(Slots.load(1));d=assert(T.house_duties(reloaded,75)[1]);assert(d.person==child.id and d.deadline==122)
do
    local from=assert(d.inherited)
    assert(from.from.id==adult.id and from.from.name==adult.name and from.to.id==child.id
        and from.year==reloaded.meta.year and d.completed==0 and d.terms.paid==0)
    local broken=dup(reloaded)
    local broken_journal=broken.chronicle.strategic_projects.journal
    local last_write=assert(find(broken_journal,"ref",hrec.ref))
    last_write.data.town="other_settlement"
    local safe=assert(T.house_duties(broken,75)[1])
    assert(safe.person==child.id and not safe.inherited and safe.withdraw,
        "contradictory provenance must not block or relabel the actual current duty")
    print("HOUSE ACTIVE INHERITANCE WORKSHOP",reloaded.meta.seed,from.year,from.from.name,from.to.name,d.completed)
end
assert(#V.read(reloaded,line(reloaded,adult.house_id)).personal==0,"appointment/handoff became a fake personal result")
local closed,close=T.act_on_house_duty(reloaded,d.withdraw,yes)
assert(closed and close.kind=="strategic_duty_withdrawn" and close.data.measure.paid==0 and #T.house_duties(closed)==0)
assert(town(closed,q.town).materials==town(reloaded,q.town).materials and town(closed,q.town).science.institute>0)
local lost=dup(reloaded)
local known=line(lost,adult.house_id)
local fish=assert(find(known.people,"id",child.id));fish.status,fish.death_year="dead",lost.meta.year
require("scripts.figure_archive").finalize(fish,"death")
for j,i in ipairs(known.archive.active) do if known.people[i]==fish then table.remove(known.archive.active,j);break end end
assert(stamp(lost))
local actual=assert(T.strategic_active(lost)[1]);local whole=require("scripts.strategic_projects").house_duties(lost,75)
print("CONTROLLED VACANCY",#whole,whole[1] and whole[1].status,whole[1] and #whole[1].handoffs,actual.family,actual.house_duty.person,fish.id,fish.status,#known.archive.active,H.worker(lost,actual))
local vacancy=assert(require("scripts.strategic_projects").house_duties(lost,75)[1]);assert(vacancy.status=="missing_actor" and #vacancy.handoffs==0)
local absent=until_year(lost,123)
assert(not project_entry(absent,d.id,"strategic_finished") and #works(absent,d.id)==0)
local done=until_year(reloaded,121)
local physical=until_year(civic,121)
local paid=works(done,d.id)
assert(#paid==1 and paid[1].a.person==child.id and paid[1].a.name==child.name and paid[1].a.remaining==0)
local finale=assert(project_entry(done,d.id,"strategic_finished"))
assert(R.read(finale,done.chronicle.entries).body:find(child.name,1,true))
assert(T.status(done).event_id==finale.id and T.status(done).event_id~=paid[1].e.id)
local ProjectPanel=require "scripts.strategic_project_panel"
local function chapter_host(w,e)
    return {world=w,world_index=1,view="history",turn_clock=true,history_event=e.id,
        history_paid_origin={world=w,slot=1,id=e.id}}
end
local workshop_host=chapter_host(done,finale)
local workshop_result=R.read(finale,done.chronicle.entries)
assert(workshop_result.paid_entry.id==paid[1].e.id and not ProjectPanel.paid_target(workshop_host,workshop_result.paid_entry))
do
    local Personal=require "scripts.figure_personal_duties"
    local who,row=Personal.chapter(workshop_host,workshop_result)
    local proof=assert(Personal.document(done,who,row))
    assert(proof.fact=="Расход на этап: 0,2 ед. материалов" and proof.industry>0)
end

assert(done.rng_states.biosphere==physical.rng_states.biosphere and town(done,q.town).materials==town(physical,q.town).materials)
assert(#works(physical,d.id)==0)
local personal=V.read(done,line(done,adult.house_id)).personal
assert(#personal==1 and personal[1].holder_id==child.id and personal[1].receipt_ref==paid[1].e.ref)
print("HOUSE WORKSHOP",done.meta.seed,done.meta.year,adult.id,child.id,paid[1].e.id,finale.id,"reload, real debit, no double stop")

-- Natural exchange path. The named requester and mature child are part of the
-- original world for appointments only if the latter can be verified; here
-- the known region-59 founding line lacks a natural living adult pair, so an
-- explicitly controlled extra descendant is used for the inheritance branch.
local market=assert(Slots.new_standard(87867631,true,true))
while market.meta.year<488 do season(market) end
local e=get(market,59,"partnership");assert(e.destination==60)
local ms=stamp(market)
local ec=T.house_duty_candidates(market,e)
local parent
for _,x in ipairs(ec) do if x.first_seen<=market.meta.year-14 then parent=x;break end end
assert(parent and stamp(market)==ms)
local experimental=dup(market)
local l=line(experimental,parent.house_id)
assert(l.archive and l.archive.next_ordinal==#l.people+1)
local ordinal=l.archive.next_ordinal
local observed=parent.first_seen+math.max(l.adult_age,1)
local synthetic={id=l.id.."."..ordinal,lineage_id=l.id,species_id=l.species_id,name="Проверочный взрослый",
    first_seen=observed,birth_year=observed,adult_year=observed+l.adult_age,aging_year=600,children=0,
    parent_id=parent.id,relation="biological",status="resident"}
assert(synthetic.adult_year<=market.meta.year)
l.people[ordinal]=synthetic;l.archive.active[#l.archive.active+1]=ordinal;l.archive.next_ordinal=ordinal+1
local authentic=get(experimental,59,"partnership")
local trade,trec=T.support_project(experimental,authentic,yes,intent(parent))
assert(trade and trec)
local tid=trec.data.id
assert(works(trade,tid)[1]==nil)
local count,stop=0
repeat
    trade,stop=next_boundary(trade,true);count=count+1
until #works(trade,tid)>=1 or count==20
local first=assert(works(trade,tid)[1]);assert(first.a.person==parent.id and first.a.remaining==1)
assert(stop.event_id==first.e.id or stop.choice_kind=="creator" or stop.choice_kind=="community",
    "genuine intermediate exchange phase must be available as a stop")
local pending=assert(find(T.house_duties(trade,59),"id",tid));assert(pending.completed==1)
assert(pending.terms and pending.terms.family=="partnership" and pending.terms.region==59
    and pending.terms.destination==60 and pending.terms.cost==8 and pending.terms.materials==.04 and pending.terms.paid==.04)
local hop_stamp=stamp(trade)
local hop=chapter_host(trade,first.e)
assert(T.status(trade).event_id==first.e.id)
local route=assert(ProjectPanel.paid_target(hop,first.e))
assert(route.duty==tid and route.region==59)
assert(not ProjectPanel.paid_target(hop,done.chronicle.entries[#done.chronicle.entries]))
hop.turn_review=true;assert(not ProjectPanel.paid_target(hop,first.e));hop.turn_review=nil
hop.save_blocked=true;assert(not ProjectPanel.paid_target(hop,first.e));hop.save_blocked=nil
local counterfeit=dup(first.e)
counterfeit.data.measure.house_work.house="incorrect"
assert(not ProjectPanel.paid_target(hop,counterfeit))
assert(ProjectPanel.open_paid(hop,first.e,function(host,region)
    assert(region==59)
    host.history_paid_origin=nil
    host.view,host.layer,host.selected_region="map","biome",region
end))
assert(hop.projects_sheet.duty_mode=="detail" and hop.projects_sheet.duty_id==tid)
local returned=false
assert(ProjectPanel.action(hop,"projects_close",function() error("read-only route tried to save") end,nil,nil,function(host,origin)
    assert(host==hop and origin.id==first.e.id and origin.year==trade.meta.year and origin.slot==1)
    returned=true
end))
assert(returned and not hop.projects_sheet and stamp(trade)==hop_stamp)


local h=assert(find(pending.handoffs,"target",synthetic.id))
local canceled,cancel_note=T.act_on_house_duty(trade,pending.withdraw,yes)
assert(canceled and cancel_note.data.measure.paid==.04 and town(canceled,e.town).materials==town(trade,e.town).materials)
assert(#works(canceled,tid)==1 and #T.house_duties(canceled,59)==0)
assert(not ProjectPanel.paid_target(chapter_host(canceled,first.e),first.e),
    "a withdrawn obligation is not a finished record or a live action")

local continuing=assert(T.act_on_house_duty(trade,h,save))
continuing=assert(Slots.load(1))
local available=false
for _=1,18 do
    continuing=next_boundary(continuing,true)
    if #works(continuing,tid)>=2 then available=true;break end
end
assert(available)
local tw=works(continuing,tid)
assert(tw[1].a.person==parent.id and tw[1].a.remaining==1 and tw[2].a.person==synthetic.id and tw[2].a.remaining==0)
local tr=assert(project_entry(continuing,tid,"strategic_finished"));assert(tr.data.measure.materials==.08)
local retained_roles=V.read(continuing,line(continuing,parent.house_id)).personal
assert(#retained_roles==2)
local rr
local Reader=require "scripts.figures_reader"
for i,l in ipairs(Reader.lines(continuing)) do
    if l.id==parent.house_id then rr=Reader.select(continuing,i,1);break end
end
local house_host={world=continuing,world_index=1}
local completed=assert(Panel and require("scripts.figure_personal_duties").house_summary(house_host,rr))
assert(completed.actor.person.id==tw[2].a.person and completed.row.chapter_id==tw[2].e.id
    and completed.title:find("ЭТАП 2",1,true) and completed.label:find("расход: 0,04 ед.",1,true)
    and completed.label:find("Поставка:",1,true))
assert(retained_roles[2],"the other participant's paid stage remains in the archive")
local Biography=require "scripts.figure_biography"
local earlier,first_receipt=Biography.prior_stage(house_host,completed.actor,completed.row)
assert(earlier and earlier.person.id==parent.id and first_receipt.chapter_id==tw[1].e.id)
assert(not Biography.prior_stage(house_host,earlier,first_receipt))
local wrong=Reader.select(continuing,completed.actor.line_index==1 and 2 or 1,1)
assert(wrong.line.id~=completed.actor.line.id and not Biography.prior_stage(house_host,wrong,completed.row))
local alias={line=completed.actor.line,line_index=completed.actor.line_index,
    person={name=completed.actor.person.name,id=earlier.person.id}}
assert(not Biography.prior_stage(house_host,alias,completed.row),"names are not identity")
local anchor={world=continuing,slot=1}
local pair_action=require("scripts.figure_personal_duties").pair_action
assert(pair_action(house_host,completed.actor,completed.row,anchor,"paid_pair_previous",Biography.prior_stage))
assert(not pair_action(house_host,earlier,first_receipt,anchor,"paid_pair_return",Biography.prior_stage))
assert(pair_action(house_host,completed.actor,completed.row,anchor,"paid_pair_return",Biography.prior_stage))
assert(anchor.pair_ref==nil)
local words,where=Biography.read(house_host,completed.actor)
local document=assert(require("scripts.figure_personal_duties").document(continuing,completed.actor,completed.row))
local incoming={food="Из другого поселения пришла пища",materials="Из другого поселения пришли материалы"}
local outgoing={food="Поселение отправило пищу",materials="Поселение отправило материалы"}
local delivery=(document.route_to==completed.row.region_id and incoming or outgoing)[document.route_goods]
assert(delivery)
assert(where==59 and words:find(tw[1].a.name,1,true) and words:find(tw[2].a.name,1,true)
    and words:find("Первый этап вёл",1,true)
    and words:find("После передачи",1,true) and words:find(delivery,1,true)
    and not words:find("открыл",1,true) and not words:find("договор",1,true))
local pruned=dup(continuing)
local journal=pruned.chronicle.strategic_projects.journal
for i=#journal,1,-1 do if journal[i].kind=="strategic_duty_handoff" then table.remove(journal,i) end end
local other=Reader.select(pruned,completed.actor.line_index,completed.actor.person_index)
local ph={world=pruned,world_index=1}
local prev_after_pruning=Biography.prior_stage(ph,other,completed.row)
assert(not prev_after_pruning,"without handoff evidence the two real payments alone must not be joined")
local words_only=Biography.read(ph,other)
assert(words_only:find(tw[1].a.name,1,true) and words_only:find(tw[2].a.name,1,true)
    and not words_only:find("передач",1,true),"two paid stages are not proof of a handoff")


local p=find(T.passage_offers(continuing,59),"kind","materials")
assert(p and p.project==tid,"a real permit may now be offered; it was not given as the work result")
local signed=assert(T.sign_passage(continuing,p,yes))
assert(#T.passage_rights(signed)==1)
-- A separate later managed job may be withdrawn without cancelling the
-- still-active signed permit from the finished job. The party pair is exact.
local renewed=assert(find(T.strategic_offers(signed,59),"family","partnership"))
local holder=assert(find(T.house_duty_candidates(signed,renewed),"id",synthetic.id))
local managed=assert(T.support_project(signed,renewed,yes,intent(holder)))
local another=assert(T.house_duties(managed,59)[1]);assert(another.id~=tid)
local withdrawn=assert(T.act_on_house_duty(managed,another.withdraw,yes))
assert(#T.passage_rights(withdrawn)==1 and T.passage_rights(withdrawn)[1].id==T.passage_rights(signed)[1].id)
local public_end=assert(require("scripts.figure_deed_outcome").read(continuing,tw[1].e))
assert(public_end.entry==tr and R.read(tr,continuing.chronicle.entries).paid_entry==tw[2].e,
    "the first holder links to the public result without becoming the second holder")
print("HOUSE EXCHANGE",market.meta.seed,first.e.year,tw[2].e.year,tw[1].e.id,tw[2].e.id,tr.id,
    "native exchange / controlled descendant; ordinary permission still separate")

-- Three naturally living generations can transfer one task twice before
-- the clock advances. Each previous signature must survive the reload.
do
    local seed=15050
    local world=assert(Slots.new_standard(seed,true,true))
    while world.meta.year<451 do season(world) end
    local q=get(world,11,"partnership");assert(q.destination==12 and q.cost==8 and q.materials==.04)
    local prefix="lineage.civilization_3."
    local a,b,c=prefix.."3",prefix.."6",prefix.."11"
    local appointed=assert(find(T.house_duty_candidates(world,q),"id",a))
    local working,start=assert(T.support_project(world,q,save,intent(appointed)))
    local id=start.data.id
    local function live(w) return assert(find(T.house_duties(w,11),"id",id)) end
    local function reload(state)
        local loaded=assert(Slots.load(1))
        assert(stamp(loaded)==stamp(state))
        return loaded
    end
    working=reload(working)
    local echo=working.creator.influence
    local stock=town(working,q.town).materials
    local to_child=assert(find(live(working).handoffs,"target",b))
    local once,first=assert(T.act_on_house_duty(working,to_child,save))
    once=reload(once)
    assert(live(once).person==b and live(once).completed==0)
    assert(select(2,T.act_on_house_duty(once,to_child,yes))=="stale_house_duty_quote")
    local to_grandchild=assert(find(live(once).handoffs,"target",c))
    local twice,second=assert(T.act_on_house_duty(once,to_grandchild,save))
    twice=reload(twice)
    local active=live(twice)
    assert(active.person==c and active.completed==0 and active.terms.paid==0 and active.deadline==live(once).deadline)
    do
        local inherited=assert(active.inherited)
        assert(inherited.from.id==b and inherited.to.id==c and inherited.year==451 and live(once).inherited.from.id==a)
        local duplicate=dup(twice)
        local dup_log=duplicate.chronicle.strategic_projects.journal
        dup_log[#dup_log+1]=dup(dup_log[#dup_log])
        assert(not live(duplicate).inherited,"an ambiguous same-year transfer is not shown")
        local unknown=dup(twice)
        local unknown_log=unknown.chronicle.strategic_projects.journal
        table.remove(unknown_log,#unknown_log)
        assert(not live(unknown).inherited,"do not fall back to an older transfer to a different individual")
        print("HOUSE ACTIVE INHERITANCE EXCHANGE",seed,inherited.year,inherited.from.name,inherited.to.name,active.completed)
    end
    assert(twice.meta.year==451 and twice.creator.influence==echo and town(twice,q.town).materials==stock)
    local mark="project_1/strategic_duty_handoff/451"
    assert(first.ref==mark and first.data.measure.from==a and first.data.measure.to==b)
    assert(second.ref==mark.."/3" and second.data.measure.from==b and second.data.measure.to==c)
    local Projects=require "scripts.strategic_projects"
    local Handoff=require "scripts.figure_handoff_evidence"
    local positions=Handoff.positions(Projects.journal(twice))
    assert(positions[first.ref] and positions[second.ref]==positions[first.ref]+1)

    local finished=until_year(twice,452)
    assert(save(finished));finished=reload(finished)
    local paid=assert(works(finished,id)[1]);assert(paid.e.id==404 and paid.e.year==452)
    assert(paid.a.stage==1 and paid.a.person==c and paid.e.data.measure.materials==.04)
    local Sites=require "scripts.chronicle_passage_sites"
    local route=paid.e.data.measure.route
    local before_art=stamp(finished)
    local sites=assert(Sites.read_paid_exchange(finished,paid.e))
    assert(sites[1].region==finished.planet.map.regions[route.from_region]
        and sites[2].region==finished.planet.map.regions[route.to_region]
        and sites[1].role=="ОТПРАВИЛИ" and sites[2].role=="ПОЛУЧИЛИ")
    local DeliveryMap=require "scripts.chronicle_delivery_map"
    local delivery=assert(DeliveryMap.read(finished,paid.e))
    assert(delivery.entry==404 and delivery.year==452 and delivery.goods=="food" and delivery.amount==route.amount
        and delivery.sites[1].id==12 and delivery.sites[2].id==11 and paid.e.region_id==11)
    assert(not DeliveryMap.read(twice,paid.e) and not DeliveryMap.read(finished,dup(paid.e)))
    assert(R.read(paid.e).paid_entry==paid.e,"do not replace the linked personal receipt")
    local Scene=require "scripts.chronicle_exchange_scene"
    local proof=assert(R.read(paid.e))
    local ordinary={world=finished,world_index=1}
    local prose,style=Scene.read(ordinary,paid.e,proof)
    assert(style=="handoff" and prose:find("Нарор передал незавершённое дело",1,true)
        and prose:find("за обмен уже отвечал Таиир",1,true)
        and prose:find("пришла пища",1,true) and prose:find("напряжение между обществами ослабло",1,true))
    assert(R.read(paid.e).body==proof.body and proof.paid_entry==paid.e)
    assert(not Scene.read({world=twice,world_index=1},paid.e,proof)
        and not Scene.read(ordinary,dup(paid.e),proof),"no narrated work before actual retained work")

    assert(not Sites.read_paid_exchange(twice,paid.e),"a supported exchange is not a shipment")
    assert(not Sites.read_paid_exchange(finished,dup(paid.e)),"detached look-alike is not a retained receipt")
    local changed=dup(finished)
    local receipt=assert(find(changed.chronicle.entries,"id",paid.e.id))
    local shipment=receipt.data.measure.route
    local origin=shipment.from_region
    shipment.from_region=shipment.to_region
    assert(not Sites.read_paid_exchange(changed,receipt),"mismatched route direction or place")
    shipment.from_region=origin
    shipment.goods="unknown"
    assert(not Sites.read_paid_exchange(changed,receipt),"unidentified delivery")
    shipment.goods=route.goods
    shipment.amount=0
    assert(not Sites.read_paid_exchange(changed,receipt),"zero cargo is not a shipment")
    shipment.amount=route.amount
    local rows=changed.chronicle.entries
    rows[#rows+1]=dup(receipt)
    assert(not Sites.read_paid_exchange(changed,receipt),"ambiguous archive receipt")
    rows[#rows]=nil
    local grid=changed.planet.map.regions
    local destination=grid[shipment.to_region]
    grid[shipment.to_region]=nil
    assert(not Sites.read_paid_exchange(changed,receipt),"no fabricated place")
    grid[shipment.to_region]=destination
    local towns=changed.civilization.settlements
    for i=#towns,1,-1 do
        if towns[i].id==shipment.to then table.remove(towns,i) end
    end
    assert(Sites.read_paid_exchange(changed,receipt),"a current habitat need not have the old settlement")
    assert(stamp(finished)==before_art,"viewing the sites does not change any turn state")
    local function proof(w)
        local l=line(w,appointed.house_id)
        local people,parents=Handoff.people(w,l)
        local journal=Projects.journal(w)
        return Handoff.confirm(l,paid.e,journal,Handoff.positions(journal),people,parents)
    end
    local from,conflict,ref=proof(finished)
    assert(from and from.from==b and conflict==false and ref==second.ref)
    local function prose(w)
        for i,l in ipairs(Reader.lines(w)) do
            if l.id==appointed.house_id then
                for j,p in ipairs(l.people) do
                    if p.id==c then
                        local host={world=w,world_index=1}
                        local actor=Reader.select(w,i,j)
                        local Personal=require "scripts.figure_personal_duties"
                        local row=assert(Personal.rows(host,actor)[1])
                        local biography=require "scripts.figure_biography"
                        local from=biography.transfer(host,actor,row)
                        local body=assert(biography.read(host,actor))
                        return body,from and from.id
                    end
                end
            end
        end
        error("actual person missing")
    end
    local body,transferred=prose(finished)
    assert(transferred==b and body:find("Нарор передал работу по обмену, а Таиир продолжил её.",1,true))
    assert(not body:find("Шелам передал",1,true))
    -- A pre-fix save may have two conflicting records with the original
    -- format. Preserve both; never select a plausible author by name.
    local legacy=dup(finished)
    local j=assert(find(legacy.chronicle.strategic_projects.journal,"ref",second.ref))
    j.ref,j.data.measure.same_year_revision=first.ref,nil
    assert(Slots.save(2,legacy));legacy=assert(Slots.load(2))
    local unknown,ambiguous=proof(legacy)
    assert(not unknown and ambiguous and not prose(legacy):find("передал",1,true)
        and not select(2,prose(legacy)))
    assert(works(legacy,id)[1].a.person==c,"legacy receipt must not be erased")
    local Bridge=require "scripts.figure_deed_outcome"
    assert(not Bridge.read(finished,paid.e),"the first real delivery is not completion")
    local returned=assert(T.act_on_house_duty(finished,live(finished).withdraw,yes))
    returned=until_year(returned,455)
    local abandoned=assert(find(returned.chronicle.entries,"id",paid.e.id))
    assert(not Bridge.read(returned,abandoned),"withdrawn work cannot show a successful outcome")
    local later=until_year(finished,453)
    local a,b=unpack(works(later,id))
    assert(a.e.id==paid.e.id and b.e.id==405 and a.a.person==c and b.a.person==c)
    local p=assert(Bridge.read(later,a.e))
    assert(p.entry.id==406 and p.entry.year==453 and p.label=="К ИТОГУ ОБМЕНА")
    assert(not Bridge.read(later,b.e),"do not repeat the public outcome on the already-final stage")
    assert(not Bridge.read(later,dup(a.e)))
    local wrong=dup(later)
    local old=assert(find(wrong.chronicle.entries,"id",a.e.id))
    assert(not Bridge.read(wrong,dup(old)))
    local final=assert(find(wrong.chronicle.entries,"id",p.entry.id))
    final.data.measure.last.route.amount=final.data.measure.last.route.amount+.01
    assert(not Bridge.read(wrong,old),"the final record cannot use a different load than the second receipt")
    local host={world=later,world_index=1,view="history",history_event=a.e.id,turn_clock=true,
        history_paid_origin={world=later,slot=1,id=a.e.id}}
    local anchor=host.history_paid_origin
    local before_link=stamp(later)
    assert(Bridge.open(host)==p.entry and not host.history_paid_origin)
    assert(Bridge.close(host).paid==a.e and host.history_paid_origin==anchor and host.history_event==a.e.id)
    assert(stamp(later)==before_link)
    do (function()
        -- The recognised ancestor passed the project before the first payment.
        -- The same adult is the actual holder on both receipts, not on both ends
        -- of a second imagined handoff.
        local Personal=require "scripts.figure_personal_duties"
        local function published(w)
            local act={world=w,world_index=1,view="history",turn_clock=true,history_event=p.entry.id}
            local finish=assert(find(w.chronicle.entries,"id",p.entry.id))
            local actor,receipt=Personal.chapter(act,R.read(finish,w.chronicle.entries))
            act.history_paid_origin={world=w,slot=1,id=finish.id}
            return act,actor,receipt
        end
        local page,actor,receipt=published(later)
        assert(actor.person.id==c and receipt.chapter_id==b.e.id)
        local first_person,first_paid,chain,before_first=Biography.prior_stage(page,actor,receipt)
        assert(first_person.person==actor.person and first_paid.chapter_id==a.e.id and not chain and before_first)
        assert(Biography.transfer(page,first_person,first_paid).id=="lineage.civilization_3.6")
        assert(not Biography.transfer(page,actor,receipt))
        local texts,buttons={},{}
        local function text(_,x,y,words) texts[words]=true end
        local panel={colors={},text=text,wrap=function(_,x,y,w,words)texts[words]=true end,
            box=function()end,button=function(_,x,y,w,h,words,action)buttons[action]=words end,
            portrait=function()return true end,prior_stage=Biography.prior_stage,transfer=Biography.transfer,outcome=Bridge.read}
        local state={index=1,public=true,public_finished=true,anchor=page.history_paid_origin}
        local g={width=810,height=540,margin=30}
        local function paint() texts,buttons={},{};Personal.draw(page,actor,g,state,{receipt},panel) end
        paint()
        assert(buttons.paid_pair_previous=="К ПЕРВОМУ ЭТАПУ · 452" and not buttons.figure_personal_older
            and texts["ИТОГ ПОДТВЕРЖДЁН · ПОРУЧЕНИЕ ЗАВЕРШЕНО"])
        assert(Personal.pair_action(page,actor,receipt,state.anchor,"paid_pair_previous",Biography.prior_stage))
        paint()
        assert(texts["ДВА ЭТАПА ОДНОГО ПОРУЧЕНИЯ"] and texts["КТО ПЕРЕДАЛ ДЕЛО: Нарор"])
        for label in pairs(texts) do assert(not label:find("ПОРУЧЕНИЕ ПЕРЕДАНО:",1,true)) end
        assert(buttons.paid_pair_return=="КО ВТОРОМУ ЭТАПУ · 453")
        assert(Personal.pair_action(page,actor,receipt,state.anchor,"paid_pair_return",Biography.prior_stage))
        assert(page.history_event==p.entry.id and stamp(later)==before_link and not state.anchor.pair_ref)
        local bad=dup(receipt);bad.region_id=12
        assert(not Biography.prior_stage(page,actor,bad))
        for _,mode in ipairs({"missing_first","truncated_handoff","duplicate_first","contradictory_first","contradictory_last"}) do
            local missing=dup(later)
            if mode=="truncated_handoff" then
                local journal=missing.chronicle.strategic_projects.journal
                for i=#journal,1,-1 do if journal[i].kind=="strategic_duty_handoff" then table.remove(journal,i) end end
            elseif mode=="missing_first" or mode=="duplicate_first" then
                for i,e in ipairs(missing.chronicle.entries) do
                    if e.id==a.e.id then
                        if mode=="missing_first" then table.remove(missing.chronicle.entries,i)
                        else table.insert(missing.chronicle.entries,i,dup(e)) end
                        break
                    end
                end
            else
                local ref=mode=="contradictory_first" and a.e.ref or b.e.ref
                local raw=assert(find(missing.chronicle.strategic_projects.journal,"ref",ref))
                raw.data.measure.route.amount=raw.data.measure.route.amount+.01
            end
            local view,who,one=published(missing)
            assert(who and one and one.chapter_id==b.e.id and not Biography.prior_stage(view,who,one),mode)
        end
        print("PERSONAL EARLY HANDOFF",seed,a.e.id,b.e.id,p.entry.id,first_person.person.id)
    end)() end
    print("PERSONAL EXCHANGE OUTCOME",seed,a.e.id,b.e.id,p.entry.id,c)
    print("SAME-YEAR HOUSE HANDOFFS",seed,451,452,first.ref,second.ref,body)
end

-- An ordinary member dies in the year of a real shipment. The surviving
-- paid receipt and the later expiry still belong to the same unfinished job.
do
    local world=assert(Slots.new_standard(15050,true,true))
    while world.meta.year<452 do world=next_boundary(world,true) end
    local offer=get(world,11,"partnership")
    local holder=assert(find(T.house_duty_candidates(world,offer),"id","lineage.civilization_3.3"))
    local started,receipt=assert(T.support_project(world,offer,save,intent(holder)))
    local id=receipt.data.id
    local lost=until_year(started,456)
    assert(save(lost));lost=assert(Slots.load(1))
    local actual=works(lost,id)
    local failed=assert(project_entry(lost,id,"strategic_failed"))
    local paid=actual[1].e
    assert(#actual==1 and paid.id==404 and failed.id==410 and failed.data.measure.reason=="deadline"
        and actual[1].a.person==holder.id and actual[1].a.remaining==1
        and not project_entry(lost,id,"strategic_finished"))
    assert(find(line(lost,holder.house_id).people,"id",holder.id).death_year==453)
    local result=R.read(failed,lost.chronicle.entries)
    assert(result.paid_entry==paid and result.body:find("0,04",1,true))
    local Bridge=require "scripts.figure_deed_outcome"
    local anchor={world=lost,slot=1,id=paid.id}
    local host={world=lost,world_index=1,view="history",turn_clock=true,history_event=paid.id,history_paid_origin=anchor}
    local before=stamp(lost)
    assert(Bridge.read(lost,paid).label=="К ИТОГУ ПОРУЧЕНИЯ")
    assert(Bridge.open(host)==failed and Bridge.close(host).paid==paid and host.history_paid_origin==anchor
        and host.history_event==paid.id and stamp(lost)==before)
    local damaged=dup(lost)
    local copy=assert(find(damaged.chronicle.entries,"id",failed.id))
    local source=assert(find(damaged.chronicle.entries,"id",paid.id))
    copy.data.measure.last.house_work.person="different_holder"
    assert(not R.read(copy,damaged.chronicle.entries).paid_entry and not Bridge.read(damaged,source))
    copy.data.measure.last.house_work.person=holder.id
    copy.data.measure.last.route.amount=.2
    assert(not R.read(copy,damaged.chronicle.entries).paid_entry and not Bridge.read(damaged,source))
    print("EXPIRED PERSONAL EXCHANGE",lost.meta.seed,paid.id,failed.id,holder.id,before)
end

-- An ordinary y449 community exchange stops at y451. On the next exchange
-- the first worker paid before two actual handoffs, then the third paid.
do
    local W=assert(Slots.new_standard(15050,true,true))
    while W.meta.year<449 do W=next_boundary(W,true) end
    local open=get(W,11,"partnership");assert(open.destination==12)
    W=until_year(assert(T.support_project(W,open,yes)),451)
    assert(W.meta.year==451 and T.status(W).event_id==403)
    local offer=get(W,11,"partnership")
    local root="lineage.civilization_3."
    local sh=assert(find(T.house_duty_candidates(W,offer),"id",root.."3"))
    local started,receipt=assert(T.support_project(W,offer,save,intent(sh)))
    local id=receipt.data.id
    local partial=next_boundary(started,true)
    local before_first=works(partial,id)
    assert(partial.meta.year==452 and #before_first==1 and before_first[1].e.id==406)
    local function pass(w,who)
        local d=assert(find(T.house_duties(w,11),"id",id))
        assert(d.completed==1 and d.terms.paid==.04)
        local command=assert(find(d.handoffs,"target",root..who))
        return T.act_on_house_duty(w,command,save)
    end
    local middle,h1=assert(pass(partial,"6"))
    local next,h2=assert(pass(assert(Slots.load(1)),"11"))
    assert(h1.year==h2.year and h1.ref~=h2.ref)
    local done=until_year(next,453)
    assert(save(done));done=assert(Slots.load(1))
    local first,last=unpack(works(done,id))
    assert(first.e.id==406 and first.a.person==root.."3" and last.e.id==407 and last.a.person==root.."11"
        and first.e.data.measure.materials==.04 and last.e.data.measure.materials==.04)
    local Biography=require "scripts.figure_biography"
    local Personal=require "scripts.figure_personal_duties"
    local function view(w,e)
        local host={world=w,world_index=1}
        local actor,row=Personal.chapter(host,R.read(e,w.chronicle.entries))
        local older,document,chain=Biography.prior_stage(host,actor,row)
        return host,actor,row,older,document,chain
    end
    local boundary=stamp(done)
    local host,actor,row,older,document,chain=view(done,last.e)
    assert(chain and older.person.id==first.a.person and document.chapter_id==first.e.id)
    assert(Biography.transfer(host,actor,row).id==root.."6")
    assert(Biography.read(host,actor):find("Первый этап вёл Шелам.",1,true))
    local document=assert(Personal.document(done,actor,row))
    assert(document.fact:find("Поставка: 0,35 ед. пищи",1,true)
        and document.fact:find("0,04 ед. материалов",1,true))
    local settlement=require "scripts.figure_settlement_context".snapshot(host,actor.line)
    local outcome=assert(find(settlement.records,"action_id",id))
    local story=assert(require("scripts.figure_settlement_story").read(done,outcome,11))
    assert(story.source:find("Последний груз (453): 0,35 ед. пищи",1,true)
        and story.source:find("На оба этапа: 0,08",1,true))
    local older=dup(done)
    local without_quantity=assert(find(older.chronicle.entries,"id",outcome.chapter_id))
    without_quantity.data.measure.last.route.amount=nil
    local legacy=assert(require("scripts.figure_settlement_story").read(older,outcome,11))
    assert(legacy.source:find("Последний груз: 453 год.",1,true)
        and legacy.source:find("0,08 ед. местных материалов",1,true)
        and legacy.places[1].region.id==12 and legacy.places[2].region.id==11,
        "an otherwise validated settlement row must not lose the old facts when no amount remains")
    local unknown=dup(done)
    local incomplete=assert(find(unknown.chronicle.entries,"id",last.e.id))
    incomplete.data.measure.route.goods=nil
    local u,a,r=view(unknown,incomplete)
    local historic=assert(Personal.document(unknown,a,r))
    assert(historic.fact=="Расход на этап: 0,04 ед. материалов","unrecorded cargo acquires no fabricated unit")
    local anchor={world=done,slot=1}
    assert(Personal.pair_action(host,actor,row,anchor,"paid_pair_previous",Biography.prior_stage))
    assert(Personal.pair_action(host,actor,row,anchor,"paid_pair_return",Biography.prior_stage)
        and not anchor.pair_ref and stamp(done)==boundary)
    for _,mode in ipairs({"missing","wrong_holder","duplicate","wrong_year","reordered","wrong_house","wrong_cost"}) do
        local broken=dup(done)
        local journal=broken.chronicle.strategic_projects.journal
        for i,j in ipairs(journal) do
            if j.ref==h1.ref then
                if mode=="missing" then table.remove(journal,i)
                elseif mode=="wrong_holder" then j.data.measure.from=root.."7"
                elseif mode=="duplicate" then table.insert(journal,i,dup(j))
                elseif mode=="wrong_year" then j.year=j.year-1;j.ref=id.."/strategic_duty_handoff/"..j.year
                elseif mode=="reordered" then
                    assert(journal[i+1].ref==h2.ref)
                    journal[i],journal[i+1]=journal[i+1],journal[i]
                elseif mode=="wrong_house" then j.data.measure.house="different_house"
                else
                    local work=assert(find(journal,"ref",first.e.ref))
                    work.data.measure.materials=.05
                end
                break
            end
        end
        local target=assert(find(broken.chronicle.entries,"id",last.e.id))
        assert(not select(4,view(broken,target)),"do not infer the missing first leg: "..mode)
    end
    print("INTERVENING HANDOFFS",done.meta.seed,first.e.id,last.e.id,h1.ref,h2.ref,boundary)
end
