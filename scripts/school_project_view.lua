-- Only describe proposals and receipts already present in the game data.
local M={}
local labels={
    workshop_program={"Практическая мастерская","ПОДГОТОВКА ПРОИЗВОДСТВА"},
    outreach_program={"Выездное обучение","ПОДГОТОВКА ОБУЧЕНИЯ"},
    workshop_retool={"Оснастить производство","ПРОИЗВОДСТВЕННЫЙ ПРОЕКТ"},
    outreach_lesson={"Провести выездной урок","ОТКРЫТЫЙ ПРОЕКТ"},
    joint_research={"Совместное исследование","РАБОТА ДВУХ ПОСЕЛЕНИЙ"},
}
local first={workshop_program=true,outreach_program=true}
local follow={workshop_retool=true,outreach_lesson=true,joint_research=true}
function M.order(kind)
    if follow[kind] then return 1 end
    if kind=="workshop_program" then return 2 end
    if kind=="outreach_program" then return 3 end
    return 4
end
function M.is_followup(kind)
    return follow[kind]
end
local function n(v)
    return type(v)=="number" and v==v and v>=0 and v<math.huge
end
local function number(v,digits)
    return (("%."..digits.."f"):format(v):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function tech(raw)
    if type(raw)~="table" or type(raw.id)~="string" or raw.id==""
        or type(raw.name)~="string" or raw.name=="" or not n(raw.knowledge) or raw.knowledge<=0
        or not n(raw.materials) or raw.materials<=0 or not n(raw.fee) or raw.fee<=0
        or not n(raw.years) or raw.years<1 or raw.years%1~=0 then return end
    return raw
end
local function joint(q,origin,target)
    return origin and target and origin.science and target.science
        and n(origin.science.institute) and origin.science.institute>0
        and n(target.science.institute) and target.science.institute>0
        and type(q.mentorship)=="string" and q.mentorship~="" and n(q.materials) and q.materials>0
        and n(q.partner_materials) and q.partner_materials>0
end
function M.describe(q,origin,institution,target,field)
    local info=labels[q.family]
    if not info then return end
    local site=institution and (institution.." · регион "..q.region)
        or origin and ("Поселение региона "..q.region) or nil
    local p={title=info[1],tag=info[2],site=site,local_cost=origin and n(q.materials) and q.materials>0}
    if first[q.family] then
        p.aim=q.family=="workshop_program"
            and "Курс готовит к оснащению производства. Когда он завершится, условия работ проверят снова."
            or "Курс готовит школу к уроку. Урок можно назначить, пока подходит получатель и есть чему учить."
        if p.local_cost then
            p.funding="Из местного запаса: "..number(q.materials,4).." ед. материалов за каждую выполненную работу."
            p.local_cost=false
        end
    elseif q.family=="workshop_retool" then
        p.site=origin and ("Производство поселения · регион "..q.region) or nil
        p.aim="Поселение вложит материалы в оснащение производства."
        if p.local_cost then
            p.funding="Из местного запаса: оснащение до "..number(q.materials,4).." ед. материалов."
            p.local_cost=false
        end
    elseif q.family=="joint_research" then
        p.aim="Результат возможен, только если обе стороны выполнят свою работу."
        if joint(q,origin,target) then
            local both_universities=origin.science.institute>=2 and target.science.institute>=2
            local both_schools=origin.science.institute==1 and target.science.institute==1
            if both_universities then p.tag="РАБОТА ДВУХ УНИВЕРСИТЕТОВ"
            elseif both_schools then p.tag="РАБОТА ДВУХ ШКОЛ" end
            p.site="Ученик — регион "..q.region.." · наставник — регион "..q.destination
            p.evidence=field and "Общая тема: "..field.."." or nil
            p.local_cost=false
            p.funding="За работу из запасов: ученик "..number(q.materials,4).." ед., наставник "
                ..number(q.partner_materials,4).." ед. материалов."
        end
    else
        p.aim="Если урок состоится, соседнее поселение получит часть знаний школы."
        if p.local_cost and target and n(q.recipient_materials) and q.recipient_materials>0 then
            p.local_cost=false
            p.funding="Местные материалы за урок: школа "..number(q.materials,4)..
                " ед., принимающее поселение "..number(q.recipient_materials,4).." ед."
        end
    end
    if (q.family=="outreach_program" or q.family=="outreach_lesson") and origin and target then
        local who=q.family=="outreach_program" and "Кого можно будет обучить" or "Получатель знаний"
        p.evidence=who..": поселение региона "..q.destination.."."
        -- Unlike the detail card, the ordinary project list has no recipient
        -- line. Two simultaneously available courses can share a title and fee.
        if q.family=="outreach_program" and origin~=target and q.region~=q.destination and origin.id==q.town and target.id==q.other
            and origin.region_id==q.region and target.region_id==q.destination
            and origin.civilization_id==q.actor and target.civilization_id==q.partner then
            p.list_title=p.title.." → регион "..q.destination
        end
    end
    if first[q.family] then
        p.note="У школы одна программа за раз. Эхо списывается разово; ход не начинается."
    else
        p.note="Эхо не расходуется. Материалы списываются только за выполненную работу."
        p.button=q.family=="workshop_retool" and "НАЗНАЧИТЬ ОСНАЩЕНИЕ"
            or q.family=="joint_research" and "НАЗНАЧИТЬ ИССЛЕДОВАНИЕ" or "НАЗНАЧИТЬ УРОК"
    end
    local candidate=q.family=="workshop_retool" and origin and tech(q.technology_target)
    if candidate and n(q.materials) and q.materials>0 then
        p.evidence="После оснащения возможна подготовка: «"..candidate.name.."»."
        p.funding="Из местного запаса: оснащение до "..number(q.materials,4).." ед., подготовка отдельно "
            ..number(candidate.fee,4).." ед.\nДля открытия обществу нужно "..number(candidate.knowledge,4)
            .." очков знаний и "..number(candidate.materials,4).." ед. материалов."
        p.local_cost=false
        p.note="На подготовку до "..candidate.years.." лет после оснащения. Открытие не гарантировано."
    elseif q.family=="joint_research" then
        p.note="Назначение не тратит Эхо или материалы. Открытие не гарантировано."
    end
    if (q.family=="workshop_program" or q.family=="workshop_retool")
        and q.available==false and q.unavailable=="workshop_capacity_full" then
        p.unavailable="К началу оснащения производство достигнет предела и без проекта."
    elseif q.family=="outreach_program" and q.available==false and q.unavailable=="outreach_gap_absorbed" then
        p.unavailable="Обычный обмен сократит разницу в знаниях настолько, что второй этап курса не состоится."
    elseif follow[q.family] and q.available==false and q.unavailable=="first_year_after_deadline" then
        p.unavailable=q.family=="joint_research" and "Срок наставничества истечёт до начала работ."
            or "Срок курса истечёт до начала работ."
    end
    return p
end
function M.result_note(q,e)
    if not labels[q.family] or e.kind~="strategic_supported" then return end
    local m=e.data and e.data.measure or {}
    local t=q.family=="workshop_retool" and tech(m.technology_target)
    if t then return "Оснащение назначено. Подготовка к «"..t.name.."» ещё не началась." end
    if q.family=="joint_research" then
        return "Совместная работа назначена. Материалы не списаны, открытия ещё нет."
    end
    return first[q.family] and "Подготовка ещё не началась. Условия отдельной работы проверят после курса."
        or "Работа назначена, но ещё не выполнена. Пока материалы не списаны."
end
local ended={
    deadline="срок прошёл, условия не сложились",
    lost_school="в поселении больше нет школы для подготовки",
    target_changed="цель больше не актуальна",
    requirements_already_met="условия уже выполнены без подготовки",
}
function M.preparation(row)
    local t=row and tech(row.target)
    if t and n(row.deadline) then
        return t.name.." · подготовка до "..row.deadline.." г. · "..number(t.fee,4).." ед. ещё не списаны"
    end
end
function M.outcome(e,current_offers)
    local d=e and e.data
    if not d then return end
    local m=d.measure or {}
    if d.family=="workshop_practical" then
        if e.kind=="strategic_preparation_ended" then
            local t,why=tech(m.technology_target),ended[m.reason]
            if t and why and m.materials==0 then
                return t.name..": "..why..". Расхода не было."
            end
        elseif e.kind=="strategic_finished" then
            m=m.last or {}
            local t=tech(m.technology_target)
            if t and n(m.materials) and m.materials>0 then
                local paid="Расход на подготовку: "..number(m.materials,4).." ед."
                if m.native_opened==true and m.native_technology==t.id
                    and (m.native_name==nil or m.native_name==t.name) then
                    return "Открыта технология «"..t.name.."». "..paid
                elseif m.native_opened==false then
                    return paid.." Технология в этот ход не открылась."
                end
                return paid
            end
        end
        return
    end
    if not labels[d.family] then return end
    if e.kind=="strategic_failed" and d.family=="joint_research" then
        if m.reason=="deadline" then return "Участники не выполнили совместную работу в срок." end
        if m.reason=="lost_target" then return "Одна из сторон больше не может участвовать." end
    end
    if e.kind=="strategic_finished" then
        if first[d.family] then
            local kind=d.family=="workshop_program" and "workshop_retool" or "outreach_lesson"
            for _,offer in ipairs(current_offers or {}) do
                local q=offer.quote
                if offer.flow=="project" and q.available==true and q.family==kind and q.town==d.town
                    and q.region==e.region_id and q.actor==d.actor and q.other==d.other
                    and q.destination==d.destination and q.partner==d.partner then
                    return labels[kind][1]..": новое действие открыто."
                end
            end
            return d.family=="outreach_program" and "Курс завершён. Урок пока недоступен."
                or "Курс завершён. Оснащение пока недоступно."
        end
        m=m.last or m
    end
    if d.family=="joint_research" and (e.kind=="strategic_finished" or e.kind=="strategic_work")
        and m.teacher==d.other and m.learner==d.town and m.field==d.field
        and n(m.materials) and m.materials>0 and n(m.partner_materials) and m.partner_materials>0
        and n(m.knowledge) and m.knowledge>0 then
        return "+"..number(m.knowledge,5).." к исследованиям. Расход: ученик "
            ..number(m.materials,4)..", наставник "..number(m.partner_materials,4).." ед. материалов."
    end
    if d.family=="workshop_retool" and n(m.industry_added) and m.industry_added>0 then
        return "Производство усилено: +"..number(m.industry_added,6).." к промышленному показателю."
    end
    if d.family=="outreach_lesson" and n(d.destination) and d.destination>0
        and m.from==d.town and m.to==d.other and n(m.knowledge) and m.knowledge>0 then
        return "Поселение региона "..d.destination.." получило +"..number(m.knowledge,5).." знаний."
    end
end
return M
