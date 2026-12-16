-- New-slot entry for the first civic story. No extra simulation clock.
local M={}
local Slots=require "scripts.world_slots"

function M.allowed(s)
    local idx=s.seed_slot
    local entry=idx and s.world_slots and s.world_slots[idx]
    return s.turn_clock and not s.save_blocked and not s.archive_origin_mode
        and not s.seed_replace and idx~=s.world_index and entry and not entry.seed and not entry.failed
end

function M.close(s)
    local a=s.chronicle_entry
    if a and a.job then Slots.cancel_chronicle_start(a.job) end
    s.chronicle_entry=nil
end

function M.open(s)
    if not M.allowed(s) then return end
    M.close(s)
    s.chronicle_entry={slot=s.seed_slot,from=s.world_index,world=s.world,phase="setup"}
    s.archive_preview_draft,s.world_status=nil,nil
end

local function valid(s,a)
    return a and s.view=="worlds" and a.slot==s.seed_slot and a.from==s.world_index
        and a.world==s.world and M.allowed(s)
end

function M.action(s,action)
    local a=s.chronicle_entry
    if action=="chronicle_entry_back" then M.close(s);return end
    if not valid(s,a) then return end
    if action=="chronicle_entry_prepare" and (a.phase=="setup" or a.phase=="error") then
        local job,p=Slots.begin_chronicle_start()
        if job then
            a.job,a.progress,a.phase=job,p,"preparing"
        else
            a.phase,a.error="error","Не удалось создать мир для истории."
            print("EON CHRONICLE ENTRY ERROR "..tostring(p))
        end
    elseif action=="chronicle_entry_play" and a.phase=="ready" then
        local w,why=Slots.create_from_chronicle_start(a.slot,a.job)
        if not w then
            M.close(s)
            s.world_slots=Slots.list(s.world_index,s.world,s.save_blocked,s.archive_previews)
            s.world_status="Не удалось записать историю. Твой текущий мир не изменился."
            print("EON CHRONICLE ENTRY SAVE ERROR "..tostring(why))
            return
        end
        local idx=a.slot
        M.close(s)
        s.seed_slot,s.seed_replace,s.seed_entry,s.seed_shaorn=nil,nil,nil,nil
        local opened,reason=Slots.open(idx,{active=s.world_index,current=s.world,time=os.time()})
        print(("EON CHRONICLE ENTRY CREATED slot=%d seed=%d year=%d opened=%s"):format(
            idx,w.meta.seed,w.meta.year,tostring(opened~=nil)))
        if opened then return opened,idx end
        s.world_slots=Slots.list(s.world_index,s.world,s.save_blocked,s.archive_previews)
        s.world_status="История сохранена. Открой её из архива миров."
        s.archive_preview_saved=true
        print("EON CHRONICLE ENTRY OPEN ERROR "..tostring(reason))
    end
end

function M.tick(s)
    local a=s.chronicle_entry
    if not a or a.phase~="preparing" then return end
    if not valid(s,a) then M.close(s);return end
    local p,why=Slots.step_chronicle_start(a.job,4)
    if not p then
        Slots.cancel_chronicle_start(a.job)
        a.job,a.phase,a.error=nil,"error","Предыстория не открылась. Ни один слот не записан."
        s.scene_dirty=true
        print("EON CHRONICLE ENTRY PREPARE ERROR "..tostring(why))
        return
    end
    a.progress,a.phase=p,p.phase
    if p.phase=="ready" then
        s.scene_dirty=true
        print(("EON CHRONICLE ENTRY READY year=%d stop=%s offer=%s region=%s seasons=%d"):format(
            p.year,tostring(p.stop),tostring(p.offer and p.offer.year),tostring(p.offer and p.offer.region),p.seasons))
    elseif not a.rendered or p.seasons-a.rendered>=36 then
        a.rendered=p.seasons
        s.scene_dirty=true
    end
end

function M.draw(s,g,u)
    local a=s.chronicle_entry
    if not a then return false end
    local C=u.colors
    local x,y=g.width/2,g.height/2
    local w,h=math.min(820,g.width-46),math.min(417,g.height-71)
    local top,bottom=y+h*.5,y-h*.5
    u.box(s,x,y,w+4,h+4,vmath.vector4(.24,.35,.37,1))
    u.box(s,x,y,w,h,vmath.vector4(.029,.073,.105,1))
    u.box(s,x,top-3,w-20,2,C.selected)
    u.text(s,x,top-27,"ХРОНИКА ЦИВИЛИЗАЦИИ  ·  ПЕРВАЯ ИСТОРИЯ",.59,C.selected)
    u.text(s,x,top-70,"Два дома",1.20,C.text)
    u.text(s,x,top-105,"Мир создаётся с нуля. Итог зависит от твоего решения.",.56,C.muted)
    local p=a.progress
    if a.phase=="ready" then
        local q=p.offer
        if p.card then u.planet(s,p.card,a.slot,x-190,top-205,145) end
        local tx=p.card and x+105 or x
        if p.first_society_year then
            u.text(s,tx,top-148,("ПЕРВОЕ ОБЩЕСТВО  ·  %d ГОД"):format(p.first_society_year),.58,C.accent)
        end
        if q then
            u.text(s,tx,top-182,("В СЕКТОРЕ %d МАЛО ПИЩИ"):format(q.region),.68,C.text)
            u.text(s,tx,top-215,("Ход остановлен перед решением на %d год."):format(q.year),.50,C.muted)
        elseif p.stop=="outcome" then
            u.text(s,tx,top-182,"У МИРА УЖЕ ЕСТЬ ИТОГ",.65,C.text)
            u.text(s,tx,top-215,"Открой мир, чтобы увидеть его.",.51,C.muted)
        else
            u.text(s,tx,top-182,"МИР ЖДЁТ РЕШЕНИЯ СОЗДАТЕЛЯ",.65,C.text)
            u.text(s,tx,top-215,"Открой мир, чтобы увидеть его.",.51,C.muted)
        end
        u.text(s,tx,top-241,"Ни один вариант ещё не выбран.",.52,C.muted)
        u.button(s,x,bottom+78,332,42,"ОТКРЫТЬ ИСТОРИЮ","chronicle_entry_play",true)
    elseif a.phase=="preparing" then
        u.text(s,x,top-159,"СИМУЛЯЦИЯ ПРЕДЫСТОРИИ",.68,C.accent)
        u.text(s,x,top-197,("Просчитано: %d сезонов  ·  %d год"):format(p.seasons,p.year),.59,C.text)
        if p.first_society_year then
            u.text(s,x,top-230,"Первое общество возникло в "..p.first_society_year.."-м году.",.53,C.muted)
        else
            u.text(s,x,top-230,"Игра просчитывает, как зарождается жизнь.",.53,C.muted)
        end
        u.text(s,x,bottom+80,"Подготовку можно отменить: сохранение ещё не создано.",.53,C.muted)
    else
        local key={"ЗАРОЖДЕНИЕ ЖИЗНИ","ПЕРВЫЕ ОБЩЕСТВА","ПЕРВОЕ РЕШЕНИЕ"}
        for i,k in ipairs(key) do
            local px=x+(i-2)*(w-53)/3
            u.box(s,px,top-158,(w-66)/3,42,C.panel_alt)
            u.text(s,px,top-158,k,.48,C.accent)
        end
        u.text(s,x,top-209,"Прокрути предысторию без вмешательства.",.61,C.text)
        u.text(s,x,top-236,"Игра остановится у первого решения общины.",.56,C.muted)
        if a.phase=="error" then u.text(s,x,top-266,a.error,.54,C.selected) end
        u.button(s,x,bottom+78,332,42,a.phase=="error" and "ПОПРОБОВАТЬ СНОВА" or "ПРОКРУТИТЬ ПРЕДЫСТОРИЮ",
            "chronicle_entry_prepare",true)
    end
    u.button(s,x,bottom+27,197,31,"НАЗАД БЕЗ СОХРАНЕНИЯ","chronicle_entry_back",false)
    return true
end
return M
