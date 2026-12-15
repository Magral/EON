-- Isolated stock, not part of the surface species, food or biomass indexes.
-- K2's heat/substrate model stands for a chemical resource flux, not a
-- claim that heat alone is food. Capacity and stock are simulation units.
local M={}
local MODEL="k2:experimental-timeline-v1"
local FLUX_MODEL="k2:local-chemical-supply-v1"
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
    if not o or world.meta.year~=0 or o.dark_mats~=nil then return false,"dark_mats_origin_unavailable" end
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
    return true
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
end
return M
