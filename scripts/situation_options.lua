local Facts=require "scripts.situation_facts"
local Direct=require "scripts.situations"
local Politics=require "scripts.politics"
local Civ=require "scripts.civilization"
local M={}

-- Trust is derived from existing dated records, including after reload.
local function recent(rel,year)
    return rel and rel.last_trade_year and rel.last_trade_year<=year and year-rel.last_trade_year<=5 or false
end

function M.passage(w,a,b,year)
    if a.civilization_id==b.civilization_id then return true end
    local rel=Politics.relation(w,a.civilization_id,b.civilization_id)
    if not rel then return false,"missing_relation" end
    if rel.treaty=="war" then return false,"war" end
    if (rel.attitude or 0)<=-.55 then return false,"hostile" end
    if rel.treaty~="alliance" and (rel.tension or 0)>=.75 and not recent(rel,year) then
        return false,"border_tension"
    end
    return true
end

local function add(out,a,reason)
    a.target=out.fact.id
    a.year=out.year
    a.key=table.concat({a.kind,a.from or "-",a.region or "-",a.via or "-",a.transit or "-",a.to or "-"},"/")
    if reason then
        a.reason=reason
        out.rejected[#out.rejected+1]=a
    else
        out.actions[#out.actions+1]=a
    end
end

local function supply(w,out,ix,t,s,via)
    local a=Direct.direct(w,s,t,true)
    local rel=not a.same_society and Politics.relation(w,s.civilization_id,t.civilization_id)
    local donor=ix.societies[s.civilization_id]
    local memory=recent(rel,out.year)
    a.region=s.region_id
    a.recent_trade=memory
    local open,why=M.passage(w,s,t,out.year)
    if via then
        a.kind,a.via,a.transit="detour",via.region_id,via.id
        -- A transit partner must consent on both edges. No bypass of war.
        local first,left=M.passage(w,s,via,out.year)
        local second,right=M.passage(w,via,t,out.year)
        if not first or not second then return add(out,a,left or right) end
        if not open and why~="border_tension" then return add(out,a,why) end
    elseif not open then
        add(out,a,why)
        -- Pay for negotiation now. Reopening does not promise a later shipment.
        if why=="border_tension" and a.amount then
            local offer={kind="negotiate",from=s.id,to=t.id,region=s.region_id,
                reason=why,cost=.2,benefit=rel.tension-.6,risk=rel.tension,score=.05}
            if rel.attitude<.25 then return add(out,offer,"no_consent") end
            if t.materials<offer.cost then return add(out,offer,"insufficient_resources") end
            add(out,offer)
        end
        return
    end
    if not a.amount then return add(out,a,a.reason) end
    local fee=via and .05 or 0
    if a.amount<=fee then return add(out,a,"transport_cost") end
    a.cost,a.benefit=a.amount,a.amount-fee
    a.risk=fee+math.max(0,1.6-s.food)
    a.score=a.benefit-.1*a.risk+(memory and .04 or 0)
    if not via then
        if t.food_security<1 and (a.same_society or memory or donor.culture.cooperation>=.55) then
            a.kind="aid"
        elseif t.materials>=.10 and not a.same_society then
            a.kind,a.payment="exchange",.10
            if s.materials+a.payment>100 then return add(out,a,"storage_full") end
        elseif not a.same_society and not memory and donor.culture.cooperation<.4 then
            return add(out,a,"donor_declined")
        end
    end
    add(out,a)
end

local function refuge(w,out,ix,t,r,host)
    local v=ix.societies[t.civilization_id]
    local species=ix.species[v.species_id]
    local a={kind=host and "receive" or "resettle",region=r,from=t.id,to=host and host.id}
    if not species or species.extinct then return add(out,a,"species_lost") end
    local land=w.planet.map.regions[r]
    local fit=species.habitats[land.biome] or .05
    local food=Civ.local_food(w,r)
    a.fit,a.producers=fit,food
    if fit<.25 or land.disturbance>=.65 or food*fit*(1-land.pollution)<3 then
        return add(out,a,"unsuitable_site")
    end
    if host then
        local open,why=M.passage(w,t,host,out.year)
        if not open then return add(out,a,why) end
        if host.civilization_id~=t.civilization_id then return add(out,a,"different_lineage") end
        if host.food<1 or host.food_security<1 then return add(out,a,"host_shortage") end
    elseif #w.civilization.settlements>=64 then
        return add(out,a,"settlement_limit")
    end
    a.cost=(host and .25 or 1)*(1-.5*species.traits.mobility)
    a.count=math.floor(t.population*.24)
    if a.count<2 or t.materials<a.cost then return add(out,a,"insufficient_resources") end
    a.benefit=a.count
    a.risk=1-fit+land.pollution
    -- Shared material cost per migrant, individual environmental exposure.
    a.score=(1-t.food_security)*fit-.10*a.cost/a.count-.10*a.risk
    if a.score<=0 then return add(out,a,"risk_exceeds_gain") end
    a.reason="habitable_refuge"
    add(out,a)
end

function M.generate(w,id,year,ix)
    ix=ix or Facts.index(w)
    local t=ix.by_id[id]
    local out={year=year,actions={},rejected={}}
    if not t then return out end
    out.fact=Facts.settlement(t)
    if not out.fact.low then return out end
    local map=w.planet.map.regions
    local direct={[t.region_id]=true}
    for _,r in ipairs(map[t.region_id].neighbors) do direct[r]=true end
    for _,r in ipairs(map[t.region_id].neighbors) do
        local s=ix.at[r]
        if s then
            supply(w,out,ix,t,s)
            for _,other in ipairs(map[r].neighbors) do
                local far=ix.at[other]
                if far and not direct[other] then supply(w,out,ix,t,far,s) end
            end
        end
        if out.fact.hunger then refuge(w,out,ix,t,r,s) end
    end
    table.sort(out.actions,function(a,b)
        if a.score==b.score then return a.key<b.key end
        return a.score>b.score
    end)
    return out
end
return M
