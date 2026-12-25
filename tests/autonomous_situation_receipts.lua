local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Rules=require "scripts.situation_rule_catalog"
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
    local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,n) return tmp.."/"..n end,
         save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
local function near(a,b) return math.abs(a-b)<1e-10 end
local function new(slot,seed)
    local idx=Slots.active()
    local current=Slots.load(idx)
    local world=assert(Slots.open(slot,{active=idx,current=current,seed=seed,time=0}))
    assert(world.meta.year==0)
    return world
end
local function roll(w,year)
    local rng=E.RNG.for_biosphere(w)
    while w.meta.year<year do
        E.Biosphere.season_step(w,rng)
        w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then
            assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
        end
    end
end
local function recorded(w,id,source,kind,year,region)
    for _,e in ipairs(w.chronicle.entries) do
        if e.id==id then
            assert(e.source==source and e.kind==kind and e.year==year and e.region_id==region)
            return e
        end
    end
    error("missing exact native event")
end
local function observed(w,entry)
    local a=assert(Rules.observation(entry))
    assert(a.channel=="society" and a.model==Rules.AUTONOMOUS_MODEL)
    local _,before=E.Chronicle.page(w,0,"all",30)
    assert(before==#w.chronicle.entries)
    local k,count=E.Chronicle.page(w,0,"observed",30)
    local seen=false
    for _,e in ipairs(k) do
        assert(Rules.observation(e))
        if e.id==entry.id then seen=true end
    end
    assert(count>=1 and seen)
    return a
end
local function paid(w,d)
    local e=recorded(w,d.id,"civilization",d.kind,d.year,d.region)
    local a=observed(w,e)
    assert(a.family=="knowledge" and a.rule_id=="education_institution" and a.actors[1].id=="settlement_1")
    assert(a.actors[2].id=="civilization_1" and a.actors[1].region_id==d.region)
    assert(a.costs[1].resource=="materials" and a.costs[1].payer_id=="settlement_1" and a.costs[1].amount==d.paid)
    assert(a.before.institution_level==d.level-1 and a.after.institution_level==d.level)
    assert(a.after.field==d.field and near(a.after.work,d.work))
    local raw
    for _,source in ipairs(w.civilization.science.events) do
        if source.year==d.year and source.kind==d.kind and source.region_id==d.region then raw=source;break end
    end
    assert(raw and raw.institution.paid==a.costs[1].amount and raw.institution.work==a.after.work)
    a.after.work=-1
    assert(near(Rules.observation(e).after.work,d.work)) -- detached, not overwriting history
    local legacy=copy(e)
    legacy.situation=nil
    assert(not Rules.observation(legacy)) -- neither current town nor prose is evidence
    local broken=copy(e)
    broken.situation.costs[1].payer_id="other_settlement"
    assert(not Rules.observation(broken))
    return e
end

local land=new(1,1466206)
roll(land,113)
local _,empty=E.Chronicle.page(land,0,"observed",30)
assert(empty==0)
roll(land,114)
local school=paid(land,{id=134,kind="school",year=114,region=75,level=1,paid=.8,
    field="information",work=.034275311260384})
roll(land,228)
local university_id
for _,e in ipairs(land.chronicle.entries) do if e.year==228 and e.kind=="university" and e.region_id==75 then university_id=e.id;break end end
assert(university_id)
paid(land,{id=university_id,kind="university",year=228,region=75,level=2,paid=2,
    field="biology",work=.11491147872777})
assert(Slots.save(1,land))
local first=assert(Slots.load(1))
assert(E.Chronicle.collect(first)==0)
assert(equal(school,recorded(first,134,"civilization","school",114,75)))

local forest=new(2,87867631)
roll(forest,147)
local school_id
for _,e in ipairs(forest.chronicle.entries) do if e.year==147 and e.kind=="school" and e.region_id==95 then school_id=e.id;break end end
assert(school_id)
paid(forest,{id=school_id,kind="school",year=147,region=95,level=1,paid=.8,
    field="information",work=.033694849602282})

local shore=new(3,15050) -- ordinary generated world, no selected special origin
roll(shore,470)
local rel=assert(E.Politics.relation(shore,"civilization_1","civilization_3"))
assert(rel.treaty=="trade" and rel.trust_years==4 and not shore.planet.kalduzh_origin)
roll(shore,471)
local a=observed(shore,recorded(shore,424,"politics","alliance",471,0))
assert(a.family=="relations" and a.rule_id=="diplomatic_alliance")
assert(a.actors[1].id=="civilization_1" and a.actors[2].id=="civilization_3")
assert(not a.actors[1].region_id and not a.actors[2].region_id and not a.costs)
assert(a.before.treaty=="trade" and a.before.trust_years==4 and a.after.treaty=="alliance" and a.after.trust_years==5)
assert(near(a.after.attitude,.75760612259957) and near(a.after.trade_volume,.7))
assert(a.before.attitude==a.after.attitude and a.before.tension==a.after.tension)
roll(shore,472)
assert(not near(E.Politics.relation(shore,"civilization_1","civilization_3").attitude,a.after.attitude))
assert(Slots.save(3,shore))
local recent=assert(Slots.load(3))
local retained=recorded(recent,424,"politics","alliance",471,0)
assert(equal(a,Rules.observation(retained)) and E.Chronicle.collect(recent)==0)
local old=copy(retained);old.situation=nil
assert(not Rules.observation(old))
local wrong=copy(retained);wrong.ref="civilization_1|civilization_4"
assert(not Rules.observation(wrong))
print("EON AUTONOMOUS RECEIPTS PASS: school 1466206 y114 r75 and 87867631 y147 r95, university y228, alliance 15050 y471 confirmed only actual states")
return true
