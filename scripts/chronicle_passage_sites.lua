-- Only the two authenticated sites of the same exchange/permit chain.
-- The terrain is the present-day map, not a reconstruction of activity.
local Chronicle=require "scripts.chronicle_view"
local Art=require "scripts.chronicle_art"
local Geography=require "scripts.figure_settlement_story"
local M={}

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
    local a,b=Geography.place(w,signed.region_id),Geography.place(w,signed.data.destination)
    if a and b and a.region.id~=b.region.id
        and Art.habitat_region(w,a.region) and Art.habitat_region(w,b.region) then
        return {a,b}
    end
end

function M.draw(self,places,x,y,w,h,ui)
    local C=ui.colors
    local top=y+h*.5
    local left=w-8
    local step=(h-62)*.5
    local paint=ui.habitat or Art.habitat
    local layout={box=ui.box,text=ui.text,colors=C,panorama=true,civic=true}
    ui.box(self,x,y,w,h,C.panel_alt)
    ui.text(self,x,top-14,"ВИДЫ МЕСТ",.60,C.accent)
    for i,place in ipairs(places) do
        local lid=top-29-(i-1)*step
        local img=step-22
        paint(self,place.region,x,lid-img*.5,left,img,layout,false)
        ui.text(self,x,lid-img-9,("РЕГИОН %d · %s"):format(place.region.id,place.label),.52,C.text)
    end
    ui.text(self,x,top-h+14,"ПО ТЕКУЩИМ БИОМАМ · НЕ СНИМОК СОБЫТИЯ",.44,C.muted)
end
return M
