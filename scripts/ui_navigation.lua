-- Observatory navigation. Parameters and manual pause are presentation state only.
local M={}
local views={
    map=true, region=true, tree=true, civilization=true, diplomacy=true, settlement=true, technology=true, science=true,
    history=true, creator=true, outcome=true, settings=true
}
local function stopped(world)
    return world.planetary and world.planetary.outcome~=nil and not world.planetary.observing
end
local function return_view(view)
    return views[view] and view or "map"
end

function M.reset(state,world)
    state.view=stopped(world) and "outcome" or "map"
    state.paused=not not stopped(world)
    state.worlds_return_view,state.settings_return_view=nil,nil
    state.settlement_region,state.settlement_return_view,state.diplomacy_index=nil,nil,nil
    state.creator_modal,state.creator_previous_pause=false,nil
    if world.creator and world.creator.pending then M.open_creator(state) end
end
function M.show(state,view)
    if not views[view] or view=="settings" then return false end
    state.view=view
    state.settings_return_view=nil
    if view=="history" then state.history_offset,state.history_event=0,nil end
    return true
end
-- A round trip from an archive page is not a new visit to the Chronicle.
-- The caller restores the validated person or event; keep the list position.
function M.resume_history(state)
    local offset=state.history_offset
    M.show(state,"history")
    state.history_offset=offset
end
local settlement_origins={map=true,region=true,civilization=true}
function M.open_settlement(state,region)
    if not settlement_origins[state.view] or type(region)~="number" or region%1~=0 or region<1 then return false end
    state.settlement_region,state.settlement_return_view=region,state.view
    return M.show(state,"settlement")
end
function M.close_settlement(state)
    if state.view~="settlement" then return false end
    local origin=state.settlement_return_view
    state.settlement_return_view=nil
    return M.show(state,settlement_origins[origin] and origin or "civilization")
end
function M.enter_worlds(state)
    if state.view~="worlds" then state.worlds_return_view=state.view end
    state.view="worlds"
end
function M.close_worlds(state)
    state.view=return_view(state.worlds_return_view)
    state.worlds_return_view=nil
end
function M.enter_settings(state)
    if state.view~="settings" then state.settings_return_view=state.view end
    state.view="settings"
end
function M.close_settings(state)
    state.view=return_view(state.settings_return_view)
    state.settings_return_view=nil
end
function M.toggle_pause(state,world)
    if stopped(world) then M.show(state,"outcome"); state.paused=true
    elseif not state.creator_modal then state.paused=not state.paused end
end
function M.open_creator(state)
    if not state.creator_modal then state.creator_previous_pause=state.paused end
    state.creator_modal=true
    state.paused=true
end
function M.close_creator(state,world)
    state.creator_modal=false
    state.paused=not not (state.creator_previous_pause or stopped(world))
    state.creator_previous_pause=nil
    if stopped(world) then M.show(state,"outcome") end
end
return M
