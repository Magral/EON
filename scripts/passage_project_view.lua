-- Only project-screen readouts; the authored rights/receipts come from Turn.
local Turn=require "scripts.civilization_turn"
local M={}
local labels={
    passage_signed="ДОГОВОР ПОДПИСАН", passage_refused="В ДОГОВОРЕ ОТКАЗАНО",
    passage_planned="РАБОТА НАЗНАЧЕНА", passage_ended="ДОГОВОР ЗАКРЫТ",
    passage_unused="РАБОТА НЕ СОСТОЯЛАСЬ", passage_traded="ПОСТАВКА ПОЛУЧЕНА",
    passage_trained="ЗАНЯТИЯ ПРОШЛИ",
}
local reasons={
    war="Общества находятся в состоянии войны.",
    no_consent="Вторая сторона пока не согласна.",
    border_tension="Пограничная напряжённость мешает соглашению.",
    cancelled="Договор расторгнут.",
    expired="Срок договора истёк.",
    hostility="Отношения больше не позволяют сотрудничать.",
    lost_endpoint="Одно из поселений перестало быть доступно.",
    no_eligible_work="В нужный год условия не сложились.",
}
function M.label(kind)
    return labels[kind]
end
function M.available(flow,q)
    return flow=="passage_sign" or flow=="passage_act" and q.available==true
end
function M.commit(flow)
    if flow=="passage_sign" then return Turn.sign_passage end
    if flow=="passage_act" then return Turn.act_on_passage end
end
function M.entries(w,r)
    local rows={}
    local function get(reader,writer,flow)
        if type(reader)~="function" or type(writer)~="function" then return end
        for _,q in ipairs(reader(w,r) or {}) do
            if type(q)=="table" and q.region==r and type(q.title)=="string" and q.title~=""
                and type(q.key)=="string" and type(q.stamp)=="string"
                and (q.kind=="materials" or q.kind=="schools")
                and (flow=="passage_sign" or q.command=="use" or q.command=="close") then
                rows[#rows+1]={flow=flow,quote=q}
            end
        end
    end
    get(Turn.passage_actions,Turn.act_on_passage,"passage_act")
    get(Turn.passage_offers,Turn.sign_passage,"passage_sign")
    table.sort(rows,function(a,b)
        local ac,bc=a.quote.command=="close",b.quote.command=="close"
        if ac~=bc then return not ac end
        return a.quote.key<b.quote.key
    end)
    return rows
end
function M.history(w)
    return type(Turn.passage_journal)=="function" and Turn.passage_journal(w) or {}
end
local function number(n)
    return (("%.3f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function finite(n)
    return type(n)=="number" and n==n and n>=0 and n<math.huge
end
-- A cargo quote describes today's limit, never a guaranteed delivery. Look
-- only at the proposals already shown on this sheet: no scan, spend or order.
function M.retool_supply_hint(w,job,items)
    if not (job and job.family=="workshop_retool" and job.available==false and not job.unavailable
        and finite(job.local_material_shortfall) and job.local_material_shortfall>0
        and type(job.stamp)=="string" and job.stamp~="") then return end
    local certs=w.chronicle.strategic_projects and w.chronicle.strategic_projects.certificates
    local cert=certs and certs[job.town]
    local now=w.meta.year
    -- First possible delivery next year, earliest paid retool work a year later.
    if not (cert and cert.family==job.family and cert.actor==job.actor and cert.region==job.region
        and not cert.used and finite(cert.expires) and cert.expires>=now+2) then return end
    local tech
    for _,v in ipairs(w.civilization.societies) do
        if v.id==job.actor and not v.extinct and finite(v.population) and v.population>0 then tech=v.technology;break end
    end
    if not (tech and finite(tech.industry) and tech.industry<1 and finite(tech.last_year) and tech.last_year<=now
        and finite(w.civilization.technology_last_year) and w.civilization.technology_last_year<=now)
        or require("scripts.industry_growth").no_room_after(tech.industry,2) then return end
    local source,signed
    for _,row in ipairs(items) do
        local q=row.quote
        local active=row.flow=="passage_act" and q.command=="use" and q.available==true and not q.plan
        local offer=row.flow=="passage_sign" and not q.consent
        local amount=active and q.amount or offer and q.current_amount
        if (active or offer) and q.work_possible==true and not q.work_reason and q.kind=="materials"
            and q.region==job.region and q.town==job.town and q.actor==job.actor and q.stamp==job.stamp
            and finite(q.destination) and q.destination>0 and q.destination~=job.region
            and finite(amount) and amount>=job.local_material_shortfall
            and (not source or active and not signed or active==signed and q.destination<source) then
            source,signed=q.destination,active
        end
    end
    if source then
        local phrase=signed and "Не хватает материалов. Можно заказать их из региона %d."
            or "Не хватает материалов. Можно договориться о поставке из региона %d."
        return phrase:format(source)
    end
end
local material_limits={
    supplier_stock="У поставщика сейчас нет излишка материалов.",
    buyer_stock="У покупателя сейчас слишком много материалов для заказа.",
    buyer_treasury="В казне покупателя сейчас не хватает средств.",
}
local school_limits={
    guest_stock="У гостей сейчас не хватает материалов для занятий.",
    host_stock="У хозяев сейчас не хватает материалов для занятий.",
    guest_energy_grid="У гостей пока нет действующей энергосети.",
    host_energy_university="Для занятий по энергетике у хозяев нужен университет.",
    school_field="Школа сейчас не может принять гостей по этой теме.",
}
function M.work_limit(q)
    local limits=q.kind=="materials" and material_limits or q.kind=="schools" and school_limits
    return limits and limits[q.work_reason] or nil
end
-- Treat the current, reasoned work refusal differently from a scheduled
-- order, an unsigned agreement and a generic unavailable action.
function M.blocked_work(flow,q)
    if flow~="passage_act" or q.command~="use" or q.plan
        or q.available~=false or q.work_possible~=false then return end
    return M.work_limit(q)
end
function M.describe(q,flow,guest,host,field)
    local materials=q.kind=="materials"
    local title=materials and "Поставка материалов" or "Доступ к обучению"
    local v={title=title,tag="ДОГОВОР",rows={}}
    if guest and host then
        if materials then
            v.site=("Из региона %d в поселение региона %d"):format(q.destination,q.region)
        elseif host.science and (host.science.institute==1 or host.science.institute==2) then
            local place=host.science.institute==2 and "университет" or "школа"
            v.site=("Ученики региона %d · %s региона %d"):format(q.region,place,q.destination)
            if (flow=="passage_sign" or q.command=="use") and field
                and guest.id==q.town and guest.region_id==q.region and guest.civilization_id==q.actor
                and host.id==q.other and host.region_id==q.destination and host.civilization_id==q.partner
                and guest~=host then
                -- The ordinary list otherwise gives every subject the same
                -- title; its issuing settlement is known before payment.
                v.list_title=("Занятия: %s · регион %d"):format(field,q.destination)
            end
        end
    end
    if flow=="passage_sign" then
        v.button=q.consent and "ОТПРАВИТЬ ЗАПРОС" or "ПОДПИСАТЬ"
        if materials and finite(q.current_amount) and q.current_amount>0 then
            v.aim="Сейчас можно заказать до "..number(q.current_amount).." ед. материалов."
        elseif not materials and q.work_possible==true then
            v.aim="Сейчас можно назначить занятия по этому направлению."
        else
            v.aim=M.work_limit(q) or "Работа по договору назначается отдельно."
        end
        v.warning=reasons[q.consent]
        v.note=v.warning or "Подпись бесплатна. На этом соглашении можно выбрать только один договор."
        if finite(q.years) then v.rows[#v.rows+1]="СРОК   "..number(q.years).." Г." end
    elseif q.command=="close" then
        v.button="РАСТОРГНУТЬ"
        v.aim="Новые работы по договору станут недоступны."
        if q.plan and finite(q.plan.year) then
            v.aim=materials and ("Поставка на %d-й год отменится."):format(q.plan.year)
                or ("Занятия на %d-й год отменятся."):format(q.plan.year)
        end
        v.note="Закрытие не продвинет время. Тот же обмен не даст нового договора."
        if finite(q.expires) then v.rows[#v.rows+1]="ДО   "..q.expires.." ГОДА" end
        return v
    else
        v.button=materials and "НАЗНАЧИТЬ ПОСТАВКУ" or "НАЗНАЧИТЬ ЗАНЯТИЯ"
        if q.plan then
            v.aim="Работа уже назначена. Результат появится только после хода."
            if finite(q.plan.year) then v.rows[#v.rows+1]="НАЗНАЧЕНО НА   "..q.plan.year.." ГОД" end
        elseif M.blocked_work(flow,q) then
            v.aim=materials and "Поставка пока недоступна." or "Занятия пока недоступны."
        elseif q.available==true and q.work_possible==true then
            v.aim=materials and "Поставка состоится, если условия сохранятся к следующему году."
                or "Занятия пройдут, если условия сохранятся к следующему году."
            if materials and finite(q.amount) and q.amount>0 then
                v.rows[#v.rows+1]="МАТЕРИАЛЫ   ДО "..number(q.amount).." ИГР. ЕД."
            end
        else
            v.aim="Работа по договору назначается отдельно."
        end
        v.note="Назначение не списывает ресурсы и не продвигает время."
    end
    if materials and finite(q.price) then
        v.evidence="При доставке: "..number(q.price).." ед. из казны покупателя."
    elseif not materials then
        if finite(q.price) and finite(q.host_price) then
            v.evidence="За занятие: "..number(q.price).." ед. материалов у гостей, "..number(q.host_price).." у хозяев."
        else
            v.evidence="За занятие платят материалами и гости, и хозяева."
        end
        if field then v.rows[#v.rows+1]=field end
    end
    return v
end
-- Completion readouts are anchored to the persisted measure, not the order.
function M.outcome(e,field)
    local d=e and e.data
    local m=d and d.measure
    if not m then return end
    if e.kind=="passage_traded" then
        local p=m.posting
        if p and p.from_region==d.destination and p.to_region==e.region_id
            and finite(m.amount) and m.amount>0 and finite(m.price) then
            return ("Из %d в %d получено %s игр. ед. материалов. Казна −%s."):format(
                p.from_region,p.to_region,number(m.amount),number(m.price))
        end
    elseif e.kind=="passage_trained" and finite(m.work) and m.work>0 then
        return field and (field..": получены дополнительные знания.") or "Получены дополнительные знания."
    elseif e.kind=="passage_unused" or e.kind=="passage_ended" or e.kind=="passage_refused" then
        return reasons[m.reason]
    end
end
function M.receipt(r,work)
    if not r or not labels[r.kind] then return end
    local data=r.data or {}
    local m=data.measure or {}
    local note
    if r.kind=="passage_signed" then
        note="Работа ещё не назначена. Казна и материалы не списаны."
        if finite(m.until_year) then note="Право действует до "..m.until_year.." года. Работа ещё не назначена." end
        local why=work and work.available==false and work.work_possible==false and M.work_limit(work)
        if why then note=note.."\n"..why end
    elseif r.kind=="passage_planned" then
        note=finite(m.year) and ("Назначено на "..m.year.." год. Работа ещё не состоялась.")
            or "Работа назначена, но ещё не состоялась."
    elseif r.kind=="passage_refused" or r.kind=="passage_ended" or r.kind=="passage_unused" then
        note=reasons[m.reason]
    end
    return labels[r.kind],note
end
return M
