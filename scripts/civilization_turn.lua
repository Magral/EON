-- One world clock. Only explicit start/advance works on it; history is read-only.
-- The optional save record is compatible with Genesis 2 and holds no live handles.
local E=require "scripts.eon"
local Runtime=require "scripts.situation_runtime"
local Events=require "scripts.turn_event_selector"
local Observations=require "scripts.turn_observation_policy"
local Community=require "scripts.civilization_turn_situations"
local Projects=require "scripts.strategic_projects"
local Passages=require "scripts.passage_contracts"
local House=require "scripts.house_duties"
local M={MODEL="eon:world-turn-v1",MAX_CHUNK=8,MAX_SEASONS=128}
local boundaries={
    civilization={founding=true,settlement=true,abandoned=true,collapse=true,revival=true,fragmentation=true},
    politics={war=true,peace=true,alliance=true},
    strategy={strategic_finished=true,strategic_failed=true},
    passage={passage_ended=true,passage_traded=true,passage_trained=true,passage_unused=true}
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
local MAX_GROUPS=24
local function copy_ids(ids)
    if not ids then return end
    local out={}
    for i,id in ipairs(ids) do out[i]=id end
    return out
end
local function read(r,steps)
    if not r then return end
    return {phase=r.phase,total=r.total,steps=steps or 0,start_tick=r.start_tick,stop_tick=r.stop_tick,
        event_id=r.event_id,related_ids=copy_ids(r.related_ids),choice_kind=r.choice_kind,choice_id=r.choice_id}
end
function M.status(w)
    local result=read(row(w))
    if result and result.phase=="community_result" then result.receipt=Community.last(w) end
    return result
end

-- Read-only links for a retained, previously presented ordinary chapter.
-- No guessing from year/region after reopening, and never resolve to the next
-- occupant if a journal record has already aged out.
local function retained(w)
    local present={}
    for _,e in ipairs(w.chronicle.entries) do
        if int(e.id) then present[e.id]=true end
    end
    return present
end
function M.group_for(w,id)
    local r=row(w)
    if not r or type(r.groups)~="table" or not int(id) then return end
    local present=retained(w)
    if not present[id] then return end
    for i=#r.groups,1,-1 do
        local group=r.groups[i]
        if type(group)=="table" and present[group.id] and type(group.related)=="table" then
            local member=group.id==id
            local related={}
            for _,ref in ipairs(group.related) do
                if present[ref] then
                    related[#related+1]=ref
                    member=member or ref==id
                end
            end
            if member and #related>0 then return {primary_id=group.id,related_ids=related,tick=group.tick} end
        end
    end
end
function M.related(w,id)
    local group=M.group_for(w,id)
    return group and group.primary_id==id and group.related_ids or {}
end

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
local function in_scope(event,ids)
    if #ids==0 then return true end
    for _,v in ipairs(ids) do if v==event.region_id then return true end end
    return false
end

function M.enable_observations(w)
    if not Community.enabled(w) then return nil,"observations_require_fresh_ordinary_world" end
    return Observations.enable(w)
end

function M.observation(w,event_id)
    for _,e in ipairs(w.chronicle.entries or {}) do
        if e.id==event_id then return Observations.read(e) end
    end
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
    local q=Community.status(w)
    if q then
        r.phase,r.choice_kind,r.choice_id,r.stop_tick="choice","community",q.id,clock(w)
        return true
    end
end

-- Only callers that just completed an official season provide an exact
-- boundary. Unclassified backlog (including old saves and actions performed
-- outside advance) is retained but never grouped by a guessed season.
local function collect(w,r,committed_tick)
    local h=w.chronicle
    if h.sequence<=r.cursor then return end
    local pending,entries,observed={},{},{}
    for i=#h.entries,1,-1 do
        local e=h.entries[i]
        if int(e.id) then
            if e.id<=r.cursor then break end
            if in_scope(e,r.scope) then
                local kinds=boundaries[e.source]
                -- Finished managed works keep the ordinary finished chapter.
                -- Only a genuinely paid intermediate stage merits its own stop.
                local work=e.kind=="strategic_work" and House.evidence(e)
                if kinds and kinds[e.kind] or work and work.remaining>0 then
                    pending[#pending+1]=e
                else
                    local proof=Observations.admit(w,e,committed_tick)
                    if proof then
                        if proof.evidence then e.turn_observation=proof.evidence end
                        observed[e.id]=proof
                        pending[#pending+1]=e
                    end
                end
            end
        end
    end
    r.cursor=h.sequence
    for i=#pending,1,-1 do entries[#entries+1]=pending[i] end
    if #entries==0 then return end
    local packets=Events.packets(entries,committed_tick or clock(w),committed_tick and w.meta.year,observed)
    r.pending=type(r.pending)=="table" and r.pending or {}
    for _,p in ipairs(packets) do r.pending[#r.pending+1]=p end
end

local function event_boundary(w,r)
    if type(r.pending)~="table" then return false end
    local present=retained(w)
    while #r.pending>0 do
        local p=table.remove(r.pending,1)
        if present[p.id] then
            local related
            for _,id in ipairs(p.related or {}) do
                if present[id] then
                    related=related or {}
                    related[#related+1]=id
                end
            end
            r.phase,r.event_id,r.related_ids,r.stop_tick="chapter",p.id,related,clock(w)
            if related then
                r.groups=type(r.groups)=="table" and r.groups or {}
                r.groups[#r.groups+1]={id=p.id,tick=p.tick,related=copy_ids(related)}
                if #r.groups>MAX_GROUPS then table.remove(r.groups,1) end
            end
            if #r.pending==0 then r.pending=nil end
            return true
        end
        -- No replacement chapter or stale clickable link for an aged-out entry.
    end
    r.pending=nil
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
    if Community.marked(w) and not Community.enabled(w) then return nil,"normal_situation_unsupported_model" end
    local earlier=row(w)
    if earlier and earlier.phase=="seeking" then return read(earlier) end
    local ids
    if options==nil and earlier then ids=earlier.scope else ids=scope(w,options) end
    if not ids then return nil,"invalid_scope" end
    local same_scope=earlier and same(earlier.scope,ids)
    local cursor=same_scope and earlier.cursor or w.chronicle.sequence
    local r={version=1,model=M.MODEL,phase="seeking",scope=ids,cursor=cursor,total=0,start_tick=clock(w),
        pending=same_scope and earlier.pending or nil,groups=earlier and earlier.groups or nil}
    w.chronicle.world_turn=r
    collect(w,r)
    if not guard(w,r) then event_boundary(w,r) end
    return read(r)
end

function M.advance(w,budget)
    if legacy_busy(w) then return nil,"legacy_story_active" end
    if Community.marked(w) then
        return nil,Community.enabled(w) and "detached_turn_requires_save" or "normal_situation_unsupported_model"
    end
    if budget==nil then budget=M.MAX_CHUNK end
    if not int(budget) or budget<1 then return nil,"invalid_budget" end
    local r=row(w)
    if not r or r.phase~="seeking" then return read(r) end
    collect(w,r)
    if guard(w,r) or event_boundary(w,r) then return read(r) end
    local rng=E.RNG.for_biosphere(w)
    local steps=0
    for _=1,math.min(budget,M.MAX_CHUNK,math.max(0,M.MAX_SEASONS-r.total)) do
        E.Biosphere.season_step(w,rng)
        w.rng_states.biosphere=rng:get_state()
        steps=steps+1
        r.total=r.total+1
        collect(w,r,clock(w))
        if guard(w,r) or event_boundary(w,r) then return read(r,steps) end
    end
    if r.total>=M.MAX_SEASONS then
        r.phase,r.stop_tick="quiet",clock(w)
    end
    return read(r,steps)
end
-- Opt-in normal turn adapter; use this instead of the in-place advance on
-- marked saves. The host must adopt the returned world only after save success.
-- The old ordinary and active Book entry points stay unchanged.
local function detached_copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=detached_copy(v) end
    return out
end
local function persist_candidate(w,save)
    local ok,saved,reason=pcall(save,w)
    if not ok or saved~=true then return nil,"normal_situation_save_failed",ok and reason or saved end
    return w,M.status(w)
end

function M.strategic_active(w) return Projects.active(w) end
function M.strategic_journal(w) return Projects.journal(w) end
function M.strategic_technology_preparations(w) return Projects.technology_preparation(w) end
function M.strategic_mentorships(w) return Projects.mentorships(w) end

local function strategic_blocked(w)
    if not Projects.enabled(w) or Community.blocker(w) or legacy_busy(w) then return true end
    local r=row(w)
    if r and r.phase=="seeking" then return true end
    local q,why=Community.status(w)
    return q~=nil or why~=nil
end

function M.school_requirements(w,region)
    if strategic_blocked(w) then return end
    return E.Science.school_requirements(w,region)
end

function M.strategic_offers(w,region)
    if strategic_blocked(w) then return {} end
    local offers=Projects.offers(w,region)
    if #offers>0 then
        local stamp=E.Save.civic_quote_stamp(w)
        if not stamp then return {} end
        for _,q in ipairs(offers) do q.stamp=stamp end
    end
    return offers
end

-- A boolean map hint, not a quote: no Save.boundary_stamp or public
-- command payload per settlement. Only the existing local quote may commit.
function M.available_plan_regions(w)
    local found={}
    if strategic_blocked(w) then return found end
    local regions,candidates=w.planet.map.regions,{}
    for _,town in ipairs(w.civilization.settlements) do
        local region=regions[town.region_id]
        if town.population>0 and region and region.id==town.region_id then
            candidates[town.region_id]=true
        end
    end
    for id in pairs(candidates) do
        for _,q in ipairs(Projects.offers(w,id)) do
            if q.available==true then found[id]=true;break end
        end
    end
    Passages.plan_regions(w,candidates,found)
    return found
end

-- Live work remains findable when its authorizing offer is spent. Pending
-- decisions keep their existing priority over all project navigation.
function M.running_projects(w,region)
    return strategic_blocked(w) and {} or Projects.running(w,region)
end
function M.running_project_regions(w)
    local found={}
    if strategic_blocked(w) then return found end
    Projects.running_regions(w,found)
    for _,p in ipairs(Passages.rights(w)) do
        if type(p.planned)=="number" and p.planned>w.meta.year and p.planned<=p.until_year then
            found[p.to]=true
        end
    end
    return found
end
local function duty_blocked(w)
    return w.creator.pending~=nil or (w.planetary and w.planetary.outcome and not w.planetary.observing)
end
function M.support_project(w,requested,save,appointment)
    if type(save)~="function" then return nil,"strategic_save_required" end
    if type(requested)~="table" or type(requested.key)~="string" or type(requested.stamp)~="string"
        or requested.model~=Projects.MODEL or requested.version~=1 then return nil,"invalid_strategic_quote" end
    local selected
    for _,q in ipairs(M.strategic_offers(w,requested.region)) do
        if q.key==requested.key and q.stamp==requested.stamp and q.cost==requested.cost
            and q.actor==requested.actor and q.town==requested.town
            and q.family==requested.family and q.field==requested.field
            and q.other==requested.other and q.destination==requested.destination and q.partner==requested.partner then
            selected=q
            break
        end
    end
    if not selected then return nil,"stale_strategic_quote" end
    if not selected.available then return nil,"strategic_unavailable" end
    local candidate=detached_copy(w)
    local duty
    if appointment~=nil then
        if duty_blocked(w) then return nil,"house_duty_unavailable" end
        duty=Projects.house_duty_appointment(candidate,selected,appointment)
        if not duty then return nil,"house_duty_ineligible" end
    end
    local receipt=Projects.start(candidate,selected,duty)
    if not receipt or (selected.cost>0 and not E.Creator.fund_project(candidate,receipt)) then return nil,"strategic_unavailable" end
    local ok,saved,reason=pcall(save,candidate)
    if not ok or saved~=true then return nil,"strategic_save_failed",ok and reason or saved end
    return candidate,receipt
end

-- Default civic actions still use exactly the unappointed project command.
-- The old order and listing are untouched unless the player names a person.
function M.house_duty_candidates(w,requested)
    if type(requested)~="table" or duty_blocked(w) then return {} end
    for _,q in ipairs(M.strategic_offers(w,requested.region)) do
        if q.key==requested.key and q.stamp==requested.stamp and q.town==requested.town and q.family==requested.family then
            return Projects.house_duty_candidates(w,q)
        end
    end
    return {}
end
function M.house_duties(w,region)
    if duty_blocked(w) or strategic_blocked(w) then return {} end
    local duties=Projects.house_duties(w,region)
    if #duties==0 then return duties end
    local stamp=E.Save.civic_quote_stamp(w)
    if not stamp then return {} end
    for _,d in ipairs(duties) do
        d.withdraw.stamp=stamp
        for _,q in ipairs(d.handoffs) do q.stamp=stamp end
    end
    return duties
end
function M.act_on_house_duty(w,requested,save)
    if type(save)~="function" then return nil,"house_duty_save_required" end
    if type(requested)~="table" or type(requested.id)~="string" or type(requested.stamp)~="string"
        or type(requested.key)~="string" or (requested.command~="withdraw" and requested.command~="handoff") then
        return nil,"invalid_house_duty_quote"
    end
    local selected
    local function match(q)
        return q.key==requested.key and q.stamp==requested.stamp and q.command==requested.command
            and q.target==requested.target and q.id==requested.id and q.region==requested.region
    end
    for _,d in ipairs(M.house_duties(w,requested.region)) do
        if match(d.withdraw) then selected=d.withdraw;break end
        for _,q in ipairs(d.handoffs) do if match(q) then selected=q;break end end
        if selected then break end
    end
    if not selected then return nil,"stale_house_duty_quote" end
    local candidate=detached_copy(w)
    local result=Projects.manage_house_duty(candidate,selected)
    if not result then return nil,"house_duty_unavailable" end
    local ok,saved,reason=pcall(save,candidate)
    if not ok or saved~=true then return nil,"house_duty_save_failed",ok and reason or saved end
    return candidate,result
end

function M.passage_journal(w) return Passages.journal(w) end
function M.passage_rights(w) return Passages.rights(w) end
local function passage_choices(w,region,read)
    if strategic_blocked(w) then return {} end
    local list=read(w,region)
    if #list>0 then
        local stamp=E.Save.civic_quote_stamp(w)
        if not stamp then return {} end
        for _,q in ipairs(list) do q.stamp=stamp;q.model=Passages.MODEL;q.version=1 end
    end
    return list
end
function M.passage_offers(w,region) return passage_choices(w,region,Passages.offers) end
function M.passage_actions(w,region) return passage_choices(w,region,Passages.actions) end

local function passage_command(w,request,save,read,commit)
    if type(save)~="function" then return nil,"passage_save_required" end
    if type(request)~="table" or request.model~=Passages.MODEL or request.version~=1
        or type(request.key)~="string" or type(request.stamp)~="string" then return nil,"invalid_passage_quote" end
    local selected
    for _,q in ipairs(read(w,request.region)) do
        if q.key==request.key and q.stamp==request.stamp and q.edge==request.edge
            and q.actor==request.actor and q.partner==request.partner and q.kind==request.kind
            and q.town==request.town and q.other==request.other and q.destination==request.destination
            and q.field==request.field then selected=q;break end
    end
    if not selected then return nil,"stale_passage_quote" end
    if selected.available==false then return nil,"passage_unavailable" end
    local candidate=detached_copy(w)
    local result=commit(candidate,selected)
    if not result then return nil,"passage_unavailable" end
    local ok,saved,reason=pcall(save,candidate)
    if not ok or saved~=true then return nil,"passage_save_failed",ok and reason or saved end
    return candidate,result
end
function M.sign_passage(w,quote,save)
    return passage_command(w,quote,save,M.passage_offers,Passages.sign)
end
function M.act_on_passage(w,quote,save)
    return passage_command(w,quote,save,M.passage_actions,Passages.commit)
end

function M.community_quote(w)
    return Community.status(w)
end

function M.advance_detached(w,save)
    if not Community.enabled(w) then return nil,"normal_situation_disabled" end
    if type(save)~="function" then return nil,"normal_situation_save_required" end
    local blocked=Community.blocker(w)
    if blocked=="normal_situation_runtime_bound" then return nil,blocked end
    local r=row(w)
    if not r or r.phase~="seeking" then return w,M.status(w) end
    -- This preflight has no season to compute. In particular a genuine
    -- pending choice must be visible before any deferred unrelated chapter.
    local q,issue=Community.status(w)
    if issue then return nil,issue end
    if blocked or q or r.pending or w.chronicle.sequence>r.cursor then
        local checked=detached_copy(w)
        local state=row(checked)
        collect(checked,state)
        if guard(checked,state) or event_boundary(checked,state) then
            return persist_candidate(checked,save)
        end
        w=checked
    end
    local result
    local world,problem,detail=Community.step(w,function(candidate,stage)
        local state=row(candidate)
        if stage.phase=="complete" then
            state.total=state.total+1
            collect(candidate,state,clock(candidate))
        end
        if not (guard(candidate,state) or event_boundary(candidate,state)) and state.total>=M.MAX_SEASONS then
            state.phase,state.stop_tick="quiet",clock(candidate)
        end
        result=read(state,stage.ticks or 0)
        return save(candidate)
    end)
    if not world then return nil,problem,detail end
    return world,result or M.status(world)
end

function M.resolve_community(w,id,command,save)
    if not Community.enabled(w) then return nil,"normal_situation_disabled" end
    if type(save)~="function" then return nil,"normal_situation_save_required" end
    local r=row(w)
    if not r or r.phase~="choice" or r.choice_kind~="community" or r.choice_id~=id then
        return nil,"normal_situation_turn_not_waiting"
    end
    local result
    local world,problem,detail=Community.resolve(w,id,command,function(candidate,stage)
        local state=row(candidate)
        state.total=state.total+1
        collect(candidate,state,clock(candidate))
        -- Preserve the explicit result as this turn's stop. Other now-logged
        -- facts/choices remain available; none can advance before the next
        -- explicit request or outrank that choice on the next step.
        state.phase,state.stop_tick,state.choice_kind,state.choice_id="community_result",clock(candidate),nil,nil
        local receipt=stage.receipt
        if receipt and receipt.rule_id=="settlement_expansion" then
            -- The decision already has an exact ordinary Chronicle chapter.
            -- Open that same packet once; keep unrelated same-season packets.
            local id=receipt.event.id
            local packet
            state.pending=state.pending or {}
            for i,p in ipairs(state.pending) do
                if p.id==id then packet=table.remove(state.pending,i);break end
            end
            table.insert(state.pending,1,packet or {id=id,tick=state.stop_tick})
            if not event_boundary(candidate,state) or state.event_id~=id then return false end
        end
        result=read(state,stage.ticks)
        result.receipt=Community.last(candidate)
        return save(candidate)
    end)
    if not world then return nil,problem,detail end
    return world,result
end
return M
