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
local function without_local_origin(state)
    local surface=copy(state)
    surface.planet.kalduzh_origin=nil
    -- The optional local Chronicle fact is the only intentional difference.
    -- Remove it and translate later sequence/link IDs back to baseline.
    local kept,ids,removed={},{},0
    for _,entry in ipairs(surface.chronicle.entries) do
        if entry.source=="adaptation" then
            removed=removed+1
        else
            local old=entry.id
            entry.id=old-removed
            ids[old]=entry.id
            kept[#kept+1]=entry
        end
    end
    if removed>0 then
        for _,entry in ipairs(kept) do
            if entry.related_id then entry.related_id=assert(ids[entry.related_id]) end
        end
        surface.chronicle.entries=kept
        surface.chronicle.sequence=surface.chronicle.sequence-removed
        surface.chronicle.cursors.adaptation=nil
    end
    return surface
end
for _,state in ipairs({tagged,dormant,bare,mats_only}) do
    equal(without_local_origin(state),normal,"ordinary biosphere, societies, Creator and RNG unchanged")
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

-- A naturally food-limited route: no manual flux or biomass changes are
-- involved in the founder split or its first food-paid inherited birth.
local low=new_subglacial(15495)
local lo=low.planet.kalduzh_origin
assert(lo.site==118 and lo.site~=lo.shelter and lo.deep_precursor.adaptation.version==1)
local legacy_low=copy(low)
legacy_low.planet.kalduzh_origin.deep_precursor.adaptation=nil
assert(E.Save.save(legacy_low,"old_precursor_without_adaptation"))
legacy_low=assert(E.Save.load("old_precursor_without_adaptation"))
local lp=legacy_low.planet.kalduzh_origin.deep_precursor
local legacy_mats=legacy_low.planet.kalduzh_origin.dark_mats
for i=1,12 do
    step(low,true); step(legacy_low,true)
    assert(lo.dark_mats.stock<.30 and lo.deep_precursor.adaptation.low_food_seasons==i)
    assert((i==12)==(lo.deep_precursor.microshield~=nil))
    assert(lo.dark_mats.stock==legacy_mats.stock and lo.deep_precursor.population==lp.population)
end
local v=lo.deep_precursor
local f=v.microshield
assert(f.id=="kalduzh_microshield" and f.version==1 and f.region_id==118)
assert(f.stage=="founded" and f.origin_year==3 and f.origin_season==4 and f.cumulative_birth==0)
assert(f.population==f.founder_birth and f.population>0 and f.population<.0005)
assert(v.population-f.population>0 and v.population==lp.population)
assert(E.Save.save(low,"microshield_founded"))
local morph_resumed=assert(E.Save.load("microshield_founded"))
equal(low,morph_resumed,"save on founder season")

-- Independently compute the settled edible stock before both cohorts share
-- it in their next season. The microshield receives only its weighted share.
local old_micro,old_plain=f.population,v.population-f.population
local old_stock=lo.dark_mats.stock
local cap=lo.dark_mats.capacity
local flux=lo.dark_mats.current_flux
local stock_before=old_stock+(old_stock*.40*flux*(1-old_stock/cap)-old_stock*.085)*.25
local request_plain=old_plain*.26*.25*stock_before/(stock_before+.28)
local request_micro=old_micro*.26*.25*stock_before/(stock_before+.18)
step(low,true); step(morph_resumed,true); step(legacy_low,true)
equal(low,morph_resumed,"inherited season stays exact on reload")
assert(f.stage=="inherited" and f.first_inherited_year==4 and f.first_inherited_season==1)
assert(f.cumulative_birth>0 and v.population-f.population>0 and f.population>0)
assert(math.abs((stock_before-lo.dark_mats.stock)-v.last_consumed)<1e-12)
assert(math.abs(v.last_consumed-(request_plain+request_micro))<1e-12 and math.abs(f.last_consumed-request_micro)<1e-12)
local low_micro_rate=f.population/old_micro
local low_plain_rate=(v.population-f.population)/old_plain
assert(low_micro_rate>low_plain_rate,"retention pays for its upkeep in this natural scarcity")

-- Experimental abundant-stock control on the already established cohorts;
-- not a route to spawning or deriving the trait.
local enriched=copy(low)
local abundant=enriched.planet.kalduzh_origin
abundant.dark_mats.stock=.60
local enriched_before=copy(abundant.deep_precursor)
step(enriched,true)
local e=abundant.deep_precursor
local high_micro_rate=e.microshield.population/enriched_before.microshield.population
local high_plain_rate=(e.population-e.microshield.population)/(enriched_before.population-enriched_before.microshield.population)
assert(high_micro_rate<high_plain_rate,"maintenance costs more than retention helps in abundance")

for _=14,32 do step(low,true); step(legacy_low,true) end
assert(not lp.adaptation and not lp.microshield,"old precursor record must never retrofit")
assert(f.cumulative_birth>.0001 and f.population>0 and v.population-f.population>0)
assert(v.population<=v.capacity and lo.dark_mats.stock>=0 and lo.dark_mats.stock<=lo.dark_mats.capacity)
equal(without_local_origin(low),without_local_origin(legacy_low),"morph changes only the local isolated ecology")
local rich=new_subglacial(15050)
for _=1,8 do step(rich) end
assert(rich.planet.kalduzh_origin.dark_mats.stock>.30
    and not rich.planet.kalduzh_origin.deep_precursor.microshield
    and rich.planet.kalduzh_origin.deep_precursor.adaptation.low_food_seasons==0)
assert(not weak.planet.kalduzh_origin.deep_precursor)
print(("PASS microshield 15495:r118 founder %.9f winter 3; inherited %.9f spring 4 onward; living %.9f of %.9f at y8"):format(
    f.founder_birth,f.cumulative_birth,f.population,v.population))
print(("PASS microshield per-capita scarcity %.8f/%.8f; abundant control %.8f/%.8f; rich & old saves stay unbranched"):format(
    low_micro_rate,low_plain_rate,high_micro_rate,high_plain_rate))

local starved=copy(low)
local so=starved.planet.kalduzh_origin
so.dark_mats.current_flux=0
for _=1,240 do step(starved) end
assert(so.deep_precursor.population==0 and so.deep_precursor.microshield.population==0)
local old_births=so.deep_precursor.microshield.cumulative_birth
so.dark_mats.current_flux=so.dark_mats.source.initial_flux
step(starved)
assert(so.deep_precursor.population==0 and so.deep_precursor.microshield.population==0
    and so.deep_precursor.microshield.cumulative_birth==old_births,"historical record does not respawn")

local Tidal=require "scripts.kalduzh_tidal_stress"
local function new_tidal(seed)
    files[path("eon_world_3")],files[path("eon_world_3_backup")]=nil,nil
    local ticket,card=Slots.preview_kalduzh_world(seed,"tidal")
    assert(ticket,card)
    local w=assert(Slots.create_from_preview(3,ticket))
    -- Prior ecology-only slot: this effect is measured against the old
    -- wild population, not a town that now maintains its own food budget.
    w.planet.kalduzh_origin.supply_work.tidal_community_enabled=nil
    return w
end
local tidal=new_tidal(1152019)
assert(not E.Creator.kalduzh_tidal_stress(tidal))
assert(not E.Creator.kalduzh_tidal_stress(normal))
for _=1,8 do step(tidal) end
local calm=new_tidal(15122)
for _=1,8 do step(calm) end
local cs,_,_,calm_delta=Tidal.measure(calm)
assert(cs==71 and calm_delta==0 and calm.creator.influence>=6)
assert(not E.Creator.kalduzh_tidal_stress(calm))
local calm_before=copy(calm)
local _,tidal_reason=E.Creator.choose_kalduzh_tidal_stress(calm,"buffer_stress")
assert(tidal_reason=="tidal_stress_unavailable")
equal(calm,calm_before,"no offer or payment in a naturally unstressed season")
local other_tide=new_tidal(15050)
for _=1,34 do step(other_tide,true) end
assert(E.Creator.kalduzh_tidal_stress(other_tide).region_id==19)
local tidal_offer=assert(E.Creator.kalduzh_tidal_stress(tidal))
assert(tidal_offer.region_id==12 and tidal_offer.cost==6 and tidal_offer.seasons==4
    and tidal_offer.stress>.025)
local poor=copy(tidal)
poor.creator.influence=5
local _,poor_reason=E.Creator.choose_kalduzh_tidal_stress(poor,"buffer_stress")
assert(poor_reason=="insufficient_influence" and not poor.creator.kalduzh_tidal_stress)
local watched,ignored=copy(tidal),copy(tidal)
local tidal_before=copy(tidal.planet)
local echo,spent=tidal.creator.influence,tidal.creator.accounting.spent
assert(E.Creator.choose_kalduzh_tidal_stress(watched,"observe"))
assert(E.Creator.choose_kalduzh_tidal_stress(tidal,"buffer_stress"))
assert(tidal.creator.influence==echo-6 and tidal.creator.accounting.spent==spent+6)
assert(watched.creator.influence==echo and watched.creator.accounting.spent==spent)
assert(not E.Creator.choose_kalduzh_tidal_stress(tidal,"buffer_stress"))
equal(tidal.planet,tidal_before,"no direct climate, food, trait or population change")
equal(tidal.creator.pending,watched.creator.pending,"ordinary signs untouched")
local function k2(w)
    for _,s in ipairs(w.planet.biosphere.species) do if s.id=="kalduzh_precursor" then return s end end
end
local t,m=k2(tidal),k2(watched)
local res=tidal.creator.kalduzh_tidal_stress
assert(res.remaining==4 and res.avoided_mortality==0 and res.year==8)
-- Sample immediately after consumer mortality, before the ordinary
-- disease/competition pass. That pass still acts on the changed cohort.
local ecology_season=E.Ecology.season
local before_health={}
E.Ecology.season=function(w,scale)
    before_health[w]=k2(w).populations[12]
    return ecology_season(w,scale)
end
step(tidal,true); step(watched,true); step(ignored,true)
E.Ecology.season=ecology_season
assert(res.remaining==3 and res.avoided_mortality>0)
assert(math.abs(before_health[tidal]-before_health[watched]-res.avoided_mortality)<1e-12)
assert(t.populations[12]>m.populations[12])
assert(tidal.planet.biosphere.species[1].populations[12]==watched.planet.biosphere.species[1].populations[12])
assert(E.Save.save(tidal,"tidal_buffer_mid"))
local tidal_resumed=assert(E.Save.load("tidal_buffer_mid"))
equal(tidal,tidal_resumed,"mid-effect save")
assert(not E.Creator.choose_kalduzh_tidal_stress(tidal_resumed,"buffer_stress"))
for i=2,4 do
    step(tidal,true); step(tidal_resumed,true); step(watched,true); step(ignored,true)
    assert(res.remaining==4-i)
end
equal(tidal,tidal_resumed,"effect continues exactly after reload")
equal(watched.planet,ignored.planet,"observe does not change habitat or ecology")
equal(tidal.planet.climate,watched.planet.climate,"climate unchanged")
equal(tidal.rng_states,watched.rng_states,"ordinary RNG unchanged")
equal(tidal.planet.kalduzh_origin,watched.planet.kalduzh_origin,"no new occupied site")
equal(t.founder_traits,m.founder_traits,"not a hereditary trait")
equal(t.diet,m.diet,"does not overwrite diet")
assert(res.avoided_mortality>0 and t.populations[12]>m.populations[12] and t.populations[11]==0)
assert(tidal.creator.accounting.spent==spent+6 and tidal.meta.year==9)
local without_receipt=copy(tidal)
without_receipt.creator.kalduzh_tidal_stress=nil
local tidal_choice,tidal_outcome
for _,entry in ipairs(tidal.chronicle.entries) do
    if entry.ref==res.event_id and entry.kind=="chosen" then tidal_choice=entry end
    if entry.ref==res.event_id and entry.kind=="tidal_observation" then
        assert(not tidal_outcome)
        tidal_outcome=entry
    end
end
assert(tidal_choice and tidal_outcome and tidal_outcome.related_id==tidal_choice.id)
assert(tidal_outcome.region_id==12 and tidal_outcome.year==9 and res.result_recorded)
assert(tidal_outcome.detail:find("расчётные потери массы",1,true))
assert(not watched.creator.kalduzh_tidal_stress.result_recorded and E.Chronicle.collect(tidal)==0)
local total_avoided=res.avoided_mortality
print(("PASS tidal K2 site 12, fit loss %.6f; year 9 pop %.6f / %.6f; modeled habitat mortality reduced %.6f, site 71 calm"):format(
    tidal_offer.stress,t.populations[12],m.populations[12],total_avoided))
step(tidal,true); step(without_receipt,true)
equal(tidal.planet,without_receipt.planet,"fifth season without buffering")
assert(res.avoided_mortality==total_avoided and res.remaining==0)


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
local completed={}
for _,item in ipairs(action_world.chronicle.entries) do
    if item.ref==r.event_id then completed[#completed+1]=item end
end
assert(#completed==2 and completed[2].kind=="capture_observation")
assert(completed[2].related_id==completed[1].id and completed[2].region_id==2 and completed[2].year==9)
assert(r.result_recorded and r.final_intake==a.deep_precursor.last_consumed and r.final_season==4)
assert(completed[2].detail:find("За последний сезон",1,true))
assert(not control.creator.kalduzh_capture.result_recorded)
assert(E.Chronicle.collect(action_world)==0)
local after=copy(action_world)
after.creator.kalduzh_capture=nil
local consumed=r.consumed
step(action_world,true); step(after,true)
assert(r.remaining==0 and r.consumed==consumed)
equal(action_world.planet,after.planet,"fifth season ordinary")

-- A completed receipt from an older build has no sampled final season.
local legacy_capture=copy(action_world)
legacy_capture.creator.kalduzh_capture.final_intake=nil
legacy_capture.creator.kalduzh_capture.final_season=nil
legacy_capture.creator.kalduzh_capture.result_recorded=nil
for _=1,4 do step(legacy_capture,true) end
assert(not legacy_capture.creator.kalduzh_capture.result_recorded)

-- Completion in midyear stays pending until the normal annual collect.
local shifted=new_subglacial(15050)
for _=1,8 do step(shifted) end
step(shifted,true)
shifted.creator.influence=shifted.creator.influence+4 -- funds the separate survey in this cursor test
assert(E.Creator.choose_kalduzh_capture(shifted,"boost_capture"))
for _=1,4 do step(shifted,true) end
local sr=shifted.creator.kalduzh_capture
assert(sr.final_intake and sr.final_season==1 and not sr.result_recorded and shifted.meta.year==9)
local same_year_spend=shifted.creator.influence
assert(same_year_spend>=4 and E.Creator.choose_origin_survey(shifted,"shelter"))
E.Chronicle.collect(shifted)
for _=1,3 do step(shifted,true) end
local found_survey,found_capture=false,false
for _,entry in ipairs(shifted.chronicle.entries) do
    if entry.ref=="k2-origin-survey-v1" then found_survey=entry.year==9 end
    if entry.kind=="capture_observation" then found_capture=entry.year==10 and entry.related_id~=nil end
end
assert(found_survey and found_capture and sr.result_recorded)
