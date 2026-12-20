-- Historical result of a real paid order or visit. No current town, stock,
-- relation or active route is consulted: those can all change later.
local M={}
local ProjectResult=require "scripts.chronicle_project_result"
local fields={energy="энергетике",biology="биологии",engineering="инженерии",information="информационным системам"}
local function id(v) return type(v)=="string" and v~="" end
local function int(v,lo)
    return type(v)=="number" and v>=lo and v<math.huge and v%1==0
end
local function nonnegative(v)
    return type(v)=="number" and v>=0 and v<math.huge
end
local function positive(v) return nonnegative(v) and v>0 end
local function equal(a,b)
    return nonnegative(a) and nonnegative(b) and math.abs(a-b)<1e-8
end
local function label(v)
    if v<.000005 then return "менее 0,00001" end
    return (("%.5f"):format(v):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function data(e)
    local d=type(e)=="table" and e.data
    if not (type(d)=="table" and e.source=="passage" and d.phase==e.kind
        and int(e.id,1) and int(e.year,0) and int(e.region_id,1)
        and id(d.project) and d.id=="passage/"..d.project
        and id(d.town) and id(d.other) and d.town~=d.other
        and id(d.actor) and id(d.partner) and d.actor~=d.partner and e.society_id==d.actor
        and int(d.destination,1) and d.destination~=e.region_id
        and e.ref==d.id.."/"..d.phase.."/"..e.year and type(d.measure)=="table") then return end
    return d,d.measure
end
local function same_contract(x,a,e,d)
    return a.id==d.id and a.mode==d.mode and a.field==d.field and a.town==d.town
        and a.other==d.other and a.actor==d.actor and a.partner==d.partner and a.destination==d.destination
        and x.region_id==e.region_id
end

local function signature(entries,e,d)
    if type(entries)~="table" then return end
    local source
    for _,x in ipairs(entries) do
        if type(x)=="table" and x.kind=="passage_signed" then
            local a,m=data(x)
            if a and same_contract(x,a,e,d) and x.id<e.id and x.year<e.year
                and int(m.until_year,1) and m.until_year>=e.year then
                if source then return end -- an ambiguous source is not a link
                source=x
            end
        end
    end
    return source
end
local function fulfilled(e,d,m)
    if e.kind=="passage_traded" and d.mode=="materials" and positive(m.amount) and positive(m.price) then
        local p=m.posting
        if not (type(p)=="table" and p.from==d.other and p.to==d.town
            and p.from_region==d.destination and p.to_region==e.region_id
            and nonnegative(p.from_before) and nonnegative(p.from_after) and nonnegative(p.to_before)
            and nonnegative(p.to_after) and equal(p.from_before,p.from_after+m.amount)
            and equal(p.to_after,p.to_before+m.amount)) then return end
        return {title="Договор принёс материалы",
            legacy_consequence="в поселение пришли материалы",
            legacy_facts=("ПО ЗАПИСИ  ·  МАТЕРИАЛЫ %s ЕД.  ·  ИЗ КАЗНЫ %s"):
                format(label(m.amount),label(m.price)),
            body=("Поставка по договору пришла из региона %d в регион %d. Запас получателя вырос на %s ед. материалов. За заказ его общество заплатило %s из казны."):
                format(d.destination,e.region_id,label(m.amount),label(m.price))}
    elseif e.kind=="passage_trained" and d.mode=="schools" and fields[d.field] and d.field==m.field
        and positive(m.work) and positive(m.guest_paid) and positive(m.host_paid) then
        return {title="Договор дал доступ к обучению",
            legacy_consequence="жители поселения получили от соседей знания по "..fields[d.field],
            legacy_facts=("ИССЛЕДОВАНИЯ +%s  ·  МАТЕРИАЛЫ: ГОСТИ %s, ХОЗЯЕВА %s"):
                format(label(m.work),label(m.guest_paid),label(m.host_paid)),
            body=("Поселение региона %d приняло исследователей из региона %d. Работа дала им %s очка исследований по %s. На неё ушло %s ед. материалов у гостей и %s у хозяев."):
                format(d.destination,e.region_id,label(m.work),fields[d.field],label(m.guest_paid),label(m.host_paid))}
    end
end

-- Read the first retained, verified use of these exact terms. A signed
-- right, a scheduled order and an executed receipt are distinct records.
local function execution(entries,e,d,until_year)
    if type(entries)~="table" then return end
    local expected=d.mode=="materials" and "passage_traded" or "passage_trained"
    local result
    for _,x in ipairs(entries) do
        if type(x)=="table" and x.kind==expected then
            local a,m=data(x)
            if a and same_contract(x,a,e,d) and x.id>e.id and x.year>e.year and x.year<=until_year
                and fulfilled(x,a,m) and (not result or x.year<result.year or x.year==result.year and x.id<result.id) then
                result=x
            end
        end
    end
    if not result or signature(entries,result,data(result))~=e then return end
    local count,signatures=0,0
    for _,x in ipairs(entries) do
        if type(x)=="table" then
            if x.id==result.id or x.ref==result.ref then count=count+1 end
            if x.id==e.id then signatures=signatures+1 end
        end
    end
    if count==1 and signatures==1 then return result end
end

-- The permit stores the exact finished project it spent, not just the
-- neighbouring town. Keep signing distinct from ordering and fulfilment.
function M.project_pair(event,entries)
    if type(event)~="table" or type(entries)~="table" or type(event.data)~="table" then return end
    local project_id=event.kind=="passage_signed" and event.data.project
        or event.kind=="strategic_finished" and event.data.family=="partnership" and event.data.id
    if not id(project_id) then return end
    local source,signed
    for _,x in ipairs(entries) do
        if type(x)=="table" and type(x.data)=="table" then
            if x.kind=="strategic_finished" and x.data.id==project_id then
                if source then return end
                source=x
            elseif x.kind=="passage_signed" and x.data.project==project_id then
                if signed then return end
                signed=x
            end
        end
    end
    if not (source and signed and (event==source or event==signed)) then return end
    local d,m=data(signed)
    local p=source.data
    local project=ProjectResult.read(source)
    if not (d and project and project.exchange_credential and source.id<signed.id
        and signed.year>=source.year and signed.year-source.year<=6
        and int(m.until_year,1) and m.until_year>signed.year
        and (d.mode=="materials" and d.field==nil or d.mode=="schools" and fields[d.field])
        and signed.region_id==source.region_id and d.destination==p.destination
        and d.town==p.town and d.other==p.other and d.actor==p.actor and d.partner==p.partner) then return end
    for _,x in ipairs(entries) do
        if type(x)=="table" then
            if x~=source and (x.id==source.id or x.ref==source.ref)
                or x~=signed and (x.id==signed.id or x.ref==signed.ref) then return end
        end
    end
    if event==source then return signed end
    return source
end

function M.read(e,entries)
    if type(e)~="table" or (e.kind~="passage_traded" and e.kind~="passage_trained" and e.kind~="passage_signed") then return end
    local d,m=data(e)
    if not d then return end
    if e.kind=="passage_traded" or e.kind=="passage_trained" then
        local proof=fulfilled(e,d,m)
        if proof then proof.contract=signature(entries,e,d) end
        return proof
    elseif e.kind=="passage_signed" and int(m.until_year,1) and m.until_year>e.year then
        local kind=d.mode=="materials" and "заказать материалы" or d.mode=="schools" and fields[d.field]
            and "провести занятия по "..fields[d.field]
        if kind then
            local paid=execution(entries,e,d,m.until_year)
            local sentence="На момент подписания работу ещё не назначили."
            if paid then sentence=sentence..(paid.kind=="passage_traded" and " Позже по этому договору пришла поставка."
                or " Позже по этому договору прошли занятия.") end
            return {title=d.mode=="materials" and "Договор на поставки" or "Договор об обучении",execution=paid,
                body=("Поселение региона %d получило право %s в регионе %d до %d года. %s"):
                    format(e.region_id,kind,d.destination,m.until_year,sentence)}
        end
    end
end
return M
