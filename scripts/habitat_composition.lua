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
    -- Rounded, asymmetric shoulder. The smooth cusp also avoids
    -- painting a uniform triangular silhouette for every distance.
    local a=abs(x1)
    return unit(1-(a*a/(a+.15)))*ease((1.17-a)*3.1)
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
        open=open,bed=f:float(.86,1.31),lean=f:float(.10,.31),phase=f:float(0,6.283)}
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
-- A section of the same connected terrace field, in perspective. A
-- narrow incised face follows the channel; the outer shoulder stays broad.
-- Sample once per projected scan line, then reuse it for every ground pixel.
function M.section(spec,y,top)
    local f=unit((top-y)/top)
    local scale=.28+f*.79
    local depth=1-f
    local bend=sin(spec.phase+depth*4.9)
    local cut=(.047+.081*spec.lift)*scale
    return depth,scale,bend,cut,
        cut*(2.5+spec.bed*.67+sin(spec.phase*.8+depth*5.2)*.34)
end

function M.bank(spec,x,channel,width,top,strata,depth,bend,cut,shelf)
    local offset=x-channel
    local distance=abs(offset)-width
    local side=offset<0 and -1 or 1
    local drift=side*spec.side
    local step=cut*(1+drift*bend*.31)
    local edge=ease(distance/step)
    local base=ease((distance-step)/(shelf-step))
    -- Field height controls the exposed bedding plane and the silhouette
    -- at the head of the valley. The central corridor cannot grow uphill.
    local raised=.52*edge+.48*base
    local rim=top-.057+raised*(.090+.064*spec.lift)+.026*drift*bend*base
    local strata_n=raised*(4.4+spec.bed*.82)+depth*spec.lean+strata*.23
    local mark=strata_n-math.floor(strata_n)
    local cut_face=unit((1-abs(distance/step-.49)*1.84))*ease((distance+.005)*70)
    local shoulder=unit(1-abs((distance-step)/(shelf-step)-.54)*1.95)*base
    local light=unit(.53+drift*(cut_face*.22+shoulder*.32)-.14*depth+strata*.27)
    local ledge=unit(1-abs(mark-.28)*5.7)*(cut_face*.77+shoulder*.54)
    local talus=unit((raised*.25+strata*.61+.11-depth*.09)*2.5)*raised
    return rim,raised,light,ledge,talus
end
return M
