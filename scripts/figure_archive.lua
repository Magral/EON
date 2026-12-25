-- Chronological immutable-ID index shared by readers; only active ordinals
-- participate in the annual simulation. No archive reconstruction on reads.
local M={VERSION=1,MAX_ACTIVE=32}

function M.finalize(p,reason)
    if p.status~="dead" and p.status~="untraced" then return end
    p.end_reason=reason
    -- Runtime-only state becomes irrelevant when a life stops being tracked.
    -- Keep all story, kinship and portrait fields at the same ordinal.
    p.aging_year,p.children,p.last_birth=nil,nil,nil
end

function M.enable(line)
    local data=line.archive
    if data then
        if data.version==M.VERSION and type(data.active)=="table" and data.next_ordinal==#line.people+1 then
            return data
        end
        return nil
    end
    -- Never retrofit the sampled member of an old society as a founder.
    if not (line.founding and line.founding.version==1) then return nil end
    data={version=M.VERSION,next_ordinal=#line.people+1,active={}}
    for i,p in ipairs(line.people) do
        -- Strict consecutive IDs is the pre-archive invariant. If a
        -- damaged/unknown save violates it, do not compact or reuse them.
        if p.id~=line.id.."."..i then return nil end
        if p.status=="resident" then data.active[#data.active+1]=i end
    end
    for _,p in ipairs(line.people) do
        if p.status=="dead" then M.finalize(p,"death")
        elseif p.status=="untraced" then M.finalize(p,"untraced_legacy") end
    end
    line.archive=data
    return data
end

-- Only called on a newly created local house, after its first observation.
-- This is NOT a founding of the society or a named migrant.
function M.open_colony(l,registry,p)
    local k=l.colony
    local e=registry.events[#registry.events]
    if not (k and not l.founding and not l.archive and not k.observer and #l.people==1 and p==l.people[1]
        and p.id==l.id..".1" and p.species_id==l.species_id and p.lineage_id==l.id and not p.parent_id
        and not p.birth_year and p.first_seen==k.year and l.origin_year==k.year and p.status=="resident"
        and e and e.kind=="observed" and e.id==registry.sequence and e.figure_id==p.id and e.lineage_id==l.id
        and e.society_id==l.society_id and e.settlement_id==l.settlement_id and e.region_id==k.region_id and e.year==k.year) then return end
    k.observer={version=1,event_id=e.id,person_id=p.id}
    l.archive={version=M.VERSION,next_ordinal=2,active={1}}
end

function M.loss_reason(town,line)
    if not town then return "settlement_missing" end
    if town.civilization_id~=line.society_id then return "affiliation_changed" end
    if town.population<=0 then return "settlement_empty" end
    return "untraced"
end
return M
