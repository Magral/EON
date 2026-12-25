-- An opted-in local game model, not world v6 hydrology or a calculation of
-- day/night. Units are normalized design units; no water extraction or travel.
local M={MODEL="shaorn:pan-water-v1"}
local COOL_LIMIT=.60
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function unit(n) return finite(n) and n>=0 and n<=1 end
local function id(n) return finite(n) and n>=1 and n%1==0 end
local function regions(world)
    local p=type(world)=="table" and world.planet
    return type(p)=="table" and type(p.map)=="table" and p.map.regions
end
local function land(map,i)
    local r=id(i) and map[i]
    if type(r)=="table" and r.id==i and type(r.biome)=="string" and r.biome~="ocean" then return r end
end
local function has_neighbor(r,i)
    if type(r.neighbors)~="table" then return false end
    for _,v in ipairs(r.neighbors) do if v==i then return true end end
    return false
end
local function linked(a,b) return has_neighbor(a,b.id) and has_neighbor(b,a.id) end
local function relief(p) return .08+.10*(1-p.atmosphere_density) end

-- One genuine dry depression on the generated land graph, with a different
-- uphill fresh-water collector feeding a neighboring shelf. Missing shape
-- does not make the entire planet inhospitable; this only tests this start.
function M.inspect(world)
    local map=regions(world)
    local planet=type(world)=="table" and world.planet
    local p=type(planet)=="table" and planet.profile
    if type(map)~="table" or #map<1 or type(p)~="table" or not unit(p.water_inventory)
        or not unit(p.atmosphere_density) then return nil,"unknown_inputs" end
    if p.water_inventory==0 then return nil,"local_inventory_below_floor" end
    -- A zero limit for very dry profiles, without altering the ordinary v6 range.
    local availability=math.min(1,p.water_inventory/.30)
    local unknown,too_hot,too_dry=false,false,false
    for i,r in ipairs(map) do
        if type(r)~="table" or type(r.biome)~="string" or not unit(r.elevation)
            or not unit(r.climate_mean_moisture) or not unit(r.climate_mean_temperature)
            or type(r.neighbors)~="table" or r.id~=i then return nil,"unknown_inputs" end
    end
    for _,pan in ipairs(map) do
        if pan.biome=="desert" and pan.climate_mean_moisture<=.32 and pan.climate_mean_temperature>=.55 then
            local closed=#pan.neighbors>=3
            local rim=1
            local seen={}
            for _,j in ipairs(pan.neighbors) do
                local n=land(map,j)
                if not n or n.elevation<=pan.elevation+.010 or seen[j] or not linked(pan,n) then
                    if not (id(j) and map[j]) then unknown=true end
                    closed=false;break
                end
                seen[j]=true
                rim=math.min(rim,n.elevation-pan.elevation)
            end
            if closed then
                for _,j in ipairs(pan.neighbors) do
                    local home=land(map,j)
                    if home and home.climate_mean_moisture<=.55 and home.climate_mean_temperature>=.47
                        and home.elevation-pan.elevation<=.15 then
                        for _,k in ipairs(home.neighbors) do
                            -- Feed must be separate, above the shelf and outside the pan's immediate rim.
                            local feed=land(map,k)
                            if feed and k~=pan.id and k~=home.id and not seen[k] and linked(home,feed)
                                and feed.climate_mean_moisture>=.53 and feed.elevation-home.elevation>=.025 then
                                local amount=math.min(.18,2.4*(feed.climate_mean_moisture-.44)*
                                    (feed.elevation-home.elevation)*(.65+.70*p.water_inventory)*availability)
                                local raw=math.min(.35,rim*(.75+p.water_inventory)*availability)
                                local cool=relief(p)
                                -- A ceiling on initial compatibility, with a small seasonal
                                -- allowance. Actual opening has to match live seasonal data.
                                if math.max(home.climate_mean_temperature,pan.climate_mean_temperature)-cool>COOL_LIMIT+.075 then
                                    too_hot=true
                                elseif amount<.035 or raw<.025 then
                                    too_dry=true
                                else
                                    return {home_id=home.id,pan_id=pan.id,catchment_id=feed.id,rim_height=rim,
                                        fresh_start=amount,saline_start=raw,cool_relief=cool}
                                end
                            elseif not (id(k) and map[k]) then unknown=true end
                        end
                    end
                end
            end
        end
    end
    return nil,unknown and "unknown_inputs" or too_hot and "thermal_preflight" or
        too_dry and "local_inventory_below_floor" or "no_compatible_water_geometry"
end

function M.enable(world)
    local meta=world and world.meta
    local p=world and world.planet
    local climate=p and p.climate
    -- Starting after a fraction of year zero is not entering a fresh origin.
    if not meta or meta.year~=0 or meta.schema_version~=2 or meta.generator_version~=6
        or not p or not climate or climate.season_index~=1 or climate.current_season_index~=1
        or not p.biosphere or p.biosphere.current_season_index~=nil
        or p.kalduzh_origin~=nil or p.shaorn_origin~=nil then return false,"not_fresh" end
    local q,why=M.inspect(world)
    if not q then return false,why end
    p.shaorn_origin={version=1,model=M.MODEL,kind="salt_pan",seed=meta.seed,
        home_id=q.home_id,pan_id=q.pan_id,catchment_id=q.catchment_id,rim_height=q.rim_height,
        cool_relief=q.cool_relief,precursor_watch_enabled=true,crossing_enabled=true,
        potable={class="potable",region_id=q.home_id,initial=q.fresh_start,amount=q.fresh_start},
        raw={class="raw_saline",region_id=q.pan_id,initial=q.saline_start,amount=q.saline_start}}
    return true
end
local function stock(r,class,location)
    return type(r)=="table" and r.class==class and r.region_id==location
        and unit(r.initial) and r.initial>0 and unit(r.amount) and r.amount<=r.initial
end
local function state(world)
    local p=type(world)=="table" and world.planet
    local meta=type(world)=="table" and world.meta
    local o=type(p)=="table" and p.shaorn_origin
    if type(meta)~="table" or type(o)~="table" or o.version~=1 or o.model~=M.MODEL or o.kind~="salt_pan" or o.seed~=meta.seed
        or not id(o.home_id) or not id(o.pan_id) or not id(o.catchment_id)
        or o.home_id==o.pan_id or o.pan_id==o.catchment_id or o.catchment_id==o.home_id
        or not unit(o.cool_relief) or o.cool_relief<.08 or o.cool_relief>.18
        or not unit(o.rim_height) or not stock(o.potable,"potable",o.home_id)
        or not stock(o.raw,"raw_saline",o.pan_id) then return end
    return o
end

function M.season(world,s)
    local o=state(world)
    if not o or not id(s) or s>4 then return end
    local climate,bio=world.planet.climate,world.planet.biosphere
    if not finite(world.meta.year) or type(climate)~="table" or type(bio)~="table"
        or climate.current_season_index~=s or climate.season_index~=s or bio.current_season_index~=s then return end
    local year=world.meta.year+1
    local tick=(year-1)*4+s
    if o.last~=nil and (type(o.last)~="table" or not id(o.last.tick) or o.last.tick>=tick) then return end
    local map=regions(world)
    local a=type(map)=="table" and land(map,o.home_id)
    local b=type(map)=="table" and land(map,o.pan_id)
    local now={tick=tick,year=year,season=s,phase="unknown",
        fresh_before=o.potable.amount,raw_before=o.raw.amount}
    if a and b and unit(a.temperature) and unit(a.moisture) and unit(b.temperature) and unit(b.moisture) then
        local low_heat=math.max(a.temperature,b.temperature)-o.cool_relief
        now.home_temperature,now.pan_temperature,now.cool_load=a.temperature,b.temperature,low_heat
        -- Finite evaporation only. Nothing moves between sites/classes or
        -- refills automatically from humidity or the planet water number.
        o.potable.amount=o.potable.amount*(1-(.015+.025*a.temperature)*(1-a.moisture))
        o.raw.amount=o.raw.amount*(1-(.030+.04*b.temperature)*(1-b.moisture))
        now.phase=not linked(a,b) and "closed_edge" or
            low_heat>COOL_LIMIT and "closed_heat" or "open_cooling"
    end
    now.fresh_after,now.raw_after=o.potable.amount,o.raw.amount
    o.last=now
    return true
end

local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
function M.status(world)
    local o=state(world)
    if o and o.last~=nil and (type(o.last)~="table" or not id(o.last.tick)
        or (o.last.phase~="unknown" and o.last.phase~="closed_edge" and o.last.phase~="closed_heat"
            and o.last.phase~="open_cooling")) then return end
    return o and copy(o)
end
return M
