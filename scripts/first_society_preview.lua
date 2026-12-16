-- A private Archive forecast for a fresh normal world, never a live slot.
-- One official season per call. No extra clock, generated chapters or reroll.
local E=require "scripts.eon"
local Turn=require "scripts.civilization_turn"
local Normal=require "scripts.civilization_turn_situations"
local Prologue=require "scripts.prologue_pace"
local M={}
local LIMIT=640

local function status(job)
    local w=job.world
    local c=w.creator
    local pending=c.pending
    local outcome=w.planetary.outcome
    local first=job.stop and Prologue.founding_entry(w)
    return {phase=job.stop and "ready" or "preparing",stop=job.stop,seed=w.meta.seed,
        year=w.meta.year,season=w.planet.climate.season_index,seasons=job.seasons,max_seasons=LIMIT,
        living_species=w.planet.biosphere.living_species,
        creator_observed=c.accounting.observed,creator_expired=c.accounting.expired,
        echo_spent=c.accounting.spent,creator_kind=pending and pending.kind,creator_id=pending and pending.id,
        outcome_kind=outcome and outcome.kind,founding_id=first and first.id,
        first_society_region=first and first.region_id,first_society_year=first and first.year}
end

function M.begin(w)
    if not Normal.enabled(w) or w.meta.year~=0 or w.planet.climate.season_index~=1
        or w.chronicle.world_turn or w.creator.pending or w.planetary.outcome
        or Prologue.started_societies(w) or w.chronicle.normal_situation_pending then
        return nil,"first_society_fresh_required"
    end
    local job={world=w,seasons=0}
    return job,status(job)
end

local function boundary(job,r,previous_id)
    local w=job.world
    if w.planetary.outcome then return "outcome" end
    if r.choice_kind=="community" or w.chronicle.normal_situation_pending then return "community" end
    local p=w.creator.pending
    if Prologue.started_societies(w) then
        -- A simultaneous choice stays pending, with founding in the ordinary FIFO.
        if p then return "creator" end
        if not Prologue.founding_entry(w) then return nil,"first_society_missing_record" end
        return "founding"
    end
    if p then
        if not previous_id or p.id~=previous_id+1 or p.kind~="evolution" or p.year~=w.meta.year
            or r.phase~="choice" or r.choice_kind~="creator" or r.choice_id~=p.id or job.seasons>=LIMIT then
            return "creator"
        end
        -- This is a real observation under the explicit one-shot policy, not expiry.
        local ok,why=E.Creator.choose(w,p.id,"observe")
        if not ok then return nil,why end
        E.Chronicle.collect(w)
    elseif r.phase=="choice" or r.phase=="chapter" then
        return r.choice_kind or r.phase
    end
    if job.seasons>=LIMIT then return "limit" end
end

function M.step(job)
    if job.stop then return status(job) end
    local w=job.world
    if w.creator.pending then job.stop="creator";return status(job) end
    local previous_id=w.creator.sequence
    local r,why=Turn.start(w)
    if not r then return nil,why end
    if r.phase=="seeking" then
        -- This ticket owns the checkpoint in memory only. Never hand a staged
        -- world to the live UI or claim to have durably saved a player turn.
        local staged
        local next_world,result=Turn.advance_detached(w,function(candidate)
            staged=candidate
            return true
        end)
        if not next_world then return nil,result end
        if next_world~=staged then return nil,"first_society_uncommitted" end
        job.world,r=staged,result
        job.seasons=job.seasons+r.steps
    end
    job.stop,why=boundary(job,r,previous_id)
    if why then return nil,why end
    return status(job)
end
return M
