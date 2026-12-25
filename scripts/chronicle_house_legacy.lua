-- A consequence of an actual completed house duty can belong to a settlement
-- after the named worker's death. Never attribute a civic contract or its use
-- to their house, the worker, or one of their relatives.
local Passage=require "scripts.chronicle_passage_result"
local Projects=require "scripts.chronicle_project_result"
local House=require "scripts.house_duties"
local Kin=require "scripts.figure_kin_story"
local M={}
local elapsed={"год","два года","три года","четыре года","пять лет","шесть лет",
    "семь лет","восемь лет","девять лет","десять лет"}
local function later(from,year,again)
    local time=elapsed[year-from]
    return time and ((again and "Ещё через " or "Через ")..time) or ("В %d-м"):format(year)
end
local function exact_entry(entries,e)
    local found
    for _,x in ipairs(entries) do
        if type(x)=="table" and (x.id==e.id or x.ref==e.ref) then
            if found or x~=e then return end
            found=true
        end
    end
    return found
end
local function person_at(w,e,owner,year)
    local line
    local f=w.civilization and w.civilization.figures
    for _,x in ipairs(f and f.lines or {}) do
        if type(x)=="table" and x.id==owner.house then
            local founding=x.founding
            if line or x.society_id~=e.society_id or x.settlement_id~=owner.town
                or type(founding)~="table" or founding.version~=1
                or founding.society_id~=e.society_id or founding.settlement_id~=owner.town
                or founding.region_id~=e.region_id or type(founding.year)~="number"
                or founding.year>year or x.untraced and x.untraced<=e.year then return end
            line=x
        end
    end
    if not line or type(line.people)~="table" then return end
    local known=Kin.links(line,w.meta.year)
    for i=1,#line.people do
        local p=known(i)
        if p and p.id==owner.person and p.name==owner.name and p.status=="dead"
            and p.death_year>year and p.death_year<e.year and type(p.adult_year)=="number"
            and p.first_seen<=p.adult_year and p.adult_year<=year then return p end
    end
end
-- Called only in the actual paid outcome chapter, not on earlier work or the
-- signing. The retained chronology is cut at this chapter's own boundary.
function M.read(w,e,result)
    local entries=w and w.chronicle and w.chronicle.entries
    if not (type(entries)=="table" and w.meta and type(e)=="table"
        and (e.kind=="passage_traded" or e.kind=="passage_trained") and result and result.contract
        and type(e.year)=="number" and type(w.meta.year)=="number" and e.year<=w.meta.year
        and exact_entry(entries,e)) then return end
    local history={}
    for _,x in ipairs(entries) do
        if type(x)=="table" and type(x.id)=="number" and type(x.year)=="number"
            and x.id<=e.id and x.year<=e.year then history[#history+1]=x end
    end
    local verified=Passage.read(e,history)
    local contract=verified and verified.contract
    if contract~=result.contract or not exact_entry(history,contract) then return end
    local origin=Passage.project_pair(contract,history)
    local report=origin and Projects.read(origin,history)
    local last=report and report.paid_entry
    local owner=House.evidence(last)
    if not (owner and owner.family=="pact" and owner.stage==2 and last.year==origin.year
        and last.id<origin.id and origin.id<contract.id and contract.id<e.id
        and exact_entry(history,origin) and exact_entry(history,last)) then return end
    local first
    for _,x in ipairs(history) do
        local a=type(x.data)=="table" and x.data
        if x.kind=="strategic_work" and a and a.id==owner.project and x~=last then
            if first then return end
            first=x
        end
    end
    local start=House.evidence(first)
    if not (start and start.family=="pact" and start.stage==1 and start.house==owner.house
        and start.person==owner.person and start.name==owner.name and start.town==owner.town
        and start.society==owner.society and first.region_id==last.region_id and first.id<last.id
        and first.year<last.year and first.data.other==last.data.other
        and first.data.partner==last.data.partner and first.data.destination==last.data.destination
        and exact_entry(history,first)) then return end
    local remembered=person_at(w,e,owner,first.year)
    if not remembered or origin.year>=remembered.death_year then return end
    if not result.legacy_consequence then return end
    return ("В %d-м завершился обмен с соседями, за который отвечал %s. %s его не стало. %s %s благодаря договору, выросшему из того обмена."):
        format(origin.year,remembered.name,later(origin.year,remembered.death_year),
            later(remembered.death_year,e.year,true),result.legacy_consequence)
end
return M
