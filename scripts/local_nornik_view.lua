-- Read-only card. A local historic witness is neither a species-wide trait
-- profile nor evidence about today's wildlife or the founders of a society.
local Cohort=require "scripts.local_nornik_cohort"
local M={}

function M.read(world,species_id)
    if type(species_id)~="string" or not species_id:match("^burrower_s%d+$") then return end
    local entry=Cohort.read(world)
    if not entry or entry.status~="verified" or entry.proof.child~=species_id then return end
    return {site=entry.proof.site,origin=entry.proof.origin,verified=math.floor(entry.tick/4)}
end

return M
