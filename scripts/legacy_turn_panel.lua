-- Genuine held alternatives from the Book or an explicitly marked normal game.
local M={}
local function exact(v)
    return (("%.4f"):format(v):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function material(n) return exact(n).." ед. материалов" end
local function address(a)
    return "сектор "..a.region
end
local function label(a)
    if a.kind=="receive" then
        return "ПЕРЕЙТИ К СОСЕДЯМ  ·  "..address(a),
            a.count.." жителей  ·  "..material(a.cost).." из запасов общины"
    elseif a.kind=="resettle" then
        return "ОСНОВАТЬ НОВЫЙ ПОСЁЛОК  ·  "..address(a),
            a.count.." жителей  ·  "..material(a.cost).." из запасов общины"
    elseif a.kind=="negotiate" then
        return "ДОГОВОРИТЬСЯ О ПРОХОДЕ  ·  "..address(a),material(a.cost).."  ·  поставка не обещана"
    end
    return (a.kind=="exchange" and "ОБМЕНЯТЬСЯ С СОСЕДЯМИ" or a.via and "ПОЛУЧИТЬ ПИЩУ В ОБХОД" or "ПРИНЯТЬ ПОМОЩЬ")
        .."  ·  "..address(a), "+"..exact(a.benefit).." ед. пищи"
        ..(a.payment and "  ·  "..material(a.payment) or "")
        ..(a.via and "  ·  через сектор "..a.via or "")
end
M.label=label

function M.draw(s,g,q,ui)
    local box,text,button,C=ui.box,ui.text,ui.button,ui.colors
    local normal=s.legacy_modal and s.legacy_modal.mode=="community"
    local x,y=g.width/2,g.height/2
    box(s,x,y,g.width,g.height,vmath.vector4(.015,.026,.045,.85))
    local blocker=box(s,x,y,g.width,g.height,vmath.vector4(1,1,1,0))
    s.buttons[#s.buttons+1]={node=blocker,action="legacy_block"}
    local w,h=math.min(800,g.width-48),math.min(435,g.height-24)
    local top,bottom=y+h/2,y-h/2
    box(s,x,y,w+4,h+4,vmath.vector4(.24,.35,.37,1))
    box(s,x,y,w,h,vmath.vector4(.029,.073,.105,1))
    box(s,x,top-2,w-16,2,C.selected)
    text(s,x,top-21,"ХОД ОСТАНОВЛЕН  ·  РЕШЕНИЕ ОБЩИНЫ",.57,C.selected)
    text(s,x,top-52,(not normal or q.fact.hunger==true) and "У поселения не хватает пищи" or "Что решит община?",.88,C.text)
    text(s,x,top-78,("СЕКТОР %d  ·  РЕШЕНИЕ НА %d ГОД"):format(q.region,q.year),.61,C.accent)
    local f=q.fact
    local facts=normal and type(f.population)=="number" and type(f.food)=="number" and type(f.materials)=="number"
        and ("Жителей: %d  ·  Пища: %s  ·  Материалы: %s"):format(math.floor(f.population+.5),exact(f.food),exact(f.materials))
    text(s,x,top-101,facts or "Доступные варианты  ·  Пока никто не переехал, поставок ещё не было",.51,C.muted)
    local start=s.legacy_first or 1
    for i=start,math.min(start+2,#q.actions) do
        local title,details=label(q.actions[i])
        local row=top-137-(i-start)*61
        button(s,x,row,w-54,52,"","legacy_pick_"..i,false)
        text(s,x,row+8,title,.59,C.text)
        text(s,x,row-12,details,.49,C.muted)
    end
    if #q.actions>3 then
        button(s,x+w/2-103,bottom+101,154,26,("ЕЩЁ  ·  %d/%d"):format(math.ceil(start/3),math.ceil(#q.actions/3)),
            "legacy_more",false)
    end
    if s.legacy_error then text(s,x,bottom+92,s.legacy_error,.59,C.selected)
    elseif normal then text(s,x-w*.08,bottom+88,"Обычный сезон продолжится после выбора.",.54,C.muted)
    else text(s,x,bottom+89,"Время продолжится только после выбора. Решение изменит этот мир.",.55,C.muted) end
    if normal then
        local give=w*.405
        if q.can_delegate then button(s,x-w*.22,bottom+54,give,33,"ВЫБИРАЕТ ОБЩИНА","legacy_delegate",false) end
        if q.can_decline then button(s,x+w*.22,bottom+54,give,33,"БЕЗ ОСОБОГО ДЕЙСТВИЯ","legacy_decline",false) end
    else
        button(s,x,bottom+54,math.min(385,w-54),33,"ОСТАВИТЬ РЕШЕНИЕ ОБЩИНЕ","legacy_delegate",false)
    end
    button(s,x,bottom+18,208,27,"К КАРТЕ БЕЗ ВЫБОРА","legacy_back",false)
end

function M.result(s,g,receipt,ui)
    local x,y=g.width/2,g.height/2
    local C=ui.colors
    local voice_title,voice_body=require("scripts.story_situation_facts").describe(receipt)
    local story=voice_title and voice_body and ui.wrap
    local w,h=math.min(story and 730 or 680,g.width-48),story and 374 or 286
    ui.box(s,x,y,g.width,g.height,vmath.vector4(.015,.026,.045,.85))
    local blocker=ui.box(s,x,y,g.width,g.height,vmath.vector4(1,1,1,0))
    s.buttons[#s.buttons+1]={node=blocker,action="legacy_block"}
    ui.box(s,x,y,w+4,h+4,vmath.vector4(.24,.35,.37,1))
    ui.box(s,x,y,w,h,vmath.vector4(.029,.073,.105,1))
    ui.box(s,x,y+h*.5-2,w-16,2,C.selected)
    ui.text(s,x,y+(story and 156 or 116),("ИТОГ ХОДА  ·  СЕКТОР %d  ·  ГОД %d"):format(receipt.region,receipt.year),.62,C.accent)
    local title,detail,note
    local e=receipt.event or {}
    if receipt.status=="declined" then
        title="Особое действие не назначено"
        detail="Обычный сезон прошёл по своим правилам."
    elseif e.result=="moved" and type(e.moved)=="number" and e.moved>0 and type(e.other_region)=="number" then
        title="Переселились: "..exact(e.moved).." чел."
        detail=("Из сектора %d в сектор %d"):format(e.region,e.other_region)
        if type(e.cost)=="number" then note="Израсходовано "..material(e.cost) end
    elseif type(e.delivered)=="number" and e.delivered>0 and type(e.other_region)=="number" then
        title="Получено "..exact(e.delivered).." ед. пищи"
        detail=("Из сектора %d в сектор %d"):format(e.other_region,e.region)
        if e.after and e.after.hunger==true then note="Нехватка пищи пока сохраняется." end
    elseif e.result=="passage_reopened" and type(e.other_region)=="number" then
        title="Проход снова открыт"
        detail="К сектору "..e.other_region.."  ·  поставка не подтверждена"
        if type(e.cost)=="number" then note="Израсходовано "..material(e.cost) end
    else
        title="Действие общины подтверждено"
    end
    if story then
        ui.text(s,x,y+116,voice_title,.94,C.text)
        ui.wrap(s,x,y+81,w-105,voice_body,.62,C.text)
        ui.box(s,x,y-11,w-64,1,C.accent_dark)
        ui.text(s,x,y-35,title,.65,C.selected)
        if detail then ui.text(s,x,y-62,detail,.56,C.text) end
        if note then ui.text(s,x,y-87,note,.52,C.muted) end
        if receipt.command=="delegate" then ui.text(s,x,y-113,"Вариант выбрала община.",.50,C.accent) end
        if s.android_probe and s.last_community_story~=receipt then
            s.last_community_story=receipt
            print(("EON STORY FACTS MIGRATION action=%s year=%d from=%d to=%d count=%d"):format(
                e.action,receipt.year,e.region,e.other_region,e.moved))
        end
    else
        ui.text(s,x,y+69,title,.86,C.text)
        if detail then ui.text(s,x,y+21,detail,.63,C.text) end
        if note then ui.text(s,x,y-17,note,.56,C.muted) end
        if receipt.command=="delegate" then ui.text(s,x,y-57,"Вариант выбрала община.",.55,C.accent) end
    end
    ui.button(s,x,y-(story and 151 or 108),238,38,"К КАРТЕ","legacy_result_close",true)
end
return M
