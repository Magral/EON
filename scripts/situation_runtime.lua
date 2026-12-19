local Facts = require "scripts.situation_facts"
local Options = require "scripts.situations"
local M = { DECLINE = "eon:explicit-no-community-action" }
local sessions = setmetatable({}, {__mode="k"})
local Choices=require "scripts.situation_options"
local Routes=require "scripts.story_route_evidence"
local Refuge=require "scripts.story_refuge_evidence"
local Politics=require "scripts.politics"
local Civ=require "scripts.civilization"
local Chronicle=require "scripts.chronicle"
M.options=Choices.generate
M.changes=require "scripts.situation_changes"

local function posting(from,to,from_before,to_before,resource)
    return {from=from.id,to=to.id,from_region=from.region_id,to_region=to.region_id,
        from_before=from_before[resource],from_after=from[resource],
        to_before=to_before[resource],to_after=to[resource]}
end

-- A choice is a selector, never authority over quantities or live references.
function M.resolve(world,selection)
    local run=sessions[world]
    if not run or run.mode~="active" or not run.open or selection.year~=run.year then
        return nil,"outside_trade"
    end
    if run.done[selection.target] then return nil,"already_resolved" end
    local ix=Facts.index(world)
    local out=Choices.generate(world,selection.target,run.year,ix)
    local choice
    for _,a in ipairs(out.actions) do
        if a.key==selection.key then choice=a break end
    end
    if not choice then return nil,"stale" end
    local t,s=ix.by_id[choice.target],ix.by_id[choice.from]
    local founded
    local event={topic="response",action=choice.kind,actor=t.id,region=t.region_id,
        reason=out.fact.hunger and "hunger" or "low_stock",before=out.fact,
        via=choice.via,cost=choice.cost,other_region=choice.region}
    if choice.kind=="negotiate" then
        local rel=Politics.relation(world,s.civilization_id,t.civilization_id)
        event.tension_before=rel.tension
        t.materials=t.materials-choice.cost
        rel.tension=.6
        event.tension_after=rel.tension
        event.other,event.result=s.id,"passage_reopened"
    elseif choice.count then
        local v=ix.societies[t.civilization_id]
        local host=ix.by_id[choice.to]
        event.host_before=host and Facts.settlement(host)
        event.refuge_alternative=Refuge.capture(out,choice,t,ix.by_id)
        local dest,posted=Civ.resettle(world,run.year,v,t,choice.region,host,choice.count,choice.cost)
        if not dest then return nil,"settlement_limit" end
        founded=posted
        event.other,event.destination=dest.id,Facts.settlement(dest)
        event.result,event.moved="moved",choice.count
    else
        local rel=not choice.same_society and Politics.relation(world,s.civilization_id,t.civilization_id)
        event.source_before=Facts.settlement(s)
        s.food=s.food-choice.cost
        t.food=t.food+choice.benefit
        if choice.payment then
            t.materials=t.materials-choice.payment
            s.materials=s.materials+choice.payment
        end
        local postings
        -- The normal-turn choice delivers instead of the autonomous food
        -- shipment on this edge. Carry its exact stock changes into the
        -- same ledger; a detour loses food in transit and is not one edge.
        if run.explicit_only and not choice.via and choice.benefit>0 and choice.cost==choice.benefit then
            postings={food=posting(s,t,event.source_before,event.before,"food")}
            if choice.payment and choice.payment>0 then
                postings.materials=posting(t,s,event.before,event.source_before,"materials")
            end
        end
        Politics.record_trade(world.civilization.politics,run.year,s,t,s,t,
            choice.benefit,choice.payment or 0,rel,postings)
        if choice.via then
            local transit=ix.at[choice.via]
            event.route=Routes.capture(world,choice,s,transit,t,run.year)
            local partner=Politics.relation(world,transit.civilization_id,t.civilization_id)
            if partner and partner~=rel then
                event.transit_before=partner.attitude
                partner.attitude=math.min(1,partner.attitude+.006)
                event.transit_after=partner.attitude
            end
        end
        event.other,event.source_after=s.id,Facts.settlement(s)
        local origin=run.founded[choice.via or s.region_id]
        if origin and origin.settlement==(choice.transit or s.id) then event.enabled_by=origin.id end
        event.result=t.food>=.65 and "reserve_restored" or "partial"
        event.delivered=choice.benefit
    end
    event.after=Facts.settlement(t)
    run.done[t.id]=true
    local id=Chronicle.confirm(run,event)
    if founded and run.bind_founding then run.bind_founding(founded,event,choice.key) end
    if run.explicit_only then run.explicit_action_key=choice.key end
    if choice.kind=="resettle" and id then
        run.founded[choice.region]={settlement=event.other,id=id}
    end
    return event
end

local function decide(world,run)
    run.open,run.done=true,{}
    local targets={}
    for _,s in ipairs(world.civilization.settlements) do
        if s.population>0 and not s.k2_local and s.food<.65 then targets[#targets+1]=s.id end
    end
    for _,id in ipairs(targets) do
        local out=Choices.generate(world,id,run.year)
        local pick=out.actions[1]
        local offered,declined=false,false
        if pick and run.choose and out.fact.hunger and run.year-(run.last_offer or -10)>=10 then
            for _,other in ipairs(out.actions) do
                if (pick.count~=nil)~=(other.count~=nil) then
                    run.last_offer=run.year
                    offered=true
                    local key=run.choose(out)
                    if run.explicit_only and key==M.DECLINE then
                        pick,declined=nil,true
                    else
                        for _,a in ipairs(out.actions) do if key==a.key then pick=a end end
                    end
                    break
                end
            end
        end
        if pick and (not run.explicit_only or offered and not declined) then
            local event=M.resolve(world,pick)
            if run.explicit_only then
                run.explicit_event=event
                -- Only this verified delivery must not run again through
                -- ordinary trade in the same direction. All other routes
                -- and ordinary material movements still follow their rules.
                if event and event.delivered and event.delivered>0 then
                    run.explicit_food_route={from=event.other,to=event.actor}
                end
            end
        elseif not run.explicit_only and out.fact and out.fact.hunger and out.fact.low then
            local reasons={}
            for _,a in ipairs(out.rejected) do reasons[a.reason]=true end
            Chronicle.confirm(run,{actor=id,region=out.fact.region,topic="response",action="isolation",
                reason="no_feasible_option",result="unserved",blockers=reasons,
                before=out.fact,after=Facts.settlement(Facts.index(world).by_id[id])})
        end
    end
    run.open=false
end

function M.configure(world, mode, choose)
    assert(mode=="shadow" or mode=="active" or mode=="off")
    sessions[world]=nil
    if mode=="off" then return end
    local run={mode=mode, choose=choose, events={}, sequence=0, links={}, recent={}, founded={}}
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
    if run.trade_year==year then
        if run.explicit_only then return nil,run.explicit_food_route end
        return run.mode=="active" and Choices.passage
    end
    run.trade_year=year
    run.year=year
    if run.mode=="shadow" then run.predictions=forecast(world) end
    if run.mode=="active" then
        M.changes.contacts(world,run)
        decide(world,run)
        if run.explicit_only then return nil,run.explicit_food_route end
        return Choices.passage
    end
end

function M.after_trade(world,p,year)
    local run=sessions[world]
    if not run or run.mode~="shadow" then return end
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
