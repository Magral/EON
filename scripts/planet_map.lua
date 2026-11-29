local M = {}

M.WIDTH = 256
M.HEIGHT = 128

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function wrap_x(value)
    return ((value - 1) % 16) + 1
end

local function region_at(regions, x, y)
    x = wrap_x(x)
    y = clamp(y, 1, 8)
    return regions[(y - 1) * 16 + x]
end

local function color_at(colors, x, y)
    x = wrap_x(x)
    y = clamp(y, 1, 8)
    return colors[(y - 1) * 16 + x]
end

local function smooth_noise(x, y, seed)
    local gx, gy = math.floor(x / 8), math.floor(y / 8)
    local tx, ty = (x / 8) - gx, (y / 8) - gy
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)

    local function sample(ix, iy)
        local hash = (ix * 374761 + iy * 668265 + seed * 144269) % 2147483647
        hash = (hash * 48271 + 1) % 2147483647
        return hash / 2147483647
    end

    local a = sample(gx, gy) * (1 - tx) + sample(gx + 1, gy) * tx
    local b = sample(gx, gy + 1) * (1 - tx) + sample(gx + 1, gy + 1) * tx
    return a * (1 - ty) + b * ty
end

local function byte(value)
    return math.floor(clamp(value, 0, 1) * 255 + 0.5)
end

local function bilerp(a, b, c, d, tx, ty, key)
    local top = a[key] * (1 - tx) + b[key] * tx
    local bottom = c[key] * (1 - tx) + d[key] * tx
    return top * (1 - ty) + bottom * ty
end

-- Colors use normalized r/g/b fields. Rows in the source map are indexed from north to south.
function M.rasterize(regions, colors, seed, width, height, ocean_color, biome_layer)
    width, height = width or M.WIDTH, height or M.HEIGHT
    seed = math.floor(math.abs(tonumber(seed) or 1)) % 65521
    local pixels = {}
    local output = 0

    for py = 0, height - 1 do
        local v = (py + 0.5) / height
        local ny = (v - 0.5) * 2
        local map_y = 8.5 - v * 8
        local y0 = math.floor(map_y)
        local ty = map_y - y0
        for px = 0, width - 1 do
            local u = (px + 0.5) / width
            local nx = (u - 0.5) * 2
            local edge = 1 - nx * nx - ny * ny
            output = output + 1

            if edge <= 0 then
                pixels[output] = string.char(0, 0, 0, 0)
            else
                local map_x = u * 16 + 0.5
                local x0 = math.floor(map_x)
                local tx = map_x - x0
                local r00, r10 = region_at(regions, x0, y0), region_at(regions, x0 + 1, y0)
                local r01, r11 = region_at(regions, x0, y0 + 1), region_at(regions, x0 + 1, y0 + 1)
                local c00, c10 = color_at(colors, x0, y0), color_at(colors, x0 + 1, y0)
                local c01, c11 = color_at(colors, x0, y0 + 1), color_at(colors, x0 + 1, y0 + 1)
                local red = bilerp(c00, c10, c01, c11, tx, ty, "r")
                local green = bilerp(c00, c10, c01, c11, tx, ty, "g")
                local blue = bilerp(c00, c10, c01, c11, tx, ty, "b")

                if biome_layer then
                    local land00 = r00.biome ~= "ocean" and 1 or 0
                    local land10 = r10.biome ~= "ocean" and 1 or 0
                    local land01 = r01.biome ~= "ocean" and 1 or 0
                    local land11 = r11.biome ~= "ocean" and 1 or 0
                    local land = land00 * (1 - tx) * (1 - ty) + land10 * tx * (1 - ty) +
                        land01 * (1 - tx) * ty + land11 * tx * ty
                    local coast = (smooth_noise(px, py, seed) - 0.5) * 0.14
                    if land < 0.5 + coast then
                        red, green, blue = ocean_color.r, ocean_color.g, ocean_color.b
                    end
                end

                local normal_z = math.sqrt(math.max(0, edge))
                local light = clamp(0.74 + normal_z * 0.20 - nx * 0.08 + ny * 0.05, 0.55, 1.05)
                local texture = 0.97 + smooth_noise(px + 97, py + 31, seed) * 0.06
                local alpha = byte(clamp(edge * 32, 0, 1))
                pixels[output] = string.char(
                    byte(red * light * texture),
                    byte(green * light * texture),
                    byte(blue * light * texture),
                    alpha
                )
            end
        end
    end

    return table.concat(pixels)
end

return M
