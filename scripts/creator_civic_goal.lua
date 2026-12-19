-- Current civic requirements for a live Creator insight. No prediction,
-- mutation, Chronicle reconstruction, or scientific-field/era readout.
local CivicTech=require "scripts.civic_technology_rules"
local M={MODEL="eon:creator-civic-goal-v1"}

local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<math.huge
end
local function int(n)
    return finite(n) and n>=0 and n%1==0
end
local function nonnegative(n)
    return finite(n) and n>=0
end
local function id(s)
    return type(s)=="string" and s~=""
end

local function live_actor(w,q)
    if type(w)~="table" or type(q)~="table" then return end
    local p=type(w.creator)=="table" and w.creator.pending
    local y=type(w.meta)=="table" and w.meta.year
    local c=w.civilization
    if type(p)~="table" or p.kind~="insight" or not int(p.id) or p.id==0
        or not int(y) or not int(p.year) or y<p.year or not int(p.expires_year) or y>=p.expires_year
        or not id(p.society_id) or q.channel~="creator" or q.rule_id~="society_knowledge"
        or q.kind~=p.kind or q.id~=p.id or q.year~=p.year or q.expires_year~=p.expires_year
        or type(c)~="table" or type(c.societies)~="table"
        or type(q.actors)~="table" or type(q.actors[1])~="table"
        or q.actors[1].kind~="society" or q.actors[1].id~=p.society_id
        or q.actors[1].region_id~=nil then return end
    for k in pairs(q.actors) do if k~=1 then return end end
    local actor
    for _,v in ipairs(c.societies) do
        if type(v)=="table" and v.id==p.society_id then
            if actor then return end
            actor=v
        end
    end
    local facts=q.facts
    if not actor or actor.extinct or actor.k2_community
        or not finite(actor.population) or actor.population<=0
        or not int(actor.tech_level) or actor.tech_level>#CivicTech.list
        or not nonnegative(actor.knowledge) or type(facts)~="table"
        or facts.knowledge~=actor.knowledge or facts.technology_level~=actor.tech_level then return end
    return actor,p,y
end

-- This is the present stock, not the annual develop() accumulator, which
-- follows the ordinary year's mining, population and project calculations.
local function current_materials(w,society)
    local p=w.planet
    local regions=type(p)=="table" and type(p.map)=="table" and p.map.regions
    local settlements=w.civilization.settlements
    if type(regions)~="table" or type(settlements)~="table" then return end
    local owners,occupied,total,count={},{},0,0
    for _,town in ipairs(settlements) do
        if type(town)~="table" then return end
        local own=town.civilization_id==society
        if id(town.id) then
            local earlier=owners[town.id]
            if earlier~=nil and (own or earlier) then return end
            owners[town.id]=own
        elseif own then return end
        if own then
            if not nonnegative(town.population) then return end
            if town.population>0 then
                local rid=town.region_id
                local region=int(rid) and rid>0 and regions[rid]
                if type(region)~="table" or region.id~=rid or occupied[rid]
                    or not nonnegative(town.materials) then return end
                occupied[rid]=true
                total,count=total+town.materials,count+1
            end
        end
    end
    if count>0 and finite(total) then return total end
end

function M.read(w,q)
    local v,p,year=live_actor(w,q)
    if not v then return end
    local materials=current_materials(w,v.id)
    if materials==nil then return end
    local result={model=M.MODEL,event_id=p.id,society_id=v.id,year=year}
    local tech=CivicTech.next(v)
    if not tech then
        if v.tech_level==#CivicTech.list then result.status="no_next";return result end
        return
    end
    local technology,name=CivicTech.native_outcome(v,tech)
    if not id(tech.id) or not id(technology) or not id(name)
        or not nonnegative(tech.knowledge) or not nonnegative(tech.materials) then return end
    result.technology={id=technology,name=name,base_id=tech.id}
    result.current={knowledge=v.knowledge,materials=materials}
    result.required={knowledge=tech.knowledge,materials=tech.materials}
    local current,need=result.current,result.required
    result.missing={knowledge=math.max(0,need.knowledge-current.knowledge),materials=math.max(0,need.materials-current.materials)}
    local lacks_k,lacks_m=result.missing.knowledge>0,result.missing.materials>0
    result.status=lacks_m and (lacks_k and "both" or "materials")
        or (lacks_k and "knowledge" or "thresholds_met")
    return result
end

local notes={
    both="Не хватает материалов и знаний.",
    materials="Не хватает материалов.",
    knowledge="Не хватает знаний.",
    thresholds_met="Сейчас оба порога достигнуты. Проверка при ходе.",
}
local function amount(n)
    return (("%.2f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function shown(current,need)
    local have,target=amount(current),amount(need)
    -- Avoid a rounded figure falsely reading as already meeting the threshold.
    if current<need and have==target then return "<"..target end
    if current>0 and have=="0" then return "<0,01" end
    return have
end
function M.lines(result)
    if type(result)~="table" or result.model~=M.MODEL then return end
    if result.status=="no_next" then return {title="В этой ветке нет следующей технологии."} end
    local note=notes[result.status]
    if not note then return end
    local current,need=result.current,result.required
    return {
        title="Ближайшая: "..result.technology.name,
        stocks=("Сейчас: знания %s/%s · материалы %s/%s"):format(shown(current.knowledge,need.knowledge),amount(need.knowledge),
            shown(current.materials,need.materials),amount(need.materials)),
        note=note,
    }
end

return M
