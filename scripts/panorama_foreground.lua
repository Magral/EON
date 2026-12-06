-- EON placement recipes; the sprite rasterizer and RNG are shared Visual-Core.
-- Pixels are composed into the cached panorama, never into the simulation.
local Nature = require "visual_core.procedural_nature"
local Random = require "visual_core.random"
local M = { VERSION = 1 }
local floor, min, max = math.floor, math.min, math.max
local function unit(x) return max(0, min(1, tonumber(x) or 0)) end

local recipes = {
    boreal_forest = { "forest", "fern", "fern", "mushroom", .20, .43 },
    temperate_forest = { "forest", "fern", "mushroom", "tree", .23, .49 },
    rainforest = { "alien", "fern", "tree", "mushroom", .27, .54 },
}

function M.settings(region)
    local recipe = recipes[region.biome]
    if not recipe then return nil end
    local life = floor(unit(region.biomass) * 8 + .5)
    if life < 2 then return nil end
    local moisture = floor(unit(region.climate_mean_moisture or region.moisture) * 8 + .5)
    return { recipe = recipe, life = life, moisture = moisture,
        key = table.concat({ M.VERSION, life, moisture }, ":") }
end

local function byte(x) return floor(max(0, min(255, x)) + .5) end

function M.compose(base, width, height, seed, region_id, scene, light, sprite_size)
    if not scene then return base end
    local recipe = scene.recipe
    local rng = Random.new((seed + 137 * region_id) % 2147483647):fork("eon.panorama.foreground.v1")
    local sprites, rows = {}, {}
    local size = sprite_size or 80
    for i = 1, 3 do
        sprites[i] = Nature.rasterize(recipe[i + 1], rng:integer(1, 2147483646), size, size,
            { palette = recipe[1] })
    end
    local function blend(x, y, r, g, b, weight)
        if x < 0 or y < 0 or x >= width or y >= height then return end
        local row = rows[y]
        if not row then row = {}; rows[y] = row end
        local offset = (y * width + x) * 4 + 1
        local a, c, d
        if row[x] then
            a, c, d = row[x]:byte(1, 3)
        else
            a, c, d = base:byte(offset, offset + 2)
        end
        row[x] = string.char(byte(a + (r-a)*weight), byte(c + (g-c)*weight),
            byte(d + (b-d)*weight), 255)
    end
    local placements = {}
    local amount = 5 + scene.life + floor(scene.moisture * .5)
    local split = amount - 4
    for i = 1, amount do
        local near = i > split
        local width_jitter = near and .055 or .13
        local anchor = i % 2 == 0 and .30 or .70
        local fraction = anchor + rng:float(-width_jitter, width_jitter)
        local y = near and rng:float(.12, .17) or rng:float(.18, .24)
        local height_scale = near and recipe[6] or recipe[5]
        placements[i] = { x = floor(width * fraction), y = floor(height * y),
            h = max(6, floor(height * height_scale * rng:float(.73, 1.12))),
            index = near and ((i - split - 1) % 3 + 1) or rng:integer(1, 3),
            flip = i % 2 == 0, near = near }
    end
    table.sort(placements, function(a, b) return a.y > b.y or (a.y == b.y and a.x < b.x) end)
    local gain = .56 + unit((light or 9)/12) * .32
    for _, q in ipairs(placements) do
        local tw = max(5, floor(q.h * (q.index == 2 and .84 or .72)))
        local rx, ry = max(3, floor(tw * .33)), max(2, floor(q.h * .104))
        for dy = -ry, ry do
            for dx = -rx, rx do
                local d = dx*dx/(rx*rx) + dy*dy/(ry*ry)
                if d < 1 then blend(q.x+dx, q.y+dy, 10, 22, 23, (1-d)*.49) end
            end
        end
        local sprite = sprites[q.index]
        for j = 0, q.h - 1 do
            local sy = floor(j * size / q.h)
            local f = ((q.near and .94 or .70) + (1-j/q.h)*.14) * gain
            local target_y = q.y + floor(q.h*.88) - j
            for i = 0, tw - 1 do
                local sx = floor(i * size / tw)
                if q.flip then sx = size - 1 - sx end
                local at = (sy * size + sx) * 4 + 1
                local r, g, b, alpha = sprite:byte(at, at + 3)
                if alpha > 0 then
                    local edge = (i / tw - .5) * 11
                    blend(q.x+i-floor(tw*.5), target_y, r*f+edge+7, g*f+edge*.63+10,
                        b*f+edge*.46+(q.near and 9 or 20), alpha/255 * (q.near and .94 or .77))
                end
            end
        end
    end
    local output = {}
    for y = 0, height - 1 do
        local row = rows[y]
        local idx = y * width * 4
        if not row then
            output[#output+1] = base:sub(idx+1, idx+width*4)
        else
            for x = 0, width - 1 do
                local at = idx + x*4 + 1
                output[#output+1] = row[x] or base:sub(at, at+3)
            end
        end
    end
    return table.concat(output)
end

return M
