-- Real seasonal EON entry point + new experimental Archive slots + Save codec.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Supply=require "scripts.kalduzh_settlement_supply"
local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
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
sys={get_save_file=function(_,name) return tmp.."/"..name end,
    save=function(p,w) files[p]=copy(w); return true end,
    load=function(p) return copy(files[p] or {}) end}
local function get(seed,kind,slot)
    return assert(Slots.create_from_preview(slot,assert(Slots.preview_kalduzh_world(seed,kind))))
end
local function step(w)
    local r=E.RNG.for_biosphere(w)
    E.Biosphere.season_step(w,r)
    w.rng_states.biosphere=r:get_state()
end
local function source(w)
    local o=w.planet.kalduzh_origin
    if o.kind=="subglacial" then return o.dark_mats,"stock" end
    for _,s in ipairs(w.planet.biosphere.species) do
        if s.id=="cyanobacteria" then return s.populations,o.site end
    end
end
local season=Supply.season
local tracked,history={},{}
local function rejected(w,s,why)
    local before=copy(w)
    local r,reason=season(w,s)
    assert(not r and reason==why and equal(before,w))
end
Supply.season=function(w,s)
    local monitor=tracked[w]
    if not monitor then return season(w,s) end
    local stock,key=source(w)
    local before=stock[key]
    local prior=Supply.status(w)
    local old_target=w.planet.kalduzh_origin.dark_mats_target
    local prior_target=old_target and old_target.stock
    local residence=copy(w.civilization)
    local result=season(w,s)
    assert(equal(residence,w.civilization))
    if not result then
        assert(stock[key]==before and equal(prior,Supply.status(w)))
        return
    end
    history[monitor]=(history[monitor] or 0)+1
    assert(result.year==w.meta.year+1 and result.season==s and result.stock_before==before)
    assert(result.stock_after==stock[key] and math.abs(result.amount-.013)<1e-14)
    assert(math.abs(before-stock[key]-result.amount)<1e-12
        and result.stock_after>=(monitor=="tidal" and 1 or .25))
    assert(not old_target or prior_target==old_target.stock)
    rejected(w,s,"already_paid")
    rejected(w,(s%4)+1,"wrong_season")
    local bad=copy(w)
    bad.planet.kalduzh_origin.supply_work.region_id=w.planet.kalduzh_origin.shelter
    rejected(bad,s,"not_enabled")
    if prior.paid==0 then
        local dry=copy(w)
        local origin=dry.planet.kalduzh_origin
        origin.supply_work.paid,origin.supply_work.reserve,origin.supply_work.first=0,0,nil
        local f,k=source(dry)
        f[k]=monitor=="tidal" and 1.005 or .255
        rejected(dry,s,"retain_floor")
        if old_target then
            local no_trip=copy(w)
            local o=no_trip.planet.kalduzh_origin
            o.supply_work.paid,o.supply_work.reserve,o.supply_work.first=0,0,nil
            o.deep_dispersal.sustained=nil
            rejected(no_trip,s,"source_unavailable")
            o.deep_dispersal=copy(w.planet.kalduzh_origin.deep_dispersal)
            o.deep_dispersal.population=0
            rejected(no_trip,s,"source_unavailable")
        end
    end
    result.stock_before=-11 -- caller does not receive a reference to the saved receipt
end
local function pair(seed,kind,slot,expected_site)
    local w=get(seed,kind,slot)
    assert(Supply.status(w).paid==0)
    rejected(w,1,"wrong_season")
    tracked[w]=kind
    local finished
    for i=1,320 do
        step(w)
        local r=assert(Supply.status(w))
        if r.paid==1 and not finished then
            assert(Slots.save(slot,w))
            local resumed=assert(Slots.load(slot))
            assert(equal(r,Supply.status(resumed)))
            step(w); step(resumed)
            assert(equal(w,resumed))
            tracked[resumed]=kind
            w=resumed
            finished=true
        elseif r.paid==2 then break end
    end
    local r=assert(Supply.status(w))
    assert(r.kind==kind and r.region_id==expected_site and r.paid==2 and math.abs(r.reserve-.026)<1e-14)
    assert(r.second.year*4+r.second.season>r.first.year*4+r.first.season)
    assert(history[kind]==2 and finished)
    local legacy=copy(w)
    legacy.planet.kalduzh_origin.supply_work=nil
    assert(E.Save.save(legacy,"legacy_supply"))
    local old=assert(E.Save.load("legacy_supply"))
    for _=1,8 do step(old) end
    assert(not Supply.status(old))
    print(("PASS %s r%d %s %.8f -> %.8f in %d:%d and %d:%d; budget=%.3f"):
        format(kind,expected_site,r.first.source_id,r.first.stock_before,r.first.stock_after,
            r.first.year,r.first.season,r.second.year,r.second.season,r.reserve))
end
pair(1152019,"tidal",2,12)
pair(15050,"subglacial",3,2)
files[tmp.."/eon_world_3"]=nil
files[tmp.."/eon_world_3_backup"]=nil
local weak=get(15495,"subglacial",3)
for _=1,240 do step(weak) end
assert(Supply.status(weak).paid==0)
print("PASS weak 15495 carries no ration, no donor/adult created")
