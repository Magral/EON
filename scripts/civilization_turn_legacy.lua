-- Optional old Book migration boundary. No resident coroutine, second clock,
-- choice-from-read, or partially applied world crosses the save boundary.
local E=require "scripts.eon"
local N=require "scripts.narrator"
local Runtime=require "scripts.situation_runtime"
local Detached=require "scripts.detached_season"
local M={MODEL="eon:legacy-book-turn-v1"}
local KEY="legacy_turn_pending"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function guard(w)
    local h=type(w)=="table" and w.chronicle
    if not h or not h.book or h.book.active~=true then return "not_legacy_book" end
    local run=Runtime.session(w)
    if run and run.open then return "partially_applied_legacy_frame" end
    if w.planetary.outcome and not w.planetary.observing then return "planetary_outcome" end
    if w.creator.pending then return "creator_pending" end
    if w.planet.kalduzh_origin and E.Civilization.k2_reserve_offer(w) then return "civic_reserve_pending" end
end

-- Same mandatory checks for the presentation queue; no run or mutation.
function M.blocker(w) return guard(w) end

local function quote(out,boundary)
    local q={model=M.MODEL,phase="choice",id=M.MODEL..":"..boundary..":"..out.year..":"..out.fact.region,
        year=out.year,region=out.fact.region,actor=out.fact.id,fact=copy(out.fact),
        actions=copy(out.actions),can_delegate=true}
    return q
end

-- This is intentionally a private one-season primitive, not a one-click-per-
-- season mode. A later turn controller can continue between real boundaries.
local function stage(w,pending,command)
    local next_world=copy(w)
    next_world.chronicle[KEY]=nil
    local chosen=false
    local run=N.attach(next_world,nil,function(out)
        local stamp=E.Save.boundary_stamp(w,KEY)
        if not stamp then return coroutine.yield(nil,"invalid_legacy_boundary") end
        local observed=quote(out,stamp)
        if not pending then return coroutine.yield(observed) end
        if chosen or not equal(observed,pending) then return coroutine.yield(nil,"stale_legacy_choice") end
        chosen=true
        -- Legacy nil is the kernel's first ranked real action, not "ignore".
        if command=="delegate" then return nil end
        return command
    end)
    local status,result,reason=Detached.run(next_world,function()
        local rng=E.RNG.for_biosphere(next_world)
        local _,annual=E.Biosphere.season_step(next_world,rng)
        next_world.rng_states.biosphere=rng:get_state()
        if annual then N.collect(next_world,run) end
        if pending then
            local choices=next_world.chronicle.book.choices
            local d=choices[#choices]
            if not chosen or not annual or not d or d.year~=pending.year or d.actor~=pending.actor or not d.outcome then
                return nil,"stale_legacy_choice"
            end
        end
        return {phase="complete",ticks=1,year=next_world.meta.year,
            next_season=next_world.planet.climate.season_index}
    end,function(world) Runtime.configure(world,"off") end)
    if status=="error" then return nil,"legacy_replay_failed",result end
    if not result then return nil,reason end
    if status=="complete" then return next_world,result end
    if pending or result.model~=M.MODEL then return nil,"unresolved_legacy_choice" end
    -- Discard the partially advanced candidate. Save only its quote on an
    -- intact copy of the pre-season source, never food/census/RNG from staging.
    local unchanged=copy(w)
    unchanged.chronicle[KEY]=result
    return unchanged,result
end

local function persist(next_world,result,save)
    local ok,saved,reason=pcall(save,next_world)
    if not ok then return nil,"legacy_turn_save_failed",saved end
    if saved~=true then return nil,"legacy_turn_save_failed",reason end
    return next_world,copy(result)
end

local function pending(w)
    local row=type(w)=="table" and w.chronicle and w.chronicle[KEY]
    if row==nil then return end
    if type(row)~="table" or row.model~=M.MODEL or row.phase~="choice" or type(row.id)~="string"
        or type(row.actions)~="table" or #row.actions<2 or type(row.fact)~="table"
        or type(row.year)~="number" or type(row.region)~="number" or type(row.actor)~="string"
        or row.can_delegate~=true then return nil,"invalid_legacy_choice" end
    return row
end

-- A pure read. It never rehearses, advances, chooses, or saves.
function M.status(w)
    local row,reason=pending(w)
    return row and copy(row),reason
end

-- A host supplies save(candidate); adopt the returned replacement only on
-- success. Identical pending choice after reload never causes another step.
function M.start(w,save)
    local blocked=guard(w)
    if blocked then return nil,blocked end
    local row,issue=pending(w)
    if issue then return nil,issue end
    if row then return w,copy(row) end
    if type(save)~="function" then return nil,"legacy_save_required" end
    local candidate,result,detail=stage(w)
    if not candidate then return nil,result,detail end
    return persist(candidate,result,save)
end

function M.resolve(w,id,command,save)
    local blocked=guard(w)
    if blocked then return nil,blocked end
    local row,issue=pending(w)
    if not row then return nil,issue or "no_legacy_choice" end
    if id~=row.id then return nil,"stale_legacy_choice" end
    if type(save)~="function" then return nil,"legacy_save_required" end
    if type(command)~="string" then return nil,"invalid_legacy_action" end
    if command~="delegate" then
        local found=false
        for _,action in ipairs(row.actions) do
            if type(action)=="table" and action.key==command then found=true;break end
        end
        if not found then return nil,"invalid_legacy_action" end
    end
    local candidate,result,detail=stage(w,row,command)
    if not candidate then return nil,result,detail end
    return persist(candidate,result,save)
end
return M
