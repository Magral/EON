-- Optional normal-game explicit decisions. This does not turn on the old
-- Book or authorize general autonomous kernel actions. Only a fully replayed
-- season and a plain, versioned choice/receipt cross the storage boundary.
local E=require "scripts.eon"
local Runtime=require "scripts.situation_runtime"
local Detached=require "scripts.detached_season"
local Civic=require "scripts.civic_founding"
local SettlementNeeds=require "scripts.settlement_needs"
local M={MODEL="eon:normal-situation-turn-v1"}
local PENDING="normal_situation_pending"
local FRONTIER="normal_situations"
local EXPANSION="settlement_expansion"
local MAX_EXPANSION_PAIRS=64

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
local function marker(w)
    local h=type(w)=="table" and w.chronicle
    local p=h and h[FRONTIER]
    if type(p)=="table" and p.version==1 and p.model==M.MODEL
        and (p.expansion==nil or p.expansion==true)
        and (p.expansion_pairs==nil or (p.expansion and type(p.expansion_pairs)=="table"))
        and not (h.book and h.book.active) then return p end
end
function M.enabled(w) return marker(w)~=nil end
function M.marked(w)
    local h=type(w)=="table" and w.chronicle
    return h and (h[FRONTIER]~=nil or h[PENDING]~=nil) or false
end

-- Reserved for a new explicitly enabled world; no caller in ordinary startup
-- yet. No load-time conversion of either ordinary or older Book saves.
function M.enable(w, expansion_capability)
    local h=type(w)=="table" and w.chronicle
    if not h or h.book or h.world_turn or h[FRONTIER] or h[PENDING] or w.meta.year~=0
        or w.planet.climate.season_index~=1 or Runtime.session(w) then return nil,"normal_situation_fresh_required" end
    -- Optional capability used by the unexposed verified rollout, not another
    -- mode or an upgrade of a live/legacy world.
    h[FRONTIER]={version=1,model=M.MODEL,expansion=expansion_capability==true and true or nil}
    return true
end
local function higher_decision(w)
    if w.planetary.outcome and not w.planetary.observing then return "planetary_outcome" end
    if w.creator.pending then return "creator_pending" end
    if w.planet.kalduzh_origin and E.Civilization.k2_reserve_offer(w) then return "civic_reserve_pending" end
end
function M.blocker(w)
    if not M.enabled(w) then return M.marked(w) and "normal_situation_unsupported_model" or "normal_situation_disabled" end
    if Runtime.session(w) then return "normal_situation_runtime_bound" end
    return higher_decision(w)
end

local function pending(w)
    local q=M.enabled(w) and w.chronicle[PENDING]
    if not q then return end
    if type(q)~="table" or q.version~=1 or q.model~=M.MODEL or q.phase~="choice" or type(q.id)~="string"
        or type(q.actions)~="table" or #q.actions<2 or type(q.fact)~="table"
        or type(q.year)~="number" or type(q.region)~="number" or type(q.actor)~="string"
        or q.can_delegate~=true then return nil,"invalid_normal_situation" end
    if q.rule_id==EXPANSION then
        if marker(w).expansion~=true or q.can_decline~=false or #q.actions~=2
            or type(q.pair)~="string" or type(q.society_id)~="string" then return nil,"invalid_normal_situation" end
    elseif q.rule_id~=nil or q.can_decline~=true then return nil,"invalid_normal_situation" end
    return q
end

function M.status(w)
    local q,issue=pending(w)
    return q and copy(q),issue
end
function M.last(w)
    local p=marker(w)
    return p and p.last and copy(p.last) or nil
end

local function stamp(w)
    -- Only these presentation fields are outside the replay fingerprint. The
    -- original stocks, calendar, RNG, actors and policy remain bound.
    -- The optional intake history records effects, never quote eligibility.
    local projected={}
    for k,v in pairs(w) do projected[k]=v end
    projected.chronicle={}
    for k,v in pairs(w.chronicle) do
        if k~="world_turn" and k~=PENDING and k~=SettlementNeeds.STATE_KEY then projected.chronicle[k]=v end
    end
    return E.Save.civic_quote_stamp(projected,PENDING)
end
local function quote(w,out)
    local s=stamp(w)
    if not s then return end
    return {version=1,model=M.MODEL,phase="choice",id=M.MODEL..":"..s..":"..out.year..":"..out.fact.region,
        year=out.year,region=out.fact.region,actor=out.fact.id,fact=copy(out.fact),
        actions=copy(out.actions),can_decline=true,can_delegate=true}
end
local function expansion_quote(w,out)
    local state=marker(w)
    local a,b=out.sites[1],out.sites[2]
    local fact=out.fact
    local pair=table.concat({fact.society_id,fact.region,math.min(a.region,b.region),math.max(a.region,b.region)},":")
    if state.expansion_pairs then
        if state.expansion_pairs[pair] then return end
        local n=0
        for _ in pairs(state.expansion_pairs) do n=n+1; if n>=MAX_EXPANSION_PAIRS then return end end
    end
    local s=stamp(w)
    if not s then return end
    local q={version=1,model=M.MODEL,phase="choice",id=M.MODEL..":"..s..":"..out.year..":"..fact.region,
        rule_id=EXPANSION,pair=pair,year=out.year,region=fact.region,actor=fact.id,society_id=fact.society_id,
        fact=copy(fact),actions={},can_delegate=true,can_decline=false}
    q.fact.people,q.fact.provisions,q.fact.material_cost,q.fact.material_arrival=
        out.people,out.provisions,out.material_cost,out.material_arrival
    for i,site in ipairs(out.sites) do
        q.actions[i]={key="site:"..site.region,kind="expand",region=site.region,site=copy(site.site),score=site.score}
    end
    return q
end

local function confirmed_founding(w,q,command,prior_id)
    local found
    for i=#w.chronicle.entries,1,-1 do
        local entry=w.chronicle.entries[i]
        if entry.id<=prior_id then break end
        if entry.civic and entry.civic.quote_id==q.id then
            local proof=Civic.read(entry)
            if found or not proof or proof.command~=command or proof.actor~=q.actor
                or proof.year~=q.year or proof.region~=q.region then return end
            found=proof
        end
    end
    return found
end

local function receipt(p,command,e)
    if command~="decline" and not e then return end
    local out={version=1,model=M.MODEL,id=p.id,year=p.year,region=p.region,actor=p.actor,command=command,
        status=command=="decline" and "declined" or "acted"}
    if e then
        if e.actor~=p.actor or e.region~=p.region or e.year~=p.year then return end
        out.event={id=e.id,action=e.action,result=e.result,year=e.year,region=e.region,actor=e.actor,
            other=e.other,other_region=e.other_region,cost=e.cost,delivered=e.delivered,moved=e.moved,
            before=copy(e.before),after=copy(e.after)}
    end
    return out
end

local function stage(w,known,command)
    local next_world=copy(w)
    next_world.chronicle[PENDING]=nil
    local used=false
    local expanding=known and known.rule_id==EXPANSION
    local preview,destination
    local run=Runtime.configure(next_world,"active",function(out)
        -- A newly possible shortage is never silently resolved by this site choice.
        if expanding then return coroutine.yield(nil,"normal_expansion_season_conflict") end
        local observed=quote(w,out)
        if not observed then return coroutine.yield(nil,"invalid_normal_situation_boundary") end
        if not known then return coroutine.yield(observed) end
        if used or not equal(observed,known) then return coroutine.yield(nil,"stale_normal_situation") end
        used=true
        if command=="decline" then return Runtime.DECLINE end
        if command=="delegate" then return nil end
        return command
    end)
    run.explicit_only=true
    run.last_offer=marker(w).last_offer
    if marker(w).expansion and (not known or expanding) then
        run.expansion_site=function(out)
            if preview or used then return end -- one prospect in stable native society order
            local observed=expansion_quote(w,out)
            if not observed then return end
            if not expanding then preview=observed;return end -- ordinary winner in this detached pass
            if not equal(observed,known) then return coroutine.yield(nil,"stale_normal_situation") end
            for i,a in ipairs(observed.actions) do
                if command==a.key or command=="delegate" and i==1 then
                    used,destination=true,a.region
                    return destination,Civic.ticket(known,command,a.key)
                end
            end
            return coroutine.yield(nil,"invalid_normal_situation_action")
        end
    end
    if known and not expanding and command~="decline" then
        run.bind_founding=function(raw,event,key)
            if used then raw.civic=Civic.shortage(raw,event,Civic.ticket(known,command,key)) end
        end
    end
    run.retain=function(event) return used and known and event.actor==known.actor and event.year==known.year end
    local status,result,reason=Detached.run(next_world,function()
        local rng=E.RNG.for_biosphere(next_world)
        E.Biosphere.season_step(next_world,rng)
        next_world.rng_states.biosphere=rng:get_state()
        local state=marker(next_world)
        state.last_offer=run.last_offer
        local done
        if known then
            if not used then return nil,"stale_normal_situation" end
            if expanding then
                if higher_decision(next_world) then return nil,"normal_expansion_season_conflict" end
                done=confirmed_founding(next_world,known,command,w.chronicle.sequence)
                if not done or done.rule_id~=EXPANSION or done.event.other_region~=destination
                    or done.event.moved~=known.fact.people or done.event.provisions~=known.fact.provisions
                    or done.event.cost~=known.fact.material_cost or done.event.material_arrival~=known.fact.material_arrival then
                    return nil,"normal_situation_outcome_unconfirmed"
                end
                state.expansion_pairs=state.expansion_pairs or {}
                state.expansion_pairs[known.pair]=true
            else
                done=receipt(known,command,run.explicit_event)
                if not done then return nil,"normal_situation_outcome_unconfirmed" end
                local archived_proof
                if done.event and done.event.action=="resettle" then
                    local archived=confirmed_founding(next_world,known,command,w.chronicle.sequence)
                    if not archived or archived.event.action~="resettle" or archived.event.other~=done.event.other then
                        return nil,"normal_situation_outcome_unconfirmed"
                    end
                    done.chronicle_id=archived.event.id
                    archived_proof=archived
                    if next_world.civilization.colony_houses_version==1 then
                        require("scripts.figures").at_civic_colony(next_world,archived)
                    end
                elseif done.event and done.event.action=="receive" then
                    local archived=E.Chronicle.commit_civic_arrival(next_world,known,command,run.explicit_action_key,run.explicit_event)
                    if not archived then return nil,"normal_situation_outcome_unconfirmed" end
                    done.chronicle_id=archived
                    archived_proof=E.Chronicle.civic_arrival(next_world.chronicle.entries[#next_world.chronicle.entries])
                end
                if done.event then
                    SettlementNeeds.response(next_world,known,command,run.explicit_action_key,run.explicit_event,archived_proof)
                end
            end
            state.last=done
        end
        return {phase="complete",ticks=1,year=next_world.meta.year,
            next_season=next_world.planet.climate.season_index,receipt=done,
            expansion_preview=preview and not higher_decision(next_world) and preview or nil}
    end,function(world) Runtime.configure(world,"off") end)
    if status=="error" then return nil,"normal_situation_replay_failed",result end
    if not result then return nil,reason end
    if status=="complete" then return next_world,result end
    if known or result.model~=M.MODEL then return nil,"unresolved_normal_situation" end
    local boundary=copy(w)
    boundary.chronicle[PENDING]=result
    return boundary,result
end

local function persist(w,result,save)
    local ok,saved,reason=pcall(save,w,result)
    if not ok or saved~=true then return nil,"normal_situation_save_failed",ok and reason or saved end
    return w,copy(result)
end

function M.step(w,save)
    local blocked=M.blocker(w)
    if blocked then return nil,blocked end
    local p,issue=pending(w)
    if issue then return nil,issue end
    if p then return w,copy(p) end
    if type(save)~="function" then return nil,"normal_situation_save_required" end
    local candidate,result,detail=stage(w)
    if not candidate then return nil,result,detail end
    local proposed=result.expansion_preview
    result.expansion_preview=nil
    if proposed then
        -- Baseline (old winner) has completed with no protected choice. Check
        -- the one rival in its own detached replay before exposing either.
        local alternate,diagnostic=stage(w,proposed,proposed.actions[2].key)
        if alternate and diagnostic.phase=="complete" then
            local boundary=copy(w)
            boundary.chronicle[PENDING]=proposed
            return persist(boundary,proposed,save)
        end
    end
    return persist(candidate,result,save)
end

function M.resolve(w,id,command,save)
    local blocked=M.blocker(w)
    if blocked then return nil,blocked end
    local q,issue=pending(w)
    if not q then return nil,issue or "no_normal_situation" end
    if q.id~=id then return nil,"stale_normal_situation" end
    if q.rule_id==EXPANSION and command=="decline" then return nil,"invalid_normal_situation_action" end
    if type(save)~="function" then return nil,"normal_situation_save_required" end
    if command~="decline" and command~="delegate" then
        local found=false
        for _,a in ipairs(q.actions) do
            if type(a)=="table" and a.key==command then found=true;break end
        end
        if not found then return nil,"invalid_normal_situation_action" end
    end
    local candidate,result,detail=stage(w,q,command)
    if not candidate then return nil,result,detail end
    return persist(candidate,result,save)
end
return M
