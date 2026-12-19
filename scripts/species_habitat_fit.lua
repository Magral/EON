-- The shared habitat terms used by survival and read-only stress diagnostics.
local M={}
local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end
function M.suitability(species, region, temperature, moisture)
    local habitat = species.habitats and species.habitats[region.biome] or 0.05
    local traits = species.traits or {}
    local optimum = traits.thermal_optimum or 0.5
    local tolerance = math.max(0.1, traits.tolerance or 0.5)
    local thermal_fit = clamp(1 - math.abs((temperature or region.temperature or 0.5) - optimum) / tolerance, 0.05, 1)
    local moisture_optimum = traits.moisture_optimum or 0.5
    local moisture_tolerance = math.max(0.28, tolerance * 0.95)
    local moisture_fit = clamp(1 - math.abs((moisture or region.moisture or 0.5) - moisture_optimum) / moisture_tolerance, 0.25, 1)
    return clamp(habitat * (0.55 + thermal_fit * 0.45) * (0.65 + moisture_fit * 0.35), 0, 1)
end
function M.fitness(species, region, temperature, moisture)
    return M.suitability(species, region, temperature, moisture) * (0.72 + (species.traits.resilience or 0.5) * 0.28)
end
return M
