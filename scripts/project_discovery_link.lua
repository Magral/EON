-- Linking a receipt is presentation only. The dated technology event must
-- already exist in the ordinary civilization journal and have a paid chain.
local Result=require "scripts.chronicle_project_result"
local M={}
local function text(x) return type(x)=="string" and x~="" end
local function number(x) return type(x)=="number" and x>=1 and x<math.huge and x%1==0 end

local function receipt(raw)
    local d=type(raw)=="table" and raw.data
    local m=type(d)=="table" and type(d.measure)=="table" and d.measure.last
    if type(m)=="table" and raw.kind=="strategic_finished" and d.stage==raw.kind
        and d.family=="workshop_practical" and text(raw.ref) and number(raw.year) and number(raw.region_id)
        and text(d.id) and text(d.town) and text(d.actor) and raw.civilization_id==d.actor
        and m.native_opened==true and text(m.native_ref) then return d,m end
end

function M.read(world,region,raw,journal)
    local d,m=receipt(raw)
    local entries=type(world)=="table" and world.chronicle and world.chronicle.entries
    if not (d and type(entries)=="table" and type(journal)=="table"
        and type(world.meta)=="table" and number(world.meta.year)
        and raw.year<=world.meta.year and raw.region_id==region) then return end
    local retained
    for _,row in ipairs(journal) do
        if type(row)=="table" and (row.ref==raw.ref or row.kind==raw.kind and type(row.data)=="table"
            and row.data.family==d.family and row.data.id==d.id) then
            local q,last=receipt(row)
            if retained or not q or row.ref~=raw.ref or q.id~=d.id or row.year~=raw.year
                or row.region_id~=region or q.town~=d.town or q.actor~=d.actor
                or last.native_ref~=m.native_ref then return end
            retained=true
        end
    end
    if not retained then return end
    local applied
    for _,e in ipairs(entries) do
        if type(e)=="table" and (e.ref==raw.ref or e.source=="strategy" and e.kind==raw.kind
            and type(e.data)=="table" and e.data.family==d.family and e.data.id==d.id) then
            local q=e.data
            if applied or e.ref~=raw.ref or e.source~="strategy" or e.kind~=raw.kind
                or not number(e.id) or e.year~=raw.year or e.region_id~=region or e.society_id~=d.actor
                or type(q)~="table" or q.id~=d.id or q.stage~=d.stage or q.family~=d.family
                or q.town~=d.town or q.actor~=d.actor then return end
            applied=e
        end
    end
    if not applied then return end
    local result=Result.read(applied,entries)
    local opened=result and result.technology_opening
    if not (opened and result.prepared_by and number(opened.id) and opened.id==applied.related_id
        and opened.ref==m.native_ref and opened.source=="civilization" and opened.kind=="technology"
        and opened.society_id==d.actor and opened.year==raw.year) then return end
    return applied,opened
end
return M
