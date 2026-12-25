-- Editorial illustrations of actions, not scenes from the recipient's future.
-- The same motif denotes the same rule across worlds. No species, structure,
-- climate, damage or outcome is inferred from an action id.
local M={WIDTH=280,HEIGHT=88,REVISION=2}
local tints={
    restore={.32,.76,.53}, relief={.92,.74,.34}, adapt={.92,.64,.31},
    immunity={.44,.76,.93}, shelter={.90,.64,.30}, heal={.35,.86,.75},
    mediate={.91,.73,.40}, inspire={.37,.78,.96}, diversify={.72,.53,.94},
    conserve={.36,.79,.53}, observe={.57,.66,.94}
}
local min,max,sqrt,abs,floor=math.min,math.max,math.sqrt,math.abs,math.floor
local function unit(x)return min(1,max(0,x))end
local function mix(a,b,x)return {a[1]+(b[1]-a[1])*x,a[2]+(b[2]-a[2])*x,a[3]+(b[3]-a[3])*x}end
local function byte(x)return floor(unit(x)*255+.5)end
function M.raster(seed,region,event_year,choice,climate,aspect)
    local w,h=M.WIDTH,M.HEIGHT
    local tone=tints[choice] or tints.observe
    -- Preserve the geometry of the central engraving on wider displays.
    -- The dark field stretches; the motif itself does not.
    local sx=min(1,max(.48,(w/h)/(aspect or w/h)))
    local function screen_x(x)return 140+(x-140)*sx end
    local low={.026,.061,.099}
    local shadow=mix(low,tone,.14)
    local mid=mix(low,tone,.52)
    local gold={.94,.76,.39}
    local bright=mix(tone,{.88,.97,1},.44)
    local pixels={}
    local function put(x,y,c,a)
        if a<=0 then return end
        local i=(y*w+x)*3+1
        for k=1,3 do pixels[i+k-1]=pixels[i+k-1]+(c[k]-pixels[i+k-1])*a end
    end
    for y=0,h-1 do
        for x=0,w-1 do
            local dx=(x-w*.5)/(w*.5)
            local dy=(y-h*.49)/(h*.5)
            local glow=max(0,1-sqrt(dx*dx+dy*dy*.62))
            local q=.045+glow*.23+((x*13+y*23)%11)*.0014
            local i=(y*w+x)*3+1
            for k=1,3 do pixels[i+k-1]=low[k]+tone[k]*q end
        end
    end
    -- All coordinates in a shared 280x88 design space (bottom origin).
    local function ellipse(cx,cy,rx,ry,col,edge,opacity)
        cx,rx=screen_x(cx),rx*sx
        for y=max(0,floor(cy-ry-1)),min(h-1,floor(cy+ry+1)) do
            for x=max(0,floor(cx-rx-1)),min(w-1,floor(cx+rx+1)) do
                local d=sqrt(((x+.5-cx)/rx)^2+((y+.5-cy)/ry)^2)
                local a=unit((1-d)*min(rx,ry)+.5)
                if edge then a=a*unit((d-1+edge/min(rx,ry))*min(rx,ry)+.5) end
                local paint=col
                if not edge then
                    local light=unit((y-cy)/ry*.25-(x-cx)/rx*.17+.56)
                    paint=mix(mix(low,col,.67),mix(col,bright,.24),light)
                end
                put(x,y,paint,a*(opacity or 1))
            end
        end
    end
    local function line(x1,y1,x2,y2,weight,col,opacity)
        x1,x2=screen_x(x1),screen_x(x2)
        local vx,vy=x2-x1,y2-y1;local d=vx*vx+vy*vy
        for y=max(0,floor(min(y1,y2)-weight-1)),min(h-1,floor(max(y1,y2)+weight+1)) do
            for x=max(0,floor(min(x1,x2)-weight-1)),min(w-1,floor(max(x1,x2)+weight+1)) do
                local a=d>0 and unit(((x+.5-x1)*vx+(y+.5-y1)*vy)/d) or 0
                local dist=sqrt((x+.5-x1-a*vx)^2+(y+.5-y1-a*vy)^2)
                put(x,y,col,unit(weight*.5-dist+.5)*(opacity or 1))
            end
        end
    end
    local function polygon(v,col,opacity)
        local vv={} for i=1,#v,2 do vv[i],vv[i+1]=screen_x(v[i]),v[i+1] end;v=vv
        local lx,ly,hx,hy=w,h,0,0
        for i=1,#v,2 do lx=min(lx,v[i]);hx=max(hx,v[i]);ly=min(ly,v[i+1]);hy=max(hy,v[i+1]) end
        for y=max(0,floor(ly)),min(h-1,floor(hy)) do
            for x=max(0,floor(lx)),min(w-1,floor(hx)) do
                local coverage=0
                for _,dy in ipairs{.25,.75} do for _,dx in ipairs{.25,.75} do
                    local px,py=x+dx,y+dy;local inside=false;local j=#v-1
                    for i=1,#v,2 do
                        local ay,by=v[i+1],v[j+1]
                        if (ay>py)~=(by>py) and px<(v[j]-v[i])*(py-ay)/(by-ay)+v[i] then inside=not inside end
                        j=i
                    end
                    if inside then coverage=coverage+.25 end
                end end
                if coverage>0 then
                    local grad=(y-ly)/max(1,hy-ly)
                    local grain=((x*43+y*17)%19)*.0008
                    local light=unit(.26+grad*.68+grain)
                    local paint=mix(mix(low,col,.61),mix(col,bright,.23),light)
                    put(x,y,paint,coverage*(opacity or 1))
                end
            end
        end
    end
    local function outline(v,col,weight)
        for i=1,#v,2 do local j=i+2;if j>#v then j=1 end;line(v[i],v[i+1],v[j],v[j+1],weight or 1,col) end
    end
    local function node(x,y,r,col)
        ellipse(x,y,r+3,r+3,col,nil,.12)
        ellipse(x,y,r,r,col)
        ellipse(x,y,r*.54,r*.54,shadow)
    end
    local function leaf(x,y,dx,dy,col)
        local nx,ny=-dy*.28,dx*.28
        local v={x,y,x+dx*.38+nx,y+dy*.38+ny,x+dx*.72+nx*.65,y+dy*.72+ny*.65,
                 x+dx,y+dy,x+dx*.72-nx*.65,y+dy*.72-ny*.65,x+dx*.38-nx,y+dy*.38-ny}
        polygon(v,col);line(x,y,x+dx*.87,y+dy*.87,1,bright,.72)
    end
    local function shield(cx,cy,r,col)
        local v={cx-r,cy+r*.75,cx,cy+r,cx+r,cy+r*.75,cx+r*.82,cy-r*.34,cx,cy-r,cx-r*.82,cy-r*.34}
        polygon(v,mid);outline(v,col,1.8)
        polygon({cx,cy+r,cx+r,cy+r*.75,cx+r*.82,cy-r*.34,cx,cy-r},shadow)
        outline(v,col,1.8)
        return v
    end
    local function sprig(cx,cy)
        line(cx,cy,cx-3,cy+40,2.1,bright)
        leaf(cx-2,cy+21,-27,21,mid);leaf(cx-2,cy+13,28,21,tone)
        leaf(cx-3,cy+32,21,14,bright)
    end
    -- Shared engraver's frame. The pattern denotes a choice, not a chart.
    for i=1,3 do ellipse(140,44,57+i*16,22+i*9,tone,1,.045) end
    for i=0,23 do
        local a=i*math.pi/12
        local sx,sy=140+91*math.cos(a),44+30*math.sin(a)
        line(sx,sy,sx+3*math.cos(a),sy+2*math.sin(a),1,tone,.28)
    end
    ellipse(140,20,76,10,low,nil,.85)
    line(16,12,264,12,1,tone,.3);line(16,76,264,76,1,tone,.23)
    for _,x in ipairs{21,259} do
        line(x-4,10,x+4,10,1,bright,.60);line(x,7,x,13,1,bright,.60)
        line(x-4,78,x+4,78,1,bright,.60);line(x,75,x,81,1,bright,.60)
    end
    if choice=="restore" then
        -- A diagrammatic soil section with germination as the editorial motif.
        -- Its bands are not a measured soil profile and don't show healed land.
        local soil={72,35,103,43,145,35,208,42,208,15,145,8,72,15}
        polygon(soil,{.26,.19,.12});outline(soil,mid,1)
        for i=1,39 do
            local x=76+(i*53)%128
            local y=16+(i*19)%12
            ellipse(x,y,1+(i%3)*.65,.6+(i%2)*.6,mix(shadow,gold,.45),nil,.72)
        end
        polygon({72,29,103,37,145,29,208,36,208,30,145,22,72,22},{.34,.27,.15})
        line(72,35,103,43,2,tone);line(103,43,145,35,2,tone);line(145,35,208,42,2,tone)
        sprig(142,34)
        for i=1,3 do
            line(140,34,132-i*8,18+i*2,1.2,gold,.75)
            line(140,34,147+i*9,19+i,1.2,gold,.75)
        end
    elseif choice=="inspire" then
        -- Knowledge as two engraved leaves and radiating light. Not an image
        -- of an actual book, building or completed technological discovery.
        local l={80,22,80,61,107,65,139,56,139,17};local r={140,17,140,56,172,65,200,61,200,22}
        polygon({77,20,77,59,107,63,140,55,172,63,203,59,203,20,140,14},shadow)
        polygon(l,mid);outline(l,tone,1.5);polygon(r,tone);outline(r,bright,1.5)
        line(80,19,139,14,1.5,gold,.75);line(140,14,200,19,1.5,gold,.75)
        for i=0,3 do
            line(87,53-i*7,107,56-i*7,1.5,shadow);line(107,56-i*7,130,50-i*7,1.5,shadow)
            line(148,50-i*7,172,56-i*7,1.5,shadow);line(172,56-i*7,191,53-i*7,1.5,shadow)
        end
        line(140,17,140,56,2,bright);node(140,70,6,gold)
        for i=-2,2 do line(140+i*6,79,140+i*9,86,1.2,bright,.85) end
    elseif choice=="conserve" then
        -- Interlocking leaves: nature and cooperation, not a predicted forest.
        ellipse(140,44,40,31,mid,2);ellipse(117,45,33,24,tone,1,.75);ellipse(163,45,33,24,bright,1,.75)
        leaf(140,21,-45,42,mid);leaf(140,21,45,42,tone)
        node(140,21,6,gold)
    elseif choice=="shelter" then
        shield(112,44,26,tone);shield(165,44,26,bright)
        node(112,44,7,bright);node(165,44,7,tone)
        line(132,44,146,44,2,gold)
    elseif choice=="adapt" or choice=="immunity" then
        shield(140,45,35,tone);shield(140,45,25,mid)
        if choice=="immunity" then
            node(140,44,10,bright);for i=0,5 do local a=i*math.pi/3;node(140+22*math.cos(a),44+22*math.sin(a),3,bright)end
        else
            -- A resilient chain of units, not an actual surviving body/type.
            for i=-1,1 do node(140+i*16,43,7,i==0 and bright or tone)end
            line(124,29,156,29,2,gold,.85)
        end
    elseif choice=="relief" then
        -- Food provision symbol, without naming any diet or crop.
        polygon({92,47,188,47,169,18,111,18},mid);line(92,47,188,47,2,bright)
        for i=1,5 do ellipse(104+i*12,56+(i%2)*7,8,8,gold,nil,.9)end
        line(111,18,169,18,2,bright)
    elseif choice=="heal" then
        for i=-1,1 do ellipse(140+i*23,44,24,22,mid,2)end
        line(104,44,126,44,2,bright);line(126,44,135,62,2,bright);line(135,62,146,26,2,bright)
        line(146,26,156,44,2,bright);line(156,44,175,44,2,bright)
    elseif choice=="mediate" then
        ellipse(116,44,28,27,tone,2);ellipse(164,44,28,27,bright,2);node(140,44,7,gold)
        line(115,44,165,44,2,gold,.75)
    elseif choice=="diversify" then
        line(140,15,140,43,2,bright)
        for i=-1,1 do line(140,43,140+i*37,65,2,tone);node(140+i*37,65,7,bright)end
        node(140,15,6,gold)
    else
        -- Autonomous course: generic orbital medallion, not a map of this planet.
        ellipse(140,44,35,35,tone,1,.30)
        ellipse(140,44,31,31,mid);ellipse(140,44,30,30,shadow,nil,.40)
        ellipse(140,44,31,31,tone,1.6)
        for i=0,15 do
            local a=(i/16)*math.pi*.76+.65
            local sx,sy=140+30*math.cos(a),44+30*math.sin(a)
            ellipse(sx,sy,1,1,bright,nil,.7)
        end
        for i=-1,1 do ellipse(140,44+i*9,26,10,mid,1.2)end
        ellipse(140,44,11,30,tone,1.2);ellipse(140,44,62,19,bright,1.1,.86)
        node(195,52,5,bright)
        for _,v in ipairs{{82,68},{205,21},{91,25},{191,75},{61,46},{219,50}} do ellipse(v[1],v[2],1.2,1.2,bright)end
    end
    local out={}
    for i=1,#pixels,3 do out[#out+1]=string.char(byte(pixels[i]),byte(pixels[i+1]),byte(pixels[i+2]),255) end
    return table.concat(out)
end
return M
