local M = { SIZE = 48 }

local function byte(value)
    return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5)
end

function M.rasterize(seed, region, era, color, district_count, size)
    size = size or M.SIZE
    local scale = (M.SIZE - 1) / (size - 1)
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
    for iy = 0, size - 1 do
        local y = iy * scale
        for ix = 0, size - 1 do
            local x = ix * scale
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
                    if height > 1 and height < building.height and math.floor(x) % 3 ~= 0 and math.floor(y) % 4 == 0 then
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
local function lerp_rgba(sprite, size, sx, sy, u, v)
    local nx, ny = math.min(sx+1, size-1), math.min(sy+1, size-1)
    local row, next_row = sy * size, ny * size
    local r,g,b,a = sprite:byte((row+sx)*4+1, (row+sx)*4+4)
    local r1,g1,b1,a1 = sprite:byte((row+nx)*4+1, (row+nx)*4+4)
    local r2,g2,b2,a2 = sprite:byte((next_row+sx)*4+1, (next_row+sx)*4+4)
    local r3,g3,b3,a3 = sprite:byte((next_row+nx)*4+1, (next_row+nx)*4+4)
    local p,q,s,t=(1-u)*(1-v),u*(1-v),(1-u)*v,u*v
    return r*p+r1*q+r2*s+r3*t, g*p+g1*q+g2*s+g3*t,
        b*p+b1*q+b2*s+b3*t, a*p+a1*q+a2*s+a3*t
end

function M.in_landscape(background, width, height, sprite, water, pollution, sprite_size, foundation_height, hero_aspect, water_foreground, smooth, view_offset, scene_scale, checkpoint)
    sprite_size = sprite_size or M.SIZE
    local waterline = sprite_size / 4
    -- Close observation fills the frame without stretching the city on 20:9.
    -- The regular scenes keep their composition and exact previous pixels.
    local scale = scene_scale or 1
    local size_x = math.max(1, math.floor(scale*(hero_aspect
        and math.min(width*.88, width*2.15/hero_aspect) or math.min(width, height * 1.65))))
    local size_y = math.max(1, math.floor(height * (hero_aspect and 1.14 or 0.97)*scale))
    local left = math.floor((width - size_x) * 0.5 + width * (view_offset or 0))
    local bottom = math.floor(height * (foundation_height or .36) - size_y * .25)
    local haze = math.max(0, math.min(1, pollution or 0))
    local rows = {}
    for y = 0, height - 1 do
        local row = {}
        local wave_y = smooth and y * (160 / height) or y
        local ripples = water_foreground and math.sin(wave_y * .74) * .63 + math.sin(wave_y * 1.91) * .24
        for x = 0, width - 1 do
            local offset = (y * width + x) * 4 + 1
            local sample_x, sample_y = (x - left) * sprite_size / size_x, (y - bottom) * sprite_size / size_y
            local sx, sy = math.floor(sample_x), math.floor(sample_y)
            local wave_x = smooth and x * (384 / width) or x
            local reflection = water and sy < waterline
            -- Close scenes can put real dock pixels in front of the waterline.
            -- Leave water reflection in the transparent gaps between decks.
            if reflection and water_foreground and sx >= 0 and sx < sprite_size and sy >= 0 then
                reflection = sprite:byte((sy * sprite_size + sx) * 4 + 4) == 0
            end
            if reflection then
                sy = waterline * 2 - sy
                sample_y = waterline * 2 - sample_y
                if ripples then
                    -- Crisp at the platform, broken into wider horizontal
                    -- reflections as waves travel into the foreground.
                    local depth = math.min(1, (sy - waterline) / (sprite_size * .36))
                    local shift = ripples * (1 + depth * 6) + math.sin(wave_x * .071 + wave_y * .21) * depth
                    if smooth then
                        sample_x = sample_x + shift * sprite_size / 144
                        sx, sy = math.floor(sample_x), math.floor(sample_y)
                    else
                        sx = sx + math.floor(shift + .5)
                    end
                else
                    sx = sx + math.floor(math.sin(y * 1.8 * 64 / height) * 2 * sprite_size / M.SIZE)
                end
            end
            local dx = (x - width * .54) / math.max(1, size_x * .70)
            local dy = (y - height * .60) / math.max(1, height * .34)
            local opacity = haze * .48 * math.max(0, 1 - dx * dx - dy * dy)
            if opacity == 0 and (sx < 0 or sx >= sprite_size or sy < 0 or sy >= sprite_size) then
                row[#row + 1] = background:sub(offset, offset + 3)
            else
                local sprite_offset = (sy * sprite_size + sx) * 4 + 1
                local r, g, b, a = 0, 0, 0, 0
                if sx >= 0 and sx < sprite_size and sy >= 0 and sy < sprite_size then
                    if smooth then
                        -- Interpolate premultiplied samples, avoiding dark
                        -- outlines or repeated blocks at the building edges.
                        r,g,b,a = lerp_rgba(sprite, sprite_size, sx, sy, sample_x-sx, sample_y-sy)
                    else
                        r, g, b, a = sprite:byte(sprite_offset, sprite_offset + 3)
                    end
                end
                local br, bg, bb = background:byte(offset, offset + 2)
                br, bg, bb = br + (120 - br) * opacity, bg + (91 - bg) * opacity, bb + (69 - bb) * opacity
                if reflection then
                    if ripples then
                        local depth = math.max(0, 1 - (sy - waterline) / (sprite_size * .46))
                        local bands = .69 + .31 * math.sin(wave_y * 1.22 + wave_x * .014)^2
                        local fade = .46 * depth * bands
                        r, g, b, a = r * fade * .56, g * fade * .82, b * fade, a * fade
                    else
                        local fade = 0.27 * math.max(0, 1 - (sy - waterline) / (21 * sprite_size / M.SIZE))
                        r, g, b, a = r * fade * 0.66, g * fade, b * fade, a * fade
                    end
                end
                local transmission = 1 - a / 255
                row[#row + 1] = string.char(
                    math.floor(r + br * transmission + 0.5),
                    math.floor(g + bg * transmission + 0.5),
                    math.floor(b + bb * transmission + 0.5), 255)
            end
        end
        rows[#rows + 1] = table.concat(row)
        if checkpoint then checkpoint() end
    end
    return table.concat(rows)
end

return M
