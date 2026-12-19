local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Supply=require "scripts.kalduzh_settlement_supply"
local function near(a,b) assert(math.abs(a-b)<1e-10,tostring(a).." vs "..tostring(b)) end
local function equal(a,b)
    assert(type(a)==type(b))
    if type(a)~="table" then assert(a==b);return end
    for k,v in pairs(a) do equal(v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil) end
end
local function season(w)
    local r=E.RNG.for_biosphere(w)
    E.Biosphere.season_step(w,r)
    w.rng_states.biosphere=r:get_state()
    if w.creator.pending then
        local pending=w.creator.pending
        assert(E.Creator.choose(w,pending.id,"observe"))
        E.Chronicle.collect(w)
    end
end
local function fresh(seed,kind,slot)
    local ticket,card=Slots.preview_kalduzh_world(seed,kind)
    assert(ticket and card.seed==seed and card.preview.kalduzh_origin.kind==kind)
    return assert(Slots.create_from_preview(slot,ticket))
end
local function reload(w,slot)
    assert(Slots.save(slot,w))
    local r=assert(Slots.load(slot))
    equal(Supply.status(w),Supply.status(r))
    return r
end
local function initial_legacy()
    local old=assert(E.Save.load("k2_old_two_portions"))
    local s=assert(Supply.status(old))
    assert(s.paid==2 and math.abs(s.reserve-.026)<1e-10 and not s.storage)
    for _=1,10 do season(old) end
    equal(s,Supply.status(old))
    assert(old.planet.kalduzh_origin.supply_work.perishable==nil)
    print("EON K2 CACHE NATIVE LEGACY PASS previous build two exact receipts unchanged")
end
local function tide()
    local w=fresh(1152019,"tidal",2)
    for _=1,8 do season(w) end
    local s=assert(Supply.status(w))
    assert(s.region_id==12 and s.paid==2 and s.storage.used==0 and s.storage.spoiled==0)
    near(s.storage.available,.026)
    w=reload(w,2);season(w)
    s=assert(Supply.status(w))
    near(s.storage.available,.013);near(s.storage.spoiled,.013)
    w=reload(w,2);season(w)
    s=assert(Supply.status(w))
    near(s.storage.available,0);near(s.storage.spoiled,.026)
    assert(s.storage.renewals==0 and s.storage.used==0)
    print("EON K2 CACHE NATIVE TIDAL PASS seed=1152019 r12 spoiled=.026 no_feed")
end
local function deep()
    local w=fresh(15050,"subglacial",3)
    for _=1,238 do season(w) end -- 59 complete years, spring/summer of year 60
    local s=assert(Supply.status(w))
    assert(s.paid==2 and not s.renewal and s.storage.renewals==0 and s.storage.used==0)
    near(s.storage.available,0);near(s.storage.spoiled,.026)
    season(w)
    s=assert(Supply.status(w))
    assert(s.renewal.year==60 and s.renewal.season==3 and s.renewal.region_id==2
        and s.storage.renewals==1 and not s.storage.first_use)
    near(s.renewal.stock_before-s.renewal.stock_after,.013)
    near(s.storage.available,.013);near(s.storage.deposited,.039)
    w=reload(w,3)
    local c=w.planet.kalduzh_origin.deep_precursor
    local before=c.population
    season(w)
    s=assert(Supply.status(w))
    local d=assert(s.storage.first_use)
    assert(d.year==60 and d.season==4 and d.region_id==2)
    assert(d.amount>0 and d.native_growth<0)
    near(d.assisted_growth,0)
    near(c.population-before,d.assisted_growth)
    near(c.last_consumed,d.native_intake+d.amount)
    assert(not w.creator.kalduzh_capture)
    near(s.storage.available+d.amount,.013)
    print(("EON K2 CACHE NATIVE DEEP first=60:4 ambient=%.10f eaten=%.10f natural_loss=%.10f assisted=%.10f remaining=%.10f"):
        format(d.ambient_before,d.amount,d.native_growth,d.assisted_growth,s.storage.available))
    local resumed=reload(w,3)
    for _=1,12 do season(w);season(resumed) end
    local fin=assert(Supply.status(w))
    equal(fin,Supply.status(resumed))
    equal(w.planet.kalduzh_origin.deep_precursor,resumed.planet.kalduzh_origin.deep_precursor)
    assert(fin.storage.renewals==1 and fin.storage.available==0 and fin.storage.used>0)
    near(fin.storage.deposited,fin.storage.spoiled+fin.storage.used+fin.storage.available)
    print(("EON K2 CACHE NATIVE DEEP FINAL used=%.10f spoiled=%.10f available=%.10f"):format(
        fin.storage.used,fin.storage.spoiled,fin.storage.available))
end
return function()
    if os.getenv("EON_K2_CHECK_OLD_NATIVE")=="1" then initial_legacy() end
    tide()
    deep()
end

