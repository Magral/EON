local M = { SIZE = 48 }

local function byte(value)
    return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5)
end

function M.rasterize(seed, region, era, color, district_count)
    local state = (seed + region.id * 7411) % 65521
    local water = region.biome == "ocean" or region.biome == "wetland"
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

-- Composite a premultiplied settlement onto an opaque landscape with bottom-up rows.
function M.in_landscape(background, width, height, sprite, water, pollution)
    local size_x = math.max(1, math.floor(math.min(width, height * 1.65)))
    local size_y = math.max(1, math.floor(height * 0.97))
    local left = math.floor((width - size_x) * 0.5)
    local bottom = math.floor(height * 0.36 - size_y * 12 / M.SIZE)
    local haze = math.max(0, math.min(1, pollution or 0))
    local rows = {}
    for y = 0, height - 1 do
        local row = {}
        for x = 0, width - 1 do
            local offset = (y * width + x) * 4 + 1
            local sx = math.floor((x - left) * M.SIZE / size_x)
            local sy = math.floor((y - bottom) * M.SIZE / size_y)
            local reflection = water and sy < 12
            if reflection then
                sy = 24 - sy
                sx = sx + math.floor(math.sin(y * 1.8) * 2)
            end
            local dx = (x - width * .54) / math.max(1, size_x * .70)
            local dy = (y - height * .60) / math.max(1, height * .34)
            local opacity = haze * .48 * math.max(0, 1 - dx * dx - dy * dy)
            if opacity == 0 and (sx < 0 or sx >= M.SIZE or sy < 0 or sy >= M.SIZE) then
                row[#row + 1] = background:sub(offset, offset + 3)
            else
                local sprite_offset = (sy * M.SIZE + sx) * 4 + 1
                local r, g, b, a = 0, 0, 0, 0
                if sx >= 0 and sx < M.SIZE and sy >= 0 and sy < M.SIZE then
                    r, g, b, a = sprite:byte(sprite_offset, sprite_offset + 3)
                end
                local br, bg, bb = background:byte(offset, offset + 2)
                br, bg, bb = br + (120 - br) * opacity, bg + (91 - bg) * opacity, bb + (69 - bb) * opacity
                if reflection then
                    local fade = 0.27 * math.max(0, 1 - (sy - 12) / 21)
                    r, g, b, a = r * fade * 0.66, g * fade, b * fade, a * fade
                end
                local transmission = 1 - a / 255
                row[#row + 1] = string.char(
                    math.floor(r + br * transmission + 0.5),
                    math.floor(g + bg * transmission + 0.5),
                    math.floor(b + bb * transmission + 0.5), 255)
            end
        end
        rows[#rows + 1] = table.concat(row)
    end
    return table.concat(rows)
end

return M
