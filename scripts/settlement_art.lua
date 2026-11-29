local M = { SIZE = 48 }

local function byte(value)
    return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5)
end

function M.rasterize(seed, region, era, color, district_count)
    local state = (seed + region.id * 7411) % 65521
    local water = region.biome == "ocean"
    local district = {}
    for index = 1, district_count do
        state = (state * 25173 + 13849) % 65521
        district[index] = {
            x = 8 + (index - 1) * 32 / math.max(1, district_count - 1),
            base = 9 + state % 6,
            width = 2.5 + state % 5 * 0.45,
            height = era == 0 and (3 + state % 5) or (6 + era * 2 + state % (7 + era * 2)),
            roof = state % 3 + 2
        }
    end

    local pixels = {}
    for y = 0, M.SIZE - 1 do
        for x = 0, M.SIZE - 1 do
            local dx = (x - 23.5) / 23.5
            local dy = (y - 17) / 24
            local halo = math.max(0, 1 - dx * dx - dy * dy)
            local alpha = halo ^ 2 * 0.62
            local floor = 1 - dx * dx - ((y - 12) / 8) ^ 2
            local r, g, b = color.x * 0.23, color.y * 0.39, color.z * 0.51
            if floor > 0 then
                alpha = 0.93
                local rim = floor < 0.18 and 0.55 or 0.17 + floor * 0.13
                r, g, b = color.x * rim, color.y * rim, color.z * rim
            end

            for _, building in ipairs(district) do
                local side = (x - building.x) / building.width
                local height = y - building.base
                local dome = math.max(0, 1 - side * side)
                local roof = water and math.sqrt(dome) * building.roof * 1.8 or
                    (1 - math.abs(side)) * building.roof
                if math.abs(side) < 1 and height >= 0 and height <= building.height + roof then
                    local light = 0.39 + (1 - side) * 0.22 + height / (building.height + 6) * 0.31
                    if height >= building.height then light = light + 0.23 end
                    r, g, b = color.x * light, color.y * light, color.z * light
                    if height > 1 and height < building.height and x % 3 ~= 0 and y % 4 == 0 then
                        r, g, b = 1, water and .92 or .75, water and 1 or .36
                    end
                    alpha = 1
                end
            end
            pixels[#pixels + 1] = string.char(byte(r * alpha), byte(g * alpha), byte(b * alpha), byte(alpha))
        end
    end
    return table.concat(pixels)
end

return M
