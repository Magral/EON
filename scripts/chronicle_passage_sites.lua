-- The two authenticated sites of a transit chain, completed lesson or paid shipment.
-- The terrain is the present-day map, not a reconstruction of activity.
local Chronicle=require "scripts.chronicle_view"
local Art=require "scripts.chronicle_art"
local Geography=require "scripts.figure_settlement_story"
local Duty=require "scripts.house_duties"
local M={}

local function places(w,source,destination)
    local map=w and w.planet and w.planet.map
    if not (map and type(map.regions)=="table") then return end
    local a,b=Geography.place(w,source),Geography.place(w,destination)
    if a and b and a.region.id~=b.region.id
        and Art.habitat_region(w,a.region) and Art.habitat_region(w,b.region) then
        return {a,b}
    end
end

function M.read(w,event,project)
    if not project then return end
    -- The completed chapter can show verified scenery without advertising
    -- a new map action. Shipment navigation still uses read_shipment below.
    if event.kind=="strategic_finished" and project.continued_shipment and not project.signed_contract then
        local illustration=M.read_paid_exchange(w,event,project,true)
        if illustration then return illustration end
    end
    local signed
    if event.kind=="passage_signed" and project.support_project then
        signed=event
    elseif event.kind=="strategic_finished" then
        signed=project.signed_contract
    elseif project.contract then
        local c=Chronicle.project_result(project.contract,w.chronicle.entries)
        if c and c.support_project then signed=project.contract end
    end
    if not signed then return end
    return places(w,signed.region_id,signed.data.destination)
end

function M.read_lesson(w,event)
    local d=type(event)=="table" and event.data
    if not (type(d)=="table" and event.kind=="strategic_finished" and d.family=="outreach_lesson"
        and type(w)=="table" and type(w.chronicle)=="table" and type(w.chronicle.entries)=="table") then return end
    local proof=Chronicle.project_result(event,w.chronicle.entries)
    if not (proof and proof.recipient==d.destination and d.completed==1 and w.meta
        and type(w.meta.year)=="number" and event.year<=w.meta.year
        and d.measure.materials==d.measure.last.materials) then return end
    local found
    for _,row in ipairs(w.chronicle.entries) do
        if type(row)=="table" and (row.id==event.id or row.ref==event.ref
            or row.kind==event.kind and type(row.data)=="table" and row.data.id==d.id) then
            if row~=event or found then return end
            found=true
        end
    end
    if not found then return end
    -- A surviving settlement ID must still locate the recorded site. Do
    -- not require the town to survive, or to have the same owner now.
    local towns=w.civilization and w.civilization.settlements
    for _,town in ipairs(towns or {}) do
        if town.id==d.town and town.region_id~=event.region_id
            or town.id==d.other and town.region_id~=d.destination then return end
    end
    return places(w,event.region_id,d.destination)
end

local function positive(n)
    return type(n)=="number" and n>0 and n<math.huge
end
local function site(n) return positive(n) and n%1==0 end
local function id(v) return type(v)=="string" and v~="" end

-- The raw project journal carries civilization_id; a retained Chronicle
-- event carries society_id. Paid facts and the contract are separate.
local function paid_step(e,actor)
    local d=type(e)=="table" and e.data
    if not (type(d)=="table" and e.kind=="strategic_work" and d.stage==e.kind
        and d.family=="partnership" and (d.completed==1 or d.completed==2) and d.field==nil
        and id(actor) and d.actor==actor and id(d.partner) and d.partner~=actor
        and id(d.id) and site(e.year) and site(e.region_id) and site(d.destination) and d.destination~=e.region_id
        and id(d.town) and id(d.other) and d.town~=d.other and e.ref==d.id.."/"..e.kind.."/"..e.year
        and type(d.measure)=="table" and positive(d.measure.materials)) then return end
    local r=d.measure.route
    if not (type(r)=="table" and r.year==e.year and positive(r.amount)
        and (r.goods=="food" or r.goods=="materials")) then return end
    if r.from==d.town and r.from_region==e.region_id and r.to==d.other and r.to_region==d.destination
        or r.from==d.other and r.from_region==d.destination and r.to==d.town and r.to_region==e.region_id then
        return r
    end
end

local function recorded(w,event,source)
    if not (type(w)=="table" and type(w.meta)=="table" and type(w.meta.year)=="number"
        and type(w.chronicle)=="table" and type(w.chronicle.entries)=="table" and type(event)=="table"
        and event.source==source and site(event.id) and site(event.year) and event.year<=w.meta.year) then return end
    local retained
    for _,row in ipairs(w.chronicle.entries) do
        if type(row)=="table" and (row.id==event.id or row.ref==event.ref) then
            if retained or row~=event then return end
            retained=true
        end
    end
    return retained
end

-- Community work has no separate Chronicle chapter. Its existing outcome
-- can illustrate only its last paired receipt, without creating an entry.
local function latest_community_shipment(w,e,project)
    if not project or project.signed_contract or (e.kind~="strategic_finished" and e.kind~="strategic_failed") then return end
    local d=e.data
    local last=type(d)=="table" and d.family=="partnership" and type(d.measure)=="table" and d.measure.last
    local r=type(last)=="table" and last.route
    if not (id(d.id) and type(r)=="table" and not last.house_work and site(r.year) and r.year<=e.year) then return end
    local project_log=w.chronicle.strategic_projects
    local journal=type(project_log)=="table" and project_log.journal
    if type(journal)~="table" then return end
    local match,ref=nil,d.id.."/strategic_work/"..r.year
    for _,row in ipairs(journal) do
        if type(row)=="table" and (row.ref==ref or row.kind=="strategic_work" and row.year==r.year
            and type(row.data)=="table" and row.data.id==d.id) then
            if match then return end
            match=row
        end
    end
    local route=match and paid_step(match,match.civilization_id)
    if not (route and not match.data.measure.house_work and match.region_id==e.region_id
        and match.data.actor==d.actor and match.data.partner==d.partner and match.data.town==d.town
        and match.data.other==d.other and match.data.destination==d.destination and match.data.completed==d.completed
        and match.data.measure.materials==last.materials and r.from==route.from and r.to==route.to
        and r.from_region==route.from_region and r.to_region==route.to_region
        and r.goods==route.goods and r.amount==route.amount) then return end
    return route,match
end

-- Same retained payment for the map, illustration and prose. The evidence
-- is independent of whether the current geography can be painted.
function M.paid_exchange_record(w,event,project)
    local d=type(event)=="table" and event.data
    if not (type(d)=="table" and d.family=="partnership" and recorded(w,event,"strategy")) then return end
    local route,work
    if event.kind=="strategic_work" then
        if not Duty.evidence(event) then return end
        route,work=paid_step(event,event.society_id),event
    else
        route,work=latest_community_shipment(w,event,project)
    end
    if route then return route,work end
end

function M.previous_exchange(w,work)
    local d=work.data
    local expected=d.completed==2 and "strategic_work" or d.completed==1 and "strategic_supported"
    if not expected then return end
    local projects=w.chronicle.strategic_projects
    local log=type(projects)=="table" and projects.journal
    if type(log)~="table" then return end
    local earlier
    for _,row in ipairs(log) do
        if type(row)=="table" and row.kind==expected and type(row.data)=="table"
            and row.data.id==d.id and (expected=="strategic_supported" or row.data.completed==1) then
            local prior=row.data
            if earlier or not (row.region_id==work.region_id and row.civilization_id==d.actor and site(row.year)
                and row.year<work.year and prior.stage==expected and prior.family=="partnership" and prior.field==nil
                and prior.town==d.town and prior.other==d.other and prior.actor==d.actor and prior.partner==d.partner
                and prior.destination==d.destination and row.ref==d.id.."/"..expected.."/"..row.year) then return end
            earlier=row
        end
    end
    if not earlier then return end
    local copies=0
    for _,row in ipairs(log) do
        if type(row)=="table" and row.ref==earlier.ref then copies=copies+1 end
    end
    if copies~=1 then return end
    local measure=earlier.data.measure
    if expected=="strategic_supported" then
        if earlier.data.completed==0 and type(measure)=="table" and positive(measure.echo) then
            return earlier
        end
    else
        local route=paid_step(earlier,earlier.civilization_id)
        if route then return earlier,route end
    end
end

function M.read_paid_exchange(w,event,project,illustration)
    local route,work=M.paid_exchange_record(w,event,project)
    if illustration and not route and project and not project.signed_contract and event.kind=="strategic_finished"
        and project.continued_shipment==project.paid_entry and Duty.evidence(project.continued_shipment)
        and recorded(w,event,"strategy") and recorded(w,project.continued_shipment,"strategy") then
        work=project.continued_shipment
        route=paid_step(work,event.society_id)
    end
    if not route then return end
    -- Positions are recorded in actual delivery order, which can run
    -- opposite to the initiating project.
    local towns=w.civilization and w.civilization.settlements
    for _,town in ipairs(towns or {}) do
        if town.id==route.from and town.region_id~=route.from_region
            or town.id==route.to and town.region_id~=route.to_region then return end
    end
    local out=places(w,route.from_region,route.to_region)
    if out then
        out[1].role,out[2].role="ОТПРАВИЛИ","ПОЛУЧИЛИ"
        out.last_shipment=work~=event
        out.shipment_year,out.goods,out.amount=route.year,route.goods,route.amount
        return out
    end
end

-- A signature, a planned order and a school visit are not shipments.
function M.read_shipment(w,event,project)
    if event.kind~="passage_traded" then return M.read_paid_exchange(w,event,project) end
    if not recorded(w,event,"passage") then return end
    local proof=Chronicle.project_result(event,w.chronicle.entries)
    if not proof then return end
    local m=event.data.measure
    local out=places(w,m.posting.from_region,m.posting.to_region)
    if out then
        out.shipment_year,out.goods,out.amount=event.year,"materials",m.amount
        return out
    end
end

function M.draw(self,places,x,y,w,h,ui,lesson)
    local C=ui.colors
    local top=y+h*.5
    local left=w-8
    local step=(h-62)*.5
    local paint=ui.habitat or Art.habitat
    local exchange=places[1].role~=nil
    local layout={box=ui.box,text=ui.text,colors=C,panorama=true,civic=true,local_climate=lesson or exchange}
    ui.box(self,x,y,w,h,C.panel_alt)
    local title=places.last_shipment and "ПОСЛЕДНЯЯ ПОСТАВКА" or exchange and "МЕСТА ПОСТАВКИ" or "ВИДЫ МЕСТ"
    ui.text(self,x,top-14,title,.60,C.accent)
    for i,place in ipairs(places) do
        local lid=top-29-(i-1)*step
        local img=step-22
        paint(self,place.region,x,lid-img*.5,left,img,layout,false)
        local label=("РЕГИОН %d · %s"):format(place.region.id,place.label)
        if lesson then label=(i==1 and "ОТКУДА ПРИШЛИ · " or "ГДЕ ПРОШЁЛ УРОК · ")..label
        elseif exchange then label=place.role.." · "..label end
        ui.text(self,x,lid-img-9,label,.52,C.text)
    end
    local note=(lesson or exchange) and "ТЕКУЩАЯ СРЕДА · НЕ СНИМОК СОБЫТИЯ" or "ПО ТЕКУЩИМ БИОМАМ · НЕ СНИМОК СОБЫТИЯ"
    ui.text(self,x,top-h+14,note,.44,C.muted)
end
return M
