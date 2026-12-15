-- Uses the real generator and revision-2 save codec, with an in-memory sys adapter.
local E = require "scripts.eon"
local Slots = require "scripts.world_slots"
local Timeline = require "tests.homeworld_timeline"
local function copy(t)
    if type(t)~="table" then return t end
    local x={};for k,v in pairs(t) do x[k]=copy(v) end;return x
end
local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
local function path(s) return tmp.."/"..s end
local files,writes={},{}
local wrong_readback=false
sys={
    get_save_file=function(_,s)return path(s) end,
    load=function(p)return copy(files[p] or {}) end,
    save=function(p,w)
        writes[#writes+1]=p
        files[p]=copy(wrong_readback and files[path("eon_world")] or w)
        return true
    end
}
assert(Slots.save(1,E.WorldGen.generate(99257)))
files[path("active_world")]={index=1}
local old=files[path("eon_world")].meta.integrity_checksum
writes={}

local examined
local function candidate(seed,kind)
    return Slots.preview_new_world(seed,function(s,map)
        local result=Timeline.inspect_map(s,map)[kind]
        if not result then return false end
        examined=map.regions[result.site].elevation
        map.regions[result.site].elevation=-99 -- checker cannot alter held world
        return true
    end)
end
local ticket,card=candidate(1152019,"tidal")
assert(ticket and card.seed==1152019 and card.year==0)
assert(#writes==0 and Slots.active()==1)
assert(not Slots.create_from_preview(1,ticket))
local starting_height=card.preview.regions[12].elevation
assert(starting_height==examined)
card.preview.regions[12].elevation=-99 -- UI cannot alter held world
local world=assert(Slots.create_from_preview(2,ticket))
assert(world.planet.map.regions[12].elevation==starting_height and world.meta.seed==1152019)
assert(#writes==1 and writes[1]==path("eon_world_2"))
assert(not Slots.create_from_preview(3,ticket) and #writes==1)
assert(Slots.active()==1 and files[path("eon_world")].meta.integrity_checksum==old)

-- An unreadable/empty physical backup is not a free slot, even if sys.load gives {}.
local backup=path("eon_world_3_backup")
assert(io.open(backup,"wb")):close()
local denied=candidate(15050,"subglacial")
local _,why=Slots.create_from_preview(3,denied)
assert(why=="new_world_slot_not_empty" and #writes==1)
assert(os.remove(backup))

local recovered_slot=candidate(15050,"subglacial")
assert(not Slots.create_from_preview(2,recovered_slot) and #writes==1)
local stale=candidate(15050,"subglacial")
assert(not candidate(3874973,"subglacial"))
assert(not Slots.create_from_preview(3,stale) and #writes==1)

wrong_readback=true
local mistaken=candidate(15050,"subglacial")
local _,mismatch=Slots.create_from_preview(3,mistaken)
assert(mismatch=="new_world_readback_mismatch" and #writes==2)
assert(writes[2]==path("eon_world_3") and Slots.active()==1)
assert(files[path("eon_world")].meta.integrity_checksum==old)
print("PASS K2 same world from preview, empty inactive slot only, actual checksum, mismatch and old save protected")

-- Only newly screened subglacial slots include the confined stock.
-- Reading an old marker never manufactures a producer retroactively.
wrong_readback=false
files[path("eon_world_3")]=nil
local origin_ticket,origin_card=Slots.preview_kalduzh_world(15050,"subglacial")
assert(origin_ticket and origin_card.preview.kalduzh_origin.site==2)
local tagged=assert(Slots.create_from_preview(3,origin_ticket))
local normal=E.WorldGen.generate(15050)
local mats=assert(tagged.planet.kalduzh_origin.dark_mats)
assert(mats.region_id==2 and tagged.planet.kalduzh_origin.shelter==3)
assert(mats.current_flux>=.30 and mats.source.salts>=.24 and mats.source.salts<=.66)
assert(mats.current_flux==mats.source.deep_heat*mats.source.substrate)
assert(mats.stock>0 and mats.stock<mats.capacity and mats.capacity<=3)
assert(#tagged.planet.biosphere.species==8 and not tagged.civilization.societies[1])
local function equal(a,b,path)
    assert(type(a)==type(b),path)
    if type(a)~="table" then assert(a==b,path); return end
    for k,v in pairs(a) do equal(v,b[k],path.."."..tostring(k)) end
    for k in pairs(b) do assert(a[k]~=nil,path.."."..tostring(k)) end
end
local dormant,bare=copy(tagged),copy(tagged)
dormant.planet.kalduzh_origin.dark_mats.current_flux=0
bare.planet.kalduzh_origin.dark_mats=nil
assert(E.Save.save(bare,"legacy_ice_marker"))
bare=assert(E.Save.load("legacy_ice_marker"))
local initial=mats.stock
local rng_a,rng_b,rng_c,rng_d=E.RNG.for_biosphere(tagged),E.RNG.for_biosphere(dormant),
    E.RNG.for_biosphere(bare),E.RNG.for_biosphere(normal)
for _=1,8 do
    E.Biosphere.step(tagged,rng_a)
    E.Biosphere.step(dormant,rng_b)
    E.Biosphere.step(bare,rng_c)
    E.Biosphere.step(normal,rng_d)
end
assert(mats.stock>initial and mats.stock<mats.capacity)
assert(dormant.planet.kalduzh_origin.dark_mats.stock<initial)
assert(not bare.planet.kalduzh_origin.dark_mats)
assert(rng_a:get_state()==rng_b:get_state() and rng_a:get_state()==rng_c:get_state()
    and rng_a:get_state()==rng_d:get_state())
local saved_a=copy(tagged)
saved_a.planet.kalduzh_origin=nil
equal(saved_a,normal,"surface unchanged")
bare.planet.kalduzh_origin=nil
equal(bare,normal,"old marker unchanged")
local fed_after_eight=mats.stock
assert(Slots.save(3,tagged))
local reloaded=assert(Slots.load(3))
equal(tagged,reloaded,"native-format initial readback")
local function next_year(w)
    local r=E.RNG.for_biosphere(w)
    E.Biosphere.step(w,r)
    w.rng_states.biosphere=r:get_state()
end
next_year(tagged); next_year(reloaded)
equal(tagged,reloaded,"reloaded next year")
local lit,dark=copy(tagged),copy(tagged)
dark.planet.climate.orbit=nil
dark.planet.climate.insolation=0
next_year(lit); next_year(dark)
equal(lit.planet.kalduzh_origin.dark_mats,dark.planet.kalduzh_origin.dark_mats,"stock grows independently of light")
local Model=require "scripts.kalduzh_homeworld_scenario"
local fresh_map=E.WorldGen.generate(15050).planet.map
local source=Model.profile(15050)
assert(Timeline.inspect_map(15050,fresh_map,source).subglacial.site==2)
local cutoff=copy(source)
cutoff.substrate=0
assert(not Timeline.inspect_map(15050,fresh_map,cutoff).subglacial,
    "heat and liquid water without substrate are not a resource source")
local function site_facts(profile)
    for _,site in ipairs(Model.project(fresh_map,profile,
        {id="test:tick:0",surface_delta=.045,exchange_scale=.91})) do
        if site.region_id==2 and site.subglacial then
            local facts={}
            for _,f in ipairs(site.subglacial) do facts[f.key]=f.value end
            return facts
        end
    end
end
local with,without=site_facts(source),site_facts(cutoff)
assert(with.energy and not without.energy and with.ice_overhead and with.liquid and with.chemistry)
with.energy,without.energy=nil,nil
equal(with,without,"loss of substrate alone blocks the route")
assert(not Slots.preview_kalduzh_world(1152019,"subglacial"))
assert(Slots.active()==1 and files[path("eon_world")].meta.integrity_checksum==old)
print(("PASS dark mats, site=2 stock %.5f -> %.5f; cutoff %.5f, save/reload; unchanged surface"):format(
    initial,fed_after_eight,dormant.planet.kalduzh_origin.dark_mats.stock))
