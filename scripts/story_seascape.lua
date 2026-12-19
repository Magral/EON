-- Historical open water in the Chronicle. A chapter does not record its
-- neighbours or the weather: never infer a coast, a storm or a second town.
-- Keep the direction of light, waterline and cloud banks tied to the site.
local Map=require "scripts.planet_map"
local M={}
local min,max,floor,abs,sin,cos=math.min,math.max,math.floor,math.abs,math.sin,math.cos
local function unit(x) return min(1,max(0,x)) end
local function mix(a,b,t) return a+(b-a)*t end
local function byte(a) return floor(min(255,max(0,a))+.5) end
local function hash(x,y,k)
    local n=(x*37501+y*70241+k)%65521
    return (n*(n+7219))%65521/65521
end
-- Shared read-only noise field. The seed shifts each sampled octave.
-- Repeat the first 128 values so a cell spanning the seam is continuous.
local lattice={}
for i=0,16000+128 do lattice[i]=hash(i%16001,3,7) end
local function field(x,y,k)
    local i,j=floor(x),floor(y)
    local s,t=x-i,y-j
    s,t=s*s*(3-2*s),t*t*(3-2*t)
    local p=(i+127*j+k)%16001
    return mix(mix(lattice[p],lattice[p+1],s),mix(lattice[p+127],lattice[p+128],s),t)
end

function M.rasterize(r,seed,w,h,aspect,checkpoint)
    local sun,sy,_,k=Map.landscape_light(seed,r.id,r.light)
    local energy=unit(((r.light or 9)-3)/10)
    k=k%16001
    local wet=unit(r.moisture or r.climate_mean_moisture or .5)
    local haze=unit(r.pollution or 0)
    local bloom=unit(r.biomass or 0)
    local light=.60+energy*.46-haze*.10
    local wind=hash(1,1,k)*2-1
    local phase=hash(3,1,k)*6.283
    local rows,layer,reflection={}, {}, {}
    for j=0,h-1 do
        local y=(j+.5)/h
        local depth=unit((.42-y)/.42)
        local distance=1/(.093+depth*.88)
        local row={}
        -- Shape first, then light. Keep the two hot scanline loops short
        -- enough for mobile LuaJIT and reuse their two strips of working memory.
        if y>=.42 then
            local v=(y-.42)/.58
            for i=0,w-1 do
                local x=(i+.5)/w
                -- Long, side-lit banks and smaller torn edges. Cloud colour
                -- comes from the same light as the sea, not a white overlay.
                local u=x*aspect+v*wind*.13
                local base=field(u*3.4,v*4,k+85)
                local wisps=field(u*9,v*21+base*2,k+104)
                local edge=field(u*29+base,v*54+wisps*2,k+52)
                layer[i]=base*.52+wisps*.28+edge*.12+.08*field(u*76,v*151,k+72)
                reflection[i]=wisps*.24+edge*.15
            end
        else
            for i=0,w-1 do
                local x=(i+.5)/w
                -- Narrow ripples at the horizon, longer overlapping facets
                -- below. Keep the brightest reflected light under the disk.
                local u=(x-.5)*aspect
                local chop=field(u*(10+distance),y*112,k+17)
                local crest=field(u*(22+distance),y*216+chop*1.6,k+122)
                local swell=sin(distance*13+3.4*chop+u*5+phase)
                local facet=cos(distance*25-u*11+crest*4.5-phase)
                layer[i]=unit(.33+swell*.24+facet*.12+chop*.23+crest*.14)
                reflection[i]=crest
            end
        end
        for i=0,w-1 do
            local x=(i+.5)/w
            local dx=(x-sun)*aspect
            local r0,g0,b0
            if y>=.42 then
                local v=(y-.42)/.58
                local d=dx*dx+(y-sy)^2
                local glow=1/(1+d*10)
                local cone=unit(1-abs(dx)*.93)
                local mist=(1-v)^2
                local band=unit(1-abs(v-.31)*2.8)
                local cloud=layer[i]
                local mass=cloud+(.11-.21*cone)+wet*.10-.59
                local coverage=unit(mass*27)*unit((d-.005)*33)*unit((v-.018)*16)
                local rim=unit(1-abs(mass-.022)*12)
                local lightwell=glow*glow
                local shine=unit((.0031-d)*2600)
                local red=13+204*mist+band*71+lightwell*205+shine*138
                local green=46+106*mist+band*27+glow*70+lightwell*85+shine*145
                local blue=99+28*mist+band*19+glow*63+shine*132
                local lit=unit(.06+reflection[i]+rim*.51+lightwell*.88)
                local warmth=unit(1.37-v*.94+glow*.23)
                r0=mix(red,21+lit*221*warmth+32*mist,coverage)
                g0=mix(green,39+lit*83+33*mist,coverage)
                b0=mix(blue,86+lit*51+25*mist,coverage)
            else
                local face,crest=layer[i],reflection[i]
                local shine=unit((face-.57)*4.3)
                local sky=unit(1-depth*4)
                local beam=1/(1+((dx+(crest-.5)*.24)/(.042+depth*.34))^2)
                local glint=beam*(.17+.95*shine)*(1-depth*.85)
                local cap=unit((face-.88)*11)
                r0=5+23*face+77*sky+glint*216+cap*43
                g0=53+(78+32*bloom)*face+30*sky+glint*118+cap*46
                b0=84+83*face+11*sky+glint*68+cap*35
            end
            row[i+1]=string.char(byte(r0*light),byte(g0*light),byte(b0*(.79+.21*light)),255)
        end
        rows[j+1]=table.concat(row)
        if checkpoint and j%4==3 then checkpoint() end
    end
    return table.concat(rows)
end
return M
