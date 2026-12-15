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

return M
