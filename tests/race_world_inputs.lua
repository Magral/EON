-- Report the geometry actually available to race-first design; not a viability test.
-- Run from project root: luajit tests/race_world_inputs.lua [SEED ...]
local E = require "scripts.eon"
local PlanetMap = require "scripts.planet_map"

local seeds, seen = {}, {}
if #arg == 0 then
    for i = 1, 32 do seeds[i] = i * 104729 end
else
    assert(#arg <= 64, "provide 1–64 seeds")
    for i, value in ipairs(arg) do
        local seed = tonumber(value)
        assert(seed and seed == math.floor(seed) and seed >= 1 and seed <= 2147483646 and not seen[seed],
            "invalid or repeated seed")
        seeds[i], seen[seed] = seed, true
    end
end

print("seed\tgen\twater_inventory\tregions\tocean\tcoastal_ocean\trender_ice\tdesert\twetland")
for _, seed in ipairs(seeds) do
    local world = E.WorldGen.generate(seed)
    local map, profile = world.planet.map, world.planet.profile
    local lightweight_map = E.WorldGen.map_for_seed(seed, world.meta.generator_version)
    local ocean, coastal, render_ice, desert, wetland = 0, 0, 0, 0, 0
    for index, region in ipairs(map.regions) do
        local other = lightweight_map.regions[index]
        assert(other.id == region.id and other.biome == region.biome and other.elevation == region.elevation,
            "lightweight and full world maps disagree at " .. seed .. ":" .. region.id)
        if region.biome == "ocean" then
            ocean = ocean + 1
            if PlanetMap.sea_ice_strength(region) > 0 then render_ice = render_ice + 1 end
            for _, neighbor_id in ipairs(region.neighbors) do
                if map.regions[neighbor_id].biome ~= "ocean" then
                    coastal = coastal + 1
                    break
                end
            end
        elseif region.biome == "desert" then desert = desert + 1
        elseif region.biome == "wetland" then wetland = wetland + 1 end
    end
    print(table.concat({seed, world.meta.generator_version, string.format("%.6f", profile.water_inventory),
        #map.regions, ocean, coastal, render_ice, desert, wetland}, "\t"))
end
