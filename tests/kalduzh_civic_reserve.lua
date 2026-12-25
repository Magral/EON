-- Actual generated world, exact reserve debit, two independent saved-world
-- continuations and a legacy world which was never allowed to build the store.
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
local function town(w) return w.civilization.settlements[1] end
local function reserve(w) return town(w).k2_local.choice_reserve end
local function mats(w) return w.planet.kalduzh_origin.dark_mats.stock end
local w=get(15050,2)
local legacy=copy(w)
legacy.planet.kalduzh_origin.supply_work.civic_reserve_enabled=nil
step(w,193)
assert(not reserve(w).deposit and not Civ.k2_reserve_offer(w))
step(w,1)
local deposit=reserve(w).deposit
assert(deposit and deposit.year==49 and deposit.season==2 and deposit.region_id==2)
assert(near(deposit.stock_before-deposit.stock_after,.008) and near(deposit.work,.001))
assert(near(reserve(w).left,.007) and near(mats(w),deposit.stock_after))
assert(deposit.expires==206 and not Civ.k2_reserve_offer(w))
step(w,5)
assert(not Civ.k2_reserve_offer(w))
step(w,1)
local menu=assert(Civ.k2_reserve_offer(w))
assert(menu.region_id==2 and menu.measured_year==50 and menu.measured_season==4 and menu.due==201)
assert(menu.expires_year==52 and menu.expires_season==2 and near(menu.available,.007))
assert(near(menu.current_local,town(w).k2_local.last_upkeep.amount) and menu.current_local<menu.required)
local exact=copy(w)
local _,reason=Civ.choose_k2_reserve(w,menu.choice_id..":wrong","use")
assert(reason=="stale_choice" and equal(w,exact))
assert(Slots.save(2,w))
local use=assert(Slots.load(2))
local hold=assert(Slots.load(2))
local quiet=assert(Slots.load(2))
local recovered=assert(Slots.load(2))
assert(Civ.choose_k2_reserve(use,menu.choice_id,"use"))
assert(not Civ.choose_k2_reserve(use,menu.choice_id,"hold"))
assert(equal(use.planet,w.planet) and equal(use.civilization,w.civilization))
assert(Civ.choose_k2_reserve(hold,menu.choice_id,"hold"))
assert(Civ.choose_k2_reserve(recovered,menu.choice_id,"use"))
-- Controlled recovery: verifies that a queued choice cannot spend in the
-- absence of an actual next-season deficit. Not the natural comparison.
recovered.planet.kalduzh_origin.dark_mats.stock=.60
assert(E.Save.save(use,"reserve_intent"))
local resumed=assert(E.Save.load("reserve_intent"))
step(use,1);step(resumed,1);step(hold,1);step(quiet,1);step(recovered,1)
assert(equal(use,resumed))
local u=use.creator.k2_reserve_intent.applied
local h=hold.creator.k2_reserve_intent.applied
assert(u.year==51 and u.season==1 and h.year==51 and h.season==1 and near(u.local_amount,h.local_amount))
assert(near(mats(use),mats(hold)) and near(town(use).k2_local.last_upkeep.amount,town(hold).k2_local.last_upkeep.amount))
assert(near(u.reserve_used,.007) and u.reserve_left==0 and near(h.reserve_used,0) and near(h.reserve_left,.007))
assert(near(town(use).food_security,(u.local_amount+.007)/u.requested) and town(use).food_security<1)
assert(near(town(hold).food_security,h.local_amount/h.requested) and town(hold).population==town(use).population)
assert(near(town(quiet).food_security,town(hold).food_security) and near(reserve(quiet).left,.007))
assert(not quiet.creator.k2_reserve_intent)
assert(near(recovered.creator.k2_reserve_intent.applied.reserve_used,0) and near(reserve(recovered).left,.007))
-- No reserve on an earlier experimental slot, and normal food would be
-- short even on the same naturally evolved world without the new deposit.
step(legacy,201)
assert(not reserve(legacy) and town(legacy).food_security<1 and not Civ.k2_reserve_offer(legacy))
assert(not Civ.choose_k2_reserve(hold,menu.choice_id,"use"))
assert(Civ.k2_reserve_offer(hold).choice_id~=menu.choice_id)
step(hold,4)
assert(near(reserve(hold).left,.007))
step(hold,1)
assert(reserve(hold).left==0 and near(reserve(hold).spoiled,.007) and not Civ.k2_reserve_offer(hold))
assert(near(reserve(use).spent,.007) and reserve(use).spoiled==0)
assert(Slots.save(2,use) and equal(use,assert(Slots.load(2))))
local shore=get(1152019,3,"tidal")
step(shore,240)
assert(not reserve(shore) and not Civ.k2_reserve_offer(shore))
print(("PASS natural civic choice 15050:r2 after %d:%d, local %.10f; hold %.6f%% vs spend %.6f%%; reserve %.3f, expires %d:%d; exact Save and old/no-choice controls"):format(
    menu.measured_year,menu.measured_season,u.local_amount,h.local_amount/h.requested*100,u.covered/u.requested*100,u.reserve_used,
    menu.expires_year,menu.expires_season))
