-- Optional experimental movement by a part of an ordinary K2 colony.
-- Habitat fit is a model evaluated on this season's climate, not measured ice.
-- The old test calendar neither proves a trip nor drives seasonal decisions.
local M={}
local MODEL="k2:direct-seasonal-passage-v1"
local MIN_PARENT, DEPARTURE_FRACTION, MIN_FOOD=.18,.04,.25
local function unit(x)
    return type(x)=="number" and x==x and x>=0 and x<=1
end
local function adjacent(a,id)
    for _,other in ipairs(a.neighbors or {}) do if other==id then return true end end
    return false
end

local function direct_route(map,from,to)
    local a,b=map.regions[from],map.regions[to]
    if not a or not b or from==to or not adjacent(a,to) or not adjacent(b,from)
        or not unit(a.elevation) or not unit(b.elevation) then return nil end
    local rise=math.abs(a.elevation-b.elevation)
    if rise<=.18 then return rise>.065 and 2 or 1 end
end

function M.prepare(planet,o,d,profile)
    if not direct_route(planet.map,o.site,d.region_id) or not unit(profile.water)
        or not unit(profile.surface_warmth) or not unit(profile.deep_heat)
        or not unit(profile.salts) then return end
    o.deep_dispersal={version=1,model=MODEL,from=o.site,to=d.region_id,phase="waiting",
        water=profile.water,warmth=profile.surface_warmth,heat=profile.deep_heat,salts=profile.salts}
end

local function live_endpoint(map,r,trip)
    if r.biome~="ocean" or r.elevation>=.40 or not unit(r.seasonal_temperature) then return false end
    local ocean_edges=0
    for _,id in ipairs(r.neighbors or {}) do
        if map.regions[id] and map.regions[id].biome=="ocean" then ocean_edges=ocean_edges+1 end
    end
    local surface=.70*r.seasonal_temperature+.30*trip.warmth
    local warmth=.75*trip.heat+.25*surface
    local salts=trip.salts*(.93+.04*ocean_edges)
    return ocean_edges>=2 and surface<=.34 and trip.water>=.46 and warmth>=.47 and salts>=.24 and salts<=.66
end

local function stamp(year,season)
    return {year=year,season=season}
end

local function fail(t,year,season,why)
    t.lost_population=t.population
    t.population=0
    t.phase="lost"
    t.failure=stamp(year,season)
    t.failure.reason=why
end

function M.season(world,o,source,target,primary,protected_population)
    local t=o.deep_dispersal
    if type(t)~="table" or t.version~=1 or t.model~=MODEL or t.from~=o.site
        or t.to~=target.region_id or not unit(t.water) or not unit(t.warmth)
        or not unit(t.heat) or not unit(t.salts) then return end
    local year,season=world.meta.year+1,world.planet.climate.current_season_index
    if type(season)~="number" or season%1~=0 or season<1 or season>4 then return end
    local map=world.planet.map
    local a,b=map.regions[t.from],map.regions[t.to]
    if not b or not unit(b.elevation) then return end
    local duration=direct_route(map,t.from,t.to)
    local target_wet=live_endpoint(map,b,t)
    local suitable=target_wet and b.elevation>=.18 and t.heat<=.92 and target.current_flux>=.30
    local passage_open=duration and live_endpoint(map,a,t) and target_wet
    if t.phase=="waiting" then
        if not (passage_open and suitable and target.stock>=MIN_FOOD and primary
            and source.current_flux>=.30) then return end
        local ordinary=primary.population-protected_population
        if ordinary<MIN_PARENT then return end
        local sent=ordinary*DEPARTURE_FRACTION
        primary.population=primary.population-sent
        t.departure=stamp(year,season)
        t.departure.mass=sent
        t.departure.duration=duration
        t.elapsed=0
        t.population=sent
        t.phase="travelling"
    elseif t.phase=="travelling" and unit(t.population) and t.population>0 then
        if not passage_open or not suitable or not t.departure or duration~=t.departure.duration then
            return fail(t,year,season,"passage_closed")
        end
        if type(t.elapsed)~="number" or t.elapsed%1~=0 or t.elapsed<0 or t.elapsed>=duration then return end
        t.elapsed=t.elapsed+1
        if t.elapsed==duration then
            t.arrival=stamp(year,season)
            t.arrival.mass=t.population
            t.phase="arrived"
        end
    elseif (t.phase=="arrived" or t.phase=="settled") and unit(t.population) and t.population>0 then
        local before=t.population
        local intake=0
        if suitable then intake=math.min(target.stock,before*.26*.25*target.stock/(target.stock+.28)) end
        target.stock=target.stock-intake
        local capacity=math.min(1,target.capacity*.45)
        local births=intake*.54*math.max(0,1-before/capacity)
        local deaths=before*.045*.25
        t.population=math.max(0,math.min(capacity,before+births-deaths))
        t.last_consumed=intake
        if t.population<.0005 then return fail(t,year,season,"local_sustenance_failed") end
        if t.phase=="arrived" and intake>0 and t.population>before then
            t.phase="settled"
            t.sustained=stamp(year,season)
            t.sustained.intake=intake
            t.sustained.mass=t.population
        end
    end
end

return M
