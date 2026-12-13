-- Read-only alternatives for a single snapshot. Never called by the simulation.
local Politics = require "scripts.politics"
local M = {}

-- Match the directed lookup in politics.trade (earlier settlement first).
local function connected(map, a, b)
    if a == b then return false end
    local region = map.regions[a]
    for _, id in ipairs(region and region.neighbors or {}) do
        if id == b then return true end
    end
    return false
end

local function assess(world, source, target, open)
    local same = source.civilization_id == target.civilization_id
    local rel
    if not same then
        rel = Politics.relation(world, source.civilization_id, target.civilization_id)
    end
    local option = {
        kind = "send_food", from = source.id, to = target.id,
        stock = source.food, target_stock = target.food, connected = open,
        same_society = same, treaty = rel and rel.treaty,
        attitude = rel and (rel.attitude or 0)
    }
    if not open then
        option.reason = "no_direct_path"
    elseif not same and not rel then
        option.reason = "missing_relation"
    elseif rel and rel.treaty == "war" then
        option.reason = "war"
    elseif rel and option.attitude <= -.55 then
        option.reason = "hostile"
    elseif source.food <= 1.25 then
        option.reason = "no_surplus"
    else
        option.reason = "reachable_surplus"
        option.amount = math.min(.35, source.food - 1.25, 1 - target.food)
    end
    return option
end

-- Actions are independent alternatives, not a cumulative shipment plan.
function M.food_shortage(world, settlement_id)
    local result = {actions = {}, rejected = {}}
    local settlements = world.civilization.settlements
    local target, index
    for i, s in ipairs(settlements) do
        if s.id == settlement_id then
            target, index = s, i
            break
        end
    end
    if not target or target.population <= 0 or target.food >= .65 then return result end
    for i, source in ipairs(settlements) do
        if i ~= index and source.population > 0 then
            local a, b = source.region_id, target.region_id
            if i > index then a, b = b, a end
            local option = assess(world, source, target, connected(world.planet.map, a, b))
            local list = option.amount and result.actions or result.rejected
            list[#list + 1] = option
        end
    end
    table.sort(result.actions, function(a, b)
        if a.amount == b.amount then return a.from < b.from end
        return a.amount > b.amount
    end)
    return result
end

return M
