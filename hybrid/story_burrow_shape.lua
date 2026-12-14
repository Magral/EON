-- Illustrated adaptations. Do not write to the simulation or to a save.
local M={}
local function clip(n,l,h) return math.max(l,math.min(h,n)) end
function M.plan(o,t,unit,random)
    local heat=clip(o.temperature,0,1)
    local wet=clip(o.moisture,0,1)
    local build=clip(heat*.54+(t.thermal_optimum or heat)*.28+wet*.18,0,1)
    local compact=unit=="cool_burrow"
    local ratio=(compact and 2.26 or 3.06)+build*.26
    local parts={}
    local function add(sprite,x,y,w,h,ang,shade)
        parts[#parts+1]={sprite="burrow_"..sprite,x=x,y=y,w=w,h=h,angle=ang or 0,shade=shade or 1,pivot="center"}
    end
    local span=(t.mobility or .3)*.035+random()*.014
    local body=compact and .60 or .48
    local feet=compact and .49 or .56
    local lift=compact and .015 or 0
    add("rear",-.204+span,.296-lift,.132,feet,-8,.70)
    add("fore",.256-span,.34-lift,.139,feet+span,7,.72)
    add("tail",-.321,.383+lift,compact and .24 or .323,compact and .37 or .42,compact and -12 or -4,.87)
    add("torso",-.033,.568+lift,.594,body,compact and -5 or 2,1)
    if compact then add("ridge",-.107,.842,.226,.286,-8,.94) end
    add("rear",-.158-span,feet*.507,.164,feet,-6,.90)
    local digging=compact and .144 or (.167+build*.027)
    add("fore",.166+span,(feet+.06)*.51,digging,feet+.06,3,.98)
    add("head",.314,.50+lift,compact and .265 or .324,compact and .369 or .405,compact and -3 or -8,1)
    return {ratio=ratio,kind=compact and "burrow_compact" or "burrow_broad",parts=parts}
end
return M
