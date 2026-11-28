local EON = require "scripts.eon"

local M = {}
local SLOTS = { "eon_world", "eon_world_2", "eon_world_3" }

local function selection_path()
    if sys.get_save_file then return sys.get_save_file("eon", "active_world") end
    return "active_world"
end

function M.active()
    local ok, data = pcall(function() return sys.load(selection_path()) end)
    local index = ok and type(data) == "table" and data.index
    return SLOTS[index] and index or 1
end

function M.load(index)
    if not SLOTS[index] then return nil, "invalid_world_slot" end
    return EON.Save.load(SLOTS[index])
end

function M.save(index, world)
    if not SLOTS[index] then return false, "invalid_world_slot" end
    return EON.Save.save(world, SLOTS[index])
end

function M.list(active, current, save_blocked)
    local entries = {}
    for index = 1, #SLOTS do
        local world, reason
        if index == active then
            world = current
            if save_blocked then reason = "save_blocked" end
        else
            world, reason = M.load(index)
        end
        entries[index] = {
            seed = world and world.meta.seed,
            year = world and world.meta.year,
            active = index == active,
            failed = reason ~= nil and reason ~= "save_not_found"
        }
    end
    return entries
end

function M.open(index, options)
    if not SLOTS[index] then return nil, "invalid_world_slot" end
    local world, reason = M.load(index)
    if not world and reason ~= "save_not_found" and not options.replace then
        return nil, "world_read_failed"
    end
    if index ~= options.active and options.current then
        if not M.save(options.active, options.current) then return nil, "current_save_failed" end
    end
    if not world or options.replace then
        local previous_seed = world and tonumber(world.meta.seed) or 0
        local seed = EON.RNG.new(options.time + index * 7919 + previous_seed):next_int()
        world = EON.WorldGen.generate(seed)
        if not M.save(index, world) then return nil, "new_save_failed" end
    end
    if index ~= options.active then
        local ok, saved = pcall(function() return sys.save(selection_path(), { index = index }) end)
        if not ok or not saved then return nil, "selection_save_failed" end
    end
    return world
end

return M
