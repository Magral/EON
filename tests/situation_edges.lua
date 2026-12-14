local E=require "scripts.eon"
local S=E.Situations
local function fixture()
    local w=E.WorldGen.generate(9302)
    local c=w.civilization
    local x,y=1,w.planet.map.regions[1].neighbors[1]
    local function town(id,r,food)
        local s={id=id,region_id=r,civilization_id=id,population=20,food=food,food_security=1,materials=.2}
        c.settlements[#c.settlements+1]=s
        c.societies[#c.societies+1]={id=id,population=20,tech_level=0,knowledge=0,stability=.7,culture={cooperation=.4},species_id=w.planet.biosphere.species[1].id}
        return s
    end
    local a,b=town("a",x,1.5),town("b",y,.2)
    E.Politics.initialize(w)
    return w,a,b,E.Politics.relation(w,"a","b")
end

local w,a,b,rel=fixture()
local run=S.configure(w,"active")
local offer=S.options(w,b.id,1).actions[1]
assert(offer.kind=="exchange" and offer.payment==.1)
assert(a.food==1.5 and b.food==.2 and not rel.last_trade_year and #run.events==0)
-- Simulate state changes between selection and commit inside the annual phase.
run.year,run.open,run.done=1,true,{}
local region=w.planet.map.regions[b.region_id]
local saved=region.neighbors
region.neighbors={}
assert(not S.resolve(w,offer) and #S.options(w,b.id,1).actions==0)
region.neighbors=saved
a.population=0
assert(not S.resolve(w,offer))
a.population=20
rel.treaty="war"
assert(not S.resolve(w,offer) and #run.events==0)
rel.treaty="neutral"
offer.cost=99
local e=assert(S.resolve(w,offer))
assert(e.cost==.25 and b.food==.45 and a.food==1.25 and b.materials==.1)
assert(not S.resolve(w,offer) and #w.civilization.politics.trade_routes==1)
a.food=2
rel.tension=.8
b.food_security=.5
assert(S.options(w,b.id,6).actions[1].kind=="aid")
assert(#S.options(w,b.id,7).actions==0)
rel.tension=0
assert(S.options(w,b.id,7).actions[1].kind=="exchange")

local old,donor,target=fixture()
local live=S.configure(old,"active")
E.Politics.step(old,1,S)
assert(donor.food==1.25 and target.food==.45 and #live.events==1)
assert(not E.Politics.step(old,1,S))
assert(#old.civilization.politics.trade_routes==1)
print("PASS stale offers, missing actors, one transfer, exchange, memory expiry")

local border,source,sink,pair=fixture()
local state=S.configure(border,"active")
state.year=10
S.changes.contacts(border,state)
pair.tension,pair.attitude=.8,.3
S.before_trade(border,10)
S.changes.contacts(border,state)
assert(state.events[1].action=="close_passage")
assert(state.events[2].action=="negotiate" and pair.tension==.6 and sink.materials==0)
assert(state.events[3].action=="open_passage" and state.events[3].previous==state.events[1].id)
assert(sink.food==.2)
S.before_trade(border,11)
assert(sink.food==.45 and source.food==1.25)
S.before_trade(border,11)
assert(#border.civilization.politics.trade_routes==1)
print("PASS closure, paid reopening, delivery next year")

-- Both the player-selected move and the autonomous supply are feasible.
local function fork(choose)
    local world,from,to=fixture()
    local species=world.planet.biosphere.species[1]
    local regions=world.planet.map.regions
    local site
    for _,r in ipairs(regions[to.region_id].neighbors) do
        if r~=from.region_id then site=r break end
    end
    local land=regions[site]
    land.pollution,land.disturbance=0,0
    species.habitats[land.biome]=1
    species.populations[site]=25
    to.materials,to.food_security=2,.8
    local seen=0
    local context=S.configure(world,"active",function(out)
        seen=seen+1
        for _,a in ipairs(out.actions) do
            if a.kind==choose and (choose~="resettle" or a.region==site) then return a.key end
        end
    end)
    S.before_trade(world,1)
    assert(seen==1)
    return context.events[1],to
end
local selected,town=fork("resettle")
assert(selected.action=="resettle" and town.population==16 and selected.destination.population==4)
local autonomous,stayed=fork(nil)
assert(autonomous.action=="exchange" and stayed.population==20)
print("PASS optional Creator choice changes population; default proceeds without input")

-- Both original thresholds would still hold after this first delivery.
local rich,surplus,empty=fixture()
surplus.food,empty.food=3,0
S.configure(rich,"active")
E.Politics.step(rich,1,S)
assert(empty.food==.35 and surplus.food==2.65 and #rich.civilization.politics.trade_routes==1)
print("PASS active supply excludes the legacy executor even with remaining surplus")
