-- Isolated future resolver contract. These synthetic positive participants
-- are NOT evidence of a current normal game assignment.
local M=require "scripts.house_duty_evidence"
local C=require "scripts.house_duty_catalog"
local function copy(t) if type(t)~="table" then return t end;local o={};for k,v in pairs(t) do o[k]=copy(v) end;return o end
local function equal(a,b) if type(a)~=type(b) then return false end;if type(a)~="table" then return a==b end
 for k,v in pairs(a)do if not equal(v,b[k]) then return false end end
 for k in pairs(b)do if a[k]==nil then return false end end;return true end
local l={id="house.1",founding={version=1},species_id="s",society_id="c",settlement_id="t",people={
   {id="p",name="first",lineage_id="house.1",species_id="s",first_seen=6,adult_year=6,status="resident"},
   {id="g",name="child",lineage_id="house.1",species_id="s",first_seen=8,birth_year=8,adult_year=10,
      parent_id="p",relation="biological",status="resident"},
   {id="x",name="child",lineage_id="house.1",species_id="s",first_seen=8,birth_year=8,adult_year=10,
      parent_id="p",relation="apprentice",status="resident"}}}
local w={meta={year=11},civilization={settlements={{id="t",civilization_id="c",region_id=2,population=20}},
    figures={lines={l}}}}
local route={from="v",to="t",from_region=3,to_region=2,from_before=3,from_after=2.7,to_before=.1,to_after=.4}
local function event(id,source,kind,mode,effect)
    local strategy=source=="strategy"
    local a=strategy and ("project_"..id) or "passage/project_3"
    local y=kind=="passage_traded" and 12 or 11
    return {id=id,source=source,kind=kind,region_id=2,year=y,society_id="c",ref=a.."/"..kind.."/"..y,
        data={id=a,project=not strategy and "project_3" or nil,actor="c",town="t",family=strategy and mode or nil,
            completed=strategy and mode=="partnership" and 2 or 1,
            mode=not strategy and mode or nil,phase=not strategy and kind or nil,stage=strategy and kind or nil,
            partner=mode~="workshop_retool" and "d" or nil,destination=mode~="workshop_retool" and 3 or nil,
            other=mode~="workshop_retool" and "v" or nil,measure=effect}}
end
local gift=event(3,"passage","passage_signed","materials",{until_year=14})
local cargo=event(4,"passage","passage_traded","materials",{amount=.3,price=.12,posting=route})
local workshop=event(5,"strategy","strategic_finished","workshop_retool",{reason="completed",
    last={materials=.2,material_before=1,material_after=.8,industry_before=.3,industry_after=.35,industry_added=.05}})
local pact=event(6,"strategy","strategic_finished","partnership",{reason="completed",materials=.08,
    last={materials=.04,route={year=10,goods="materials",amount=.2,from="v",to="t",from_region=3,to_region=2}}})
local entries={gift,cargo,workshop,pact}
local function scope_open() return true end
for family,e in pairs({material_access=gift,cargo=cargo,craft=workshop,pact=pact}) do
    w.meta.year=11
    local selection={command="appoint_explicitly",command_id="valid_commit/"..e.id,action_id=e.data.id,
        person="p",house=l.id,town="t",society="c",region=2,family=family}
    local before=copy(w)
    local a=assert(M.appointment(w,selection))
    assert(equal(w,before) and M.fact(family,e,entries))
    assert(not M.completed(a,e,nil,entries),"archived institution isn't a person")
    local no=copy(selection);no.command="read";assert(not M.appointment(w,no))
    w.meta.year=e.year
    assert(not M.execution(w,a,e,"another_command",entries))
    local de=copy(l.people[1]);l.people[1].status="dead";l.people[1].death_year=w.meta.year
    assert(not M.execution(w,a,e,a.command_id,entries));l.people[1]=de
    local work=assert(M.execution(w,a,e,a.command_id,entries))
    local d=assert(M.completed(a,e,work,entries))
    local forged=copy(work);forged.person="x";assert(not M.completed(a,e,forged,entries))
    assert(d.first=="p" and d.holder=="p" and d.fact.ref==e.ref)
    local intent={command="handoff_explicitly",from="p",to="g"}
    local prior=copy(w)
    assert(not M.handoff(w,d,intent,function()return false end))
    local next=assert(M.handoff(w,d,intent,scope_open))
    assert(next.holder=="g" and next.previous=="p" and d.holder=="p" and equal(prior,w))
    intent.to="x";assert(not M.handoff(w,d,intent,scope_open))
    print("HOUSE DUTY PASS",family,d.fact.ref,next.holder)
end
assert(C.crossing.needs_physical_edge and C.crossing.state=="institutional_evidence_only"
    and C.restoration.state=="institutional_evidence_only" and C.material_access.group==C.cargo.group
    and C.community_aid.state=="institutional_evidence_only")
assert(not M.fact("crossing",gift,entries) and not M.fact("restoration",gift,entries))
assert(not M.fact("cargo",cargo,{cargo}),"partial archive cannot infer signed path")

-- Only the counterparty settlement can provide a counterparty witness.
-- This tests the adapter, not an actual counterparty negotiation.
local counterpart=copy(w)
counterpart.meta.year=11
counterpart.civilization.settlements[1].id="v"
counterpart.civilization.settlements[1].civilization_id="d"
counterpart.civilization.settlements[1].region_id=3
local opposite=counterpart.civilization.figures.lines[1]
opposite.society_id,opposite.settlement_id="d","v"
local sel={command="appoint_explicitly",command_id="counterparty",action_id=gift.data.id,person="p",
    house=opposite.id,town="v",society="d",region=3,family="material_access",side="counterparty"}
local aper=assert(M.appointment(counterpart,sel))
local executed=assert(M.execution(counterpart,aper,gift,"counterparty",entries))
assert(M.completed(aper,gift,executed,entries).town=="v")
aper.side="requester"
assert(not M.execution(counterpart,aper,gift,"counterparty",entries))
assert(not M.completed(aper,gift,executed,entries))
print("HOUSE DUTY PASS","explicit side, no cross-border false attribution")

local b={id="t",region=2,society="c",materials=.4}
local a={id="t",region=2,society="c",materials=.2}
local rt={version=1,model="eon:normal-situation-turn-v1",id="quote-1",status="acted",year=12,region=2,actor="t",
    event={actor="t",region=2,year=12,action="negotiate",result="passage_reopened",other="v",other_region=3,
        cost=.2,before=b,after=a}}
local understood=assert(M.community_fact(rt))
assert(understood.scope.owner.society_id=="c" and understood.scope.counterparty.society_id==nil)
assert(understood.scope.documented_by.id==rt.id and understood.scope.documented_by.source=="community_receipt")
rt.event.delivered=.1;assert(not M.community_fact(rt))
rt.event.delivered=nil;rt.status="declined";assert(not M.community_fact(rt))
print("HOUSE DUTY PASS","community reopening proves no transit, no actor, no opposite society")
