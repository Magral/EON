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
local origin=tagged.planet.kalduzh_origin
local mats,precursor=assert(origin.dark_mats),assert(origin.deep_precursor)
assert(mats.region_id==2 and precursor.region_id==2 and origin.shelter==3)
assert(precursor.id=="kalduzh_deep_precursor" and precursor.population==.12 and precursor.last_consumed==0)
assert(mats.current_flux>=.30 and mats.source.salts>=.24 and mats.source.salts<=.66)
assert(mats.current_flux==mats.source.deep_heat*mats.source.substrate)
assert(mats.stock>0 and mats.stock<mats.capacity and mats.capacity<=3)
assert(#tagged.planet.biosphere.species==8 and not tagged.civilization.societies[1]
    and not tagged.creator.pending)
local function equal(a,b,path)
    assert(type(a)==type(b),path)
    if type(a)~="table" then assert(a==b,path); return end
    for k,v in pairs(a) do equal(v,b[k],path.."."..tostring(k)) end
    for k in pairs(b) do assert(a[k]~=nil,path.."."..tostring(k)) end
end
local dormant,bare,mats_only=copy(tagged),copy(tagged),copy(tagged)
dormant.planet.kalduzh_origin.dark_mats.current_flux=0
mats_only.planet.kalduzh_origin.deep_precursor=nil
bare.planet.kalduzh_origin.dark_mats=nil
bare.planet.kalduzh_origin.deep_precursor=nil
assert(E.Save.save(bare,"legacy_ice_marker"))
bare=assert(E.Save.load("legacy_ice_marker"))
assert(E.Save.save(mats_only,"legacy_mats_only"))
mats_only=assert(E.Save.load("legacy_mats_only"))
local function step(w,season)
    local r=E.RNG.for_biosphere(w)
    if season then E.Biosphere.season_step(w,r) else E.Biosphere.step(w,r) end
    w.rng_states.biosphere=r:get_state()
end

-- Compare the same season with and without grazing. There are no other
-- differences to the local mats stock, so the exact debit is observable.
local grazed,ungrazed=copy(tagged),copy(mats_only)
step(grazed,true); step(ungrazed,true)
local fed=grazed.planet.kalduzh_origin
local alone=ungrazed.planet.kalduzh_origin
assert(fed.deep_precursor.last_consumed>0)
assert(math.abs((alone.dark_mats.stock-fed.dark_mats.stock)-fed.deep_precursor.last_consumed)<1e-12)
assert(fed.deep_precursor.population-precursor.population<=.54*fed.deep_precursor.last_consumed)

local initial,p_initial=mats.stock,precursor.population
for _=1,8 do
    step(tagged); step(dormant); step(bare); step(mats_only); step(normal)
end
assert(mats.stock>initial and mats.stock<mats.capacity and precursor.population>p_initial)
assert(dormant.planet.kalduzh_origin.dark_mats.stock<initial)
assert(not bare.planet.kalduzh_origin.dark_mats and not bare.planet.kalduzh_origin.deep_precursor)
assert(mats_only.planet.kalduzh_origin.dark_mats.stock>mats.stock
    and not mats_only.planet.kalduzh_origin.deep_precursor)
for _,state in ipairs({tagged,dormant,bare,mats_only}) do
    local surface=copy(state)
    surface.planet.kalduzh_origin=nil
    equal(surface,normal,"ordinary biosphere, societies, Creator and RNG unchanged")
end
local fed_after_eight,p_fed_eight=mats.stock,precursor.population
local cutoff_after_eight=dormant.planet.kalduzh_origin.dark_mats.stock
assert(Slots.save(3,tagged))
local reloaded=assert(Slots.load(3))
equal(tagged,reloaded,"native-format initial readback")
step(tagged); step(reloaded)
equal(tagged,reloaded,"reloaded next year")
local lit,dark=copy(tagged),copy(tagged)
dark.planet.climate.orbit=nil
dark.planet.climate.insolation=0
step(lit); step(dark)
equal(lit.planet.kalduzh_origin,dark.planet.kalduzh_origin,"dark food chain independent of light")
for _=9,25 do step(dormant) end
local depleted=dormant.planet.kalduzh_origin
local p_cutoff_25=depleted.deep_precursor.population
assert(p_cutoff_25<p_initial,"isolated population survives briefly on residual mats, then declines")
for _=26,200 do step(dormant) end
assert(depleted.deep_precursor.population==0 and depleted.deep_precursor.last_consumed==0)
depleted.dark_mats.current_flux=depleted.dark_mats.source.initial_flux
step(dormant)
assert(depleted.deep_precursor.population==0 and depleted.deep_precursor.last_consumed==0,"no spontaneous respawn")

-- Separate blank in-memory slots for two independently screened seeds.
local function new_subglacial(seed)
    files[path("eon_world_3")],files[path("eon_world_3_backup")]=nil,nil
    local ticket,card=Slots.preview_kalduzh_world(seed,"subglacial")
    assert(ticket,card)
    return assert(Slots.create_from_preview(3,ticket))
end
local other=new_subglacial(15159)
assert(other.planet.kalduzh_origin.deep_precursor.region_id==10)
local p_other=other.planet.kalduzh_origin.deep_precursor.population
step(other)
assert(other.planet.kalduzh_origin.deep_precursor.population>p_other)
local weak=new_subglacial(15299)
assert(weak.planet.kalduzh_origin.site==3 and weak.planet.kalduzh_origin.dark_mats.stock<.25)
assert(not weak.planet.kalduzh_origin.deep_precursor)
for _=1,8 do step(weak) end
assert(weak.planet.kalduzh_origin.dark_mats.stock>.25 and not weak.planet.kalduzh_origin.deep_precursor)
print("PASS independently screened seed 15159 grows; marginal 15299 gets mats only and no late spawn")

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
    initial,fed_after_eight,cutoff_after_eight))
print(("PASS deep precursor site 2, %.5f -> %.5f at year 8; cutoff %.5f at year 25; no return from extinction"):format(
    p_initial,p_fed_eight,p_cutoff_25))

-- Direct Creator entry on a genuinely prepared subglacial slot.
local action_world=new_subglacial(15050)
assert(not E.Creator.kalduzh_capture(weak) and not E.Creator.kalduzh_capture(normal))
local ok,why=E.Creator.choose_kalduzh_capture(action_world,"boost_capture")
assert(not ok and why=="insufficient_influence" and not action_world.creator.kalduzh_capture)
for _=1,8 do step(action_world) end
for case=1,3 do
    local denied=copy(action_world)
    local o=denied.planet.kalduzh_origin
    if case==1 then o.deep_precursor.population=0
    elseif case==2 then o.dark_mats.stock=.1
    else o.deep_precursor.region_id=o.shelter end
    local unchanged=copy(denied)
    assert(not E.Creator.kalduzh_capture(denied))
    local _,reason=E.Creator.choose_kalduzh_capture(denied,"boost_capture")
    assert(reason=="capture_unavailable")
    equal(denied,unchanged,"failed viability checks never spend or mutate")
end
local control,unattended=copy(action_world),copy(action_world)
local first=copy(action_world.planet)
local c=action_world.creator
local baseline_spent=c.accounting.spent
local offer=assert(E.Creator.kalduzh_capture(action_world))
assert(offer.region_id==2 and offer.cost==6 and offer.seasons==4)
assert(E.Creator.choose_kalduzh_capture(control,"observe"))
assert(E.Creator.choose_kalduzh_capture(action_world,"boost_capture"))
local r=c.kalduzh_capture
assert(r.region_id==2 and r.year==8 and r.start_season==1 and r.remaining==4)
assert(r.cost==6 and c.influence==r.influence_before-6 and c.accounting.spent==baseline_spent+6)
assert(control.creator.accounting.spent==baseline_spent and control.creator.influence==r.influence_before)
equal(c.pending,control.creator.pending,"ordinary offer unchanged")
equal(action_world.planet,first,"choice does not mint mats or population")
assert(not E.Creator.choose_kalduzh_capture(action_world,"boost_capture"))
assert(c.influence==r.influence_after and c.accounting.spent==baseline_spent+6)
local receipt_view=E.Creator.kalduzh_capture(action_world).receipt
receipt_view.remaining=999
assert(r.remaining==4)
E.Chronicle.collect(action_world)
local entries=E.Chronicle.page(action_world,0,nil,512)
local logged=false
for _,entry in ipairs(entries) do
    if entry.ref==r.event_id then assert(entry.region_id==2 and entry.year==8); logged=true end
end
assert(logged)
local a,b=action_world.planet.kalduzh_origin,control.planet.kalduzh_origin
step(action_world,true); step(control,true); step(unattended,true)
assert(r.remaining==3 and r.extra_consumed>0)
assert(math.abs((b.dark_mats.stock-a.dark_mats.stock)-r.extra_consumed)<1e-12)
assert(r.consumed==a.deep_precursor.last_consumed and a.deep_precursor.population>b.deep_precursor.population)
assert(E.Save.save(action_world,"capture_mid"))
local resumed=assert(E.Save.load("capture_mid"))
equal(action_world,resumed,"capture saved mid-season window")
assert(not E.Creator.choose_kalduzh_capture(resumed,"boost_capture"))
for i=2,4 do
    step(action_world,true); step(resumed,true); step(control,true); step(unattended,true)
    assert(r.remaining==4-i)
end
equal(action_world,resumed,"resumed capture and end of window")
equal(control.planet,unattended.planet,"observe does not change the simulation")
equal(a.witness,b.witness,"site and route untouched")
equal(action_world.planet.biosphere,control.planet.biosphere,"surface unchanged")
equal(action_world.civilization,control.civilization,"no civilization granted")
assert(c.accounting.spent==baseline_spent+6)
assert(action_world.meta.year==9 and a.deep_precursor.population>b.deep_precursor.population
    and a.dark_mats.stock<b.dark_mats.stock)
print(("PASS Creator capture year 9 site 2, pop %.5f vs %.5f, mats %.5f vs %.5f, extra intake %.5f"):format(
    a.deep_precursor.population,b.deep_precursor.population,a.dark_mats.stock,b.dark_mats.stock,r.extra_consumed))
local after=copy(action_world)
after.creator.kalduzh_capture=nil
local consumed=r.consumed
step(action_world,true); step(after,true)
assert(r.remaining==0 and r.consumed==consumed)
equal(action_world.planet,after.planet,"fifth season ordinary")
