-- Presentation only. Never seeds a legacy save, mutates the stock, or
-- attaches a current-world value to the Creator's saved historical receipt.
local M={}
local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<math.huge
end

function M.read(planet)
    local o=planet and planet.kalduzh_origin
    if type(o)~="table" or o.version~=1 or o.kind~="subglacial"
        or o.model~="k2:experimental-timeline-v1" or o.site==o.shelter then return end
    local m=o.dark_mats
    if type(m)~="table" or m.version~=1 or m.model~="k2:local-chemical-supply-v1"
        or not finite(m.region_id) or m.region_id~=o.site
        or not finite(m.stock) or not finite(m.capacity)
        or m.capacity<=0 or m.capacity>3 or m.stock<0 or m.stock>m.capacity then return end
    local r=planet.map and planet.map.regions and planet.map.regions[m.region_id]
    if not r or r.id~=m.region_id then return end
    return {region_id=r.id,stock=m.stock,capacity=m.capacity}
end

-- The subglacial consumer is a local record, not a surface species.
-- A recorded zero is different from a save that never recorded a colony.
function M.colony(planet)
    local food=M.read(planet)
    if not food then return end
    local c=planet.kalduzh_origin.deep_precursor
    if type(c)~="table" or c.version~=1 or c.model~="k2:deep-precursor-v1"
        or c.id~="kalduzh_deep_precursor" or c.region_id~=food.region_id
        or not finite(c.capacity) or c.capacity<=0 or c.capacity>1
        or not finite(c.population) or c.population<0 or c.population>c.capacity then return end
    local morph=c.microshield
    local living_morph
    if type(morph)=="table" and morph.version==1 and morph.id=="kalduzh_microshield"
        and morph.region_id==c.region_id and finite(morph.population) and morph.population>0
        and morph.population<=c.population and finite(morph.cumulative_birth) and morph.cumulative_birth>=0
        and (morph.stage=="founded" or (morph.stage=="inherited" and morph.cumulative_birth>0)) then
        living_morph={id=morph.id,biomass=morph.population,stage=morph.stage,
            share=morph.population/c.population}
    end
    return {id=c.id,region_id=c.region_id,biomass=c.population,alive=c.population>0,
        ordinary_biomass=c.population-(living_morph and living_morph.biomass or 0),microshield=living_morph}
end

return M
