Warning: truncated output (original token count: 38777)
Total output lines: 2993

local M = {}

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function noise(x, y, seed)
    local hash = (x * 374761 + y * 668265 + seed * 144269) % 65521
    return ((hash * (hash + 7919)) % 65521) / 65521
end

local function make_field(width, height, cell, seed)
    local columns = math.ceil(width / cell) + 1
    local rows = math.ceil(height / cell) + 1
    local values = {}
    for y = 0, rows - 1 do
        for x = 0, columns - 1 do
            values[y * columns + x + 1] = noise(x, y, seed)
        end
    end
    return { cell = cell, columns = columns, values = values }
end

local function sample_field(field, x, y)
    local gx, gy = math.floor(x / field.cell), math.floor(y / field.cell)
    local tx, ty = (x / field.cell) - gx, (y / field.cell) - gy
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    local nw = gy * field.columns + gx + 1
    local ne, sw = nw + 1, nw + field.columns
    local se = sw + 1
    local a = field.values[nw] * (1 - tx) + field.values[ne] * tx
    local b = field.values[sw] * (1 - tx) + field.values[se] * tx
    return a * (1 - ty) + b * ty
end

local function cell_biome(regions, px, py, width, height, columns, rows)
    local v = (py + 0.5) / height
    local ny = (v - 0.5) * 2
    local row_scale = math.sqrt(math.max(0.0001, 1 - ny * ny))
    local map_y = rows + 0.5 - v * rows
    local row = clamp(math.floor(map_y + 0.5), 1, rows)

    local u = (px + 0.5) / width
    local nx = (u - 0.5) * 2
    local map_x = (columns + 1) * 0.5 + nx * columns * 0.5 / row_scale
    local column = (math.floor(map_x + 0.5) - 1) % columns + 1
    return regions[(row - 1) * columns + column]
end

function M.signature(regions, colors)
    local values = {}
    for index, region in ipairs(regions) do
        local color = colors[index]
        values[index] = table.concat({ region.biome or "",
            tostring(math.floor((color.r or 0) * 16 + 0.5)),
            tostring(math.floor((color.g or 0) * 16 + 0.5)),
            tostring(math.floor((color.b or 0) * 16 + 0.5)),
            tostring(math.floor((region.temperature or 0) * 8 + 0.5)),
            tostring(math.floor((region.elevation or 0) * 8 + 0.5)) }, ",")
    end
    return table.concat(values, ";")
end

-- Add deterministic, fine-scale relief to the shared planet raster. This is an
-- EON presentation pass: it never changes region data or the simulation seed.
function M.enhance(rgba, regions, seed, width, height, columns, rows)
    columns, rows = columns or 16, rows or 8
    assert(type(rgba) == "string" and #rgba == width * height * 4,
        "planet surface must be a packed RGBA texture")
    assert(type(regions) == "table" and #regions >= columns * rows,
        "planet surface requires a complete region grid")

    seed = math.floor(math.abs(tonumber(seed) or 1)) % 65521
    local broad_field = make_field(width, height, 42, seed + 211)
    local medium_field = make_field(width, height, 16, seed + 887)
    local fine_field = make_field(width, height, 3, seed + 1597)
    local pixels = {}
    local offset = 1
    for py = 0, height - 1 do
        for px = 0, width - 1 do
            local red, green, blue, alpha = string.byte(rgba, offset, offset + 3)
            if alpha > 0 then
                local region = cell_biome(regions, px, py, width, height, columns, rows)
                local land = region and region.biome ~= "ocean"
                local broad = sample_field(broad_field, px, py)
                local medium = sample_field(medium_field, px, py)
                local fine = sample_field(fine_field, px, py)
                local relief
                if land then
                    local ridge = 1 - math.abs(medium * 2 - 1)
                    local elevation = region.elevation or 0.5
                    local temperature = region.temperature or 0.5
                    local upland = clamp((elevation - 0.42) * 2.2, 0, 1)
                    local ridge_light = (ridge - 0.5) * (0.25 + upland * 0.32)
                    relief = (broad - 0.5) * 0.20 + (medium - 0.5) * 0.34 +
                        (fine - 0.5) * 0.42 + ridge_light

                    -- Give biomes distinct material cues while keeping the generated
                    -- climate palette underneath. This breaks up the broad, blurry
                    -- color washes without changing the map's simulation data.
                    local biome = region.biome
                    if biome == "temperate_forest" or biome == "boreal_forest" or
                        biome == "rainforest" or biome == "wetland" then
                        local canopy = (medium * 0.56 + fine * 0.44 - 0.5) * 0.28
                        red = red * (1 - canopy * 0.24)
                        green = green * (1 + canopy)
                        blue = blue * (1 - canopy * 0.12)
                    elseif biome == "desert" or biome == "savanna" then
                        local mineral = (broad * 0.62 + fine * 0.38 - 0.5) * 0.15
                        red = red + mineral * 255 * 0.20
                        green = green + mineral * 255 * 0.08
                        blue = blue - mineral * 255 * 0.28
                    end

                    local peaks = clamp((ridge - 0.66) * 3.5, 0, 0.62) * upland
                    local frost = peaks * clamp((0.48 - temperature) * 2.8, 0, 1) * 0.78
                    local stone = peaks * (1 - frost) * 0.34
                    local stone_red, stone_green, stone_blue = 0.74 * 255, 0.68 * 255, 0.57 * 255
                    red = red * (1 - frost - stone) + 0.86 * 255 * frost + stone_red * stone
                    green = green * (1 - frost - stone) + 0.92 * 255 * frost + stone_green * stone
                    blue = blue * (1 - frost - stone) + 0.97 * 255 * frost + stone_blue * stone
                else
                    relief = (broad - 0.5) * 0.05 + (medium - 0.5) * 0.08 +
                        (fine - 0.5) * 0.035
                end
                local light = land and clamp(1 + relief, 0.60, 1.42) or 1 + relief
                red = math.floor(clamp(red * light, 0, 255) + 0.5)
                green = math.floor(clamp(green * light, 0, 255) + 0.5)
                blue = math.floor(clamp(blue * light, 0, 255) + 0.5)
            end
            pixels[#pixels + 1] = string.char(red, green, blue, alpha)
            offset = offset + 4
        end
    end
    return table.concat(pixels)
end

return M
