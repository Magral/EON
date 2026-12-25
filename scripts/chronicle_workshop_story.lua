-- Only ordinary receipts, two distinct projects: a named equipment duty
-- and later applied civic work. Never allocate the latter to the named actor.
local Project=require "scripts.chronicle_project_result"
local House=require "scripts.house_duties"
local Kin=require "scripts.figure_kin_story"
local M={}
local function near(a,b) return type(a)=="number" and type(b)=="number" and math.abs(a-b)<1e-8 end
local function kept(entries,e)
    if type(e)~="table" or type(e.id)~="number" or type(e.ref)~="string" then return end
    local unique
    for _,x in ipairs(entries) do
        if type(x)=="table" and (x.id==e.id or x.ref==e.ref) then
            if unique or e~=x then return end
            unique=true
        end
    end
    return unique
end
local function recorded_worker(world,source,entry,a)
    local match
    local roster=world.civilization and world.civilization.figures
    for _,l in ipairs(roster and roster.lines or {}) do
        if type(l)=="table" and l.id==a.house then
            local f=l.founding
            if match or l.society_id~=source.society_id or l.settlement_id~=a.town
                or type(f)~="table" or f.version~=1 or f.society_id~=l.society_id
                or f.settlement_id~=a.town or f.region_id~=source.region_id
                or type(f.year)~="number" or f.year>entry.year
                or l.untraced and l.untraced<=entry.year or type(l.people)~="table" then return end
            match=l
        end
    end
    if not match then return end
    local known=Kin.links(match,world.meta.year)
    for i=1,#match.people do
        local p=known(i)
        if p and p.id==a.person and p.name==a.name and type(p.adult_year)=="number"
            and p.first_seen<=p.adult_year and p.adult_year<=entry.year
            and require("scripts.figure_observation_end").paid_by(p,entry.year) and (not p.death_year or p.death_year>=entry.year) then return p.name end
    end
end
local function paid(world,source,summary,entries)
    if not kept(entries,source) then return end
    local e=summary and summary.paid_entry
    local a=House.evidence(e)
    local full=source.data.measure.last
    local fact=a and e.data.measure
    if not (a and a.family=="craft" and kept(entries,e) and e.id<source.id and e.year==source.year
        and e.year<=world.meta.year and type(full)=="table"
        and near(fact.materials,full.materials) and near(fact.material_before,full.material_before)
        and near(fact.material_after,full.material_after) and near(fact.industry_added,full.industry_added)) then return end
    return recorded_worker(world,source,e,a),full,fact
end
local function local_spend(m,receipt)
    return type(m.ordinary_town_spend)=="number" and m.ordinary_town_spend>0
        and m.ordinary_town_spend<math.huge and near(receipt.ordinary_town_spend,m.ordinary_town_spend)
end

-- The personal reader can use the same observed expense as the Chronicle,
-- but never infer it from a later stock or an appointment without payment.
function M.confirm_local_spend(world,entry)
    local entries=world and world.chronicle and world.chronicle.entries
    local holder=House.evidence(entry)
    if not (holder and holder.family=="craft" and not entry.compact_evidence
        and type(entries)=="table" and world.meta and type(world.meta.year)=="number") then return end
    local done
    for _,e in ipairs(entries) do
        if type(e)=="table" and e.kind=="strategic_finished" and type(e.data)=="table" and e.data.id==holder.project then
            if done then return end
            done=e
        end
    end
    local summary=done and Project.read(done,entries)
    if not (summary and summary.paid_entry==entry) then return end
    local name,m,receipt=paid(world,done,summary,entries)
    if name and local_spend(m,receipt) then return true end
end

function M.read(world,e,result)
    local entries=world and world.chronicle and world.chronicle.entries
    if not (type(entries)=="table" and world.meta and type(world.meta.year)=="number"
        and type(e)=="table" and e.kind=="strategic_finished" and type(e.data)=="table"
        and type(e.year)=="number" and e.year<=world.meta.year and result and kept(entries,e)) then return end
    if e.data.family=="workshop_retool" then
        local name,m,receipt=paid(world,e,result,entries)
        if name and local_spend(m,receipt) then
            return ("Обычные работы уже потребовали часть запасов. Из того, что осталось, поселение оплатило оснащение мастерской; за него отвечал %s. После этой работы производство усилилось."):format(name)
        end
    elseif e.data.family=="workshop_practical" then
        local source,native=result.prepared_by,result.technology_opening
        local prior=source and Project.read(source,entries)
        local name=prior and paid(world,source,prior,entries)
        -- The existing chain already checks the exact planned project,
        -- applied payment, knowledge threshold and native opening ID.
        if name and prior.applied_training==e and native and native.year==e.year and native.id<e.id
            and kept(entries,native) and source.year<e.year then
            local target=e.data.measure.last.native_technology
            local gap,arrival
            if target=="metallurgy" then gap="металлургии";arrival="освоить металлургию"
            else gap=("технологии «%s»"):format(native.detail);arrival=("освоить технологию «%s»"):format(native.detail) end
            return ("В %d-м за оснащение мастерской отвечал %s. К %d-му знаний для %s всё ещё не хватало. Поселение выделило материалы на отдельную практическую работу: она помогла обществу %s."):
                format(source.year,name,e.year,gap,arrival)
        end
    end
end
return M
