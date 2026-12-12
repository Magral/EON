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

function M.new(random,gorge,side,aspect,elevation,open,alpine)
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
    local alpine_spines,alpine_spurs
    if alpine then
        -- Each side is an eroded ridge with linked summits, not a row
        -- of cones. The main spur reaches toward the viewer; the other
        -- recedes into the pass. A separate seed fork keeps other biomes
        -- and the established atmospheric seed unchanged.
        local shape=random:fork("habitat.projection.alpine.spines.v2")
        alpine_spines={}
        local sides=random:fork("habitat.projection.alpine.ridge-forms.v1")
        local split=sides:integer(1,2)
        for i=1,2 do
            alpine_spines[i]={
                i==1 and -side or side,
                shape:float(.36,.52),shape:float(.21,.35),
                shape:float(.58,.88),shape:float(.47,.67),
                relief*shape:float(i==1 and .365 or .31,i==1 and .435 or .43),
                shape:float(-.37,.37),shape:float(.81,1.42),
                i==split and 1 or 0,sides:float(-.32,.29),sides:float(.24,.42),
            }
        end
        local foot=random:fork("habitat.projection.alpine.foothills.v1")
        alpine_spurs={}
        for i=1,4 do
            local near=i<=2
            alpine_spurs[i]={
                i%2==1 and -side or side,
                foot:float(.40,.63)+(i%2==0 and .12 or 0),
                foot:float(near and .67 or .39,near and .87 or .61),
                foot:float(.29,.43),foot:float(.23,.35),
                foot:float(near and .105 or .084,near and .164 or .135)*relief,
                foot:float(-.22,.19),
            }
        end
    end
    return {masses=masses,gorge=gorge,side=side,aspect=aspect,
        phase=f:float(0,6.283),salt=f:integer(1,32748),relief=relief,open=open,
        alpine=alpine,spines=alpine_spines,spurs=alpine_spurs}
end

local function surface(s,x,z)
    local valley=-s.side*(z*.16-z*z*.11)+sin(z*6.2+s.phase)*z*.07
    local u=x-valley
    local away=ease((abs(u)-.073)/(s.open and .38 or .34))
    -- Faults and wearing depend on the same relief coordinates as the
    -- massif. They cut the profile instead of being painted on top.
    local warp=field(u*4.8,z*5.7,s.salt)
    local drift=u*.93+z*.44+warp*.18
    local wear=field(drift*12,z*11.4,s.salt+31)
    local joint=(1-abs(wear-.27)*3.3)*field(drift*5.9,z*6.4,s.salt+19)
    local cut=max(0,joint)^2
    local sum,peak=0,0
    if s.spines then
        -- Along each ridge, a broad neck connects headwalls with the
        -- shoulders. The ridge moves away from the head of the valley
        -- as it comes forward, preserving the channel between banks.
        for _,r in ipairs(s.spines) do
            local dz=(z-r[3])/r[5]
            local neck=ease(1-abs(dz)*.82)
            if neck>0 then
                local traverse=r[1]*u
                local center=r[2]+.22*max(0,dz)+r[7]*dz*.27
                    +(warp-.49)*.16+sin(dz*3.1+r[8])*dz*.073
                local cross=(traverse-center)/r[4]
                -- Towards the valley the crest falls through a short
                -- headwall; the outward slope is wider and lands in scree.
                local face=abs(cross)*(cross<0 and 1.81 or .92)
                local core=unit(1.0-face)
                local shoulder=ease(core)
                -- The lower flank breaks into several offset benches.
                -- A shared inclined seam cuts both crest-facing and
                -- outward faces; it cannot wrap around a whole summit.
                local fault_angle=r[7]*.73+(r[9]==1 and .18 or -.24)
                local strike=dz+cross*fault_angle+(warp-.5)*.24
                local slip=ease((strike-.12)*8.5)*.11-ease((strike+.43)*11.5)*.079
                local bed_factor=core+strike*.13+slip+(wear-.48)*.061
                local terrace=ease((bed_factor-.24)*7.4)*ease((1.04-abs(strike))*2.7)
                local split=ease((bed_factor-.49)*10.7)
                    *ease((1-abs(strike+.36)*1.61)*3.11)
                local blade=ease((core-.43)*3.7)
                    *ease((1-abs(strike-.49)*3.3)*2.8)
                local backbone=unit(.64+.25*sin(dz*4.8+r[8])+.19*sin(dz*9.1-r[8]))
                local crest=ease((core-.63)*2.65)*backbone
                -- Two linked ranges frame the pass differently. One has
                -- a crown cleaved into a head and a lower shoulder; the
                -- other is a long tilted slab with a truncated end.
                local fault=dz+r[10]+cross*.35+(warp-.52)*.28
                local notch=ease(1-abs(fault-r[11])*4.35)*ease((core-.48)*3.95)
                local plate=ease((core-.51+fault*.13)*9.1)
                    *ease((1.08-fault)*1.71)
                local head=ease(1-abs(fault+.57)*2.09)
                local twin=ease(1-abs(fault-.54)*2.68)
                local harp=ease((core-.59)*3.92)*(head*.35+twin*.29-notch*.51)
                local brow=r[9]*harp+(1-r[9])*(plate*.24-crest*.23
                    -notch*.29+ease((core-.23)*7.5)*head*.103)
                -- Cirques open into the pass through the same flank.
                -- Broad, separate bowls cut the inner face and leave short
                -- spurs standing between them. The asymmetric lip creates
                -- a real change in the slope, not a band painted on rock.
                local bowl_axis=dz+sin(traverse*3.7+r[8])*.12
                local bowl_a=ease(1-abs(bowl_axis+.39)*2.65)
                local bowl_b=ease(1-abs(bowl_axis-.30)*3.1)
                local basin=max(bowl_a,bowl_b*.83)
                local hollow=ease((core-.14)*3.1)*ease((.88-core)*4.3)
                local apron=ease((core-.12)*2.4)*ease(1-abs(dz)*.67)
                local inward=cross<0 and 1 or .16
                local cirque=inward*basin*hollow
                local rim=ease(1-abs(core-.69-bowl_axis*.052)*5.2)*basin*inward
                local scallop=field(traverse*11.7+dz*.58,z*10.4,s.salt+137)
                local joint=ease(1-abs(scallop-.34)*4.9)*hollow
                local skirt=ease((1.21-face)*.91)*ease(1-abs(dz)*.65)
                local h=r[6]*(neck*(shoulder*.47+terrace*.10+split*.07+blade*.076+crest*.39
                    -cirque*.27+rim*.09-joint*.09-cut*hollow*.13+brow)+skirt*.18+apron*.075)
                sum=sum+h
                peak=max(peak,h)
            end
        end
        -- Lower buttresses carry the range into the foreground. Each
        -- reaches the pass through an asymmetric foot: a short inner
        -- wall and an outward shelf. The valley floor stays open.
        for _,r in ipairs(s.spurs) do
            local along=(z-r[3])/r[5]
            local neck=ease(1-abs(along)*.78)
            if neck>0 then
                local traverse=r[1]*u
                local center=r[2]+r[7]*along+(warp-.5)*.11
                local across=(traverse-center)/r[4]
                local cross=abs(across)*(across<0 and 1.71 or .88)
                local core=unit(1-cross)
                -- Planar foreground faces interrupt a rounded slope.
                -- Step down through exposed beds rather than stacking
                -- round foothills that merge into a single grey mass.
                local step=core+(warp-.5)*.11+along*.063
                local ledge1=ease((step-.21)*9.1)
                local ledge2=ease((step-.48-cut*.09)*11.3)
                local nose=ease((step-.63)*6.6)
                local erosion=ease((wear-.29)*2.1)*ledge1
                local h=r[6]*neck*(core*.16+ledge1*.27+ledge2*.32+nose*.25-erosion*.15)
                -- Overlap the shoulder without stacking two summits.
                local form=h*(1-ease(peak/(r[6]*1.65))*.81)
                sum=sum+form
                peak=max(peak,form+peak*.91)
            end
        end
    else
        for _,m in ipairs(s.masses) do
            local dz=(z-m[2])/m[4]
            if abs(dz)<1.53 then
                local dx=(u-m[1]+m[6]*dz*m[3])/m[3]
                -- Expose short, inclined scarps and a gentler talus foot.
                -- Individual fault cells shape the break in the skyline.
                local shoulder=dx+.14*(dz*dz-.35)+(warp-.49)*.31
                local span=abs(shoulder)*(shoulder*m[6]>0 and 1.33 or .86)
                local rib=abs(wear-.50)*.23
                local flank=span*.99+abs(dz)*.32+dz*dz*.17+rib*ease(span*2.7)
                local foot=ease(1-(dx*dx+dz*dz)*.80)
                local ridge=unit(1-flank)
                local scarp=ease((ridge-.53-cut*.065+wear*.060)*12)
                    *ease((1.06-ridge)*3.7)
                local cone=(foot*.14+ridge*.86+scarp*.074-cut*ridge*.30)*m[5]
                sum=sum+cone
                peak=max(peak,cone)
            end
        end
    end
    local ledge=(warp-.46)*.124+(wear-.49)*.052-cut*.055
    -- Behind the pass the river's local cut expires into a broad
    -- weathered plateau; it should not open a window to empty sky.
    local distant=ease((.11-z)*5.2)
    local spine=1-abs(sin(u*2.83+s.phase+z*.91))
    local plateau=.30+spine*.166+(warp-.46)*.108-cut*.057
        +sin(u*6.92-z*8.4+s.phase*.61)*.034
        +(wear-.49)*.038
    if s.alpine then
        local crest=1-abs(sin(u*3.1+z*2.3+s.phase*.33+(warp-.50)*.43))
        plateau=plateau*.64+crest*crest*.091
        -- Gullies cut into the snowfield and split into two runnels
        -- on the far side, sharing the same fault and snow coordinates.
        local chute=field(u*7.7+warp*.45,z*4.3,s.salt+91)
        local gully=ease(1-abs(chute-.35)*5.2)
        peak=peak-gully*.048*ease(peak/.40)*ease((.55-z)*2.25)
    end
    local h=.031+away*(.13+peak+(sum-peak)*.20+ledge*s.relief)
    return h+(plateau*s.relief-h)*distant,cut
end

-- Sample one fixed screen-space relief grid per raster, independent of
-- the target size. Columns, normals and shadows read the same grid.
-- All extra storage is transient: the scene cache still holds pixels only.
local GRID=272
local function projection(s,k)
    local z=k/80
    return .36+z*.87,(.5-s.gorge)*(1-z)
end

-- One immutable projected height field can serve consecutive seasons
-- and card refinements. The key is based on the complete generated
-- geometry, not a calendar year or the current vegetation palette.
local cached_key,cached_grid
function M.prepare(s,checkpoint)
    local parts={s.gorge,s.side,s.aspect,s.phase,s.salt,s.relief,tostring(s.open),tostring(s.alpine)}
    for _,m in ipairs(s.spines or s.masses) do
        for _,value in ipairs(m) do parts[#parts+1]=value end
    end
    for _,m in ipairs(s.spurs or {}) do
        for _,value in ipairs(m) do parts[#parts+1]=value end
    end
    local key=table.concat(parts,":")
    if cached_key==key then return cached_grid end
    local grid={}
    for k=-19,81 do
        local scale,shift=projection(s,k)
        local row={scale=scale,shift=shift}
        for i=-4,GRID+4 do
            local x=(i/GRID-.5+shift)*s.aspect/scale
            local h,cut=surface(s,x,k/80)
            row[i*2],row[i*2+1]=h,cut
            if i%48==0 then checkpoint() end
        end
        grid[k]=row
        checkpoint()
    end
    cached_key,cached_grid=key,grid
    return grid
end

local function lookup(row,x)
    local i=floor(x)
    if i < -4 then return row[-8],row[-7] end
    if i >= GRID+4 then return row[(GRID+4)*2],row[(GRID+4)*2+1] end
    local d=x-i
    i=i*2
    local h,cut=row[i],row[i+1]
    return h+(row[i+2]-h)*d,cut+(row[i+3]-cut)*d
end

local function normal(s,grid,k,lx,wx)
    local row=grid[k]
    local spread=.019*GRID*row.scale/s.aspect
    local right,left=lookup(row,lx+spread),lookup(row,lx-spread)
    local up,dn=grid[k+1],grid[k-1]
    local high=lookup(up,(wx*up.scale/s.aspect-up.shift+.5)*GRID)
    local low=lookup(dn,(wx*dn.scale/s.aspect-dn.shift+.5)*GRID)
    local dx,dz=(right-left)*19,(high-low)*19.2
    if s.alpine then
        -- The wider slope is for light only. Retain the local normal in
        -- face (snow, scree and sharp crevices), and keep the silhouette.
        local right2,left2=lookup(row,lx+spread*2.35),lookup(row,lx-spread*2.35)
        local upper_k,lower_k=min(81,k+2),max(-19,k-2)
        local upper,lower=grid[upper_k],grid[lower_k]
        local h2=lookup(upper,(wx*upper.scale/s.aspect-upper.shift+.5)*GRID)
        local l2=lookup(lower,(wx*lower.scale/s.aspect-lower.shift+.5)*GRID)
        local side_light=dx*.47+(right2-left2)*(19/2.35)*.53
        local depth_light=dz*.53+(h2-l2)*(38.4/(upper_k-lower_k))*.47
        return unit(.53-s.side*side_light*.43+depth_light*.23),unit(abs(dx)*.93+abs(dz)*.59)
    end
    return unit(.53-s.side*dx*.43+dz*.23),unit(abs(dx)*.93+abs(dz)*.59)
end

-- Nearest visible span wins. Interpolate the depth and normal across
-- each exposed segment, not across a jump between occluding surfaces.
-- Store a small record per span and reuse it while painting its pixels.
function M.column(spec,grid,x,height)
    local last,rows,edge=0,{},0
    local lx=x*GRID
    local prev_x,prev_h,prev_cut,prev_y
    for k=80,-18,-1 do
        local z=k/80
        local row=grid[k]
        local h,cut=lookup(row,lx)
        local wx=(x-.5+row.shift)*spec.aspect/row.scale
        local y=(.52+(h-.257)*row.scale)*height
        if y>edge then
            local finish=min(height-1,floor(y))
            local shade,face=normal(spec,grid,k,lx,wx)
            local z0=unit(z)
            local q={z0,shade,face,cut,h,wx}
            if spec.alpine then q[15]=z end
            if prev_y and y-prev_y>.48 and finish>=last then
                local shade0,face0=normal(spec,grid,k+1,lx,prev_x)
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
            q[4]-q[12]*d,q[5]-q[13]*d,q[6]-q[14]*d,q[15] and q[15]+d/80
    end
    return q[1],q[2],q[3],q[4],q[5],q[6],q[15]
end
return M
