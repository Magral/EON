-- Real procedural worlds and real seasons. A taught group must demonstrate
-- the adaptation again; no head count, simulation clock unlock or food grants.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Practice=require "scripts.kalduzh_practice"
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
local function get(seed,kind,slot)
    return assert(Slots.create_from_preview(slot,assert(Slots.preview_kalduzh_world(seed,kind))))
end
local function season(w,num)
    for _=1,num do
        local r=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,r)
        w.rng_states.biosphere=r:get_state()
    end
end
local function data(w) return w.planet.kalduzh_origin.supply_work.practice end
local function till(w,phase,budget)
    for _=1,budget do
        if data(w).phase==phase then return end
        season(w,1)
    end
    assert(data(w).phase==phase)
end
local function stock(w,c)
    if c.kind=="subglacial" then return w.planet.kalduzh_origin.dark_mats.stock end
    for _,s in ipairs(w.planet.biosphere.species) do
        if s.id=="cyanobacteria" then return s.populations[c.site] end
    end
end
local watched={}
local apply=Practice.season
Practice.season=function(p,c)
    local w=watched[p]
    if not w then return apply(p,c) end
    local r=w.planet.map.regions[c.site]
    local before,m=stock(w,c),r.minerals
    if p.phase=="awaiting_lesson" and c.available then
        local poor,quote=copy(p),copy(c)
        quote.stock=quote.floor
        quote.debit=function() error("unpaid lesson spent food") end
        apply(poor,quote)
        assert(poor.phase=="awaiting_lesson" and not poor.lesson and not poor.groups[2].known)
    end
    local count=0
    local debit=c.debit
    c.debit=function(food,mineral)
        count=count+1
        assert(count==1)
        debit(food,mineral)
        assert(near(before-stock(w,c),food) and near(m-r.minerals,mineral))
        assert(stock(w,c)>=c.floor)
    end
    apply(p,c)
    local once=copy(p)
    apply(p,c)
    assert(equal(p,once))
    if count==0 then assert(before==stock(w,c) and m==r.minerals) end
end
local function scenario(seed,kind,slot,location,method)
    local w=get(seed,kind,slot)
    watched[data(w)]=w
    till(w,"awaiting_lesson",180)
    local p=data(w)
    assert(p.region_id==location and p.method==method)
    assert(p.groups[1].known and not p.groups[2].known and not p.lesson and not p.repeat_trial)
    assert(p.first_trial.proof.gain==.003)
    assert(Slots.save(slot,w))
    local resume=assert(Slots.load(slot))
    assert(equal(w,resume))
    season(w,1); season(resume,1)
    assert(equal(w,resume))
    w=resume
    p=data(w)
    watched[p]=w
    till(w,"trained",20)
    assert(p.lesson.lead==1 and p.lesson.receiver==2 and p.groups[2].known and p.lesson.food_cost>0)
    local no_lesson=copy(w)
    local different=data(no_lesson)
    different.lesson=nil
    different.groups[2].known=false
    season(no_lesson,48)
    assert(not different.repeat_trial and different.phase=="trained" and different.groups[2].work==0)
    till(w,"confirmed",80)
    assert(p.first_trial.start.lead==1 and p.first_trial.start.partner==2)
    assert(p.repeat_trial.start.lead==2 and p.repeat_trial.start.partner==1)
    assert(p.repeat_trial.start.tick>p.lesson.tick and p.lesson.tick>p.first_trial.proof.tick)
    assert(p.repeat_trial.proof.gain==.003 and p.repeat_trial.proof.control==0 and p.repeat_trial.proof.protected==.003)
    assert(p.groups[1].work==1 and p.groups[2].work==1)
    assert(w.civilization.living_societies==0 and not w.civilization.figures)
    for _,trial in ipairs({p.first_trial,p.repeat_trial}) do
        local r=trial.start
        assert(r.region_id==location and near(r.food_before-r.food_after,r.food_cost))
        assert(near(r.food_cost,r.work_food+.006))
        assert(r.mineral_cost==(kind=="tidal" and .006 or 0))
        assert(r.source_id==(kind=="tidal" and "cyanobacteria" or "kalduzh_dark_mats"))
    end
    assert(Slots.save(slot,w)); assert(equal(w,assert(Slots.load(slot))))
    local legacy=copy(w)
    legacy.planet.kalduzh_origin.supply_work.practice=nil
    season(legacy,12)
    assert(not data(legacy))
    print(("PASS %s r%d %s: first %.3f, repeated %.3f, 0 ordinary after storage; taught/verified %d:%d / %d:%d; no instruction => no repeat"):
        format(kind,location,method,p.first_trial.proof.gain,p.repeat_trial.proof.gain,p.lesson.year,p.lesson.season,
            p.repeat_trial.proof.year,p.repeat_trial.proof.season))
end
scenario(1152019,"tidal",2,12,"braced_shore_cache")
scenario(15050,"subglacial",3,2,"screened_mats_cache")
files[root.."/eon_world_3"]=nil
files[root.."/eon_world_3_backup"]=nil
local weak=get(15495,"subglacial",3)
season(weak,320)
assert(data(weak).phase=="waiting" and not data(weak).first_trial)
print("PASS weak 15495 no work/debit/proof")
