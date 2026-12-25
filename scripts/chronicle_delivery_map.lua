-- Historic coordinates as a read-only visit to the *current* main Globe.
-- No connection is drawn between the two markers: this is not a live route.
local Chronicle=require "scripts.chronicle_view"
local Sites=require "scripts.chronicle_passage_sites"
local M={}

function M.read(w,e,project)
    if type(e)~="table" or (e.kind~="passage_traded"
        and (type(e.data)~="table" or e.data.family~="partnership"
            or (e.kind~="strategic_work" and e.kind~="strategic_finished" and e.kind~="strategic_failed"))) then return end
    project=project or Chronicle.project_result(e,w.chronicle.entries)
    local p=Sites.read_shipment(w,e,project)
    if not p then return end
    local from=Chronicle.map_region(w.planet.map,p[1].region.id)
    local to=Chronicle.map_region(w.planet.map,p[2].region.id)
    if not (from and to and from~=to) then return end
    return {entry=e.id,year=p.shipment_year,goods=p.goods,amount=p.amount,
        sites={from,to},biomes={p[1].label,p[2].label}}
end

function M.active(host)
    local visit=host.history_visit_delivery
    if visit and host.world==visit.world and host.world_index==visit.slot
        and host.history_visit==visit.receipt.entry and host.view=="map" and host.layer=="biome" then
        return visit.receipt
    end
end

function M.draw(host,g,r,ui,project)
    local C=ui.colors
    local selected=host.selected_region
    local pins={{project(host,r.sites[1])},{project(host,r.sites[2])}}
    local ink={C.season,C.migration}
    local dx=(pins[1][1] or 0)-(pins[2][1] or 0)
    local dy=(pins[1][2] or 0)-(pins[2][2] or 0)
    local tight=pins[1][3] and pins[2][3] and dx*dx+dy*dy<29*29
    for i,p in ipairs(pins) do
        if p[3] and (not tight or selected==r.sites[i].id) then
            local x,y=p[1],p[2]
            local is_here=selected==r.sites[i].id
            local size=is_here and 33 or 26
            gui.set_inner_radius(ui.pie(host,x,y,size+4,size+4,C.background),size*.5-2)
            gui.set_inner_radius(ui.pie(host,x,y,size,size,ink[i]),size*.5-2.5)
            -- Outline only: don't cover a real settlement marker at the center.
        end
    end

    local x,w=g.side_left+g.side_width*.5,g.side_width
    local top,bottom=g.height-54,59
    ui.box(host,x,(top+bottom)*.5,w,top-bottom,C.border)
    ui.box(host,x,(top+bottom)*.5,w-2,top-bottom-2,C.panel)
    ui.box(host,x,top-1,w,2,C.accent)
    ui.text(host,x,top-28,"ПОСТАВКА ИЗ ХРОНИКИ",.62,C.selected)
    ui.text(host,x,top-53,("ГОД ПОСТАВКИ: %d"):format(r.year),.51,C.text)
    local amount=r.amount<.000005 and "менее 0,00001" or
        (("%.5f"):format(r.amount):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
    ui.text(host,x,top-75,(r.goods=="food" and "Пища: " or "Материалы: ")..amount.." ед.",.54,C.text)
    for i,region in ipairs(r.sites) do
        local y=top-126-(i-1)*78
        local is_here=selected==region.id
        local label=(i==1 and "1. ОТПРАВИТЕЛЬ" or "2. ПОЛУЧАТЕЛЬ").." · РЕГИОН "..region.id
        ui.button(host,x,y,w-24,36,label,i==1 and "history_delivery_from" or "history_delivery_to",is_here)
        ui.box(host,x-w*.5+14,y,3,33,ink[i])
        ui.text(host,x,y-28,(is_here and "На карте: " or "")..r.biomes[i],.51,is_here and C.text or C.muted)
    end
    ui.box(host,x,top-267,w-27,1,C.border)
    ui.text(host,x,top-288,"КАРТА ПОКАЗЫВАЕТ МЕСТНОСТЬ СЕЙЧАС",.43,C.muted)
    ui.text(host,x,top-309,"Метки показывают места из записи",.44,C.muted)
    ui.button(host,x,91,w-24,34,"ВЕРНУТЬСЯ К ЗАПИСИ","history_return",true)
    return true
end
return M
