-- Historical Chronicle illustration only. The water section and coordinates
-- suggest scale and depth; they are not a survey or a record of movement.
local M={}
local Fauna=require "hybrid.story_fauna"
local sin,cos,max,min,floor=math.sin,math.cos,math.max,math.min,math.floor
local tau=2*math.pi
local function blend(old,water,mix)
    return floor(max(0,min(255,old+(water-old)*mix))+.5)
end

function M.layout(c,seed)
    local species,after=c.species,c.after
    if c.observation or c.terrain or c.reserve_scene or c.portrait
        or not c.land or c.land.biome~="ocean" or not species
        or not after or not after.society or not after.population or after.population<=0
        or not species.habitats or (species.habitats.ocean or 0)<.8 then return end
    local file,ratio=Fauna.shape(species,seed)
    if not file then return end
    local roll=(seed%65521+c.land.id*3121)%65521
    local lx=.24+(roll%107)/107*.07
    local nodes={{x=lx,y=.098,size=.172,span=.34,shade=.88,alpha=.94}}
    if after.population>=3 then
        nodes[2]={x=.705+(roll%251)/251*.075,y=.179,size=.106,span=.25,shade=.66,alpha=.79}
    end
    return {nodes=nodes,file=file,ratio=ratio,phase=(roll%997)/997*tau}
end

-- Preserve the upper panorama byte for byte, including the quay's decks.
-- The transition follows a slight ripple, then surface reflections give
-- way to blue-green water with softer light at depth.
function M.section(pixels,w,h,phase, checkpoint)
    local rows,surface,light={},{},{}
    for x=0,w-1 do
        local u=x/max(1,w-1)
        surface[x]=.284+.007*sin(u*tau+phase)+.005*sin(u*tau*2.7-phase)
        light[x]=.59+.24*cos(u*tau*1.6+phase)+.17*cos(u*tau*3.1)
    end
    for y=0,h-1 do
        local v=y/max(1,h-1)
        local at=y*w*4+1
        if v>=.298 then
            rows[#rows+1]=pixels:sub(at,at+w*4-1)
        else
            local row={}
            for x=0,w-1 do
                local i=at+x*4
                local depth=surface[x]-v
                if depth<=0 then
                    row[#row+1]=pixels:sub(i,i+3)
                else
                    local mix=min(1,depth/.061)
                    mix=mix*mix*(3-2*mix)
                    local falloff=max(0,1-depth/.298)
                    local r,g,b=pixels:byte(i,i+2)
                    local ray=light[x]*(.20+.80*falloff)*15
                    local grain=1.6*sin(x*.049+y*.12+phase)*falloff
                    row[#row+1]=string.char(blend(r,6+r*.12+ray*.32+grain,mix),
                        blend(g,27+g*.29+ray+grain,mix),blend(b,46+b*.32+ray*.82+grain,mix),255)
                end
            end
            rows[#rows+1]=table.concat(row)
        end
        if checkpoint then checkpoint() end
    end
    return table.concat(rows)
end
return M
