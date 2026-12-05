-- Close-observation skyline. Site, era, density and incident light drive a
-- repeatable illustration without consuming the simulation random stream.
local M={SIZE=144}
local min,max,sqrt,sin,abs,floor=math.min,math.max,math.sqrt,math.sin,math.abs,math.floor
local function unit(x) return max(0,min(1,x)) end
local function byte(x) return floor(unit(x)*255+.5) end
local styles={
    aquatic={{.135,.24,.28}, {.54,.78,.70}, "shell"},
    dry={{.35,.20,.14}, {.89,.66,.42}, "terrace"},
    cold={{.18,.24,.34}, {.68,.78,.86}, "spine"},
    grove={{.19,.224,.16}, {.55,.67,.40}, "ridge"}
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

function M.rasterize(seed, region, era, density, light)
    era=max(0,min(4,floor(era)))
    density=max(3,min(7,floor(density)))
    local brightness=.72+.35*unit(((light or 10)-3)/10)
    local material=style(region.biome)
    local low,high,kind=material[1],material[2],material[3]
    local state=(seed+region.id*8837)%65521
    local function random()
        state=(state*25173+13849)%65521
        return state/65521
    end
    local town={}
    -- Distant roofs and nearer, wider dwellings with a shared threshold.
    for row=1,2 do
        local n=row==1 and max(2,density-2) or density
        for i=1,n do
            local x=9+(i-.5)*79/n+(random()-.5)*6
            local base=37-(row-1)*11+random()*5+(kind=="terrace" and i%2*4 or 0)
            local w=3.5+random()*4.6+(era==0 and 1.2 or 0)
            local height=5+random()*(era==0 and 5 or 8)+era*(2.5+random()*3.2)
            local roof=4+random()*6+(kind=="spine" and 4 or 0)
            local hub=row==1 and i==floor((n+1)/2) and era>0
            if hub then height=height+era*2; w=w+era*.75 end
            local crown=hub and (era>=3 and 11 or 7) or 1
            height=min(height,95-base-roof-crown)
            town[#town+1]={x=x,base=base,w=w,h=height,roof=roof,row=row,id=i,hub=hub}
        end
    end

    local columns,pixels={},{}
    for px=0,M.SIZE-1 do
        local x=(px+.5)*96/M.SIZE
        local column={}
        for _,c in ipairs(town) do
            local v=(x-c.x)/c.w
            if abs(v)<=1 then column[#column+1]={house=c,v=v,roof=c.roof*mount(v,kind)} end
        end
        columns[px]=column
    end
    for py=0,M.SIZE-1 do
        local y=(py+.5)*96/M.SIZE
        for px=0,M.SIZE-1 do
            local x=(px+.5)*96/M.SIZE
            local r,g,b,a=0,0,0,0
            local u=(x-48)/44
            local q=u*u+((y-24)/10.5)^2
            if q<1 then
                local moss=unit(sin(x*.35+y*.22)*.42+.47)
                local floor_light=.28+(.46-.21*sin(x*.21))*unit(1-q*2.7)
                r,g,b=low[1]*floor_light+high[1]*moss*.18,low[2]*floor_light+high[2]*moss*.18,
                    low[3]*floor_light+high[3]*moss*.12
                a=unit((1-q)*4)*.85
            end
            -- Parallel docks in wetlands/ocean, terraces or roads on land.
            local path_y=24+sin(x*.07+region.id)*1.4
            if abs(x-48)<39 and abs(y-path_y)<1.9 then
                local seam=(x+region.id)%4<.65 and .70 or 1
                local t=y-path_y>.4 and .55 or .34
                if kind=="shell" then
                    r,g,b,a=.30*seam,.45*seam,.41*seam,.98
                else
                    r,g,b,a=(low[1]+high[1]*t)*seam,(low[2]+high[2]*t)*seam,
                        (low[3]+high[3]*t)*seam,.92
                end
            end
            local grain=sin(x*1.72+y*.51+region.id)*.043+sin(x*.38+y*1.93)*.023
            for _,slice in ipairs(columns[px]) do
                local c,v,roof=slice.house,slice.v,slice.roof
                local h=y-c.base
                if kind=="shell" and h<0 and h>=-6 and (abs(v)>.49 and abs(v)<.8 or h>-1) then
                    r,g,b,a=.103,.21,.23,.90
                end
                if h>=0 and h<=c.h+roof then
                    local shade=.27+(1-v)*.20+unit(h/(c.h+c.roof))*.38+grain
                    local seam=(h>=c.h and ((x-c.x)*.91+h*.53)%2.9<.47)
                        or (h<c.h and (h+floor(x*.31)*.62)%2.7<.27)
                    if h>=c.h then shade=shade+.12 end
                    if seam then shade=shade-.15 end
                    if h>=c.h and roof+c.h-h<.56 then shade=shade+.14 end
                    if v>.49 then shade=shade-.15 end
                    if c.row==1 then shade=shade*.74 end
                    shade=unit(shade)
                    r,g,b=low[1]+(high[1]-low[1])*shade,low[2]+(high[2]-low[2])*shade,low[3]+(high[3]-low[3])*shade
                    if abs(v+.08)<.16 and h>0 and h<min(4,c.h) then
                        r,g,b=r*.43,g*.49,b*.54
                    elseif h>=2 and h<c.h-1 and (era>0 and (h+c.id)%4.8<1.46 and (x-c.x+20)%4.4<1.37
                        or era==0 and h<3.6 and abs(v+.49)<.17) then
                        local warm=era<2
                        r,g,b=warm and .95 or .46,warm and .66 or .80,warm and .32 or .87
                    end
                    a=1
                end
                -- Only the actual era determines the shared landmark silhouette.
                if c.hub then
                    local crown=h-c.h-c.roof
                    if era==1 and abs(v-.43)<.16 and h>c.h-2 and crown<4 then
                        r,g,b,a=.36,.26,.23,1
                    elseif era==2 and crown>-.6 and crown<6 and (v/.53)^2+((crown-2.2)/3.2)^2<=1 then
                        r,g,b,a=.39+grain,.63+grain,.68+grain,1
                    elseif era>=3 and (abs(v)<.10 and crown>=-1 and crown<10
                        or abs(v)<.43 and abs(crown-6.5)<.83) then
                        r,g,b,a=.55,.84,.83,1
                    end
                end
            end
            pixels[#pixels+1]=string.char(byte(r*a*brightness),byte(g*a*brightness),byte(b*a*brightness),byte(a))
        end
    end
    return table.concat(pixels)
end
return M
