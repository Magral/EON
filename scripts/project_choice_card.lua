-- Personalized only in the sense of an explicit player-funded order, not
-- autonomous trade. Read the bounded journals; if evidence is gone, refrain
-- from inferring a result. Share the same dated rows and exact current quote slots.
local Result=require "scripts.chronicle_project_result"
local Contract=require "scripts.chronicle_passage_result"
local Passage=require "scripts.passage_project_view"
local Research=require "scripts.research_provenance"
local M={}
local fields={biology="биология",engineering="инженерия",information="информатика",energy="энергетика"}
local function n(v) return type(v)=="number" and v>=0 and v<math.huge end
local function id(v) return type(v)=="string" and v~="" end
local function num(v) return ((("%.5f"):format(v)):gsub("0+$",""):gsub("%.$",""):gsub("%.",",")) end
local function near(a,b) return n(a) and n(b) and math.abs(a-b)<1e-8 end
local function bound(e,d,r,phase)
    return type(d)=="table" and type(d.measure)=="table" and id(d.id) and id(d.actor)
        and e.region_id==r and e.civilization_id==d.actor and n(e.year) and e.year%1==0
        and e.kind==phase and e.ref==d.id.."/"..phase.."/"..e.year
        and (d.phase==phase or d.stage==phase)
end
local keys={"town","actor","partner","other","destination"}
local function same(a,b)
    for _,k in ipairs(keys) do if a[k]~=b[k] then return false end end
    return true
end
local function archive(w,row,kind)
    local found
    for _,e in ipairs(w.chronicle.entries or {}) do
        if e.ref==row.ref then
            if found or e.kind~=row.kind or e.source~=kind or e.region_id~=row.region_id
                or e.year~=row.year or e.society_id~=row.civilization_id or not e.data
                or e.data.id~=row.data.id or not same(e.data,row.data) then return end
            found=e
        end
    end
    return found
end
local function terms(q)
    if q.kind=="materials" then return "Материалы" end
    if q.kind=="schools" and fields[q.field] then return "Обучение: "..fields[q.field] end
end
local why={deadline="Срок работ вышел",lost_target="Участник выбыл",
    cancelled="Договор расторгнут",expired="Срок права истёк",war="Началась война",
    hostility="Отношения ухудшились",lost_endpoint="Участник выбыл",conditions_changed="Условия изменились",
    no_consent="Вторая сторона не согласна",border_tension="Пограничная напряжённость"}
local function exchange(w,region,projects,passages,items,active)
    local support
    for _,e in ipairs(projects) do
        local d=e.data
        if d and d.family=="partnership" and e.kind=="strategic_supported" and e.region_id==region then
            support=e
        end
    end
    local d=support and support.data
    if not (support and bound(support,d,region,"strategic_supported") and d.family=="partnership"
        and support.year<=w.meta.year and d.completed==0 and n(d.measure.echo) and d.measure.echo>0 and n(d.destination)
        and d.destination~=region and id(d.town) and id(d.other) and id(d.partner) and d.actor~=d.partner) then return end
    local ended,seen=nil,{}
    for _,e in ipairs(projects) do
        if e.data and e.data.id==d.id then
            local a=e.data
            if not (same(a,d) and bound(e,a,region,e.kind) and e.year>=support.year and e.year<=w.meta.year)
                or seen[e.ref] then return end
            seen[e.ref]=true
            if e.kind=="strategic_finished" or e.kind=="strategic_failed" then
                if ended then return end;ended=e
            end
        end
    end
    local rows={{heading="ВЫБОР • "..support.year.." ГОД",body="Поддержан обмен с регионом "..d.destination.."; списано "..num(d.measure.echo).." Эхо."}}
    local nexts={}
    if not ended then
        local job
        for _,p in ipairs(active or {}) do
            if p.id==d.id and same(p,d) and p.region==region and p.family=="partnership" then
                if job then return end;job=p end
        end
        rows[#rows+1]={heading=job and "В РАБОТЕ" or "НЕТ СОХРАНЁННОГО ИТОГА",
            body=job and ("Этапы: %d из %d. До %d года."):format(job.completed,job.work,job.deadline)
                or "В доступных записях нет подтверждения завершения."}
        return {id=d.id,region=region,rows=rows,nexts=nexts}
    end
    local e=archive(w,ended,"strategy")
    local proof=e and Result.read(e)
    local m=ended.data.measure
    if not (proof and n(m.materials) and near(e.data.measure.materials,m.materials)
        and e.data.completed==ended.data.completed) then return end
    local success=ended.kind=="strategic_finished" and proof.exchange_credential
    rows[#rows+1]={heading=(success and "ИСПОЛНЕНО" or "НЕ ЗАВЕРШЕНО").." • "..ended.year.." ГОД",
        body=("Этапы: %d из 2. Местные материалы: %s ед."):format(ended.data.completed,num(m.materials))
        ..(not success and why[m.reason] and (" "..why[m.reason]..".") or "")}
    if not success then
        if m.reason~="deadline" and m.reason~="lost_target" then return end
        return {id=d.id,region=region,rows=rows,nexts=nexts,
            note="Договор по этой поддержке не открыт."}
    end
    local sig,last,last_use,previous_use,raw_seen=nil,nil,nil,nil,{}
    for _,p in ipairs(passages) do
        local a=p.data
        if a and a.project==d.id then
            if not (same(a,d) and bound(p,a,region,p.kind) and a.id=="passage/"..d.id
                and p.year>=ended.year and p.year<=w.meta.year and terms(a.mode and {kind=a.mode,field=a.field} or {}))
                or raw_seen[p.ref] then return end
            if last and p.year<last.year then return end
            raw_seen[p.ref]=true
            if p.kind=="passage_signed" then if sig then return end;sig=p end
            if p.kind=="passage_traded" or p.kind=="passage_trained" then previous_use,last_use=last_use,p end
            last=p
        end
    end
    if sig then
        local a=sig.data
        local signature=archive(w,sig,"passage")
        if not (signature and n(a.measure.until_year) and a.measure.until_year>sig.year
            and Contract.project_pair(signature,w.chronicle.entries)==e) then return end
        rows[#rows+1]={heading="ОТДЕЛЬНЫЙ ДОГОВОР • "..sig.year.." ГОД",
            body=terms({kind=a.mode,field=a.field})..". Право до "..a.measure.until_year.." года."}
        if last_use then
            local pay=archive(w,last_use,"passage")
            local witnessed=pay and Contract.read(pay,w.chronicle.entries)
            if not witnessed or witnessed.contract~=signature then return end
            local v=pay.data.measure
            local raw=last_use.data.measure
            if (pay.kind=="passage_traded" and not (near(v.amount,raw.amount) and near(v.price,raw.price)))
                or (pay.kind=="passage_trained" and not (near(v.work,raw.work) and near(v.guest_paid,raw.guest_paid)
                and near(v.host_paid,raw.host_paid))) then return end
            rows[#rows+1]={heading="ИСПОЛНЕНА РАБОТА • "..pay.year.." ГОД",
                body=pay.kind=="passage_traded" and ("Получено "..num(v.amount).." ед. материалов; из казны "..num(v.price)..".")
                or ("Исследования +"..num(v.work).."; материалы гостей "..num(v.guest_paid)..", хозяев "..num(v.host_paid)..".")}
        end
    end
    local note
    if last and last.kind~="passage_signed" and last~=last_use then
        local a=last.data
        local stage,body
        if last.kind=="passage_planned" and n(a.measure.year) and a.measure.year>last.year and sig then
            stage,body="НАЗНАЧЕНО","Работа на "..a.measure.year.." год. Платёж и исполнение не подтверждены."
        elseif last.kind=="passage_refused" and not sig and why[a.measure.reason] then
            stage,body="ОТКАЗ",why[a.measure.reason]..". Право не получено."
        elseif last.kind=="passage_ended" and sig and why[a.measure.reason] then
            stage,body="ПРАВО УТРАЧЕНО",why[a.measure.reason].."."
            if last_use then body=body.." Ранее исполненная работа остаётся в истории." end
        elseif last.kind=="passage_unused" and sig and why[a.measure.reason] then
            stage,body="РАБОТА НЕ СОСТОЯЛАСЬ",why[a.measure.reason]..". Оплата этой работы не подтверждена."
        end
        if not stage then return end
        if last.kind=="passage_ended" or last.kind=="passage_refused" or last.kind=="passage_unused" then
            local retained=archive(w,last,"passage")
            if not (retained and retained.data.measure.reason==a.measure.reason) then return end
            if last.kind=="passage_ended" and a.measure.reason=="expired" and previous_use and last_use
                and last_use.kind=="passage_trained" then
                local visits=Contract.expired_visit_totals(w,retained)
                if visits and visits.last==last_use.year then
                    -- Replace the one-visit receipt in place: the layout, controls,
                    -- offer status and timing cannot change as the count grows.
                    rows[#rows]={heading=("ЗАНЯТИЙ: %d • %d–%d ГГ."):format(visits.count,visits.first,visits.last),
                        body="Исследования +"..num(visits.work)..". Материалы: гости −"..num(visits.guest)
                            .."; хозяева −"..num(visits.host).."."}
                end
            end
        end
        rows[#rows+1]={heading=stage.." • "..last.year.." ГОД",body=body}
    end
    for index,item in ipairs(items or {}) do
        local q=item.quote
        if q and id(q.key) and id(q.stamp) and q.project==d.id and q.region==region and same(q,d) then
            if item.flow=="passage_sign" and not sig then
                local label=terms(q)
                if label then
                    local detail=q.consent and "Нужно согласие" or q.work_possible and "Можно получить право; работу назначить отдельно"
                        or "Право возможно, работа пока недоступна"
                    nexts[#nexts+1]={index=index,key=q.key,stamp=q.stamp,heading=label,body=detail}
                end
            elseif item.flow=="passage_act" and sig and q.command=="use" and q.id==sig.data.id
                and q.kind==sig.data.mode and q.field==sig.data.field and not q.plan then
                if q.available==true then
                    nexts[#nexts+1]={index=index,key=q.key,stamp=q.stamp,heading="Назначить работу",
                        body="Отдельное решение; затраты только при исполнении."}
                else
                    note=Passage.work_limit(q)
                end
            end
        end
    end
    if #nexts==0 and not note and not sig and not last then note="Сейчас подтверждённых новых предложений нет." end
    return {id=d.id,region=region,rows=rows,nexts=nexts,note=note}
end
-- These two families have a typed causal receipt already in the game.
-- Do not infer a new opportunity from the date of an autonomous discovery.
local function endpoint(a,b)
    return same(a,b) and a.field==b.field
end
local function one(rows,test)
    local found
    for _,r in ipairs(rows) do
        if test(r) then if found then return nil,"duplicate" end;found=r end
    end
    return found
end
local function source(w,region,projects,family)
    local support
    for _,r in ipairs(projects) do
        if r.kind=="strategic_supported" and r.region_id==region and r.data and r.data.family==family then support=r end
    end
    if not support then return end
    local d=support.data
    if not (bound(support,d,region,"strategic_supported") and d.completed==0 and n(d.measure.echo)
        and d.measure.echo>0 and support.year<=w.meta.year and id(d.town)) then return end
    local checked=one(projects,function(r) return r.ref==support.ref end)
    if checked~=support then return end
    local raw=one(projects,function(r)
        return r.data and r.data.id==d.id and (r.kind=="strategic_finished" or r.kind=="strategic_failed")
    end)
    if not (raw and raw.kind=="strategic_finished" and bound(raw,raw.data,region,raw.kind)
        and raw.data.family==family and endpoint(raw.data,d) and raw.year>support.year and raw.year<=w.meta.year) then return end
    local e=archive(w,raw,"strategy")
    local m=e and e.data.measure
    if not (m and endpoint(e.data,d) and e.data.family==family
        and e.data.completed==2 and raw.data.completed==2 and m.reason=="completed"
        and near(m.materials,raw.data.measure.materials)
        and (family~="research" or near(m.knowledge,raw.data.measure.knowledge)
            and m.funded_access_opened==raw.data.measure.funded_access_opened)
        and Result.read(e,w.chronicle.entries)) then return end
    return support,e
end
local function row(rows,head,year,body)
    rows[#rows+1]={heading=head.." • "..year.." ГОД",body=body}
end
local function push(nexts,index,q,heading,body)
    if id(q.key) and id(q.stamp) then
        nexts[#nexts+1]={index=index,key=q.key,stamp=q.stamp,heading=heading,body=body}
    end
end
local function workshop(w,region,projects,items)
    local start,course=source(w,region,projects,"workshop_program")
    if not (start and course) then return end
    local d,m=course.data,course.data.measure
    if not (m.last and m.last.program=="workshop_retool" and n(m.last.materials) and near(m.materials,2*m.last.materials)
        and m.last.materials>0 and n(m.last.material_before) and n(m.last.material_after)
        and near(m.last.material_before-m.last.material_after,m.last.materials)
        and n(m.last.ordinary_school_work) and m.last.ordinary_school_work>0) then return end
    local rows,nexts={},{}
    row(rows,"ВЫБОР",start.year,"Практический курс; списано "..num(start.data.measure.echo).." Эхо.")
    row(rows,"КУРС ЗАВЕРШЁН",course.year,"Два этапа, "..num(m.materials).." ед. местных материалов. Оснащение — отдельный заказ.")
    local ret,problem=one(projects,function(r)
        local a=r.data
        return r.kind=="strategic_finished" and a and a.family=="workshop_retool" and a.measure and a.measure.last
            and a.measure.last.school_program==d.id
    end)
    if problem then return end
    if ret then
        local e=archive(w,ret,"strategy")
        local p=e and Result.read(e,w.chronicle.entries)
        local a=ret.data
        local t=e and e.data.measure.last
        local ordered=one(projects,function(r)
            return r.kind=="strategic_supported" and r.data and r.data.id==a.id
        end)
        if not (ordered and bound(ordered,ordered.data,region,"strategic_supported")
            and ordered.data.family=="workshop_retool" and endpoint(ordered.data,d)
            and ordered.data.measure.echo==0 and ordered.year>=course.year and ordered.year<ret.year
            and p and bound(ret,a,region,ret.kind) and endpoint(a,d) and endpoint(e.data,d)
            and ret.year<=w.meta.year and ret.year>course.year and ret.year<=course.year+8
            and t and t.school_program==d.id and near(e.data.measure.materials,a.measure.materials)
            and near(t.industry_added,a.measure.last.industry_added)) then return end
        row(rows,"ОТДЕЛЬНЫЙ ЗАКАЗ",ordered.year,"Оснастить производство: 0 Эхо, материалы из запасов.")
        row(rows,"ОСНАЩЕНИЕ ВЫПОЛНЕНО",ret.year,"Израсходовано "..num(t.materials).." ед. материалов. Прирост промышленного показателя +"..num(t.industry_added)..".")
        if p.applied_training then
            local applied=p.applied_training
            local proof=Result.read(applied,w.chronicle.entries)
            local target=applied.data.measure.last
            if not (proof and proof.prepared_by==e and proof.technology_opening
                and applied.year<=w.meta.year and target and id(target.native_name)) then return end
            row(rows,"ПРИКЛАДНАЯ РАБОТА",applied.year,"При выполнении условий она помогла открыть «"..target.native_name.."»; "..num(target.materials).." ед. материалов. Не новый заказ.")
        end
        return {id=d.id,region=region,label="Практическая мастерская",rows=rows,nexts=nexts}
    end
    -- A live certificate specifies the exact course; a similar course or
    -- quote by name does not authorize historical attribution.
    local state=w.chronicle.strategic_projects
    local cert=state and state.certificates and state.certificates[d.town]
    if cert and cert.project==d.id and cert.family=="workshop_retool" and cert.actor==d.actor
        and cert.region==region and not cert.used and n(cert.expires) and cert.expires>=w.meta.year+1 then
        for i,item in ipairs(items or {}) do
            local q=item.quote
            if item.flow=="project" and q and q.region==region and endpoint(q,d)
                and q.family=="workshop_retool" and q.available==true and q.cost==0 and n(q.materials) then
                push(nexts,i,q,"Оснастить производство","До "..num(q.materials).." ед. материалов. Открыть условия заказа.")
            end
        end
    end
    return {id=d.id,region=region,label="Практическая мастерская",rows=rows,nexts=nexts,
        note=#nexts==0 and "Подтверждённого доступного заказа сейчас нет." or nil}
end
local function study(w,region,projects,items)
    local start,e=source(w,region,projects,"research")
    if not (start and e) then return end
    local d,m=e.data,e.data.measure
    if not (fields[d.field] and m.funded_access_opened==true and n(m.knowledge) and m.knowledge>0) then return end
    local rows,nexts={},{}
    row(rows,"ВЫБОР",start.year,"Исследование: "..fields[d.field].."; списано "..num(start.data.measure.echo).." Эхо.")
    row(rows,"ИССЛЕДОВАНИЕ ЗАВЕРШЕНО",e.year,"Знания поселения +"..num(m.knowledge).."; материалы "..num(m.materials).." ед.")
    local last
    for _,v in ipairs(w.chronicle.entries) do
        if v.kind=="strategic_finished" and v.data and v.data.family=="dissemination" then
            local a=Research.witness(v)
            if a and a.project_id==d.id then
                -- There may be multiple real recipients. Show the most recent
                -- exact payment, never turn an earlier delivery into a global grant.
                if Research.source_chapter(v,w.chronicle.entries)~=e then return end
                for _,other in ipairs(w.chronicle.entries) do
                    if other~=v and (other.ref==v.ref or other.id==v.id) then return end
                end
                if not last or v.year>last.year or v.year==last.year and v.id>last.id then last=v end
            end
        end
    end
    if last then
        local transfer=Research.transfer(last)
        local payment=one(projects,function(r) return r.kind=="strategic_supported" and r.data and r.data.id==last.data.id end)
        local delivered=one(projects,function(r) return r.kind=="strategic_finished" and r.data and r.data.id==last.data.id end)
        if not (transfer and delivered and bound(delivered,delivered.data,region,"strategic_finished")
            and delivered.ref==last.ref and endpoint(delivered.data,last.data)
            and near(delivered.data.measure.knowledge,transfer.knowledge) and near(delivered.data.measure.materials,transfer.materials)
            and payment and bound(payment,payment.data,region,"strategic_supported")
            and payment.data.family=="dissemination" and endpoint(payment.data,last.data)
            and payment.year>=e.year and payment.year<last.year and last.year<=w.meta.year
            and n(payment.data.measure.echo) and payment.data.measure.echo>0) then return end
        row(rows,"ОТДЕЛЬНЫЙ ЗАКАЗ",payment.year,"Передать знания в регион "..transfer.to.region.."; "..num(payment.data.measure.echo).." Эхо.")
        row(rows,"ПЕРЕДАЧА СОСТОЯЛАСЬ",last.year,"Регион "..transfer.to.region..": знания +"..num(transfer.knowledge).."; отправитель потратил "..num(transfer.materials).." ед.")
    end
    local town
    for _,t in ipairs(w.civilization.settlements or {}) do
        if t.id==d.town and t.region_id==region and t.civilization_id==d.actor and n(t.population) and t.population>0 then
            if town then return end;town=t
        end
    end
    local origin=town and Research.for_transfer(town,d.field,w.meta.year)
    if origin and origin.ref==e.ref then
        for i,item in ipairs(items or {}) do
            local q=item.quote
            if item.flow=="project" and q and q.region==region and q.town==d.town and q.actor==d.actor
                and q.field==d.field and q.family=="dissemination" and q.available==true and n(q.cost)
                and n(q.destination) and q.destination~=region and id(q.other) and id(q.partner) then
                push(nexts,i,q,"Передать знания • регион "..q.destination,num(q.cost).." Эхо. Открыть условия передачи.")
            end
        end
    end
    return {id=d.id,region=region,label="Исследование и передача знаний",rows=rows,nexts=nexts,
        note=#nexts==0 and not last and "Сейчас нет подтверждённого доступного заказа передачи." or nil}
end
function M.cards(w,region,projects,passages,items,active)
    local out={}
    local a=exchange(w,region,projects,passages,items,active)
    if a then a.label="Обмен с соседями";out[#out+1]=a end
    local b=workshop(w,region,projects,items)
    if b then out[#out+1]=b end
    local c=study(w,region,projects,items)
    if c then out[#out+1]=c end
    return out
end
function M.read(...)
    return M.cards(...)[1]
end
return M
