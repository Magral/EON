-- Shared geographic composition for layered land illustrations.
-- A column encodes independent mountain, shoulder and foothill silhouettes.
-- The same shapes provide illumination and channels down the exposed faces.
local M={}
local abs,sin,max,min=math.abs,math.sin,math.max,math.min
local relief={.242,.176,.112}
local function unit(x) return max(0,min(1,x)) end
local function ease(x)
    x=unit(x)
    return x*x*(3-2*x)
end
local function wedge(x,center,width)
    local x1=(x-center)/width
    return unit(1-abs(x1))^1.12
end
function M.new(random,gorge,side,aspect,elevation,open)
    local f=random:fork("habitat.composition.massifs.v1")
    local lift=.69+elevation*.61
    local off=(f:float(.26,.39))*side
    local anchors={}
    for plane=1,3 do
        anchors[plane]={
            center=gorge+off*(1.17-plane*.19),
            back=f:float(.18,.31)*side,
            width=f:float(.37,.55)/aspect*1.65,
            skew=f:float(.48,.83),
            phase=f:float(0,6.283),
            crest=f:float(.86,1.14),
        }
        off=-off
    end
    return {anchors=anchors,gorge=gorge,side=side,lift=lift,aspect=aspect,
        open=open}
end
function M.column(spec,x,plane)
    local a=spec.anchors[plane]
    local distance=plane-1
    local function height(s)
        local u=(s-a.center)*spec.side
        local width=a.width*(u<0 and a.skew or 1.14)
        local main=wedge(s,a.center,width)
        local companion=wedge(s,a.center+a.back,width*.69)
        local buttress=wedge(s,a.center-a.back*.62,width*.43)
        local major=max(main,companion*.75,buttress*.68)
        local x1=(s-.5)*spec.aspect
        local serration=sin(x1*(17+plane*2.7)+a.phase)*.012+
            sin(x1*(38-plane*2.9)-a.phase*.59)*.005
        local cut=ease(1-abs(s-spec.gorge)/(plane==1 and .18 or .23))
        -- Far peaks bridge the valley; only the lower levels open exactly
        -- into the pass. Shape accents follow the rock mass, not the image.
        local base=.615-distance*.086+(spec.open and -.024 or 0)
        return base+spec.lift*(relief[plane]*a.crest*major+serration*(.31+major*.69))
            -cut*(.015+distance*.029)
    end
    local height_here=height(x)
    local derivative=(height(x+.005)-height(x-.005))/spec.aspect
    local face=unit(.53+spec.side*derivative*57)
    local runnel=sin((x-a.center)*spec.aspect*(37+plane*11)+a.phase)
    return height_here,face,runnel
end
return M
