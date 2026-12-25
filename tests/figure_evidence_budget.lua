-- Synthetic repository-policy checks only. The natural save regression is separate.
local A=require "scripts.figure_evidence_archive"
local H=require "scripts.house_duties"
local function make(id,n,fam)
    local sid="s"..n; local house="lineage."..sid;local town="t"..n
    local famid=fam=="craft" and "workshop_retool" or "partnership"
    local pr="project_"..id
    local m={materials=.2,material_before=.4,material_after=.2,industry_added=.1}
    if fam=="pact" then m.route={year=id,from=town,to="other",from_region=1,to_region=2,amount=.1,goods="food"} end
    m.house_work={version=1,house=house,person=house..".1",name="A",project=pr,stage=1,
        remaining=fam=="craft" and 0 or 1,town=town,society=sid,family=fam}
    return {source="strategy",kind="strategic_work",id=id,year=id,region_id=1,society_id=sid,
        ref=pr.."/strategic_work/"..id,data={actor=sid,stage="strategic_work",id=pr,town=town,
            other="other",partner="different",destination=2,completed=1,family=famid,measure=m}}
end
local w={meta={year=100},chronicle={sequence=0,entries={}},civilization={founding_families_version=1,societies={},figures={lines={}}}}
for i=1,A.MAX_SOCIETIES+1 do
    local sid="s"..i;local h="lineage."..sid;local t="t"..i
    w.civilization.societies[i]={id=sid}
    w.civilization.figures.lines[i]={id=h,society_id=sid,settlement_id=t,founding={version=1,region_id=1,society_id=sid,settlement_id=t},
        people={{id=h..".1",name="A",lineage_id=h,first_seen=1,adult_year=1}}}
end
-- First two different families survive; latest receipts of the same family
-- coexist but a busy line does not erase the first known proof in another house.
for id=1,A.WINDOW do
    local e=id<=16 and make(id,1,id==2 and "pact" or "craft")
        or id<=48 and make(id,id-15,"craft") or {id=id,source="other",year=1}
    if id==50 then e=make(id,1,"craft");e.data.measure.house_work.name="wrong actor" end
    if id==51 then e=make(id,1,"craft");e.kind="strategic_finished" end
    w.chronicle.entries[id]=e
end
for id=A.WINDOW+1,A.WINDOW+55 do w.chronicle.sequence=id;A.append(w,{id=id,source="other",year=1}) end
local function ids(sid)
    local a,n={},0;for e in A.reader(w,sid,false,true) do if e.compact_evidence then
        assert(H.evidence(e));assert(not a[e.id]);a[e.id]=true;n=n+1
    end end;return a,n
end
local set,n=ids("s1")
assert(n==A.MAX_PAID and set[1] and set[2] and set[16] and not set[3] and not set[50] and not set[51])
local other,num=ids("s2");assert(num==1 and other[17] and not other[1])
local overflow,total=ids("s33");assert(total==0)
assert(#w.chronicle.entries==384 and w.chronicle.entries[1].id==56 and w.chronicle.entries[384].id==439)
local groups=0;for _ in pairs(w.chronicle.figure_evidence.societies) do groups=groups+1 end
assert(groups==A.MAX_SOCIETIES)
print("EON BOUNDED FAMILY EVIDENCE PASS",groups,n,num,"first per family + recent, no fabricated or mixed actor")

local ui=require "scripts.civilization_turn_ui"
local host={turn_message="ЗАПИСЬ БОЛЬШЕ НЕ ХРАНИТСЯ",view="history",figure_line=1}
assert(ui.status_text(host)=="ЧТЕНИЕ РОДОВОГО АРХИВА  ·  ВРЕМЯ СТОИТ")
host.figure_line=nil;assert(ui.status_text(host)==host.turn_message)
host.figure_line=1;host.turn_message="СОХРАНЕНИЕ НЕВОЗМОЖНО";assert(ui.status_text(host)==host.turn_message)
