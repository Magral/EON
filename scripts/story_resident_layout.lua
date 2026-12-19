local SpeciesNames=require "scripts.species_names"
-- Normalized ground anchors for illustrative inhabitants on the painted bank.
-- These are not individual records, real positions, or simulated actions.
local M={}

function M.forest(c,shore)
    if not shore or c.reserve_scene or c.observation or c.terrain
        or not c.land or c.land.biome~="temperate_forest" or not c.species
        or not c.after.society or not c.after.population or c.after.population<=0 then return end
    local side=shore.center>.5 and 1 or -1
    local subjects={{x=shore.center-side*.061,y=.077,size=.35,span=.197,shade=.99}}
    if c.after.population>=3 then
        subjects[2]={x=shore.center+side*.079,y=.245,size=.166,span=.111,shade=.86}
    end
    return subjects
end

function M.caption(c,seed)
    if seed~=nil and c.species then
        local name=SpeciesNames.display(seed,c.species)
        local label=("%s · %s"):format(name,SpeciesNames.role(c.species))
        return c.after.society and c.after.population and c.after.population>0 and "Жители: "..label or label
    end
    if c.species and c.after.society and c.after.population and c.after.population>0 then
        return "Жители: "..c.species.name
    end
    return c.species and c.species.name
end

return M
