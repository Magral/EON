local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local P=require "scripts.strategic_projects"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function near(a,b)return math.abs(a-b)<1e-10 end
local function save()return true end
local function pick(list,family)
    for _,q in ipairs(list)do if q.family==family then return q end end
end
local function record(w,family,kind)
    for _,e in ipairs(T.strategic_journal(w)) do
        if e.data.family==family and e.kind==kind then return e end
    end
end
local function important(phase)
    return phase=="chapter" or phase=="choice" or phase=="community_result" or phase=="outcome"
end
local function until_year(w,goal,settle)
    local stops=0
    for _=1,130 do
        local r=T.status(w)
        if w.meta.year>=goal and not w.creator.pending and (not settle or not r or r.phase~="seeking") then return w,stops end
        if not r or r.phase~="seeking" then
            if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
            elseif r and r.phase=="choice" and r.choice_kind=="community" then
                w=assert(T.resolve_community(w,r.choice_id,"delegate",save))
            end
            r=assert(T.start(w))
            if important(r.phase) then stops=stops+1 end
        end
        if r.phase=="seeking" then
            local world,next= T.advance_detached(w,save)
            assert(world,next);w=world
            if important(next.phase) then stops=stops+1 end
        end
    end
    error("ordinary turn did not reach requested stop")
end
local function natural(seed,year)
    local w=assert(W.new_standard(seed,true,true))
    while #w.civilization.settlements==0 and w.meta.year<year do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    local count=0
    for _=1,10 do
        local r=assert(T.start(w))
        while r.phase=="seeking" do
            local a,b=T.advance_detached(w,save)
            assert(a,b);w,r=a,b
        end
        if important(r.phase) then count=count+1 end
        if r.phase=="choice" then
            if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
            elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",save)) end
        end
        if count==5 then break end
    end
    assert(count==5 and w.meta.year==year, "not an actual 5th early turn")
    return w
end
local View=require "scripts.strategic_project_panel"
local ui={
    box=function() error("a locator must not open a sheet") end,
    text=function() error("a locator must not open a sheet") end,
    button=function(s,x,y,width,height,label,id)
        assert(x-width/2>=s.geometry.side_left and x+width/2<=s.geometry.width and y-height/2>=0)
        s.buttons[id]={x=x,w=width,label=label}
    end
}
local function locator(w,r,slot)
    return {world=w,world_index=slot or 1,selected_region=r,turn_clock=true,view="map",
        layer="biome",pixel_paint={cam={mode="orbit"}}}
end
local function draw(s,width)
    local side=width==1200 and 312 or 232
    s.buttons,s.geometry={},{width=width,height=540,side_left=width-side-20,side_width=side}
    View.draw(s,s.geometry,ui)
    return s.buttons
end
local function find_action(s)
    local region
    assert(View.action(s,"projects_find",function() error("finding projects must not save") end,
        function(_,r) region=r end))
    assert(not s.projects_sheet)
    return region
end
local function no_plans(w)
    return next(T.available_plan_regions(w))==nil
end
assert(no_plans(W.new_standard(87867631,true,true)) and no_plans(E.WorldGen.generate(87867631)))

local function locator_checks(w,year,region)
    local base=E.Save.boundary_stamp(w)
    local raw,stamp=T.available_plan_regions,E.Save.boundary_stamp
    local rebuilds,elapsed=0,0
    T.available_plan_regions=function(world)
        rebuilds=rebuilds+1
        local start=os.clock()
        E.Save.boundary_stamp=function()error("map discovery attempted a quote stamp")end
        local x=raw(world)
        E.Save.boundary_stamp=stamp
        elapsed=elapsed+(os.clock()-start)
        return x
    end
    local where=locator(w,1)
    local found=draw(where,1200)
    assert(found.projects_find and found.projects_find.label=="НАЙТИ ПРОЕКТЫ" and not found.projects_open)
    assert(where.projects_locator.sites.ids[1]==region and rebuilds==1)
    for _=1,20 do assert(draw(where,960).projects_find) end
    where.pixel_paint.cam.mode="ground";assert(not draw(where,1200).projects_find)
    where.pixel_paint.cam.mode="orbit";assert(draw(where,1200).projects_find and rebuilds==1)
    where.view="region";assert(not draw(where,1200).projects_find)
    where.view="map";assert(draw(where,1200).projects_find and rebuilds==1)
    assert(find_action(where)==region and where.selected_region==region)
    local selected=draw(where,1200)
    assert(selected.projects_open and rebuilds==1 and w.meta.year==year and stamp(w)==base)
    if selected.projects_find then
        local a,b=selected.projects_open,selected.projects_find
        assert(a.x+a.w/2<b.x-b.w/2)
    end
    local insufficient=copy(w)
    insufficient.creator.influence=0
    assert(no_plans(insufficient),"cannot mark a place with only unaffordable alternatives")
    where.selected_region=1
    assert(draw(where,1200).projects_find)
    where.world,where.world_index=insufficient,2
    assert(find_action(where)==nil and where.selected_region==1)
    assert(not draw(where,1200).projects_find and not where.projects_locator)
    where.world,where.world_index=w,1
    where.history_visit=1
    assert(not draw(where,1200).projects_find and not where.projects_locator)
    where.history_visit=nil
    assert(draw(where,1200).projects_find)
    local pending=copy(w)
    pending.creator.pending={id=1,year=year}
    assert(no_plans(pending))
    assert(stamp(w)==base)
    T.available_plan_regions=raw
    print(("PROJECT LOCATOR %d y%d: no hashing, 1 rebuild through 20 redraws+orbit/ground/panorama, %.3f ms mean across %d read builds; no offers in the no-Echo and pending controls"):
        format(w.meta.seed,year,elapsed*1000/rebuilds,rebuilds))
end
local cases={{87867631,150,95,111},{1466206,118,75,76}}
for _,case in ipairs(cases) do if not arg or not arg[1] or tonumber(arg[1])==case[1] then
    local seed,year,region,dest=unpack(case)
    local w=natural(seed,year)
    locator_checks(w,year,region)
    local original=E.Save.boundary_stamp(w)
    local quoted=assert(E.Save.civic_quote_stamp(w))
    if w.chronicle.local_nornik_cohort~=nil then assert(quoted~=original) end
    local offers=T.strategic_offers(w,region)
    local a,b=assert(pick(offers,"workshop_program")),assert(pick(offers,"outreach_program"))
    assert(a.available and b.available and a.cost==6 and a.cost==b.cost and b.destination==dest
        and a.stamp==quoted and b.stamp==quoted and E.Save.boundary_stamp(w)==original)
    assert(not pick(offers,"workshop_retool") and not pick(offers,"outreach_lesson"))
    local failed,why=T.support_project(w,a,function()return false end)
    assert(not failed and why=="strategic_save_failed" and E.Save.boundary_stamp(w)==original)
    local first=assert(T.support_project(w,a,save))
    local second=assert(T.support_project(w,b,save))
    assert(w.meta.year==first.meta.year and near(w.creator.influence-first.creator.influence,6))
    assert(near(w.creator.influence-second.creator.influence,6))
    assert(not pick(P.offers(first,region),"outreach_program") and not pick(P.offers(second,region),"workshop_program"))
    assert(not T.available_plan_regions(first)[region] and not T.available_plan_regions(second)[region],
        "a course already in work is not a new local plan")
    local map=locator(w,1)
    assert(draw(map,1200).projects_find)
    local prior=map.project_marks
    map.world=second
    local working=draw(map,1200)
    local saved=E.Save.boundary_stamp(second)
    assert(map.project_marks~=prior and map.projects_locator.target==region)
    assert(working.projects_find.label=="НАЙТИ РАБОТЫ" and T.running_project_regions(second)[region]
        and not T.running_project_regions(w)[region])
    assert(map.project_marks.year==prior.year and map.project_marks.season==prior.season)
    assert(find_action(map)==region and E.Save.boundary_stamp(second)==saved)
    local stamp=E.Save.boundary_stamp
    E.Save.boundary_stamp=function() error("running work locator must not stamp") end
    assert(T.running_project_regions(second)[region])
    local pending=copy(second)
    pending.creator.pending={id=1,year=year}
    assert(next(T.running_project_regions(pending))==nil)
    E.Save.boundary_stamp=stamp
    local absent=copy(second)
    for _,town in ipairs(absent.civilization.settlements) do
        if town.id==b.other then town.population=0 end
    end
    assert(not T.running_project_regions(absent)[region], "a job without its recipient is not findable")
    local control=until_year(copy(w),year+1)
    local as,bs
    first,as=until_year(first,year+1)
    second,bs=until_year(second,year+1)
    local native=assert(E.Civilization.region(control,region))
    local school_a=assert(E.Civilization.region(first,region))
    local school_b=assert(E.Civilization.region(second,region))
    assert(near(native.science.knowledge,school_a.science.knowledge)
        and near(native.science.knowledge,school_b.science.knowledge))
    assert(record(first,"workshop_program","strategic_work").data.measure.ordinary_school_work>0)
    assert(record(second,"outreach_program","strategic_work").data.measure.ordinary_school_work>0)
    local a2,b2
    first,a2=until_year(first,year+2,true)
    second,b2=until_year(second,year+2,true)
    assert(first.meta.year==year+2 and second.meta.year==year+2)
    assert(not T.running_project_regions(first)[region] and not T.running_project_regions(second)[region])
    local fo,so=T.strategic_offers(first,region),T.strategic_offers(second,region)
    local f=assert(pick(fo,"workshop_retool"))
    local s=assert(pick(so,"outreach_lesson"))
    assert(f.available and s.available and not pick(fo,s.family) and not pick(so,f.family))
    assert(f.cost==0 and s.cost==0 and s.recipient_materials==.02)
    local blind_a=until_year(copy(first),year+3)
    local blind_b=until_year(copy(second),year+3)
    local do_a=assert(T.support_project(first,f,save))
    local do_b=assert(T.support_project(second,s,save))
    assert(first.creator.influence==do_a.creator.influence and second.creator.influence==do_b.creator.influence)
    local a3,b3
    do_a,a3=until_year(do_a,year+3,true)
    do_b,b3=until_year(do_b,year+3,true)
    assert(as+a2+a3<=10 and bs+b2+b3<=10)
    assert(do_a.meta.year==year+3 and do_b.meta.year==year+3)
    local x=record(do_a,"workshop_retool","strategic_work").data.measure
    local y=record(do_b,"outreach_lesson","strategic_work").data.measure
    local _,shop=E.Civilization.region(do_a,region)
    local _,shop_old=E.Civilization.region(blind_a,region)
    local g=E.Civilization.region(do_b,dest)
    local g_old=E.Civilization.region(blind_b,dest)
    assert(near(shop.technology.industry-shop_old.technology.industry,x.industry_added))
    assert(near(x.materials,.20) and x.industry_added>0 and near(x.industry_added,x.materials*x.coefficient))
    assert(near(x.material_before-x.material_after,x.materials))
    assert(near(y.material_before-y.material_after,y.materials)
        and near(y.recipient_before-y.recipient_after,y.recipient_materials))
    assert(near(g.science.knowledge-g_old.science.knowledge,y.knowledge)
        and y.from==s.town and y.to==s.other and near(y.materials,.06) and near(y.recipient_materials,.02))
    assert(not pick(T.strategic_offers(do_a,region),f.family) and not pick(T.strategic_offers(do_b,region),s.family))
    print(("SCHOOL EARLY A/B %d y%d r%d→r%d: ordinary work preserved; workshop .20 local materials → %.9f industry vs %.9f ordinary; outreach .06/.02 materials → %.9f real copied knowledge y%d, %d/%d additional stops after 5"):
        format(seed,year,region,dest,x.industry_added,x.ordinary_industry_equivalent,y.knowledge,year+3,as+a2+a3,bs+b2+b3))
end end
