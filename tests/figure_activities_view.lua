-- Real reserve drawn from actual ordinary ecological turns. Default states
-- do not activate this older trial and won't produce invented personal deeds.
local E=require "scripts.eon"
local Reader=require "scripts.figures_reader"
local View=require "scripts.figure_activities_view"
local world=E.WorldGen.generate(104729)
E.FiguresWork.enable(world)
local rng=E.RNG.for_biosphere(world)
while world.meta.year<120 do
    E.Biosphere.season_step(world,rng)
    if world.creator.pending then assert(E.Creator.choose(world,world.creator.pending.id,"observe")) end
end
local v=assert(Reader.select(world,1,1))
local start=E.Save.boundary_stamp(world)
local page=View.read(world,v.line)
assert(#page.personal==2 and #page.creator==0 and #page.settlement==0)
assert(page.personal[2].holder_id==v.person.id and page.personal[2].holder_name=="Саиен" and page.personal[2].year==99)
assert(page.personal[1].holder_name=="Севам" and page.personal[1].year==119 and page.personal[1].scope=="person")
assert(E.Save.boundary_stamp(world)==start)
local person=Reader.select(world,1,v.child).person
local base=person.reserve_first_used.food_after
person.reserve_first_used.food_after=base+1
assert(#View.read(world,v.line).personal==1)
person.reserve_first_used.food_after=base
local name=person.name
person.name=v.person.name
local x=View.read(world,v.line)
assert(x.personal[1].holder_id==person.id and x.personal[2].holder_id==v.person.id)
person.name=name
assert(E.Save.boundary_stamp(world)==start)
local vacant=View.read(world,{id=v.line.id,people=v.line.people})
assert(#vacant.personal==0 and vacant.empty_personal==View.EMPTY)
print("EON FIGURE ACTIVITIES PASS personal reserve established in y99, real use in y119, same name IDs differ, malformed debit omitted")

-- One natural standard world through the normal turn controller: preparation
-- stays in its own stage and scope; completed workshop work is not a biography.
local Slots=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local w=assert(Slots.new_standard(1466206,true,true))
local function yes() return true end
local function observe(world)
    if world.creator.pending then assert(E.Creator.choose(world,world.creator.pending.id,"observe"));E.Chronicle.collect(world) end
end
while #w.civilization.settlements==0 and w.meta.year<118 do
    local bio=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,bio);w.rng_states.biosphere=bio:get_state()
    observe(w)
end
local function drive(w,y)
    for _=1,130 do
        local r=T.status(w)
        if w.meta.year>=y and not w.creator.pending and (not r or r.phase~="seeking") then return w end
        if not r or r.phase~="seeking" then
            if w.creator.pending then observe(w)
            elseif r and r.phase=="choice" and r.choice_kind=="community" then
                w=assert(T.resolve_community(w,r.choice_id,"delegate",yes))
            end
            r=assert(T.start(w))
        end
        if r.phase=="seeking" then w,r=T.advance_detached(w,yes);assert(w,r) end
    end
    error("workshop test did not reach requested turn")
end
local function offer(w,family)
    for _,q in ipairs(T.strategic_offers(w,75)) do if q.family==family then return q end end
end
local function inspect(w,action,status)
    local line=assert(Reader.lines(w)[1])
    local before=assert(E.Save.boundary_stamp(w))
    local page=View.read(w,line)
    assert(#page.personal==0 and page.personal_status=="absent" and page.empty_personal==View.EMPTY)
    assert(E.Save.boundary_stamp(w)==before)
    for _,row in ipairs(page.settlement) do
        assert(row.scope=="settlement" and not row.holder_id and row.settlement_id==line.settlement_id and row.region_id==75)
        if row.action==action and row.status==status then return row end
    end
end
local found=0
for _=1,10 do
    local r=assert(T.start(w))
    while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
    if r.phase=="chapter" or r.phase=="choice" or r.phase=="community_result" or r.phase=="outcome" then found=found+1 end
    if r.phase=="choice" then
        if w.creator.pending then observe(w)
        elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes)) end
    end
    if found==5 then break end
end
assert(found==5 and w.meta.year==118)
w=assert(T.support_project(w,assert(offer(w,"workshop_program")),yes))
assert(inspect(w,"workshop_program","pending"))
assert(not inspect(w,"workshop_retool","completed"))
w=drive(w,120)
local t=T.status(w)
if t and t.phase=="choice" and t.choice_kind=="community" then w=assert(T.resolve_community(w,t.choice_id,"delegate",yes)) end
w=assert(T.support_project(w,assert(offer(w,"workshop_retool")),yes))
-- The work itself will be produced by the real turn, not inserted in a
-- fixture. The explicit house authority is isolated TEST input only.
local Duty=require "scripts.house_duty_evidence"
local Kin=require "scripts.figure_kin_story"
local project
for _,p in ipairs(T.strategic_active(w)) do if p.family=="workshop_retool" then project=p;break end end
assert(project)
local family=assert(Reader.lines(w)[1])
local known,parent_of=Kin.links(family,w.meta.year)
local mentor,heir
for i=1,#family.people do
    local child=known(i)
    local j=parent_of(i)
    local parent=j and known(j)
    if child and parent and child.status=="resident" and parent.status=="resident"
        and child.adult_year<=w.meta.year and parent.adult_year<=w.meta.year then
        -- Pick a documented present adult, not a fictional founder or principal.
        mentor,heir=parent,child;break
    end
end
assert(mentor and heir)
local assignment=assert(Duty.appointment(w,{command="appoint_explicitly",command_id="verified-test:craft",
    family="craft",action_id=project.id,house=family.id,person=mentor.id,
    town=project.town,society=project.actor,region=project.region}))
assert(inspect(w,"workshop_retool","pending"))
w=drive(w,121)
local row=assert(inspect(w,"workshop_retool","completed"))
assert(row.stamp==nil and row.chapter_id and row.year==121 and row.family=="craft" and row.action_id and row.receipt_ref)
assert(not inspect(w,"workshop_retool","pending"))
print("EON FIGURE ACTIVITIES DATA INTERFACE PASS y121",row.chapter_id,row.family,row.action_id,"settlement only, no empty personal cards, save unchanged")

local line=assert(Reader.lines(w)[1])
local snapshot=assert(E.Save.boundary_stamp(w))
local receipt=assert(w.chronicle.entries[#w.chronicle.entries])
local actual
for _,e in ipairs(w.chronicle.entries) do
    if e.id==row.chapter_id and e.ref==row.receipt_ref then actual=e;break end
end
assert(actual and receipt)
assert(row.group=="craft" and row.documented_scope.owner.id==line.settlement_id
    and row.documented_scope.documented_by.id==actual.id)
assert(not View.attested(w,line,assignment,nil))
local work=assert(Duty.execution(w,assignment,actual,"verified-test:craft",w.chronicle.entries))
local attended=assert(View.attested(w,line,assignment,work))
assert(attended.scope=="person" and attended.holder_id==mentor.id and attended.action_id==row.action_id
    and attended.receipt_ref==row.receipt_ref and attended.documented_scope.owner.id==row.documented_scope.owner.id)
local resolved=assert(Duty.completed(assignment,actual,work,w.chronicle.entries))
local moved=assert(Duty.handoff(w,resolved,{command="handoff_explicitly",from=mentor.id,to=heir.id},
    function(_,d) return d.scope.owner.id==row.settlement_id and d.fact.id==row.chapter_id end))
assert(moved.holder==heir.id and moved.first==mentor.id and moved.fact.ref==row.receipt_ref)
assert(View.attested(w,line,assignment,work).holder_id==mentor.id,"handoff rewrote past deed")
local fake={}
for k,v in pairs(work) do fake[k]=v end
fake.person=heir.id
assert(not View.attested(w,line,assignment,fake))
assert(#View.read(w,line).personal==0 and E.Save.boundary_stamp(w)==snapshot)
print("EON HOUSE DUTY BRIDGE PASS",row.chapter_id,row.year,mentor.id,heir.id,
    "actual project, optional stamped adapter, old deed unchanged, default no attribution, exact save")

-- Read-only screen entry and two ordinary generated worlds. The second world
-- uses the recorded supplier's family context, NOT ownership of the buyer's
-- order; the former's matching endpoint is explicitly documented.
local Context=require "scripts.figure_settlement_context"
local function context(w,li,expect)
    local self={world=w,world_index=1}
    local v=assert(Reader.select(w,li,2))
    local mark=assert(E.Save.boundary_stamp(w))
    local data=Context.snapshot(self,v.line)
    assert(data==Context.snapshot(self,v.line),"same snapshot rebuilt while reading")
    assert(#data.records>=#expect and Context.action(self,v,"figure_context_open"))
    for i,group in ipairs(expect) do
        local state,rows=Context.active(self,v)
        assert(state and state.index==i and rows[i].group==group and not rows[i].holder_id
            and rows[i].scope=="settlement" and rows[i].status=="completed")
        assert(state.person==v.person.id)
        if i<#expect then assert(Context.action(self,v,"figure_context_older")) end
    end
    assert(not Context.active(self,Reader.select(w,li,1)),"opened at another member")
    assert(Context.action(self,v,"figure_context_back") and not self.figure_context)
    assert(E.Save.boundary_stamp(w)==mark)
    print("EON FIGURE SETTLEMENT CONTEXT PASS",w.meta.seed,w.meta.year,v.line.settlement_id,
        v.line.founding.region_id,table.concat(expect,","),v.person.id,"save unchanged")
    return w
end
context(w,1,{"craft"})

local market=assert(Slots.new_standard(87867631,true,true))
while market.meta.year<488 do
    local bio=E.RNG.for_biosphere(market);E.Biosphere.season_step(market,bio);market.rng_states.biosphere=bio:get_state()
    observe(market)
end
local function choose(list,key,want)
    for _,q in ipairs(list) do if q[key]==want then return q end end
end
local offer=assert(choose(T.strategic_offers(market,60),"family","partnership"))
assert(offer.destination==59)
market=drive(assert(T.support_project(market,offer,yes)),492)
local signed=assert(choose(T.passage_offers(market,60),"kind","materials"))
market=assert(T.sign_passage(market,signed,yes))
local order=assert(choose(T.passage_actions(market,60),"command","use"))
assert(order.available and order.amount>0)
market=drive(assert(T.act_on_passage(market,order,yes)),493)
local supplier
for i,line in ipairs(Reader.lines(market)) do
    if line.settlement_id==signed.other and line.society_id==signed.partner then supplier=i;break end
end
assert(supplier,"actual supplier must have a documented lineage")
local v=assert(Reader.select(market,supplier,1))
local rows=Context.snapshot({world=market},v.line).records
assert(rows[1].region_id~=v.line.founding.region_id and rows[1].documented_scope.counterparty.id==v.line.settlement_id)
assert(rows[1].family=="cargo" and rows[2].family=="material_access" and rows[3].family=="pact")
assert(rows[1].year==493 and rows[2].year==492 and rows[3].year==492)
assert(rows[2].chapter_id>rows[3].chapter_id,"same year must show recent signed right before supporting work")
assert(#View.read(market,v.line).personal==0)
context(market,supplier,{"supplies","supplies","treaties"})
