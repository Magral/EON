-- The local study pool is shared across topics at the same institution.
-- This is not the society's discovery progress in any one field.
local M={TOWN_KNOWLEDGE_CAP=12}
local function positive(v) return (tonumber(v) or 0)>0 end

-- Read the last completed energy balance before Science clears its counters.
-- Civic progress and the generic energy_access index are not a measured grid.
function M.measured_grid(society)
    local s,t=society and society.science,society and society.technology
    return not not (s and t and (tonumber(t.era) or 0)>=1
        and positive(s.energy_supply) and positive(s.energy_demand))
end

function M.institution(field,science,grid)
    return field~="energy" or (grid and science and (tonumber(science.institute) or 0)>=2)
end
return M
