-- EON's temperate valley compositor. The presentation bands are quantized by
-- the caller; no simulation state, files, or unbounded caches are consumed.
local Random = require "visual_core.random"
local M = {}
local trees
local abs, floor, max, min, sin, sqrt = math.abs, math.floor, math.max, math.min, math.sin, math.sqrt
local function unit(x) return max(0,min(1,x)) end
local function pixel(r,g,b)
    return string.char(floor(unit(r)*255+.5),floor(unit(g)*255+.5),floor(unit(b)*255+.5),255)
end
local function fleck(x,y,salt)
    local q=(x*374761+y*668265+salt)%65521
    return ((q*(q+7919))%65521)/65521-.5
end
local function mottle(x,y,salt)
    local ix,iy=floor(x),floor(y)
    local dx,dy=x-ix,y-iy
    dx,dy=dx*dx*(3-2*dx),dy*dy*(3-2*dy)
    local a,b,c,d=fleck(ix,iy,salt),fleck(ix+1,iy,salt),fleck(ix,iy+1,salt),fleck(ix+1,iy+1,salt)
    return (a+(b-a)*dx)*(1-dy)+(c+(d-c)*dx)*dy
end
local function tree_elements()
    if trees ~= nil then return trees end
    if not sys or not image then return nil end
    local result={}
    for i,name in ipairs({"ridgewood","fernwood"}) do
        local png=sys.load_resource("/assets/landscape/trees/"..name..".png")
        local art=png and image.load(png,{premultiply_alpha=true,flip_vertically=true})
        if not art or art.type~=image.TYPE_RGBA or art.width>256 or art.height>256
            or #art.buffer~=art.width*art.height*4 then
            trees=false
            return nil
        end
        result[i]=art
    end
    trees=result
    return trees
end

function M.rasterize(seed, region_id, width, height, aspect, light, elevation, moisture, life)
    local rng=Random.new((seed+region_id*371)%2147483647):fork("eon.forest.valley.v1")
    local phase,weather=rng:float(0,6.283),rng:float(0,6.283)
    local side=rng:integer(0,1)==0 and -1 or 1
    local sun=.5+side*.21
    local gain=.64+unit((light-3)/10)*.39
    local ridge_gain=.74+elevation*.39
    local wet=moisture>=.50
    local salt=seed%65521+region_id*371
    local cloth={}
    -- Place the source behind a bend at the foot of the distant hills;
    -- the channel should recede into the valley, not climb up the backdrop.
    local channel_top=.432+elevation*.018
    local function course(y)
        local d=unit((channel_top-y)/channel_top)
        return .48+side*(.18*d-.08*d*d)+sin(phase+y*18)*(.005+d*.081),
            (.006+.129*d^1.57)*(wet and (.80+moisture*.37) or .36)
    end
    local skyline={}
    for i=0,width-1 do
        local x=(i+.5)/width
        local v=(x-.5)*aspect
        local slopes={}
        for plane=1,3 do
            local u=v+(plane-1)*.92
            local spine=.5+.36*sin(u*3.1+phase)+.12*sin(u*8.9+weather)
            local ledge=sin(u*19.1-weather)+sin(u*27.3+phase)*.36
            slopes[plane]=(0.70-plane*.09)+(spine*.125+ledge*.011)*ridge_gain
        end
        skyline[i]=slopes
    end
    for j=0,height-1 do
        local y=(j+.5)/height
        local open,w=course(y)
        for i=0,width-1 do
            local x=(i+.5)/width
            local v=(x-.5)*aspect
            local seam=fleck(i,j,salt)
            local strata=mottle(v*11+y*3,y*23+sin(v*7)*2,salt)*1.25+seam*.53
            local dx =(x-sun)*aspect
            local glow=unit(1-(dx*dx+(y-.82)^2)*3.2)^3
            local mist=unit(1-abs(y-.58)*7)
            local cloud=unit(sin(v*6.4+y*21+weather)+sin(v*2-y*32+phase)*.49-.74)
                *unit(1-abs(y-.84)*7)*.14
            local r,g,b=.18+.49*(1-y)+glow*.23+cloud,.36+.43*(1-y)+glow*.13+cloud,.51+.32*(1-y)+glow*.08+cloud
            for plane=1,3 do
                local cover=unit((skyline[i][plane]-y)*height)
                if cover>0 then
                    local t=1-(plane-1)*.32
                    local dark=unit((skyline[i][plane]-y)*4)
                    local grain=strata*(.022+(1-t)*.05)
                    local ravine=unit(sin(v*18+y*21+phase)*.5+.32)*.08
                    local sunwash=glow*.08+mist*t*.062
                    local lr=.093+t*.22+sunwash-dark*.047+grain-ravine*(1-t)
                    local lg=.26+t*.22+sunwash-dark*.09+grain-ravine*(1-t)
                    local lb=.20+t*.37+sunwash-dark*.065+grain
                    r,g,b=r+(lr-r)*cover,g+(lg-g)*cover,b+(lb-b)*cover
                end
            end
            local bank=.418+.060*sin(v*1.49+phase)+.017*sin(v*10.4)
            local land=unit((bank-y)*height)
            if land>0 then
                local damp=unit(1-abs(x-open)/(w*2.7+.05))
                local d=unit((bank-y)*3.2)
                local patch=unit(.53+mottle(v*9,y*15,salt+173)*1.3+seam*.15)
                local shade=.75+glow*.24-d*.12+strata*(.072+.035*d)
                local lr=(.24+patch*.13-damp*.054)*shade
                local lg=(.34+patch*.15-damp*.055)*shade
                local lb=(.16+patch*.08+damp*.032)*shade
                r,g,b=r+(lr-r)*land,g+(lg-g)*land,b+(lb-b)*land
            end
            if y<channel_top then
                local edge=abs(x-open)-w*(1+.11*strata)
                local channel=unit(.5-edge*width*.85)*unit((channel_top-y)*38)
                local gravel=unit(1-abs(edge)*width*.32)*unit((channel_top-y)*35)
                local sand=.37+.13*seam+glow*.10
                r,g,b=r+(sand-r)*gravel*.74,g+(sand*.91-g)*gravel*.74,b+(sand*.62-b)*gravel*.74
                if channel>0 then
                    local ripple=unit(sin(y*207+sin(v*39+y*22)*1.1+weather)*.58-.36)
                        *unit(.66+strata*1.1)
                    local depth=unit(-edge/(w*.67+.006))
                    local reflection=unit(.58-abs(x-sun)*aspect*.38)*unit(.33+strata*.95)
                    local lr,lg,lb=.46+strata*.064,.39+strata*.072,.25+strata*.050
                    if wet then
                        lr=.16-depth*.10+ripple*.18+reflection*.13
                        lg=.36-depth*.125+ripple*.23+reflection*.24
                        lb=.34+depth*.013+ripple*.20+reflection*.24
                    end
                    r,g,b=r+(lr-r)*channel,g+(lg-g)*channel,b+(lb-b)*channel
                end
            end
            cloth[j*width+i+1]=pixel(r*gain,g*gain,b*gain)
        end
    end
    local function blend(x,y,r,g,b,a)
        if x<0 or y<0 or x>=width or y>=height or a<=0 then return end
        local idx=y*width+x+1
        local br,bg,bb=cloth[idx]:byte(1,3)
        cloth[idx]=pixel(br/255+(r*gain-br/255)*a,bg/255+(g*gain-bg/255)*a,bb/255+(b*gain-bb/255)*a)
    end
    local botanical=tree_elements()
    local function planted_tree(q,index,mirror,haze,tint)
        local source=botanical[index]
        local sh,sw=source.height,source.width
        local h=q.h*1.52
        local w=h*(sw/sh)*width/height/aspect*q.v
        local left=q.x-w*.49
        local rx,ry=w*.52,max(1,h*.07)
        for y=max(0,floor(q.y-ry)),min(height-1,floor(q.y+ry)) do
            local dy=(y-q.y)/ry
            for x=max(0,floor(q.x-rx)),min(width-1,floor(q.x+rx)) do
                local dx=(x-q.x)/rx
                blend(x,y,.063,.087,.033,unit(1-dx*dx-dy*dy)*.56)
            end
        end
        local src=source.buffer
        for y=max(0,floor(q.y)),min(height-1,floor(q.y+h)-1) do
            local sy=unit((y+.5-q.y)/h)*(sh-1)
            local iy=floor(sy);local dy=sy-iy
            local row,next_row=iy*sw,min(sh-1,iy+1)*sw
            for x=max(0,floor(left)),min(width-1,floor(left+w)-1) do
                local u=unit((x+.5-left)/w)
                local sx=(mirror and 1-u or u)*(sw-1)
                local ix=floor(sx);local dx=sx-ix
                local k,l=(row+ix)*4+1,(next_row+ix)*4+1
                local step=ix<sw-1 and 4 or 0
                local r1,g1,b1,a1=src:byte(k,k+3)
                local r2,g2,b2,a2=src:byte(k+step,k+step+3)
                local r3,g3,b3,a3=src:byte(l,l+3)
                local r4,g4,b4,a4=src:byte(l+step,l+step+3)
                local p,s,t,u=(1-dx)*(1-dy),dx*(1-dy),(1-dx)*dy,dx*dy
                local a=(a1*p+a2*s+a3*t+a4*u)/255
                if a>.01 then
                    local r,g,b=(r1*p+r2*s+r3*t+r4*u)/255,
                        (g1*p+g2*s+g3*t+g4*u)/255,(b1*p+b2*s+b3*t+b4*u)/255
                    local front=1-haze
                    local i=y*width+x+1
                    local br,bg,bb=cloth[i]:byte(1,3)
                    cloth[i]=pixel(br/255*(1-a)+gain*(r*front*tint+a*haze*.30),
                        bg/255*(1-a)+gain*(g*front*(.89+moisture*.14)+a*haze*.42),
                        bb/255*(1-a)+gain*(b*front+a*haze*.43))
                end
            end
        end
    end
    local function stone(cx,cy,radius,distance,shape)
        local rx=max(1,radius*width/height/aspect)
        local ry=max(.8,radius*.48)
        for y=max(0,floor(cy-ry-1)),min(height-1,floor(cy+ry+1)) do
            for x=max(0,floor(cx-rx-1)),min(width-1,floor(cx+rx+1)) do
                local u,v=(x-cx)/rx,(y-cy)/ry
                local facet=abs(u+.17*v)+abs(v*.76-u*.19)
                local rough=fleck(x,y,salt+shape)
                local a=unit((1-facet+rough*.13)*min(rx,ry)*1.35)
                if a>0 then
                    local bedding=(v+u*.36+shape)%1
                    local lit=unit(.47+v*.35+(sun-.5)*u+rough*.27)
                    local grit=(bedding<.16 and -.08 or 0)+lit*.22
                    local moss=moisture*unit(v*.55+.33+rough*.56)
                    blend(x,y,.23+grit+distance*.21,.245+grit+moss*.14+distance*.26,
                        .20+grit*.89-moss*.05+distance*.25,a*.95)
                end
            end
        end
    end
    local shore=rng:fork("shore.pebbles")
    for k=1,36 do
        local t=1-(k-1)/35
        local yn=.025+t*t*.345
        local open,w=course(yn)
        local bank=k%2==0 and 1 or -1
        local xn=open+bank*(w+shore:float(-.011,.033))
        stone(xn*width,yn*height,height*(.012+(1-t)*.045)*shore:float(.42,1.15),t*.32,k)
    end
    local function limb(x,y,tx,ty,thickness,distance)
        local count=max(1,floor(max(abs(tx-x),abs(ty-y))))
        for i=0,count do
            local t=i/count
            local px,py=floor(x+(tx-x)*t+.5),floor(y+(ty-y)*t+.5)
            local wx=max(0,floor(thickness*(1-t*.7)))
            for d=-wx,wx do
                local face=d/max(1,wx)
                local grain=sin((py+px*.21)*1.84)*.021
                blend(px+d,py,.17+face*.042+distance*.21+grain,
                    .16+face*.033+distance*.27+grain,.095+face*.021+distance*.23,.92)
            end
        end
    end
    local function crown(cx,cy,rx,ry,dist,tint,shade)
        rx,ry=max(1,rx),max(1,ry)
        for y=max(0,floor(cy-ry-1)),min(height-1,floor(cy+ry+1)) do
            for x=max(0,floor(cx-rx-1)),min(width-1,floor(cx+rx+1)) do
                local u,v=(x-cx)/rx,(y-cy)/ry
                local flecks=fleck(x,y,salt+floor(tint*974))*1.65
                local rim=1-u*u-v*v+flecks*.22
                if rim>0 then
                    local lit=unit(.48+v*.39+(sun-.5)*u+flecks*.22+shade)
                    local moss=unit(.65+tint*.38)
                    local r=.062+lit*(.24+moss*.10)+dist*.17
                    local g=.15+lit*.37+dist*.09
                    local b=.077+lit*.095+dist*.24
                    blend(x,y,r,g,b,unit(rim*min(rx,ry)*.91)*(.96-dist*.23))
                end
            end
        end
    end
    local density=floor(4+life*16)
    -- Far crowns mix with fog; the same valley opens between the closer banks.
    for layer=3,1,-1 do
        local dist=(layer-1)*.34
        local trees={}
        for k=1,density+layer*5 do
            local y=(layer==3 and .374 or layer==2 and .285 or .09)+rng:float(0,.075)
            local open,w=course(y)
            local x=rng:float(-.024,1.024)
            local yr=(layer==3 and .055 or layer==2 and .135 or .31)*rng:float(.54,1.42)
            if abs(x-open)>w+.045+yr/aspect*.25 then
                trees[#trees+1]={x=x*width,y=y*height,h=yr*height,v=rng:float(.7,1.38)}
            end
        end
        table.sort(trees,function(a,b) return a.y>b.y or a.y==b.y and a.x<b.x end)
        local placement=rng:fork("detailed.specimens."..layer)
        for _,q in ipairs(trees) do
            if botanical and (layer==1 or (layer==2 and placement:float(0,1)<.47)) then
                local index=placement:float(0,1)<(.19+.62*moisture) and 2 or 1
                planted_tree(q,index,side==1,dist*.74,placement:float(.73,1.02))
            else
                local x,y,h=q.x,q.y,q.h
                local sx=q.v*width/height/aspect
                local lean=rng:float(-.23,.23)*h*sx
                local tx,ty=x+lean,y+h*.91
                limb(x,y,tx,ty,h*.045,dist)
                for k=1,4 do
                    local f=h*(.46+k*.09)
                    local spread=(k%2==0 and 1 or -1)*h*sx*rng:float(.16,.50)
                    local bx,by=x+lean*.68+spread,y+f+h*rng:float(.01,.18)
                    limb(x+lean*.25,y+f-h*.14,bx,by,h*.022,dist)
                    crown(bx,by,h*sx*rng:float(.17,.32),h*rng:float(.14,.24),dist,rng:float(-.5,.9),-.11)
                    for _=1,3 do
                        crown(bx+h*sx*rng:float(-.17,.17),by+h*rng:float(-.06,.15),
                            h*sx*rng:float(.10,.19),h*rng:float(.09,.15),dist,rng:float(-.5,1.4),.075)
                    end
                end
                crown(tx,ty,h*sx*.26,h*.16,dist,rng:float(.1,1.1),.16)
            end
        end
    end
    -- Fronds meet the open water in small groups rather than random dots.
    -- Their bending stems and paired leaflets give a readable near scale.
    local brush=rng:fork("bank.ferns")
    for k=1,5+floor(life*15) do
        local t=brush:float(0,1)
        local yn=.018+t*t*.24
        local open,w=course(yn)
        local bank=k%2==0 and 1 or -1
        local xn=open+bank*(w+brush:float(.018,.21))
        local x,y=floor(xn*width),floor(yn*height)
        local h=height*(.085-.053*t)*brush:float(.70,1.18)
        local ratio=width/height/aspect
        local shade=.83+.17*t
        for blade=-2,2 do
            local bend=blade*ratio*h*.25+brush:float(-.093,.093)*h
            local rise=max(2,floor(h*brush:float(.66,1.07)*(1-abs(blade)*.13)))
            for j=0,rise do
                local u=j/rise
                local px=floor(x+bend*u*u+.5)
                blend(px,y+j,.27*shade,.44*shade,.142*shade,.84)
                if j%2==0 and u>.22 then
                    local spread=max(1,floor(h*ratio*.13*(1-u)*2))
                    for d=1,spread do
                        local light=d/spread
                        blend(px-d,y+j+floor(d*.38),.19+.085*light,.34+.21*light,.105+.032*light,.75)
                        blend(px+d,y+j+floor(d*.44),.15+.09*light,.29+.23*light,.088+.04*light,.81)
                    end
                end
            end
        end
    end
    return table.concat(cloth)
end

return M
