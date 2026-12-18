-- Read-only technical adapter. The live game does not call it.
-- Future transaction owner must supply actor work at resolution and persist
-- it in the same commit, never synthesize it by reading an older Chronicle.
local Catalog=require "scripts.house_duty_catalog"
local Kin=require "scripts.figure_kin_story"
local Passage=require "scripts.chronicle_passage_result"
local Arrival=require "scripts.civic_arrival"
local Projects=require "scripts.chronicle_project_result"
local M={VERSION=1}
local function defined(s) return type(s)=="string" and s~="" end
local function int(n) return type(n)=="number" and n<math.huge and n>=1 and n%1==0 end

local function endpoint(town,society,region)
    if defined(town) and int(region) then return {kind="settlement",id=town,society_id=society,region_id=region} end
end
local function scope(town,society,region,other,partner,destination,source,id,ref,year)
    return {owner=endpoint(town,society,region),counterparty=endpoint(other,partner,destination),
        documented_by={source=source,id=id,ref=ref,year=year}}
end

local function live_town(w,town,society,region)
    for _,v in ipairs(w.civilization and w.civilization.settlements or {}) do
        if v.id==town and v.civilization_id==society and v.region_id==region and v.population>0 then return v end
    end
end
local function living(w,a)
    local year=w.meta and w.meta.year
    if not int(year) or not live_town(w,a.town,a.society,a.region) then return end
    local figures=w.civilization.figures
    local match,index,p
    for _,line in ipairs(figures and figures.lines or {}) do
        if line.id==a.house and line.founding and line.settlement_id==a.town
            and line.society_id==a.society and not line.untraced then
            local known=Kin.links(line,year)
            for i=1,#line.people do
                local x=known(i)
                if x and x.id==a.person and x.status=="resident" and x.adult_year<=year and not x.death_year then
                    if match then return end
                    match,index,p=line,i,x
                end
            end
        end
    end
    return match,index,p
end

-- Construct a new appointment only for the explicit named variant of an
-- already validated existing command. Not an appointment merely by residence.
function M.appointment(w,selection)
    local a=selection
    local f=type(a)=="table" and Catalog[a.family]
    if not f or f.state~="institutional_evidence" or a.command~="appoint_explicitly"
        or not defined(a.command_id) or not defined(a.action_id) or not defined(a.person)
        or not defined(a.house) or not int(a.region) or not living(w,a) then return end
    local side=a.side or "requester"
    if side~="requester" and (side~="counterparty" or a.family=="craft") then return end
    return {version=M.VERSION,family=a.family,role=f.role,side=side,command_id=a.command_id,
        action_id=a.action_id,house=a.house,person=a.person,town=a.town,society=a.society,
        region=a.region,appointed=w.meta.year}
end

-- Institutional receipts can be valid without any personal participant.
-- Region and settlement identity must come from the receipt, never today's town.
function M.fact(family,e,entries)
    local f=Catalog[family]
    if not f or type(e)~="table" or not int(e.id) then return end
    if family=="community_aid" then
        local r=Arrival.read(e)
        if not r then return end
        local x=r.event
        return {id=e.id,ref=e.ref,action_id=r.id,family=family,region=e.region_id,
            year=e.year,town=x.other,society=e.society_id,partner=x.before.society,
            destination=x.region,other=x.actor,scope=scope(x.other,e.society_id,e.region_id,
                x.actor,x.before.society,x.region,e.source,e.id,e.ref,e.year)}
    end
    if f.state~="institutional_evidence" or e.kind~=f.kind then return end
    local d=e.data
    if type(d)~="table" or not defined(d.id) or not defined(d.town) or not defined(d.actor)
        or not defined(e.ref) or not int(e.year) or not int(e.region_id) then return end
    local underlying
    if f.entity=="strategy" and d.family==f.mode then underlying=Projects.read(e,entries)
    elseif f.entity=="passage" and d.mode==f.mode then underlying=Passage.read(e,entries) end
    if not underlying or family=="cargo" and not underlying.contract then return end
    return {id=e.id,ref=e.ref,action_id=d.id,family=family,region=e.region_id,
        year=e.year,town=d.town,society=d.actor,partner=d.partner,destination=d.destination,other=d.other,
        scope=scope(d.town,d.actor,e.region_id,d.other,d.partner,d.destination,e.source,e.id,e.ref,e.year)}
end

-- Normal mode keeps this in its current result, not a durable Chronicle
-- event. It proves federal/communal permission was renegotiated; it neither
-- proves any later movement, nor identifies a bridge or the host society.
function M.community_fact(receipt)
    local r=receipt
    local x=type(r)=="table" and r.event
    if not (type(x)=="table" and r.version==1 and r.model=="eon:normal-situation-turn-v1"
        and r.status=="acted" and defined(r.id) and int(r.year) and int(r.region)
        and x.actor==r.actor and x.region==r.region and x.year==r.year and x.action=="negotiate"
        and x.result=="passage_reopened" and x.other~=x.actor and defined(x.other)
        and int(x.other_region) and x.other_region~=x.region and type(x.cost)=="number"
        and math.abs(x.cost-.20)<1e-10 and x.delivered==nil) then return end
    local a,b=x.before,x.after
    if not (type(a)=="table" and type(b)=="table" and a.id==r.actor and b.id==r.actor
        and a.region==r.region and b.region==r.region and a.society==b.society and defined(a.society)
        and type(a.materials)=="number" and type(b.materials)=="number"
        and math.abs(a.materials-b.materials-x.cost)<1e-10) then return end
    return {ref=r.id,action_id=r.id,family="crossing",year=r.year,region=r.region,town=r.actor,society=a.society,
        other=x.other,destination=x.other_region,price=x.cost,scope=scope(r.actor,a.society,r.region,
            x.other,nil,x.other_region,"community_receipt",r.id,r.id,r.year)}
end

local function scope_matches(a,f)
    if a.side=="counterparty" then
        return f.other==a.town and f.partner==a.society and f.destination==a.region
    end
    return a.side=="requester" and f.town==a.town and f.society==a.society and f.region==a.region
end

-- 'work' is a receipt emitted by a future, explicitly approved transaction
-- adapter after real work, not an offer flag or an inferred known resident.
-- Future resolver calls this from a verified paid work/accepted agreement
-- branch, passing its own current command ID (not the original UI request).
function M.execution(w,a,receipt,resolved_command,entries)
    if type(a)~="table" or a.version~=M.VERSION or not defined(resolved_command)
        or a.command_id~=resolved_command or not living(w,a) then return end
    local f=M.fact(a.family,receipt,entries)
    if not f or f.year~=w.meta.year or not scope_matches(a,f) or f.action_id~=a.action_id then return end
    return {version=M.VERSION,stage="executed",command_id=resolved_command,role=a.role,side=a.side,
        house=a.house,person=a.person,town=a.town,society=a.society,region=a.region,
        year=f.year,receipt_ref=f.ref}
end

function M.completed(a,e,work,entries)
    if type(a)~="table" or a.version~=M.VERSION or type(work)~="table" or work.version~=M.VERSION
        or work.stage~="executed" or work.command_id~=a.command_id or work.role~=a.role or work.side~=a.side
        or work.house~=a.house or work.person~=a.person or work.town~=a.town
        or work.society~=a.society or work.region~=a.region then return end
    local f=M.fact(a.family,e,entries)
    if not f or not int(a.appointed) or f.year<a.appointed or f.action_id~=a.action_id
        or work.year~=f.year or work.receipt_ref~=f.ref or not scope_matches(a,f) then return end
    return {version=M.VERSION,fact=f,scope=f.scope,role=a.role,side=a.side,house=a.house,first=a.person,holder=a.person,
        town=a.town,society=a.society,region=a.region,since=f.year}
end

-- Confirms a proposed handover; does not execute one, change permissions, or
-- imply an inheritance solely from death. Caller must check current ability
-- to perform this specific job through the unchanged game command facade.
function M.handoff(w,a,intent,scope_open)
    if type(a)~="table" or a.version~=M.VERSION or type(a.fact)~="table"
        or type(intent)~="table" or intent.command~="handoff_explicitly"
        or intent.from~=a.holder or not defined(intent.to) or intent.to==intent.from
        or type(scope_open)~="function" or scope_open(w,a)~=true then return end
    local from,fi=living(w,{house=a.house,person=a.holder,town=a.town,society=a.society,region=a.region})
    local to,ti=living(w,{house=a.house,person=intent.to,town=a.town,society=a.society,region=a.region})
    if not from or from~=to or w.meta.year<a.since then return end
    local _,parent_of=Kin.links(from,w.meta.year)
    if parent_of(ti)~=fi then return end
    local transferred={};for k,v in pairs(a) do transferred[k]=v end
    transferred.previous,transferred.holder,transferred.since=a.holder,intent.to,w.meta.year
    return transferred
end
return M
