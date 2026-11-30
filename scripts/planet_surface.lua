local M = {}

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function noise(x, y, seed)
    local hash = (x * 374761 + y * 668265 + seed * 144269) % 65521
    return ((hash * (hash + 7919)) % 65521) / 65521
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

-- Add deterministic, fine-scale relief to the shared planet raster. This is an
-- EON presentation pass: it never changes region data or the simulation seed.
function M.enhance(rgba, regions, seed, width, height, columns, rows)
    columns, rows = columns or 16, rows or 8
    assert(type(rgba) == "string" and #rgba == width * height * 4,
        "planet surface must be a packed RGBA texture")
    assert(type(regions) == "table" and #regions >= columns * rows,
        "planet surface requires a complete region grid")

    seed = math.floor(math.abs(tonumber(seed) or 1)) % 65521
    local pixels = {}
    local offset = 1
    for py = 0, height - 1 do
        for px = 0, width - 1 do
            local red, green, blue, alpha = string.byte(rgba, offset, offset + 3)
            if alpha > 0 then
                local region = cell_biome(regions, px, py, width, height, columns, rows)
                local land = region and region.biome ~= "ocean"
                local broad = noise(math.floor(px / 24), math.floor(py / 24), seed + 211)
                local medium = noise(math.floor(px / 7), math.floor(py / 7), seed + 887)
                local fine = noise(math.floor(px / 2), math.floor(py / 2), seed + 1597)
                local relief
                if land then
                    local ridge = 1 - math.abs(medium * 2 - 1)
                    relief = (broad - 0.5) * 0.22 + (medium - 0.5) * 0.27 +
                        (fine - 0.5) * 0.12 + (ridge - 0.5) * 0.15
                else
                    relief = (broad - 0.5) * 0.045 + (medium - 0.5) * 0.065
                end
                local light = 1 + relief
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
