-- The two authenticated sites of a recorded transit chain or completed lesson.
-- The terrain is the present-day map, not a reconstruction of activity.
local Chronicle=require "scripts.chronicle_view"
local Art=require "scripts.chronicle_art"
local Geography=require "scripts.figure_settlement_story"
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

function M.draw(self,places,x,y,w,h,ui,lesson)
    local C=ui.colors
    local top=y+h*.5
    local left=w-8
    local step=(h-62)*.5
    local paint=ui.habitat or Art.habitat
    local layout={box=ui.box,text=ui.text,colors=C,panorama=true,civic=true,local_climate=lesson}
    ui.box(self,x,y,w,h,C.panel_alt)
    ui.text(self,x,top-14,"ВИДЫ МЕСТ",.60,C.accent)
    for i,place in ipairs(places) do
        local lid=top-29-(i-1)*step
        local img=step-22
        paint(self,place.region,x,lid-img*.5,left,img,layout,false)
        local label=("РЕГИОН %d · %s"):format(place.region.id,place.label)
        if lesson then label=(i==1 and "ОТКУДА ПРИШЛИ · " or "ГДЕ ПРОШЁЛ УРОК · ")..label end
        ui.text(self,x,lid-img-9,label,.52,C.text)
    end
    local note=lesson and "ТЕКУЩАЯ СРЕДА · НЕ СНИМОК СОБЫТИЯ" or "ПО ТЕКУЩИМ БИОМАМ · НЕ СНИМОК СОБЫТИЯ"
    ui.text(self,x,top-h+14,note,.44,C.muted)
end
return M
