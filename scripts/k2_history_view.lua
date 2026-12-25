-- Presentation only: a retained colonization observation is not a present census.
local M={}
local MODEL="k2:direct-seasonal-passage-v1"
local SURVEY_MODEL=require("scripts.kalduzh_tidal_survey").MODEL
local SEASONS={"весной","летом","осенью","зимой"}

local function positive(n)
    return type(n)=="number" and n>0 and n<math.huge
end
local function stamp(year,season)
    if not positive(year) or year%1~=0 or type(season)~="number" or not SEASONS[season] then return end
    return (year-1)*4+season
end

function M.visit(world,event)
    if not event or event.kind~="kalduzh_dispersal_sustained" or event.source~="adaptation" then return end
    local d=event.data
    if type(d)~="table" or d.target_region_id~=event.region_id or d.source_region_id==d.target_region_id
        or not positive(d.consumed) or not positive(d.sustained_mass) then return end
    local departure=stamp(d.departure_year,d.departure_season)
    local arrival=stamp(d.arrival_year,d.arrival_season)
    local sustained=stamp(event.year,d.sustained_season)
    local p=world.planet
    local regions=p.map.regions
    local o=p.kalduzh_origin
    local t=type(o)=="table" and o.deep_dispersal
    if not departure or not arrival or not sustained or departure>=arrival or arrival>=sustained
        or event.year>world.meta.year or not regions[d.source_region_id] or not regions[d.target_region_id]
        or type(t)~="table" or t.version~=1 or t.model~=MODEL or t.from~=d.source_region_id
        or t.to~=d.target_region_id or type(t.sustained)~="table"
        or t.sustained.year~=event.year or t.sustained.season~=d.sustained_season
        or t.sustained.mass~=d.sustained_mass or t.sustained.intake~=d.consumed then return end

    local c={id="kalduzh_deep_precursor",dispersal=true,region_id=d.target_region_id,from=d.source_region_id,
        alive=t.phase=="settled" and positive(t.population) and t.population<=1,
        lost=t.phase=="lost" and t.population==0,
        biomass=t.population,
        stages={
            {year=d.departure_year,season=d.departure_season,desc="Часть колонии отделилась"},
            {year=d.arrival_year,season=d.arrival_season,desc="Зачатки достигли соседней впадины"},
            {year=event.year,season=d.sustained_season,desc="Впервые выросли на местной пище"},
        }}
    c.ordinary_biomass=c.alive and c.biomass or 0
    return c
end

-- This is a fixed historic comparison, not a current settlement or passage.
-- The structured reference binds the retained fact to this seed, both sites and year.
function M.tidal_visit(world,event)
    if not event or event.kind~="k2_tidal_survey_measured" or event.source~="civilization" then return end
    local d=event.data
    local regions=world.planet.map.regions
    if type(d)~="table" or d.model~=SURVEY_MODEL or d.source_id~="cyanobacteria"
        or not positive(event.year) or event.year%1~=0 or event.year>world.meta.year
        or not positive(event.region_id) or event.region_id%1~=0
        or not positive(d.target_region_id) or d.target_region_id%1~=0 or event.region_id==d.target_region_id
        or type(event.society_id)~="string" or event.society_id==""
        or type(d.settlement_id)~="string" or d.settlement_id==""
        or d.autumn_season~=3 or d.winter_season~=4 or d.food_spent~=.001 or d.mineral_spent~=.006 then return end
    local home,other=regions[event.region_id],regions[d.target_region_id]
    if not home or home.id~=event.region_id or not other or other.id~=d.target_region_id
        or event.ref~=table.concat({"k2-shore",world.meta.seed,d.settlement_id,home.id,other.id,event.year,3},":") then return end
    -- A valid recorded autumn home proves the model had sufficient planetary water.
    -- Classify against the fixed v1 index range, never the present-day coast.
    if d.autumn_home_in_range~=true then return end
    for _,k in ipairs({"autumn_home","autumn_other","winter_home","winter_other"}) do
        local v,flag=d[k.."_index"],d[k.."_in_range"]
        if type(v)~="number" or v~=v or v<0 or v>1 or flag~=(v>=.32 and v<=.78) then return end
    end
    return {survey=true,region_id=home.id,comparison_region_id=other.id,year=event.year}
end

function M.focus_kind(c)
    return c.survey and "TIDAL SURVEY" or c.dispersal and "DISPERSAL" or "INHERITANCE"
end

function M.clear_focus(state)
    if state.history_visit_kind and state.pixel_focus_kind==state.history_visit_kind then
        state.pixel_focus_region,state.pixel_focus_kind=nil,nil
    end
    state.history_visit,state.history_visit_kind,state.history_visit_recipient,state.history_visit_turn=nil,nil,nil,nil
    state.history_visit_delivery,state.history_visit_species=nil,nil
end

function M.stamp(stage)
    return ({"ВЕСНА","ЛЕТО","ОСЕНЬ","ЗИМА"})[stage.season].." · ГОД "..stage.year
end

function M.title()
    return "На соседнем участке начала расти ветвь Кальдужей"
end

function M.description(c)
    local stages=c.stages
    local when=stages[1].year==stages[2].year and SEASONS[stages[2].season]
        or ("в %d-м году %s"):format(stages[2].year,SEASONS[stages[2].season])
    return ("В %d-м году %s часть колонии отделилась от участка %d, а %s достигла впадины в регионе %d. "
        .."В %d-м году %s эта ветвь впервые питалась местными матами и выросла."):format(
        stages[1].year,SEASONS[stages[1].season],c.from,when,c.region_id,
        stages[3].year,SEASONS[stages[3].season])
end

return M
