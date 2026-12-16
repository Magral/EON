-- Real fresh slots, actual paid autumn/winter, retained chapter only for winter proof.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local View=require "scripts.chronicle_view"
local Sites=require "scripts.k2_history_view"
local Survey=E.TidalSurvey
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
if not sys or not sys.get_save_file then
    local dir=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,name) return dir.."/"..name end,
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
local function page(w)
    local found
    for _,event in ipairs(w.chronicle.entries) do
        if event.kind=="k2_tidal_survey_measured" then assert(not found);found=event end
    end
    return found
end
local function test(seed,slot,home,other,both)
    local w=assert(Slots.create_from_preview(slot,assert(Slots.preview_kalduzh_world(seed,"tidal"))))
    step(w,71)
    local offer=assert(Survey.offer(w))
    local skipped,failed,broken=copy(w),copy(w),copy(w)
    assert(not page(w))
    local function pay(world,save)
        assert(Survey.commit(world,offer.choice_id,"survey",save))
    end
    pay(w,function(real) return Slots.save(slot,real) end)
    E.Chronicle.collect(w)
    assert(not page(w))
    local saved=assert(Slots.load(slot))
    assert(not page(saved))
    local expired=copy(w)
    expired.planet.kalduzh_origin.supply_work.tidal_survey_enabled=nil
    pay(failed,function() return true end)
    failed.planet.kalduzh_origin.shelter=home
    pay(broken,function() return true end)
    broken.planet.kalduzh_origin.supply_work.tidal_survey.payment.food_after=99
    for _,k in ipairs({w,saved,skipped,failed,broken,expired}) do step(k,1) end
    local e=assert(page(w)); local r=assert(Survey.status(w)); local d=e.data
    assert(e.id==page(saved).id and e.ref==offer.choice_id and e.source=="civilization" and e.year==18)
    assert(e.society_id==r.society_id and d.settlement_id==r.settlement_id and e.region_id==home and d.target_region_id==other)
    assert(d.autumn_season==3 and d.winter_season==4 and d.autumn_home_in_range and d.autumn_other_in_range)
    assert(d.winter_home_index==r.winter.home.water_index and d.winter_other_index==r.winter.refuge.water_index)
    assert(d.winter_home_in_range==both and d.winter_other_in_range and d.food_spent==.001 and d.mineral_spent==.006)
    local got,cause=View.links(w,e.id)
    assert(got==e and cause.kind=="founding" and cause.society_id==e.society_id and cause.region_id==e.region_id)
    assert(View.category(e)=="Общество" and View.art(e)=="insight")
    local mapped=assert(Sites.tidal_visit(w,e))
    assert(mapped.survey and mapped.region_id==home and mapped.comparison_region_id==other
        and mapped.year==18 and Sites.focus_kind(mapped)=="TIDAL SURVEY")
    assert(mapped.route==nil and mapped.alive==nil and mapped.settlement==nil)
    mapped.comparison_region_id=home
    assert(Sites.tidal_visit(w,e).comparison_region_id==other)
    local corrupted=copy(e)
    corrupted.data.winter_home_in_range=not d.winter_home_in_range
    assert(not Sites.tidal_visit(w,corrupted))
    corrupted=copy(e)
    corrupted.ref=corrupted.ref:gsub("k2%-shore:%d+","k2-shore:77")
    assert(not Sites.tidal_visit(w,corrupted))
    corrupted=copy(e)
    corrupted.data.target_region_id=home
    assert(not Sites.tidal_visit(w,corrupted))
    local ui={history_visit=e.id,history_visit_kind="TIDAL SURVEY",pixel_focus_region=home,pixel_focus_kind="TIDAL SURVEY"}
    Sites.clear_focus(ui)
    assert(not next(ui))
    ui.pixel_focus_region,ui.pixel_focus_kind=home,"ORIGIN"
    Sites.clear_focus(ui)
    assert(ui.pixel_focus_region==home and ui.pixel_focus_kind=="ORIGIN")
    local prose=View.detail(e,w)
    assert(prose:find("Община выделила корм и минералы",1,true)
        and prose:find(both and "показатели обоих берегов остались" or "у своего берега показатель вышел",1,true))
    for _,no in ipairs({"маршрут","корабль","безопас","пересел","замёрз","голод","%","РЕГИОН"}) do
        assert(not prose:find(no,1,true))
    end
    assert(Slots.save(slot,w))
    local again=assert(Slots.load(slot))
    for _=1,3 do E.Chronicle.collect(again) end
    assert(View.detail(assert(page(again)),again)==prose and page(again).id==e.id)
    step(again,8)
    assert(page(again).id==e.id)
    assert(not page(skipped) and not page(expired) and not page(failed) and not page(broken))
    assert(Survey.status(failed).status=="not_observed")
    -- Losing the optional raw record or present-day habitat after the chapter has no retroactive effect.
    again.planet.kalduzh_origin.supply_work.tidal_survey=nil
    again.planet.map.regions[home].biome="grassland"
    E.Chronicle.collect(again)
    assert(View.detail(assert(page(again)),again)==prose)
    local old=assert(Sites.tidal_visit(again,page(again)))
    assert(old.region_id==home and old.comparison_region_id==other and old.year==18)
    local removed=again.planet.map.regions[other]
    again.planet.map.regions[other]=nil
    assert(not Sites.tidal_visit(again,page(again)))
    again.planet.map.regions[other]=removed
    print(("PASS tidal Chronicle %d y18 r%d / r%d: %s"):format(seed,home,other,prose))
end
test(1152019,2,12,11,false)
test(15050,3,19,18,true)
