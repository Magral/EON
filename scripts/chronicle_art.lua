-- Historical art is an illustration of the recorded biomes, not today's
-- population or a claim that unrecorded past climate values are available.
local Map = require "scripts.planet_map"
local Flora = require "scripts.panorama_foreground"
local M = { WIDTH = 192, HEIGHT = 80 }

local forest_moisture = { boreal_forest = .375, temperate_forest = .625, rainforest = .875 }

local function scene(seed, id, biome, color, elevation, light, width, aspect)
    local moisture = forest_moisture[biome]
    local region = {id=id, biome=biome, elevation=elevation, moisture=moisture, biomass=.53}
    local pixels = Map.landscape(region,color,seed,width,M.HEIGHT,aspect,light,nil,nil,nil,moisture)
    return Flora.compose(pixels,width,M.HEIGHT,seed,id,Flora.settings(region),light,32)
end

function M.raster(seed, id, biome, color, elevation, light, aspect, earlier, earlier_color)
    local width = earlier and M.WIDTH/2 or M.WIDTH
    local actual_aspect = earlier and aspect*.5 or aspect
    local final = scene(seed,id,biome,color,elevation,light,width,actual_aspect)
    if not earlier then return final end
    local initial = scene(seed,id,earlier,earlier_color,elevation,light,width,actual_aspect)
    local lines, stride = {}, width*4
    for y=0,M.HEIGHT-1 do
        local first,last=y*stride+1,(y+1)*stride
        lines[#lines+1]=initial:sub(first,last)
        lines[#lines+1]=final:sub(first,last)
    end
    return table.concat(lines)
end

return M
