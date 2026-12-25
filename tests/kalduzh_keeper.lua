-- Actual Figure, same local deposit and positive release, no inferred or
-- retroactively invented actor on prior anonymous worlds.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Civ=require "scripts.civilization"
local root=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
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
local function near(a,b) return math.abs(a-b)<1e-12 end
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
local function town(w) return w.civilization.settlements[1] end
local function reserve(w) return town(w).k2_local.choice_reserve end
local function person(w) return w.civilization.figures.lines[1].people[1] end
local function mats(w) return w.planet.kalduzh_origin.dark_mats.stock end
local function chapter(w)
    local found
    for _,e in ipairs(w.chronicle.entries) do
        if e.kind=="k2_civic_reserve_used" then assert(not found);found=e end
    end
    return found
end
local function queue(w,choice)
    local offer=assert(Civ.k2_reserve_offer(w))
    assert(Civ.choose_k2_reserve(w,offer.choice_id,choice))
    return offer
end
local w=assert(Slots.create_from_preview(2,assert(Slots.preview_kalduzh_world(15050,"subglacial"))))
local older=copy(w)
older.planet.kalduzh_origin.supply_work.civic_keeper_enabled=nil
step(w,193)
local p=person(w)
assert(p.first_seen==28 and p.adult_year<=49 and p.status=="resident")
assert(not reserve(w).deposit and not p.k2_reserve_work)
local missing,wrong,child=copy(w),copy(w),copy(w)
missing.civilization.figures=nil
wrong.civilization.figures.lines[1].settlement_id="other_town"
person(child).adult_year=65
step(w,1);step(missing,1);step(wrong,1);step(child,1)
local q=reserve(w)
local holder=q.deposit.keeper
assert(holder.id==p.id and holder.name==p.name and holder.region_id==2
    and holder.society_id==town(w).civilization_id and holder.settlement_id==town(w).id)
assert(p.k2_reserve_work.role=="keeper" and p.k2_reserve_work.since_year==49 and p.k2_reserve_work.since_season==2
    and near(p.k2_reserve_work.stored,.007) and near(p.k2_reserve_work.work_food,.001))
assert(not reserve(missing).deposit and not missing.civilization.figures)
assert(not reserve(wrong).deposit and not person(wrong).k2_reserve_work)
assert(not reserve(child).deposit and not person(child).k2_reserve_work)
assert(near(mats(missing)-mats(w),.008) and near(mats(wrong)-mats(w),.008))
assert(Slots.save(2,w)); w=assert(Slots.load(2))
p=person(w)
assert(p.k2_reserve_work.lot_tick==q.deposit.tick)
step(w,6)
local dormant=copy(w)
person(dormant).status="dead";person(dormant).death_year=50
assert(not Civ.k2_reserve_offer(dormant))
local absent,hold=copy(w),copy(w)
local a=queue(absent,"use")
local o=queue(w,"use")
queue(hold,"hold")
assert(o.keeper_id==p.id and o.keeper_name==p.name and a.keeper_id==p.id)
person(absent).status="dead";person(absent).death_year=50
step(w,1);step(absent,1);step(hold,1)
local deed=p.k2_reserve_work.first_release
assert(deed and deed.year==51 and deed.season==1 and near(deed.amount,.007))
assert(w.creator.k2_reserve_intent.applied.keeper_id==p.id and w.creator.k2_reserve_intent.applied.keeper_name==p.name)
assert(absent.creator.k2_reserve_intent.status=="expired" and reserve(absent).spent==0
    and near(reserve(absent).left,.007) and not person(absent).k2_reserve_work.first_release)
assert(not person(hold).k2_reserve_work.first_release and near(reserve(hold).left,.007))
step(w,3)
local e=assert(chapter(w))
assert(e.region_id==2 and e.year==51 and e.data.actor_id==p.id and e.data.actor_name==p.name
    and e.data.lineage_id==p.lineage_id and e.detail:find(p.name,1,true))
assert(Slots.save(2,w)); assert(equal(w,assert(Slots.load(2))))
step(absent,5); step(hold,5)
assert(not chapter(absent) and not chapter(hold))
assert(reserve(hold).left==0 and near(reserve(hold).spoiled,.007) and not Civ.k2_reserve_offer(hold))
step(older,200)
local anonymous=queue(older,"use")
assert(not anonymous.keeper_id and not reserve(older).deposit.keeper)
step(older,4)
local old_chapter=assert(chapter(older))
assert(not old_chapter.data.actor_id and not person(older).k2_reserve_work)
print(("PASS real keeper %s %s, existing adult at y%d r2; paid storage y49:2 .008, issued y51:1 .007 once; death/absent/child/wrong-town/expiry and anonymous legacy preserved"):
    format(p.name,p.id,p.first_seen))
