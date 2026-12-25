-- Optional local two-season survey; the index is a model proxy, not navigation.
-- No transfers, migration, construction, or claims about a journey.
local Fit=require "scripts.species_habitat_fit"
local Tidal=require "scripts.kalduzh_tidal_stress"
local M={MODEL="k2:local-shore-survey-v1"}
local FOOD,MINERAL,PROTECTED=.001,.006,1
local AUTUMN,WINTER=3,4
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function unit(n) return finite(n) and n>=0 and n<=1 end
local function contains(r,id)
    for _,other in ipairs(r.neighbors or {}) do if other==id then return true end end
    return false
end
local function coast(map,r)
    if not r or r.biome~="ocean" then return false end
    for _,id in ipairs(r.neighbors or {}) do
        if map[id] and map[id].biome~="ocean" then return true end
    end
    return false
end

local function enabled(world)
    local p=world.planet
    local o=p.kalduzh_origin
    local work=type(o)=="table" and o.supply_work
    local cal=type(work)=="table" and work.tidal_survey_calibration
    if type(cal)=="table" and cal.version==1 and unit(cal.water) and unit(cal.surface_warmth)
        and work.tidal_survey_enabled==true and work.version==1 and
        work.model=="k2:local-supply-v1" and work.kind=="tidal" and work.region_id==o.site and
        o.version==1 and o.model=="k2:experimental-timeline-v1" and o.kind=="tidal"
    then return o,work,cal end
end

local function living_town(world,o)
    local c=world.civilization
    for _,v in ipairs(c.societies) do
        local k=v.k2_community
        if v.id==o.community_id and not v.extinct and v.species_id=="kalduzh_precursor"
            and k and k.version==1 and k.habitat=="k2:tidal-community-v1"
            and k.site==o.site and k.technique=="braced_shore_cache" then
            for _,town in ipairs(c.settlements) do
                local l=town.k2_local
                if town.civilization_id==v.id and town.region_id==o.site and
                    finite(town.population) and town.population>0 and l and l.version==1 and
                    l.habitat==k.habitat then return town end
            end
        end
    end
end

-- This uses the same authored liquid index as the scenario, with the
-- temperatures of the actual completed season, not its synthetic witness.
local function measurement(world,o,year,season,profile)
    local map=world.planet.map.regions
    local a,b=map[o.site],map[o.shelter]
    if not a or not b or a.id==b.id or not coast(map,a) or not coast(map,b) or
        not contains(a,b.id) or not contains(b,a.id) or not unit(a.elevation) or
        not unit(b.elevation) or math.abs(a.elevation-b.elevation)>.18 then return end
    local id,s,_,stress=Tidal.measure(world)
    if id~=a.id or not s or not unit(stress) then return end
    local function end_data(r)
        if not unit(r.temperature) or not unit(r.moisture)
            or not unit(r.climate_mean_temperature) or not unit(r.climate_mean_moisture) then return end
        local value=.70*r.temperature+.30*profile.surface_warmth
        local fit=Fit.fitness(s,r)
        return {region_id=r.id,temperature=r.temperature,moisture=r.moisture,water_index=value,
            water_condition=profile.water>=.32 and value>=.32 and value<=.78,
            fitness=fit,excess=math.max(0,Fit.fitness(s,r,r.climate_mean_temperature,r.climate_mean_moisture)-fit)}
    end
    local home,refuge=end_data(a),end_data(b)
    if not home or not refuge then return end
    return {year=year,season=season,home=home,refuge=refuge,
        both_water_conditions=home.water_condition and refuge.water_condition,
        fitness_difference=refuge.fitness-home.fitness}
end

local function local_stock(world,site)
    for _,s in ipairs(world.planet.biosphere.species) do
        if s.id=="cyanobacteria" and s.role=="producer" and not s.extinct
            and type(s.populations)=="table" and finite(s.populations[site]) then return s.populations end
    end
end

local function quote(world)
    local o,work,cal=enabled(world)
    if not o or work.tidal_survey then return end
    local climate,bio=world.planet.climate,world.planet.biosphere
    local year=world.meta.year+1
    if climate.season_index~=WINTER or climate.current_season_index~=AUTUMN or
        bio.current_season_index~=AUTUMN then return end
    local town=living_town(world,o)
    local prior=town and town.k2_local.last_upkeep
    if not prior or prior.year~=year or prior.season~=AUTUMN or prior.region_id~=o.site
        or prior.source_id~="cyanobacteria" or not finite(prior.amount)
        or not finite(prior.requested) or prior.requested<=0 or prior.amount<prior.requested then return end
    local now=measurement(world,o,year,AUTUMN,cal)
    if not now or not now.home.water_condition or now.home.excess<Tidal.OFFER_MIN then return end
    local stock=local_stock(world,o.site)
    local region=world.planet.map.regions[o.site]
    if not stock or stock[o.site]-FOOD<PROTECTED or
        not finite(region.minerals) or region.minerals<MINERAL then return end
    local key=table.concat({"k2-shore",world.meta.seed,town.id,o.site,o.shelter,year,AUTUMN},":")
    return {version=1,choice_id=key,settlement_id=town.id,society_id=town.civilization_id,
        region_id=o.site,target_region_id=o.shelter,autumn=now,food_cost=FOOD,mineral_cost=MINERAL,
        source_id="cyanobacteria"},work,stock,region
end

function M.offer(world)
    local result=quote(world)
    return result
end

function M.commit(world,id,choice,save)
    if choice~="survey" or type(save)~="function" then return nil,"invalid_choice" end
    local r,work,stock,region=quote(world)
    if not r or r.choice_id~=id then return nil,"stale_or_unavailable" end
    local site=r.region_id
    local food,minerals=stock[site],region.minerals
    r.model=M.MODEL
    r.status="awaiting_winter"
    r.payment={region_id=site,source_id=r.source_id,food_before=food,food_after=food-FOOD,
        minerals_before=minerals,minerals_after=minerals-MINERAL,food=FOOD,minerals=MINERAL}
    stock[site],region.minerals=food-FOOD,minerals-MINERAL
    work.tidal_survey=r
    local ok,saved=pcall(save,world)
    if not ok or saved~=true then
        stock[site],region.minerals=food,minerals
        work.tidal_survey=nil
        return nil,"save_failed"
    end
    return true
end

local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end

-- A persisted partial/fabricated row is not a presentable measurement.
local function valid_measurement(v,r,season,cal)
    if type(v)~="table" or v.season~=season or not finite(v.year) or v.year<1 or v.year%1~=0
        or type(v.home)~="table" or type(v.refuge)~="table"
        or v.home.region_id~=r.region_id or v.refuge.region_id~=r.target_region_id then return false end
    for _,x in ipairs({v.home,v.refuge}) do
        if not unit(x.water_index) or not unit(x.fitness) or not unit(x.excess)
            or not unit(x.temperature) or not unit(x.moisture)
            or x.water_index~=.70*x.temperature+.30*cal.surface_warmth
            or x.water_condition~=(cal.water>=.32 and x.water_index>=.32 and x.water_index<=.78) then return false end
    end
    return v.both_water_conditions==(v.home.water_condition and v.refuge.water_condition)
        and v.fitness_difference==v.refuge.fitness-v.home.fitness
end
function M.status(world)
    local _,work,cal=enabled(world)
    local r=work and work.tidal_survey
    if type(r)~="table" or r.version~=1 or r.model~=M.MODEL
        or type(r.choice_id)~="string" or type(r.region_id)~="number"
        or type(r.target_region_id)~="number" or r.region_id==r.target_region_id
        or r.source_id~="cyanobacteria" or not valid_measurement(r.autumn,r,AUTUMN,cal) then return end
    local pay=r.payment
    if type(pay)~="table" or pay.region_id~=r.region_id or pay.source_id~=r.source_id
        or pay.food~=FOOD or pay.minerals~=MINERAL or not finite(pay.food_before)
        or not finite(pay.minerals_before) or pay.food_after~=pay.food_before-FOOD
        or pay.minerals_after~=pay.minerals_before-MINERAL or pay.food_after<PROTECTED
        or pay.minerals_after<0 then return end
    if r.status=="measured" then
        if not valid_measurement(r.winter,r,WINTER,cal) or r.winter.year~=r.autumn.year then return end
    elseif (r.status~="awaiting_winter" and r.status~="not_observed") or r.winter~=nil then return end
    return copy(r)
end

function M.season(world,season)
    if season~=WINTER or world.planet.climate.season_index~=WINTER
        or world.planet.climate.current_season_index~=WINTER
        or world.planet.biosphere.current_season_index~=WINTER then return end
    local o,work,cal=enabled(world)
    local r=work and work.tidal_survey
    if type(r)~="table" or r.version~=1 or r.model~=M.MODEL or r.status~="awaiting_winter" then return end
    local year=world.meta.year+1
    local town=living_town(world,o)
    if not valid_measurement(r.autumn,r,AUTUMN,cal) or r.autumn.year~=year or not town or
        town.id~=r.settlement_id or town.civilization_id~=r.society_id or
        o.site~=r.region_id or o.shelter~=r.target_region_id then
        r.status="not_observed"
        return
    end
    local winter=measurement(world,o,year,season,cal)
    if not winter then r.status="not_observed";return end
    r.winter=winter
    r.status="measured"
end
return M
