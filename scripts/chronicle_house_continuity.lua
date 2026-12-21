-- Completed chapters can remember who continued a paid duty. A signer,
-- kinship by itself, or a later appointment is not evidence of this work.
local House=require "scripts.house_duties"
local Handoff=require "scripts.figure_handoff_evidence"
local Projects=require "scripts.strategic_projects"
local M={}
local function near(a,b)
    return type(a)=="number" and type(b)=="number" and math.abs(a-b)<1e-8
end
local function amount(n)
    if n<.00005 then return "менее 0,0001" end
    return (("%.4f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function exact(entries,e,project,stage)
    local found
    for _,x in ipairs(entries) do
        if type(x)=="table" and (x.id==e.id or x.ref==e.ref
            or x.kind==e.kind and type(x.data)=="table" and x.data.id==project
                and (not stage or x.data.completed==stage)) then
            if found or x~=e then return end
            found=true
        end
    end
    return found
end
local function relation(m,n)
    for _,k in ipairs({"tension","attitude"}) do
        local low,high=m[k.."_before"],m[k.."_after"]
        local from,to=n[k.."_before"],n[k.."_after"]
        if low==from and high==to and type(low)=="number" and type(high)=="number"
            and low>=0 and low<=1 and high>=0 and high<=1 then
            if k=="tension" and high<low then return "К концу работы напряжение между обществами спало." end
            if k=="attitude" and high>low then return "К концу работы отношения между обществами улучшились." end
        end
    end
end
local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return end
    for _,k in ipairs({"from","to","from_region","to_region","year","amount","goods"}) do
        if a[k]~=b[k] then return end
    end
    return true
end
function M.read(w,e,result)
    local d=type(e)=="table" and e.data
    local m=type(d)=="table" and d.measure
    local last=type(m)=="table" and m.last
    local paid=result and result.paid_entry
    local a=House.evidence(paid)
    local entries=w.chronicle.entries
    if not (a and not paid.compact_evidence and type(entries)=="table" and e.source=="strategy"
        and e.kind=="strategic_finished" and d.id==a.project and e.year==paid.year
        and e.ref==d.id.."/strategic_finished/"..e.year and e.year<=w.meta.year and paid.id<e.id
        and d.actor==a.society and e.society_id==a.society and e.region_id==paid.region_id
        and m.reason=="completed" and type(last)=="table" and near(last.materials,paid.data.measure.materials)
        and d.town==a.town and d.family==paid.data.family and d.completed==a.stage and a.remaining==0
        and exact(entries,e,a.project) and exact(entries,paid,a.project,a.stage)) then return end
    local line
    for _,l in ipairs(w.civilization.figures and w.civilization.figures.lines or {}) do
        if l.id==a.house then if line then return end; line=l end
    end
    if not (line and type(line.founding)=="table" and type(line.people)=="table") then return end
    local journal=Projects.journal(w)
    local at=Handoff.positions(journal)
    local people,parent_of=Handoff.people(w,line)
    local link,_,ref=Handoff.confirm(line,paid,journal,at,people,parent_of)
    local old=link and Handoff.source(line,paid,link,people,parent_of)
    if not (old and old.name~=a.name) then return end
    local last_work,from=at[paid.ref],at[ref]
    if not (last_work and from and from<last_work) then return end
    -- A later transfer belongs to another reading, even if its names match.
    local previous=journal[from]
    if previous.data.completed~=a.stage-1 then return end
    local measure=paid.data.measure
    if a.family=="craft" then
        if not (near(last.material_before,measure.material_before) and near(last.material_after,measure.material_after)
            and near(last.industry_added,measure.industry_added) and near(m.materials,measure.materials)) then return end
        local body=("%s передал поручение потомку. Когда мастерскую переоснастили, за работу отвечал уже %s. На оснастку ушла часть запасов, и посёлок теперь мог производить больше."):
            format(old.name,a.name)
        return {body=body,note="На оснастку: "..amount(measure.materials).." ед. местных материалов."}
    end
    local route=measure.route
    if not ((route.goods=="food" or route.goods=="materials") and same(last.route,route)) then return end
    local first
    for _,x in ipairs(entries) do
        if type(x)=="table" and x.kind=="strategic_work" and type(x.data)=="table"
            and x.data.id==a.project and x.data.completed==1 then
            if first then return end
            first=x
        end
    end
    local b=House.evidence(first)
    if not (b and b.person~=a.person and b.name~=a.name and b.house==a.house and b.town==a.town
        and b.society==a.society and first.region_id==paid.region_id and first.data.other==d.other
        and first.data.partner==d.partner and first.data.destination==d.destination
        and first.year<paid.year and first.id<paid.id and exact(entries,first,a.project,1)) then return end
    local earlier=at[first.ref]
    if not (earlier and earlier<from and near(m.materials,first.data.measure.materials+measure.materials)) then return end
    local _,conflict=Handoff.confirm(line,first,journal,at,people,parent_of)
    -- Same project, and the identified handoff really follows the recorded
    -- first payment. Unrelated or ambiguous intermediate links are not prose.
    if conflict then return end
    if old.id==b.person then
        for i=earlier+1,last_work-1 do
            local x=journal[i]
            if i~=from and type(x)=="table" and type(x.data)=="table" and x.data.id==a.project then return end
        end
    elseif not Handoff.between(line,first,paid,journal,at,people,parent_of) then return end
    local r=first.data.measure.route
    if r.goods~="food" and r.goods~="materials" then return end
    local incoming=route.to_region==e.region_id
    local repeat_route=r.from==route.from and r.to==route.to
    local phrase
    if incoming then
        phrase=route.goods=="food" and "Из соседнего посёлка пришла пища." or "Из соседнего посёлка пришли материалы."
        if repeat_route and r.goods==route.goods then
            phrase=route.goods=="food" and "Те же соседи снова прислали пищу." or "Те же соседи снова прислали материалы."
        end
    else
        local cargo=route.goods=="food" and "пищу" or "материалы"
        if r.from==route.to and r.to==route.from then
            phrase="Второй груз пошёл в обратную сторону: теперь соседям отправили "..cargo.."."
        else
            phrase="Посёлок "..(repeat_route and r.goods==route.goods and "снова " or "").."отправил соседям "..cargo.."."
        end
    end
    local body=("%s Первую работу по обмену вёл %s. Поручение осталось в роду, а за второй этап отвечал уже %s."):
        format(phrase,b.name,a.name)
    local result_line=relation(measure,journal[last_work].data.measure)
    return {body=body..(result_line and " "..result_line or ""),shipment=paid,
        note=("Последний груз: %s ед. %s. На обе работы: %s ед. материалов."):format(
            amount(route.amount),route.goods=="food" and "пищи" or "материалов",amount(m.materials))}
end
return M
