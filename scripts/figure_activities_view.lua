-- EON «Дела рода»: read receipts without changing clocks, prices, offers,
-- genealogy, or the simulation. Only a personal receipt can name a holder.
local Reader=require "scripts.figures_reader"
local Chronicle=require "scripts.chronicle_view"
local Situations=require "scripts.chronicle_situation_view"
local Arrival=require "scripts.civic_arrival"
local Founding=require "scripts.civic_founding"
local Needs=require "scripts.settlement_needs"
local Projects=require "scripts.strategic_projects"
local Duty=require "scripts.house_duty_evidence"
local DutyCatalog=require "scripts.house_duty_catalog"
local House=require "scripts.house_duties"
local M={VERSION=1,EMPTY="Личных дел с подтверждённым участником пока нет."}
local function natural(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function number(n) return type(n)=="number" and n>=0 and n<math.huge end
local function key(s) return type(s)=="string" and s~="" end
local function near(a,b) return number(a) and number(b) and math.abs(a-b)<1e-8 end
local function qty(n)
    if n<.00005 then return "менее 0,0001" end
    return (("%.4f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local activities={
    workshop_program="craft",workshop_retool="craft",workshop_practical="craft",
    research="knowledge",dissemination="knowledge",outreach_program="knowledge",
    outreach_lesson="knowledge",joint_research="knowledge",partnership="delivery",
}
local title={craft="Работа мастерской",knowledge="Работа со знаниями",delivery="Поддержка обмена"}
local function card(scope,activity,status,ref,year,caption,body)
    return {version=1,scope=scope,family=activity,activity=activity,status=status,id=ref,year=year,
        title=caption,body=body}
end
local function canonical(w,e)
    local candidates={"craft","pact","material_access","cargo","community_aid"}
    for _,family in ipairs(candidates) do
        local f=Duty.fact(family,e,w.chronicle.entries)
        if f then return f end
    end
end
local function link_document(row,f)
    if f then
        row.family,row.group,row.documented_scope=f.family,DutyCatalog[f.family].group,f.scope
        row.action_id,row.receipt_ref=f.action_id,f.ref
    end
    return row
end

-- All chapter families accept the existing strict typed validators first.
-- No title matching, no ad-hoc rebuilding of a project result.
function M.chapter(w,e)
    if type(e)~="table" or not natural(e.id) or not natural(e.year)
        or e.year>w.meta.year then return end
    local chapters=w.chronicle.entries
    local d,t=e.data
    if type(d)=="table" and e.source=="strategy" and e.kind~="strategic_work" and activities[d.family] then
        local r=Chronicle.project_result(e,chapters)
        if r then
            local good=e.kind=="strategic_finished"
            t=card("settlement",activities[d.family],good and "completed" or "failed","chapter:"..e.id,e.year,r.title,r.institutional_body or r.body)
            t.settlement_id,t.society_id,t.region_id=d.town,d.actor,e.region_id
            t.chapter_id=e.id
            t.action_id,t.receipt_ref=d.id,e.ref
            if d.family=="partnership" then t.family="pact" end
            if d.family=="workshop_program" or d.family=="workshop_practical" then t.family="knowledge" end
        end
    elseif type(d)=="table" and e.source=="passage" then
        local activity=({passage_signed="contract",passage_traded="delivery",passage_trained="knowledge"})[e.kind]
        local r=activity and Chronicle.project_result(e,chapters)
        if r then
            t=card("settlement",activity,"completed","chapter:"..e.id,e.year,r.title,r.body)
            t.settlement_id,t.society_id,t.region_id=d.town,d.actor,e.region_id
            t.chapter_id=e.id
            t.action_id,t.receipt_ref=d.id,e.ref
            if d.mode=="materials" and e.kind=="passage_signed" then t.family="material_access" end
            if d.mode=="materials" and e.kind=="passage_traded" and r.contract then t.family="cargo" end
        end
    elseif e.source=="creator" then
        local o=Situations.read(e,w)
        if o and o.family=="СРЕДА" and natural(o.region) and not (o.before==o.after) then
            -- Only the measured first effect is claimed. Not a completed
            -- town repair or an action undertaken by the resident figure.
            t=card("creator","restoration","completed","chapter:"..e.id,e.year,"Первый эффект восстановления",o.body)
            t.region_id,t.chapter_id,t.action=o.region,e.id,"restore"
        end
    elseif e.source=="civilization" then
        local arrival=Arrival.read(e)
        if arrival then
            t=card("settlement","route","completed","chapter:"..e.id,e.year,"Поселение приняло переселенцев",
                ("Из региона %d пришли %d жителей. Эта запись не называет их поимённо."):format(arrival.event.region,arrival.event.moved))
            t.settlement_id,t.society_id,t.region_id=arrival.event.other,arrival.society_id,arrival.event.other_region
        else
            local moved=Founding.read(e)
            if moved then
                t=card("settlement","route","completed","chapter:"..e.id,e.year,"Жители основали поселение",
                    ("Из региона %d в регион %d переселились %d жителей."):format(moved.event.region,moved.event.other_region,moved.event.moved))
                t.settlement_id,t.society_id,t.region_id=moved.actor,moved.society_id,moved.event.region
            end
        end
        if t then t.chapter_id=e.id end
    end
    if t and key(t.title) and key(t.body) then
        t.action=t.action or (type(d)=="table" and e.source=="strategy" and d.family or e.kind)
        return link_document(t,canonical(w,e))
    end
end
local function recorded_people(line)
    local result={}
    for _,p in ipairs(line.people) do
        if type(p)=="table" and p.lineage_id==line.id and p.species_id==line.species_id and key(p.id) and key(p.name) then
            if result[p.id]==nil then result[p.id]=p else result[p.id]=false end
        end
    end
    return result
end
local function witnessing(line,p,year,latest)
    return p and natural(year) and year<=latest and natural(p.first_seen) and natural(p.adult_year)
        and year>=p.first_seen and year>=p.adult_year and require("scripts.figure_observation_end").paid_by(p,year) and (not p.death_year or year<=p.death_year)
        and (not line.untraced or year<line.untraced)
end
-- Explicit future evidence hook, not enabled by read(). When there is no
-- authenticated recorded work from a future transaction, there is no card.
-- An inherited responsibility is not attribution of the old act to the heir.
function M.attested(w,line,appointment,work)
    if type(line)~="table" or type(line.people)~="table" or type(appointment)~="table"
        or type(work)~="table" or appointment.house~=line.id or not key(work.receipt_ref) then return end
    local is_live_record=false
    for _,v in ipairs(Reader.lines(w)) do
        if v.id==line.id then
            if is_live_record or v~=line then return end
            is_live_record=true
        end
    end
    if not is_live_record then return end
    local actor=recorded_people(line)[appointment.person]
    if not witnessing(line,actor,work.year,w.meta.year) then return end
    local match
    for _,e in ipairs(w.chronicle.entries) do
        if e.ref==work.receipt_ref then
            if match then return end
            match=e
        end
    end
    local x=match and Duty.completed(appointment,match,work,w.chronicle.entries)
    if not x or x.town~=line.settlement_id or x.society~=line.society_id then return end
    local original=M.chapter(w,match)
    if not original or original.scope~="settlement" or original.status~="completed" then return end
    return link_document({version=1,scope="person",id="person:"..actor.id..":"..original.id,
        status="completed",holder_id=actor.id,holder_name=actor.name,role=x.role,side=x.side,
        chapter_id=original.chapter_id,action=original.action,activity=original.activity,
        title=original.title,body=original.body,year=original.year,region_id=x.region,
        settlement_id=x.town,society_id=x.society},x.fact)
end

local function stock_receipt(line,p,e,phase,last)
    if not (p and type(e)=="table" and e.kind==phase and e.settlement_id==line.settlement_id and natural(e.region_id)
        and e.person_id==p.id and witnessing(line,p,e.year,last)
        and number(e.stock_before) and number(e.stock_after) and number(e.food_before) and number(e.food_after)) then return end
    local opened=phase=="opened_reserve"
    local amount=opened and e.stock_after-e.stock_before or e.stock_before-e.stock_after
    local delta=opened and e.food_before-e.food_after or e.food_after-e.food_before
    if amount<=0 or not near(amount,delta) or opened and e.stock_before~=0 then return end
    local action=opened and "В общий резерв отложено " or "Из резерва в запасы поселения вернулось "
    local t=card("person","reserve","completed",table.concat({p.id,phase,e.year},":"),e.year,
        opened and "Создан запас" or "Использован запас",action..qty(amount).." ед. пищи.")
    t.holder_id,t.holder_name,t.settlement_id,t.region_id=p.id,p.name,e.settlement_id,e.region_id
    t.action=phase
    return t
end
local function keeper_receipt(line,p,e,last,prose)
    if not (p and e and e.settlement_id==line.settlement_id and natural(e.region_id)
        and e.figure_id==p.id and witnessing(line,p,e.year,last) and key(prose)) then return end
    local t=card("person","reserve","completed",table.concat({p.id,"k2",e.lot_tick,e.year,e.season},":"),e.year,
        e.stored and "Подготовлен подлёдный запас" or "Корм возвращён из запаса",prose)
    t.holder_id,t.holder_name,t.settlement_id,t.region_id,t.season=p.id,p.name,e.settlement_id,e.region_id,e.season
    t.action=e.stored and "k2_reserve_stored" or "k2_reserve_used"
    return t
end
local function sort(rows)
    table.sort(rows,function(a,b)
        if a.year~=b.year then return a.year>b.year end
        return a.id<b.id
    end)
end
-- Only retained, validated normal-game receipts. This filter intentionally
-- does not turn an unpaid prospect or a person's mere presence into a deed.
function M.aid(w)
    local result={}
    for _,h in ipairs(Needs.history(w)) do
        local r=h.responses and h.responses.delivery
        if r then
            local c=card("settlement","aid","completed","need:"..r.quote_id,r.year,"Поселение получило помощь",
                ("Из региона %d получено %s ед. пищи. Поставка сама по себе не доказывает, что нехватка закончилась."):
                    format(r.other_region,qty(r.food_received)))
            c.settlement_id,c.society_id,c.region_id=h.actor,h.society,h.region
            c.action,c.action_id=r.action,r.quote_id
            c.family,c.group="community_aid",DutyCatalog.community_aid.group
            c.delivery={other_region=r.other_region,food_received=r.food_received}
            result[#result+1]=c
        end
    end
    return result
end
function M.read(w,line,include_counterparty)
    local view={personal={},settlement={},creator={},personal_status="absent",empty_personal=M.EMPTY}
    local year=w.meta.year
    if not natural(year) or type(line)~="table" or type(line.people)~="table" then return view end
    -- Only a unique resident line from this very save can own a deed.
    local count=0
    for _,candidate in ipairs(Reader.lines(w)) do
        if candidate.id==line.id then
            if candidate~=line then return view end
            count=count+1
        end
    end
    if count~=1 or not key(line.id) or not key(line.society_id) or not key(line.settlement_id) then return view end
    local people=recorded_people(line)
    local opened=type(line.reserve)=="table" and line.reserve.created
    local listed={}
    local function add(tab,row)
        if not row then return end
        local k=row.scope..":"..row.id
        if listed[k] then return end
        listed[k]=true
        tab[#tab+1]=row
        if row.scope=="person" then view.personal_status,view.empty_personal="recorded",nil end
    end
    if type(opened)=="table" then
        local owner=people[opened.person_id]
        if owner and opened.year==owner.reserve_opened then
            local start=stock_receipt(line,owner,opened,"opened_reserve",year)
            add(view.personal,start)
            if start then
                for _,p in ipairs(line.people) do
                    local e,t=p.reserve_first_used,p.reserve_taken
                    if p~=owner and people[p.id]==p and type(e)=="table" and type(t)=="table"
                        and natural(e.year) and natural(t.year) and t.year>=start.year and e.year>=t.year
                        and t.settlement_id==start.settlement_id and e.region_id==start.region_id then
                        add(view.personal,stock_receipt(line,p,e,"released_reserve",year))
                    end
                end
            end
        end
    elseif line.species_id=="kalduzh_deep_precursor" then
        -- Reuse the isolated keeper proof; do not infer a job from descent.
        for _,page in ipairs(Reader.episodes(line)) do
            local e=page.event
            add(view.personal,keeper_receipt(line,people[e.figure_id],e,year,page.prose))
        end
    end
    local f=type(line.founding)=="table" and line.founding
    local founder=f and people[f.person_id]
    if not (founder and f.version==1 and f.society_id==line.society_id and f.settlement_id==line.settlement_id
        and natural(f.region_id) and natural(f.year) and f.year==line.origin_year and f.year==founder.first_seen
        and not founder.birth_year and not founder.parent_id) then
        sort(view.personal)
        return view
    end
    local function context(row)
        if not (row and row.year>=f.year and (not line.untraced or row.year<line.untraced)) then return false end
        if row.region_id==f.region_id and (row.scope=="creator" or row.settlement_id==line.settlement_id
            and row.society_id==line.society_id) then return true end
        local other=include_counterparty and row.scope=="settlement" and row.status=="completed"
            and row.documented_scope and row.documented_scope.counterparty
        return other and other.id==line.settlement_id and other.society_id==line.society_id and other.region_id==f.region_id
    end
    for e in require("scripts.figure_evidence_archive").reader(w,line.society_id,false,true) do
        local a=House.evidence(e)
        if a and a.house==line.id and a.town==line.settlement_id and a.society==line.society_id and e.region_id==f.region_id then
            local actor=people[a.person]
            if witnessing(line,actor,e.year,year) and actor.name==a.name then
                local r=Chronicle.project_result(e,w.chronicle.entries)
                local c=r and card("person",activities[e.data.family],"completed","person:"..a.person..":"..e.id,e.year,r.title,r.body)
                if c then
                    c.family,c.group=a.family,DutyCatalog[a.family].group
                    c.holder_id,c.holder_name,c.action,c.action_id,c.receipt_ref=a.person,a.name,e.data.family,a.project,e.ref
                    c.settlement_id,c.society_id,c.region_id=a.town,a.society,e.region_id
                    c.chapter_id=e.id
                    c.compact_evidence=e.compact_evidence or nil
                    add(view.personal,c)
                end
            end
        end
        local c=not e.compact_evidence and M.chapter(w,e)
        if context(c) then add(c.scope=="creator" and view.creator or view.settlement,c) end
    end
    for _,c in ipairs(M.aid(w)) do
        if context(c) then add(view.settlement,c) end
    end
    for _,p in ipairs(Projects.active(w)) do
        local activity=activities[p.family]
        if activity and key(p.id) and natural(p.start_year) and natural(p.deadline)
            and p.start_year<=year and p.deadline>=year and number(p.completed) and natural(p.work)
            and p.completed<p.work then
            local c=card("settlement",activity,"pending","project:"..p.id,p.start_year,title[activity],
                "Проект записан как действующий. Завершение ещё не подтверждено.")
            c.settlement_id,c.society_id,c.region_id=p.town,p.actor,p.region
            c.action,c.action_id=p.family,p.id
            if p.family=="partnership" then c.family="pact" end
            if p.family=="workshop_program" then c.family="knowledge" end
            if context(c) then add(view.settlement,c) end
        end
    end
    sort(view.personal);sort(view.settlement);sort(view.creator)
    return view
end
return M
