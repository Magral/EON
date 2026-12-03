package.path = "./?.lua;./?/init.lua;" .. package.path

local EON = require "scripts.eon"

local function check(value, message)
    assert(value, message)
end

local world = EON.WorldGen.generate(9205)
local species = world.planet.biosphere.species[3]
local society, reason = EON.Civilization.found(world, species.id, 1, 1)
check(society ~= nil, "fixture founding failed: " .. tostring(reason))
local society_id, founder_species_id = society.id, society.species_id
check(founder_species_id == species.id, "society did not retain its founder species")

world.meta.schema_version = 1
check(EON.Save.migrate(world) ~= nil, "legacy civilization save migration failed")
local function locate()
    for _, value in ipairs(world.civilization.societies) do
        if value.id == society_id then return value end
    end
end
society = locate()
check(society and society.species_id == founder_species_id,
    "save migration changed or discarded biological origin")
check(EON.Civilization.step(world, 1), "migrated society did not continue")
society = locate()
check(society and society.species_id == founder_species_id,
    "continued old society lost biological origin")

local poor_world = EON.WorldGen.generate(9206)
local poor_species = poor_world.planet.biosphere.species[3]
for index = 1, #poor_species.populations do poor_species.populations[index] = 0 end
poor_species.populations[1] = 0.5
EON.Biosphere.recalculate(poor_world.planet.map, poor_world.planet.biosphere)
local rejected, reject_reason = EON.Civilization.found(poor_world, poor_species.id, 1, 1)
check(rejected == nil, "founding succeeded without a viable local population")
check(reject_reason == "unsuitable_site", "non-viable founding reason changed unexpectedly")

poor_species.extinct = true
local extinct, extinct_reason = EON.Civilization.found(poor_world, poor_species.id, 1, 2)
check(extinct == nil and extinct_reason == "invalid_species",
    "extinct species founded a society")

io.stdout:write("PASS biological origin survives legacy migration and continuation; unviable founders rejected\n")
