local M = {}

local MATERIALS = {
    tundra = { 179, 205, 228 },
    boreal_forest = { 26, 91, 70 },
    temperate_forest = { 34, 138, 52 },
    rainforest = { 10, 161, 64 },
    grassland = { 206, 199, 66 },
    savanna = { 237, 137, 45 },
    desert = { 245, 167, 48 },
    wetland = { 32, 151, 154 },
    alpine = { 210, 226, 240 }
}

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

function M.material_color(biome, temperature, moisture)
    local material = MATERIALS[biome]
    if not material then return nil end
    local red, green, blue = material[1], material[2], material[3]
    if temperature ~= nil and moisture ~= nil then
        local hot = clamp((temperature - 0.5) * 1.8, 0, 1)
        local cold = clamp((0.45 - temperature) * 1.8, 0, 1)
        local dry = clamp((0.55 - moisture) * 1.8, 0, 1)
        local wet = clamp((moisture - 0.5) * 1.8, 0, 1)
        local function tint(target, amount)
            red = red * (1 - amount) + target[1] * amount
            green = green * (1 - amount) + target[2] * amount
            blue = blue * (1 - amount) + target[3] * amount
        end
        if biome == "boreal_forest" or biome == "temperate_forest" or biome == "rainforest" then
            tint({ 222, 164, 59 }, hot * dry * 0.40)
            tint({ 22, 163, 109 }, hot * wet * 0.30)
            tint({ 100, 158, 194 }, cold * wet * 0.28)
            tint({ 153, 164, 98 }, cold * dry * 0.22)
        elseif biome == "grassland" then
            tint({ 235, 174, 53 }, hot * dry * 0.34)
            tint({ 77, 165, 91 }, wet * 0.15)
            tint({ 171, 202, 220 }, cold * 0.20)
        end
    end
    return red / 255, green / 255, blue / 255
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
    local index = (row - 1) * columns + column
    return regions[index], map_x, map_y
end

local function material_at(materials, row, column, columns, rows, fallback_red, fallback_green, fallback_blue)
    row = clamp(row, 1, rows)
    column = (column - 1) % columns + 1
    local material = materials[(row - 1) * columns + column]
    if material then return material[1], material[2], material[3] end
    return fallback_red, fallback_green, fallback_blue
end

local function sample_material(materials, map_x, map_y, columns, rows, fallback_red, fallback_green, fallback_blue)
    local x0, y0 = math.floor(map_x), clamp(math.floor(map_y), 1, rows)
    local tx, ty = map_x - math.floor(map_x), map_y - math.floor(map_y)
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    local r00, g00, b00 = material_at(materials, y0, x0, columns, rows, fallback_red, fallback_green, fallback_blue)
    local r10, g10, b10 = material_at(materials, y0, x0 + 1, columns, rows, fallback_red, fallback_green, fallback_blue)
    local r01, g01, b01 = material_at(materials, y0 + 1, x0, columns, rows, fallback_red, fallback_green, fallback_blue)
    local r11, g11, b11 = material_at(materials, y0 + 1, x0 + 1, columns, rows, fallback_red, fallback_green, fallback_blue)
    local red_top = r00 * (1 - tx) + r10 * tx
    local green_top = g00 * (1 - tx) + g10 * tx
    local blue_top = b00 * (1 - tx) + b10 * tx
    local red_bottom = r01 * (1 - tx) + r11 * tx
    local green_bottom = g01 * (1 - tx) + g11 * tx
    local blue_bottom = b01 * (1 - tx) + b11 * tx
    return red_top * (1 - ty) + red_bottom * ty,
        green_top * (1 - ty) + green_bottom * ty,
        blue_top * (1 - ty) + blue_bottom * ty
end

-- Add deterministic, fine-scale relief to the shared planet raster. This is an
-- EON presentation pass: it never changes region data or the simulation seed.
function M.enhance(rgba, regions, seed, width, height, columns, rows, strength)
    columns, rows = columns or 16, rows or 8
    strength = clamp(tonumber(strength) or 1, 0, 1)
    assert(type(rgba) == "string" and #rgba == width * height * 4,
        "planet surface must be a packed RGBA texture")
    assert(type(regions) == "table" and #regions >= columns * rows,
        "planet surface requires a complete region grid")
    if strength == 0 then return rgba end

    seed = math.floor(math.abs(tonumber(seed) or 1)) % 65521
    local biome_materials = {}
    for index, region in ipairs(regions) do
        local red, green, blue = M.material_color(region.biome, region.temperature, region.moisture)
        if red then biome_materials[index] = { red * 255, green * 255, blue * 255 } end
    end
    local broad_field = make_field(width, height, 42, seed + 211)
    local medium_field = make_field(width, height, 16, seed + 887)
    local fine_field = make_field(width, height, 3, seed + 1597)
    local pixels = {}
    local offset = 1
    for py = 0, height - 1 do
        for px = 0, width - 1 do
            local red, green, blue, alpha = string.byte(rgba, offset, offset + 3)
            if alpha > 0 then
                local region, map_x, map_y = cell_biome(regions, px, py, width, height, columns, rows)
                local land = region and region.biome ~= "ocean"
                local broad = sample_field(broad_field, px, py)
                local medium = sample_field(medium_field, px, py)
                local fine = sample_field(fine_field, px, py)
                local relief
                if land then
                    local ridge = 1 - math.abs(medium * 2 - 1)
                    local elevation = region.elevation or 0.5
                    local temperature = region.temperature or 0.5
                    -- Combine regional geology with broad procedural elevation so
                    -- mountain forms connect across the surface instead of reading
                    -- as isolated bright flecks.
                    local terrain_height = clamp(elevation * 0.64 + broad * 0.22 + medium * 0.14, 0, 1)
                    local upland = clamp((terrain_height - 0.44) * 2.6, 0, 1)
                    local ridge_light = (ridge - 0.5) * (0.34 + upland * 0.48)
                    -- Shape broad ridges with a fixed upper-left light. A directional
                    -- slope cue gives the surface form instead of another layer of grain.
                    local east_south = sample_field(medium_field, math.min(width - 1, px + 7), math.min(height - 1, py + 7))
                    local broad_southeast = sample_field(broad_field, math.min(width - 1, px + 18), math.min(height - 1, py + 18))
                    local hillshade = (medium - east_south) * 0.78 +
                        (broad - broad_southeast) * 0.28
                    -- Preserve readable terrain at globe scale. Fine variation stays
                    -- restrained while the larger terrain fields carry the shading.
                    relief = ((broad - 0.5) * 0.42 + (medium - 0.5) * 0.54 +
                        (fine - 0.5) * 0.08 + ridge_light + hillshade) * strength

                    -- Give biomes distinct material cues while keeping the generated
                    -- climate palette underneath. This breaks up the broad, blurry
                    -- color washes without changing the map's simulation data.
                    local biome = region.biome
                    if biome == "temperate_forest" or biome == "boreal_forest" or
                        biome == "rainforest" or biome == "wetland" then
                        local canopy = clamp((broad * 0.32 + medium * 0.42 + fine * 0.26 - 0.38) * 2.1, 0, 1)
                        red = red * (1 + ((0.76 + canopy * 0.36) - 1) * strength)
                        green = green * (1 + ((0.75 + canopy * 0.62) - 1) * strength)
                        blue = blue * (1 + ((0.78 + canopy * 0.34) - 1) * strength)
                    elseif biome == "desert" or biome == "savanna" then
                        local dune = 1 - math.abs(medium * 2 - 1)
                        local mineral = (broad * 0.48 + fine * 0.52 - 0.5) * 0.24
                        red = red + (mineral * 255 * 0.34 + (dune - 0.5) * 19) * strength
                        green = green + (mineral * 255 * 0.18 + (dune - 0.5) * 11) * strength
                        blue = blue - (mineral * 255 * 0.32 + (dune - 0.5) * 8) * strength
                    end

                    -- Keep the seed palette, while anchoring each region to its
                    -- climate-aware biome material so adjacent biomes read clearly
                    -- at globe scale instead of dissolving into one color wash.
                    local material_red, material_green, material_blue = sample_material(
                        biome_materials, map_x, map_y, columns, rows, red, green, blue)
                    local material_mix = 0.34 * strength
                    red = red * (1 - material_mix) + material_red * material_mix
                    green = green * (1 - material_mix) + material_green * material_mix
                    blue = blue * (1 - material_mix) + material_blue * material_mix

                    -- Fine topographic bands make broad uplands legible at globe
                    -- scale; the restrained line weight avoids political-map borders.
                    local contour_phase = terrain_height * 11
                    local contour_distance = math.abs((contour_phase - math.floor(contour_phase)) - 0.5)
                    local contour = clamp((0.085 - contour_distance) / 0.085, 0, 1) *
                        upland * 0.38 * strength
                    red = red * (1 - contour * 0.64)
                    green = green * (1 - contour * 0.52)
                    blue = blue * (1 - contour * 0.38)

                    local peaks = clamp((ridge - 0.58) * 4.2, 0, 0.78) * upland * strength
                    local frost = peaks * clamp((0.48 - temperature) * 2.8, 0, 1) * 0.78
                    local stone = peaks * (1 - frost) * 0.34
                    local stone_red, stone_green, stone_blue = 0.74 * 255, 0.68 * 255, 0.57 * 255
                    red = red * (1 - frost - stone) + 0.86 * 255 * frost + stone_red * stone
                    green = green * (1 - frost - stone) + 0.92 * 255 * frost + stone_green * stone
                    blue = blue * (1 - frost - stone) + 0.97 * 255 * frost + stone_blue * stone
                    local average = (red + green + blue) / 3
                    red = average + (red - average) * (1 + 0.30 * strength)
                    green = average + (green - average) * (1 + 0.30 * strength)
                    blue = average + (blue - average) * (1 + 0.30 * strength)
                else
                    relief = ((broad - 0.5) * 0.05 + (medium - 0.5) * 0.08 +
                        (fine - 0.5) * 0.035) * strength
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
