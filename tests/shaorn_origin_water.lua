-- Real v6 map, exact optional WorldSlots, live ordinary season entry point.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Water=E.ShaornWater
local function copy(t)
    if type(t)~="table" then return t end
    local a={}
    for k,v in pairs(t) do a[k]=copy(v) end
    return a
end
local function same(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
if not sys or not sys.get_save_file then
    local root=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,name) return root.."/"..name end,
        save=function(p,w) files[p]=copy(w);return true end,load=function(p) return copy(files[p] or {}) end}
end
local function step(w)
    local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r)
    w.rng_states.biosphere=r:get_state()
end

local geometry_only=E.WorldGen.generate(1047290)
local old=copy(geometry_only)
assert(select(2,Water.inspect(geometry_only))=="no_compatible_water_geometry" and same(old,geometry_only))
local hot=E.WorldGen.generate(47232779)
assert(select(2,Water.inspect(hot))=="thermal_preflight")
local incomplete=E.WorldGen.generate(3874973)
incomplete.planet.map.regions[52].climate_mean_moisture=nil
assert(select(2,Water.inspect(incomplete))=="unknown_inputs")
local weak=E.WorldGen.generate(3874973)
weak.planet.map.regions[52].elevation=weak.planet.map.regions[36].elevation+.03
weak.planet.map.regions[52].climate_mean_moisture=.53
assert(select(2,Water.inspect(weak))=="local_inventory_below_floor")
assert(not Slots.preview_shaorn_world(1047290))
assert(select(2,Slots.preview_shaorn_world(47232779))=="shaorn_thermal_preflight")
local function run(seed,slot,h,p,c,phases)
    local baseline=E.WorldGen.generate(seed)
    local baseline_before=copy(baseline)
    local q=assert(Water.inspect(baseline))
    assert(same(baseline,baseline_before) and same(q,Water.inspect(baseline)))
    assert(q.home_id==h and q.pan_id==p and q.catchment_id==c)
    local dry=copy(baseline)
    for _,water in ipairs({0,.001}) do
        dry.planet.profile.water_inventory=water
        assert(select(2,Water.inspect(dry))=="local_inventory_below_floor")
        assert(not Water.enable(dry) and not Water.status(dry))
    end
    local ticket,card=Slots.preview_shaorn_world(seed)
    assert(ticket)
    local shown=card.preview.shaorn_origin
    assert(shown and shown.potable.amount==q.fresh_start and shown.raw.amount==q.saline_start)
    shown.potable.amount=99;shown.raw.region_id=h
    local w=assert(Slots.create_from_preview(slot,ticket))
    assert(not Slots.create_from_preview(slot,ticket))
    local init=assert(Water.status(w))
    assert(init.kind=="salt_pan" and init.home_id==h and init.pan_id==p and init.catchment_id==c)
    assert(init.potable.class=="potable" and init.potable.amount==q.fresh_start and init.potable.region_id==h)
    assert(init.raw.class=="raw_saline" and init.raw.amount==q.saline_start and init.raw.region_id==p)
    assert(not init.last and not Water.status(baseline))
    assert(same(w.planet.map,baseline.planet.map) and same(w.rng_states,baseline.rng_states))
    local view=Water.status(w);view.potable.amount=-1
    assert(Water.status(w).potable.amount==q.fresh_start)
    local interrupted=copy(w)
    interrupted.planet.map.regions[h].neighbors={}
    local older=copy(w);older.planet.shaorn_origin=nil
    assert(not Water.season(w,1) and not Water.status(w).last)
    local last
    for i=1,4 do
        step(w);step(older)
        local a=Water.status(w)
        local o=a.last
        assert(o.tick==i and o.year==1 and o.season==i and o.phase==phases[i])
        assert(o.home_temperature==w.planet.map.regions[h].temperature and o.pan_temperature==w.planet.map.regions[p].temperature)
        assert(o.fresh_before==(last and last.fresh_after or init.potable.amount) and o.fresh_after==a.potable.amount)
        assert(o.raw_before==(last and last.raw_after or init.raw.amount) and o.raw_after==a.raw.amount)
        assert(o.fresh_before>o.fresh_after and o.fresh_after>0 and o.raw_before>o.raw_after and o.raw_after>0)
        local stripped=copy(w);stripped.planet.shaorn_origin=nil
        assert(same(stripped,older))
        assert(not Water.enable(older))
        assert(Slots.save(slot,w))
        local reload=assert(Slots.load(slot))
        assert(same(reload,w))
        w=reload
        last=o
        assert(not Water.season(w,i) and same(Water.status(w).last,o))
    end
    step(interrupted)
    assert(Water.status(interrupted).last.phase=="closed_edge")
    print(("SHAORN WATER PASS %d, shelf %d, pan %d, feed %d, %s; potable %.8f -> %.8f; saline %.8f -> %.8f"):format(
        seed,h,p,c,table.concat(phases,","),init.potable.amount,last.fresh_after,init.raw.amount,last.raw_after))
end
run(3874973,2,36,35,52,{"closed_heat","closed_heat","closed_heat","open_cooling"})
run(47128050,3,21,20,5,{"open_cooling","open_cooling","open_cooling","open_cooling"})
