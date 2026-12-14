-- Presentation clock only: every seasonal update still runs normally.
local M={}

function M.started_societies(world)
    local c=world.civilization or {}
    -- Dead societies still count; numeric population is only for legacy saves.
    return (c.societies and c.societies[1]~=nil) or (c.sequence or 0)>0 or (c.legacy_population or 0)>0
end

function M.interval(world,normal,enabled,warning)
    if enabled and not warning and not M.started_societies(world) then return normal/6 end
    return normal
end

-- The transition uses a real Chronicle event, never a candidate or a later settlement.
function M.founding_entry(world)
    local first=world.civilization and world.civilization.societies and world.civilization.societies[1]
    if not first or first.predecessor_id then return end
    for _,e in ipairs(world.chronicle and world.chronicle.entries or {}) do
        if e.id and e.source=="civilization" and e.kind=="founding" and
            e.society_id==first.id and e.year==first.origin_year and (e.region_id or 0)>0 then
            -- Existing civilization logs identify the society; its founder species is on that society.
            return e,first.species_id
        end
    end
end

return M
