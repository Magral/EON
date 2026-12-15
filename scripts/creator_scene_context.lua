-- Select scenery for a decision without changing its simulated scope.
local M={}

function M.region(world,event)
    local regions=world.planet.map.regions
    if event.region_id then return regions[event.region_id] end
    if event.kind~="insight" then return end
    local largest
    for _,town in ipairs(world.civilization.settlements) do
        if town.civilization_id==event.society_id and town.population>0 and regions[town.region_id]
            and (not largest or town.population>largest.population
                or (town.population==largest.population and town.region_id<largest.region_id)) then
            largest=town
        end
    end
    return largest and regions[largest.region_id]
end

return M
