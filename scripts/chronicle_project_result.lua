-- Compact prose from an already-recorded project receipt. The narrator and
-- the simulation do not take part in this read-only projection.
local ResearchSource=require "scripts.research_provenance"
local House=require "scripts.house_duties"
local M={}
local fields={energy="энергетике",engineering="инженерии",biology="биологии",information="работе с информацией"}
local unfinished={
    outreach_lesson="Выездной урок не состоялся",joint_research="Совместное исследование не завершилось",
    workshop_program="Практический курс не завершился",outreach_program="Подготовка урока не завершилась",
    workshop_retool="Производство не переоснастили",workshop_practical="Подготовку технологии остановили",
}
local function positive(v)
    return type(v)=="number" and v>0 and v<math.huge
end
local function site(v) return positive(v) and v%1==0 end
local function id(v) return type(v)=="string" and v~="" end
local function debit(before,after,amount)
    return positive(amount) and positive(before) and (after==0 or positive(after))
        and math.abs(before-after-amount)<1e-8
end
local function near(a,b) return type(a)=="number" and type(b)=="number" and math.abs(a-b)<1e-8 end
local function number(v,digits)
    local p=10^-digits
    if v<p*.5 then return "меньше "..number(p,digits) end
    return (("%."..digits.."f"):format(v):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function dossier(e)
    local d=type(e)=="table" and e.data
    if not (e.source=="strategy" and (e.kind=="strategic_finished" or e.kind=="strategic_failed")
        and site(e.id) and site(e.year) and site(e.region_id) and type(d)=="table"
        and id(d.id) and id(d.town) and id(d.actor) and d.actor==e.society_id and e.kind==d.stage
        and e.ref==d.id.."/"..e.kind.."/"..e.year and type(d.measure)=="table") then return end
    return d,d.measure
end
local function pair(e,d)
    return site(d.destination) and d.destination~=e.region_id and id(d.other)
        and d.other~=d.town and d.partner==d.actor
end
-- A joint receipt already stored the mentorship's exact lesson id.
-- Look up the witnessed earlier result, never a similar title, date or town.
local function earlier_lesson(e,d,m,entries)
    if type(entries)~="table" then return end
    local match
    for _,past in ipairs(entries) do
        if type(past)=="table" and past.kind=="strategic_finished"
            and type(past.data)=="table" and past.data.id==m.lesson then
            local q,measure=dossier(past)
            if not (q and q.family=="outreach_lesson" and past.id<e.id and past.year<e.year
                and q.actor==d.actor and q.partner==d.partner and q.town==m.teacher and q.other==m.learner
                and past.region_id==d.destination and q.destination==e.region_id
                and measure.last and M.read(past)) or match then return end
            match=past
        end
    end
    if match and (not e.related_id or e.related_id==match.id) then return match end
end

-- The supporting project may spend materials and improve a relationship
-- on a real shipment yet fail to complete. Its last posting is not a
-- shipment ordered under a signed contract, even on the success branch.
local function partnership(e,d,m)
    if not (site(d.destination) and d.destination~=e.region_id and id(d.other) and d.other~=d.town
        and id(d.partner) and d.partner~=d.actor and d.field==nil) then return end
    local done=e.kind=="strategic_finished" and m.reason=="completed" and d.completed==2
    local stopped=e.kind=="strategic_failed" and (m.reason=="deadline" or m.reason=="lost_target")
    if stopped and d.completed==0 and m.materials==0 and m.last==nil then
        local why=m.reason=="deadline" and "Срок вышел до первой подтверждённой работы."
            or "Одно из поселений перестало участвовать до начала работ."
        return {title="Поддержка обмена не началась",body=why.." Местные материалы не израсходовали."}
    end
    if not done and not (stopped and d.completed==1) then return end
    local last=m.last
    local r=type(last)=="table" and last.route
    if not (type(r)=="table" and site(r.year) and r.year<=e.year and positive(r.amount)
        and positive(last.materials) and near(m.materials,last.materials*d.completed)) then return end
    local out=r.from==d.town and r.to==d.other and r.from_region==e.region_id and r.to_region==d.destination
    local back=r.to==d.town and r.from==d.other and r.to_region==e.region_id and r.from_region==d.destination
    local goods=r.goods=="food" and "пищу" or r.goods=="materials" and "материалы"
    if not (goods and (out or back)) then return end
    local delivery=("В %d-м году из региона %d в регион %d доставили %s."):format(r.year,r.from_region,r.to_region,goods)
    local cost=("Поддержка обмена стоила %s ед. местных материалов."):format(number(m.materials,4))
    if done then
        return {title="Две поставки поддержали обмен",body="Обе работы завершились. "..delivery.." "..cost.." Сам договор ещё нужно оформить отдельно."}
    end
    local why=m.reason=="deadline" and "До конца срока второй работы не было."
        or "Вторую работу не смогли провести с прежними участниками."
    return {title="Обмен поддержали только один раз",body=delivery.." "..why.." "..cost}
end

local function read_project(e,entries)
    if type(e)~="table" then return end
    local d,total=dossier(e)
    if not d then return end
    local r=e.region_id
    if d.family=="partnership" then return partnership(e,d,total) end
    if e.kind=="strategic_failed" then
        local title=unfinished[d.family]
        local why=total.reason=="deadline" and "Работы не удалось выполнить в срок."
            or total.reason=="lost_target" and "Проект больше не мог продолжаться с прежними участниками."
        if title and why then return {title=title,body=why} end
        return
    end
    local m=total.last
    if total.reason~="completed" or not site(d.completed) or type(m)~="table" then return end
    if d.family=="research" then
        local subject=d.field=="information" and "информатике" or fields[d.field]
        -- Research pays the same local materials on each of its two
        -- recorded works, with a positive knowledge increment each time.
        -- Never derive historical work or access from a current school.
        if not (subject and d.id:match("^project_[1-9]%d*$") and d.completed==2
            and d.other==nil and d.partner==nil and d.destination==nil
            and positive(m.knowledge) and positive(total.knowledge) and total.knowledge>m.knowledge
            and positive(m.materials) and positive(total.materials)
            and near(total.materials,m.materials*d.completed)) then return end
        local body=("В регионе %d завершили оба этапа исследования по %s: +%s к запасу знаний поселения за %s ед. местных материалов."):
            format(r,subject,number(total.knowledge,5),number(total.materials,4))
        if total.funded_access_opened==true then
            body=body.." Это открыло возможность поделиться знаниями по этой теме с подходящими соседями; для передачи нужно отдельное решение."
        end
        return {title="Исследование завершилось",body=body}
    elseif d.family=="dissemination" then
        local transfer=ResearchSource.transfer(e)
        if not (transfer and fields[transfer.field]) then return end
        local research_source=not e.related_id and ResearchSource.source_chapter(e,entries) or nil
        return {title="Знания переданы соседям",recipient=transfer.to.region,research_source=research_source,
            body=("Поселение региона %d получило знания по %s от соседей из региона %d. К общему запасу добавилось %s; отправитель израсходовал %s ед. материалов."):
                format(transfer.to.region,fields[transfer.field],transfer.from.region,
                    number(transfer.knowledge,5),number(transfer.materials,4))}
    elseif d.family=="outreach_lesson" and pair(e,d)
        and m.from==d.town and m.to==d.other and id(m.school_program) and positive(m.knowledge)
        and debit(m.material_before,m.material_after,m.materials)
        and debit(m.recipient_before,m.recipient_after,m.recipient_materials)
        and near(total.knowledge,m.knowledge) then
        return {title="Урок у соседей",recipient=d.destination,
            body=("Школа региона %d провела урок для поселения в регионе %d. Поселение получило %s очка знаний."):
                format(r,d.destination,number(m.knowledge,5))}
    elseif d.family=="joint_research" and pair(e,d) and fields[d.field]
        and m.learner==d.town and m.teacher==d.other and m.field==d.field and id(m.lesson)
        and positive(m.teacher_work) and positive(m.learner_work) and positive(m.knowledge)
        and debit(m.material_before,m.material_after,m.materials)
        and debit(m.partner_before,m.partner_after,m.partner_materials)
        and near(total.knowledge,m.knowledge) then
        local lesson=earlier_lesson(e,d,m,entries)
        if lesson then
            return {title="Совместное исследование",lesson=lesson,
                body=("Сначала школа региона %d провела урок для поселения в регионе %d. Позже оба поселения завершили совместную работу по %s."):
                    format(d.destination,r,fields[d.field])}
        end
        return {title="Совместное исследование",
            body=("Поселения регионов %d и %d объединили работу по %s. Общество получило ещё %s очка исследований."):
                format(r,d.destination,fields[d.field],number(m.knowledge,5))}
    elseif d.family=="workshop_retool" and positive(m.industry_added)
        and near(m.industry_after,type(m.industry_before)=="number" and m.industry_before+m.industry_added)
        and debit(m.material_before,m.material_after,m.materials) then
        return {title="Переоснащение производства",
            body=("Поселение региона %d вложило часть запасов в производство. Промышленный показатель общества вырос на %s."):
                format(r,number(m.industry_added,6))}
    elseif d.family=="workshop_practical" then
        local t=m.technology_target
        if type(t)~="table" or not id(t.name) or not id(t.id) or not positive(m.knowledge)
            or not debit(m.material_before,m.material_after,m.materials) then return end
        if m.native_opened==true and m.native_technology==t.id and m.native_name==t.name
            and m.native_ref==d.id.."/native/"..e.year then
            return {title="Подготовка помогла открыть технологию",
                body=("После прикладной работы в регионе %d общество открыло технологию «%s». Подготовка шла за счёт запасов поселения."):
                    format(r,t.name)}
        elseif m.native_opened==false then
            return {title="Прикладная подготовка",
                body=("В регионе %d провели подготовку к технологии «%s». В этот ход её не открыли."):format(r,t.name)}
        end
    elseif d.family=="workshop_program" and m.program=="workshop_retool" and positive(m.ordinary_school_work) then
        return {title="Школа завершила практический курс",
            body=("Школа региона %d завершила курс для будущего переоснащения производства. Для оснащения нужно отдельное решение."):format(r)}
    elseif d.family=="outreach_program" and m.program=="outreach_lesson" and positive(m.ordinary_school_work) and pair(e,d) then
        return {title="Школа подготовила урок",
            body=("Школа региона %d подготовила урок для поселения в регионе %d. Сам урок ещё не состоялся."):format(r,d.destination)}
    end
end
function M.read(e,entries)
    local work=House.evidence(e)
    if work then
        local m=e.data.measure
        if work.family=="craft" then
            return {paid_entry=e,title="Работа мастерской завершена",body=("За переоснащение отвечал участник рода %s. Мастерская израсходовала %s ед. местных материалов."):
                format(work.name,number(m.materials,4))}
        end
        return {paid_entry=e,title=work.remaining>0 and "Первый этап поддержки обмена" or "Второй этап поддержки обмена",
            body=("За этот этап отвечал участник рода %s. После реальной поставки между регионами %d и %d поселение потратило %s ед. местных материалов на поддержку обмена."):
                format(work.name,m.route.from_region,m.route.to_region,number(m.materials,4))}
    end
    local out=read_project(e,entries)
    -- The ordinary completed chapter remains primary. Show the final actor
    -- only when its exact paid-stage receipt is also present in the archive.
    if out and e.kind=="strategic_finished" and type(e.data.measure.last)=="table"
        and type(e.data.measure.last.house_work)=="table" and type(entries)=="table" then
        local raw=e.data.measure.last.house_work
        local match
        for _,step in ipairs(entries) do
            if type(step)=="table" and step.ref==e.data.id.."/strategic_work/"..e.year then
                if match then return out end
                match=step
            end
        end
        local a=House.evidence(match)
        if a and match.id<e.id and match.year==e.year and match.region_id==e.region_id
            and match.data.family==e.data.family and match.data.other==e.data.other
            and match.data.partner==e.data.partner and match.data.destination==e.data.destination
            and a.stage==raw.stage and a.remaining==0 and raw.remaining==0 and a.project==raw.project
            and a.person==raw.person and a.house==raw.house and a.name==raw.name
            and a.family==raw.family and a.town==raw.town and a.town==e.data.town
            and raw.version==a.version and a.society==raw.society and a.society==e.society_id then
            out.paid_entry=match
            out.institutional_body=out.body
            out.body=out.body.." За последний выполненный этап отвечал участник рода "..a.name.."."
        end
    end
    return out
end
return M
