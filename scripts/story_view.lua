local N=require "scripts.narrator"
local Navigation=require "scripts.ui_navigation"
local E=require "scripts.eon"
local Map=require "scripts.planet_map"
local Close=require "scripts.settlement_close_art"
local Town=require "scripts.settlement_art"
local Identity=require "scripts.procedural_identity"
local Observations=require "scripts.story_observations"
local Material=require "scripts.story_material"
local M={}

function M.species(world,species)
    local f=Material.field(world,species)
    if f then
        local _,body,tail=N.describe(f)
        return body..(tail and " "..tail or "")
    end
end

function M.connect(s,enabled)
    s.story_run=N.attach(s.world,enabled,function(out)
        return coroutine.yield(out)
    end)
    s.story_line,s.story_page,s.story_open,s.story_map=1,1,false,false
    s.story_wait,s.story_step,s.story_reply=nil,nil,nil
end

-- Suspend only the active Lua step. No GUI calls or saves inside the coroutine.
function M.advance(s)
    if not s.story_run then E.Biosphere.season_step(s.world,s.rng) return true end
    s.story_step=s.story_step or coroutine.create(function()
        local _,annual=E.Biosphere.season_step(s.world,s.rng)
        if annual then N.collect(s.world,s.story_run) end
    end)
    local ok,offer=coroutine.resume(s.story_step,s.story_reply)
    assert(ok,offer)
    s.story_reply=nil
    if offer then
        s.story_wait,s.story_seconds,s.story_first=offer,15,1
        return false
    end
    s.story_step=nil
    return true
end

function M.slow(s)
    local book=s.world.chronicle.book
    return s.story_run and book.warning and book.warning==s.world.meta.year
end

local function open(s)
    Navigation.show(s,"history")
    s.story_open,s.story_map=true,false
    s.story_lines=N.threads(s.world.chronicle.book or {chapters={}})
    if s.story_run then Observations.append(s.world,s.story_lines) end
    s.story_line=math.min(s.story_line,math.max(1,#s.story_lines))
    local line=s.story_lines[s.story_line]
    s.story_page=math.min(s.story_page,line and #line.pages or 1)
end

function M.action(s,action,save)
    if s.story_wait then
        local i=tonumber(action:match("^story_pick_(%d+)$"))
        if action=="story_skip" or i then
            s.story_reply=i and s.story_wait.actions[i].key or nil
            s.story_wait=nil
            s.season_accumulator=s.season_duration
        elseif action=="story_more" then
            s.story_first=s.story_first+3
            if s.story_first>#s.story_wait.actions then s.story_first=1 end
        end
        return true
    end
    if action=="story_open" or action=="view_history" and s.story_map then open(s)
    elseif action=="story_enable" or action=="story_disable" then
        M.connect(s,action=="story_enable")
        if s.story_run then open(s) end
        local ok,reason=save(s)
        if not ok then print("EON STORY SAVE ERROR "..tostring(reason)) end
    elseif action=="story_list" then s.story_open=false
    elseif action=="story_next" or action=="story_prev" then
        local line=s.story_lines[s.story_line]
        s.story_page=(s.story_page-1+(action=="story_next" and 1 or -1))%#line.pages+1
    elseif action=="story_branch" or action=="story_back" then
        s.story_line=(s.story_line-1+(action=="story_branch" and 1 or -1))%#s.story_lines+1
        s.story_page=1
    elseif action=="story_map" then
        s.selected_region=s.story_lines[s.story_line].pages[s.story_page].region or s.selected_region
        s.region_species_pinned=false
        s.story_map,s.story_open=true,false
        Navigation.show(s,"map")
    else
        if action:match("^view_") then s.story_open,s.story_map=false,false end
        return false
    end
    return true
end

local function picture(s,ui,c,x,y,w,h)
    local r=c.land
    local seed=s.world.meta.seed
    local name="eon_story_site"
    local key=seed.."/"..c.id
    local texture=s.dynamic_textures[name]
    if not texture or texture.revision~=key then
        local color=Identity.planet(s.world).biome_colors[r.biome]
        local width,height=384,160
        local pixels=Map.landscape(r,color,seed,width,height,w/h,r.light,nil,nil,nil,r.moisture)
        local Flora=require "scripts.panorama_foreground"
        local ground=Flora.settings(r)
        if ground then pixels=Flora.compose(pixels,width,height,seed,r.id,ground,r.light,32) end
        if c.after.population and c.after.population>0 and c.after.society then
            local density=math.min(7,3+math.floor(math.sqrt(c.after.population)*.40))
            local water=r.biome=="ocean" or r.biome=="wetland"
            local sprite=Close.rasterize(seed,r,c.era or 0,density,r.light)
            pixels=Town.in_landscape(pixels,width,height,sprite,water,r.pollution,Close.SIZE,
                not water and .24 or nil,nil,water,true)
        end
        if not ui.upload(s,name,width,height,pixels,key) then return end
    end
    gui.set_texture(ui.box(s,x,y,w,h,vmath.vector4(1,1,1,1)),name)
end

local function value(n)
    return (string.format("%.3f",n):gsub("%.",","))
end
function M.draw(s,g,u)
    local cx,y=g.width/2,g.height-80
    local w=math.min(g.width-2*g.margin,1060)
    local C=u.colors
    local text,button=u.text,u.button
    button(s,cx-w/2+74,y,148,30,"К ХРОНИКЕ","story_list",false)
    if not s.story_run then
        text(s,cx,y-78,"ИСТОРИИ ПЛАНЕТЫ",.88,C.accent)
        u.wrap(s,cx,y-122,560,"Поселения смогут искать обходные пути, помогать соседям и переселяться. Хроника сохранит их истории. Это изменит дальнейший ход мира.",.63,C.text)
        if not s.save_blocked then button(s,cx,150,224,40,"ВКЛЮЧИТЬ ИСТОРИИ","story_enable",true) end
        return
    end
    button(s,cx+w/2-78,y,156,30,"ОТКЛЮЧИТЬ","story_disable",false)
    local line=s.story_lines[s.story_line]
    if not line then
        text(s,cx,y-130,"Истории появятся вместе с первыми поселениями.",.64,C.text)
        text(s,cx,y-167,"Вернитесь на карту, чтобы продолжить наблюдение.",.53,C.muted)
        return
    end
    local c=line.pages[s.story_page]
    local title,body,ending=N.read(s.world.chronicle.book,c,s.story_diagnose)
    local ix,tx=cx-w*.267,cx+w*.221
    button(s,cx-182,y,58,30,"<","story_back",false)
    button(s,cx+182,y,58,30,">","story_branch",false)
    text(s,cx,y,(line.label or (line.species and "ВИД" or "ПОСЕЛЕНИЕ"))..(c.region and "  ·  СЕКТОР "..c.region or "  ·  ПЛАНЕТА").."  ·  "..s.story_line.." / "..#s.story_lines,.53,C.accent)
    u.box(s,cx,y-196,w,314,C.panel)
    u.box(s,cx,y-39,w,2,C.accent)
    if c.portrait then
        u.portrait(s,c.portrait,ix,y-185,190,true,s.world.planet.map.regions[c.region])
    elseif c.observation then
        text(s,ix,y-92,"БЫЛО",.53,C.accent)
        u.wrap(s,ix,y-125,w*.41,c.was,.52,C.text)
        text(s,ix,y-208,"СТАЛО",.53,C.accent)
        u.wrap(s,ix,y-241,w*.41,c.now,.52,C.text)
    else
        picture(s,u,c,ix,y-144,w*.435,183)
    end
    if c.species then
        u.portrait(s,c.species,ix-w*.17,y-290,75,true,c.land)
        u.wrap(s,ix+w*.048,y-263,w*.30,c.species.name,.56,C.accent)
    end
    local a,b=c.before,c.after
    local change
    if c.delivered then change="Пища, ед.   "..value(a.food).."  →  "..value(b.food)
    elseif a.population and b.population then change="Население   "..math.ceil(a.population).."  →  "..math.ceil(b.population)
    elseif b.population then change="Население   "..math.ceil(b.population)
    elseif b.source then change="Популяция   "..value(a.source).."  →  "..value(b.source) end
    if change then text(s,ix+w*.048,y-304,change,.46,C.text) end
    local start,finish=a.population,b.population
    if c.delivered then start,finish=a.food,b.food end
    if start and finish then
        local scale=w*.25/math.max(.001,start,finish)
        local left=ix-w*.078
        if start>0 then u.box(s,left+scale*start/2,y-322,scale*start,4,C.muted) end
        if finish>0 then u.box(s,left+scale*finish/2,y-331,scale*finish,5,C.accent) end
    end
    text(s,tx,y-71,"ГОД "..c.year.."    /    ГЛАВА "..s.story_page.." ИЗ "..#line.pages,.52,C.accent)
    u.wrap(s,tx,y-96,w*.50,title,.79,C.text)
    u.wrap(s,tx,y-147,w*.49,body,.61,C.text)
    if ending then u.wrap(s,tx,y-230,w*.49,ending,.57,C.text) end
    local facts=N.card(c)
    if facts~="" then
        u.box(s,tx,y-297,w*.47,1,C.border)
        text(s,tx,y-318,facts,.44,C.accent)
    end
    if c.decision then
        text(s,tx,y-340,c.decision=="observe" and "Без вмешательства" or "Вариант выбрал Создатель",.46,C.selected)
    end
    if #line.pages>1 then
        button(s,cx-191,62,155,35,"НАЗАД","story_prev",false)
        button(s,cx+191,62,155,35,"ДАЛЬШЕ","story_next",false)
    end
    button(s,cx,62,196,35,c.region and "НА КАРТЕ · "..c.region or "КАРТА","story_map",true)
end

local function option(a)
    if a.count then
        return (a.kind=="receive" and "Перейти в сектор " or "Основать поселение в секторе ")..a.region..
            "   ·   "..a.count.." жителей   ·   "..value(a.cost).." материалов"
    elseif a.kind=="negotiate" then return "Открыть проход в сектор "..a.region.." за 0,2 материала" end
    return "Пища из сектора "..a.region..(a.via and " через "..a.via or "").."   ·   +"..value(a.benefit)..
        (a.payment and " за 0,1 материала" or "")
end
function M.offer(s,g,u)
    local o,cx=s.story_wait,g.width/2
    u.box(s,cx,265,730,393,u.colors.panel)
    u.box(s,cx,461,730,2,u.colors.accent)
    u.text(s,cx,430,"ГОД "..o.year.."  ·  СЕКТОР "..o.fact.region,.65,u.colors.accent)
    u.text(s,cx,387,"Еды не хватает. Как поступить?",.83,u.colors.text)
    for i=s.story_first,math.min(s.story_first+2,#o.actions) do
        u.button(s,cx,325-(i-s.story_first)*54,680,43,option(o.actions[i]),"story_pick_"..i,false)
    end
    if #o.actions>3 then u.button(s,cx,162,210,35,"ЕЩЁ ВАРИАНТЫ","story_more",false) end
    u.button(s,cx,102,340,43,"НЕ ВМЕШИВАТЬСЯ  ·  "..math.ceil(s.story_seconds).." с","story_skip",true)
end
return M
