-- Eroded layered outcrops. No image, and no new scene node or texture.
local M={}
local floor,min,max,abs,sin=math.floor,math.min,math.max,math.abs,math.sin
local function unit(x) return max(0,min(1,x)) end
local function grain(x,y,salt)
    local n=((x*713+y*10763+salt*13)%32749)
    return ((n*n*17+n*213)%32749)/32749
end
local function lerp(a,b,t) return a+(b-a)*t end

function M.shape(rng,x,y,w,h,depth)
    -- Separate ridges yield non-interchangeable silhouettes, even at the
    -- same scale. The broad skyline is generated once per object.
    local head=rng:float(1.7,7.3)
    local top={.05}
    for i=2,8 do
        top[i]=unit(.30+.67*math.exp(-abs(i-head)*.27)+rng:float(-.18,.15))
    end
    top[9]=.05
    if head>4.5 then top[8]=min(.88,top[8]+.16) else top[2]=min(.93,top[2]+.18) end
    return {
        x=x,y=y,w=w,h=h,depth=depth,top=top,
        bed=rng:float(7.5,14), lean=rng:float(-.31,.31),
        split=rng:float(.16,.78),yaw=rng:float(-.24,.24),
        salt=rng:integer(1,32748), phase=rng:float(0,6.283),
        rust=rng:float(.17,.95), warp=rng:float(.045,.15),
    }
end

local function material(source,x,y,q)
    if not source then return end
    -- Use the opaque rock interior as surface material. Do not copy the
    -- asset border or its original rock silhouette onto the illustration.
    local u=(x*2.7+y*.69+q.salt*.071)%1
    local v=(y*1.7-x*.41+q.salt*.113)%1
    local ix=floor((.15+u*.285)*source.width)
    local iy=floor((.06+v*.205)*source.height)
    local at=(iy*source.width+ix)*4+1
    local r,g,b,a=source.buffer:byte(at,at+3)
    if a and a>210 then return r/a,g/a,b/a end
end

-- Sample only the opaque interior of the existing basalt art. Anchor
-- the two terrain-space projections to world positions; the skyline and
-- rock colors are still built from the seed, slopes and climate.
local function folded(x) return 1-abs(x%2-1) end
local function stonegrain(source,u,v,x0,y0,w,h)
    local x=x0+floor(folded(u)*(w-1))
    local y=y0+floor(folded(v)*(h-1))
    local q=(y*source.width+x)*4+1
    local r,g,b,a=source.buffer:byte(q,q+3)
    if a and a>210 then
        return (r*.29+g*.58+b*.13)/a
    end
    return .248
end

function M.relief_material(source,x,z,h,face,joint,salt)
    if not source or source.width<134 or source.height<59 then return 0 end
    local phase=(salt%151)/151
    local warp=joint*.47
    local tilt=z*.73+h*.41
    local flat=stonegrain(source,x*1.94+tilt+phase,z*4.3+x*.33+warp,12,15,37,44)
    local steep=stonegrain(source,(x-z*.49)*1.57+phase*1.3+warp,h*3.86+z*.71,40,15,45,38)
    local cut=stonegrain(source,x*4.33+z*.47+phase*1.68,h*6.4+warp,91,12,42,26)
    local mix=unit(face*1.55)
    local a=lerp(flat-.277,steep-.245,mix)
    return max(-.23,min(.24,a*.82+(cut-.227)*(.18+mix*.22)))
end

-- Alluvial geometry is shared by the wash and the adjacent banks:
-- eroded pads give way to a darker core, then split into shallow branches.
function M.wash(x,y,center,span,top,side,sediment,moisture,phase)
    if y>=top then return 0,0 end
    local depth=unit((top-y)/top)
    local u=(x-center)/max(.002,span)
    local branch=sin(y*14+phase)*.31+side*.36
    local bed=unit(1.13-abs(u+sediment*.29))
    local split=unit(1-abs(u-branch)*2.65)*unit((depth-.18)*2.1)
    local feather=unit((top-y)*13)
    local water=unit(max(bed*.86,split*.67)*(.62+moisture*.28)+sediment*.18)
    return unit((bed*.81+split*.23)*feather),water*feather
end

function M.paint(q,pixel,w,h,side,geology,checkpoint,source,course)
    if q.w<1 or q.h<1 then return end
    local left=q.x-q.w*.5
    -- Each larger face has its own fragmented apron. Its weathered
    -- fragments have the same material; neither gravel nor shadows go
    -- across a channel. Harsh distant grain is suppressed by depth.
    if course and q.depth<.52 then
        local rx,ry=q.w*(.57+q.rust*.21),q.h*(.15+q.warp*.65)
        local cx=q.x-side*q.w*.096
        local cy=q.y-ry*.37
        for y=max(0,floor(cy-ry)),min(h-1,floor(cy+ry)) do
            local by=(y+.5-cy)/ry
            local river,breadth=course((y+.5)/h)
            for x=max(0,floor(cx-rx)),min(w-1,floor(cx+rx)) do
                local bx=(x+.5-cx)/rx
                local stone=grain(floor(bx*19),floor(by*13),q.salt)
                local fall=unit(1-bx*bx-by*by+sin(bx*13+q.phase)*.11)
                local outside=unit((abs((x+.5)/w-river)-breadth*.91)*72)
                if fall>0 and outside>0 then
                    local small=grain(x,y,q.salt)-.5
                    local flake=unit((stone-.45)*2.3)*unit(fall*1.52)
                    local shine=unit(.46+flake*.27-side*bx*.13+small*.21)
                    local skin=.27+shine*.31
                    local a=fall*(.28+flake*.48)*outside*(1-q.depth)
                    if q.frost then
                        -- Chalky snow trapped between fragments continues
                        -- the apron outside the rock's silhouette.
                        local chalk=unit((q.frost*.89+stone*.51+fall*.14-.62)*2.65)
                            *(1-flake*.54)
                        local slate=.17+shine*.31
                        local snow=.45+shine*.26
                        pixel(x,y,lerp(slate*.91,snow,chalk),
                            lerp(slate*.99,snow+.072,chalk),
                            lerp(slate*1.14,snow+.172,chalk),a*(.78+flake*.16))
                    else
                        pixel(x,y,skin+geology.oxide*.105,skin*.80,skin*.69+geology.cool*.06,a)
                    end
                end
            end
            checkpoint()
        end
    end
    local shade_w,shade_h=q.w*.59,q.h*.135
    local bx=q.x+side*q.w*.12
    -- Contact shadow shares the scene light, and reaches beyond the
    -- silhouette so the rock looks embedded rather than pasted on top.
    for y=max(0,floor(q.y-shade_h)),min(h-1,floor(q.y+shade_h*.55)) do
        local v=(y-q.y)/shade_h
        for x=max(0,floor(bx-shade_w)),min(w-1,floor(bx+shade_w)) do
            local u=(x-bx)/shade_w
            local shadow=unit(1-u*u-v*v)
            if shadow>0 then
                local density=shadow*shadow*(.46-q.depth*.28)
                if q.frost then pixel(x,y,.067,.095,.15,density)
                else pixel(x,y,.10,.079,.077,density) end
            end
        end
        checkpoint()
    end
    for y=max(0,floor(q.y-q.h*.04)),min(h-1,floor(q.y+q.h*1.08)) do
        local v=(y+.5-q.y)/q.h
        for x=max(0,floor(left)),min(w-1,floor(left+q.w)) do
            local u=(x+.5-left)/q.w
            local p=unit(u)*7.99995
            local i=floor(p)
            local warp=sin(u*16.8+q.phase)*q.warp
                +sin(u*59.7-q.phase)*q.warp*.19
            local upper=lerp(q.top[i+1],q.top[i+2],p-i)+warp*.45
            local base=abs(u-.5)^2*.17+warp*.06
            local d=min(upper-v,v-base)
            if d>-.009 and u>0 and u<1 then
                local fleck=grain(x,y,q.salt)-.5
                local bedding=(v+u*q.lean+warp*.21)*q.bed+sin(u*8.9+q.phase)*.14
                local seam=bedding-floor(bedding)
                local crack=unit(1-abs(seam-.16)*9.4)
                local edge=unit(1-abs(seam-.30)*5.8)
                local joint=abs(u-q.split+sin(v*11+q.phase)*.061+seam*q.yaw*.19)
                local fissure=unit(1-joint*(24+q.bed*.6))*(.36+crack*.62)
                local upper_face=unit(1-(upper-v)*11.7)
                local plane=u<q.split and 1 or -1
                local light=unit(.48-side*plane*.14+upper_face*.31+edge*.15-crack*.23-fissure*.43
                    +sin(u*41+v*39+q.phase)*.072+fleck*.12)
                local rock=.25+light*.43
                local iron=geology.oxide*q.rust*(.58+.42*seam)
                local lichen=geology.patina*unit((sin(u*14+v*12+q.phase)+fleck*.85-.42)*1.3)
                    *unit((v+.18)*1.4)
                local r=rock+iron*.157-lichen*.096
                local g=rock*(.88-iron*.10)+lichen*.075
                local b=rock*(.80-iron*.17)+geology.cool*.104+lichen*.024
                local mr,mg,mb=material(source,u,v,q)
                if mr then
                    local mix=.62-fissure*.24
                    local beam=.83+light*.58+upper_face*.09
                    r,g,b=lerp(r,mr*beam+iron*.072,mix),lerp(g,mg*beam,mix),
                        lerp(b,mb*beam+geology.cool*.04,mix)
                end
                if q.woodland then
                    -- Weathered, subdued stone merges into the humid bank.
                    -- Lichen follows upper planes and recessed seam edges,
                    -- rather than painting arbitrary green stripes.
                    local moss=q.woodland*unit((sin(u*19-v*11+q.phase)
                        +sin(u*43+v*29-q.phase)*.38+fleck*.55-.20)*.87)
                        *unit(upper_face*.87+crack*.38)
                    local neutral=(r*.29+g*.58+b*.13)
                    r=lerp(r,neutral*.89,.54);g=lerp(g,neutral*.99,.31)
                    b=lerp(b,neutral*.96,.48)
                    r,g,b=lerp(r,.23+light*.14,moss*.66),
                        lerp(g,.29+light*.22,moss*.66),
                        lerp(b,.18+light*.13,moss*.66)
                end
                if q.frost then
                    -- Weathered slate remains exposed on steep faces.
                    -- Snow lodges on ledges higher up and shallow footing,
                    -- with shadows aligned to the same sun as the stone.
                    local recess=unit(.34+edge*.62+crack*.27-fissure*.18)
                    local wind=sin(u*8.6+v*3.1+q.phase)
                        +sin(u*23.4-v*14.1+q.phase*.56)*.32
                    local lip=unit(1-(upper-v)*7.9)*unit(.51+wind*.44)
                    local drift=unit((q.frost*.93+recess*.29+lip*.48+wind*.101-.76)*4.0)
                    local cool=r*.29+g*.58+b*.13
                    local day=unit(light*(.76+q.sky*.28)+upper_face*.24)
                    local snow=.35+day*.48+edge*.044
                    r=lerp(cool*(.76+day*.17),snow+day*.052,drift)
                    g=lerp(cool*(.91+day*.10),snow+.057,drift)
                    b=lerp(cool*(1.09+day*.07)+.014,snow+.145-day*.047,drift)
                end
                local fog=q.depth*.56
                r,g,b=lerp(r,.42,fog),lerp(g,.44,fog),lerp(b,.50,fog)
                local contact=unit((v-base)*4.7)
                local coverage=unit((d+.006)*q.h)*unit(min(u,1-u)*q.w)
                    *unit((v-base)*12+fleck*.19+.16)
                pixel(x,y,r*(.83+contact*.17),g*(.85+contact*.15),b,coverage)
            end
        end
        checkpoint()
    end
end
return M
