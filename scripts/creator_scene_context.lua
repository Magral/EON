-- Only an explicit event region can ground an environmental illustration.
-- A society, confirmed or otherwise, does not locate a particular event.
local M={}
function M.region(world,event)
    local regions=world.planet.map.regions
    local id=event.region_id
    if type(id)~="number" or id%1~=0 or id<1 or id>#regions then return end
    local region=regions[id]
    if region and region.id==id then return region end
end
return M
