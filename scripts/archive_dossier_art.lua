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

-- A study inset belongs to the selected, live region of this exact world.
-- It is a reconstruction of a present species, not a census of individuals.
function M.local_life(world,entry,id,supported)
    local region=M.selected_site(world,entry,id)
    local biosphere=world and world.planet and world.planet.biosphere
    if not region or type(supported)~="function" or not biosphere then return end
    local best,amount
    for _,species in ipairs(biosphere.species or {}) do
        local n=(species.populations or {})[id]
        if not species.extinct and type(n)=="number" and n>.5 and n<math.huge
            and supported(species,world.meta.seed) then
            local animal=species.role~="producer"
            local old_animal=best and best.role~="producer"
            if not best or (animal and not old_animal) or (animal==old_animal and n>amount) then
                best,amount=species,n
            end
        end
    end
    return best,amount
end

return M
