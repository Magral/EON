-- Ordinary annual growth of a still-populated society, before paid retooling.
-- Keep the same addition/order as Technology so a rounding boundary is not
-- treated as guaranteed capacity loss when even a tiny amount can still fit.
local M={annual_floor=.0005}
function M.no_room_after(industry,years)
    if type(industry)~="number" or industry<0 or industry>=1 then return false end
    for _=1,years do industry=industry+M.annual_floor end
    return industry>=1
end
return M
