-- Only describe proposals and receipts already present in the game data.
local M={}
local labels={
    workshop_program={"Практическая мастерская","ПОДГОТОВКА ПРОИЗВОДСТВА"},
    outreach_program={"Выездное обучение","ПОДГОТОВКА ОБУЧЕНИЯ"},
    workshop_retool={"Оснастить производство","ОТКРЫТЫЙ ПРОЕКТ"},
    outreach_lesson={"Провести выездной урок","ОТКРЫТЫЙ ПРОЕКТ"},
}
local first={workshop_program=true,outreach_program=true}
local follow={workshop_retool=true,outreach_lesson=true}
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
function M.describe(q,origin,institution,target)
    local info=labels[q.family]
    if not info then return end
    local site=institution and (institution.." · регион "..q.region)
        or origin and ("Поселение региона "..q.region) or nil
    local p={title=info[1],tag=info[2],site=site,local_cost=origin and n(q.materials) and q.materials>0}
    if q.family=="workshop_program" then
        p.aim="Школа освоит практику. Если подготовка завершится, откроется оснащение производства."
    elseif q.family=="outreach_program" then
        p.aim="Школа подготовит занятия. Если справится, можно будет назначить урок у соседей."
    elseif q.family=="workshop_retool" then
        p.aim="При выполнении работ поселение вложит материалы в производство своего общества."
    else
        p.aim="Если урок состоится, соседнее поселение получит часть знаний школы."
        if origin and target and n(q.recipient_materials) and q.recipient_materials>0 then
            p.local_cost=false
            p.funding="За урок материалы расходуют и школа, и принимающее поселение."
        end
    end
    if (q.family=="outreach_program" or q.family=="outreach_lesson") and origin and target then
        p.evidence="Получатель знаний: поселение региона "..q.destination.."."
    end
    if first[q.family] then
        p.note="У школы одна программа за раз. Поддержка не запускает ход."
    else
        p.note="Эхо не расходуется. Материалы списываются только за выполненную работу."
        p.button=q.family=="workshop_retool" and "НАЗНАЧИТЬ ОСНАЩЕНИЕ" or "НАЗНАЧИТЬ УРОК"
    end
    return p
end
function M.result_note(q,e)
    if not labels[q.family] or e.kind~="strategic_supported" then return end
    return first[q.family] and "Подготовка ещё не началась. Новое действие откроется после завершения программы."
        or "Работа назначена, но ещё не выполнена. Пока материалы не списаны."
end
function M.outcome(e,current_offers)
    local d=e and e.data
    if not d or not labels[d.family] then return end
    local m=d.measure or {}
    if e.kind=="strategic_finished" then
        if first[d.family] then
            local kind=d.family=="workshop_program" and "workshop_retool" or "outreach_lesson"
            for _,offer in ipairs(current_offers or {}) do
                local q=offer.quote
                if offer.flow=="project" and q.family==kind and q.town==d.town
                    and q.region==e.region_id and q.actor==d.actor and q.other==d.other
                    and q.destination==d.destination and q.partner==d.partner then
                    return labels[kind][1]..": новое действие открыто."
                end
            end
        end
        m=m.last or m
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
