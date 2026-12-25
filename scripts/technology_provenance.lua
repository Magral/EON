-- Read-only bridge from a society's currently displayed technology to its
-- exact workshop records. A learned technology alone never proves this path.
local Chronicle=require "scripts.chronicle_view"
local Era=require "scripts.era_panel_readout"
local Nav=require "scripts.ui_navigation"
local M={}

function M.societies(w)
    local list={}
    for _,v in ipairs(w.civilization.societies or {}) do
        if not v.extinct and v.population>0 then list[#list+1]=v end
    end
    table.sort(list,function(a,b) return a.id<b.id end)
    return list
end

function M.read(w,v)
    if not v then return end
    local id,label=Era.mastered(v)
    if not id then return end
    local entries=w.chronicle.entries
    local candidate
    for _,e in ipairs(entries) do
        local d=type(e)=="table" and e.data
        local m=type(d)=="table" and type(d.measure)=="table" and d.measure.last
        if type(m)=="table" and d.family=="workshop_practical" and e.source=="strategy"
            and e.kind=="strategic_finished" and e.society_id==v.id and m.native_technology==id then
            if candidate then return end
            candidate=e
        end
    end
    local result=candidate and Chronicle.project_result(candidate,entries)
    if not (result and candidate.year<=w.meta.year and result.prepared_by and result.technology_opening
        and result.technology_opening.detail==label) then return end
    return {society=v.id,tech=id,chapter=candidate,prepared=result.prepared_by,opened=result.technology_opening}
end

function M.target(s,v)
    local p=M.read(s.world,v)
    s.technology_provenance=p and {world=s.world,slot=s.world_index,proof=p} or nil
    return p
end
function M.open(s)
    local seen=s.technology_provenance
    if not (s.view=="technology" and seen and seen.world==s.world and seen.slot==s.world_index
        and not s.creator_modal and not s.legacy_modal and not s.turn_driving) then return end
    local actor=M.societies(s.world)[s.technology_selected or 1]
    local proof=M.read(s.world,actor)
    local old=seen.proof
    if not (proof and proof.society==old.society and proof.tech==old.tech and proof.chapter==old.chapter
        and proof.prepared==old.prepared and proof.opened==old.opened) then return end
    Nav.show(s,"history")
    s.history_event,s.history_reading_site=proof.chapter.id,proof.chapter.id
    s.school_chapter_origin,s.school_project_link=nil,nil
    s.technology_provenance_return=seen
    return proof
end
function M.back_at(s,event)
    local link=s.technology_provenance_return
    if not (link and link.world==s.world and link.slot==s.world_index and s.view=="history"
        and event and event.id==s.history_event and not s.creator_modal and not s.legacy_modal) then return end
    local p=link.proof
    return event==p.chapter or event==p.prepared or event==p.opened
end
function M.close(s)
    if not M.back_at(s,Chronicle.links(s.world,s.history_event)) then return end
    local p=s.technology_provenance_return.proof
    for i,v in ipairs(M.societies(s.world)) do
        if v.id==p.society then
            s.technology_selected,s.technology_provenance_return=i,nil
            s.history_reading_site=nil
            Nav.show(s,"technology")
            return p.society
        end
    end
end
return M
