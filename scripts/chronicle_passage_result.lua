-- Historical result of a real paid order or visit. No current town, stock,
-- relation or active route is consulted: those can all change later.
local M={}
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
local function signature(entries,e,d)
    if type(entries)~="table" then return end
    local source
    for _,x in ipairs(entries) do
        if type(x)=="table" and x.kind=="passage_signed" then
            local a,m=data(x)
            if a and a.id==d.id and a.mode==d.mode and a.field==d.field and a.town==d.town
                and a.other==d.other and a.actor==d.actor and a.partner==d.partner and a.destination==d.destination
                and x.region_id==e.region_id and x.id<e.id and x.year<e.year
                and int(m.until_year,1) and m.until_year>=e.year then
                if source then return end -- an ambiguous source is not a link
                source=x
            end
        end
    end
    return source
end
function M.read(e,entries)
    if type(e)~="table" or (e.kind~="passage_traded" and e.kind~="passage_trained" and e.kind~="passage_signed") then return end
    local d,m=data(e)
    if not d then return end
    if e.kind=="passage_traded" and d.mode=="materials" and positive(m.amount) and positive(m.price) then
        local p=m.posting
        if not (type(p)=="table" and p.from==d.other and p.to==d.town
            and p.from_region==d.destination and p.to_region==e.region_id
            and nonnegative(p.from_before) and nonnegative(p.from_after) and nonnegative(p.to_before)
            and nonnegative(p.to_after) and equal(p.from_before,p.from_after+m.amount)
            and equal(p.to_after,p.to_before+m.amount)) then return end
        return {title="Договор принёс материалы",contract=signature(entries,e,d),
            body=("Поставка по договору пришла из региона %d в регион %d. Запас получателя вырос на %s ед. материалов. За заказ его общество заплатило %s из казны."):
                format(d.destination,e.region_id,label(m.amount),label(m.price))}
    elseif e.kind=="passage_trained" and d.mode=="schools" and fields[d.field] and d.field==m.field
        and positive(m.work) and positive(m.guest_paid) and positive(m.host_paid) then
        return {title="Договор дал доступ к обучению",contract=signature(entries,e,d),
            body=("Поселение региона %d приняло исследователей из региона %d. Работа дала им %s очка исследований по %s. На неё ушло %s ед. материалов у гостей и %s у хозяев."):
                format(d.destination,e.region_id,label(m.work),fields[d.field],label(m.guest_paid),label(m.host_paid))}
    elseif e.kind=="passage_signed" and int(m.until_year,1) and m.until_year>e.year then
        local kind=d.mode=="materials" and "заказать материалы" or d.mode=="schools" and fields[d.field]
            and "провести занятия по "..fields[d.field]
        if kind then return {title=d.mode=="materials" and "Договор на поставки" or "Договор об обучении",
            body=("Поселение региона %d получило право %s в регионе %d до %d года. На момент подписания работу ещё не назначили."):
                format(e.region_id,kind,d.destination,m.until_year)} end
    end
end
return M
