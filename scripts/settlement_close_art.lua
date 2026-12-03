-- Close-observation skyline. The sizes, materials and supports follow local conditions.
-- This renderer is a pure view; it does not advance any simulation random stream.
local M={SIZE=96}
local min,max,sqrt,sin,abs,floor=math.min,math.max,math.sqrt,math.sin,math.abs,math.floor
local function unit(x) return max(0,min(1,x)) end
local function byte(x) return floor(unit(x)*255+.5) end
local styles={
    aquatic={{.22,.39,.39}, {.59,.78,.70}, "shell"},
    dry={{.35,.20,.14}, {.78,.55,.31}, "terrace"},
    cold={{.23,.27,.34}, {.62,.69,.76}, "spine"},
    grove={{.25,.25,.16}, {.55,.67,.40}, "ridge"}
}
local function style(b)
    if b=="ocean" or b=="wetland" then return styles.aquatic end
    if b=="desert" or b=="savanna" then return styles.dry end
    if b=="alpine" or b=="tundra" then return styles.cold end
    return styles.grove
end
local function mount(u,kind)
    if kind=="shell" then return sqrt(max(0,1-u*u)) end
    if kind=="terrace" then return abs(u)<.68 and 1 or .59 end
    if kind=="spine" then return (1-abs(u))^1.55 end
    return max(0,1-abs(u+.12)*1.02)
end

function M.rasterize(seed, region, era, density)
    local material=style(region.biome)
    local low,high,kind=material[1],material[2],material[3]
    local state=(seed+region.id*8837)%65521
    local function random()
        state=(state*25173+13849)%65521
        return state/65521
    end
    local town={}
    -- Back row silhouettes sit higher in the frame and are a little cooler.
    for row=1,2 do
        local n=row==1 and max(2,density-2) or density
        for i=1,n do
            local x=9+(i-.5)*79/n+(random()-.5)*7
            local base=34-(row-1)*10+random()*7+(kind=="terrace" and i%2*5 or 0)
            local w=4+random()*5.5+(era==0 and 1.5 or 0)
            local height=6+random()*(era==0 and 4.8 or 9)+era*(3.3+random()*3.8)
            local roof=6+random()*7+(kind=="spine" and 6 or 0)
            town[#town+1]={x=x,base=base,w=w,h=height,roof=roof,row=row,id=i}
        end
    end

    local pixels={}
    for y=0,M.SIZE-1 do
        for x=0,M.SIZE-1 do
            local r,g,b,a=0,0,0,0
            local u=(x-48)/44
            local q=u*u+((y-24)/10.5)^2
            if q<1 then
                local moss=unit(sin(x*.35+y*.22)*.42+.47)
                local floor_light=.36+(.48-.24*sin(x*.21))*unit(1-q*2.7)
                r,g,b=low[1]*floor_light+high[1]*moss*.18,low[2]*floor_light+high[2]*moss*.18,
                    low[3]*floor_light+high[3]*moss*.12
                a=unit((1-q)*4)*.85
            end
            for _,c in ipairs(town) do
                local h=y-c.base
                local v=(x-c.x)/c.w
                if kind=="shell" and h<0 and h>=-6 and (abs(v)>.49 and abs(v)<.8 or h>-1 and abs(v)<1) then
                    r,g,b,a=.107,.19,.20,.90
                end
                if abs(v)<=1 and h>=0 and h<=c.h+c.roof*mount(v,kind) then
                    local light=.28+(1-v)*.23+unit(h/(c.h+c.roof))*.40
                    local grain=sin(x*1.72+y*.51+region.id)*.06+sin(x*.38+y*1.93)*.031
                    local rib=(kind=="shell" and abs(v)>.24 and x%4==0) and -.085 or 0
                    if h>=c.h then light=light+.10 end
                    if v>.48 then light=light-.15 end
                    if c.row==1 then light=light*.69 end
                    light=unit(light+grain+rib)
                    r,g,b=low[1]+(high[1]-low[1])*light,low[2]+(high[2]-low[2])*light,
                        low[3]+(high[3]-low[3])*light
                    if x==floor(c.x+.5) and h>1 and h<min(4,c.h) then
                        r,g,b=r*.46,g*.48,b*.52
                    elseif era>0 and h>3 and h<c.h-1 and (floor(h)+c.id)%5==0 and x%6<2 then
                        r,g,b=.88,.72,.44
                    elseif era==0 and h>=2 and h<3.2 and abs(v+.25)<.18 then
                        r,g,b=.84,.58,.29
                    end
                    a=1
                end
            end
            pixels[#pixels+1]=string.char(byte(r*a),byte(g*a),byte(b*a),byte(a))
        end
    end
    return table.concat(pixels)
end
return M
