-- Archive only. The dialog owns a ticket, never the candidate world.
local Slots=require "scripts.world_slots"
local Start=require "scripts.chronicle_start_view"
local M={}
local FRAME_STEPS,FRAME_SECONDS=8,.005

function M.allowed(s)
    return s.view=="worlds" and Start.allowed(s) and not s.seed_shaorn and not s.archive_preview_enabled
        and not s.chronicle_entry and not s.archive_preview_draft
end

function M.close(s)
    local a=s.first_society_preview
    if a then Slots.cancel_first_society(a.ticket) end
    s.first_society_preview=nil
end

function M.open(s)
    if not M.allowed(s) or s.first_society_preview then return end
    local seed=Slots.parse_seed(s.seed_entry)
    if not seed then s.world_status="Введи сид от 1 до 2147483645.";return end
    s.first_society_preview={slot=s.seed_slot,from=s.world_index,world=s.world,seed=seed,phase="setup"}
    s.world_status=nil
end

local function valid(s,a)
    return a and a.slot==s.seed_slot and a.from==s.world_index and a.world==s.world
        and a.seed==Slots.parse_seed(s.seed_entry) and M.allowed(s)
end

function M.action(s,action)
    local a=s.first_society_preview
    if action=="first_society_cancel" or not valid(s,a) then M.close(s);return end
    if action=="first_society_prepare" and a.phase=="setup" then
        local t,p=Slots.begin_first_society(a.slot,a.seed,"observe_new_evolution")
        if not t then
            M.close(s)
            s.world_status="Не удалось начать. Проверь свободный слот в архиве."
            print("EON FIRST SOCIETY BEGIN ERROR "..tostring(p))
            return
        end
        a.ticket,a.progress,a.phase=t,p,p.phase
    elseif action=="first_society_play" and a.phase=="ready" then
        local idx=a.slot
        local committed,why=Slots.create_from_first_society(idx,a.ticket)
        M.close(s)
        if s.archive_previews then s.archive_previews[idx]=nil end
        if not committed then
            s.world_status="Запись не подтверждена. Текущий мир не изменился."
            print("EON FIRST SOCIETY SAVE ERROR "..tostring(why))
            return
        end
        s.seed_slot,s.seed_replace,s.seed_entry,s.seed_default=nil,nil,nil,nil
        local opened,reason=Slots.open(idx,{active=s.world_index,current=s.world,expected_world=committed})
        if opened then return opened,idx end
        s.world_slots=Slots.list(s.world_index,s.world,s.save_blocked,s.archive_previews)
        s.world_status=reason=="world_target_changed" and "Слот изменился. Проверь его в архиве."
            or "Новый мир сохранён. Открой его из архива."
        s.archive_preview_saved=true
        print("EON FIRST SOCIETY OPEN ERROR "..tostring(reason))
    end
end

function M.tick(s,clock)
    local a=s.first_society_preview
    if not valid(s,a) then M.close(s);s.scene_dirty=true;return end
    if a.phase~="preparing" then return end
    local before=a.progress.seasons
    local deadline=clock and clock()+FRAME_SECONDS
    local p,why
    -- Every official season still checks its own stop. The slice shares a
    -- small wall-time budget with the Archive UI; one season is indivisible.
    for _=1,deadline and FRAME_STEPS or 1 do
        p,why=Slots.step_first_society(a.ticket)
        if not p or p.phase~="preparing" or clock and clock()>=deadline then break end
    end
    if not p then
        M.close(s)
        s.world_status="Расчёт прерван. Мир не записан."
        s.scene_dirty=true
        print("EON FIRST SOCIETY STEP ERROR "..tostring(why))
        return
    end
    a.progress,a.phase=p,p.phase
    if p.phase=="ready" or math.floor(p.seasons/16)>math.floor(before/16) then s.scene_dirty=true end
    if p.phase=="ready" then
        print(("EON FIRST SOCIETY READY seed=%d year=%d stop=%s observations=%d echo=%d"):format(
            p.seed,p.year,p.stop,p.creator_observed,p.echo_spent))
    end
end

local function summary(p)
    if p.stop=="founding" then
        return "Первое общество",("Регион %d  ·  год %d"):format(p.first_society_region,p.first_society_year)
    elseif p.stop=="limit" then
        return "Прошло 160 лет","Общества ещё нет. Можно продолжить по ходам."
    elseif p.stop=="creator" then
        return p.creator_kind=="recovery" and "Восстановление среды" or "Выбор Создателя",
            "Решение осталось за тобой."
    elseif p.stop=="outcome" then
        return "Итог планеты","Открой мир, чтобы увидеть исход."
    elseif p.stop=="community" then
        return "Решение общины","Решение осталось за тобой."
    end
    return "Новое событие","Открой мир, чтобы продолжить."
end

function M.draw(s,g,u)
    local a=s.first_society_preview
    if not a then return false end
    local C=u.colors
    local x,y=g.width/2,g.height/2
    local w,h=math.min(820,g.width-46),math.min(410,g.height-80)
    local top,bottom=y+h*.5,y-h*.5
    u.box(s,x,y,w+4,h+4,vmath.vector4(.24,.35,.37,1))
    u.box(s,x,y,w,h,vmath.vector4(.029,.073,.105,1))
    u.box(s,x,top-3,w-20,2,C.selected)
    u.text(s,x,top-28,("СИД %d  ·  СЛОТ %d"):format(a.seed,a.slot),.55,C.selected)
    local p=a.progress
    if a.phase=="setup" then
        u.text(s,x,top-82,"До первого общества",1.01,C.text)
        u.text(s,x,top-123,"без вмешательства в эволюцию",.73,C.accent)
        u.text(s,x,top-176,"Только в новых развилках эволюции игра выберет",.58,C.text)
        u.text(s,x,top-205,"«Не вмешиваться». Остальные решения за тобой.",.58,C.text)
        u.text(s,x,top-249,"Предел: 160 лет. Общество может и не возникнуть.",.54,C.muted)
        u.button(s,x,bottom+86,260,44,"ПРОКРУТИТЬ","first_society_prepare",true)
    elseif a.phase=="preparing" then
        u.text(s,x,top-92,"До первого общества",.95,C.text)
        u.text(s,x,top-146,("Год %d  ·  сезонов: %d из %d"):format(p.year,p.seasons,p.max_seasons),.67,C.accent)
        local span=w*.66
        local filled=span*p.seasons/p.max_seasons
        u.box(s,x,top-187,span,5,C.panel_alt)
        if filled>0 then u.box(s,x-(span-filled)/2,top-187,filled,5,C.selected) end
        u.text(s,x,top-233,("Без вмешательства: %d  ·  Эхо потрачено: %d"):format(
            p.creator_observed,p.echo_spent),.55,C.text)
        u.text(s,x,bottom+88,"Расчёт можно отменить. Мир ещё не записан.",.54,C.muted)
    else
        local title,detail=summary(p)
        if p.card then u.planet(s,p.card,a.slot,x-245,top-154,150) end
        local tx=p.card and x+95 or x
        u.text(s,tx,top-92,title,.80,C.text)
        u.text(s,tx,top-133,detail,.50,C.accent)
        u.text(s,tx,top-176,("Год %d  ·  живых видов: %d"):format(p.year,p.living_species),.55,C.text)
        u.text(s,tx,top-211,("Без вмешательства: %d  ·  Эхо потрачено: %d"):format(
            p.creator_observed,p.echo_spent),.50,C.muted)
        u.text(s,x,top-265,"При открытии мир сохранится в новом слоте.",.54,C.muted)
        u.button(s,x,bottom+86,260,44,"ОТКРЫТЬ","first_society_play",true)
    end
    u.button(s,x,bottom+32,192,37,"ОТМЕНА","first_society_cancel",false)
    return true
end
return M
