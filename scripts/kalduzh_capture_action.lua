-- One synchronous UI transaction. The engine choice writes only Creator
-- scalars, the accounting counters, and the bounded log. Leave their original
-- tables untouched until a save succeeds, including any evicted log entry.
local Creator=require "scripts.creator"
local M={}
local function copy(t)
    local result={}
    for k,v in pairs(t) do result[k]=v end
    return result
end

local function commit(world,choice,save,choose)
    local original=world.creator
    local candidate=copy(original)
    candidate.log=copy(original.log)
    if original.accounting then candidate.accounting=copy(original.accounting) end
    world.creator=candidate
    local ok,reason=choose(world,choice)
    if not ok then
        world.creator=original
        return false,reason
    end
    local called,saved=pcall(save)
    if not called or not saved then
        world.creator=original
        return false,"save_failed"
    end
    return true
end
function M.commit(world,choice,save)
    return commit(world,choice,save,Creator.choose_kalduzh_capture)
end

function M.commit_tidal(world,choice,save)
    return commit(world,choice,save,Creator.choose_kalduzh_tidal_stress)
end

return M
