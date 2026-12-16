-- Real fresh world, actual season ticks and a round-trip through Genesis Core 2.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
local files={}
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,item in pairs(t) do out[k]=copy(item) end
    return out
end
sys={get_save_file=function(_,name) return tmp.."/"..name end,
    save=function(p,w) files[p]=copy(w); return true end,
    load=function(p) return copy(files[p] or {}) end}
local function get(seed,slot)
    return assert(Slots.create_from_preview(slot,assert(Slots.preview_kalduzh_world(seed,"subglacial"))))
end
local function season(w,num)
    for _=1,num do
        local r=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,r)
        w.rng_states.biosphere=r:get_state()
    end
end
local function save(w)
    assert(E.Save.save(w,"dispersal"))
    return assert(E.Save.load("dispersal"))
end
local function trip(w) return w.planet.kalduzh_origin.deep_dispersal end
local function fact(w)
    local found
    for _,e in ipairs(w.chronicle.entries) do
        if e.kind=="kalduzh_dispersal_sustained" then assert(not found); found=e end
    end
    return found
end
local w=get(15050,2)
season(w,51)
assert(trip(w).phase=="travelling" and not fact(w))
w=save(w)
season(w,1)
assert(trip(w).phase=="arrived" and not fact(w) and w.meta.year==13)
local blocked=copy(w)
blocked.planet.kalduzh_origin.dark_mats_target.stock=0
season(blocked,4)
assert(not fact(blocked) and trip(blocked).phase=="arrived")
season(w,1)
assert(trip(w).phase=="settled" and not fact(w))
E.Chronicle.collect(w)
assert(not fact(w))
w=save(w)
local before=copy(w)
season(w,3)
local t,e=trip(w),assert(fact(w))
assert(e.source=="adaptation" and e.region_id==3 and e.year==14 and e.species_id=="" and e.society_id=="")
assert(e.data.source_region_id==2 and e.data.target_region_id==3)
assert(e.data.departure_year==13 and e.data.departure_season==3 and e.data.departure_duration==1)
assert(e.data.arrival_year==13 and e.data.arrival_season==4 and e.data.sustained_season==1)
assert(e.data.departure_mass==t.departure.mass and e.data.arrival_mass==t.arrival.mass
    and e.data.sustained_mass==t.sustained.mass and e.data.consumed==t.sustained.intake)
assert(E.Chronicle.collect(w)==0 and assert(fact(save(w))).id==e.id)
local page=E.Chronicle.page(w,0,"biosphere",30)
local visible=false
for _,entry in ipairs(page) do if entry.id==e.id then visible=true end end
assert(visible)

-- Later depletion does not falsify an earlier confirmation, even when the
-- colony vanishes before a collector sees the confirmed feeding record.
local after=copy(before)
local a=trip(after)
a.population=.00051
after.planet.kalduzh_origin.dark_mats_target.stock=0
season(after,3)
assert(a.phase=="lost" and a.failure.reason=="local_sustenance_failed")
assert(assert(fact(after)).data.consumed==e.data.consumed)
-- A saved chapter is a scalar copy, not a mutable reference to later receipts.
t.sustained.intake=0
assert(E.Chronicle.collect(w)==0 and e.data.consumed>0)
-- A value consistent with an earlier season but a corrupt date or transfer
-- must not be upgraded to a historical fact at the end of the year.
for _,change in ipairs({
    function(d) d.arrival.season=3 end,
    function(d) d.arrival.mass=d.departure.mass*2 end,
    function(d) d.sustained.intake=0 end,
    function(d) d.to=d.from end
}) do
    local corrupt=copy(before)
    change(trip(corrupt))
    season(corrupt,3)
    assert(not fact(corrupt))
end
local no=get(15159,3)
season(no,56)
assert(not trip(no) and not fact(no))
print(("PASS real K2 dispersal fact %d:%d -> %d:%d; first local growth %d:%d with %.10f; saved once; delayed depletion and negative receipts verified"):
    format(e.data.departure_year,e.data.departure_season,e.data.arrival_year,e.data.arrival_season,
        e.year,e.data.sustained_season,e.data.consumed))
