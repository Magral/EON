-- A first personal deed: build, keep and use an emergency reserve. The
-- store lives at the settlement and only transfers existing food.
local M={}
local EPS=.00001

local function adult(p,year)
    return p and p.status=="resident" and year>=p.adult_year
end

local function index(line)
    local by_id={}
    for _,p in ipairs(line.people) do by_id[p.id]=p end
    return by_id
end

local function descends(p,ancestor,by_id)
    -- Bounded by recorded kin, and stop if a biological edge was never recorded.
    for _=1,32 do
        if not p or p.relation~="biological" or not p.parent_id then return false end
        if p.parent_id==ancestor then return true end
        p=by_id[p.parent_id]
    end
    return false
end

local function event(world,town,p,year,kind,before,after,food_before)
    local map=world.planet and world.planet.map
    local r=map and map.regions[town.region_id]
    local climate=world.planet and world.planet.climate
    local site=r and {id=r.id,biome=r.biome,elevation=r.elevation,moisture=r.moisture,
        biomass=r.biomass,climate_mean_moisture=r.climate_mean_moisture,
        light=math.floor(((climate and climate.insolation) or .80)*12+.5),
        pollution=r.pollution,temperature=r.temperature}
    local era=0
    for _,s in ipairs(world.civilization.societies or {}) do
        if s.id==town.civilization_id then era=s.tech_level or 0; break end
    end
    return {year=year,settlement_id=town.id,region_id=town.region_id,
        kind=kind,person_id=p.id,stock_before=before,stock_after=after,
        food_before=food_before,food_after=town.food,population=town.population,site=site,era=era}
end

local function normal_surplus(town)
    return (town.food_security or 0)>=.96 and math.max(0,(town.food or 0)-town.population*.003) or 0
end

local function store(world,line,town,year,by_id)
    local work=line.reserve
    if not work then
        local founder=line.people[1]
        local amount=math.min(.18,normal_surplus(town)*.20)
        if not adult(founder,year) or year<founder.first_seen+2 or amount<.035 then return end
        local original=town.food
        town.food=original-amount
        work={created=event(world,town,founder,year,"opened_reserve",0,amount,original),
            stock=amount,last_year=year,keeper_id=founder.id}
        line.reserve=work
        founder.reserve_opened=year
        return
    end
    if work.last_year>=year then return end
    -- Perishable game resources are not stored at full value for decades.
    work.stock=work.stock*.94^(year-work.last_year)
    work.last_year=year
    local keeper=by_id[work.keeper_id]
    if not adult(keeper,year) then
        local previous=keeper
        keeper=nil
        for _,p in ipairs(line.people) do
            if adult(p,year) and descends(p,work.created.person_id,by_id) then
                keeper=p
                break
            end
        end
        if not keeper then return end
        keeper.reserve_taken={year=year,from_id=previous and previous.id,region_id=town.region_id,
            settlement_id=town.id,stock=work.stock}
        work.keeper_id=keeper.id
    end
    local before,food=work.stock,town.food or 0
    local deficit=math.max(0,.92-(town.food_security or 0))*town.population/100
    local used=math.min(before,deficit)
    if used>EPS then
        town.food,work.stock=food+used,before-used
        if not keeper.reserve_first_used then
            keeper.reserve_first_used=event(world,town,keeper,year,"released_reserve",before,work.stock,food)
        end
    else
        local added=math.min(math.max(0,.18-before),normal_surplus(town)*.14)
        if added>EPS then town.food,work.stock=food-added,before+added end
    end
end

function M.enable(world)
    world.civilization.figures_work_enabled=true
end

function M.step(world,year)
    local civilization=world.civilization
    local figures=civilization and civilization.figures
    if not figures or civilization.figures_work_enabled~=true or world.meta.year~=year then return end
    local towns={}
    for _,s in ipairs(civilization.settlements or {}) do towns[s.id]=s end
    for _,line in ipairs(figures.lines) do
        local town=towns[line.settlement_id]
        if town and town.population>0 and town.civilization_id==line.society_id and not line.untraced then
            store(world,line,town,year,index(line))
        end
    end
end

return M
