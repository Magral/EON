-- Only genuine alternatives held at the completed old Book boundary.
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
    text(s,x,top-52,"У поселения не хватает пищи",.88,C.text)
    text(s,x,top-78,("СЕКТОР %d  ·  РЕШЕНИЕ НА %d ГОД"):format(q.region,q.year),.61,C.accent)
    text(s,x,top-101,"Доступные варианты  ·  Пока никто не переехал, поставок ещё не было",.51,C.muted)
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
    else text(s,x,bottom+89,"Время продолжится только после выбора. Решение изменит этот мир.",.55,C.muted) end
    button(s,x,bottom+54,math.min(385,w-54),33,"ОСТАВИТЬ РЕШЕНИЕ ОБЩИНЕ","legacy_delegate",false)
    button(s,x,bottom+18,208,27,"К КАРТЕ БЕЗ ВЫБОРА","legacy_back",false)
end
return M
