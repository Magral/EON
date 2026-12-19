-- The card observes one local wild cohort. Carried water is not a new basin pool.
local E=require "scripts.eon"
local M={}
local SEASON={"Весна","Лето","Осень","Зима"}

local function value(n)
    if type(n)~="number" or n~=n or n<0 or n==math.huge then return "—" end
    return (string.format("%.4f",n):gsub("%.",","))
end
function M.key(o)
    return o and (o.id or o.choice_id)
end
function M.read(world,site)
    local p=world.planet
    local config=p.shaorn_origin
    if type(config)~="table" or (site~=config.home_id and site~=config.pan_id) then return end
    local origin=E.ShaornWater.status(world)
    local api=E.ShaornCrossing
    if not origin or not api then return end
    local status=api.status(world)
    local offer=site==origin.home_id and api.offer(world) or nil
    if status and (status.from~=origin.home_id or status.to~=origin.pan_id) then status=nil end
    if offer and (offer.from~=origin.home_id or offer.to~=origin.pan_id or not M.key(offer)) then offer=nil end
    return origin,offer,status
end

function M.draw(self,g,origin,offer,receipt,n)
    local C=n.colors
    local x,w=g.side_left+g.side_width*.5,g.side_width-12
    local top=g.height-54
    local box,text,button=n.box,n.text,n.button
    box(self,x,(top+59)*.5,w+12,top-59,C.panel)
    box(self,x,top-1,w+12,2,C.season)
    text(self,x,top-25,"ШАОРНЫ  ·  СОЛОНЧАК",.64,C.selected)
    local at_home=self.selected_region==origin.home_id
    local a,b=origin.home_id,origin.pan_id
    text(self,x,top-49,at_home and ("ИСХОДНЫЙ УСТУП  ·  "..a) or ("СОЛОНЧАК  ·  "..b),.48,C.muted)
    box(self,x,top-85,w-10,32,C.panel_alt)
    text(self,x,top-85,"Пресная вода на уступе:  "..value(origin.potable.amount),.50,C.text)
    local phase=receipt and receipt.phase
    local arrival=phase=="arrived" and type(receipt.arrival)=="table" and receipt.arrival
    local depart=arrival and type(receipt.depart)=="table" and receipt.depart
    if arrival and depart then
        local y=top-126
        text(self,x,y,"ПЕРЕХОД ПОДТВЕРЖДЁН",.54,C.accent)
        text(self,x,y-28,"Уступ "..a.."  →  Солончак "..b,.59,C.selected)
        local stamp=(SEASON[arrival.season] or "").."  ·  ГОД "..tostring(arrival.year)
        text(self,x,y-53,stamp,.47,C.muted)
        box(self,x,y-108,w-12,91,C.panel_alt)
        text(self,x,y-77,"Вода на уступе:  "..value(depart.fresh_before).." → "..value(depart.fresh_after),.47,C.text)
        text(self,x,y-102,"Биомасса на солончаке:  "..value(arrival.destination_before).." → "..value(arrival.destination_after),.43,C.text)
        text(self,x,y-130,"Донесли с собой:  "..value(arrival.delivered).." усл. ед.",.50,C.migration)
        text(self,x,y-168,"Это вода в группе при прибытии,",.46,C.text)
        text(self,x,y-190,"не новый источник на солончаке.",.43,C.muted)
        if self.shaorn_crossing_unsaved then text(self,x,y-215,"Запись пока не сохранена.",.44,C.selected) end
        button(self,x,105,w-13,33,at_home and "К МЕСТУ ПРИХОДА" or "К ИСХОДНОМУ УСТУПУ","shaorn_map_flip",true)
    elseif phase=="queued" then
        text(self,x,top-131,"НАБЛЮДЕНИЕ ЗАПИСАНО",.55,C.accent)
        text(self,x,top-161,"Переход ещё не произошёл.",.53,C.text)
        text(self,x,top-184,"Исход определит следующий сезон.",.47,C.muted)
    else
        if phase=="held" then
            text(self,x,top-124,"ГРУППА НЕ ПЕРЕШЛА",.56,C.selected)
            text(self,x,top-151,"Воду на переход не списали.",.48,C.text)
        elseif phase=="observed" then
            text(self,x,top-124,"БЕЗ ВМЕШАТЕЛЬСТВА",.54,C.muted)
            text(self,x,top-151,"Переход не проводили.",.48,C.text)
        elseif phase=="arrived" then
            text(self,x,top-124,"ДАННЫЕ ПЕРЕХОДА НЕЧИТАЕМЫ",.49,C.muted)
        else
            text(self,x,top-124,"ПЕРЕХОДА ПОКА НЕ БЫЛО",.54,C.muted)
        end
        if offer then
            text(self,x,top-194,"При выходе возьмут "..value(offer.water_quote).." усл. ед. воды.",.45,C.text)
            text(self,x,top-216,"Погода может сорвать переход.",.44,C.muted)
            if self.shaorn_crossing_error then text(self,x,top-246,self.shaorn_crossing_error,.44,C.selected) end
            self.shaorn_card_offer={world=self.world,slot=self.world_index,site=a,id=M.key(offer)}
            button(self,x,123,w-13,33,"ПОДДЕРЖАТЬ ПЕРЕХОД","shaorn_crossing_carry",true)
            button(self,x,85,w-13,28,"НЕ ВМЕШИВАТЬСЯ","shaorn_crossing_observe",false)
        else
            text(self,x,top-190,"Ожидание пригодного сезона.",.45,C.muted)
        end
    end
    return true
end
return M
