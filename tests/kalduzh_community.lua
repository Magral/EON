-- Fresh procedural slot, native society, expected game census mass and local seasonal diet.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Civ=require "scripts.civilization"
local Facts=require "scripts.situation_facts"
local Prologue=require "scripts.prologue_pace"
local root=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
local files={}
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,item in pairs(t) do out[k]=copy(item) end
    return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function near(a,b) return math.abs(a-b)<1e-12 end
sys={get_save_file=function(_,name) return root.."/"..name end,
    save=function(p,w) files[p]=copy(w); return true end,
    load=function(p) return copy(files[p] or {}) end}
local function get(seed,slot,kind)
    return assert(Slots.create_from_preview(slot,assert(Slots.preview_kalduzh_world(seed,kind or "subglacial"))))
end
local function step(w,n)
    for _=1,n do
        local r=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,r)
        w.rng_states.biosphere=r:get_state()
    end
end
local function origin(w) return w.planet.kalduzh_origin end
local function city(w)
    return w.civilization.societies[1],w.civilization.settlements[1]
end
local w=get(15050,2)
step(w,111)
assert(origin(w).supply_work.practice.phase=="confirmed" and not origin(w).community_id)
assert(not city(w))
local no_practice=copy(w)
origin(no_practice).supply_work.practice=nil
local older=copy(w)
origin(older).supply_work.community_enabled=nil
local no_food=copy(w)
origin(no_food).dark_mats.stock=.249
step(w,1); step(no_practice,1); step(no_food,1); step(older,1)
local v,town=city(w)
assert(v and town and v.origin_year==28 and v.id==origin(w).community_id)
assert(not city(no_food) and not city(no_practice) and not city(older))
assert(w.civilization.living_societies==1 and town.region_id==2 and town.population==20 and v.population==20)
assert(v.k2_community.habitat=="k2:subglacial-community-v1" and v.k2_community.technique=="screened_mats_cache")
local k=town.k2_local
assert(k.habitat==v.k2_community.habitat and town.food==0 and town.materials==0 and town.food_security==1)
assert(k.founding.count==20 and k.founding.region_id==2 and near(k.founding.biomass,.20)
    and near(k.founding.wild_before-k.founding.wild_after,.20))
assert(near(origin(no_practice).deep_precursor.population-origin(w).deep_precursor.population,.20))
assert(near(origin(no_practice).dark_mats.stock-origin(w).dark_mats.stock,.013))
assert(near(k.founding_food.amount,.013) and k.founding_food.source_id=="kalduzh_dark_mats")
assert(#w.planet.biosphere.species==#no_practice.planet.biosphere.species)
local entry
for _,e in ipairs(w.chronicle.entries) do
    if e.kind=="founding" then assert(not entry); entry=e end
end
assert(entry and entry.source=="civilization" and entry.region_id==2 and entry.year==28 and entry.society_id==v.id)
if type(Prologue.founding_entry)=="function" then assert(Prologue.founding_entry(w)) end
local line=assert(w.civilization.figures.lines[1])
assert(line.society_id==v.id and line.origin_year==28 and #line.people==1 and line.people[1].first_seen==28)
assert(Facts.index(w).by_id[town.id]==nil)
assert(not Civ.resettle(w,28,v,town,3,nil,5,0))
assert(Slots.save(2,w))
local resumed=assert(Slots.load(2))
local blocked=assert(Slots.load(2))
origin(blocked).dark_mats.stock=.24
step(w,1); step(resumed,1); step(blocked,1)
assert(equal(w,resumed))
local receipt=town.k2_local.last_upkeep
assert(receipt.year==29 and receipt.season==1 and near(receipt.stock_before-receipt.stock_after,.013))
assert(near(k.total_local_food,.026) and town.food==0 and town.food_security==1 and town.population==20)
local _,hungry=city(blocked)
assert(hungry.food==0 and hungry.food_security==0 and hungry.k2_local.last_upkeep.amount==0)
step(w,3)
assert(#w.civilization.settlements==1 and town.food==0 and town.harvest>0 and town.materials==0)
local weak=get(15495,3)
step(weak,160)
assert(not origin(weak).community_id and not city(weak))
print(("PASS real founding year %d r%d founders=%d wild %.8f -> %.8f; local season %d:%d %f -> %f; no-food/legacy and same native data after reload"):format(
    v.origin_year,town.region_id,k.founding.count,k.founding.wild_before,k.founding.wild_after,
    receipt.year,receipt.season,receipt.stock_before,receipt.stock_after))
