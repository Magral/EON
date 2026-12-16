-- Immutable-by-value measurements. A shortfall in consumption survives a delivery.
local M = {}
local Civ=require "scripts.civilization"

function M.settlement(s)
    return {
        id=s.id, society=s.civilization_id, region=s.region_id,
        population=s.population, food=s.food, materials=s.materials,
        security=s.food_security, low=s.food < .65,
        hunger=s.food_security ~= nil and s.food_security < 1,
        harvest=s.harvest, harvest_note=Civ.harvest_note(s)
    }
end

function M.index(world)
    local ix={by_id={}, at={}, societies={}, species={}}
    for _,v in ipairs(world.civilization.societies) do
        if not v.extinct then ix.societies[v.id]=v end
    end
    for _,s in ipairs(world.civilization.settlements) do
        if s.population>0 and not s.k2_local and ix.societies[s.civilization_id] then
            ix.at[s.region_id],ix.by_id[s.id]=s,s
        end
    end
    for _,v in ipairs(world.planet.biosphere.species) do ix.species[v.id]=v end
    return ix
end

function M.snapshot(world)
    local out={}
    for _,s in ipairs(world.civilization.settlements) do
        if s.population>0 then out[s.id]=M.settlement(s) end
    end
    return out
end

return M
