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

function M.loss_reason(town,line)
    if not town then return "settlement_missing" end
    if town.civilization_id~=line.society_id then return "affiliation_changed" end
    if town.population<=0 then return "settlement_empty" end
    return "untraced"
end
return M
