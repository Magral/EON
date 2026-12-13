local Facts = require "scripts.situation_facts"
local Options = require "scripts.situations"
local M = {}
local sessions = setmetatable({}, {__mode="k"})

function M.configure(world, mode, choose)
    assert(mode=="shadow" or mode=="active" or mode=="off")
    sessions[world]=nil
    if mode=="off" then return end
    local run={mode=mode, choose=choose, events={}, sequence=0, links={}, recent={}}
    sessions[world]=run
    return run
end

function M.session(world)
    return sessions[world]
end

-- Independent forecast against the exact pre-trade state, including negatives.
local function forecast(world)
    local ix=Facts.index(world)
    local rows={}
    for _,target in ipairs(world.civilization.settlements) do
        if ix.by_id[target.id] then
            for _,r in ipairs(world.planet.map.regions[target.region_id].neighbors) do
                local source=ix.at[r]
                if source and source.food>target.food then
                    local a=Options.direct(world,source,target,true)
                    rows[#rows+1]={from=Facts.settlement(source),to=Facts.settlement(target),
                        expected=target.food<.65 and a.amount or 0, actual=0,
                        reason=target.food>=.65 and "adequate_stock" or a.reason}
                end
            end
        end
    end
    return rows
end

function M.before_trade(world,year)
    local run=sessions[world]
    if not run then return end
    run.year=year
    run.predictions=forecast(world)
end

function M.after_trade(world,p,year)
    local run=sessions[world]
    if not run then return end
    for _,route in ipairs(p.trade_routes) do
        if route.year==year and route.food>0 then
            for _,row in ipairs(run.predictions) do
                if row.from.id==route.from and row.to.id==route.to then
                    row.actual=row.actual+route.food
                end
            end
        end
    end
end

return M
