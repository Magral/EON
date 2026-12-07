-- EON presentation adapter: climate drives the common Visual Core cloud generator.
-- No simulation RNG calls and no changes to the save schema.
local AtmosphereTexture = require "visual_core.atmosphere_texture"
local Noise = require "visual_core.noise"
local Random = require "visual_core.random"
local M = { SIZE = 128 }
local floor,sin,cos,min,max=math.floor,math.sin,math.cos,math.min,math.max
local SOURCE_SIZE=64
local CLEAR=string.char(0,0,0,0)

local function unit(value)
    return math.max(0, math.min(1, tonumber(value) or 0.5))
end

function M.parameters(world)
    local regions = world.planet.map.regions
    local moisture, temperature, disturbance = 0, 0, 0
    for _, region in ipairs(regions) do
        moisture = moisture + unit(region.moisture)
        temperature = temperature + unit(region.temperature)
        disturbance = disturbance + unit(region.disturbance or 0)
    end
    local count = math.max(1, #regions)
    moisture, temperature, disturbance = moisture / count, temperature / count, disturbance / count
    local style = "day"
    if disturbance >= 0.18 then
        style = "storm"
    elseif temperature <= 0.32 then
        style = "ice"
    elseif temperature >= 0.68 and moisture < 0.42 then
        style = "sunset"
    end
    -- Coarse climate bands bound regeneration costs while preserving differences between worlds.
    local band = math.min(4, math.floor(moisture * 4 + 0.5))
    local density = 0.45 + band * 0.27
    local seed = math.floor(tonumber(world.meta.seed) or 1) % 2147483647
    local key = table.concat({"wind-v3", seed, style, band}, ":")
    return seed, style, density, key
end

-- Curl and tear the shared soft cloud field in a spherical presentation layer.
-- Resolution changes only here: the expensive source generator stays at 64px.
function M.rasterize(seed, style, density)
    local size,source=M.SIZE,SOURCE_SIZE
    local rgba=AtmosphereTexture.generate(source,source,seed,style,density)
    local rng=Random.new(seed):fork("eon.orbital.weather.v2")
    local cx,cy=rng:float(-.31,.31),rng:float(-.44,.44)
    local phase=rng:float(0,6.283)
    local spin=(style=="storm" and 2.8 or 1.8)*rng:float(.8,1.2)
    if rng:integer(0,1)==0 then spin=-spin end
    local filaments={}
    local grid=24
    for gy=0,grid do
        for gx=0,grid do
            filaments[gy*(grid+1)+gx]=Noise.value(gx*.62+13,gy*.88-31,seed)
        end
    end
    local channels={}
    for i=0,source*source-1 do
        channels[i]=rgba:byte(i*4+4)
    end
    local sunset=style=="sunset"
    local cloud_r,cloud_g,cloud_b=sunset and 1 or .84,sunset and .82 or .93,sunset and .69 or 1
    local threshold=.52-(density-.82)*.055-(style=="storm" and .05 or 0)
    local pixels={}
    local idx=0
    for y=0,size-1 do
        local ny=(y+.5)*2/size-1
        local gy=y*grid/size
        local gy0=floor(gy)
        local ty=gy-gy0
        local wind=.17*sin(ny*6.2+phase)+.055*sin(ny*15-phase)
        for x=0,size-1 do
            idx=idx+1
            local nx=(x+.5)*2/size-1
            local edge=1-nx*nx-ny*ny
            if edge<=0 then
                pixels[idx]=CLEAR
            else
                local dx,dy=nx-cx,ny-cy
                local radius=dx*dx+dy*dy
                local curl=spin*max(0,1-radius*1.72)^2
                local c,s=cos(curl),sin(curl)
                local sx=((cx+dx*c-dy*s+wind)*.5+.5)*source-.5
                local sy=unit((cy+dx*s+dy*c+ny*.05)*.5+.5)*(source-1)
                local xi,yi=floor(sx),floor(sy)
                local fx,fy=sx-xi,sy-yi
                local left,right=xi%source,(xi+1)%source
                local y0,y1=yi*source,min(source-1,yi+1)*source
                local t0,t1,t2,t3=channels[y0+left],channels[y0+right],channels[y1+left],channels[y1+right]
                local wa,wb,wc,wd=(1-fx)*(1-fy),fx*(1-fy),(1-fx)*fy,fx*fy
                local a=t0*wa+t1*wb+t2*wc+t3*wd
                local gx=x*grid/size
                local gx0=floor(gx)
                local tx=gx-gx0
                local gi=gy0*(grid+1)+gx0
                local f=(filaments[gi]*(1-tx)+filaments[gi+1]*tx)*(1-ty)
                    +(filaments[gi+grid+1]*(1-tx)+filaments[gi+grid+2]*tx)*ty
                -- Open windows through the shared cloud field. Thin streaks
                -- bridge nearby cores, never an opaque stripe across the disk.
                local shear=sin(ny*23+nx*8+phase+f*3.1)
                local corrugation=sin(ny*48-nx*26+phase+f*9.3)
                local plume=unit((f+shear*.081+corrugation*.047-threshold)*4.5)
                local body=unit((a-14)*.013)
                local core=plume*body
                local filament=unit((f-.65+corrugation*.06)*4.1)*(.44+.56*body)
                local opacity=unit(edge*8)*(.40*core+.28*filament+.057*body)
                local cool=unit(.77+core*.21+(f-.5)*.24)
                local ar=255*opacity
                pixels[idx]=string.char(
                    floor(ar*cool*cloud_r+.5),
                    floor(ar*cool*cloud_g+.5),
                    floor(ar*cool*cloud_b+.5),
                    floor(ar+.5))
            end
        end
    end
    return table.concat(pixels)
end

return M
