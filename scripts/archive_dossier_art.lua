-- The small archive illustration belongs to the active card only. Other
-- cards may have the same seed/year, but cannot lend a place to this one.
local M={}

function M.selected_site(world,entry,id)
    if type(id)~="number" or id<1 or id%1~=0
        or not entry or entry.active~=true or not entry.preview then return end
    local meta=world and world.meta
    local map=world and world.planet and world.planet.map
    local regions=map and map.regions
    if not meta or type(regions)~="table" or entry.preview.regions~=regions
        or entry.seed~=meta.seed or entry.year~=meta.year then return end
    local region=regions[id]
    if region and region.id==id then return region end
end

return M
