-- Narrative layer over the retained project receipt, not the current
-- trade network. A person supported the exchange; they did not carry its cargo.
local Sites=require "scripts.chronicle_passage_sites"
local Personal=require "scripts.figure_personal_duties"
local Biography=require "scripts.figure_biography"
local M={}

local function delta(n) return type(n)=="number" and n>=0 and n<=1 end
local function impact(m)
    if delta(m.tension_before) and delta(m.tension_after) and m.tension_after<m.tension_before then
        return "напряжение между обществами ослабло"
    end
    if delta(m.attitude_before) and delta(m.attitude_after) and m.attitude_after>m.attitude_before then
        return "отношения между обществами улучшились"
    end
end
local function cargo(r)
    return r.goods=="food" and "пищу" or "материалы"
end
local function posting(r,here,inside)
    local prefix=inside and "из " or "Из "
    if r.to_region==here then
        return prefix.."соседнего поселения "..(r.goods=="food" and "пришла пища" or "пришли материалы")
    end
    return prefix.."этого поселения соседям отправили "..cargo(r)
end
local function delay(a,b)
    if b==a+1 then return "На следующий год" end
    if b==a+2 then return "Через два года" end
    if b==a+3 then return "Через три года" end
    return "Позже"
end
local function paid_closing(result,again)
    return "Поселение "..(again and "снова " or "").."выделило часть своих запасов на поддержку обмена"
        ..(result and (", и "..result..".") or ".")
end

function M.read(self,event,project)
    local w=self.world
    if not (project and type(event)=="table" and type(event.data)=="table" and event.data.family=="partnership") then return end
    local route,work=Sites.paid_exchange_record(w,event,project)
    local map=w and w.planet and w.planet.map
    local valid=require("scripts.chronicle_view").map_region
    if not (route and valid(map,route.from_region) and valid(map,route.to_region)) then return end
    local earlier,prior=Sites.previous_exchange(w,work)
    local result=impact(work.data.measure)
    if work==event then
        local actor,receipt=Personal.chapter(self,project)
        if not actor or not receipt then return end
        local passed=Biography.transfer(self,actor,receipt)
        local opener
        if passed then
            local beat=passed.name.." передал незавершённое дело. Когда "..posting(route,work.region_id,true)
                ..", за обмен уже отвечал "..actor.person.name.."."
            return beat..(result and (" После этой работы "..result..".") or ""),"handoff"
        elseif earlier then
            opener=work.data.completed==1 and "Сначала на обмен выделили средства. За первую выполненную работу отвечал "
                or "Обмен уже поддержали один раз. За вторую работу отвечал "
            opener=opener..actor.person.name..". "
        else return end
        return opener..posting(route,work.region_id).."."..
            (result and (" После этой работы "..result..".") or ""), "named"
    elseif prior then
        local lead
        if route.from==prior.from and route.to==prior.to and route.goods==prior.goods then
            local same=route.year-prior.year<=3 and delay(prior.year,route.year).." после первой поставки"
                or "После первой поставки"
            if route.to_region==work.region_id then
                lead=same..(route.goods=="food" and " от тех же соседей снова пришла пища."
                    or " от тех же соседей пришли новые материалы.")
            else
                lead=same.." из поселения тем же соседям снова отправили "..cargo(route).."."
            end
        else
            local a="В "..prior.year.."-м доставили "..cargo(prior)..". "
            if route.from==prior.to and route.to==prior.from then
                lead=a.."В этот раз груз пошёл в обратную сторону: в регион "..route.to_region.." доставили "..cargo(route).."."
            else
                lead=a..posting(route,work.region_id).."."
            end
        end
        return lead.." "..paid_closing(result,true),"community_repeat"
    elseif earlier then
        local lead="Сначала решили поддержать обмен с соседями. "..posting(route,work.region_id).."."
        local end_of_work=event.kind=="strategic_failed" and " Вторую работу так и не завершили." or ""
        return lead.." "..paid_closing(result,false)..end_of_work,"community_first"
    end
end

return M
