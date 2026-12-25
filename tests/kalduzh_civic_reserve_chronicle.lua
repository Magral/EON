-- Actual world timeline; no chapter from intention or zero transfer.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Civ=require "scripts.civilization"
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
local function check(w)
    local record
    for _,e in ipairs(w.chronicle.entries) do
        if e.kind=="k2_civic_reserve_used" then
            assert(not record);record=e
        end
    end
    return record
end
local function use(w,option)
    local offer=assert(Civ.k2_reserve_offer(w))
    assert(Civ.choose_k2_reserve(w,offer.choice_id,option))
end
local function fact(w) return w.planet.kalduzh_origin.civic_reserve_first_use end
local function save(w)
    assert(E.Save.save(w,"k2_chronicle_fixture"))
    return assert(E.Save.load("k2_chronicle_fixture"))
end
local w=assert(Slots.create_from_preview(2,assert(Slots.preview_kalduzh_world(15050,"subglacial"))))
local old=copy(w)
old.planet.kalduzh_origin.supply_work.civic_reserve_enabled=nil
step(w,200)
assert(not fact(w) and not check(w))
local hold,recovery,repeat_use=copy(w),copy(w),copy(w)
use(w,"use");use(hold,"hold");use(recovery,"use");use(repeat_use,"use")
assert(not fact(w) and not check(save(w))) -- merely queued
recovery.planet.kalduzh_origin.dark_mats.stock=.60 -- controlled ample-food next season
repeat_use.planet.kalduzh_origin.dark_mats.stock=.259 -- controlled partly covered shortage
step(w,1);step(hold,4);step(recovery,4);step(repeat_use,1);step(old,204)
local r=fact(w)
assert(r and r.year==51 and r.season==1 and r.region_id==2 and r.spent==.007 and not check(w))
assert(not fact(hold) and not check(hold) and not fact(recovery) and not check(recovery) and not fact(old) and not check(old))
w=save(w)
assert(equal(r,fact(w)) and not check(w))
step(w,3)
local e=assert(check(w))
assert(e.year==51 and e.data.season==1 and e.source=="civilization" and e.region_id==2 and e.society_id==r.society_id)
assert(e.data.spent==r.spent and e.data.requested==r.requested and e.data.local_amount==r.local_amount
    and e.data.covered==r.covered and e.data.reserve_left==r.reserve_left and e.data.settlement_id==r.settlement_id)
local linked
for _,entry in ipairs(w.chronicle.entries) do
    if entry.id==e.related_id then linked=entry end
end
assert(linked and linked.kind=="founding" and linked.region_id==2 and linked.society_id==e.society_id)
local page=E.Chronicle.page(w,0,"civilization",30)
local seen
for _,entry in ipairs(page) do if entry.id==e.id then seen=true end end
assert(seen and assert(check(save(w))).id==e.id)
step(w,12)
assert(assert(check(w)).id==e.id)
local first=copy(fact(repeat_use))
assert(first and first.spent>0 and first.spent<.007)
use(repeat_use,"use")
step(repeat_use,1)
local second=repeat_use.creator.k2_reserve_intent.applied
assert(second.reserve_used>0 and second.season==2 and equal(first,fact(repeat_use)))
step(repeat_use,2)
assert(assert(check(repeat_use)).data.spent==first.spent and check(repeat_use).data.season==1)
local corrupt=copy(w)
corrupt.chronicle.entries={}
corrupt.chronicle.cursors.k2_civic=nil
fact(corrupt).reserve_left=.5
E.Chronicle.collect(corrupt)
assert(not check(corrupt))
print(("PASS real civic consumption once r%d y%d:%d used %.3f, coverage %.6f; hold/zero/old no fact, first survives next spend, codec, place"):format(
    e.region_id,e.year,e.data.season,e.data.spent,e.data.covered/e.data.requested))
