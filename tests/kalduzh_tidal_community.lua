-- Actual procedural tide, native civilization/census, sustainable local
-- use verified against the old wild-only world and a wrong-food control.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Civ=require "scripts.civilization"
local Facts=require "scripts.situation_facts"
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
local function step(w,n)
    for _=1,n do
        local r=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,r)
        w.rng_states.biosphere=r:get_state()
    end
end
local function origin(w) return w.planet.kalduzh_origin end
local function city(w) return w.civilization.societies[1],w.civilization.settlements[1] end
local function species(w,id)
    for _,s in ipairs(w.planet.biosphere.species) do if s.id==id then return s end end
end
local w=assert(Slots.create_from_preview(2,assert(Slots.preview_kalduzh_world(1152019,"tidal"))))
step(w,23)
local practice=origin(w).supply_work.practice
assert(practice.phase=="confirmed" and practice.repeat_trial.proof.year==6 and practice.repeat_trial.proof.season==2)
assert(not city(w))
local legacy,wrong,no_food=copy(w),copy(w),copy(w)
origin(legacy).supply_work.tidal_community_enabled=nil
origin(wrong).supply_work.practice.repeat_trial.start.mineral_cost=0
species(no_food,"cyanobacteria").populations[12]=.94
species(no_food,"spore_fern").populations[12]=6
step(w,1);step(legacy,1);step(wrong,1);step(no_food,1)
assert(not city(legacy) and not city(wrong) and not city(no_food))
local v,town=city(w)
local k=town.k2_local
assert(v.id==origin(w).community_id and v.species_id=="kalduzh_precursor" and v.population==20 and v.origin_year==6)
assert(v.k2_community.technique=="braced_shore_cache" and v.k2_community.technique_year==6
    and v.k2_community.technique_season==2 and k.habitat=="k2:tidal-community-v1")
assert(town.region_id==12 and town.population==20 and town.food_security==1 and town.food==0 and town.materials==0)
assert(not origin(w).dark_mats and near(k.founding.wild_before-k.founding.wild_after,.20))
assert(near(species(legacy,"kalduzh_precursor").populations[12]-species(w,"kalduzh_precursor").populations[12],.20))
assert(near(species(legacy,"cyanobacteria").populations[12]-species(w,"cyanobacteria").populations[12],.013))
assert(k.founding_food.source_id=="cyanobacteria" and k.founding_food.region_id==12)
local n=0
for _,e in ipairs(w.chronicle.entries) do
    if e.kind=="founding" then
        assert(e.source=="civilization" and e.region_id==12 and e.year==6 and e.society_id==v.id)
        n=n+1
    end
end
assert(n==1)
local line=assert(w.civilization.figures.lines[1])
assert(line.society_id==v.id and line.origin_year==6 and #line.people==1 and line.people[1].first_seen==6)
assert(Facts.index(w).by_id[town.id]==nil and not Civ.resettle(w,6,v,town,11,nil,5,0))
assert(Slots.save(2,w))
local resumed=assert(Slots.load(2))
local blocked=assert(Slots.load(2))
species(blocked,"cyanobacteria").populations[12]=.94
species(blocked,"spore_fern").populations[12]=6
step(w,1);step(resumed,1);step(blocked,1)
assert(equal(w,resumed))
local u=k.last_upkeep
assert(u.year==7 and u.season==1 and u.source_id=="cyanobacteria" and near(u.stock_before-u.stock_after,.013))
assert(near(k.total_local_food,.026) and town.population==20 and town.food==0 and town.food_security==1)
local _,hungry=city(blocked)
assert(hungry.food==0 and hungry.food_security==0 and hungry.k2_local.last_upkeep.amount==0)
step(w,16)
assert(#w.civilization.societies==1 and #w.civilization.settlements==1 and town.food==0)
assert(not city(legacy))
print(("PASS tidal real founded year %d r%d founders=%d wild %.8f -> %.8f; real season %d:%d %f -> %f; no old/wrong/low-stock founder, no wild or-food duplicate"):
    format(v.origin_year,town.region_id,k.founding.count,k.founding.wild_before,k.founding.wild_after,
        u.year,u.season,u.stock_before,u.stock_after))
