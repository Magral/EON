-- An archived arrival is a confirmed transaction into an existing town,
-- not a founding, an offer, or a later read of that town's current stock.
local M={MODEL="eon:civic-arrival-v1",KIND="civic_arrival"}
local TURN="eon:normal-situation-turn-v1"
local function id(n) return type(n)=="string" and n~="" end
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function ordinal(n) return finite(n) and n>0 and n%1==0 end
local function near(a,b) return math.abs(a-b)<1e-10 end
local function stock(t)
    if type(t)~="table" or not finite(t.population) or t.population<0 or not finite(t.food) or t.food<0
        or not finite(t.materials) or t.materials<0 or not id(t.id) or not ordinal(t.region) or not id(t.society) then return end
    local out={id=t.id,region=t.region,society=t.society,population=t.population,food=t.food,materials=t.materials}
    if type(t.hunger)=="boolean" then out.hunger=t.hunger end
    return out
end
local function same_site(a,b) return a.id==b.id and a.region==b.region and a.society==b.society end

local function proof(entry)
    if type(entry)~="table" or entry.source~="civilization" or entry.kind~=M.KIND or entry.detail~=M.KIND
        or not ordinal(entry.year) or not ordinal(entry.region_id) or not id(entry.society_id) then return end
    local x=entry.arrival
    if type(x)~="table" or x.version~=1 or x.model~=M.MODEL or not id(x.quote_id) or entry.ref~=x.quote_id
        or (x.authorization~="selected" and x.authorization~="delegated")
        or not ordinal(x.moved) or x.moved<2 or not finite(x.paid) or x.paid<=0 then return end
    local a,b,h,z=stock(x.source_before),stock(x.source_after),stock(x.host_before),stock(x.host_after)
    if not (a and b and h and z and same_site(a,b) and same_site(h,z) and a.society==h.society
        and a.society==entry.society_id and a.id~=h.id and a.region~=h.region and h.region==entry.region_id
        and a.hunger==true and h.population>0 and x.moved==math.floor(a.population*.24)
        and near(a.population-b.population,x.moved) and near(z.population-h.population,x.moved)
        and near(a.materials-b.materials,x.paid) and a.food==b.food and h.food==z.food
        and h.materials==z.materials) then return end
    local key=table.concat({"receive",a.id,h.region,"-","-",h.id},"/")
    if x.action_key~=key then return end
    local digest,year,region=x.quote_id:match("^eon:normal%-situation%-turn%-v1:([a-f0-9]+):(%d+):(%d+)$")
    if not digest or #digest~=8 or tonumber(year)~=entry.year or tonumber(region)~=a.region then return end
    return {version=1,model=M.MODEL,quote_id=x.quote_id,authorization=x.authorization,action_key=key,
        moved=x.moved,paid=x.paid,source_before=a,source_after=b,host_before=h,host_after=z}
end

function M.capture(quote,command,key,event)
    if type(event)~="table" or event.action~="receive" or event.result~="moved" or (command~="delegate" and command~=key)
        or type(quote)~="table" or quote.model~=TURN or quote.actor~=event.actor or quote.region~=event.region
        or quote.year~=event.year or type(quote.actions)~="table" then return end
    local choice
    for _,a in ipairs(quote.actions) do
        if type(a)=="table" and a.key==key and a.kind=="receive" then choice=a;break end
    end
    if not choice or choice.region~=event.other_region or choice.to~=event.other or choice.from~=event.actor
        or not (type(event.host_before)=="table" and type(event.destination)=="table" and event.destination.id==event.other
            and event.destination.region==event.other_region and type(event.before)=="table" and event.before.id==event.actor
            and event.before.region==event.region) then return end
    local result={source="civilization",kind=M.KIND,detail=M.KIND,year=event.year,ref=quote.id,region_id=event.other_region,
        society_id=event.destination.society,species_id="",
        title="Поселение приняло переселенцев",
        arrival={version=1,model=M.MODEL,quote_id=quote.id,authorization=command=="delegate" and "delegated" or "selected",
            action_key=key,moved=event.moved,paid=event.cost,source_before=event.before,source_after=event.after,
            host_before=event.host_before,host_after=event.destination}}
    result.arrival=proof(result)
    if result.arrival then return result end
end

function M.read(entry)
    local p=proof(entry)
    if not p or not ordinal(entry.id) then return end
    return {version=1,model=TURN,id=p.quote_id,year=entry.year,region=p.source_before.region,actor=p.source_before.id,
        society_id=entry.society_id,status="acted",rule_id="community_shortage_response",authorization=p.authorization,
        command=p.authorization=="delegated" and "delegate" or p.action_key,action_key=p.action_key,
        event={id=entry.id,year=entry.year,action="receive",result="moved",actor=p.source_before.id,region=p.source_before.region,
            other=p.host_before.id,other_region=p.host_before.region,moved=p.moved,cost=p.paid,
            before=p.source_before,after=p.source_after,host_before=p.host_before,host_after=p.host_after}}
end
return M
