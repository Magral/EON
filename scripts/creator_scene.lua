-- An editorial sign painted into the affected region's own landscape.
-- It illustrates the decision without asserting that the simulation drew these lights.
local Random = require "visual_core.random"
local M = { REVISION = 1 }
local recipes = {
    recovery  = { .30, .88, .66, .72, .67, .21,  1, .080 },
    disease   = { .63, .37, .82, .88, .55, .81,  2, .058 },
    famine    = { .97, .61, .26, .95, .76, .46,  2, .046 },
    war       = { .97, .41, .18, .98, .74, .36,  3, .075 },
    insight   = { .31, .75, .99, .73, .88, .99,  1, .105 },
    evolution = { .62, .35, .97, .80, .72, .98,  1, .091 },
}
local function sat(x) return math.max(0, math.min(1, x)) end
local function mix(base, target, alpha) return math.floor(base + (target-base)*alpha + .5) end

function M.compose(base, w, h, seed, region, kind, event_year, light)
    local p=recipes[kind]
    if not p then return base end
    local rng=Random.new((seed + 137*region + 107*event_year) % 2147483647):fork("eon.creator."..kind)
    local center, phase=rng:float(.36,.64),rng:float(0,6.28)
    local strength=.77 + sat((light or 9)/12)*.23
    local width, falloff=rng:float(.21,.32),p[8]
    local stride=w*4
    local first,last=math.floor(h*.38),math.floor(h*.96)
    local rows={base:sub(1,first*stride)}
    for y=first,last do
        local v=(y+.5)/h
        local line={}
        for x=0,w-1 do
            local u=(x+.5)/w
            local d=(u-center)/width
            local blend=sat(1-d*d)
            local glow, sharp=0,0
            if blend>0 then
                local curve=.66 + math.sin(d*3.1+phase)*.09 + d*.10
                if p[7]==2 then curve=.54 + math.sin(d*3.8+phase)*.041 end
                if p[7]==3 then curve=.66 + d*.20 + math.sin(d*4.3+phase)*.032 end
                local distance=math.abs(v-curve)
                local core=sat(1-distance/falloff)
                local trail=sat(1-math.abs(v-curve+.055)/(falloff*1.65))
                glow=blend*strength*(core*.36+trail*trail*.28)
                sharp=blend*strength*core*core*core*.56
                if p[7]==1 then
                    local rays=(.5+.5*math.sin(x*.47+phase))^4
                    local veil=sat(1-(v-curve)/(falloff*1.9))
                    if v>=curve then glow=glow+blend*veil*rays*.17 end
                end
            end
            local j=(y*w+x)*4+1
            if glow+sharp>.006 then
                local r,g,b,a=base:byte(j,j+3)
                line[x+1]=string.char(
                    mix(mix(r,p[1]*255,glow),p[4]*255,sharp),
                    mix(mix(g,p[2]*255,glow),p[5]*255,sharp),
                    mix(mix(b,p[3]*255,glow),p[6]*255,sharp),a)
            else
                line[x+1]=base:sub(j,j+3)
            end
        end
        rows[#rows+1]=table.concat(line)
    end
    rows[#rows+1]=base:sub((last+1)*stride+1)
    return table.concat(rows)
end
return M
