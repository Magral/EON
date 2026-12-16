-- Requires the real experimental new-world entry and a test save directory.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local View=require "scripts.chronicle_view"
local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
local files={}
local function copy(t)
    if type(t)~="table" then return t end
    local v={}
    for k,item in pairs(t) do v[k]=copy(item) end
    return v
end
sys={get_save_file=function(_,name) return tmp.."/"..name end,
    save=function(p,w) files[p]=copy(w); return true end,
    load=function(p) return copy(files[p] or {}) end}
local function get(seed,slot)
    local ticket=assert(Slots.preview_kalduzh_world(seed,"subglacial"))
    return assert(Slots.create_from_preview(slot,ticket))
end
local function season(w)
    local r=E.RNG.for_biosphere(w)
    E.Biosphere.season_step(w,r)
    w.rng_states.biosphere=r:get_state()
end
local w=get(15495,2)
for _=1,12 do season(w) end
local m=w.planet.kalduzh_origin.deep_precursor.microshield
assert(m.stage=="founded" and not w.chronicle.cursors.adaptation)
assert(E.Save.save(w,"morph_founder"))
w=assert(E.Save.load("morph_founder"))
season(w)
m=w.planet.kalduzh_origin.deep_precursor.microshield
assert(m.stage=="inherited" and m.first_inherited_year==4 and not w.chronicle.cursors.adaptation)
for _=1,3 do season(w) end
local function check(w)
    local count=0
    for _,e in ipairs(w.chronicle.entries) do
        if e.kind=="microshield_inherited" then
            assert(e.year==4 and e.region_id==118 and e.species_id=="" and View.category(e)=="Биосфера")
            local c=assert(View.microshield_site(w,View.links(w,e.id)))
            assert(c.region_id==118 and c.microshield.stage=="inherited")
            local wrong=copy(e)
            wrong.region_id=w.planet.kalduzh_origin.shelter
            assert(not View.microshield_site(w,wrong))
            wrong=copy(e); wrong.year=3
            assert(not View.microshield_site(w,wrong))
            local later=copy(w)
            local pop=later.planet.kalduzh_origin.deep_precursor
            pop.population,pop.microshield.population=0,0
            assert(not View.microshield_site(later,e).alive)
            count=count+1
        end
    end
    assert(count==1)
end
check(w)
assert(E.Chronicle.collect(w)==0)
assert(E.Save.save(w,"morph_inherited"))
w=assert(E.Save.load("morph_inherited"))
for _=1,8 do season(w) end
check(w)
local rich=get(15050,3)
for _=1,16 do season(rich) end
assert(not rich.chronicle.cursors.adaptation)
print("PASS confirmed microshield succession, one brief chronicle event, legacy timing and save/reload")
