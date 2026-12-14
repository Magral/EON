-- Compare real annual transitions. No inferences about intent from a population delta.
local Facts=require "scripts.situation_facts"
local Options=require "scripts.situation_options"
local History=require "scripts.chronicle"
local Politics=require "scripts.politics"
local Civ=require "scripts.civilization"
local M={}

local function environment(w,r)
    local land=w.planet.map.regions[r]
    return {biome=land.biome,producers=Civ.local_food(w,r),pollution=land.pollution,
        disturbance=land.disturbance}
end

function M.begin(w,run,year)
    run.year=year
    run.start=Facts.snapshot(w)
    run.land={}
    run.societies={}
    for _,v in ipairs(w.civilization.societies) do
        if not v.extinct then
            run.societies[v.id]={population=v.population,stability=v.stability,unrest=v.unrest}
        end
    end
    for _,s in ipairs(w.civilization.settlements) do
        if s.population>0 then run.land[s.region_id]=environment(w,s.region_id) end
    end
end

-- One contact per pair of neighboring occupied regions.
function M.contacts(w,run)
    local ix=Facts.index(w)
    local current={}
    for _,a in ipairs(w.civilization.settlements) do
        if ix.by_id[a.id] then
            for _,r in ipairs(w.planet.map.regions[a.region_id].neighbors) do
                local b=ix.at[r]
                if b and a.id<b.id and a.civilization_id~=b.civilization_id then
                    local key=a.id.."/"..b.id
                    local open,reason=Options.passage(w,a,b,run.year)
                    local pair=Politics.relation(w,a.civilization_id,b.civilization_id)
                    local now={open=open,reason=reason,treaty=pair and pair.treaty,
                        tension=pair and pair.tension,attitude=pair and pair.attitude}
                    current[key]=now
                    local old=run.contacts and run.contacts[key]
                    if old and (open~=old.open or now.treaty~=old.treaty) then
                        local action=open~=old.open and (open and "open_passage" or "close_passage")
                            or "treaty_change"
                        History.confirm(run,{line=key,topic="access",actor=a.id,other=b.id,region=a.region_id,
                            other_region=r,action=action,reason=reason or old.reason or "diplomacy",
                            result=now.treaty or "unavailable",before=old,after=now})
                    end
                end
            end
        end
    end
    run.contacts=current
end

function M.development(w,run)
    if not run.start then return end
    for _,s in ipairs(w.civilization.settlements) do
        local old=run.start[s.id]
        local now=Facts.settlement(s)
        if old then
            local land=run.land[s.region_id]
            local next_land=environment(w,s.region_id)
            if land.biome~=next_land.biome or (land.producers>=3)~=(next_land.producers>=3) then
                History.confirm(run,{line="land/"..s.region_id,actor=s.id,region=s.region_id,
                    action="habitat_change",reason=land.biome~=next_land.biome and "biome" or "producer_threshold",
                    result=next_land.producers>=3 and "above_threshold" or "below_threshold",
                    before=land,after=next_land})
            end
            local action
            if now.population==0 then action="abandoned"
            elseif now.hunger~=old.hunger then action=now.hunger and "shortfall" or "recovery"
            elseif now.population>=110 and old.population<110 then action="growth"
            elseif now.population<old.population*.9 then action="decline" end
            if action then
                History.confirm(run,{actor=s.id,region=s.region_id,action=action,topic="population",
                    reason=now.hunger and "unmet_demand" or "demography",
                    result=now.population<old.population and "loss" or "growth",
                    before=old,after=now,environment=next_land,births=s.births,deaths=s.deaths})
            end
        elseif s.population>0 then
            History.confirm(run,{actor=s.id,region=s.region_id,action="settlement",
                reason="new_site",result="occupied",before={present=false},after=now})
        end
    end
end

function M.finish(w,run)
    M.contacts(w,run)
    for _,v in ipairs(w.civilization.societies) do
        local old=run.societies[v.id]
        if old and v.extinct then
            local region
            for _,s in ipairs(w.civilization.settlements) do
                if s.civilization_id==v.id and run.start[s.id] then region=s.region_id break end
            end
            if region then
                History.confirm(run,{actor=v.id,region=region,action="collapse",
                    reason="no_population",result="extinct",before=old,after={population=v.population}})
            end
        end
    end
    for _,e in ipairs(w.civilization.events) do
        if e.year==run.year and e.kind=="fragmentation" and run.societies[e.detail] then
            History.confirm(run,{actor=e.detail,other=e.civilization_id,region=e.region_id,
                action=e.kind,reason="lifecycle",result="split",before=run.societies[e.detail],
                after={society=e.civilization_id}})
        end
    end
    local m=run.movement
    if m then
        History.confirm(run,{actor=m.species_id,region=m.from,other=m.to,
            action="migration",reason="better_fit",result="transferred",
            before=m.before,after=m.after,amount=m.amount,season=m.season})
    end
    run.start,run.movement=nil,nil
end

return M
