-- One world clock. Only explicit start/advance works on it; history is read-only.
-- The optional save record is compatible with Genesis 2 and holds no live handles.
local E=require "scripts.eon"
local Runtime=require "scripts.situation_runtime"
local M={MODEL="eon:world-turn-v1",MAX_CHUNK=8,MAX_SEASONS=128}
local boundaries={
    civilization={founding=true,settlement=true,abandoned=true,collapse=true,revival=true,fragmentation=true},
    politics={war=true,peace=true,alliance=true}
}
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function int(n) return finite(n) and n>=0 and n%1==0 end

local function clock(w)
    return w.meta.year*4+w.planet.climate.season_index-1
end
local function row(w)
    local r=w.chronicle.world_turn
    if type(r)=="table" and r.version==1 and r.model==M.MODEL
        and int(r.cursor) and int(r.total) and type(r.scope)=="table" then return r end
end
local function read(r,steps)
    if not r then return end
    return {phase=r.phase,total=r.total,steps=steps or 0,start_tick=r.start_tick,stop_tick=r.stop_tick,
        event_id=r.event_id,choice_kind=r.choice_kind,choice_id=r.choice_id}
end
function M.status(w) return read(row(w)) end

local function scope(world,options)
    if options==nil then return {} end
    if type(options)~="table" then return end
    if options.regions==nil then return {} end
    local supplied=options.regions
    if type(supplied)~="table" or #supplied<1 or #supplied>3 then return end
    local seen,ids={},{}
    local map=world.planet.map.regions
    for _,v in ipairs(supplied) do
        if not int(v) or v<1 or not map[v] or map[v].id~=v or seen[v] then return end
        seen[v]=true; ids[#ids+1]=v
    end
    table.sort(ids)
    return ids
end
local function same(a,b)
    return #a==#b and a[1]==b[1] and a[2]==b[2] and a[3]==b[3]
end
local function allowed(event,ids)
    local accept=boundaries[event.source]
    if not accept or not accept[event.kind] then return false end
    if #ids==0 then return true end
    for _,v in ipairs(ids) do if v==event.region_id then return true end end
    return false
end

local function guard(w,r)
    local p=w.planetary
    if p and p.outcome and not p.observing then
        r.phase,r.stop_tick="outcome",clock(w)
        return true
    end
    if w.creator.pending then
        r.phase,r.choice_kind,r.choice_id,r.stop_tick="choice","creator",w.creator.pending.id,clock(w)
        return true
    end
    if w.planet.kalduzh_origin then
        local offer=E.Civilization.k2_reserve_offer(w)
        if offer then
            r.phase,r.choice_kind,r.choice_id,r.stop_tick="choice","civic_reserve",offer.choice_id,clock(w)
            return true
        end
    end
end

local function event_boundary(w,r)
    local h=w.chronicle
    if h.sequence<=r.cursor then return false end
    -- Examine only new IDs; tail-to-head selects the first retained event,
    -- without losing the rest if several events fall in the same annual tick.
    local first
    for i=#h.entries,1,-1 do
        local e=h.entries[i]
        if int(e.id) then
            if e.id<=r.cursor then break end
            if allowed(e,r.scope) then first=e.id end
        end
    end
    if first then
        r.phase,r.event_id,r.cursor,r.stop_tick="chapter",first,first,clock(w)
        return true
    end
    r.cursor=h.sequence
    return false
end

-- Narrator's old chooser sometimes yields inside the annual transaction.
-- Never run a second clock or persist its partially applied coroutine frame.
local function legacy_busy(w)
    local book=w.chronicle.book
    if book and book.active==true then return true end
    local run=Runtime.session(w)
    return run and run.mode=="active" and run.choose~=nil
end

function M.start(w,options)
    if legacy_busy(w) then return nil,"legacy_story_active" end
    local earlier=row(w)
    if earlier and earlier.phase=="seeking" then return read(earlier) end
    local ids
    if options==nil and earlier then ids=earlier.scope else ids=scope(w,options) end
    if not ids then return nil,"invalid_scope" end
    local cursor=earlier and same(earlier.scope,ids) and earlier.cursor or w.chronicle.sequence
    local r={version=1,model=M.MODEL,phase="seeking",scope=ids,cursor=cursor,total=0,start_tick=clock(w)}
    w.chronicle.world_turn=r
    if not guard(w,r) then event_boundary(w,r) end
    return read(r)
end

function M.advance(w,budget)
    if legacy_busy(w) then return nil,"legacy_story_active" end
    if budget==nil then budget=M.MAX_CHUNK end
    if not int(budget) or budget<1 then return nil,"invalid_budget" end
    local r=row(w)
    if not r or r.phase~="seeking" then return read(r) end
    if guard(w,r) or event_boundary(w,r) then return read(r) end
    local rng=E.RNG.for_biosphere(w)
    local steps=0
    for _=1,math.min(budget,M.MAX_CHUNK,math.max(0,M.MAX_SEASONS-r.total)) do
        E.Biosphere.season_step(w,rng)
        w.rng_states.biosphere=rng:get_state()
        steps=steps+1
        r.total=r.total+1
        if guard(w,r) or event_boundary(w,r) then return read(r,steps) end
    end
    if r.total>=M.MAX_SEASONS then
        r.phase,r.stop_tick="quiet",clock(w)
    end
    return read(r,steps)
end
return M
