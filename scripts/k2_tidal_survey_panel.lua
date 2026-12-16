-- Read-only adapter for the native survey plus presentation; never predicts winter.
local E=require "scripts.eon"
local Observe=require "pixel.observations"
local M={}

function M.read(world,site,town_id)
    local town,society=E.Civilization.region(world,site)
    if Observe.k2_habitat(town,society)~="tidal" or town.id~=town_id then return end
    local offer,receipt=E.TidalSurvey.offer(world),E.TidalSurvey.status(world)
    if not offer or offer.region_id~=site or offer.settlement_id~=town_id or offer.society_id~=society.id then offer=nil end
    if not receipt or receipt.region_id~=site or receipt.settlement_id~=town_id or receipt.society_id~=society.id then receipt=nil end
    return offer,receipt
end

function M.pending_id(world)
    local o=world.planet.kalduzh_origin
    local w=type(o)=="table" and o.supply_work
    local item=type(w)=="table" and w.tidal_survey
    if type(item)=="table" and item.status=="awaiting_winter" then return item.choice_id end
end

local function amount(n)
    return (string.format("%.3f",n):gsub("%.",","))
end

function M.draw(self,g,open,offer,receipt,n)
    local C=n.colors
    local x,y=g.width*.5,g.height*.5
    local w=math.min(754,g.width-2*g.margin)
    local h=348
    local box,text,button=n.box,n.text,n.button
    self.buttons={}
    local block=box(self,x,y,g.width,g.height,vmath.vector4(.010,.026,.043,.68))
    self.buttons[#self.buttons+1]={node=block,action="shore_survey_block"}
    box(self,x,y,w+2,h+2,C.migration)
    box(self,x,y,w,h,C.panel)
    text(self,x,y+149,"ОБСЛЕДОВАНИЕ БЕРЕГА",.75,C.accent)
    local data=receipt or (offer and offer.choice_id==open.id and offer)
    if data then
        text(self,x,y+123,"ДОМАШНИЙ БЕРЕГ "..data.region_id.."  ·  СОСЕДНИЙ БЕРЕГ "..data.target_region_id,
            .49,C.muted)
    else
        text(self,x,y+7,"Обследование больше недоступно.",.56,C.text)
        button(self,x,y-141,200,30,"К ОБЩИНЕ","shore_survey_close",false)
        return
    end

    local card_w=w*.445
    local function stage(cx,label,m)
        box(self,cx,y+27,card_w,146,C.border)
        box(self,cx,y+27,card_w-2,144,C.panel_alt)
        text(self,cx,y+82,label..(m and " · ГОД "..m.year or ""),.49,C.selected)
        box(self,cx,y+67,card_w-18,1,C.border)
        if not m then
            local message=receipt and receipt.status=="not_observed" and "Замер не состоялся" or "Замера ещё нет"
            text(self,cx,y+24,message,.55,C.muted)
            return
        end
        local function row(yy,name,r)
            text(self,cx,yy,name.." · "..r.region_id.."   "..amount(r.water_index),.47,C.text)
            text(self,cx,yy-19,r.water_condition and "В пределах модели" or "Вне водного условия модели",
                .45,r.water_condition and C.accent or C.selected)
        end
        row(y+48,"Домашний берег",m.home)
        row(y-5,"Соседний берег",m.refuge)
    end
    stage(x-w*.235,"ОСЕНЬ",data.autumn)
    stage(x+w*.235,"ЗИМА",receipt and receipt.winter)
    text(self,x,y-61,"Водный индекс из модели. Он не подтверждает, что можно перейти.",.47,C.muted)
    if receipt then
        text(self,x,y-88,"Списано дома: "..amount(receipt.payment.food).." корма  ·  "..
            amount(receipt.payment.minerals).." минералов (усл. ед.)",.46,C.text)
        local status=receipt.status=="awaiting_winter" and "Оплачено. Зимний замер появится после смены сезона."
            or receipt.status=="measured" and "Зимний замер сделан. Перемещения не было."
            or "Зимнего замера нет. Ранее сделанная оплата сохранилась."
        text(self,x,y-112,self.shore_survey_unsaved==receipt.choice_id and "Зимний замер пока не сохранён." or status,
            .45,C.accent)
        button(self,x,y-145,200,31,"К ОБЩИНЕ","shore_survey_close",false)
    else
        text(self,x,y-87,"Цена дома: "..amount(data.food_cost).." корма  ·  "..
            amount(data.mineral_cost).." минералов (усл. ед.). Эхо не нужно.",.45,C.text)
        if self.shore_survey_error then text(self,x,y-111,self.shore_survey_error,.46,C.selected) end
        button(self,x-w*.232,y-145,card_w,31,"ОПЛАТИТЬ ОБСЛЕДОВАНИЕ","shore_survey_pay",true)
        button(self,x+w*.232,y-145,card_w,31,"К ОБЩИНЕ","shore_survey_close",false)
    end
end
-- The Chronicle must not use a generic 'civilization' or futuristic atlas
-- for a measured coast. Keep the four observed model categories visible.
function M.chronicle(self,x,y,w,h,event,n)
    local C=n.colors
    local box,text=n.box,n.text
    local d=event.data
    box(self,x,y,w,h,C.panel_alt)
    if type(d)~="table" or type(d.target_region_id)~="number"
        or type(d.autumn_home_in_range)~="boolean" or type(d.autumn_other_in_range)~="boolean"
        or type(d.winter_home_in_range)~="boolean" or type(d.winter_other_in_range)~="boolean" then
        text(self,x,y,"СРАВНЕНИЕ НЕ СОХРАНИЛОСЬ",.43,C.muted)
        return
    end
    local top=y+h*.5
    local left,right=x-w*.23,x+w*.23
    local cw=w*.432
    text(self,x,top-h*.12,"ВОДНОЕ УСЛОВИЕ МОДЕЛИ",h>180 and .56 or .39,C.accent)
    local function stage(cx,label,home,other)
        box(self,cx,y-h*.07,cw,h*.64,C.panel)
        text(self,cx,top-h*.31,label,h>180 and .54 or .40,C.selected)
        local function row(iy,region,passed)
            text(self,cx,iy,"РЕГИОН "..region,h>180 and .45 or .35,C.muted)
            text(self,cx,iy-h*.10,passed and "В ПРЕДЕЛАХ" or "ВНЕ УСЛОВИЯ",
                h>180 and .49 or .355,passed and C.accent or C.selected)
        end
        row(top-h*.46,event.region_id,home)
        row(top-h*.70,d.target_region_id,other)
    end
    stage(left,"ОСЕНЬ",d.autumn_home_in_range,d.autumn_other_in_range)
    stage(right,"ЗИМА",d.winter_home_in_range,d.winter_other_in_range)
end

-- No line, moving marker, or new settlement icon: these are two measurements.
function M.map_visit(self,g,event,site,n,point)
    local box,text,pie,button,C=n.box,n.text,n.pie,n.button,n.colors
    local accent=C.selected
    local compare=C.migration
    local function ring(id,color,size)
        local x,y,visible=point(self,self.world.planet.map.regions[id])
        if not visible then return false end
        local shade=pie(self,x,y,size+5,size+5,C.background)
        gui.set_inner_radius(shade,math.floor(size*.33))
        local outline=pie(self,x,y,size,size,color)
        gui.set_inner_radius(outline,math.floor(size*.40))
        return true
    end
    local secondary=ring(site.comparison_region_id,compare,19)
    local primary=ring(site.region_id,accent,27)
    if primary and self.android_probe and self.tidal_history_probe~=event then
        self.tidal_history_probe=event
        print(("EON TIDAL SURVEY MAP event=%d home=%d comparison=%d shown=%s year=%d season=%d"):format(
            event.id,site.region_id,site.comparison_region_id,tostring(secondary),self.world.meta.year,
            self.world.planet.climate.season_index))
    end
    local x,w=g.side_left+g.side_width*.5,g.side_width-12
    local top=g.height-54
    box(self,x,(top+59)*.5,w+12,top-59,C.panel)
    box(self,x,top-1,w+12,2,compare)
    text(self,x,top-24,"ДВА БЕРЕГА КАЛЬДУЖЕЙ",.60,accent)
    text(self,x,top-49,"ЗАМЕРЫ  ·  ГОД "..site.year,.48,C.muted)
    box(self,x-w*.386,top-83,13,3,accent)
    text(self,x,top-83,"Домашний берег  ·  "..site.region_id,.54,C.text)
    box(self,x-w*.386,top-108,13,3,compare)
    text(self,x,top-108,"Соседний берег  ·  "..site.comparison_region_id,.54,C.text)
    local h=math.min(208,top-254)
    M.chronicle(self,x,top-129-h*.5,w,h,event,n)
    text(self,x,top-146-h,"Это замеры, а не путь.",.48,C.muted)
    button(self,x,92,w-10,34,"ВЕРНУТЬСЯ К ЗАПИСИ","history_return",true)
    return true
end

return M
