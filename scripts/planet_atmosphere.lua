-- EON presentation adapter: climate drives the common Visual Core cloud generator.
-- No simulation RNG calls and no changes to the save schema.
local AtmosphereTexture = require "visual_core.atmosphere_texture"
local M = { SIZE = 64 }

local function unit(value)
    return math.max(0, math.min(1, tonumber(value) or 0.5))
end

function M.parameters(world)
    local regions = world.planet.map.regions
    local moisture, temperature, disturbance = 0, 0, 0
    for _, region in ipairs(regions) do
        moisture = moisture + unit(region.moisture)
        temperature = temperature + unit(region.temperature)
        disturbance = disturbance + unit(region.disturbance or 0)
    end
    local count = math.max(1, #regions)
    moisture, temperature, disturbance = moisture / count, temperature / count, disturbance / count
    local style = "day"
    if disturbance >= 0.18 then
        style = "storm"
    elseif temperature <= 0.32 then
        style = "ice"
    elseif temperature >= 0.68 and moisture < 0.42 then
        style = "sunset"
    end
    -- Coarse climate bands bound regeneration costs while preserving differences between worlds.
    local band = math.min(4, math.floor(moisture * 4 + 0.5))
    local density = 0.45 + band * 0.27
    local seed = math.floor(tonumber(world.meta.seed) or 1) % 2147483647
    local key = table.concat({seed, style, band}, ":")
    return seed, style, density, key
end

function M.rasterize(seed, style, density)
    local size = M.SIZE
    local rgba = AtmosphereTexture.generate(size, size, seed, style, density)
    local pixels = {}
    local i = 0
    for y = 0, size - 1 do
        local ny = (y + 0.5) * 2 / size - 1
        for x = 0, size - 1 do
            local nx = (x + 0.5) * 2 / size - 1
            local edge = 1 - nx * nx - ny * ny
            i = i + 1
            -- Preserve the premultiplied RGBA contract and fade before the limb.
            local opacity = math.max(0, math.min(1, edge * 6)) * 0.46
            local r, g, b, a = rgba:byte(i * 4 - 3, i * 4)
            pixels[i] = string.char(math.floor(r * opacity + 0.5),
                math.floor(g * opacity + 0.5), math.floor(b * opacity + 0.5),
                math.floor(a * opacity + 0.5))
        end
    end
    return table.concat(pixels)
end

return M
