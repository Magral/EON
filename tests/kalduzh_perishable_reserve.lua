-- Actual world-season budgets, old opt-out state and exact Save round-trip.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Supply=require "scripts.kalduzh_settlement_supply"
local Reserve=require "scripts.kalduzh_reserve"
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
local function get(seed,kind,slot)
    return assert(Slots.create_from_preview(slot,assert(Slots.preview_kalduzh_world(seed,kind))))
end
local function season(w,num)
    for _=1,num do
        local r=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,r)
        w.rng_states.biosphere=r:get_state()
    end
end
local function storage(w)
    local s=assert(Supply.status(w))
    local q=assert(s.storage)
    assert(near(q.deposited,q.used+q.spoiled+q.available))
    return q,s
end
local w=get(15050,"subglacial",2)
-- Older reserve-only worlds did not have work groups or civic founders.
-- Keep the measured legacy y60 trajectory invariant as the new society
-- intentionally changes the same new world's wild population and food.
w.planet.kalduzh_origin.supply_work.practice=nil
local ambient_only=copy(w)
ambient_only.planet.kalduzh_origin.supply_work=nil
season(w,93)
assert(near(storage(w).available,.026))
season(w,6)
assert(near(storage(w).available,.026))
season(w,1)
assert(near(storage(w).available,.013))
season(w,1)
local expired,paid=storage(w)
assert(expired.available==0 and near(expired.spoiled,.026) and expired.used==0)
assert(paid.paid==2 and near(paid.reserve,.026) and not paid.renewal)
season(w,138)
local planned,s=storage(w)
assert(s.renewal.year==60 and s.renewal.season==3 and s.renewal.region_id==2)
assert(s.first.year==23 and s.first.season==4 and s.second.year==24 and s.second.season==1)
assert(near(s.renewal.stock_before-s.renewal.stock_after,.013))
assert(near(planned.deposited,.039) and planned.renewals==1 and near(planned.available,.013) and planned.used==0)
assert(Slots.save(2,w))
local resumed=assert(Slots.load(2))
local no_food=assert(Slots.load(2))
local ro=no_food.planet.kalduzh_origin.supply_work.perishable
ro.spoiled=ro.spoiled+ro.lots[1].remaining
ro.lots={} -- paired control alters only the availability of the saved reserve, not ambient food
local old_only=assert(Slots.load(2))
old_only.planet.kalduzh_origin.supply_work.perishable=nil
local before=w.planet.kalduzh_origin.deep_precursor.population
season(w,1); season(resumed,1); season(no_food,1); season(old_only,1)
season(ambient_only,239)
local before_unassisted=ambient_only.planet.kalduzh_origin.deep_precursor.population
season(ambient_only,1)
assert(ambient_only.planet.kalduzh_origin.deep_precursor.population<before_unassisted) -- natural deficit even without any past deposit
assert(equal(w,resumed) and not Supply.status(old_only).storage)
local after=storage(w)
local u=after.first_use
assert(u and u.region_id==2 and u.year==60 and u.season==4 and u.native_growth<0)
assert(u.amount>0 and near(u.amount,u.native_deficit) and near(after.used,u.amount) and near(u.assisted_growth,0))
assert(near(after.available,.013-u.amount))
local o=w.planet.kalduzh_origin
local air=no_food.planet.kalduzh_origin
assert(near(o.deep_precursor.population,before))
assert(near(air.deep_precursor.population-before,u.native_growth))
assert(near(o.dark_mats.stock,air.dark_mats.stock)) -- reserve is separate from fresh local intake
assert(near(o.deep_precursor.last_consumed-air.deep_precursor.last_consumed,u.amount))
assert(equal(o.dark_mats_target,air.dark_mats_target))
local tmp=copy(w)
Reserve.begin(tmp,4); Reserve.begin(tmp,1) -- no clock/phase match after last autumn tick
assert(equal(w,tmp))
season(w,80)
local used=storage(w)
assert(used.available==0 and used.renewals==1 and near(used.deposited,.039))
assert(near(used.first_use.amount,u.amount) and used.last_use.year==62 and used.last_use.season==2)
print(("PASS natural deep r2 y60s4 ration %.10f; biomass delta %.10f -> %.10f; used %.10f, spoiled %.10f; paired ambient and no-stock controls"):
    format(u.amount,u.native_growth,u.assisted_growth,used.used,used.spoiled))

local tidal=get(1152019,"tidal",3)
season(tidal,9)
assert(near(storage(tidal).available,.013))
season(tidal,1)
local stock=storage(tidal)
assert(stock.available==0 and near(stock.spoiled,.026) and stock.used==0)
files[root.."/eon_world_3"]=nil
files[root.."/eon_world_3_backup"]=nil
local weak=get(15495,"subglacial",3)
season(weak,240)
local q=storage(weak)
assert(q.deposited==0 and q.used==0 and q.spoiled==0)
print("PASS tidal reserve expiry, no claimed tidal feeding, weak 15495 carries no food")
