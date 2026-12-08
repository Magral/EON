-- Project a deterministic relief into a cached 2D landscape. There is
-- no scene mesh, per-frame terrain update, texture request or new node.
local M={}
local abs,min,max,floor,sin=math.abs,math.min,math.max,math.floor,math.sin
local function unit(x) return max(0,min(1,x)) end
local function ease(x)
    x=unit(x)
    return x*x*(3-2*x)
end

local function cell(x,z,salt)
    local n=(x*713+z*10763+salt*13)%32749
    return ((n*n*17+n*213)%32749)/32749
end
local function field(x,z,salt)
    local i,j=floor(x),floor(z)
    local a,b=ease(x-i),ease(z-j)
    local h,k=cell(i,j,salt),cell(i,j+1,salt)
    return h+(cell(i+1,j,salt)-h)*a+
        (k+(cell(i+1,j+1,salt)-k)*a-h-(cell(i+1,j,salt)-h)*a)*b
end

function M.new(random,gorge,side,aspect,elevation,open)
    local f=random:fork("habitat.projection.massifs.v1")
    local relief=.81+elevation*.58
    local masses={}
    for i=1,7 do
        local bank=(i%2==1) and -side or side
        local z=f:float(.035,.21)+(i>3 and .31 or 0)
        local x=bank*f:float(.52,1.31)
        local rise=i==1 and f:float(.43,.58) or i<=3 and f:float(.27,.40) or f:float(.17,.28)
        masses[i]={x,z,f:float(.33,.63),f:float(.22,.37),
            rise*relief,f:float(-.43,.54)}
    end
    return {masses=masses,gorge=gorge,side=side,aspect=aspect,
        phase=f:float(0,6.283),salt=f:integer(1,32748),relief=relief,open=open}
end

local function surface(s,x,z)
    local valley=-s.side*(z*.16-z*z*.11)+sin(z*6.2+s.phase)*z*.07
    local u=x-valley
    local away=ease((abs(u)-.073)/(s.open and .38 or .34))
    local sum,peak=0,0
    for i,m in ipairs(s.masses) do
        local dz=(z-m[2])/m[4]
        local dx=(u-m[1]+m[6]*dz*m[3])/m[3]
        -- An oblique ridge with two unequal sides. A smooth foot
        -- joins the valley, but the main face is not a round dome.
        local shoulder=dx+.14*(dz*dz-.35)
        local span=abs(shoulder)*(shoulder*m[6]>0 and 1.21 or .91)
        local flank=span*.81+dz*dz*.43
        local foot=ease(1-(dx*dx+dz*dz)*.80)
        local ridge=unit(1-flank)
        local cone=(foot*.38+ridge*.62)*m[5]
        sum=sum+cone
        peak=max(peak,cone)
    end
    -- Imperfect joints cut into the same field that supplies normals.
    -- They drift downhill and break into lobes; no sinusoid ribbons
    -- are drawn across every vertical face.
    local warp=field(u*4.8,z*5.7,s.salt)
    local drift=u*.93+z*.44+warp*.18
    local wear=field(drift*12,z*11.4,s.salt+31)
    local joint=(1-abs(wear-.27)*3.3)*field(drift*5.9,z*6.4,s.salt+19)
    local cut=max(0,joint)^2
    local ledge=(warp-.46)*.108+(wear-.49)*.043-cut*.041
    -- Behind the pass the river's local cut expires into a broad
    -- weathered plateau; it should not open a window to empty sky.
    local distant=ease((.11-z)*5.2)
    local plateau=.39+sin(u*2.83+s.phase)*.076
        +sin(u*6.92-z*8.4+s.phase*.61)*.033+sin(u*13+z*20)*.012
    local h=.031+away*(.13+peak+(sum-peak)*.20+ledge*s.relief)
    return h+(plateau*s.relief-h)*distant,cut
end

local function section(s,u,z)
    local scale=.36+z*.87
    local x=(u+(0.5-s.gorge)*s.aspect*(1-z))/scale
    local h,cut=surface(s,x,z)
    return x,h,cut,(.52+(h-.257)*scale)
end

local function normal(s,x,z)
    local dx=(surface(s,x+.019,z)-surface(s,x-.019,z))*19
    local dz=(surface(s,x,z+.015)-surface(s,x,z-.015))*16
    return unit(.53-s.side*dx*.43+dz*.23),unit(abs(dx)*.93+abs(dz)*.59)
end

-- Nearest visible span wins. Interpolate the depth and normal across
-- each exposed segment, not across a jump between occluding surfaces.
-- Store a small record per span and reuse it while painting its pixels.
function M.column(spec,x,height)
    local last,rows,edge=0,{},0
    local u=(x-.5)*spec.aspect
    local prev_x,prev_h,prev_cut,prev_y
    for k=80,-18,-1 do
        local z=k/80
        local wx,h,cut,y=section(spec,u,z)
        y=y*height
        if y>edge then
            local finish=min(height-1,floor(y))
            local shade,face=normal(spec,wx,z)
            local z0=unit(z)
            local q={z0,shade,face,cut,h,wx}
            if prev_y and y-prev_y>.48 and finish>=last then
                local shade0,face0=normal(spec,prev_x,z+1/80)
                q[7]=prev_y
                q[8]=1/(y-prev_y)
                q[9]=z0-unit(z+1/80)
                q[10]=shade-shade0
                q[11]=face-face0
                q[12]=cut-prev_cut
                q[13]=h-prev_h
                q[14]=wx-prev_x
            end
            for j=last,finish do rows[j]=q end
            last=finish+1
            edge=y
            if last>=height then break end
        end
        prev_x,prev_h,prev_cut,prev_y=wx,h,cut,y
    end
    return rows,edge
end

function M.sample(q,y)
    local d=q[7] and 1-unit((y-q[7])*q[8]) or 0
    if d>0 then
        return q[1]-q[9]*d,q[2]-q[10]*d,q[3]-q[11]*d,
            q[4]-q[12]*d,q[5]-q[13]*d,q[6]-q[14]*d
    end
    return q[1],q[2],q[3],q[4],q[5],q[6]
end
return M
