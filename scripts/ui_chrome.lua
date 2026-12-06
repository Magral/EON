-- EON chrome art. Rasterized once per GUI, independently of the world seed.
-- No gameplay logic, streaming textures or per-frame animation.
local M = { WIDTH = 128, HEIGHT = 38, REVISION = 1 }
local floor, min, max = math.floor, math.min, math.max
local function unit(x) return max(0, min(1, x)) end
local function byte(x) return floor(max(0, min(255, x)) + .5) end
local palettes = {
    idle = { low = {9, 20, 33}, high = {28, 54, 74}, rim = {66, 122, 151} },
    selected = { low = {43, 26, 13}, high = {86, 59, 24}, rim = {237, 177, 69} },
    control = { low = {8, 29, 34}, high = {21, 64, 71}, rim = {90, 201, 209} },
}
function M.rasterize(state)
    local p = assert(palettes[state], "unknown EON chrome state")
    local w, h = M.WIDTH, M.HEIGHT
    local pixels = {}
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local dx, dy = min(x, w - 1 - x), min(y, h - 1 - y)
            local distance = min(dx, dy, (dx * 1.15 + dy - 4.1) * .75)
            local rgba = "\0\0\0\0"
            if distance > -.8 then
                local sheen = unit(1 - y / (h - 1))
                local material = .15 + sheen * .62 + (x * 7 + y * 11) % 5 * .012
                local stroke = unit(1.75 - distance) * (.43 + sheen * .48)
                local inner = unit(1 - math.abs(distance - 3.1)) * (.10 + sheen * .12)
                local tone = max(stroke, inner)
                local rgb = {}
                for c = 1, 3 do
                    local base = p.low[c] + (p.high[c] - p.low[c]) * material
                    rgb[c] = byte(base + (p.rim[c] - base) * tone)
                end
                rgba = string.char(rgb[1], rgb[2], rgb[3], byte(unit((distance + .8) * 1.43) * 255))
            end
            pixels[#pixels + 1] = rgba
        end
    end
    return table.concat(pixels)
end
return M
