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

local missed={conditions_changed=true,expired=true,lost_endpoint=true,war=true,hostility=true}

function M.read(e,entries)
    if type(e)~="table" then return end
    local d,m=data(e)
    if not d then return end
    if e.kind=="passage_unused" and d.mode=="materials" and d.field==nil and missed[m.reason] then
        return {title="Заказ без поставки",body="Назначенная поставка по договору не состоялась."}
    elseif e.kind=="passage_traded" or e.kind=="passage_trained" then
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

local function kept(entries,item)
    if not (type(entries)=="table" and type(item)=="table" and id(item.ref)) then return end
    local exact
    for _,x in ipairs(entries) do
        if type(x)=="table" and (x.id==item.id or x.ref==item.ref) then
            if exact or x~=item then return end
            exact=true
        end
    end
    return exact
end

-- The archive can discuss one executed or missed order only when the
-- independently saved order matches it. Signing, scheduling and work never
-- stand for each other. Use no live stocks, current political state or names.
function M.order_scene(w,e,entries,result)
    if not (type(w)=="table" and type(w.meta)=="table" and int(w.meta.year,1) and type(result)=="table" and kept(entries,e)
        and int(e.year,1) and e.year<=w.meta.year and (e.kind=="passage_traded" or e.kind=="passage_unused")) then return end
    local d,m=data(e)
    if not (d and d.mode=="materials" and d.field==nil) then return end
    local success=e.kind=="passage_traded"
    local paid=success and fulfilled(e,d,m)
    if success and not paid or not success and not missed[m.reason] then return end
    local signed=signature(entries,e,d)
    local prior=kept(entries,signed) and M.project_pair(signed,entries)
    if not prior then return end
    local planned,outcome
    local raw=require("scripts.passage_contracts").journal(w)
    for _,x in ipairs(raw) do
        if type(x)~="table" then return end
        local a=type(x.data)=="table" and x.data
        if x.ref==d.id.."/passage_planned/"..(e.year-1)
            or a and a.id==d.id and x.kind=="passage_planned" and x.year==e.year-1 then
            if planned or not (a and same_contract(x,a,e,d) and a.project==d.project
                and x.kind=="passage_planned" and a.phase==x.kind and x.year==e.year-1
                and x.year>=signed.year and x.civilization_id==e.society_id
                and x.ref==d.id.."/passage_planned/"..x.year
                and type(a.measure)=="table" and a.measure.year==e.year
                and positive(a.measure.amount) and positive(a.measure.price)) then return end
            planned=a.measure
        elseif x.ref==e.ref or a and a.id==d.id and x.year==e.year
            and (x.kind=="passage_traded" or x.kind=="passage_unused" or x.kind=="passage_trained") then
            local v=a and a.measure
            if outcome or not (a and same_contract(x,a,e,d) and a.project==d.project
                and x.kind==e.kind and a.phase==x.kind and x.year==e.year and x.ref==e.ref
                and x.civilization_id==e.society_id and type(v)=="table") then return end
            if success then
                local r=fulfilled(e,a,v)
                if not (r and equal(v.price,m.price) and equal(v.amount,m.amount)
                    and equal(v.posting.from_before,m.posting.from_before)
                    and equal(v.posting.to_before,m.posting.to_before)) then return end
            elseif v.reason~=m.reason then return end
            outcome=true
        end
    end
    if not (planned and outcome) or success and (m.amount>planned.amount+1e-8 or not equal(m.price,planned.price)) then return end
    if success then
        return {contract=signed,body="От соседей пришли материалы. Не только право на будущую поставку: этот заказ выполнили, и запас посёлка вырос. За доставленный груз заплатили из казны общества.",
            record_note=paid.legacy_facts}
    end
    local previous
    for _,x in ipairs(entries) do
        if type(x)=="table" and x.kind=="passage_traded" then
            local a,v=data(x)
            if a and same_contract(x,a,e,d) and x.id<e.id and x.year<e.year and fulfilled(x,a,v)
                and signature(entries,x,a)==signed then
                if not kept(entries,x) or previous and previous.year==x.year then return end
                if not previous or previous.year<x.year then previous=x end
            end
        end
    end
    if previous then
        local body="Соседи уже доставляли материалы по этому договору. Посёлок сделал новый заказ, но на этот раз груз на склад не пришёл."
        return {contract=signed,previous_delivery=previous,body=body}
    end
    return {contract=signed,body="Две работы по обмену дали посёлку право заказать материалы у соседей. Заказ назначили, но в год исполнения материалы по нему так и не пришли."}
end

-- Full accounting is possible only between two retained endpoints of the
-- same append-only FIFO. The public Chronicle does not keep scheduled orders.
local function expiry_measure(a,b,depth)
    if a==b then return true end
    if depth<1 or type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not expiry_measure(v,b[k],depth-1) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function expiry_same(x,a,e,d)
    return type(x)=="table" and type(a)=="table" and same_contract(x,a,e,d)
        and a.project==d.project and x.ref==d.id.."/"..x.kind.."/"..x.year
        and a.phase==x.kind and x.civilization_id==e.society_id and type(a.measure)=="table"
end
local expiry_fallback="Срок договора истёк."
local durations={
    schools={"Соседи приняли исследователей один раз.","Соседи дважды приняли исследователей.",
        "Соседи трижды приняли исследователей."},
    materials={"По договору пришла одна поставка.","По договору пришли две поставки.",
        "По договору пришли три поставки."}
}
local function expiry_account(w,e,d,entries,visits)
    if not (w.meta and int(w.meta.year,e.year) and kept(entries,e) and durations[d.mode]
        and (d.mode=="schools" and fields[d.field] or d.mode=="materials" and d.field==nil)) then return end
    local prefix=d.id.."/"
    local function belongs(x,a)
        return type(x.ref)=="string" and x.ref:sub(1,#prefix)==prefix
            or type(a)=="table" and (a.project==d.project or a.id==d.id)
    end
    local public={}
    for _,x in ipairs(entries) do
        if type(x)=="table" and x.source=="passage" and belongs(x,x.data) then
            local a=data(x)
            if not (a and same_contract(x,a,e,d) and kept(entries,x) and not public[x.ref]) then return end
            public[x.ref]=x
        end
    end
    local rows=require("scripts.passage_contracts").journal(w)
    local n=#rows
    if n<2 or n>96 then return end
    -- Fail closed on holes and non-array data, not just ipairs' prefix.
    for i in pairs(rows) do if not int(i,1) or i>n then return end end
    local signed,ended,active,plan_count,paid_count,last,prev=nil,nil,nil,0,0,nil,-1
    for i=1,n do
        local x=rows[i]
        if not (type(x)=="table" and int(x.year,0) and x.year>=prev and x.year<=w.meta.year) then return end
        prev=x.year
        local a=x.data
        if belongs(x,a) then
            if ended or not id(x.kind) or not expiry_same(x,a,e,d) then return end
            local k,m,canon=x.kind,a.measure,public[x.ref]
            if k~="passage_planned" then
                if not (canon and canon.kind==k and canon.year==x.year
                    and expiry_measure(canon.data.measure,m,3)) then return end
                public[x.ref]=nil
            elseif canon then return end
            if k=="passage_signed" then
                if signed or m.until_year~=e.year or x.year>=e.year or not M.project_pair(canon,entries) then return end
                signed=canon
            elseif not signed or x.year<signed.year or x.year>e.year then return
            elseif k=="passage_planned" then
                if active or m.year~=x.year+1 or m.year>e.year or not positive(m.price)
                    or d.mode=="materials" and not positive(m.amount) then return end
                active=m
                plan_count=plan_count+1
            elseif k=="passage_ended" then
                if active or canon~=e or x.year~=e.year or m.reason~="expired" then return end
                ended=true
            else
                if not active or active.year~=x.year then return end
                if k=="passage_unused" then
                    if not missed[m.reason] then return end
                elseif fulfilled(canon,a,m) and (d.mode=="materials" and equal(m.price,active.price) and m.amount<=active.amount+1e-8
                    or d.mode=="schools" and equal(m.guest_paid,active.price)) then
                    paid_count,last=paid_count+1,x.year
                    if visits then
                        visits.first=visits.first or x.year
                        visits.work=visits.work+m.work
                        visits.guest=visits.guest+m.guest_paid
                        visits.host=visits.host+m.host_paid
                    end
                else return end
                active=nil
            end
        end
    end
    if not ended or next(public) then return end
    return plan_count,paid_count,last
end

-- Measure the complete series, not the most recent visit repeated N times.
-- Use these totals only if both endpoints and every order and receipt
-- between them survived in the two bounded journals.
function M.expired_visit_totals(w,e)
    local d,m=data(e)
    local entries=type(w)=="table" and type(w.chronicle)=="table" and w.chronicle.entries
    if not (entries and d and e.kind=="passage_ended" and m.reason=="expired" and d.mode=="schools") then return end
    local v={work=0,guest=0,host=0}
    local _,paid,last=expiry_account(w,e,d,entries,v)
    if paid and paid>=2 and positive(v.work) and positive(v.guest) and positive(v.host) then
        v.count,v.last=paid,last
        return v
    end
end

function M.expiry_prose(w,e)
    local m=type(e.data)=="table" and e.data.measure
    if not (e.source=="passage" and e.kind=="passage_ended" and type(m)=="table" and m.reason=="expired") then return end
    local d=data(e)
    local entries=type(w)=="table" and type(w.chronicle)=="table" and w.chronicle.entries
    if not (d and entries) then return expiry_fallback end
    local plans,paid,last=expiry_account(w,e,d,entries)
    if plans==0 then
        return d.mode=="materials" and "Посёлок получил право заказать материалы у соседей. Срок прошёл, а ни одного заказа так и не назначили."
            or "Соседи могли принять исследователей. Срок прошёл, а ни одного занятия так и не назначили."
    end
    local first=durations[d.mode] and durations[d.mode][paid or 0]
    if first and last==e.year then
        if d.mode=="schools" then
            return paid==1 and "Соседи приняли исследователей в последний год договора. Потом срок истёк."
                or first.." Последнее занятие прошло в год, когда истёк договор."
        end
        return paid==1 and "Единственная поставка пришла в последний год договора. Потом срок истёк."
            or first.." Последняя пришла в год, когда истёк договор."
    end
    return first and first.." Срок договора истёк." or expiry_fallback
end

return M
