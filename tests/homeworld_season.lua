-- Experimental two-window continuity and access for K2, not gameplay.
local E = require "scripts.eon"
local Model = require "tests.homeworld_scenario"
local Screen = require "tests.homeworld_screen"
local M = {}

local cycle = {
    {id = "test:warm", surface_delta = .045, exchange_scale = .91},
    {id = "test:cold", surface_delta = -.055, exchange_scale = 1.06},
}

local function positive(facts, name)
    for _, f in ipairs(facts or {}) do
        if f.key == name then return f.value == true end
    end
    return false
end

local function pack(map, profile, window)
    local raw = Model.project(map, profile, window)
    local scored = Screen.kalduzh(raw)
    local out = {tidal = {}, subglacial = {}}
    -- project emits two rows per region and screening sorts by key, not position.
    for _, row in ipairs(scored) do
        local h = row.niche_id == "tidal-margin" and "tidal" or "subglacial"
        out[h][row.region_id] = {state = row[h].state}
    end
    for _, row in ipairs(raw) do
        local h = row.niche_id == "tidal-margin" and "tidal" or "subglacial"
        local f = row[h]
        out[h][row.region_id].transit = positive(f, "liquid") and
            (h ~= "subglacial" or positive(f, "ice_overhead"))
    end
    return out
end

local function adjacent(region, id)
    for _, neighbor in ipairs(region.neighbors) do if neighbor == id then return true end end
    return false
end

local function key(a, b)
    return math.min(a,b) .. ":" .. math.max(a,b)
end

-- Transit must be possible in both windows: graph intersection, not union.
-- A stricter sufficient condition until the game can model waiting/scheduling.
function M.find_pairs(regions, a, b, blockade)
    local stable, seen, routes = {}, {}, {}
    for _, r in ipairs(regions) do
        local x,y=a[r.id],b[r.id]
        if x and y and x.state == "pass" and y.state == "pass" and x.transit and y.transit then
            stable[r.id] = true
        end
    end
    local nc = 0
    for _, r in ipairs(regions) do
        if stable[r.id] then nc = nc + 1 end
        local current_id=r.id
        if stable[current_id] and not seen[current_id] then
            local q, prev, rd = {current_id}, {[current_id] = false}, 1
            local first_link
            while rd<=#q do
                local id=q[rd]; rd=rd+1
                local region=regions[id]
                local ns={}
                for _, other in ipairs(region.neighbors) do ns[#ns+1]=other end
                table.sort(ns)
                for _, other in ipairs(ns) do
                    local x,y=a[other],b[other]
                    if prev[other]==nil and not (blockade and blockade[key(id,other)]) and
                        x and y and x.transit and y.transit and adjacent(regions[other],id) and
                        math.abs(region.elevation-regions[other].elevation) <= .18 then
                        q[#q+1], prev[other]=other,id
                        if stable[other] and not first_link then first_link=other end
                    end
                end
            end
            for _,id in ipairs(q) do seen[id]=true end
            if first_link then
                local route, id = {}, first_link
                while id do table.insert(route,1,id); id=prev[id] end
                routes[#routes+1]=route
            end
        end
    end
    return {linked=routes, stable_count=nc}
end

function M.inspect(seed, override, blockade)
    local map = E.WorldGen.map_for_seed(seed)
    local profile = override or Model.profile(seed)
    local a,b = pack(map,profile,cycle[1]),pack(map,profile,cycle[2])
    return {tidal=M.find_pairs(map.regions,a.tidal,b.tidal,blockade),
        subglacial=M.find_pairs(map.regions,a.subglacial,b.subglacial,blockade)}
end

return M
