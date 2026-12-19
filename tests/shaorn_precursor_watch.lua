-- New opt-in only: actual native consumption at two locations, not a journey.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Watch=require "scripts.shaorn_precursor_watch"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
if not sys or not sys.get_save_file then
    local dir=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,name) return dir.."/"..name end,
        save=function(p,w) files[p]=copy(w);return true end,
        load=function(p) return copy(files[p] or {}) end}
end
local function step(w)
    local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r)
    w.rng_states.biosphere=r:get_state()
end
local function species(w,id)
    for _,s in ipairs(w.planet.biosphere.species) do if s.id==id then return s end end
end
local function outcome(w) return E.ShaornWater.status(w).precursor_observation end
local function near(a,b) return math.abs(a-b)<1e-10 end
local function run(seed,slot,h,p,open_tick,paid_h,paid_p)
    local w=assert(Slots.create_from_preview(slot,assert(Slots.preview_shaorn_world(seed))))
    local old=copy(w)
    old.planet.shaorn_origin.precursor_watch_enabled=nil
    assert(not outcome(w) and not Watch.begin(w,1))
    for _=1,open_tick-1 do
        step(w);step(old);assert(not outcome(w))
    end
    assert(Slots.save(slot,w))
    local resume=assert(Slots.load(slot))
    local dry,not_there,no_food,broken_edge=copy(w),copy(w),copy(w),copy(w)
    dry.planet.shaorn_origin.potable.amount=0 -- saline present cannot substitute
    species(not_there,"burrower").populations[p]=0
    for _,s in ipairs(no_food.planet.biosphere.species) do if s.role=="producer" then s.populations[p]=0 end end
    broken_edge.planet.map.regions[h].neighbors={}
    for _,a in ipairs({w,resume,old,dry,not_there,no_food,broken_edge}) do step(a) end
    assert(equal(w,resume))
    assert(not outcome(old) and not outcome(dry) and not outcome(not_there) and not outcome(no_food) and not outcome(broken_edge))
    local e=assert(outcome(w));local place=w.planet.shaorn_origin
    local same_world=copy(w)
    same_world.planet.shaorn_origin.precursor_watch_enabled=nil
    same_world.planet.shaorn_origin.precursor_observation=nil
    assert(equal(same_world,old)) -- no new water or biomass debit from observing
    assert(e.tick==open_tick and e.year==1 and e.season==open_tick and e.model==Watch.MODEL
        and e.species_id=="burrower" and e.lineage_id=="burrower")
    assert(e.home.region_id==h and e.pan.region_id==p and e.home.prey_id=="cyanobacteria" and e.pan.prey_id=="cyanobacteria")
    assert(e.home.wild_biomass>0 and e.pan.wild_biomass>0 and near(e.home.paid,paid_h) and near(e.pan.paid,paid_p))
    for _,d in ipairs({e.home,e.pan}) do
        assert(d.paid>0 and d.total_prey_debit>=d.paid and d.prey_before-d.total_prey_debit==d.prey_after)
    end
    assert(e.potable_after_evaporation==place.potable.amount and e.saline_after_evaporation==place.raw.amount)
    assert(#w.civilization.societies==0 and E.Civilization.region(w,h)==nil and E.Civilization.region(w,p)==nil)
    -- Same species at both sites is not a recorded trip.
    for _,m in ipairs(w.planet.biosphere.last_migration_events) do
        assert(m.species_id~=e.species_id or not ((m.from_region==h and m.to_region==p) or (m.from_region==p and m.to_region==h)))
    end
    assert(Slots.save(slot,w))
    local resumed=assert(Slots.load(slot));assert(equal(w,resumed))
    for _=1,8 do step(resumed) end
    assert(equal(outcome(resumed),e))
    -- Synthetic attribution control: if the standard capped aggregate takes
    -- more than the original whole prey stock, don't attribute named shares.
    local capped=copy(w)
    local co=capped.planet.shaorn_origin
    co.precursor_observation=nil
    local pr={origin=co,stamp=co.last,sites={[h]={},[p]={}}}
    local bur,prey=species(capped,"burrower"),species(capped,"cyanobacteria")
    Watch.feed(pr,bur,h,1,prey,.03,.004);Watch.feed(pr,bur,p,1,prey,.01,.004)
    prey.populations[h]=.02;prey.populations[p]=0
    Watch.finish(capped,pr,{cyanobacteria={[h]=.01,[p]=.013}},{cyanobacteria=prey})
    assert(not outcome(capped))
    print(("SHAORN WILD WITNESS PASS %d tick %d %d/%d %s actual local shares %.12f/%.12f; raw stocks, habitat, society and movement unmodified"):
        format(seed,open_tick,h,p,e.species_id,e.home.paid,e.pan.paid))
end
run(3874973,2,36,35,4,.018405539470871,.0093073940185298)
run(47128050,3,21,20,1,.038312421742136,.014612750600366)
