-- Optional authored starting episode. The prehistory is generated with the
-- same world and seasonal machinery as play, without an active save slot or an
-- on-device fixture. Only the selected difficulty/seed and stopping rule are authored.
local E=require "scripts.eon"
local N=require "scripts.narrator"
local Runtime=require "scripts.situation_runtime"
local Legacy=require "scripts.civilization_turn_legacy"
local M={MODEL="eon:chronicle-start-v1",SEED=3874973,MAX_CHUNK=8,MAX_SEASONS=840}
local jobs=setmetatable({},{__mode="k"})

local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function read(p)
    local w=p.world
    local first=p.first_society
    return {phase=p.phase,stop=p.stop,year=w.meta.year,season=w.planet.climate.season_index,
        seasons=p.seasons,first_society_year=first and first.year,first_society_region=first and first.region,
        creator_observed=0,creator_expired=w.creator.accounting.expired,offer=Legacy.status(w)}
end

function M.begin()
    local w=E.WorldGen.generate(M.SEED)
    local p={world=w,rng=E.RNG.for_biosphere(w),phase="preparing",seasons=0}
    p.run=N.attach(w,true,function(_)
        -- This can only arise inside the real annual decision. Do not select
        -- or save the unfinished state, and never keep this coroutine alive.
        return coroutine.yield("settlement_decision")
    end)
    local ticket={}
    jobs[ticket]=p
    return ticket,read(p)
end

local function mark(p,w,stop)
    w.chronicle.episode_start={version=1,model=M.MODEL,policy="no_creator_intervention",
        start_year=w.meta.year,next_season=w.planet.climate.season_index,completed_seasons=p.seasons,
        policy_end=stop,first_society=copy(p.first_society)}
end
function M.is_episode(w)
    local row=type(w)=="table" and w.chronicle and w.chronicle.episode_start
    return type(row)=="table" and row.version==1 and row.model==M.MODEL
end

local function remember_first(p,w)
    if p.first_society then return end
    for _,v in ipairs(w.civilization.societies) do
        for _,s in ipairs(w.civilization.settlements) do
            if s.civilization_id==v.id and v.origin_year==w.meta.year and s.population>0 then
                p.first_society={year=v.origin_year,region=s.region_id,society=v.id,settlement=s.id}
                return
            end
        end
    end
end
local function ready(p,w,stop)
    if p.run then Runtime.configure(p.world,"off") end
    p.world,p.phase,p.stop,p.rng,p.run=w,"ready",stop,nil,nil
end
local function run_one(p)
    local w=p.world
    -- A Book prompt is only possible during annual politics with at least
    -- one settlement. Keep only the last genuinely completed boundary.
    local annual=w.planet.climate.season_index==4
    local base=annual and #w.civilization.settlements>0 and copy(w)
    local co=coroutine.create(function()
        local _,ended=E.Biosphere.season_step(w,p.rng)
        w.rng_states.biosphere=p.rng:get_state()
        if ended then
            N.collect(w,p.run)
            remember_first(p,w)
        end
    end)
    local ok,result=coroutine.resume(co)
    if not ok then return nil,"chronicle_start_simulation_failed" end
    if coroutine.status(co)~="dead" then
        if result~="settlement_decision" or not base then return nil,"chronicle_start_boundary_failed" end
        -- Old optional Creator offers ordinarily expire during historical
        -- setup. If one is still open now, do not erase or decide it. The
        -- player may handle it via the normal controller before the civic fork.
        local stop=base.creator.pending and "creator" or "choice"
        mark(p,base,stop)
        if stop=="creator" then ready(p,base,stop);return true end
        local quoted,offer=Legacy.start(base,function() return true end)
        if not quoted or offer.phase~="choice" then return nil,"chronicle_start_boundary_failed" end
        ready(p,quoted,stop)
        return true
    end
    p.seasons=p.seasons+1
    if w.planetary.outcome and not w.planetary.observing then
        mark(p,w,"outcome");ready(p,w,"outcome")
    end
    return true
end

function M.step(ticket,budget,preview)
    local p=jobs[ticket]
    if not p then return nil,"chronicle_start_expired" end
    budget=budget or M.MAX_CHUNK
    if type(budget)~="number" or budget<1 or budget%1~=0 then return nil,"chronicle_start_invalid_budget" end
    for _=1,math.min(budget,M.MAX_CHUNK) do
        if p.phase=="ready" then break end
        if p.seasons>=M.MAX_SEASONS then M.cancel(ticket);return nil,"chronicle_start_no_episode" end
        local ok,reason=run_one(p)
        if not ok then M.cancel(ticket);return nil,reason end
    end
    local out=read(p)
    if p.phase=="ready" and preview then out.card=preview(p.world) end
    return out
end

function M.cancel(ticket)
    local p=jobs[ticket]
    if not p then return end
    if p.run then Runtime.configure(p.world,"off") end
    jobs[ticket]=nil
end

function M.commit(ticket,write)
    local p=jobs[ticket]
    if not p then return nil,"chronicle_start_expired" end
    if p.phase~="ready" then return nil,"chronicle_start_incomplete" end
    local ok,loaded,reason=pcall(write,p.world)
    if not ok then return nil,"chronicle_start_write_failed" end
    if not loaded then return nil,reason or "chronicle_start_write_failed" end
    jobs[ticket]=nil
    return loaded
end
return M
