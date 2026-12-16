-- Build the two pages from one natural local adult; reading never writes the world.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Reader=require "scripts.figures_reader"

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
if not sys or not sys.get_save_file then
    local root=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,name) return root.."/"..name end,
        save=function(p,w) files[p]=copy(w);return true end,
        load=function(p) return copy(files[p] or {}) end}
end
local function step(w,n)
    for _=1,n do
        local r=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,r)
        w.rng_states.biosphere=r:get_state()
    end
end
local function person(w)
    local v=assert(Reader.select(w,1,1))
    assert(v.person.name=="Саиай" and v.person.id=="lineage.civilization_1.1")
    return v
end
local w=assert(Slots.create_from_preview(2,assert(Slots.preview_kalduzh_world(15050,"subglacial"))))
local older=copy(w)
older.planet.kalduzh_origin.supply_work.civic_keeper_enabled=nil
step(w,193)
local v=person(w)
assert(v.person.adult_year==28 and not v.person.birth_year and not v.parent and not v.child)
assert(#Reader.episodes(v.line)==0 and not Reader.story(v):find("маты",1,true))
step(w,1)
v=person(w)
local pages=Reader.episodes(v.line)
assert(#pages==1 and pages[1].event.year==49 and pages[1].event.season==2 and pages[1].event.region_id==2)
assert(pages[1].event.figure_id==v.person.id and pages[1].event.stored==.007 and pages[1].event.work_food==.001)
assert(pages[1].who==v.person.name and not pages[1].event.site)
assert(Reader.story(v):find("откладывает",1,true) and not Reader.story(v):find("выдаёт",1,true))
step(w,6)
assert(Slots.save(2,w))
local hold=assert(Slots.load(2))
local use=assert(Slots.load(2))
local pick=assert(E.Civilization.k2_reserve_offer(w))
assert(E.Civilization.choose_k2_reserve(hold,pick.choice_id,"hold"))
assert(E.Civilization.choose_k2_reserve(use,pick.choice_id,"use"))
assert(#Reader.episodes(person(use).line)==1)
step(hold,1);step(use,1)
assert(Slots.save(2,use))
use=assert(Slots.load(2))
local saved=copy(use)
v=person(use)
pages=Reader.episodes(v.line)
assert(#pages==2 and pages[2].event.year==51 and pages[2].event.season==1 and pages[2].event.region_id==2)
assert(pages[2].event.figure_id==pages[1].event.figure_id and pages[2].who==pages[1].who and pages[2].event.amount==.007)
assert(Reader.story(v):find("выдаёт корм",1,true) and not v.parent and not v.child)
assert(#Reader.episodes(person(hold).line)==1 and not Reader.story(person(hold)):find("выдаёт",1,true))
assert(equal(use,saved))
-- The UI does not name an old anonymous batch or a mismatched discharge.
local broken=copy(use)
person(broken).person.k2_reserve_work.first_release.region_id=3
assert(#Reader.episodes(person(broken).line)==1)
local other=copy(use)
person(other).person.k2_reserve_work.settlement_id="wrong"
assert(#Reader.episodes(person(other).line)==0)
local later=copy(use)
person(later).person.status="untraced"
assert(#Reader.episodes(person(later).line)==2)
assert(Reader.story(person(later)):find("наблюдение",1,true))
step(older,201)
assert(#Reader.episodes(person(older).line)==0)
print("EON K2 FIGURES PASS: Саиай, region 2, stored in summer 49, issued in spring 51; native when sys exists, no read mutation.")
