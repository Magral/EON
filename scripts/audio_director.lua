local M = {}

local OCEAN = { ocean = true, coast = true, reef = true, shallows = true }
local FOREST = { forest = true, rainforest = true, woodland = true, grassland = true, savanna = true }

function M.ambience_for_biome(biome)
    if OCEAN[biome] then return "ocean" end
    if FOREST[biome] then return "forest" end
    return "planet"
end

function M.resolve(world, region_index)
    local planet = world and world.planet or {}
    local biosphere = planet.biosphere or {}
    local recovery = biosphere.recovery_state or {}
    local climate = planet.climate or {}
    local region = planet.map and planet.map.regions and planet.map.regions[region_index or 1]
    local anomaly = math.abs(tonumber(climate.global_temperature_anomaly) or 0)
    local disturbance = region and (tonumber(region.disturbance) or 0) or 0
    local crisis = (world and world.planetary and world.planetary.outcome ~= nil) or
        recovery.active == true or anomaly >= 0.65 or disturbance >= 0.6
    return {
        ambience = M.ambience_for_biome(region and region.biome),
        crisis = crisis == true
    }
end

function M.transition(previous, current, simulation_paused)
    local ambience_changed = not previous or previous.ambience ~= current.ambience
    local crisis_started = not simulation_paused and current.crisis and (not previous or not previous.crisis)
    return {
        start_ambience = ambience_changed,
        start_crisis = crisis_started
    }
end

return M
