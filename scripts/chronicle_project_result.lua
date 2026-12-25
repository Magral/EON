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
-- An earlier course can be named only by the lesson's own certificate
-- pointer and a retained matching receipt. Missing history shortens the
-- lead; it does not erase the real lesson that follows.
local function prepared_lesson(e,d,m,entries)
    if type(entries)~="table" or d.completed~=1 or m.school_program==d.id then return end
    local match
    for _,past in ipairs(entries) do
        if type(past)=="table" and past.kind=="strategic_finished"
            and type(past.data)=="table" and past.data.id==m.school_program then
            local q,measure=dossier(past)
            local paid=measure and measure.last
            if match or not (q and q.family=="outreach_program" and q.completed==2
                and past.id<e.id and past.year<e.year and past.region_id==e.region_id
                and q.actor==d.actor and q.town==d.town and q.partner==d.partner
                and q.other==d.other and q.destination==d.destination
                and measure.reason=="completed" and type(paid)=="table" and paid.program=="outreach_lesson"
                and positive(paid.ordinary_school_work) and debit(paid.material_before,paid.material_after,paid.materials)
                and near(measure.materials,2*paid.materials)) then return end
            match=past
        end
    end
    return match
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

-- A completed lesson can be read after its usable mentorship is gone.
-- Surface only the one actual paid work that already points back to it.
-- Do not infer completion from an offer, a reservation or expended status.
local function later_joint(lesson,source,entries)
    if type(entries)~="table" or source.completed~=1 then return end
    local retained,work,work_data
    for _,row in ipairs(entries) do
        if type(row)=="table" then
            local d=type(row.data)=="table" and row.data
            if row.id==lesson.id or row.ref==lesson.ref
                or row.kind==lesson.kind and d and d.id==source.id then
                if row~=lesson or retained then return end
                retained=true
            end
            local m=d and type(d.measure)=="table" and d.measure.last
            if row.kind=="strategic_finished" and d and d.family=="joint_research"
                and type(m)=="table" and m.lesson==source.id then
                if work or d.completed~=1 or not near(d.measure.materials,m.materials)
                    or not near(d.measure.knowledge,m.knowledge) then return end
                local proof=M.read(row,entries)
                if not proof or proof.lesson~=lesson then return end
                work,work_data=row,d
            end
        end
    end
    if not (retained and work) then return end
    for _,row in ipairs(entries) do
        local d=type(row)=="table" and type(row.data)=="table" and row.data
        if type(row)=="table" and row~=work and (row.id==work.id or row.ref==work.ref
            or row.kind==work.kind and d and d.id==work_data.id) then return end
    end
    return {entry=work,field=work_data.field,knowledge=work_data.measure.last.knowledge,
        caption=("Поселения вместе завершили работу по %s"):format(fields[work_data.field])}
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
        return {title="Две поставки поддержали обмен",exchange_credential=true,
            body="Обе работы завершились. "..delivery.." "..cost.." Договор оформляется отдельно."}
    end
    local why=m.reason=="deadline" and "До конца срока второй работы не было."
        or "Вторую работу не смогли провести с прежними участниками."
    return {title="Обмен поддержали только один раз",body=delivery.." "..why.." "..cost}
end

-- Use only the recorded contract between paid retooling, its later
-- application and the exact native opening. Never resolve by title alone.
local function stage(e,family)
    local d,all=dossier(e)
    local m=all and all.last
    if e.kind=="strategic_finished" and d and d.family==family and d.completed==1
        and all.reason=="completed" and type(m)=="table" and near(all.materials,m.materials)
        and debit(m.material_before,m.material_after,m.materials) then return d,m end
end
local function target(a,b)
    return type(a)=="table" and type(b)=="table" and id(a.id) and id(a.base_id) and id(a.name)
        and a.id==b.id and a.base_id==b.base_id and a.name==b.name
        and positive(a.knowledge) and near(a.knowledge,b.knowledge) and positive(a.materials)
        and near(a.materials,b.materials) and positive(a.fee) and near(a.fee,b.fee)
        and site(a.years) and a.years==b.years
end
local function measured_retool(m)
    return positive(m.industry_added) and type(m.industry_before)=="number" and m.industry_before>=0
        and near(m.industry_after,m.industry_before+m.industry_added)
        and debit(m.material_before,m.material_after,m.materials)
end
local function workshop_chain(source,application,entries)
    local d,m=stage(source,"workshop_retool")
    local a,n=stage(application,"workshop_practical")
    local t=m and m.technology_prepared
    if not (d and a and t and measured_retool(m) and target(t,n.technology_target) and source.id<application.id
        and source.year<application.year and m.technology_deadline==source.year+t.years
        and application.year<=m.technology_deadline
        and a.id==d.id.."/practical" and n.project==d.id and a.town==d.town and a.actor==d.actor
        and source.region_id==application.region_id and near(n.materials,t.fee)
        and n.native_opened==true and n.native_technology==t.id and n.native_name==t.name
        and n.native_ref==a.id.."/native/"..application.year and site(application.related_id)
        and positive(n.knowledge) and positive(n.knowledge_before) and n.knowledge_before<t.knowledge
        and near(n.knowledge_after,n.knowledge_before+n.knowledge) and n.knowledge_after>=t.knowledge) then return end
    local opening,seen_source,seen_application
    for _,e in ipairs(entries) do
        if type(e)=="table" then
            if e.id==source.id or e.ref==source.ref then
                if seen_source or e~=source then return end
                seen_source=true
            end
            if e.id==application.id or e.ref==application.ref then
                if seen_application or e~=application then return end
                seen_application=true
            end
            if e.id==application.related_id or e.ref==n.native_ref then
                if opening or e.source~="civilization" or e.kind~="technology" or e.id~=application.related_id
                    or e.ref~=n.native_ref or e.detail~=t.name or e.society_id~=d.actor or e.year~=application.year
                    or e.id>=application.id or e.id<=source.id then return end
                opening=e
            end
        end
    end
    if seen_source and seen_application then return opening end
end
local function paired_workshop(e,d,entries)
    if type(entries)~="table" then return end
    local is_source=d.family=="workshop_retool"
    local parent=d.measure.last.project
    if not is_source and not id(parent) then return end
    local ref=is_source and (d.id.."/practical") or parent
    local counterpart
    for _,x in ipairs(entries) do
        if type(x)=="table" and x.kind=="strategic_finished" and type(x.data)=="table" and x.data.id==ref then
            if counterpart then return end
            counterpart=x
        end
    end
    if not counterpart then return end
    local source,application=is_source and e or counterpart,is_source and counterpart or e
    local native=workshop_chain(source,application,entries)
    if native then return counterpart,native end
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
        local course=prepared_lesson(e,d,m,entries)
        local before=course and ("Подготовку к уроку закончили в %d-м. "):format(course.year) or ""
        return {title="Урок у соседей",recipient=d.destination,preparation=course,
            completed_joint=later_joint(e,d,entries),
            body=before.."Оба поселения выделили материалы на урок. "
                .."Теперь часть того, что знали в школе, знают и в соседнем посёлке."}
    elseif d.family=="joint_research" and pair(e,d) and fields[d.field]
        and m.learner==d.town and m.teacher==d.other and m.field==d.field and id(m.lesson)
        and positive(m.teacher_work) and positive(m.learner_work) and positive(m.knowledge)
        and debit(m.material_before,m.material_after,m.materials)
        and debit(m.partner_before,m.partner_after,m.partner_materials)
        and near(total.knowledge,m.knowledge) then
        local lesson=earlier_lesson(e,d,m,entries)
        if lesson then
            return {title="Совместное исследование",lesson=lesson,
                body=("В %d-м сюда приезжали с уроком. Тогда знания шли от соседей. Теперь оба поселения вложили труд и материалы, и работу по %s они закончили вместе."):
                    format(lesson.year,fields[d.field])}
        end
        return {title="Совместное исследование",
            body=("Поселения в регионах %d и %d закончили общую работу по %s. Каждое выполнило свою часть и выделило на неё материалы."):
                format(r,d.destination,fields[d.field])}
    elseif d.family=="workshop_retool" and measured_retool(m) then
        local applied,native=paired_workshop(e,d,entries)
        local body=("Поселение региона %d оснастило производство за счёт местных запасов."):format(r)
        if native then body=body..(" Позже прикладная работа этой мастерской помогла открыть технологию «%s»."):format(native.detail)
        else body=body..(" Промышленный показатель общества вырос на %s."):format(number(m.industry_added,6)) end
        return {title="Переоснащение производства",applied_training=applied,body=body}
    elseif d.family=="workshop_practical" then
        local t=m.technology_target
        if type(t)~="table" or not id(t.name) or not id(t.id) or not positive(m.knowledge)
            or not debit(m.material_before,m.material_after,m.materials) then return end
        if m.native_opened==true and m.native_technology==t.id and m.native_name==t.name
            and m.native_ref==d.id.."/native/"..e.year then
            local prepared,opening=paired_workshop(e,d,entries)
            return {title="Подготовка помогла открыть технологию",prepared_by=prepared,technology_opening=opening,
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

-- An expired one-stage exchange can lead to the verified personal receipt,
-- not to an inferred second delivery or a new appointment.
local function expired_exchange(e,entries)
    local d,m=e.data,e.data.measure
    local last=m.last
    local a=type(last)=="table" and last.house_work
    if not (e.kind=="strategic_failed" and d.family=="partnership" and d.completed==1
        and m.reason=="deadline" and type(a)=="table" and type(entries)=="table"
        and type(last.route)=="table" and type(last.route.year)=="number" and last.route.year<e.year) then return end
    local step,retained
    for _,x in ipairs(entries) do
        if type(x)=="table" then
            local q=type(x.data)=="table" and x.data
            if x.id==e.id or x.ref==e.ref or q and q.id==d.id and
                (x.kind=="strategic_failed" or x.kind=="strategic_finished") then
                if x~=e or retained then return end
                retained=true
            end
            if x.ref==d.id.."/strategic_work/"..last.route.year
                or q and q.id==d.id and x.kind=="strategic_work" then
                if step then return end
                step=x
            end
        end
    end
    local measured=House.evidence(step)
    if not (retained and measured and step.id<e.id and step.year==last.route.year
        and step.region_id==e.region_id and step.society_id==e.society_id
        and step.data.family==d.family and step.data.town==d.town and step.data.partner==d.partner
        and step.data.destination==d.destination and step.data.other==d.other
        and measured.stage==1 and measured.remaining==1
        and near(step.data.measure.materials,last.materials) and near(last.materials,m.materials)) then return end
    for _,k in ipairs({"version","house","person","name","project","stage","remaining","town","society","family"}) do
        if measured[k]~=a[k] then return end
    end
    for _,k in ipairs({"from","to","from_region","to_region","year","amount","goods"}) do
        if step.data.measure.route[k]~=last.route[k] then return end
    end
    for _,x in ipairs(entries) do
        if type(x)=="table" and x~=step and (x.id==step.id or x.ref==step.ref) then return end
    end
    return step,measured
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
    if out and e.kind=="strategic_failed" then
        local paid,a=expired_exchange(e,entries)
        if paid then
            out.paid_entry=paid
            out.institutional_body=out.body
            out.body=out.body.." За состоявшийся этап отвечал участник рода "..a.name.."."
        end
    end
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

-- Start at a named payment, but keep the subsequent event public: it
-- belongs to the project and may have been carried out by other people.
function M.deed_outcome(paid,entries)
    local a=House.evidence(paid)
    if not a or type(entries)~="table" or a.family=="pact" and a.stage~=1 then return end
    local source,retained
    for _,e in ipairs(entries) do
        if type(e)=="table" then
            local d=type(e.data)=="table" and e.data
            if e.id==paid.id or e.ref==paid.ref or (e.kind==paid.kind and d and d.id==a.project and d.completed==a.stage) then
                if retained or e~=paid then return end
                retained=true
            end
            if (e.kind=="strategic_finished" or a.family=="pact" and e.kind=="strategic_failed") and d and d.id==a.project then
                if source then return end
                source=e
            end
        end
    end
    if not (source and retained and site(source.id) and paid.id<source.id and source.region_id==paid.region_id
        and source.society_id==a.society and source.data.family==paid.data.family and source.data.town==a.town) then return end
    for _,e in ipairs(entries) do
        if type(e)=="table" and e~=source and (e.id==source.id or e.ref==source.ref) then return end
    end
    local result=M.read(source,entries)
    if not result then return end
    if a.family=="craft" then
        local applied=result.applied_training
        local m,n=paid.data.measure,source.data.measure.last
        if result.paid_entry==paid and applied and near(m.materials,n.materials) and near(m.industry_added,n.industry_added)
            and near(m.material_before,n.material_before) and near(m.material_after,n.material_after) then
            return {entry=applied,label="К ПРИКЛАДНОЙ РАБОТЕ"}
        end
        return
    end
    if source.kind=="strategic_failed" then
        if result.paid_entry==paid then return {entry=source,label="К ИТОГУ ПОРУЧЕНИЯ"} end
        return
    end
    local next_step=result.paid_entry
    local b=House.evidence(next_step)
    if not (result.exchange_credential and b and b.stage==2 and next_step.year>paid.year and next_step.id>paid.id
        and b.project==a.project and b.society==a.society and b.town==a.town
        and paid.data.other==source.data.other and paid.data.destination==source.data.destination
        and paid.data.partner==source.data.partner) then return end
    local m,n=next_step.data.measure,source.data.measure.last
    local first=paid.data.measure.route
    if not ((first.goods=="food" or first.goods=="materials") and first.year<next_step.year
        and near(source.data.measure.materials,paid.data.measure.materials+m.materials)
        and near(m.materials,n.materials)) then return end
    for _,k in ipairs({"from","to","from_region","to_region","year","amount","goods"}) do
        if m.route[k]~=n.route[k] then return end
    end
    local second
    for _,e in ipairs(entries) do
        if type(e)=="table" and (e.id==next_step.id or e.ref==next_step.ref
            or e.kind==next_step.kind and type(e.data)=="table" and e.data.id==a.project and e.data.completed==2) then
            if second or e~=next_step then return end
            second=true
        end
    end
    if second then return {entry=source,label="К ИТОГУ ОБМЕНА"} end
end
return M
