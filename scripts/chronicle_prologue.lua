-- Optional reading lens, never a simulation driver. No extra pauses, command
-- selection, save migration or historical illustrations of invented events.
local Pace=require "scripts.prologue_pace"
local Impact=require "scripts.disaster_impact"
local M={}

local function integer(x) return type(x)=="number" and x>=0 and x<math.huge and x%1==0 end
local function origin(w)
    local c=w.civilization
    if not (c and type(c.societies)=="table" and integer(c.sequence)) then return nil,false end
    if not Pace.started_societies(w) then
        for _,e in ipairs(w.chronicle.entries or {}) do
            if type(e.society_id)=="string" and e.society_id~="" then return nil,false end
        end
        return nil,c.sequence==0 and (c.legacy_population or 0)==0 and (c.population or 0)==0
    end
    -- Do not use a surviving later settlement to date the prehistory of
    -- a collapsed/legacy world. If the authentic first record aged out,
    -- there is still a full archive, but no retrospective prologue.
    local e=Pace.founding_entry(w)
    local first=c.societies[1]
    -- Societies are appended, not replaced on collapse; a partially restored
    -- register cannot supply a reliable first society by array position.
    if e and first and c.sequence==#c.societies and (c.legacy_population or 0)==0
        and integer(e.year) and e.year<=w.meta.year then return e,true end
    return nil,false
end
function M.is_first(w,e)
    return type(e)=="table" and e.kind=="founding" and origin(w)==e
end

local function key(w,e,b)
    if e.source=="extinction" and e.kind=="extinction" and type(e.species_id)=="string" and e.species_id~="" then
        for _,raw in ipairs(b.extinction_log or {}) do
            if raw.year==e.year and raw.species_id==e.species_id then return "loss" end
        end
    elseif e.source=="speciation" and e.kind=="speciation" and type(e.species_id)=="string" and e.species_id~=""
        and integer(e.region_id) and e.region_id>0 then
        for _,raw in ipairs(b.speciation_log or {}) do
            if raw.year==e.year and raw.child_species_id==e.species_id and raw.region_ids and raw.region_ids[1]==e.region_id
                and type(raw.parent_species_id)=="string" and raw.parent_species_id~="" then return "branch" end
        end
    elseif e.source=="disaster" and e.kind=="disaster" then
        local p=Impact.read(e)
        if p and p.wild_population_loss>0 then return "hazard",p.wild_population_loss end
    elseif e.source=="biome" and e.kind=="biome" and integer(e.region_id) and e.region_id>0 then
        local cl=w.planet.climate
        local from,to=require("scripts.chronicle_biome_record").biomes(e)
        if not (from and to and from~=to) then return end
        for _,r in ipairs(cl.biome_change_log or {}) do
            if r.year==e.year and r.region_id==e.region_id and type(r.from)=="string" and type(r.to)=="string"
                and r.from==from and r.to==to then return "habitat" end
        end
    end
end

function M.read(w)
    local rows={}
    if not require("scripts.normal_situation_marker").enabled(w) then return rows end
    local h=w.chronicle
    local founding,known=origin(w)
    if not known then return rows end
    local counts={}
    for _,e in ipairs(h.entries) do
        if integer(e.id) then counts[e.id]=(counts[e.id] or 0)+1 end
    end
    if founding and counts[founding.id]~=1 then return rows end
    local samples,rank={},{}
    for _,e in ipairs(h.entries) do
        -- Different sources registered in the same year have no guaranteed
        -- intra-year order. Never claim one of them preceded the founding.
        if integer(e.id) and e.id>0 and counts[e.id]==1 and integer(e.year) and e.year<=w.meta.year
            and (not founding or e.year<founding.year) then
            local kind,score=key(w,e,w.planet.biosphere)
            if kind and (not samples[kind] or (score or 0)>rank[kind]) then
                samples[kind],rank[kind]=e,score or 0
            end
        end
    end
    -- One example of each type, never a claim of causation or ancestry.
    for _,k in ipairs({"branch","loss","hazard","habitat"}) do
        if samples[k] and #rows<3 then rows[#rows+1]=samples[k] end
    end
    if founding then rows[#rows+1]=founding end
    table.sort(rows,function(a,b) return a.year<b.year or (a.year==b.year and a.id<b.id) end)
    return rows
end
return M
