-- Read-only presentation. The strategic panel alone resolves quote keys and confirms orders.
local Art=require "scripts.chronicle_art"
local M={}
local RH,OH,NOTE=50,51,31
local function base(card)
    return 139+#card.rows*RH+(card.note and NOTE or 0)
end
function M.page_size(card)
    return math.max(1,math.min(3,math.floor((444-base(card)-24)/OH)))
end
local function label(s,u,x,y,value,scale,color,anchor,width)
    local n=u.text(s,x,y,value,scale,color)
    if gui.set_pivot then gui.set_pivot(n,anchor=="right" and gui.PIVOT_E or gui.PIVOT_W) end
    if width then
        -- Map font is drawn at 1.20x the requested scale.
        gui.set_size(n,vmath.vector3(width/(1.20*scale),40/(1.20*scale),0))
        gui.set_line_break(n,true)
    end
end
-- Conventional pictograms for the actual quote, never a scene or a promise of goods.
local function mark(s,u,x,y,q)
    local c=u.colors
    local book=q and (q.kind=="schools" or q.family=="dissemination" or q.family=="research")
    local stock=q and q.kind=="materials"
    local ink=book and c.accent or stock and c.selected or c.text
    u.box(s,x,y,32,28,c.panel)
    if book then
        u.box(s,x-5,y+1,8,12,ink);u.box(s,x+5,y+1,8,12,ink)
        u.box(s,x,y-6,3,4,ink);u.box(s,x-5,y+2,4,1,c.panel);u.box(s,x+5,y+2,4,1,c.panel)
    elseif stock then
        u.box(s,x,y+4,10,5,ink);u.box(s,x-6,y-3,10,5,ink);u.box(s,x+6,y-3,10,5,ink)
    else
        u.box(s,x-3,y+1,10,13,ink);u.box(s,x+4,y-4,9,3,ink)
        u.box(s,x-3,y+2,5,2,c.panel)
    end
end
-- Only distinguish a live offer when the exact, still-available quote supports it.
-- Consent, limits, and historical failure notes keep their original wording.
local function offer_line(offer,item,q)
    if not q or item.flow~="passage_sign" or q.work_possible~=true or q.consent
        or type(q.destination)~="number" or q.destination<1 then return offer.body end
    if q.kind=="materials" and type(q.current_amount)=="number" and q.current_amount>0 and q.current_amount<math.huge then
        local shown=("%.3f"):format(q.current_amount)
        local amount=(shown:gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
        local limit=q.current_amount<.001 and "Меньше 0,001" or
            (math.abs(q.current_amount-tonumber(shown))<1e-9 and "До " or "Примерно ")..amount
        return ("%s ед. из региона %d. Поставка по отдельному заказу."):format(limit,q.destination)
    elseif q.kind=="schools" then
        return ("Обучение в регионе %d. Занятия назначаются отдельно."):format(q.destination)
    end
    return offer.body
end
function M.draw(s,g,u,scene,p,card,items,first,last)
    local count=math.max(0,last-first+1)
    local x,top,bottom,w=scene(s,g,u,base(card)+(count>0 and 24+count*OH or 0))
    local left,right=x-w/2+22,x+w/2-22
    local c=u.colors
    label(s,u,left,top-20,"ПОСЛЕДСТВИЯ МОЕГО ВЫБОРА   /   РЕГИОН "..p.region,.46,c.selected)
    label(s,u,left,top-43,card.label,.79,c.text)
    label(s,u,left,top-64,"ВРЕМЯ СТОИТ",.46,c.muted)
    -- Not a picture of the historical transaction. Show the real present habitat
    -- only when this card and the selected authoritative site agree.
    local site=(s.world.planet.map.regions or {})[p.region]
    if w>=540 and s.selected_region==p.region and card.region==p.region and gui.set_material
        and site and Art.habitat_region(s.world,site)==site then
        local hw,hh=170,58
        u.box(s,right-hw/2,top-41,hw+2,hh+2,c.border)
        Art.habitat(s,site,right-hw/2,top-41,hw,hh,
            {box=u.box,text=u.text,colors=c,panorama=true,local_climate=true,meadow_bank=true},false)
        u.box(s,right-hw/2,top-62,hw,16,c.panel)
        u.text(s,right-hw/2,top-62,"СРЕДА РЕГИОНА · "..s.world.meta.year.." Г.",.42,c.muted)
    end
    u.box(s,x,top-79,w-44,1,c.border)
    local y=top-87
    -- A chronological spine, not a progress meter: an unfulfilled order is not a win.
    if #card.rows>1 then u.box(s,left+5,y-7-(#card.rows-1)*RH/2,1,(#card.rows-1)*RH,c.border) end
    for i,r in ipairs(card.rows) do
        local ink=i==1 and c.selected or c.accent
        u.box(s,left+5,y-7,9,9,ink)
        if i>1 then u.box(s,left+5,y-7,5,5,c.panel) end
        label(s,u,left+22,y-7,r.heading,.50,ink)
        label(s,u,left+22,y-29,r.body,.58,c.text,nil,w-68)
        y=y-RH
    end
    if card.note then
        label(s,u,left+22,y-9,card.note,.50,c.muted,nil,w-68);y=y-NOTE
    end
    if count>0 then
        u.box(s,x,y+1,w-44,1,c.border)
        label(s,u,left,y-11,"ДОСТУПНО СЕЙЧАС",.47,c.selected)
        label(s,u,right,y-11,"ОТКРЫТЬ УСЛОВИЯ",.44,c.muted,"right")
        y=y-46
        for i=first,last do
            local offer=card.nexts[i]
            -- One full-height touch target; no miniature or line captures a separate tap.
            u.button(s,x,y,w-44,45,"","projects_choice_next_"..i,false)
            local item=items[offer.index]
            local raw=item and item.quote
            local live=raw and raw.key==offer.key and raw.stamp==offer.stamp and raw
            mark(s,u,left+25,y,live)
            label(s,u,left+51,y+8,offer.heading,.64,c.text)
            label(s,u,left+51,y-10,offer_line(offer,item,live),.49,c.muted)
            label(s,u,right-12,y,"›",.85,c.accent,"right")
            y=y-OH
        end
    end
    return x,bottom,w
end
return M
