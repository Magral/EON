-- Presents already committed old Book facts. Legacy remains the only
-- seasonal transaction and quote authority; this layer adds no world tick.
local Legacy=require "scripts.civilization_turn_legacy"
local Select=require "scripts.book_event_selector"
local M={MODEL="eon:book-presentation-v1"}
local MAX_GROUPS=24
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function valid_id(x) return type(x)=="number" and x>0 and x%1==0 end
local function clock(w) return w.meta.year*4+w.planet.climate.season_index-1 end
local function book(w)
    local b=type(w)=="table" and w.chronicle and w.chronicle.book
    if b and b.active==true then return b end
end
local function row(w)
    local r=book(w) and w.chronicle.book_turn
    if type(r)=="table" and r.version==1 and r.model==M.MODEL
        and type(r.cursor)=="number" and r.cursor>=0 and r.cursor%1==0 then return r end
end
local function retained(w)
    local found={}
    local b=book(w)
    for _,c in ipairs(b and b.chapters or {}) do if valid_id(c.id) then found[c.id]=true end end
    return found
end
local function visible(p,found)
    if type(p)~="table" or not found[p.id] then return end
    local refs={}
    for _,id in ipairs(p.related or {}) do if found[id] then refs[#refs+1]=id end end
    return {phase="chapter",event_id=p.id,related_ids=#refs>0 and refs or nil,warning=p.warning,tick=p.tick}
end
function M.last(w)
    local r=row(w)
    if r and r.last and r.last.shown_tick==clock(w) then return visible(r.last,retained(w)) end
end
function M.group_for(w,id)
    local r=row(w)
    if not valid_id(id) or not r or type(r.groups)~="table" then return end
    local found=retained(w)
    if not found[id] then return end
    for i=#r.groups,1,-1 do
        local v=visible(r.groups[i],found)
        if v and v.related_ids then
            if v.event_id==id then return {primary_id=v.event_id,related_ids=v.related_ids,tick=v.tick} end
            for _,ref in ipairs(v.related_ids) do
                if ref==id then return {primary_id=v.event_id,related_ids=v.related_ids,tick=v.tick} end
            end
        end
    end
end

local function take(w,r,ticks,forced)
    if not r or type(r.pending)~="table" then return end
    local found=retained(w)
    local i=1
    while i<=#r.pending do
        local p=r.pending[i]
        local v=visible(p,found)
        if not v then
            table.remove(r.pending,i)
        elseif not forced or forced==p.id then
            table.remove(r.pending,i)
            p.shown_tick=clock(w)
            r.last=p
            if v.related_ids then
                r.groups=r.groups or {}
                r.groups[#r.groups+1]=copy(p)
                if #r.groups>MAX_GROUPS then table.remove(r.groups,1) end
            end
            if #r.pending==0 then r.pending=nil end
            v.ticks,v.year,v.next_season=ticks,w.meta.year,w.planet.climate.season_index
            return v
        else
            i=i+1
        end
    end
    if #r.pending==0 then r.pending=nil end
end

local function collect(source,candidate,forced)
    local b=book(candidate)
    local r=row(candidate) or {version=1,model=M.MODEL,cursor=book(source).sequence}
    if b.sequence>r.cursor then
        -- Only the transaction that just completed an official year can
        -- provide same-boundary provenance for newly retained records.
        local year=candidate.meta.year==source.meta.year+1 and candidate.meta.year or nil
        local packets,context=Select.select(b,r.cursor,clock(candidate),r.context,forced,year)
        r.cursor=b.sequence
        r.context=#context>0 and context or nil
        if #packets>0 then
            r.pending=r.pending or {}
            for _,packet in ipairs(packets) do r.pending[#r.pending+1]=packet end
        end
    end
    candidate.chronicle.book_turn=r
    return r
end

local function save_packet(w,save)
    local next_world=copy(w)
    local result=take(next_world,row(next_world),0)
    if not result then return end
    local ok,saved,reason=pcall(save,next_world)
    if not ok or saved~=true then return false,"legacy_turn_save_failed",ok and reason or saved end
    return next_world,result
end

-- One official season at most, or a zero-time presentation packet. The
-- starter and unrelated legacy users can keep calling the original adapter.
function M.step(w,save)
    local blocked=Legacy.blocker(w)
    if blocked then return nil,blocked end
    local q,issue=Legacy.status(w)
    if issue then return nil,issue end
    if q then return w,q end
    if type(save)~="function" then return nil,"legacy_save_required" end
    local p=row(w)
    if p and p.pending then
        local candidate,result,detail=save_packet(w,save)
        if candidate~=nil then return candidate or nil,result,detail end
    end
    local shown
    local next_world,r,detail=Legacy.start(w,function(candidate)
        -- Changing the cursor while a quote awaits would invalidate its exact
        -- replay digest. No Book presentation state is changed in this path.
        if not Legacy.status(candidate) then
            local state=collect(w,candidate)
            if not Legacy.blocker(candidate) then shown=take(candidate,state,1) end
        end
        return save(candidate)
    end)
    if not next_world then return nil,r,detail end
    return next_world,shown or r
end

function M.resolve(w,id,command,save)
    if type(save)~="function" then return nil,"legacy_save_required" end
    local shown
    local next_world,r,detail=Legacy.resolve(w,id,command,function(candidate)
        local choices=book(candidate).choices
        local confirmed=choices[#choices].outcome
        local state=collect(w,candidate,confirmed)
        -- This is the just-applied outcome of an explicit player decision,
        -- before any future initiative could start. Any newly pending
        -- Creator/civic choice still blocks the very next turn.
        shown=take(candidate,state,1,confirmed)
        return save(candidate)
    end)
    if not next_world then return nil,r,detail end
    return next_world,shown or r
end
return M
