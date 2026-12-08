-- Project a deterministic relief into a cached 2D landscape. There is
-- no scene mesh, per-frame terrain update, texture request or new node.
local M={}
local abs,min,max,floor,sin=math.abs,math.min,math.max,math.floor,math.sin
local function unit(x) return max(0,min(1,x)) end
local function ease(x)
    x=unit(x)
    return x*x*(3-2*x)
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
        phase=f:float(0,6.283),relief=relief,open=open}
end

local function surface(s,x,z)
    local valley=-s.side*(z*.16-z*z*.11)+sin(z*6.2+s.phase)*z*.07
    local u=x-valley
    local away=ease((abs(u)-.073)/(s.open and .38 or .34))
    local sum,peak=0,0
    for i,m in ipairs(s.masses) do
        local dz=(z-m[2])/m[4]
        local dx=(u-m[1]+m[6]*dz*m[3])/m[3]
        local cone=ease(1-(dx*dx+dz*dz)*.81)*m[5]
        sum=sum+cone
        peak=max(peak,cone)
    end
    local cut=sin(u*21+z*13+s.phase+sin(z*17-u*12)*.54)
    local ledge=sin(u*11-z*21+s.phase*.62)*.041+cut*.021+sin(z*39+u*28)*.009
    local height=.031+away*(.13+peak+(sum-peak)*.20+ledge*s.relief)
    return height,cut
end

-- Nearest visible span wins. Only projected columns that rise above the
-- previous sample need a normal. One fractional outer edge is retained.
function M.column(spec,x,height)
    local last,rows,edge=0,{},0
    local u=(x-.5)*spec.aspect
    for k=76,0,-1 do
        local z=k/76
        local scale=.36+z*.87
        local wx=(u+(0.5-spec.gorge)*spec.aspect*(1-z))/scale
        local h,cut=surface(spec,wx,z)
        local y=(.52+(h-.257)*scale)*height
        if y>edge then
            local finish=min(height-1,floor(y))
            local dx=(surface(spec,wx+.019,z)-surface(spec,wx-.019,z))*19
            local dz=(surface(spec,wx,z+.015)-surface(spec,wx,z-.015))*16
            local shade=unit(.53-spec.side*dx*.43+dz*.23)
            local escarpment=unit(abs(dx)*.93+abs(dz)*.59)
            local sample={z,shade,escarpment,cut,h,wx}
            for j=last,finish do rows[j]=sample end
            last=finish+1
            edge=y
            if last>=height then break end
        end
    end
    return rows,edge
end
return M
