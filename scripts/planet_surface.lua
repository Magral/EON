local M = {}

local MATERIALS = {
    tundra = { 151, 174, 166 },
    boreal_forest = { 40, 100, 79 },
    temperate_forest = { 48, 126, 62 },
    rainforest = { 37, 144, 73 },
    grassland = { 137, 161, 76 },
    savanna = { 179, 151, 75 },
    desert = { 205, 154, 83 },
    wetland = { 63, 128, 104 },
    alpine = { 143, 157, 165 }
}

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
    local center_column = math.floor(map_x + 0.5)
    local column = (center_column - 1) % columns + 1
    return regions[(row - 1) * columns + column], column, row,
        map_x - center_column, map_y - math.floor(map_y + 0.5)
end

local function soften_material_edge(regions, biome, column, row, dx, dy, columns, rows)
    local factor, radius = 1, 0.18
    local horizontal_distance = 0.5 - math.abs(dx)
    if horizontal_distance < radius then
        local direction = dx >= 0 and 1 or -1
        local neighbor_column = (column - 1 + direction) % columns + 1
        local neighbor = regions[(row - 1) * columns + neighbor_column]
        if neighbor and neighbor.biome ~= biome then
            local t = clamp(horizontal_distance / radius, 0, 1)
            factor = factor * t * t * (3 - 2 * t)
        end
    end

    local vertical_distance = 0.5 - math.abs(dy)
    if vertical_distance < radius then
        local direction = dy >= 0 and 1 or -1
        local neighbor_row = clamp(row + direction, 1, rows)
        local neighbor = regions[(neighbor_row - 1) * columns + column]
        if neighbor and neighbor.biome ~= biome then
            local t = clamp(vertical_distance / radius, 0, 1)
            factor = factor * t * t * (3 - 2 * t)
        end
    end
    return factor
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
                local region, column, row, dx, dy = cell_biome(regions, px, py, width, height,
                    columns, rows)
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
                    local ridge_light = (ridge - 0.5) * (0.34 + upland * 0.48)
                    -- Preserve hard, readable terrain at globe scale. The earlier
                    -- smooth blend collapsed into a soft color wash after projection.
                    relief = (broad - 0.5) * 0.24 + (medium - 0.5) * 0.46 +
                        (fine - 0.5) * 0.62 + ridge_light

                    -- Give biomes distinct material cues while keeping the generated
                    -- climate palette underneath. This breaks up the broad, blurry
                    -- color washes without changing the map's simulation data.
                    local biome = region.biome
                    local material = MATERIALS[biome]
                    if material then
                        -- Keep some live climate color, while making adjacent
                        -- biomes distinguishable at the small globe scale.
                        local edge_factor = soften_material_edge(regions, biome, column, row,
                            dx, dy, columns, rows)
                        local material_mix = ((biome == "desert" or biome == "savanna") and
                            0.30 or 0.26) * edge_factor
                        red = red * (1 - material_mix) + material[1] * material_mix
                        green = green * (1 - material_mix) + material[2] * material_mix
                        blue = blue * (1 - material_mix) + material[3] * material_mix
                    end
                    if biome == "temperate_forest" or biome == "boreal_forest" or
                        biome == "rainforest" or biome == "wetland" then
                        local canopy = clamp((broad * 0.32 + medium * 0.42 + fine * 0.26 - 0.38) * 2.1, 0, 1)
                        red = red * (0.76 + canopy * 0.36)
                        green = green * (0.75 + canopy * 0.62)
                        blue = blue * (0.78 + canopy * 0.34)
                    elseif biome == "desert" or biome == "savanna" then
                        local dune = 1 - math.abs(medium * 2 - 1)
                        local mineral = (broad * 0.48 + fine * 0.52 - 0.5) * 0.24
                        red = red + mineral * 255 * 0.34 + (dune - 0.5) * 19
                        green = green + mineral * 255 * 0.18 + (dune - 0.5) * 11
                        blue = blue - mineral * 255 * 0.32 - (dune - 0.5) * 8
                    end

                    local peaks = clamp((ridge - 0.58) * 4.2, 0, 0.78) * upland
                    local frost = peaks * clamp((0.48 - temperature) * 2.8, 0, 1) * 0.78
                    local stone = peaks * (1 - frost) * 0.34
                    local stone_red, stone_green, stone_blue = 0.74 * 255, 0.68 * 255, 0.57 * 255
                    red = red * (1 - frost - stone) + 0.86 * 255 * frost + stone_red * stone
                    green = green * (1 - frost - stone) + 0.92 * 255 * frost + stone_green * stone
                    blue = blue * (1 - frost - stone) + 0.97 * 255 * frost + stone_blue * stone
                    local average = (red + green + blue) / 3
                    red = average + (red - average) * 1.12
                    green = average + (green - average) * 1.12
                    blue = average + (blue - average) * 1.12
                else
                    relief = (broad - 0.5) * 0.05 + (medium - 0.5) * 0.08 +
                        (fine - 0.5) * 0.035
                end
                local light = land and clamp(1 + relief, 0.56, 1.48) or 1 + relief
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
