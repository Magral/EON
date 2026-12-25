-- Injected only into a disposable CI-source copy by stage_android_turn_family.py.
-- Observe real controls and touches; never call apply_action or mutate the world.
local eon_turn_proof_original_render = render
local function eon_turn_proof_enabled(s)
    return s.android_probe and s.turn_clock and sys.get_config_int("eon.turn_family_trace", 0)==1
end
local eon_turn_proof_actions = {
    turn_go=true, history_site=true, history_return=true, planet_framing=true,
    settlement_local=true, settlement_back=true, view_history=true, figure_open=true,
    figure_tree_open=true, figure_tree_node_1=true, figure_tree_node_2=true,
    figure_tree_previous=true,
}
local function eon_turn_proof_wanted(a)
    return eon_turn_proof_actions[a] or a:match("^creator_choice_%d+_observe$")
end
local function eon_turn_proof_hit(s,a,input)
    if not eon_turn_proof_enabled(s) then return end
    print(("EON TURN PROBE HIT %d %s %.2f %.2f"):format(
        s.eon_turn_proof_serial or 0,a,input.screen_x or -1,input.screen_y or -1))
end

render = function(s)
    s.eon_turn_proof_hit=eon_turn_proof_hit
    eon_turn_proof_original_render(s)
    if not eon_turn_proof_enabled(s) or s.turn_driving then return end
    local ww, hh = window.get_size()
    if not (ww and hh and ww>0 and hh>0) then return end
    local chosen, coords = {}, {}
    for i=#s.buttons,1,-1 do
        local b=s.buttons[i]
        if eon_turn_proof_wanted(b.action) and not chosen[b.action] then
            local p=gui.get_screen_position(b.node)
            if p.x>=0 and p.x<ww and p.y>=0 and p.y<hh then
                chosen[b.action]=true
                coords[#coords+1]=("%s:%d:%d"):format(b.action,math.floor(p.x+.5),math.floor(p.y+.5))
            end
        end
    end
    table.sort(coords)
    local world=s.world
    local t=s.figure_tree
    local name=t and t.line.people[t.focus] and t.line.people[t.focus].id or "-"
    local stamp="-"
    if world.meta.year==134 and not s.creator_modal and not s.legacy_modal then
        stamp=EON.Save.boundary_stamp(world) or "-"
    end
    local scene=("%d %d %d %s %d %d %d %s %s %d %d %s"):format(
        world.meta.seed,world.meta.year,world.planet.climate.season_index,s.view,
        s.history_event or 0,s.selected_region or 0,s.creator_modal and 1 or 0,name,stamp,
        ww,hh,table.concat(coords,","))
    if s.eon_turn_proof_scene==scene then return end
    s.eon_turn_proof_scene=scene
    s.eon_turn_proof_serial=(s.eon_turn_proof_serial or 0)+1
    print(("EON TURN PROBE FRAME %d %s"):format(s.eon_turn_proof_serial,scene))
end
