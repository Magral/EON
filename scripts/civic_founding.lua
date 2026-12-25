-- A committed civic founding decorates an existing native entry. A quote,
-- a nearby event, or a Book-local sequence is never historical evidence.
local Rules=require "scripts.situation_rule_catalog"
local M={MODEL="eon:civic-founding-v1",TURN="eon:normal-situation-turn-v1"}
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function positive_id(n) return finite(n) and n>=1 and n%1==0 end
local function id(s) return type(s)=="string" and s~="" end
local function near(a,b) return math.abs(a-b)<1e-10 end
local function copy(t)
    if type(t)~="table" then return t end
    local out={} for k,v in pairs(t) do out[k]=copy(v) end; return out
end
local function stock(t)
    if type(t)~="table" or not finite(t.population) or t.population<0 or not finite(t.food) or t.food<0
        or not finite(t.materials) or t.materials<0 then return end
    local result={population=t.population,food=t.food,materials=t.materials}
    if type(t.hunger)=="boolean" then result.hunger=t.hunger end
    return result
end

function M.ticket(q,command,key)
    return {version=1,model=M.MODEL,quote_id=q.id,actor=q.actor,source_region_id=q.region,
        authorization=command=="delegate" and "delegated" or "selected",action_key=key}
end

function M.shortage(raw,event,ticket)
    local a,b,z=event.before,event.after,event.destination
    if raw.kind~="settlement" or raw.detail~="resettlement" or event.action~="resettle" or event.result~="moved"
        or not (a and b and z) or event.actor~=ticket.actor or event.region~=ticket.source_region_id
        or raw.region_id~=event.other_region or raw.year~=event.year or event.other~=z.id
        or a.id~=event.actor or b.id~=event.actor or a.region~=event.region or b.region~=event.region
        or z.region~=event.other_region or a.society~=raw.civilization_id
        or b.society~=raw.civilization_id or z.society~=raw.civilization_id or z.population~=event.moved then return end
    ticket.destination_id=z.id
    ticket.movement={before=stock(a),after=stock(b),founded=stock(z),paid=event.cost}
    return ticket
end

local function validate(entry,raw)
    if type(entry)~="table" or entry.kind~="settlement" or entry.source~="civilization"
        or not (positive_id(entry.region_id) and positive_id(entry.year) and id(entry.society_id))
        or type(raw)~="table" or raw.model~=M.MODEL or raw.version~=1
        or (raw.authorization~="delegated" and raw.authorization~="selected")
        or not id(raw.actor) or not id(raw.destination_id) or raw.actor==raw.destination_id
        or not positive_id(raw.source_region_id) or raw.source_region_id==entry.region_id or not id(raw.quote_id) then return end
    local digest,year,region=raw.quote_id:match("^eon:normal%-situation%-turn%-v1:([a-f0-9]+):(%d+):(%d+)$")
    if not digest or #digest~=8 or tonumber(year)~=entry.year or tonumber(region)~=raw.source_region_id then return end

    local c={model=M.MODEL,version=1,quote_id=raw.quote_id,actor=raw.actor,source_region_id=raw.source_region_id,
        destination_id=raw.destination_id,authorization=raw.authorization,action_key=raw.action_key}
    local before,after,founded,paid,kind,rule
    if entry.detail=="expansion" then
        local proof=Rules.observation(entry)
        if raw.action_key~="site:"..entry.region_id or raw.movement~=nil or not proof or proof.rule_id~="settlement_expansion"
            or proof.actors[1].id~=raw.actor or proof.actors[1].region_id~=raw.source_region_id
            or proof.actors[2].id~=raw.destination_id then return end
        before,after,founded,paid=proof.before.source,proof.after.source,proof.after.founded,proof.costs[1].amount
        kind,rule="expand","settlement_expansion"
    elseif entry.detail=="resettlement" then
        local m=raw.movement
        local key=table.concat({"resettle",raw.actor,entry.region_id,"-","-","-"},"/")
        if raw.action_key~=key or type(m)~="table" or not finite(m.paid) or m.paid<=0 then return end
        before,after,founded,paid=stock(m.before),stock(m.after),stock(m.founded),m.paid
        if not (before and after and founded and before.hunger==true and positive_id(founded.population)
            and founded.population>=2 and founded.population==math.floor(before.population*.24)
            and near(before.population-after.population,founded.population) and near(before.food-after.food,founded.food)
            and near(before.materials-after.materials,paid) and founded.materials==0) then return end
        c.movement={before=before,after=after,founded=founded,paid=paid}
        kind,rule="resettle","community_shortage_response"
    else return end
    return c,{before=before,after=after,founded=founded,paid=paid,kind=kind,rule=rule}
end

-- Never part of the original event signature. Normalizing a committed raw
-- row copies its evidence; the canonical archive ID is assigned as usual.
function M.normalize(entry,raw)
    local c=validate(entry,raw)
    return c
end

function M.read(entry)
    local c,f=validate(entry,type(entry)=="table" and entry.civic)
    if not c or not positive_id(entry.id) then return end
    local before,after=copy(f.before),copy(f.after)
    before.id,before.region=c.actor,c.source_region_id
    after.id,after.region=c.actor,c.source_region_id
    return {model=M.TURN,version=1,id=c.quote_id,year=entry.year,region=c.source_region_id,
        actor=c.actor,society_id=entry.society_id,status="acted",rule_id=f.rule,authorization=c.authorization,
        command=c.authorization=="delegated" and "delegate" or c.action_key,action_key=c.action_key,
        event={id=entry.id,year=entry.year,action=f.kind,result=f.kind=="resettle" and "moved" or "founded",
            actor=c.actor,region=c.source_region_id,other=c.destination_id,other_region=entry.region_id,
            moved=f.founded.population,provisions=f.founded.food,cost=f.paid,material_arrival=f.founded.materials,
            before=before,after=after}}
end
return M
