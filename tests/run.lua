package.path = "./?.lua;./?/init.lua;" .. package.path

local EON = require "scripts.eon"
local Observatory = require "scripts.observatory"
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

test("observatory projects biome, climate, biomass and species layers", function()
    local world = EON.WorldGen.generate(9001)
    local biome_values = Observatory.layer_values(world, "biome")
    local temperature_values = Observatory.layer_values(world, "temperature")
    local moisture_values = Observatory.layer_values(world, "moisture")
    local biomass_values = Observatory.layer_values(world, "biomass")
    local species = world.planet.biosphere.species[3]
    local species_values = Observatory.layer_values(world, "species", species.id)
    check(#biome_values == 128 and biome_values[1] == world.planet.map.regions[1].biome, "biome layer mismatch")
    check(#temperature_values == 128 and #moisture_values == 128, "climate layer size mismatch")
    check(#biomass_values == 128 and #species_values == 128, "biological layer size mismatch")
    for index = 1, 128 do
        check(temperature_values[index] >= 0 and temperature_values[index] <= 1, "temperature outside [0,1]")
        check(moisture_values[index] >= 0 and moisture_values[index] <= 1, "moisture outside [0,1]")
        check(biomass_values[index] >= 0 and biomass_values[index] <= 1, "biomass outside [0,1]")
        check(species_values[index] >= 0 and species_values[index] <= 1, "species density outside [0,1]")
    end
    local summary = Observatory.region_summary(world, 1, species.id)
    check(summary.id == 1 and summary.biome == world.planet.map.regions[1].biome, "region summary mismatch")
    check(summary.species_id == species.id, "selected species missing from region summary")
end)

test("population history records reproducible yearly snapshots", function()
    local world = EON.WorldGen.generate(9002)
    check(#world.planet.biosphere.statistics_history == 1, "initial snapshot missing")
    for year = 1, 12 do EON.Biosphere.step(world, EON.RNG.new(1000 + year)) end
    local history = world.planet.biosphere.statistics_history
    check(#history == 13, "expected one snapshot per year")
    check(history[#history].year == 12, "latest snapshot year mismatch")
    check(near(history[#history].total_population, world.planet.biosphere.total_population), "latest total population mismatch")
    local series = Observatory.population_series(world, world.planet.biosphere.species[1].id, 48)
    check(#series == 13 and series[#series].year == 12, "species chart series mismatch")
    local total_series = Observatory.population_series(world, nil, 48)
    check(near(total_series[#total_series].value, world.planet.biosphere.total_population), "total chart series mismatch")
end)

test("migration overlay records regional in and out flows", function()
    local world = EON.WorldGen.generate(9003)
    local species = world.planet.biosphere.species[3]
    local source = world.planet.map.regions[1]
    source.biome = "ocean"
    world.planet.map.regions[source.neighbors[1]].biome = "grassland"
    for index = 1, #species.populations do species.populations[index] = 0 end
    species.populations[1] = 500
    EON.Biosphere.migrate(world.planet.map, world.planet.biosphere)
    local out_total, in_total = 0, 0
    for index = 1, #world.planet.map.regions do
        out_total = out_total + species.migration_out[index]
        in_total = in_total + species.migration_in[index]
    end
    check(out_total > 0, "selected species did not migrate")
    check(near(out_total, in_total, 0.00001), "migration in/out totals differ")
    local values, maximum = Observatory.layer_values(world, "migration", species.id)
    check(maximum > 0 and #values == 128, "migration heatmap has no signal")
    local events = Observatory.latest_migrations(world, species.id, 8)
    check(#events > 0, "migration event list is empty")
    check(events[1].id ~= nil, "migration event sequence ID missing")
end)

test("mutations form parent-child lineage nodes for the evolution tree", function()
    local world = EON.WorldGen.generate(9004)
    for _, species in ipairs(world.planet.biosphere.species) do species.mutation_rate = 1 end
    EON.Biosphere.step(world, EON.RNG.new(555))
    local event = world.planet.biosphere.mutation_log[1]
    check(event ~= nil, "forced mutations produced no event")
    check(event.parent_lineage_id ~= nil and event.lineage_id ~= nil, "mutation lineage references missing")
    check(event.lineage_id ~= event.parent_lineage_id, "mutation did not create a child lineage")
    local tree = Observatory.evolution_tree(world, event.species_id, 24)
    check(#tree >= 2 and tree[1].kind == "root", "evolution tree root missing")
    check(tree[#tree].kind == "mutation", "evolution tree mutation node missing")
    check(tree[#tree].parent_lineage_id == event.parent_lineage_id, "evolution tree parent mismatch")
end)

test("observatory history remains bounded", function()
    local world = EON.WorldGen.generate(9005)
    local rng = EON.RNG.new(world.rng_states.biosphere)
    for year = 1, 260 do EON.Biosphere.step(world, rng) end
    local history = world.planet.biosphere.statistics_history
    check(#history == 240, "history exceeded retention window")
    check(history[1].year == 21 and history[#history].year == 260, "history retention window is not chronological")
end)

test("schema 2 saves backfill observatory fields without resetting populations", function()
    local world = EON.WorldGen.generate(424243)
    world.meta.year = 37
    world.calendar.year = 37
    world.planet.biosphere.year = 0
    world.planet.biosphere.statistics_history = nil
    world.planet.biosphere.last_migration_events = nil
    world.planet.biosphere.mutation_log = {
        { year = 12, species_id = "grazer", trait = "mobility", from = 0.3, to = 0.4 }
    }

    local expected = {}
    for _, species in ipairs(world.planet.biosphere.species) do
        expected[species.id] = species.total_population
        species.lineage_id = nil
        species.migration_in = nil
        species.migration_out = nil
        species.generation = nil
        species.mutation_count = nil
    end

    local migrated, reason = EON.Save.migrate(world)
    check(migrated ~= nil, "schema 2 additive migration failed: " .. tostring(reason))
    check(migrated.meta.schema_version == 2, "schema version changed unexpectedly")
    check(migrated.planet.biosphere.year == 37, "biosphere year was not synchronized")
    check(migrated.planet.biosphere.statistics_history[1].year == 37, "initial history year mismatch")
    for _, species in ipairs(migrated.planet.biosphere.species) do
        check(near(species.total_population, expected[species.id]), "legacy population changed")
        check(species.lineage_id == species.id, "legacy root lineage not restored")
        check(#species.migration_in == 128 and #species.migration_out == 128, "migration arrays not backfilled")
        check(species.generation == 0 and species.mutation_count == 0, "lineage counters not backfilled")
    end
    local tree = Observatory.evolution_tree(migrated, "grazer", 24)
    check(#tree == 2 and tree[2].kind == "mutation", "legacy mutation event is not visible")
    check(tree[1].lineage_id == "grazer", "evolution tree root must remain the original species lineage")
end)


test("seasonal simulation advances four seasons per year and affects climate", function()
    local world = EON.WorldGen.generate(7001)
    local rng = EON.RNG.new(world.rng_states.biosphere)
    local region = world.planet.map.regions[64]
    local annual_temperature = region.climate_mean_temperature
    local seasons = { "Весна", "Лето", "Осень", "Зима" }

    for index = 1, 4 do
        local previous_year = world.meta.year
        EON.Biosphere.season_step(world, rng)
        check(world.planet.climate.season == seasons[index], "season order mismatch at step " .. tostring(index))
        if index < 4 then
            check(world.meta.year == previous_year, "year advanced before winter completed")
        end
    end

    check(world.meta.year == 1 and world.calendar.year == 1, "four seasons did not complete one year")
    check(world.planet.climate.current_season_index == 4, "winter should be the last completed season")
    check(not near(region.temperature, annual_temperature, 0.000001), "seasonal temperature offset was not applied")
    check(#world.planet.biosphere.statistics_history == 2, "annual statistics snapshot missing")
    local climate_series = Observatory.climate_series(world, 4)
    check(#climate_series == 2 and climate_series[#climate_series].year == 1, "climate history projection missing")
end)

test("climate-driven biome transitions require three stable years", function()
    local world = EON.WorldGen.generate(7002)
    local region = world.planet.map.regions[64]
    region.elevation = 0.50
    region.biome = "tundra"
    region.biome_candidate = "tundra"
    region.biome_candidate_years = 0
    region.base_temperature = 0.08
    region.base_moisture = 0.40
    world.planet.climate.warming_offset = 0.42

    EON.Climate.begin_year(world, 1)
    check(region.biome == "tundra", "biome changed before climate stabilized")
    EON.Climate.begin_year(world, 2)
    check(region.biome == "tundra", "biome changed before three stable years")
    EON.Climate.begin_year(world, 3)

    check(region.biome ~= "tundra", "persistent warming did not change biome")
    check(region.biome_transition ~= nil, "biome transition animation state missing")
    local changes = Observatory.latest_biome_changes(world, 128)
    local found_region_change = false
    for index = 1, #changes do
        if changes[index].region_id == region.id then found_region_change = true end
    end
    check(found_region_change, "biome change event was not recorded for the selected region")
end)

test("natural disasters damage habitats and can cause documented extinctions", function()
    local world = EON.WorldGen.generate(7003)
    world.meta.year = 1
    world.planet.biosphere.year = 1
    local species = world.planet.biosphere.species[1]
    for index = 1, #species.populations do species.populations[index] = 0 end
    species.populations[1] = 0.012
    species.extinct = false
    EON.Biosphere.recalculate(world.planet.map, world.planet.biosphere)

    local event, reason = EON.Disasters.trigger(world, "volcanic_winter", { 1 }, 1)
    check(event ~= nil, "catastrophe failed: " .. tostring(reason))
    check(world.planet.map.regions[1].disturbance > 0, "habitat disturbance was not applied")
    check(world.planet.climate.cooling_years == 3, "volcanic cooling duration missing")
    check(species.extinct == true, "vulnerable species did not become extinct")
    check(#event.extinctions > 0 and event.extinctions[1] == species.id, "extinction not attached to disaster event")
    check(event.population_loss > 0, "catastrophe population loss was not measured")
    EON.Biosphere.step(world, EON.RNG.new(70031))
    check(species.extinct and species.total_population == 0, "extinct species recovered from residual population")
    check(#Observatory.latest_disasters(world, 4) >= 1, "disaster event not exposed to observatory")
    local values = Observatory.layer_values(world, "disaster")
    check(#values == 128 and values[1] > 0, "disaster overlay missing")
end)

test("seasonal climate and disaster history survive schema 2 migration", function()
    local world = EON.WorldGen.generate(7004)
    local expected = {}
    for _, species in ipairs(world.planet.biosphere.species) do
        expected[species.id] = species.total_population
    end
    world.meta.year = 12
    world.calendar.year = 12
    world.planet.climate = nil
    world.planet.biosphere.climate_snapshot = nil
    for _, region in ipairs(world.planet.map.regions) do
        region.base_temperature = nil
        region.base_moisture = nil
        region.climate_mean_temperature = nil
        region.climate_mean_moisture = nil
        region.base_fertility = nil
        region.biome_candidate = nil
        region.biome_candidate_years = nil
        region.disturbance = nil
    end

    local migrated, reason = EON.Save.migrate(world)
    check(migrated ~= nil, "schema 2 climate migration failed: " .. tostring(reason))
    check(migrated.meta.schema_version == 2, "climate migration changed save schema")
    check(migrated.planet.climate ~= nil, "climate state not restored")
    check(migrated.planet.climate.season_index == 1, "legacy save season default mismatch")
    check(migrated.planet.climate.disaster_log ~= nil, "disaster history not initialized")
    check(migrated.planet.biosphere.migration_event_sequence ~= nil, "migration event sequence not backfilled")
    for _, region in ipairs(migrated.planet.map.regions) do
        check(region.base_temperature ~= nil and region.base_moisture ~= nil, "region climate baseline missing")
        check(region.disturbance ~= nil, "region disturbance missing")
    end
    for _, species in ipairs(migrated.planet.biosphere.species) do
        check(near(species.total_population, expected[species.id]), "climate migration changed population")
    end
end)

test("seasonal climate and disaster generation remain deterministic", function()
    local left, right = EON.WorldGen.generate(7005), EON.WorldGen.generate(7005)
    local left_rng = EON.RNG.new(left.rng_states.biosphere)
    local right_rng = EON.RNG.new(right.rng_states.biosphere)
    for index = 1, 160 do
        EON.Biosphere.season_step(left, left_rng)
        EON.Biosphere.season_step(right, right_rng)
    end
    check(left.meta.year == right.meta.year, "seasonal calendars diverged")
    check(#left.planet.climate.disaster_log == #right.planet.climate.disaster_log, "disaster counts diverged")
    check(#left.planet.climate.biome_change_log == #right.planet.climate.biome_change_log, "biome transition counts diverged")
    for index = 1, #left.planet.map.regions do
        local a, b = left.planet.map.regions[index], right.planet.map.regions[index]
        check(a.biome == b.biome, "climate biome diverged")
        check(near(a.temperature, b.temperature), "seasonal temperature diverged")
    end
    for index = 1, #left.planet.biosphere.species do
        local a, b = left.planet.biosphere.species[index], right.planet.biosphere.species[index]
        check(near(a.total_population, b.total_population), "seasonal population diverged")
    end
end)

if failed > 0 then
    io.stderr:write(string.format("RESULT: %d passed, %d failed\n", passed, failed))
    os.exit(1)
end
print(string.format("RESULT: %d passed, %d failed", passed, failed))
