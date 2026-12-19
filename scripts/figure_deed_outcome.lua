-- A visit to an existing Chronicle chapter from an exact personal receipt.
-- Cursor changes are read-only and stay with the selected world and slot.
local Result=require "scripts.chronicle_project_result"
local Chronicle=require "scripts.chronicle_view"
local Reader=require "scripts.figures_reader"
local M={}
local fields={"history_event","history_reading_site","history_paid_origin","figure_line","figure_person",
    "figure_origin","figure_actor_event","figure_house_receipt","figure_personal_duties"}
local function receipt(s)
    local Personal=require "scripts.figure_personal_duties"
    if s.history_paid_origin then
        local a=s.history_paid_origin
        if a.world==s.world and a.slot==s.world_index and a.id==s.history_event and not a.pair_ref then
            local event=Chronicle.links(s.world,a.id)
            return Personal.chapter(s,event and Chronicle.project_result(event,s.world.chronicle.entries))
        end
    elseif s.figure_line then
        local who=Reader.select(s.world,s.figure_line,s.figure_person)
        if not who then return end
        if s.figure_house_receipt and not s.figure_house_receipt.pair_ref then
            local t=Personal.house_active(s,who)
            if t then return t.actor,t.row end
        else
            local state,rows=Personal.active(s,who)
            if state and not state.pair_ref then return who,rows[state.index] end
        end
    end
end
function M.read(w,paid)
    local p=Result.deed_outcome(paid,w.chronicle.entries)
    if p and p.entry.year<=w.meta.year then return p end
end
function M.open(s)
    if s.view~="history" or s.creator_modal or s.legacy_modal or s.turn_driving or s.turn_unsaved then return end
    local v,row=receipt(s)
    if not (v and row) then return end
    local doc=require("scripts.figure_personal_duties").document(s.world,v,row)
    local p=doc and M.read(s.world,doc.paid_fact)
    if not p or p.entry.id==s.history_event then return end
    local cursor={world=s.world,slot=s.world_index,year=s.world.meta.year,chapter=p.entry,
        paid=doc.paid_fact,actor=v.person.id,prior={}}
    for _,k in ipairs(fields) do cursor.prior[k]=s[k];s[k]=nil end
    s.history_event,s.history_reading_site=p.entry.id,p.entry.id
    s.figure_deed_return=cursor
    return p.entry
end
function M.back_at(s,event)
    local a=s.figure_deed_return
    return a and a.world==s.world and a.slot==s.world_index and a.year==s.world.meta.year
        and s.view=="history" and event==a.chapter and event.id==s.history_event
        and not s.creator_modal and not s.legacy_modal
end
function M.close(s)
    if not M.back_at(s,Chronicle.links(s.world,s.history_event)) then return end
    local a=s.figure_deed_return
    local outcome=M.read(s.world,a.paid)
    if not (outcome and outcome.entry==a.chapter) then return end
    for _,k in ipairs(fields) do s[k]=a.prior[k] end
    s.figure_deed_return=nil
    return a
end
return M
