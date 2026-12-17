-- Planet overlay only. The turn adapter owns every world mutation.
local Turn=require "scripts.civilization_turn"
local EON=require "scripts.eon"
local M={}
local aims={
    research="Усилить исследования в действующем учреждении.",
    partnership="Улучшить отношения, если поставки продолжатся.",
    dissemination="Передать часть знаний соседнему поселению.",
}
local stages={strategic_supported="ПОДДЕРЖАН",strategic_work="РАБОТЫ ИДУТ",
    strategic_finished="ЗАВЕРШЁН",strategic_failed="НЕ ЗАВЕРШЁН"}
local failures={
    strategic_unavailable="Не хватает ресурсов или изменились условия.",
    strategic_save_failed="Не удалось сохранить поддержку. Эхо не списано.",
    stale_strategic_quote="Условия изменились. Открой проект заново.",
}
local function finite(n)
    return type(n)=="number" and n==n and n>=0 and n<math.huge
end
local function number(n)
    return (("%.3f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function eligible(s)
    if type(Turn.strategic_offers)~="function" or type(Turn.support_project)~="function"
        or not s.turn_clock or s.story_book or s.view~="map" or s.layer~="biome"
        or s.save_blocked or s.turn_driving or s.turn_unsaved
        or s.creator_modal or s.legacy_modal or s.legacy_saved
        or s.history_visit or s.history_reading_site or s.story_map or s.story_step
        or s.story_wait or s.founding_read or s.figure_line then return false end
    local w=s.world
    if not (w and w.creator and not w.creator.pending and w.planet.map.regions[s.selected_region]) then return false end
    if w.planetary and w.planetary.outcome and not w.planetary.observing then return false end
    if w.planet.kalduzh_origin and EON.Civilization.k2_reserve_offer(w) then return false end
    local t=Turn.status(w)
    return not t or t.phase~="choice" and t.phase~="seeking"
end
local function current(s)
    local p=s.projects_sheet
    return p and eligible(s) and p.world==s.world and p.slot==s.world_index and p.region==s.selected_region and p or nil
end
local function valid(q,region)
    return type(q)=="table" and q.region==region and type(q.key)=="string" and q.stamp~=nil
        and type(q.title)=="string" and q.title~="" and finite(q.cost)
end
local function quotes(w,region)
    local items={}
    for _,q in ipairs(Turn.strategic_offers(w,region) or {}) do
        if valid(q,region) then items[#items+1]=q end
    end
    return items
end
local function state(s)
    local w,r=s.world,s.selected_region
    local cache=s.projects_preview
    local y,z,e=w.meta.year,w.planet.climate.season_index,w.creator.influence
    if cache and cache.world==w and cache.region==r and cache.year==y
        and cache.season==z and cache.echo==e then return cache.items,cache.active,cache.last end
    local a,entry
    for _,p in ipairs(Turn.strategic_active and Turn.strategic_active(w) or {}) do
        if p.region==r then a=p;break end
    end
    local rows=Turn.strategic_journal and Turn.strategic_journal(w) or {}
    for i=#rows,1,-1 do
        local e=rows[i]
        if e.region_id==r and stages[e.kind] then entry=e;break end
    end
    local items=quotes(w,r)
    -- Avoid hashing the whole world on repeated map redraws.
    s.projects_preview={world=w,region=r,year=y,season=z,echo=e,items=items,active=a,last=entry}
    return items,a,entry
end
local function text(s,u,x,y,w,line,scale,ink)
    local n=u.text(s,x,y,line,scale,ink)
    gui.set_size(n,vmath.vector3(w/scale,57,0))
    gui.set_line_break(n,true)
end
local function subtitle(q)
    local parts={}
    if finite(q.years) then parts[#parts+1]="Срок: "..number(q.years).." г." end
    if finite(q.work) then parts[#parts+1]="Работы: "..number(q.work) end
    if finite(q.materials) then parts[#parts+1]="Материалы за работу: "..number(q.materials) end
    return table.concat(parts,"   ·   ")
end
local function scene(s,g,u)
    u.box(s,g.width*.5,g.height*.5,g.width,g.height,vmath.vector4(.012,.026,.046,.83))
    local hit=u.box(s,g.width*.5,g.height*.5,g.width,g.height,vmath.vector4(0,0,0,0))
    s.buttons[#s.buttons+1]={node=hit,action="projects_block"}
    local w=math.min(660,g.width-2*g.margin)
    local h=math.min(410,g.height-42)
    local x,y=g.width*.5,g.height*.5
    u.box(s,x,y,w+4,h+4,u.colors.accent_dark)
    u.box(s,x,y,w,h,u.colors.panel)
    u.box(s,x,y+h*.5-2,w-16,2,u.colors.selected)
    return x,y+h*.5,y-h*.5,w
end
function M.draw(s,g,u)
    s.projects_entry=nil
    if not eligible(s) then
        s.projects_sheet,s.projects_preview=nil,nil
        return
    end
    local p=current(s)
    if not p then s.projects_sheet=nil end
    local items,active,last=state(s)
    if not p then
        if #items==0 and not active and not last then return end
        s.projects_entry={world=s.world,slot=s.world_index,region=s.selected_region}
        u.button(s,g.side_left+g.side_width*.5,36,g.side_width-12,32,"ПРОЕКТЫ","projects_open",false)
        return
    end
    local x,top,bottom,w=scene(s,g,u)
    local c=u.colors
    u.text(s,x,top-29,"ПРОЕКТЫ   /   РЕГИОН "..p.region,.66,c.selected)
    u.text(s,x,top-52,"ЭХО: "..number(s.world.creator.influence).."   ·   ХОД ОСТАНОВЛЕН",.44,c.muted)
    u.button(s,x,bottom+24,172,32,"ЗАКРЫТЬ","projects_close",false)
    if p.result then
        local e=p.result
        text(s,u,x,top-103,w-48,p.result_title or "ПРОЕКТ",.68,c.text)
        u.text(s,x,top-148,(stages[e.kind] or "ЗАПИСЬ СОХРАНЕНА").."  ·  ГОД "..e.year,.55,c.selected)
        local m=e.data and e.data.measure
        if m and finite(m.echo) then
            u.text(s,x,top-183,"Эхо списано: "..number(m.echo),.52,c.text)
        end
        text(s,u,x,top-223,w-48,"Время не изменилось. Работы учитываются в будущих ходах.",.56,c.muted)
        u.button(s,x,bottom+67,214,32,"К СПИСКУ ПРОЕКТОВ","projects_list",false)
        return
    end
    if p.quote then
        local q=p.quote
        text(s,u,x,top-107,w-48,q.title,.68,c.text)
        u.text(s,x,top-151,subtitle(q),.49,c.muted)
        local goal=aims[q.family]
        if q.destination and s.world.planet.map.regions[q.destination] then
            goal=(goal and goal.." " or "").."Цель: регион "..q.destination.."."
        end
        if goal then text(s,u,x,top-183,w-56,goal,.48,c.accent) end
        local live
        for _,v in ipairs(items) do if v.key==q.key and v.stamp==q.stamp then live=v;break end end
        local can=live and live.available==true and s.world.creator.influence>=live.cost
        text(s,u,x,top-222,w-48,p.error or (can and "Поддержка не запускает ход."
            or "Сейчас поддержка недоступна."),.54,can and not p.error and c.muted or c.disaster)
        if can then
            u.button(s,x,bottom+105,280,36,"ПОДДЕРЖАТЬ · "..number(live.cost).." ЭХО","projects_confirm",true)
        end
        u.button(s,x,bottom+65,170,32,"К СПИСКУ","projects_list",false)
        return
    end
    -- A stable rendered snapshot, never an index into a newly ordered offer list.
    p.visible={}
    if #items==0 then
        u.text(s,x,top-106,"В ЭТОМ РЕГИОНЕ НЕТ НОВЫХ ПРЕДЛОЖЕНИЙ",.50,c.muted)
    end
    local pages=math.max(1,math.ceil(#items/2))
    local page=math.min(p.page,pages)
    for i=1,2 do
        local q=items[(page-1)*2+i]
        if q then
            local y=top-106-(i-1)*77
            local hit=u.box(s,x,y,w-40,67,c.panel_alt)
            s.buttons[#s.buttons+1]={node=hit,action="projects_pick_"..i}
            u.box(s,x,y+32,w-42,2,q.available and c.accent or c.border)
            text(s,u,x,y+8,w-88,q.title,.55,c.text)
            u.text(s,x,y-19,number(q.cost).." ЭХО"..(q.available and "   ·   ПОДРОБНЕЕ ›" or "   ·   НЕДОСТУПНО"),.43,c.muted)
            p.visible[i]=q
        end
    end
    if active then
        local progress=finite(active.completed) and finite(active.work)
            and "   ·   РАБОТЫ "..number(active.completed).."/"..number(active.work) or ""
        text(s,u,x,top-237,w-48,"В РАБОТЕ: "..(active.title or "ПРОЕКТ")..progress,.47,c.accent)
    end
    if last then
        text(s,u,x,top-266,w-48,"ПОСЛЕДНЯЯ ЗАПИСЬ: "..stages[last.kind].."   ·   ГОД "..last.year,.46,c.muted)
    end
    if pages>1 then
        u.button(s,x,bottom+68,210,32,"ЕЩЁ ПРОЕКТЫ  ·  "..page.."/"..pages,"projects_next",false)
    end
end
local function probe(s,what,id)
    if s.android_probe then
        local w=s.world
        print(("EON PROJECT UI %s seed=%s region=%s year=%d season=%d echo=%s id=%s"):format(
            what,w.meta.seed,s.selected_region,w.meta.year,w.planet.climate.season_index,w.creator.influence,tostring(id)))
    end
end
function M.action(s,action,persist)
    local p=current(s)
    if not p then s.projects_sheet=nil end
    if not p and not action:match("^projects_") then
        s.projects_preview=nil
        return false
    end
    if action=="projects_open" and not p then
        local a=s.projects_entry
        if a and eligible(s) and a.world==s.world and a.slot==s.world_index and a.region==s.selected_region then
            s.projects_preview=nil
            s.projects_sheet={world=s.world,slot=s.world_index,region=s.selected_region,page=1}
            if s.pixel_paint then s.pixel_paint.cam.drag=nil end
            probe(s,"OPEN")
        end
    elseif p then
        if action=="projects_close" then
            probe(s,"CLOSE")
            s.projects_sheet=nil
        elseif action=="projects_list" then
            p.quote,p.error,p.result,p.result_title=nil,nil,nil,nil
        elseif action=="projects_next" and not (p.quote or p.result) then
            local items=state(s)
            local n=math.max(1,math.ceil(#items/2))
            p.page=p.page%n+1
        elseif action=="projects_confirm" and p.quote and not p.result then
            local q=p.quote
            local previous=s.world
            local function save(w)
                if current(s)~=p or s.save_blocked then return false,"save_blocked" end
                return persist(w,p.slot)
            end
            local w,r=Turn.support_project(previous,q,save)
            if w then
                -- Support changes the ledger and Echo, not terrain, climate,
                -- population, routing or clock. Keep existing streamed geometry.
                local job=s.pixel_job
                if job and job.world==previous then job.world=w end
                s.world,p.world=w,w
                s.projects_preview=nil
                s.rng=EON.RNG.for_biosphere(w)
                if s.archive_previews then s.archive_previews[p.slot]=nil end
                p.quote,p.error,p.result,p.result_title=nil,nil,r,q.title
                probe(s,"SAVED",r and (r.ref or (r.data and r.data.id)))
            else
                s.projects_preview=nil
                p.error=failures[r] or "Не удалось поддержать проект."
                probe(s,"REJECTED",r)
            end
        elseif not (p.quote or p.result) then
            local i=tonumber(action:match("^projects_pick_(%d+)$"))
            if i and p.visible and p.visible[i] then
                p.quote,p.error=p.visible[i],nil
                probe(s,"DETAIL",p.quote.key)
            end
        end
    end
    if action~="projects_block" then s.scene_dirty=true end
    return true
end
return M
