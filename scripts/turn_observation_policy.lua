-- Observations from an already committed ordinary annual boundary. This
-- catalog has no actions, preview forecasts or power over the simulation.
local Rules=require "scripts.situation_rule_catalog"
local M={MODEL="eon:ordinary-observations-v1",ERA_MODEL="eon:ordinary-era-proof-v1"}
local function integer(n) return type(n)=="number" and n>=0 and n<math.huge and n%1==0 end
local function id(s) return type(s)=="string" and s~="" end

function M.enabled(w)
    local p=w and w.chronicle and w.chronicle.turn_observations
    return type(p)=="table" and p.version==1 and p.model==M.MODEL
end
function M.enable(w)
    local h=w and w.chronicle
    if not (h and w.meta and w.meta.schema_version==2 and w.meta.year==0 and h.sequence==0
        and w.planet and w.planet.climate and w.planet.climate.season_index==1
        and not (h.book and h.book.active) and not h.world_turn and not h.turn_observations) then
        return nil,"observations_require_fresh_ordinary_world"
    end
    h.turn_observations={version=1,model=M.MODEL}
    return true
end

local function era_proof(e,p)
    if not (type(e)=="table" and e.source=="civilization" and e.kind=="era_transition"
        and e.region_id==0 and integer(e.id) and e.id>0 and id(e.society_id) and integer(e.year)
        and type(p)=="table" and p.version==1 and p.model==M.ERA_MODEL
        and p.event_id==e.id and p.society_id==e.society_id and p.year==e.year
        and integer(p.to) and p.to>=1 and p.to<=4 and p.from==p.to-1) then return end
    return {version=1,model=M.ERA_MODEL,event_id=e.id,society_id=e.society_id,
        year=e.year,from=p.from,to=p.to}
end

-- Once admitted, the immutable receipt can be read after the annual source
-- buffer is gone and the society has moved to a different era.
function M.read(e)
    return type(e)=="table" and era_proof(e,e.turn_observation) or nil
end

local function education(_,e)
    local r=Rules.observation(e)
    if not r or r.rule_id~="education_institution" then return end
    local town,society=r.actors[1],r.actors[2]
    return {family="knowledge",rule_id=r.rule_id,
        group_key=table.concat({r.rule_id,society.id,e.kind},"/"),
        subject_key=town.id,region_id=town.region_id}
end

local function era(w,e)
    if e.region_id~=0 then return end
    local rows,raw,society,history=0,nil,nil,nil
    for _,r in ipairs(w.civilization.events or {}) do
        if r.kind==e.kind and r.year==e.year and r.civilization_id==e.society_id and r.region_id==0 then
            rows=rows+1
            raw=r
        end
    end
    if rows~=1 or raw.domain~="technology" then return end
    rows=0
    for _,r in ipairs(w.chronicle.entries or {}) do
        if r.source==e.source and r.kind==e.kind and r.year==e.year and r.society_id==e.society_id and r.region_id==0 then
            rows=rows+1
            if r.id~=e.id then return end
        end
    end
    if rows~=1 then return end
    for _,v in ipairs(w.civilization.societies) do
        if v.id==e.society_id then
            if society then return end
            society=v
        end
    end
    local tech=society and society.technology
    for _,p in ipairs(tech and tech.history or {}) do
        if p.year==e.year then if history then return end;history=p end
    end
    if not history or not integer(history.era) or history.era~=tech.era then return end
    -- Technology.step advances exactly one tier at this posting; no label or
    -- present-day archive text is split to derive either number.
    local r=era_proof(e,{version=1,model=M.ERA_MODEL,event_id=e.id,society_id=e.society_id,
        year=e.year,from=history.era-1,to=history.era})
    if r then return {family="infrastructure",rule_id="technology_era_transition",evidence=r} end
end

local catalog={
    school=education,
    university=education,
    era_transition=era
}
function M.admit(w,e,tick)
    if not M.enabled(w) or not (tick and w.meta.year>0 and e.year==w.meta.year
        and w.planet.climate.season_index==1 and tick==w.meta.year*4
        and e.source=="civilization" and not e.decision and not e.explicit_outcome
        and not e.civic and not e.arrival and not e.turn_observation) then return end
    local validate=catalog[e.kind]
    if validate then return validate(w,e) end
end
return M
