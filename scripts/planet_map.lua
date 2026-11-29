local M = {}

M.WIDTH = 224
M.HEIGHT = 112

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

local function noise_sample(ix, iy, salt)
    local hash = (ix * 374761 + iy * 668265 + salt) % 2147483647
    return ((hash * 48271 + 1) % 2147483647) / 2147483647
end

local function smooth_noise(x, y, salt)
    local gx, gy = math.floor(x / 8), math.floor(y / 8)
    local tx, ty = (x / 8) - gx, (y / 8) - gy
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)

    local a = noise_sample(gx, gy, salt) * (1 - tx) + noise_sample(gx + 1, gy, salt) * tx
    local b = noise_sample(gx, gy + 1, salt) * (1 - tx) + noise_sample(gx + 1, gy + 1, salt) * tx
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
    local terrain_salt = (seed + 2609) * 144269
    local detail_salt = (seed + 4099) * 144269
    local cloud_salt = (seed + 1201) * 144269
    local coast_salt = (seed + 419) * 144269
    local shore_salt = (seed + 887) * 144269
    local pixels = {}
    local output = 0

    for py = 0, height - 1 do
        local v = (py + 0.5) / height
        local ny = (v - 0.5) * 2
        local row_scale = math.sqrt(1 - ny * ny)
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
                -- Match the row-dependent longitude of the interactive map markers.
                local map_x = 8.5 + nx * 8 / row_scale
                local x0 = math.floor(map_x)
                local tx = map_x - x0
                local r00, r10 = region_at(regions, x0, y0), region_at(regions, x0 + 1, y0)
                local r01, r11 = region_at(regions, x0, y0 + 1), region_at(regions, x0 + 1, y0 + 1)
                local c00, c10 = color_at(colors, x0, y0), color_at(colors, x0 + 1, y0)
                local c01, c11 = color_at(colors, x0, y0 + 1), color_at(colors, x0 + 1, y0 + 1)
                local red = bilerp(c00, c10, c01, c11, tx, ty, "r")
                local green = bilerp(c00, c10, c01, c11, tx, ty, "g")
                local blue = bilerp(c00, c10, c01, c11, tx, ty, "b")

                local land00 = r00.biome ~= "ocean" and 1 or 0
                local land10 = r10.biome ~= "ocean" and 1 or 0
                local land01 = r01.biome ~= "ocean" and 1 or 0
                local land11 = r11.biome ~= "ocean" and 1 or 0
                local land = land00 * (1 - tx) * (1 - ty) + land10 * tx * (1 - ty) +
                    land01 * (1 - tx) * ty + land11 * tx * ty
                -- Share a few deterministic noise fields across relief, water and cloud detail.
                -- Recomputing many independent fields for every pixel stalled mobile rendering.
                local terrain = smooth_noise(px * 0.24 + 131, py * 0.24 - 47, terrain_salt)
                local detail = smooth_noise(px * 0.88 + 89, py * 0.88 + 173, detail_salt)
                local cloud = biome_layer and smooth_noise(px * 0.32 + 41, py * 0.32 - 17, cloud_salt) or 0
                local broad_coast = (smooth_noise(px * 0.52, py * 0.52, coast_salt) - 0.5) * 0.30
                local broken_coast = (smooth_noise(px * 2.1, py * 2.1, shore_salt) - 0.5) * 0.12
                local shoreline = 0.5 + broad_coast + broken_coast

                if land < shoreline then
                    local depth = clamp((shoreline - land) / math.max(0.18, shoreline), 0, 1)
                    local shallows = clamp(1 - (shoreline - land) / 0.12, 0, 1)
                    local deep_tint = 0.86 - depth * 0.19 + terrain * 0.14
                    local reef = shallows * (0.45 + detail * 0.25)
                    red = ocean_color.r * deep_tint * (1 - reef) + 0.04 * reef
                    green = ocean_color.g * deep_tint * (1 - reef) + 0.66 * reef
                    blue = ocean_color.b * deep_tint * (1 - reef) + 0.69 * reef
                else
                    local coastal_sand = clamp(1 - (land - shoreline) / 0.12, 0, 1) *
                        (biome_layer and 0.15 or 0.07)
                    red = red * (1 - coastal_sand) + 0.78 * coastal_sand
                    green = green * (1 - coastal_sand) + 0.68 * coastal_sand
                    blue = blue * (1 - coastal_sand) + 0.42 * coastal_sand

                    if biome_layer then
                        local elevation = terrain
                        local ridge_noise = detail
                        local ridge = 1 - math.abs(ridge_noise * 2 - 1)
                        local upland = clamp((elevation - 0.43) * 1.65, 0, 0.40)
                        local peaks = clamp((ridge - 0.74) * 3.1, 0, 0.42) *
                            clamp((elevation - 0.45) * 2.1, 0, 1)
                        local relief = 0.62 + elevation * 0.54 + (detail - 0.5) * 0.22
                        local mountain = math.min(0.38, upland * 0.36 + peaks * 0.56)
                        red, green, blue = red * relief, green * relief, blue * relief
                        red = red * (1 - mountain) + 0.78 * mountain
                        green = green * (1 - mountain) + 0.80 * mountain
                        blue = blue * (1 - mountain) + 0.72 * mountain

                        local river_noise = detail
                        local river = clamp((0.022 - math.abs(river_noise - 0.5)) / 0.022, 0, 1) *
                            clamp((land - shoreline - 0.025) * 6, 0, 1)
                        river = river * 0.42
                        red = red * (1 - river) + 0.06 * river
                        green = green * (1 - river) + 0.64 * river
                        blue = blue * (1 - river) + 0.78 * river
                    end
                end

                local normal_z = math.sqrt(math.max(0, edge))
                local light = clamp(0.63 + normal_z * 0.35 - nx * 0.20 + ny * 0.17, 0.38, 1.12)
                local atmosphere = (1 - normal_z) ^ 5 * clamp(0.44 - nx * 0.24 + ny * 0.26, 0.12, 0.88)
                local texture = 0.84 + terrain * 0.30
                local cloud_alpha = biome_layer and clamp((cloud + detail * 0.25 - 0.82) * 1.30, 0, 0.43) or 0
                local sun_glint = clamp((detail - 0.90) * 1.0, 0, 0.08)
                local alpha = byte(clamp(edge * 32, 0, 1))

                red, green, blue = red * light * texture, green * light * texture, blue * light * texture
                red = red * (1 - cloud_alpha) + cloud_alpha + sun_glint * 0.12
                green = green * (1 - cloud_alpha) + cloud_alpha + sun_glint * 0.28
                blue = blue * (1 - cloud_alpha) + cloud_alpha + sun_glint * 0.38
                red = red * (1 - atmosphere) + 0.29 * atmosphere
                green = green * (1 - atmosphere) + 0.72 * atmosphere
                blue = blue * (1 - atmosphere) + atmosphere
                pixels[output] = string.char(byte(red), byte(green), byte(blue), alpha)
            end
        end
    end

    return table.concat(pixels)
end

return M
