-- The menu transaction from two independent loads of one natural world.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local UI=require "scripts.k2_reserve_action"
local path=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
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
sys={get_save_file=function(_,name) return path.."/"..name end,
    save=function(p,w) files[p]=copy(w);return true end,
    load=function(p) return copy(files[p] or {}) end}
local function save(w,name) return E.Save.save(w,name) end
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
local r=2
local w=get(15050,2)
assert(not UI.read(w,r))
step(w,200)
local offer=assert(UI.read(w,r))
assert(offer.region_id==r and offer.measured_year==50 and offer.measured_season==4 and not UI.read(w,r+1))
assert(Slots.save(2,w))
local a,b,quiet=assert(Slots.load(2)),assert(Slots.load(2)),assert(Slots.load(2))
local unchanged=copy(a)
local n=0
local function refuse() n=n+1;return false end
local function throws() n=n+1;error("test save failure") end
assert(select(2,UI.commit(a,r+1,offer.choice_id,"use",refuse))=="stale_choice" and n==0)
assert(select(2,UI.commit(a,r,offer.choice_id..":wrong","use",refuse))=="stale_choice" and n==0)
assert(select(2,UI.commit(a,r,offer.choice_id,"use",refuse))=="save_failed" and n==1 and equal(a,unchanged))
assert(select(2,UI.commit(a,r,offer.choice_id,"use",throws))=="save_failed" and n==2 and equal(a,unchanged))
assert(UI.commit(a,r,offer.choice_id,"use",function() return save(a,"k2-ui-use") end))
assert(UI.commit(b,r,offer.choice_id,"hold",function() return save(b,"k2-ui-hold") end))
local after,wait=UI.read(a,r)
assert(not after and wait.status=="queued" and not wait.applied and wait.choice=="use")
assert(not UI.commit(a,r,offer.choice_id,"hold",refuse) and n==2)
assert(equal(a.planet,unchanged.planet) and equal(a.civilization,unchanged.civilization)
    and a.creator.influence==unchanged.creator.influence and a.meta.year==unchanged.meta.year)
a,b=assert(E.Save.load("k2-ui-use")),assert(E.Save.load("k2-ui-hold"))
step(a,1);step(b,1);step(quiet,1)
local _,spent=UI.read(a,r)
local _,retained=UI.read(b,r)
assert(spent.status=="resolved" and retained.status=="resolved")
local u,h=spent.applied,retained.applied
assert(u.year==51 and u.season==1 and h.year==u.year and h.season==u.season)
assert(near(u.local_amount,h.local_amount) and near(u.requested,h.requested))
assert(near(u.reserve_used,.007) and u.reserve_left==0 and near(h.reserve_used,0) and near(h.reserve_left,.007))
assert(not quiet.creator.k2_reserve_intent and near(quiet.civilization.settlements[1].food_security,b.civilization.settlements[1].food_security))
assert(save(a,"k2-ui-used") and equal(a,assert(E.Save.load("k2-ui-used"))))
assert(save(b,"k2-ui-held") and equal(b,assert(E.Save.load("k2-ui-held"))))
-- A failed follow-up write also leaves a previous immutable receipt intact.
local later=assert(UI.read(b,r))
assert(later.choice_id~=offer.choice_id)
assert(select(2,UI.commit(b,r,later.choice_id,"use",refuse))=="save_failed")
assert(b.creator.k2_reserve_intent==retained)
print(("PASS menu from seed 15050 r2: no echo, matching ordinary intake; spend %.5f%% vs hold/no-click %.5f%%; save failures and stale or repeated clicks rejected."):format(
    100*u.covered/u.requested,100*h.covered/h.requested))
