-- Thin presentation adapter. Only start/advance on the one shared world clock.
local Turn=require "scripts.civilization_turn"
local View=require "scripts.chronicle_view"
local Navigation=require "scripts.ui_navigation"
local E=require "scripts.eon"
local M={}

function M.ready(s)
    return s.view=="map" and not s.creator_modal and not s.history_visit
        and not s.history_reading_site and not s.story_map and not s.story_step
        and not s.story_wait and not s.founding_read and not s.figure_line
end

function M.label(s)
    if s.turn_driving then return "ИДЁТ ХОД…","turn_stay" end
    if s.view~="map" or s.history_visit or s.story_map then return "К ПЛАНЕТЕ","view_map" end
    if s.turn_unsaved then return "СОХРАНИТЬ ХОД","turn_go" end
    local status=Turn.status(s.world)
    return status and status.phase=="seeking" and "ПРОДОЛЖИТЬ ХОД" or "СЛЕДУЮЩЕЕ СОБЫТИЕ","turn_go"
end

function M.current_chapter(s,event)
    local r=s.turn_clock and Turn.status(s.world)
    return r and r.phase=="chapter" and r.event_id==event.id
end

local function status_of(s)
    if s.turn_message then return s.turn_message end
    local r=Turn.status(s.world)
    if s.turn_driving then return "ИДЁТ ХОД  ·  СЕЗОНОВ "..(r and r.total or 0) end
    if s.creator_modal then return "ХОД ОСТАНОВЛЕН  ·  ВЫБОР" end
    if r and r.phase=="seeking" then return "ХОД ПРИОСТАНОВЛЕН" end
    if s.view=="history" then return "ЧТЕНИЕ  ·  ВРЕМЯ СТОИТ" end
    return "ОЖИДАНИЕ ХОДА"
end
M.status_text=status_of

local function show_stop(s,r)
    if r.phase=="chapter" then
        local event=View.links(s.world,r.event_id)
        if event then
            Navigation.show(s,"history")
            s.history_event=event.id
            s.history_filter="all"
            if s.android_probe then
                print(("EON TURN UI CHAPTER id=%d region=%s year=%d season=%d total=%d"):format(
                    event.id,tostring(event.region_id),s.world.meta.year,s.world.planet.climate.season_index,r.total))
            end
        else
            s.turn_message="ЗАПИСЬ БОЛЬШЕ НЕ ХРАНИТСЯ"
        end
    elseif r.phase=="choice" and r.choice_kind=="creator" then
        local pending=s.world.creator.pending
        if pending and pending.id==r.choice_id then
            Navigation.open_creator(s)
            if s.android_probe then
                print(("EON TURN UI CHOICE id=%s year=%d season=%d total=%d"):format(
                    tostring(r.choice_id),s.world.meta.year,s.world.planet.climate.season_index,r.total))
            end
        end
    elseif r.phase=="choice" and r.choice_kind=="civic_reserve" then
        local offer=E.Civilization.k2_reserve_offer(s.world)
        if offer and offer.choice_id==r.choice_id then
            s.selected_region=offer.region_id
            Navigation.show(s,"civilization")
            s.turn_message="ХОД ОСТАНОВЛЕН  ·  РЕШЕНИЕ ОБЩИНЫ"
        end
    elseif r.phase=="outcome" then
        Navigation.show(s,"outcome")
    elseif r.phase=="quiet" then
        s.turn_message="ЗА ЭТОТ ХОД ЗНАЧИМЫХ СОБЫТИЙ НЕ БЫЛО"
    end
end

local function persist(s,save,r,review)
    local ok,saved,reason=pcall(save,s)
    if not ok or not saved then
        s.turn_unsaved=true
        s.turn_review=review and r or nil
        s.turn_message="ХОД В ПАМЯТИ  ·  СОХРАНИТЬ НЕ УДАЛОСЬ"
        print("EON TURN UI SAVE ERROR "..tostring(ok and reason or saved))
        return false
    end
    s.turn_unsaved,s.turn_review,s.turn_message=nil,nil,nil
    if review and r then show_stop(s,r) end
    return true
end

function M.restore(s)
    s.turn_driving,s.turn_unsaved,s.turn_review,s.turn_message=false,nil,nil,nil
    if not s.turn_clock then return end
    s.paused=true
    local r=Turn.status(s.world)
    -- Restoring a retained page is read-only. A partially run turn requires
    -- an explicit click on Continue and never resumes via load or navigation.
    if r and r.phase~="seeking" then show_stop(s,r) end
end

function M.go(s,save)
    if s.turn_driving or not s.turn_clock or not M.ready(s) then return end
    if s.turn_unsaved then
        persist(s,save,s.turn_review,s.turn_review~=nil)
        s.scene_dirty=true
        return
    end
    if s.save_blocked then return end
    local r,reason=Turn.start(s.world)
    s.paused=true
    s.season_accumulator=0
    s.scene_dirty=true
    if not r then
        s.turn_message=reason=="legacy_story_active" and "ПРЕЖНЯЯ КНИГА ДОСТУПНА ДЛЯ ЧТЕНИЯ" or "НЕ УДАЛОСЬ НАЧАТЬ ХОД"
        return
    end
    s.turn_message=nil
    if s.android_probe then
        print(("EON TURN UI START phase=%s year=%d season=%d steps=%d"):format(
            r.phase,s.world.meta.year,s.world.planet.climate.season_index,r.steps))
    end
    if r.phase=="seeking" then s.turn_driving=true
    else persist(s,save,r,true) end
end

function M.suspend(s,save)
    if s.turn_unsaved then return false end
    if not s.turn_driving then return true end
    s.turn_driving=false
    s.scene_dirty=true
    return persist(s,save,nil,false)
end

function M.tick(s,save)
    if not s.turn_driving then return false end
    if not M.ready(s) then M.suspend(s,save);return true end
    -- At most one ordinary season per display update; no accumulated dt.
    local r,reason=Turn.advance(s.world,1)
    if not r then
        s.turn_driving=false
        s.turn_message="ХОД ОСТАНОВЛЕН"
        print("EON TURN UI STOP "..tostring(reason))
    elseif r.phase~="seeking" then
        s.turn_driving=false
        s.rng=E.RNG.for_biosphere(s.world)
        persist(s,save,r,true)
    end
    if not s.turn_driving or r and r.total%8==0 then s.scene_dirty=true end
    return true
end
return M
