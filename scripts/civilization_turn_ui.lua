-- Thin presentation adapter. Only start/advance on the one shared world clock.
local Turn=require "scripts.civilization_turn"
local View=require "scripts.chronicle_view"
local Navigation=require "scripts.ui_navigation"
local E=require "scripts.eon"
local Legacy=require "scripts.civilization_turn_legacy"
local Story=require "scripts.story_view"
local Book=require "scripts.civilization_turn_book"
local Slots=require "scripts.world_slots"
local Community=require "scripts.civilization_turn_situations"
local M={}
local civic_quote,community_result

local function unobstructed(s)
    return not s.creator_modal and not s.history_visit and not s.history_reading_site
        and not s.story_map and not s.story_step and not s.legacy_modal and not s.projects_sheet
        and not s.story_wait and not s.founding_read and not s.figure_line
end
function M.ready(s)
    return s.view=="map" and unobstructed(s)
end

-- An explicit second entry point to the existing turn command. A related
-- or archive record (even of this year) is never the current turn page.
function M.can_continue_chapter(s,focus)
    if not s.turn_clock or s.view~="history" or not unobstructed(s) or s.history_visit_kind
        or s.turn_driving or s.turn_unsaved or s.turn_review or s.save_blocked or s.legacy_saved
        or s.story_book or s.story_run or s.story_open then return false end
    local w=s.world
    if not w or w.chronicle.book and w.chronicle.book.active
        or not Community.enabled(w) or Community.blocker(w) then return false end
    local r=Turn.status(w)
    if not (r and r.phase=="chapter" and type(s.history_event)=="number" and r.event_id==s.history_event) then return false end
    local pending,issue=Turn.community_quote(w)
    if pending or issue then return false end
    focus=focus or View.turn_focus(w,r)
    return focus and focus.id==s.history_event or false
end

-- Remember only a genuine current turn before marking a map excursion as a
-- historical read. The token exists only in this UI and cannot grant a turn.
function M.chapter_visit(s,event)
    if event and s.history_event==event.id and M.can_continue_chapter(s) then
        return {world=s.world,slot=s.world_index,id=event.id,sequence=s.world.chronicle.sequence}
    end
end

function M.resume_chapter_visit(s,origin)
    if not origin or origin.world~=s.world or origin.slot~=s.world_index
        or origin.id~=s.history_event or origin.id~=s.history_reading_site
        or origin.sequence~=s.world.chronicle.sequence then return false end
    s.history_reading_site=nil
    if M.can_continue_chapter(s) then return true end
    s.history_reading_site=origin.id
    return false
end

function M.label(s)
    if s.turn_driving then return "ИДЁТ ХОД…","turn_stay" end
    if s.view=="map" and s.history_visit_kind=="CHRONICLE REGION" then return "К ЗАПИСИ","history_return" end
    if s.view~="map" or s.history_visit or s.story_map then return "К ПЛАНЕТЕ","view_map" end
    if s.turn_unsaved then return "СОХРАНИТЬ ХОД","turn_go" end
    if s.legacy_saved then return "К РЕШЕНИЮ","turn_go" end
    local status=Turn.status(s.world)
    if status and status.phase=="choice" and status.choice_kind=="community" then return "К РЕШЕНИЮ","turn_go" end
    return status and status.phase=="seeking" and "ПРОДОЛЖИТЬ ХОД" or "СЛЕДУЮЩЕЕ СОБЫТИЕ","turn_go"
end

function M.current_chapter(s,event)
    local r=s.turn_clock and Turn.status(s.world)
    return r and r.phase=="chapter" and r.event_id==event.id
end

-- A read of the verified persisted group, never selected by prose, region
-- guessing or a UI redraw. Missing aged-out siblings are not substituted.
function M.chapter_group(s,event)
    if not s.turn_clock or not event then return end
    local q=Turn.group_for and Turn.group_for(s.world,event.id)
    if not q and Turn.related then
        local r=Turn.status(s.world)
        if r and r.phase=="chapter" then
            q={primary_id=r.event_id,related_ids=Turn.related(s.world,r.event_id)}
        end
    end
    if not (q and type(q.related_ids)=="table" and #q.related_ids>0) then return end
    local out={primary_id=q.primary_id,entries={},lookup={}}
    local function add(id)
        if not out.lookup[id] then
            local e=View.links(s.world,id)
            if e then out.lookup[id]=true;out.entries[#out.entries+1]=e end
        end
    end
    add(q.primary_id)
    for _,id in ipairs(q.related_ids) do add(id) end
    if #out.entries>1 and out.lookup[event.id] then return out end
end


-- A no-action receipt is an acknowledged decision, not a new event.
-- Reuse the exact saved turn boundary and leave its deferred journal alone.
local function committed_decline(s,r)
    local p=r and r.receipt
    if not (r and r.phase=="community_result" and r.event_id==nil
        and type(p)=="table" and p.version==1 and p.model==Community.MODEL
        and p.status=="declined" and p.command=="decline"
        and p.event==nil and p.chronicle_id==nil and p.rule_id==nil
        and type(p.id)=="string" and type(p.actor)=="string" and p.actor~=""
        and type(p.year)=="number" and p.year>0 and p.year%1==0
        and type(p.region)=="number" and p.region>0 and p.region%1==0) then return end
    local prefix=Community.MODEL..":"
    local digest,year,region=p.id:sub(#prefix+1):match("^([0-9a-f]+):(%d+):(%d+)$")
    local w=s.world
    local site=w.planet.map.regions[p.region]
    if not (p.id:sub(1,#prefix)==prefix and digest and #digest==8 and tonumber(year)==p.year
        and tonumber(region)==p.region and p.year==w.meta.year
        and r.stop_tick==p.year*4+w.planet.climate.season_index-1 and site and site.id==p.region) then return end
    return p
end

function M.inline_decline(s)
    if not s.turn_clock or s.turn_driving or s.turn_unsaved or s.save_blocked or not M.ready(s)
        or s.world.creator.pending then return end
    local receipt=committed_decline(s,Turn.status(s.world))
    if receipt then return ("СЕКТОР %d  ·  ВМЕШАТЕЛЬСТВО ОТКЛОНЕНО"):format(receipt.region) end
end

local function status_of(s)
    -- An old turn's missing full chapter is not the personal record being read.
    -- Do not hide save failures, active choices or other errors.
    if s.turn_message=="ЗАПИСЬ БОЛЬШЕ НЕ ХРАНИТСЯ" and s.view=="history" and s.figure_line
        and not (s.turn_driving or s.turn_unsaved or s.save_blocked or s.creator_modal or s.legacy_modal) then
        return "ЧТЕНИЕ РОДОВОГО АРХИВА  ·  ВРЕМЯ СТОИТ"
    end
    if s.turn_message then return s.turn_message end
    local r=Turn.status(s.world)
    if s.turn_driving then return "ИДЁТ ХОД  ·  СЕЗОНОВ "..(s.legacy_steps or r and r.total or 0) end
    if s.creator_modal or s.legacy_saved or r and r.phase=="choice" and r.choice_kind=="community" then
        return "ХОД ОСТАНОВЛЕН  ·  ВЫБОР"
    end
    if s.legacy_modal and s.legacy_modal.mode=="community_result" then return "РЕЗУЛЬТАТ  ·  ВРЕМЯ СТОИТ" end
    if r and r.phase=="seeking" then return "ХОД ПРИОСТАНОВЛЕН" end
    if s.view=="history" then return "ЧТЕНИЕ  ·  ВРЕМЯ СТОИТ" end
    if s.history_visit_kind=="CHRONICLE REGION" then return "ПРОСМОТР КАРТЫ  ·  ВРЕМЯ СТОИТ" end
    return "ОЖИДАНИЕ ХОДА"
end
M.status_text=status_of

local function show_stop(s,r)
    if r.phase=="chapter" then
        local event=View.links(s.world,r.event_id)
        if event then
            Navigation.show(s,"history")
            s.history_event=event.id
            s.school_chapter_origin=(event.source=="civilization" and (event.kind=="school" or event.kind=="university")
                or event.source=="strategy" and event.kind=="strategic_finished") and event or nil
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
    elseif r.phase=="choice" and r.choice_kind=="community" then
        if s.world.creator.pending then Navigation.open_creator(s)
        else
            local q=Turn.community_quote(s.world)
            if q and q.id==r.choice_id then civic_quote(s,q,"community") end
        end
    elseif r.phase=="community_result" then
        if s.world.creator.pending then Navigation.open_creator(s)
        elseif r.receipt then community_result(s,r) end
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

civic_quote=function(s,q,mode)
    local normal=mode=="community"
    if not normal then s.legacy_saved=q.id end
    s.legacy_modal={world=s.world,slot=s.world_index,quote=q,mode=mode}
    s.legacy_first,s.legacy_error=1,nil
    s.selected_region=q.region
    require("pixel.scene").focus(s,q.region,normal and "COMMUNITY TURN" or "CHRONICLE HOME")
    if s.android_probe then
        local prefix=normal and "EON NORMAL TURN UI QUOTE" or "EON LEGACY TURN UI QUOTE"
        print(("%s region=%d offered=%d year=%d season=%d choices=%d"):format(
            prefix,q.region,q.year,s.world.meta.year,s.world.planet.climate.season_index,#q.actions))
    end
end

community_result=function(s,r)
    local receipt=r.receipt
    if type(receipt)~="table" or receipt.version~=1 or receipt.model~=Community.MODEL
        or type(receipt.region)~="number" or type(receipt.year)~="number"
        or not (receipt.status=="declined" and receipt.event==nil or receipt.status=="acted" and type(receipt.event)=="table") then
        s.turn_message="ИТОГ ХОДА НЕДОСТУПЕН"
        return
    end
    local inline=committed_decline(s,r)
    if not inline then s.legacy_modal={world=s.world,slot=s.world_index,mode="community_result",receipt=receipt} end
    s.paused=true
    if s.android_probe then
        local e=receipt.event or {}
        print(("EON NORMAL TURN UI RESULT region=%s year=%d season=%d status=%s kind=%s moved=%s delivered=%s cost=%s mode=%s"):format(
            receipt.region,s.world.meta.year,s.world.planet.climate.season_index,receipt.status,tostring(e.action),
            tostring(e.moved),tostring(e.delivered),tostring(e.cost),inline and "inline" or "modal"))
    end
end

local function legacy_persist(s)
    local world,slot=s.world,s.world_index
    return function(candidate)
        if s.world~=world or s.world_index~=slot or s.save_blocked then return false,"save_blocked" end
        return Slots.save(slot,candidate)
    end
end

local function legacy_adopt(s,w)
    if s.world==w then return end
    s.world=w
    s.rng=E.RNG.for_biosphere(w)
    s.paused=true
    s.season_accumulator=0
end

local function legacy_step(s)
    local w,r=Book.step(s.world,legacy_persist(s))
    if not w then
        s.turn_driving,s.legacy_steps=false,nil
        if r=="creator_pending" then Navigation.open_creator(s)
        elseif r=="planetary_outcome" then Navigation.show(s,"outcome")
        elseif r=="civic_reserve_pending" then
            local offer=E.Civilization.k2_reserve_offer(s.world)
            if offer then s.selected_region=offer.region_id;Navigation.show(s,"civilization") end
        else
            s.turn_message=r=="legacy_turn_save_failed" and "ХОД НЕ СОХРАНЁН  ·  ПОВТОРИ ХОД"
                or "ХОД ОСТАНОВЛЕН  ·  НЕ УДАЛОСЬ ОТКРЫТЬ РЕШЕНИЕ"
            print("EON LEGACY TURN UI STOP "..tostring(r))
        end
    else
        legacy_adopt(s,w)
        if r.phase=="choice" then
            s.turn_driving,s.legacy_steps=false,nil
            civic_quote(s,r)
        else
            s.legacy_steps=s.legacy_steps+(r.ticks or 0)
            if w.creator.pending then
                s.turn_driving=false
                Navigation.open_creator(s)
            elseif w.planetary.outcome and not w.planetary.observing then
                s.turn_driving=false
                Navigation.show(s,"outcome")
            elseif r.phase=="chapter" then
                s.turn_driving=false
                if not Story.open_retained(s,r.event_id) then s.turn_message="ЗАПИСЬ БОЛЬШЕ НЕ ХРАНИТСЯ" end
                if s.android_probe then
                    print(("EON LEGACY TURN UI STOP CHAPTER id=%d years=%d season=%d ticks=%d related=%d"):format(
                        r.event_id,w.meta.year,w.planet.climate.season_index,s.legacy_steps,#(r.related_ids or {})))
                end
            end
            if s.turn_driving and s.legacy_steps>=Turn.MAX_SEASONS then
                s.turn_driving=false
                s.turn_message="ЗА ЭТОТ ХОД ЗНАЧИМЫХ СОБЫТИЙ НЕ БЫЛО"
            end
            if not s.turn_driving then s.legacy_steps=nil end
        end
    end
    if not s.turn_driving or s.legacy_steps%8==0 then s.scene_dirty=true end
    return true
end

function M.community_waiting(s)
    if not Community.enabled(s.world) or s.world.creator.pending then return false end
    local r=Turn.status(s.world)
    return r and r.phase=="choice" and r.choice_kind=="community"
end

function M.after_creator(s)
    if not Community.enabled(s.world) or s.world.creator.pending then return end
    local r=Turn.status(s.world)
    if r and r.phase=="community_result" then show_stop(s,r) end
end

function M.legacy_action(s,action)
    local m=s.legacy_modal
    if not m then return action:match("^legacy_")~=nil end
    if m.mode=="community_result" then
        if action=="legacy_result_close" then s.legacy_modal=nil;s.scene_dirty=true end
        return true
    end
    if action=="legacy_back" then
        s.legacy_modal=nil
        s.scene_dirty=true
    elseif action=="legacy_more" then
        s.legacy_first=s.legacy_first+3
        if s.legacy_first>#m.quote.actions then s.legacy_first=1 end
        s.scene_dirty=true
    elseif m.world==s.world and m.slot==s.world_index
        and (action=="legacy_delegate" or action=="legacy_decline" or action:match("^legacy_pick_%d+$")) then
        local normal=m.mode=="community"
        local q=normal and Turn.community_quote(s.world) or not normal and Legacy.status(s.world)
        local i=tonumber(action:match("^legacy_pick_(%d+)$"))
        local choice=q and i and q.actions[i]
        local key=choice and choice.key or action=="legacy_delegate" and q and q.can_delegate and "delegate"
            or action=="legacy_decline" and normal and q and q.can_decline and "decline"
        if q and m.quote.id==q.id and key then
            local resolve=normal and Turn.resolve_community or Book.resolve
            local w,r=resolve(s.world,q.id,key,legacy_persist(s))
            if w then
                legacy_adopt(s,w)
                s.legacy_modal,s.legacy_saved,s.legacy_error=nil,nil,nil
                if normal then
                    show_stop(s,r)
                    if s.android_probe then
                        print(("EON NORMAL TURN UI RESOLVED key=%s year=%d season=%d"):format(
                            key,w.meta.year,w.planet.climate.season_index))
                    end
                else
                    local choices=w.chronicle.book.choices
                    local d=choices[#choices]
                    local id=r.event_id or d and d.outcome
                    if not id or not Story.open_retained(s,id) then
                        s.turn_message="РЕШЕНИЕ СОХРАНЕНО  ·  ЗАПИСЬ НЕДОСТУПНА"
                    end
                    if s.android_probe then
                        print(("EON LEGACY TURN UI RESOLVED key=%s outcome=%s year=%d season=%d"):format(
                            key,tostring(id),w.meta.year,w.planet.climate.season_index))
                    end
                end
            else
                s.legacy_error=(r=="legacy_turn_save_failed" or r=="normal_situation_save_failed")
                    and "Не удалось сохранить выбор. Попробуй снова."
                    or "Эта запись решения больше недоступна."
                print((normal and "EON NORMAL TURN UI ERROR " or "EON LEGACY TURN UI ERROR ")..tostring(r))
            end
        end
        s.scene_dirty=true
    end
    return true
end

function M.restore(s)
    s.turn_driving,s.turn_unsaved,s.turn_review,s.turn_message=false,nil,nil,nil
    s.legacy_steps,s.legacy_modal,s.legacy_saved,s.legacy_error=nil,nil,nil,nil
    if not s.turn_clock then return end
    s.paused=true
    if s.story_book then
        if s.world.creator.pending then Navigation.open_creator(s);return end
        if s.view=="outcome" then return end
        local q=Legacy.status(s.world)
        if q then civic_quote(s,q)
        else
            local last=Book.last(s.world)
            if last then Story.open_retained(s,last.event_id) end
        end
        return
    end
    if Community.enabled(s.world) and s.world.creator.pending then Navigation.open_creator(s);return end
    local r=Turn.status(s.world)
    -- Restoring a retained page is read-only. A partially run turn requires
    -- an explicit click on Continue and never resumes via load or navigation.
    if r and r.phase~="seeking" then show_stop(s,r) end
end

function M.go(s,save)
    if s.turn_driving or not s.turn_clock then return end
    if M.can_continue_chapter(s) then Navigation.show(s,"map") end
    if not M.ready(s) then return end
    if s.turn_unsaved then
        persist(s,save,s.turn_review,s.turn_review~=nil)
        s.scene_dirty=true
        return
    end
    if s.save_blocked then return end
    if s.story_book then
        local q=Legacy.status(s.world)
        s.turn_message=nil
        if q then civic_quote(s,q)
        else s.legacy_steps,s.turn_driving=0,true end
        s.scene_dirty=true
        return
    end
    if Community.enabled(s.world) then
        if s.world.creator.pending then Navigation.open_creator(s);s.scene_dirty=true;return end
        local current=Turn.status(s.world)
        if current and current.phase=="choice" and current.choice_kind=="community" then
            show_stop(s,current);s.scene_dirty=true;return
        end
    end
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
    if s.story_book then s.legacy_steps=nil;return true end
    if Community.enabled(s.world) then return true end -- each adopted season is already saved
    return persist(s,save,nil,false)
end

function M.tick(s,save)
    if not s.turn_driving then return false end
    if not M.ready(s) then M.suspend(s,save);return true end
    if s.story_book then return legacy_step(s) end
    if Community.enabled(s.world) then
        local w,r=Turn.advance_detached(s.world,legacy_persist(s))
        if not w or not r then
            s.turn_driving=false
            s.turn_message=r=="normal_situation_save_failed" and "ХОД НЕ СОХРАНЁН  ·  ПОВТОРИ ХОД" or "ХОД ОСТАНОВЛЕН"
            print("EON NORMAL TURN UI STOP "..tostring(r))
        else
            legacy_adopt(s,w)
            if r.phase~="seeking" then s.turn_driving=false;show_stop(s,r) end
        end
        if not s.turn_driving or r and r.total%8==0 then s.scene_dirty=true end
        return true
    end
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
