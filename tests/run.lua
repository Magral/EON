package.path = "./?.lua;./?/init.lua;" .. package.path

local EON = require "scripts.eon"
local passed, failed = 0, 0

local function check(condition, message)
    if not condition then error(message or "assertion failed", 2) end
end

local function test(name, callback)
    local ok, reason = pcall(callback)
    if ok then
        passed = passed + 1
        print("PASS " .. name)
    else
        failed = failed + 1
        io.stderr:write("FAIL " .. name .. ": " .. tostring(reason) .. "\n")
    end
end

local function near(a, b, epsilon)
    return math.abs(a - b) <= (epsilon or 0.0000001)
end

local function validate(world)
    check(world.meta.schema_version == 2, "schema must be 2")
    check(#world.planet.map.regions == 128, "map must contain 128 regions")
    check(#world.planet.biosphere.species == 8, "expected eight species")
    for species_index = 1, #world.planet.biosphere.species do
        local species = world.planet.biosphere.species[species_index]
        check(species.total_population >= 0 and species.total_population < math.huge, "invalid species total")
        for region_index = 1, #world.planet.map.regions do
            local value = species.populations[region_index]
            check(type(value) == "number" and value == value and value >= 0 and value < math.huge, "invalid regional population")
        end
    end
    check(world.planet.biosphere.total_population >= 0, "negative total population")
    check(world.planet.biosphere.biomass_index >= 0 and world.planet.biosphere.biomass_index <= 1, "biomass outside [0,1]")
end

test("RNG sequence and named streams are deterministic", function()
    local a, b = EON.RNG.new(12345), EON.RNG.new(12345)
    for index = 1, 100 do check(a:next_int() == b:next_int(), "same seed diverged") end
    local x = EON.RNG.new(77):fork("biosphere")
    local y = EON.RNG.new(77):fork("biosphere")
    check(x:next_int() == y:next_int(), "same fork label diverged")
end)

test("planet map is reproducible and has connected regions", function()
    local a, b = EON.WorldGen.generate(1001), EON.WorldGen.generate(1001)
    local biome_set = {}
    for index = 1, #a.planet.map.regions do
        local region = a.planet.map.regions[index]
        check(region.id == index, "region IDs must be contiguous")
        check(#region.neighbors >= 3 and #region.neighbors <= 4, "invalid neighbor count")
        for neighbor_index = 1, #region.neighbors do
            check(a.planet.map.regions[region.neighbors[neighbor_index]] ~= nil, "neighbor missing")
        end
        check(region.biome == b.planet.map.regions[index].biome, "biome seed mismatch")
        check(near(region.temperature, b.planet.map.regions[index].temperature), "climate seed mismatch")
        biome_set[region.biome] = true
    end
    local count = 0
    for _ in pairs(biome_set) do count = count + 1 end
    check(count >= 4, "expected several biomes")
end)

test("food web is complete and trophically acyclic", function()
    local by_id = {}
    for _, species in ipairs(EON.Species.create()) do by_id[species.id] = species end
    check(#EON.Species.create() == 8, "expected eight species")
    for _, species in pairs(by_id) do
        for _, prey_id in ipairs(species.diet) do
            check(by_id[prey_id] ~= nil, "missing prey species")
            check(by_id[prey_id].trophic_level < species.trophic_level, "trophic cycle detected")
        end
    end
end)

test("world generation creates Genesis Core schema 2", function()
    local world = EON.WorldGen.generate(2026)
    validate(world)
    check(world.civilization and world.creator and world.history, "Genesis Core domains missing")
    check(world.rng_states.biosphere ~= nil, "biosphere RNG state missing")
end)

test("migration conserves population", function()
    local world = EON.WorldGen.generate(88)
    local species = world.planet.biosphere.species[3]
    local region = world.planet.map.regions[1]
    region.biome = "ocean"
    world.planet.map.regions[region.neighbors[1]].biome = "grassland"
    for index = 1, #species.populations do species.populations[index] = 0 end
    species.populations[1] = 500
    local before = 0
    for _, value in ipairs(species.populations) do before = before + value end
    local moved = EON.Biosphere.migrate(world.planet.map, world.planet.biosphere)
    local after = 0
    for _, value in ipairs(species.populations) do after = after + value end
    check(moved > 0, "expected migration toward suitable neighbor")
    check(near(before, after, 0.00001), "migration changed total population")
end)

test("mutation modifies heritable traits", function()
    local world = EON.WorldGen.generate(123)
    for _, species in ipairs(world.planet.biosphere.species) do species.mutation_rate = 1 end
    EON.Biosphere.step(world, EON.RNG.new(444))
    local mutations = 0
    for _, species in ipairs(world.planet.biosphere.species) do mutations = mutations + species.mutation_count end
    check(mutations > 0, "forced mutation rate produced no mutations")
    check(world.meta.year == 1, "year did not advance")
end)

test("schema 1 migration preserves civilization, creator and calendar", function()
    local legacy = EON.WorldGen.generate(424242)
    legacy.meta.schema_version = 1
    legacy.meta.version = "0.1.0"
    legacy.meta.year = 37
    legacy.calendar.year = 37
    legacy.planet.map = nil
    legacy.planet.biosphere = nil
    legacy.civilization.population = 9876
    legacy.creator.influence = 42
    local migrated, reason = EON.Save.migrate(legacy)
    check(migrated ~= nil, "migration failed: " .. tostring(reason))
    check(migrated.meta.schema_version == 2, "schema was not upgraded")
    check(migrated.meta.year == 37 and migrated.calendar.year == 37, "calendar changed")
    check(migrated.civilization.population == 9876, "civilization changed")
    check(migrated.creator.influence == 42, "creator changed")
    check(migrated.planet.map and migrated.planet.biosphere, "new systems not migrated")
end)

test("Defold save adapter round trip", function()
    local previous_sys = _G.sys
    local storage = {}
    _G.sys = {
        save = function(slot, value) storage[slot] = value; return true end,
        load = function(slot) return storage[slot] end
    }
    local world = EON.WorldGen.generate(321)
    local ok, reason = EON.Save.save(world, "test_slot")
    check(ok, "save failed: " .. tostring(reason))
    local loaded, load_reason = EON.Save.load("test_slot")
    check(loaded ~= nil, "load failed: " .. tostring(load_reason))
    check(loaded.meta.seed == 321, "loaded seed mismatch")
    _G.sys = previous_sys
end)

test("multi-seed long-run stability", function()
    local seeds = { 11, 22, 33, 444, 20261128 }
    for _, seed in ipairs(seeds) do
        local world = EON.WorldGen.generate(seed)
        local rng = EON.RNG.new(world.rng_states.biosphere)
        for year = 1, 250 do
            EON.Biosphere.step(world, rng)
            validate(world)
        end
        check(world.meta.year == 250, "calendar drift")
    end
end)

test("same seed and same steps remain identical", function()
    local left, right = EON.WorldGen.generate(987654), EON.WorldGen.generate(987654)
    local left_rng = EON.RNG.new(left.rng_states.biosphere)
    local right_rng = EON.RNG.new(right.rng_states.biosphere)
    for year = 1, 100 do
        EON.Biosphere.step(left, left_rng)
        EON.Biosphere.step(right, right_rng)
    end
    for index = 1, #left.planet.biosphere.species do
        local a = left.planet.biosphere.species[index]
        local b = right.planet.biosphere.species[index]
        check(near(a.total_population, b.total_population), "species totals diverged")
        for region_index = 1, #a.populations do
            check(near(a.populations[region_index], b.populations[region_index]), "regional population diverged")
        end
    end
end)

test("long-run save preserves regional populations and RNG state", function()
    local previous_sys = _G.sys
    local storage = {}
    _G.sys = {
        save = function(slot, value) storage[slot] = value; return true end,
        load = function(slot) return storage[slot] end
    }
    local world = EON.WorldGen.generate(7654321)
    local rng = EON.RNG.new(world.rng_states.biosphere)
    for year = 1, 75 do EON.Biosphere.step(world, rng) end
    world.rng_states.biosphere = rng:get_state()
    local ok, reason = EON.Save.save(world, "long_run_slot")
    check(ok, "long-run save failed: " .. tostring(reason))
    local loaded, load_reason = EON.Save.load("long_run_slot")
    check(loaded ~= nil, "long-run load failed: " .. tostring(load_reason))
    check(loaded.rng_states.biosphere == world.rng_states.biosphere, "RNG state changed after save")
    for species_index = 1, #world.planet.biosphere.species do
        local a = world.planet.biosphere.species[species_index]
        local b = loaded.planet.biosphere.species[species_index]
        check(near(a.total_population, b.total_population), "species total changed after save")
        for region_index = 1, #a.populations do
            check(near(a.populations[region_index], b.populations[region_index]), "regional population changed after save")
        end
    end
    _G.sys = previous_sys
end)

if failed > 0 then
    io.stderr:write(string.format("RESULT: %d passed, %d failed\n", passed, failed))
    os.exit(1)
end
print(string.format("RESULT: %d passed, %d failed", passed, failed))
