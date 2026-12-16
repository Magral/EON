-- The prose reader consumes the real retained record, not today's body or cache.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Civ=require "scripts.civilization"
local View=require "scripts.chronicle_view"
local Reader=require "scripts.figures_reader"
local root=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
local files={}
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,item in pairs(t) do out[k]=copy(item) end
    return out
end
sys={get_save_file=function(_,name) return root.."/"..name end,
    save=function(p,w) files[p]=copy(w); return true end,
    load=function(p) return copy(files[p] or {}) end}
local function step(w,n)
    for _=1,n do
        local r=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,r)
        w.rng_states.biosphere=r:get_state()
    end
end
local w=assert(Slots.create_from_preview(2,assert(Slots.preview_kalduzh_world(15050,"subglacial"))))
local old=copy(w)
old.planet.kalduzh_origin.supply_work.civic_keeper_enabled=nil
local function run(w)
    step(w,200)
    local offer=assert(Civ.k2_reserve_offer(w))
    assert(Civ.choose_k2_reserve(w,offer.choice_id,"use"))
    step(w,4)
    for _,event in ipairs(w.chronicle.entries) do
        if event.kind=="k2_civic_reserve_used" then return event end
    end
end
local e=assert(run(w))
local scene=assert(View.civic_reserve_scene(w,e))
assert(scene.actor_name=="Саиай" and scene.prepared_year==49 and scene.prepared_season==2
    and scene.issued_year==51 and scene.issued_season==1 and scene.region_id==2)
assert(scene.text:find("Летом 49-го",1,true) and scene.text:find("Весной 51-го",1,true))
assert(scene.text:find("полного пайка не вышло",1,true) and not scene.text:find("%%"))
assert(scene.text:find("всё, что оставалось",1,true))
assert(Slots.save(2,w))
local loaded=assert(Slots.load(2))
local after=View.civic_reserve_scene(loaded,View.links(loaded,e.id))
assert(after.text==scene.text)
local i,j=Reader.keeper_target(loaded,e)
assert(i and j)
local exact=assert(Reader.select(loaded,i,j))
assert(exact.person.id==e.data.actor_id and exact.person.name=="Саиай")
assert(Reader.keeper_story(exact):find("Весной 51-го года выдаёт корм",1,true))
local people=exact.line.people
local decoy=copy(exact.person)
decoy.id="wrong-actor-with-same-name"
table.insert(people,1,decoy)
local new_i,new_j=Reader.keeper_target(loaded,e)
assert(new_i==i and new_j==j+1 and Reader.select(loaded,new_i,new_j).person.id==e.data.actor_id)
local release=exact.person.k2_reserve_work.first_release
release.amount=release.amount*.5
assert(not Reader.keeper_target(loaded,e))
release.amount=e.data.spent
people[#people+1]=copy(exact.person)
assert(not Reader.keeper_target(loaded,e))
table.remove(people,#people)
table.remove(people,j+1)
assert(not Reader.keeper_target(loaded,e))
assert(View.civic_reserve_scene(loaded,e).text==scene.text)
loaded.civilization.figures=nil
assert(not Reader.keeper_target(loaded,e))
assert(View.civic_reserve_scene(loaded,e).text==scene.text)
local invalid=copy(e); invalid.data.actor_id="invented"
assert(not View.civic_reserve_scene(loaded,invalid))
invalid=copy(e); invalid.data.reserve_left=.25
assert(not View.civic_reserve_scene(loaded,invalid))
local older_event=assert(run(old))
assert(not View.civic_reserve_scene(old,older_event) and not Reader.keeper_target(old,older_event))
assert(View.detail(older_event,old):find("Община достала корм из запаса",1,true))
print("PASS visible civic scene uses 15050 matched keeper, prepared 49:2, issued 51:1; retained after reload/no live person; exact person after reordering; no fallback for missing/corrupt/duplicate or anonymous records")
