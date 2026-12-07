-- Small procedural emblems for choices. These are symbolic, not predictions.
local Random = require "visual_core.random"
local M = { WIDTH=144, HEIGHT=48, REVISION=1 }
local themes = {
    restore={"sprout",.30,.90,.65}, relief={"sprout",.55,.87,.43},
    adapt={"shield",.96,.68,.32}, immunity={"shield",.50,.79,.99}, shelter={"shield",.97,.64,.41},
    heal={"pulse",.38,.93,.80}, mediate={"pulse",.96,.74,.38},
    inspire={"spark",.42,.83,1}, diversify={"spark",.76,.48,.99},
    conserve={"sprout",.34,.83,.50}, observe={"orbit",.67,.61,1},
}
local function sat(x) return math.max(0,math.min(1,x)) end
local function byte(x) return math.floor(sat(x)*255+.5) end
local function stroke(d,w) return sat(1-math.abs(d)/w) end

function M.raster(seed, region, event_year, choice, climate)
    local p=themes[choice] or themes.observe
    local rng=Random.new((seed + 137*region + 107*event_year) % 2147483647):fork("eon.choice."..choice)
    local phase,skew=rng:float(0,6.28),rng:float(-.22,.22)
    local glow_strength=.77+sat(climate/12)*.23
    local w,h=M.WIDTH,M.HEIGHT
    local out={}
    for y=0,h-1 do
        for x=0,w-1 do
            -- Slightly left so the upper-right cost badge never covers the motif.
            local a=(x+.5-w*.45)/(h*.5)
            local b=(y+.5-h*.49)/(h*.5)
            local ax,ay=math.abs(a),math.abs(b)
            local radius=math.sqrt(a*a+b*b)
            local halo=sat(1-radius*.48)
            local shape=p[1]
            local mark
            if shape=="sprout" then
                local stem=stroke(a+b*skew,.075)*sat((b+.76)*6)*sat((.36-b)*7)
                local leaf=stroke((ax-.34)^2*5+(b-.24+ax*.32)^2*6-.52,.25)
                mark=math.max(stem,leaf*sat((b+.10)*5))
            elseif shape=="shield" then
                local edge=math.max(ax*.98+b*.16,ax*.65-b*.58,b*.86)
                mark=math.max(stroke(edge-.57,.085),stroke(edge-.40,.045)*.48)
            elseif shape=="pulse" then
                local ridge=.30*math.sin(a*7+phase)*sat(1-ax*1.25)
                mark=math.max(stroke(b-ridge,.085)*sat(1.38-ax),stroke(radius-.68,.061)*.48)
            elseif shape=="spark" then
                local star=ax+ay*1.15
                mark=math.max(stroke(star-.53,.085),stroke(a,.045)*sat(1-ay)*.78,stroke(b,.045)*sat(1-ax)*.70)
            else
                local orbit=math.sqrt(a*a+(b+a*skew)^2*3.1)
                mark=math.max(stroke(radius-.44,.071)*.68,stroke(orbit-.91,.082))
            end
            local air=(.5+.5*math.sin(a*4+b*2+phase))*.048
            local brilliance=(air+halo*halo*.25+mark*.70)*glow_strength
            local alpha=.59+mark*.33
            out[#out+1]=string.char(byte((.025+p[2]*brilliance)*alpha),
                byte((.043+p[3]*brilliance)*alpha),byte((.074+p[4]*brilliance)*alpha),byte(alpha))
        end
    end
    return table.concat(out)
end
return M
