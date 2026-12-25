-- The local study pool is shared across topics at the same institution.
-- This is not the society's discovery progress in any one field.
local M={TOWN_KNOWLEDGE_CAP=12,TOWN_STUDY_IMPORT_LIMIT=.30,DIRECTED_STUDY_GAP=.08,
    INFORMATION_THRESHOLD=2.3,INFORMATION_RESUME_ERA=2}
local function positive(v) return (tonumber(v) or 0)>0 end

-- The old focus remains on the settlement until the next Science update.
-- Quotes must not charge for that paused topic in the meantime.
function M.information_paused(society)
    local t,s=society and society.technology,society and society.science
    local progress=s and s.progress
    return type(t)=="table" and type(t.era)=="number" and t.era<M.INFORMATION_RESUME_ERA
        and type(progress)=="table" and type(progress.information)=="number" and progress.information>=M.INFORMATION_THRESHOLD
end

-- Read the last completed energy balance before Science clears its counters.
-- Civic progress and the generic energy_access index are not a measured grid.
function M.measured_grid(society)
    local s,t=society and society.science,society and society.technology
    return not not (s and t and (tonumber(t.era) or 0)>=1
        and positive(s.energy_supply) and positive(s.energy_demand))
end

function M.institution(field,science,grid)
    return field~="energy" or (grid and science and (tonumber(science.institute) or 0)>=2)
end
function M.ordinary_town_study(gap,same_society,shared_information)
    local rate=same_society and .12 or .06
    if shared_information then rate=rate*1.5 end
    return math.min(.18,gap*rate)
end

-- Bounds only a two-stage course with a saturated teacher and reciprocal
-- local adjacency. A successful first stage precedes mandatory local exchange
-- in the same annual Science step. Other study can only raise the learner's
-- stock; even if it rises before exchange, x+min(limit,copy(cap-x)) increases.
-- Leave the exact numerical boundary and all uncertain losses of gap alone.
function M.outreach_gap_absorbed(teacher,learner)
    local cap=M.TOWN_KNOWLEDGE_CAP
    if teacher~=cap or type(learner)~="number" or learner<0 or learner>cap then return false end
    local guaranteed=math.min(M.TOWN_STUDY_IMPORT_LIMIT,M.ordinary_town_study(cap-learner,true,false))
    return cap-math.min(cap,learner+guaranteed)<M.DIRECTED_STUDY_GAP-1e-10
end
return M
