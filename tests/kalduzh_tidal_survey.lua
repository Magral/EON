-- Real annual/seasonal world, UI-independent; native Save when sys is available.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local survey=E.TidalSurvey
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
local function near(a,b) return math.abs(a-b)<1e-10 end
if not sys or not sys.get_save_file then
    local path=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,name) return path.."/"..name end,
        save=function(p,w) files[p]=copy(w);return true end,
        load=function(p) return copy(files[p] or {}) end}
end
local function step(w,n)
    for _=1,n do
        local r=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,r)
        w.rng_states.biosphere=r:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe")) end
    end
end
local function producer(w)
    for _,s in ipairs(w.planet.biosphere.species) do
        if s.id=="cyanobacteria" then return s.populations end
    end
end
local function inhabitants(w,site)
    local t=assert(E.Civilization.region(w,site))
    return t.population
end
local function test(seed,slot,site,target,winter_home,expected)
    local w=assert(Slots.create_from_preview(slot,assert(Slots.preview_kalduzh_world(seed,"tidal"))))
    assert(w.planet.kalduzh_origin.site==site and w.planet.kalduzh_origin.shelter==target)
    local older=copy(w)
    older.planet.kalduzh_origin.supply_work.tidal_survey_enabled=nil
    assert(not survey.offer(w))
    step(w,70)
    assert(not survey.offer(w))
    step(w,1)
    local pre=copy(w)
    local q=assert(survey.offer(w))
    assert(w.meta.year==17 and q.autumn.year==18 and q.autumn.season==3)
    assert(q.region_id==site and q.target_region_id==target and q.autumn.both_water_conditions)
    assert(q.food_cost==.001 and q.mineral_cost==.006 and equal(pre,w) and not survey.status(w))
    q.autumn.home.water_index=0
    q=assert(survey.offer(w))
    assert(q.autumn.home.water_index>.32 and equal(pre,w))
    local denied=0
    local function no() denied=denied+1;return false end
    local function throws() denied=denied+1;error("test save failure") end
    assert(select(2,survey.commit(w,q.choice_id..":wrong","survey",no))=="stale_or_unavailable" and denied==0)
    assert(select(2,survey.commit(w,q.choice_id,"move",no))=="invalid_choice" and denied==0)
    assert(select(2,survey.commit(w,q.choice_id,"survey",no))=="save_failed" and denied==1 and equal(w,pre))
    assert(select(2,survey.commit(w,q.choice_id,"survey",throws))=="save_failed" and denied==2 and equal(w,pre))
    local scarce=copy(w)
    producer(scarce)[site]=1.0001
    assert(not survey.offer(scarce) and not survey.status(scarce))
    scarce=copy(w)
    scarce.planet.map.regions[site].minerals=.004
    assert(not survey.offer(scarce) and not survey.status(scarce))
    local misplaced=copy(w)
    misplaced.planet.kalduzh_origin.shelter=site
    assert(not survey.offer(misplaced))
    local plain,missing,broken=copy(w),copy(w),copy(w)
    local starting=producer(w)
    local r=w.planet.map.regions
    local orig_food,orig_mineral,target_food,target_mineral=starting[site],r[site].minerals,starting[target],r[target].minerals
    assert(survey.commit(w,q.choice_id,"survey",function(real) return Slots.save(slot,real) end))
    assert(near(starting[site],orig_food-.001) and near(r[site].minerals,orig_mineral-.006))
    assert(starting[target]==target_food and r[target].minerals==target_mineral and inhabitants(w,site)==20)
    assert(equal(w.civilization,pre.civilization) and equal(w.creator,pre.creator))
    local before=assert(survey.status(w))
    assert(before.status=="awaiting_winter" and not before.winter and equal(before.autumn,q.autumn))
    assert(before.payment.region_id==site and before.payment.source_id=="cyanobacteria")
    assert(near(before.payment.food_before-before.payment.food_after,.001))
    assert(near(before.payment.minerals_before-before.payment.minerals_after,.006))
    before.autumn.home.water_index=0
    assert(survey.status(w).autumn.home.water_index==q.autumn.home.water_index)
    assert(not survey.offer(w) and not survey.commit(w,q.choice_id,"survey",no) and denied==2)
    local resumed=assert(Slots.load(slot))
    assert(equal(w,resumed))
    -- No winter settlement relocation/stock transfer, only a new observation.
    step(w,1);step(resumed,1);step(plain,1)
    assert(equal(w,resumed))
    local result=assert(survey.status(w))
    assert(w.meta.year==18 and result.status=="measured" and result.winter.year==18 and result.winter.season==4)
    assert(result.winter.home.region_id==site and result.winter.refuge.region_id==target)
    assert(result.winter.home.water_condition==winter_home and result.winter.refuge.water_condition
        and result.winter.both_water_conditions==winter_home)
    assert(math.abs(result.winter.home.water_index-expected)<1e-8,tostring(result.winter.home.water_index))
    assert(inhabitants(w,site)==20 and inhabitants(plain,site)==20 and not E.Civilization.region(w,target))
    assert(not survey.status(plain) and not survey.commit(plain,q.choice_id,"survey",no))
    assert(Slots.save(slot,w) and equal(w,assert(Slots.load(slot))))
    step(w,4)
    assert(equal(result,survey.status(w)) and not survey.offer(w))
    -- Lose endpoint before completion: keep earlier genuine work, no inferred winter result.
    assert(survey.commit(missing,q.choice_id,"survey",function() return true end))
    missing.planet.kalduzh_origin.shelter=site
    step(missing,1)
    local interrupted=assert(survey.status(missing))
    assert(interrupted.status=="not_observed" and not interrupted.winter and equal(interrupted.payment,result.payment))
    assert(survey.commit(broken,q.choice_id,"survey",function() return true end))
    local damaged=broken.planet.kalduzh_origin.supply_work.tidal_survey
    damaged.autumn=true
    step(broken,1)
    assert(damaged.status=="not_observed" and not damaged.winter and not survey.status(broken))
    step(older,72)
    assert(not survey.offer(older) and not survey.status(older) and inhabitants(older,site)==20)
    print(("EON K2 TIDAL SURVEY PASS seed=%d %d→%d autumn %.9f→%.9f winter %.9f→%.9f winter-both=%s"):
        format(seed,site,target,q.autumn.home.water_index,q.autumn.refuge.water_index,
            result.winter.home.water_index,result.winter.refuge.water_index,tostring(result.winter.both_water_conditions)))
end
test(1152019,2,12,11,false,.3116466547)
test(15050,3,19,18,true,.3320622743)
