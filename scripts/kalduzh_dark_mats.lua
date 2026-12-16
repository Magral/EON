-- Isolated stock, not part of the surface species, food or biomass indexes.
-- K2's heat/substrate model stands for a chemical resource flux, not a
-- claim that heat alone is food. Capacity and stock are simulation units.
local M={CAPTURE_ID="k2-origin-capture-v1",CAPTURE_SEASONS=4}
local MODEL="k2:experimental-timeline-v1"
local FLUX_MODEL="k2:local-chemical-supply-v1"
local PRECURSOR_MODEL="k2:deep-precursor-v1"
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function unit(n) return finite(n) and n>=0 and n<=1 end
local function subglacial_origin(world)
    local p=world.planet
    local o=p and p.kalduzh_origin
    if type(o)=="table" and o.version==1 and o.kind=="subglacial" and o.model==MODEL
        and o.site~=o.shelter and p.map.regions[o.site] then return o end
end

-- Only called while preparing a freshly screened inactive slot.
function M.seed(world,evidence)
    local o=subglacial_origin(world)
    if not o or world.meta.year~=0 or o.dark_mats~=nil or o.deep_precursor~=nil then return false,"dark_mats_origin_unavailable" end
    if type(evidence)~="table" or evidence.region_id~=o.site or evidence.window_id~="test:tick:0"
        or not unit(evidence.deep_heat) or not unit(evidence.substrate) or not unit(evidence.salts)
        or not unit(evidence.flux) or evidence.flux~=evidence.deep_heat*evidence.substrate
        or evidence.flux<.30 or evidence.salts<.24 or evidence.salts>.66 then
        return false,"dark_mats_source_unavailable"
    end
    local capacity=.5+evidence.flux*2.5
    o.dark_mats={
        version=1,model=FLUX_MODEL,region_id=o.site,
        source={window_id=evidence.window_id,deep_heat=evidence.deep_heat,substrate=evidence.substrate,
            salts=evidence.salts,initial_flux=evidence.flux},
        current_flux=evidence.flux,capacity=capacity,stock=capacity*.18
    }
    -- A valid niche can support the primary stock without yet storing
    -- enough food to start the consumer. Its only site is the source;
    -- a route to shelter is not a census or a second source of food.
    if o.dark_mats.stock>=.25 then
        o.deep_precursor={
            version=1,model=PRECURSOR_MODEL,id="kalduzh_deep_precursor",region_id=o.site,
            population=.12,capacity=math.min(1,capacity*.45),last_consumed=0
        }
    end
    return true
end

local function mats(o)
    local m=o and o.dark_mats
    if type(m)=="table" and m.version==1 and m.model==FLUX_MODEL and m.region_id==o.site
        and type(m.source)=="table" and unit(m.source.initial_flux) and unit(m.current_flux)
        and finite(m.capacity) and m.capacity>0 and m.capacity<=3
        and finite(m.stock) and m.stock>=0 and m.stock<=m.capacity then return m end
end

local function precursor(o,m)
    local c=o.deep_precursor
    if type(c)=="table" and c.version==1 and c.model==PRECURSOR_MODEL and c.id=="kalduzh_deep_precursor"
        and c.region_id==m.region_id and finite(c.capacity) and c.capacity>0 and c.capacity<=1
        and finite(c.population) and c.population>=0 and c.population<=c.capacity then return c end
end

function M.capture_site(world)
    local o=subglacial_origin(world)
    local m=mats(o)
    local c=m and precursor(o,m)
    if c and c.population>=.0005 and m.stock>=.25 then return o.site,m.stock,c.population end
end

local function active_capture(world,o)
    local r=world.creator and world.creator.kalduzh_capture
    if type(r)=="table" and r.version==1 and r.event_id==M.CAPTURE_ID and
        r.choice=="boost_capture" and r.region_id==o.site and finite(r.remaining)
        and r.remaining>0 and r.remaining<=M.CAPTURE_SEASONS and r.remaining==math.floor(r.remaining)
        and finite(r.consumed) and finite(r.extra_consumed) then return r end
end

-- Both quantities are local simulation units. Only weighed-out stock
-- becomes food, and population is never generated from an empty record.
local function feed(o,m,boost)
    local c=precursor(o,m)
    if not c then return end
    local demand=c.population*.26*.25
    local available=demand*m.stock/(m.stock+.28)
    local base=math.min(m.stock,available)
    local intake=boost and math.min(m.stock,available*1.30) or base
    m.stock=m.stock-intake
    c.last_consumed=intake
    if boost then
        boost.consumed=boost.consumed+intake
        -- Local mechanical delta before this feeding, not a claim about
        -- a separate world's eventual population or survival.
        boost.extra_consumed=boost.extra_consumed+(intake-base)
    end
    local births=intake*.54*(1-c.population/c.capacity)
    local deaths=c.population*.045*.25
    local next_population=c.population+births-deaths
    c.population=next_population>=.0005 and math.min(c.capacity,next_population) or 0
    return intake
end

-- Only a real Biosphere season consumes one slot of the existing effect.
-- A depleted colony or vanished mats cannot extend the window.
function M.season(world)
    local o=subglacial_origin(world)
    if not o then return end
    local boost=active_capture(world,o)
    if boost then boost.remaining=boost.remaining-1 end
    local m=mats(o)
    if not m then return end
    local flux=math.min(m.source.initial_flux,m.current_flux)
    local growth=m.stock*.40*flux*(1-m.stock/m.capacity)
    local turnover=m.stock*.085
    m.stock=math.max(0,math.min(m.capacity,m.stock+(growth-turnover)*.25))
    local intake=feed(o,m,boost)
    if boost and boost.remaining==0 and intake~=nil then
        boost.final_intake=intake
        boost.final_season=world.planet.climate.current_season_index
    end
end
return M
