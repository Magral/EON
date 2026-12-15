-- Isolated stock, not part of the surface species, food or biomass indexes.
-- K2's heat/substrate model stands for a chemical resource flux, not a
-- claim that heat alone is food. Capacity and stock are simulation units.
local M={}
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

-- Both quantities are local simulation units. Only weighed-out stock
-- becomes food, and population is never generated from an empty record.
local function feed(o,m)
    local c=o.deep_precursor
    if type(c)~="table" or c.version~=1 or c.model~=PRECURSOR_MODEL or c.id~="kalduzh_deep_precursor"
        or c.region_id~=m.region_id or not finite(c.capacity) or c.capacity<=0 or c.capacity>1
        or not finite(c.population) or c.population<0 or c.population>c.capacity then return end
    local demand=c.population*.26*.25
    local intake=math.min(m.stock,demand*m.stock/(m.stock+.28))
    m.stock=m.stock-intake
    c.last_consumed=intake
    local births=intake*.54*(1-c.population/c.capacity)
    local deaths=c.population*.045*.25
    local next_population=c.population+births-deaths
    c.population=next_population>=.0005 and math.min(c.capacity,next_population) or 0
end

-- Continues an existing stock; absence of the optional record is never an
-- instruction to retrofit one, even for an older saved subglacial origin.
function M.season(world)
    local o=subglacial_origin(world)
    local m=o and o.dark_mats
    if type(m)~="table" or m.version~=1 or m.model~=FLUX_MODEL or m.region_id~=o.site
        or type(m.source)~="table" or not unit(m.source.initial_flux)
        or not unit(m.current_flux) or not finite(m.capacity) or m.capacity<=0 or m.capacity>3
        or not finite(m.stock) or m.stock<0 or m.stock>m.capacity then return end
    local flux=math.min(m.source.initial_flux,m.current_flux)
    local growth=m.stock*.40*flux*(1-m.stock/m.capacity)
    local turnover=m.stock*.085
    m.stock=math.max(0,math.min(m.capacity,m.stock+(growth-turnover)*.25))
    feed(o,m)
end
return M
