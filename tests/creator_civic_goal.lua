-- Reproducible through standard freshly generated normal worlds.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local P=require "scripts.prologue_pace"
local G=require "scripts.creator_civic_goal"
local function copy(t)
    if type(t)~="table" then return t end
    local z={} for k,v in pairs(t) do z[k]=copy(v) end return z
end
local function find(world,actor)
    for _,v in ipairs(world.civilization.societies) do if v.id==actor then return v end end
end
local function own(world,actor)
    for _,t in ipairs(world.civilization.settlements) do
        if t.civilization_id==actor and t.population>0 then return t end
    end
end
local function persist() return true end
local function observe(w)
    assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
end
local function natural(seed,expected)
    local w=assert(W.new_standard(seed,true,true))
    while not P.started_societies(w) and w.meta.year<240 do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then observe(w) end
    end
    assert(P.started_societies(w))
    local remaining=0
    for _ in pairs(expected) do remaining=remaining+1 end
    local first
    local r=assert(T.start(w))
    while remaining>0 and w.meta.year<420 do
        if r.phase=="seeking" then w,r=T.advance_detached(w,persist);assert(w,r)
        else
            if r.phase=="choice" and r.choice_kind=="creator" then
                local e=assert(w.creator.pending)
                local x=expected[w.meta.year]
                if x then
                    assert(e.kind=="insight")
                    local base=assert(E.Save.boundary_stamp(w))
                    local q=assert(E.Creator.situation(w))
                    local goal=assert(G.read(w,q))
                    assert(goal.event_id==e.id and goal.society_id==e.society_id and goal.year==w.meta.year)
                    local text=assert(G.lines(goal))
                    assert(goal.status==x[1] and E.Save.boundary_stamp(w)==base)
                    if goal.technology then
                        assert(goal.technology.id==x[2] and goal.technology.name==x[3])
                        assert(text.stocks:find("Сейчас:",1,true) and not text.note:find("откроется",1,true))
                        print("CREATOR GOAL",seed,goal.year,goal.society_id,goal.status,text.title,text.stocks)
                        first=first or copy(w)
                    else
                        assert(goal.status=="no_next" and not goal.current and not text.stocks)
                        print("CREATOR GOAL",seed,goal.year,goal.society_id,goal.status,text.title)
                    end
                    remaining=remaining-1
                end
                observe(w)
            elseif r.phase=="choice" and r.choice_kind=="community" then
                local q=assert(T.community_quote(w));w=assert(T.resolve_community(w,q.id,"delegate",persist))
            elseif r.phase=="outcome" then break end
            r=assert(T.start(w))
        end
    end
    assert(remaining==0)
    return first
end

local hills=natural(1125264777,{
    [166]={"knowledge","seasonal_ranges","Сезонные маршруты выпаса"},
    [230]={"both","metallurgy","Металлургия"},
    [310]={"materials","metallurgy","Металлургия"},
})
local ocean=natural(1865790641,{
    [102]={"knowledge","managed_filtration","Управляемые фильтрационные угодья"},
    [118]={"both","metallurgy","Металлургия"},
    [134]={"knowledge","metallurgy","Металлургия"},
    [182]={"no_next"},
})
local q=assert(E.Creator.situation(ocean))
local original=assert(G.read(ocean,q))
local stamp=assert(E.Save.boundary_stamp(ocean))
assert(original.technology.base_id=="agriculture" and original.technology.id=="managed_filtration")
assert(G.read(ocean,nil)==nil and G.lines(nil)==nil)
local fake=copy(q);fake.id=fake.id+1;assert(not G.read(ocean,fake))
fake=copy(q);fake.actors[1].id="civilization_999";assert(not G.read(ocean,fake))
fake=copy(q);fake.actors[2]=copy(fake.actors[1]);assert(not G.read(ocean,fake))
fake=copy(q);fake.actors[1].region_id=58;assert(not G.read(ocean,fake))
fake=copy(q);fake.facts.knowledge=9000;assert(not G.read(ocean,fake))
local a=copy(ocean);a.meta.year=a.creator.pending.expires_year;assert(not G.read(a,q))
a=copy(ocean);a.creator.pending=nil;assert(not G.read(a,q))
a=copy(ocean);find(a,q.actors[1].id).extinct=true;assert(not G.read(a,q))
a=copy(ocean);find(a,q.actors[1].id).tech_level=1.5;assert(not G.read(a,E.Creator.situation(a)))
a=copy(ocean);find(a,q.actors[1].id).k2_community=true;assert(not G.read(a,E.Creator.situation(a)))
a=copy(ocean);a.planet.kalduzh_origin={};assert(G.read(a,E.Creator.situation(a)))
a=copy(ocean);a.civilization.societies[#a.civilization.societies+1]=copy(find(a,q.actors[1].id));assert(not G.read(a,q))
a=copy(ocean);local town=assert(own(a,q.actors[1].id));town.materials=nil;assert(not G.read(a,q))
a=copy(ocean);town=assert(own(a,q.actors[1].id));town.population=0;assert(not G.read(a,q))
a=copy(ocean);town=assert(own(a,q.actors[1].id));town.region_id=129;assert(not G.read(a,q))
a=copy(ocean);town=copy(assert(own(a,q.actors[1].id)));a.civilization.settlements[#a.civilization.settlements+1]=town;assert(not G.read(a,q))
a=copy(ocean);town=copy(assert(own(a,q.actors[1].id)));town.id="test_unrelated";town.civilization_id="civilization_999";town.materials=200
a.civilization.settlements[#a.civilization.settlements+1]=town;assert(G.read(a,q).current.materials==original.current.materials)
town.civilization_id=q.actors[1].id;town.population=0;assert(G.read(a,q).current.materials==original.current.materials)
a=copy(ocean);town=assert(own(a,q.actors[1].id));town.materials=0;assert(G.read(a,q).status=="both")
a=copy(ocean)
local v=find(a,q.actors[1].id);town=assert(own(a,q.actors[1].id))
v.knowledge,town.materials=5,1.2
assert(G.read(a,E.Creator.situation(a)).status=="thresholds_met")
v.knowledge,town.materials=4.9999,1.1999
local thresholds=assert(G.read(a,E.Creator.situation(a)))
local text=G.lines(thresholds)
assert(thresholds.status=="both" and text.stocks:find("<5/5",1,true) and text.stocks:find("<1,2/1,2",1,true)
    and text.note=="Не хватает материалов и знаний.")
original.technology.name="output is a copy"
assert(G.read(ocean,q).technology.name~="output is a copy")
assert(E.Save.boundary_stamp(ocean)==stamp and G.read(hills,E.Creator.situation(hills)))
print("CREATOR CIVIC GOAL PASS: two natural worlds, exact native names, blockers/no next, stale/K2/invalid, display rounding/read-only")
