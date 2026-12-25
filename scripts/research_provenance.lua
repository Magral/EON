-- Optional evidence for the first project that made a school's field shareable.
-- The old funded_fields boolean remains the only gameplay gate.
local M={MODEL="eon:funded-study-source-v1"}
local fields={energy=true,engineering=true,biology=true,information=true}
local function positive(n) return type(n)=="number" and n>0 and n<math.huge end
local function int(n) return positive(n) and n%1==0 end
local function id(s) return type(s)=="string" and s~="" end
local function project_id(s) return id(s) and s:match("^project_[1-9]%d*$")~=nil end
local function near(a,b) return positive(a) and positive(b) and math.abs(a-b)<1e-8 end
local function ref(id,year) return id.."/strategic_finished/"..year end

local function completed(row,actor)
    local d=type(row)=="table" and row.data
    if type(d)~="table" or row.kind~="strategic_finished" or d.stage~=row.kind
        or not project_id(d.id) or not int(row.year) or not int(row.region_id)
        or not id(d.town) or not id(d.actor) or d.actor~=actor or not fields[d.field]
        or not int(d.completed) or row.ref~=ref(d.id,row.year) then return end
    local m=d.measure
    local last=type(m)=="table" and m.last
    if type(last)~="table" or m.reason~="completed" or not positive(last.knowledge)
        or not positive(last.materials) or not positive(m.knowledge) or not positive(m.materials) then return end
    return d,m,last
end

local function origin(row,actor)
    local d,_,last=completed(row,actor)
    if not d or (d.family~="research" and d.family~="joint_research") then return end
    local data={model=M.MODEL,project_id=d.id,ref=row.ref,family=d.family,year=row.year,
        actor=d.actor,town=d.town,region=row.region_id,field=d.field}
    if d.family=="joint_research" then
        if d.partner~=d.actor or not id(d.other) or d.other==d.town or not int(d.destination)
            or d.destination==row.region_id or last.teacher~=d.other or last.learner~=d.town
            or last.field~=d.field or not positive(last.teacher_work) or not positive(last.learner_work)
            or not positive(last.partner_materials) then return end
        data.teacher,data.teacher_region=d.other,d.destination
    elseif d.other~=nil or d.destination~=nil or d.partner~=nil then return end
    return data
end

local function validate(a,town,region,actor,field,year)
    if type(a)~="table" or a.model~=M.MODEL
        or not project_id(a.project_id) or not int(a.year) or not int(year) or a.year>=year
        or a.ref~=ref(a.project_id,a.year) or not id(a.town) or a.town~=town
        or not id(a.actor) or a.actor~=actor or not int(a.region) or a.region~=region
        or not fields[a.field] or a.field~=field then return end
    if a.family=="joint_research" then
        if not id(a.teacher) or a.teacher==town or not int(a.teacher_region)
            or a.teacher_region==region then return end
    elseif a.family~="research" or a.teacher~=nil or a.teacher_region~=nil then return end
    -- Copy only the typed payload, never references, current names or unrelated fields.
    return {model=M.MODEL,project_id=a.project_id,ref=a.ref,family=a.family,year=a.year,
        town=town,region=region,actor=actor,field=field,teacher=a.teacher,teacher_region=a.teacher_region}
end

local function duplicate(origins,a,field)
    for k,b in pairs(origins) do
        if k~=field and type(b)=="table" and (b.project_id==a.project_id or b.ref==a.ref) then return true end
    end
end

-- Called once by the committed completion, and only for a newly granted field.
function M.remember(town,row)
    local science=type(town)=="table" and town.science
    if type(science)~="table" or not int(town.region_id) then return end
    local o=origin(row,town.civilization_id)
    if not o or o.town~=town.id or o.region~=town.region_id or type(science.funded_fields)~="table"
        or science.funded_fields[o.field]~=true then return end
    local origins=science.funded_origins
    if origins==nil then origins={} elseif type(origins)~="table" then return end
    if origins[o.field]~=nil or duplicate(origins,o,o.field) then return end
    origins[o.field]=o
    science.funded_origins=origins
    row.data.measure.funded_access_opened=true
end

-- Invoked only after a real transfer. A missing or mismatched source never
-- changes the work, the cost, the boolean knowledge grant or the outcome.
function M.for_transfer(town,field,year)
    local q=type(town)=="table" and town.science
    local origins=type(q)=="table" and q.funded_origins
    if type(origins)~="table" or type(q.funded_fields)~="table" or q.funded_fields[field]~=true then return end
    local o=validate(origins[field],town.id,town.region_id,town.civilization_id,field,year)
    if o and not duplicate(origins,o,field) then return o end
end

local function transfer_facts(entry)
    if type(entry)~="table" or entry.source~="strategy" or not int(entry.id) then return end
    local d,m,last=completed(entry,entry.society_id)
    if not d or d.family~="dissemination" or not id(d.other) or d.other==d.town
        or not int(d.destination) or d.destination==entry.region_id or not id(d.partner)
        or last.from~=d.town or last.to~=d.other
        or not near(m.knowledge,last.knowledge) or not near(m.materials,last.materials) then return end
    return d,last
end

-- Read the completed transfer independently of a retained origin.
function M.transfer(entry)
    local d,last=transfer_facts(entry)
    if not d then return end
    return {event_id=entry.id,project_id=d.id,year=entry.year,field=d.field,
        from={town=d.town,actor=d.actor,region=entry.region_id},
        to={town=d.other,actor=d.partner,region=d.destination},
        knowledge=last.knowledge,materials=last.materials}
end

-- A genuine transfer may have typed source evidence even after the older
-- entry has aged out. Only source_chapter can return an openable chapter.
function M.witness(entry)
    local d,last=transfer_facts(entry)
    if not d then return end
    return validate(last.research_source,d.town,entry.region_id,d.actor,d.field,entry.year)
end

function M.source_chapter(entry,entries)
    local a=M.witness(entry)
    if not a or type(entries)~="table" then return end
    local found
    for _,p in ipairs(entries) do
        if type(p)=="table" and (p.ref==a.ref
            or p.source=="strategy" and p.kind=="strategic_finished"
                and type(p.data)=="table" and p.data.id==a.project_id) then
            local o=origin(p,p.society_id)
            if found or p.source~="strategy" or not int(p.id) or p.id>=entry.id
                or not o or p.data.measure.funded_access_opened~=true
                or o.ref~=a.ref or o.project_id~=a.project_id or o.family~=a.family or o.year~=a.year
                or o.actor~=a.actor or o.town~=a.town or o.region~=a.region or o.field~=a.field
                or o.teacher~=a.teacher or o.teacher_region~=a.teacher_region then return end
            found=p
        end
    end
    if found then
        local count=0
        for _,p in ipairs(entries) do
            if type(p)=="table" and p.id==found.id then count=count+1 end
        end
        if count==1 then return found end
    end
end
return M
