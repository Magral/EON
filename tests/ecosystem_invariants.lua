package.path = "./?.lua;./?/init.lua;" .. package.path

local EON = require "scripts.eon"
local worlds = 1000
local years = tonumber(arg[1] or "1")
assert(years >= 1 and years <= 3 and years % 1 == 0, "years must be between 1 and 3")

local function finite_nonnegative(value, label)
    assert(type(value) == "number" and value == value and value < math.huge and value >= 0,
        label .. " must be finite and non-negative")
end

local function validate(world, seed)
    local biosphere = world.planet.biosphere
    local species_by_id = {}
    local population_total = 0
    assert(#world.planet.map.regions == 128, "seed " .. seed .. " map region count changed")
    assert(#biosphere.species >= 8 and #biosphere.species <= 32,
        "seed " .. seed .. " species count outside limit")

    for _, species in ipairs(biosphere.species) do
        species_by_id[species.id] = species
        finite_nonnegative(species.total_population, "species total " .. species.id)
        local sum = 0
        for region_index, region in ipairs(world.planet.map.regions) do
            local population = species.populations[region_index]
            finite_nonnegative(population, "regional population " .. species.id)
            sum = sum + population
            for _, key in ipairs({ "infection", "parasites" }) do
                local burden = species[key][region_index]
                assert(type(burden) == "number" and burden == burden and burden >= 0 and burden <= 1,
                    key .. " outside [0,1] for seed " .. seed)
            end
        end
        assert(math.abs(sum - species.total_population) <= math.max(0.00001, sum * 0.000001),
            "regional population does not match species total for seed " .. seed)
        if species.extinct then assert(sum == 0, "extinct species retains population for seed " .. seed) end
        population_total = population_total + species.total_population
    end

    finite_nonnegative(biosphere.total_population, "biosphere total")
    assert(math.abs(population_total - biosphere.total_population) <= math.max(0.00001, population_total * 0.000001),
        "species totals do not match biosphere for seed " .. seed)
    assert(biosphere.biomass_index >= 0 and biosphere.biomass_index <= 1,
        "biomass outside [0,1] for seed " .. seed)

    for _, species in ipairs(biosphere.species) do
        for _, prey_id in ipairs(species.diet or {}) do
            local prey = species_by_id[prey_id]
            assert(prey, "diet references missing prey " .. tostring(prey_id) .. " for seed " .. seed)
            assert(prey.trophic_level < species.trophic_level,
                "trophic cycle/order violation " .. species.id .. " -> " .. prey.id .. " for seed " .. seed)
        end
    end
end

for index = 1, worlds do
    local seed = index * 104729 % 2147483647
    local world = EON.WorldGen.generate(seed)
    validate(world, seed)
    local rng = EON.RNG.for_biosphere(world)
    for _ = 1, years do
        EON.Biosphere.step(world, rng)
        validate(world, seed)
    end
end

io.stdout:write(string.format("PASS ecosystem invariants: %d seeds x %d year(s)\n", worlds, years))
