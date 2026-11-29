-- Deterministic visual identity derived from the planet seed and its climate.
-- This module is presentation-only and never consumes simulation RNG state.
local M = {}

local MODULUS = 2147483647
local MULTIPLIER = 48271
local BIOMES = {
    "ocean", "tundra", "boreal_forest", "temperate_forest", "rainforest",
    "grassland", "savanna", "desert", "wetland", "alpine"
}

local PALETTES = {
    {
        ocean={0.025,0.13,0.27}, tundra={0.66,0.82,0.87}, boreal_forest={0.06,0.31,0.25},
        temperate_forest={0.12,0.54,0.28}, rainforest={0.02,0.45,0.24}, grassland={0.50,0.66,0.22},
        savanna={0.77,0.55,0.18}, desert={0.83,0.39,0.17}, wetland={0.10,0.51,0.48}, alpine={0.53,0.67,0.81}
    },
    {
        ocean={0.035,0.10,0.30}, tundra={0.65,0.78,0.88}, boreal_forest={0.08,0.29,0.34},
        temperate_forest={0.15,0.48,0.38}, rainforest={0.05,0.40,0.38}, grassland={0.53,0.64,0.34},
        savanna={0.75,0.52,0.27}, desert={0.79,0.35,0.24}, wetland={0.12,0.48,0.55}, alpine={0.57,0.68,0.82}
    },
    {
        ocean={0.08,0.12,0.29}, tundra={0.72,0.78,0.88}, boreal_forest={0.16,0.27,0.38},
        temperate_forest={0.22,0.42,0.43}, rainforest={0.12,0.35,0.44}, grassland={0.56,0.59,0.40},
        savanna={0.72,0.49,0.31}, desert={0.76,0.34,0.29}, wetland={0.17,0.43,0.58}, alpine={0.63,0.70,0.83}
    },
    {
        ocean={0.025,0.16,0.22}, tundra={0.72,0.83,0.78}, boreal_forest={0.07,0.35,0.24},
        temperate_forest={0.12,0.57,0.24}, rainforest={0.03,0.49,0.21}, grassland={0.53,0.70,0.20},
        savanna={0.82,0.61,0.16}, desert={0.88,0.42,0.14}, wetland={0.09,0.58,0.42}, alpine={0.59,0.73,0.79}
    },
    {
        ocean={0.035,0.12,0.34}, tundra={0.72,0.80,0.90}, boreal_forest={0.10,0.30,0.39},
        temperate_forest={0.18,0.47,0.45}, rainforest={0.09,0.39,0.48}, grassland={0.57,0.62,0.40},
        savanna={0.79,0.51,0.27}, desert={0.85,0.36,0.22}, wetland={0.14,0.47,0.60}, alpine={0.63,0.72,0.86}
    }
}

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function rng(seed, label)
    local state = math.floor(math.abs(tonumber(seed) or 1)) % (MODULUS - 1) + 1
    for index = 1, #label do
        state = (state * 33 + string.byte(label, index)) % (MODULUS - 1) + 1
    end
    return function(low, high)
        state = (state * MULTIPLIER) % MODULUS
        return low + math.floor((state - 1) / (MODULUS - 1) * (high - low + 1))
    end
end

local function copy_climate(world)
    local regions = world and world.planet and world.planet.map and world.planet.map.regions or {}
    local temperature, moisture, oceans = 0, 0, 0
    for index = 1, #regions do
        local region = regions[index]
        temperature = temperature + clamp(tonumber(region.temperature) or 0.5, 0, 1)
        moisture = moisture + clamp(tonumber(region.moisture) or 0.5, 0, 1)
        if region.biome == "ocean" then oceans = oceans + 1 end
    end
    local count = math.max(1, #regions)
    return temperature / count, moisture / count, oceans / count,
        tonumber(world and world.planet and world.planet.climate and world.planet.climate.global_temperature_anomaly) or 0
end

function M.planet(world)
    local seed = world and world.meta and world.meta.seed or 1
    local choose = rng(seed, "eon.presentation.biome-palette.v1")
    local palette_id = choose(1, #PALETTES)
    local temperature, moisture, ocean_share, anomaly = copy_climate(world)
    local warm = clamp((temperature - 0.5) * 0.22 + anomaly * 0.035, -0.12, 0.12)
    local humid = clamp((moisture - 0.5) * 0.18, -0.09, 0.09)
    local palette = {}

    for index = 1, #BIOMES do
        local biome = BIOMES[index]
        local source = PALETTES[palette_id][biome]
        local red = source[1] * (1 + warm * 0.72 + (1 - moisture) * 0.025)
        local green = source[2] * (1 - math.abs(warm) * 0.12 + humid * 0.22)
        local blue = source[3] * (1 - warm * 0.62 + humid * 0.18)
        if biome == "ocean" then
            blue = blue * (0.92 + ocean_share * 0.10)
            green = green * (0.94 + moisture * 0.08)
        end
        palette[biome] = {
            r=clamp(red,0,1), g=clamp(green,0,1), b=clamp(blue,0,1)
        }
    end

    local signature = table.concat({
        tostring(palette_id),
        tostring(math.floor(temperature * 16 + 0.5)),
        tostring(math.floor(moisture * 16 + 0.5)),
        tostring(math.floor(ocean_share * 16 + 0.5)),
        tostring(math.floor(anomaly * 8 + 0.5))
    }, ":")

    return {
        palette_id = palette_id,
        signature = signature,
        biome_colors = palette
    }
end

local ROLE_HUES = {
    producer=112, herbivore=78, detritivore=36, scavenger=24,
    omnivore=190, consumer=196, predator=8
}

local function hue_color(hue, saturation, value)
    local chroma = value * saturation
    local section = (hue % 360) / 60
    local x = chroma * (1 - math.abs((section % 2) - 1))
    local red, green, blue = 0, 0, 0
    if section < 1 then red, green = chroma, x
    elseif section < 2 then red, green = x, chroma
    elseif section < 3 then green, blue = chroma, x
    elseif section < 4 then green, blue = x, chroma
    elseif section < 5 then red, blue = x, chroma
    else red, blue = chroma, x end
    local offset = value - chroma
    return { r=red+offset, g=green+offset, b=blue+offset }
end

function M.species(species, world_seed)
    species = species or {}
    local id = tostring(species.id or "unknown")
    local choose = rng(world_seed or 1, "eon.presentation.species.v1:" .. id)
    local role = species.role or "omnivore"
    local traits = species.traits or {}
    local hue = ((ROLE_HUES[role] or 190) + choose(-18, 18)) % 360
    local body = choose(1, 4)
    local size = clamp(tonumber(traits.size) or 0.5, 0, 1)
    local scale = 0.84 + size * 0.32
    local body_x = scale * (body == 2 and 1.12 or (body == 3 and 0.90 or 1))
    local body_y = scale * (body == 4 and 1.14 or (body == 1 and 0.92 or 1))
    local size_class = size < 0.34 and "малый" or (size > 0.68 and "крупный" or "средний")
    return {
        hue = hue,
        color = hue_color(hue, 0.58, 0.92),
        body = body,
        body_scale_x = body_x,
        body_scale_y = body_y,
        appendages = role == "producer" and choose(1, 4) or choose(2, 8),
        markings = choose(0, 3),
        size_class = size_class,
        glow = clamp((tonumber(traits.immunity) or 0.2) * 0.7 +
            (tonumber(traits.attack) or 0.2) * 0.3, 0, 1)
    }
end

return M
