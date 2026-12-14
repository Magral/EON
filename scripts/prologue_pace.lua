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

return M
