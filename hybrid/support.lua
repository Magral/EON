local M={}
local min,max=math.min,math.max
local function unit(x) return max(0,min(1,x)) end
function M.anchor(surface,x,w,h,foot,inset)
    local l,r=-.48,.48
    if foot then l,r=foot[1],foot[2] end
    local lowest,highest=math.huge,-math.huge
    for i=0,12 do
        local y=surface(unit(x+(l+(r-l)*i/12)*w))
        lowest,highest=min(y,lowest),max(y,highest)
    end
    -- Choose a no-gap support plane. Even the seaward end reaches
    -- the ground; the rest of the footprint is embedded in the bank.
    return lowest-max(h*(inset or .065),.0025),highest-lowest
end
return M
