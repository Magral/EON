-- EON ocean observation: a seeded 2D composition tied to the real coast.
local Random=require "visual_core.random"
local Valley=require "scripts.temperate_illustration"
local M={}
local min,max,abs,sin,cos,floor=math.min,math.max,math.abs,math.sin,math.cos,math.floor
local function unit(x) return max(0,min(1,x)) end
local function blend(a,b,t) return a+(b-a)*t end
local function hash(x,y,k)
    local v=(x*37501+y*70241+k)%65521
    return ((v*(v+7219))%65521)/65521
end
local function field(x,y,k)
    local i,j=floor(x),floor(y)
    local u,v=x-i,y-j
    u,v=u*u*(3-2*u),v*v*(3-2*v)
    return blend(blend(hash(i,j,k),hash(i+1,j,k),u),blend(hash(i,j+1,k),hash(i+1,j+1,k),u),v)
end
local function band(v,levels) return floor(unit(tonumber(v) or .5)*levels+.5) end

function M.profile(map,id)
    local region=map.regions[id]
    if not region then return end
    local shore
    for _,index in ipairs(region.neighbors or {}) do
        local n=map.regions[index]
        if n and n.biome~="ocean" then
            if not shore or (n.elevation or 0)>(shore.elevation or 0) then shore=n end
        end
    end
    local wet=band(region.climate_mean_moisture or region.moisture,6)
    local temp=band(region.climate_mean_temperature or region.temperature,8)
    local rock=shore and band(shore.elevation,8) or 0
    local terrain=shore and shore.biome or "ocean"
    local coast=shore and shore.id or 0
    local key=table.concat({wet,temp,coast,rock,terrain},":")
    return {wet=wet/6,temp=temp/8,rock=rock/8,terrain=terrain,coast=coast,key=key}
end

local function scene_rng(seed,id)
    return Random.new(seed):fork("eon.ocean.illustration."..id)
end

function M.glint_lane(seed,id,profile)
    if not profile or profile.coast==0 then return .09,.91 end
    local rng=scene_rng(seed,id)
    rng:float()
    rng:float()
    if rng:integer(0,1)==0 then return .09,.60 end
    return .40,.91
end

-- Composite a section of detailed rock over the generated land silhouette.
-- The same transparent cutout is a geological element, not a whole view.
local function rock_texel(art,s,t)
    local x,y=s*(art.width-1),t*(art.height-1)
    local ix,iy=floor(x),floor(y)
    local dx,dy=x-ix,y-iy
    local stride=art.width*4
    local xstep=ix<art.width-1 and 4 or 0
    local ystep=iy<art.height-1 and stride or 0
    local q=iy*stride+ix*4+1
    local r1,g1,b1,a1=art.buffer:byte(q,q+3)
    local r2,g2,b2,a2=art.buffer:byte(q+xstep,q+xstep+3)
    q=q+ystep
    local r3,g3,b3,a3=art.buffer:byte(q,q+3)
    local r4,g4,b4,a4=art.buffer:byte(q+xstep,q+xstep+3)
    return blend(blend(r1,r2,dx),blend(r3,r4,dx),dy)/255,
        blend(blend(g1,g2,dx),blend(g3,g4,dx),dy)/255,
        blend(blend(b1,b2,dx),blend(b3,b4,dx),dy)/255,
        blend(blend(a1,a2,dx),blend(a3,a4,dx),dy)/255
end

function M.rasterize(seed,id,w,h,aspect,light,p,pause)
    local k=((seed+id*137)%65521)*144269
    local rng=scene_rng(seed,id)
    local phase,phase2=rng:float(0,6.283),rng:float(0,6.283)
    local side=rng:integer(0,1)==0 and -1 or 1
    local sun=.24+k%511/970
    local energy=unit((light-3)/10)
    local dusk=1-energy
    local horizon=.43+rng:float(-.030,.028)
    local solar_y=.77-dusk*.13
    local coast=p.coast~=0
    local bare=p.terrain=="desert" or p.terrain=="tundra" or p.terrain=="alpine"
    local terrace=coast and p.rock>=.25 and not bare and Valley.terrace()
    local cliff_h=.44+p.rock*.25
    local cliff_base=.064+p.rock*.042
    local cliff_left=-.046+rng:float(-.026,.041)
    local cliff_width=(.58+p.rock*.27)/aspect
    local headlands={}
    for i=0,w-1 do
        local x=(i+.5)/w
        local u=side==1 and x or 1-x
        local dome=unit((.54-u)*3.2)
        local crag=field(u*21,2.4,k+321)*.047+field(u*48,6.4,k+871)*.023
        headlands[i]=horizon+(dome^1.8)*(.094+p.rock*.28)+crag*dome
    end
    local rows={}
    for j=0,h-1 do
        local row={}
        local y=(j+.5)/h
        local deep=unit((horizon-y)/horizon)
        local distance=1/(.075+deep*.74)
        local head=.027+deep*.28+(p.rock*.033)
        for i=0,w-1 do
            local x=(i+.5)/w
            local u=side==1 and x or 1-x
            local v=(x-.5)*aspect
            local dx=(x-sun)*aspect
            local glare=unit(1-(dx*dx+(y-solar_y)^2)*3.7)^3
            local r,g,b
            local lip=coast and head+(.06+deep*.08)*(field(y*24,v*1.1,k+214)-.45) or 0
            if y<horizon then
                local choppiness=field(v*(6+deep*22),y*78,k+155)
                local bands=field(v*distance*.92,deep*distance*1.8,k+742)
                local normal=sin(9.8*distance+v*6.4+bands*5.4+phase)
                local crossed=cos(17.6*distance-v*8.6+choppiness*4.4+phase2)
                local basin=unit(.53+normal*.29+crossed*.14+choppiness*.32)
                local glint=unit((basin-.38)*2.8)*unit(1-abs(dx+(choppiness-.5)*.11)/( .115+deep*.25))
                local scale=unit((1-deep)*1.3)
                local shelf=coast and unit(1-abs(u-head)/(.055+deep*.28))*deep or 0
                local crest=unit((normal+crossed*.40-.96)*1.7)
                    *unit((choppiness+bands*.35-.55)*2.2)*(.12+p.wet*.18)
                r=.035+basin*.107+scale*.102+glint*(.16+dusk*.17)+crest*.44+shelf*.043
                g=.127+p.temp*.036+basin*.196+scale*.15+glint*.25+crest*.60+shelf*.19
                b=.23+basin*.22+scale*.168+glint*.31+crest*.57+shelf*.15
                local air=unit(1-deep*15)*.71
                r,g,b=blend(r,.40+glare*.16,air),blend(g,.53+glare*.14,air),blend(b,.62+glare*.10,air)
                if coast then
                    local foam=unit(1-abs(u-lip)/(.010+deep*.026))*(.29+choppiness*.49)
                    r,g,b=blend(r,.58,foam),blend(g,.79,foam),blend(b,.78,foam)
                end
            else
                local atmospheric=unit((1-y)*.90)
                local curl=field(v*5.7+y*2.9,y*14,k+16)
                local cloud=unit((field(v*12-y*3,y*32+curl*1.9,k+71)+curl*.53-1.0)*2.8)
                cloud=cloud*unit(1-abs(y-.76)*4.5)*(.12+p.wet*.23)
                r,g,b=.073+atmospheric*(.26+dusk*.10)+glare*(.22+dusk*.22)+cloud,
                    .17+atmospheric*.43+glare*.25+cloud*.95,
                    .31+atmospheric*.44+glare*.19+cloud*.87
                local disk=unit(1.0-(dx*dx+(y-solar_y)^2)*1080)
                r,g,b=r+disk*.57,g+disk*.53,b+disk*.44
            end
            if coast then
                local rock=headlands[i]-y
                local outline=y>=horizon and unit(rock*h) or unit((lip-u)*w)
                if outline>0 then
                    -- Bedding runs across the rock, joints down it.
                    -- Break both against large eroded masses so the face
                    -- does not read like regular scales or green tiles.
                    local mass=field(u*7.7+y*2.7,y*8.4,k+537)
                    local grain=field(u*67+y*16,y*94,k+1007)
                    local fracture=field(u*31+y*5.2,y*4.8,k+892)
                    local cuts=unit((.32-fracture)*2.8)
                    local bed=sin((y+mass*.062+u*.16)*102+mass*6.4)
                    local strata=unit(.53+bed*.26+grain*.16)
                    local plate=unit(.30+mass*.68-cuts*.28)
                    local cap=y>=horizon and unit(1-abs(rock)*23) or 0
                    local green=bare and 0 or unit((mass-.37)*1.6)*(.031+cap*.10)
                    local spray=unit(1-abs(rock)*11)*unit(1-deep*5)
                    local distant=unit((u-.12)*2.2)*unit(1-deep)*.51
                    local rr=.062+plate*.28+strata*.064+energy*.081+spray*.07
                    local rg=.087+plate*.29+strata*.043+green+spray*.10
                    local rb=.091+plate*.26+strata*.031+spray*.13-green*.16
                    rr,rg,rb=blend(rr,.32,distant),blend(rg,.44,distant),blend(rb,.46,distant)
                    r,g,b=blend(r,rr,outline),blend(g,rg,outline),blend(b,rb,outline)
                end
            end
            if terrace then
                local t=(y-cliff_base)/cliff_h
                local s=(u-cliff_left)/cliff_width
                if s>0 and s<1 and t>0 and t<1 then
                    local rr,gg,bb,aa=rock_texel(terrace,s,t)
                    local lay=unit(t*17)*.95
                    local clear=1-lay*aa
                    r,g,b=r*clear+rr*lay*(.72+energy*.32),g*clear+gg*lay*(.78+energy*.25),
                        b*clear+bb*lay*(.91+energy*.14)
                end
            end
            row[i+1]=string.char(floor(unit(r)*255+.5),floor(unit(g)*255+.5),floor(unit(b)*255+.5),255)
        end
        rows[j+1]=table.concat(row)
        if pause then pause() end
    end
    return table.concat(rows)
end
return M
