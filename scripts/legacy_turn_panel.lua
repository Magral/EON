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

local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<math.huge
end
local function positive_int(n)
    return finite(n) and n>=1 and n%1==0
end
local function measure(n)
    return (("%.2f"):format(n):gsub("%.",","))
end
local function food_base(value)
    return "Основа питания: "..measure(value)
end
local food_base_note="Основа питания — местные организмы, которые создают себе пищу."
local food_base_limit="Это не запасы пищи и не прогноз."
-- Read remaining minerals from the two live candidate regions, never from a
-- hypothetical future mine. Do not enrich old Chronicle entries or the Book.
local function founding_deposits(s,q)
    local modal=s.legacy_modal
    if not (modal and modal.mode=="community" and modal.world==s.world and modal.slot==s.world_index
        and modal.quote==q and q.rule_id=="settlement_expansion" and s.world and s.world.planet) then return end
    local held=require("scripts.civilization_turn").community_quote(s.world)
    if not (held and held.id==q.id and held.region==q.region and held.year==q.year and held.actor==q.actor
        and held.society_id==q.society_id and held.rule_id==q.rule_id and #held.actions==2) then return end
    local regions=s.world.planet.map and s.world.planet.map.regions
    if type(regions)~="table" then return end
    local out={}
    for i,a in ipairs(q.actions) do
        local r=regions[a.region]
        if not (type(held.actions[i])=="table" and held.actions[i].key==a.key and held.actions[i].region==a.region
            and type(r)=="table" and r.id==a.region
            and finite(r.minerals) and r.minerals>=0) then return end
        local value=r.minerals>0 and r.minerals<.005 and "<0,01" or measure(r.minerals)
        out[i]="Залежи минералов: "..value.." усл. ед."
    end
    return out
end
local deposit_note="Залежи нужно добыть. Темп зависит от числа жителей и их техники."
local food_and_deposits_note="Основа питания — организмы, которые создают себе пищу, а не запас еды."
local function expansion_lines(q)
    local f=q.fact
    if not (q.can_delegate==true and q.can_decline==false and positive_int(q.region) and positive_int(q.year)
        and type(q.actor)=="string" and type(q.society_id)=="string" and type(f)=="table"
        and f.id==q.actor and f.region==q.region and f.society_id==q.society_id
        and positive_int(f.people) and finite(f.provisions) and f.provisions>=0
        and finite(f.material_cost) and f.material_cost>0 and finite(f.material_arrival)
        and f.material_arrival>=0 and f.material_arrival<=f.material_cost
        and type(q.actions)=="table" and #q.actions==2) then return end
    local biomes=require("scripts.eon").Biomes
    local rows,seen={},{}
    for i,a in ipairs(q.actions) do
        if not (type(a)=="table" and a.kind=="expand" and positive_int(a.region)
            and a.region~=q.region and not seen[a.region] and a.key=="site:"..a.region
            and type(a.site)=="table") then return end
        local site=a.site
        if not (type(site.biome)=="string" and biomes[site.biome] and finite(site.habitat)
            and site.habitat>=0 and site.habitat<=1 and finite(site.producers) and site.producers>=0) then return end
        seen[a.region]=true
        rows[i]={("РЕГИОН %d  ·  %s%s"):format(a.region,biomes[site.biome].name,
            i==1 and "  ·  вариант общины" or ""),
            "Пригодность: "..measure(site.habitat).."  ·  "..food_base(site.producers)}
    end
    return rows,("Для обоих мест: %d жителей, %s ед. пищи"):format(f.people,exact(f.provisions)),
        ("Материалы: %s из запасов, %s в новый посёлок"):format(exact(f.material_cost),exact(f.material_arrival))
end

local function draw_expansion(s,x,w,top,bottom,q,ui)
    local text,button,C=ui.text,ui.button,ui.colors
    local rows,budget,materials=expansion_lines(q)
    local deposits=rows and founding_deposits(s,q)
    if not rows then
        text(s,x,top-66,"Не удалось подтвердить места",.83,C.text)
        text(s,x,top-104,"Решение не принято. Время стоит.",.56,C.muted)
    else
        text(s,x,top-53,"Где основать посёлок?",.87,C.text)
        text(s,x,top-79,("РЕГИОН %d  ·  РЕШЕНИЕ НА %d ГОД"):format(q.region,q.year),.60,C.accent)
        text(s,x,top-104,budget,.56,C.text)
        text(s,x,top-124,materials,.53,C.muted)
        for i,row in ipairs(rows) do
            local y=top-166-(i-1)*65
            button(s,x,y,w-54,52,"","legacy_pick_"..i,false)
            text(s,x,y+(deposits and 16 or 9),row[1],.62,C.text)
            text(s,x,y-(deposits and 1 or 12),row[2],.49,C.muted)
            if deposits then text(s,x,y-17,deposits[i],.49,C.muted) end
        end
        if s.legacy_error then
            text(s,x,bottom+116,s.legacy_error,.55,C.selected)
        else
            text(s,x,bottom+126,deposits and food_and_deposits_note or food_base_note,.48,C.muted)
            text(s,x,bottom+109,deposits and deposit_note or food_base_limit,.48,C.muted)
        end
        text(s,x,bottom+92,"Без вмешательства община выберет свой вариант.",.53,C.text)
        button(s,x,bottom+59,math.min(315,w-54),34,"НЕ ВМЕШИВАТЬСЯ","legacy_delegate",false)
        if s.android_probe and s.last_expansion_quote~=q then
            s.last_expansion_quote=q
            print(("EON EXPANSION QUOTE VIEW year=%d from=%d first=%d alternate=%d"):format(
                q.year,q.region,q.actions[1].region,q.actions[2].region))
        end
    end
    button(s,x,bottom+18,208,27,"К КАРТЕ БЕЗ ВЫБОРА","legacy_back",false)
end

local ordinary_model="eon:normal-situation-turn-v1"

local function observed_home(s,q)
    local modal=s.legacy_modal
    if not (modal and modal.mode=="community" and modal.world==s.world and modal.slot==s.world_index
        and modal.quote==q and q.model==ordinary_model and q.version==1 and q.phase=="choice"
        and (q.rule_id==nil or q.rule_id=="settlement_expansion") and positive_int(q.region)
        and positive_int(q.year) and type(q.fact)=="table" and type(q.actor)=="string"
        and q.fact.id==q.actor and q.fact.region==q.region and type(q.actions)=="table") then return end
    local map=s.world.planet.map
    local r=map.regions[q.region]
    if not (r and r.id==q.region and positive_int(r.x) and positive_int(r.y)
        and positive_int(map.width) and positive_int(map.height)
        and r.x<=map.width and r.y<=map.height and (r.y-1)*map.width+r.x==r.id) then return end
    for _,t in ipairs(s.world.civilization.settlements or {}) do
        if t.id==q.actor and t.region_id==q.region and t.population>0
            and (not q.fact.society or t.civilization_id==q.fact.society)
            and (not q.society_id or t.civilization_id==q.society_id) then return r end
    end
end

local function shortage_card(a)
    if not (type(a)=="table" and positive_int(a.region) and type(a.key)=="string") then return end
    local where="СЕКТОР "..a.region
    if a.kind=="receive" or a.kind=="resettle" then
        if not (positive_int(a.count) and finite(a.cost) and a.cost>0) then return end
        return {where=where,title=a.kind=="receive" and "Перейти к соседям" or "Новый посёлок",
            planned=a.count.." жителей",pay="Цена: "..material(a.cost)}
    elseif a.kind=="negotiate" then
        if not (finite(a.cost) and a.cost>0) then return end
        return {where=where,title="Договориться о проходе",planned="Без обещания поставки",pay="Цена: "..material(a.cost)}
    elseif a.kind=="aid" or a.kind=="exchange" or a.kind=="send_food" or a.kind=="detour" then
        if not (finite(a.benefit) and a.benefit>0 and finite(a.cost) and a.cost>=a.benefit) then return end
        local title=a.kind=="aid" and "Принять помощь" or a.kind=="exchange" and "Обмен с соседями"
            or a.kind=="detour" and "Пища в обход" or "Получить пищу"
        local pay=a.payment and finite(a.payment) and a.payment>0 and material(a.payment)
        return {where=where,title=title,planned=exact(a.benefit).." ед. пищи сюда",
            pay=pay and ("Цена: "..pay) or ("Сосед отдаст "..exact(a.cost).." ед. пищи"),
            via=positive_int(a.via) and ("ЧЕРЕЗ "..a.via) or nil}
    end
end

-- Delegation resolves the first held action, not the first card on the
-- currently visible page. Do not label a detached or stale quote as current.
local function shortage_default(s,q)
    if q.rule_id~=nil or q.can_delegate~=true or q.can_decline~=true then return end
    local held=require("scripts.civilization_turn").community_quote(s.world)
    local a,b=q.actions[1],held and held.actions[1]
    if not (held and held.rule_id==nil and held.id==q.id and held.region==q.region
        and held.actor==q.actor and held.year==q.year and type(a)=="table" and type(b)=="table"
        and a.key==b.key and a.kind==b.kind and a.region==b.region and a.via==b.via
        and a.count==b.count and a.benefit==b.benefit and a.cost==b.cost and a.payment==b.payment) then return end
    return shortage_card(b)
end

local function default_line(card)
    return "Вариант общины: "..card.title.." · "..card.where
end

local function ordinary_sheet(s,g,q,ui)
    local r=observed_home(s,q)
    if not r or g.width<700 or g.height<500 or type(ui.wrap)~="function" then return false end
    local f=q.fact
    local expanding=q.rule_id=="settlement_expansion"
    local start=expanding and 1 or s.legacy_first or 1
    local cards,headline,fact,second,deposits,default={}
    local biomes=require("scripts.eon").Biomes
    if expanding then
        local rows,budget,materials=expansion_lines(q)
        if not rows then return false end
        deposits=founding_deposits(s,q)
        for i,a in ipairs(q.actions) do
            cards[i]={where="СЕКТОР "..a.region,title=biomes[a.site.biome].name,
                planned="Пригодность: "..measure(a.site.habitat),
                pay=food_base(a.site.producers),deposit=deposits and deposits[i],default=i==1}
        end
        headline,fact,second="Где основать посёлок?",budget,materials
    else
        if not (q.can_decline==true and q.can_delegate==true and finite(f.population) and f.population>=0
            and finite(f.food) and f.food>=0 and finite(f.materials) and f.materials>=0) then return false end
        default=shortage_default(s,q)
        for i=start,math.min(start+2,#q.actions) do
            local card=shortage_card(q.actions[i])
            if not card then return false end
            card.default=default~=nil and i==1
            cards[#cards+1]=card
        end
        headline=f.hunger==true and "Поселению не хватает пищи" or "Запасы пищи на исходе"
        fact=("%d жит.  ·  пищи %s ед."):format(math.floor(f.population+.5),exact(f.food))
        second="Материалы в запасе: "..exact(f.materials).." ед."
    end
    if #cards<1 then return false end

    local box,text,button,C=ui.box,ui.text,ui.button,ui.colors
    local x,y=g.width*.5,g.height*.5
    local w,h=math.min(870,g.width-48),math.min(448,g.height-32)
    local top,bottom=y+h*.5,y-h*.5
    local edge=vmath.vector4(.24,.35,.37,1)
    box(s,x,y,g.width,g.height,vmath.vector4(.015,.026,.045,.82))
    local blocker=box(s,x,y,g.width,g.height,vmath.vector4(1,1,1,0))
    s.buttons[#s.buttons+1]={node=blocker,action="legacy_block"}
    box(s,x,y,w+4,h+4,edge)
    box(s,x,y,w,h,C.panel)
    box(s,x,top-2,w-14,2,C.selected)
    text(s,x,top-17,"РЕШЕНИЕ ОБЩИНЫ  ·  ХОД ОСТАНОВЛЕН",.50,C.selected)

    local hero_y=top-91
    local hero_h=106
    local hero_w=w-46
    local left=x-hero_w*.5
    local art_w=math.min(228,hero_w*.32)
    local art_x=left+art_w*.5+2
    local split=left+art_w+16
    local details_x=split+(hero_w-art_w-16)*.5
    box(s,x,hero_y,hero_w,hero_h,C.panel_alt)
    box(s,art_x,hero_y,art_w,hero_h-8,C.background)
    local mounted=ui.place_preview and ui.place_preview(s,q,art_x,hero_y+4,art_w-4,hero_h-18)
    if mounted then
        box(s,art_x,hero_y-44,art_w-4,15,C.background)
        text(s,art_x,hero_y-43,"ТЕКУЩАЯ МЕСТНОСТЬ",.34,C.muted)
    else
        box(s,art_x,hero_y+17,art_w*.68,1,C.accent_dark)
        text(s,art_x,hero_y-2,"СЕКТОР "..r.id,.72,C.selected)
        if biomes[r.biome] then text(s,art_x,hero_y-23,biomes[r.biome].name,.46,C.muted) end
    end
    text(s,details_x,hero_y+35,("СЕКТОР %d  ·  РЕШЕНИЕ НА %d ГОД"):format(r.id,q.year),.50,C.accent)
    text(s,details_x,hero_y+10,headline,.75,C.text)
    text(s,details_x,hero_y-15,fact,.52,C.text)
    text(s,details_x,hero_y-34,second,.48,C.muted)

    local gap=10
    local cw=(hero_w-gap*(#cards-1))/#cards
    local cy=top-225
    local ch=132
    for j,c in ipairs(cards) do
        local cx=left+cw*.5+(j-1)*(cw+gap)
        local hit=box(s,cx,cy,cw,ch,edge)
        s.buttons[#s.buttons+1]={node=hit,action="legacy_pick_"..(start+j-1)}
        box(s,cx,cy,cw-2,ch-2,C.panel_alt)
        box(s,cx,cy+ch*.5-2,cw-8,1.5,c.default and C.selected or C.accent_dark)
        local caption=c.where..(c.via and "  ·  "..c.via or c.default and "  ·  ВАРИАНТ ОБЩИНЫ" or "")
        text(s,cx,cy+45,caption,.44,C.accent)
        ui.wrap(s,cx,cy+29,cw-18,c.title,.67,C.text)
        text(s,cx,cy-(c.deposit and 2 or 10),c.planned,.55,C.text)
        box(s,cx,cy-(c.deposit and 15 or 28),cw-20,1,C.accent_dark)
        text(s,cx,cy-(c.deposit and 30 or 43),c.pay,.50,expanding and C.muted or C.selected)
        if c.deposit then text(s,cx,cy-52,c.deposit,.50,C.muted) end
    end

    if expanding then
        if s.legacy_error then
            text(s,x,bottom+119,s.legacy_error,.48,C.selected)
        else
            text(s,x,bottom+124,deposits and food_and_deposits_note or food_base_note,.48,C.muted)
            text(s,x,bottom+107,deposits and deposit_note or food_base_limit,.48,C.muted)
        end
        text(s,x,bottom+91,"Без вмешательства община выберет свой вариант.",.50,C.text)
        button(s,x,bottom+54,math.min(315,w-54),34,"НЕ ВМЕШИВАТЬСЯ","legacy_delegate",false)
        if s.android_probe and s.last_expansion_quote~=q then
            s.last_expansion_quote=q
            print(("EON EXPANSION QUOTE VIEW year=%d from=%d first=%d alternate=%d"):format(
                q.year,q.region,q.actions[1].region,q.actions[2].region))
        end
    else
        if #q.actions>3 then
            button(s,x+w*.5-97,bottom+114,147,25,("ЕЩЁ  ·  %d/%d"):format(math.ceil(start/3),math.ceil(#q.actions/3)),
                "legacy_more",false)
        end
        text(s,x,bottom+88,s.legacy_error or (default and default_line(default))
            or "Варианты и их цена до выбора. Затем обычный сезон.",.49,
            s.legacy_error and C.selected or C.muted)
        local give=w*.405
        button(s,x-w*.22,bottom+54,give,33,"ВЫБИРАЕТ ОБЩИНА","legacy_delegate",false)
        button(s,x+w*.22,bottom+54,give,33,"БЕЗ ОСОБОГО ДЕЙСТВИЯ","legacy_decline",false)
    end
    button(s,x,bottom+18,208,27,"К КАРТЕ БЕЗ ВЫБОРА","legacy_back",false)
    if s.android_probe and s.last_ordinary_choice_layout~=q then
        s.last_ordinary_choice_layout=q
        print(("EON ORDINARY CHOICE SHEET family=%s region=%d year=%d measured=%s"):format(
            expanding and "founding" or "shortage",q.region,q.year,tostring(not not mounted)))
    end
    return true
end

function M.draw(s,g,q,ui)
    if ordinary_sheet(s,g,q,ui) then return end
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
    if normal and q.rule_id=="settlement_expansion" then
        return draw_expansion(s,x,w,top,bottom,q,ui)
    end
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
    elseif normal then
        local default=observed_home(s,q) and shortage_default(s,q)
        text(s,x,bottom+88,(default and default_line(default)) or "Обычный сезон продолжится после выбора.",.49,C.muted)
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
