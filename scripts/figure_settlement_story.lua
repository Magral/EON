-- Compact prose for validated settlement cards. No new participants,
-- equipment, historical view, credit, route, or queue for the simulation.
local Chronicle=require "scripts.chronicle_view"
local Arrival=require "scripts.civic_arrival"
local M={}
local biomes={ocean="Океан",tundra="Тундра",alpine="Горы",grassland="Луга",savanna="Саванна",
    desert="Пустыня",boreal_forest="Хвойный лес",temperate_forest="Умеренный лес",rainforest="Влажный лес",wetland="Болота"}
local goods={food="пищу",materials="материалы"}
local cargo_units={food="пищи",materials="материалов"}
local function natural(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function number(n) return type(n)=="number" and n>0 and n<math.huge end
local function qty(n)
    if n<.00005 then return "менее 0,0001" end
    return (("%.4f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
function M.place(w,id,role)
    if not natural(id) then return end
    local site=w.planet.map.regions[id]
    if not site or site.id~=id then return end
    return {region=site,role=role,label=biomes[site.biome] or "Местность",index="участок "..id}
end
function M.read(w,row,here)
    if not row or row.scope~="settlement" or row.status~="completed" or row.holder_id then return end
    local e=row.chapter_id and Chronicle.links(w,row.chapter_id)
    if row.chapter_id and (not e or e.year~=row.year) then return end
    local d=e and e.data
    local m=type(d)=="table" and d.measure
    local s={places={},year=row.year}
    local function place(id,role)
        local p=M.place(w,id,role)
        if p then s.places[#s.places+1]=p end
    end
    if row.family=="craft" and e and e.kind=="strategic_finished" and d.family=="workshop_retool" then
        local effect=type(m)=="table" and m.last
        if not (effect and number(effect.industry_added) and number(effect.materials)) then return end
        s.title="Переоснастили мастерскую"
        s.did="Поселение вложило часть своих запасов в переоснащение производства."
        s.effect="Переоснащение усилило производство общества."
        s.source="Израсходовано "..qty(effect.materials).." ед. местных материалов."
        place(row.region_id,"МЕСТО РАБОТЫ")
    elseif row.family=="cargo" and e and e.kind=="passage_traded" and d.mode=="materials" then
        local proof=Chronicle.project_result(e,w.chronicle.entries)
        local p=type(m)=="table" and m.posting
        if not (proof and proof.contract and p and number(m.amount) and number(m.price)) then return end
        s.title="Материалы прибыли"
        s.did="Отправитель передал материалы по подписанному договору."
        s.effect="Запас получателя вырос на "..qty(m.amount).." ед. материалов. За заказ заплатили из казны."
        s.source=("Источник: договор %d, подписан в %d году."):format(proof.contract.id,proof.contract.year)
        place(p.from_region,"ОТПРАВИТЕЛЬ");place(p.to_region,"ПОЛУЧАТЕЛЬ")
        s.direction=true
    elseif row.family=="material_access" and e and e.kind=="passage_signed" and d.mode=="materials" then
        if not (m and natural(m.until_year)) then return end
        s.title="Договорились о заказах"
        s.did="Два поселения оформили право заказывать материалы."
        s.effect="Договор разрешал заказывать до "..m.until_year.." года. Само подписание не означало поставку."
        s.source="Источник: запись о подписании "..e.id.."."
        place(e.region_id,"ПОЛУЧИЛИ ПРАВО ЗАКАЗА");place(d.destination,"МОГЛИ ПРИНИМАТЬ ЗАКАЗЫ")
    elseif row.family=="pact" and e and e.kind=="strategic_finished" and d.family=="partnership" then
        local r=type(m)=="table" and m.last and m.last.route
        if not (r and goods[r.goods] and natural(r.year) and number(m.materials)) then return end
        s.title="Поддержали обмен"
        s.did="Поселения завершили обе работы по поддержке обмена."
        s.effect="С последним подтверждённым грузом передали "..goods[r.goods]..". Эта запись не подтверждает отдельный договор."
        if number(r.amount) then
            s.source=("Последний груз (%d): %s ед. %s. На оба этапа: %s ед. местных материалов."):format(
                r.year,qty(r.amount),cargo_units[r.goods],qty(m.materials))
        else
            s.source=("Последний груз: %d год. Израсходовано %s ед. местных материалов."):format(r.year,qty(m.materials))
        end
        place(r.from_region,"ПОСЛЕДНИЙ ГРУЗ · ОТКУДА");place(r.to_region,"КУДА")
        s.direction=true
    elseif row.family=="community_aid" and e then
        local r=Arrival.read(e)
        if not r then return end
        local a=r.event
        s.title="Приняли переселенцев"
        s.did="Одно поселение приняло часть жителей другого."
        s.effect="На новое место перешли "..a.moved.." жителей. Эта запись не называет их поимённо."
        s.source="Источник: запись о приёме жителей "..e.id.."."
        place(a.region,"ОТКУДА ПРИШЛИ");place(a.other_region,"ГДЕ ПРИНЯЛИ")
        s.direction=true
    elseif row.family=="community_aid" and not e then
        local a=row.delivery
        if not (a and natural(a.other_region) and number(a.food_received)) then return end
        s.title="Поселению доставили пищу"
        s.did="Другое поселение выделило часть своих запасов в помощь."
        s.effect="Получено "..qty(a.food_received).." ед. пищи. Поставка сама по себе не доказывает, что нехватка закончилась."
        s.source="Источник: запись о доставке помощи."
        place(a.other_region,"ОТПРАВИТЕЛЬ");place(row.region_id,"ПОЛУЧАТЕЛЬ")
        s.direction=true
    else return end
    if #s.places==0 then place(here,"МЕСТО ИЗ ЗАПИСИ") end
    for _,p in ipairs(s.places) do
        if p.region.id==here then p.index=p.index.." · это поселение" end
    end
    return s
end
return M
