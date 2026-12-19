-- Focused read-only view over the same generated outcome the player opens.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local View=require "scripts.k2_history_view"
local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
local files={}
local function copy(t)
    if type(t)~="table" then return t end
    local v={}
    for k,item in pairs(t) do v[k]=copy(item) end
    return v
end
sys={get_save_file=function(_,name) return tmp.."/"..name end,
    save=function(p,w) files[p]=copy(w); return true end,
    load=function(p) return copy(files[p] or {}) end}
local function event(world)
    local found
    for _,e in ipairs(world.chronicle.entries) do
        if e.kind=="kalduzh_dispersal_sustained" then assert(not found); found=e end
    end
    return found
end
local world=assert(Slots.create_from_preview(2,assert(Slots.preview_kalduzh_world(15050,"subglacial"))))
local function step()
    local r=E.RNG.for_biosphere(world)
    E.Biosphere.season_step(world,r)
    world.rng_states.biosphere=r:get_state()
end
for _=1,52 do step() end
local trip=world.planet.kalduzh_origin.deep_dispersal
assert(trip.arrival and not trip.sustained and not event(world))
for _=1,4 do step() end
local e=assert(event(world))
local c=assert(View.visit(world,e))
assert(e.year==14 and c.from==2 and c.region_id==3 and c.alive)
assert(c.stages[1].year==13 and c.stages[1].season==3 and c.stages[2].season==4 and c.stages[3].season==1)
local text=View.description(c)
assert(text:find("часть колонии",1,true) and text:find("местными матами и выросла",1,true))
local wrong=copy(e)
wrong.region_id=2
assert(not View.visit(world,wrong))
assert(E.Save.save(world,"dispersal_history_view"))
world=assert(E.Save.load("dispersal_history_view"))
e=assert(event(world))
trip=world.planet.kalduzh_origin.deep_dispersal
trip.phase,trip.population="lost",0 -- presentation control only, not a seed/simulation claim
c=assert(View.visit(world,e))
assert(not c.alive and c.lost and c.ordinary_biomass==0 and c.from==2 and c.region_id==3)
assert(View.description(c)==text)
print("PASS visible real K2 dispersal history vs current state; no success before feeding")

