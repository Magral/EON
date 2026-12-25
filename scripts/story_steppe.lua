-- Historical Chronicle steppe. The snapshot specifies a type of ground, not
-- a mapped ridge, weather report, river or road. Restrict art to open ground.
local Map=require "scripts.planet_map"
local Random=require("scripts.eon").RNG
local M={}
local min,max,floor,abs,sin,cos,sqrt=math.min,math.max,math.floor,math.abs,math.sin,math.cos,math.sqrt
local function unit(x) return min(1,max(0,x)) end
local function mix(a,b,t) return a+(b-a)*t end
local function range(rng,a,b) return mix(a,b,rng:float()) end
local function byte(a) return floor(min(255,max(0,a))+.5) end
local function rgb(r,g,b) return string.char(byte(r),byte(g),byte(b),255) end
local noise={}
for i=0,16128 do
    local v=((i%16001)*374761+182917)%65521
    noise[i]=(v*(v+7919))%65521/65521
end
local function field(x,y,seed)
    local ix,iy=floor(x),floor(y)
    local u,v=x-ix,y-iy
    u,v=u*u*(3-2*u),v*v*(3-2*v)
    local i=(ix+iy*127+seed)%16001
    return mix(mix(noise[i],noise[i+1],u),mix(noise[i+127],noise[i+128],u),v)
end
local function put(buf,w,h,x,y,r,g,b,a)
    if x<0 or y<0 or x>=w or y>=h or a<=0 then return end
    local i=y*w+x+1
    local u,v,t=buf[i]:byte(1,3)
    buf[i]=rgb(mix(u,r,a),mix(v,g,a),mix(t,b,a))
end

-- Reuse the shipped cutout, not a prepainted vista. Decoding the one
-- bounded asset is optional; the steppe still paints in headless tests.
local outcrop
local function rock_asset()
    if outcrop==nil then
        local png=sys and image and sys.load_resource("/assets/landscape/undergrowth/shale.png")
        local art=png and image.load(png,{flip_vertically=true})
        outcrop=(art and art.type==image.TYPE_RGBA and art.width<=256 and art.height<=256
            and #art.buffer==art.width*art.height*4) and art or false
    end
    return outcrop
end

function M.profile(r,seed)
    local sx,_,_,salt=Map.landscape_light(seed,r.id,r.light)
    local elevation=unit(r.elevation or .4)
    local energy=unit(((r.light or 9)-3)/10)
    local wet=unit(r.moisture or r.climate_mean_moisture or .4)
    local life=unit(r.biomass or 0)
    return {salt=salt%16001,sun=sx,energy=energy,wet=wet,
        dry=unit((.65-wet)*2.1),life=sqrt(life),relief=.064+.18*elevation}
end

local function crest(x,p,layer)
    -- Low, asymmetric horizons remain fixed when light, biomass or humidity
    -- changes. Three different noise fields avoid copied silhouettes.
    local u=x*(3.25+layer*.73)+layer*2.7
    local swell=field(u,4+layer,p.salt+137*layer)
    local knoll=field(u*2.9,7+layer,p.salt+842)
    local ledge=field(u*7.9,2+layer,p.salt+341)
    return .434+(3-layer)*.044+p.relief*(swell*.84+knoll*.29+ledge*.071)
end

function M.skyline(r,seed,x)
    local p=M.profile(r,seed)
    return crest(x,p,1),crest(x,p,2),crest(x,p,3)
end

function M.rasterize(r,seed,w,h,aspect,checkpoint)
    local p=M.profile(r,seed)
    local pause=checkpoint or function() end
    local k=p.salt
    local side=p.sun<.5 and -1 or 1
    local ys,ns,xs={}, {}, {}
    local H=.437
    for i=0,w-1 do
        local x=(i+.5)/w
        xs[i]=x
        local a,b,c=crest(x,p,1),crest(x,p,2),crest(x,p,3)
        ys[i]={a,b,c}
        local function normal(layer)
            return unit(.49+(crest(x-.009,p,layer)-crest(x+.009,p,layer))*side*10)
        end
        ns[i]={normal(1),normal(2),normal(3)}
        if i%64==0 then pause() end
    end
    local buf,relief,light={}, {}, {}
    local water_air=unit(r.pollution or 0)
    for j=0,h-1 do
        local y=(j+.5)/h
        local depth=unit((H-y)/H)
        local ylight=14+27*p.energy
        local distance=1/(.20+depth*.80)
        -- Keep the scanline kernels separately traceable by LuaJIT.
        for i=0,w-1 do
            local x=xs[i]
            if y>=H then
                local v=(y-H)/(1-H)
                local u=x*aspect*.74+side*v*.57
                local drift=field(u*3.6,v*8.9,k+937)
                local cloud=field(u*9,v*27+drift*2.1,k+483)
                local edge=field(u*23+drift,v*53+cloud*2.3,k+53)
                relief[i]=drift*.60+cloud*.27+edge*.13
                light[i]=edge
            else
                local u=(x-.5)*aspect
                local warp=field(u*6,distance*5,k+414)
                local shade=field(u*(7+distance),distance*8+warp*2.5,k+142)
                local seams=field(u*(22+distance*4)+warp*3,distance*6+shade*3,k+414)
                local cut=field(u*(31+distance*9),distance*34+warp,k+691)
                relief[i]=unit(.12+warp*.35+shade*.33+seams*.32)
                light[i]=cut
            end
        end
        for i=0,w-1 do
            local x=xs[i]
            local dx=(x-p.sun)*aspect
            local rr,gg,bb
            if y>=H then
                local v=(y-H)/(1-H)
                local warm=(1-v)^2
                local dy=y-(.75+(p.energy-.5)*.081)
                local glare=1/(1+(dx*dx+dy*dy)*12)
                local rim=glare*glare
                local peach=warm*(.67+p.energy*.55)
                rr=21+peach*147+rim*ylight
                gg=62+peach*92+rim*52
                bb=115+warm*22+rim*53
                local cloud=relief[i]
                local mass=cloud+light[i]*.095-.54+p.wet*.10
                local density=unit(mass*23)*unit((v-.03)*5)
                local sheen=unit((.77-cloud)*2.2+rim*.36+light[i]*.16)
                rr=mix(rr,46+sheen*170, density*.78)
                gg=mix(gg,49+sheen*57, density*.76)
                bb=mix(bb,106+sheen*40,density*.71)
                local a,b,c=ys[i][1],ys[i][2],ys[i][3]
                if y<a then
                    local t=ns[i][1]
                    local edge=unit((a-y)*h*.77)
                    rr,gg,bb=mix(rr,68+t*37,edge),mix(gg,109+t*29,edge),mix(bb,154+t*24,edge)
                end
                if y<b then
                    local t=ns[i][2]
                    local edge=unit((b-y)*h*.86)
                    local grain=light[i]*13
                    rr,gg,bb=mix(rr,57+t*57+grain,edge),mix(gg,80+t*31+grain,edge),mix(bb,108+t*10+grain,edge)
                end
                if y<c then
                    local t=ns[i][3]
                    local stone=1-unit(abs(relief[i]-.33)*3.9)
                    local rim_light=unit(1-(c-y)*38)*t
                    local edge=unit((c-y)*h*.92)
                    rr=mix(rr,40+t*(58+42*p.dry)+stone*31+rim_light*41,edge)
                    gg=mix(gg,62+t*67+stone*17+rim_light*22,edge)
                    bb=mix(bb,74+t*30+stone*13+rim_light*5,edge)
                end
            else
                local grain=light[i]-.48
                local fold=relief[i]
                local side_light=unit(1-abs(dx)*.72)
                local shelf=unit((fold-.37)*1.78)
                local turf=unit(fold*.63+grain*.49-.21)*p.life
                local slit=unit((.37-fold)*5.4)*unit((grain+.30)*2.7)*depth
                local glaze=(.38+side_light*.62)*p.energy
                local grit=grain*(12+depth*29)
                local stone=unit((grain-.20)*5.1)*(.18+shelf*.62)*depth
                rr=52+shelf*(64+p.dry*62)+glaze*30+grit+turf*6-slit*17+stone*25
                gg=59+shelf*(54+p.wet*33)+glaze*23+grit+turf*34-slit*12+stone*18
                bb=58+shelf*34+glaze*22+grit-slit*4+stone*15
                -- Blend into the lit face of the nearest low ridge rather
                -- than separating it from the plain with a straight seam.
                local foot=ns[i][3]
                local belt=unit(depth*6.4)
                local seam_r,seam_g,seam_b=57+foot*(58+42*p.dry),71+foot*67,80+foot*30
                local haze=unit(1-depth*4)*(.21+water_air*.24)*belt
                rr,gg,bb=mix(seam_r,mix(rr,113,haze),belt),
                    mix(seam_g,mix(gg,123,haze),belt),mix(seam_b,mix(bb,141,haze),belt)
            end
            buf[j*w+i+1]=rgb(rr,gg,bb)
        end
        pause()
    end
    local slate=rock_asset()
    if slate then
        local rng=Random.new((seed+r.id*137)%2147483647):fork("eon.steppe.grit.v1")
        for piece=1,7 do
            local far=(7-piece)/6
            local hand=piece%2==1 and side or -side
            local reach=piece>5 and range(rng,.40,.472) or range(rng,.23,.45)
            local cx=floor(w*(.5+hand*reach))
            local cy=floor(h*(.023+far*.22+range(rng,-.013,.018)))
            local sh=max(2,floor(h*(.086-far*.065)*range(rng,.74,1.14)))
            local sw=max(3,floor(sh*slate.width/slate.height*w/(h*aspect)))
            local left=floor(cx-sw*.48)
            local ry=max(1,floor(sh*.115))
            for y=cy-ry*2,cy+ry do
                for x=left-3,left+sw+3 do
                    local visible=unit(1.05-((x-cx)/(sw*.58))^2-((y-cy)/ry)^2)
                    put(buf,w,h,x,y,27,35,48,visible*(.45-far*.23))
                end
            end
            for y=0,sh-1 do
                local sy=floor(y/sh*slate.height)
                for x=0,sw-1 do
                    local sx=floor(x/sw*slate.width)
                    if hand<0 then sx=slate.width-1-sx end
                    local at=(sy*slate.width+sx)*4+1
                    local rr,gg,bb,a=slate.buffer:byte(at,at+3)
                    local l=.72+p.energy*.23
                    local edge=unit(y/max(1,sh*.20))
                    put(buf,w,h,left+x,cy+y,rr*l,gg*l+far*8,bb*l+far*14,a/255*edge*(1-far*.35))
                end
                pause()
            end
        end
    end
    if p.life>0 then
        local rng=Random.new((seed+r.id*137)%2147483647):fork("eon.steppe.seedheads.v2")
        local shadow=side==1 and -1 or 1
        for plane=3,1,-1 do
            local far=(plane-1)/2
            local count=2+floor(p.life*24)+plane*2
            for i=1,count do
                local side2=i%2==0 and 1 or -1
                local x=floor(w*(.5+side2*range(rng,.20,.505)))
                local y=floor(h*(.034+far*.22+range(rng,-.030,.050)))
                local height_scale=(.048+(1-far)*.16)*(.56+p.life*.56)
                if plane==1 and i<=2 then
                    -- A little large-scale grass frames the edge, never
                    -- crossing the centre occupied by inhabitants or houses.
                    x=floor(w*(.5+side2*range(rng,.403,.488)))
                    y=floor(h*range(rng,.012,.029))
                    height_scale=height_scale*1.83
                end
                local tall=max(3,floor(h*height_scale*range(rng,.72,1.3)))
                local ratio=w/h/aspect
                local nr=max(3,floor(tall*.82*ratio))
                local ny=max(1,floor(nr*.15))
                for sy=-ny,ny do
                    for sx=-nr,nr do
                        local a=unit(1-(sx/nr)^2-(sy/ny)^2)
                        put(buf,w,h,x+sx+shadow*floor(nr*.27),y+sy,19,37,43,a*(.48-far*.22))
                    end
                end
                local blade_num=(plane==1 and i<=2 and 11 or 5)+floor(p.life*14)
                for b=1,blade_num do
                    local stem=floor(tall*range(rng,.48,1))
                    local lean=tall*ratio*range(rng,-.64,.64)
                    local start=x+floor(nr*range(rng,-.32,.32))
                    local gold=b%3==0
                    local l=.61+p.energy*.27+range(rng,-.08,.14)
                    local rr=(gold and 225 or 72+79*p.dry)*l
                    local gg=(gold and 181 or 117+38*p.wet)*l
                    local bb=(gold and 96 or 67)*l
                    local coat=.86-far*.38
                    for t=0,stem do
                        local z=t/max(1,stem)
                        local offset=start+lean*(z*z+.18*z)
                        local i0=floor(offset)
                        local alpha=offset-i0
                        local gain=.58+.56*z
                        put(buf,w,h,i0,y+t,rr*gain,gg*gain,bb*gain,coat*(1-alpha*.70))
                        put(buf,w,h,i0+1,y+t,rr*gain,gg*gain,bb*gain,coat*alpha*.70)
                        if gold and z>.77 then
                            local plum=unit((1-z)*5.5)*coat*.69
                            local glow=p.energy*.26+.74
                            put(buf,w,h,i0+shadow,y+t,237*glow,204*glow,149*glow,plum)
                            if b%2==0 then
                                put(buf,w,h,i0-shadow,y+t,221*glow,172*glow,119*glow,plum*.70)
                            end
                        end
                    end
                end
                pause()
            end
        end
    end
    pause()
    return table.concat(buf)
end
return M
