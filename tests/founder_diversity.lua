-- Usage: luajit tests/founder_diversity.lua [world count] [years]
local EON = require "scripts.eon"
local worlds = tonumber(arg[1] or "64")
local years = tonumber(arg[2] or "1000")
assert(worlds >= 32 and worlds <= 256 and worlds % 1 == 0, "world count must be between 32 and 256")
assert(years >= 250 and years <= 1000 and years % 1 == 0, "years must be between 250 and 1000")

local roots, roles, subsistence = {}, {}, {}
local societies_found = 0
for index = 1, worlds do
    local seed = index * 104729 % 2147483647
    local world = EON.WorldGen.generate(seed)
    local rng = EON.RNG.for_biosphere(world)
    for year = 1, years do EON.Biosphere.step(world, rng) end

    local species_by_id = {}
    for _, species in ipairs(world.planet.biosphere.species) do species_by_id[species.id] = species end
    for _, society in ipairs(world.civilization.societies) do
        local species = species_by_id[society.species_id]
        assert(species, "society has no biological founder in seed " .. seed)
        local lineage = species.lineage_id or species.id
        local root = lineage:match("^([^/]+)") or lineage
        roots[root] = true
        roles[species.role or "unknown"] = true
        subsistence[society.subsistence or "generalist"] = true
        societies_found = societies_found + 1
    end
end

local function count(set)
    local total = 0
    for _ in pairs(set) do total = total + 1 end
    return total
end
local root_count, role_count = count(roots), count(roles)
assert(root_count >= 2,
    string.format("only %d root biological founder lineage(s) appeared in %d worlds", root_count, worlds))
io.stdout:write(string.format(
    "PASS natural founders: %d societies, %d root species lineages, %d roles, %d subsistence modes in %d worlds x %d years\n",
    societies_found, root_count, role_count, count(subsistence), worlds, years))
