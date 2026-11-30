-- Pure navigation and pause state for the observatory GUI.
local M = {}

local VIEWS = {
    map = true,
    tree = true,
    civilization = true,
    technology = true,
    science = true,
    history = true,
    creator = true,
    outcome = true,
    worlds = true,
    settings = true
}

function M.for_world(world)
    local stopped = world.planetary and world.planetary.outcome ~= nil and
        not world.planetary.observing
    local pending = world.creator and world.creator.pending ~= nil
    return {
        view = stopped and "outcome" or "map",
        paused = stopped or pending
    }
end

function M.enter_worlds(state)
    if state.view ~= "worlds" then state.return_view = state.view end
    state.view = "worlds"
end

function M.close_worlds(state)
    state.view = VIEWS[state.return_view] and state.return_view or "map"
    state.return_view = nil
end

function M.show(state, view)
    if not VIEWS[view] or view == "worlds" then return false end
    state.view = view
    if view == "history" then state.history_offset = 0 end
    return true
end

function M.toggle_pause(state, world)
    if world.planetary and world.planetary.outcome and not world.planetary.observing then
        state.view = "outcome"
        return state.paused
    end
    state.paused = not state.paused
    return state.paused
end

return M
