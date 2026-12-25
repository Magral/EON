-- Two separate ledgers: retained signed work of the members, and options of
-- their settlement *now*. Never a house score, occupation, property or right.
local House=require "scripts.house_duties"
local Archive=require "scripts.figure_evidence_archive"
local Local=require "scripts.colony_house_identity"
local M={}
local function exact(t,k,id)
    local f
    for _,v in ipairs(t or {}) do if v[k]==id then if f then return end;f=v end end
    return f
end
local function site(w,l)
    if type(l)~="table" or not w.civilization.figures then return end
    if l.colony then return Local.site(w,l) end
    local f=l.founding
    if f and f.version==1 and f.region_id and f.society_id==l.society_id and f.settlement_id==l.settlement_id and f.year==l.origin_year
        and exact(w.civilization.figures.lines,"id",l.id)==l and exact(w.civilization.figures.lines,"settlement_id",l.settlement_id)==l then return f end
end
-- Deliberately reports a lower bound: an expired Chronicle entry cannot be
-- reconstructed from the family name. Local registers retain at most the
-- last evicted receipt per person; the origin register is bounded too.
function M.read(w,l)
    local s=site(w,l);if not s then return end
    local year=w.meta.year
    local known=Local.members(l,year)
    local by_id,by_ref,rows={},{},{}
    local function ingest(e)
        if e and e.id and e.ref then
            by_id[e.id]=(by_id[e.id] or 0)+1;by_ref[e.ref]=(by_ref[e.ref] or 0)+1
            if e.kind=="strategic_work" then rows[#rows+1]=e end
        end
    end
    for e in Archive.reader(w,l.society_id,false,not l.colony) do ingest(e) end
    if l.colony then
        for i,p in ipairs(l.people) do if p.last_paid_role then ingest(Archive.local_personal(w,l,p,i)) end end
    end
    local out={craft=0,pact=0,projects={},region=s.region_id,town=l.settlement_id,society=l.society_id,year=year}
    local blocked,signature={},{}
    for _,e in ipairs(rows) do
        local a=House.evidence(e)
        if a then
            local prior=signature[a.project]
            if prior and (a.house~=prior.house or a.town~=prior.town or a.society~=prior.society or a.family~=prior.family
                or e.region_id~=prior.region) then blocked[a.project]=true
            else signature[a.project]={house=a.house,town=a.town,society=a.society,family=a.family,region=e.region_id} end
        end
        if a and a.house==l.id and a.town==out.town and a.society==out.society and e.region_id==out.region then
            local i=tonumber(a.person:match("%.(%d+)$"));local p=i and known(i)
            local spent=e.data.measure.materials
            if p and p.id==a.person and p.name==a.name and not require("scripts.figure_observation_end").paid_by(p,e.year) then
                -- This later receipt is not a personal stage. Earlier certified work on the same job remains.
            elseif by_id[e.id]~=1 or by_ref[e.ref]~=1 or not p or p.id~=a.person or p.name~=a.name
                or e.year<l.origin_year or e.year>year or not p.adult_year or e.year<p.adult_year
                or p.death_year and e.year>p.death_year or l.untraced and e.year>=l.untraced
                or a.family=="pact" and math.abs(spent-.04)>1e-8 or a.family=="craft" and spent>.20+1e-8 then
                blocked[a.project]=true
            else
                local j=out.projects[a.project] or {family=a.family,stages={},other=e.data.other,destination=e.data.destination}
                if j.family~=a.family or j.stages[a.stage] or j.other~=e.data.other or j.destination~=e.data.destination then blocked[a.project]=true end
                j.stages[a.stage]={who=p.id,year=e.year,id=e.id,archived=e.compact_evidence==true}
                j.last=math.max(j.last or 0,e.year);out.projects[a.project]=j
            end
        end
    end
    for id in pairs(blocked) do out.projects[id]=nil end
    for _,j in pairs(out.projects) do out[j.family]=out[j.family]+1 end
    return out
end
function M.work_text(v)
    if not v or v.pact+v.craft==0 then return end
    local r={}
    if v.craft>0 then r[#r+1]="оснащение мастерской: "..v.craft end
    if v.pact>0 then r[#r+1]="поддержка обмена: "..v.pact end
    return "Поручения рода по записям · "..table.concat(r," · ")
end
-- No simulated permissions here. Snapshot the ordinary revalidated Turn
-- commands, keeping the act, issuer, consent AND supply as separate fields.
function M.next(w,l)
    local s=site(w,l);if not s then return end
    local region=s.region_id; local r={projects={},passages={},expired={}}
    local T=require "scripts.civilization_turn"
    local function here(q) return q.town==l.settlement_id and q.actor==l.society_id and q.region==region end
    for _,q in ipairs(T.strategic_offers(w,region)) do
        if here(q) and q.available==true then
            r.projects[#r.projects+1]={key=q.key,family=q.family,field=q.field,stamp=q.stamp,
                cost=q.cost,materials=q.materials,destination=q.destination}
        end
    end
    for _,row in ipairs(require("scripts.passage_project_view").entries(w,region)) do
        local q=row.quote
        if here(q) and q.command~="close" then
            r.passages[#r.passages+1]={key=q.key,stamp=q.stamp,project=q.project,flow=row.flow,kind=q.kind,field=q.field,
                consent=q.consent,work_possible=q.work_possible,work_reason=q.work_reason,destination=q.destination,
                available=q.available,expires=q.expires,planned=q.plan and q.plan.year}
        end
    end
    for _,e in ipairs(T.passage_journal(w) or {}) do
        local d=e.data
        if e.kind=="passage_ended" and e.region_id==region and d and d.actor==l.society_id and d.town==l.settlement_id
            and d.phase==e.kind and d.measure and d.measure.reason=="expired" and d.project then
            r.expired[d.project]=e.year
        end
    end
    return r
end
-- A two-line cartouche reuses the introduction area. Prefer the
-- actual status of the exchange the family participated in, not a random
-- neighbouring route. Other settlement options are never called house jobs.
local obstacles={buyer_stock="покупателю пока хватает материалов",supplier_stock="у поставщика нет излишка",
    buyer_treasury="не хватает средств у покупателя"}
local refusals={no_consent="нет согласия",war="идёт война",border_tension="напряжённая граница"}
local works={workshop_retool="оснастить мастерскую",outreach_lesson="провести выездной урок",
    joint_research="начать совместное исследование",workshop_program="открыть курс мастерской",
    outreach_program="начать выездное обучение",partnership="поддержать обмен"}
function M.access_text(v,r)
    if not v or not r then return end
    for _,q in ipairs(r.passages) do
        if v.projects[q.project] and q.kind=="materials" then
            local terms={}
            if q.flow=="passage_sign" then terms[1]=refusals[q.consent] or (q.consent and "нет согласия" or "можно подписать договор")
            elseif q.planned then terms[1]="заказ назначен"
            else terms[1]="договор действует" end
            if q.work_reason then terms[#terms+1]=obstacles[q.work_reason] or "заказ пока невозможен"
            elseif q.work_possible and not q.planned then terms[#terms+1]="есть материал для заказа" end
            return ("У поселения · регион %d: "):format(q.destination)..table.concat(terms,"; ")
        end
    end
    local expired
    for project,year in pairs(r.expired) do if v.projects[project] then expired=math.max(expired or 0,year) end end
    if expired then return "У поселения · договор по этому обмену истёк в "..expired.."-м году" end
    local choices,used={},{}
    for _,q in ipairs(r.projects) do
        if works[q.family] and not used[q.family] and #choices<2 then used[q.family]=true;choices[#choices+1]=works[q.family] end
    end
    if #choices>0 then return "Поселение может "..table.concat(choices," или ") end
end
return M
